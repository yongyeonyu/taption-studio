#!/usr/bin/env python3
from __future__ import annotations

import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("analyze_whisper_progressive_proof.py")
EDITED_TEXT_HASH = hashlib.sha256("test입니다 owner edit".encode("utf-8")).hexdigest()


class AnalyzeWhisperProgressiveProofTests(unittest.TestCase):
    def run_analyzer(self, records: list[dict], *args: str) -> subprocess.CompletedProcess[str]:
        with tempfile.TemporaryDirectory() as temp:
            log_path = Path(temp) / "whisper-progressive-proof.jsonl"
            summary_path = Path(temp) / "summary.json"
            log_path.write_text(
                "".join(json.dumps(record, sort_keys=True) + "\n" for record in records),
                encoding="utf-8",
            )
            return subprocess.run(
                [
                    sys.executable,
                    str(SCRIPT),
                    "--log",
                    str(log_path),
                    "--summary",
                    str(summary_path),
                    *args,
                ],
                check=False,
                text=True,
                capture_output=True,
            )

    def proof_records(self) -> list[dict]:
        return [
            {
                "event": "whisper_progressive_proof_requested",
                "simulate_user_edit": True,
                "status": "started",
            },
            {
                "duration_sec": 60,
                "event": "whisper_progressive_placeholder_timeline_installed",
                "placeholder_gap_count": 1,
                "placeholder_gap_coverage_sec": 60,
                "placeholder_latency_sec": 0.03,
                "status": "ok",
            },
            {
                "current_edited_text_hash": EDITED_TEXT_HASH,
                "edited_segment_found": True,
                "edited_segment_id": "11111111-1111-1111-1111-111111111111",
                "edited_text_hash": EDITED_TEXT_HASH,
                "edited_text_hash_algorithm": "sha256_utf8",
                "edited_text_hash_matches": True,
                "event": "whisper_progressive_proof_user_edit_simulated",
                "protected_row_count": 1,
                "recognition_stream_active": True,
                "status": "ok",
                "window_sequence": 1,
            },
            {
                "current_edited_text_hash": EDITED_TEXT_HASH,
                "edited_segment_found": True,
                "edited_segment_id": "11111111-1111-1111-1111-111111111111",
                "edited_text_hash": EDITED_TEXT_HASH,
                "edited_text_hash_algorithm": "sha256_utf8",
                "edited_text_hash_matches": True,
                "event": "whisper_progressive_review_snapshot",
                "is_final": False,
                "one_line_violation_count": 0,
                "progress_visible": True,
                "protected_row_count": 1,
                "status": "ok",
                "subtitle_count": 2,
                "window_sequence": 2,
            },
            {
                "current_edited_text_hash": EDITED_TEXT_HASH,
                "edited_segment_found": True,
                "edited_segment_id": "11111111-1111-1111-1111-111111111111",
                "edited_text_hash": EDITED_TEXT_HASH,
                "edited_text_hash_algorithm": "sha256_utf8",
                "edited_text_hash_matches": True,
                "event": "whisper_progressive_review_snapshot",
                "is_final": True,
                "one_line_violation_count": 0,
                "progress_visible": True,
                "protected_row_count": 1,
                "status": "ok",
                "subtitle_count": 2,
                "window_sequence": 3,
            },
            {
                "current_edited_text_hash": EDITED_TEXT_HASH,
                "edited_segment_found": True,
                "edited_segment_id": "11111111-1111-1111-1111-111111111111",
                "edited_text_hash": EDITED_TEXT_HASH,
                "edited_text_hash_algorithm": "sha256_utf8",
                "edited_text_hash_matches": True,
                "elapsed_sec": 5.2,
                "event": "whisper_progressive_proof_completed",
                "first_visible_draft_latency_sec": 4.2,
                "model_prepare_elapsed_sec": 0,
                "one_line_violation_count": 0,
                "prestart_prepare_elapsed_sec": 19.4,
                "progress_visible": True,
                "progressive_update_count": 2,
                "proof_prewarm_before_timer": True,
                "proof_timing_baseline": "post_prepare_start",
                "protected_row_count": 1,
                "recognized_subtitle_count": 2,
                "recognition_first_visible_draft_latency_sec": 1.4,
                "runtime_audio_extraction_elapsed_sec": 0.2,
                "runtime_batch_window_count": 2,
                "runtime_transcription_elapsed_sec": 1.3,
                "runtime_window_elapsed_sec": 1.6,
                "snapshot_count": 2,
                "status": "ok",
                "subtitle_count": 2,
                "visible_draft_snapshot_count": 2,
                "whisper_full_pipeline_elapsed_sec": 1.2,
                "whisper_real_time_factor": 0.08,
            },
        ]

    def strict_args(self) -> list[str]:
        return [
            "--require-ok",
            "--require-user-edit-simulated",
            "--require-edit-during-active-stream",
            "--require-later-protected-snapshot",
            "--require-final-protected-row",
            "--require-edited-text-hash-match",
            "--require-progress-visible",
            "--require-one-line-clean",
            "--require-placeholder-timeline",
            "--max-placeholder-latency-sec",
            "0.1",
            "--min-snapshot-count",
            "2",
            "--min-progressive-update-count",
            "1",
        ]

    def test_strict_user_edit_protection_gate_passes(self) -> None:
        result = self.run_analyzer(self.proof_records(), *self.strict_args())

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["failures"], [])
        self.assertEqual(payload["matching_user_edit_simulated_count"], 1)
        self.assertEqual(payload["edit_during_active_stream_count"], 1)
        self.assertEqual(payload["later_protected_snapshot_count"], 2)
        self.assertEqual(payload["later_edited_text_hash_match_count"], 2)
        self.assertTrue(payload["completed_edited_text_hash_matched"])
        self.assertTrue(payload["final_snapshot_protected"])
        self.assertTrue(payload["final_snapshot_edited_text_hash_matched"])
        self.assertTrue(payload["proof_prewarm_before_timer"])
        self.assertEqual(payload["proof_timing_baseline"], "post_prepare_start")
        self.assertEqual(payload["prestart_prepare_elapsed_sec"], 19.4)
        self.assertEqual(payload["model_prepare_elapsed_sec"], 0.0)
        self.assertEqual(payload["elapsed_sec"], 5.2)
        self.assertEqual(payload["recognition_elapsed_after_prepare_sec"], 5.2)
        self.assertEqual(payload["runtime_transcription_elapsed_sec"], 1.3)
        self.assertEqual(payload["runtime_batch_window_count"], 2)
        self.assertEqual(payload["whisper_real_time_factor"], 0.08)
        self.assertEqual(payload["placeholder_installed_count"], 1)
        self.assertEqual(payload["placeholder_gap_count"], 1)
        self.assertEqual(payload["placeholder_latency_sec"], 0.03)
        self.assertEqual(payload["recognized_subtitle_count"], 2)

    def test_rejects_missing_user_edit(self) -> None:
        records = [
            record
            for record in self.proof_records()
            if record["event"] != "whisper_progressive_proof_user_edit_simulated"
        ]

        result = self.run_analyzer(records, *self.strict_args())

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_whisper_progressive_proof_user_edit_simulated", payload["failures"])

    def test_rejects_edit_after_stream_is_inactive(self) -> None:
        records = self.proof_records()
        records[2]["recognition_stream_active"] = False

        result = self.run_analyzer(records, *self.strict_args())

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_user_edit_during_active_stream", payload["failures"])

    def test_rejects_missing_later_protected_snapshot(self) -> None:
        records = self.proof_records()
        records[3]["protected_row_count"] = 0
        records[4]["protected_row_count"] = 0

        result = self.run_analyzer(records, *self.strict_args())

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_later_protected_snapshot", payload["failures"])

    def test_rejects_missing_final_protected_row(self) -> None:
        records = self.proof_records()
        records[4]["protected_row_count"] = 0
        records[5]["protected_row_count"] = 0

        result = self.run_analyzer(records, *self.strict_args())

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_final_protected_row", payload["failures"])

    def test_rejects_one_line_violation(self) -> None:
        records = self.proof_records()
        records[3]["one_line_violation_count"] = 1

        result = self.run_analyzer(records, *self.strict_args())

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("one_line_violation_count_1.0", payload["failures"])

    def test_rejects_missing_progress_visible(self) -> None:
        records = self.proof_records()
        records[3]["progress_visible"] = False
        records[4]["progress_visible"] = False
        records[5]["progress_visible"] = False

        result = self.run_analyzer(records, *self.strict_args())

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_progress_visible", payload["failures"])

    def test_rejects_slow_first_visible_draft_latency(self) -> None:
        records = self.proof_records()
        records[5]["first_visible_draft_latency_sec"] = 30.06
        records[5]["recognition_first_visible_draft_latency_sec"] = 25.06

        result = self.run_analyzer(
            records,
            *self.strict_args(),
            "--max-first-visible-draft-latency-sec",
            "12",
            "--max-recognition-first-visible-draft-latency-sec",
            "8",
        )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "first_visible_draft_latency_sec_too_high_value_30.06_max_12.0",
            payload["failures"],
        )
        self.assertIn(
            "recognition_first_visible_draft_latency_sec_too_high_value_25.06_max_8.0",
            payload["failures"],
        )

    def test_rejects_missing_edit_hash(self) -> None:
        records = self.proof_records()
        records[2].pop("edited_text_hash")

        result = self.run_analyzer(records, *self.strict_args())

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("invalid_edited_text_hash", payload["failures"])

    def test_rejects_later_edit_hash_mismatch(self) -> None:
        records = self.proof_records()
        records[3]["edited_text_hash_matches"] = False
        records[4]["edited_text_hash_matches"] = False

        result = self.run_analyzer(records, *self.strict_args())

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_later_edited_text_hash_match", payload["failures"])

    def test_rejects_later_current_hash_mismatch_even_when_boolean_claims_match(self) -> None:
        records = self.proof_records()
        records[3]["current_edited_text_hash"] = hashlib.sha256(b"machine overwrite").hexdigest()
        records[3]["edited_text_hash_matches"] = True
        records[4]["current_edited_text_hash"] = hashlib.sha256(b"machine overwrite").hexdigest()
        records[4]["edited_text_hash_matches"] = True

        result = self.run_analyzer(records, *self.strict_args())

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_later_edited_text_hash_match", payload["failures"])

    def test_rejects_later_segment_id_mismatch_even_when_boolean_claims_match(self) -> None:
        records = self.proof_records()
        records[3]["edited_segment_id"] = "22222222-2222-2222-2222-222222222222"
        records[3]["edited_text_hash_matches"] = True
        records[4]["edited_segment_id"] = "22222222-2222-2222-2222-222222222222"
        records[4]["edited_text_hash_matches"] = True

        result = self.run_analyzer(records, *self.strict_args())

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_later_edited_text_hash_match", payload["failures"])

    def test_rejects_final_completion_edit_hash_mismatch(self) -> None:
        records = self.proof_records()
        records[5]["edited_text_hash_matches"] = False

        result = self.run_analyzer(records, *self.strict_args())

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_final_edited_text_hash_match", payload["failures"])

    def test_rejects_final_current_hash_mismatch_even_when_boolean_claims_match(self) -> None:
        records = self.proof_records()
        records[5]["current_edited_text_hash"] = hashlib.sha256(b"final overwrite").hexdigest()
        records[5]["edited_text_hash_matches"] = True

        result = self.run_analyzer(records, *self.strict_args())

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_final_edited_text_hash_match", payload["failures"])


if __name__ == "__main__":
    unittest.main()
