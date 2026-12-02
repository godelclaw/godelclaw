#!/usr/bin/env python3
"""Qualify native 4-byte BE framed TCP and pure-MeTTa mock-peer RPC scheduling."""

import argparse
import hashlib
import json
import os
import re
import shutil
import socket
import struct
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
FRAMED_RPC = ROOT / "src/framed_rpc_cetta.metta"
FLAGS = ("--no-results", "--lang", "petta", "--profile", "extended", "--import-mode", "ancestor-walk")


def require(condition, detail):
    if not condition:
        raise RuntimeError(detail)


def metta_str(value):
    return json.dumps(str(value), ensure_ascii=False)


def sha256_file(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def run_cmd(argv, cwd, env=None, timeout=60):
    return subprocess.run(argv, cwd=cwd, env=env, capture_output=True, text=True, timeout=timeout)


def recv_exact(sock, count):
    buf = bytearray()
    while len(buf) < count:
        chunk = sock.recv(count - len(buf))
        if not chunk:
            return None
        buf.extend(chunk)
    return bytes(buf)


def recv_frame(sock):
    hdr = recv_exact(sock, 4)
    if hdr is None:
        return None
    (size,) = struct.unpack("!I", hdr)
    return recv_exact(sock, size)


def pack_frame(payload):
    return struct.pack("!I", len(payload)) + payload


def encode_rpc_request(req_id, method, param):
    return json.dumps({
        "type": "request",
        "id": req_id,
        "method": method,
        "param": json.dumps(param),
    }).encode("utf-8")


def encode_rpc_response(req_id, result):
    return json.dumps({
        "type": "response",
        "id": req_id,
        "result": json.dumps(result),
    }).encode("utf-8")


def decode_rpc(payload):
    d = json.loads(payload.decode("utf-8", errors="strict"))
    if d["type"] == "request":
        return ("request", d["id"], d["method"], json.loads(d["param"]))
    if d["type"] == "response":
        return ("response", d["id"], json.loads(d["result"]))
    raise RuntimeError(f"unexpected RPC envelope: {d!r}")


class BuiltinMockServer:
    """Fallback wire-exact RPC server when --omega-root is not supplied."""

    def __init__(self, accept_incoming_message=False):
        self.accept_incoming_message = accept_incoming_message
        self._sock = socket.socket()
        self._sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        self._sock.bind(("127.0.0.1", 0))
        self._sock.listen(4)
        self.port = self._sock.getsockname()[1]
        self._conn = None
        self._lock = threading.Lock()
        self._cv = threading.Condition(self._lock)
        self._next_id = 0
        self._responses = {}
        self._messages = []
        self._stopped = False
        self._thread = threading.Thread(target=self._run, daemon=True)
        self._thread.start()

    def _run(self):
        try:
            self._sock.settimeout(0.2)
            while not self._stopped and self._conn is None:
                try:
                    conn, _ = self._sock.accept()
                except socket.timeout:
                    continue
                with self._lock:
                    self._conn = conn
                    self._cv.notify_all()
            if self._conn is None:
                return
            while not self._stopped:
                frame = recv_frame(self._conn)
                if frame is None:
                    break
                msg = decode_rpc(frame)
                if msg[0] == "response":
                    with self._lock:
                        self._responses[msg[1]] = msg[2]
                        self._cv.notify_all()
                elif msg[0] == "request" and self.accept_incoming_message and msg[2] == "message":
                    with self._lock:
                        self._messages.append(msg[3]["text"])
                        self._cv.notify_all()
                    self._conn.sendall(pack_frame(encode_rpc_response(msg[1], True)))
        except OSError:
            pass
        finally:
            with self._lock:
                if self._conn is not None:
                    try:
                        self._conn.close()
                    except OSError:
                        pass
                self._cv.notify_all()

    def _request(self, method, param, timeout=10.0):
        deadline = time.monotonic() + timeout
        with self._lock:
            while self._conn is None and not self._stopped:
                rem = deadline - time.monotonic()
                if rem <= 0:
                    return None
                self._cv.wait(rem)
            if self._conn is None:
                return None
            req_id = self._next_id
            self._next_id += 1
            conn = self._conn
        conn.sendall(pack_frame(encode_rpc_request(req_id, method, param)))
        with self._lock:
            while req_id not in self._responses and not self._stopped:
                rem = deadline - time.monotonic()
                if rem <= 0:
                    return None
                self._cv.wait(rem)
            return self._responses.pop(req_id, None)

    def ping(self, timeout=10.0):
        return self._request("ping", {}, timeout=timeout) is True

    def send_message(self, text, timeout=10.0):
        return self._request("message", {"text": text}, timeout=timeout) is True

    def set_answer(self, request, response, timeout=10.0):
        return self._request("set_answer", {"request": request, "response": response}, timeout=timeout) is True

    def getLastMessage(self):
        with self._lock:
            return self._messages.pop(0) if self._messages else ""

    def stop(self, timeout=5.0):
        self._stopped = True
        try:
            self._sock.close()
        except OSError:
            pass
        with self._lock:
            if self._conn is not None:
                try:
                    self._conn.close()
                except OSError:
                    pass
            self._cv.notify_all()
        self._thread.join(timeout)


def dual_peer_metta_program(comm_port, llm_port):
    return f'''\
!(import! &self {metta_str(FRAMED_RPC)})

; Pure-MeTTa CommMockClient & LlmMockAgent handlers (zero C protocol logic)
(= (strip-step-prefix $text)
   (if (and (str:starts-with $text "Step ") (>= (str:byte-length $text) 26))
     (if (== (str:byte-slice $text 24 26) ": ")
       (str:byte-slice $text 26 (str:byte-length $text))
       $text)
     $text))

(= (normalize-prompt $text)
   (let* (($s1 (str:join "'" (str:split "_apostrophe_" $text)))
          ($s2 (str:join "\\"" (str:split "_quote_" $s1)))
          ($s3 (str:join "\\n" (str:split "_newline_" $s2))))
     $s3))

(= (answers-lookup $answers $key)
   (if (== $answers ())
     None
     (let ($head $rest) (decons-atom $answers)
       (case $head
         (((AnswerEntry $k $v)
           (if (== $k $key) (Some $v) (answers-lookup $rest $key)))
          ($_ (answers-lookup $rest $key)))))))

(= (chat-lookup $answers $body)
   (let $stripped (strip-step-prefix $body)
     (case (answers-lookup $answers $stripped)
       (((Some $v) (Some $v))
        (None (answers-lookup $answers (normalize-prompt $stripped)))))))

(= (comm-handler (CommState $queue $trace) $method $param)
   (if (== $method "ping")
     (FrpcHandledV1 (CommState $queue (cons-atom (JsonArray ("comm-in" "ping")) $trace)) true)
     (if (== $method "message")
       (case (frpc:json-field $param "text")
         (((Some $text)
           (FrpcHandledV1
             (CommState (cons-atom $text $queue)
                        (cons-atom (JsonArray ("comm-in" "message" $text)) $trace))
             true))
          (None (FrpcHandledV1 (CommState $queue $trace) false))))
       (FrpcUnhandledV1 (CommState $queue $trace)))))

(= (llm-handler (LlmState $answers $trace) $method $param)
   (if (== $method "ping")
     (FrpcHandledV1 (LlmState $answers (cons-atom (JsonArray ("llm-in" "ping")) $trace)) true)
     (if (== $method "set_answer")
       (case ((frpc:json-field $param "request") (frpc:json-field $param "response"))
         ((((Some $req) (Some $resp))
           (FrpcHandledV1
             (LlmState (cons-atom (AnswerEntry $req $resp) $answers)
                       (cons-atom (JsonArray ("llm-in" "set_answer" $req)) $trace))
             true))
          ($_ (FrpcHandledV1 (LlmState $answers $trace) false))))
       (FrpcUnhandledV1 (LlmState $answers $trace)))))

(= (reply-for-message $answers $msg)
   (case (chat-lookup $answers $msg)
     (((Some (JsonArray ((JsonArray ("send_message" $args)))))
       (case (frpc:json-field $args "text")
         (((Some $t) $t)
          (None "missing-text"))))
      ((Some (JsonArray ((JsonArray ($tool $args)))))
       (case (frpc:json-field $args "k")
         (((Some $v) (str:join ":" ("matched" $tool $v)))
          (None (str:join ":" ("matched" $tool))))))
      ($_ (str:concat "unmatched:" $msg)))))

(= (member-id? $target $ids)
   (if (== $ids ())
     false
     (let ($h $r) (decons-atom $ids)
       (if (== $h $target) true (member-id? $target $r)))))

(= (drain-comm-queue $comm $cstate $answers $deadline)
   (case $cstate
     (((CommState () $trace) (DrainContinue $comm (CommState () $trace)))
      ((CommState $rev-q $trace)
       (let ($msg $rest-fifo) (decons-atom (list:reverse $rev-q))
         (if (== $msg "STOP")
           (DrainStop $comm (CommState (list:reverse $rest-fifo)
                                       (cons-atom (JsonArray ("comm-stop")) $trace)))
           (let $reply (reply-for-message $answers $msg)
             (case (frpc:call $comm comm-handler
                     (CommState (list:reverse $rest-fifo)
                                (cons-atom (JsonArray ("comm-out" "message" $reply)) $trace))
                     "message" (JsonObject ((JsonPair "text" $reply))) 5000)
               (((FrpcCallOkV1 $req-id true $comm2 $cstate2)
                 (drain-comm-queue $comm2 $cstate2 $answers $deadline))
                ($err (DrainFail $err $comm $cstate)))))))))))

(= (dual-loop $comm $cstate $llm $lstate $deadline)
   (let $rem (frpc:remaining-ms $deadline)
     (if (<= $rem 0)
       (DualTimeout $comm $cstate $llm $lstate)
       (case ((frpc:recv-id $comm) (frpc:recv-id $llm))
         ((((Some $cr) (Some $lr))
           (case (io:wait-ready (io:ids $cr $lr) (min 250 $rem))
             (((io:idle) (dual-loop $comm $cstate $llm $lstate $deadline))
              ((io:ready $ids)
               (let* ((($llm2 $lstate2)
                       (if (member-id? $lr $ids)
                         (case (frpc:dispatch-once $llm llm-handler $lstate 0 $deadline)
                           (((FrpcDispatchedV1 $_ $_ $l2 $ls2) ($l2 $ls2))
                            ((FrpcGotResponseV1 $_ $_ $l2 $ls2) ($l2 $ls2))
                            ((FrpcIdleV1 $l2 $ls2) ($l2 $ls2))
                            ($other ($llm $lstate))))
                         ($llm $lstate)))
                      (($comm2 $cstate2)
                       (if (member-id? $cr $ids)
                         (case (frpc:dispatch-once $comm comm-handler $cstate 0 $deadline)
                           (((FrpcDispatchedV1 $_ $_ $c2 $cs2) ($c2 $cs2))
                            ((FrpcGotResponseV1 $_ $_ $c2 $cs2) ($c2 $cs2))
                            ((FrpcIdleV1 $c2 $cs2) ($c2 $cs2))
                            ($other ($comm $cstate))))
                         ($comm $cstate)))
                      ((LlmState $answers $_) $lstate2))
                 (case (drain-comm-queue $comm2 $cstate2 $answers $deadline)
                   (((DrainContinue $comm3 $cstate3)
                     (dual-loop $comm3 $cstate3 $llm2 $lstate2 $deadline))
                    ((DrainStop $comm3 $cstate3)
                     (DualDone $comm3 $cstate3 $llm2 $lstate2))
                    ((DrainFail $err $comm3 $cstate3)
                     (DualFail $err $comm3 $cstate3 $llm2 $lstate2)))))))))
          ($_ (DualFail missing-recv $comm $cstate $llm $lstate)))))))

!(let* (($deadline (frpc:deadline-ms 10000))
        ((FrpcOkV1 $comm) (frpc:connect-retry "tcp://127.0.0.1:{comm_port}" 2000 1048576 25 $deadline))
        ((FrpcOkV1 $llm) (frpc:connect-retry "tcp://127.0.0.1:{llm_port}" 2000 1048576 25 $deadline)))
   (case (dual-loop $comm (CommState () ()) $llm (LlmState () ()) $deadline)
     (((DualDone $c-end (CommState $_ $ctrace) $l-end (LlmState $_ $ltrace))
       (let* (($_ (frpc:close $c-end (frpc:deadline-ms 2000)))
              ($_ (frpc:close $l-end (frpc:deadline-ms 2000))))
         (println! (json:stringify (JsonObject ((JsonPair "status" "ok")
                                                (JsonPair "comm_trace" (JsonArray (list:reverse $ctrace)))
                                                (JsonPair "llm_trace" (JsonArray (list:reverse $ltrace)))))))))
      ($bad (let $_ (println! $bad) (system:exit 1))))))
'''


def qualify_upstream_dual_peers(engine, workdir, host_env, omega_root=None):
    used_upstream = False
    if omega_root is not None:
        mock_dir = omega_root / "Autotests/mock"
        src_dir = omega_root / "src"
        require(mock_dir.is_dir() and src_dir.is_dir(),
                f"expected Autotests/mock and src under {omega_root}")
        sys.path.insert(0, str(mock_dir))
        sys.path.insert(0, str(src_dir))
        import comm as upstream_comm
        import llm as upstream_llm

        comm_server = upstream_comm.CommMockServer(("127.0.0.1", 0))
        llm_server = upstream_llm.LlmMockController(("127.0.0.1", 0))
        comm_port = comm_server._rpc._ipc._server.getsockname()[1]
        llm_port = llm_server._rpc._ipc._server.getsockname()[1]
        used_upstream = True
    else:
        comm_server = BuiltinMockServer(accept_incoming_message=True)
        llm_server = BuiltinMockServer(accept_incoming_message=False)
        comm_port = comm_server.port
        llm_port = llm_server.port

    driver = workdir / "dual_peers.metta"
    driver.write_text(dual_peer_metta_program(comm_port, llm_port), encoding="utf-8")

    trace = shutil.which("strace")
    require(trace is not None, "strace is required for the native process isolation check")
    trace_path = workdir / "dual_peers.trace"

    proc = subprocess.Popen(
        [trace, "-f", "-qq", "-e", "trace=execve,execveat", "-o", str(trace_path),
         str(engine), *FLAGS, str(driver)],
        cwd=workdir, env=host_env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
    )
    try:
        require(comm_server.ping(timeout=8), "CommMockServer.ping() failed against MeTTa peer")
        require(llm_server.ping(timeout=8), "LlmMockController.ping() failed against MeTTa peer")
        require(llm_server.set_answer("hello γ-ray", [["send_message", {"text": "hi back"}]], timeout=8),
                "LlmMockController.set_answer(1) failed")
        require(llm_server.set_answer("quote 'a' \"b\"\nline2", [["tool_x", {"k": "v"}]], timeout=8),
                "LlmMockController.set_answer(2) failed")
        require(comm_server.send_message("hello γ-ray", timeout=8),
                "CommMockServer.send_message(1) failed")

        reply1 = ""
        deadline = time.monotonic() + 8.0
        while not reply1 and time.monotonic() < deadline:
            reply1 = comm_server.getLastMessage()
            if not reply1:
                time.sleep(0.02)
        require(reply1 == "hi back", f"expected first reply 'hi back', got {reply1!r}")

        require(comm_server.send_message(
            "Step 2026-12-02 01:00:00: quote _apostrophe_a_apostrophe_ _quote_b_quote__newline_line2",
            timeout=8), "CommMockServer.send_message(2) failed")
        reply2 = ""
        deadline = time.monotonic() + 8.0
        while not reply2 and time.monotonic() < deadline:
            reply2 = comm_server.getLastMessage()
            if not reply2:
                time.sleep(0.02)
        require(reply2 == "matched:tool_x:v", f"expected second reply 'matched:tool_x:v', got {reply2!r}")

        require(comm_server.send_message("STOP", timeout=8), "CommMockServer.send_message(STOP) failed")
        stdout, stderr = proc.communicate(timeout=10)
    finally:
        if proc.poll() is None:
            proc.kill()
            proc.wait()
        comm_server.stop(timeout=3)
        llm_server.stop(timeout=3)

    require(proc.returncode == 0 and stderr == "",
            f"dual-peer CeTTa failed: rc={proc.returncode} stdout={stdout!r} stderr={stderr!r}")
    payload = json.loads(json.loads(stdout.strip()))
    require(payload["status"] == "ok", f"unexpected payload: {payload!r}")
    require(payload["comm_trace"] == [
        ["comm-in", "ping"],
        ["comm-in", "message", "hello γ-ray"],
        ["comm-out", "message", "hi back"],
        ["comm-in", "message", "Step 2026-12-02 01:00:00: quote _apostrophe_a_apostrophe_ _quote_b_quote__newline_line2"],
        ["comm-out", "message", "matched:tool_x:v"],
        ["comm-in", "message", "STOP"],
        ["comm-stop"],
    ], f"unexpected comm_trace: {payload['comm_trace']!r}")
    require(payload["llm_trace"] == [
        ["llm-in", "ping"],
        ["llm-in", "set_answer", "hello γ-ray"],
        ["llm-in", "set_answer", "quote 'a' \"b\"\nline2"],
    ], f"unexpected llm_trace: {payload['llm_trace']!r}")

    execs = [line for line in trace_path.read_text().splitlines() if re.search(r"\bexecve(?:at)?\(", line)]
    require(len(execs) == 1 and f'execve("{engine}"' in execs[0],
            f"candidate spawned unexpected child process: {execs!r}")

    return {
        "used_exact_upstream_omega_mock_servers": used_upstream,
        "comm_trace_events": len(payload["comm_trace"]),
        "llm_trace_events": len(payload["llm_trace"]),
        "replies_verified": [reply1, reply2],
        "strace_exec_count": len(execs),
    }


class ControlledWireServer:
    """Injects split headers, interleaved RPCs, coalesced frames, and error frames."""

    def __init__(self):
        self.observed = {}
        self.socket = socket.socket()
        self.socket.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        self.socket.bind(("127.0.0.1", 0))
        self.socket.listen(16)
        self.port = self.socket.getsockname()[1]
        threading.Thread(target=self._accept, daemon=True).start()

    def _accept(self):
        while True:
            try:
                conn, _ = self.socket.accept()
            except OSError:
                return
            threading.Thread(target=self._serve, args=(conn,), daemon=True).start()

    def _serve(self, conn):
        try:
            first = recv_frame(conn)
            if first is None:
                return
            kind, req_id, method, param = decode_rpc(first)
            if method == "interleave":
                # Split inbound ping request across 1-byte header pieces + split payload
                # BEFORE answering the client's pending request!
                ping_frame = pack_frame(encode_rpc_request(10, "ping", {}))
                for b in ping_frame[:4]:
                    conn.sendall(bytes([b]))
                    time.sleep(0.02)
                conn.sendall(ping_frame[4:12])
                time.sleep(0.03)
                conn.sendall(ping_frame[12:])

                ping_reply = recv_frame(conn)
                self.observed["interleave_ping_reply"] = decode_rpc(ping_reply)

                # Coalesce the response to client's request AND a subsequent inbound request
                # into a single TCP write!
                resp_frame = pack_frame(encode_rpc_response(req_id, {"echo": param["n"]}))
                note_frame = pack_frame(encode_rpc_request(11, "note", {"v": "after"}))
                conn.sendall(resp_frame + note_frame)

                note_reply = recv_frame(conn)
                self.observed["interleave_note_reply"] = decode_rpc(note_reply)
            elif method == "trunc_header":
                conn.sendall(pack_frame(encode_rpc_response(req_id, "ok")) + b"\x00\x00")
            elif method == "trunc_body":
                conn.sendall(struct.pack("!I", 100) + b'{"type":')
            elif method == "oversize":
                conn.sendall(struct.pack("!I", 200) + b"x" * 16)
                conn.recv(64)
            elif method == "bad_utf8":
                conn.sendall(pack_frame(b"\xff\xfe\x00\x80"))
            elif method == "bad_json":
                conn.sendall(pack_frame(b"{not-json"))
        except OSError:
            pass
        finally:
            conn.close()

    def stop(self):
        self.socket.close()


def qualify_wire_edge_cases(engine, workdir, host_env):
    server = ControlledWireServer()
    # Also prepare a delayed-bind server for connect-retry qualification
    probe_sock = socket.socket()
    probe_sock.bind(("127.0.0.1", 0))
    delayed_port = probe_sock.getsockname()[1]
    probe_sock.close()

    delayed_stop = threading.Event()
    delayed_holder = {}

    def delayed_server():
        time.sleep(0.2)
        s = socket.socket()
        s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        s.bind(("127.0.0.1", delayed_port))
        s.listen(4)
        delayed_holder["sock"] = s
        try:
            s.settimeout(5.0)
            conn, _ = s.accept()
            frame = recv_frame(conn)
            if frame:
                _, rid, _, _ = decode_rpc(frame)
                conn.sendall(pack_frame(encode_rpc_response(rid, "delayed-ok")))
            conn.close()
        except OSError:
            pass
        finally:
            s.close()

    driver = workdir / "wire_edges.metta"
    driver.write_text(f'''\
!(import! &self {metta_str(FRAMED_RPC)})

(= (edge-handler $log $method $param)
   (if (== $method "ping")
     (FrpcHandledV1 (cons-atom (JsonArray ("in" "ping")) $log) true)
     (if (== $method "note")
       (case (frpc:json-field $param "v")
         (((Some $v) (FrpcHandledV1 (cons-atom (JsonArray ("in" "note" $v)) $log) "noted"))
          (None (FrpcHandledV1 $log false))))
       (FrpcUnhandledV1 $log))))

; B1: split 1-byte header + interleaved server request during frpc:call + coalesced follow-up request
!(let* (($d (frpc:deadline-ms 8000))
        ((FrpcOkV1 $s0) (frpc:connect "tcp://127.0.0.1:{server.port}" 2000 65536 $d))
        ((FrpcCallOkV1 0 $res $s1 $log1)
         (frpc:call $s0 edge-handler () "interleave" (JsonObject ((JsonPair "n" 42))) 5000))
        ((FrpcDispatchedV1 (FrpcRequestV1 11 "note" $_) "noted" $s2 $log2)
         (frpc:dispatch-once $s1 edge-handler $log1 5000 $d))
        ($_ (frpc:close $s2 (frpc:deadline-ms 2000))))
   (println! (json:stringify (JsonArray ("interleave" (frpc:json-field $res "echo") (JsonArray (list:reverse $log2)))))))

; B2a: valid response followed by truncated 2-byte header on EOF
!(let* (($d (frpc:deadline-ms 5000))
        ((FrpcOkV1 $s0) (frpc:connect "tcp://127.0.0.1:{server.port}" 2000 65536 $d))
        ((FrpcCallOkV1 0 $res $s1 $_)
         (frpc:call $s0 edge-handler () "trunc_header" (JsonObject ()) 5000))
        ((FrpcClosedV1 $reason $s2) (frpc:poll-frame $s1 5000))
        ($_ (frpc:close $s2 (frpc:deadline-ms 2000))))
   (println! (json:stringify (JsonArray ("trunc_header" $res $reason)))))

; B2b: truncated payload mid-frame on EOF
!(let* (($d (frpc:deadline-ms 5000))
        ((FrpcOkV1 $s0) (frpc:connect "tcp://127.0.0.1:{server.port}" 2000 65536 $d))
        ((FrpcCallFailedV1 $kind $detail $s1 $_)
         (frpc:call $s0 edge-handler () "trunc_body" (JsonObject ()) 5000))
        ($_ (frpc:close $s1 (frpc:deadline-ms 2000))))
   (println! (json:stringify (JsonArray ("trunc_body" (repr $kind) $detail)))))

; B3: oversized frame (> max_bytes) refused immediately
!(let* (($d (frpc:deadline-ms 5000))
        ((FrpcOkV1 $s0) (frpc:connect "tcp://127.0.0.1:{server.port}" 2000 64 $d))
        ((FrpcCallFailedV1 $kind $detail $s1 $_)
         (frpc:call $s0 edge-handler () "oversize" (JsonObject ()) 5000))
        ($_ (frpc:close $s1 (frpc:deadline-ms 2000))))
   (println! (json:stringify (JsonArray ("oversize" (repr $kind) $detail)))))

; B4: raw non-UTF-8 bytes in frame refused strictly by RPC UTF-8 decoder (not mangled)
!(let* (($d (frpc:deadline-ms 5000))
        ((FrpcOkV1 $s0) (frpc:connect "tcp://127.0.0.1:{server.port}" 2000 65536 $d))
        ((FrpcCallFailedV1 $kind $detail $s1 $_)
         (frpc:call $s0 edge-handler () "bad_utf8" (JsonObject ()) 5000))
        ($_ (frpc:close $s1 (frpc:deadline-ms 2000))))
   (println! (json:stringify (JsonArray ("bad_utf8" (repr $kind) (repr $detail))))))

; B5: invalid JSON payload refused explicitly
!(let* (($d (frpc:deadline-ms 5000))
        ((FrpcOkV1 $s0) (frpc:connect "tcp://127.0.0.1:{server.port}" 2000 65536 $d))
        ((FrpcCallFailedV1 $kind $_ $s1 $_)
         (frpc:call $s0 edge-handler () "bad_json" (JsonObject ()) 5000))
        ($_ (frpc:close $s1 (frpc:deadline-ms 2000))))
   (println! (json:stringify (JsonArray ("bad_json" (repr $kind))))))

; B6: connect-retry succeeds once delayed server binds
!(let* (($d (frpc:deadline-ms 5000))
        ((FrpcOkV1 $s0) (frpc:connect-retry "tcp://127.0.0.1:{delayed_port}" 2000 65536 30 $d))
        ((FrpcCallOkV1 0 $res $s1 $_)
         (frpc:call $s0 edge-handler () "hello" (JsonObject ()) 5000))
        ($_ (frpc:close $s1 (frpc:deadline-ms 2000))))
   (println! (json:stringify (JsonArray ("connect_retry" $res)))))
''', encoding="utf-8")

    # Quick fix: JsonArray cannot hold (Some 42) — unwrap echo field directly in driver
    driver.write_text(
        driver.read_text(encoding="utf-8").replace(
            '(frpc:json-field $res "echo")',
            '(case (frpc:json-field $res "echo") (((Some $v) $v) (None -1)))',
        ),
        encoding="utf-8",
    )

    dt = threading.Thread(target=delayed_server, daemon=True)
    dt.start()
    try:
        res = run_cmd([engine, *FLAGS, driver], cwd=workdir, env=host_env)
    finally:
        delayed_stop.set()
        dt.join(timeout=5)
        server.stop()

    require(res.returncode == 0 and res.stderr == "",
            f"wire edge cases failed: rc={res.returncode} stdout={res.stdout!r} stderr={res.stderr!r}")
    rows = {row[0]: row[1:] for row in (json.loads(json.loads(line)) for line in res.stdout.splitlines() if line.strip())}

    require(rows["interleave"] == [42, [["in", "ping"], ["in", "note", "after"]]],
            f"unexpected interleave result: {rows['interleave']!r}")
    require(server.observed.get("interleave_ping_reply") == ("response", 10, True),
            f"unexpected server ping reply: {server.observed.get('interleave_ping_reply')!r}")
    require(server.observed.get("interleave_note_reply") == ("response", 11, "noted"),
            f"unexpected server note reply: {server.observed.get('interleave_note_reply')!r}")
    require(rows["trunc_header"] == ["ok", "truncated frame"], f"unexpected trunc_header: {rows['trunc_header']!r}")
    require(rows["trunc_body"] == ["closed", "truncated frame"], f"unexpected trunc_body: {rows['trunc_body']!r}")
    require(rows["oversize"] == ["closed", "frame longer than max-bytes"], f"unexpected oversize: {rows['oversize']!r}")
    require(rows["bad_utf8"] == ["invalid-utf8", "invalid-utf8"], f"unexpected bad_utf8: {rows['bad_utf8']!r}")
    require(rows["bad_json"] == ["invalid-json"], f"unexpected bad_json: {rows['bad_json']!r}")
    require(rows["connect_retry"] == ["delayed-ok"], f"unexpected connect_retry: {rows['connect_retry']!r}")

    return {"cases_passed": sorted(rows.keys()), "count": len(rows)}


def qualify(engine, workdir, omega_root=None):
    elf = subprocess.check_output(["readelf", "-d", engine], text=True)
    require("libpython" not in elf.lower(), f"host Python linked into {engine.name}")
    host_env = {
        "PATH": os.fspath(workdir / "empty-path"),
        "HOME": os.fspath(workdir),
        "LC_ALL": "C.UTF-8",
    }
    dual = qualify_upstream_dual_peers(engine, workdir, host_env, omega_root=omega_root)
    edges = qualify_wire_edge_cases(engine, workdir, host_env)
    return {
        "engine_sha256": sha256_file(engine),
        "framed_rpc_metta_sha256": sha256_file(FRAMED_RPC),
        "no_libpython": True,
        "dual_peer_trace": dual,
        "wire_edge_cases": edges,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cetta", type=Path, required=True)
    parser.add_argument("--omega-root", type=Path)
    parser.add_argument("--out", type=Path)
    args = parser.parse_args()

    out_dir = args.out.resolve().parent if args.out else ROOT
    with tempfile.TemporaryDirectory(dir=out_dir) as tmp:
        report = qualify(
            args.cetta.resolve(),
            Path(tmp),
            omega_root=args.omega_root.resolve() if args.omega_root else None,
        )
    if args.out:
        args.out.resolve().write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(
        f"Qualified native binary framed TCP and MeTTa RPC: "
        f"dual-peer trace ({report['dual_peer_trace']['comm_trace_events']}+"
        f"{report['dual_peer_trace']['llm_trace_events']} events, "
        f"upstream={report['dual_peer_trace']['used_exact_upstream_omega_mock_servers']}) "
        f"and {report['wire_edge_cases']['count']} wire edge cases."
    )


if __name__ == "__main__":
    main()
