#!/usr/bin/env python3

from __future__ import annotations

import importlib.util
import json
from pathlib import Path
import tempfile
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT_PATH = REPO_ROOT / "ios/Scripts/audit_external_model_provenance_gate.py"
SPEC = importlib.util.spec_from_file_location("external_model_gate", SCRIPT_PATH)
assert SPEC and SPEC.loader
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


class ExternalModelProvenanceGateTests(unittest.TestCase):
    def test_current_repo_without_generated_evidence_fails_closed(self) -> None:
        result = MODULE.audit(REPO_ROOT)
        self.assertEqual(result["status"], "failed")
        self.assertIn("generated_evidence_present", result["findings"])

    def _fixture(self) -> tuple[tempfile.TemporaryDirectory[str], Path]:
        temporary = tempfile.TemporaryDirectory()
        root = Path(temporary.name)
        evidence_path = root / MODULE.EVIDENCE_PATH
        evidence_path.parent.mkdir(parents=True)
        checksum = "a" * 64
        evidence = {
            "schema": "taption.external_model_provenance_candidates.v1",
            "status": "partially_accepted",
            "legal_acceptance_recorded": False,
            "candidates": {
                "medium_multilingual": {
                    "status": "internal_runtime_accepted",
                    "app_target_integration_allowed": True,
                    "runtime_download_allowed": True,
                    "public_release_allowed": False,
                    "conversion_artifact": {
                        "revision": "b" * 40,
                        "file_count": 20,
                        "total_byte_count": 1529654233,
                        "tree_manifest_sha256": checksum,
                        "bundle_checksum_sha256": checksum,
                        "model_card_license_field": None,
                        "large_weight_files": [
                            {"sha256": checksum, "byte_count": 1},
                            {"sha256": checksum, "byte_count": 2},
                            {"sha256": checksum, "byte_count": 3},
                        ],
                    },
                },
                "transnetv2": {
                    "status": "blocked",
                    "app_target_integration_allowed": False,
                    "coreml_conversion_allowed": False,
                    "revision": "c" * 40,
                    "source_archive_sha256": checksum,
                    "weight_files": [
                        {"sha256": checksum, "byte_count": 1},
                        {"sha256": checksum, "byte_count": 2},
                        {"sha256": checksum, "byte_count": 3},
                    ],
                    "training_data_commercial_diligence_status": "blocked",
                    "reported_training_sources": ["TRECVID IACC.3", "ClipShots"],
                },
            },
        }
        evidence_path.write_text(json.dumps(evidence), encoding="utf-8")
        action_path = root / MODULE.ACTION_PATH
        action_path.parent.mkdir(parents=True)
        action_path.write_text(
            "Medium model artifact and lifecycle gate\nTransNetV2 legal gate\n",
            encoding="utf-8",
        )
        (root / "ios/Taption").mkdir(parents=True)
        return temporary, root

    def test_rejects_unrecorded_medium_acceptance(self) -> None:
        temporary, root = self._fixture()
        with temporary:
            path = root / MODULE.EVIDENCE_PATH
            payload = json.loads(path.read_text(encoding="utf-8"))
            payload["candidates"]["medium_multilingual"]["status"] = "accepted"
            path.write_text(json.dumps(payload), encoding="utf-8")
            self.assertIn("medium_internal_runtime_accounted", MODULE.audit(root)["findings"])

    def test_rejects_transnet_app_target_integration(self) -> None:
        temporary, root = self._fixture()
        with temporary:
            source = root / "ios/Taption/TransNetRuntime.swift"
            source.write_text("struct TransNetV2Runtime {}", encoding="utf-8")
            self.assertIn(
                "no_transnet_app_target_integration", MODULE.audit(root)["findings"]
            )


if __name__ == "__main__":
    unittest.main()
