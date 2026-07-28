#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/write_software_codec_release_approval_packet.py"


class SoftwareCodecReleaseApprovalPacketTests(unittest.TestCase):
    def write_fixture_repo(
        self, root: Path, *, include_codec_surface: bool = False
    ) -> dict[str, object]:
        project_dir = root / "ios/taption.xcodeproj"
        project_dir.mkdir(parents=True, exist_ok=True)
        (project_dir / "project.pbxproj").write_text(
            "TaptionDav1d TaptionWebMCodecs\n", encoding="utf-8"
        )

        help_dir = root / "ios/Taption/Core/Common/Help"
        help_dir.mkdir(parents=True, exist_ok=True)
        (help_dir / "HelpContent.swift").write_text(
            "Open Source Notices dav1d 1.5.2 libwebm 1.0.0.32 libvpx 1.15.2 "
            "Opus 1.5.2 BSD 2-Clause BSD 3-Clause AOM Patent License "
            "WhisperKit Argmax OSS 1.0.0 OpenAI Whisper libfvad first-party code "
            "no third-party diarization library\n",
            encoding="utf-8",
        )
        codec_dir = root / "ios/Taption/Core/Release/Media"
        codec_dir.mkdir(parents=True, exist_ok=True)
        (codec_dir / "CodecImports.swift").write_text(
            "import TaptionDav1d\nimport TaptionWebMCodecs\n", encoding="utf-8"
        )

        evidence_dir = root / "ios/Reports/ValidationEvidence"
        evidence_dir.mkdir(parents=True, exist_ok=True)
        release_gate: dict[str, object] = {
            "schema_version": 1,
            "release_ready_intent": False,
            "codec_runtime": "dav1d-1.5.2+libwebm-1.0.0.32+libvpx-1.15.2+opus-1.5.2+apple-hevc-aac",
            "license_notice": {
                "status": "open",
                "evidence_refs": ["ios/Reports/ValidationEvidence/software_codec_release_observations.json"],
                "notes": "Fixture license notice still needs approval.",
            },
            "binary_size_review": {
                "status": "open",
                "evidence_refs": ["ios/Reports/ValidationEvidence/release_binary_size_observations.json"],
                "notes": "Fixture binary size still needs approval.",
            },
            "app_store_review": {
                "status": "open",
                "evidence_refs": ["ios/Reports/ValidationEvidence/software_codec_release_observations.json"],
                "notes": "Fixture App Store risk still needs approval.",
            },
            "real_device_proof": {
                "status": "open",
                "evidence_refs": ["ios/Reports/Logs/c60-real-device-proof-manifest.json"],
                "notes": "Fixture device proof is unavailable.",
            },
        }
        (evidence_dir / "software_codec_release_gate.json").write_text(
            json.dumps(release_gate, indent=2),
            encoding="utf-8",
        )
        (evidence_dir / "software_codec_release_observations.json").write_text(
            json.dumps(
                {
                    "release_approval": "not_granted",
                    "codec_runtime_id": "dav1d-1.5.2+libwebm-1.0.0.32+libvpx-1.15.2+opus-1.5.2+apple-hevc-aac",
                    "artifact_size_human": "1.0MB",
                }
            ),
            encoding="utf-8",
        )
        (evidence_dir / "release_binary_size_observations.json").write_text(
            json.dumps(
                {
                    "release_approval": "not_granted",
                    "selected_artifact_matches_current_project_version": False,
                    "ipa": {"size_human": "25.3MB"},
                    "archive": {"size_human": "85.5MB"},
                    "app_bundle": {"size_human": "43.3MB"},
                }
            ),
            encoding="utf-8",
        )

        log_dir = root / "ios/Reports/Logs"
        log_dir.mkdir(parents=True, exist_ok=True)
        (log_dir / "c60-real-device-proof-manifest.json").write_text(
            json.dumps(
                {
                    "status": "unavailable",
                    "is_real_device_proof": True,
                    "final_gate": True,
                    "expected_version": "01.00.15",
                    "expected_build": "50",
                    "latest_log": None,
                    "git_sha": "fixture-sha",
                }
            ),
            encoding="utf-8",
        )
        if include_codec_surface:
            for relative_path in [
                "ios/ThirdParty/dav1d/Source",
                "ios/ThirdParty/webm-codecs/Source",
                "ios/Packages/TaptionDav1d/TaptionDav1d.xcframework",
                "ios/Packages/TaptionWebMCodecs/TaptionWebMCodecs.xcframework",
                "ios/Taption/Resources/ThirdPartyNotices",
            ]:
                shutil.copytree(REPO_ROOT / relative_path, root / relative_path)
        return release_gate

    def run_script(self, root: Path, output: Path) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [
                sys.executable,
                str(SCRIPT),
                "--repo-root",
                str(root),
                "--output",
                str(output),
            ],
            check=False,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
        )

    def test_writes_approval_packet_without_granting_release_ready(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            output = root / "ios/Reports/ValidationEvidence/software_codec_release_approval_packet.json"

            completed = self.run_script(root, output)

        self.assertEqual(completed.returncode, 0, completed.stderr)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "approval_required")
        self.assertEqual(payload["packet_status"], "generated")
        self.assertEqual(payload["release_gate_status"], "open")
        self.assertIsNotNone(payload["generated_at"])
        self.assertFalse(payload["release_ready"])
        self.assertEqual(payload["release_approval"], "not_granted")
        self.assertIn(
            "approval is sourced from ios/Reports/ValidationEvidence/software_codec_release_gate.json",
            payload["proof_boundary"],
        )
        self.assertIn(
            "packet generation does not mutate approval fields",
            payload["proof_boundary"],
        )
        self.assertEqual(payload["release_audit"]["status"], "open")
        self.assertFalse(payload["release_audit"]["release_ready"])
        self.assertIn("release_ready_intent_true", payload["release_audit"]["missing_gates"])
        self.assertIn("real_device_proof_pass", payload["release_audit"]["missing_gates"])
        self.assertEqual(
            payload["decision_needed_fields"],
            [
                "license_notice",
                "binary_size_review",
                "app_store_review",
                "real_device_proof",
                "release_ready_intent",
            ],
        )
        self.assertTrue(
            payload["approval_items"][0]["evidence_ref_status"][0]["exists"],
            payload["approval_items"][0],
        )
        self.assertEqual(
            payload["evidence_files"]["real_device_manifest"]["status"],
            "unavailable",
        )
        self.assertTrue(payload["evidence_files"]["real_device_manifest"]["is_real_device_proof"])
        self.assertFalse(payload["evidence_files"]["real_device_manifest"]["git_sha_matches_head"])
        self.assertEqual(
            payload["evidence_files"]["binary_size_observations"][
                "selected_artifact_matches_current_project_version"
            ],
            False,
        )
        self.assertTrue(
            any("Collect connected-device AV1" in action for action in payload["owner_actions"])
        )
        self.assertIsNotNone(payload["evidence_files"]["release_gate"]["sha256"])
        self.assertIsNotNone(payload["evidence_files"]["software_codec_observations"]["sha256"])
        self.assertIsNotNone(payload["evidence_files"]["binary_size_observations"]["sha256"])

    def test_passed_real_device_gate_is_not_requested_again(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            release_gate = self.write_fixture_repo(root)
            proof_path = root / "ios/Reports/ValidationEvidence/device-proof.json"
            proof_path.write_text("{}", encoding="utf-8")
            real_device_proof = release_gate["real_device_proof"]
            self.assertIsInstance(real_device_proof, dict)
            real_device_proof["status"] = "pass"
            real_device_proof["evidence_refs"] = ["ios/Reports/ValidationEvidence/device-proof.json"]
            (root / "ios/Reports/ValidationEvidence/software_codec_release_gate.json").write_text(
                json.dumps(release_gate, indent=2),
                encoding="utf-8",
            )
            output = root / "ios/Reports/ValidationEvidence/software_codec_release_approval_packet.json"

            completed = self.run_script(root, output)

        self.assertEqual(completed.returncode, 0, completed.stderr)
        payload = json.loads(completed.stdout)
        self.assertNotIn("real_device_proof", payload["decision_needed_fields"])
        self.assertFalse(
            any("Collect connected-device AV1" in action for action in payload["owner_actions"])
        )
        real_device_item = next(
            item for item in payload["approval_items"] if item["field"] == "real_device_proof"
        )
        self.assertFalse(real_device_item["decision_needed"])
        self.assertTrue(real_device_item["gate_passed"])

    def test_all_structured_gates_approved_marks_packet_release_ready(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            release_gate = self.write_fixture_repo(root, include_codec_surface=True)
            proof_path = root / "ios/Reports/Logs/c60-real-device-proof-manifest.json"
            for field in ["license_notice", "binary_size_review", "app_store_review"]:
                entry = release_gate[field]
                self.assertIsInstance(entry, dict)
                entry["status"] = "approved"
            real_device_proof = release_gate["real_device_proof"]
            self.assertIsInstance(real_device_proof, dict)
            real_device_proof["status"] = "pass"
            real_device_proof["evidence_refs"] = [
                str(proof_path.relative_to(root)),
            ]
            release_gate["release_ready_intent"] = True
            (root / "ios/Reports/ValidationEvidence/software_codec_release_gate.json").write_text(
                json.dumps(release_gate, indent=2),
                encoding="utf-8",
            )
            output = root / "ios/Reports/ValidationEvidence/software_codec_release_approval_packet.json"

            completed = self.run_script(root, output)

        self.assertEqual(completed.returncode, 0, completed.stderr)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "approved")
        self.assertEqual(payload["release_gate_status"], "pass")
        self.assertTrue(payload["release_ready"])
        self.assertEqual(payload["release_approval"], "granted")
        self.assertEqual(payload["decision_needed_fields"], [])
        self.assertEqual(payload["owner_actions"], [])
        self.assertTrue(payload["release_audit"]["release_ready"])

    def test_packet_generation_does_not_mutate_release_gate(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            expected_release_gate = self.write_fixture_repo(root)
            output = root / "ios/Reports/ValidationEvidence/software_codec_release_approval_packet.json"
            release_gate_path = root / "ios/Reports/ValidationEvidence/software_codec_release_gate.json"

            completed = self.run_script(root, output)
            actual_release_gate = json.loads(release_gate_path.read_text(encoding="utf-8"))
            output_exists = output.exists()

        self.assertEqual(completed.returncode, 0, completed.stderr)
        self.assertEqual(actual_release_gate, expected_release_gate)
        self.assertTrue(output_exists)

    def test_approved_status_with_invalid_refs_still_requires_decision(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            release_gate = self.write_fixture_repo(root)
            license_notice = release_gate["license_notice"]
            self.assertIsInstance(license_notice, dict)
            license_notice["status"] = "approved"
            license_notice["evidence_refs"] = ["ios/Reports/ValidationEvidence/missing-license-proof.md"]
            (root / "ios/Reports/ValidationEvidence/software_codec_release_gate.json").write_text(
                json.dumps(release_gate, indent=2),
                encoding="utf-8",
            )
            output = root / "ios/Reports/ValidationEvidence/software_codec_release_approval_packet.json"

            completed = self.run_script(root, output)

        self.assertEqual(completed.returncode, 0, completed.stderr)
        payload = json.loads(completed.stdout)
        self.assertIn("license_notice", payload["decision_needed_fields"])
        license_item = next(
            item for item in payload["approval_items"] if item["field"] == "license_notice"
        )
        self.assertEqual(license_item["current_status"], "approved")
        self.assertFalse(license_item["gate_passed"])
        self.assertTrue(license_item["decision_needed"])
        self.assertFalse(license_item["evidence_ref_status"][0]["exists"])

    def test_no_real_device_manifest_is_explicit_non_proof(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            for path in (root / "ios/Reports/Logs").glob("*real-device-proof*manifest.json"):
                path.unlink()
            output = root / "ios/Reports/ValidationEvidence/software_codec_release_approval_packet.json"

            completed = self.run_script(root, output)

        self.assertEqual(completed.returncode, 0, completed.stderr)
        payload = json.loads(completed.stdout)
        manifest = payload["evidence_files"]["real_device_manifest"]
        self.assertFalse(manifest["exists"])
        self.assertIsNone(manifest["status"])
        self.assertFalse(manifest["is_real_device_proof"])
        self.assertFalse(manifest["git_sha_matches_head"])
        self.assertIn("real_device_proof", payload["decision_needed_fields"])

    def test_evidence_file_load_errors_and_binary_mismatch_are_surfaced(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            binary_path = root / "ios/Reports/ValidationEvidence/release_binary_size_observations.json"
            binary_path.write_text("{", encoding="utf-8")
            output = root / "ios/Reports/ValidationEvidence/software_codec_release_approval_packet.json"

            completed = self.run_script(root, output)

        self.assertEqual(completed.returncode, 0, completed.stderr)
        payload = json.loads(completed.stdout)
        binary = payload["evidence_files"]["binary_size_observations"]
        self.assertTrue(binary["exists"])
        self.assertIsNotNone(binary["sha256"])
        self.assertIsNotNone(binary["json_load_error"])
        self.assertIsNone(binary["selected_artifact_matches_current_project_version"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
