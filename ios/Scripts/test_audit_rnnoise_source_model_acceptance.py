#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/audit_rnnoise_source_model_acceptance.py"


def run_audit(*args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(SCRIPT), *args],
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )


def accepted_fixture() -> dict[str, object]:
    checksum = "a" * 64
    return {
        "schema": "taption.rnnoise_source_model_acceptance.v1",
        "status": "accepted",
        "app_target_integration_allowed": False,
        "source": {
            "upstream_url": "https://gitlab.xiph.org/xiph/rnnoise",
            "reviewed_source_commit": "abcdef1234567890",
            "source_checksum_sha256": checksum,
            "license": "BSD-3-Clause",
            "notice_captured": True,
        },
        "model": {
            "artifact_name": "rnnoise-model.rnnn",
            "artifact_version": "fixture-1",
            "artifact_checksum_sha256": checksum,
            "artifact_byte_count": 123456,
            "provenance": {
                "official_upstream_project_url": "https://gitlab.xiph.org/xiph/rnnoise",
                "browsable_review_source_url": "https://github.com/xiph/rnnoise",
                "repository_license": "BSD-3-Clause",
                "readme_states_model_files_downloaded_from_xiph": True,
                "download_script_model_version_contract_present": True,
                "artifact_checksum_verified_against_download": True,
                "artifact_tarball_license_file_present": False,
            },
            "license": "BSD-3-Clause",
            "license_review": {
                "model_tarball_license_file_reviewed": True,
                "model_tarball_license_file_present": False,
                "model_license_acceptance_status": "accepted",
            },
            "runtime_model_download_allowed": False,
        },
        "lifecycle": {
            "version_display_proof_present": True,
            "update_button_policy_documented": True,
            "delete_behavior_proof_present": True,
        },
        "app_review": {
            "wording_documented": True,
            "privacy_wording_documented": True,
            "wording_status": "approved",
            "privacy_status": "approved",
        },
        "performance": {
            "connected_device_proof_present": True,
            "low_end_device_proof_present": True,
            "playback_edit_responsiveness_proof_present": True,
        },
    }


class RNNoiseSourceModelAcceptanceAuditTests(unittest.TestCase):
    def write_evidence(self, root: Path, data: dict[str, object]) -> Path:
        path = root / "evidence.json"
        path.write_text(json.dumps(data), encoding="utf-8")
        return path

    def test_current_repo_is_safely_blocked(self) -> None:
        completed = run_audit("--repo-root", str(REPO_ROOT), "--require-blocked")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "blocked")
        self.assertTrue(payload["safely_blocked"])
        self.assertFalse(payload["accepted"])
        self.assertTrue(payload["gates"]["source_commit_pinned"])
        self.assertTrue(payload["gates"]["source_checksum_pinned"])
        self.assertTrue(payload["gates"]["source_notice_captured"])
        self.assertTrue(payload["gates"]["model_artifact_named"])
        self.assertTrue(payload["gates"]["model_version_named"])
        self.assertTrue(payload["gates"]["model_checksum_pinned"])
        self.assertTrue(payload["gates"]["model_byte_count_pinned"])
        self.assertTrue(payload["gates"]["model_official_xiph_provenance_documented"])
        self.assertTrue(payload["gates"]["model_tarball_checksum_verified"])
        self.assertTrue(payload["gates"]["model_tarball_license_absence_recorded"])
        self.assertTrue(payload["gates"]["model_tarball_license_absence_report_verified"])
        self.assertFalse(payload["gates"]["model_license_named"])
        self.assertTrue(payload["gates"]["model_license_missing_reviewed_when_blocked"])
        self.assertTrue(payload["gates"]["blocked_reasons_cover_current_blockers"])
        self.assertEqual(
            payload["facts"]["required_blocked_reasons"],
            [
                "model artifact license is not accepted",
                "connected-device performance proof is missing",
                "App Review and privacy wording are documented but not approved",
            ],
        )
        self.assertTrue(payload["gates"]["version_display_proof_present"])
        self.assertTrue(payload["gates"]["update_button_policy_documented"])
        self.assertTrue(payload["gates"]["delete_behavior_proof_present"])
        self.assertTrue(payload["gates"]["app_review_wording_documented"])
        self.assertTrue(payload["gates"]["privacy_wording_documented"])
        self.assertFalse(payload["gates"]["app_review_wording_approved"])
        self.assertFalse(payload["gates"]["privacy_wording_approved"])

    def test_require_accepted_fails_for_current_blocked_evidence(self) -> None:
        completed = run_audit("--repo-root", str(REPO_ROOT), "--require-accepted")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertFalse(payload["accepted"])

    def test_complete_fixture_is_accepted(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            evidence = self.write_evidence(Path(temp), accepted_fixture())
            completed = run_audit("--evidence", str(evidence), "--require-accepted")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "accepted")
        self.assertTrue(payload["accepted"])
        self.assertTrue(payload["gates"]["source_notice_captured"])
        self.assertTrue(payload["gates"]["update_button_policy_documented"])

    def test_runtime_model_download_keeps_fixture_unaccepted(self) -> None:
        data = accepted_fixture()
        data["model"]["runtime_model_download_allowed"] = True  # type: ignore[index]
        with tempfile.TemporaryDirectory() as temp:
            evidence = self.write_evidence(Path(temp), data)
            completed = run_audit("--evidence", str(evidence), "--require-accepted")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertFalse(payload["gates"]["runtime_model_download_disabled"])

    def test_missing_model_checksum_keeps_fixture_unaccepted(self) -> None:
        data = accepted_fixture()
        data["model"]["artifact_checksum_sha256"] = None  # type: ignore[index]
        with tempfile.TemporaryDirectory() as temp:
            evidence = self.write_evidence(Path(temp), data)
            completed = run_audit("--evidence", str(evidence), "--require-accepted")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertFalse(payload["gates"]["model_checksum_pinned"])

    def test_missing_model_provenance_keeps_fixture_unaccepted(self) -> None:
        data = accepted_fixture()
        del data["model"]["provenance"]  # type: ignore[index]
        with tempfile.TemporaryDirectory() as temp:
            evidence = self.write_evidence(Path(temp), data)
            completed = run_audit("--evidence", str(evidence), "--require-accepted")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertFalse(payload["gates"]["model_official_xiph_provenance_documented"])
        self.assertFalse(payload["gates"]["model_tarball_checksum_verified"])
        self.assertFalse(payload["gates"]["model_tarball_license_absence_recorded"])

    def test_blocked_evidence_requires_model_license_review_status(self) -> None:
        data = accepted_fixture()
        data["status"] = "blocked"
        data["app_target_integration_allowed"] = False
        data["blocked_reasons"] = ["model artifact license is not accepted"]
        data["model"]["license"] = None  # type: ignore[index]
        del data["model"]["license_review"]  # type: ignore[index]
        with tempfile.TemporaryDirectory() as temp:
            evidence = self.write_evidence(Path(temp), data)
            completed = run_audit("--evidence", str(evidence), "--require-blocked")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertFalse(payload["safely_blocked"])
        self.assertFalse(payload["gates"]["model_license_missing_reviewed_when_blocked"])

    def test_blocked_missing_license_requires_artifact_review_report(self) -> None:
        data = accepted_fixture()
        data["status"] = "blocked"
        data["app_target_integration_allowed"] = False
        data["blocked_reasons"] = ["model artifact license is not accepted"]
        data["model"]["license"] = None  # type: ignore[index]
        data["model"]["license_review"] = {  # type: ignore[index]
            "model_tarball_license_file_reviewed": True,
            "model_tarball_license_file_present": False,
            "model_license_acceptance_status": "blocked_missing_separate_license",
        }
        with tempfile.TemporaryDirectory() as temp:
            evidence = self.write_evidence(Path(temp), data)
            completed = run_audit("--evidence", str(evidence), "--require-blocked")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertFalse(payload["safely_blocked"])
        self.assertFalse(payload["gates"]["model_tarball_license_absence_report_verified"])

    def test_blocked_evidence_requires_current_blocker_reasons(self) -> None:
        data = accepted_fixture()
        data["status"] = "blocked"
        data["app_target_integration_allowed"] = False
        data["blocked_reasons"] = ["model artifact license is not accepted"]
        data["model"]["license"] = None  # type: ignore[index]
        data["model"]["license_review"] = {  # type: ignore[index]
            "model_tarball_license_file_reviewed": True,
            "model_tarball_license_file_present": False,
            "model_license_acceptance_status": "blocked_missing_separate_license",
        }
        with tempfile.TemporaryDirectory() as temp:
            evidence = self.write_evidence(Path(temp), data)
            completed = run_audit("--evidence", str(evidence), "--require-blocked")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertFalse(payload["safely_blocked"])
        self.assertFalse(payload["gates"]["blocked_reasons_cover_current_blockers"])
        self.assertIn(
            "connected-device performance proof is missing",
            payload["facts"]["required_blocked_reasons"],
        )

    def test_missing_update_policy_doc_keeps_fixture_unaccepted(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            evidence = self.write_evidence(root, accepted_fixture())
            completed = run_audit(
                "--repo-root",
                str(root),
                "--evidence",
                str(evidence),
                "--require-accepted",
            )

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertFalse(payload["gates"]["update_button_policy_documented"])
        self.assertIn(
            "RNNoise Model Lifecycle Policy",
            payload["facts"]["missing_update_policy_phrases"],
        )

    def test_missing_source_notice_doc_keeps_fixture_unaccepted(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            policy = root / "docs/product_behavior/RNNOISE_AUDIO_NOISE_REDUCTION_REVIEW.md"
            policy.parent.mkdir(parents=True, exist_ok=True)
            policy.write_text(
                "\n".join(
                    [
                        "## RNNoise Model Lifecycle Policy",
                        "Version display:",
                        "Update button:",
                        "Delete behavior:",
                        "It must not fetch arbitrary RNNoise model files at app runtime.",
                    ]
                ),
                encoding="utf-8",
            )
            evidence = self.write_evidence(root, accepted_fixture())
            completed = run_audit(
                "--repo-root",
                str(root),
                "--evidence",
                str(evidence),
                "--require-accepted",
            )

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertFalse(payload["gates"]["source_notice_captured"])
        self.assertIn(
            "RNNoise Source Notice Capture",
            payload["facts"]["missing_source_notice_phrases"],
        )

    def test_missing_app_review_privacy_wording_doc_keeps_fixture_unaccepted(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            policy = root / "docs/product_behavior/RNNOISE_AUDIO_NOISE_REDUCTION_REVIEW.md"
            policy.parent.mkdir(parents=True, exist_ok=True)
            policy.write_text(
                "\n".join(
                    [
                        "## RNNoise Model Lifecycle Policy",
                        "Version display:",
                        "Update button:",
                        "Delete behavior:",
                        "It must not fetch arbitrary RNNoise model files at app runtime.",
                        "## RNNoise Source Notice Capture",
                        "Copyright (c) 2007-2017, 2024 Jean-Marc Valin",
                        "Copyright (c) 2023 Amazon",
                        "Copyright (c) 2017, Mozilla",
                        "Copyright (c) 2005-2017, Xiph.Org Foundation",
                        "Copyright (c) 2003-2004, Mark Borgerding",
                        "Neither the name of the Xiph.Org Foundation nor the names of its contributors may be used to endorse or promote products derived from this software without specific prior written permission.",
                    ]
                ),
                encoding="utf-8",
            )
            evidence = self.write_evidence(root, accepted_fixture())
            completed = run_audit(
                "--repo-root",
                str(root),
                "--evidence",
                str(evidence),
                "--require-accepted",
            )

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertFalse(payload["gates"]["app_review_wording_documented"])
        self.assertFalse(payload["gates"]["privacy_wording_documented"])
        self.assertIn(
            "RNNoise App Review / Privacy Wording Draft",
            payload["facts"]["missing_app_review_wording_phrases"],
        )
        self.assertIn(
            "Privacy wording:",
            payload["facts"]["missing_privacy_wording_phrases"],
        )


if __name__ == "__main__":
    unittest.main(verbosity=2)
