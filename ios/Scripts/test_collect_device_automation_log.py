#!/usr/bin/env python3
from __future__ import annotations

from pathlib import Path
import subprocess
import unittest


SCRIPT = Path(__file__).with_name("collect_device_automation_log.sh")


class CollectDeviceAutomationLogScriptTests(unittest.TestCase):
    def test_shell_script_has_valid_bash_syntax(self) -> None:
        result = subprocess.run(
            ["bash", "-n", str(SCRIPT)],
            check=False,
            text=True,
            capture_output=True,
        )

        self.assertEqual(result.returncode, 0, result.stderr)

    def test_stable_copy_uses_second_pass_before_analysis(self) -> None:
        source = SCRIPT.read_text(encoding="utf-8")

        self.assertIn("STABLE_LOG_COPY", source)
        self.assertIn("STABLE_LOG_COPY_DELAY_SECONDS", source)
        self.assertIn("REQUIRE_STABLE_LOG_COPY", source)
        self.assertIn("copy_device_file_stable", source)
        self.assertIn("selected stable second copy", source)
        self.assertIn('mv -f "$stable_destination_path" "$destination_path"', source)
        self.assertLess(
            source.index("copy_device_file_stable"),
            source.index('analyzer_args=(--latest "$base_path-latest.jsonl")'),
        )


if __name__ == "__main__":
    unittest.main()
