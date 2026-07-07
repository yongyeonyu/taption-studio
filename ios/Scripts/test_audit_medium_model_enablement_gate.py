#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import textwrap
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/audit_medium_model_enablement_gate.py"

sys.path.insert(0, str(SCRIPT.parent))
import audit_medium_model_enablement_gate as medium_gate  # noqa: E402


VALID_MEDIUM_CHECKSUM = "3f2b6c9d1a4e5f708192a3b4c5d6e7f80112233445566778899aabbccddeeff00"
VALID_MEDIUM_CHECKSUM_ALGORITHM = "sha256-directory-v1"
VALID_MEDIUM_EXPECTED_BYTE_COUNT = 1542000123


def run_audit(repo_root: Path, *args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(SCRIPT), "--repo-root", str(repo_root), *args],
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )


class MediumModelEnablementGateAuditTests(unittest.TestCase):
    def write_fixture_repo(
        self,
        root: Path,
        *,
        runtime_supported: bool,
        manifest_download_proof: bool,
        relaunch_all_models_proof: bool,
        taption_manifest_entry_present: bool = True,
        expected_checksum_proof: bool = True,
        expected_byte_count_proof: bool = True,
        local_manifest_acceptance_code_proof: bool = True,
        medium_checksum_present: bool = True,
    ) -> None:
        catalog_path = root / "ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionModelCatalogStore.swift"
        catalog_path.parent.mkdir(parents=True, exist_ok=True)
        if medium_checksum_present:
            checksum_value = VALID_MEDIUM_CHECKSUM
            checksum_algorithm_value = VALID_MEDIUM_CHECKSUM_ALGORITHM
            expected_byte_count_value = VALID_MEDIUM_EXPECTED_BYTE_COUNT
        else:
            checksum_value = ""
            checksum_algorithm_value = ""
            expected_byte_count_value = 0
        catalog_path.write_text(
            textwrap.dedent(
                f"""\
                enum Fixture {{
                    static let descriptor = WhisperRecognitionModelDescriptor(
                        id: .mediumMultilingual,
                        displayName: "Medium Multilingual",
                        family: "Whisper",
                        runtimeVariant: "openai_whisper-medium",
                        modelRepository: "argmaxinc/whisperkit-coreml",
                        isMultilingual: true,
                        gate: .blockedUntilManifestProof,
                        requiresChecksum: true,
                        checksum: "{checksum_value}",
                        checksumAlgorithm: "{checksum_algorithm_value}",
                        expectedByteCount: {expected_byte_count_value},
                        isRuntimeDownloadSupported: {str(runtime_supported).lower()}
                    )
                }}
                """
            ),
            encoding="utf-8",
        )
        evidence_path = root / "docs/speech_stt/model_lifecycle_manifest_checksum_storage_20260702.json"
        evidence_path.parent.mkdir(parents=True, exist_ok=True)
        evidence_path.write_text(
            json.dumps(
                {
                    "manifest": {
                        "connected_ipad_manifest_accepted_download_proof_present": manifest_download_proof,
                        "taption_controlled_manifest_entry_present": taption_manifest_entry_present,
                        "expected_checksum_proof_present": expected_checksum_proof,
                        "expected_byte_count_proof_present": expected_byte_count_proof,
                        "local_manifest_acceptance_code_proof_present": local_manifest_acceptance_code_proof,
                    },
                    "device": {
                        "post_relaunch_small_medium_large_connected_ipad_proof_present": relaunch_all_models_proof,
                    },
                }
            ),
            encoding="utf-8",
        )

    def test_current_repo_is_safely_blocked(self) -> None:
        completed = run_audit(REPO_ROOT, "--require-blocked")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "blocked")
        self.assertFalse(payload["facts"]["medium_runtime_download_supported"])
        self.assertTrue(payload["facts"]["taption_controlled_manifest_entry_present"])
        self.assertTrue(payload["facts"]["local_manifest_acceptance_code_proof_present"])

    def test_flag_flip_without_connected_proof_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(
                root,
                runtime_supported=True,
                manifest_download_proof=False,
                relaunch_all_models_proof=False,
            )
            completed = run_audit(root)

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertFalse(payload["gates"]["runtime_enabled_requires_connected_manifest_download_proof"])
        self.assertFalse(payload["gates"]["runtime_enabled_requires_post_relaunch_all_models_proof"])

    def test_flag_flip_with_only_manifest_download_proof_still_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(
                root,
                runtime_supported=True,
                manifest_download_proof=True,
                relaunch_all_models_proof=False,
            )
            completed = run_audit(root)

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertTrue(payload["gates"]["runtime_enabled_requires_connected_manifest_download_proof"])
        self.assertFalse(payload["gates"]["runtime_enabled_requires_post_relaunch_all_models_proof"])

    def test_runtime_enabled_with_connected_proofs_but_missing_local_manifest_proof_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(
                root,
                runtime_supported=True,
                manifest_download_proof=True,
                relaunch_all_models_proof=True,
                expected_byte_count_proof=False,
            )
            completed = run_audit(root)

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertFalse(payload["accepted"])
        self.assertFalse(payload["facts"]["local_manifest_proof_present"])
        self.assertFalse(payload["gates"]["runtime_enabled_requires_expected_byte_count_proof"])
        self.assertTrue(payload["gates"]["runtime_enabled_requires_connected_manifest_download_proof"])
        self.assertTrue(payload["gates"]["runtime_enabled_requires_post_relaunch_all_models_proof"])

    def test_runtime_enabled_with_all_proof_is_accepted(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(
                root,
                runtime_supported=True,
                manifest_download_proof=True,
                relaunch_all_models_proof=True,
            )
            completed = run_audit(root, "--require-accepted")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "accepted")
        self.assertTrue(payload["accepted"])
        self.assertTrue(payload["facts"]["medium_descriptor_checksum_fields_present"])

    def test_medium_descriptor_checksum_fields_present_pure_function(self) -> None:
        present_block = (
            "id: .mediumMultilingual,\n"
            "requiresChecksum: true,\n"
            f'checksum: "{VALID_MEDIUM_CHECKSUM}",\n'
            f'checksumAlgorithm: "{VALID_MEDIUM_CHECKSUM_ALGORITHM}",\n'
            f"expectedByteCount: {VALID_MEDIUM_EXPECTED_BYTE_COUNT},\n"
            "isRuntimeDownloadSupported: true\n"
        )
        self.assertTrue(
            medium_gate.medium_descriptor_checksum_fields_present(present_block)
        )

        empty_checksum_block = (
            "id: .mediumMultilingual,\n"
            'checksum: "",\n'
            f'checksumAlgorithm: "{VALID_MEDIUM_CHECKSUM_ALGORITHM}",\n'
            f"expectedByteCount: {VALID_MEDIUM_EXPECTED_BYTE_COUNT},\n"
            "isRuntimeDownloadSupported: true\n"
        )
        self.assertFalse(
            medium_gate.medium_descriptor_checksum_fields_present(empty_checksum_block)
        )

        zero_byte_count_block = (
            "id: .mediumMultilingual,\n"
            f'checksum: "{VALID_MEDIUM_CHECKSUM}",\n'
            f'checksumAlgorithm: "{VALID_MEDIUM_CHECKSUM_ALGORITHM}",\n'
            "expectedByteCount: 0,\n"
            "isRuntimeDownloadSupported: true\n"
        )
        self.assertFalse(
            medium_gate.medium_descriptor_checksum_fields_present(zero_byte_count_block)
        )

        placeholder_algorithm_block = (
            "id: .mediumMultilingual,\n"
            f'checksum: "{VALID_MEDIUM_CHECKSUM}",\n'
            'checksumAlgorithm: "TBD",\n'
            f"expectedByteCount: {VALID_MEDIUM_EXPECTED_BYTE_COUNT},\n"
            "isRuntimeDownloadSupported: true\n"
        )
        self.assertFalse(
            medium_gate.medium_descriptor_checksum_fields_present(placeholder_algorithm_block)
        )

    def test_runtime_enabled_with_all_proof_but_empty_checksum_fields_blocks_accept(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(
                root,
                runtime_supported=True,
                manifest_download_proof=True,
                relaunch_all_models_proof=True,
                medium_checksum_present=False,
            )
            completed = run_audit(root, "--require-accepted")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertFalse(payload["accepted"])
        self.assertFalse(payload["facts"]["medium_descriptor_checksum_fields_present"])
        self.assertFalse(
            payload["gates"]["runtime_enabled_requires_medium_descriptor_checksum_fields"]
        )


if __name__ == "__main__":
    unittest.main(verbosity=2)
