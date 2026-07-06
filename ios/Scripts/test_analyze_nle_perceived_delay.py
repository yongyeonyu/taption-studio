#!/usr/bin/env python3
from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("analyze_nle_perceived_delay.py")


class AnalyzeNLEPerceivedDelayTests(unittest.TestCase):
    def write_log(self, directory: Path, name: str, records: list[dict]) -> Path:
        path = directory / name
        path.write_text(
            "".join(json.dumps(record, sort_keys=True) + "\n" for record in records),
            encoding="utf-8",
        )
        return path

    def run_analyzer(self, log: Path, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [sys.executable, str(SCRIPT), "--log", str(log), *args],
            check=False,
            text=True,
            capture_output=True,
        )

    def test_passes_required_nle_delay_events_with_thresholds(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "latest.jsonl",
                [
                    {
                        "event": "nle_multiclip_timeline_updated",
                        "status": "ok",
                        "multiclip_import_elapsed_ms": 12,
                    },
                    {
                        "event": "nle_clip_focus_changed",
                        "status": "ok",
                        "clip_focus_elapsed_ms": 4,
                    },
                    {
                        "event": "nle_clip_deleted",
                        "status": "ok",
                        "source": "video_player_close_button",
                        "target_resolution": "selected_clip",
                        "clip_delete_elapsed_ms": 7,
                    },
                    {
                        "event": "nle_clip_joined",
                        "status": "ok",
                        "clip_join_elapsed_ms": 9,
                    },
                    {
                        "event": "nle_clip_merge_proposal_popup_presented",
                        "allows_merge": True,
                    },
                    {
                        "event": "nle_multisource_composition_rebuild_completed",
                        "status": "ok",
                        "composition_rebuild_elapsed_ms": 55,
                    },
                    {
                        "event": "waveform_loaded",
                        "status": "ok",
                        "elapsed_ms": 140,
                    },
                    {
                        "event": "waveform_partial_loaded",
                        "status": "partial",
                        "render_applied": True,
                        "cache_level_count": 1,
                        "elapsed_ms": 40,
                    },
                    {
                        "event": "waveform_speech_region_loaded",
                        "status": "ok",
                        "elapsed_ms": 130,
                    },
                    {
                        "event": "nle_multisource_waveform_vad_combined_load_completed",
                        "status": "ok",
                        "load_mode": "combined_waveform_speech_region",
                        "used_combined_reader": True,
                        "cache_hit": False,
                        "waveform_elapsed_ms": 82,
                        "speech_region_elapsed_ms": 83,
                        "peak_count": 420,
                        "range_count": 3,
                    },
                    {
                        "event": "swiftui_playback_publish_budget",
                        "status": "ok",
                        "is_playing": True,
                        "is_c109_playback_position_coalescing_active": True,
                        "is_c110_localized_boundary_visual_transaction_active": True,
                        "is_c111_root_active_subtitle_publish_suppression_active": True,
                        "is_c117_boundary_position_publish_reducer_active": True,
                        "is_c127_active_subtitle_sync_diagnostic_coalescing_active": True,
                        "is_c129_playback_deferral_active": True,
                        "current_frame": 120,
                        "swiftui_publish_event_count": 0,
                        "active_subtitle_projection_reuse_count": 58,
                        "playback_position_publish_count": 21,
                        "playback_position_publish_skip_count": 1,
                        "c109_playback_position_publish_interval_ms": 66.6667,
                        "c109_playback_position_publish_coalesced_count": 37,
                        "c109_boundary_position_publish_coalesced_count": 1,
                        "c117_playback_position_publish_count": 21,
                        "c117_boundary_position_publish_attempt_count": 1,
                        "c117_boundary_position_publish_suppressed_count": 2,
                        "c117_boundary_position_publish_sent_count": 1,
                        "c111_budget_root_active_subtitle_publish_count": 0,
                        "c111_budget_root_active_subtitle_publish_suppressed_count": 1,
                        "c111_budget_visual_transaction_bus_publish_count": 1,
                        "c128_playback_boundary_snapshot_lookup_ms_max": 0.006,
                        "frame_time_p95_ms": 12.5,
                        "frame_time_max_ms": 14.0,
                        "frame_sample_count": 4,
                        "source_fps": 30.0,
                        "observer_fps": 30,
                        "display_fps": 60,
                        "dropped_video_frames": 0,
                        "layout_count": 0,
                        "avplayer_item_rebuild_count": 0,
                    },
                    {
                        "event": "whisper_progressive_proof_completed",
                        "status": "ok",
                        "proof_interaction_sample_source": "proof_simulated_edit_seek_playback_toggle",
                        "playback_stutter_status": "measured_ok",
                        "playback_toggle_start_command_sample_count": 2,
                        "playback_toggle_start_command_p95_ms": 9.5,
                        "playback_frame_progress_wait_sample_count": 2,
                        "playback_frame_progressed_count": 1,
                    },
                    {
                        "event": "input_touch_trackpad_drag_summary",
                        "screen": "editor",
                        "phase": "ended",
                        "current_session_marker": True,
                        "has_current_session_marker": True,
                        "input_kind": "touch",
                        "touch_window_kind": "playhead_drag",
                        "touch_down_elapsed_ms": 1680,
                        "touch_down_to_first_preview_ms": 5,
                        "touch_move_to_visual_ms": 2,
                        "touch_move_to_visual_p95_ms": 1.4,
                        "touch_visual_callback_gap_max_ms": 8,
                        "touch_sample_rate_hz": 60,
                        "touch_sample_count": 80,
                        "touch_move_event_count": 79,
                        "gesture_intent_lock_ms": 4,
                        "coalesced_touch_total": 3,
                        "predicted_touch_total": 240,
                        "visual_callback_count_per_drag": 80,
                        "model_commit_count_per_drag": 80,
                        "snap_lookup_count": 0,
                        "snap_candidate_lookup_ms": 0,
                        "render_packet_rebuild_count": 0,
                        "swiftui_publish_count_per_drag": 79,
                    },
                ],
            )
            result = self.run_analyzer(
                log,
                "--require-event",
                "multiclip_import",
                "--require-event",
                "clip_focus",
                "--require-event",
                "clip_delete",
                "--require-event",
                "clip_join",
                "--require-event",
                "clip_merge_popup",
                "--require-event",
                "composition_rebuild",
                "--require-event",
                "waveform_load",
                "--require-event",
                "waveform_first_visible",
                "--require-event",
                "vad_load",
                "--require-event",
                "combined_waveform_vad_load",
                "--require-event",
                "playback_publish",
                "--require-event",
                "playback_start",
                "--require-event",
                "interaction_frame_budget",
                "--require-event",
                "timeline_drag",
                "--max-operation-elapsed-ms",
                "100",
                "--max-composition-rebuild-elapsed-ms",
                "120",
                "--max-waveform-elapsed-ms",
                "200",
                "--max-vad-elapsed-ms",
                "200",
                "--max-playback-start-command-p95-ms",
                "33.4",
                "--max-frame-time-p95-ms",
                "16.7",
            )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["failures"], [])
        self.assertEqual(payload["summaries"]["clip_focus"]["elapsed_max_ms"], 4)
        self.assertEqual(payload["summaries"]["composition_rebuild"]["elapsed_p95_ms"], 55)
        self.assertEqual(payload["summaries"]["waveform_first_visible"]["elapsed_min_ms"], 40)
        self.assertEqual(payload["summaries"]["waveform_first_visible"]["elapsed_max_ms"], 140)
        self.assertEqual(payload["summaries"]["combined_waveform_vad_load"]["elapsed_max_ms"], 82)
        self.assertEqual(
            payload["summaries"]["combined_waveform_vad_load"]["numeric_fields"]["range_count"]["max"],
            3,
        )
        self.assertEqual(
            payload["summaries"]["playback_publish"]["numeric_fields"]["playback_position_publish_count"]["max"],
            21,
        )
        self.assertEqual(
            payload["summaries"]["playback_publish"]["numeric_fields"]["swiftui_publish_event_count"]["max"],
            0,
        )
        self.assertEqual(
            payload["summaries"]["playback_start"]["numeric_fields"]["playback_toggle_start_command_p95_ms"]["max"],
            9.5,
        )
        self.assertEqual(
            payload["summaries"]["interaction_frame_budget"]["numeric_fields"]["frame_time_p95_ms"]["max"],
            12.5,
        )
        self.assertEqual(payload["summaries"]["timeline_drag"]["elapsed_max_ms"], 2)
        self.assertEqual(
            payload["summaries"]["timeline_drag"]["numeric_fields"]["model_commit_count_per_drag"]["max"],
            80,
        )

    def test_rejects_missing_required_event_and_elapsed_field(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "latest.jsonl",
                [
                    {
                        "event": "nle_clip_focus_changed",
                        "status": "ok",
                    }
                ],
            )
            result = self.run_analyzer(
                log,
                "--require-event",
                "multiclip_import",
                "--require-event",
                "clip_focus",
            )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_required_event_multiclip_import", payload["failures"])
        self.assertIn("missing_elapsed_field_clip_focus_clip_focus_elapsed_ms", payload["failures"])

    def test_rejects_elapsed_threshold_violation(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "latest.jsonl",
                [
                    {
                        "event": "nle_clip_deleted",
                        "status": "ok",
                        "source": "video_player_close_button",
                        "target_resolution": "selected_clip",
                        "clip_delete_elapsed_ms": 350,
                    }
                ],
            )
            result = self.run_analyzer(
                log,
                "--require-event",
                "clip_delete",
                "--max-operation-elapsed-ms",
                "120",
            )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "clip_delete_clip_delete_elapsed_ms_too_high_value_350_max_120",
            payload["failures"],
        )

    def test_rejects_interaction_frame_budget_threshold_violation(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "latest.jsonl",
                [
                    {
                        "event": "swiftui_playback_publish_budget",
                        "status": "ok",
                        "frame_time_p95_ms": 41,
                        "frame_time_max_ms": 48,
                        "frame_sample_count": 8,
                        "source_fps": 30.0,
                        "observer_fps": 30,
                        "display_fps": 60,
                        "dropped_video_frames": 0,
                        "playback_position_publish_count": 2,
                        "layout_count": 0,
                        "avplayer_item_rebuild_count": 0,
                    }
                ],
            )
            result = self.run_analyzer(
                log,
                "--require-event",
                "interaction_frame_budget",
                "--max-frame-time-p95-ms",
                "16.7",
            )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "interaction_frame_budget_frame_time_p95_ms_too_high_value_41_max_16.7",
            payload["failures"],
        )

    def test_retained_engine_gate_profile_requires_layer_tile_and_frame_input_evidence(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "engine.jsonl",
                [
                    {
                        "event": "timeline_engine_profile_sample",
                        "status": "ok",
                        "timeline_render_backend": "calayer",
                        "surface_role": "playhead_layer",
                        "layer_node_count": 3,
                        "layer_pool_reuse_count": 2,
                        "tile_cache_hit_count": 4,
                        "tile_cache_miss_count": 1,
                        "frame_input_sample_count": 12,
                        "display_fps": 120,
                    },
                    {
                        "event": "swiftui_playback_publish_budget",
                        "status": "ok",
                        "frame_time_p95_ms": 12.5,
                        "frame_time_max_ms": 15.0,
                        "frame_sample_count": 12,
                        "source_fps": 30.0,
                        "observer_fps": 30,
                        "display_fps": 120,
                        "dropped_video_frames": 0,
                        "playback_position_publish_count": 2,
                        "layout_count": 0,
                        "avplayer_item_rebuild_count": 0,
                    },
                ],
            )
            result = self.run_analyzer(
                log,
                "--gate-profile",
                "retained-engine-v1",
                "--max-frame-time-p95-ms",
                "16.7",
            )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["gate_profile"], "retained-engine-v1")
        self.assertEqual(
            payload["required_events"],
            ["engine_render_profile", "interaction_frame_budget"],
        )
        self.assertEqual(payload["failures"], [])
        self.assertEqual(
            payload["summaries"]["engine_render_profile"]["numeric_fields"]["layer_node_count"]["max"],
            3,
        )

    def test_retained_engine_gate_profile_fails_closed_on_swiftui_or_missing_tile_fields(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "engine.jsonl",
                [
                    {
                        "event": "timeline_engine_profile_sample",
                        "status": "ok",
                        "timeline_render_backend": "swiftui",
                        "surface_role": "playhead_layer",
                        "layer_node_count": 0,
                        "layer_pool_reuse_count": 1,
                        "tile_cache_hit_count": 0,
                        "frame_input_sample_count": 0,
                        "display_fps": 120,
                    },
                    {
                        "event": "swiftui_playback_publish_budget",
                        "status": "ok",
                        "frame_time_p95_ms": 12.5,
                        "frame_time_max_ms": 15.0,
                        "frame_sample_count": 12,
                        "source_fps": 30.0,
                        "observer_fps": 30,
                        "display_fps": 120,
                        "dropped_video_frames": 0,
                        "playback_position_publish_count": 2,
                        "layout_count": 0,
                        "avplayer_item_rebuild_count": 0,
                    },
                ],
            )
            result = self.run_analyzer(log, "--gate-profile", "retained-engine-v1")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "missing_allowed_value_engine_render_profile_timeline_render_backend_calayer_or_metal",
            payload["failures"],
        )
        self.assertIn(
            "missing_numeric_field_engine_render_profile_tile_cache_miss_count",
            payload["failures"],
        )
        self.assertIn(
            "engine_render_profile_layer_node_count_too_low_value_0_min_1",
            payload["failures"],
        )
        self.assertIn(
            "engine_render_profile_frame_input_sample_count_too_low_value_0_min_1",
            payload["failures"],
        )

    def test_legacy_c1xx_gate_profile_keeps_playback_cache_contract(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "legacy.jsonl",
                [
                    {
                        "event": "swiftui_playback_publish_budget",
                        "status": "ok",
                        "frame_time_p95_ms": 12.5,
                        "frame_time_max_ms": 15.0,
                        "frame_sample_count": 12,
                        "source_fps": 30.0,
                        "observer_fps": 30,
                        "display_fps": 120,
                        "dropped_video_frames": 0,
                        "playback_position_publish_count": 2,
                        "layout_count": 0,
                        "avplayer_item_rebuild_count": 0,
                    },
                ],
            )
            result = self.run_analyzer(log, "--gate-profile", "legacy-c1xx-v1")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["gate_profile"], "legacy-c1xx-v1")
        self.assertEqual(
            payload["required_events"],
            ["playback_publish", "playback_start", "interaction_frame_budget"],
        )
        self.assertIn(
            "missing_required_value_playback_publish_is_playing_true",
            payload["failures"],
        )
        self.assertIn("missing_required_event_playback_start", payload["failures"])

    def test_rejects_clip_delete_without_selected_or_playhead_synced_target(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "latest.jsonl",
                [
                    {
                        "event": "nle_clip_deleted",
                        "status": "ok",
                        "source": "video_player_close_button",
                        "target_resolution": "full_video_close",
                        "clip_delete_elapsed_ms": 4,
                    }
                ],
            )
            result = self.run_analyzer(log, "--require-event", "clip_delete")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "missing_allowed_value_clip_delete_target_resolution_selected_clip_or_playhead_synced_clip",
            payload["failures"],
        )

    def test_passes_timeline_drag_touch_contract(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "input.jsonl",
                [
                    {
                        "event": "input_touch_trackpad_drag_summary",
                        "screen": "editor",
                        "phase": "ended",
                        "current_session_marker": True,
                        "has_current_session_marker": True,
                        "input_kind": "touch",
                        "touch_window_kind": "trackpad_pan",
                        "touch_down_elapsed_ms": 1740,
                        "touch_down_to_first_preview_ms": 6,
                        "touch_move_to_visual_ms": 3,
                        "touch_move_to_visual_p95_ms": 1.7,
                        "touch_visual_callback_gap_max_ms": 9,
                        "touch_sample_rate_hz": 60,
                        "touch_sample_count": 90,
                        "touch_move_event_count": 89,
                        "gesture_intent_lock_ms": 5,
                        "coalesced_touch_total": 1,
                        "predicted_touch_total": 280,
                        "visual_callback_count_per_drag": 90,
                        "model_commit_count_per_drag": 90,
                        "snap_lookup_count": 0,
                        "snap_candidate_lookup_ms": 0,
                        "render_packet_rebuild_count": 0,
                        "swiftui_publish_count_per_drag": 89,
                    }
                ],
            )
            result = self.run_analyzer(log, "--require-event", "timeline_drag")

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["failures"], [])

    def test_rejects_timeline_drag_preview_without_touch_summary(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "input.jsonl",
                [
                    {
                        "event": "timeline_drag_preview_updated",
                        "touch_move_to_visual_ms": 3,
                    }
                ],
            )
            result = self.run_analyzer(log, "--require-event", "timeline_drag")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_required_event_timeline_drag", payload["failures"])

    def test_rejects_timeline_drag_missing_markers_or_wrong_window(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "input.jsonl",
                [
                    {
                        "event": "input_touch_trackpad_drag_summary",
                        "screen": "editor",
                        "phase": "ended",
                        "current_session_marker": False,
                        "has_current_session_marker": False,
                        "input_kind": "touch",
                        "touch_window_kind": "two_finger_slice",
                        "touch_down_elapsed_ms": 12,
                        "touch_down_to_first_preview_ms": 2,
                        "touch_move_to_visual_ms": 1,
                        "touch_move_to_visual_p95_ms": 1,
                        "touch_visual_callback_gap_max_ms": -1,
                        "touch_sample_rate_hz": 180,
                        "touch_sample_count": 2,
                        "touch_move_event_count": 1,
                        "gesture_intent_lock_ms": 1,
                        "coalesced_touch_total": 0,
                        "predicted_touch_total": 0,
                        "visual_callback_count_per_drag": 1,
                        "model_commit_count_per_drag": 1,
                        "snap_lookup_count": 0,
                        "snap_candidate_lookup_ms": 0,
                        "render_packet_rebuild_count": 0,
                        "swiftui_publish_count_per_drag": 0,
                    }
                ],
            )
            result = self.run_analyzer(log, "--require-event", "timeline_drag")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "missing_required_value_timeline_drag_current_session_marker_true",
            payload["failures"],
        )
        self.assertIn(
            "missing_allowed_value_timeline_drag_touch_window_kind_playhead_drag_or_trackpad_pan",
            payload["failures"],
        )

    def test_rejects_timeline_drag_thresholds_and_empty_model_commit(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "input.jsonl",
                [
                    {
                        "event": "input_touch_trackpad_drag_summary",
                        "screen": "editor",
                        "phase": "ended",
                        "current_session_marker": True,
                        "has_current_session_marker": True,
                        "input_kind": "touch",
                        "touch_window_kind": "playhead_drag",
                        "touch_down_elapsed_ms": 120,
                        "touch_down_to_first_preview_ms": 31,
                        "touch_move_to_visual_ms": 20,
                        "touch_move_to_visual_p95_ms": 9,
                        "touch_visual_callback_gap_max_ms": 11,
                        "touch_sample_rate_hz": 60,
                        "touch_sample_count": 1,
                        "touch_move_event_count": 1,
                        "gesture_intent_lock_ms": 13,
                        "coalesced_touch_total": 0,
                        "predicted_touch_total": 0,
                        "visual_callback_count_per_drag": 1,
                        "model_commit_count_per_drag": 0,
                        "snap_lookup_count": 0,
                        "snap_candidate_lookup_ms": 0,
                        "render_packet_rebuild_count": 0,
                        "swiftui_publish_count_per_drag": 1,
                    }
                ],
            )
            result = self.run_analyzer(log, "--require-event", "timeline_drag")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "timeline_drag_touch_move_to_visual_ms_too_high_value_20_max_16.7",
            payload["failures"],
        )
        self.assertIn(
            "timeline_drag_touch_down_to_first_preview_ms_too_high_value_31_max_30",
            payload["failures"],
        )
        self.assertIn(
            "timeline_drag_model_commit_count_per_drag_too_low_value_0_min_1",
            payload["failures"],
        )

    def test_waveform_first_visible_threshold_ignores_progress_only_partial(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "latest.jsonl",
                [
                    {
                        "event": "waveform_partial_loaded",
                        "status": "partial",
                        "render_applied": False,
                        "cache_level_count": 0,
                        "elapsed_ms": 42,
                    },
                    {
                        "event": "waveform_partial_loaded",
                        "status": "partial",
                        "render_applied": True,
                        "cache_level_count": 1,
                        "elapsed_ms": 2672,
                    },
                ],
            )
            result = self.run_analyzer(
                log,
                "--require-event",
                "waveform_first_visible",
                "--max-waveform-elapsed-ms",
                "3000",
            )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["failures"], [])
        self.assertEqual(payload["summaries"]["waveform_first_visible"]["elapsed_min_ms"], 2672)
        self.assertEqual(payload["summaries"]["waveform_first_visible"]["elapsed_max_ms"], 2672)

    def test_waveform_first_visible_rejects_progress_only_partial(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "latest.jsonl",
                [
                    {
                        "event": "waveform_partial_loaded",
                        "status": "partial",
                        "render_applied": False,
                        "cache_level_count": 0,
                        "elapsed_ms": 42,
                    },
                ],
            )
            result = self.run_analyzer(
                log,
                "--require-event",
                "waveform_first_visible",
                "--max-waveform-elapsed-ms",
                "1500",
            )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_required_event_waveform_first_visible", payload["failures"])
        self.assertEqual(payload["summaries"]["waveform_first_visible"]["count"], 0)

    def test_rejects_combined_waveform_vad_speech_elapsed_threshold(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "latest.jsonl",
                [
                    {
                        "event": "nle_multisource_waveform_vad_combined_load_completed",
                        "status": "ok",
                        "load_mode": "combined_waveform_speech_region",
                        "used_combined_reader": True,
                        "cache_hit": False,
                        "waveform_elapsed_ms": 90,
                        "speech_region_elapsed_ms": 1800,
                        "peak_count": 120,
                        "range_count": 2,
                    }
                ],
            )
            result = self.run_analyzer(
                log,
                "--require-event",
                "combined_waveform_vad_load",
                "--max-vad-elapsed-ms",
                "1500",
            )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "combined_waveform_vad_load_speech_region_elapsed_ms_too_high_value_1800_max_1500",
            payload["failures"],
        )

    def test_rejects_combined_waveform_vad_event_missing_required_fields(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "latest.jsonl",
                [
                    {
                        "event": "nle_multisource_waveform_vad_combined_load_completed",
                        "status": "ok",
                        "load_mode": "waveform_only",
                        "used_combined_reader": False,
                        "waveform_elapsed_ms": 90,
                    }
                ],
            )
            result = self.run_analyzer(
                log,
                "--require-event",
                "combined_waveform_vad_load",
            )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "missing_required_field_combined_waveform_vad_load_cache_hit",
            payload["failures"],
        )
        self.assertIn(
            "missing_required_value_combined_waveform_vad_load_load_mode_combined_waveform_speech_region",
            payload["failures"],
        )
        self.assertIn(
            "missing_required_value_combined_waveform_vad_load_used_combined_reader_true",
            payload["failures"],
        )
        self.assertIn(
            "missing_numeric_field_combined_waveform_vad_load_speech_region_elapsed_ms",
            payload["failures"],
        )

    def test_rejects_playback_publish_missing_budget_contract(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "latest.jsonl",
                [
                    {
                        "event": "swiftui_playback_publish_budget",
                        "status": "ok",
                        "is_playing": False,
                        "is_c109_playback_position_coalescing_active": True,
                        "playback_position_publish_count": 1,
                    }
                ],
            )
            result = self.run_analyzer(
                log,
                "--require-event",
                "playback_publish",
            )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "missing_required_value_playback_publish_is_playing_true",
            payload["failures"],
        )
        self.assertIn(
            "missing_required_value_playback_publish_is_c117_boundary_position_publish_reducer_active_true",
            payload["failures"],
        )
        self.assertIn(
            "missing_numeric_field_playback_publish_swiftui_publish_event_count",
            payload["failures"],
        )
        self.assertIn(
            "missing_numeric_field_playback_publish_c109_playback_position_publish_interval_ms",
            payload["failures"],
        )

    def test_rejects_playback_start_slow_command_or_no_frame_progress(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "latest.jsonl",
                [
                    {
                        "event": "whisper_progressive_proof_completed",
                        "status": "ok",
                        "proof_interaction_sample_source": "proof_simulated_edit_seek_playback_toggle",
                        "playback_stutter_status": "measured_ok",
                        "playback_toggle_start_command_sample_count": 1,
                        "playback_toggle_start_command_p95_ms": 45.0,
                        "playback_frame_progress_wait_sample_count": 1,
                        "playback_frame_progressed_count": 0,
                    }
                ],
            )
            result = self.run_analyzer(
                log,
                "--require-event",
                "playback_start",
                "--max-playback-start-command-p95-ms",
                "33.4",
            )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "playback_start_playback_toggle_start_command_p95_ms_too_high_value_45_max_33.4",
            payload["failures"],
        )
        self.assertIn(
            "playback_start_playback_frame_progressed_count_too_low_value_0_min_1",
            payload["failures"],
        )

    def test_rejects_playback_start_missing_aggregate_fields(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "latest.jsonl",
                [
                    {
                        "event": "whisper_progressive_proof_completed",
                        "status": "ok",
                        "proof_interaction_sample_source": "proof_simulated_edit_seek_playback_toggle",
                        "playback_stutter_status": "measured_ok",
                        "playback_frame_progressed_count": 1,
                    }
                ],
            )
            result = self.run_analyzer(log, "--require-event", "playback_start")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "missing_numeric_field_playback_start_playback_toggle_start_command_sample_count",
            payload["failures"],
        )
        self.assertIn(
            "missing_numeric_field_playback_start_playback_toggle_start_command_p95_ms",
            payload["failures"],
        )

    def test_passes_composition_topology_for_parallel_tracks(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "latest.jsonl",
                [
                    {
                        "event": "nle_multisource_composition_rebuild_completed",
                        "status": "ok",
                        "clip_count": 3,
                        "timeline_track_count": 2,
                        "composition_video_track_count": 2,
                        "composition_video_segment_count": 3,
                        "composition_rebuild_elapsed_ms": 80,
                    }
                ],
            )
            result = self.run_analyzer(
                log,
                "--require-event",
                "composition_topology",
                "--max-composition-rebuild-elapsed-ms",
                "120",
            )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["failures"], [])
        self.assertEqual(
            payload["summaries"]["composition_topology"]["numeric_fields"]["timeline_track_count"]["max"],
            2,
        )

    def test_rejects_composition_topology_collapsed_parallel_tracks(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "latest.jsonl",
                [
                    {
                        "event": "nle_multisource_composition_rebuild_completed",
                        "status": "ok",
                        "clip_count": 3,
                        "timeline_track_count": 2,
                        "composition_video_track_count": 1,
                        "composition_video_segment_count": 2,
                        "composition_rebuild_elapsed_ms": 80,
                    }
                ],
            )
            result = self.run_analyzer(log, "--require-event", "composition_topology")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "composition_topology_video_track_count_too_low_value_1_min_2",
            payload["failures"],
        )
        self.assertIn(
            "composition_topology_video_segment_count_too_low_value_2_min_3",
            payload["failures"],
        )

    def test_rejects_playback_publish_budget_thresholds(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "latest.jsonl",
                [
                    {
                        "event": "swiftui_playback_publish_budget",
                        "status": "ok",
                        "is_playing": True,
                        "is_c109_playback_position_coalescing_active": True,
                        "is_c110_localized_boundary_visual_transaction_active": True,
                        "is_c111_root_active_subtitle_publish_suppression_active": True,
                        "is_c117_boundary_position_publish_reducer_active": True,
                        "is_c127_active_subtitle_sync_diagnostic_coalescing_active": True,
                        "is_c129_playback_deferral_active": True,
                        "current_frame": 33,
                        "swiftui_publish_event_count": 1,
                        "active_subtitle_projection_reuse_count": 0,
                        "playback_position_publish_count": 33,
                        "playback_position_publish_skip_count": 0,
                        "c109_playback_position_publish_interval_ms": 80,
                        "c109_playback_position_publish_coalesced_count": 0,
                        "c109_boundary_position_publish_coalesced_count": 0,
                        "c117_playback_position_publish_count": 33,
                        "c117_boundary_position_publish_attempt_count": 0,
                        "c117_boundary_position_publish_suppressed_count": 0,
                        "c117_boundary_position_publish_sent_count": 2,
                        "c111_budget_root_active_subtitle_publish_count": 0,
                        "c111_budget_root_active_subtitle_publish_suppressed_count": 0,
                        "c111_budget_visual_transaction_bus_publish_count": 2,
                        "c128_playback_boundary_snapshot_lookup_ms_max": 9,
                    }
                ],
            )
            result = self.run_analyzer(
                log,
                "--require-event",
                "playback_publish",
            )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "playback_publish_swiftui_publish_event_count_too_high_value_1_max_0",
            payload["failures"],
        )
        self.assertIn(
            "playback_publish_playback_position_publish_count_too_high_value_33_max_32",
            payload["failures"],
        )
        self.assertIn(
            "playback_publish_c128_playback_boundary_snapshot_lookup_ms_max_too_high_value_9_max_8",
            payload["failures"],
        )

    def test_passes_recognition_delay_contract_for_nle_player_asset(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "recognition.jsonl",
                [
                    {
                        "event": "whisper_menu_recognition_started",
                        "status": "started",
                        "recognition_media_source": "nle_player_asset",
                        "progress_visible": True,
                        "live_accuracy_policy": "stable_rows_only",
                        "recognizing_rows_published": False,
                        "duration_sec": 60.0,
                        "clip_limit_sec": 60.0,
                        "worker_count": 2,
                        "progress_fraction": 0.01,
                    },
                    {
                        "event": "whisper_progressive_placeholder_timeline_installed",
                        "status": "ok",
                        "placeholder_latency_sec": 0.04,
                        "placeholder_gap_count": 12,
                        "placeholder_gap_coverage_sec": 60.0,
                    },
                    {
                        "event": "whisper_progressive_review_snapshot",
                        "status": "ok",
                        "live_accuracy_policy": "stable_rows_only",
                        "progress_visible": True,
                        "snapshot_main_actor_publish_elapsed_ms": 5.0,
                        "first_visible_draft_latency_sec": 3.2,
                        "recognition_first_visible_draft_latency_sec": 2.7,
                        "runtime_audio_extraction_elapsed_sec": 0.2,
                        "runtime_vad_elapsed_sec": 0.4,
                        "runtime_transcription_elapsed_sec": 1.3,
                        "runtime_window_elapsed_sec": 1.6,
                    },
                    {
                        "event": "whisper_progressive_proof_completed",
                        "status": "ok",
                        "live_accuracy_policy": "stable_rows_only",
                        "first_visible_draft_latency_sec": 3.2,
                        "recognition_first_visible_draft_latency_sec": 2.7,
                        "model_prepare_elapsed_sec": 0.9,
                        "runtime_audio_extraction_elapsed_sec": 0.2,
                        "runtime_vad_elapsed_sec": 0.4,
                        "runtime_transcription_elapsed_sec": 1.3,
                        "runtime_window_elapsed_sec": 1.6,
                    },
                ],
            )
            result = self.run_analyzer(
                log,
                "--require-event",
                "recognition_start",
                "--require-event",
                "recognition_placeholder",
                "--require-event",
                "recognition_snapshot_publish",
                "--require-event",
                "recognition_first_visible_draft",
                "--max-recognition-placeholder-latency-sec",
                "0.5",
                "--max-recognition-first-visible-draft-latency-sec",
                "4.0",
                "--max-recognition-snapshot-publish-elapsed-ms",
                "12.0",
            )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["failures"], [])
        self.assertEqual(
            payload["summaries"]["recognition_start"]["numeric_fields"]["worker_count"]["max"],
            2,
        )
        self.assertEqual(
            payload["summaries"]["recognition_placeholder"]["numeric_fields"]["placeholder_gap_count"]["max"],
            12,
        )
        self.assertEqual(
            payload["summaries"]["recognition_snapshot_publish"]["numeric_fields"]["snapshot_main_actor_publish_elapsed_ms"]["max"],
            5.0,
        )
        self.assertEqual(
            payload["summaries"]["recognition_first_visible_draft"]["numeric_fields"]["runtime_transcription_elapsed_sec"]["max"],
            1.3,
        )

    def test_rejects_recognition_start_without_nle_source_or_accuracy_policy(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "recognition.jsonl",
                [
                    {
                        "event": "whisper_menu_recognition_started",
                        "status": "started",
                        "recognition_media_source": "file_url",
                        "progress_visible": False,
                        "live_accuracy_policy": "recognizing_rows",
                        "recognizing_rows_published": True,
                        "duration_sec": 60.0,
                        "clip_limit_sec": 60.0,
                        "worker_count": 2,
                        "progress_fraction": 0.01,
                    }
                ],
            )
            result = self.run_analyzer(log, "--require-event", "recognition_start")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "missing_required_value_recognition_start_recognition_media_source_nle_player_asset",
            payload["failures"],
        )
        self.assertIn(
            "missing_required_value_recognition_start_progress_visible_true",
            payload["failures"],
        )
        self.assertIn(
            "missing_required_value_recognition_start_live_accuracy_policy_stable_rows_only",
            payload["failures"],
        )
        self.assertIn(
            "missing_required_value_recognition_start_recognizing_rows_published_false",
            payload["failures"],
        )

    def test_rejects_recognition_latency_thresholds_and_missing_runtime_fields(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "recognition.jsonl",
                [
                    {
                        "event": "whisper_progressive_placeholder_timeline_installed",
                        "status": "ok",
                        "placeholder_latency_sec": 1.2,
                        "placeholder_gap_count": 12,
                        "placeholder_gap_coverage_sec": 60.0,
                    },
                    {
                        "event": "whisper_progressive_review_snapshot",
                        "status": "ok",
                        "live_accuracy_policy": "stable_rows_only",
                        "progress_visible": True,
                        "snapshot_main_actor_publish_elapsed_ms": 18.0,
                        "first_visible_draft_latency_sec": 6.5,
                        "recognition_first_visible_draft_latency_sec": 5.5,
                        "runtime_audio_extraction_elapsed_sec": 0.2,
                        "runtime_vad_elapsed_sec": 0.4,
                        "runtime_transcription_elapsed_sec": 1.3,
                        "runtime_window_elapsed_sec": 1.6,
                    },
                    {
                        "event": "whisper_progressive_proof_completed",
                        "status": "ok",
                        "live_accuracy_policy": "stable_rows_only",
                        "first_visible_draft_latency_sec": 6.5,
                        "recognition_first_visible_draft_latency_sec": 5.5,
                        "model_prepare_elapsed_sec": 0.9,
                        "runtime_audio_extraction_elapsed_sec": 0.2,
                        "runtime_transcription_elapsed_sec": 1.3,
                        "runtime_window_elapsed_sec": 1.6,
                    },
                ],
            )
            result = self.run_analyzer(
                log,
                "--require-event",
                "recognition_placeholder",
                "--require-event",
                "recognition_snapshot_publish",
                "--require-event",
                "recognition_first_visible_draft",
                "--max-recognition-placeholder-latency-sec",
                "0.5",
                "--max-recognition-first-visible-draft-latency-sec",
                "4.0",
                "--max-recognition-snapshot-publish-elapsed-ms",
                "12.0",
            )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "recognition_placeholder_placeholder_latency_sec_too_high_value_1.2_max_0.5",
            payload["failures"],
        )
        self.assertIn(
            "recognition_snapshot_publish_first_visible_draft_latency_sec_too_high_value_6.5_max_4",
            payload["failures"],
        )
        self.assertIn(
            "recognition_snapshot_publish_snapshot_main_actor_publish_elapsed_ms_too_high_value_18_max_12",
            payload["failures"],
        )
        self.assertIn(
            "missing_numeric_field_recognition_first_visible_draft_runtime_vad_elapsed_sec",
            payload["failures"],
        )

    def test_rejects_invalid_json_records(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = root / "latest.jsonl"
            log.write_text("{not-json}\n", encoding="utf-8")
            result = self.run_analyzer(
                log,
                "--require-event",
                "clip_focus",
            )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["invalid_json_record_count"], 1)
        self.assertIn("invalid_json_record_present", payload["failures"])

    def test_rejects_missing_required_event_contract(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = self.write_log(
                root,
                "latest.jsonl",
                [
                    {
                        "event": "nle_clip_focus_changed",
                        "status": "ok",
                        "clip_focus_elapsed_ms": 3,
                    }
                ],
            )
            result = self.run_analyzer(log)

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn("missing_required_event_contract", payload["failures"])

    def test_rejects_empty_log(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = root / "latest.jsonl"
            log.write_text("", encoding="utf-8")
            result = self.run_analyzer(
                log,
                "--require-event",
                "clip_focus",
            )

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["record_count"], 0)
        self.assertIn("no_log_records_present", payload["failures"])
        self.assertIn("missing_required_event_clip_focus", payload["failures"])


if __name__ == "__main__":
    unittest.main()
