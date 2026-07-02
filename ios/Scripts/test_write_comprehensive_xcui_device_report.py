#!/usr/bin/env python3
from __future__ import annotations

import json
import subprocess
import tempfile
import unittest
from pathlib import Path


SCRIPT = Path(__file__).with_name("write_comprehensive_xcui_device_report.py")


class ComprehensiveXCUIDeviceReportTests(unittest.TestCase):
    def run_script(self, report_root: Path, *extra_args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [
                "python3",
                str(SCRIPT),
                "--report-root",
                str(report_root),
                "--run-id",
                "fixture-run",
                *extra_args,
            ],
            check=False,
            text=True,
            capture_output=True,
        )

    def write_preflight_blocker(self, report_root: Path, subrun: str) -> None:
        subrun_root = report_root / subrun
        subrun_root.mkdir(parents=True, exist_ok=True)
        (subrun_root / "host-automation-mode-preflight-analysis.json").write_text(
            json.dumps(
                {
                    "preflight_status": "blocked",
                    "preflight_reason": "host_automation_mode_disabled",
                    "failures": ["host_automation_mode_disabled"],
                    "automation_mode_disabled": True,
                    "automation_mode_enabled": False,
                    "authentication_bypass_enabled": True,
                }
            )
            + "\n",
            encoding="utf-8",
        )

    def test_preflight_blocker_does_not_pass_source_log_gate(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            report_root = Path(temp)
            self.write_preflight_blocker(report_root, "touch_keyboard_lhandle")
            self.write_preflight_blocker(report_root, "multitouch_pinch")

            result = self.run_script(report_root)

            self.assertEqual(result.returncode, 5, result.stderr + result.stdout)
            payload = json.loads(
                (report_root / "comprehensive-xcui-device-validation-report.json").read_text(
                    encoding="utf-8"
                )
            )
            self.assertEqual(payload["status"], "failed")
            rows = {row["feature"]: row for row in payload["features"]}
            self.assertEqual(rows["source/log analyzer gates"]["status"], "failed")
            touch = payload["subruns"]["touch_keyboard_lhandle"]
            self.assertFalse(touch["analysis_present"])
            self.assertTrue(touch["blocked_before_test_body"])
            self.assertEqual(touch["preflight_reason"], "host_automation_mode_disabled")
            report_text = (
                report_root / "COMPREHENSIVE_XCUI_DEVICE_VALIDATION_REPORT.md"
            ).read_text(encoding="utf-8")
            self.assertIn("blocked before test body: `True`", report_text)
            self.assertIn("host_automation_mode_disabled", report_text)


if __name__ == "__main__":
    unittest.main()
