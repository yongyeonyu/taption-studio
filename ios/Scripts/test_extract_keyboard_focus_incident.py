#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/extract_keyboard_focus_incident.py"


def write_jsonl(path: Path, rows: list[dict[str, object]]) -> None:
    path.write_text("\n".join(json.dumps(row) for row in rows) + "\n", encoding="utf-8")


class KeyboardFocusIncidentExtractionTests(unittest.TestCase):
    def test_extracts_keyboard_focus_chain_and_stuck_candidate(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            latest = Path(temp) / "latest.jsonl"
            input_log = Path(temp) / "input.jsonl"
            write_jsonl(latest, [
                {"event": "app_launched", "timestamp": "2026-07-05T00:00:00Z"},
                {
                    "event": "input_text_focus",
                    "action": "text_focus",
                    "phase": "focused_event",
                    "timestamp": "2026-07-05T00:00:01Z",
                    "keyboard_height": 344,
                    "keyboard_visible": True,
                    "keyboard_retention_active": True,
                    "text_focus_event_is_focused": True,
                    "active_text_view_is_first_responder": True,
                },
                {
                    "event": "input_editor_trace",
                    "action": "keyboard_hide",
                    "phase": "frame_hide_prevented",
                    "timestamp": "2026-07-05T00:00:02Z",
                    "keyboard_height": 344,
                    "keyboard_visible": True,
                    "keyboard_hide_prevented": True,
                    "keyboard_retention_active": True,
                },
            ])
            write_jsonl(input_log, [
                {
                    "event": "input_text_focus",
                    "action": "text_focus",
                    "phase": "blurred_event",
                    "timestamp": "2026-07-05T00:00:03Z",
                    "keyboard_height": 344,
                    "keyboard_visible": True,
                    "keyboard_retention_active": True,
                    "text_focus_event_is_focused": False,
                    "keyboard_retention_text_field_is_first_responder": True,
                }
            ])

            result = subprocess.run(
                [
                    sys.executable,
                    str(SCRIPT),
                    "--latest",
                    str(latest),
                    "--input",
                    str(input_log),
                    "--max-events",
                    "2",
                ],
                check=True,
                text=True,
                stdout=subprocess.PIPE,
            )
            payload = json.loads(result.stdout)

        self.assertEqual(payload["keyboard_record_count"], 3)
        self.assertEqual(payload["keyboard_visible_record_count"], 3)
        self.assertEqual(payload["keyboard_hide_event_count"], 1)
        self.assertEqual(payload["keyboard_hide_prevented_count"], 1)
        self.assertEqual(payload["text_focus_event_count"], 2)
        self.assertEqual(payload["text_focus_focused_count"], 1)
        self.assertEqual(payload["text_focus_blurred_count"], 1)
        self.assertEqual(payload["first_responder_record_count"], 2)
        self.assertTrue(payload["final_keyboard_visible"])
        self.assertTrue(payload["stuck_candidate"])
        self.assertEqual(payload["keyboard_height_zero_record_count"], 0)
        self.assertFalse(payload["keyboard_collapse_candidate"])
        self.assertEqual(len(payload["events"]), 2)

    def test_keyboard_collapse_candidate_when_height_zero_and_focus_uncommitted(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            latest = Path(temp) / "latest.jsonl"
            write_jsonl(latest, [
                {
                    "automation_session_id": "collapse",
                    "event": "keyboard_edit_entry_requested",
                    "action": "text_focus",
                    "phase": "focus_acquisition_scheduled",
                    "timestamp": "2026-07-05T00:00:01Z",
                    "keyboard_height": 0,
                    "keyboard_visible": False,
                    "keyboard_focus_acquisition_pending": True,
                },
                {
                    "automation_session_id": "collapse",
                    "event": "input_text_focus",
                    "action": "text_focus",
                    "phase": "focus_acquisition_scheduled",
                    "timestamp": "2026-07-05T00:00:02Z",
                    "keyboard_height": 0,
                    "applied_keyboard_height": 0,
                    "keyboard_visible": False,
                    "keyboard_focus_acquisition_pending": True,
                },
            ])

            result = subprocess.run(
                [sys.executable, str(SCRIPT), "--latest", str(latest), "--latest-session"],
                check=True,
                text=True,
                stdout=subprocess.PIPE,
            )
            payload = json.loads(result.stdout)

        self.assertEqual(payload["keyboard_record_count"], 2)
        self.assertEqual(payload["keyboard_visible_record_count"], 0)
        self.assertEqual(payload["keyboard_height_zero_record_count"], 2)
        self.assertEqual(payload["text_focus_event_count"], 2)
        self.assertEqual(payload["text_focus_focused_committed_count"], 0)
        self.assertTrue(payload["keyboard_focus_commit_missing"])
        self.assertTrue(payload["keyboard_collapse_candidate"])
        self.assertFalse(payload["stuck_candidate"])

    def test_committed_focus_is_not_keyboard_collapse_candidate(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            latest = Path(temp) / "latest.jsonl"
            write_jsonl(latest, [
                {
                    "automation_session_id": "committed",
                    "event": "text_focus_focused_committed",
                    "action": "text_focus",
                    "phase": "focused_committed",
                    "timestamp": "2026-07-05T00:00:01Z",
                    "keyboard_height": 0,
                    "keyboard_visible": False,
                    "text_focus_event_is_focused": True,
                },
            ])

            result = subprocess.run(
                [sys.executable, str(SCRIPT), "--latest", str(latest), "--latest-session"],
                check=True,
                text=True,
                stdout=subprocess.PIPE,
            )
            payload = json.loads(result.stdout)

        self.assertEqual(payload["keyboard_height_zero_record_count"], 1)
        self.assertEqual(payload["text_focus_focused_committed_count"], 1)
        self.assertFalse(payload["keyboard_focus_commit_missing"])
        self.assertFalse(payload["keyboard_collapse_candidate"])

    def test_writes_output_file(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            latest = Path(temp) / "latest.jsonl"
            output = Path(temp) / "summary.json"
            write_jsonl(latest, [{"event": "app_launched"}])

            subprocess.run(
                [sys.executable, str(SCRIPT), "--latest", str(latest), "--output", str(output)],
                check=True,
                text=True,
            )

            payload = json.loads(output.read_text(encoding="utf-8"))

        self.assertEqual(payload["record_count"], 1)
        self.assertEqual(payload["keyboard_record_count"], 0)
        self.assertEqual(payload["session_filter"], "none")
        self.assertEqual(payload["session_count"], 0)

    def test_latest_session_filters_stale_keyboard_rows(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            latest = Path(temp) / "latest.jsonl"
            write_jsonl(latest, [
                {
                    "automation_session_id": "old",
                    "event": "input_text_focus",
                    "action": "text_focus",
                    "timestamp": "2026-07-05T00:00:01Z",
                    "keyboard_height": 320,
                    "keyboard_visible": True,
                    "keyboard_retention_active": True,
                },
                {
                    "automation_session_id": "new",
                    "event": "input_editor_trace",
                    "timestamp": "2026-07-05T00:01:01Z",
                    "keyboard_height": 0,
                    "keyboard_visible": False,
                },
            ])

            result = subprocess.run(
                [sys.executable, str(SCRIPT), "--latest", str(latest), "--latest-session"],
                check=True,
                text=True,
                stdout=subprocess.PIPE,
            )
            payload = json.loads(result.stdout)

        self.assertEqual(payload["session_filter"], "latest")
        self.assertEqual(payload["selected_session_id"], "new")
        self.assertEqual(payload["session_count"], 2)
        self.assertEqual(payload["selected_session_record_count"], 1)
        self.assertEqual(payload["keyboard_visible_record_count"], 0)
        self.assertFalse(payload["stuck_candidate"])

    def test_session_id_filters_specific_session(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            latest = Path(temp) / "latest.jsonl"
            write_jsonl(latest, [
                {
                    "automation_session_id": "target",
                    "event": "input_text_focus",
                    "timestamp": "2026-07-05T00:00:01Z",
                    "keyboard_height": 320,
                    "keyboard_visible": True,
                    "keyboard_retention_active": True,
                },
                {
                    "automation_session_id": "other",
                    "event": "input_editor_trace",
                    "timestamp": "2026-07-05T00:01:01Z",
                    "keyboard_height": 0,
                    "keyboard_visible": False,
                },
            ])

            result = subprocess.run(
                [
                    sys.executable,
                    str(SCRIPT),
                    "--latest",
                    str(latest),
                    "--session-id",
                    "target",
                ],
                check=True,
                text=True,
                stdout=subprocess.PIPE,
            )
            payload = json.loads(result.stdout)

        self.assertEqual(payload["session_filter"], "explicit")
        self.assertEqual(payload["selected_session_id"], "target")
        self.assertEqual(payload["selected_session_record_count"], 1)
        self.assertEqual(payload["keyboard_visible_record_count"], 1)
        self.assertTrue(payload["stuck_candidate"])

    def test_combined_logs_are_sorted_by_timestamp_before_summary(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            latest = Path(temp) / "latest.jsonl"
            input_log = Path(temp) / "input.jsonl"
            write_jsonl(latest, [
                {
                    "automation_session_id": "same",
                    "event": "input_editor_trace",
                    "timestamp": "2026-07-05T00:00:03Z",
                    "keyboard_height": 0,
                    "keyboard_visible": False,
                }
            ])
            write_jsonl(input_log, [
                {
                    "automation_session_id": "same",
                    "event": "input_text_focus",
                    "action": "text_focus",
                    "timestamp": "2026-07-05T00:00:01Z",
                    "keyboard_height": 320,
                    "keyboard_visible": True,
                    "keyboard_retention_active": True,
                }
            ])

            result = subprocess.run(
                [
                    sys.executable,
                    str(SCRIPT),
                    "--latest",
                    str(latest),
                    "--input",
                    str(input_log),
                    "--session-id",
                    "same",
                ],
                check=True,
                text=True,
                stdout=subprocess.PIPE,
            )
            payload = json.loads(result.stdout)

        self.assertEqual(payload["first_keyboard_timestamp"], "2026-07-05T00:00:01Z")
        self.assertEqual(payload["last_keyboard_timestamp"], "2026-07-05T00:00:03Z")
        self.assertFalse(payload["final_keyboard_visible"])

    def test_touch_keyboard_fixture_lifecycle_without_keyboard_state_is_not_incident(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            latest = Path(temp) / "latest.jsonl"
            write_jsonl(latest, [
                {
                    "automation_session_id": "fixture",
                    "event": "beta_device_test_touch_keyboard_fixture_ready",
                    "timestamp": "2026-07-05T00:00:01Z",
                    "status": "ok",
                }
            ])

            result = subprocess.run(
                [sys.executable, str(SCRIPT), "--latest", str(latest), "--latest-session"],
                check=True,
                text=True,
                stdout=subprocess.PIPE,
            )
            payload = json.loads(result.stdout)

        self.assertEqual(payload["keyboard_record_count"], 0)
        self.assertEqual(payload["keyboard_visible_record_count"], 0)


if __name__ == "__main__":
    unittest.main(verbosity=2)
