#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/audit_software_codec_release_gate.py"


def run_audit(*extra_args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(SCRIPT), "--repo-root", str(REPO_ROOT), *extra_args],
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )


class SoftwareCodecReleaseGateAuditTests(unittest.TestCase):
    def test_current_repo_detects_swiftvlc_runtime_dependency(self) -> None:
        completed = run_audit()

        self.assertEqual(completed.returncode, 0, completed.stderr)
        result = json.loads(completed.stdout)
        self.assertTrue(result["runtime_dependency_present"])
        self.assertFalse(result["release_ready"])
        self.assertEqual(result["facts"]["swiftvlc_pin"]["version"], "0.10.0")
        self.assertIn(
            "ios/Taption/Core/Release/Media/AV1VLCVideoOnlyHEVCTranscoder.swift",
            result["facts"]["clibvlc_import_files"],
        )

    def test_require_release_ready_fails_while_gates_are_open(self) -> None:
        completed = run_audit("--require-release-ready")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertIn("real_device_proof_pass", result["missing_gates"])
        self.assertNotIn("app_help_notice_present", result["missing_gates"])
        self.assertTrue(result["gates"]["app_help_notice_present"])

    def test_audit_output_names_required_release_gates(self) -> None:
        completed = run_audit()

        result = json.loads(completed.stdout)
        for gate_name in [
            "license_notice_approved",
            "binary_size_review_approved",
            "app_store_review_approved",
            "real_device_proof_pass",
            "app_help_notice_present",
        ]:
            self.assertIn(gate_name, result["gates"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
