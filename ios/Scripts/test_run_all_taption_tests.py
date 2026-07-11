#!/usr/bin/env python3
from __future__ import annotations

import os
from pathlib import Path
import subprocess
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("run_all_taption_tests.sh")


class RunAllTaptionTestsContractTests(unittest.TestCase):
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
