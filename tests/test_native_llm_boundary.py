"""The harness the remaining Python subscription agent test borrows: a fixture
provider, a fresh native ledger, and a guest on the native engine. The
boundary's own claims are native (tests/native_llm_boundary_cases.metta and
tests/native_completion_recovery_cases.metta in the provider suite, and
tests/unit/provider_rejection.metta); this file leaves with its borrower."""
import http.server
from isolated_env import isolated_environ  # noqa: E402
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading
import time
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "src"))
import bridge_text
import native_ledger

# Values the probes print that Python returned (a model answer, a flag). Only
# the PeTTa lane's printing changed; HE has always printed them quoted.
ANSWER_TAGS = ("RESULT", "FIRST", "SECOND", "FINISH", "READY")


class Peer(http.server.BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_POST(self):
        self.server.requests.append((self.path, dict(self.headers), json.loads(
            self.rfile.read(int(self.headers["Content-Length"])))))
        time.sleep(self.server.delay)
        body = json.dumps(self.server.reply).encode()
        self.send_response(self.server.status)
        if getattr(self.server,"retry_after",None) is not None:
            self.send_header("Retry-After",str(self.server.retry_after))
        self.end_headers()
        try:
            self.wfile.write(body)
        except (BrokenPipeError, ConnectionResetError):
            pass


@unittest.skipUnless(os.environ.get("CETTA_BIN"), "set CETTA_BIN to an HTTP-enabled Python build")
class NativeBoundaryTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.directory = Path(self.temporary.name)
        # Iter's data helper imports its upstream SDK, even though this client
        # must never construct or call one. Make that boundary executable.
        modules = self.directory / "fixture_modules"
        modules.mkdir()
        (modules / "openai.py").write_text('class OpenAI:\n'
            '    def __init__(self, *args, **kwargs):\n'
            '        raise AssertionError("native client invoked the Python provider SDK")\n')
        self.peer = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Peer)
        self.peer.requests, self.peer.delay, self.peer.status = [], .35, 200
        self.peer.reply = {"id": "fixture", "choices": [{"message": {
            "role": "assistant", "content": "(nop)"}, "finish_reason": "stop"}],
            "usage": {"prompt_tokens": 10, "completion_tokens": 2}}
        threading.Thread(target=self.peer.serve_forever, daemon=True).start()
        latch = self.directory / "lifecycle.json"
        latch.write_text('{"schema":1,"state":"running"}')
        self.env = {**isolated_environ(), "PYTHONHOME": sys.prefix,
            "LD_LIBRARY_PATH": str(Path(sys.prefix) / "lib"),
            "PYTHONPATH": os.pathsep.join([str(modules), str(ROOT / "src"), str(ROOT / "modes"), str(ROOT / "modes/iter")]),
            "METTACLAW_ACTIVE_ENGINE": "cetta", "METTACLAW_ENGINE": "cetta",
            "METTACLAW_ENGINE_STATE_PATH": str(self.directory / "engine"),
            "METTACLAW_LOOP_MODE_PATH": str(self.directory / "loop-mode.json"),
            "METTACLAW_ACTIVE_LOOP_MODE": "godelclaw", "METTACLAW_LLM_POLICY": "managed",
            "METTACLAW_MODEL_COMMENTARY": "0", "METTACLAW_LLM_STREAM": "0",
            "METTACLAW_LLM_POLICY_PATH": "", "METTACLAW_STRATEGY_PATH": str(self.directory / "strategy"),
            "METTACLAW_COGNITIVE_HEALTH_PATH": str(self.directory / "health.json"),
            "METTACLAW_ANTHROPIC_USAGE_PATH": str(self.directory / "anthropic-usage.json"),
            "METTACLAW_RECYCLE_REQUEST_PATH": str(self.directory / "recycle"),
            "METTACLAW_LIFECYCLE_PATH": str(latch), "SYNTHETIC_MODEL": "fixture-model",
            "METTACLAW_MODEL_STATE_PATH": str(self.directory / "model"),
            "SYNTHETIC_BASE_URL": f"http://127.0.0.1:{self.peer.server_port}/v1",
            "SYNTHETIC_API_KEY": "fixture-secret", "SYNTHETIC_EMPTY_BACKOFF": "0"}
        self.env.pop("METTACLAW_MODE_RUNTIME", None)
        # Other suites borrow this setUp; call through the class so they need no method of their own.
        NativeBoundaryTests.fresh_ledger(self, "ledger")

    def tearDown(self):
        self.peer.shutdown()
        self.peer.server_close()

    def fresh_ledger(self, name):
        """A ledger server on a fresh store for the guests that follow; the previous one stops."""
        previous = getattr(self, "ledger_server", None)
        if previous is not None:
            previous.stop()
        self.socket = native_ledger.start(self, self.directory / name)
        self.env["METTACLAW_INPUT_LEDGER_SOCKET"] = self.socket
        return self.socket

    def records(self, kind):
        return native_ledger.llm_records(kind, self.socket)

    def column(self, kind, *names, order=None):
        rows = self.records(kind)
        if order is not None:
            rows = sorted(rows, key=lambda row: row[order])
        return [tuple(row[name] for name in names) for row in rows]

    def events(self, event=None):
        return [row for row in native_ledger.llm_events(socket=self.socket)
                if event is None or row["event"] == event]

    def run_guest(self, forms, lang="petta", timeout=20):
        entry = self.directory / "probe.metta"
        entry.write_text(forms)
        result = subprocess.run([os.environ["CETTA_BIN"], "--lang", lang,
            "--import-mode", "ancestor-walk", "--quiet", str(entry)],
            cwd=ROOT, env=self.env, capture_output=True, text=True, timeout=timeout)
        self.assertEqual(result.returncode, 0, result.stderr[-2000:])
        self.assertNotIn("fixture-secret", result.stdout + result.stderr)
        self.last_stderr = result.stderr
        return bridge_text.bare(result.stdout, ANSWER_TAGS) if lang == "petta" else result.stdout
