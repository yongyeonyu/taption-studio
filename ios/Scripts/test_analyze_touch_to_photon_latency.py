#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("analyze_touch_to_photon_latency.py")


def write_jsonl(path: Path, rows: list[dict[str, object]]) -> None:
    path.write_text(
        "".join(json.dumps(row, sort_keys=True) + "\n" for row in rows),
        encoding="utf-8",
    )


def gesture_rows(
    gesture: str = "slice-1",
    start_ms: float = 1000,
    touch_to_photon_ms: float = 8,
) -> list[dict[str, object]]:
    """A complete, physical, passing gesture with all acceptance rows.

    The request row is the physical touch-down anchor and the visual row is the
    photon; touch_to_photon_ms controls the gap between them.
    """

    physical = {
        "touch_event_source": "ui_touch",
        "touch_surface_event_path": "physical_uikit_callback",
        "touch_gesture_id": gesture,
        "touch_window_kind": "two_finger_slice",
        "input_kind": "touch",
    }

    def row(overrides: dict[str, object], offset_ms: float) -> dict[str, object]:
        base = {
            "touch_gesture_id": gesture,
            "timestamp_ms": start_ms + offset_ms,
        }
        base.update(overrides)
        return base

    return [
        row(
            {"event": "input_touch_trackpad_mode", "mode": "two_finger_slice", **physical},
            0,
        ),
        row(
            {
                "event": "input_editor_trace",
                "action": "trackpad_two_finger_slice",
                **physical,
            },
            1,
        ),
        row(
            {
                "event": "input_editor_trace",
                "action": "trackpad_two_finger_slice_visual",
                "phase": "changed",
                "offset_y": 24,
                **physical,
            },
            1 + touch_to_photon_ms,
        ),
        row(
            {
                "event": "input_touch_trackpad_drag_summary",
                "phase": "ended",
                "current_session_marker": True,
                "model_commit_count_per_drag": 3,
                "touch_move_to_visual_ms": touch_to_photon_ms,
                **physical,
            },
            40,
        ),
        row(
            {
                "event": "input_editor_trace",
                "action": "trackpad_two_finger_slice_model_commit",
                **physical,
            },
            42,
        ),
    ]


class TouchToPhotonLatencyAnalyzerTests(unittest.TestCase):
    def run_analyzer(self, log: Path, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [sys.executable, str(SCRIPT), "--log", str(log), *args],
            check=False,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
        )

    def test_passes_complete_physical_gesture_within_p95(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "touch.jsonl"
            rows = (
                gesture_rows("slice-1", start_ms=1000, touch_to_photon_ms=6)
                + gesture_rows("slice-2", start_ms=2000, touch_to_photon_ms=9)
            )
            write_jsonl(log, rows)
            result = self.run_analyzer(log, "--max-p95-ms", "16")

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["schema"], "taption.touch_to_photon_latency.v1")
        self.assertEqual(payload["status"], "pass")
        self.assertEqual(payload["failures"], [])
        self.assertEqual(payload["complete_gesture_count"], 2)
        self.assertEqual(payload["touch_to_photon_ms"]["p95_ms"], 9)
        self.assertEqual(payload["touch_to_photon_ms"]["max_ms"], 9)
        self.assertEqual(
            payload["gestures"]["slice-1"]["touch_to_photon_ms"], 6
        )

    def test_missing_drag_summary_row_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "touch.jsonl"
            rows = [
                row
                for row in gesture_rows("slice-1")
                if row.get("event") != "input_touch_trackpad_drag_summary"
            ]
            write_jsonl(log, rows)
            result = self.run_analyzer(log, "--max-p95-ms", "16")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "fail")
        self.assertIn(
            "missing_drag_summary_row_for_gesture_slice-1",
            payload["failures"],
        )

    def test_p95_over_threshold_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "touch.jsonl"
            rows = (
                gesture_rows("slice-1", start_ms=1000, touch_to_photon_ms=8)
                + gesture_rows("slice-2", start_ms=2000, touch_to_photon_ms=40)
            )
            write_jsonl(log, rows)
            result = self.run_analyzer(log, "--max-p95-ms", "16")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "fail")
        self.assertIn(
            "touch_to_photon_p95_ms_too_high_value_40_max_16",
            payload["failures"],
        )

    def test_missing_physical_uitouch_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "touch.jsonl"
            rows = gesture_rows("slice-1")
            for row in rows:
                row.pop("touch_event_source", None)
                row.pop("touch_surface_event_path", None)
            write_jsonl(log, rows)
            result = self.run_analyzer(log, "--max-p95-ms", "16")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "missing_physical_uitouch_for_gesture_slice-1",
            payload["failures"],
        )

    def test_internal_replay_not_accepted(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "touch.jsonl"
            rows = gesture_rows("slice-1")
            for row in rows:
                row["touch_replay_source"] = "xcui_internal_two_finger_slice_replay"
            write_jsonl(log, rows)
            result = self.run_analyzer(log, "--max-p95-ms", "16")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "internal_replay_not_accepted_for_gesture_slice-1",
            payload["failures"],
        )

    def test_photon_before_touch_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "touch.jsonl"
            rows = gesture_rows("slice-1", start_ms=1000, touch_to_photon_ms=8)
            for row in rows:
                if row.get("action") == "trackpad_two_finger_slice_visual":
                    row["timestamp_ms"] = 900
            write_jsonl(log, rows)
            result = self.run_analyzer(log, "--max-p95-ms", "16")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "photon_before_touch_for_gesture_slice-1",
            payload["failures"],
        )

    def test_min_gestures_enforced(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "touch.jsonl"
            write_jsonl(log, gesture_rows("slice-1", touch_to_photon_ms=6))
            result = self.run_analyzer(log, "--max-p95-ms", "16", "--min-gestures", "2")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertIn(
            "too_few_complete_touch_gestures_value_1_min_2",
            payload["failures"],
        )

    def test_writes_summary_file(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            log = root / "touch.jsonl"
            summary = root / "summary.json"
            write_jsonl(log, gesture_rows("slice-1", touch_to_photon_ms=7))
            result = self.run_analyzer(log, "--max-p95-ms", "16", "--summary", str(summary))
            payload = json.loads(summary.read_text(encoding="utf-8"))

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertEqual(payload["status"], "pass")
        self.assertEqual(payload["touch_to_photon_ms"]["p95_ms"], 7)


if __name__ == "__main__":
    unittest.main(verbosity=2)
