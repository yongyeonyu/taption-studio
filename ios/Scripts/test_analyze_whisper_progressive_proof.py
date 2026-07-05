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
                "proof_vad_policy": "overlap_merge",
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
                "ui_responsiveness_probe": "main_actor_heartbeat_during_recognition_nle_overlap",
                "main_actor_heartbeat_sample_count": 12,
                "main_actor_heartbeat_interval_ms": 16.0,
                "main_actor_heartbeat_p50_ms": 16.8,
                "main_actor_heartbeat_p95_ms": 19.5,
                "main_actor_heartbeat_max_ms": 22.0,
                "main_actor_heartbeat_samples_ms": "16.4,16.6,16.8,17.0,18.3,19.5,22.0",
                "playback_toggle_start_command_elapsed_ms": 8.5,
                "playback_frame_progress_wait_elapsed_ms": 501.0,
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
                "live_accuracy_policy": "stable_rows_only",
                "one_line_violation_count": 0,
                "progress_visible": True,
                "protected_row_count": 1,
                "published_recognizing_row_count": 0,
                "recognizing_row_count": 1,
                "recognizing_rows_hidden_for_accuracy": 1,
                "status": "ok",
                "stable_row_count": 1,
                "subtitle_count": 2,
                "subtitle_patch_publish_mode": "id_diff_reuse_skip_noop",
                "subtitle_patch_reused_count": 0,
                "subtitle_patch_changed_count": 0,
                "subtitle_patch_inserted_count": 2,
                "subtitle_patch_removed_count": 0,
                "subtitle_patch_noop": False,
                "subtitle_patch_applied": True,
                "snapshot_main_actor_publish_elapsed_ms": 6.0,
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
                "live_accuracy_policy": "stable_rows_only",
                "one_line_violation_count": 0,
                "progress_visible": True,
                "protected_row_count": 1,
                "published_recognizing_row_count": 0,
                "recognizing_row_count": 0,
                "recognizing_rows_hidden_for_accuracy": 0,
                "status": "ok",
                "stable_row_count": 2,
                "subtitle_count": 2,
                "subtitle_patch_publish_mode": "id_diff_reuse_skip_noop",
                "subtitle_patch_reused_count": 2,
                "subtitle_patch_changed_count": 0,
                "subtitle_patch_inserted_count": 0,
                "subtitle_patch_removed_count": 0,
                "subtitle_patch_noop": True,
                "subtitle_patch_applied": False,
                "snapshot_main_actor_publish_elapsed_ms": 5.0,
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
                "hypothesis_timed_transcript_byte_count": 456,
                "hypothesis_timed_transcript_filename": "whisper-progressive-proof-unit-hypothesis-timed.json",
                "hypothesis_timed_transcript_sha256": "b" * 64,
                "hypothesis_transcript_filename": "whisper-progressive-proof-unit-hypothesis.txt",
                "hypothesis_transcript_row_count": 2,
                "hypothesis_transcript_sha256": "a" * 64,
                "hypothesis_transcript_status": "written",
                "hypothesis_transcript_utf8_byte_count": 123,
                "model_install_actual_byte_count": 987654321,
                "model_install_actual_checksum": "c" * 64,
                "model_install_checksum_algorithm": "sha256-directory-v1",
                "model_install_local_path": "/private/var/mobile/Containers/Data/Application/Taption/Whisper/openai_whisper-medium",
                "model_install_local_path_tail": "openai_whisper-medium",
                "model_prepare_elapsed_sec": 0,
                "one_line_violation_count": 0,
                "prestart_prepare_elapsed_sec": 19.4,
                "playback_frame_progressed_count": 1,
                "playback_ready_sample_count": 1,
                "playback_stutter_status": "measured_ok",
                "playback_time_delta_max_sec": 0.24,
                "physical_memory_bytes": 8_000_000_000,
                "available_memory_start_bytes": 2_100_000_000,
                "available_memory_end_bytes": 1_900_000_000,
                "available_memory_ratio_start": 0.26,
                "available_memory_ratio_end": 0.24,
                "progress_visible": True,
                "progressive_update_count": 2,
                "proof_prewarm_before_timer": True,
                "proof_timing_baseline": "post_prepare_start",
                "process_cpu_percent_end": 42.5,
                "process_rss_start_bytes": 120_000_000,
                "process_rss_end_bytes": 220_000_000,
                "process_rss_peak_bytes": 220_000_000,
                "peak_memory_mb": 209.8,
                "memory_peak_sample_source": "start_end_process_rss",
                "memory_pressure_stage_start": "normal",
                "memory_pressure_stage_end": "warning",
                "battery_level_start": 0.91,
                "battery_level_end": 0.90,
                "battery_delta_percent": -1.0,
                "battery_level_status": "sampled",
                "battery_state_start": "unplugged",
                "battery_state_end": "unplugged",
                "thermal_state_start": "nominal",
                "thermal_state_end": "fair",
                "thermal_state_max": "fair",
                "whisperkit_runtime_cache_released": True,
                "whisperkit_runtime_cache_release_status": "released",
                "whisperkit_runtime_cache_release_trigger": "progressive_proof_completed",
                "whisperkit_runtime_cache_release_memory_pressure_stage": "warning",
                "whisperkit_runtime_cache_release_memory_pressure_stage_before": "warning",
                "whisperkit_runtime_cache_release_deleted_model_files": False,
                "protected_row_count": 1,
                "recognized_subtitle_count": 2,
                "recognition_first_visible_draft_latency_sec": 1.4,
                "edit_responsiveness_p95_ms": 1.2,
                "edit_responsiveness_sample_count": 2,
                "seek_responsiveness_p95_ms": 1.1,
                "seek_responsiveness_sample_count": 2,
                "playback_toggle_responsiveness_p95_ms": 520.5,
                "playback_toggle_sample_count": 2,
                "playback_toggle_start_command_p95_ms": 9.5,
                "playback_toggle_start_command_sample_count": 2,
                "playback_frame_progress_wait_p95_ms": 501.0,
                "playback_frame_progress_wait_sample_count": 2,
                "ui_responsiveness_probe": "main_actor_heartbeat_during_recognition_nle_overlap",
                "main_actor_heartbeat_sample_count": 12,
                "main_actor_heartbeat_p95_ms": 19.5,
                "main_actor_heartbeat_max_ms": 22.0,
                "resource_governor_edit_active_during_recognition": False,
                "resource_governor_playback_active_during_recognition": True,
                "resource_governor_throttle_policy_during_recognition": "interactive_throttle",
                "resource_governor_throttled_during_recognition": True,
                "resource_governor_worker_count_during_recognition": 1,
                "resource_governor_memory_pressure_stage_during_recognition": "warning",
                "runtime_audio_extraction_elapsed_sec": 0.2,
                "runtime_batch_window_count": 1,
                "runtime_transcription_elapsed_sec": 1.3,
                "runtime_vad_elapsed_sec": 0.4,
                "runtime_window_elapsed_sec": 1.6,
                "snapshot_count": 2,
                "scrub_stutter_status": "measured_ok",
                "live_accuracy_policy": "stable_rows_only",
                "published_recognizing_row_count": 0,
                "recognizing_row_count": 0,
                "recognizing_rows_hidden_for_accuracy": 0,
                "status": "ok",
                "subtitle_count": 2,
                "vad_policy": "overlap_merge",
                "vad_window_policy": "overlap_merge",
                "vad_segment_count": 3,
                "vad_status": "complete",
                "vad_runtime_status": "complete",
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

    def stt2_candidate_records(self) -> list[dict]:
        records = self.proof_records()
        records[0]["stt2_execute_candidate_benchmark"] = True
        records.insert(
            -1,
            {
                "event": "whisper_progressive_proof_stt2_candidate_completed",
                "status": "ok",
                "stt2_runtime_status": "complete",
                "stt2_status": "complete",
                "stt2_benchmark_status": "ok",
            },
        )
        records[-1].update(
            {
                "recognition_runtime_mode": "single_whisperkit_progressive_plus_stt2_candidate_benchmark",
                "stt2_runtime_status": "complete",
                "stt2_status": "complete",
                "stt2_benchmark_status": "ok",
                "stt2_latency_sec": 7.2,
                "stt2_download_elapsed_sec": 0.4,
                "stt2_prepare_elapsed_sec": 0.01,
                "stt2_whisperkit_prepare_elapsed_sec": 0.005,
                "stt2_whisperkit_cache_hit": True,
                "stt2_dedicated_prewarm_status": "ok",
                "stt2_prepare_mitigation_policy": "dedicated_runtime_prewarm_cache_reuse",
                "stt2_prepare_mitigation_status": "proof_dedicated_runtime_prewarm_reused",
                "stt2_memory_bytes_peak": 123456789,
                "stt2_snapshot_count": 2,
                "stt2_recognized_subtitle_count": 4,
                "stt2_worker_count": 1,
            }
        )
        return records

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
        self.assertEqual(payload["runtime_batch_window_count"], 1)
        self.assertEqual(payload["whisper_real_time_factor"], 0.08)
        self.assertEqual(payload["placeholder_installed_count"], 1)
        self.assertEqual(payload["placeholder_gap_count"], 1)
        self.assertEqual(payload["placeholder_latency_sec"], 0.03)
        self.assertEqual(payload["recognized_subtitle_count"], 2)
        self.assertEqual(payload["hypothesis_transcript_status"], "written")
        self.assertEqual(
            payload["hypothesis_transcript_filename"],
            "whisper-progressive-proof-unit-hypothesis.txt",
        )
        self.assertEqual(payload["hypothesis_transcript_sha256"], "a" * 64)
        self.assertEqual(payload["hypothesis_transcript_utf8_byte_count"], 123)
        self.assertEqual(payload["hypothesis_transcript_row_count"], 2)
        self.assertEqual(
            payload["hypothesis_timed_transcript_filename"],
            "whisper-progressive-proof-unit-hypothesis-timed.json",
        )
        self.assertEqual(payload["hypothesis_timed_transcript_sha256"], "b" * 64)
        self.assertEqual(payload["hypothesis_timed_transcript_byte_count"], 456)

    def test_accuracy_first_live_publish_gate_accepts_stable_rows_only(self) -> None:
        result = self.run_analyzer(
            self.proof_records(),
            *self.strict_args(),
            "--require-accuracy-first-live-publish",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["failures"], [])
        self.assertEqual(payload["live_accuracy_policy_snapshot_count"], 2)
        self.assertEqual(payload["published_recognizing_row_count_max"], 0)
        self.assertEqual(payload["recognizing_row_count_max"], 1)
        self.assertEqual(payload["recognizing_rows_hidden_for_accuracy_max"], 1)
        self.assertEqual(
            payload["recognizing_rows_hidden_for_accuracy_violation_count"],
            0,
        )

    def test_accuracy_first_live_publish_gate_accepts_playback_visible_recognizing_rows(self) -> None:
        records = self.proof_records()
        records[3]["live_accuracy_policy"] = "playback_visible_recognizing_rows"
        records[3]["playback_active"] = True
        records[3]["published_recognizing_row_count"] = 1
        records[3]["recognizing_rows_hidden_for_accuracy"] = 0

        result = self.run_analyzer(records, "--require-accuracy-first-live-publish")

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["failures"], [])
        self.assertEqual(payload["published_recognizing_row_count_max"], 1)
        self.assertEqual(payload["published_recognizing_row_count_violation_count"], 0)

    def test_accuracy_first_live_publish_gate_rejects_missing_policy(self) -> None:
        records = self.proof_records()
        records[3].pop("live_accuracy_policy")

        result = self.run_analyzer(records, "--require-accuracy-first-live-publish")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_live_accuracy_policy_count_1", payload["failures"])

    def test_accuracy_first_live_publish_gate_rejects_published_recognizing_rows(self) -> None:
        records = self.proof_records()
        records[3]["published_recognizing_row_count"] = 1

        result = self.run_analyzer(records, "--require-accuracy-first-live-publish")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("published_recognizing_row_count_max_1", payload["failures"])

    def test_accuracy_first_live_publish_gate_rejects_hidden_count_mismatch(self) -> None:
        records = self.proof_records()
        records[3]["recognizing_rows_hidden_for_accuracy"] = 0

        result = self.run_analyzer(records, "--require-accuracy-first-live-publish")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "recognizing_rows_hidden_for_accuracy_violation_count_1",
            payload["failures"],
        )

    def test_parallelism_gate_accepts_measured_playback_edit_and_governor(self) -> None:
        result = self.run_analyzer(
            self.proof_records(),
            *self.strict_args(),
            "--require-playback-edit-measured",
            "--require-resource-governor-throttle-during-recognition",
            "--max-edit-responsiveness-p95-ms",
            "2",
            "--max-seek-responsiveness-p95-ms",
            "2",
            "--max-playback-toggle-responsiveness-p95-ms",
            "750",
            "--max-playback-toggle-start-command-p95-ms",
            "33.4",
            "--max-snapshot-main-actor-publish-ms",
            "12",
            "--max-main-actor-heartbeat-p95-ms",
            "50",
            "--max-main-actor-heartbeat-max-ms",
            "120",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["playback_stutter_status"], "measured_ok")
        self.assertEqual(payload["scrub_stutter_status"], "measured_ok")
        self.assertEqual(payload["playback_ready_sample_count"], 1)
        self.assertEqual(payload["playback_frame_progressed_count"], 1)
        self.assertEqual(payload["playback_time_delta_max_sec"], 0.24)
        self.assertEqual(payload["edit_responsiveness_sample_count"], 2)
        self.assertEqual(payload["edit_responsiveness_p95_ms"], 1.2)
        self.assertEqual(payload["seek_responsiveness_sample_count"], 2)
        self.assertEqual(payload["seek_responsiveness_p95_ms"], 1.1)
        self.assertEqual(payload["playback_toggle_sample_count"], 2)
        self.assertEqual(payload["playback_toggle_responsiveness_p95_ms"], 520.5)
        self.assertEqual(payload["playback_toggle_start_command_sample_count"], 2)
        self.assertEqual(payload["playback_toggle_start_command_p95_ms"], 9.5)
        self.assertEqual(payload["playback_frame_progress_wait_sample_count"], 2)
        self.assertEqual(payload["playback_frame_progress_wait_p95_ms"], 501.0)
        self.assertEqual(payload["snapshot_main_actor_publish_elapsed_ms_max"], 6.0)
        self.assertEqual(payload["main_actor_heartbeat_sample_count"], 12)
        self.assertEqual(payload["main_actor_heartbeat_p95_ms"], 19.5)
        self.assertEqual(payload["main_actor_heartbeat_max_ms"], 22.0)
        self.assertTrue(payload["resource_governor_throttled_during_recognition"])
        self.assertEqual(
            payload["resource_governor_throttle_policy_during_recognition"],
            "interactive_throttle",
        )
        self.assertEqual(payload["resource_governor_worker_count_during_recognition"], 1)

    def test_resource_governor_gate_rejects_throttled_batching(self) -> None:
        records = self.proof_records()
        records[5]["runtime_batch_window_count"] = 2

        result = self.run_analyzer(
            records,
            *self.strict_args(),
            "--require-resource-governor-throttle-during-recognition",
        )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("resource_governor_throttled_batch_window_count_2", payload["failures"])

    def test_resource_governor_gate_rejects_missing_batch_count(self) -> None:
        records = self.proof_records()
        records[5].pop("runtime_batch_window_count")

        result = self.run_analyzer(
            records,
            *self.strict_args(),
            "--require-resource-governor-throttle-during-recognition",
        )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_resource_governor_runtime_batch_window_count", payload["failures"])

    def test_connected_device_resource_gate_accepts_memory_battery_thermal_evidence(self) -> None:
        result = self.run_analyzer(
            self.proof_records(),
            *self.strict_args(),
            "--require-connected-device-resource-proof",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["physical_memory_bytes"], 8_000_000_000)
        self.assertEqual(payload["memory_peak_sample_source"], "start_end_process_rss")
        self.assertEqual(payload["resource_governor_memory_pressure_stage_during_recognition"], "warning")
        self.assertEqual(payload["battery_level_status"], "sampled")
        self.assertEqual(payload["thermal_state_max"], "fair")
        self.assertTrue(payload["whisperkit_runtime_cache_released"])
        self.assertFalse(payload["whisperkit_runtime_cache_release_deleted_model_files"])

    def test_connected_device_memory_pressure_budget_accepts_warning(self) -> None:
        result = self.run_analyzer(
            self.proof_records(),
            *self.strict_args(),
            "--require-connected-device-resource-proof",
            "--max-memory-pressure-stage",
            "warning",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["memory_pressure_stage_end"], "warning")

    def test_connected_device_memory_pressure_evidence_accepts_critical_without_budget(self) -> None:
        records = self.proof_records()
        records[5]["memory_pressure_stage_end"] = "critical"

        result = self.run_analyzer(
            records,
            *self.strict_args(),
            "--require-connected-device-memory-pressure-evidence",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["failures"], [])
        self.assertEqual(payload["memory_pressure_stage_end"], "critical")

    def test_connected_device_memory_pressure_evidence_does_not_require_battery_or_thermal(self) -> None:
        records = self.proof_records()
        for key in list(records[5]):
            if key.startswith("battery_") or key.startswith("thermal_"):
                records[5].pop(key)

        result = self.run_analyzer(
            records,
            *self.strict_args(),
            "--require-connected-device-memory-pressure-evidence",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["failures"], [])

    def test_connected_device_memory_pressure_budget_rejects_critical(self) -> None:
        records = self.proof_records()
        records[5]["memory_pressure_stage_end"] = "critical"

        result = self.run_analyzer(
            records,
            *self.strict_args(),
            "--require-connected-device-resource-proof",
            "--max-memory-pressure-stage",
            "warning",
        )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "memory_pressure_stage_end_too_high_value_critical_max_warning",
            payload["failures"],
        )

    def test_whisperkit_runtime_cache_release_gate_accepts_pressure_release(self) -> None:
        result = self.run_analyzer(
            self.proof_records(),
            *self.strict_args(),
            "--require-whisperkit-runtime-cache-release-under-memory-pressure",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertTrue(payload["whisperkit_runtime_cache_released"])
        self.assertEqual(payload["whisperkit_runtime_cache_release_status"], "released")
        self.assertEqual(payload["whisperkit_runtime_cache_release_memory_pressure_stage"], "warning")
        self.assertFalse(payload["whisperkit_runtime_cache_release_deleted_model_files"])

    def test_whisperkit_runtime_cache_release_gate_rejects_model_file_delete(self) -> None:
        records = self.proof_records()
        records[5]["whisperkit_runtime_cache_released"] = False
        records[5]["whisperkit_runtime_cache_release_status"] = "kept"
        records[5]["whisperkit_runtime_cache_release_deleted_model_files"] = True

        result = self.run_analyzer(
            records,
            *self.strict_args(),
            "--require-whisperkit-runtime-cache-release-under-memory-pressure",
        )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_whisperkit_runtime_cache_released", payload["failures"])
        self.assertIn("whisperkit_runtime_cache_release_status_kept", payload["failures"])
        self.assertIn("whisperkit_runtime_cache_release_deleted_model_files_True", payload["failures"])

    def test_whisperkit_runtime_cache_release_gate_rejects_missing_trigger(self) -> None:
        records = self.proof_records()
        records[5].pop("whisperkit_runtime_cache_release_trigger")

        result = self.run_analyzer(
            records,
            *self.strict_args(),
            "--require-whisperkit-runtime-cache-release-under-memory-pressure",
        )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_whisperkit_runtime_cache_release_trigger", payload["failures"])

    def test_whisperkit_runtime_cache_release_gate_rejects_missing_stage_before(self) -> None:
        records = self.proof_records()
        records[5].pop("whisperkit_runtime_cache_release_memory_pressure_stage_before")

        result = self.run_analyzer(
            records,
            *self.strict_args(),
            "--require-whisperkit-runtime-cache-release-under-memory-pressure",
        )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "whisperkit_runtime_cache_release_memory_pressure_stage_before_missing",
            payload["failures"],
        )

    def test_connected_device_resource_gate_rejects_missing_resource_fields(self) -> None:
        records = self.proof_records()
        for key in [
            "available_memory_start_bytes",
            "battery_level_status",
            "thermal_state_max",
            "process_rss_peak_bytes",
        ]:
            records[5].pop(key)
        records[5]["battery_level_start"] = -1

        result = self.run_analyzer(
            records,
            *self.strict_args(),
            "--require-connected-device-resource-proof",
        )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("available_memory_start_bytes_None", payload["failures"])
        self.assertIn("battery_level_status_missing", payload["failures"])
        self.assertIn("thermal_state_max_missing", payload["failures"])
        self.assertIn("process_rss_peak_bytes_None", payload["failures"])
        self.assertIn("battery_level_start_-1.0", payload["failures"])

    def test_vad_runtime_gate_accepts_explicit_vad_completion(self) -> None:
        result = self.run_analyzer(
            self.proof_records(),
            *self.strict_args(),
            "--require-vad-runtime-evidence",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["vad_status"], "complete")
        self.assertEqual(payload["runtime_vad_elapsed_sec"], 0.4)
        self.assertEqual(payload["vad_segment_count"], 3)

    def test_vad_runtime_gate_rejects_stt_only_runtime(self) -> None:
        records = self.proof_records()
        records[5].pop("vad_status")
        records[5].pop("vad_runtime_status")
        records[5]["runtime_vad_elapsed_sec"] = 0
        records[5].pop("vad_segment_count")

        result = self.run_analyzer(
            records,
            *self.strict_args(),
            "--require-vad-runtime-evidence",
        )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("vad_status_missing", payload["failures"])
        self.assertIn("runtime_vad_elapsed_sec_0.0", payload["failures"])
        self.assertIn("vad_segment_count_None", payload["failures"])

    def test_vad_policy_gate_accepts_disabled_skip_fields(self) -> None:
        records = self.proof_records()
        records[0]["proof_vad_policy"] = "disabled"
        records[5].update(
            {
                "proof_vad_policy": "disabled",
                "vad_policy": "disabled",
                "vad_window_policy": "disabled",
                "vad_status": "disabled",
                "vad_runtime_status": "disabled",
                "runtime_vad_elapsed_sec": 0,
                "vad_segment_count": 0,
            }
        )

        result = self.run_analyzer(
            records,
            *self.strict_args(),
            "--expect-vad-policy",
            "disabled",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["vad_policy"], "disabled")
        self.assertEqual(payload["expected_vad_policy"], "disabled")

    def test_vad_policy_gate_rejects_policy_mismatch(self) -> None:
        records = self.proof_records()
        records[5]["vad_policy"] = "raw"
        records[5]["vad_window_policy"] = "raw"

        result = self.run_analyzer(
            records,
            *self.strict_args(),
            "--expect-vad-policy",
            "overlap_merge",
        )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("vad_policy_raw_expected_overlap_merge", payload["failures"])

    def test_edit_active_governor_gate_accepts_edit_throttle_evidence(self) -> None:
        records = self.proof_records()
        records[5]["resource_governor_edit_active_during_recognition"] = True
        records[5]["resource_governor_playback_active_during_recognition"] = False

        result = self.run_analyzer(
            records,
            *self.strict_args(),
            "--require-resource-governor-throttle-during-recognition",
            "--require-edit-active-resource-governor",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertTrue(payload["resource_governor_edit_active_during_recognition"])
        self.assertFalse(payload["resource_governor_playback_active_during_recognition"])

    def test_edit_active_governor_gate_rejects_playback_only_throttle(self) -> None:
        result = self.run_analyzer(
            self.proof_records(),
            *self.strict_args(),
            "--require-resource-governor-throttle-during-recognition",
            "--require-edit-active-resource-governor",
        )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "missing_resource_governor_edit_active_during_recognition",
            payload["failures"],
        )

    def test_subtitle_patch_publish_gate_accepts_diff_and_noop_evidence(self) -> None:
        result = self.run_analyzer(
            self.proof_records(),
            *self.strict_args(),
            "--require-subtitle-patch-publish",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["subtitle_patch_snapshot_count"], 2)
        self.assertEqual(payload["subtitle_patch_noop_snapshot_count"], 1)
        self.assertEqual(payload["subtitle_patch_changed_or_inserted_snapshot_count"], 1)
        self.assertEqual(payload["subtitle_patch_invalid_snapshot_count"], 0)

    def test_subtitle_patch_publish_gate_rejects_missing_patch_evidence(self) -> None:
        records = self.proof_records()
        for record in records:
            for key in list(record):
                if key.startswith("subtitle_patch_"):
                    del record[key]

        result = self.run_analyzer(
            records,
            *self.strict_args(),
            "--require-subtitle-patch-publish",
        )

        self.assertNotEqual(result.returncode, 0)
        payload = json.loads(result.stdout)
        self.assertIn("missing_subtitle_patch_publish_snapshot", payload["failures"])

    def test_stt2_candidate_execution_gate_accepts_proof_only_runtime(self) -> None:
        records = self.stt2_candidate_records()

        result = self.run_analyzer(
            records,
            *self.strict_args(),
            "--require-stt2-candidate-executed",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertTrue(payload["requested_stt2_execute"])
        self.assertEqual(payload["stt2_candidate_completed_count"], 1)
        self.assertEqual(payload["stt2_candidate_failed_count"], 0)
        self.assertEqual(payload["stt2_runtime_status"], "complete")
        self.assertEqual(payload["stt2_latency_sec"], 7.2)
        self.assertEqual(payload["stt2_prepare_elapsed_sec"], 0.01)
        self.assertTrue(payload["stt2_whisperkit_cache_hit"])
        self.assertEqual(payload["stt2_dedicated_prewarm_status"], "ok")
        self.assertEqual(
            payload["stt2_prepare_mitigation_status"],
            "proof_dedicated_runtime_prewarm_reused",
        )
        self.assertEqual(payload["stt2_recognized_subtitle_count"], 4)

    def test_high_tier_final_assembly_gate_accepts_selected_source_alignment_proof(self) -> None:
        records = self.stt2_candidate_records()
        records[-1].update(
            {
                "stt2_release_gate": "final_assembly_selection",
                "stt2_selected_source_ratio": 0.25,
                "final_assembly_status": "complete",
                "final_assembly_output_policy": "stt1_protected_stt2_vad_aligned_patch",
                "selected_source_behavior_status": "ok",
                "selected_source_decision_count": 4,
                "stt2_vad_alignment_status": "ok",
                "stt2_vad_alignment_max_error_sec": 0.04,
            }
        )

        result = self.run_analyzer(
            records,
            *self.strict_args(),
            "--require-stt2-candidate-executed",
            "--require-vad-runtime-evidence",
            "--require-high-tier-final-assembly-selection-proof",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["final_assembly_status"], "complete")
        self.assertEqual(payload["selected_source_behavior_status"], "ok")
        self.assertEqual(payload["stt2_selected_source_ratio"], 0.25)
        self.assertEqual(payload["stt2_vad_alignment_max_error_sec"], 0.04)

    def test_high_tier_final_assembly_gate_rejects_benchmark_only_runtime(self) -> None:
        records = self.stt2_candidate_records()
        records[-1].update(
            {
                "stt2_release_gate": "proof_only_benchmark",
                "stt2_selected_source_ratio": 0,
            }
        )

        result = self.run_analyzer(
            records,
            *self.strict_args(),
            "--require-stt2-candidate-executed",
            "--require-vad-runtime-evidence",
            "--require-high-tier-final-assembly-selection-proof",
        )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("stt2_release_gate_proof_only_benchmark", payload["failures"])
        self.assertIn("final_assembly_status_missing", payload["failures"])
        self.assertIn("selected_source_behavior_status_missing", payload["failures"])
        self.assertIn("selected_source_decision_count_None", payload["failures"])
        self.assertIn("stt2_selected_source_ratio_0.0", payload["failures"])
        self.assertIn("stt2_vad_alignment_status_missing", payload["failures"])

    def test_stt2_candidate_execution_gate_rejects_not_run_soft_fail(self) -> None:
        records = self.proof_records()

        result = self.run_analyzer(
            records,
            *self.strict_args(),
            "--require-stt2-candidate-executed",
        )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_requested_stt2_candidate_execute_true", payload["failures"])
        self.assertIn("missing_stt2_candidate_completed_event", payload["failures"])
        self.assertIn("stt2_runtime_status_missing", payload["failures"])

    def test_parallelism_gate_rejects_default_or_missing_measurements(self) -> None:
        records = self.proof_records()
        records[5]["playback_stutter_status"] = "not_measured"
        records[5]["scrub_stutter_status"] = "not_measured"
        records[5]["playback_ready_sample_count"] = 0
        records[5]["playback_frame_progressed_count"] = 0
        records[5]["playback_time_delta_max_sec"] = 0
        records[5]["edit_responsiveness_sample_count"] = 0
        records[5].pop("edit_responsiveness_p95_ms")

        result = self.run_analyzer(
            records,
            *self.strict_args(),
            "--require-playback-edit-measured",
        )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("playback_stutter_status_not_measured", payload["failures"])
        self.assertIn("scrub_stutter_status_not_measured", payload["failures"])
        self.assertIn("playback_ready_sample_count_0", payload["failures"])
        self.assertIn("playback_frame_progressed_count_0", payload["failures"])
        self.assertIn("playback_time_delta_max_sec_0.0", payload["failures"])
        self.assertIn("edit_responsiveness_sample_count_0", payload["failures"])
        self.assertIn("missing_edit_responsiveness_p95_ms", payload["failures"])

    def test_parallelism_budget_gate_rejects_over_budget_measurements(self) -> None:
        records = self.proof_records()
        records[5]["edit_responsiveness_p95_ms"] = 3.5
        records[5]["seek_responsiveness_p95_ms"] = 4.25
        records[5]["playback_toggle_responsiveness_p95_ms"] = 900.0
        records[5]["playback_toggle_start_command_p95_ms"] = 45.0
        records[3]["snapshot_main_actor_publish_elapsed_ms"] = 18.0
        records[5]["main_actor_heartbeat_p95_ms"] = 65.0
        records[5]["main_actor_heartbeat_max_ms"] = 130.0

        result = self.run_analyzer(
            records,
            *self.strict_args(),
            "--max-edit-responsiveness-p95-ms",
            "2",
            "--max-seek-responsiveness-p95-ms",
            "2",
            "--max-playback-toggle-responsiveness-p95-ms",
            "750",
            "--max-playback-toggle-start-command-p95-ms",
            "33.4",
            "--max-snapshot-main-actor-publish-ms",
            "12",
            "--max-main-actor-heartbeat-p95-ms",
            "50",
            "--max-main-actor-heartbeat-max-ms",
            "120",
        )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("edit_responsiveness_p95_ms_too_high_value_3.5_max_2.0", payload["failures"])
        self.assertIn("seek_responsiveness_p95_ms_too_high_value_4.25_max_2.0", payload["failures"])
        self.assertIn(
            "playback_toggle_responsiveness_p95_ms_too_high_value_900.0_max_750.0",
            payload["failures"],
        )
        self.assertIn(
            "playback_toggle_start_command_p95_ms_too_high_value_45.0_max_33.4",
            payload["failures"],
        )
        self.assertIn(
            "snapshot_main_actor_publish_elapsed_ms_max_too_high_value_18.0_max_12.0",
            payload["failures"],
        )
        self.assertIn(
            "main_actor_heartbeat_p95_ms_too_high_value_65.0_max_50.0",
            payload["failures"],
        )
        self.assertIn(
            "main_actor_heartbeat_max_ms_too_high_value_130.0_max_120.0",
            payload["failures"],
        )

    def test_parallelism_budget_gate_rejects_missing_measurements(self) -> None:
        records = self.proof_records()
        records[5].pop("seek_responsiveness_p95_ms")
        records[5].pop("playback_toggle_responsiveness_p95_ms")
        records[5].pop("playback_toggle_start_command_p95_ms")
        records[3].pop("snapshot_main_actor_publish_elapsed_ms")
        records[4].pop("snapshot_main_actor_publish_elapsed_ms")
        records[5].pop("main_actor_heartbeat_p95_ms")
        records[5].pop("main_actor_heartbeat_max_ms")

        result = self.run_analyzer(
            records,
            *self.strict_args(),
            "--max-seek-responsiveness-p95-ms",
            "2",
            "--max-playback-toggle-responsiveness-p95-ms",
            "750",
            "--max-playback-toggle-start-command-p95-ms",
            "33.4",
            "--max-snapshot-main-actor-publish-ms",
            "12",
            "--max-main-actor-heartbeat-p95-ms",
            "50",
            "--max-main-actor-heartbeat-max-ms",
            "120",
        )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_seek_responsiveness_p95_ms", payload["failures"])
        self.assertIn("missing_playback_toggle_responsiveness_p95_ms", payload["failures"])
        self.assertIn("missing_playback_toggle_start_command_p95_ms", payload["failures"])
        self.assertIn("missing_snapshot_main_actor_publish_elapsed_ms_max", payload["failures"])
        self.assertIn("missing_main_actor_heartbeat_p95_ms", payload["failures"])
        self.assertIn("missing_main_actor_heartbeat_max_ms", payload["failures"])

    def test_model_install_checksum_cache_gate_accepts_cached_source(self) -> None:
        records = self.proof_records()
        records[5]["model_install_checksum_source"] = "cached_install_info"

        result = self.run_analyzer(
            records,
            *self.strict_args(),
            "--require-model-install-checksum-cache-hit",
        )

        self.assertEqual(result.returncode, 0)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["model_install_checksum_source"], "cached_install_info")
        self.assertEqual(payload["model_install_checksum_source_event"], "whisper_progressive_proof_completed")

    def test_model_install_checksum_cache_gate_accepts_menu_completion_source(self) -> None:
        records = self.proof_records()
        records.append(
            {
                "event": "whisper_menu_recognition_completed",
                "model_install_checksum_source": "cached_install_info",
                "status": "ok",
            }
        )

        result = self.run_analyzer(
            records,
            *self.strict_args(),
            "--require-model-install-checksum-cache-hit",
        )

        self.assertEqual(result.returncode, 0)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["model_install_checksum_source"], "cached_install_info")
        self.assertEqual(payload["model_install_checksum_source_event"], "whisper_menu_recognition_completed")

    def test_model_install_checksum_cache_gate_rejects_missing_source(self) -> None:
        result = self.run_analyzer(
            self.proof_records(),
            *self.strict_args(),
            "--require-model-install-checksum-cache-hit",
        )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_model_install_checksum_source", payload["failures"])

    def test_model_install_checksum_cache_gate_rejects_artifact_digest_source(self) -> None:
        records = self.proof_records()
        records.append(
            {
                "event": "whisper_menu_recognition_completed",
                "model_install_checksum_source": "artifact_digest",
                "status": "ok",
            }
        )

        result = self.run_analyzer(
            records,
            *self.strict_args(),
            "--require-model-install-checksum-cache-hit",
        )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "model_install_checksum_source_artifact_digest_expected_cached_install_info",
            payload["failures"],
        )

    def test_model_install_manifest_fields_gate_accepts_candidate_fields(self) -> None:
        result = self.run_analyzer(
            self.proof_records(),
            *self.strict_args(),
            "--require-model-install-manifest-fields",
        )

        self.assertEqual(result.returncode, 0)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["model_install_checksum_algorithm"], "sha256-directory-v1")
        self.assertEqual(payload["model_install_actual_checksum"], "c" * 64)
        self.assertTrue(payload["model_install_actual_checksum_valid"])
        self.assertEqual(payload["model_install_actual_byte_count"], 987654321)
        self.assertEqual(payload["model_install_local_path_tail"], "openai_whisper-medium")

    def test_model_install_manifest_fields_gate_rejects_missing_candidate_fields(self) -> None:
        records = self.proof_records()
        completed = records[5]
        for key in (
            "model_install_actual_byte_count",
            "model_install_actual_checksum",
            "model_install_checksum_algorithm",
            "model_install_local_path",
            "model_install_local_path_tail",
        ):
            completed.pop(key)

        result = self.run_analyzer(
            records,
            *self.strict_args(),
            "--require-model-install-manifest-fields",
        )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_model_install_actual_checksum", payload["failures"])
        self.assertIn("missing_model_install_actual_byte_count", payload["failures"])
        self.assertIn("missing_model_install_local_path", payload["failures"])
        self.assertIn("missing_model_install_local_path_tail", payload["failures"])
        self.assertIn("missing_model_install_checksum_algorithm", payload["failures"])

    def test_parallelism_gate_rejects_missing_resource_governor_throttle(self) -> None:
        records = self.proof_records()
        records[5]["resource_governor_throttled_during_recognition"] = False
        records[5]["resource_governor_throttle_policy_during_recognition"] = "standard"
        records[5]["resource_governor_worker_count_during_recognition"] = 4
        records[5]["resource_governor_playback_active_during_recognition"] = False
        records[5]["resource_governor_edit_active_during_recognition"] = False

        result = self.run_analyzer(
            records,
            *self.strict_args(),
            "--require-resource-governor-throttle-during-recognition",
        )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_resource_governor_throttled_during_recognition", payload["failures"])
        self.assertIn(
            "resource_governor_throttle_policy_during_recognition_standard",
            payload["failures"],
        )
        self.assertIn("resource_governor_worker_count_during_recognition_4", payload["failures"])

    def test_resource_governor_gate_rejects_interactive_policy_without_interactive_lane(self) -> None:
        records = self.proof_records()
        records[5]["resource_governor_playback_active_during_recognition"] = False
        records[5]["resource_governor_edit_active_during_recognition"] = False

        result = self.run_analyzer(
            records,
            *self.strict_args(),
            "--require-resource-governor-throttle-during-recognition",
        )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "missing_resource_governor_interactive_lane_during_recognition",
            payload["failures"],
        )

    def test_resource_governor_gate_accepts_memory_pressure_throttle(self) -> None:
        records = self.proof_records()
        records[5]["resource_governor_throttle_policy_during_recognition"] = "memory_pressure_throttle"
        records[5]["resource_governor_playback_active_during_recognition"] = False
        records[5]["resource_governor_edit_active_during_recognition"] = False
        records[5]["resource_governor_memory_pressure_stage_during_recognition"] = "critical"

        result = self.run_analyzer(
            records,
            *self.strict_args(),
            "--require-resource-governor-throttle-during-recognition",
            "--require-memory-pressure-resource-governor",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["resource_governor_throttle_policy_during_recognition"], "memory_pressure_throttle")
        self.assertEqual(payload["resource_governor_memory_pressure_stage_during_recognition"], "critical")

    def test_memory_pressure_resource_governor_gate_rejects_non_memory_policy(self) -> None:
        result = self.run_analyzer(
            self.proof_records(),
            *self.strict_args(),
            "--require-memory-pressure-resource-governor",
        )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "memory_pressure_resource_governor_policy_interactive_throttle",
            payload["failures"],
        )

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
