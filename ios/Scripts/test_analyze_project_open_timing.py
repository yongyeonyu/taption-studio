#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("analyze_project_open_timing.py")


def write_jsonl(path: Path, rows: list[dict[str, object]]) -> None:
    path.write_text(
        "".join(json.dumps(row, sort_keys=True) + "\n" for row in rows),
        encoding="utf-8",
    )


def project_open_rows(trace_id: str = "open-1", start_ms: float = 1000) -> list[dict[str, object]]:
    def row(event: str, offset_ms: float) -> dict[str, object]:
        return {
            "event": event,
            "project_open_trace_id": trace_id,
            "timestamp_ms": start_ms + offset_ms,
        }

    return [
        row("project_row_touch_down", 0),
        row("project_browser_dismiss_started", 12),
        row("project_shell_interactive", 80),
        row("project_subtitles_first_painted", 140),
        row("media_attach_started", 170),
        row("media_attach_ready", 260),
        row("waveform_deferred_started", 280),
        row("project_open_complete", 360),
    ]


class ProjectOpenTimingAnalyzerTests(unittest.TestCase):
    def run_analyzer(self, log: Path, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [sys.executable, str(SCRIPT), "--log", str(log), *args],
            check=False,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
        )

    def test_passes_complete_project_open_timing_trace(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "project-open.jsonl"
            write_jsonl(log, project_open_rows())
            result = self.run_analyzer(
                log,
                "--max-browser-dismiss-start-ms",
                "20",
                "--max-tap-to-shell-ms",
                "100",
                "--max-tap-to-first-subtitle-paint-ms",
                "180",
                "--max-media-attach-duration-ms",
                "100",
                "--max-tap-to-project-open-complete-ms",
                "400",
            )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["schema"], "taption.project_open_timing.v1")
        self.assertEqual(payload["status"], "pass")
        self.assertEqual(payload["failures"], [])
        self.assertEqual(payload["durations_ms"]["tap_to_shell_interactive_ms"], 80)
        self.assertEqual(payload["durations_ms"]["shell_to_first_subtitle_paint_ms"], 60)
        self.assertEqual(payload["durations_ms"]["media_attach_duration_ms"], 90)
        self.assertEqual(
            payload["event_offsets"]["project_browser_dismiss_started"]["offset_ms"],
            12,
        )

    def test_missing_required_timing_event_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "project-open.jsonl"
            rows = [
                row for row in project_open_rows()
                if row["event"] != "project_shell_interactive"
            ]
            write_jsonl(log, rows)
            result = self.run_analyzer(log)

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "fail")
        self.assertIn("missing_project_shell_interactive", payload["failures"])

    def test_missing_event_timestamp_fails_without_nan_summary(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "project-open.jsonl"
            rows = project_open_rows()
            for row in rows:
                if row["event"] == "project_shell_interactive":
                    del row["timestamp_ms"]
            write_jsonl(log, rows)
            result = self.run_analyzer(log)

        self.assertEqual(result.returncode, 5)
        self.assertNotIn("NaN", result.stdout)
        payload = json.loads(result.stdout)
        self.assertIn("missing_timestamp_project_shell_interactive", payload["failures"])
        self.assertIsNone(payload["event_offsets"]["project_shell_interactive"]["timestamp_ms"])

    def test_non_monotonic_first_subtitle_paint_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "project-open.jsonl"
            rows = project_open_rows()
            for row in rows:
                if row["event"] == "project_subtitles_first_painted":
                    row["timestamp_ms"] = 1050
            write_jsonl(log, rows)
            result = self.run_analyzer(log)

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "event_order_project_subtitles_first_painted_before_project_shell_interactive",
            payload["failures"],
        )

    def test_threshold_failure_reports_measured_duration(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "project-open.jsonl"
            write_jsonl(log, project_open_rows())
            result = self.run_analyzer(log, "--max-tap-to-shell-ms", "60")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "tap_to_shell_interactive_ms_too_high_value_80_max_60",
            payload["failures"],
        )

    def test_latest_trace_ignores_stale_incomplete_project_open(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "project-open.jsonl"
            stale_rows = [
                {
                    "event": "project_row_touch_down",
                    "project_open_trace_id": "old-open",
                    "timestamp_ms": 100,
                }
            ]
            write_jsonl(log, stale_rows + project_open_rows(trace_id="new-open", start_ms=1000))
            result = self.run_analyzer(log, "--latest-trace")

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["selected_trace_id"], "new-open")
        self.assertEqual(payload["selected_project_open_event_count"], 8)

    def test_latest_trace_ignores_project_open_before_latest_app_launch(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "project-open-before-launch.jsonl"
            write_jsonl(log, [
                *project_open_rows(trace_id="old-open", start_ms=1000),
                {
                    "event": "app_launched",
                    "automation_session_id": "fresh-launch",
                    "timestamp_ms": 5000,
                },
            ])
            result = self.run_analyzer(log, "--latest-trace")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["selected_trace_id"], None)
        self.assertEqual(payload["selected_project_open_event_count"], 0)
        self.assertEqual(payload["latest_app_launch_timestamp_ms"], 5000)
        self.assertEqual(
            payload["stale_trace_ids_ignored_after_latest_app_launch"],
            ["old-open"],
        )
        self.assertIn(
            "no_current_project_open_attempt_after_latest_app_launch",
            payload["failures"],
        )

    def test_latest_trace_accepts_project_open_after_latest_app_launch(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "project-open-after-launch.jsonl"
            write_jsonl(log, [
                *project_open_rows(trace_id="old-open", start_ms=1000),
                {
                    "event": "app_launched",
                    "automation_session_id": "fresh-launch",
                    "timestamp_ms": 5000,
                },
                *project_open_rows(trace_id="fresh-open", start_ms=6000),
            ])
            result = self.run_analyzer(log, "--latest-trace")

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["selected_trace_id"], "fresh-open")
        self.assertEqual(
            payload["stale_trace_ids_ignored_after_latest_app_launch"],
            ["old-open"],
        )
        self.assertEqual(payload["latest_app_launch_timestamp_ms"], 5000)

    def test_progressive_order_gate_requires_deferred_work_after_shell(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "project-open.jsonl"
            rows = project_open_rows()
            for row in rows:
                if row["event"] == "media_attach_started":
                    row["timestamp_ms"] = 1030
            write_jsonl(log, rows)
            result = self.run_analyzer(log, "--require-deferred-work-after-shell")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "media_attach_started_started_before_project_shell_interactive",
            payload["failures"],
        )

    def test_writes_summary_file(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = root / "project-open.jsonl"
            summary = root / "summary.json"
            write_jsonl(log, project_open_rows())
            result = self.run_analyzer(log, "--summary", str(summary))

            payload = json.loads(summary.read_text(encoding="utf-8"))

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertEqual(payload["status"], "pass")
        self.assertEqual(payload["durations_ms"]["tap_to_project_open_complete_ms"], 360)


if __name__ == "__main__":
    unittest.main(verbosity=2)
