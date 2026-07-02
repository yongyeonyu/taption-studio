#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/audit_future_device_readiness.py"


def run_audit(*args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(SCRIPT), *args],
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )


def accepted_fixture() -> dict[str, object]:
    return {
        "schema": "taption.future_device_readiness.v1",
        "status": "accepted",
        "public_iphone_target_change_allowed": True,
        "current_release_scope": {
            "device_family": "iPad",
            "ipad_landscape_and_portrait_integrated": True,
            "iphone_deferred": True,
        },
        "required_before_iphone": {
            "ipad_portrait_keyboard_flow_connected_device_proof_present": True,
            "ipad_portrait_waveform_timeline_fit_connected_device_proof_present": True,
            "ipad_portrait_touch_target_overlap_connected_device_proof_present": True,
            "compact_width_layout_overflow_audit_present": True,
            "low_memory_iphone_recognition_avplayer_peak_guard_present": True,
            "low_end_phone_connected_device_performance_proof_present": True,
            "app_store_copy_markets_iphone": False,
            "release_target_includes_iphone": False,
        },
        "blocked_reasons": [],
    }


class FutureDeviceReadinessAuditTests(unittest.TestCase):
    def write_evidence(self, root: Path, data: dict[str, object]) -> Path:
        path = root / "future_device.json"
        path.write_text(json.dumps(data), encoding="utf-8")
        return path

    def test_current_repo_is_safely_blocked(self) -> None:
        completed = run_audit("--repo-root", str(REPO_ROOT), "--require-blocked")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "blocked")
        self.assertTrue(payload["safely_blocked"])
        self.assertFalse(payload["accepted"])
        self.assertTrue(payload["gates"]["compact_width_layout_overflow_fixture_present"])
        self.assertTrue(payload["gates"]["low_memory_iphone_recognition_avplayer_peak_guard_fixture_present"])
        self.assertTrue(payload["gates"]["ipad_portrait_waveform_timeline_fit_connected_device_proof_present"])
        self.assertTrue(payload["gates"]["ipad_portrait_keyboard_flow_connected_device_proof_present"])
        self.assertTrue(payload["gates"]["ipad_portrait_touch_target_overlap_connected_device_proof_present"])
        self.assertFalse(payload["gates"]["low_end_phone_connected_device_performance_proof_present"])

    def test_require_accepted_fails_for_current_blocked_evidence(self) -> None:
        completed = run_audit("--repo-root", str(REPO_ROOT), "--require-accepted")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertFalse(payload["accepted"])

    def test_complete_fixture_is_accepted_against_current_source_gates(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            evidence = self.write_evidence(Path(temp), accepted_fixture())
            completed = run_audit("--repo-root", str(REPO_ROOT), "--evidence", str(evidence), "--require-accepted")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "accepted")
        self.assertTrue(payload["accepted"])
        self.assertTrue(payload["gates"]["compact_width_layout_overflow_fixture_present"])
        self.assertTrue(payload["gates"]["low_memory_iphone_recognition_avplayer_peak_guard_fixture_present"])

    def test_missing_compact_width_audit_keeps_fixture_unaccepted(self) -> None:
        data = accepted_fixture()
        data["required_before_iphone"]["compact_width_layout_overflow_audit_present"] = False  # type: ignore[index]
        with tempfile.TemporaryDirectory() as temp:
            evidence = self.write_evidence(Path(temp), data)
            completed = run_audit("--repo-root", str(REPO_ROOT), "--evidence", str(evidence), "--require-accepted")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertFalse(payload["gates"]["compact_width_layout_overflow_audit_present"])

    def test_missing_low_end_phone_proof_keeps_fixture_unaccepted(self) -> None:
        data = accepted_fixture()
        data["required_before_iphone"]["low_end_phone_connected_device_performance_proof_present"] = False  # type: ignore[index]
        with tempfile.TemporaryDirectory() as temp:
            evidence = self.write_evidence(Path(temp), data)
            completed = run_audit("--repo-root", str(REPO_ROOT), "--evidence", str(evidence), "--require-accepted")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertFalse(payload["accepted"])
        self.assertFalse(payload["gates"]["low_end_phone_connected_device_performance_proof_present"])

    def test_blocked_evidence_must_not_allow_iphone_target_change(self) -> None:
        data = accepted_fixture()
        data["status"] = "blocked"
        data["public_iphone_target_change_allowed"] = True
        data["blocked_reasons"] = ["should still be blocked"]
        with tempfile.TemporaryDirectory() as temp:
            evidence = self.write_evidence(Path(temp), data)
            completed = run_audit("--repo-root", str(REPO_ROOT), "--evidence", str(evidence), "--require-blocked")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertFalse(payload["gates"]["iphone_target_change_not_allowed_while_blocked"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
