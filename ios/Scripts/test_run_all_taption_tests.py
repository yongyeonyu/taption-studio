#!/usr/bin/env python3
from __future__ import annotations

import os
from pathlib import Path
import subprocess
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("run_all_taption_tests.sh")


class RunAllTaptionTestsContractTests(unittest.TestCase):
    def test_console_lane_waits_for_catalog_delta_not_stable_poll_count(self) -> None:
        source = SCRIPT.read_text(encoding="utf-8")

        self.assertIn(
            'APP_BUNDLE_ID="${APP_BUNDLE_ID:-com.taption.studio.tests}"',
            source,
        )
        self.assertIn("expected_new_runs=$expected_runs", source)
        self.assertIn("target_count=$((baseline_count + expected_runs))", source)
        self.assertIn("(( count >= target_count )) && break", source)
        self.assertIn("TaptionEditorTestSupport/BetaDeviceTestContracts.swift", source)
        self.assertIn('--last-run-count "$expected_runs"', source)
        self.assertIn("--terminate-existing", source)
        self.assertIn('AISS_PREVIEW_PROXY_MAX_WIDTH":"960"', source)
        self.assertIn('AISS_PREVIEW_PROXY_MAX_HEIGHT":"540"', source)
        self.assertNotIn("--bundle-identifier \"$APP_BUNDLE_ID\"", source)
        self.assertIn("if (( ${#selected_filter_args[@]} )); then", source)
        self.assertIn("--lane real-touch \\\n      --device-id", source)
        self.assertNotIn("stable >= CONSOLE_QUIESCE", source)

    def test_dry_run_selected_tests_keep_real_touch_lane(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            env = {
                **os.environ,
                "DRY_RUN": "1",
                "LANES": "real-touch",
                "REPORT_ROOT": temp,
                "TESTS": (
                    "TaptionUITests/PlaybackMotionUITests,"
                    "TaptionUITests/ScrubResponsivenessUITests"
                ),
            }
            result = subprocess.run(
                ["bash", str(SCRIPT)],
                check=False,
                capture_output=True,
                text=True,
                env=env,
            )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn("--lane real-touch", result.stdout)
        self.assertIn(
            "--test-filter TaptionUITests/PlaybackMotionUITests",
            result.stdout,
        )
        self.assertIn(
            "--test-filter TaptionUITests/ScrubResponsivenessUITests",
            result.stdout,
        )


if __name__ == "__main__":
    unittest.main()
