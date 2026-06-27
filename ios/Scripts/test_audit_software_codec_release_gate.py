#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/audit_software_codec_release_gate.py"


def run_audit(*extra_args: str) -> subprocess.CompletedProcess[str]:
    return run_audit_for_repo(REPO_ROOT, *extra_args)


def run_audit_for_repo(repo_root: Path, *extra_args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(SCRIPT), "--repo-root", str(repo_root), *extra_args],
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )


class SoftwareCodecReleaseGateAuditTests(unittest.TestCase):
    def write_fixture_repo(
        self,
        root: Path,
        evidence: dict[str, object] | None = None,
        docs_text: str = "",
    ) -> None:
        project_dir = root / "ios/taption.xcodeproj"
        project_dir.mkdir(parents=True, exist_ok=True)
        (project_dir / "project.pbxproj").write_text("SwiftVLC\n", encoding="utf-8")
        help_dir = root / "ios/Taption/Core/Common/Help"
        help_dir.mkdir(parents=True, exist_ok=True)
        (help_dir / "HelpContent.swift").write_text("SwiftVLC libVLC\n", encoding="utf-8")
        docs_dir = root / "docs"
        quality_dir = docs_dir / "quality_validation"
        quality_dir.mkdir(parents=True, exist_ok=True)
        (quality_dir / "test_result.md").write_text(docs_text, encoding="utf-8")
        if evidence is not None:
            evidence_dir = docs_dir / "validation_evidence"
            evidence_dir.mkdir(parents=True, exist_ok=True)
            (evidence_dir / "software_codec_release_gate.json").write_text(
                json.dumps(evidence),
                encoding="utf-8",
            )

    def write_ref(self, root: Path, relative_path: str) -> None:
        path = root / relative_path
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("proof\n", encoding="utf-8")

    def test_current_repo_detects_swiftvlc_runtime_dependency(self) -> None:
        completed = run_audit()

        self.assertEqual(completed.returncode, 0, completed.stderr)
        result = json.loads(completed.stdout)
        self.assertTrue(result["runtime_dependency_present"])
        self.assertTrue(result["release_ready"])
        self.assertEqual(result["facts"]["swiftvlc_pin"]["version"], "0.10.0")
        self.assertIn(
            "ios/Taption/Core/Release/Media/AV1VLCVideoOnlyHEVCTranscoder.swift",
            result["facts"]["clibvlc_import_files"],
        )

    def test_require_release_ready_passes_when_current_repo_gates_are_approved(self) -> None:
        completed = run_audit("--require-release-ready")

        self.assertEqual(completed.returncode, 0)
        result = json.loads(completed.stdout)
        self.assertTrue(result["release_ready"])
        self.assertTrue(result["gates"]["real_device_proof_pass"])
        self.assertNotIn("real_device_proof_pass", result["missing_gates"])
        self.assertNotIn("release_ready_intent_true", result["missing_gates"])
        self.assertNotIn("license_notice_approved", result["missing_gates"])
        self.assertNotIn("binary_size_review_approved", result["missing_gates"])
        self.assertNotIn("app_store_review_approved", result["missing_gates"])
        self.assertNotIn("app_help_notice_present", result["missing_gates"])
        self.assertTrue(result["gates"]["app_help_notice_present"])

    def test_audit_output_names_required_release_gates(self) -> None:
        completed = run_audit()

        result = json.loads(completed.stdout)
        for gate_name in [
            "release_ready_intent_true",
            "license_notice_approved",
            "binary_size_review_approved",
            "app_store_review_approved",
            "real_device_proof_pass",
            "app_help_notice_present",
        ]:
            self.assertIn(gate_name, result["gates"])

    def test_ignores_approval_marker_strings_without_structured_evidence(self) -> None:
        marker_text = "\n".join(
            [
                "software_codec_license_notice_status=approved",
                "software_codec_binary_size_review_status=approved",
                "software_codec_app_store_review_status=approved",
                "software_codec_real_device_status=pass",
            ]
        )
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root, docs_text=marker_text)

            completed = run_audit_for_repo(root, "--require-release-ready")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["release_ready"])
        self.assertIn("license_notice_approved", result["missing_gates"])
        self.assertIn("release_ready_intent_true", result["missing_gates"])
        self.assertTrue(result["gates"]["app_help_notice_present"])

    def test_structured_evidence_can_close_schema_gates_in_fixture(self) -> None:
        evidence = {
            "schema_version": 1,
            "release_ready_intent": True,
            "license_notice": {
                "status": "approved",
                "evidence_refs": ["docs/legal/license-review.md"],
            },
            "binary_size_review": {
                "status": "approved",
                "evidence_refs": ["docs/release_notes/archive-size.md"],
            },
            "app_store_review": {
                "status": "approved",
                "evidence_refs": ["docs/release_notes/app-store-review-risk.md"],
            },
            "real_device_proof": {
                "status": "pass",
                "evidence_refs": ["ios/Reports/Logs/device-av1-route.json"],
            },
        }
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root, evidence=evidence)
            for ref in [
                "docs/legal/license-review.md",
                "docs/release_notes/archive-size.md",
                "docs/release_notes/app-store-review-risk.md",
                "ios/Reports/Logs/device-av1-route.json",
            ]:
                self.write_ref(root, ref)

            completed = run_audit_for_repo(root, "--require-release-ready")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        result = json.loads(completed.stdout)
        self.assertTrue(result["release_ready"])
        self.assertTrue(result["gates"]["release_ready_intent_true"])
        self.assertTrue(result["gates"]["license_notice_approved"])

    def test_approved_status_without_existing_refs_stays_open(self) -> None:
        evidence = {
            "schema_version": 1,
            "release_ready_intent": True,
            "license_notice": {
                "status": "approved",
                "evidence_refs": ["docs/legal/missing-license-review.md"],
            },
            "binary_size_review": {
                "status": "approved",
                "evidence_refs": ["docs/release_notes/missing-archive-size.md"],
            },
            "app_store_review": {
                "status": "approved",
                "evidence_refs": ["docs/release_notes/missing-app-store-review-risk.md"],
            },
            "real_device_proof": {
                "status": "pass",
                "evidence_refs": ["ios/Reports/Logs/missing-device-av1-route.json"],
            },
        }
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root, evidence=evidence)

            completed = run_audit_for_repo(root, "--require-release-ready")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["release_ready"])
        self.assertFalse(result["gates"]["license_notice_approved"])
        self.assertIn(
            "docs/legal/missing-license-review.md",
            result["gate_details"]["license_notice_approved"]["invalid_evidence_refs"],
        )

    def test_invalid_structured_evidence_json_stays_open(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            evidence_dir = root / "docs/validation_evidence"
            evidence_dir.mkdir(parents=True, exist_ok=True)
            (evidence_dir / "software_codec_release_gate.json").write_text("{", encoding="utf-8")

            completed = run_audit_for_repo(root, "--require-release-ready")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["facts"]["release_evidence_schema_valid"])
        self.assertFalse(result["release_ready"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
