#!/usr/bin/env python3
import json
import subprocess
import tempfile
import unittest
from datetime import datetime, timezone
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
                "--require-codec-route",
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
        self.assertIn('"display_observer_decoupled": true', result.stdout)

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


if __name__ == "__main__":
    unittest.main()
