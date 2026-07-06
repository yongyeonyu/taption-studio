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
        matrix = payload["keyboard_focus_matrix"]
        self.assertEqual(
            matrix["software_keyboard_edit_mode_flicker_stabilization"]["status"],
            "failed_focus_uncommitted_zero_height",
        )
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
        self.assertEqual(
            payload["keyboard_focus_matrix"]["software_keyboard_edit_mode_flicker_stabilization"]["status"],
            "passed_visible_or_committed",
        )

    def test_explicit_keyboard_hide_classifies_hidden_pass(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            latest = Path(temp) / "latest.jsonl"
            write_jsonl(latest, [
                {
                    "automation_session_id": "explicit-hide",
                    "event": "input_text_navigation_lifecycle",
                    "timestamp": "2026-07-05T00:00:01Z",
                    "keyboard_height": 320,
                    "keyboard_visible": True,
                    "has_pending_explicit_keyboard_hide": True,
                },
                {
                    "automation_session_id": "explicit-hide",
                    "event": "input_editor_trace",
                    "action": "keyboard_hide",
                    "phase": "frame_hide",
                    "timestamp": "2026-07-05T00:00:02Z",
                    "keyboard_height": 0,
                    "keyboard_visible": False,
                    "keyboard_has_pending_explicit_hide": True,
                },
            ])

            result = subprocess.run(
                [
                    sys.executable,
                    str(SCRIPT),
                    "--latest",
                    str(latest),
                    "--latest-session",
                    "--require-keyboard-focus-matrix",
                ],
                check=True,
                text=True,
                stdout=subprocess.PIPE,
            )
            payload = json.loads(result.stdout)

        matrix = payload["keyboard_focus_matrix"]
        self.assertEqual(matrix["explicit_keyboard_hide"]["status"], "passed_hidden")
        self.assertEqual(payload["keyboard_focus_matrix_requirement"]["status"], "accepted")

    def test_hardware_keyboard_inline_no_lift_classifies_focus_alive_pass(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            latest = Path(temp) / "latest.jsonl"
            write_jsonl(latest, [
                {
                    "automation_session_id": "hardware-inline",
                    "event": "input_editor_trace",
                    "action": "editor_canvas",
                    "phase": "appeared",
                    "timestamp": "2026-07-05T00:00:01Z",
                    "hardware_keyboard_present": True,
                    "keyboard_height": 0,
                    "applied_keyboard_height": 0,
                },
                {
                    "automation_session_id": "hardware-inline",
                    "event": "keyboard_edit_entry_requested",
                    "action": "text_focus",
                    "phase": "focus_acquisition_scheduled",
                    "timestamp": "2026-07-05T00:00:02Z",
                    "hardware_keyboard_present": True,
                    "keyboard_height": 0,
                    "keyboard_visible": False,
                    "focus_acquisition_scheduled": True,
                },
                {
                    "automation_session_id": "hardware-inline",
                    "event": "text_focus_focused_committed",
                    "action": "text_focus",
                    "phase": "focused_committed",
                    "timestamp": "2026-07-05T00:00:03Z",
                    "hardware_keyboard_present": True,
                    "keyboard_height": 0,
                    "keyboard_visible": False,
                    "text_focus_event_is_focused": True,
                    "active_text_view_is_first_responder": True,
                },
            ])

            result = subprocess.run(
                [
                    sys.executable,
                    str(SCRIPT),
                    "--latest",
                    str(latest),
                    "--latest-session",
                    "--require-keyboard-focus-matrix",
                ],
                check=True,
                text=True,
                stdout=subprocess.PIPE,
            )
            payload = json.loads(result.stdout)

        hardware_lane = payload["keyboard_focus_matrix"]["hardware_keyboard_inline_no_software_lift"]
        self.assertEqual(
            hardware_lane["status"],
            "passed_no_software_lift_first_responder_alive",
        )
        self.assertFalse(hardware_lane["pass_fail_fields"]["software_lift_seen"])

    def test_hardware_keyboard_inline_fails_on_software_lift(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            latest = Path(temp) / "latest.jsonl"
            write_jsonl(latest, [
                {
                    "automation_session_id": "hardware-lift",
                    "event": "input_editor_trace",
                    "action": "keyboard_frame",
                    "phase": "preserved_locked_editing",
                    "timestamp": "2026-07-05T00:00:01Z",
                    "hardware_keyboard_present": True,
                    "keyboard_height": 344,
                    "applied_keyboard_height": 344,
                    "active_text_view_is_first_responder": True,
                },
            ])

            result = subprocess.run(
                [
                    sys.executable,
                    str(SCRIPT),
                    "--latest",
                    str(latest),
                    "--latest-session",
                    "--require-keyboard-focus-matrix",
                ],
                check=False,
                text=True,
                stdout=subprocess.PIPE,
            )
            payload = json.loads(result.stdout)

        self.assertEqual(result.returncode, 4)
        self.assertEqual(
            payload["keyboard_focus_matrix"]["hardware_keyboard_inline_no_software_lift"]["status"],
            "failed_software_keyboard_lift",
        )
        self.assertIn(
            "hardware_keyboard_inline_no_software_lift",
            payload["keyboard_focus_matrix_requirement"]["failed_lanes"],
        )

    def test_hardware_keyboard_inline_does_not_pass_from_shortcut_responder_owner(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            latest = Path(temp) / "latest.jsonl"
            write_jsonl(latest, [
                {
                    "automation_session_id": "hardware-shortcut-only",
                    "event": "input_first_responder_probe",
                    "timestamp": "2026-07-05T00:00:01Z",
                    "hardware_keyboard_present": True,
                    "keyboard_height": 0,
                    "applied_keyboard_height": 0,
                    "shortcut_responder_is_first_responder": True,
                    "resolved_owner": "shortcut_responder",
                },
            ])

            result = subprocess.run(
                [
                    sys.executable,
                    str(SCRIPT),
                    "--latest",
                    str(latest),
                    "--latest-session",
                    "--require-keyboard-focus-matrix",
                ],
                check=False,
                text=True,
                stdout=subprocess.PIPE,
            )
            payload = json.loads(result.stdout)

        hardware_lane = payload["keyboard_focus_matrix"]["hardware_keyboard_inline_no_software_lift"]
        self.assertEqual(result.returncode, 4)
        self.assertEqual(hardware_lane["status"], "failed_first_responder_or_focus_missing")
        self.assertTrue(hardware_lane["pass_fail_fields"]["shortcut_responder_owner_observed"])
        self.assertFalse(hardware_lane["pass_fail_fields"]["text_edit_first_responder_owner_observed"])
        self.assertIn(
            "hardware_keyboard_inline_no_software_lift",
            payload["keyboard_focus_matrix_requirement"]["failed_lanes"],
        )

    def test_external_keyboard_route_restore_classifies_route_pass(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            latest = Path(temp) / "latest.jsonl"
            write_jsonl(latest, [
                {
                    "automation_session_id": "external-route",
                    "event": "input_keyboard",
                    "timestamp": "2026-07-05T00:00:01Z",
                    "key": "space",
                    "modifiers": "none",
                    "phase": "pressed",
                    "input_kind": "keyboard",
                    "is_text_editing": False,
                },
                {
                    "automation_session_id": "external-route",
                    "event": "input_keyboard",
                    "timestamp": "2026-07-05T00:00:01.100Z",
                    "key": "f2",
                    "modifiers": "none",
                    "phase": "began",
                    "input_kind": "keyboard",
                    "is_text_editing": False,
                },
                {
                    "automation_session_id": "external-route",
                    "event": "input_keyboard",
                    "timestamp": "2026-07-05T00:00:01.200Z",
                    "key": "delete",
                    "modifiers": "control",
                    "phase": "began",
                    "input_kind": "keyboard",
                    "is_text_editing": False,
                },
                {
                    "automation_session_id": "external-route",
                    "event": "input_keyboard",
                    "timestamp": "2026-07-05T00:00:01.300Z",
                    "key": "tab",
                    "modifiers": "none",
                    "phase": "began",
                    "input_kind": "keyboard",
                    "is_text_editing": False,
                },
                {
                    "automation_session_id": "external-route",
                    "event": "input_keyboard",
                    "timestamp": "2026-07-05T00:00:01.400Z",
                    "key": "left_arrow",
                    "modifiers": "none",
                    "phase": "repeat_started",
                    "input_kind": "keyboard",
                    "is_text_editing": False,
                },
                {
                    "automation_session_id": "external-route",
                    "event": "input_keyboard",
                    "timestamp": "2026-07-05T00:00:01.500Z",
                    "key": "left_arrow",
                    "modifiers": "none",
                    "phase": "ended",
                    "input_kind": "keyboard",
                    "is_text_editing": False,
                },
                {
                    "automation_session_id": "external-route",
                    "event": "input_keyboard",
                    "timestamp": "2026-07-05T00:00:01.600Z",
                    "key": "right_arrow",
                    "modifiers": "none",
                    "phase": "repeat_started",
                    "input_kind": "keyboard",
                    "is_text_editing": False,
                },
                {
                    "automation_session_id": "external-route",
                    "event": "input_keyboard",
                    "timestamp": "2026-07-05T00:00:01.700Z",
                    "key": "right_arrow",
                    "modifiers": "none",
                    "phase": "cancelled",
                    "input_kind": "keyboard",
                    "is_text_editing": False,
                },
                {
                    "automation_session_id": "external-route",
                    "event": "input_keyboard",
                    "timestamp": "2026-07-05T00:00:01.800Z",
                    "key": "up_arrow",
                    "modifiers": "none",
                    "phase": "repeat_started",
                    "input_kind": "keyboard",
                    "is_text_editing": False,
                },
                {
                    "automation_session_id": "external-route",
                    "event": "input_keyboard",
                    "timestamp": "2026-07-05T00:00:01.900Z",
                    "key": "up_arrow",
                    "modifiers": "none",
                    "phase": "ended",
                    "input_kind": "keyboard",
                    "is_text_editing": False,
                },
                {
                    "automation_session_id": "external-route",
                    "event": "input_keyboard",
                    "timestamp": "2026-07-05T00:00:02.000Z",
                    "key": "down_arrow",
                    "modifiers": "none",
                    "phase": "repeat_started",
                    "input_kind": "keyboard",
                    "is_text_editing": False,
                },
                {
                    "automation_session_id": "external-route",
                    "event": "input_keyboard",
                    "timestamp": "2026-07-05T00:00:02.100Z",
                    "key": "down_arrow",
                    "modifiers": "none",
                    "phase": "cancelled",
                    "input_kind": "keyboard",
                    "is_text_editing": False,
                },
                {
                    "automation_session_id": "external-route",
                    "event": "input_keyboard",
                    "timestamp": "2026-07-05T00:00:02.200Z",
                    "key": "left_arrow",
                    "modifiers": "shift",
                    "phase": "began",
                    "input_kind": "keyboard",
                    "is_text_editing": False,
                },
                {
                    "automation_session_id": "external-route",
                    "event": "input_keyboard",
                    "timestamp": "2026-07-05T00:00:02.300Z",
                    "key": "right_arrow",
                    "modifiers": "command",
                    "phase": "began",
                    "input_kind": "keyboard",
                    "is_text_editing": False,
                },
                {
                    "automation_session_id": "external-route",
                    "event": "input_keyboard",
                    "timestamp": "2026-07-05T00:00:02.400Z",
                    "key": "left_arrow",
                    "modifiers": "alternate",
                    "phase": "began",
                    "input_kind": "keyboard",
                    "is_text_editing": False,
                },
                {
                    "automation_session_id": "external-route",
                    "event": "input_keyboard",
                    "timestamp": "2026-07-05T00:00:02.500Z",
                    "key": "right_arrow",
                    "modifiers": "alternate",
                    "phase": "began",
                    "input_kind": "keyboard",
                    "is_text_editing": False,
                },
                {
                    "automation_session_id": "external-route",
                    "event": "input_keyboard_responder_lifecycle",
                    "timestamp": "2026-07-05T00:00:03Z",
                    "phase": "become_first_responder",
                    "input_kind": "keyboard",
                    "become_first_responder_result": True,
                },
                {
                    "automation_session_id": "external-route",
                    "event": "input_first_responder_probe",
                    "timestamp": "2026-07-05T00:00:04Z",
                    "input_kind": "keyboard",
                    "shortcut_responder_is_first_responder": True,
                    "resolved_owner": "shortcut_responder",
                },
                {
                    "automation_session_id": "external-route",
                    "event": "input_text_navigation_lifecycle",
                    "timestamp": "2026-07-05T00:00:05Z",
                    "phase": "keyboard_retention_first_responder_claimed",
                    "input_kind": "keyboard",
                    "active_text_view_is_first_responder": True,
                },
            ])

            result = subprocess.run(
                [
                    sys.executable,
                    str(SCRIPT),
                    "--latest",
                    str(latest),
                    "--latest-session",
                    "--require-keyboard-focus-matrix",
                ],
                check=True,
                text=True,
                stdout=subprocess.PIPE,
            )
            payload = json.loads(result.stdout)

        self.assertEqual(
            payload["keyboard_focus_matrix"]["external_keyboard_route_restore"]["status"],
            "passed_route_observed",
        )
        route_fields = payload["keyboard_focus_matrix"]["external_keyboard_route_restore"]["pass_fail_fields"]
        self.assertEqual(route_fields["missing_routes"], [])
        self.assertIn("space_play_pause", route_fields["observed_routes"])
        self.assertIn("end_boundary_adjust_right", route_fields["observed_routes"])

    def test_external_keyboard_route_restore_fails_when_required_routes_are_missing(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            latest = Path(temp) / "latest.jsonl"
            write_jsonl(latest, [
                {
                    "automation_session_id": "external-route-partial",
                    "event": "input_keyboard",
                    "timestamp": "2026-07-05T00:00:01Z",
                    "key": "space",
                    "modifiers": "none",
                    "phase": "pressed",
                    "input_kind": "keyboard",
                    "is_text_editing": False,
                },
                {
                    "automation_session_id": "external-route-partial",
                    "event": "input_keyboard_responder_lifecycle",
                    "timestamp": "2026-07-05T00:00:02Z",
                    "phase": "become_first_responder",
                    "input_kind": "keyboard",
                    "become_first_responder_result": True,
                },
                {
                    "automation_session_id": "external-route-partial",
                    "event": "input_first_responder_probe",
                    "timestamp": "2026-07-05T00:00:03Z",
                    "input_kind": "keyboard",
                    "shortcut_responder_is_first_responder": True,
                    "resolved_owner": "shortcut_responder",
                },
                {
                    "automation_session_id": "external-route-partial",
                    "event": "input_text_navigation_lifecycle",
                    "timestamp": "2026-07-05T00:00:04Z",
                    "phase": "keyboard_retention_first_responder_claimed",
                    "input_kind": "keyboard",
                    "active_text_view_is_first_responder": True,
                },
            ])

            result = subprocess.run(
                [
                    sys.executable,
                    str(SCRIPT),
                    "--latest",
                    str(latest),
                    "--latest-session",
                    "--require-keyboard-focus-matrix",
                ],
                check=False,
                text=True,
                stdout=subprocess.PIPE,
            )
            payload = json.loads(result.stdout)

        route_lane = payload["keyboard_focus_matrix"]["external_keyboard_route_restore"]
        self.assertEqual(result.returncode, 4)
        self.assertEqual(route_lane["status"], "failed_required_routes_missing")
        self.assertIn("f2_edit_selected", route_lane["pass_fail_fields"]["missing_routes"])
        self.assertIn("left_frame_step_repeat_started", route_lane["pass_fail_fields"]["missing_routes"])
        self.assertIn(
            "external_keyboard_route_restore",
            payload["keyboard_focus_matrix_requirement"]["failed_lanes"],
        )

    def test_required_matrix_lane_fails_when_requested_lane_is_not_observed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            latest = Path(temp) / "latest.jsonl"
            write_jsonl(latest, [
                {
                    "automation_session_id": "committed-only",
                    "event": "text_focus_focused_committed",
                    "action": "text_focus",
                    "phase": "focused_committed",
                    "timestamp": "2026-07-05T00:00:01Z",
                    "keyboard_height": 0,
                    "keyboard_visible": False,
                    "text_focus_event_is_focused": True,
                    "active_text_view_is_first_responder": True,
                },
            ])

            result = subprocess.run(
                [
                    sys.executable,
                    str(SCRIPT),
                    "--latest",
                    str(latest),
                    "--latest-session",
                    "--require-matrix-lane",
                    "external_keyboard_route_restore",
                ],
                check=False,
                text=True,
                stdout=subprocess.PIPE,
            )
            payload = json.loads(result.stdout)

        requirement = payload["keyboard_focus_matrix_requirement"]
        self.assertEqual(result.returncode, 4)
        self.assertEqual(requirement["status"], "blocked")
        self.assertIn("software_keyboard_edit_mode_flicker_stabilization", requirement["passed_lanes"])
        self.assertIn("external_keyboard_route_restore:not_observed", requirement["required_lane_failures"])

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
