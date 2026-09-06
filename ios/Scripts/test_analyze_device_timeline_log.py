#!/usr/bin/env python3
import json
import subprocess
import tempfile
import unittest
from datetime import datetime, timedelta, timezone
from pathlib import Path


SCRIPT = Path(__file__).with_name("analyze_device_timeline_log.py")


class AnalyzeDeviceTimelineLogTests(unittest.TestCase):
    def write_jsonl(self, directory: Path, name: str, records: list[dict]) -> Path:
        path = directory / name
        with path.open("w", encoding="utf-8") as handle:
            for record in records:
                handle.write(json.dumps(record) + "\n")
        return path

    def run_script(self, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [str(SCRIPT), *args],
            check=False,
            text=True,
            capture_output=True,
        )

    def parse_summary(self, stdout: str) -> dict:
        return json.JSONDecoder().raw_decode(stdout)[0]

    def boundary_stress_records(
        self,
        start: datetime,
        *,
        session_id: str = "session-boundary-stress",
        tick_skip: int = 12,
        publish_count: int = 3,
        cpu_percent: float = 64.0,
        expected_tick_skip: bool = False,
        dropped_video_frames: int = 0,
    ) -> list[dict]:
        boundary = start + timedelta(seconds=1)
        return [
            {
                "event": "app_launched",
                "timestamp": start.isoformat().replace("+00:00", "Z"),
                "automation_session_id": session_id,
            },
            {
                "event": "playback_active_subtitle_synced",
                "timestamp": (boundary - timedelta(milliseconds=120)).isoformat().replace("+00:00", "Z"),
                "automation_session_id": session_id,
                "segment_id": "segment-a",
                "is_playing": True,
            },
            {
                "event": "playback_active_subtitle_synced",
                "timestamp": boundary.isoformat().replace("+00:00", "Z"),
                "automation_session_id": session_id,
                "segment_id": "segment-b",
                "is_playing": True,
                "c108_boundary_crossing_index": 1,
                "c108_boundary_transaction_id": "1:segment-a:segment-b",
                "c108_transition_kind": "subtitle_to_subtitle",
            },
            {
                "event": "playhead_time_widget_placement_sample",
                "timestamp": (boundary + timedelta(milliseconds=20)).isoformat().replace("+00:00", "Z"),
                "automation_session_id": session_id,
            },
            {
                "event": "timeline_render_packet_sample",
                "timestamp": (boundary + timedelta(milliseconds=30)).isoformat().replace("+00:00", "Z"),
                "automation_session_id": session_id,
            },
            {
                "event": "playback_performance_sample",
                "timestamp": (boundary + timedelta(milliseconds=40)).isoformat().replace("+00:00", "Z"),
                "automation_session_id": session_id,
                "is_playing": True,
                "process_cpu_percent": cpu_percent,
                "dropped_video_frames": dropped_video_frames,
            },
            {
                "event": "timeline_playback_tick_coalescing_budget",
                "timestamp": (boundary + timedelta(milliseconds=50)).isoformat().replace("+00:00", "Z"),
                "automation_session_id": session_id,
                "timeline_playback_tick_skip_count": tick_skip,
                "timeline_playback_display_tick_skip_count": tick_skip,
                "timeline_playback_tick_dispatch_count": 29,
                "timeline_playback_display_tick_dispatch_count": 29,
                "is_c112_tick_scheduler_evidence_active": True,
                "is_c112_display_tick_skip_expected_by_pixel_threshold": expected_tick_skip,
                "c112_display_link_tick_rate_hz": 120.0,
                "c112_visual_publish_rate_hz": 29.0,
                "c112_target_visual_publish_rate_hz": 30.0,
                "c112_observed_tick_skip_ratio": 0.758 if expected_tick_skip else 0.50,
                "c112_expected_tick_skip_ratio": 0.747 if expected_tick_skip else 0.40,
                "c112_publish_delta_target_ms": 33.0,
            },
            {
                "event": "swiftui_playback_publish_budget",
                "timestamp": (boundary + timedelta(milliseconds=60)).isoformat().replace("+00:00", "Z"),
                "automation_session_id": session_id,
                "swiftui_publish_event_count": 0,
                "playback_position_publish_count": publish_count,
                "is_c109_playback_position_coalescing_active": True,
                "c109_playback_position_publish_interval_ms": 66.6667,
                "c109_playback_position_publish_coalesced_count": 4,
                "c109_boundary_position_publish_coalesced_count": 1,
            },
        ]

    def c113_boundary_records(
        self,
        start: datetime,
        *,
        include_c113: bool = True,
        owner_candidate: str = "static_primitive_pressure",
        violation_count: int = 0,
    ) -> list[dict]:
        boundary = start + timedelta(seconds=1)
        records = [
            {
                "event": "app_launched",
                "timestamp": start.isoformat().replace("+00:00", "Z"),
                "automation_session_id": "session-c113-owner",
            },
            {
                "event": "playback_active_subtitle_synced",
                "timestamp": (boundary - timedelta(milliseconds=120)).isoformat().replace("+00:00", "Z"),
                "automation_session_id": "session-c113-owner",
                "segment_id": "segment-a",
                "is_playing": True,
            },
            {
                "event": "playback_active_subtitle_synced",
                "timestamp": boundary.isoformat().replace("+00:00", "Z"),
                "automation_session_id": "session-c113-owner",
                "segment_id": "segment-b",
                "is_playing": True,
                "c108_boundary_crossing_index": 1,
                "c108_boundary_transaction_id": "1:segment-a:segment-b",
            },
            {
                "event": "playhead_time_widget_placement_sample",
                "timestamp": (boundary + timedelta(milliseconds=20)).isoformat().replace("+00:00", "Z"),
                "automation_session_id": "session-c113-owner",
            },
            {
                "event": "timeline_render_packet_sample",
                "timestamp": (boundary + timedelta(milliseconds=30)).isoformat().replace("+00:00", "Z"),
                "automation_session_id": "session-c113-owner",
                "visible_segment_count": 48,
            },
            {
                "event": "playback_performance_sample",
                "timestamp": (boundary + timedelta(milliseconds=40)).isoformat().replace("+00:00", "Z"),
                "automation_session_id": "session-c113-owner",
                "is_playing": True,
                "process_cpu_percent": 44.0,
                "dropped_video_frames": 0,
            },
            {
                "event": "timeline_playback_tick_coalescing_budget",
                "timestamp": (boundary + timedelta(milliseconds=50)).isoformat().replace("+00:00", "Z"),
                "automation_session_id": "session-c113-owner",
                "timeline_playback_tick_skip_count": 4,
            },
            {
                "event": "swiftui_playback_publish_budget",
                "timestamp": (boundary + timedelta(milliseconds=60)).isoformat().replace("+00:00", "Z"),
                "automation_session_id": "session-c113-owner",
                "swiftui_publish_event_count": 0,
                "playback_position_publish_count": 2,
            },
        ]
        if include_c113:
            records[4].update(
                {
                    "is_c113_visible_density_primitive_pressure_evidence_active": True,
                    "c113_visible_density_count": 96,
                    "c113_static_primitive_count": 192,
                    "c113_dynamic_primitive_count": 4,
                    "c113_primitive_pressure_score": 0.74,
                    "c113_primitive_pressure_violation_count": violation_count,
                    "c113_visible_density_primitive_pressure_owner_candidate": owner_candidate,
                }
            )
        return records

    def c114_boundary_records(
        self,
        start: datetime,
        *,
        include_c114: bool = True,
        owner_candidate: str = "dense_subtitle_track_primitives_reduced",
        violation_count: int = 0,
        interactive_reduction_count: int = 24,
        chrome_reduction_count: int = 18,
        pressure_reduction_count: int = 144,
        hit_test_violation_count: int = 0,
    ) -> list[dict]:
        records = self.c113_boundary_records(start, include_c113=False)
        if include_c114:
            input_hit_test_primitive_count = max(
                0,
                96 - interactive_reduction_count,
            ) + (1 if interactive_reduction_count > 0 else 0)
            records[4].update(
                {
                    "is_c114_dense_track_primitive_reducer_active": True,
                    "c114_interactive_segment_primitive_skipped_count": interactive_reduction_count,
                    "c114_chrome_overlay_primitive_skipped_count": chrome_reduction_count,
                    "c114_static_primitive_count": 144,
                    "c114_static_primitive_reduction_count": pressure_reduction_count,
                    "c114_reduced_static_primitive_pressure_score": 0.42,
                    "c114_hit_test_only_primitive_count": interactive_reduction_count,
                    "c114_input_hit_test_primitive_count": input_hit_test_primitive_count,
                    "c114_input_hit_test_coverage_count": 96,
                    "c114_input_hit_test_preservation_violation_count": hit_test_violation_count,
                    "is_c137_track_hit_test_overlay_active": True,
                    "c137_track_hit_test_overlay_primitive_count": 1,
                    "c137_track_hit_test_overlay_target_count": interactive_reduction_count,
                    "c137_input_hit_test_primitive_reduction_count": max(
                        0,
                        96 - input_hit_test_primitive_count,
                    ),
                    "c137_track_hit_test_overlay_owner_candidate": "track_level_hit_test_overlay",
                    "c114_dense_track_primitive_reducer_owner_candidate": owner_candidate,
                    "c114_dense_track_primitive_reducer_violation_count": violation_count,
                }
            )
        return records

    def test_current_nle_device_log_passes_full_gate(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-1",
                        "timeline_render_backend": "swiftui",
                        "version": "01.00.15",
                        "build": "50",
                    },
                    {
                        "event": "playback_performance_sample",
                        "timestamp": now,
                        "automation_session_id": "session-1",
                        "render_backend": "swiftui",
                        "is_playing": True,
                        "fps": 30.0,
                        "display_fps": 120,
                        "observer_fps": 30,
                        "process_cpu_percent": 42.5,
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-1",
                        "render_backend": "swiftui",
                        "display_hz": 120,
                        "visible_segment_count": 12,
                        "c106_overlay_packet_stability_key": "overlay-layers:v1",
                        "c106_dynamic_overlay_count": 5,
                        "c106_dynamic_overlay_separated_from_static_signature": True,
                        "c106_static_packet_ignores_dynamic_overlay_position": True,
                    },
                    {
                        "event": "subtitle_static_render_surface_rebuilt",
                        "timestamp": now,
                        "automation_session_id": "session-1",
                        "dynamic_selection_excluded_from_static_signature": True,
                        "static_rebuild_count": 1,
                        "status": "ok",
                    },
                    {
                        "event": "video_playback_diagnostic",
                        "timestamp": now,
                        "automation_session_id": "session-1",
                        "dropped_video_frames": 0,
                        "status": "ok",
                    },
                    {
                        "event": "swiftui_playback_publish_budget",
                        "timestamp": now,
                        "automation_session_id": "session-1",
                        "swiftui_publish_event_count": 0,
                        "active_subtitle_projection_reuse_count": 7,
                        "playback_position_publish_count": 9,
                        "playback_position_publish_skip_count": 3,
                        "debug_av_only_cpu_probe_tick_count": 2,
                        "status": "ok",
                    },
                    {
                        "event": "timeline_playback_tick_coalescing_budget",
                        "timestamp": now,
                        "automation_session_id": "session-1",
                        "is_playback_tick_coalescing_active": True,
                        "timeline_playback_tick_skip_count": 12,
                        "timeline_playback_tick_dispatch_count": 4,
                        "timeline_playback_display_tick_skip_count": 8,
                        "timeline_playback_display_tick_dispatch_count": 4,
                        "timeline_playback_source_sync_skip_count": 4,
                        "status": "ok",
                    },
                    {
                        "event": "av1_transcode_completed",
                        "timestamp": now,
                        "automation_session_id": "session-1",
                        "codec_route_source_codec": "av1",
                        "codec_route_decode_backend": "av1_software_decode",
                        "codec_route_encode_backend": "software_hevc_encode",
                        "codec_route_execution_kind": "software",
                        "codec_route_output_codec": "hevc",
                        "codec_route_output_container": "mov",
                        "codec_route_support": "supported",
                        "codec_route_supports_av1_hardware_decode": "false",
                        "codec_route_supports_hevc_hardware_encode": "false",
                        "codec_route_supports_software_av1_decode": "true",
                        "codec_route_supports_software_hevc_encode": "true",
                    },
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_touch_trackpad",
                        "timestamp": now,
                        "automation_session_id": "session-1",
                    }
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
                "--expected-version",
                "01.00.15",
                "--expected-build",
                "50",
                "--require-backend",
                "swiftui",
                "--min-playback-samples",
                "1",
                "--min-render-packet-samples",
                "1",
                "--min-display-fps",
                "120",
                "--require-observer-source-bound",
                "--require-display-observer-decoupled",
                "--max-cpu-p95",
                "65",
                "--max-frame-drop-count",
                "0",
                "--require-frame-drop-evidence",
                "--require-codec-route",
                "--require-static-dynamic-render-evidence",
                "--max-cache-rebuild-events",
                "1",
                "--require-cache-rebuild-counter-evidence",
                "--max-playback-cache-rebuild-events",
                "0",
                "--require-swiftui-publish-counter-evidence",
                "--require-debug-av-only-cpu-probe",
                "--require-timeline-playback-tick-coalescing",
                "--require-c106-overlay-ownership-evidence",
                "--max-swiftui-publish-events",
                "0",
                "--max-keyboard-hide-events",
                "0",
                "--max-focus-acquire-events",
                "0",
            )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn('"automation_session_id": "session-1"', result.stdout)
        self.assertIn('"app_version": "01.00.15"', result.stdout)
        self.assertIn('"app_build": "50"', result.stdout)
        self.assertIn('"playback_sample_count": 1', result.stdout)
        self.assertIn('"render_packet_sample_count": 1', result.stdout)
        self.assertIn('"codec_route_record_count": 1', result.stdout)
        self.assertIn('"static_dynamic_render_record_count": 1', result.stdout)
        self.assertIn('"frame_drop_evidence_record_count": 1', result.stdout)
        self.assertIn('"swiftui_publish_counter_record_count": 1', result.stdout)
        self.assertIn('"active_subtitle_projection_reuse_count": 7', result.stdout)
        self.assertIn('"playback_position_publish_count": 9', result.stdout)
        self.assertIn('"playback_position_publish_skip_count": 3', result.stdout)
        self.assertIn('"debug_av_only_cpu_probe_tick_count": 2', result.stdout)
        self.assertIn('"timeline_playback_tick_coalescing_budget_record_count": 1', result.stdout)
        self.assertIn('"timeline_playback_tick_skip_count": 12', result.stdout)
        self.assertIn('"timeline_playback_tick_dispatch_count": 4', result.stdout)
        self.assertIn('"timeline_playback_display_tick_skip_count": 8', result.stdout)
        self.assertIn('"timeline_playback_display_tick_dispatch_count": 4', result.stdout)
        self.assertIn('"timeline_playback_source_sync_skip_count": 4', result.stdout)
        self.assertIn('"c106_overlay_ownership_record_count": 1', result.stdout)
        self.assertIn('"c106_dynamic_overlay_count_max": 5.0', result.stdout)
        self.assertIn(
            '"c106_static_packet_ignores_dynamic_overlay_position_record_count": 1',
            result.stdout,
        )
        self.assertIn('"display_observer_decoupled": true', result.stdout)

    def test_debug_av_only_cpu_probe_requirement_rejects_missing_tick(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-probe-missing",
                    },
                    {
                        "event": "swiftui_playback_publish_budget",
                        "timestamp": now,
                        "automation_session_id": "session-probe-missing",
                        "swiftui_publish_event_count": 0,
                        "debug_av_only_cpu_probe_tick_count": 0,
                        "status": "ok",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-debug-av-only-cpu-probe",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing debug AV-only CPU probe tick evidence", result.stdout)

    def test_expected_version_and_build_reject_stale_app_log(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-version-1",
                        "version": "01.00.14",
                        "build": "49",
                    }
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--expected-version",
                "01.00.15",
                "--expected-build",
                "50",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("app version mismatch expected=01.00.15 actual=01.00.14", result.stdout)
        self.assertIn("app build mismatch expected=50 actual=49", result.stdout)

    def test_codec_route_requires_execution_kind_and_capability_fields(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-codec-route-1",
                    },
                    {
                        "event": "av1_transcode_completed",
                        "timestamp": now,
                        "automation_session_id": "session-codec-route-1",
                        "codec_route_source_codec": "av1",
                        "codec_route_decode_backend": "av1_software_decode",
                        "codec_route_encode_backend": "software_hevc_encode",
                        "codec_route_output_codec": "hevc",
                        "codec_route_output_container": "mp4",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-codec-route",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing full codec_route_* evidence", result.stdout)

    def test_min_render_packet_samples_rejects_playback_only_log(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-render-packet-1",
                        "timeline_render_backend": "swiftui",
                    },
                    {
                        "event": "playback_performance_sample",
                        "timestamp": now,
                        "automation_session_id": "session-render-packet-1",
                        "render_backend": "swiftui",
                        "is_playing": True,
                        "source_fps": 30.0,
                        "display_fps": 120,
                        "observer_fps": 30,
                        "process_cpu_percent": 42.5,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--min-playback-samples",
                "1",
                "--min-render-packet-samples",
                "1",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("render packet evidence missing samples=0 min=1", result.stdout)

    def test_c103_evidence_gate_rejects_missing_fields(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c103-missing",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c103-missing",
                        "visible_segment_count": 8,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c103-visible-range-filtering-evidence",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "missing C103 evidence field is_c103_visible_range_filtering_active",
            result.stdout,
        )
        self.assertIn(
            "missing C103 evidence field visible_subtitle_render_node_count",
            result.stdout,
        )
        self.assertIn(
            "missing C103 evidence field subtitle_render_node_skipped_count",
            result.stdout,
        )
        self.assertIn(
            "missing C103 evidence field frame_time_widget_sync_sample_count",
            result.stdout,
        )

    def test_c103_evidence_gate_summarizes_valid_records(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c103",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c103",
                        "is_c103_visible_range_filtering_active": True,
                        "visible_subtitle_render_node_count": 7,
                        "subtitle_render_node_skipped_count": 41,
                        "frame_time_widget_sync_sample_count": 1,
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c103",
                        "is_c103_visible_range_filtering_active": True,
                        "visible_subtitle_render_node_count": 6,
                        "subtitle_render_node_skipped_count": 42,
                        "frame_time_widget_sync_sample_count": 2,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c103-evidence",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn('"c103_visible_range_filtering_record_count": 2', result.stdout)
        self.assertIn('"c103_visible_range_filtering_active_record_count": 2', result.stdout)
        self.assertIn('"active": 2', result.stdout)
        self.assertIn('"is_c103_visible_range_filtering_active": 2', result.stdout)
        self.assertIn('"visible_subtitle_render_node_count": 2', result.stdout)
        self.assertIn('"subtitle_render_node_skipped_count": 2', result.stdout)
        self.assertIn('"frame_time_widget_sync_sample_count": 2', result.stdout)
        self.assertIn('"visible_subtitle_render_node_count_record_count": 2', result.stdout)
        self.assertIn('"visible_subtitle_render_node_count_sum": 13', result.stdout)
        self.assertIn('"visible_subtitle_render_node_count_max": 7.0', result.stdout)
        self.assertIn('"subtitle_render_node_skipped_count_record_count": 2', result.stdout)
        self.assertIn('"subtitle_render_node_skipped_count_sum": 83', result.stdout)
        self.assertIn('"subtitle_render_node_skipped_count_max": 42.0', result.stdout)
        self.assertIn('"frame_time_widget_sync_sample_count_record_count": 2', result.stdout)
        self.assertIn('"frame_time_widget_sync_sample_count_sum": 3', result.stdout)
        self.assertIn('"frame_time_widget_sync_sample_count_max": 2.0', result.stdout)

    def test_c103_render_node_thresholds_gate_visible_and_skipped_counts(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c103-thresholds",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c103-thresholds",
                        "is_c103_visible_range_filtering_active": True,
                        "visible_subtitle_render_node_count": 73,
                        "subtitle_render_node_skipped_count": 47,
                        "frame_time_widget_sync_sample_count": 1,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c103-evidence",
                "--max-visible-subtitle-render-node-count",
                "72",
                "--min-subtitle-render-node-skipped-count",
                "48",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "visible subtitle render-node count too high value=73.0 max=72.0",
            result.stdout,
        )
        self.assertIn(
            "skipped subtitle render-node count too low value=47.0 min=48.0",
            result.stdout,
        )

    def test_c104_evidence_gate_rejects_missing_fields(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c104-missing",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c104-missing",
                        "visible_segment_count": 8,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c104-retained-render-packet-evidence",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "missing C104 evidence field c104_render_window_lower_frame",
            result.stdout,
        )
        self.assertIn(
            "missing C104 evidence field c104_retained_render_window_state",
            result.stdout,
        )
        self.assertIn(
            "missing C104 evidence field c104_render_packet_stability_key",
            result.stdout,
        )

    def test_c104_evidence_gate_summarizes_stability_changes(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c104",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c104",
                        "is_playing": True,
                        "c104_render_window_lower_frame": 0,
                        "c104_render_window_upper_frame": 300,
                        "c104_render_window_frame_span": 300,
                        "c104_retained_render_window_state": "miss",
                        "c104_retained_render_window_cache_hit": False,
                        "c104_static_render_signature_id": "sig-a",
                        "c104_render_packet_stability_key": "0:300:8:1200:sig-a",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c104",
                        "is_playing": True,
                        "c104_render_window_lower_frame": 0,
                        "c104_render_window_upper_frame": 300,
                        "c104_render_window_frame_span": 300,
                        "c104_retained_render_window_state": "hit",
                        "c104_retained_render_window_cache_hit": True,
                        "c104_static_render_signature_id": "sig-a",
                        "c104_render_packet_stability_key": "0:300:8:1200:sig-a",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c104",
                        "is_playing": True,
                        "c104_render_window_lower_frame": 300,
                        "c104_render_window_upper_frame": 600,
                        "c104_render_window_frame_span": 300,
                        "c104_retained_render_window_state": "miss",
                        "c104_retained_render_window_cache_hit": False,
                        "c104_static_render_signature_id": "sig-b",
                        "c104_render_packet_stability_key": "300:600:8:1200:sig-b",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c104-evidence",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn('"c104_retained_render_window_cache_hit_count": 1', result.stdout)
        self.assertIn('"c104_retained_render_window_cache_miss_count": 2', result.stdout)
        self.assertIn('"miss": 2', result.stdout)
        self.assertIn('"hit": 1', result.stdout)
        self.assertIn('"c104_static_render_signature_unique_count": 2', result.stdout)
        self.assertIn('"c104_render_packet_stability_key_unique_count": 2', result.stdout)
        self.assertIn('"c104_playback_stability_key_change_count": 1', result.stdout)
        self.assertIn('"c104_render_window_lower_frame_min": 0.0', result.stdout)
        self.assertIn('"c104_render_window_lower_frame_max": 300.0', result.stdout)

    def test_c105_evidence_gate_rejects_missing_fields(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c105-missing",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c105-missing",
                        "visible_segment_count": 8,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c105-text-layout-measurement-evidence",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing C105 text/layout measurement evidence", result.stdout)
        self.assertIn(
            "missing C105 evidence field c105_text_measurement_static_block_count",
            result.stdout,
        )
        self.assertIn(
            "missing C105 evidence field c105_text_measurement_editing_block_count",
            result.stdout,
        )
        self.assertIn(
            "missing C105 evidence field c105_static_text_equatable_reuse_active",
            result.stdout,
        )
        self.assertIn(
            "missing C105 evidence field c105_measurement_separated_from_packet_reuse",
            result.stdout,
        )

    def test_c105_evidence_gate_summarizes_render_packet_text_counts(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c105",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c105",
                        "reason": "playback_tick",
                        "c105_text_measurement_static_block_count": 2,
                        "c105_text_measurement_editing_block_count": 0,
                        "c105_text_measurement_line_count": 4,
                        "c105_text_measurement_character_count": 24,
                        "c105_static_text_equatable_reuse_active": True,
                        "c105_measurement_separated_from_packet_reuse": True,
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c105",
                        "is_playing": True,
                        "c105_text_measurement_static_block_count": 3,
                        "c105_text_measurement_editing_block_count": 1,
                        "c105_text_measurement_line_count": 5,
                        "c105_text_measurement_character_count": 31,
                        "c105_static_text_equatable_reuse_active": True,
                        "c105_measurement_separated_from_packet_reuse": True,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c105-evidence",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn('"c105_text_layout_measurement_record_count": 2', result.stdout)
        self.assertIn('"c105_text_layout_measurement_playback_record_count": 2', result.stdout)
        self.assertIn('"timeline_render_packet_sample": 2', result.stdout)
        self.assertIn('"c105_text_measurement_static_block_count": 2', result.stdout)
        self.assertIn('"c105_text_measurement_editing_block_count": 2', result.stdout)
        self.assertIn('"c105_static_text_equatable_reuse_active": 2', result.stdout)
        self.assertIn('"c105_measurement_separated_from_packet_reuse": 2', result.stdout)
        self.assertIn('"c105_text_measurement_static_block_count_max": 3.0', result.stdout)
        self.assertIn('"c105_text_measurement_editing_block_count_max": 1.0', result.stdout)
        self.assertIn('"c105_text_measurement_line_count_max": 5.0', result.stdout)
        self.assertIn('"c105_text_measurement_character_count_max": 31.0', result.stdout)
        self.assertIn('"c105_static_text_equatable_reuse_active_record_count": 2', result.stdout)
        self.assertIn('"c105_measurement_separated_from_packet_reuse_record_count": 2', result.stdout)

    def test_c105_nonzero_threshold_rejects_collapsed_text_fixture(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c105-zero",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c105-zero",
                        "is_playing": True,
                        "c105_text_measurement_static_block_count": 0,
                        "c105_text_measurement_editing_block_count": 0,
                        "c105_text_measurement_line_count": 0,
                        "c105_text_measurement_character_count": 0,
                        "c105_static_text_equatable_reuse_active": True,
                        "c105_measurement_separated_from_packet_reuse": True,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c105-evidence",
                "--min-c105-text-measurement-static-block-count",
                "1",
                "--min-c105-text-measurement-line-count",
                "1",
                "--min-c105-text-measurement-character-count",
                "1",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("C105 static text block count too low value=0.0 min=1.0", result.stdout)
        self.assertIn("C105 visible text line count too low value=0.0 min=1.0", result.stdout)
        self.assertIn(
            "C105 visible text character count too low value=0.0 min=1.0",
            result.stdout,
        )

    def test_c105_nonzero_threshold_accepts_text_visible_fixture(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c105-text-visible",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c105-text-visible",
                        "is_playing": True,
                        "c105_text_measurement_static_block_count": 12,
                        "c105_text_measurement_editing_block_count": 0,
                        "c105_text_measurement_line_count": 24,
                        "c105_text_measurement_character_count": 240,
                        "c105_static_text_equatable_reuse_active": True,
                        "c105_measurement_separated_from_packet_reuse": True,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c105-evidence",
                "--min-c105-text-measurement-static-block-count",
                "1",
                "--min-c105-text-measurement-line-count",
                "1",
                "--min-c105-text-measurement-character-count",
                "1",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn('"c105_text_measurement_static_block_count_max": 12.0', result.stdout)
        self.assertIn('"c105_text_measurement_line_count_max": 24.0', result.stdout)
        self.assertIn('"c105_text_measurement_character_count_max": 240.0', result.stdout)

    def test_c115_text_measurement_cache_gate_rejects_missing_fields(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c115-missing",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c115-missing",
                        "is_playing": True,
                        "c105_text_measurement_static_block_count": 12,
                        "c105_text_measurement_editing_block_count": 0,
                        "c105_text_measurement_line_count": 24,
                        "c105_text_measurement_character_count": 240,
                        "c105_static_text_equatable_reuse_active": True,
                        "c105_measurement_separated_from_packet_reuse": True,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c115-text-measurement-cache-evidence",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing C115 text measurement cache evidence", result.stdout)
        self.assertIn(
            "missing C115 evidence field is_c115_text_measurement_cache_active",
            result.stdout,
        )
        self.assertIn(
            "missing C115 evidence field c115_text_measurement_cache_hit_count",
            result.stdout,
        )
        self.assertIn(
            "missing C115 evidence field c115_text_measurement_cache_miss_count",
            result.stdout,
        )

    def test_c115_text_measurement_cache_gate_summarizes_hits_and_misses(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c115-cache",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c115-cache",
                        "reason": "playback_tick",
                        "is_c105b_visible_text_cache_active": True,
                        "c105b_visible_text_cache_hit_count": 3,
                        "c105b_visible_text_cache_miss_count": 1,
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c115-cache",
                        "is_playing": True,
                        "is_c115_text_measurement_cache_active": True,
                        "c115_text_measurement_cache_hit_count": 8,
                        "c115_text_measurement_cache_miss_count": 1,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c115-text-measurement-cache-evidence",
                "--min-c115-text-measurement-cache-hit-count",
                "1",
                "--min-c115-playback-text-measurement-cache-hit-count",
                "1",
                "--max-c115-text-measurement-cache-miss-count",
                "1",
                "--max-c115-playback-text-measurement-cache-miss-count",
                "1",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        payload = self.parse_summary(result.stdout)
        self.assertEqual(payload["c115_text_measurement_cache_record_count"], 2)
        self.assertEqual(payload["c115_text_measurement_cache_playback_record_count"], 2)
        self.assertEqual(payload["c115_text_measurement_cache_active_record_count"], 2)
        self.assertEqual(
            payload["c115_required_field_counts"][
                "is_c115_text_measurement_cache_active"
            ],
            2,
        )
        self.assertEqual(
            payload["c115_required_field_counts"][
                "c115_text_measurement_cache_hit_count"
            ],
            2,
        )
        self.assertEqual(
            payload["c115_required_field_counts"][
                "c115_text_measurement_cache_miss_count"
            ],
            2,
        )
        self.assertEqual(payload["c115_text_measurement_cache_hit_count_max"], 8.0)
        self.assertEqual(payload["c115_text_measurement_cache_miss_count_max"], 1.0)
        self.assertEqual(
            payload["c115_playback_text_measurement_cache_hit_count_max"],
            8.0,
        )
        self.assertEqual(
            payload["c115_playback_text_measurement_cache_miss_count_max"],
            1.0,
        )

    def test_c116_retained_static_text_layer_gate_rejects_missing_fields(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c116-missing",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c116-missing",
                        "is_playing": True,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c116-retained-static-text-layer-evidence",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing C116 retained static text layer evidence", result.stdout)
        self.assertIn(
            "missing C116 evidence field is_c116_retained_static_text_layer_active",
            result.stdout,
        )
        self.assertIn(
            "missing C116 evidence field c116_static_text_raster_layer_cache_hit_count",
            result.stdout,
        )

    def test_c116_retained_static_text_layer_gate_summarizes_raster_hits(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c116-raster",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c116-raster",
                        "reason": "appear",
                        "is_playing": False,
                        "is_c116_retained_static_text_layer_active": True,
                        "c116_retained_static_text_layer_primitive_count": 48,
                        "c116_swiftui_static_text_body_count": 0,
                        "c116_static_text_raster_layer_cache_lookup_count": 48,
                        "c116_static_text_raster_layer_cache_hit_count": 0,
                        "c116_static_text_raster_layer_cache_miss_count": 48,
                        "c116_static_text_raster_layer_rebuild_count": 48,
                        "c116_static_text_raster_layer_fallback_render_count": 0,
                        "c116_static_text_raster_layer_stability_key": "48:a:z",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c116-raster",
                        "reason": "playback_tick",
                        "is_playing": True,
                        "is_c116_retained_static_text_layer_active": True,
                        "c116_retained_static_text_layer_primitive_count": 48,
                        "c116_swiftui_static_text_body_count": 0,
                        "c116_static_text_raster_layer_cache_lookup_count": 48,
                        "c116_static_text_raster_layer_cache_hit_count": 48,
                        "c116_static_text_raster_layer_cache_miss_count": 0,
                        "c116_static_text_raster_layer_rebuild_count": 0,
                        "c116_static_text_raster_layer_fallback_render_count": 0,
                        "c116_static_text_raster_layer_stability_key": "48:a:z",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c116-retained-static-text-layer-evidence",
                "--min-c116-retained-static-text-layer-primitive-count",
                "1",
                "--max-c116-swiftui-static-text-body-count",
                "0",
                "--min-c116-playback-static-text-raster-layer-cache-hit-count",
                "1",
                "--max-c116-playback-static-text-raster-layer-cache-miss-count",
                "0",
                "--max-c116-playback-static-text-raster-layer-rebuild-count",
                "0",
                "--max-c116-playback-static-text-raster-layer-fallback-render-count",
                "0",
                "--max-c116-playback-static-text-raster-layer-stability-key-changes",
                "0",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        payload = self.parse_summary(result.stdout)
        self.assertEqual(payload["c116_retained_static_text_layer_record_count"], 2)
        self.assertEqual(
            payload["c116_retained_static_text_layer_playback_record_count"],
            1,
        )
        self.assertEqual(
            payload["c116_retained_static_text_layer_active_record_count"],
            2,
        )
        self.assertEqual(
            payload["c116_retained_static_text_layer_primitive_count_max"],
            48.0,
        )
        self.assertEqual(payload["c116_swiftui_static_text_body_count_max"], 0.0)
        self.assertEqual(
            payload["c116_playback_static_text_raster_layer_cache_hit_count_max"],
            48.0,
        )
        self.assertEqual(
            payload["c116_playback_static_text_raster_layer_cache_miss_count_max"],
            0.0,
        )
        self.assertEqual(
            payload["c116_playback_static_text_raster_layer_stability_key_change_count"],
            0,
        )

    def test_c119_static_text_surface_gate_rejects_missing_fields(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c119-missing",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c119-missing",
                        "is_playing": True,
                        "is_c116_retained_static_text_layer_active": True,
                        "c116_retained_static_text_layer_primitive_count": 48,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c119-static-text-surface-cache-evidence",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing C119 static text surface cache evidence", result.stdout)
        self.assertIn(
            "missing C119 evidence field is_c119_static_text_surface_cache_active",
            result.stdout,
        )

    def test_c119_static_text_surface_gate_summarizes_cache_reduction(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c119-surface",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c119-surface",
                        "reason": "appear",
                        "is_playing": False,
                        "is_c119_static_text_surface_cache_active": True,
                        "c119_static_text_source_tile_count": 48,
                        "c119_static_text_composited_surface_count": 2,
                        "c119_static_text_composited_draw_count": 2,
                        "c119_static_text_tile_draw_reduction_count": 46,
                        "c119_static_text_tile_draw_reduction_ratio": 0.96,
                        "c119_static_text_surface_cache_lookup_count": 2,
                        "c119_static_text_surface_cache_hit_count": 0,
                        "c119_static_text_surface_cache_miss_count": 2,
                        "c119_static_text_surface_cache_rebuild_count": 2,
                        "c119_static_text_surface_cache_fallback_render_count": 0,
                        "c119_static_text_surface_cache_stability_key": "2:a:z",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c119-surface",
                        "reason": "playback_tick",
                        "is_playing": True,
                        "is_c119_static_text_surface_cache_active": True,
                        "c119_static_text_source_tile_count": 48,
                        "c119_static_text_composited_surface_count": 2,
                        "c119_static_text_composited_draw_count": 2,
                        "c119_static_text_tile_draw_reduction_count": 46,
                        "c119_static_text_tile_draw_reduction_ratio": 0.96,
                        "c119_static_text_surface_cache_lookup_count": 2,
                        "c119_static_text_surface_cache_hit_count": 2,
                        "c119_static_text_surface_cache_miss_count": 0,
                        "c119_static_text_surface_cache_rebuild_count": 0,
                        "c119_static_text_surface_cache_fallback_render_count": 0,
                        "c119_static_text_surface_cache_stability_key": "2:a:z",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c119-static-text-surface-cache-evidence",
                "--max-c119-static-text-composited-draw-count",
                "24",
                "--min-c119-static-text-tile-draw-reduction-count",
                "24",
                "--min-c119-static-text-tile-draw-reduction-ratio",
                "0.5",
                "--max-c119-playback-static-text-surface-cache-miss-count",
                "0",
                "--max-c119-playback-static-text-surface-cache-rebuild-count",
                "0",
                "--max-c119-playback-static-text-surface-cache-fallback-render-count",
                "0",
                "--max-c119-static-text-surface-stability-key-changes",
                "0",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        payload = self.parse_summary(result.stdout)
        self.assertEqual(payload["c119_static_text_surface_cache_record_count"], 2)
        self.assertEqual(
            payload["c119_static_text_surface_cache_active_record_count"],
            2,
        )
        self.assertEqual(payload["c119_static_text_source_tile_count_max"], 48.0)
        self.assertEqual(
            payload["c119_static_text_composited_draw_count_max"],
            2.0,
        )
        self.assertEqual(
            payload["c119_static_text_tile_draw_reduction_count_max"],
            46.0,
        )
        self.assertEqual(
            payload["c119_static_text_tile_draw_reduction_ratio_max"],
            0.96,
        )
        self.assertEqual(
            payload["c119_playback_static_text_surface_cache_miss_count_max"],
            0.0,
        )
        self.assertEqual(
            payload["c119_static_text_surface_stability_key_change_count"],
            0,
        )

    def test_c120_viewport_overdraw_gate_rejects_missing_fields(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c120-missing",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c120-missing",
                        "is_playing": True,
                        "visible_segment_count": 48,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c120-viewport-overdraw-evidence",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing C120 viewport overdraw evidence", result.stdout)
        self.assertIn(
            "missing C120 evidence field is_c120_viewport_overdraw_attribution_active",
            result.stdout,
        )

    def test_c120_viewport_overdraw_gate_summarizes_owner_selection(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c120-overdraw",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c120-overdraw",
                        "is_playing": True,
                        "is_c120_viewport_overdraw_attribution_active": True,
                        "c120_viewport_width": 1366,
                        "c120_content_width": 136600,
                        "c120_visible_content_start_x": 64000,
                        "c120_visible_content_end_x": 65366,
                        "c120_visible_content_width": 1366,
                        "c120_content_to_viewport_width_ratio": 100,
                        "c120_full_width_timeline_layer_count": 4,
                        "c120_full_width_layer_excess_width": 135234,
                        "c120_full_width_layer_draw_area_ratio": 400,
                        "c120_viewport_overdraw_owner_candidate": "full_width_timeline_layers",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c120-viewport-overdraw-evidence",
                "--min-c120-content-to-viewport-width-ratio",
                "20",
                "--min-c120-full-width-layer-draw-area-ratio",
                "60",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        payload = self.parse_summary(result.stdout)
        self.assertEqual(payload["c120_viewport_overdraw_record_count"], 1)
        self.assertEqual(payload["c120_viewport_overdraw_active_record_count"], 1)
        self.assertEqual(payload["c120_viewport_width_max"], 1366.0)
        self.assertEqual(payload["c120_content_width_max"], 136600.0)
        self.assertEqual(payload["c120_visible_content_width_max"], 1366.0)
        self.assertEqual(payload["c120_content_to_viewport_width_ratio_max"], 100.0)
        self.assertEqual(payload["c120_full_width_timeline_layer_count_max"], 4.0)
        self.assertEqual(payload["c120_full_width_layer_excess_width_max"], 135234.0)
        self.assertEqual(payload["c120_full_width_layer_draw_area_ratio_max"], 400.0)
        self.assertEqual(
            payload["c120_viewport_overdraw_owner_candidate_counts"],
            {"full_width_timeline_layers": 1},
        )
        self.assertEqual(
            payload["c120_viewport_overdraw_unknown_candidate_counts"],
            {},
        )

    def test_c120_viewport_overdraw_gate_rejects_unknown_owner_candidate(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c120-unknown",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c120-unknown",
                        "is_playing": True,
                        "is_c120_viewport_overdraw_attribution_active": True,
                        "c120_viewport_width": 1366,
                        "c120_content_width": 136600,
                        "c120_visible_content_start_x": 64000,
                        "c120_visible_content_end_x": 65366,
                        "c120_visible_content_width": 1366,
                        "c120_content_to_viewport_width_ratio": 100,
                        "c120_full_width_timeline_layer_count": 4,
                        "c120_full_width_layer_excess_width": 135234,
                        "c120_full_width_layer_draw_area_ratio": 400,
                        "c120_viewport_overdraw_owner_candidate": "mystery_owner",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c120-viewport-overdraw-evidence",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "C120 unknown owner candidates values={'mystery_owner': 1}",
            result.stdout,
        )

    def test_c120_viewport_overdraw_gate_rejects_low_ratios(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c120-low",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c120-low",
                        "is_playing": True,
                        "is_c120_viewport_overdraw_attribution_active": True,
                        "c120_viewport_width": 1366,
                        "c120_content_width": 4098,
                        "c120_visible_content_start_x": 0,
                        "c120_visible_content_end_x": 1366,
                        "c120_visible_content_width": 1366,
                        "c120_content_to_viewport_width_ratio": 3,
                        "c120_full_width_timeline_layer_count": 2,
                        "c120_full_width_layer_excess_width": 2732,
                        "c120_full_width_layer_draw_area_ratio": 6,
                        "c120_viewport_overdraw_owner_candidate": "viewport_overdraw_watch",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c120-viewport-overdraw-evidence",
                "--min-c120-content-to-viewport-width-ratio",
                "20",
                "--min-c120-full-width-layer-draw-area-ratio",
                "60",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "C120 content-to-viewport width ratio too low value=3.0 min=20.0",
            result.stdout,
        )
        self.assertIn(
            "C120 full-width layer draw-area ratio too low value=6.0 min=60.0",
            result.stdout,
        )

    def test_c121_viewport_layer_clipping_gate_rejects_missing_fields(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c121-missing",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c121-missing",
                        "is_playing": True,
                        "visible_segment_count": 48,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c121-viewport-layer-clipping-evidence",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing C121 viewport layer clipping evidence", result.stdout)
        self.assertIn(
            "missing C121 evidence field is_c121_viewport_layer_clipping_active",
            result.stdout,
        )

    def test_c121_viewport_layer_clipping_gate_summarizes_reduction(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c121-clipping",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c121-clipping",
                        "is_playing": True,
                        "is_c120_viewport_overdraw_attribution_active": True,
                        "c120_viewport_width": 1366,
                        "c120_content_width": 136600,
                        "c120_visible_content_start_x": 64000,
                        "c120_visible_content_end_x": 65366,
                        "c120_visible_content_width": 1366,
                        "c120_content_to_viewport_width_ratio": 100,
                        "c120_full_width_timeline_layer_count": 4,
                        "c120_full_width_layer_excess_width": 135234,
                        "c120_full_width_layer_draw_area_ratio": 400,
                        "c120_viewport_overdraw_owner_candidate": "full_width_timeline_layers",
                        "is_c121_viewport_layer_clipping_active": True,
                        "c121_viewport_layer_origin_x": 64000,
                        "c121_viewport_layer_width": 1366,
                        "c121_clipped_timeline_layer_count": 4,
                        "c121_full_width_timeline_layer_count_before": 4,
                        "c121_full_width_timeline_layer_count_after": 0,
                        "c121_layer_width_reduction_ratio": 0.99,
                        "c121_viewport_layer_draw_area_ratio": 4,
                        "c121_full_width_draw_area_reduction_ratio": 0.99,
                        "c121_visible_content_coverage_ratio": 1,
                        "c121_hit_test_overlay_preserved": True,
                        "c121_viewport_layer_clipping_owner_candidate": "viewport_layer_clipping_applied",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c120-viewport-overdraw-evidence",
                "--min-c120-content-to-viewport-width-ratio",
                "20",
                "--min-c120-full-width-layer-draw-area-ratio",
                "60",
                "--require-c121-viewport-layer-clipping-evidence",
                "--min-c121-layer-width-reduction-ratio",
                "0.9",
                "--min-c121-full-width-draw-area-reduction-ratio",
                "0.9",
                "--max-c121-full-width-timeline-layer-count-after",
                "0",
                "--max-c121-viewport-layer-draw-area-ratio",
                "8",
                "--min-c121-visible-content-coverage-ratio",
                "0.99",
                "--min-c121-viewport-layer-clipping-active-record-ratio",
                "0.8",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        payload = self.parse_summary(result.stdout)
        self.assertEqual(payload["c120_full_width_layer_draw_area_ratio_max"], 400.0)
        self.assertEqual(payload["c121_viewport_layer_clipping_record_count"], 1)
        self.assertEqual(payload["c121_viewport_layer_clipping_active_record_count"], 1)
        self.assertEqual(payload["c121_viewport_layer_clipping_active_record_ratio"], 1.0)
        self.assertEqual(payload["c121_viewport_layer_origin_x_max"], 64000.0)
        self.assertEqual(payload["c121_viewport_layer_width_max"], 1366.0)
        self.assertEqual(payload["c121_clipped_timeline_layer_count_max"], 4.0)
        self.assertEqual(payload["c121_full_width_timeline_layer_count_before_max"], 4.0)
        self.assertEqual(payload["c121_full_width_timeline_layer_count_after_max"], 0.0)
        self.assertEqual(payload["c121_layer_width_reduction_ratio_max"], 0.99)
        self.assertEqual(payload["c121_viewport_layer_draw_area_ratio_max"], 4.0)
        self.assertEqual(payload["c121_full_width_draw_area_reduction_ratio_max"], 0.99)
        self.assertEqual(payload["c121_visible_content_coverage_ratio_min"], 1.0)
        self.assertEqual(payload["c121_hit_test_overlay_preserved_count"], 1)
        self.assertEqual(payload["c121_hit_test_overlay_not_preserved_count"], 0)
        self.assertEqual(
            payload["c121_viewport_layer_clipping_owner_candidate_counts"],
            {"viewport_layer_clipping_applied": 1},
        )
        self.assertEqual(
            payload["c121_viewport_layer_clipping_unknown_candidate_counts"],
            {},
        )

    def test_c121_viewport_layer_clipping_gate_rejects_unknown_owner_candidate(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c121-unknown",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c121-unknown",
                        "is_playing": True,
                        "is_c121_viewport_layer_clipping_active": True,
                        "c121_viewport_layer_origin_x": 64000,
                        "c121_viewport_layer_width": 1366,
                        "c121_clipped_timeline_layer_count": 4,
                        "c121_full_width_timeline_layer_count_before": 4,
                        "c121_full_width_timeline_layer_count_after": 0,
                        "c121_layer_width_reduction_ratio": 0.99,
                        "c121_viewport_layer_draw_area_ratio": 4,
                        "c121_full_width_draw_area_reduction_ratio": 0.99,
                        "c121_visible_content_coverage_ratio": 1,
                        "c121_hit_test_overlay_preserved": True,
                        "c121_viewport_layer_clipping_owner_candidate": "mystery_owner",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c121-viewport-layer-clipping-evidence",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "C121 unknown owner candidates values={'mystery_owner': 1}",
            result.stdout,
        )

    def test_c121_viewport_layer_clipping_gate_rejects_low_reduction(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c121-low",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c121-low",
                        "is_playing": True,
                        "is_c121_viewport_layer_clipping_active": True,
                        "c121_viewport_layer_origin_x": 64000,
                        "c121_viewport_layer_width": 60000,
                        "c121_clipped_timeline_layer_count": 1,
                        "c121_full_width_timeline_layer_count_before": 4,
                        "c121_full_width_timeline_layer_count_after": 2,
                        "c121_layer_width_reduction_ratio": 0.56,
                        "c121_viewport_layer_draw_area_ratio": 44,
                        "c121_full_width_draw_area_reduction_ratio": 0.2,
                        "c121_visible_content_coverage_ratio": 0.8,
                        "c121_hit_test_overlay_preserved": False,
                        "c121_viewport_layer_clipping_owner_candidate": "full_width_layers_remaining",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c121-viewport-layer-clipping-evidence",
                "--min-c121-layer-width-reduction-ratio",
                "0.9",
                "--min-c121-full-width-draw-area-reduction-ratio",
                "0.9",
                "--max-c121-full-width-timeline-layer-count-after",
                "0",
                "--max-c121-viewport-layer-draw-area-ratio",
                "8",
                "--min-c121-visible-content-coverage-ratio",
                "0.99",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "C121 hit-test overlay not preserved count=1",
            result.stdout,
        )
        self.assertIn(
            "C121 layer width reduction ratio too low value=0.56 min=0.9",
            result.stdout,
        )
        self.assertIn(
            "C121 full-width draw-area reduction ratio too low value=0.2 min=0.9",
            result.stdout,
        )
        self.assertIn(
            "C121 full-width timeline layer count after clipping too high value=2.0 max=0.0",
            result.stdout,
        )
        self.assertIn(
            "C121 viewport layer draw-area ratio too high value=44.0 max=8.0",
            result.stdout,
        )
        self.assertIn(
            "C121 visible content coverage ratio too low value=0.8 min=0.99",
            result.stdout,
        )

    def test_c122_static_canvas_paint_cache_gate_rejects_missing_fields(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c122-missing",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c122-missing",
                        "is_playing": True,
                        "visible_segment_count": 96,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c122-static-canvas-paint-cache-attribution-evidence",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "missing C122 static canvas paint/cache attribution evidence",
            result.stdout,
        )
        self.assertIn(
            "missing C122 evidence field is_c122_static_canvas_paint_cache_attribution_active",
            result.stdout,
        )

    def test_c122_static_canvas_paint_cache_gate_accepts_viewport_cache_reducer(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c122-cache",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c122-cache",
                        "reason": "playback_tick",
                        "is_playing": True,
                        "is_c122_static_canvas_paint_cache_attribution_active": True,
                        "c122_static_canvas_source_fill_primitive_count": 96,
                        "c122_static_canvas_painted_fill_primitive_count": 3,
                        "c122_static_canvas_visible_fill_primitive_count": 96,
                        "c122_static_canvas_fill_paint_reduction_count": 93,
                        "c122_static_canvas_fill_paint_reduction_ratio": 0.97,
                        "c122_static_canvas_cache_lookup_count": 3,
                        "c122_static_canvas_cache_hit_count": 3,
                        "c122_static_canvas_cache_miss_count": 0,
                        "c122_static_canvas_cache_rebuild_count": 0,
                        "c122_static_canvas_cache_fallback_render_count": 0,
                        "c122_static_canvas_cache_stability_key": "3:a:z",
                        "c122_static_canvas_paint_cache_owner_candidate": "viewport_page_static_canvas_cache",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c122-static-canvas-paint-cache-attribution-evidence",
                "--min-c122-playback-static-canvas-source-fill-primitive-count",
                "96",
                "--max-c122-playback-static-canvas-painted-fill-primitive-count",
                "24",
                "--min-c122-static-canvas-fill-paint-reduction-count",
                "72",
                "--min-c122-static-canvas-fill-paint-reduction-ratio",
                "0.75",
                "--min-c122-playback-static-canvas-cache-hit-count",
                "1",
                "--max-c122-playback-static-canvas-cache-miss-count",
                "0",
                "--max-c122-playback-static-canvas-cache-rebuild-count",
                "0",
                "--max-c122-playback-static-canvas-cache-fallback-render-count",
                "0",
                "--max-c122-static-canvas-cache-stability-key-changes",
                "0",
                "--min-c122-static-canvas-paint-cache-active-record-ratio",
                "0.8",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        payload = self.parse_summary(result.stdout)
        self.assertEqual(payload["c122_static_canvas_paint_cache_record_count"], 1)
        self.assertEqual(payload["c122_static_canvas_paint_cache_active_record_count"], 1)
        self.assertEqual(payload["c122_static_canvas_paint_cache_active_record_ratio"], 1.0)
        self.assertEqual(payload["c122_static_canvas_source_fill_primitive_count_max"], 96.0)
        self.assertEqual(payload["c122_static_canvas_painted_fill_primitive_count_max"], 3.0)
        self.assertEqual(payload["c122_static_canvas_visible_fill_primitive_count_max"], 96.0)
        self.assertEqual(payload["c122_static_canvas_fill_paint_reduction_count_max"], 93.0)
        self.assertEqual(payload["c122_static_canvas_fill_paint_reduction_ratio_max"], 0.97)
        self.assertEqual(payload["c122_playback_static_canvas_cache_hit_count_max"], 3.0)
        self.assertEqual(payload["c122_playback_static_canvas_cache_miss_count_max"], 0.0)
        self.assertEqual(payload["c122_playback_static_canvas_cache_rebuild_count_max"], 0.0)
        self.assertEqual(payload["c122_playback_static_canvas_cache_fallback_render_count_max"], 0.0)
        self.assertEqual(payload["c122_static_canvas_cache_stability_key_change_count"], 0)
        self.assertEqual(
            payload["c122_static_canvas_paint_cache_owner_candidate_counts"],
            {"viewport_page_static_canvas_cache": 1},
        )

    def test_c122_static_canvas_paint_cache_gate_rejects_unknown_owner_candidate(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c122-unknown",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c122-unknown",
                        "reason": "playback_tick",
                        "is_playing": True,
                        "is_c122_static_canvas_paint_cache_attribution_active": True,
                        "c122_static_canvas_source_fill_primitive_count": 96,
                        "c122_static_canvas_painted_fill_primitive_count": 3,
                        "c122_static_canvas_visible_fill_primitive_count": 96,
                        "c122_static_canvas_fill_paint_reduction_count": 93,
                        "c122_static_canvas_fill_paint_reduction_ratio": 0.97,
                        "c122_static_canvas_cache_lookup_count": 3,
                        "c122_static_canvas_cache_hit_count": 3,
                        "c122_static_canvas_cache_miss_count": 0,
                        "c122_static_canvas_cache_rebuild_count": 0,
                        "c122_static_canvas_cache_fallback_render_count": 0,
                        "c122_static_canvas_cache_stability_key": "3:a:z",
                        "c122_static_canvas_paint_cache_owner_candidate": "mystery_owner",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c122-static-canvas-paint-cache-attribution-evidence",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "C122 unknown owner candidates values={'mystery_owner': 1}",
            result.stdout,
        )

    def test_c122_static_canvas_paint_cache_gate_rejects_cache_churn_or_low_reduction(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c122-churn",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c122-churn",
                        "reason": "playback_tick",
                        "is_playing": True,
                        "is_c122_static_canvas_paint_cache_attribution_active": True,
                        "c122_static_canvas_source_fill_primitive_count": 96,
                        "c122_static_canvas_painted_fill_primitive_count": 80,
                        "c122_static_canvas_visible_fill_primitive_count": 96,
                        "c122_static_canvas_fill_paint_reduction_count": 16,
                        "c122_static_canvas_fill_paint_reduction_ratio": 0.17,
                        "c122_static_canvas_cache_lookup_count": 3,
                        "c122_static_canvas_cache_hit_count": 0,
                        "c122_static_canvas_cache_miss_count": 1,
                        "c122_static_canvas_cache_rebuild_count": 1,
                        "c122_static_canvas_cache_fallback_render_count": 1,
                        "c122_static_canvas_cache_stability_key": "3:a:z",
                        "c122_static_canvas_paint_cache_owner_candidate": "static_canvas_cache_churn",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c122-churn",
                        "reason": "playback_tick",
                        "is_playing": True,
                        "is_c122_static_canvas_paint_cache_attribution_active": True,
                        "c122_static_canvas_source_fill_primitive_count": 96,
                        "c122_static_canvas_painted_fill_primitive_count": 80,
                        "c122_static_canvas_visible_fill_primitive_count": 96,
                        "c122_static_canvas_fill_paint_reduction_count": 16,
                        "c122_static_canvas_fill_paint_reduction_ratio": 0.17,
                        "c122_static_canvas_cache_lookup_count": 3,
                        "c122_static_canvas_cache_hit_count": 0,
                        "c122_static_canvas_cache_miss_count": 1,
                        "c122_static_canvas_cache_rebuild_count": 1,
                        "c122_static_canvas_cache_fallback_render_count": 1,
                        "c122_static_canvas_cache_stability_key": "3:b:z",
                        "c122_static_canvas_paint_cache_owner_candidate": "static_canvas_cache_churn",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c122-static-canvas-paint-cache-attribution-evidence",
                "--max-c122-playback-static-canvas-painted-fill-primitive-count",
                "24",
                "--min-c122-static-canvas-fill-paint-reduction-count",
                "72",
                "--min-c122-static-canvas-fill-paint-reduction-ratio",
                "0.75",
                "--min-c122-playback-static-canvas-cache-hit-count",
                "1",
                "--max-c122-playback-static-canvas-cache-miss-count",
                "0",
                "--max-c122-playback-static-canvas-cache-rebuild-count",
                "0",
                "--max-c122-playback-static-canvas-cache-fallback-render-count",
                "0",
                "--max-c122-static-canvas-cache-stability-key-changes",
                "0",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "C122 playback static canvas painted fill primitive count too high value=80.0 max=24.0",
            result.stdout,
        )
        self.assertIn(
            "C122 static canvas fill paint reduction count too low value=16.0 min=72.0",
            result.stdout,
        )
        self.assertIn(
            "C122 static canvas fill paint reduction ratio too low value=0.17 min=0.75",
            result.stdout,
        )
        self.assertIn(
            "C122 playback static canvas cache hit count too low value=0.0 min=1.0",
            result.stdout,
        )
        self.assertIn(
            "C122 playback static canvas cache miss count too high value=1.0 max=0.0",
            result.stdout,
        )
        self.assertIn(
            "C122 playback static canvas cache rebuild count too high value=1.0 max=0.0",
            result.stdout,
        )
        self.assertIn(
            "C122 playback static canvas cache fallback render count too high value=1.0 max=0.0",
            result.stdout,
        )
        self.assertIn(
            "C122 static canvas cache stability key changes too high value=1 max=0.0",
            result.stdout,
        )

    def test_c123_viewport_static_canvas_surface_pruning_gate_rejects_missing_fields(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c123-missing",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c123-missing",
                        "reason": "playback_tick",
                        "is_playing": True,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c123-viewport-static-canvas-surface-pruning-evidence",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "missing C123 viewport static canvas surface pruning evidence",
            result.stdout,
        )
        self.assertIn(
            "missing C123 evidence field is_c123_viewport_static_canvas_surface_pruning_active",
            result.stdout,
        )

    def test_c123_viewport_static_canvas_surface_pruning_gate_accepts_reduction(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c123",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c123",
                        "reason": "playback_tick",
                        "is_playing": True,
                        "is_c123_viewport_static_canvas_surface_pruning_active": True,
                        "c123_static_canvas_resolved_surface_count": 23,
                        "c123_static_canvas_drawn_surface_count": 1,
                        "c123_static_canvas_pruned_surface_count": 22,
                        "c123_static_canvas_surface_pruned_ratio": 0.96,
                        "c123_static_canvas_viewport_min_x": 11246.5,
                        "c123_static_canvas_viewport_max_x": 12612.5,
                        "c123_viewport_static_canvas_surface_pruning_owner_candidate": "viewport_static_canvas_surface_pruning",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c123-viewport-static-canvas-surface-pruning-evidence",
                "--min-c123-playback-static-canvas-resolved-surface-count",
                "20",
                "--min-c123-playback-static-canvas-drawn-surface-count",
                "1",
                "--max-c123-playback-static-canvas-drawn-surface-count",
                "4",
                "--min-c123-static-canvas-pruned-surface-count",
                "16",
                "--min-c123-static-canvas-surface-pruned-ratio",
                "0.75",
                "--min-c123-viewport-static-canvas-surface-pruning-active-record-ratio",
                "0.8",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        payload = self.parse_summary(result.stdout)
        self.assertEqual(payload["c123_viewport_static_canvas_surface_pruning_record_count"], 1)
        self.assertEqual(payload["c123_viewport_static_canvas_surface_pruning_active_record_count"], 1)
        self.assertEqual(payload["c123_viewport_static_canvas_surface_pruning_active_record_ratio"], 1.0)
        self.assertEqual(payload["c123_static_canvas_resolved_surface_count_max"], 23.0)
        self.assertEqual(payload["c123_static_canvas_drawn_surface_count_max"], 1.0)
        self.assertEqual(payload["c123_static_canvas_pruned_surface_count_max"], 22.0)
        self.assertEqual(payload["c123_static_canvas_surface_pruned_ratio_max"], 0.96)
        self.assertEqual(payload["c123_playback_static_canvas_resolved_surface_count_max"], 23.0)
        self.assertEqual(payload["c123_playback_static_canvas_drawn_surface_count_max"], 1.0)
        self.assertEqual(
            payload["c123_viewport_static_canvas_surface_pruning_owner_candidate_counts"],
            {"viewport_static_canvas_surface_pruning": 1},
        )

    def test_c123_viewport_static_canvas_surface_pruning_gate_rejects_overpruning_to_zero_drawn(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c123-zero-drawn",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c123-zero-drawn",
                        "reason": "playback_tick",
                        "is_playing": True,
                        "is_c123_viewport_static_canvas_surface_pruning_active": True,
                        "c123_static_canvas_resolved_surface_count": 23,
                        "c123_static_canvas_drawn_surface_count": 0,
                        "c123_static_canvas_pruned_surface_count": 23,
                        "c123_static_canvas_surface_pruned_ratio": 1.0,
                        "c123_static_canvas_viewport_min_x": 11246.5,
                        "c123_static_canvas_viewport_max_x": 12612.5,
                        "c123_viewport_static_canvas_surface_pruning_owner_candidate": "viewport_static_canvas_surface_pruning",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c123-viewport-static-canvas-surface-pruning-evidence",
                "--min-c123-playback-static-canvas-resolved-surface-count",
                "20",
                "--min-c123-playback-static-canvas-drawn-surface-count",
                "1",
                "--max-c123-playback-static-canvas-drawn-surface-count",
                "4",
                "--min-c123-static-canvas-pruned-surface-count",
                "16",
                "--min-c123-static-canvas-surface-pruned-ratio",
                "0.75",
                "--min-c123-viewport-static-canvas-surface-pruning-active-record-ratio",
                "0.8",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "C123 playback static canvas drawn surface count too low value=0.0 min=1.0",
            result.stdout,
        )

    def test_c123_viewport_static_canvas_surface_pruning_gate_rejects_low_reduction_and_unknown_owner(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c123-low",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c123-low",
                        "reason": "playback_tick",
                        "is_playing": True,
                        "is_c123_viewport_static_canvas_surface_pruning_active": False,
                        "c123_static_canvas_resolved_surface_count": 23,
                        "c123_static_canvas_drawn_surface_count": 20,
                        "c123_static_canvas_pruned_surface_count": 3,
                        "c123_static_canvas_surface_pruned_ratio": 0.13,
                        "c123_static_canvas_viewport_min_x": 11246.5,
                        "c123_static_canvas_viewport_max_x": 12612.5,
                        "c123_viewport_static_canvas_surface_pruning_owner_candidate": "mystery_owner",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c123-viewport-static-canvas-surface-pruning-evidence",
                "--max-c123-playback-static-canvas-drawn-surface-count",
                "4",
                "--min-c123-static-canvas-pruned-surface-count",
                "16",
                "--min-c123-static-canvas-surface-pruned-ratio",
                "0.75",
                "--min-c123-viewport-static-canvas-surface-pruning-active-record-ratio",
                "0.8",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "C123 unknown owner candidates values={'mystery_owner': 1}",
            result.stdout,
        )
        self.assertIn(
            "C123 viewport static canvas surface pruning active-record ratio too low value=0.00 min=0.8",
            result.stdout,
        )
        self.assertIn(
            "C123 playback static canvas drawn surface count too high value=20.0 max=4.0",
            result.stdout,
        )
        self.assertIn(
            "C123 static canvas pruned surface count too low value=3.0 min=16.0",
            result.stdout,
        )
        self.assertIn(
            "C123 static canvas surface pruned ratio too low value=0.13 min=0.75",
            result.stdout,
        )

    def test_c124_viewport_static_text_surface_pruning_gate_rejects_missing_fields(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c124-missing",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c124-missing",
                        "reason": "playback_tick",
                        "is_playing": True,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c124-viewport-static-text-surface-pruning-evidence",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "missing C124 viewport static text surface pruning evidence",
            result.stdout,
        )
        self.assertIn(
            "missing C124 evidence field is_c124_viewport_static_text_surface_pruning_active",
            result.stdout,
        )

    def test_c124_viewport_static_text_surface_pruning_gate_accepts_reduction(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c124",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c124",
                        "reason": "playback_tick",
                        "is_playing": True,
                        "is_c124_viewport_static_text_surface_pruning_active": True,
                        "c124_static_text_resolved_surface_count": 3,
                        "c124_static_text_drawn_surface_count": 2,
                        "c124_static_text_pruned_surface_count": 1,
                        "c124_static_text_surface_pruned_ratio": 0.33,
                        "c124_static_text_viewport_min_x": 11246.5,
                        "c124_static_text_viewport_max_x": 12612.5,
                        "c124_viewport_static_text_surface_pruning_owner_candidate": "viewport_static_text_surface_pruning",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c124-viewport-static-text-surface-pruning-evidence",
                "--min-c124-playback-static-text-resolved-surface-count",
                "2",
                "--min-c124-playback-static-text-drawn-surface-count",
                "1",
                "--max-c124-playback-static-text-drawn-surface-count",
                "2",
                "--min-c124-static-text-pruned-surface-count",
                "1",
                "--min-c124-static-text-surface-pruned-ratio",
                "0.25",
                "--min-c124-viewport-static-text-surface-pruning-active-record-ratio",
                "0.8",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        payload = self.parse_summary(result.stdout)
        self.assertEqual(payload["c124_viewport_static_text_surface_pruning_record_count"], 1)
        self.assertEqual(payload["c124_viewport_static_text_surface_pruning_active_record_count"], 1)
        self.assertEqual(payload["c124_viewport_static_text_surface_pruning_active_record_ratio"], 1.0)
        self.assertEqual(payload["c124_static_text_resolved_surface_count_max"], 3.0)
        self.assertEqual(payload["c124_static_text_drawn_surface_count_max"], 2.0)
        self.assertEqual(payload["c124_static_text_pruned_surface_count_max"], 1.0)
        self.assertEqual(payload["c124_static_text_surface_pruned_ratio_max"], 0.33)
        self.assertEqual(payload["c124_playback_static_text_resolved_surface_count_max"], 3.0)
        self.assertEqual(payload["c124_playback_static_text_drawn_surface_count_max"], 2.0)
        self.assertEqual(
            payload["c124_viewport_static_text_surface_pruning_owner_candidate_counts"],
            {"viewport_static_text_surface_pruning": 1},
        )

    def test_c124_viewport_static_text_surface_pruning_gate_rejects_overpruning_to_zero_drawn(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c124-zero-drawn",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c124-zero-drawn",
                        "reason": "playback_tick",
                        "is_playing": True,
                        "is_c124_viewport_static_text_surface_pruning_active": True,
                        "c124_static_text_resolved_surface_count": 3,
                        "c124_static_text_drawn_surface_count": 0,
                        "c124_static_text_pruned_surface_count": 3,
                        "c124_static_text_surface_pruned_ratio": 1.0,
                        "c124_static_text_viewport_min_x": 11246.5,
                        "c124_static_text_viewport_max_x": 12612.5,
                        "c124_viewport_static_text_surface_pruning_owner_candidate": "viewport_static_text_surface_pruning",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c124-viewport-static-text-surface-pruning-evidence",
                "--min-c124-playback-static-text-resolved-surface-count",
                "2",
                "--min-c124-playback-static-text-drawn-surface-count",
                "1",
                "--max-c124-playback-static-text-drawn-surface-count",
                "2",
                "--min-c124-static-text-pruned-surface-count",
                "1",
                "--min-c124-static-text-surface-pruned-ratio",
                "0.25",
                "--min-c124-viewport-static-text-surface-pruning-active-record-ratio",
                "0.8",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "C124 playback static text drawn surface count too low value=0.0 min=1.0",
            result.stdout,
        )

    def test_c124_viewport_static_text_surface_pruning_gate_rejects_low_reduction_and_unknown_owner(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c124-low",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c124-low",
                        "reason": "playback_tick",
                        "is_playing": True,
                        "is_c124_viewport_static_text_surface_pruning_active": False,
                        "c124_static_text_resolved_surface_count": 3,
                        "c124_static_text_drawn_surface_count": 3,
                        "c124_static_text_pruned_surface_count": 0,
                        "c124_static_text_surface_pruned_ratio": 0.0,
                        "c124_static_text_viewport_min_x": 11246.5,
                        "c124_static_text_viewport_max_x": 12612.5,
                        "c124_viewport_static_text_surface_pruning_owner_candidate": "mystery_owner",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c124-viewport-static-text-surface-pruning-evidence",
                "--max-c124-playback-static-text-drawn-surface-count",
                "2",
                "--min-c124-static-text-pruned-surface-count",
                "1",
                "--min-c124-static-text-surface-pruned-ratio",
                "0.25",
                "--min-c124-viewport-static-text-surface-pruning-active-record-ratio",
                "0.8",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "C124 unknown owner candidates values={'mystery_owner': 1}",
            result.stdout,
        )
        self.assertIn(
            "C124 viewport static text surface pruning active-record ratio too low value=0.00 min=0.8",
            result.stdout,
        )
        self.assertIn(
            "C124 playback static text drawn surface count too high value=3.0 max=2.0",
            result.stdout,
        )
        self.assertIn(
            "C124 static text pruned surface count too low value=0.0 min=1.0",
            result.stdout,
        )
        self.assertIn(
            "C124 static text surface pruned ratio too low value=0.0 min=0.25",
            result.stdout,
        )

    def test_c125_viewport_static_text_source_pruning_gate_rejects_missing_fields(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c125-missing",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c125-missing",
                        "reason": "playback_tick",
                        "is_playing": True,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c125-viewport-static-text-source-pruning-evidence",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "missing C125 viewport static text source pruning evidence",
            result.stdout,
        )
        self.assertIn(
            "missing C125 evidence field is_c125_viewport_static_text_source_pruning_active",
            result.stdout,
        )

    def test_c125_viewport_static_text_source_pruning_gate_accepts_reduction(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c125",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c125",
                        "reason": "playback_tick",
                        "is_playing": True,
                        "is_c125_viewport_static_text_source_pruning_active": True,
                        "c125_static_text_baseline_source_block_count": 48,
                        "c125_static_text_prepared_source_block_count": 8,
                        "c125_static_text_source_block_skipped_count": 40,
                        "c125_static_text_source_block_skipped_ratio": 0.83,
                        "c125_static_text_critical_preserved_source_block_count": 1,
                        "c125_static_text_source_window_min_x": 11246.5,
                        "c125_static_text_source_window_max_x": 15344.5,
                        "c125_viewport_static_text_source_pruning_owner_candidate": "viewport_static_text_source_pruning",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c125-viewport-static-text-source-pruning-evidence",
                "--min-c125-playback-static-text-baseline-source-block-count",
                "36",
                "--max-c125-playback-static-text-prepared-source-block-count",
                "12",
                "--min-c125-static-text-source-block-skipped-count",
                "24",
                "--min-c125-static-text-source-block-skipped-ratio",
                "0.5",
                "--min-c125-viewport-static-text-source-pruning-active-record-ratio",
                "0.8",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        payload = self.parse_summary(result.stdout)
        self.assertEqual(payload["c125_viewport_static_text_source_pruning_record_count"], 1)
        self.assertEqual(payload["c125_viewport_static_text_source_pruning_active_record_count"], 1)
        self.assertEqual(payload["c125_viewport_static_text_source_pruning_active_record_ratio"], 1.0)
        self.assertEqual(payload["c125_static_text_baseline_source_block_count_max"], 48.0)
        self.assertEqual(payload["c125_static_text_prepared_source_block_count_max"], 8.0)
        self.assertEqual(payload["c125_static_text_source_block_skipped_count_max"], 40.0)
        self.assertEqual(payload["c125_static_text_source_block_skipped_ratio_max"], 0.83)
        self.assertEqual(payload["c125_static_text_critical_preserved_source_block_count_max"], 1.0)
        self.assertEqual(payload["c125_playback_static_text_baseline_source_block_count_max"], 48.0)
        self.assertEqual(payload["c125_playback_static_text_prepared_source_block_count_max"], 8.0)
        self.assertEqual(
            payload["c125_viewport_static_text_source_pruning_owner_candidate_counts"],
            {"viewport_static_text_source_pruning": 1},
        )

    def test_c132_retained_visible_window_layout_cache_gate_rejects_missing_fields(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c132-missing",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c132-missing",
                        "reason": "playback_tick",
                        "is_playing": True,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c132-retained-visible-window-layout-cache-evidence",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "missing C132 retained visible-window layout cache evidence",
            result.stdout,
        )
        self.assertIn(
            "missing C132 evidence field is_c132_retained_visible_window_layout_cache_active",
            result.stdout,
        )
        self.assertIn(
            "missing C132 evidence field c132_retained_visible_window_layout_cache_hit",
            result.stdout,
        )

    def test_c132_retained_visible_window_layout_cache_gate_accepts_playback_hit(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c132-hit",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c132-hit",
                        "reason": "appear",
                        "is_playing": False,
                        "is_c132_retained_visible_window_layout_cache_active": True,
                        "c132_retained_visible_window_layout_cache_lookup_count": 1,
                        "c132_retained_visible_window_layout_cache_hit_count": 0,
                        "c132_retained_visible_window_layout_cache_miss_count": 1,
                        "c132_retained_visible_window_layout_cache_hit": False,
                        "c132_retained_visible_window_layout_cache_block_count": 12,
                        "c132_retained_visible_window_layout_cache_frame_span": 0,
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c132-hit",
                        "reason": "playback_tick",
                        "is_playing": True,
                        "is_c132_retained_visible_window_layout_cache_active": True,
                        "c132_retained_visible_window_layout_cache_lookup_count": 2,
                        "c132_retained_visible_window_layout_cache_hit_count": 1,
                        "c132_retained_visible_window_layout_cache_miss_count": 1,
                        "c132_retained_visible_window_layout_cache_hit": True,
                        "c132_retained_visible_window_layout_cache_block_count": 12,
                        "c132_retained_visible_window_layout_cache_frame_span": 240,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c132-retained-visible-window-layout-cache-evidence",
                "--min-c132-retained-visible-window-layout-cache-active-record-ratio",
                "0.8",
                "--min-c132-playback-retained-visible-window-layout-cache-lookup-count",
                "1",
                "--min-c132-playback-retained-visible-window-layout-cache-hit-count",
                "1",
                "--max-c132-playback-retained-visible-window-layout-cache-miss-count",
                "1",
                "--min-c132-playback-retained-visible-window-layout-cache-block-count",
                "1",
                "--min-c132-playback-retained-visible-window-layout-cache-frame-span",
                "1",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        payload = self.parse_summary(result.stdout)
        self.assertEqual(
            payload["c132_retained_visible_window_layout_cache_record_count"],
            2,
        )
        self.assertEqual(
            payload["c132_retained_visible_window_layout_cache_active_record_count"],
            2,
        )
        self.assertEqual(
            payload["c132_retained_visible_window_layout_cache_active_record_ratio"],
            1.0,
        )
        self.assertEqual(
            payload["c132_retained_visible_window_layout_cache_hit_record_count"],
            1,
        )
        self.assertEqual(
            payload["c132_playback_retained_visible_window_layout_cache_hit_record_count"],
            1,
        )
        self.assertEqual(
            payload["c132_playback_retained_visible_window_layout_cache_lookup_count_max"],
            2.0,
        )
        self.assertEqual(
            payload["c132_playback_retained_visible_window_layout_cache_hit_count_max"],
            1.0,
        )
        self.assertEqual(
            payload["c132_playback_retained_visible_window_layout_cache_miss_count_max"],
            1.0,
        )
        self.assertEqual(
            payload["c132_playback_retained_visible_window_layout_cache_block_count_max"],
            12.0,
        )
        self.assertEqual(
            payload["c132_playback_retained_visible_window_layout_cache_frame_span_max"],
            240.0,
        )

    def test_c132_retained_visible_window_layout_cache_gate_rejects_inactive_and_miss_budget(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c132-inactive",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c132-inactive",
                        "reason": "playback_tick",
                        "is_playing": True,
                        "is_c132_retained_visible_window_layout_cache_active": False,
                        "c132_retained_visible_window_layout_cache_lookup_count": 1,
                        "c132_retained_visible_window_layout_cache_hit_count": 0,
                        "c132_retained_visible_window_layout_cache_miss_count": 2,
                        "c132_retained_visible_window_layout_cache_hit": False,
                        "c132_retained_visible_window_layout_cache_block_count": 0,
                        "c132_retained_visible_window_layout_cache_frame_span": 0,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c132-retained-visible-window-layout-cache-evidence",
                "--min-c132-retained-visible-window-layout-cache-active-record-ratio",
                "0.8",
                "--min-c132-playback-retained-visible-window-layout-cache-hit-count",
                "1",
                "--max-c132-playback-retained-visible-window-layout-cache-miss-count",
                "1",
                "--min-c132-playback-retained-visible-window-layout-cache-block-count",
                "1",
                "--min-c132-playback-retained-visible-window-layout-cache-frame-span",
                "1",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "C132 retained visible-window layout cache never active",
            result.stdout,
        )
        self.assertIn(
            "C132 retained visible-window layout cache active-record ratio too low value=0.00 min=0.8",
            result.stdout,
        )
        self.assertIn(
            "C132 playback retained visible-window layout cache hit count too low value=0.0 min=1.0",
            result.stdout,
        )
        self.assertIn(
            "C132 playback retained visible-window layout cache miss count too high value=2.0 max=1.0",
            result.stdout,
        )
        self.assertIn(
            "C132 playback retained visible-window layout cache block count too low value=0.0 min=1.0",
            result.stdout,
        )
        self.assertIn(
            "C132 playback retained visible-window layout cache frame span too low value=0.0 min=1.0",
            result.stdout,
        )

    def test_c125_viewport_static_text_source_pruning_gate_rejects_low_reduction_and_unknown_owner(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c125-low",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c125-low",
                        "reason": "playback_tick",
                        "is_playing": True,
                        "is_c125_viewport_static_text_source_pruning_active": False,
                        "c125_static_text_baseline_source_block_count": 48,
                        "c125_static_text_prepared_source_block_count": 48,
                        "c125_static_text_source_block_skipped_count": 0,
                        "c125_static_text_source_block_skipped_ratio": 0.0,
                        "c125_static_text_critical_preserved_source_block_count": 0,
                        "c125_static_text_source_window_min_x": 11246.5,
                        "c125_static_text_source_window_max_x": 15344.5,
                        "c125_viewport_static_text_source_pruning_owner_candidate": "mystery_owner",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c125-viewport-static-text-source-pruning-evidence",
                "--max-c125-playback-static-text-prepared-source-block-count",
                "12",
                "--min-c125-static-text-source-block-skipped-count",
                "24",
                "--min-c125-static-text-source-block-skipped-ratio",
                "0.5",
                "--min-c125-viewport-static-text-source-pruning-active-record-ratio",
                "0.8",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "C125 unknown owner candidates values={'mystery_owner': 1}",
            result.stdout,
        )
        self.assertIn(
            "C125 viewport static text source pruning active-record ratio too low value=0.00 min=0.8",
            result.stdout,
        )
        self.assertIn(
            "C125 playback static text prepared source block count too high value=48.0 max=12.0",
            result.stdout,
        )
        self.assertIn(
            "C125 static text source block skipped count too low value=0.0 min=24.0",
            result.stdout,
        )
        self.assertIn(
            "C125 static text source block skipped ratio too low value=0.0 min=0.5",
            result.stdout,
        )

    def test_c117_evidence_gate_rejects_missing_fields(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c117-missing",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c117-missing",
                        "is_playing": True,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c117-boundary-position-publish-reducer-evidence",
                "--require-c117-render-clock-surface-evidence",
                "--require-c117-compositor-attribution-evidence",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "missing C117 boundary position publish reducer evidence",
            result.stdout,
        )
        self.assertIn(
            "missing C117 render clock surface evidence",
            result.stdout,
        )
        self.assertIn(
            "missing C117 compositor evidence field c117_static_text_tile_draw_count",
            result.stdout,
        )

    def test_c117_evidence_gate_summarizes_publish_and_compositor_fields(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c117",
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": now,
                        "automation_session_id": "session-c117",
                        "is_playing": True,
                        "is_c117_boundary_position_publish_reducer_active": True,
                        "c117_boundary_position_publish_attempt_count": 1,
                        "c117_boundary_position_publish_suppression_window_ms": 83.33,
                        "c117_boundary_position_publish_owner_candidate": "boundary_publish_fanout",
                    },
                    {
                        "event": "swiftui_playback_publish_budget",
                        "timestamp": now,
                        "automation_session_id": "session-c117",
                        "is_playing": True,
                        "is_c117_boundary_position_publish_reducer_active": True,
                        "c117_playback_position_publish_count": 2,
                        "c117_boundary_position_publish_attempt_count": 1,
                        "c117_boundary_position_publish_suppressed_count": 1,
                        "c117_boundary_position_publish_sent_count": 0,
                        "c117_boundary_position_publish_suppression_window_ms": 83.33,
                        "c117_boundary_position_publish_owner_candidate": "boundary_publish_fanout_reduced",
                    },
                    {
                        "event": "timeline_playback_tick_coalescing_budget",
                        "timestamp": now,
                        "automation_session_id": "session-c117",
                        "is_c117_render_clock_surface_evidence_active": True,
                        "c117_timeline_zoom_scale": 100,
                        "c117_content_width": 960000,
                        "c117_render_clock_body_publish_count": 34,
                        "c117_render_clock_skipped_by_pixel_threshold_count": 0,
                        "c117_render_clock_publish_rate_hz": 34.2,
                        "c117_compositor_owner_candidate": "render_clock_high_zoom_publish",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c117",
                        "reason": "playback_tick",
                        "is_playing": True,
                        "is_c117_compositor_attribution_active": True,
                        "c117_static_canvas_draw_count": 96,
                        "c117_static_text_tile_draw_count": 48,
                        "c117_dynamic_overlay_draw_count": 4,
                        "c117_localized_playback_overlay_draw_count": 1,
                        "c117_compositor_stability_key": "96:48:4:1:stable",
                        "c117_compositor_owner_candidate": "retained_static_text_compositor",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c117-boundary-position-publish-reducer-evidence",
                "--min-c117-boundary-position-publish-suppressed-count",
                "1",
                "--max-c117-boundary-position-publish-sent-count",
                "0",
                "--max-c117-playback-position-publish-count",
                "4",
                "--require-c117-render-clock-surface-evidence",
                "--require-c117-compositor-attribution-evidence",
                "--max-c117-compositor-stability-key-changes",
                "0",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        payload = self.parse_summary(result.stdout)
        self.assertEqual(payload["c117_boundary_position_publish_reducer_record_count"], 2)
        self.assertEqual(payload["c117_boundary_position_publish_attempt_count_max"], 1.0)
        self.assertEqual(payload["c117_boundary_position_publish_suppressed_count_max"], 1.0)
        self.assertEqual(payload["c117_boundary_position_publish_sent_count_max"], 0.0)
        self.assertEqual(payload["c117_playback_position_publish_count_max"], 2.0)
        self.assertEqual(payload["c117_render_clock_surface_record_count"], 1)
        self.assertEqual(payload["c117_timeline_zoom_scale_max"], 100.0)
        self.assertEqual(payload["c117_render_clock_publish_rate_hz_max"], 34.2)
        self.assertEqual(payload["c117_compositor_record_count"], 1)
        self.assertEqual(payload["c117_static_text_tile_draw_count_max"], 48.0)
        self.assertEqual(payload["c117_compositor_stability_key_change_count"], 0)
        self.assertEqual(payload["c117_unknown_owner_candidate_counts"], {})

    def test_c118_high_zoom_gate_rejects_missing_fields(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c118-missing",
                    },
                    {
                        "event": "timeline_playback_tick_coalescing_budget",
                        "timestamp": now,
                        "automation_session_id": "session-c118-missing",
                        "is_c117_render_clock_surface_evidence_active": True,
                        "c117_timeline_zoom_scale": 100,
                        "c117_content_width": 960000,
                        "c117_render_clock_body_publish_count": 34,
                        "c117_render_clock_skipped_by_pixel_threshold_count": 0,
                        "c117_render_clock_publish_rate_hz": 34.2,
                        "c117_compositor_owner_candidate": "render_clock_high_zoom_publish",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c118-high-zoom-render-clock-budget-evidence",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "missing C118 render clock budget evidence field "
            "is_c118_high_zoom_render_clock_budget_active",
            result.stdout,
        )

    def test_c118_high_zoom_gate_summarizes_budget_fields(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c118",
                    },
                    {
                        "event": "timeline_playback_tick_coalescing_budget",
                        "timestamp": now,
                        "automation_session_id": "session-c118",
                        "is_c117_render_clock_surface_evidence_active": True,
                        "c117_timeline_zoom_scale": 100,
                        "c117_content_width": 960000,
                        "c117_render_clock_body_publish_count": 29,
                        "c117_render_clock_skipped_by_pixel_threshold_count": 90,
                        "c117_render_clock_publish_rate_hz": 29.4,
                        "c117_compositor_owner_candidate": "pixel_threshold_coalesced",
                        "is_c118_high_zoom_render_clock_budget_active": True,
                        "c118_render_clock_min_publish_delta_ms": 33.33,
                        "c118_render_clock_source_frame_delta_ms": 33.33,
                        "c118_render_clock_target_publish_rate_hz": 30.0,
                        "c118_render_clock_publish_rate_hz": 29.4,
                        "c118_render_clock_owner_candidate": "high_zoom_render_clock_budgeted",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c118-high-zoom-render-clock-budget-evidence",
                "--min-c118-high-zoom-scale",
                "50",
                "--max-c118-render-clock-publish-rate-hz",
                "45",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        payload = self.parse_summary(result.stdout)
        self.assertEqual(payload["c118_high_zoom_render_clock_budget_record_count"], 1)
        self.assertEqual(payload["c118_high_zoom_render_clock_budget_active_record_count"], 1)
        self.assertEqual(payload["c118_render_clock_min_publish_delta_ms_max"], 33.33)
        self.assertEqual(payload["c118_render_clock_target_publish_rate_hz_max"], 30.0)
        self.assertEqual(payload["c118_render_clock_publish_rate_hz_max"], 29.4)
        self.assertEqual(
            payload["c118_render_clock_owner_candidate_counts"],
            {"high_zoom_render_clock_budgeted": 1},
        )
        self.assertEqual(payload["c118_unknown_owner_candidate_counts"], {})

    def test_c118_high_zoom_gate_rejects_normal_zoom(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c118-normal",
                    },
                    {
                        "event": "timeline_playback_tick_coalescing_budget",
                        "timestamp": now,
                        "automation_session_id": "session-c118-normal",
                        "is_c117_render_clock_surface_evidence_active": True,
                        "c117_timeline_zoom_scale": 1,
                        "c117_content_width": 1366,
                        "c117_render_clock_body_publish_count": 1,
                        "c117_render_clock_skipped_by_pixel_threshold_count": 119,
                        "c117_render_clock_publish_rate_hz": 1.0,
                        "c117_compositor_owner_candidate": "pixel_threshold_coalesced",
                        "is_c118_high_zoom_render_clock_budget_active": False,
                        "c118_render_clock_min_publish_delta_ms": 37.5,
                        "c118_render_clock_source_frame_delta_ms": 33.33,
                        "c118_render_clock_target_publish_rate_hz": 26.67,
                        "c118_render_clock_publish_rate_hz": 1.0,
                        "c118_render_clock_owner_candidate": "not_active",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c118-high-zoom-render-clock-budget-evidence",
                "--min-c118-high-zoom-scale",
                "50",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("C118 high-zoom render clock budget never active", result.stdout)
        self.assertIn("C118 high-zoom scale too low", result.stdout)

    def test_c115_text_measurement_cache_gate_rejects_inactive_or_churn(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c115-churn",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c115-churn",
                        "is_playing": True,
                        "is_c115_text_measurement_cache_active": False,
                        "c115_text_measurement_cache_hit_count": 0,
                        "c115_text_measurement_cache_miss_count": 3,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c115-text-measurement-cache-evidence",
                "--min-c115-text-measurement-cache-hit-count",
                "1",
                "--min-c115-playback-text-measurement-cache-hit-count",
                "1",
                "--max-c115-text-measurement-cache-miss-count",
                "1",
                "--max-c115-playback-text-measurement-cache-miss-count",
                "1",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("C115 text measurement cache never active", result.stdout)
        self.assertIn("C115 text measurement cache hit count too low", result.stdout)
        self.assertIn(
            "C115 playback text measurement cache hit count too low",
            result.stdout,
        )
        self.assertIn("C115 text measurement cache miss count too high", result.stdout)
        self.assertIn(
            "C115 playback text measurement cache miss count too high",
            result.stdout,
        )

    def test_c106_evidence_gate_rejects_missing_fields(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c106-missing",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c106-missing",
                        "visible_segment_count": 8,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c106-overlay-ownership-evidence",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing C106 overlay ownership evidence", result.stdout)
        self.assertIn(
            "missing C106 evidence field c106_overlay_packet_stability_key",
            result.stdout,
        )
        self.assertIn(
            "missing C106 evidence field c106_dynamic_overlay_count",
            result.stdout,
        )
        self.assertIn(
            "missing C106 evidence field c106_dynamic_overlay_separated_from_static_signature",
            result.stdout,
        )
        self.assertIn(
            "missing C106 evidence field c106_static_packet_ignores_dynamic_overlay_position",
            result.stdout,
        )

    def test_c106_evidence_gate_summarizes_overlay_ownership(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c106",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c106",
                        "is_playing": True,
                        "c106_overlay_packet_stability_key": "overlay-layers:v1",
                        "c106_dynamic_overlay_count": 5,
                        "c106_dynamic_overlay_separated_from_static_signature": True,
                        "c106_static_packet_ignores_dynamic_overlay_position": True,
                    },
                    {
                        "event": "timeline_overlay_ownership_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c106",
                        "reason": "playback_tick",
                        "c106_overlay_packet_stability_key": "overlay-layers:v1",
                        "c106_dynamic_overlay_count": 5,
                        "c106_dynamic_overlay_separated_from_static_signature": True,
                        "c106_static_packet_ignores_dynamic_overlay_position": True,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c106-evidence",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn('"c106_overlay_ownership_record_count": 2', result.stdout)
        self.assertIn('"c106_overlay_ownership_playback_record_count": 2', result.stdout)
        self.assertIn('"timeline_render_packet_sample": 1', result.stdout)
        self.assertIn('"timeline_overlay_ownership_sample": 1', result.stdout)
        self.assertIn('"c106_overlay_packet_stability_key": 2', result.stdout)
        self.assertIn('"c106_dynamic_overlay_count": 2', result.stdout)
        self.assertIn('"c106_dynamic_overlay_separated_from_static_signature": 2', result.stdout)
        self.assertIn('"c106_static_packet_ignores_dynamic_overlay_position": 2', result.stdout)
        self.assertIn('"c106_overlay_packet_stability_key_unique_count": 1', result.stdout)
        self.assertIn('"c106_playback_overlay_packet_stability_key_change_count": 0', result.stdout)
        self.assertIn('"c106_dynamic_overlay_count_max": 5.0', result.stdout)
        self.assertIn(
            '"c106_dynamic_overlay_separated_from_static_signature_record_count": 2',
            result.stdout,
        )
        self.assertIn(
            '"c106_static_packet_ignores_dynamic_overlay_position_record_count": 2',
            result.stdout,
        )

    def test_c106_evidence_gate_rejects_overlay_churn_and_missing_separation(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c106-churn",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c106-churn",
                        "is_playing": True,
                        "c106_overlay_packet_stability_key": "overlay-layers:v1",
                        "c106_dynamic_overlay_count": 5,
                        "c106_dynamic_overlay_separated_from_static_signature": False,
                        "c106_static_packet_ignores_dynamic_overlay_position": False,
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c106-churn",
                        "is_playing": True,
                        "c106_overlay_packet_stability_key": "overlay-layers:v2",
                        "c106_dynamic_overlay_count": 5,
                        "c106_dynamic_overlay_separated_from_static_signature": False,
                        "c106_static_packet_ignores_dynamic_overlay_position": False,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c106-evidence",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("C106 dynamic overlay never separated from static signature", result.stdout)
        self.assertIn("C106 static packet never ignores dynamic overlay position", result.stdout)
        self.assertIn(
            "C106 overlay packet stability key changed during playback count=1",
            result.stdout,
        )

    def test_c107_evidence_gate_summarizes_diagnostics_io_budget(self) -> None:
        start = datetime.now(timezone.utc)
        mid = start + timedelta(seconds=5)
        end = start + timedelta(seconds=10)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": start.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c107",
                    },
                    {
                        "event": "playhead_time_widget_placement_sample",
                        "timestamp": mid.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c107",
                    },
                    {
                        "event": "playhead_time_widget_placement_sample",
                        "timestamp": end.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c107",
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": end.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c107",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c107-evidence",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        payload = self.parse_summary(result.stdout)
        self.assertGreater(payload["c107_latest_file_bytes"], 0)
        self.assertEqual(payload["c107_session_record_count"], 4)
        self.assertEqual(payload["c107_unscoped_record_count"], 0)
        self.assertEqual(payload["c107_session_mismatch_record_count"], 0)
        self.assertEqual(payload["c107_session_duration_seconds"], 10.0)
        self.assertEqual(payload["c107_records_per_second"], 0.4)
        self.assertEqual(
            payload["c107_hot_event_counts"]["playhead_time_widget_placement_sample"],
            2,
        )
        self.assertEqual(
            payload["c107_hot_event_rates_per_second"]["playhead_time_widget_placement_sample"],
            0.2,
        )
        self.assertEqual(
            payload["c107_hot_event_counts"]["playback_active_subtitle_synced"],
            1,
        )
        self.assertEqual(
            payload["c107_top_event_counts"]["app_launched"],
            1,
        )

    def test_c107_evidence_gate_rejects_missing_duration(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c107-missing-duration",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c107-diagnostics-io-budget-evidence",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing C107 diagnostics I/O duration evidence", result.stdout)
        self.assertIn("missing C107 diagnostics I/O records/sec evidence", result.stdout)

    def test_c107_evidence_gate_rejects_unscoped_records(self) -> None:
        start = datetime.now(timezone.utc)
        end = start + timedelta(seconds=10)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": start.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c107-strict",
                    },
                    {
                        "event": "playhead_time_widget_placement_sample",
                        "timestamp": end.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c107-strict",
                    },
                    {
                        "event": "playhead_time_widget_placement_sample",
                        "timestamp": end.isoformat().replace("+00:00", "Z"),
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": end.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "other-session",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c107-evidence",
            )

        self.assertEqual(result.returncode, 5)
        payload = self.parse_summary(result.stdout)
        self.assertEqual(payload["c107_session_record_count"], 2)
        self.assertEqual(payload["c107_unscoped_record_count"], 1)
        self.assertEqual(payload["c107_session_mismatch_record_count"], 1)
        self.assertIn(
            "C107 diagnostics I/O unscoped records present count=1",
            result.stdout,
        )
        self.assertIn(
            "C107 diagnostics I/O session mismatch records present count=1",
            result.stdout,
        )

    def test_c107_thresholds_require_rate_evidence_without_gate(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c107-threshold-missing",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--max-c107-records-per-second",
                "1",
                "--max-c107-hot-event-rate",
                "1",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "missing C107 diagnostics I/O records/sec evidence for threshold",
            result.stdout,
        )
        self.assertIn(
            "missing C107 diagnostics I/O hot-event rate evidence for threshold",
            result.stdout,
        )

    def test_c107_thresholds_reject_over_budget_logs(self) -> None:
        start = datetime.now(timezone.utc)
        end = start + timedelta(seconds=10)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": start.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c107-threshold",
                    },
                    {
                        "event": "playhead_time_widget_placement_sample",
                        "timestamp": end.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c107-threshold",
                    },
                    {
                        "event": "playhead_time_widget_placement_sample",
                        "timestamp": end.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c107-threshold",
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": end.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c107-threshold",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c107-evidence",
                "--max-c107-records-per-second",
                "0.1",
                "--max-c107-latest-file-bytes",
                "1",
                "--max-c107-hot-event-rate",
                "0.1",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("C107 automation records/sec too high value=0.4 max=0.1", result.stdout)
        self.assertIn("C107 latest automation log file too large", result.stdout)
        self.assertIn("C107 hot automation event rate too high", result.stdout)
        self.assertIn("playhead_time_widget_placement_sample", result.stdout)

    def test_c107b_evidence_gate_summarizes_publish_coalescing(self) -> None:
        start = datetime.now(timezone.utc)
        end = start + timedelta(seconds=10)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": start.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c107b",
                    },
                    {
                        "event": "playhead_time_widget_placement_sample",
                        "timestamp": end.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c107b",
                        "playhead_time_widget_placement_side": "left",
                        "playhead_widget_width_contract": "intrinsic_min_width",
                        "playhead_widget_position_source": "base_visible_playhead",
                        "playhead_live_projection_x": 431,
                        "playhead_live_projection_lead_px": 211,
                        "live_projection_visual_position_suppressed": True,
                        "playhead_time_widget_out_of_bounds": False,
                        "playhead_time_widget_unexpected_right_side": False,
                        "playhead_time_widget_overlap_when_space_available": False,
                        "c107b_playhead_widget_diagnostic_policy": "coalesced_playback_ok",
                        "c107b_playhead_widget_diagnostic_coalesced_count": 8,
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": end.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c107b",
                        "is_playing": True,
                        "segment_id": "segment-a",
                        "c107b_selection_sync_policy": "immediate",
                        "c107b_selected_subtitle_publish_deferred": False,
                    },
                    {
                        "event": "swiftui_playback_publish_budget",
                        "timestamp": end.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c107b",
                        "swiftui_publish_event_count": 0,
                        "c107b_deferred_selected_subtitle_change_count": 0,
                        "c107b_selected_subtitle_publish_count": 1,
                        "c107b_has_pending_deferred_selected_subtitle": False,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c107b-evidence",
                "--max-c107b-playhead-widget-rate",
                "1",
                "--max-c107b-active-subtitle-sync-rate",
                "1",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        payload = self.parse_summary(result.stdout)
        self.assertEqual(payload["c107b_playhead_widget_placement_rate_per_second"], 0.1)
        self.assertEqual(payload["c107b_playhead_widget_diagnostic_record_count"], 1)
        self.assertEqual(payload["c107b_playhead_widget_diagnostic_coalesced_count"], 8)
        self.assertEqual(
            payload["c107b_playhead_widget_diagnostic_policy_counts"]["coalesced_playback_ok"],
            1,
        )
        self.assertEqual(payload["c107b_active_subtitle_sync_rate_per_second"], 0.1)
        self.assertEqual(payload["c107b_playback_active_sync_deferred_count"], 0)
        self.assertEqual(payload["c107b_deferred_selected_subtitle_change_count"], 0)
        self.assertEqual(payload["c107b_selected_subtitle_publish_count"], 1)
        self.assertEqual(payload["c107b_pending_deferred_selected_subtitle_record_count"], 0)

    def test_c107b_evidence_gate_rejects_missing_and_over_budget_records(self) -> None:
        start = datetime.now(timezone.utc)
        end = start + timedelta(seconds=10)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": start.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c107b-missing",
                    },
                    {
                        "event": "playhead_time_widget_placement_sample",
                        "timestamp": end.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c107b-missing",
                    },
                    {
                        "event": "playhead_time_widget_placement_sample",
                        "timestamp": end.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c107b-missing",
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": end.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c107b-missing",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c107b-evidence",
                "--max-c107b-playhead-widget-rate",
                "0.1",
                "--max-c107b-active-subtitle-sync-rate",
                "0.05",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing C107b playhead widget diagnostic coalescing evidence", result.stdout)
        self.assertIn("missing C107b selected-subtitle sync evidence", result.stdout)
        self.assertIn("C107b playhead widget placement rate too high value=0.2 max=0.1", result.stdout)
        self.assertIn("C107b active subtitle sync rate too high value=0.1 max=0.05", result.stdout)

    def test_dense_playback_active_sync_gate_passes_bounded_emissions_per_boundary(self) -> None:
        start = datetime.now(timezone.utc)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": start.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-dense-active-sync-pass",
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": (start + timedelta(seconds=1)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-dense-active-sync-pass",
                        "segment_id": "segment-a",
                        "is_playing": True,
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": (start + timedelta(seconds=2)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-dense-active-sync-pass",
                        "segment_id": "segment-b",
                        "is_playing": True,
                        "c108_boundary_crossing_index": 1,
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": (start + timedelta(seconds=3)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-dense-active-sync-pass",
                        "segment_id": "segment-c",
                        "is_playing": True,
                        "c108_boundary_crossing_index": 2,
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": (start + timedelta(seconds=4)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-dense-active-sync-pass",
                        "segment_id": "segment-d",
                        "is_playing": True,
                        "c108_boundary_crossing_index": 3,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--max-dense-playback-active-subtitle-syncs-per-boundary",
                "2.0",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        payload = self.parse_summary(result.stdout)
        self.assertEqual(payload["dense_playback_active_subtitle_sync_event_count"], 4)
        self.assertEqual(payload["dense_playback_active_subtitle_syncs_per_boundary"], 1.333)

    def test_dense_playback_active_sync_gate_rejects_duplicate_emissions_per_boundary(self) -> None:
        start = datetime.now(timezone.utc)
        records = [
            {
                "event": "app_launched",
                "timestamp": start.isoformat().replace("+00:00", "Z"),
                "automation_session_id": "session-dense-active-sync-fail",
            },
            {
                "event": "playback_active_subtitle_synced",
                "timestamp": (start + timedelta(seconds=1)).isoformat().replace("+00:00", "Z"),
                "automation_session_id": "session-dense-active-sync-fail",
                "segment_id": "segment-a",
                "is_playing": True,
            },
            {
                "event": "playback_active_subtitle_synced",
                "timestamp": (start + timedelta(seconds=2)).isoformat().replace("+00:00", "Z"),
                "automation_session_id": "session-dense-active-sync-fail",
                "segment_id": "segment-b",
                "is_playing": True,
                "c108_boundary_crossing_index": 1,
            },
        ]
        for offset_ms in (100, 200, 300):
            records.append(
                {
                    "event": "playback_active_subtitle_synced",
                    "timestamp": (
                        start + timedelta(seconds=2, milliseconds=offset_ms)
                    ).isoformat().replace("+00:00", "Z"),
                    "automation_session_id": "session-dense-active-sync-fail",
                    "segment_id": "segment-b",
                    "is_playing": True,
                }
            )
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(Path(temp), "latest.jsonl", records)

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--max-dense-playback-active-subtitle-syncs-per-boundary",
                "2.0",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "dense playback active subtitle sync emissions per boundary too high "
            "value=5.0 max=2.0 count=5 boundaries=1",
            result.stdout,
        )

    def test_c127_active_subtitle_sync_diagnostic_coalescing_gate_passes(self) -> None:
        start = datetime.now(timezone.utc)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": start.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c127",
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": (start + timedelta(seconds=1)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c127",
                        "c127_active_subtitle_sync_diagnostic_payload": "compact",
                        "segment_id": "segment-a",
                        "is_playing": True,
                    },
                    {
                        "event": "swiftui_playback_publish_budget",
                        "timestamp": (start + timedelta(seconds=2)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c127",
                        "swiftui_publish_event_count": 0,
                        "is_c127_active_subtitle_sync_diagnostic_coalescing_active": True,
                        "c127_active_subtitle_sync_diagnostic_total_count": 8,
                        "c127_active_subtitle_sync_diagnostic_full_payload_count": 2,
                        "c127_active_subtitle_sync_diagnostic_compact_payload_count": 6,
                        "c127_active_subtitle_boundary_crossing_count": 7,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-c127-active-subtitle-sync-diagnostic-coalescing-evidence",
                "--min-c127-active-subtitle-sync-diagnostic-compact-payload-count",
                "3",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        payload = self.parse_summary(result.stdout)
        self.assertEqual(payload["c127_active_subtitle_sync_diagnostic_record_count"], 1)
        self.assertEqual(payload["c127_active_subtitle_sync_diagnostic_total_count"], 8)
        self.assertEqual(payload["c127_active_subtitle_sync_diagnostic_full_payload_count"], 2)
        self.assertEqual(payload["c127_active_subtitle_sync_diagnostic_compact_payload_count"], 6)
        self.assertEqual(payload["c127_active_subtitle_boundary_crossing_count"], 7)
        self.assertEqual(
            payload["c127_active_subtitle_sync_diagnostic_payload_counts"]["compact"],
            1,
        )

    def test_c127_active_subtitle_sync_diagnostic_coalescing_gate_rejects_missing_compact_payloads(self) -> None:
        start = datetime.now(timezone.utc)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": start.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c127-missing",
                    },
                    {
                        "event": "swiftui_playback_publish_budget",
                        "timestamp": (start + timedelta(seconds=2)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c127-missing",
                        "swiftui_publish_event_count": 0,
                        "is_c127_active_subtitle_sync_diagnostic_coalescing_active": True,
                        "c127_active_subtitle_sync_diagnostic_total_count": 8,
                        "c127_active_subtitle_sync_diagnostic_full_payload_count": 8,
                        "c127_active_subtitle_sync_diagnostic_compact_payload_count": 0,
                        "c127_active_subtitle_boundary_crossing_count": 7,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-c127-active-subtitle-sync-diagnostic-coalescing-evidence",
                "--min-c127-active-subtitle-sync-diagnostic-compact-payload-count",
                "1",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "missing C127 active subtitle sync compact payload evidence",
            result.stdout,
        )
        self.assertIn(
            "C127 active subtitle sync compact payload count too low value=0 min=1",
            result.stdout,
        )

    def test_c128_playback_boundary_snapshot_gate_passes_from_sync_and_budget_records(self) -> None:
        start = datetime.now(timezone.utc)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": start.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c128",
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": (start + timedelta(seconds=1)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c128",
                        "segment_id": "segment-a",
                        "is_playing": True,
                        "is_c128_playback_boundary_snapshot_active": True,
                        "c128_playback_boundary_snapshot_hit_count": 2,
                        "c128_playback_boundary_snapshot_miss_count": 0,
                        "c128_playback_boundary_snapshot_boundary_count": 2,
                        "c128_playback_boundary_snapshot_lookup_ms_max": 0.25,
                    },
                    {
                        "event": "swiftui_playback_publish_budget",
                        "timestamp": (start + timedelta(seconds=2)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c128",
                        "swiftui_publish_event_count": 0,
                        "is_c128_playback_boundary_snapshot_active": True,
                        "c128_playback_boundary_snapshot_hit_count": 6,
                        "c128_playback_boundary_snapshot_miss_count": 0,
                        "c128_playback_boundary_snapshot_steady_reuse_count": 60,
                        "c128_playback_boundary_snapshot_boundary_count": 6,
                        "c128_playback_boundary_snapshot_lookup_ms_max": 0.75,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-c128-playback-boundary-snapshot-evidence",
                "--min-c128-playback-boundary-snapshot-hit-count",
                "6",
                "--min-c128-playback-boundary-snapshot-hit-ratio",
                "0.95",
                "--min-c128-playback-boundary-snapshot-steady-reuse-count",
                "50",
                "--min-c128-playback-boundary-snapshot-fast-path-ratio",
                "0.90",
                "--max-c128-playback-boundary-snapshot-miss-count",
                "0",
                "--min-c128-playback-boundary-snapshot-boundary-count",
                "6",
                "--max-c128-playback-boundary-snapshot-lookup-ms",
                "1",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        payload = self.parse_summary(result.stdout)
        self.assertTrue(payload["is_c128_playback_boundary_snapshot_active"])
        self.assertEqual(payload["c128_playback_boundary_snapshot_record_count"], 2)
        self.assertEqual(payload["c128_playback_boundary_snapshot_active_record_count"], 2)
        self.assertEqual(
            payload["c128_playback_boundary_snapshot_event_counts"],
            {
                "playback_active_subtitle_synced": 1,
                "swiftui_playback_publish_budget": 1,
            },
        )
        self.assertEqual(payload["c128_playback_boundary_snapshot_hit_count"], 6.0)
        self.assertEqual(payload["c128_playback_boundary_snapshot_miss_count"], 0.0)
        self.assertEqual(payload["c128_playback_boundary_snapshot_hit_ratio"], 1.0)
        self.assertEqual(payload["c128_playback_boundary_snapshot_steady_reuse_count"], 60.0)
        self.assertEqual(payload["c128_playback_boundary_snapshot_fast_path_ratio"], 0.909)
        self.assertEqual(payload["c128_playback_boundary_snapshot_boundary_count"], 6.0)
        self.assertEqual(payload["c128_playback_boundary_snapshot_lookup_ms_max"], 0.75)

    def test_c128_playback_boundary_snapshot_gate_rejects_inactive_misses_and_slow_lookup(self) -> None:
        start = datetime.now(timezone.utc)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": start.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c128-fail",
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": (start + timedelta(seconds=1)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c128-fail",
                        "segment_id": "segment-a",
                        "is_playing": True,
                        "is_c128_playback_boundary_snapshot_active": False,
                        "c128_playback_boundary_snapshot_hit_count": 0,
                        "c128_playback_boundary_snapshot_miss_count": 2,
                        "c128_playback_boundary_snapshot_boundary_count": 0,
                        "c128_playback_boundary_snapshot_lookup_ms_max": 12,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-c128-playback-boundary-snapshot-evidence",
                "--min-c128-playback-boundary-snapshot-hit-count",
                "1",
                "--min-c128-playback-boundary-snapshot-hit-ratio",
                "0.95",
                "--min-c128-playback-boundary-snapshot-steady-reuse-count",
                "50",
                "--min-c128-playback-boundary-snapshot-fast-path-ratio",
                "0.90",
                "--max-c128-playback-boundary-snapshot-miss-count",
                "0",
                "--min-c128-playback-boundary-snapshot-boundary-count",
                "1",
                "--max-c128-playback-boundary-snapshot-lookup-ms",
                "8",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing C128 playback boundary snapshot active evidence", result.stdout)
        self.assertIn("missing C128 playback boundary snapshot hit evidence", result.stdout)
        self.assertIn("missing C128 playback boundary snapshot boundary evidence", result.stdout)
        self.assertIn("missing C128 playback boundary snapshot steady reuse evidence", result.stdout)
        self.assertIn(
            "C128 playback boundary snapshot hit count too low value=0.0 min=1",
            result.stdout,
        )
        self.assertIn(
            "C128 playback boundary snapshot hit ratio too low value=0.0 min=0.95",
            result.stdout,
        )
        self.assertIn(
            "missing C128 playback boundary snapshot steady reuse count",
            result.stdout,
        )
        self.assertIn(
            "missing C128 playback boundary snapshot fast path ratio",
            result.stdout,
        )
        self.assertIn(
            "C128 playback boundary snapshot miss count too high value=2.0 max=0",
            result.stdout,
        )
        self.assertIn(
            "C128 playback boundary snapshot boundary count too low value=0.0 min=1",
            result.stdout,
        )
        self.assertIn(
            "C128 playback boundary snapshot lookup max ms too high value=12.0 max=8.0",
            result.stdout,
        )

    def test_c129_playback_deferral_gate_passes_from_canonical_and_alias_fields(self) -> None:
        start = datetime.now(timezone.utc)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": start.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c129",
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": (start + timedelta(seconds=1)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c129",
                        "segment_id": "segment-a",
                        "is_playing": True,
                        "is_c129_playback_deferral_active": True,
                        "c129_playback_snap_candidate_refresh_deferred_count": 0,
                        "c129_playback_cache_invalidation_deferred_count": 0,
                        "c129_playback_boundary_analysis_deferred_count": 0,
                    },
                    {
                        "event": "swiftui_playback_publish_budget",
                        "timestamp": (start + timedelta(seconds=2)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c129",
                        "swiftui_publish_event_count": 0,
                        "is_c129_playback_deferral_active": True,
                        "c129_deferred_snapping_refresh_count": 0,
                        "c129_deferred_cache_rebuild_count": 0,
                        "c129_deferred_boundary_analysis_count": 0,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-c129-playback-deferral-evidence",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        payload = self.parse_summary(result.stdout)
        self.assertTrue(payload["is_c129_playback_deferral_active"])
        self.assertEqual(payload["c129_playback_deferral_record_count"], 2)
        self.assertEqual(payload["c129_playback_deferral_active_record_count"], 2)
        self.assertEqual(
            payload["c129_playback_deferral_event_counts"],
            {
                "playback_active_subtitle_synced": 1,
                "swiftui_playback_publish_budget": 1,
            },
        )
        self.assertEqual(payload["c129_required_field_counts"]["is_c129_playback_deferral_active"], 2)
        self.assertEqual(
            payload["c129_required_field_counts"][
                "c129_playback_snap_candidate_refresh_deferred_count"
            ],
            2,
        )
        self.assertEqual(
            payload["c129_playback_snap_candidate_refresh_deferred_count"],
            0.0,
        )
        self.assertEqual(
            payload["c129_playback_cache_invalidation_deferred_count"],
            0.0,
        )
        self.assertEqual(
            payload["c129_playback_boundary_analysis_deferred_count"],
            0.0,
        )

    def test_c129_playback_deferral_gate_rejects_inactive_and_under_budget_counts(self) -> None:
        start = datetime.now(timezone.utc)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": start.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c129-fail",
                    },
                    {
                        "event": "swiftui_playback_publish_budget",
                        "timestamp": (start + timedelta(seconds=1)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c129-fail",
                        "swiftui_publish_event_count": 0,
                        "is_c129_playback_deferral_active": False,
                        "c129_playback_snap_candidate_refresh_deferred_count": 0,
                        "c129_playback_cache_invalidation_deferred_count": 1,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-c129-playback-deferral-evidence",
                "--min-c129-playback-snap-candidate-refresh-deferred-count",
                "1",
                "--min-c129-playback-cache-invalidation-deferred-count",
                "2",
                "--min-c129-playback-boundary-analysis-deferred-count",
                "1",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing C129 evidence field c129_playback_boundary_analysis_deferred_count", result.stdout)
        self.assertIn("missing C129 playback deferral active evidence", result.stdout)
        self.assertIn(
            "C129 snap candidate refresh deferred count too low value=0.0 min=1",
            result.stdout,
        )
        self.assertIn(
            "C129 cache invalidation deferred count too low value=1.0 min=2",
            result.stdout,
        )
        self.assertIn("missing C129 boundary analysis deferred count", result.stdout)

    def test_c108_evidence_gate_correlates_boundary_transaction_streams(self) -> None:
        start = datetime.now(timezone.utc)
        boundary = start + timedelta(seconds=1)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": start.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c108",
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": (boundary - timedelta(milliseconds=120)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c108",
                        "segment_id": "segment-a",
                        "is_playing": True,
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": boundary.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c108",
                        "segment_id": "segment-b",
                        "is_playing": True,
                        "c108_boundary_crossing_index": 1,
                        "c108_boundary_transaction_id": "1:segment-a:segment-b",
                        "c108_boundary_frame": 30,
                        "c108_boundary_delta_frames": 0,
                        "c108_transition_kind": "subtitle_to_subtitle",
                    },
                    {
                        "event": "playhead_time_widget_placement_sample",
                        "timestamp": (boundary + timedelta(milliseconds=50)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c108",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": (boundary + timedelta(milliseconds=60)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c108",
                    },
                    {
                        "event": "playback_performance_sample",
                        "timestamp": (boundary + timedelta(milliseconds=70)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c108",
                        "is_playing": True,
                        "process_cpu_percent": 42.0,
                        "dropped_video_frames": 0,
                    },
                    {
                        "event": "timeline_playback_tick_coalescing_budget",
                        "timestamp": (boundary + timedelta(milliseconds=80)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c108",
                        "timeline_playback_tick_skip_count": 2,
                        "timeline_playback_display_tick_skip_count": 1,
                    },
                    {
                        "event": "swiftui_playback_publish_budget",
                        "timestamp": (boundary + timedelta(milliseconds=90)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c108",
                        "swiftui_publish_event_count": 0,
                        "playback_position_publish_count": 1,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c108-evidence",
                "--max-c108-boundary-tick-skip-count",
                "4",
                "--max-c108-boundary-swiftui-publish-events",
                "0",
                "--max-c108-boundary-playback-position-publishes",
                "2",
                "--max-c108-boundary-cpu-p95",
                "80",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        payload = self.parse_summary(result.stdout)
        self.assertEqual(payload["c108_boundary_transaction_window_ms"], 250.0)
        self.assertEqual(payload["c108_boundary_transaction_count"], 1)
        self.assertEqual(payload["c108_boundary_identity_record_count"], 1)
        self.assertEqual(payload["c108_boundary_transition_kind_counts"]["subtitle_to_subtitle"], 1)
        self.assertEqual(payload["c108_boundary_nearby_counts"]["publish_budget"], 1)
        self.assertEqual(payload["c108_boundary_nearby_ratios"]["frame_drop_evidence"], 1.0)
        self.assertEqual(payload["c108_boundary_missing_nearby_counts"]["tick_budget"], 0)
        self.assertEqual(payload["c108_boundary_cpu_nearby_p95_percent"], 42.0)
        self.assertEqual(payload["c108_boundary_tick_skip_nearby_max"], 2.0)
        self.assertEqual(payload["c108_boundary_swiftui_publish_nearby_max"], 0.0)
        self.assertEqual(payload["c108_boundary_playback_position_publish_nearby_max"], 1.0)
        self.assertEqual(payload["c108_boundary_dropped_video_frames_nearby_total"], 0.0)

    def test_c108_evidence_gate_rejects_no_drop_run_missing_boundary_ui_budget(self) -> None:
        start = datetime.now(timezone.utc)
        boundary = start + timedelta(seconds=1)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": start.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c108-missing",
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": (boundary - timedelta(milliseconds=120)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c108-missing",
                        "segment_id": "segment-a",
                        "is_playing": True,
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": boundary.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c108-missing",
                        "segment_id": "segment-b",
                        "is_playing": True,
                        "c108_boundary_crossing_index": 1,
                    },
                    {
                        "event": "playback_performance_sample",
                        "timestamp": (boundary + timedelta(milliseconds=60)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c108-missing",
                        "is_playing": True,
                        "process_cpu_percent": 42.0,
                        "dropped_video_frames": 0,
                    },
                    {
                        "event": "timeline_playback_tick_coalescing_budget",
                        "timestamp": (boundary + timedelta(milliseconds=70)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c108-missing",
                        "timeline_playback_tick_skip_count": 12,
                    },
                    {
                        "event": "swiftui_playback_publish_budget",
                        "timestamp": (boundary + timedelta(milliseconds=80)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c108-missing",
                        "swiftui_publish_event_count": 3,
                        "playback_position_publish_count": 5,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c108-evidence",
                "--max-frame-drop-count",
                "0",
                "--max-c108-boundary-tick-skip-count",
                "4",
                "--max-c108-boundary-swiftui-publish-events",
                "0",
                "--max-c108-boundary-playback-position-publishes",
                "2",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing C108 boundary-adjacent playhead_widget evidence", result.stdout)
        self.assertIn("missing C108 boundary-adjacent render_packet evidence", result.stdout)
        self.assertIn("C108 boundary correlation coverage too low", result.stdout)
        self.assertIn("C108 boundary tick skips too high value=12.0 max=4.0", result.stdout)
        self.assertIn("C108 boundary SwiftUI publish events too high value=3.0 max=0.0", result.stdout)
        self.assertIn("C108 boundary playback position publishes too high value=5.0 max=2.0", result.stdout)

    def test_c109_boundary_reducer_gate_passes_bounded_publish_and_tick_bursts(self) -> None:
        start = datetime.now(timezone.utc)
        boundary = start + timedelta(seconds=1)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": start.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c109-pass",
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": (boundary - timedelta(milliseconds=120)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c109-pass",
                        "segment_id": "segment-a",
                        "is_playing": True,
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": boundary.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c109-pass",
                        "segment_id": "segment-b",
                        "is_playing": True,
                        "c108_boundary_crossing_index": 1,
                        "c108_boundary_transaction_id": "1:segment-a:segment-b",
                        "c108_transition_kind": "subtitle_to_subtitle",
                    },
                    {
                        "event": "playhead_time_widget_placement_sample",
                        "timestamp": (boundary + timedelta(milliseconds=40)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c109-pass",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": (boundary + timedelta(milliseconds=50)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c109-pass",
                    },
                    {
                        "event": "playback_performance_sample",
                        "timestamp": (boundary + timedelta(milliseconds=60)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c109-pass",
                        "is_playing": True,
                        "process_cpu_percent": 44.0,
                        "dropped_video_frames": 0,
                    },
                    {
                        "event": "timeline_playback_tick_coalescing_budget",
                        "timestamp": (boundary + timedelta(milliseconds=70)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c109-pass",
                        "timeline_playback_tick_skip_count": 3,
                        "timeline_playback_display_tick_skip_count": 1,
                    },
                    {
                        "event": "swiftui_playback_publish_budget",
                        "timestamp": (boundary + timedelta(milliseconds=80)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c109-pass",
                        "swiftui_publish_event_count": 0,
                        "playback_position_publish_count": 2,
                        "is_c109_playback_position_coalescing_active": True,
                        "c109_playback_position_publish_interval_ms": 66.6667,
                        "c109_playback_position_publish_coalesced_count": 4,
                        "c109_boundary_position_publish_coalesced_count": 1,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c109-evidence",
                "--max-c109-boundary-playback-position-publish-count",
                "2",
                "--max-c109-boundary-tick-skip-burst",
                "4",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        payload = self.parse_summary(result.stdout)
        self.assertEqual(payload["c108_boundary_nearby_ratios"]["publish_budget"], 1.0)
        self.assertEqual(payload["c109_boundary_reducer_window_ms"], 250.0)
        self.assertEqual(payload["c109_boundary_reducer_transaction_count"], 1)
        self.assertEqual(payload["c109_playback_position_coalescing_active_record_count"], 1)
        self.assertEqual(payload["c109_playback_position_publish_coalesced_count"], 4)
        self.assertEqual(payload["c109_boundary_position_publish_coalesced_count"], 1)
        self.assertEqual(payload["c109_boundary_playback_position_publish_count_max"], 2.0)
        self.assertEqual(payload["c109_boundary_playback_position_publish_count_p95"], 2.0)
        self.assertEqual(payload["c109_boundary_tick_skip_burst_max"], 3.0)
        self.assertEqual(payload["c109_boundary_tick_skip_burst_p95"], 3.0)

    def test_c109_boundary_reducer_gate_rejects_no_drop_publish_and_tick_bursts(self) -> None:
        start = datetime.now(timezone.utc)
        boundary = start + timedelta(seconds=1)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": start.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c109-burst",
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": (boundary - timedelta(milliseconds=120)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c109-burst",
                        "segment_id": "segment-a",
                        "is_playing": True,
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": boundary.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c109-burst",
                        "segment_id": "segment-b",
                        "is_playing": True,
                        "c108_boundary_crossing_index": 1,
                        "c108_boundary_transaction_id": "1:segment-a:segment-b",
                        "c108_transition_kind": "subtitle_to_subtitle",
                    },
                    {
                        "event": "playhead_time_widget_placement_sample",
                        "timestamp": (boundary + timedelta(milliseconds=40)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c109-burst",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": (boundary + timedelta(milliseconds=50)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c109-burst",
                    },
                    {
                        "event": "playback_performance_sample",
                        "timestamp": (boundary + timedelta(milliseconds=60)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c109-burst",
                        "is_playing": True,
                        "process_cpu_percent": 44.0,
                        "dropped_video_frames": 0,
                    },
                    {
                        "event": "timeline_playback_tick_coalescing_budget",
                        "timestamp": (boundary + timedelta(milliseconds=70)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c109-burst",
                        "timeline_playback_tick_skip_count": 8,
                    },
                    {
                        "event": "swiftui_playback_publish_budget",
                        "timestamp": (boundary + timedelta(milliseconds=80)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c109-burst",
                        "swiftui_publish_event_count": 0,
                        "playback_position_publish_count": 7,
                        "is_c109_playback_position_coalescing_active": True,
                        "c109_playback_position_publish_interval_ms": 66.6667,
                        "c109_playback_position_publish_coalesced_count": 1,
                        "c109_boundary_position_publish_coalesced_count": 1,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c108-evidence",
                "--require-c109-evidence",
                "--max-frame-drop-count",
                "0",
                "--max-c109-boundary-playback-position-publish-count",
                "2",
                "--max-c109-boundary-tick-skip-burst",
                "4",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn('"frame_drop_count": 0', result.stdout)
        self.assertIn('"c108_boundary_nearby_ratios":', result.stdout)
        self.assertIn(
            "C109 boundary reducer playback_position_publish_count burst too high "
            "value=7.0 max=2.0",
            result.stdout,
        )
        self.assertIn(
            "C109 boundary reducer tick-skip burst too high value=8.0 max=4.0",
            result.stdout,
        )

    def test_boundary_stress_gate_passes_with_bounded_existing_c108_c109_c112_fields(self) -> None:
        start = datetime.now(timezone.utc)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                self.boundary_stress_records(
                    start,
                    session_id="session-boundary-stress-pass",
                    tick_skip=18,
                    publish_count=3,
                    cpu_percent=64.0,
                ),
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-frame-drop-evidence",
                "--max-frame-drop-count",
                "0",
                "--require-boundary-stress-gate",
                "--max-boundary-stress-tick-skip-burst",
                "40",
                "--max-boundary-stress-playback-position-publish-count",
                "3",
                "--max-boundary-stress-cpu-p95",
                "80",
            )

        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        payload = self.parse_summary(result.stdout)
        self.assertEqual(payload["frame_drop_count"], 0)
        self.assertEqual(payload["boundary_stress_boundary_count"], 1)
        self.assertEqual(payload["boundary_stress_tick_skip_burst_max"], 18.0)
        self.assertEqual(
            payload["boundary_stress_playback_position_publish_count_max"],
            3.0,
        )
        self.assertEqual(payload["boundary_stress_cpu_p95_percent"], 64.0)

    def test_boundary_stress_gate_rejects_no_drop_boundary_bursts_and_cpu(self) -> None:
        start = datetime.now(timezone.utc)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                self.boundary_stress_records(
                    start,
                    session_id="session-boundary-stress-fail",
                    tick_skip=91,
                    publish_count=7,
                    cpu_percent=92.0,
                    expected_tick_skip=True,
                ),
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-frame-drop-evidence",
                "--max-frame-drop-count",
                "0",
                "--max-c109-boundary-tick-skip-burst",
                "40",
                "--max-c112-boundary-tick-skip-burst",
                "40",
                "--require-boundary-stress-gate",
                "--max-boundary-stress-tick-skip-burst",
                "40",
                "--max-boundary-stress-playback-position-publish-count",
                "3",
                "--max-boundary-stress-cpu-p95",
                "80",
            )

        self.assertEqual(result.returncode, 5)
        payload = self.parse_summary(result.stdout)
        self.assertEqual(payload["frame_drop_count"], 0)
        self.assertEqual(payload["dropped_video_frames_total"], 0.0)
        self.assertEqual(payload["boundary_stress_tick_skip_burst_max"], 91.0)
        self.assertEqual(
            payload["boundary_stress_playback_position_publish_count_max"],
            7.0,
        )
        self.assertEqual(payload["boundary_stress_cpu_p95_percent"], 92.0)
        self.assertIn(
            "boundary-stress tick-skip burst too high value=91.0 max=40.0",
            result.stdout,
        )
        self.assertIn(
            "boundary-stress playback_position_publish_count burst too high "
            "value=7.0 max=3.0",
            result.stdout,
        )
        self.assertIn(
            "boundary-stress CPU p95 too high value=92.0 max=80.0",
            result.stdout,
        )
        self.assertNotIn("frame_drop_count too high", result.stdout)
        self.assertNotIn("C109 boundary reducer tick-skip burst too high", result.stdout)
        self.assertNotIn("C112 boundary tick-skip burst too high", result.stdout)

    def test_active_subtitle_projection_reuse_gate_rejects_low_reuse(self) -> None:
        start = datetime.now(timezone.utc)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": start.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-projection-reuse",
                    },
                    {
                        "event": "swiftui_playback_publish_budget",
                        "timestamp": (start + timedelta(seconds=1)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-projection-reuse",
                        "swiftui_publish_event_count": 0,
                        "active_subtitle_projection_reuse_count": 9,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--min-active-subtitle-projection-reuse-count",
                "10",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn('"active_subtitle_projection_reuse_count": 9', result.stdout)
        self.assertIn(
            "active_subtitle_projection_reuse_count too low value=9 min=10",
            result.stdout,
        )

    def test_c110_localized_boundary_visual_transaction_gate_passes(self) -> None:
        start = datetime.now(timezone.utc)
        boundary = start + timedelta(seconds=1)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": start.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c110-pass",
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": (boundary - timedelta(milliseconds=120)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c110-pass",
                        "segment_id": "segment-a",
                        "is_playing": True,
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": boundary.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c110-pass",
                        "segment_id": "segment-b",
                        "is_playing": True,
                        "c108_boundary_crossing_index": 1,
                        "c108_boundary_transaction_id": "1:segment-a:segment-b",
                        "c108_transition_kind": "subtitle_to_subtitle",
                    },
                    {
                        "event": "playhead_time_widget_placement_sample",
                        "timestamp": (boundary + timedelta(milliseconds=35)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c110-pass",
                    },
                    {
                        "event": "timeline_boundary_visual_transaction_sample",
                        "timestamp": (boundary + timedelta(milliseconds=45)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c110-pass",
                        "is_c110_localized_boundary_visual_transaction_active": True,
                        "c110_boundary_visual_transaction_id": "1:segment-a:segment-b",
                        "c110_boundary_visual_transaction_kind": "active_highlight",
                        "c110_boundary_visual_transaction_cell_update_count": 2,
                        "c110_active_highlight_localized_update_count": 2,
                        "c110_active_highlight_previous_subtitle_id": "segment-a",
                        "c110_active_highlight_next_subtitle_id": "segment-b",
                        "c110_video_state_whole_surface_invalidation_count": 0,
                        "is_c111_playback_visual_active_subtitle_publish_suppressed": True,
                        "c111_root_active_subtitle_publish_count": 0,
                        "c111_root_active_subtitle_publish_suppressed_count": 1,
                        "c111_visual_transaction_bus_publish_count": 1,
                        "c111_snap_state": "on",
                        "c111_snap_tick_budget_ms": 7.5,
                        "c111_boundary_near_visual_transaction_count": 1,
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": (boundary + timedelta(milliseconds=50)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c110-pass",
                    },
                    {
                        "event": "playback_performance_sample",
                        "timestamp": (boundary + timedelta(milliseconds=60)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c110-pass",
                        "is_playing": True,
                        "process_cpu_percent": 44.0,
                        "dropped_video_frames": 0,
                    },
                    {
                        "event": "timeline_playback_tick_coalescing_budget",
                        "timestamp": (boundary + timedelta(milliseconds=70)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c110-pass",
                        "timeline_playback_tick_skip_count": 3,
                    },
                    {
                        "event": "swiftui_playback_publish_budget",
                        "timestamp": (boundary + timedelta(milliseconds=80)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c110-pass",
                        "swiftui_publish_event_count": 0,
                        "playback_position_publish_count": 2,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c110-evidence",
                "--max-c110-boundary-whole-surface-invalidation-count",
                "0",
                "--max-c110-boundary-localized-cell-update-count",
                "2",
                "--require-c111-evidence",
                "--min-c111-boundary-near-visual-transaction-ratio",
                "0.6",
                "--max-c111-boundary-root-active-subtitle-publish-count",
                "0",
                "--max-c111-localized-playback-bus-event-count",
                "1",
                "--max-c111-snap-tick-budget-ms",
                "8",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        payload = self.parse_summary(result.stdout)
        self.assertEqual(payload["c110_localized_boundary_visual_transaction_record_count"], 1)
        self.assertEqual(payload["c110_localized_boundary_visual_transaction_active_record_count"], 1)
        self.assertEqual(payload["c110_boundary_visual_transaction_kind_counts"]["active_highlight"], 1)
        self.assertEqual(payload["c110_active_highlight_previous_next_cell_identity_record_count"], 1)
        self.assertEqual(payload["c110_active_highlight_localized_update_count_sum"], 2)
        self.assertEqual(payload["c110_boundary_localized_visual_transaction_nearby_count"], 1)
        self.assertEqual(payload["c110_boundary_localized_visual_transaction_nearby_ratio"], 1.0)
        self.assertEqual(payload["c110_boundary_active_highlight_localized_update_count_max"], 2.0)
        self.assertEqual(payload["c110_boundary_localized_cell_update_count_max"], 2.0)
        self.assertEqual(payload["c110_boundary_whole_surface_video_state_invalidation_count_max"], 0.0)
        self.assertEqual(payload["c111_root_active_subtitle_suppression_record_count"], 1)
        self.assertEqual(payload["c111_root_active_subtitle_suppression_active_record_count"], 1)
        self.assertEqual(payload["c111_root_active_subtitle_publish_count_sum"], 0)
        self.assertEqual(payload["c111_root_active_subtitle_publish_suppressed_count_sum"], 1)
        self.assertEqual(payload["c111_visual_transaction_bus_publish_count_sum"], 1)
        self.assertEqual(payload["c111_localized_playback_bus_event_count_sum"], 1)
        self.assertEqual(payload["c111_snap_state_counts"]["on"], 1)
        self.assertEqual(payload["c111_snap_tick_budget_ms_max"], 7.5)
        self.assertEqual(payload["c111_snap_on_tick_budget_ms_max"], 7.5)
        self.assertEqual(payload["c111_boundary_near_visual_transaction_count_sum"], 1)
        self.assertEqual(payload["c111_boundary_snap_cpu_cause_nearby_count"], 1)
        self.assertEqual(payload["c111_boundary_snap_cpu_cause_nearby_ratio"], 1.0)
        self.assertEqual(payload["c111_boundary_root_active_subtitle_publish_count_max"], 0.0)
        self.assertEqual(payload["c111_boundary_root_active_subtitle_publish_suppressed_count_max"], 1.0)
        self.assertEqual(payload["c111_boundary_visual_transaction_bus_publish_count_max"], 1.0)
        self.assertEqual(payload["c111_boundary_localized_playback_bus_event_count_max"], 1.0)
        self.assertEqual(payload["c111_boundary_snap_tick_budget_ms_max"], 7.5)
        self.assertEqual(payload["c111_boundary_near_visual_transaction_count_nearby_max"], 1.0)

    def test_c111_gate_rejects_root_bus_and_tick_over_budget(self) -> None:
        start = datetime.now(timezone.utc)
        boundary = start + timedelta(seconds=1)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": start.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c111-over-budget",
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": (boundary - timedelta(milliseconds=120)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c111-over-budget",
                        "segment_id": "segment-a",
                        "is_playing": True,
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": boundary.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c111-over-budget",
                        "segment_id": "segment-b",
                        "is_playing": True,
                        "c108_boundary_crossing_index": 1,
                        "c108_boundary_transaction_id": "1:segment-a:segment-b",
                    },
                    {
                        "event": "playhead_time_widget_placement_sample",
                        "timestamp": (boundary + timedelta(milliseconds=35)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c111-over-budget",
                    },
                    {
                        "event": "timeline_boundary_visual_transaction_sample",
                        "timestamp": (boundary + timedelta(milliseconds=45)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c111-over-budget",
                        "is_c111_playback_visual_active_subtitle_publish_suppressed": True,
                        "c111_root_active_subtitle_publish_count": 2,
                        "c111_root_active_subtitle_publish_suppressed_count": 1,
                        "c111_visual_transaction_bus_publish_count": 3,
                        "c111_snap_state": "on",
                        "c111_snap_tick_budget_ms": 12,
                        "c111_boundary_near_visual_transaction_count": 1,
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": (boundary + timedelta(milliseconds=50)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c111-over-budget",
                    },
                    {
                        "event": "playback_performance_sample",
                        "timestamp": (boundary + timedelta(milliseconds=60)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c111-over-budget",
                        "is_playing": True,
                        "process_cpu_percent": 44.0,
                        "dropped_video_frames": 0,
                    },
                    {
                        "event": "timeline_playback_tick_coalescing_budget",
                        "timestamp": (boundary + timedelta(milliseconds=70)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c111-over-budget",
                        "timeline_playback_tick_skip_count": 3,
                    },
                    {
                        "event": "swiftui_playback_publish_budget",
                        "timestamp": (boundary + timedelta(milliseconds=80)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c111-over-budget",
                        "swiftui_publish_event_count": 0,
                        "playback_position_publish_count": 2,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c111-evidence",
                "--max-c111-boundary-root-active-subtitle-publish-count",
                "0",
                "--max-c111-localized-playback-bus-event-count",
                "2",
                "--max-c111-snap-tick-budget-ms",
                "8",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "C111 boundary root active-subtitle publish count too high value=2.0 max=0.0",
            result.stdout,
        )
        self.assertIn(
            "C111 localized playback bus event count too high value=3.0 max=2.0",
            result.stdout,
        )
        self.assertIn(
            "C111 snap-on/off tick budget too high value=12.0 max=8.0",
            result.stdout,
        )

    def test_c110_gate_rejects_missing_localized_visual_transaction_fields(self) -> None:
        start = datetime.now(timezone.utc)
        boundary = start + timedelta(seconds=1)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": start.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c110-missing",
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": (boundary - timedelta(milliseconds=120)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c110-missing",
                        "segment_id": "segment-a",
                        "is_playing": True,
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": boundary.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c110-missing",
                        "segment_id": "segment-b",
                        "is_playing": True,
                        "c108_boundary_crossing_index": 1,
                        "c108_boundary_transaction_id": "1:segment-a:segment-b",
                    },
                    {
                        "event": "playhead_time_widget_placement_sample",
                        "timestamp": (boundary + timedelta(milliseconds=35)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c110-missing",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": (boundary + timedelta(milliseconds=50)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c110-missing",
                    },
                    {
                        "event": "playback_performance_sample",
                        "timestamp": (boundary + timedelta(milliseconds=60)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c110-missing",
                        "is_playing": True,
                        "process_cpu_percent": 44.0,
                        "dropped_video_frames": 0,
                    },
                    {
                        "event": "timeline_playback_tick_coalescing_budget",
                        "timestamp": (boundary + timedelta(milliseconds=70)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c110-missing",
                        "timeline_playback_tick_skip_count": 3,
                    },
                    {
                        "event": "swiftui_playback_publish_budget",
                        "timestamp": (boundary + timedelta(milliseconds=80)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c110-missing",
                        "swiftui_publish_event_count": 0,
                        "playback_position_publish_count": 2,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c110-evidence",
                "--max-c110-boundary-whole-surface-invalidation-count",
                "0",
                "--max-c110-boundary-localized-cell-update-count",
                "2",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing C110 localized boundary visual transaction evidence", result.stdout)
        self.assertIn(
            "missing C110 evidence field is_c110_localized_boundary_visual_transaction_active",
            result.stdout,
        )
        self.assertIn(
            "missing C110 boundary-adjacent localized visual transaction evidence",
            result.stdout,
        )
        self.assertIn(
            "missing C110 boundary whole-surface videoState invalidation evidence for threshold",
            result.stdout,
        )

    def test_c110_gate_rejects_whole_surface_invalidation_and_cell_fanout(self) -> None:
        start = datetime.now(timezone.utc)
        boundary = start + timedelta(seconds=1)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": start.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c110-fanout",
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": (boundary - timedelta(milliseconds=120)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c110-fanout",
                        "segment_id": "segment-a",
                        "is_playing": True,
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": boundary.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c110-fanout",
                        "segment_id": "segment-b",
                        "is_playing": True,
                        "c108_boundary_crossing_index": 1,
                        "c108_boundary_transaction_id": "1:segment-a:segment-b",
                    },
                    {
                        "event": "playhead_time_widget_placement_sample",
                        "timestamp": (boundary + timedelta(milliseconds=35)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c110-fanout",
                    },
                    {
                        "event": "timeline_boundary_visual_transaction_sample",
                        "timestamp": (boundary + timedelta(milliseconds=45)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c110-fanout",
                        "is_c110_localized_boundary_visual_transaction_active": True,
                        "c110_boundary_visual_transaction_id": "1:segment-a:segment-b",
                        "c110_boundary_visual_transaction_kind": "active_highlight",
                        "c110_boundary_visual_transaction_cell_update_count": 5,
                        "c110_active_highlight_localized_update_count": 5,
                        "c110_active_highlight_previous_subtitle_id": "segment-a",
                        "c110_active_highlight_next_subtitle_id": "segment-b",
                        "c110_video_state_whole_surface_invalidation_count": 1,
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": (boundary + timedelta(milliseconds=50)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c110-fanout",
                    },
                    {
                        "event": "playback_performance_sample",
                        "timestamp": (boundary + timedelta(milliseconds=60)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c110-fanout",
                        "is_playing": True,
                        "process_cpu_percent": 44.0,
                        "dropped_video_frames": 0,
                    },
                    {
                        "event": "timeline_playback_tick_coalescing_budget",
                        "timestamp": (boundary + timedelta(milliseconds=70)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c110-fanout",
                        "timeline_playback_tick_skip_count": 3,
                    },
                    {
                        "event": "swiftui_playback_publish_budget",
                        "timestamp": (boundary + timedelta(milliseconds=80)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c110-fanout",
                        "swiftui_publish_event_count": 0,
                        "playback_position_publish_count": 2,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c110-evidence",
                "--max-c110-boundary-whole-surface-invalidation-count",
                "0",
                "--max-c110-boundary-localized-cell-update-count",
                "2",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "C110 boundary whole-surface videoState invalidation count too high "
            "value=1.0 max=0.0",
            result.stdout,
        )
        self.assertIn(
            "C110 boundary localized cell update count too high value=5.0 max=2.0",
            result.stdout,
        )

    def test_c111_gate_rejects_missing_root_publish_suppression_fields(self) -> None:
        start = datetime.now(timezone.utc)
        boundary = start + timedelta(seconds=1)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": start.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c111-missing",
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": (boundary - timedelta(milliseconds=120)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c111-missing",
                        "segment_id": "segment-a",
                        "is_playing": True,
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": boundary.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c111-missing",
                        "segment_id": "segment-b",
                        "is_playing": True,
                        "c108_boundary_crossing_index": 1,
                        "c108_boundary_transaction_id": "1:segment-a:segment-b",
                    },
                    {
                        "event": "playhead_time_widget_placement_sample",
                        "timestamp": (boundary + timedelta(milliseconds=35)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c111-missing",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": (boundary + timedelta(milliseconds=50)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c111-missing",
                    },
                    {
                        "event": "playback_performance_sample",
                        "timestamp": (boundary + timedelta(milliseconds=60)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c111-missing",
                        "is_playing": True,
                        "process_cpu_percent": 44.0,
                        "dropped_video_frames": 0,
                    },
                    {
                        "event": "timeline_playback_tick_coalescing_budget",
                        "timestamp": (boundary + timedelta(milliseconds=70)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c111-missing",
                        "timeline_playback_tick_skip_count": 3,
                    },
                    {
                        "event": "swiftui_playback_publish_budget",
                        "timestamp": (boundary + timedelta(milliseconds=80)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c111-missing",
                        "swiftui_publish_event_count": 0,
                        "playback_position_publish_count": 2,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c111-evidence",
                "--max-c111-boundary-root-active-subtitle-publish-count",
                "0",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing C111 root active-subtitle suppression evidence", result.stdout)
        self.assertIn(
            "missing C111 evidence field is_c111_playback_visual_active_subtitle_publish_suppressed",
            result.stdout,
        )
        self.assertIn(
            "missing C111 boundary root active-subtitle publish evidence for threshold",
            result.stdout,
        )

    def test_c111_gate_rejects_root_publish_or_missing_bus(self) -> None:
        start = datetime.now(timezone.utc)
        boundary = start + timedelta(seconds=1)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": start.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c111-root-publish",
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": (boundary - timedelta(milliseconds=120)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c111-root-publish",
                        "segment_id": "segment-a",
                        "is_playing": True,
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": boundary.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c111-root-publish",
                        "segment_id": "segment-b",
                        "is_playing": True,
                        "c108_boundary_crossing_index": 1,
                        "c108_boundary_transaction_id": "1:segment-a:segment-b",
                        "is_c111_playback_visual_active_subtitle_publish_suppressed": False,
                        "c111_root_active_subtitle_publish_count": 1,
                        "c111_root_active_subtitle_publish_suppressed_count": 0,
                        "c111_visual_transaction_bus_publish_count": 0,
                    },
                    {
                        "event": "playhead_time_widget_placement_sample",
                        "timestamp": (boundary + timedelta(milliseconds=35)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c111-root-publish",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": (boundary + timedelta(milliseconds=50)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c111-root-publish",
                    },
                    {
                        "event": "playback_performance_sample",
                        "timestamp": (boundary + timedelta(milliseconds=60)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c111-root-publish",
                        "is_playing": True,
                        "process_cpu_percent": 44.0,
                        "dropped_video_frames": 0,
                    },
                    {
                        "event": "timeline_playback_tick_coalescing_budget",
                        "timestamp": (boundary + timedelta(milliseconds=70)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c111-root-publish",
                        "timeline_playback_tick_skip_count": 3,
                    },
                    {
                        "event": "swiftui_playback_publish_budget",
                        "timestamp": (boundary + timedelta(milliseconds=80)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c111-root-publish",
                        "swiftui_publish_event_count": 0,
                        "playback_position_publish_count": 2,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c111-evidence",
                "--max-c111-boundary-root-active-subtitle-publish-count",
                "0",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("C111 active-subtitle root publish suppression never active", result.stdout)
        self.assertIn("C111 suppressed root publish count never increments", result.stdout)
        self.assertIn("C111 visual transaction bus publish count never increments", result.stdout)
        self.assertIn(
            "C111 boundary root active-subtitle publish count too high value=1.0 max=0.0",
            result.stdout,
        )

    def test_c112_owner_selection_summary_accepts_compact_evidence(self) -> None:
        start = datetime.now(timezone.utc)
        boundary = start + timedelta(seconds=1)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": start.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c112-owner",
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": (boundary - timedelta(milliseconds=120)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c112-owner",
                        "segment_id": "segment-a",
                        "is_playing": True,
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": boundary.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c112-owner",
                        "segment_id": "segment-b",
                        "is_playing": True,
                        "c108_boundary_crossing_index": 1,
                        "c108_boundary_transaction_id": "1:segment-a:segment-b",
                        "c111_visual_transaction_bus_publish_count": 1,
                    },
                    {
                        "event": "playhead_time_widget_placement_sample",
                        "timestamp": (boundary + timedelta(milliseconds=20)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c112-owner",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": (boundary + timedelta(milliseconds=30)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c112-owner",
                        "visible_subtitle_render_node_count": 14,
                    },
                    {
                        "event": "playback_performance_sample",
                        "timestamp": (boundary + timedelta(milliseconds=40)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c112-owner",
                        "is_playing": True,
                        "process_cpu_percent": 44.0,
                        "dropped_video_frames": 0,
                    },
                    {
                        "event": "timeline_playback_tick_coalescing_budget",
                        "timestamp": (boundary + timedelta(milliseconds=50)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c112-owner",
                        "timeline_playback_tick_skip_count": 37,
                        "is_c112_tick_scheduler_evidence_active": True,
                        "is_c112_display_tick_skip_expected_by_pixel_threshold": False,
                        "c112_display_link_tick_rate_hz": 60.0,
                        "c112_visual_publish_rate_hz": 23.0,
                        "c112_target_visual_publish_rate_hz": 30.0,
                        "c112_observed_tick_skip_ratio": 0.62,
                        "c112_expected_tick_skip_ratio": 0.50,
                        "c112_publish_delta_target_ms": 33.3,
                    },
                    {
                        "event": "swiftui_playback_publish_budget",
                        "timestamp": (boundary + timedelta(milliseconds=60)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c112-owner",
                        "swiftui_publish_event_count": 0,
                        "playback_position_publish_count": 2,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c112-evidence",
                "--max-c112-boundary-tick-skip-burst",
                "40",
                "--max-c112-boundary-overlay-fanout-count",
                "2",
            )

        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        payload = self.parse_summary(result.stdout)
        self.assertEqual(payload["c112_boundary_cpu_owner_selection_record_count"], 1)
        self.assertEqual(
            payload["c112_boundary_cpu_owner_candidate_counts"],
            {"boundary_tick_skip": 1},
        )
        self.assertEqual(payload["c112_boundary_owner_selection_nearby_ratio"], 1.0)
        self.assertEqual(payload["c112_boundary_tick_skip_burst_nearby_max"], 37.0)
        self.assertEqual(payload["c112_boundary_overlay_fanout_nearby_max"], 1.0)
        self.assertEqual(payload["c112_boundary_visible_density_nearby_max"], 14.0)
        self.assertEqual(payload["c112_display_tick_skip_unexpected_count"], 1)

    def test_c112_expected_display_tick_skip_allows_high_burst_count(self) -> None:
        start = datetime.now(timezone.utc)
        boundary = start + timedelta(seconds=1)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": start.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c112-expected-skip",
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": (boundary - timedelta(milliseconds=120)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c112-expected-skip",
                        "segment_id": "segment-a",
                        "is_playing": True,
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": boundary.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c112-expected-skip",
                        "segment_id": "segment-b",
                        "is_playing": True,
                        "c108_boundary_crossing_index": 1,
                        "c108_boundary_transaction_id": "1:segment-a:segment-b",
                    },
                    {
                        "event": "playhead_time_widget_placement_sample",
                        "timestamp": (boundary + timedelta(milliseconds=20)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c112-expected-skip",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": (boundary + timedelta(milliseconds=30)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c112-expected-skip",
                    },
                    {
                        "event": "playback_performance_sample",
                        "timestamp": (boundary + timedelta(milliseconds=40)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c112-expected-skip",
                        "is_playing": True,
                        "process_cpu_percent": 44.0,
                        "dropped_video_frames": 0,
                    },
                    {
                        "event": "timeline_playback_tick_coalescing_budget",
                        "timestamp": (boundary + timedelta(milliseconds=50)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c112-expected-skip",
                        "timeline_playback_tick_skip_count": 91,
                        "timeline_playback_display_tick_skip_count": 91,
                        "timeline_playback_tick_dispatch_count": 29,
                        "timeline_playback_display_tick_dispatch_count": 29,
                        "is_c112_tick_scheduler_evidence_active": True,
                        "is_c112_display_tick_skip_expected_by_pixel_threshold": True,
                        "c112_display_link_tick_rate_hz": 120.0,
                        "c112_visual_publish_rate_hz": 29.0,
                        "c112_target_visual_publish_rate_hz": 30.0,
                        "c112_observed_tick_skip_ratio": 0.758,
                        "c112_expected_tick_skip_ratio": 0.747,
                        "c112_publish_delta_target_ms": 33.0,
                    },
                    {
                        "event": "swiftui_playback_publish_budget",
                        "timestamp": (boundary + timedelta(milliseconds=60)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c112-expected-skip",
                        "swiftui_publish_event_count": 0,
                        "playback_position_publish_count": 2,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c112-evidence",
                "--max-c109-boundary-tick-skip-burst",
                "40",
                "--max-c112-boundary-tick-skip-burst",
                "40",
            )

        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        payload = self.parse_summary(result.stdout)
        self.assertEqual(payload["c112_boundary_tick_skip_burst_nearby_max"], 91.0)
        self.assertTrue(payload["c112_tick_skip_burst_expected_by_pixel_threshold"])
        self.assertEqual(payload["c112_display_tick_skip_unexpected_count"], 0)

    def test_c112_gate_rejects_missing_compact_owner_evidence(self) -> None:
        start = datetime.now(timezone.utc)
        boundary = start + timedelta(seconds=1)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": start.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c112-missing",
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": (boundary - timedelta(milliseconds=120)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c112-missing",
                        "segment_id": "segment-a",
                        "is_playing": True,
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": boundary.isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c112-missing",
                        "segment_id": "segment-b",
                        "is_playing": True,
                        "c108_boundary_crossing_index": 1,
                        "c108_boundary_transaction_id": "1:segment-a:segment-b",
                    },
                    {
                        "event": "playhead_time_widget_placement_sample",
                        "timestamp": (boundary + timedelta(milliseconds=20)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c112-missing",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": (boundary + timedelta(milliseconds=30)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c112-missing",
                    },
                    {
                        "event": "playback_performance_sample",
                        "timestamp": (boundary + timedelta(milliseconds=40)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c112-missing",
                        "is_playing": True,
                        "process_cpu_percent": 44.0,
                        "dropped_video_frames": 0,
                    },
                    {
                        "event": "timeline_playback_tick_coalescing_budget",
                        "timestamp": (boundary + timedelta(milliseconds=50)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c112-missing",
                        "timeline_playback_tick_skip_count": 37,
                    },
                    {
                        "event": "swiftui_playback_publish_budget",
                        "timestamp": (boundary + timedelta(milliseconds=60)).isoformat().replace("+00:00", "Z"),
                        "automation_session_id": "session-c112-missing",
                        "swiftui_publish_event_count": 0,
                        "playback_position_publish_count": 2,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c112-evidence",
                "--max-c112-boundary-tick-skip-burst",
                "40",
                "--max-c112-boundary-overlay-fanout-count",
                "2",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing C112 boundary CPU owner selection evidence", result.stdout)
        self.assertIn(
            "missing C112 evidence field is_c112_tick_scheduler_evidence_active",
            result.stdout,
        )
        self.assertIn("missing C112 boundary-adjacent owner selection evidence", result.stdout)
        self.assertIn("missing C112 boundary overlay fan-out evidence for threshold", result.stdout)

    def test_c113_gate_summarizes_visible_density_primitive_pressure_evidence(self) -> None:
        start = datetime.now(timezone.utc)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                self.c113_boundary_records(start),
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c113-evidence",
                "--c108-boundary-window-ms",
                "1000",
                "--max-c113-boundary-visible-density-count",
                "100",
                "--max-c113-boundary-static-primitive-count",
                "200",
                "--max-c113-boundary-primitive-pressure-score",
                "0.8",
                "--max-c113-boundary-primitive-pressure-violation-count",
                "0",
            )

        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        payload = self.parse_summary(result.stdout)
        self.assertEqual(
            payload["c113_visible_density_primitive_pressure_record_count"],
            1,
        )
        self.assertEqual(
            payload["c113_visible_density_primitive_pressure_active_record_count"],
            1,
        )
        self.assertEqual(
            payload["c113_visible_density_primitive_pressure_owner_candidate_counts"],
            {"static_primitive_pressure": 1},
        )
        self.assertEqual(payload["c113_boundary_primitive_pressure_nearby_ratio"], 1.0)
        self.assertEqual(payload["c113_boundary_visible_density_nearby_max"], 96.0)
        self.assertEqual(payload["c113_boundary_static_primitive_nearby_max"], 192.0)
        self.assertEqual(payload["c113_boundary_dynamic_primitive_nearby_max"], 4.0)
        self.assertEqual(
            payload["c113_boundary_primitive_pressure_score_nearby_max"],
            0.74,
        )
        self.assertEqual(payload["c113_primitive_pressure_violation_count_sum"], 0)

    def test_c113_gate_rejects_missing_visible_density_primitive_pressure_evidence(self) -> None:
        start = datetime.now(timezone.utc)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                self.c113_boundary_records(start, include_c113=False),
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c113-evidence",
                "--c108-boundary-window-ms",
                "1000",
                "--max-c113-boundary-visible-density-count",
                "100",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "missing C113 visible-density primitive-pressure evidence",
            result.stdout,
        )
        self.assertIn(
            "missing C113 evidence field is_c113_visible_density_primitive_pressure_evidence_active",
            result.stdout,
        )
        self.assertIn(
            "missing C113 boundary-adjacent primitive-pressure evidence",
            result.stdout,
        )
        self.assertIn(
            "missing C113 boundary visible-density evidence for threshold",
            result.stdout,
        )

    def test_c113_gate_rejects_primitive_pressure_violation(self) -> None:
        start = datetime.now(timezone.utc)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                self.c113_boundary_records(start, violation_count=2),
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c113-evidence",
                "--c108-boundary-window-ms",
                "1000",
                "--max-c113-boundary-primitive-pressure-violation-count",
                "0",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "C113 primitive-pressure violation count nonzero value=2.0",
            result.stdout,
        )
        self.assertIn(
            "C113 boundary primitive-pressure violation count too high value=2.0 max=0.0",
            result.stdout,
        )

    def test_c114_gate_summarizes_dense_subtitle_track_primitive_reducer_evidence(self) -> None:
        start = datetime.now(timezone.utc)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                self.c114_boundary_records(start),
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c114-evidence",
                "--c108-boundary-window-ms",
                "1000",
                "--max-c114-boundary-reduced-static-primitive-count",
                "160",
                "--max-c114-boundary-reduced-static-primitive-pressure-score",
                "0.5",
                "--max-c114-boundary-primitive-reducer-violation-count",
                "0",
            )

        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        payload = self.parse_summary(result.stdout)
        self.assertEqual(
            payload["c114_dense_subtitle_track_primitive_reducer_record_count"],
            1,
        )
        self.assertEqual(
            payload["c114_dense_subtitle_track_primitive_reducer_active_record_count"],
            1,
        )
        self.assertEqual(
            payload["c114_dense_subtitle_track_primitive_reducer_owner_candidate_counts"],
            {"dense_subtitle_track_primitives_reduced": 1},
        )
        self.assertEqual(payload["c114_boundary_primitive_reducer_nearby_ratio"], 1.0)
        self.assertEqual(
            payload["c114_boundary_interactive_primitive_reduction_nearby_max"],
            24.0,
        )
        self.assertEqual(
            payload["c114_boundary_chrome_primitive_reduction_nearby_max"],
            18.0,
        )
        self.assertEqual(payload["c114_boundary_reduced_static_primitive_nearby_max"], 144.0)
        self.assertEqual(
            payload["c114_boundary_static_primitive_pressure_reduction_nearby_max"],
            144.0,
        )
        self.assertEqual(
            payload["c114_boundary_reduced_static_primitive_pressure_score_nearby_max"],
            0.42,
        )
        self.assertEqual(payload["c114_hit_test_only_primitive_count_max"], 24.0)
        self.assertEqual(payload["c114_input_hit_test_primitive_count_max"], 73.0)
        self.assertEqual(payload["c114_input_hit_test_coverage_count_max"], 96.0)
        self.assertEqual(
            payload["c114_input_hit_test_preservation_violation_count_sum"],
            0,
        )
        self.assertEqual(payload["c137_track_hit_test_overlay_record_count"], 1)
        self.assertEqual(payload["c137_track_hit_test_overlay_active_record_count"], 1)
        self.assertEqual(
            payload["c137_track_hit_test_overlay_owner_candidate_counts"],
            {"track_level_hit_test_overlay": 1},
        )
        self.assertEqual(payload["c137_track_hit_test_overlay_primitive_count_max"], 1.0)
        self.assertEqual(payload["c137_track_hit_test_overlay_target_count_max"], 24.0)
        self.assertEqual(payload["c137_input_hit_test_primitive_reduction_count_max"], 23.0)
        self.assertEqual(payload["c114_primitive_reducer_violation_count_sum"], 0)

    def test_c114_gate_rejects_missing_dense_subtitle_track_primitive_reducer_evidence(self) -> None:
        start = datetime.now(timezone.utc)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                self.c114_boundary_records(start, include_c114=False),
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c114-evidence",
                "--c108-boundary-window-ms",
                "1000",
                "--max-c114-boundary-reduced-static-primitive-count",
                "160",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "missing C114 dense subtitle track primitive reducer evidence",
            result.stdout,
        )
        self.assertIn(
            "missing C114 evidence field is_c114_dense_subtitle_track_primitive_reducer_active",
            result.stdout,
        )
        self.assertIn(
            "missing C114 boundary-adjacent primitive reducer evidence",
            result.stdout,
        )
        self.assertIn(
            "missing C114 boundary reduced static primitive evidence for threshold",
            result.stdout,
        )

    def test_c114_gate_rejects_primitive_reducer_violation(self) -> None:
        start = datetime.now(timezone.utc)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                self.c114_boundary_records(start, violation_count=2),
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c114-evidence",
                "--c108-boundary-window-ms",
                "1000",
                "--max-c114-boundary-primitive-reducer-violation-count",
                "0",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "C114 primitive reducer violation count nonzero value=2.0",
            result.stdout,
        )
        self.assertIn(
            "C114 boundary primitive reducer violation count too high value=2.0 max=0.0",
            result.stdout,
        )

    def test_c114_gate_rejects_input_hit_test_preservation_violation(self) -> None:
        start = datetime.now(timezone.utc)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                self.c114_boundary_records(start, hit_test_violation_count=1),
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c114-evidence",
                "--c108-boundary-window-ms",
                "1000",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "C114 input hit-test preservation violation count nonzero value=1.0",
            result.stdout,
        )

    def test_c114_gate_rejects_zero_reduction_counts(self) -> None:
        start = datetime.now(timezone.utc)
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                self.c114_boundary_records(
                    start,
                    interactive_reduction_count=0,
                    chrome_reduction_count=0,
                    pressure_reduction_count=0,
                ),
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c114-evidence",
                "--c108-boundary-window-ms",
                "1000",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("C114 interactive primitive reduction count never increments", result.stdout)
        self.assertIn("C114 chrome primitive reduction count never increments", result.stdout)
        self.assertIn(
            "C114 static primitive pressure reduction count never increments",
            result.stdout,
        )

    def test_c105_evidence_gate_rejects_inactive_reuse_marker(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-c105-stall",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-c105-stall",
                        "c105_text_measurement_static_block_count": 4,
                        "c105_text_measurement_editing_block_count": 0,
                        "c105_text_measurement_line_count": 6,
                        "c105_text_measurement_character_count": 40,
                        "c105_static_text_equatable_reuse_active": False,
                        "c105_measurement_separated_from_packet_reuse": False,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-c105-evidence",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("C105 static text equatable reuse never active", result.stdout)
        self.assertIn("C105 text measurement never separated from packet reuse", result.stdout)

    def test_playhead_time_widget_placement_failure_rejects_log(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-widget-fail",
                    },
                    {
                        "event": "playhead_time_widget_placement_sample",
                        "timestamp": now,
                        "automation_session_id": "session-widget-fail",
                        "playhead_time_widget_origin_x": 240,
                        "playhead_time_widget_width": 80,
                        "viewport_width": 320,
                        "playhead_x": 220,
                        "playhead_time_widget_placement_side": "right",
                        "playhead_time_widget_out_of_bounds": False,
                        "playhead_time_widget_unexpected_right_side": True,
                        "playhead_time_widget_overlap_when_space_available": False,
                    },
                ],
            )

            result = self.run_script("--latest", str(latest), "--require-fresh")

        self.assertEqual(result.returncode, 5)
        self.assertIn("playhead_time_widget_unexpected_right_side count=1", result.stdout)

    def test_playhead_time_widget_min_width_violation_rejects_log(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-widget-width-fail",
                    },
                    {
                        "event": "playhead_time_widget_placement_sample",
                        "timestamp": now,
                        "automation_session_id": "session-widget-width-fail",
                        "playhead_time_widget_origin_x": 140,
                        "playhead_time_widget_width": 46,
                        "playhead_time_widget_applied_width": 46,
                        "playhead_time_widget_measured_width": 46,
                        "viewport_width": 640,
                        "playhead_x": 220,
                        "playhead_time_widget_placement_side": "left",
                        "playhead_time_widget_out_of_bounds": False,
                        "playhead_time_widget_unexpected_right_side": False,
                        "playhead_time_widget_overlap_when_space_available": False,
                        "playhead_time_widget_min_width_violation": True,
                        "subtitle_preview_widget_min_width_violation": True,
                        "playhead_handle_line_desync_px": 0,
                    },
                ],
            )

            result = self.run_script("--latest", str(latest), "--require-fresh")

        self.assertEqual(result.returncode, 5)
        self.assertIn("playhead_time_widget_min_width_violation count=1", result.stdout)
        self.assertIn("subtitle_preview_widget_min_width_violation count=1", result.stdout)

    def test_playhead_widget_applied_width_below_measured_rejects_log(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-widget-clipped-fail",
                    },
                    {
                        "event": "playhead_time_widget_placement_sample",
                        "timestamp": now,
                        "automation_session_id": "session-widget-clipped-fail",
                        "playhead_time_widget_origin_x": 96,
                        "playhead_time_widget_width": 92,
                        "playhead_time_widget_applied_width": 92,
                        "playhead_time_widget_measured_width": 118,
                        "viewport_width": 640,
                        "playhead_x": 220,
                        "playhead_time_widget_placement_side": "left",
                        "playhead_time_widget_out_of_bounds": False,
                        "playhead_time_widget_unexpected_right_side": False,
                        "playhead_time_widget_overlap_when_space_available": False,
                        "playhead_time_widget_min_width_violation": False,
                        "subtitle_preview_widget_visible": True,
                        "subtitle_preview_widget_measured_width": 260,
                        "subtitle_preview_widget_applied_width": 220,
                        "subtitle_preview_widget_min_width_violation": False,
                        "playhead_handle_line_desync_px": 0,
                    },
                ],
            )

            result = self.run_script("--latest", str(latest), "--require-fresh")

        self.assertEqual(result.returncode, 5)
        self.assertIn("playhead_time_widget_applied_below_measured count=1", result.stdout)
        self.assertIn("subtitle_preview_widget_applied_below_measured count=1", result.stdout)

    def test_playhead_handle_line_desync_rejects_log(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-widget-desync-fail",
                    },
                    {
                        "event": "playhead_time_widget_placement_sample",
                        "timestamp": now,
                        "automation_session_id": "session-widget-desync-fail",
                        "playhead_time_widget_origin_x": 140,
                        "playhead_time_widget_width": 92,
                        "playhead_time_widget_applied_width": 92,
                        "viewport_width": 640,
                        "playhead_x": 220,
                        "playhead_time_widget_placement_side": "left",
                        "playhead_time_widget_out_of_bounds": False,
                        "playhead_time_widget_unexpected_right_side": False,
                        "playhead_time_widget_overlap_when_space_available": False,
                        "playhead_time_widget_min_width_violation": False,
                        "subtitle_preview_widget_min_width_violation": False,
                        "playhead_handle_line_desync_px": 1.2,
                    },
                ],
            )

            result = self.run_script("--latest", str(latest), "--require-fresh")

        self.assertEqual(result.returncode, 5)
        self.assertIn("playhead_handle_line_desync_px max=1.2", result.stdout)

    def test_playhead_raw_placement_transaction_rejects_flying_handle(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-playhead-raw-fail",
                    },
                    {
                        "event": "playhead_time_widget_placement_sample",
                        "timestamp": now,
                        "automation_session_id": "session-playhead-raw-fail",
                        "playhead_time_widget_origin_x": 140,
                        "playhead_time_widget_width": 92,
                        "playhead_time_widget_applied_width": 92,
                        "viewport_width": 640,
                        "playhead_x": 220,
                        "playhead_line_x": 220,
                        "playhead_handle_center_x": 224,
                        "playhead_handle_center_y": 240,
                        "playhead_grip_center_x": 221,
                        "playhead_grip_center_y": 148,
                        "playhead_grip_resting_center_y": 155,
                        "playhead_handle_y_out_of_rail": True,
                        "playhead_grip_detached_while_idle": True,
                        "playhead_time_widget_placement_side": "left",
                        "playhead_time_widget_out_of_bounds": False,
                        "playhead_time_widget_unexpected_right_side": False,
                        "playhead_time_widget_overlap_when_space_available": False,
                        "playhead_time_widget_min_width_violation": False,
                        "subtitle_preview_widget_min_width_violation": False,
                    },
                ],
            )

            result = self.run_script("--latest", str(latest), "--require-fresh")

        self.assertEqual(result.returncode, 5)
        self.assertIn("playhead_handle_line_desync_px max=4", result.stdout)
        self.assertIn("playhead_grip_line_desync_px max=1", result.stdout)
        self.assertIn("playhead_handle_y_out_of_rail count=1", result.stdout)
        self.assertIn("playhead_grip_detached_while_idle count=1", result.stdout)

    def test_playhead_time_widget_placement_summary_accepts_clean_sample(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-widget-ok",
                    },
                    {
                        "event": "playhead_time_widget_placement_sample",
                        "timestamp": now,
                        "automation_session_id": "session-widget-ok",
                        "playhead_time_widget_origin_x": 140,
                        "playhead_time_widget_width": 92,
                        "playhead_time_widget_applied_width": 92,
                        "playhead_time_widget_measured_width": 92,
                        "viewport_width": 320,
                        "playhead_x": 220,
                        "playhead_time_widget_placement_side": "left",
                        "playhead_widget_width_contract": "intrinsic_min_width",
                        "playhead_widget_position_source": "base_visible_playhead",
                        "playhead_live_projection_x": 431,
                        "playhead_live_projection_lead_px": 211,
                        "live_projection_visual_position_suppressed": True,
                        "playhead_time_widget_out_of_bounds": False,
                        "playhead_time_widget_unexpected_right_side": False,
                        "playhead_time_widget_overlap_when_space_available": False,
                        "playhead_time_widget_min_width_violation": False,
                        "subtitle_preview_widget_measured_width": 220,
                        "subtitle_preview_widget_applied_width": 220,
                        "subtitle_preview_widget_min_width_violation": False,
                        "playhead_line_x": 220,
                        "playhead_handle_center_x": 220,
                        "playhead_handle_center_y": 155,
                        "playhead_grip_center_x": 220,
                        "playhead_grip_center_y": 155,
                        "playhead_grip_resting_center_y": 155,
                        "playhead_handle_line_desync_px": 0,
                        "playhead_grip_line_desync_px": 0,
                        "playhead_handle_y_out_of_rail": False,
                        "playhead_grip_detached_while_idle": False,
                    },
                ],
            )

            result = self.run_script("--latest", str(latest), "--require-fresh")

        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn('"playhead_time_widget_placement_sample_count": 1', result.stdout)
        self.assertIn('"left": 1', result.stdout)
        self.assertIn('"intrinsic_min_width": 1', result.stdout)
        self.assertIn('"base_visible_playhead": 1', result.stdout)
        self.assertIn('"playhead_live_projection_visual_position_suppressed_count": 1', result.stdout)
        self.assertIn('"playhead_live_projection_lead_px_max": 211', result.stdout)
        self.assertIn('"playhead_time_widget_out_of_bounds_count": 0', result.stdout)
        self.assertIn('"playhead_time_widget_unexpected_right_side_count": 0', result.stdout)
        self.assertIn('"playhead_time_widget_min_width_violation_count": 0', result.stdout)
        self.assertIn('"playhead_time_widget_applied_below_measured_count": 0', result.stdout)
        self.assertIn('"subtitle_preview_widget_applied_below_measured_count": 0', result.stdout)
        self.assertIn('"playhead_handle_line_desync_px_max": 0.0', result.stdout)
        self.assertIn('"playhead_grip_line_desync_px_max": 0.0', result.stdout)
        self.assertIn('"playhead_handle_y_out_of_rail_count": 0', result.stdout)
        self.assertIn('"playhead_grip_detached_while_idle_count": 0', result.stdout)

    def test_playhead_widget_position_source_contract_requires_visible_source(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-widget-source-missing",
                    },
                    {
                        "event": "playhead_time_widget_placement_sample",
                        "timestamp": now,
                        "automation_session_id": "session-widget-source-missing",
                        "playhead_time_widget_origin_x": 140,
                        "playhead_time_widget_width": 92,
                        "viewport_width": 320,
                        "playhead_x": 220,
                        "playhead_time_widget_placement_side": "left",
                        "playhead_time_widget_out_of_bounds": False,
                        "playhead_time_widget_unexpected_right_side": False,
                        "playhead_time_widget_overlap_when_space_available": False,
                        "playhead_time_widget_min_width_violation": False,
                        "subtitle_preview_widget_min_width_violation": False,
                        "playhead_handle_line_desync_px": 0,
                        "playhead_grip_line_desync_px": 0,
                        "playhead_handle_y_out_of_rail": False,
                        "playhead_grip_detached_while_idle": False,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-playhead-widget-position-source-contract",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing playhead widget visible-position source evidence", result.stdout)

    def test_min_playback_samples_rejects_launch_only_log(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-2",
                        "timeline_render_backend": "swiftui",
                    }
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--min-playback-samples",
                "1",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("playback workload missing samples=0 min=1", result.stdout)

    def test_observer_source_bound_rejects_display_rate_observer(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-3",
                    },
                    {
                        "event": "playback_performance_sample",
                        "timestamp": now,
                        "automation_session_id": "session-3",
                        "is_playing": True,
                        "fps": 30.0,
                        "display_fps": 120,
                        "observer_fps": 120,
                        "process_cpu_percent": 40.0,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--min-playback-samples",
                "1",
                "--require-observer-source-bound",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("observer_fps exceeds source_fps", result.stdout)

    def test_display_observer_decoupling_rejects_display_rate_observer(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-visual-1",
                    },
                    {
                        "event": "playback_performance_sample",
                        "timestamp": now,
                        "automation_session_id": "session-visual-1",
                        "is_playing": True,
                        "source_fps": 30.0,
                        "display_fps": 120,
                        "observer_fps": 120,
                        "process_cpu_percent": 40.0,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--min-playback-samples",
                "1",
                "--require-display-observer-decoupled",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("display/observer cadence not decoupled", result.stdout)

    def test_display_observer_decoupling_allows_120fps_source_media(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-visual-2",
                    },
                    {
                        "event": "playback_performance_sample",
                        "timestamp": now,
                        "automation_session_id": "session-visual-2",
                        "is_playing": True,
                        "source_fps": 120.0,
                        "display_fps": 120,
                        "observer_fps": 120,
                        "process_cpu_percent": 40.0,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--min-playback-samples",
                "1",
                "--require-display-observer-decoupled",
            )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn('"display_observer_decoupled": true', result.stdout)

    def test_cache_rebuild_budget_rejects_rebuild_churn(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-cache-1",
                    },
                    {
                        "event": "playback_performance_sample",
                        "timestamp": now,
                        "automation_session_id": "session-cache-1",
                        "is_playing": True,
                        "source_fps": 30.0,
                        "display_fps": 120,
                        "observer_fps": 30,
                        "process_cpu_percent": 40.0,
                    },
                    {
                        "event": "timeline_static_cache_rebuild",
                        "timestamp": now,
                        "automation_session_id": "session-cache-1",
                        "reason": "playback_tick",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--min-playback-samples",
                "1",
                "--max-cache-rebuild-events",
                "0",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("cache_rebuild_events too high value=1 max=0", result.stdout)

    def test_static_surface_rebuilt_counts_as_cache_rebuild(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-static-cache-1",
                    },
                    {
                        "event": "playback_performance_sample",
                        "timestamp": now,
                        "automation_session_id": "session-static-cache-1",
                        "is_playing": True,
                        "source_fps": 30.0,
                        "display_fps": 120,
                        "observer_fps": 30,
                        "process_cpu_percent": 40.0,
                    },
                    {
                        "event": "subtitle_static_render_surface_rebuilt",
                        "timestamp": now,
                        "automation_session_id": "session-static-cache-1",
                        "dynamic_selection_excluded_from_static_signature": True,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--min-playback-samples",
                "1",
                "--max-cache-rebuild-events",
                "0",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("cache_rebuild_events too high value=1 max=0", result.stdout)

    def test_static_dynamic_render_evidence_is_required_when_requested(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-static-dynamic-1",
                    },
                    {
                        "event": "playback_performance_sample",
                        "timestamp": now,
                        "automation_session_id": "session-static-dynamic-1",
                        "is_playing": True,
                        "source_fps": 30.0,
                        "display_fps": 120,
                        "observer_fps": 30,
                        "process_cpu_percent": 40.0,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--min-playback-samples",
                "1",
                "--require-static-dynamic-render-evidence",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing static/dynamic render separation evidence", result.stdout)

    def test_static_dynamic_render_evidence_rejects_dynamic_state_in_static_signature(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-static-dynamic-2",
                    },
                    {
                        "event": "playback_performance_sample",
                        "timestamp": now,
                        "automation_session_id": "session-static-dynamic-2",
                        "is_playing": True,
                        "source_fps": 30.0,
                        "display_fps": 120,
                        "observer_fps": 30,
                        "process_cpu_percent": 40.0,
                    },
                    {
                        "event": "subtitle_static_render_surface_rebuilt",
                        "timestamp": now,
                        "automation_session_id": "session-static-dynamic-2",
                        "dynamic_selection_excluded_from_static_signature": False,
                        "status": "ok",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--min-playback-samples",
                "1",
                "--require-static-dynamic-render-evidence",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("static/dynamic render separation failed", result.stdout)

    def test_static_dynamic_render_evidence_requires_real_static_render_event(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-static-dynamic-3",
                    },
                    {
                        "event": "playback_performance_sample",
                        "timestamp": now,
                        "automation_session_id": "session-static-dynamic-3",
                        "is_playing": True,
                        "source_fps": 30.0,
                        "display_fps": 120,
                        "observer_fps": 30,
                        "process_cpu_percent": 40.0,
                    },
                    {
                        "event": "unrelated_probe",
                        "timestamp": now,
                        "automation_session_id": "session-static-dynamic-3",
                        "dynamic_selection_excluded_from_static_signature": True,
                        "status": "ok",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--min-playback-samples",
                "1",
                "--require-static-dynamic-render-evidence",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("static/dynamic render separation failed", result.stdout)

    def test_dropped_video_frames_count_as_frame_drop_budget(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-drop-1",
                    },
                    {
                        "event": "playback_performance_sample",
                        "timestamp": now,
                        "automation_session_id": "session-drop-1",
                        "is_playing": True,
                        "source_fps": 30.0,
                        "display_fps": 120,
                        "observer_fps": 30,
                        "process_cpu_percent": 40.0,
                    },
                    {
                        "event": "video_playback_diagnostic",
                        "timestamp": now,
                        "automation_session_id": "session-drop-1",
                        "dropped_video_frames": 2,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--min-playback-samples",
                "1",
                "--require-frame-drop-evidence",
                "--max-frame-drop-count",
                "0",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("frame_drop_count too high value=2 max=0", result.stdout)
        self.assertIn('"dropped_video_frames_total": 2.0', result.stdout)

    def test_frame_drop_evidence_is_required_when_requested(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-drop-2",
                    },
                    {
                        "event": "playback_performance_sample",
                        "timestamp": now,
                        "automation_session_id": "session-drop-2",
                        "is_playing": True,
                        "source_fps": 30.0,
                        "display_fps": 120,
                        "observer_fps": 30,
                        "process_cpu_percent": 40.0,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--min-playback-samples",
                "1",
                "--require-frame-drop-evidence",
                "--max-frame-drop-count",
                "0",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing frame-drop counter evidence", result.stdout)

    def test_swiftui_publish_counter_evidence_is_required_when_requested(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-publish-2",
                    },
                    {
                        "event": "playback_performance_sample",
                        "timestamp": now,
                        "automation_session_id": "session-publish-2",
                        "is_playing": True,
                        "source_fps": 30.0,
                        "display_fps": 120,
                        "observer_fps": 30,
                        "process_cpu_percent": 40.0,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--min-playback-samples",
                "1",
                "--require-swiftui-publish-counter-evidence",
                "--max-swiftui-publish-events",
                "0",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing SwiftUI publish counter evidence", result.stdout)

    def test_playback_cache_rebuild_budget_counts_only_playing_rebuilds(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-cache-2",
                    },
                    {
                        "event": "timeline_frame_x_cache_rebuild",
                        "timestamp": now,
                        "automation_session_id": "session-cache-2",
                        "is_playing": False,
                    },
                    {
                        "event": "playback_performance_sample",
                        "timestamp": now,
                        "automation_session_id": "session-cache-2",
                        "is_playing": True,
                        "source_fps": 30.0,
                        "display_fps": 120,
                        "observer_fps": 30,
                        "process_cpu_percent": 40.0,
                    },
                    {
                        "event": "timeline_frame_x_cache_rebuild",
                        "timestamp": now,
                        "automation_session_id": "session-cache-2",
                        "is_playing": True,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--min-playback-samples",
                "1",
                "--max-playback-cache-rebuild-events",
                "0",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("playback_cache_rebuild_events too high value=1 max=0", result.stdout)
        self.assertIn('"cache_rebuild_event_count": 2', result.stdout)
        self.assertIn('"playback_cache_rebuild_event_count": 1', result.stdout)

    def test_swiftui_publish_budget_rejects_publish_churn(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-publish-1",
                    },
                    {
                        "event": "playback_performance_sample",
                        "timestamp": now,
                        "automation_session_id": "session-publish-1",
                        "is_playing": True,
                        "source_fps": 30.0,
                        "display_fps": 120,
                        "observer_fps": 30,
                        "process_cpu_percent": 40.0,
                    },
                    {
                        "event": "swiftui_playback_publish",
                        "timestamp": now,
                        "automation_session_id": "session-publish-1",
                        "reason": "playback_tick",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--min-playback-samples",
                "1",
                "--max-swiftui-publish-events",
                "0",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("swiftui_publish_events too high value=1 max=0", result.stdout)

    def test_stale_log_and_missing_session_id_fail(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": "2026-06-22T16:21:12.126Z",
                    }
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--max-age-seconds",
                "1",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("session anchor missing automation_session_id", result.stdout)
        self.assertIn("session anchor stale", result.stdout)

    def test_input_session_mismatch_fails(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-4",
                    }
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_touch_trackpad",
                        "timestamp": now,
                        "automation_session_id": "other-session",
                    }
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("input session mismatch", result.stdout)

    def test_touch_latency_summary_and_gates_pass(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-touch",
                    }
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_touch_trackpad",
                        "timestamp": now,
                        "automation_session_id": "session-touch",
                        "coalesced_touch_count": 2,
                        "predicted_touch_count": 1,
                    },
                    {
                        "event": "input_touch_trackpad_latency",
                        "timestamp": now,
                        "automation_session_id": "session-touch",
                        "latency_kind": "first_mode_lock",
                        "touch_down_elapsed_ms": 10,
                    },
                    {
                        "event": "input_touch_trackpad_latency",
                        "timestamp": now,
                        "automation_session_id": "session-touch",
                        "latency_kind": "first_preview_pan_initial",
                        "touch_down_elapsed_ms": 20,
                    },
                    {
                        "event": "input_touch_trackpad_latency",
                        "timestamp": now,
                        "automation_session_id": "session-touch",
                        "latency_kind": "first_preview_pan_changed",
                        "touch_down_elapsed_ms": 24,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
                "--require-touch-latency-evidence",
                "--max-trackpad-first-preview-p95-ms",
                "24",
                "--max-trackpad-first-mode-lock-p95-ms",
                "10",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn('"touch_latency_record_count": 3', result.stdout)
        self.assertIn('"input_touch_trackpad_latency_record_count": 3', result.stdout)
        self.assertIn('"first_mode_lock": 1', result.stdout)
        self.assertIn('"input_touch_trackpad_first_preview_count": 2', result.stdout)
        self.assertIn('"touch_down_to_first_preview_p95_ms": 24.0', result.stdout)
        self.assertIn('"gesture_intent_lock_p95_ms": 10.0', result.stdout)
        self.assertIn('"touch_coalesced_count_sum": 2', result.stdout)
        self.assertIn('"touch_predicted_count_max": 1', result.stdout)

    def test_touch_drag_summary_fields_use_current_input_session(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-drag",
                    }
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_touch_trackpad_drag_summary",
                        "timestamp": now,
                        "automation_session_id": "session-drag",
                        "current_session_marker": True,
                        "touch_down_to_first_preview_ms": 18,
                        "touch_move_to_visual_ms": 9,
                        "touch_visual_callback_gap_max_ms": 14,
                        "touch_sample_rate_hz": 120,
                        "touch_sample_count": 24,
                        "touch_move_event_count": 12,
                        "gesture_intent_lock_ms": 6,
                        "touch_down_to_two_finger_pending_ms": 2,
                        "two_finger_pending_to_first_move_ms": 3,
                        "two_finger_pending_to_mode_lock_ms": 4,
                        "first_move_to_mode_lock_ms": 1,
                        "mode_lock_to_first_preview_ms": 12,
                        "first_move_to_first_preview_ms": 13,
                        "gesture_arbitration_wait_ms": 3,
                        "gesture_classification_window_ms": 1,
                        "visual_callback_after_lock_ms": 12,
                        "first_move_to_pinch_scale_0p5_ms": 20,
                        "first_move_to_pinch_scale_1p0_ms": 60,
                        "first_move_to_pinch_scale_1p5_ms": 100,
                        "first_move_to_pinch_scale_2p0_ms": 150,
                        "two_finger_first_decision": "pending",
                        "two_finger_first_pinch_scale_met": True,
                        "two_finger_first_pinch_distance_met": False,
                        "two_finger_first_pinch_centroid_dominance_met": False,
                        "two_finger_first_pinch_vertical_dominance_met": False,
                        "two_finger_locked_decision": "pinch",
                        "two_finger_locked_pinch_scale_met": True,
                        "two_finger_locked_pinch_distance_met": True,
                        "two_finger_locked_pinch_centroid_dominance_met": True,
                        "two_finger_locked_pinch_vertical_dominance_met": True,
                        "coalesced_touch_total": 4,
                        "predicted_touch_total": 2,
                        "model_commit_count_per_drag": 3,
                        "snap_lookup_count": 1,
                        "snap_candidate_lookup_ms": 0.4,
                        "render_packet_rebuild_count": 2,
                        "swiftui_publish_count_per_drag": 5,
                    }
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
                "--require-touch-drag-summary-detail-fields",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn('"input_touch_trackpad_drag_summary_record_count": 1', result.stdout)
        self.assertIn('"touch_move_to_visual_p95_ms": 9.0', result.stdout)
        self.assertIn('"touch_visual_callback_gap_p95_ms": 14.0', result.stdout)
        self.assertIn('"touch_visual_callback_gap_max_ms": 14.0', result.stdout)
        self.assertIn('"touch_drag_summary_sample_rate_p50_hz": 120.0', result.stdout)
        self.assertIn('"touch_drag_summary_coalesced_touch_total": 4', result.stdout)
        self.assertIn('"touch_drag_summary_predicted_touch_total": 2', result.stdout)
        self.assertIn('"touch_drag_summary_model_commit_total": 3', result.stdout)
        self.assertIn('"touch_drag_summary_snap_lookup_total": 1', result.stdout)
        self.assertIn('"touch_drag_summary_snap_lookup_ms_max": 0.4', result.stdout)
        self.assertIn('"touch_drag_summary_render_rebuild_total": 2', result.stdout)
        self.assertIn('"touch_drag_summary_swiftui_publish_total": 5', result.stdout)
        self.assertIn('"touch_down_to_first_preview_ms": 1', result.stdout)
        self.assertIn('"touch_sample_count": 1', result.stdout)
        self.assertIn('"touch_move_event_count": 1', result.stdout)
        self.assertIn('"touch_visual_callback_gap_max_ms": 1', result.stdout)
        self.assertIn('"gesture_intent_lock_ms": 1', result.stdout)
        self.assertIn('"touch_down_to_two_finger_pending_ms": 2.0', result.stdout)
        self.assertIn('"two_finger_pending_to_first_move_ms": 3.0', result.stdout)
        self.assertIn('"gesture_classification_window_ms": 1.0', result.stdout)
        self.assertIn('"visual_callback_after_lock_ms": 12.0', result.stdout)
        self.assertIn('"first_move_to_pinch_scale_0p5_ms": 20.0', result.stdout)
        self.assertIn('"first_move_to_pinch_scale_1p0_ms": 60.0', result.stdout)
        self.assertIn('"first_move_to_pinch_scale_1p5_ms": 100.0', result.stdout)
        self.assertIn('"first_move_to_pinch_scale_2p0_ms": 150.0', result.stdout)
        self.assertIn('"two_finger_first_decision_counts": {', result.stdout)
        self.assertIn('"pinch_distance_met": 1', result.stdout)
        self.assertIn('"two_finger_locked_decision_counts": {', result.stdout)

    def test_touch_drag_retained_render_packet_evidence_uses_drag_window(self) -> None:
        start = datetime.now(timezone.utc).replace(microsecond=0)

        def timestamp(milliseconds: int) -> str:
            return (start + timedelta(milliseconds=milliseconds)).isoformat().replace(
                "+00:00",
                "Z",
            )

        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": timestamp(0),
                        "automation_session_id": "session-retained-touch",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": timestamp(100),
                        "automation_session_id": "session-retained-touch",
                        "c104_retained_render_window_state": "miss",
                        "c104_retained_render_window_cache_hit": False,
                        "c104_render_packet_stability_key": "outside-before",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": timestamp(220),
                        "automation_session_id": "session-retained-touch",
                        "c104_retained_render_window_state": "hit",
                        "c104_retained_render_window_cache_hit": True,
                        "c104_render_packet_stability_key": "drag-stable",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": timestamp(320),
                        "automation_session_id": "session-retained-touch",
                        "c104_retained_render_window_state": "hit",
                        "c104_retained_render_window_cache_hit": True,
                        "c104_render_packet_stability_key": "drag-stable",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": timestamp(460),
                        "automation_session_id": "session-retained-touch",
                        "c104_retained_render_window_state": "miss",
                        "c104_retained_render_window_cache_hit": False,
                        "c104_render_packet_stability_key": "outside-after",
                    },
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_touch_trackpad_drag_summary",
                        "timestamp": timestamp(400),
                        "automation_session_id": "session-retained-touch",
                        "current_session_marker": True,
                        "input_kind": "touch",
                        "touch_down_elapsed_ms": 250,
                        "touch_down_to_first_preview_ms": 18,
                        "touch_move_to_visual_ms": 9,
                        "touch_sample_rate_hz": 120,
                        "touch_sample_count": 24,
                        "touch_move_event_count": 12,
                        "gesture_intent_lock_ms": 6,
                        "coalesced_touch_total": 4,
                        "predicted_touch_total": 2,
                        "model_commit_count_per_drag": 1,
                        "snap_lookup_count": 0,
                        "snap_candidate_lookup_ms": 0,
                        "render_packet_rebuild_count": 0,
                        "swiftui_publish_count_per_drag": 1,
                    }
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
                "--require-touch-drag-summary-detail-fields",
                "--require-touch-drag-retained-render-packet-evidence",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        summary = self.parse_summary(result.stdout)
        self.assertEqual(summary["touch_drag_summary_window_count"], 1)
        self.assertEqual(summary["touch_drag_render_packet_sample_count"], 2)
        self.assertEqual(summary["touch_drag_retained_render_window_state_counts"], {"hit": 2})
        self.assertEqual(summary["touch_drag_retained_render_cache_hit_count"], 2)
        self.assertEqual(summary["touch_drag_retained_render_cache_miss_count"], 0)
        self.assertEqual(summary["touch_drag_render_packet_stability_key_unique_count"], 1)

    def test_touch_drag_retained_leaf_without_swiftui_publish_is_retention_proof(self) -> None:
        start = datetime.now(timezone.utc).replace(microsecond=0)

        def timestamp(milliseconds: int) -> str:
            return (start + timedelta(milliseconds=milliseconds)).isoformat().replace(
                "+00:00",
                "Z",
            )

        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": timestamp(0),
                        "automation_session_id": "session-retained-leaf",
                    }
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_touch_trackpad_latency",
                        "timestamp": timestamp(100),
                        "automation_session_id": "session-retained-leaf",
                        "latency_kind": "first_preview_pan_changed",
                        "touch_down_elapsed_ms": 5,
                        "touch_window_kind": "trackpad_pan",
                        "is_playing": False,
                    },
                    {
                        "event": "input_touch_trackpad_drag_summary",
                        "timestamp": timestamp(150),
                        "automation_session_id": "session-retained-leaf",
                        "current_session_marker": True,
                        "input_kind": "touch",
                        "touch_down_elapsed_ms": 100,
                        "touch_move_to_visual_ms": 2,
                        "touch_window_kind": "trackpad_pan",
                        "is_playing": False,
                        "swiftui_publish_count_per_drag": 0,
                        "visual_callback_count_per_drag": 4,
                        "touch_indicator_layer_update_count_per_drag": 4,
                        "touch_indicator_layer_update_source": "trackpad_touch_indicator_calayer",
                    },
                    {
                        "event": "input_touch_trackpad_latency",
                        "timestamp": timestamp(300),
                        "automation_session_id": "session-retained-leaf",
                        "latency_kind": "first_preview_pinch_changed",
                        "touch_down_elapsed_ms": 6,
                        "touch_window_kind": "pinch",
                        "is_playing": True,
                    },
                    {
                        "event": "input_touch_trackpad_drag_summary",
                        "timestamp": timestamp(350),
                        "automation_session_id": "session-retained-leaf",
                        "current_session_marker": True,
                        "input_kind": "multi_touch",
                        "touch_down_elapsed_ms": 120,
                        "touch_move_to_visual_ms": 3,
                        "touch_window_kind": "pinch",
                        "is_playing": True,
                        "swiftui_publish_count_per_drag": 0,
                        "visual_callback_count_per_drag": 5,
                        "touch_indicator_layer_update_count_per_drag": 5,
                        "touch_indicator_layer_update_source": "trackpad_touch_indicator_calayer",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
                "--require-touch-drag-retained-render-packet-evidence",
                "--require-touch-window-playback-state-split",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        summary = self.parse_summary(result.stdout)
        self.assertEqual(summary["touch_drag_retained_leaf_no_publish_count"], 2)
        self.assertEqual(
            summary["touch_window_retained_leaf_no_publish_counts_by_kind_and_playback_state"],
            {"pinch|playing": 1, "trackpad_pan|stopped": 1},
        )

    def test_touch_drag_retained_layout_cache_hit_is_retention_proof(self) -> None:
        start = datetime.now(timezone.utc).replace(microsecond=0)

        def timestamp(milliseconds: int) -> str:
            return (start + timedelta(milliseconds=milliseconds)).isoformat().replace(
                "+00:00",
                "Z",
            )

        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": timestamp(0),
                        "automation_session_id": "session-retained-layout",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": timestamp(220),
                        "automation_session_id": "session-retained-layout",
                        "c104_retained_render_window_state": "disabled",
                        "c104_retained_render_window_cache_hit": False,
                        "is_c132_retained_visible_window_layout_cache_active": True,
                        "c132_retained_visible_window_layout_cache_hit": False,
                        "c132_retained_visible_window_layout_cache_hit_count": 3,
                    },
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_touch_trackpad_drag_summary",
                        "timestamp": timestamp(400),
                        "automation_session_id": "session-retained-layout",
                        "current_session_marker": True,
                        "input_kind": "touch",
                        "touch_down_elapsed_ms": 250,
                    }
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
                "--require-touch-drag-retained-render-packet-evidence",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        summary = self.parse_summary(result.stdout)
        self.assertEqual(summary["touch_drag_retained_layout_cache_hit_count"], 1)

    def test_touch_drag_summary_detail_field_gate_rejects_incomplete_summary(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-drag-details",
                    }
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_touch_trackpad_drag_summary",
                        "timestamp": now,
                        "automation_session_id": "session-drag-details",
                        "current_session_marker": True,
                        "touch_down_elapsed_ms": 250,
                    }
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
                "--require-touch-drag-summary-detail-fields",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing touch drag summary detail field touch_down_to_first_preview_ms", result.stdout)
        self.assertIn("missing touch drag summary detail field touch_move_to_visual_ms", result.stdout)
        self.assertIn("missing touch drag summary detail field model_commit_count_per_drag", result.stdout)
        self.assertIn("missing touch drag summary detail field swiftui_publish_count_per_drag", result.stdout)

    def test_touch_trackpad_surface_state_reports_disabled_missing_physical_slice(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-surface-disabled",
                    }
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_touch_trackpad_surface_state",
                        "timestamp": now,
                        "automation_session_id": "session-surface-disabled",
                        "surface_state": "hit_testing_disabled",
                        "disable_reason": "popup_presented",
                        "allows_hit_testing": False,
                        "allows_two_finger_slice": True,
                        "preserves_keyboard": False,
                    }
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
                "--require-xcui-trackpad-two-finger-slice-proof",
            )

        self.assertEqual(result.returncode, 5)
        summary = self.parse_summary(result.stdout)
        self.assertEqual(summary["input_touch_trackpad_surface_state_record_count"], 1)
        self.assertEqual(summary["touch_trackpad_surface_state_counts"], {"hit_testing_disabled": 1})
        self.assertEqual(summary["touch_trackpad_surface_disable_reason_counts"], {"popup_presented": 1})
        self.assertEqual(summary["touch_trackpad_surface_hit_testing_enabled_count"], 0)
        self.assertEqual(summary["touch_trackpad_physical_slice_missing_hint"], "surface_never_hit_testable")

    def test_touch_trackpad_surface_state_reports_enabled_without_uitouch(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-surface-enabled",
                    }
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_touch_trackpad_surface_state",
                        "timestamp": now,
                        "automation_session_id": "session-surface-enabled",
                        "surface_state": "enabled",
                        "disable_reason": "none",
                        "allows_hit_testing": True,
                        "allows_two_finger_slice": True,
                        "preserves_keyboard": False,
                    }
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
                "--require-xcui-trackpad-two-finger-slice-proof",
            )

        self.assertEqual(result.returncode, 5)
        summary = self.parse_summary(result.stdout)
        self.assertEqual(summary["input_touch_trackpad_surface_state_record_count"], 1)
        self.assertEqual(summary["touch_trackpad_surface_hit_testing_enabled_count"], 1)
        self.assertEqual(summary["touch_trackpad_surface_two_finger_slice_enabled_count"], 1)
        self.assertEqual(summary["touch_trackpad_surface_latest_state"], "enabled")
        self.assertEqual(summary["touch_trackpad_physical_slice_missing_hint"], "surface_enabled_no_uitouch")

    def test_timeline_visible_follow_summary_and_gate_pass(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-follow",
                    }
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_editor_trace",
                        "timestamp": now,
                        "automation_session_id": "session-follow",
                        "action": "timeline_visible_follow_sample",
                        "phase": "changed",
                        "source": "global_canvas",
                        "finished": False,
                        "follow_dispatch_elapsed_ms": 4.5,
                        "timeline_navigation_focus_matches_target": True,
                        "scroll_follow_source_matches_expected": True,
                    },
                    {
                        "event": "input_editor_trace",
                        "timestamp": now,
                        "automation_session_id": "session-follow",
                        "action": "timeline_visible_follow_sample",
                        "phase": "ended",
                        "source": "timeline_trackpad",
                        "finished": True,
                        "follow_dispatch_elapsed_ms": 5.0,
                        "timeline_navigation_focus_matches_target": True,
                        "scroll_follow_source_matches_expected": True,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
                "--require-timeline-visible-follow-evidence",
                "--max-timeline-visible-follow-dispatch-ms",
                "5",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn('"timeline_visible_follow_sample_count": 2', result.stdout)
        self.assertIn('"timeline_visible_follow_finished_count": 1', result.stdout)
        self.assertIn('"global_canvas": 1', result.stdout)
        self.assertIn('"timeline_trackpad": 1', result.stdout)
        self.assertIn('"timeline_visible_follow_dispatch_max_ms": 5.0', result.stdout)
        self.assertIn('"timeline_visible_follow_focus_mismatch_count": 0', result.stdout)
        self.assertIn('"timeline_visible_follow_scroll_source_mismatch_count": 0', result.stdout)

    def test_xcui_touch_keyboard_edit_proof_gate_passes_complete_evidence(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-xcui-touch-keyboard",
                    },
                    {
                        "event": "beta_device_test_completed",
                        "timestamp": now,
                        "automation_session_id": "session-xcui-touch-keyboard",
                        "status": "ok",
                    },
                    {
                        "event": "editor_layout_l_handle_hit_surface_ready",
                        "timestamp": now,
                        "automation_session_id": "session-xcui-touch-keyboard",
                        "mode": "landscape_editing",
                        "hit_target": "video_bottom_left_resize",
                        "bounds_width": 96,
                        "bounds_height": 96,
                        "topmost_z_index": 10000,
                        "hit_test_priority": "frontmost_l_handle",
                    },
                    {
                        "event": "editor_layout_l_handle_drag",
                        "timestamp": now,
                        "automation_session_id": "session-xcui-touch-keyboard",
                        "phase": "began",
                        "mode": "landscape_editing",
                        "touch_source": "l_handle",
                        "hit_target": "video_bottom_left_resize",
                        "translation_x": 0,
                        "translation_y": 0,
                        "video_start_x": 0.25,
                        "target_video_start_x_clamped": 0.25,
                        "touch_target_width": 96,
                        "touch_target_height": 96,
                        "topmost_z_index": 10000,
                        "hit_test_priority": "frontmost_l_handle",
                        "hit_surface": "uikit_raw_touch_overlay",
                    },
                    {
                        "event": "editor_layout_l_handle_drag",
                        "timestamp": now,
                        "automation_session_id": "session-xcui-touch-keyboard",
                        "phase": "ended",
                        "mode": "landscape_editing",
                        "touch_source": "l_handle",
                        "hit_target": "video_bottom_left_resize",
                        "translation_x": 42,
                        "translation_y": 0,
                        "video_start_x": 0.25,
                        "target_video_start_x_clamped": 0.31,
                        "touch_target_width": 96,
                        "touch_target_height": 96,
                        "topmost_z_index": 10000,
                        "hit_test_priority": "frontmost_l_handle",
                        "hit_surface": "uikit_raw_touch_overlay",
                    }
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_text_focus",
                        "timestamp": now,
                        "automation_session_id": "session-xcui-touch-keyboard",
                        "phase": "text_changed",
                        "accessibility_id": "field.subtitle_timeline_text.1",
                    },
                    {
                        "event": "input_touch_trackpad_latency",
                        "timestamp": now,
                        "automation_session_id": "session-xcui-touch-keyboard",
                        "latency_kind": "first_mode_lock",
                        "touch_down_elapsed_ms": 4.0,
                    },
                    {
                        "event": "input_touch_trackpad_latency",
                        "timestamp": now,
                        "automation_session_id": "session-xcui-touch-keyboard",
                        "latency_kind": "first_preview_pan_changed",
                        "touch_down_elapsed_ms": 5.0,
                    },
                    {
                        "event": "input_touch_trackpad_drag_summary",
                        "timestamp": now,
                        "automation_session_id": "session-xcui-touch-keyboard",
                        "current_session_marker": True,
                        "input_kind": "touch",
                        "is_text_editing": True,
                        "preserves_keyboard": True,
                        "touch_down_elapsed_ms": 240,
                        "touch_down_to_first_preview_ms": 5,
                        "touch_move_to_visual_ms": 3,
                        "touch_sample_rate_hz": 120,
                        "touch_sample_count": 20,
                        "touch_move_event_count": 10,
                        "gesture_intent_lock_ms": 4,
                        "coalesced_touch_total": 2,
                        "predicted_touch_total": 1,
                        "model_commit_count_per_drag": 2,
                        "snap_lookup_count": 0,
                        "snap_candidate_lookup_ms": 0,
                        "render_packet_rebuild_count": 0,
                        "swiftui_publish_count_per_drag": 1,
                    },
                    {
                        "event": "input_editor_trace",
                        "timestamp": now,
                        "automation_session_id": "session-xcui-touch-keyboard",
                        "action": "timeline_visible_follow_sample",
                        "phase": "ended",
                        "source": "global_canvas",
                        "finished": True,
                        "follow_dispatch_elapsed_ms": 4.25,
                        "timeline_navigation_focus_matches_target": True,
                        "scroll_follow_source_matches_expected": True,
                        "trackpad_global_canvas_pan_sensitivity_contract": "damped_0.32",
                    },
                    {
                        "event": "input_editor_trace",
                        "timestamp": now,
                        "automation_session_id": "session-xcui-touch-keyboard",
                        "action": "keyboard_hide",
                        "phase": "will_hide_dismiss_editing",
                        "should_dismiss_editing": True,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
                "--require-touch-drag-summary-detail-fields",
                "--require-timeline-visible-follow-evidence",
                "--require-xcui-touch-keyboard-edit-proof",
                "--require-xcui-edit-l-handle-proof",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn('"xcui_edit_l_handle_ready_count": 1', result.stdout)
        self.assertIn('"xcui_edit_l_handle_drag_count": 2', result.stdout)
        self.assertIn('"xcui_edit_l_handle_drag_nonzero_translation_count": 1', result.stdout)
        self.assertIn('"xcui_edit_l_handle_drag_target_changed_count": 1', result.stdout)
        self.assertIn('"xcui_touch_keyboard_text_changed_count": 1', result.stdout)
        self.assertIn(
            '"xcui_touch_keyboard_trackpad_text_editing_drag_summary_count": 1',
            result.stdout,
        )
        self.assertIn(
            '"xcui_touch_keyboard_timeline_trackpad_visible_follow_count": 1',
            result.stdout,
        )
        self.assertIn('"xcui_touch_keyboard_hide_dismiss_count": 1', result.stdout)
        self.assertIn('"damped_0.32": 1', result.stdout)

    def test_xcui_edit_l_handle_proof_gate_rejects_missing_drag(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-xcui-l-handle-missing",
                    }
                ],
            )
            input_log = self.write_jsonl(temp_path, "input.jsonl", [])

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
                "--require-xcui-edit-l-handle-proof",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing XCUITest edit L-handle drag evidence", result.stdout)
        self.assertIn("missing XCUITest edit L-handle hit-surface ready evidence", result.stdout)

    def test_xcui_multitouch_pinch_proof_gate_passes_complete_evidence(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-xcui-multitouch-pinch",
                    }
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_touch_trackpad",
                        "timestamp": now,
                        "automation_session_id": "session-xcui-multitouch-pinch",
                        "input_kind": "multi_touch",
                        "touch_count": 2,
                        "mode": "twoFingerPending",
                    },
                    {
                        "event": "input_touch_trackpad_mode",
                        "timestamp": now,
                        "automation_session_id": "session-xcui-multitouch-pinch",
                        "input_kind": "multi_touch",
                        "touch_count": 2,
                        "mode": "pinch",
                    },
                    {
                        "event": "input_touch_trackpad_latency",
                        "timestamp": now,
                        "automation_session_id": "session-xcui-multitouch-pinch",
                        "input_kind": "multi_touch",
                        "touch_count": 2,
                        "latency_kind": "first_preview_pinch_changed",
                        "touch_down_elapsed_ms": 6.0,
                    },
                    {
                        "event": "input_touch_trackpad_drag_summary",
                        "timestamp": now,
                        "automation_session_id": "session-xcui-multitouch-pinch",
                        "current_session_marker": True,
                        "input_kind": "touch",
                        "touch_count": 0,
                        "drag_mode": "pinch",
                        "touch_down_elapsed_ms": 320,
                        "touch_down_to_first_preview_ms": 6,
                        "touch_move_to_visual_ms": 3,
                        "touch_sample_rate_hz": 120,
                        "touch_sample_count": 24,
                        "touch_move_event_count": 12,
                        "gesture_intent_lock_ms": 5,
                        "coalesced_touch_total": 2,
                        "predicted_touch_total": 1,
                        "model_commit_count_per_drag": 2,
                        "snap_lookup_count": 0,
                        "snap_candidate_lookup_ms": 0,
                        "render_packet_rebuild_count": 0,
                        "swiftui_publish_count_per_drag": 1,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
                "--require-touch-drag-summary-detail-fields",
                "--require-xcui-multitouch-pinch-proof",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn('"xcui_multitouch_pinch_mode_count": 1', result.stdout)
        self.assertIn('"xcui_multitouch_pinch_latency_count": 1', result.stdout)
        self.assertIn('"xcui_multitouch_pinch_drag_summary_count": 1', result.stdout)
        self.assertIn('"xcui_multitouch_pinch_model_commit_count": 1', result.stdout)

    def test_xcui_multitouch_pinch_proof_gate_rejects_missing_pinch(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-xcui-multitouch-missing",
                    }
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_touch_trackpad",
                        "timestamp": now,
                        "automation_session_id": "session-xcui-multitouch-missing",
                        "input_kind": "multi_touch",
                        "touch_count": 2,
                        "mode": "twoFingerPending",
                    }
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
                "--require-xcui-multitouch-pinch-proof",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing XCUITest multi-touch pinch mode evidence", result.stdout)
        self.assertIn("missing XCUITest multi-touch pinch drag summary evidence", result.stdout)

    def test_xcui_subtitle_boundary_handle_proof_gate_passes(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-boundary-handle",
                    }
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_subtitle_boundary_handle",
                        "timestamp": now,
                        "automation_session_id": "session-boundary-handle",
                        "phase": "changed",
                        "drag_handle_kind": "arrow",
                        "drag_edge": "start",
                        "drag_translation_x": 18,
                        "target_frame_delta_from_original": 7,
                        "touch_window_kind": "subtitle_boundary_handle",
                        "is_playing": False,
                    }
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
                "--require-xcui-subtitle-boundary-handle-proof",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn('"xcui_subtitle_boundary_handle_drag_count": 1', result.stdout)
        self.assertIn('"xcui_subtitle_boundary_handle_drag_nonzero_translation_count": 1', result.stdout)
        self.assertIn('"xcui_subtitle_boundary_handle_drag_target_changed_count": 1', result.stdout)

    def test_xcui_trackpad_two_finger_slice_proof_gate_passes(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-two-finger-slice",
                    }
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_touch_trackpad_mode",
                        "timestamp": now,
                        "automation_session_id": "session-two-finger-slice",
                        "input_kind": "multi_touch",
                        "touch_count": 2,
                        "mode": "two_finger_slice",
                        "touch_window_kind": "two_finger_slice",
                        "touch_event_source": "ui_touch",
                        "touch_surface_event_path": "physical_uikit_callback",
                        "is_playing": False,
                    },
                    {
                        "event": "input_editor_trace",
                        "timestamp": now,
                        "automation_session_id": "session-two-finger-slice",
                        "action": "trackpad_two_finger_slice_visual",
                        "phase": "changed",
                        "offset_y": 24,
                        "touch_window_kind": "two_finger_slice",
                        "touch_event_source": "ui_touch",
                        "touch_surface_event_path": "physical_uikit_callback",
                        "is_playing": False,
                    },
                    {
                        "event": "input_editor_trace",
                        "timestamp": now,
                        "automation_session_id": "session-two-finger-slice",
                        "action": "trackpad_two_finger_slice",
                        "phase": "requested",
                        "touch_window_kind": "two_finger_slice",
                        "touch_event_source": "ui_touch",
                        "touch_surface_event_path": "physical_uikit_callback",
                        "is_playing": False,
                    },
                    {
                        "event": "input_touch_trackpad_drag_summary",
                        "timestamp": now,
                        "automation_session_id": "session-two-finger-slice",
                        "current_session_marker": True,
                        "input_kind": "multi_touch",
                        "touch_count": 2,
                        "drag_mode": "two_finger_slice",
                        "model_commit_count_per_drag": 1,
                        "touch_down_elapsed_ms": 160,
                        "touch_window_kind": "two_finger_slice",
                        "touch_event_source": "ui_touch",
                        "touch_surface_event_path": "physical_uikit_callback",
                        "is_playing": False,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
                "--require-xcui-trackpad-two-finger-slice-proof",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn('"xcui_trackpad_two_finger_slice_mode_count": 1', result.stdout)
        self.assertIn('"xcui_trackpad_two_finger_slice_visual_count": 1', result.stdout)
        self.assertIn('"xcui_trackpad_two_finger_slice_requested_count": 1', result.stdout)
        self.assertIn('"xcui_trackpad_two_finger_slice_drag_summary_count": 1', result.stdout)
        self.assertIn('"xcui_trackpad_two_finger_slice_model_commit_count": 1', result.stdout)
        self.assertIn('"xcui_trackpad_two_finger_slice_physical_source_count": 4', result.stdout)
        self.assertIn('"xcui_trackpad_two_finger_slice_replay_source_count": 0', result.stdout)

    def test_xcui_trackpad_two_finger_slice_proof_gate_rejects_zero_offset_visual_reset(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-two-finger-slice",
                    }
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_touch_trackpad_mode",
                        "timestamp": now,
                        "automation_session_id": "session-two-finger-slice",
                        "input_kind": "multi_touch",
                        "touch_count": 2,
                        "mode": "two_finger_slice",
                        "touch_window_kind": "two_finger_slice",
                        "touch_event_source": "ui_touch",
                        "touch_surface_event_path": "physical_uikit_callback",
                    },
                    {
                        "event": "input_editor_trace",
                        "timestamp": now,
                        "automation_session_id": "session-two-finger-slice",
                        "action": "trackpad_two_finger_slice_visual",
                        "phase": "ended",
                        "offset_y": 0,
                        "touch_window_kind": "two_finger_slice",
                        "touch_event_source": "ui_touch",
                        "touch_surface_event_path": "physical_uikit_callback",
                    },
                    {
                        "event": "input_editor_trace",
                        "timestamp": now,
                        "automation_session_id": "session-two-finger-slice",
                        "action": "trackpad_two_finger_slice",
                        "phase": "requested",
                        "touch_window_kind": "two_finger_slice",
                        "touch_event_source": "ui_touch",
                        "touch_surface_event_path": "physical_uikit_callback",
                    },
                    {
                        "event": "input_touch_trackpad_drag_summary",
                        "timestamp": now,
                        "automation_session_id": "session-two-finger-slice",
                        "current_session_marker": True,
                        "input_kind": "multi_touch",
                        "touch_count": 2,
                        "drag_mode": "two_finger_slice",
                        "model_commit_count_per_drag": 1,
                        "touch_window_kind": "two_finger_slice",
                        "touch_event_source": "ui_touch",
                        "touch_surface_event_path": "physical_uikit_callback",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
                "--require-xcui-trackpad-two-finger-slice-proof",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "missing XCUITest trackpad two-finger slice visual evidence",
            result.stdout,
        )
        self.assertIn('"xcui_trackpad_two_finger_slice_visual_count": 0', result.stdout)

    def test_xcui_trackpad_two_finger_slice_replay_proof_gate_passes(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-two-finger-slice",
                    }
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_touch_trackpad_mode",
                        "timestamp": now,
                        "automation_session_id": "session-two-finger-slice",
                        "input_kind": "multi_touch",
                        "touch_count": 2,
                        "mode": "two_finger_slice",
                        "touch_window_kind": "two_finger_slice",
                        "touch_replay_source": "xcui_internal_two_finger_slice_replay",
                    },
                    {
                        "event": "input_editor_trace",
                        "timestamp": now,
                        "automation_session_id": "session-two-finger-slice",
                        "action": "trackpad_two_finger_slice_visual",
                        "phase": "changed",
                        "touch_window_kind": "two_finger_slice",
                        "touch_replay_source": "xcui_internal_two_finger_slice_replay",
                    },
                    {
                        "event": "input_editor_trace",
                        "timestamp": now,
                        "automation_session_id": "session-two-finger-slice",
                        "action": "trackpad_two_finger_slice",
                        "phase": "requested",
                        "touch_window_kind": "two_finger_slice",
                        "touch_replay_source": "xcui_internal_two_finger_slice_replay",
                    },
                    {
                        "event": "input_touch_trackpad_drag_summary",
                        "timestamp": now,
                        "automation_session_id": "session-two-finger-slice",
                        "current_session_marker": True,
                        "input_kind": "multi_touch",
                        "touch_count": 2,
                        "drag_mode": "two_finger_slice",
                        "model_commit_count_per_drag": 1,
                        "touch_down_elapsed_ms": 160,
                        "touch_window_kind": "two_finger_slice",
                        "touch_replay_source": "xcui_internal_two_finger_slice_replay",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
                "--require-xcui-trackpad-two-finger-slice-replay-proof",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn('"xcui_trackpad_two_finger_slice_mode_count": 0', result.stdout)
        self.assertIn('"xcui_trackpad_two_finger_slice_replay_mode_count": 1', result.stdout)
        self.assertIn('"xcui_trackpad_two_finger_slice_replay_visual_count": 1', result.stdout)
        self.assertIn('"xcui_trackpad_two_finger_slice_replay_requested_count": 1', result.stdout)
        self.assertIn('"xcui_trackpad_two_finger_slice_replay_drag_summary_count": 1', result.stdout)
        self.assertIn('"xcui_trackpad_two_finger_slice_replay_model_commit_count": 1', result.stdout)
        self.assertIn('"xcui_trackpad_two_finger_slice_replay_source_count": 4', result.stdout)

    def test_xcui_trackpad_two_finger_slice_replay_source_gate_rejects_unlabeled_replay(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-two-finger-slice",
                    }
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_touch_trackpad_mode",
                        "timestamp": now,
                        "automation_session_id": "session-two-finger-slice",
                        "input_kind": "multi_touch",
                        "touch_count": 2,
                        "mode": "two_finger_slice",
                        "touch_window_kind": "two_finger_slice",
                    },
                    {
                        "event": "input_editor_trace",
                        "timestamp": now,
                        "automation_session_id": "session-two-finger-slice",
                        "action": "trackpad_two_finger_slice_visual",
                        "touch_window_kind": "two_finger_slice",
                    },
                    {
                        "event": "input_editor_trace",
                        "timestamp": now,
                        "automation_session_id": "session-two-finger-slice",
                        "action": "trackpad_two_finger_slice",
                        "touch_window_kind": "two_finger_slice",
                    },
                    {
                        "event": "input_touch_trackpad_drag_summary",
                        "timestamp": now,
                        "automation_session_id": "session-two-finger-slice",
                        "current_session_marker": True,
                        "input_kind": "multi_touch",
                        "touch_count": 2,
                        "drag_mode": "two_finger_slice",
                        "model_commit_count_per_drag": 1,
                        "touch_down_elapsed_ms": 160,
                        "touch_window_kind": "two_finger_slice",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
                "--require-xcui-trackpad-two-finger-slice-proof",
                "--require-xcui-trackpad-two-finger-slice-replay-source",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn(
            "missing XCUITest trackpad two-finger slice replay source evidence",
            result.stdout,
        )

    def test_xcui_trackpad_two_finger_slice_proof_gate_rejects_weak_evidence(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")

        def run_with_input(records: list[dict]) -> subprocess.CompletedProcess[str]:
            with tempfile.TemporaryDirectory() as temp:
                temp_path = Path(temp)
                latest = self.write_jsonl(
                    temp_path,
                    "latest.jsonl",
                    [
                        {
                            "event": "app_launched",
                            "timestamp": now,
                            "automation_session_id": "session-two-finger-slice",
                        }
                    ],
                )
                input_log = self.write_jsonl(temp_path, "input.jsonl", records)
                return self.run_script(
                    "--latest",
                    str(latest),
                    "--input",
                    str(input_log),
                    "--require-fresh",
                    "--require-xcui-trackpad-two-finger-slice-proof",
                )

        base_records = [
            {
                "event": "input_touch_trackpad_mode",
                "timestamp": now,
                "automation_session_id": "session-two-finger-slice",
                "input_kind": "multi_touch",
                "touch_count": 2,
                "mode": "two_finger_slice",
                "touch_window_kind": "two_finger_slice",
                "touch_event_source": "ui_touch",
                "touch_surface_event_path": "physical_uikit_callback",
            },
            {
                "event": "input_editor_trace",
                "timestamp": now,
                "automation_session_id": "session-two-finger-slice",
                "action": "trackpad_two_finger_slice_visual",
                "touch_window_kind": "two_finger_slice",
                "touch_event_source": "ui_touch",
                "touch_surface_event_path": "physical_uikit_callback",
            },
            {
                "event": "input_editor_trace",
                "timestamp": now,
                "automation_session_id": "session-two-finger-slice",
                "action": "trackpad_two_finger_slice",
                "touch_window_kind": "two_finger_slice",
                "touch_event_source": "ui_touch",
                "touch_surface_event_path": "physical_uikit_callback",
            },
            {
                "event": "input_touch_trackpad_drag_summary",
                "timestamp": now,
                "automation_session_id": "session-two-finger-slice",
                "current_session_marker": True,
                "input_kind": "multi_touch",
                "touch_count": 2,
                "drag_mode": "two_finger_slice",
                "model_commit_count_per_drag": 0,
                "touch_window_kind": "two_finger_slice",
                "touch_event_source": "ui_touch",
                "touch_surface_event_path": "physical_uikit_callback",
            },
        ]

        unmarked_records = [
            {
                key: (1 if key == "model_commit_count_per_drag" else value)
                for key, value in record.items()
                if key not in {"touch_event_source", "touch_surface_event_path"}
            }
            for record in base_records
        ]
        unmarked_result = run_with_input(unmarked_records)
        self.assertNotEqual(unmarked_result.returncode, 0, unmarked_result.stdout)
        self.assertIn(
            "missing XCUITest trackpad two-finger slice physical UIKit touch source evidence",
            unmarked_result.stdout,
        )

        zero_commit_result = run_with_input(base_records)
        self.assertNotEqual(zero_commit_result.returncode, 0, zero_commit_result.stdout)
        self.assertIn(
            "missing XCUITest trackpad two-finger slice model commit evidence",
            zero_commit_result.stdout,
        )

        hook_only_result = run_with_input(base_records[1:3])
        self.assertNotEqual(hook_only_result.returncode, 0, hook_only_result.stdout)
        self.assertIn(
            "missing XCUITest trackpad two-finger slice mode evidence",
            hook_only_result.stdout,
        )
        self.assertIn(
            "missing XCUITest trackpad two-finger slice drag summary evidence",
            hook_only_result.stdout,
        )

        mismatched_session_records = [
            {**record, "automation_session_id": "stale-session"} for record in base_records
        ]
        mismatched_session_result = run_with_input(mismatched_session_records)
        self.assertNotEqual(mismatched_session_result.returncode, 0, mismatched_session_result.stdout)
        self.assertIn(
            "missing XCUITest trackpad two-finger slice mode evidence",
            mismatched_session_result.stdout,
        )

    def test_touch_window_playback_state_split_gate_requires_playing_and_stopped(self) -> None:
        start = datetime.now(timezone.utc).replace(microsecond=0)

        def timestamp(milliseconds: int) -> str:
            return (start + timedelta(milliseconds=milliseconds)).isoformat().replace(
                "+00:00",
                "Z",
            )

        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": timestamp(0),
                        "automation_session_id": "session-touch-state-split",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": timestamp(100),
                        "automation_session_id": "session-touch-state-split",
                        "c104_retained_render_window_state": "hit",
                        "c104_retained_render_window_cache_hit": True,
                        "c104_render_packet_stability_key": "stopped-pan",
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": timestamp(300),
                        "automation_session_id": "session-touch-state-split",
                        "c104_retained_render_window_state": "hit",
                        "c104_retained_render_window_cache_hit": True,
                        "c104_render_packet_stability_key": "playing-playhead",
                    }
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_touch_trackpad_latency",
                        "timestamp": timestamp(100),
                        "automation_session_id": "session-touch-state-split",
                        "latency_kind": "first_preview_pan_changed",
                        "touch_down_elapsed_ms": 5,
                        "touch_window_kind": "trackpad_pan",
                        "is_playing": False,
                    },
                    {
                        "event": "input_touch_trackpad_drag_summary",
                        "timestamp": timestamp(150),
                        "automation_session_id": "session-touch-state-split",
                        "current_session_marker": True,
                        "input_kind": "touch",
                        "touch_down_elapsed_ms": 100,
                        "touch_move_to_visual_ms": 2,
                        "touch_window_kind": "trackpad_pan",
                        "is_playing": False,
                    },
                    {
                        "event": "input_touch_trackpad_latency",
                        "timestamp": timestamp(300),
                        "automation_session_id": "session-touch-state-split",
                        "latency_kind": "first_preview_playhead_changed",
                        "touch_down_elapsed_ms": 6,
                        "touch_window_kind": "playhead_drag",
                        "is_playing": True,
                    },
                    {
                        "event": "input_touch_trackpad_drag_summary",
                        "timestamp": timestamp(350),
                        "automation_session_id": "session-touch-state-split",
                        "current_session_marker": True,
                        "input_kind": "touch",
                        "touch_down_elapsed_ms": 120,
                        "touch_move_to_visual_ms": 3,
                        "touch_window_kind": "playhead_drag",
                        "is_playing": True,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
                "--require-touch-window-playback-state-split",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn('"trackpad_pan|stopped": 1', result.stdout)
        self.assertIn('"playhead_drag|playing": 1', result.stdout)

    def test_touch_window_playback_state_split_gate_rejects_missing_playing(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-touch-state-missing",
                    }
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_touch_trackpad_latency",
                        "timestamp": now,
                        "automation_session_id": "session-touch-state-missing",
                        "latency_kind": "first_preview_pan_changed",
                        "touch_down_elapsed_ms": 5,
                        "touch_window_kind": "trackpad_pan",
                        "is_playing": False,
                    }
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
                "--require-touch-window-playback-state-split",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing playing touch-window evidence", result.stdout)

    def test_xcui_touch_keyboard_edit_proof_gate_rejects_missing_keyboard_dismissal(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-xcui-touch-keyboard-missing",
                    }
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_text_focus",
                        "timestamp": now,
                        "automation_session_id": "session-xcui-touch-keyboard-missing",
                        "phase": "text_changed",
                    },
                    {
                        "event": "input_touch_trackpad_latency",
                        "timestamp": now,
                        "automation_session_id": "session-xcui-touch-keyboard-missing",
                        "latency_kind": "first_mode_lock",
                        "touch_down_elapsed_ms": 4.0,
                    },
                    {
                        "event": "input_touch_trackpad_drag_summary",
                        "timestamp": now,
                        "automation_session_id": "session-xcui-touch-keyboard-missing",
                        "current_session_marker": True,
                        "input_kind": "touch",
                        "preserves_keyboard": True,
                    },
                    {
                        "event": "input_editor_trace",
                        "timestamp": now,
                        "automation_session_id": "session-xcui-touch-keyboard-missing",
                        "action": "timeline_visible_follow_sample",
                        "source": "timeline_trackpad",
                        "timeline_navigation_focus_matches_target": True,
                        "scroll_follow_source_matches_expected": True,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
                "--require-xcui-touch-keyboard-edit-proof",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing explicit keyboard hide dismissal evidence", result.stdout)

    def test_responder_terminal_keyboard_hide_phase_is_explicit_dismissal(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-terminal-keyboard-hide",
                    }
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_editor_trace",
                        "timestamp": now,
                        "automation_session_id": "session-terminal-keyboard-hide",
                        "action": "keyboard_hide",
                        "phase": "responder_requested_terminal_editing_exit",
                    }
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn('"xcui_touch_keyboard_hide_dismiss_count": 1', result.stdout)

    def test_timeline_visible_follow_gate_rejects_mismatch_and_slow_dispatch(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-follow-fail",
                    }
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_editor_trace",
                        "timestamp": now,
                        "automation_session_id": "session-follow-fail",
                        "action": "timeline_visible_follow_sample",
                        "phase": "changed",
                        "source": "global_canvas",
                        "finished": False,
                        "follow_dispatch_elapsed_ms": 8.25,
                        "timeline_navigation_focus_matches_target": False,
                        "scroll_follow_source_matches_expected": False,
                    }
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
                "--require-timeline-visible-follow-evidence",
                "--max-timeline-visible-follow-dispatch-ms",
                "5",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("timeline visible follow focus mismatch count=1", result.stdout)
        self.assertIn("timeline visible follow scroll source mismatch count=1", result.stdout)
        self.assertIn("timeline_visible_follow_dispatch_ms too high value=8.250 max=5.000", result.stdout)

    def test_stt_prewarm_touch_overlap_gate_accepts_overlapping_drag_window(self) -> None:
        base = datetime.now(timezone.utc).replace(microsecond=0)
        launch = base.isoformat().replace("+00:00", "Z")
        prewarm_start = (base + timedelta(seconds=1)).isoformat().replace("+00:00", "Z")
        prewarm_end = (base + timedelta(seconds=4)).isoformat().replace("+00:00", "Z")
        drag_end = (base + timedelta(seconds=3)).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": launch,
                        "automation_session_id": "session-prewarm-drag",
                    },
                    {
                        "event": "whisper_menu_model_prewarm_started",
                        "timestamp": prewarm_start,
                        "automation_session_id": "session-prewarm-drag",
                    },
                    {
                        "event": "whisper_menu_model_prewarm_completed",
                        "timestamp": prewarm_end,
                        "automation_session_id": "session-prewarm-drag",
                    },
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_touch_trackpad_drag_summary",
                        "timestamp": drag_end,
                        "automation_session_id": "session-prewarm-drag",
                        "current_session_marker": True,
                        "input_kind": "touch",
                        "touch_down_elapsed_ms": 1500,
                        "touch_move_to_visual_ms": 7,
                    }
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
                "--require-touch-drag-summary-evidence",
                "--require-stt-prewarm-touch-overlap",
                "--min-stt-prewarm-touch-overlap-ms",
                "1000",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn('"stt_prewarm_window_count": 1', result.stdout)
        self.assertIn('"stt_prewarm_lifecycle_window_count": 1', result.stdout)
        self.assertIn('"touch_drag_summary_window_count": 1', result.stdout)
        self.assertIn('"stt_prewarm_touch_overlap_count": 1', result.stdout)
        self.assertIn('"stt_prewarm_touch_overlap_max_ms": 1500.0', result.stdout)

    def test_stt_prewarm_touch_overlap_gate_accepts_prepare_cache_hit_window(self) -> None:
        base = datetime.now(timezone.utc).replace(microsecond=0)
        launch = base.isoformat().replace("+00:00", "Z")
        prepare_completed = (base + timedelta(seconds=3)).isoformat().replace("+00:00", "Z")
        drag_end = (base + timedelta(seconds=3, milliseconds=250)).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": launch,
                        "automation_session_id": "session-prepare-drag",
                    },
                    {
                        "event": "whisper_menu_model_recognition_prepare_completed",
                        "timestamp": prepare_completed,
                        "automation_session_id": "session-prepare-drag",
                        "recognition_prepare_source": "prewarm_task",
                        "recognition_prepare_cache_hit": True,
                        "recognition_prepare_wait_elapsed_sec": 1.25,
                        "status": "ok",
                    },
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_touch_trackpad_drag_summary",
                        "timestamp": drag_end,
                        "automation_session_id": "session-prepare-drag",
                        "current_session_marker": True,
                        "input_kind": "touch",
                        "touch_down_elapsed_ms": 1000,
                    }
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
                "--require-stt-prewarm-touch-drag-overlap",
                "--min-stt-prewarm-touch-overlap-ms",
                "700",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn('"stt_prewarm_recognition_prepare_window_count": 1', result.stdout)
        self.assertIn('"stt_prewarm_touch_overlap_count": 1', result.stdout)
        self.assertIn('"stt_prewarm_touch_overlap_max_ms": 750.0', result.stdout)

    def test_stt_prewarm_touch_overlap_gate_rejects_non_overlapping_drag_window(self) -> None:
        base = datetime.now(timezone.utc).replace(microsecond=0)
        launch = base.isoformat().replace("+00:00", "Z")
        prewarm_start = (base + timedelta(seconds=1)).isoformat().replace("+00:00", "Z")
        prewarm_end = (base + timedelta(seconds=2)).isoformat().replace("+00:00", "Z")
        drag_end = (base + timedelta(seconds=4)).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": launch,
                        "automation_session_id": "session-prewarm-drag-miss",
                    },
                    {
                        "event": "whisper_menu_model_prewarm_started",
                        "timestamp": prewarm_start,
                        "automation_session_id": "session-prewarm-drag-miss",
                    },
                    {
                        "event": "whisper_menu_model_prewarm_completed",
                        "timestamp": prewarm_end,
                        "automation_session_id": "session-prewarm-drag-miss",
                    },
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_touch_trackpad_drag_summary",
                        "timestamp": drag_end,
                        "automation_session_id": "session-prewarm-drag-miss",
                        "current_session_marker": True,
                        "input_kind": "touch",
                        "touch_down_elapsed_ms": 500,
                    }
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
                "--require-stt-prewarm-touch-overlap",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing STT prewarm/touch drag overlap evidence", result.stdout)
        self.assertIn('"stt_prewarm_window_count": 1', result.stdout)
        self.assertIn('"touch_drag_summary_window_count": 1', result.stdout)
        self.assertIn('"stt_prewarm_touch_overlap_count": 0', result.stdout)

    def test_stt_prewarm_touch_overlap_gate_rejects_direct_prepare_and_non_touch_drag(self) -> None:
        base = datetime.now(timezone.utc).replace(microsecond=0)
        launch = base.isoformat().replace("+00:00", "Z")
        prepare_completed = (base + timedelta(seconds=3)).isoformat().replace("+00:00", "Z")
        drag_end = (base + timedelta(seconds=3)).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": launch,
                        "automation_session_id": "session-direct-prepare",
                    },
                    {
                        "event": "whisper_menu_model_recognition_prepare_completed",
                        "timestamp": prepare_completed,
                        "automation_session_id": "session-direct-prepare",
                        "recognition_prepare_source": "direct_prepare",
                        "recognition_prepare_cache_hit": True,
                        "recognition_prepare_wait_elapsed_sec": 1.5,
                        "status": "ok",
                    },
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_touch_trackpad_drag_summary",
                        "timestamp": drag_end,
                        "automation_session_id": "session-direct-prepare",
                        "current_session_marker": True,
                        "input_kind": "synthetic",
                        "touch_down_elapsed_ms": 1200,
                    }
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
                "--require-stt-prewarm-touch-overlap",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing STT prewarm completed window evidence", result.stdout)
        self.assertIn("missing touch drag summary window evidence", result.stdout)
        self.assertIn('"stt_prewarm_recognition_prepare_window_count": 0', result.stdout)
        self.assertIn('"touch_drag_summary_non_touch_input_kind_count": 1', result.stdout)

    def test_boundary_recomputation_summary_fields_are_reported(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-boundary-summary",
                    },
                    {
                        "event": "nle_boundary_recomputation_summary",
                        "timestamp": now,
                        "automation_session_id": "session-boundary-summary",
                        "current_session_marker": True,
                        "segment_id": "11111111-1111-1111-1111-111111111111",
                        "edge": "end",
                        "behavior": "pairedBoundary",
                        "boundary_drag_update_count": 3,
                        "adjusted_frame_ranges_count": 3,
                        "adjusted_frame_ranges_total_ms": 1.2,
                        "adjusted_frame_ranges_max_ms": 0.6,
                        "frame_ranges_by_id_count": 4,
                        "base_boundary_fields_count": 5,
                        "snap_candidate_cache_build_count": 1,
                        "snap_candidate_cache_reuse_count": 2,
                        "snap_candidate_cache_candidate_count": 8,
                        "snap_candidate_cache_cut_candidate_count": 1,
                        "snap_candidate_cache_owner": "boundary_drag_session",
                        "preview_frame_ranges_changed_count": 2,
                        "drag_preview_schedule_count": 2,
                        "diagnostic_emission_count": 6,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-boundary-recomputation-summary-evidence",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn('"nle_boundary_recomputation_summary_record_count": 1', result.stdout)
        self.assertIn('"boundary_adjustment_update_total": 3', result.stdout)
        self.assertIn('"boundary_adjusted_frame_ranges_total": 3', result.stdout)
        self.assertIn('"boundary_adjusted_frame_ranges_total_ms": 1.2', result.stdout)
        self.assertIn('"boundary_adjusted_frame_ranges_max_ms": 0.6', result.stdout)
        self.assertIn('"boundary_frame_ranges_by_id_total": 4', result.stdout)
        self.assertIn('"boundary_base_fields_total": 5', result.stdout)
        self.assertIn('"boundary_snap_candidate_cache_build_total": 1', result.stdout)
        self.assertIn('"boundary_snap_candidate_cache_reuse_total": 2', result.stdout)
        self.assertIn('"boundary_snap_candidate_cache_candidate_count_max": 8', result.stdout)
        self.assertIn('"boundary_snap_candidate_cache_cut_candidate_count_max": 1', result.stdout)
        self.assertIn('"boundary_snap_candidate_cache_owner_counts": {', result.stdout)
        self.assertIn('"boundary_drag_session": 1', result.stdout)
        self.assertIn('"boundary_preview_schedule_total": 2', result.stdout)
        self.assertIn('"boundary_diagnostic_emission_count_record_count": 1', result.stdout)
        self.assertIn('"boundary_diagnostic_emission_count_total": 6', result.stdout)
        self.assertIn('"boundary_diagnostic_emission_count_max": 6', result.stdout)

    def test_boundary_recomputation_summary_accepts_adjusted_rows(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-boundary-summary-rows",
                    },
                    {
                        "event": "nle_boundary_recomputation_summary",
                        "timestamp": now,
                        "automation_session_id": "session-boundary-summary-rows",
                        "current_session_marker": True,
                        "segment_id": "11111111-1111-1111-1111-111111111111",
                        "edge": "end",
                        "behavior": "singleEdge",
                        "boundary_drag_update_count": 1,
                        "adjusted_rows_count": 1,
                        "adjusted_rows_total_ms": 0.25,
                        "adjusted_rows_max_ms": 0.25,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-boundary-recomputation-summary-evidence",
                "--max-boundary-recomputation-ms",
                "1.5",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn('"boundary_adjusted_rows_total": 1', result.stdout)
        self.assertIn('"boundary_adjusted_rows_total_ms": 0.25', result.stdout)
        self.assertIn('"boundary_recomputation_max_ms": 0.25', result.stdout)

    def test_boundary_recomputation_summary_rejects_slow_max(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-boundary-summary-slow",
                    },
                    {
                        "event": "nle_boundary_recomputation_summary",
                        "timestamp": now,
                        "automation_session_id": "session-boundary-summary-slow",
                        "current_session_marker": True,
                        "boundary_drag_update_count": 1,
                        "adjusted_rows_count": 1,
                        "adjusted_rows_max_ms": 2.0,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-boundary-recomputation-summary-evidence",
                "--max-boundary-recomputation-ms",
                "1.5",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("boundary_recomputation_max_ms too high", result.stdout)

    def test_boundary_recomputation_summary_gate_rejects_missing_evidence(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-no-boundary-summary",
                    }
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-boundary-recomputation-summary-evidence",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing boundary recomputation summary evidence", result.stdout)
        self.assertIn('"nle_boundary_recomputation_summary_record_count": 0', result.stdout)

    def test_touch_latency_missing_required_evidence_fails(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        stale = (datetime.now(timezone.utc) - timedelta(minutes=5)).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-touch-missing",
                    }
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_touch_trackpad",
                        "timestamp": now,
                        "automation_session_id": "session-touch-missing",
                    },
                    {
                        "event": "input_touch_trackpad_latency",
                        "timestamp": stale,
                        "automation_session_id": "old-session",
                        "latency_kind": "first_mode_lock",
                        "touch_down_elapsed_ms": 9,
                    },
                    {
                        "event": "input_touch_trackpad_latency",
                        "timestamp": now,
                        "automation_session_id": "other-session",
                        "latency_kind": "first_preview_pan_initial",
                        "touch_down_elapsed_ms": 11,
                    }
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
                "--require-touch-latency-evidence",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing touch latency evidence", result.stdout)
        self.assertIn('"stale_touch_latency_record_count": 1', result.stdout)
        self.assertIn('"session_mismatch_touch_latency_record_count": 1', result.stdout)
        self.assertIn('"excluded_touch_latency_record_count": 2', result.stdout)

    def test_touch_drag_summary_stale_mismatch_and_missing_marker_are_reported(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        stale = (datetime.now(timezone.utc) - timedelta(minutes=5)).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-drag-marker",
                    }
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_touch_trackpad_drag_summary",
                        "timestamp": stale,
                        "automation_session_id": "old-session",
                        "current_session_marker": True,
                    },
                    {
                        "event": "input_touch_trackpad_drag_summary",
                        "timestamp": now,
                        "automation_session_id": "other-session",
                        "current_session_marker": True,
                    },
                    {
                        "event": "input_touch_trackpad_drag_summary",
                        "timestamp": now,
                        "automation_session_id": "session-drag-marker",
                        "touch_move_to_visual_ms": 11,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("touch drag summary missing current-session marker count=1", result.stdout)
        self.assertIn('"stale_touch_drag_summary_record_count": 1', result.stdout)
        self.assertIn('"session_mismatch_touch_drag_summary_record_count": 1', result.stdout)
        self.assertIn('"excluded_touch_drag_summary_record_count": 2', result.stdout)

    def test_touch_drag_summary_evidence_gate_rejects_only_stale_or_mismatched_records(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        stale = (datetime.now(timezone.utc) - timedelta(minutes=5)).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-drag-required",
                    }
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_touch_trackpad_drag_summary",
                        "timestamp": stale,
                        "automation_session_id": "session-drag-required",
                        "current_session_marker": True,
                    },
                    {
                        "event": "input_touch_trackpad_drag_summary",
                        "timestamp": now,
                        "automation_session_id": "other-session",
                        "current_session_marker": True,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
                "--require-touch-drag-summary-evidence",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing touch drag summary evidence", result.stdout)
        self.assertIn('"input_touch_trackpad_drag_summary_record_count": 0', result.stdout)
        self.assertIn('"stale_touch_drag_summary_record_count": 1', result.stdout)
        self.assertIn('"session_mismatch_touch_drag_summary_record_count": 1', result.stdout)

    def test_touch_latency_threshold_failures_are_reported(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-touch-slow",
                    }
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_touch_trackpad_latency",
                        "timestamp": now,
                        "automation_session_id": "session-touch-slow",
                        "latency_kind": "first_mode_lock",
                        "touch_down_elapsed_ms": 18,
                    },
                    {
                        "event": "input_touch_trackpad_latency",
                        "timestamp": now,
                        "automation_session_id": "session-touch-slow",
                        "latency_kind": "first_preview_playhead_drag_changed",
                        "touch_down_elapsed_ms": 42,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
                "--require-touch-latency-evidence",
                "--max-touch-first-preview-p95-ms",
                "30",
                "--max-touch-mode-lock-p95-ms",
                "12",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("touch_first_preview_p95_ms too high value=42.0 max=30.0", result.stdout)
        self.assertIn("touch_mode_lock_p95_ms too high value=18.0 max=12.0", result.stdout)

    def test_editor_selected_subtitle_flush_policy_summary(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-selection",
                    }
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_editor_trace",
                        "timestamp": now,
                        "automation_session_id": "session-selection",
                        "action": "selected_subtitle_change",
                        "source": "model",
                        "phase": "observed",
                        "diagnostic_flush_policy": "batched_playback_selection",
                    },
                    {
                        "event": "input_editor_trace",
                        "timestamp": now,
                        "automation_session_id": "session-selection",
                        "action": "selected_subtitle_change",
                        "source": "playback",
                        "phase": "focus_transfer_suppressed_during_playback_visual_selection_synced",
                        "diagnostic_flush_policy": "batched_playback_selection",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn('"input_editor_selected_subtitle_change_count": 2', result.stdout)
        self.assertIn('"batched_playback_selection": 2', result.stdout)
        self.assertIn('"playback_batched_selected_subtitle_change_count": 2', result.stdout)
        self.assertIn('"model": 1', result.stdout)
        self.assertIn('"playback": 1', result.stdout)

    def test_stale_input_sessions_before_launch_are_ignored(self) -> None:
        now_dt = datetime.now(timezone.utc)
        stale = (now_dt - timedelta(days=1)).isoformat().replace("+00:00", "Z")
        now = now_dt.isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-current",
                    }
                ],
            )
            input_log = self.write_jsonl(
                temp_path,
                "input.jsonl",
                [
                    {
                        "event": "input_touch_trackpad",
                        "timestamp": stale,
                        "automation_session_id": "stale-session",
                    },
                    {
                        "event": "input_trackpad_control_layout",
                        "timestamp": now,
                        "automation_session_id": "session-current",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--input",
                str(input_log),
                "--require-fresh",
            )

        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertNotIn("input session mismatch", result.stdout)
        self.assertIn('"session-current": 1', result.stdout)

    def test_dense_paired_subtitles_and_boundary_gate_pass(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-dense-nle",
                    },
                    {
                        "event": "beta_device_test_media_ready",
                        "timestamp": now,
                        "automation_session_id": "session-dense-nle",
                        "subtitle_count": 48,
                        "paired_subtitle_exists": True,
                        "used_paired_subtitle": True,
                        "subtitle_source": "paired_srt",
                        "effective_enable_magnet_snapping": True,
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": now,
                        "automation_session_id": "session-dense-nle",
                        "segment_id": "segment-1",
                        "is_playing": True,
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": now,
                        "automation_session_id": "session-dense-nle",
                        "segment_id": "segment-2",
                        "is_playing": True,
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": now,
                        "automation_session_id": "session-dense-nle",
                        "segment_id": "segment-3",
                        "is_playing": True,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-dense-paired-subtitles",
                "--min-subtitle-count",
                "36",
                "--expected-magnetic-snapping",
                "1",
                "--min-boundary-crossings",
                "2",
            )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertIn("nle_device_timeline_summary", result.stderr)
        self.assertEqual(payload["subtitle_count_max"], 48.0)
        self.assertEqual(payload["used_paired_subtitle_record_count"], 1)
        self.assertEqual(payload["magnet_snapping_state_counts"], {"on": 1})
        self.assertEqual(payload["playback_subtitle_boundary_crossing_count"], 2)

    def test_expected_magnetic_snapping_rejects_mismatch(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-snap-mismatch",
                    },
                    {
                        "event": "beta_device_test_media_ready",
                        "timestamp": now,
                        "automation_session_id": "session-snap-mismatch",
                        "effective_enable_magnet_snapping": False,
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--expected-magnetic-snapping",
                "1",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("magnet snapping state mismatch expected=on actual={'off': 1}", result.stdout)

    def test_completion_event_bounds_session_window(self) -> None:
        base = datetime.now(timezone.utc)
        timestamps = [
            (base + timedelta(seconds=offset)).isoformat().replace("+00:00", "Z")
            for offset in range(4)
        ]
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": timestamps[0],
                        "automation_session_id": "session-bounded",
                    },
                    {
                        "event": "beta_device_test_media_ready",
                        "timestamp": timestamps[1],
                        "automation_session_id": "session-bounded",
                        "effective_enable_magnet_snapping": False,
                    },
                    {
                        "event": "beta_device_test_completed",
                        "timestamp": timestamps[2],
                        "automation_session_id": "session-bounded",
                        "status": "ok",
                    },
                    {
                        "event": "playback_active_subtitle_synced",
                        "timestamp": timestamps[3],
                        "automation_session_id": "session-bounded",
                        "effective_enable_magnet_snapping": True,
                        "c111_snap_state": "on",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--expected-magnetic-snapping",
                "0",
            )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertIn("nle_device_timeline_summary", result.stderr)
        self.assertEqual(payload["magnet_snapping_state_counts"], {"off": 1})
        self.assertEqual(payload["session_completion_event"], "beta_device_test_completed")
        self.assertEqual(payload["record_count_after_launch"], 3)

    def test_dense_paired_subtitle_gate_rejects_synthetic_fallback(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            latest = self.write_jsonl(
                Path(temp),
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": now,
                        "automation_session_id": "session-synthetic-nle",
                    },
                    {
                        "event": "beta_device_test_media_ready",
                        "timestamp": now,
                        "automation_session_id": "session-synthetic-nle",
                        "subtitle_count": 48,
                        "paired_subtitle_exists": False,
                        "used_paired_subtitle": False,
                        "subtitle_source": "synthetic",
                    },
                ],
            )

            result = self.run_script(
                "--latest",
                str(latest),
                "--require-fresh",
                "--require-dense-paired-subtitles",
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("missing dense paired subtitle evidence", result.stdout)
        self.assertIn("subtitle_source missing paired_srt", result.stdout)


if __name__ == "__main__":
    unittest.main()
