#!/usr/bin/env python3
from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("audit_xcui_automation_mode_preflight.py")


class AuditXCUiAutomationModePreflightTests(unittest.TestCase):
    def run_audit(
        self,
        *,
        status_text: str | None,
        preflight_payload: dict | None = None,
        require_enabled: bool = True,
    ) -> subprocess.CompletedProcess[str]:
        with tempfile.TemporaryDirectory() as temp:
            report_dir = Path(temp)
            if status_text is not None:
                (report_dir / "host-automation-mode.log").write_text(
                    status_text,
                    encoding="utf-8",
                )
            if preflight_payload is not None:
                (report_dir / "host-automation-mode-preflight.json").write_text(
                    json.dumps(preflight_payload) + "\n",
                    encoding="utf-8",
                )
            args = [
                sys.executable,
                str(SCRIPT),
                "--report-dir",
                str(report_dir),
            ]
            if require_enabled:
                args.append("--require-enabled")
            return subprocess.run(
                args,
                check=False,
                text=True,
                capture_output=True,
            )

    def test_require_enabled_rejects_disabled_even_when_auth_bypass_is_configured(self) -> None:
        result = self.run_audit(
            status_text=(
                "Automation Mode is disabled.\n"
                "This device DOES NOT REQUIRE user authentication to enable Automation Mode.\n"
            ),
            preflight_payload={
                "status": "blocked",
                "reason": "host_automation_mode_disabled",
            },
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertTrue(payload["automation_mode_disabled"])
        self.assertTrue(payload["authentication_bypass_enabled"])
        self.assertIn("host_automation_mode_disabled", payload["failures"])

    def test_require_enabled_accepts_enabled_status(self) -> None:
        result = self.run_audit(
            status_text="Automation Mode is enabled.\n",
            preflight_payload={
                "status": "ready",
                "reason": "host_automation_mode_available",
            },
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertTrue(payload["automation_mode_enabled"])
        self.assertFalse(payload["failures"])

    def test_missing_status_log_fails_with_explicit_reason(self) -> None:
        result = self.run_audit(status_text=None)

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn("host_automation_mode_status_missing", payload["failures"])
        self.assertIn("host_automation_mode_not_enabled", payload["failures"])


if __name__ == "__main__":
    unittest.main()
