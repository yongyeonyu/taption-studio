#!/usr/bin/env python3

from __future__ import annotations

from pathlib import Path
import subprocess
import unittest


SCRIPT = Path(__file__).with_name("run_seeded_randomized_ui_smoke.sh")


class SeededRandomizedUISmokeRunnerTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.source = SCRIPT.read_text(encoding="utf-8")

    def test_shell_syntax_is_valid(self) -> None:
        result = subprocess.run(
            ["bash", "-n", str(SCRIPT)],
            check=False,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
        )
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_build_is_reused_and_single_seeded_test_is_selected(self) -> None:
        self.assertIn("build-for-testing", self.source)
        self.assertIn("test-without-building", self.source)
        self.assertIn("RandomizedInteractionSmokeUITests", self.source)
        self.assertIn("-parallel-testing-enabled NO", self.source)

    def test_trace_attachment_is_exported_and_analyzed(self) -> None:
        self.assertIn("xcresulttool export attachments", self.source)
        self.assertIn("randomized-ui-smoke-trace", self.source)
        self.assertIn("analyze_randomized_ui_smoke.py", self.source)
        self.assertIn("--require-pass", self.source)


if __name__ == "__main__":
    unittest.main(verbosity=2)
