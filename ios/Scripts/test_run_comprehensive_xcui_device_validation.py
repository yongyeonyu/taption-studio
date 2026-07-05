#!/usr/bin/env python3
from __future__ import annotations

from pathlib import Path
import subprocess
import unittest


SCRIPT = Path(__file__).with_name("run_comprehensive_xcui_device_validation.sh")
RUN_BETA_DEVICE_TEST = Path(__file__).with_name("run_beta_device_test.sh")
STALE_NAVIGATION_FLAGS = (
    "--require-real-device-navigation-responsiveness",
    "--max-real-device-first-response-ms",
    "--max-real-device-settle-ms",
)


class ComprehensiveXCUIDeviceValidationRunnerTests(unittest.TestCase):
    def test_shell_wrapper_has_valid_bash_syntax(self) -> None:
        result = subprocess.run(
            ["bash", "-n", str(SCRIPT)],
            check=False,
            text=True,
            capture_output=True,
        )

        self.assertEqual(result.returncode, 0, result.stderr)

    def test_beta_basic_features_uses_current_default_analyzer_args(self) -> None:
        source = SCRIPT.read_text(encoding="utf-8")

        self.assertIn('run_subrun "beta_basic_features"', source)
        for flag in STALE_NAVIGATION_FLAGS:
            self.assertNotIn(flag, source)

    def test_beta_device_default_analyzer_args_do_not_reintroduce_stale_navigation_flags(self) -> None:
        source = RUN_BETA_DEVICE_TEST.read_text(encoding="utf-8")

        self.assertIn("--require-media-open-waveform-vad-idle", source)
        self.assertNotIn("--require-media-open-waveform-vad-auto-start", source)
        for flag in STALE_NAVIGATION_FLAGS:
            self.assertNotIn(flag, source)


if __name__ == "__main__":
    unittest.main(verbosity=2)
