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
        self.assertEqual(len(payload["events"]), 2)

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


if __name__ == "__main__":
    unittest.main(verbosity=2)
