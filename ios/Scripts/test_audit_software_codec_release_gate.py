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
        include_codec_surface: bool = False,
    ) -> None:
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
            "Neural Speaker Model FluidAudio 0.18.6 fastcluster VBx "
            "Apache License 2.0 CC BY 4.0\n",
            encoding="utf-8",
        )
        codec_dir = root / "ios/Taption/Core/Release/Media"
        codec_dir.mkdir(parents=True, exist_ok=True)
        (codec_dir / "CodecImports.swift").write_text(
            "import TaptionDav1d\nimport TaptionWebMCodecs\n", encoding="utf-8"
        )
        docs_dir = root / "docs"
        quality_dir = docs_dir / "quality_validation"
        quality_dir.mkdir(parents=True, exist_ok=True)
        (quality_dir / "test_result.md").write_text(docs_text, encoding="utf-8")
        if evidence is not None:
            evidence_dir = root / "ios/Reports/ValidationEvidence"
            evidence_dir.mkdir(parents=True, exist_ok=True)
            (evidence_dir / "software_codec_release_gate.json").write_text(
                json.dumps(evidence),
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

    def write_ref(self, root: Path, relative_path: str) -> None:
        path = root / relative_path
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("proof\n", encoding="utf-8")

    def test_current_repo_detects_pinned_permissive_runtime(self) -> None:
        completed = run_audit()

        self.assertEqual(completed.returncode, 0, completed.stderr)
        result = json.loads(completed.stdout)
        self.assertTrue(result["runtime_dependency_present"])
        self.assertFalse(result["release_ready"])
        self.assertTrue(result["gates"]["source_hashes_match"])
        self.assertTrue(result["gates"]["framework_hashes_match"])
        self.assertTrue(result["gates"]["framework_bundle_metadata_present"])
        self.assertTrue(result["gates"]["notice_manifest_covers_source_directory"])
        self.assertTrue(result["gates"]["notice_index_complete"])
        self.assertTrue(result["gates"]["no_vlc_or_ffmpeg_runtime"])
        self.assertTrue(result["gates"]["app_help_notice_present"])
        self.assertEqual(result["facts"]["missing_catalog_notice_files"], [])
        self.assertEqual(result["facts"]["forbidden_graph_tokens"], [])
        for notice_name in [
            "WebRTCAPM-LICENSE.txt",
            "WebRTCAPM-PATENTS.txt",
            "WebRTCAPM-Abseil-LICENSE.txt",
            "WebRTCAPM-RNNoise-LICENSE.txt",
            "FluidAudio-Apache-2.0.txt",
            "FluidAudio-fastcluster-BSD-2-Clause.txt",
            "FluidAudio-VBx-Apache-2.0.txt",
            "FluidInference-Speaker-Diarization-CC-BY-4.0.txt",
        ]:
            self.assertIn(
                f"ios/Taption/Resources/ThirdPartyNotices/{notice_name}",
                result["facts"]["notice_files"],
            )

    def test_require_release_ready_stays_open_until_new_runtime_approvals_and_device_proof(self) -> None:
        completed = run_audit("--require-release-ready")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["release_ready"])
        self.assertFalse(result["gates"]["real_device_proof_pass"])
        self.assertIn("real_device_proof_pass", result["missing_gates"])
        self.assertIn("release_ready_intent_true", result["missing_gates"])
        self.assertIn("license_notice_approved", result["missing_gates"])
        self.assertIn("binary_size_review_approved", result["missing_gates"])
        self.assertIn("app_store_review_approved", result["missing_gates"])
        self.assertNotIn("app_help_notice_present", result["missing_gates"])
        self.assertTrue(result["gates"]["app_help_notice_present"])

    def test_audit_output_names_required_release_gates(self) -> None:
        completed = run_audit()

        result = json.loads(completed.stdout)
        for gate_name in [
            "release_ready_intent_true",
            "codec_runtime_matches",
            "source_hashes_match",
            "framework_hashes_match",
            "framework_bundle_metadata_present",
            "notice_files_present",
            "notice_manifest_covers_source_directory",
            "notice_index_complete",
            "no_vlc_or_ffmpeg_runtime",
            "license_notice_approved",
            "binary_size_review_approved",
            "app_store_review_approved",
            "real_device_proof_pass",
            "app_help_notice_present",
        ]:
            self.assertIn(gate_name, result["gates"])

    def test_artifact_notice_gate_checks_every_named_notice(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            artifact_root = Path(temp) / "Taption.app"
            shutil.copytree(
                REPO_ROOT / "ios/Taption/Resources/ThirdPartyNotices",
                artifact_root,
            )

            complete = run_audit("--artifact-root", str(artifact_root))
            complete_result = json.loads(complete.stdout)
            self.assertTrue(complete_result["gates"]["artifact_notice_files_present"])

            missing_name = "WebRTCAPM-RNNoise-LICENSE.txt"
            (artifact_root / missing_name).unlink()
            incomplete = run_audit("--artifact-root", str(artifact_root))
            incomplete_result = json.loads(incomplete.stdout)

        self.assertFalse(incomplete_result["gates"]["artifact_notice_files_present"])
        self.assertIn(
            missing_name,
            incomplete_result["gate_details"]["artifact_notice_files_present"]["missing_files"],
        )

    def test_notice_index_must_disclose_optional_diarization_boundary(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root, include_codec_surface=True)
            index_path = (
                root
                / "ios/Taption/Resources/ThirdPartyNotices/"
                "Taption-Third-Party-Notice-Index.txt"
            )
            index_text = index_path.read_text(encoding="utf-8")
            index_path.write_text(
                index_text.replace(
                    "downloaded only after the user chooses this engine",
                    "available to the runtime",
                ),
                encoding="utf-8",
            )

            completed = run_audit_for_repo(root)

        result = json.loads(completed.stdout)
        self.assertFalse(result["gates"]["notice_index_complete"])
        self.assertIn(
            "downloaded only after the user chooses this engine",
            result["gate_details"]["notice_index_complete"]["missing_tokens"],
        )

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
            "codec_runtime": "dav1d-1.5.2+libwebm-1.0.0.32+libvpx-1.15.2+opus-1.5.2+apple-hevc-aac",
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
            self.write_fixture_repo(root, evidence=evidence, include_codec_surface=True)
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

    def test_missing_framework_bundle_version_keeps_runtime_gate_open(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root, include_codec_surface=True)
            info_path = (
                root
                / "ios/Packages/TaptionDav1d/TaptionDav1d.xcframework/ios-arm64/"
                "TaptionDav1d.framework/Info.plist"
            )
            text = info_path.read_text(encoding="utf-8")
            text = text.replace("<key>CFBundleVersion</key><string>1</string>", "")
            info_path.write_text(text, encoding="utf-8")

            completed = run_audit_for_repo(root)

        result = json.loads(completed.stdout)
        self.assertFalse(result["runtime_dependency_present"])
        self.assertFalse(result["gates"]["framework_bundle_metadata_present"])

    def test_approved_status_without_existing_refs_stays_open(self) -> None:
        evidence = {
            "schema_version": 1,
            "release_ready_intent": True,
            "codec_runtime": "dav1d-1.5.2+libwebm-1.0.0.32+libvpx-1.15.2+opus-1.5.2+apple-hevc-aac",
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
            evidence_dir = root / "ios/Reports/ValidationEvidence"
            evidence_dir.mkdir(parents=True, exist_ok=True)
            (evidence_dir / "software_codec_release_gate.json").write_text("{", encoding="utf-8")

            completed = run_audit_for_repo(root, "--require-release-ready")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["facts"]["release_evidence_schema_valid"])
        self.assertFalse(result["release_ready"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
