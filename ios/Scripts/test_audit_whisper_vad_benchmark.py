#!/usr/bin/env python3

from __future__ import annotations

import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/audit_whisper_vad_benchmark.py"
CURRENT_MANIFEST = (
    REPO_ROOT
    / ".agents/skills/taption-speech-ai/references/whisper-vad-benchmark-gate.json"
)
VARIANTS = (
    "baseline_no_vad_windows",
    "vad_raw_windows",
    "vad_overlap_merge_windows",
)


def sha256_text(value: str) -> str:
    return hashlib.sha256(value.encode("utf-8")).hexdigest()


def run_audit(manifest: Path, *args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [
            sys.executable,
            str(SCRIPT),
            "--repo-root",
            str(REPO_ROOT),
            "--manifest",
            str(manifest),
            *args,
        ],
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )


class WhisperVADBenchmarkAuditTests(unittest.TestCase):
    def write_proof_log(
        self,
        root: Path,
        name: str,
        *,
        vad_policy: str | None,
        simulate_user_edit: bool = False,
    ) -> Path:
        path = root / f"{name}.jsonl"
        completed = {
            "event": "whisper_progressive_proof_completed",
            "status": "ok",
            "failures": [],
            "simulate_user_edit": simulate_user_edit,
        }
        if vad_policy is not None:
            completed["vad_policy"] = vad_policy
            completed["vad_window_policy"] = vad_policy
        path.write_text(
            json.dumps({"event": "whisper_progressive_proof_requested", "status": "started"}) + "\n"
            + json.dumps(completed)
            + "\n",
            encoding="utf-8",
        )
        return path

    def write_raw_stall_diagnostic_proof_log(self, root: Path) -> Path:
        path = root / "vad_raw_windows_stalled.jsonl"
        records = [
            {
                "event": "whisper_progressive_proof_requested",
                "status": "started",
                "proof_vad_policy": "raw",
                "vad_benchmark_variant_id": "vad_raw_windows",
                "simulate_user_edit": True,
                "duration_sec": 300,
            },
            {
                "event": "whisper_progressive_proof_prewarm_completed",
                "status": "ok",
            },
            {
                "event": "whisper_progressive_placeholder_timeline_installed",
                "status": "ok",
            },
            {
                "event": "whisper_progressive_review_snapshot",
                "status": "ok",
                "window_sequence": 2,
                "planned_window_count": 134,
                "generated_through": 4.5,
                "progress_fraction": 0.015,
                "visible_draft_snapshot_count": 0,
                "recognized_subtitle_count": 0,
                "timestamp": "2026-07-03T17:10:07.000Z",
            },
            {
                "event": "whisper_progressive_proof_user_edit_simulated",
                "status": "ok",
                "edited_text_hash_matches": True,
            },
            {
                "event": "whisper_progressive_review_snapshot",
                "status": "ok",
                "window_sequence": 25,
                "planned_window_count": 134,
                "generated_through": 67.9725,
                "progress_fraction": 0.226575,
                "visible_draft_snapshot_count": 21,
                "recognized_subtitle_count": 5,
                "timestamp": "2026-07-03T17:10:12.268Z",
            },
        ]
        path.write_text(
            "".join(json.dumps(record, sort_keys=True) + "\n" for record in records),
            encoding="utf-8",
        )
        return path

    def write_fixture(
        self,
        root: Path,
        *,
        vad_raw_wer: float = 0.0,
        vad_overlap_drift: float = 0.08,
        vad_status: str = "complete",
        vad_elapsed: float = 0.8,
        same_model: bool = True,
        include_reference: bool = True,
        selected_default: str = "vad_overlap_merge_windows",
        row_policy_overrides: dict[str, str] | None = None,
        proof_policy_overrides: dict[str, str | None] | None = None,
        simulate_user_edit: bool = False,
    ) -> Path:
        reference_text = "안전하고 조용한 소형 SUV 주행 성능을 확인합니다"
        hypothesis_text = "안전하고 조용한 소형 SUV 주행 성능을 확인합니다"
        reference_path = root / "reference.txt"
        hypothesis_path = root / "hypothesis.txt"
        if include_reference:
            reference_path.write_text(reference_text, encoding="utf-8")
        hypothesis_path.write_text(hypothesis_text, encoding="utf-8")

        variants: dict[str, dict] = {}
        for variant_id in VARIANTS:
            is_vad = variant_id != "baseline_no_vad_windows"
            default_policy = {
                "baseline_no_vad_windows": "disabled",
                "vad_raw_windows": "raw",
                "vad_overlap_merge_windows": "overlap_merge",
            }[variant_id]
            row_policy = (row_policy_overrides or {}).get(variant_id, default_policy)
            proof_policy = (proof_policy_overrides or {}).get(variant_id, default_policy)
            elapsed = {
                "baseline_no_vad_windows": 120.0,
                "vad_raw_windows": 96.0,
                "vad_overlap_merge_windows": 92.0,
            }[variant_id]
            wer = 0.0
            drift = 0.08
            if variant_id == "vad_raw_windows":
                wer = vad_raw_wer
            if variant_id == "vad_overlap_merge_windows":
                drift = vad_overlap_drift
            variants[variant_id] = {
                "status": "ok",
                "proof_log": str(
                    self.write_proof_log(
                        root,
                        variant_id,
                        vad_policy=proof_policy,
                        simulate_user_edit=simulate_user_edit,
                    )
                ),
                "hypothesis_transcript_path": str(hypothesis_path),
                "hypothesis_transcript_sha256": sha256_text(hypothesis_text),
                "media_sha256": "media-sha",
                "duration_sec": 300.0,
                "clip_start_sec": 0.0,
                "clip_end_sec": 300.0,
                "language_code": "ko-KR",
                "audio_preprocessing_mode": "shared_clip_audio_cache",
                "model_id": "large_multilingual" if same_model or variant_id != "vad_raw_windows" else "small_multilingual",
                "runtime_variant": "openai_whisper-large-v3",
                "device_id": "fixture-device",
                "window_strategy": {
                    "baseline_no_vad_windows": "fixed_windows",
                    "vad_raw_windows": "vad_raw_windows",
                    "vad_overlap_merge_windows": "vad_windows_with_overlap_merge",
                }[variant_id],
                "vad_policy": row_policy,
                "vad_status": vad_status if is_vad else "disabled",
                "vad_runtime_status": vad_status if is_vad else "disabled",
                "runtime_vad_elapsed_sec": vad_elapsed if is_vad else 0.0,
                "vad_segment_count": 4 if is_vad else 0,
                "wer": wer,
                "cer": 0.0,
                "word_error_count": 0,
                "char_error_count": 0,
                "missed_speech_range_count": 0,
                "speech_coverage_ratio": 1.0,
                "timestamp_drift_p50_sec": 0.04,
                "timestamp_drift_p95_sec": drift,
                "timestamp_drift_max_sec": 0.10,
                "first_visible_draft_latency_sec": 4.0,
                "elapsed_sec": elapsed,
                "runtime_transcription_elapsed_sec": 3.0,
                "runtime_window_elapsed_sec": 4.0,
                "whisper_real_time_factor": 0.08,
                "recognized_subtitle_count": 72,
                "process_rss_peak_bytes": 220_000_000,
                "peak_memory_mb": 210.0,
            }

        manifest_path = root / "whisper_vad_benchmark.json"
        manifest_path.write_text(
            json.dumps(
                {
                    "schema_version": "taption.whisper_vad_benchmark.v1",
                    "benchmark_id": "fixture",
                    "selected_default_variant": selected_default,
                    "reference": {
                        "status": "accepted" if include_reference else "missing",
                        "path": str(reference_path),
                        "sha256": sha256_text(reference_text),
                    },
                    "tolerances": {
                        "max_wer_regression": 0.0,
                        "max_cer_regression": 0.0,
                        "max_timestamp_drift_p95_regression_sec": 0.0,
                        "max_timestamp_drift_max_regression_sec": 0.0,
                        "timestamp_drift_max_ceiling_sec": 0.12,
                    },
                    "variants": variants,
                },
                ensure_ascii=False,
                indent=2,
                sort_keys=True,
            ),
            encoding="utf-8",
        )
        return manifest_path

    def write_timed_transcript(self, path: Path, rows: list[dict]) -> str:
        payload = {
            "schema_version": "taption.whisper_progressive_hypothesis.v1",
            "row_count": len(rows),
            "rows": rows,
        }
        text = json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True)
        path.write_text(text, encoding="utf-8")
        return sha256_text(text)

    def rows_for_text(self, text: str, *, shift: float = 0.0) -> list[dict]:
        words = text.split()
        first = " ".join(words[:2])
        second = " ".join(words[2:])
        return [
            {
                "duration": 1.0,
                "end": 1.0 + shift,
                "start": 0.0 + shift,
                "state": "stable_draft",
                "text": first,
            },
            {
                "duration": 1.0,
                "end": 2.0 + shift,
                "start": 1.0 + shift,
                "state": "stable_draft",
                "text": second,
            },
        ]

    def write_transcript_scoring_fixture(
        self,
        root: Path,
        *,
        raw_text: str = "alpha beta gamma",
        overlap_shift: float = 0.0,
        selected_default: str = "vad_overlap_merge_windows",
        reported_quality_overrides: dict[str, dict[str, float]] | None = None,
    ) -> Path:
        reference_text = "alpha beta gamma"
        reference_path = root / "reference.txt"
        reference_path.write_text(reference_text, encoding="utf-8")
        reference_timed_path = root / "reference-timed.json"
        reference_timed_sha = self.write_timed_transcript(
            reference_timed_path,
            self.rows_for_text(reference_text),
        )

        variants: dict[str, dict] = {}
        for variant_id in VARIANTS:
            is_vad = variant_id != "baseline_no_vad_windows"
            policy = {
                "baseline_no_vad_windows": "disabled",
                "vad_raw_windows": "raw",
                "vad_overlap_merge_windows": "overlap_merge",
            }[variant_id]
            hypothesis_text = reference_text
            shift = 0.0
            if variant_id == "vad_raw_windows":
                hypothesis_text = raw_text
            if variant_id == "vad_overlap_merge_windows":
                shift = overlap_shift
            hypothesis_path = root / f"{variant_id}-hypothesis.txt"
            hypothesis_path.write_text(hypothesis_text, encoding="utf-8")
            timed_path = root / f"{variant_id}-hypothesis-timed.json"
            timed_sha = self.write_timed_transcript(
                timed_path,
                self.rows_for_text(hypothesis_text, shift=shift),
            )
            variants[variant_id] = {
                "status": "ok",
                "proof_log": str(self.write_proof_log(root, variant_id, vad_policy=policy)),
                "hypothesis_transcript_path": str(hypothesis_path),
                "hypothesis_transcript_sha256": sha256_text(hypothesis_text),
                "hypothesis_timed_transcript_path": str(timed_path),
                "hypothesis_timed_transcript_sha256": timed_sha,
                "media_sha256": "media-sha",
                "duration_sec": 300.0,
                "clip_start_sec": 0.0,
                "clip_end_sec": 300.0,
                "language_code": "en-US",
                "audio_preprocessing_mode": "shared_clip_audio_cache",
                "model_id": "large_multilingual",
                "runtime_variant": "openai_whisper-large-v3",
                "device_id": "fixture-device",
                "window_strategy": {
                    "baseline_no_vad_windows": "fixed_windows",
                    "vad_raw_windows": "vad_raw_windows",
                    "vad_overlap_merge_windows": "vad_windows_with_overlap_merge",
                }[variant_id],
                "vad_policy": policy,
                "vad_status": "complete" if is_vad else "disabled",
                "vad_runtime_status": "complete" if is_vad else "disabled",
                "runtime_vad_elapsed_sec": 0.8 if is_vad else 0.0,
                "vad_segment_count": 4 if is_vad else 0,
                "elapsed_sec": {
                    "baseline_no_vad_windows": 12.0,
                    "vad_raw_windows": 10.0,
                    "vad_overlap_merge_windows": 11.0,
                }[variant_id],
            }
            variants[variant_id].update((reported_quality_overrides or {}).get(variant_id, {}))

        manifest_path = root / "whisper_vad_scoring_benchmark.json"
        manifest_path.write_text(
            json.dumps(
                {
                    "schema_version": "taption.whisper_vad_benchmark.v1",
                    "benchmark_id": "fixture-transcript-scoring",
                    "selected_default_variant": selected_default,
                    "reference": {
                        "status": "accepted",
                        "path": str(reference_path),
                        "sha256": sha256_text(reference_text),
                        "timed_transcript_path": str(reference_timed_path),
                        "timed_transcript_sha256": reference_timed_sha,
                    },
                    "tolerances": {
                        "max_wer_regression": 0.0,
                        "max_cer_regression": 0.0,
                        "max_timestamp_drift_p95_regression_sec": 0.0,
                        "max_timestamp_drift_max_regression_sec": 0.0,
                        "max_missed_speech_range_regression": 0.0,
                        "max_speech_coverage_regression": 0.0,
                        "timestamp_drift_max_ceiling_sec": 0.12,
                    },
                    "variants": variants,
                },
                ensure_ascii=False,
                indent=2,
                sort_keys=True,
            ),
            encoding="utf-8",
        )
        return manifest_path

    def test_accepts_complete_equal_accuracy_faster_vad(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = self.write_fixture(Path(temp))
            completed = run_audit(manifest, "--require-no-vad-accuracy-regression")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "accepted")
        self.assertTrue(payload["accepted"])

    def test_rejects_faster_vad_with_worse_wer(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = self.write_transcript_scoring_fixture(
                Path(temp),
                raw_text="alpha beta delta",
                selected_default="baseline_no_vad_windows",
            )
            completed = run_audit(manifest)

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertIn("vad_raw_windows:vad_faster_but_quality_regressed", payload["failures"])

    def test_rejects_faster_vad_with_worse_timestamp_drift(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = self.write_fixture(Path(temp), vad_overlap_drift=0.09, selected_default="baseline_no_vad_windows")
            completed = run_audit(manifest)

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertIn("vad_overlap_merge_windows:vad_faster_but_quality_regressed", payload["failures"])

    def test_rejects_missing_reference_transcript_for_accepted_gate(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = self.write_fixture(Path(temp), include_reference=False)
            completed = run_audit(manifest, "--require-accepted")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertIn("reference_transcript_file_missing", payload["blockers"])

    def test_rejects_variant_model_mismatch(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = self.write_fixture(Path(temp), same_model=False)
            completed = run_audit(manifest)

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertIn("variant_model_id_mismatch", payload["failures"])

    def test_rejects_incomplete_vad_runtime_fields(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = self.write_fixture(Path(temp), vad_status="pending", vad_elapsed=0.0)
            completed = run_audit(manifest)

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertIn("vad_raw_windows:vad_status_not_complete", payload["failures"])
        self.assertIn("vad_raw_windows:runtime_vad_elapsed_sec_not_positive", payload["failures"])

    def test_accepts_policy_aliases_after_normalization(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = self.write_fixture(
                Path(temp),
                row_policy_overrides={
                    "baseline_no_vad_windows": "duration_windows",
                    "vad_raw_windows": "enabled_raw",
                    "vad_overlap_merge_windows": "enabled_overlap_merge",
                },
            )
            completed = run_audit(manifest, "--require-no-vad-accuracy-regression")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["variant_summaries"]["vad_raw_windows"]["vad_policy"], "raw")
        self.assertEqual(
            payload["variant_summaries"]["vad_overlap_merge_windows"]["vad_policy"],
            "overlap_merge",
        )

    def test_rejects_missing_proof_log_policy_for_completed_variant(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = self.write_fixture(
                Path(temp),
                proof_policy_overrides={"vad_raw_windows": None},
                selected_default="baseline_no_vad_windows",
            )
            completed = run_audit(manifest)

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertIn("vad_raw_windows:proof_log_vad_policy_missing", payload["failures"])

    def test_rejects_proof_log_policy_mismatch(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = self.write_fixture(
                Path(temp),
                proof_policy_overrides={"vad_raw_windows": "overlap_merge"},
                selected_default="baseline_no_vad_windows",
            )
            completed = run_audit(manifest)

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertIn("vad_raw_windows:proof_log_vad_policy_mismatch", payload["failures"])

    def test_rejects_raw_selected_default_even_when_quality_equal(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = self.write_fixture(Path(temp), selected_default="vad_raw_windows")
            completed = run_audit(manifest)

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertIn("selected_default_vad_raw_windows_not_allowed", payload["failures"])

    def test_rejects_simulated_edit_proofs_for_accuracy_benchmark(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = self.write_fixture(Path(temp), simulate_user_edit=True)
            completed = run_audit(manifest)

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertIn("baseline_no_vad_windows:simulate_user_edit_not_false", payload["failures"])
        self.assertIn("vad_raw_windows:simulate_user_edit_not_false", payload["failures"])
        self.assertIn("vad_overlap_merge_windows:simulate_user_edit_not_false", payload["failures"])

    def test_computes_transcript_grounded_metrics_when_reported_metrics_missing(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = self.write_transcript_scoring_fixture(Path(temp))
            completed = run_audit(manifest, "--require-no-vad-accuracy-regression")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        baseline = payload["variant_summaries"]["baseline_no_vad_windows"]
        self.assertEqual(payload["status"], "accepted")
        self.assertEqual(baseline["quality"]["wer"], 0.0)
        self.assertEqual(baseline["quality"]["cer"], 0.0)
        self.assertEqual(baseline["quality"]["timestamp_drift_max_sec"], 0.0)
        self.assertEqual(baseline["quality"]["speech_coverage_ratio"], 1.0)
        self.assertEqual(baseline["quality_sources"]["wer"], "computed_transcript")
        self.assertEqual(
            baseline["transcript_scoring"]["method"],
            "levenshtein_text_and_row_order_timestamp_alignment",
        )

    def test_rejects_computed_faster_vad_with_worse_wer(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = self.write_transcript_scoring_fixture(
                Path(temp),
                raw_text="alpha beta delta",
                selected_default="baseline_no_vad_windows",
            )
            completed = run_audit(manifest)

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertIn("vad_raw_windows:vad_faster_but_quality_regressed", payload["failures"])
        self.assertEqual(
            payload["variant_summaries"]["vad_raw_windows"]["quality_sources"]["wer"],
            "computed_transcript",
        )

    def test_rejects_computed_timestamp_drift_ceiling(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = self.write_transcript_scoring_fixture(
                Path(temp),
                overlap_shift=0.13,
                selected_default="baseline_no_vad_windows",
            )
            completed = run_audit(manifest)

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertIn("vad_overlap_merge_windows:timestamp_drift_max_sec_exceeds_ceiling", payload["failures"])

    def test_rejects_reported_metric_that_disagrees_with_computed_transcript_score(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = self.write_transcript_scoring_fixture(
                Path(temp),
                raw_text="alpha beta delta",
                selected_default="baseline_no_vad_windows",
                reported_quality_overrides={
                    "vad_raw_windows": {
                        "wer": 0.0,
                    },
                },
            )
            completed = run_audit(manifest)

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        raw = payload["variant_summaries"]["vad_raw_windows"]
        self.assertIn("vad_raw_windows:wer_reported_computed_mismatch", payload["failures"])
        self.assertEqual(raw["quality_reported"]["wer"], 0.0)
        self.assertAlmostEqual(raw["quality_computed"]["wer"], 1 / 3)
        self.assertAlmostEqual(raw["quality"]["wer"], 1 / 3)
        self.assertEqual(raw["quality_sources"]["wer"], "computed_transcript")
        self.assertEqual(raw["quality_mismatches"][0]["metric"], "wer")

    def test_rejects_reported_timestamp_drift_that_disagrees_with_computed_score(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = self.write_transcript_scoring_fixture(
                Path(temp),
                overlap_shift=0.02,
                selected_default="baseline_no_vad_windows",
                reported_quality_overrides={
                    "vad_overlap_merge_windows": {
                        "timestamp_drift_max_sec": 0.0,
                    },
                },
            )
            completed = run_audit(manifest)

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        overlap = payload["variant_summaries"]["vad_overlap_merge_windows"]
        self.assertIn(
            "vad_overlap_merge_windows:timestamp_drift_max_sec_reported_computed_mismatch",
            payload["failures"],
        )
        self.assertEqual(overlap["quality_reported"]["timestamp_drift_max_sec"], 0.0)
        self.assertAlmostEqual(overlap["quality_computed"]["timestamp_drift_max_sec"], 0.02)
        self.assertAlmostEqual(overlap["quality"]["timestamp_drift_max_sec"], 0.02)
        self.assertEqual(overlap["quality_sources"]["timestamp_drift_max_sec"], "computed_transcript")

    def test_accepts_reported_metric_within_computed_tolerance(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = self.write_transcript_scoring_fixture(
                Path(temp),
                reported_quality_overrides={
                    "baseline_no_vad_windows": {
                        "wer": 0.0000005,
                    },
                },
            )
            completed = run_audit(manifest, "--require-no-vad-accuracy-regression")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        baseline = payload["variant_summaries"]["baseline_no_vad_windows"]
        self.assertEqual(baseline["quality_mismatches"], [])
        self.assertEqual(baseline["quality_reported"]["wer"], 0.0000005)
        self.assertEqual(baseline["quality"]["wer"], 0.0)

    def test_current_repo_manifest_is_accounted_but_not_accepted(self) -> None:
        completed = run_audit(CURRENT_MANIFEST, "--require-accounted")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "blocked")
        self.assertTrue(payload["all_required_variants_accounted"])
        self.assertFalse(payload["accepted"])

    def test_structures_raw_stall_diagnostic_proof_log_for_stalled_variant(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            manifest = self.write_fixture(
                root,
                selected_default="baseline_no_vad_windows",
            )
            payload = json.loads(manifest.read_text(encoding="utf-8"))
            raw_variant = payload["variants"]["vad_raw_windows"]
            raw_variant["status"] = "stalled_diagnostic"
            raw_variant["proof_log"] = ""
            raw_variant["raw_stall_diagnostic_proof_log"] = str(
                self.write_raw_stall_diagnostic_proof_log(root)
            )
            raw_variant["hypothesis_transcript_path"] = ""
            raw_variant["hypothesis_transcript_sha256"] = ""
            manifest.write_text(json.dumps(payload, indent=2, sort_keys=True), encoding="utf-8")

            completed = run_audit(manifest, "--require-accounted")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        result = json.loads(completed.stdout)
        raw_summary = result["variant_summaries"]["vad_raw_windows"]
        diagnostic = raw_summary["raw_stall_diagnostic_proof_log"]
        self.assertEqual(result["status"], "blocked")
        self.assertTrue(result["safely_blocked"])
        self.assertFalse(result["accepted"])
        self.assertTrue(diagnostic["exists"])
        self.assertEqual(diagnostic["line_count"], 6)
        self.assertEqual(diagnostic["invalid_json_lines"], [])
        self.assertTrue(diagnostic["requested_seen"])
        self.assertEqual(diagnostic["requested_status"], "started")
        self.assertEqual(diagnostic["requested_vad_policy"], "raw")
        self.assertEqual(diagnostic["requested_variant_id"], "vad_raw_windows")
        self.assertTrue(diagnostic["simulate_user_edit_requested"])
        self.assertTrue(diagnostic["prewarm_completed_seen"])
        self.assertTrue(diagnostic["placeholder_installed_seen"])
        self.assertEqual(diagnostic["review_snapshot_count"], 2)
        self.assertEqual(diagnostic["user_edit_simulated_count"], 1)
        self.assertTrue(diagnostic["simulated_edit_hash_matches"])
        self.assertFalse(diagnostic["completed_seen"])
        self.assertEqual(diagnostic["requested_duration_sec"], 300)
        self.assertEqual(diagnostic["max_planned_window_count"], 134)
        self.assertEqual(diagnostic["max_window_sequence"], 25)
        self.assertEqual(diagnostic["remaining_window_count"], 109)
        self.assertAlmostEqual(diagnostic["window_completion_ratio"], 25 / 134)
        self.assertEqual(diagnostic["max_generated_through_sec"], 67.9725)
        self.assertAlmostEqual(diagnostic["generated_through_ratio"], 67.9725 / 300)
        self.assertEqual(diagnostic["max_progress_fraction"], 0.226575)
        self.assertAlmostEqual(diagnostic["planned_windows_per_minute"], 26.8)
        self.assertAlmostEqual(
            diagnostic["observed_windows_per_generated_minute"],
            25 / (67.9725 / 60),
        )
        self.assertEqual(diagnostic["fragmentation_status"], "pathological_window_count")
        self.assertEqual(diagnostic["max_visible_draft_snapshot_count"], 21)
        self.assertEqual(diagnostic["max_recognized_subtitle_count"], 5)
        self.assertEqual(diagnostic["last_event"], "whisper_progressive_review_snapshot")
        self.assertEqual(diagnostic["last_status"], "ok")
        self.assertEqual(diagnostic["last_timestamp"], "2026-07-03T17:10:12.268Z")
        self.assertEqual(diagnostic["failures"], [])
        self.assertEqual(diagnostic["blockers"], [])

    def test_raw_stall_diagnostic_log_does_not_satisfy_completed_proof_gate(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            manifest = self.write_fixture(root)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
            raw_variant = payload["variants"]["vad_raw_windows"]
            raw_variant["status"] = "stalled_diagnostic"
            raw_variant["proof_log"] = ""
            raw_variant["raw_stall_diagnostic_proof_log"] = str(
                self.write_raw_stall_diagnostic_proof_log(root)
            )
            manifest.write_text(json.dumps(payload, indent=2, sort_keys=True), encoding="utf-8")

            completed = run_audit(manifest, "--require-accepted")

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertFalse(result["accepted"])
        self.assertIn("vad_raw_windows:proof_log_missing", result["blockers"])
        self.assertFalse(
            result["variant_summaries"]["vad_raw_windows"]["proof_log"]["completed_ok"]
        )


if __name__ == "__main__":
    unittest.main(verbosity=2)
