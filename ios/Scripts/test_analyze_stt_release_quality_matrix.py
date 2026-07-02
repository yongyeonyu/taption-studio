#!/usr/bin/env python3
from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("analyze_stt_release_quality_matrix.py")


class AnalyzeSTTReleaseQualityMatrixTests(unittest.TestCase):
    def write_log(
        self,
        directory: Path,
        name: str,
        *,
        subtitle_count: int = 20,
        recognized_subtitle_count: int = 18,
        include_prepare: bool = True,
        one_line_violation_count: int = 0,
        whisper_real_time_factor: float = 0.2,
    ) -> Path:
        record = {
            "audio_preprocessing_mode": "denoise_plus_clear_voice",
            "battery_delta_percent": 1.0,
            "cancellation_latency_sec": 0.5,
            "edit_responsiveness_p95_ms": 42.0,
            "elapsed_sec": 5.0,
            "event": "whisper_progressive_proof_completed",
            "first_visible_draft_latency_sec": 0.8,
            "language_code": "en",
            "media_filename": f"{name}.mp4",
            "media_ownership": "taption_owned",
            "media_sha256": "0" * 64,
            "one_line_violation_count": one_line_violation_count,
            "peak_memory_mb": 512.0,
            "playback_stutter_count": 0,
            "progress_visible": True,
            "progressive_update_count": 2,
            "proof_timing_baseline": "post_prepare_start",
            "recognized_subtitle_count": recognized_subtitle_count,
            "recognition_first_visible_draft_latency_sec": 0.8,
            "runtime_audio_extraction_elapsed_sec": 0.2,
            "runtime_transcription_elapsed_sec": 3.0,
            "runtime_window_elapsed_sec": 3.2,
            "scrub_stutter_count": 0,
            "snapshot_count": 3,
            "status": "ok",
            "subtitle_count": subtitle_count,
            "subtitle_duration_max_sec": 3.0,
            "subtitle_duration_min_sec": 0.5,
            "subtitle_duration_p50_sec": 1.5,
            "subtitle_duration_p95_sec": 2.8,
            "thermal_state_max": "nominal",
            "whisper_real_time_factor": whisper_real_time_factor,
        }
        if include_prepare:
            record["model_prepare_elapsed_sec"] = 0.0
        path = directory / f"{name}.jsonl"
        path.write_text(json.dumps(record, sort_keys=True) + "\n", encoding="utf-8")
        return path

    def run_analyzer(self, matrix: dict, repo_root: Path) -> subprocess.CompletedProcess[str]:
        matrix_path = repo_root / "matrix.json"
        matrix_path.write_text(json.dumps(matrix, sort_keys=True), encoding="utf-8")
        return subprocess.run(
            [
                sys.executable,
                str(SCRIPT),
                "--matrix",
                str(matrix_path),
                "--repo-root",
                str(repo_root),
            ],
            check=False,
            text=True,
            capture_output=True,
        )

    def base_matrix(self, proof_path: Path) -> dict:
        return {
            "schema": "test",
            "default_required_fields": [
                "media_ownership",
                "model_prepare_elapsed_sec",
                "subtitle_count",
                "recognized_subtitle_count",
                "subtitle_duration_p50_sec",
                "peak_memory_mb",
                "battery_delta_percent",
                "thermal_state_max",
                "cancellation_latency_sec",
                "playback_stutter_count",
                "scrub_stutter_count",
                "edit_responsiveness_p95_ms",
            ],
            "cases": [
                {
                    "id": "en_taption_owned_short",
                    "required": True,
                    "proof_log": str(proof_path),
                    "quality": {
                        "expected": {
                            "language_code": "en",
                            "media_ownership": "taption_owned",
                        },
                        "thresholds": {
                            "recognized_subtitle_count": {"min": 1},
                            "one_line_violation_count_max": {"max": 0},
                            "whisper_real_time_factor": {"max": 1.0},
                        },
                    },
                }
            ],
            "comparisons": [],
            "evidence_gates": [],
        }

    def test_matrix_passes_with_required_case(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            proof_path = self.write_log(root, "english-owned")
            result = self.run_analyzer(self.base_matrix(proof_path), root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["failures"], [])
        self.assertEqual(payload["case_passed_count"], 1)

    def test_rejects_missing_required_english_owned_proof(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            matrix = self.base_matrix(root / "unused.jsonl")
            matrix["cases"][0]["proof_log"] = ""
            result = self.run_analyzer(matrix, root)

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("case_en_taption_owned_short_missing_proof_log", payload["failures"])

    def test_rejects_filter_off_subtitle_count_delta(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline = self.write_log(root, "baseline", subtitle_count=20)
            candidate = self.write_log(root, "filter-off", subtitle_count=40)
            matrix = {
                "schema": "test",
                "default_required_fields": ["subtitle_count", "recognized_subtitle_count"],
                "cases": [
                    {"id": "baseline", "required": True, "proof_log": str(baseline)},
                    {"id": "candidate", "required": True, "proof_log": str(candidate)},
                ],
                "comparisons": [
                    {
                        "id": "filter_off_quality_delta",
                        "baseline_case_id": "baseline",
                        "candidate_case_id": "candidate",
                        "metrics": {
                            "subtitle_count": {"max_delta_ratio": 0.25}
                        },
                    }
                ],
                "evidence_gates": [],
            }
            result = self.run_analyzer(matrix, root)

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "comparison_filter_off_quality_delta_subtitle_count_delta_ratio_1.0_max_0.25",
            payload["failures"],
        )

    def test_rejects_missing_cold_prepare_field(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            proof_path = self.write_log(root, "missing-prepare", include_prepare=False)
            result = self.run_analyzer(self.base_matrix(proof_path), root)

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "case_en_taption_owned_short_missing_field_model_prepare_elapsed_sec",
            payload["failures"],
        )

    def test_rejects_missing_required_evidence_gate(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            proof_path = self.write_log(root, "english-owned")
            matrix = self.base_matrix(proof_path)
            matrix["evidence_gates"] = [
                {
                    "id": "release_wording_local_ml_resource",
                    "required": True,
                    "evidence_paths": [],
                }
            ]
            result = self.run_analyzer(matrix, root)

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "gate_release_wording_local_ml_resource_missing_evidence_path",
            payload["failures"],
        )

    def test_accepts_required_evidence_gate_with_expected_tokens(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            proof_path = self.write_log(root, "english-owned")
            evidence_path = root / "wording.md"
            evidence_path.write_text(
                "Downloaded models are local ML resource files, not executable code, "
                "and can be removed from the Auto Caption menu.",
                encoding="utf-8",
            )
            matrix = self.base_matrix(proof_path)
            matrix["evidence_gates"] = [
                {
                    "id": "release_wording_local_ml_resource",
                    "required": True,
                    "evidence_paths": ["wording.md"],
                    "expected_text_tokens": [
                        "local ML resource files",
                        "not executable code",
                        "Auto Caption menu",
                    ],
                }
            ]
            result = self.run_analyzer(matrix, root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        gate = payload["evidence_gates"][0]
        self.assertEqual(gate["id"], "release_wording_local_ml_resource")
        self.assertTrue(gate["passed"])

    def test_rejects_required_evidence_gate_when_expected_token_is_missing(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            proof_path = self.write_log(root, "english-owned")
            evidence_path = root / "stt2-softfail.jsonl"
            evidence_path.write_text(
                json.dumps(
                    {
                        "event": "whisper_progressive_proof_completed",
                        "stt2_candidate_enabled": True,
                        "stt2_runtime_status": "not_run",
                    },
                    sort_keys=True,
                )
                + "\n",
                encoding="utf-8",
            )
            matrix = self.base_matrix(proof_path)
            matrix["evidence_gates"] = [
                {
                    "id": "stt2_on_resource_and_soft_fail",
                    "required": True,
                    "evidence_paths": ["stt2-softfail.jsonl"],
                    "expected_text_tokens": [
                        "\"stt2_candidate_enabled\":true",
                        "\"stt2_status\":\"blocked\"",
                    ],
                }
            ]
            result = self.run_analyzer(matrix, root)

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            'gate_stt2_on_resource_and_soft_fail_missing_text_token_"stt2_status":"blocked"',
            payload["failures"],
        )

    def test_rejects_json_evidence_gate_when_expected_value_is_false(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            proof_path = self.write_log(root, "english-owned")
            evidence_path = root / "model-lifecycle.json"
            evidence_path.write_text(
                json.dumps(
                    {
                        "manifest": {
                            "taption_controlled_manifest_entry_present": False,
                        },
                        "storage": {
                            "partial_download_cleanup_proof_present": True,
                        },
                    },
                    sort_keys=True,
                ),
                encoding="utf-8",
            )
            matrix = self.base_matrix(proof_path)
            matrix["evidence_gates"] = [
                {
                    "id": "model_lifecycle_manifest_checksum_storage",
                    "required": True,
                    "evidence_paths": ["model-lifecycle.json"],
                    "expected_json": {
                        "manifest.taption_controlled_manifest_entry_present": True,
                        "storage.partial_download_cleanup_proof_present": True,
                    },
                }
            ]
            result = self.run_analyzer(matrix, root)

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "gate_model_lifecycle_manifest_checksum_storage_json_field_manifest.taption_controlled_manifest_entry_present_expected_True_actual_False",
            payload["failures"],
        )

    def test_accepts_json_evidence_gate_with_expected_values(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            proof_path = self.write_log(root, "english-owned")
            evidence_path = root / "model-lifecycle.json"
            evidence_path.write_text(
                json.dumps(
                    {
                        "manifest": {
                            "taption_controlled_manifest_entry_present": True,
                        },
                        "storage": {
                            "partial_download_cleanup_proof_present": True,
                        },
                    },
                    sort_keys=True,
                ),
                encoding="utf-8",
            )
            matrix = self.base_matrix(proof_path)
            matrix["evidence_gates"] = [
                {
                    "id": "model_lifecycle_manifest_checksum_storage",
                    "required": True,
                    "evidence_paths": ["model-lifecycle.json"],
                    "expected_json": {
                        "manifest.taption_controlled_manifest_entry_present": True,
                        "storage.partial_download_cleanup_proof_present": True,
                    },
                }
            ]
            result = self.run_analyzer(matrix, root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        gate = payload["evidence_gates"][0]
        self.assertEqual(gate["id"], "model_lifecycle_manifest_checksum_storage")
        self.assertTrue(gate["passed"])

    def test_rejects_local_manifest_acceptance_without_connected_download_proof(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            proof_path = self.write_log(root, "english-owned")
            evidence_path = root / "model-lifecycle.json"
            evidence_path.write_text(
                json.dumps(
                    {
                        "manifest": {
                            "local_manifest_acceptance_code_proof_present": True,
                            "connected_ipad_manifest_accepted_download_proof_present": False,
                        },
                    },
                    sort_keys=True,
                ),
                encoding="utf-8",
            )
            matrix = self.base_matrix(proof_path)
            matrix["evidence_gates"] = [
                {
                    "id": "model_lifecycle_manifest_checksum_storage",
                    "required": True,
                    "evidence_paths": ["model-lifecycle.json"],
                    "expected_json": {
                        "manifest.local_manifest_acceptance_code_proof_present": True,
                        "manifest.connected_ipad_manifest_accepted_download_proof_present": True,
                    },
                }
            ]
            result = self.run_analyzer(matrix, root)

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "gate_model_lifecycle_manifest_checksum_storage_json_field_manifest.connected_ipad_manifest_accepted_download_proof_present_expected_True_actual_False",
            payload["failures"],
        )


if __name__ == "__main__":
    unittest.main()
