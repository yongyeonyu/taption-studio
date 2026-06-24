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

    def test_fresh_metal_log_passes_and_reports_metrics(self) -> None:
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
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-1",
                        "render_backend": "metal",
                        "display_hz": 120,
                        "visible_segment_count": 12,
                    },
                    {
                        "event": "timeline_playback_render_frame_drop",
                        "timestamp": now,
                        "automation_session_id": "session-1",
                        "render_backend": "metal",
                        "display_hz": 120,
                        "frame_drop_ms": 8.1,
                    },
                    {
                        "event": "playback_performance_sample",
                        "timestamp": now,
                        "automation_session_id": "session-1",
                        "render_backend": "metal",
                        "is_playing": True,
                        "process_cpu_percent": 42.5,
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

            result = subprocess.run(
                [
                    str(SCRIPT),
                    "--latest",
                    str(latest),
                    "--input",
                    str(input_log),
                    "--require-fresh",
                    "--require-backend",
                    "metal",
                ],
                check=False,
                text=True,
                capture_output=True,
            )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn('"automation_session_id": "session-1"', result.stdout)
        self.assertIn('"session_anchor_event": "app_launched"', result.stdout)
        self.assertIn('"metal": 3', result.stdout)
        self.assertIn("frame_drop_p95_ms", result.stdout)

    def test_diagnostic_session_anchor_after_cache_clear_passes(self) -> None:
        now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "diagnostic_session_started",
                        "timestamp": now,
                        "automation_session_id": "session-2",
                        "reason": "temporary_workspace_cleared",
                    },
                    {
                        "event": "playback_performance_sample",
                        "timestamp": now,
                        "automation_session_id": "session-2",
                        "render_backend": "metal",
                        "is_playing": True,
                        "process_cpu_percent": 40.0,
                    },
                ],
            )

            result = subprocess.run(
                [
                    str(SCRIPT),
                    "--latest",
                    str(latest),
                    "--require-fresh",
                    "--require-backend",
                    "metal",
                    "--min-playback-samples",
                    "1",
                ],
                check=False,
                text=True,
                capture_output=True,
            )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn('"session_anchor_event": "diagnostic_session_started"', result.stdout)

    def test_launch_backend_field_is_enough_when_render_diagnostics_are_off(self) -> None:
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
                        "automation_session_id": "session-3",
                        "timeline_render_backend": "metal",
                    }
                ],
            )

            result = subprocess.run(
                [
                    str(SCRIPT),
                    "--latest",
                    str(latest),
                    "--require-fresh",
                    "--require-backend",
                    "metal",
                ],
                check=False,
                text=True,
                capture_output=True,
            )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn('"backend_counts": {', result.stdout)
        self.assertIn('"metal": 1', result.stdout)

    def test_stale_log_without_session_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            latest = self.write_jsonl(
                temp_path,
                "latest.jsonl",
                [
                    {
                        "event": "app_launched",
                        "timestamp": "2026-06-22T16:21:12.126Z",
                    }
                ],
            )
            result = subprocess.run(
                [str(SCRIPT), "--latest", str(latest), "--require-fresh"],
                check=False,
                text=True,
                capture_output=True,
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("session anchor missing automation_session_id", result.stdout)

    def test_min_playback_samples_fails_when_workload_is_missing(self) -> None:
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
                    },
                    {
                        "event": "timeline_render_packet_sample",
                        "timestamp": now,
                        "automation_session_id": "session-1",
                        "render_backend": "metal",
                        "display_hz": 120,
                        "visible_segment_count": 0,
                    },
                ],
            )

            result = subprocess.run(
                [
                    str(SCRIPT),
                    "--latest",
                    str(latest),
                    "--require-fresh",
                    "--require-backend",
                    "metal",
                    "--min-playback-samples",
                    "1",
                ],
                check=False,
                text=True,
                capture_output=True,
            )

        self.assertEqual(result.returncode, 5)
        self.assertIn("playback workload missing samples=0 min=1", result.stdout)


if __name__ == "__main__":
    unittest.main()
