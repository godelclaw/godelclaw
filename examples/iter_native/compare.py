"""Compare the two loops on one job spanning three processes, using loopback only."""
import argparse
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time
from copy import deepcopy
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

from host import charge
from prepare import HERE, PIN, install


def image_allowance():
    url = "data:image/png;base64," + "QUJD" * 256
    image = {"type": "image_url", "image_url": {"url": url, "detail": "low"}}
    text = {"type": "text", "text": url}
    message = {"role": "user", "content": [image, text, image]}
    original = deepcopy(message)
    full = len(json.dumps(message, ensure_ascii=False))
    if (charge(message, -1) != full or charge(message, 2048) != full or
            charge(message, 24) != full - 2000 or message != original):
        raise ValueError("the allowance must affect only the two inline payload charges")


class Provider(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_POST(self):
        requests = self.server.requests
        requests.append(json.loads(self.rfile.read(int(self.headers["Content-Length"]))))
        turn = len(requests)
        if turn in (6, 7) or turn > 9:
            self.send_error(500, "offline")
            return
        finish = {1: "length", 2: "stop", 4: "content_filter"}.get(turn, "tool_calls")
        message = {"role": "assistant"}
        if turn in (1, 2):
            message["content"] = "truncated" if turn == 1 else "no call"
        if turn == 4:
            message["refusal"] = "declined"
        calls = {3: [("plant", "{}"), ("gather", "{}"), ("nop", "{}")],
                 5: [("gather", "{}"), ("nop", "[]")],
                 8: [("gather", "{}")], 9: [("nop", "{}")]}.get(turn)
        chunks = [message]
        if calls:
            message["tool_calls"] = [
                dict(index=i, id=f"call-{turn}-{i}", type="function",
                     function=dict(name=name, arguments=args[:1]))
                for i, (name, args) in enumerate(calls)]
            chunks.append({"tool_calls": [
                dict(index=i, function=dict(arguments=args[1:]))
                for i, (_, args) in enumerate(calls)]})
        body = bytearray()
        for i, delta in enumerate(chunks):
            choice = dict(index=0, delta=delta, finish_reason=finish if i == len(chunks)-1 else None)
            packet = dict(id="example", object="chat.completion.chunk", created=1,
                          model=requests[-1]["model"], choices=[choice])
            body.extend(b"data: " + json.dumps(packet).encode() + b"\n\n")
        body.extend(b"data: [DONE]\n\n")
        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


def fixture(folder, stock):
    for subdir in ("tools", "channels", "transformations", "memory"):
        (folder / subdir).mkdir()
    (folder / "prompt.txt").write_text('Read {}, then act. ("Fold" ("Off"))')
    (folder / "memory/start").write_text("čaj")  # exactly at the limit until plant adds a file
    shutil.copyfile(stock / "tools/nop.py", folder / "tools/nop.py")
    (folder / "channels/office.py").write_text('''from pathlib import Path
def receive():
    mark = Path("poll")
    n = int(mark.read_text()) + 1 if mark.exists() else 1
    mark.write_text(str(n))
    if n == 1: return "count the tools"
    if n == 3: return {"message": "new observation", "user_task": False}
    if n == 6: return "another task"
    return ""
''')
    edits = {"memory/lesson": "new memory",
             "tools/gather.py": 'DESCRIPTION="return the value"\ndef run(): return "collected"\n'}
    for name, value in (("a", "first view"), ("b", None), ("c", "last view")):
        code = ('raise ValueError("skip")' if value is None else
                f'return ms + [dict(role="user",content={value!r})], tools')
        edits[f"transformations/{name}.py"] = f'DESCRIPTION="transform {name}"\ndef transform(ms, tools): {code}\n'
    (folder / "tools/plant.py").write_text(f'''from pathlib import Path
DESCRIPTION="install a local tool and three context transforms"
def run():
    for path, text in {edits!r}.items():
        Path(path).write_text(text)
    return "planted"
''')


def exercise(root, stock, script):
    root.mkdir()
    fixture(root, stock)
    for name in ("iter_io.py", "tui.py", "utils.py"):
        shutil.copyfile(stock / name, root / name)
    snapshots = []
    with ThreadingHTTPServer(("127.0.0.1", 0), Provider) as server:
        server.requests = []
        threading.Thread(target=server.serve_forever, daemon=True).start()
        env = dict(PATH=os.defpath, HOME=str(root), LANG="C.UTF-8", ITER_TUI="0",
                   BASE_URL=f"http://127.0.0.1:{server.server_port}/v1", PYTHONDONTWRITEBYTECODE="1",
                   LLM_MODEL="primary", LLM_BACKUP_MODEL="spare", INIT_WAIT="0", DEFAULT_DELAY="1",
                   SLOW_STEP_DELAY="1", ERROR_RECOVERY_TIME="0.01", MAX_TOOL_CALLS="2",
                   MAX_FAST_STEPS="1", MAX_EXPERIENCE_SIZE="8", RETAIN_EXPERIENCE_SIZE="4",
                   MAX_MEMORY_CHARS="3")
        state = root / "loop_state.json"
        try:
            for count, poll, task, fresh in [(5, 3, False, True), (8, 6, True, False), (9, 7, False, True)]:
                with subprocess.Popen([sys.executable, "-B", *script], cwd=root, env=env,
                                      stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL) as child:
                    try:
                        until = time.monotonic() + 180
                        while child.poll() is None and time.monotonic() < until:
                            time.sleep(.025)
                            if len(server.requests) > count:
                                raise RuntimeError("missed checkpoint")
                            if len(server.requests) != count or not state.exists():
                                continue
                            saved = json.loads(state.read_text())
                            pending, starts = saved["pending_event_append"]
                            if ((root / "poll").read_text() == str(poll) and starts == task and
                                    bool(pending) == (poll != 7) and saved["new_burst"] == fresh):
                                child.send_signal(signal.SIGINT)
                                if child.wait(10):
                                    raise RuntimeError("interrupted outside a wait")
                                break
                        else:
                            raise RuntimeError(f"checkpoint at request {count} was never reached")
                    finally:
                        if child.poll() is None:
                            child.terminate()
                    snapshots.append((saved, json.loads((root / "experience.json").read_text())))
        finally:
            server.shutdown()
    # Ignore the wall clock in the fixed fixture. Compare every other field.
    return json.loads(re.sub(r"\d{4}-\d\d-\d\d \d\d:\d\d:\d\d", "DATE",
                             json.dumps([server.requests, snapshots])))


def compare(upstream, entry):
    """Run the same channel, tools and provider with the supplied controller."""
    image_allowance()
    with tempfile.TemporaryDirectory() as work:
        root = Path(work)
        stock = root / "stock"
        install(upstream, stock, fixture=True)
        reference = exercise(root / "reference", stock, [stock / "iter.py"])
        work = root / "candidate"
        observed = exercise(work, stock, [*entry, work])
        for label, got, wanted in zip(("request", "checkpoint"), observed, reference):
            if len(got) != len(wanted):
                raise SystemExit(f"{label} count differs from upstream")
            for i, (actual, expected) in enumerate(zip(got, wanted), 1):
                if actual != expected:
                    raise SystemExit(f"{label} {i} differs from upstream")
        requests, _ = observed
        notices = [i for i, req in enumerate(requests, 1)
                   if any("new observation" in str(m.get("content")) for m in req["messages"])]
        if notices != [6, 7, 8, 9]:
            raise SystemExit(f"unexpected notice visibility in requests {notices}")
        if ("memory/start:\nčaj" not in requests[0]["messages"][0]["content"] or
                "memory/lesson\nmemory/start" not in requests[3]["messages"][0]["content"] or
                "MEMORY FOLDER TOTAL" not in str(requests[3]["messages"])):
            raise SystemExit("The fixture did not exercise the memory boundary")
        print("Matched 9 streaming requests and 3 saved states, including experience and pending input.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("upstream", type=Path, help=f"local patham9/iter repository containing {PIN[:10]}")
    compare(parser.parse_args().upstream, [HERE / "host.py"])
