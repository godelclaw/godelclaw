#!/usr/bin/env python3
"""Deliver claw-mail letters into a Codex conversation, also while it is idle.

Usage:
  claw-mail-codex NAME COMMAND [ARG ...]   In front of e.g. `codex resume UUID`
  claw-mail-codex NAME                     Inside an open conversation, after `!`
  claw-mail-codex NAME --off               Stop the listener

Notes:
  - After /new, run `!claw-mail-codex NAME` again (letters stay on the old thread).
  - Codex must run on its shared app server. Options such as `-c` turn that off;
    put those settings in config.toml.
"""
from __future__ import annotations

import json
import os
import re
import shutil
import signal
import socket
import struct
import subprocess
import sys
import time

NAME_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$")
UUID_RE = re.compile(r"^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$")
STATE_DIR = os.path.join(
    os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"),
    "claw-mail-codex",
)
MAX_BODY = 32768
READY_STATES = ("idle", "systemError")
PAUSE = int(os.environ.get("CLAW_MAIL_CODEX_PAUSE", "60"))  # seconds
CLAW_MAIL = shutil.which("claw-mail") or ""


def fail(msg: str, code: int = 1) -> None:
    print(f"claw-mail-codex: {msg}", file=sys.stderr)
    sys.exit(code)


def log(msg: str) -> None:
    print(f"{time.strftime('%Y-%m-%d %H:%M:%S')} {msg}", flush=True)


def pid_path(name: str) -> str:
    return os.path.join(STATE_DIR, f"{name}.pid")


def read_text(path: str) -> str:
    try:
        with open(path) as f:
            return f.read()
    except OSError:
        return ""


def stop_listener(name: str) -> bool:
    p = pid_path(name)
    raw = read_text(p).strip()
    if not raw:
        return False
    stopped = False
    try:
        pid = int(raw)
        with open(f"/proc/{pid}/cmdline", "rb") as f:
            cmd = f.read().split(b"\0")
        if b"--listen" in cmd and name.encode() in cmd:
            os.kill(pid, signal.SIGTERM)
            stopped = True
    except (OSError, ValueError):
        pass
    try:
        os.unlink(p)
    except OSError:
        pass
    return stopped


class Rpc:
    """Tiny RFC 6455 JSON-RPC client directly over Codex's Unix socket."""

    def __init__(self, sock_path: str, thread: str):
        self.sock_path, self.thread = sock_path, thread
        self.sock: socket.socket | None = None
        self.buf = bytearray()
        self.seq = 0
        self.status = "unknown"

    def open(self) -> str:
        s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        s.settimeout(15.0)
        s.connect(self.sock_path)
        self.sock = s
        s.sendall(
            b"GET / HTTP/1.1\r\nHost: localhost\r\nUpgrade: websocket\r\n"
            b"Connection: Upgrade\r\nSec-WebSocket-Key: Y2xhdy1tYWlsLWNvZGV4LQ==\r\n"
            b"Sec-WebSocket-Version: 13\r\n\r\n"
        )
        while b"\r\n\r\n" not in self.buf:
            chunk = s.recv(4096)
            if not chunk:
                raise EOFError("socket closed during handshake")
            self.buf.extend(chunk)
        end = self.buf.index(b"\r\n\r\n")
        if not self.buf[:end].startswith(b"HTTP/1.1 101"):
            raise RuntimeError("WebSocket upgrade refused")
        del self.buf[: end + 4]
        self.call(
            "initialize",
            {
                "clientInfo": {"name": "codex-tui", "title": "claw-mail", "version": "0.180.0"},
                "capabilities": {"experimentalApi": True},
            },
        )
        self._send_frame(1, json.dumps({"method": "initialized"}).encode())
        try:
            res = self.call("thread/read", {"threadId": self.thread})
        except RuntimeError as exc:
            if "not loaded" in str(exc).lower() or "not found" in str(exc).lower():
                self.status = "notLoaded"
                return self.status
            raise
        self.status = (res.get("thread") or {}).get("status", {}).get("type", "unknown")
        return self.status

    def close(self) -> None:
        if self.sock:
            try:
                self.sock.close()
            except OSError:
                pass
            self.sock = None

    def _send_frame(self, opcode: int, payload: bytes) -> None:
        assert self.sock is not None
        n = len(payload)
        if n < 126:
            hdr = bytes([0x80 | opcode, 0x80 | n])
        elif n < 65536:
            hdr = struct.pack("!BBH", 0x80 | opcode, 0xFE, n)
        else:
            hdr = struct.pack("!BBQ", 0x80 | opcode, 0xFF, n)
        self.sock.sendall(hdr + b"\x00\x00\x00\x00" + payload)

    def _read_exact(self, n: int, deadline: float) -> bytes:
        assert self.sock is not None
        while len(self.buf) < n:
            rem = deadline - time.monotonic()
            if rem <= 0:
                raise TimeoutError()
            self.sock.settimeout(rem)
            chunk = self.sock.recv(65536)
            if not chunk:
                raise EOFError("socket closed")
            self.buf.extend(chunk)
        out = bytes(self.buf[:n])
        del self.buf[:n]
        return out

    def recv_msg(self, timeout: float) -> dict:
        deadline, parts = time.monotonic() + timeout, []
        while True:
            b0, b1 = self._read_exact(2, deadline)
            fin, op, masked, n = bool(b0 & 0x80), b0 & 0x0F, bool(b1 & 0x80), b1 & 0x7F
            if n == 126:
                (n,) = struct.unpack("!H", self._read_exact(2, deadline))
            elif n == 127:
                (n,) = struct.unpack("!Q", self._read_exact(8, deadline))
            mask = self._read_exact(4, deadline) if masked else b""
            data = self._read_exact(n, deadline)
            if masked:
                data = bytes(b ^ mask[i & 3] for i, b in enumerate(data))
            if op == 8:
                raise EOFError("websocket closed")
            if op == 9:
                self._send_frame(10, data)
                continue
            if op in (0, 1):
                parts.append(data)
                if fin:
                    return json.loads(b"".join(parts).decode("utf-8"))

    def _note(self, msg: dict) -> None:
        if msg.get("method") == "thread/status/changed":
            p = msg.get("params") or {}
            if p.get("threadId") == self.thread:
                self.status = (p.get("status") or {}).get("type", self.status)

    def step(self, timeout: float) -> None:
        try:
            self._note(self.recv_msg(timeout))
        except TimeoutError:
            pass

    def call(self, method: str, params: dict, timeout: float = 15.0) -> dict:
        self.seq += 1
        req_id = self.seq
        self._send_frame(1, json.dumps({"id": req_id, "method": method, "params": params}).encode())
        deadline = time.monotonic() + timeout
        while True:
            rem = deadline - time.monotonic()
            if rem <= 0:
                raise TimeoutError(method)
            msg = self.recv_msg(rem)
            if msg.get("id") == req_id and "method" not in msg:
                if msg.get("error") is not None:
                    raise RuntimeError(msg["error"].get("message", str(msg["error"])))
                return msg.get("result") or {}
            self._note(msg)


def env_from_proc(pid: int, key: str) -> str:
    prefix = f"{key}=".encode()
    kids = [int(x) for x in read_text(f"/proc/{pid}/task/{pid}/children").split() if x.isdigit()]
    for p in [pid, *kids]:
        try:
            with open(f"/proc/{p}/environ", "rb") as f:
                for item in f.read().split(b"\0"):
                    if item.startswith(prefix):
                        return item[len(prefix) :].decode("utf-8", "replace")
        except OSError:
            pass
    return ""


def find_socket(parent: int | None) -> str:
    if os.environ.get("CLAW_MAIL_CODEX_SOCKET"):
        return os.environ["CLAW_MAIL_CODEX_SOCKET"]
    home = os.environ.get("CODEX_HOME") or ""
    if parent is not None:
        for _ in range(60):
            if not os.path.exists(f"/proc/{parent}"):
                return ""
            found = env_from_proc(parent, "CODEX_HOME")
            if found:
                home = found
                break
            if read_text(f"/proc/{parent}/comm").strip() in ("codex", "node"):
                break
            time.sleep(0.05)
    return os.path.join(home or os.path.expanduser("~/.codex"), "app-server-control", "app-server-control.sock")


def envelope(agent: str, delivery: dict) -> dict:
    sender = str(delivery.get("from", "unknown")).replace("\n", " ")
    mid = str(delivery.get("id", "")).replace("\n", " ")
    body = str(delivery.get("text", ""))
    raw = body.encode("utf-8")
    if len(raw) > MAX_BODY:
        body = raw[:MAX_BODY].decode("utf-8", "ignore") + f"\n[Truncated; full text: claw-mail inbox {agent} --json]"
    text = (
        f"Claw-mail from {sender} to {agent} "
        "(your user cannot see this message; name the sender if you mention it).\n"
        f"Reply: claw-mail send {agent} {sender} 'TEXT'\n"
        f"Ack: claw-mail ack {agent} {mid}\n\n"
        f"{body}"
    )
    wrapped = f"Message Type: MESSAGE\nTask name: /root\nSender: /root/clawmail\nPayload:\n{text}"
    return {
        "type": "agent_message",
        "author": "/root/clawmail",
        "recipient": "/root",
        "content": [{"type": "input_text", "text": wrapped}],
    }


def listen(name: str, thread: str, sock_path: str | None, parent: int | None) -> int:
    active_wait: list[subprocess.Popen] = []

    def on_term(_sig, _frame):
        for proc in active_wait:
            try:
                proc.terminate()
            except OSError:
                pass
        sys.exit(0)

    signal.signal(signal.SIGTERM, on_term)
    alive = lambda: parent is None or os.path.exists(f"/proc/{parent}")

    sock = sock_path or find_socket(parent)
    warn_at = None

    def waiting_for_codex():
        nonlocal warn_at
        if warn_at is None:
            warn_at = time.monotonic() + min(PAUSE, 10)
        elif time.monotonic() >= warn_at:
            log(f"waiting for Codex to load {thread} on {sock}; check the shared daemon and resume ID")
            warn_at = float("inf")

    while alive() and (not sock or not os.path.exists(sock)):
        waiting_for_codex()
        time.sleep(0.2)
    if not alive():
        return 0

    injected_id = sent_id = None
    warned_ack = False
    pause, again = PAUSE, 0.0
    while alive():
        if sent_id is None:
            proc = subprocess.Popen(
                [CLAW_MAIL, "--json", "wait", name, "--timeout", "15"],
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                text=True,
            )
            active_wait[:] = [proc]
            out, _ = proc.communicate()
            active_wait.clear()
            if proc.returncode == 3:
                continue
            if proc.returncode == 4:
                log(f"superseded by another waiter; pausing {PAUSE}s")
                for _ in range(max(1, PAUSE)):
                    if not alive():
                        return 0
                    time.sleep(1)
                continue
            if proc.returncode != 0:
                time.sleep(3)
                continue
        else:
            for _ in range(4):
                if not alive():
                    return 0
                time.sleep(0.5)
            res = subprocess.run(
                [CLAW_MAIL, "--json", "next", name],
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                text=True,
            )
            if res.returncode != 0:
                continue
            out = res.stdout

        try:
            data = json.loads(out)
        except json.JSONDecodeError:
            time.sleep(2)
            continue
        if data.get("status") != "delivery":
            injected_id = sent_id = None
            continue
        repeat = data.get("id") == sent_id
        if repeat and time.monotonic() < again:
            continue

        rpc = Rpc(sock, thread)
        try:
            st = rpc.open()
            if st == "notLoaded":
                if parent is None:
                    log("conversation closed; stopping")
                    return 0
                waiting_for_codex()
                time.sleep(2)
                continue
            warn_at = None
            if repeat and st != "systemError":
                if st == "idle" and not warned_ack:
                    log(f"waiting for acknowledgement of {sent_id}; later letters will wait")
                    warned_ack = True
                again = time.monotonic() + PAUSE  # being dealt with, or not acknowledged yet
                continue
            deadline = time.monotonic() + 60.0
            while alive() and time.monotonic() < deadline:
                if rpc.status in READY_STATES:
                    quiet = time.monotonic() + 1.0
                    while alive() and rpc.status in READY_STATES and time.monotonic() < quiet:
                        rpc.step(0.25)
                    if rpc.status in READY_STATES:
                        break
                elif rpc.status == "notLoaded":
                    break
                else:
                    rpc.step(1.0)
            if not alive() or rpc.status not in READY_STATES:
                time.sleep(2)
                continue
            # Once Codex has the letter, a refused start only needs another start.
            if data["id"] != injected_id:
                pause = PAUSE
                rpc.call("thread/inject_items", {"threadId": thread, "items": [envelope(name, data)]}, timeout=30.0)
                injected_id = data["id"]
                warned_ack = False
            rpc.call("turn/start", {"threadId": thread, "input": [], "turnTrigger": "claw-mail"}, timeout=30.0)
            sent_id = data["id"]
            # A turn that fails, as without credits, is begun again after 1, 2, 4 ... 60 minutes.
            again, pause = time.monotonic() + pause, min(2 * pause, 3600)
            log(f"{'began again on' if repeat else 'delivered'} {sent_id} from {data.get('from', '?')}")
        except Exception as exc:
            if rpc.status == "unknown":
                waiting_for_codex()
            else:
                log(f"delivery retry: {exc}")
            time.sleep(2)
        finally:
            rpc.close()
    return 0


def spawn_listener(name: str, extra: list[str]) -> int:
    os.makedirs(STATE_DIR, mode=0o700, exist_ok=True)
    stop_listener(name)
    with open(os.path.join(STATE_DIR, f"{name}.log"), "a") as log_f:
        proc = subprocess.Popen(
            [sys.executable, os.path.abspath(__file__), "--listen", name, *extra],
            stdin=subprocess.DEVNULL,
            stdout=log_f,
            stderr=log_f,
            start_new_session=True,
        )
    with open(pid_path(name), "w") as f:
        f.write(f"{proc.pid}\n")
    return proc.pid


def find_resume_uuid(args: list[str]) -> str | None:
    saw_resume = False
    for a in args:
        if a == "--":
            break
        if a == "resume":
            saw_resume = True
        elif saw_resume and UUID_RE.match(a):
            return a
    return None


def main(argv: list[str]) -> int:
    if len(argv) >= 3 and argv[0] == "--listen":
        name, thread = argv[1], argv[2]
        sock = argv[argv.index("--socket") + 1] if "--socket" in argv else None
        parent = int(argv[argv.index("--parent") + 1]) if "--parent" in argv else None
        return listen(name, thread, sock, parent)

    if not argv or argv[0] in ("-h", "--help"):
        print(__doc__.strip(), file=sys.stderr)
        return 2
    name, rest = argv[0], argv[1:]
    if not NAME_RE.match(name):
        fail("agent name must be letters, digits, _, . or -", 2)

    if rest == ["--off"]:
        if not stop_listener(name):
            fail(f"no active listener for {name}")
        print(f"Letters for {name} wait in its inbox now.")
        return 0
    if not CLAW_MAIL:
        fail("claw-mail is not on PATH")

    if not rest:
        thread = os.environ.get("CODEX_THREAD_ID", "")
        if not UUID_RE.match(thread):
            fail(f"run !claw-mail-codex {name} inside Codex, or wrap: claw-mail-codex {name} codex ... resume UUID")
        sock = find_socket(None)
        rpc = Rpc(sock, thread)
        try:
            if not os.path.exists(sock) or rpc.open() == "notLoaded":
                fail("conversation is not on Codex's shared daemon (avoid extra -c flags and reopen)")
        except Exception as exc:
            fail(f"cannot reach Codex's shared daemon ({exc})")
        finally:
            rpc.close()
        spawn_listener(name, [thread, "--socket", sock])
        print(f"Claw-mail letters for {name} now arrive here. Stop: !claw-mail-codex {name} --off")
        return 0

    cmd, args = rest[0], rest[1:]
    if not shutil.which(cmd):
        fail(f"{cmd} is not on PATH")
    thread = find_resume_uuid(args)
    if not thread:
        print(
            f"claw-mail-codex: no resume UUID; run !claw-mail-codex {name} inside Codex once open",
            file=sys.stderr,
        )
        os.execvp(cmd, [cmd, *args])

    child = subprocess.Popen([cmd, *args])
    lpid = spawn_listener(name, [thread, "--parent", str(child.pid)])
    old_int = signal.signal(signal.SIGINT, signal.SIG_IGN)
    try:
        return child.wait()
    finally:
        signal.signal(signal.SIGINT, old_int)
        try:
            os.kill(lpid, signal.SIGTERM)
        except OSError:
            pass
        if read_text(pid_path(name)).strip() == str(lpid):
            try:
                os.unlink(pid_path(name))
            except OSError:
                pass


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
