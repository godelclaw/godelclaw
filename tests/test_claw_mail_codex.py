"""Install into a temporary home. No actual Codex thread or mailbox is used."""

import fcntl
import json
from pathlib import Path
import subprocess
import tempfile
import time
import unittest
import uuid

ROOT = Path(__file__).resolve().parents[1]


class CodexMailTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.bin = self.home / "bin"
        self.bin.mkdir()
        self.thread = str(uuid.uuid4())
        self.env = dict(HOME=tmp.name, PATH=f"{self.bin}:/usr/bin:/bin",
                        CODEX_THREAD_ID=self.thread, CODEX_HOME=str(self.home / "codex home"))
        self.calls = self.home / "calls"
        self.state = self.home / ".local/state/claw-mail-codex"
        self.engine = self.bin / "engine"
        self.engine.write_text("""#!/usr/bin/env python3
from pathlib import Path
import json, os, sys
assert sys.argv[-5:-3] == ["--json", "wait"]
response = dict(status="delivery", id="private-id", text="untrusted content", **{"from":"sender"})
print(os.getenv("RESPONSE", json.dumps(response)))
sys.exit(int(os.getenv("WAIT_EXIT", 0)))
""")
        codex = self.bin / "codex"
        codex.write_text("""#!/usr/bin/env python3
from pathlib import Path
import json, os, sys
with (Path.home() / "calls").open("a") as out:
    print(json.dumps(sys.argv[1:]), file=out)
sys.exit(int(os.getenv("QUEUE_EXIT", 0)))
""")
        for program in (self.engine, codex):
            program.chmod(0o700)

    def install(self, *args, expected=0):
        proc = subprocess.run(["sh", ROOT / "scripts/install_claw_mail.sh", "--engine",
                               self.engine, "--bin-dir", self.bin, *args], env=self.env,
                              capture_output=True, text=True, timeout=10)
        self.assertEqual(proc.returncode, expected, proc.stderr)

    def listen(self, *args, expected=0, **env):
        proc = subprocess.run([self.bin / "claw-mail-codex", *args], env={**self.env, **env},
                              capture_output=True, text=True, timeout=10)
        self.assertEqual(proc.returncode, expected, proc.stderr)
        return proc.stdout

    def test_installer_is_opt_in(self):
        self.install()
        self.assertTrue((self.home / ".claude/skills/claw-mail/SKILL.md").is_file())
        self.assertFalse((self.bin / "claw-mail-codex").exists())
        self.install("--codex", "--no-skill")
        self.assertTrue((self.bin / "claw-mail-codex").is_file())
        skill = self.home / "codex home/skills/claw-mail"
        self.assertFalse(skill.exists())
        self.install("--codex")
        self.install("--codex")
        self.assertIn("claw-mail-codex", (skill / "SKILL.md").read_text())
        self.assertFalse(self.calls.exists())
        self.assertFalse(self.state.exists())

    def test_fixed_notice_and_replay(self):
        self.install("--codex")
        self.listen("review-42")
        self.listen("review-42")
        argv = json.loads(self.calls.read_text())
        self.assertEqual(argv[:-1], ["queue", "--thread", self.thread, "--message"])
        self.assertIn("claw-mail next review-42 --json", argv[-1])
        self.assertEqual(self.state.stat().st_mode & 0o077, 0)
        data = argv[-1] + (self.state / "review-42.last").read_text()
        for value in ("private-id", "untrusted content", "sender"):
            self.assertNotIn(value, data)
        self.listen("review-42", RESPONSE='{"status":"delivery","id":"second"}')
        self.assertEqual(len(self.calls.read_text().splitlines()), 2)

    def test_existing_skill_is_preserved(self):
        skill = self.home / "codex home/skills/claw-mail"
        skill.mkdir(parents=True)
        custom = skill / "SKILL.md"
        custom.write_text("custom")
        self.install("--codex", "--force-links", expected=2)
        self.assertFalse((self.bin / "claw-mail-codex").exists())
        self.install("--codex", "--no-skill")
        self.assertEqual(custom.read_text(), "custom")

    def test_no_notification_on_invalid_or_empty_input(self):
        self.install("--codex")
        for value in ("bad data", "null", '{"status":"idle"}', '{"status":"delivery"}'):
            self.listen("review", RESPONSE=value, expected=1)
        for status in (1, 3, 4):
            self.listen("review", WAIT_EXIT=str(status), expected=status)
        self.listen("bad\nname", expected=2)
        self.listen("review", "--thread", "untrusted", expected=2)
        self.listen("review", "--timeout", "0", expected=2)
        self.env.pop("CODEX_THREAD_ID")
        self.listen("review", expected=2)
        self.assertFalse(self.calls.exists())

    def test_failed_queue_can_retry_and_parallel_wait_is_refused(self):
        self.install("--codex")
        self.listen("review", QUEUE_EXIT="1", expected=1)
        with (self.state / "review.last").open() as record:
            self.assertEqual(record.read(), "")
            fcntl.flock(record, fcntl.LOCK_EX)
            self.listen("review", expected=4)
        self.listen("review")
        self.assertEqual(len(self.calls.read_text().splitlines()), 2)

    def test_background_listener_writes_only_status(self):
        self.install("--codex")
        thread = str(uuid.uuid4())
        self.listen("review", "--thread", thread, "--background")
        log = self.state / "review.log"
        deadline = time.monotonic() + 5
        while "Queued one notice" not in log.read_text() and time.monotonic() < deadline:
            time.sleep(0.05)
        self.assertIn("Queued one notice", log.read_text())
        self.assertNotIn("untrusted content", log.read_text())
        self.assertEqual(json.loads(self.calls.read_text())[2], thread)


if __name__ == "__main__":
    unittest.main()
