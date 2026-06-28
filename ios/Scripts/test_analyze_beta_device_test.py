#!/usr/bin/env python3
from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("analyze_beta_device_test.py")


class AnalyzeBetaDeviceTestTests(unittest.TestCase):
    def run_analyzer(self, records: list[dict], *args: str) -> subprocess.CompletedProcess[str]:
        with tempfile.TemporaryDirectory() as temp:
            log_path = Path(temp) / "proof.jsonl"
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
                    "--require-ok",
                    *args,
                ],
                check=False,
                text=True,
                capture_output=True,
            )

    def whisper_recognition_started_record(
        self,
        *,
        progress_fraction: float = 0.08,
        progress_visible: bool = True,
    ) -> dict:
        return {
            "event": "whisper_recognition_started",
            "model_id": "small_multilingual",
            "progress_accessibility_id": "progress.stt_recognition",
            "progress_fraction": progress_fraction,
            "progress_sample_after_render_turn": True,
            "progress_surface": "bottom_menu",
            "progress_visible": progress_visible,
            "status": "success",
        }

    def test_speech_recognition_requires_blank_subtitle_assertion(self) -> None:
        result = self.run_analyzer([
            {
                "event": "beta_device_test_requested",
                "test_plan": "speech_recognition",
                "status": "started",
            },
            {
                "event": "beta_device_test_completed",
                "status": "ok",
            },
        ])

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn(
            "missing_assertion_speech_recognition_blank_subtitle_state_before_generation",
            payload["failures"],
        )

    def test_stt_menu_blank_subtitle_assertion_requires_paired_close_fields(self) -> None:
        result = self.run_analyzer([
            {
                "event": "beta_device_test_requested",
                "test_plan": "stt_menu_actions",
                "status": "started",
            },
            {
                "assertion": "stt_menu_pair_subtitles_closed_before_generation",
                "blank_state_status": "blank_state_ready",
                "close_required": True,
                "event": "beta_device_test_assertion",
                "status": "ok",
                "subtitle_count_after_close": 0,
                "subtitle_count_before_close": 4,
                "used_paired_subtitle": True,
                "video_still_loaded": True,
            },
            {
                "event": "beta_device_test_completed",
                "status": "ok",
            },
        ])

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["required_blank_state_assertions"], [
            "stt_menu_pair_subtitles_closed_before_generation",
        ])
        self.assertTrue(payload["blank_state_required_passed"])

    def test_installed_small_prewarm_plan_requires_blank_subtitle_assertion(self) -> None:
        result = self.run_analyzer([
            {
                "event": "beta_device_test_requested",
                "test_plan": "stt_installed_small_prewarm",
                "status": "started",
            },
            {
                "assertion": "stt_menu_pair_subtitles_closed_before_generation",
                "blank_state_status": "blank_state_ready",
                "close_required": True,
                "event": "beta_device_test_assertion",
                "status": "ok",
                "subtitle_count_after_close": 0,
                "subtitle_count_before_close": 4,
                "used_paired_subtitle": True,
                "video_still_loaded": True,
            },
            {
                "event": "whisper_menu_model_recognition_prepare_completed",
                "model_id": "small_multilingual",
                "recognition_prepare_source": "prewarm_task",
                "recognition_prepare_cache_hit": True,
                "status": "ok",
            },
            {
                "event": "beta_device_test_completed",
                "status": "ok",
            },
        ],
            "--require-whisper-menu-prepare-proof",
            "--expected-whisper-menu-prepare-source",
            "prewarm_task",
            "--require-whisper-menu-prepare-cache-hit",
            "--expected-whisper-menu-prepare-model-id",
            "small_multilingual",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["required_blank_state_assertions"], [
            "stt_menu_pair_subtitles_closed_before_generation",
        ])
        self.assertEqual(payload["matching_whisper_menu_prepare_record_count"], 1)
        self.assertTrue(payload["blank_state_required_passed"])

    def test_min_subtitle_count_rejects_sparse_nle_playback(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "nle_playback",
                    "status": "started",
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                    "subtitle_count": 4,
                },
            ],
            "--min-subtitle-count",
            "36",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["subtitle_count_max"], 4)
        self.assertIn("subtitle_count_below_min_max_4_min_36", payload["failures"])

    def test_whisper_menu_prepare_prewarm_reuse_gate_passes_matching_record(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_menu_actions",
                    "status": "started",
                },
                {
                    "assertion": "stt_menu_pair_subtitles_closed_before_generation",
                    "blank_state_status": "blank_state_ready",
                    "close_required": True,
                    "event": "beta_device_test_assertion",
                    "status": "ok",
                    "subtitle_count_after_close": 0,
                    "subtitle_count_before_close": 4,
                    "used_paired_subtitle": True,
                    "video_still_loaded": True,
                },
                {
                    "event": "whisper_menu_model_recognition_prepare_completed",
                    "model_id": "small_multilingual",
                    "recognition_prepare_wait_elapsed_sec": 0.12,
                    "recognition_prepare_source": "prewarm_task",
                    "recognition_prepare_cache_hit": True,
                    "status": "ok",
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--require-whisper-menu-prepare-proof",
            "--expected-whisper-menu-prepare-source",
            "prewarm_task",
            "--require-whisper-menu-prepare-cache-hit",
            "--expected-whisper-menu-prepare-model-id",
            "small_multilingual",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["whisper_menu_prepare_record_count"], 1)
        self.assertEqual(payload["matching_whisper_menu_prepare_record_count"], 1)
        self.assertEqual(payload["whisper_menu_prepare_cache_hit_count"], 1)
        self.assertEqual(payload["whisper_menu_prepare_sources"], ["prewarm_task"])

    def test_whisper_menu_prepare_prewarm_reuse_gate_rejects_direct_prepare(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_menu_actions",
                    "status": "started",
                },
                {
                    "assertion": "stt_menu_pair_subtitles_closed_before_generation",
                    "blank_state_status": "blank_state_ready",
                    "close_required": True,
                    "event": "beta_device_test_assertion",
                    "status": "ok",
                    "subtitle_count_after_close": 0,
                    "subtitle_count_before_close": 4,
                    "used_paired_subtitle": True,
                    "video_still_loaded": True,
                },
                {
                    "event": "whisper_menu_model_recognition_prepare_completed",
                    "model_id": "small_multilingual",
                    "recognition_prepare_source": "direct_prepare",
                    "recognition_prepare_cache_hit": False,
                    "status": "ok",
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--require-whisper-menu-prepare-proof",
            "--expected-whisper-menu-prepare-source",
            "prewarm_task",
            "--require-whisper-menu-prepare-cache-hit",
            "--expected-whisper-menu-prepare-model-id",
            "small_multilingual",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["whisper_menu_prepare_record_count"], 1)
        self.assertEqual(payload["matching_whisper_menu_prepare_record_count"], 0)
        self.assertEqual(payload["required_whisper_menu_prepare_source"], "prewarm_task")
        self.assertIn(
            "missing_whisper_menu_model_recognition_prepare_completed",
            payload["failures"],
        )

    def test_installed_small_prewarm_gate_requires_visible_recognition_progress(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_installed_small_prewarm",
                    "status": "started",
                },
                {
                    "assertion": "stt_menu_pair_subtitles_closed_before_generation",
                    "blank_state_status": "blank_state_ready",
                    "close_required": True,
                    "event": "beta_device_test_assertion",
                    "status": "ok",
                    "subtitle_count_after_close": 0,
                    "subtitle_count_before_close": 4,
                    "used_paired_subtitle": True,
                    "video_still_loaded": True,
                },
                self.whisper_recognition_started_record(),
                {
                    "event": "whisper_menu_model_recognition_prepare_completed",
                    "model_id": "small_multilingual",
                    "recognition_prepare_wait_elapsed_sec": 0.12,
                    "recognition_prepare_source": "prewarm_task",
                    "recognition_prepare_cache_hit": True,
                    "status": "ok",
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--require-whisper-menu-prepare-proof",
            "--expected-whisper-menu-prepare-source",
            "prewarm_task",
            "--require-whisper-menu-prepare-cache-hit",
            "--expected-whisper-menu-prepare-model-id",
            "small_multilingual",
            "--max-whisper-menu-prepare-wait-sec",
            "0.5",
            "--require-whisper-menu-recognition-progress-visible",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["test_plan"], "stt_installed_small_prewarm")
        self.assertEqual(payload["whisper_menu_recognition_progress_visible_count"], 1)

    def test_installed_small_prewarm_gate_requires_live_snapshot_and_editability(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_installed_small_prewarm",
                    "status": "started",
                },
                {
                    "assertion": "stt_menu_pair_subtitles_closed_before_generation",
                    "blank_state_status": "blank_state_ready",
                    "close_required": True,
                    "event": "beta_device_test_assertion",
                    "status": "ok",
                    "subtitle_count_after_close": 0,
                    "subtitle_count_before_close": 4,
                    "used_paired_subtitle": True,
                    "video_still_loaded": True,
                },
                self.whisper_recognition_started_record(),
                {
                    "event": "whisper_menu_model_recognition_prepare_completed",
                    "model_id": "small_multilingual",
                    "recognition_prepare_wait_elapsed_sec": 0.12,
                    "recognition_prepare_source": "prewarm_task",
                    "recognition_prepare_cache_hit": True,
                    "status": "ok",
                },
                {
                    "event": "whisper_progressive_review_snapshot",
                    "live_snapshot_elapsed_sec": 4.2,
                    "one_line_violation_count": 0,
                    "progress_fraction": 0.2,
                    "recognition_task_active": True,
                    "status": "ok",
                    "visible_generated_row_count": 2,
                },
                {
                    "assertion": "stt_installed_small_live_subtitle_editable_before_final",
                    "edited_segment_found": True,
                    "edited_segment_protected": True,
                    "edited_text_hash_matches": True,
                    "event": "beta_device_test_assertion",
                    "recognition_task_active": True,
                    "status": "ok",
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--require-whisper-menu-prepare-proof",
            "--expected-whisper-menu-prepare-source",
            "prewarm_task",
            "--require-whisper-menu-prepare-cache-hit",
            "--expected-whisper-menu-prepare-model-id",
            "small_multilingual",
            "--require-whisper-menu-recognition-progress-visible",
            "--require-whisper-progressive-live-snapshot",
            "--require-whisper-progressive-one-line-clean",
            "--require-whisper-progressive-live-editable",
            "--max-whisper-progressive-live-snapshot-sec",
            "10",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["matching_whisper_progressive_live_snapshot_record_count"], 1)
        self.assertEqual(payload["whisper_progressive_one_line_violation_count_max"], 0)
        self.assertEqual(payload["matching_whisper_progressive_live_editable_record_count"], 1)
        self.assertEqual(payload["whisper_progressive_live_snapshot_elapsed_sec_min"], 4.2)

    def test_installed_small_prewarm_gate_rejects_missing_live_snapshot(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_installed_small_prewarm",
                    "status": "started",
                },
                {
                    "assertion": "stt_menu_pair_subtitles_closed_before_generation",
                    "blank_state_status": "blank_state_ready",
                    "close_required": True,
                    "event": "beta_device_test_assertion",
                    "status": "ok",
                    "subtitle_count_after_close": 0,
                    "subtitle_count_before_close": 4,
                    "used_paired_subtitle": True,
                    "video_still_loaded": True,
                },
                self.whisper_recognition_started_record(),
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--require-whisper-menu-recognition-progress-visible",
            "--require-whisper-progressive-live-snapshot",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn("missing_whisper_progressive_live_snapshot", payload["failures"])

    def test_installed_small_prewarm_gate_rejects_live_snapshot_one_line_violation(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_installed_small_prewarm",
                    "status": "started",
                },
                {
                    "event": "whisper_progressive_review_snapshot",
                    "one_line_violation_count": 1,
                    "progress_fraction": 0.25,
                    "recognition_task_active": True,
                    "status": "ok",
                    "visible_generated_row_count": 1,
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--require-whisper-progressive-live-snapshot",
            "--require-whisper-progressive-one-line-clean",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn("whisper_progressive_one_line_violation_count_1", payload["failures"])

    def test_installed_small_prewarm_gate_rejects_missing_live_editability(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_installed_small_prewarm",
                    "status": "started",
                },
                {
                    "event": "whisper_progressive_review_snapshot",
                    "one_line_violation_count": 0,
                    "progress_fraction": 0.25,
                    "recognition_task_active": True,
                    "status": "ok",
                    "visible_generated_row_count": 1,
                },
                {
                    "assertion": "stt_installed_small_live_subtitle_editable_before_final",
                    "edited_segment_found": True,
                    "edited_segment_protected": False,
                    "edited_text_hash_matches": True,
                    "event": "beta_device_test_assertion",
                    "recognition_task_active": True,
                    "status": "ok",
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--require-whisper-progressive-live-snapshot",
            "--require-whisper-progressive-live-editable",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn("missing_whisper_progressive_live_editable", payload["failures"])

    def test_installed_small_prewarm_gate_requires_ui_responsiveness(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_installed_small_prewarm",
                    "status": "started",
                },
                {
                    "assertion": "stt_menu_pair_subtitles_closed_before_generation",
                    "blank_state_status": "blank_state_ready",
                    "close_required": True,
                    "event": "beta_device_test_assertion",
                    "status": "ok",
                    "subtitle_count_after_close": 0,
                    "subtitle_count_before_close": 4,
                    "used_paired_subtitle": True,
                    "video_still_loaded": True,
                },
                {
                    "assertion": "stt_installed_small_prewarm_ui_responsiveness",
                    "event": "beta_device_test_assertion",
                    "main_actor_heartbeat_max_ms": 24.0,
                    "main_actor_heartbeat_p95_ms": 18.5,
                    "main_actor_heartbeat_sample_count": 12,
                    "status": "ok",
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--require-whisper-menu-prewarm-ui-responsiveness",
            "--max-whisper-menu-prewarm-heartbeat-p95-ms",
            "50",
            "--max-whisper-menu-prewarm-heartbeat-max-ms",
            "120",
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["whisper_menu_prewarm_ui_responsiveness_record_count"], 1)
        self.assertEqual(payload["matching_whisper_menu_prewarm_ui_responsiveness_record_count"], 1)
        self.assertEqual(payload["main_actor_heartbeat_p95_ms_max"], 18.5)
        self.assertEqual(payload["main_actor_heartbeat_max_ms_max"], 24.0)

    def test_installed_small_prewarm_gate_rejects_slow_ui_responsiveness(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_installed_small_prewarm",
                    "status": "started",
                },
                {
                    "assertion": "stt_menu_pair_subtitles_closed_before_generation",
                    "blank_state_status": "blank_state_ready",
                    "close_required": True,
                    "event": "beta_device_test_assertion",
                    "status": "ok",
                    "subtitle_count_after_close": 0,
                    "subtitle_count_before_close": 4,
                    "used_paired_subtitle": True,
                    "video_still_loaded": True,
                },
                {
                    "assertion": "stt_installed_small_prewarm_ui_responsiveness",
                    "event": "beta_device_test_assertion",
                    "main_actor_heartbeat_max_ms": 140.0,
                    "main_actor_heartbeat_p95_ms": 72.0,
                    "main_actor_heartbeat_sample_count": 12,
                    "status": "ok",
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--require-whisper-menu-prewarm-ui-responsiveness",
            "--max-whisper-menu-prewarm-heartbeat-p95-ms",
            "50",
            "--max-whisper-menu-prewarm-heartbeat-max-ms",
            "120",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["main_actor_heartbeat_p95_ms_max"], 72.0)
        self.assertEqual(payload["main_actor_heartbeat_max_ms_max"], 140.0)
        self.assertIn(
            "main_actor_heartbeat_p95_ms too high value=72.0 max=50.0",
            payload["failures"],
        )
        self.assertIn(
            "main_actor_heartbeat_max_ms too high value=140.0 max=120.0",
            payload["failures"],
        )

    def test_installed_small_prewarm_gate_rejects_missing_ui_responsiveness(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_installed_small_prewarm",
                    "status": "started",
                },
                {
                    "assertion": "stt_menu_pair_subtitles_closed_before_generation",
                    "blank_state_status": "blank_state_ready",
                    "close_required": True,
                    "event": "beta_device_test_assertion",
                    "status": "ok",
                    "subtitle_count_after_close": 0,
                    "subtitle_count_before_close": 4,
                    "used_paired_subtitle": True,
                    "video_still_loaded": True,
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--require-whisper-menu-prewarm-ui-responsiveness",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn(
            "missing_stt_installed_small_prewarm_ui_responsiveness",
            payload["failures"],
        )

    def test_installed_small_prewarm_gate_rejects_hidden_recognition_progress(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_installed_small_prewarm",
                    "status": "started",
                },
                {
                    "assertion": "stt_menu_pair_subtitles_closed_before_generation",
                    "blank_state_status": "blank_state_ready",
                    "close_required": True,
                    "event": "beta_device_test_assertion",
                    "status": "ok",
                    "subtitle_count_after_close": 0,
                    "subtitle_count_before_close": 4,
                    "used_paired_subtitle": True,
                    "video_still_loaded": True,
                },
                self.whisper_recognition_started_record(
                    progress_fraction=0.0,
                    progress_visible=False,
                ),
                {
                    "event": "whisper_menu_model_recognition_prepare_completed",
                    "model_id": "small_multilingual",
                    "recognition_prepare_wait_elapsed_sec": 0.12,
                    "recognition_prepare_source": "prewarm_task",
                    "recognition_prepare_cache_hit": True,
                    "status": "ok",
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--require-whisper-menu-prepare-proof",
            "--expected-whisper-menu-prepare-source",
            "prewarm_task",
            "--require-whisper-menu-prepare-cache-hit",
            "--expected-whisper-menu-prepare-model-id",
            "small_multilingual",
            "--require-whisper-menu-recognition-progress-visible",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertIn(
            "missing_whisper_menu_recognition_started_progress_visible",
            payload["failures"],
        )

    def test_installed_small_prewarm_gate_rejects_slow_prepare_wait(self) -> None:
        result = self.run_analyzer(
            [
                {
                    "event": "beta_device_test_requested",
                    "test_plan": "stt_installed_small_prewarm",
                    "status": "started",
                },
                {
                    "assertion": "stt_menu_pair_subtitles_closed_before_generation",
                    "blank_state_status": "blank_state_ready",
                    "close_required": True,
                    "event": "beta_device_test_assertion",
                    "status": "ok",
                    "subtitle_count_after_close": 0,
                    "subtitle_count_before_close": 4,
                    "used_paired_subtitle": True,
                    "video_still_loaded": True,
                },
                self.whisper_recognition_started_record(),
                {
                    "event": "whisper_menu_model_recognition_prepare_completed",
                    "model_id": "small_multilingual",
                    "recognition_prepare_wait_elapsed_sec": 1.25,
                    "recognition_prepare_source": "prewarm_task",
                    "recognition_prepare_cache_hit": True,
                    "status": "ok",
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                },
            ],
            "--require-whisper-menu-prepare-proof",
            "--expected-whisper-menu-prepare-source",
            "prewarm_task",
            "--require-whisper-menu-prepare-cache-hit",
            "--expected-whisper-menu-prepare-model-id",
            "small_multilingual",
            "--max-whisper-menu-prepare-wait-sec",
            "0.5",
            "--require-whisper-menu-recognition-progress-visible",
        )

        self.assertEqual(result.returncode, 1)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["whisper_menu_prepare_wait_elapsed_sec_max"], 1.25)
        self.assertIn(
            "whisper_menu_prepare_wait_elapsed_sec too high value=1.25 max=0.5",
            payload["failures"],
        )


if __name__ == "__main__":
    unittest.main(verbosity=2)
