#!/usr/bin/env python3

from __future__ import annotations

import copy
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = Path(__file__).with_name("audit_nle_project_compatibility_report.py")


def run_audit(*extra: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(SCRIPT), *extra],
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )


def safe_report() -> dict:
    """A minimal report matching the schema keys this audit asserts on."""
    blocked_gate = {
        "status": "blocked_undocumented_project_format",
        "native_project_compatibility_claimed": False,
        "private_bundle_synthesis_allowed": False,
    }
    return {
        "schema": "taption.nle_project_compatibility_report.v1",
        "status": "local_reports_passed_device_touch_pending",
        "connected_device_multiclip_touch_proof_present": False,
        "undocumented_project_format_gates": {
            "lumafusion_lfpackage": {**copy.deepcopy(blocked_gate), "format": "lumafusion_lfpackage"},
            "vllo_project": {**copy.deepcopy(blocked_gate), "format": "vllo_project"},
        },
        "blocked_external_gates": ["connected_device_multiclip_touch_proof_missing"],
    }


def write_report(root: Path, payload: dict) -> Path:
    path = root / "report.json"
    path.write_text(json.dumps(payload), encoding="utf-8")
    return path


class NLEProjectCompatibilityReportAuditTests(unittest.TestCase):
    def test_current_generated_report_passes_fail_closed(self) -> None:
        # Default mode runs write_nle_project_compatibility_report.py into a temp
        # file and audits it against the real repo state.
        completed = run_audit("--repo-root", str(REPO_ROOT), "--require-pass")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        result = json.loads(completed.stdout)
        self.assertEqual(result["status"], "pass")
        self.assertTrue(result["nle_project_compatibility_fail_closed_ready"])
        self.assertFalse(result["native_project_compatibility_claimed_anywhere"])
        self.assertFalse(result["connected_device_multiclip_touch_proof_present"])
        self.assertEqual(
            result["undocumented_gate_statuses"],
            {
                "lumafusion_lfpackage": "blocked_undocumented_project_format",
                "vllo_project": "blocked_undocumented_project_format",
            },
        )

    def test_safe_fixture_report_passes(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            path = write_report(Path(temp), safe_report())

            completed = run_audit("--report", str(path), "--require-pass")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        result = json.loads(completed.stdout)
        self.assertEqual(result["status"], "pass")
        self.assertTrue(result["nle_project_compatibility_fail_closed_ready"])

    def test_claimed_native_format_fails(self) -> None:
        report = safe_report()
        report["undocumented_project_format_gates"]["lumafusion_lfpackage"][
            "native_project_compatibility_claimed"
        ] = True
        with tempfile.TemporaryDirectory() as temp:
            path = write_report(Path(temp), report)

            completed = run_audit("--report", str(path))

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertEqual(result["status"], "fail")
        self.assertTrue(result["native_project_compatibility_claimed_anywhere"])
        self.assertIn(
            "lumafusion_lfpackage.native_project_compatibility_claimed",
            {failure["gate"] for failure in result["failures"]},
        )

    def test_device_proof_flipped_true_fails(self) -> None:
        report = safe_report()
        report["connected_device_multiclip_touch_proof_present"] = True
        with tempfile.TemporaryDirectory() as temp:
            path = write_report(Path(temp), report)

            completed = run_audit("--report", str(path))

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertTrue(result["connected_device_multiclip_touch_proof_present"])
        self.assertIn(
            "connected_device_multiclip_touch_proof_present",
            {failure["gate"] for failure in result["failures"]},
        )

    def test_gate_unblocked_status_fails(self) -> None:
        report = safe_report()
        report["undocumented_project_format_gates"]["vllo_project"]["status"] = "native_import_supported"
        with tempfile.TemporaryDirectory() as temp:
            path = write_report(Path(temp), report)

            completed = run_audit("--report", str(path))

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertIn(
            "vllo_project.status",
            {failure["gate"] for failure in result["failures"]},
        )

    def test_private_bundle_synthesis_allowed_fails(self) -> None:
        report = safe_report()
        report["undocumented_project_format_gates"]["vllo_project"][
            "private_bundle_synthesis_allowed"
        ] = True
        with tempfile.TemporaryDirectory() as temp:
            path = write_report(Path(temp), report)

            completed = run_audit("--report", str(path))

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertTrue(result["private_bundle_synthesis_allowed_anywhere"])
        self.assertIn(
            "vllo_project.private_bundle_synthesis_allowed",
            {failure["gate"] for failure in result["failures"]},
        )


if __name__ == "__main__":
    unittest.main(verbosity=2)
