"""The native guest the remaining Python role test borrows: it runs MeTTa
code beside a task store's native ledger. The native projection's own claims
are native (tests/unit/task_context_projection.metta,
tests/native_task_context_wire_cases.metta); this file leaves with its borrower."""
import os
import subprocess
import tempfile
import unittest
import test_command_dispatch_engine as dispatch
import native_ledger
ROOT = dispatch.ROOT


class NativeTaskContext(unittest.TestCase):
    def guest(self, database, code):
        harness = dispatch.CommandDispatchEngineTest(); binary = harness._cetta_binary()
        if not binary.is_file(): self.skipTest('set CETTA_BIN to the native build')
        env = harness._cetta_env()
        env.pop('METTACLAW_LLM_LEDGER_PATH', None)
        env.update(METTACLAW_STRATEGY_PATH=str(database), METTACLAW_ENGINE_STATE_PATH=str(database.parent / 'engine'),
                   METTACLAW_INPUT_LEDGER_SOCKET=os.environ[native_ledger.VARIABLE])
        with tempfile.NamedTemporaryFile('w', dir=ROOT, suffix='.metta') as source:
            source.write('!(import! &self (library lib_import))\n!(import! &self ./src/task_context_cetta)\n'+code)
            source.flush()
            result = subprocess.run([str(binary), '--lang', 'petta', '--import-mode', 'ancestor-walk', source.name],
                                    cwd=ROOT, env=env, capture_output=True, text=True, timeout=30)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertNotIn('Assertion failed', result.stderr)
        self.assertIn('TASK_CONTEXT_OK', result.stdout, result.stdout + result.stderr)
        return result.stdout
