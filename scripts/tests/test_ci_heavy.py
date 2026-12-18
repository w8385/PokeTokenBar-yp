import os
from pathlib import Path
import subprocess
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parents[2] / "scripts/ci-heavy.sh"

FAKE_SLOT = """\
#!/bin/bash
printf '%s\\n' "$@" > "$FAKE_SLOT_ARGS"
printf '%s\\n' "${HEAVY_SLOT_TIMEOUT:-unset}" > "$FAKE_SLOT_TIMEOUT"
label=$1
shift 2
exec "$@"
"""


class CIHeavyTests(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.addCleanup(self.dir.cleanup)
        self.slot = Path(self.dir.name) / "heavy-slot.sh"
        self.slot.write_text(FAKE_SLOT)
        self.args_file = Path(self.dir.name) / "args"
        self.timeout_file = Path(self.dir.name) / "timeout"

    def run_script(self, *args, slot=None, extra_env=None):
        env = {k: v for k, v in os.environ.items() if k != "HEAVY_SLOT_TIMEOUT"}
        env.update(
            PTB_HEAVY_SLOT_SCRIPT=str(slot or self.slot),
            FAKE_SLOT_ARGS=str(self.args_file),
            FAKE_SLOT_TIMEOUT=str(self.timeout_file),
            **(extra_env or {}),
        )
        return subprocess.run(["bash", str(SCRIPT), *args], capture_output=True, text=True, env=env)

    def test_runs_the_command_directly_when_there_is_no_heavy_slot_script(self):
        result = self.run_script("build", "--", "echo", "hello", slot=Path(self.dir.name) / "missing.sh")
        self.assertEqual(result.returncode, 0)
        self.assertIn("hello", result.stdout)
        self.assertIn("running 'build' directly", result.stdout)
        self.assertFalse(self.args_file.exists())

    def test_passes_the_exit_code_through_without_a_heavy_slot_script(self):
        result = self.run_script("build", "--", "sh", "-c", "exit 7", slot=Path(self.dir.name) / "missing.sh")
        self.assertEqual(result.returncode, 7)

    def test_passes_the_exit_code_through_the_heavy_slot(self):
        result = self.run_script("test-gate", "--", "sh", "-c", "exit 9")
        self.assertEqual(result.returncode, 9)

    def test_labels_the_row_and_wraps_the_command_in_nice_ten(self):
        result = self.run_script("ui-dex", "--", "echo", "hello")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("hello", result.stdout)
        self.assertEqual(
            self.args_file.read_text().splitlines(),
            ["ptb ci ui-dex", "--", "nice", "-n", "10", "echo", "hello"],
        )

    def test_the_command_really_runs_ten_levels_nicer(self):
        show = ["sh", "-c", "ps -o nice= -p $$"]
        base = int(subprocess.run(show, capture_output=True, text=True).stdout)
        result = self.run_script("build", "--", *show)
        self.assertEqual(int(result.stdout.splitlines()[-1]), min(base + 10, 19))

    def test_sets_the_run_timeout_but_lets_the_caller_override_it(self):
        self.run_script("build", "--", "true")
        self.assertEqual(self.timeout_file.read_text().strip(), "2700")
        self.run_script("build", "--", "true", extra_env={"HEAVY_SLOT_TIMEOUT": "0"})
        self.assertEqual(self.timeout_file.read_text().strip(), "0")

    def test_rejects_a_call_without_a_step_and_a_command(self):
        self.assertEqual(self.run_script("build").returncode, 2)
        self.assertEqual(self.run_script("build", "echo", "x").returncode, 2)


if __name__ == "__main__":
    unittest.main()
