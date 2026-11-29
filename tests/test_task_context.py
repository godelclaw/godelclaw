"""The task store fixture the remaining Python tests borrow: a native ledger
holding a task, and turns on it. The task context's own claims are native
(tests/unit/task_context_claims.metta, built by tests/task_context_fixture.metta);
this file leaves with its borrowers."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

import native_ledger

ROOT = Path(__file__).resolve().parents[1]
sys.path[:0] = [str(ROOT / "src"), str(ROOT / "channels")]
from observed_strategy import Ledger, encoded
import task_context


class TaskContextTests(unittest.TestCase):
    socket = None  # a suite that already runs a native ledger sets it before setUp

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        # The records live in a native ledger; the path only names the state directory.
        if self.socket is None:
            self.socket = native_ledger.start(self, self.tmp.name)
        self.path = Path(self.tmp.name) / "state"
        self.store = Ledger(self.path)
        self.store.accept("guide", "Explain the API conditions; distinguish source inspection from compilation.")
        task_context.begin(self.store, "guide", "operator-event", chat="research")

    def call(self, commands, outputs, request="guide", propose=True):
        router = dict(advertised=[c[0] for c in commands], executable=[c[0] for c in commands],
                      permitted=[c[0] for c in commands])
        snap = self.store.capture(request, "context", router, 0)
        if propose:
            task_context.proposal(self.store, snap["serial"], request, commands, "not run; reconsider")
        ticket = self.store.decide(snap["serial"], dict(kind="command", request=request,
            owner=snap["owner"], tool=commands[0][0], command=dict(commands=commands, limit=len(commands))), 0)
        import input_ack
        for i, result in enumerate(outputs):
            self.assertTrue(input_ack.attempt_begin(ticket, i, encoded(commands[i])))
            if result is not None:
                self.assertTrue(input_ack.attempt_result(ticket, i, encoded(commands[i]),
                                encoded(dict(disposition="returned", result=result))))
        if all(result is not None for result in outputs):
            self.store.report(ticket, encoded(outputs))
            receipt = self.store.protected(request)["results"][-1]
            self.store.observe([ticket], {ticket: [receipt]})
        return ticket
