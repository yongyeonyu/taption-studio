#!/usr/bin/env python3
"""Extract keyboard/text-focus incident evidence from Taption JSONL logs."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
from typing import Any, Iterable


KEYBOARD_FIELDS = (
    "keyboard_height",
    "keyboard_visible",
    "hardware_keyboard_present",
    "keyboard_retention_active",
    "keyboard_has_pending_explicit_hide",
    "keyboard_has_active_registration",
    "keyboard_has_focused_registration",
    "keyboard_focus_acquisition_pending",
    "keyboard_pending_transfer_id",
    "keyboard_resign_shield_id",
    "notification_keyboard_height",
    "applied_keyboard_height",
    "keyboard_hide_prevented",
    "keyboard_retention_input_id",
    "keyboard_current_navigation_id",
)

KEYBOARD_HEIGHT_FIELDS = (
    "keyboard_height",
    "notification_keyboard_height",
    "applied_keyboard_height",
    "keyboard_height_before_hide_decision",
    "keyboard_height_after_hide_decision",
)

HARDWARE_KEYBOARD_FIELDS = (
    "hardware_keyboard_present",
    "external_keyboard_present",
    "has_hardware_keyboard",
)

FIRST_RESPONDER_FIELDS = (
    "active_text_view_is_first_responder",
    "keyboard_retention_text_field_is_first_responder",
    "shortcut_responder_is_first_responder",
    "retention_field_is_first_responder",
)

TEXT_EDIT_FIRST_RESPONDER_FIELDS = (
    "active_text_view_is_first_responder",
    "keyboard_retention_text_field_is_first_responder",
    "retention_field_is_first_responder",
)

REQUIRED_EXTERNAL_KEYBOARD_ROUTES = (
    "space_play_pause",
    "f2_edit_selected",
    "ctrl_delete_selected",
    "tab_route",
    "left_frame_step_repeat_started",
    "right_frame_step_repeat_started",
    "up_move_repeat_started",
    "down_move_repeat_started",
    "left_arrow_repeat_stopped",
    "right_arrow_repeat_stopped",
    "up_arrow_repeat_stopped",
    "down_arrow_repeat_stopped",
    "start_boundary_adjust_left",
    "start_boundary_adjust_right",
    "end_boundary_adjust_left",
    "end_boundary_adjust_right",
)


def load_jsonl(path: Path) -> Iterable[dict[str, Any]]:
    with path.open("r", encoding="utf-8") as handle:
        for line_number, line in enumerate(handle, start=1):
            line = line.strip()
            if not line:
                continue
            try:
                record = json.loads(line)
            except json.JSONDecodeError:
                continue
            if isinstance(record, dict):
                record["_source_path"] = str(path)
                record["_line_number"] = line_number
                yield record


def text_value(record: dict[str, Any], key: str) -> str:
    value = record.get(key)
    return value if isinstance(value, str) else ""


def bool_value(value: Any) -> bool:
    if isinstance(value, bool):
        return value
    if isinstance(value, (int, float)):
        return value != 0
    if isinstance(value, str):
        return value.lower() in {"1", "true", "yes"}
    return False


def numeric_value(value: Any) -> float | None:
    if isinstance(value, (int, float)):
        return float(value)
    if isinstance(value, str):
        try:
            return float(value)
        except ValueError:
            return None
    return None


def keyboard_height_values(record: dict[str, Any]) -> list[float]:
    return [
        value
        for field in KEYBOARD_HEIGHT_FIELDS
        for value in [numeric_value(record.get(field))]
        if value is not None
    ]


def has_zero_keyboard_height(record: dict[str, Any]) -> bool:
    return any(value == 0 for value in keyboard_height_values(record))


def normalized_key(record: dict[str, Any]) -> str:
    value = text_value(record, "key").strip().lower()
    if value == " ":
        return "space"
    normalized = value.replace(" ", "_").replace("-", "_")
    if normalized in {"←", "left", "left_arrow"} or "leftarrow" in normalized:
        return "left_arrow"
    if normalized in {"→", "right", "right_arrow"} or "rightarrow" in normalized:
        return "right_arrow"
    if normalized in {"↑", "up", "up_arrow"} or "uparrow" in normalized:
        return "up_arrow"
    if normalized in {"↓", "down", "down_arrow"} or "downarrow" in normalized:
        return "down_arrow"
    if normalized in {"delete", "backspace", "forward_delete", "delete_or_backspace"}:
        return normalized
    if normalized in {"tab", "\\t"}:
        return "tab"
    return normalized


def modifier_tokens(record: dict[str, Any]) -> set[str]:
    value = record.get("modifiers")
    if isinstance(value, str):
        raw_tokens = value.replace("|", ",").replace("+", ",").split(",")
    elif isinstance(value, list):
        raw_tokens = [str(token) for token in value]
    else:
        raw_tokens = []
    return {
        token.strip().lower()
        for token in raw_tokens
        if token.strip() and token.strip().lower() != "none"
    }


def phase_value(record: dict[str, Any]) -> str:
    return text_value(record, "phase").strip().lower()


def has_no_modifiers(record: dict[str, Any]) -> bool:
    return not modifier_tokens(record)


def has_any_modifier(record: dict[str, Any], candidates: set[str]) -> bool:
    return bool(modifier_tokens(record).intersection(candidates))


def route_event_counts(records: list[dict[str, Any]]) -> dict[str, int]:
    counts = dict.fromkeys(REQUIRED_EXTERNAL_KEYBOARD_ROUTES, 0)
    for record in records:
        key = normalized_key(record)
        phase = phase_value(record)
        no_modifiers = has_no_modifiers(record)
        if key == "space" and no_modifiers and phase in {"pressed", "began"}:
            counts["space_play_pause"] += 1
        if key == "f2" and no_modifiers and phase == "began":
            counts["f2_edit_selected"] += 1
        if key in {"delete", "backspace", "forward_delete", "delete_or_backspace"} and has_any_modifier(record, {"control"}):
            counts["ctrl_delete_selected"] += 1
        if key == "tab" and no_modifiers and phase == "began":
            counts["tab_route"] += 1
        if key == "left_arrow" and no_modifiers and phase == "repeat_started":
            counts["left_frame_step_repeat_started"] += 1
        if key == "right_arrow" and no_modifiers and phase == "repeat_started":
            counts["right_frame_step_repeat_started"] += 1
        if key == "up_arrow" and no_modifiers and phase == "repeat_started":
            counts["up_move_repeat_started"] += 1
        if key == "down_arrow" and no_modifiers and phase == "repeat_started":
            counts["down_move_repeat_started"] += 1
        if key == "left_arrow" and no_modifiers and phase in {"ended", "cancelled"}:
            counts["left_arrow_repeat_stopped"] += 1
        if key == "right_arrow" and no_modifiers and phase in {"ended", "cancelled"}:
            counts["right_arrow_repeat_stopped"] += 1
        if key == "up_arrow" and no_modifiers and phase in {"ended", "cancelled"}:
            counts["up_arrow_repeat_stopped"] += 1
        if key == "down_arrow" and no_modifiers and phase in {"ended", "cancelled"}:
            counts["down_arrow_repeat_stopped"] += 1
        if key == "left_arrow" and phase == "began" and has_any_modifier(record, {"shift", "control", "command"}):
            counts["start_boundary_adjust_left"] += 1
        if key == "right_arrow" and phase == "began" and has_any_modifier(record, {"shift", "control", "command"}):
            counts["start_boundary_adjust_right"] += 1
        if key == "left_arrow" and phase == "began" and has_any_modifier(record, {"alternate", "option"}):
            counts["end_boundary_adjust_left"] += 1
        if key == "right_arrow" and phase == "began" and has_any_modifier(record, {"alternate", "option"}):
            counts["end_boundary_adjust_right"] += 1
    return {key: value for key, value in counts.items() if isinstance(value, int)}


def external_keyboard_route_coverage(records: list[dict[str, Any]]) -> dict[str, Any]:
    counts = route_event_counts(records)
    observed = [route for route, count in counts.items() if count > 0]
    missing = [route for route in REQUIRED_EXTERNAL_KEYBOARD_ROUTES if counts.get(route, 0) == 0]
    return {
        "required_routes": list(REQUIRED_EXTERNAL_KEYBOARD_ROUTES),
        "observed_routes": observed,
        "missing_routes": missing,
        "route_event_counts": counts,
    }


def record_haystack(record: dict[str, Any]) -> str:
    return " ".join([
        text_value(record, "event"),
        text_value(record, "action"),
        text_value(record, "phase"),
        text_value(record, "source"),
        text_value(record, "trigger"),
    ]).lower()


def is_text_focus_record(record: dict[str, Any]) -> bool:
    return "text_focus" in record_haystack(record)


def is_text_focus_focused_commit(record: dict[str, Any]) -> bool:
    haystack = record_haystack(record)
    if "uncommit" in haystack or "commit_missing" in haystack or "missing_commit" in haystack:
        return False
    if "text_focus" not in haystack or "commit" not in haystack:
        return False
    return bool_value(record.get("text_focus_event_is_focused")) or "focused" in haystack


def is_keyboard_related(record: dict[str, Any]) -> bool:
    event = text_value(record, "event")
    action = text_value(record, "action")
    phase = text_value(record, "phase")
    source = text_value(record, "source")
    has_keyboard_state_field = any(field in record for field in KEYBOARD_FIELDS)
    has_first_responder_field = any("first_responder" in key for key in record)
    if event.startswith("beta_device_test_touch_keyboard") and not has_keyboard_state_field:
        return False
    haystack = record_haystack(record)
    if "keyboard" in haystack or "text_focus" in haystack or "first_responder" in haystack:
        return True
    if has_keyboard_state_field:
        return True
    return has_first_responder_field


def compact_record(record: dict[str, Any]) -> dict[str, Any]:
    keep_keys = [
        "_source_path",
        "_line_number",
        "timestamp",
        "event",
        "action",
        "phase",
        "source",
        "screen_mode",
        "input_kind",
        "key",
        "modifiers",
        "is_text_editing",
        "is_editing",
        "editor_mode_kind",
        "editor_mode",
        "keyboard_height",
        "keyboard_visible",
        "hardware_keyboard_present",
        "notification_keyboard_height",
        "applied_keyboard_height",
        "keyboard_height_before_hide_decision",
        "keyboard_height_after_hide_decision",
        "keyboard_hide_prevented",
        "keyboard_retention_active",
        "keyboard_has_pending_explicit_hide",
        "has_pending_explicit_keyboard_hide",
        "keyboard_has_active_registration",
        "keyboard_has_focused_registration",
        "keyboard_focus_acquisition_pending",
        "focus_acquisition_scheduled",
        "keyboard_edit_entry_requested",
        "keyboard_pending_transfer_id",
        "keyboard_resign_shield_id",
        "keyboard_current_navigation_id",
        "keyboard_retention_input_id",
        "text_focus_event_is_focused",
        "text_focus_event_mode",
        "text_focus_keyboard_retention_active",
        "text_focus_has_pending_explicit_hide",
        "text_focus_has_active_registration_for_target",
        "is_keyboard_retention_active",
        "shortcut_responder_is_first_responder",
        "retention_field_is_first_responder",
        "active_text_view_is_first_responder",
        "keyboard_retention_text_field_is_first_responder",
        "resolved_owner",
    ]
    return {key: record[key] for key in keep_keys if key in record}


def is_keyboard_edit_entry_record(record: dict[str, Any]) -> bool:
    haystack = record_haystack(record)
    return (
        "keyboard_edit_entry_requested" in haystack
        or bool_value(record.get("keyboard_edit_entry_requested"))
        or bool_value(record.get("focus_acquisition_scheduled"))
        or "enter_focus_requested" in haystack
    )


def has_hardware_keyboard(record: dict[str, Any]) -> bool:
    return any(bool_value(record.get(field)) for field in HARDWARE_KEYBOARD_FIELDS)


def has_first_responder_owner(record: dict[str, Any]) -> bool:
    return any(bool_value(record.get(field)) for field in FIRST_RESPONDER_FIELDS)


def has_text_edit_first_responder_owner(record: dict[str, Any]) -> bool:
    return any(bool_value(record.get(field)) for field in TEXT_EDIT_FIRST_RESPONDER_FIELDS)


def is_explicit_hide_record(record: dict[str, Any]) -> bool:
    haystack = record_haystack(record)
    return (
        bool_value(record.get("keyboard_has_pending_explicit_hide"))
        or bool_value(record.get("text_focus_has_pending_explicit_hide"))
        or bool_value(record.get("has_pending_explicit_keyboard_hide"))
        or "explicit_keyboard_hide" in haystack
    )


def is_keyboard_input_record(record: dict[str, Any]) -> bool:
    return text_value(record, "event") == "input_keyboard"


def is_keyboard_responder_lifecycle_record(record: dict[str, Any]) -> bool:
    return text_value(record, "event") == "input_keyboard_responder_lifecycle"


def is_first_responder_probe_record(record: dict[str, Any]) -> bool:
    return text_value(record, "event") == "input_first_responder_probe"


def is_text_navigation_lifecycle_record(record: dict[str, Any]) -> bool:
    return text_value(record, "event") == "input_text_navigation_lifecycle"


def matrix_lane(
    status: str,
    required_fields: list[str],
    pass_fail_fields: dict[str, Any],
    evidence_counts: dict[str, int],
) -> dict[str, Any]:
    return {
        "status": status,
        "required_fields": required_fields,
        "pass_fail_fields": pass_fail_fields,
        "evidence_counts": evidence_counts,
    }


def classify_keyboard_focus_matrix(
    keyboard_records: list[dict[str, Any]],
    keyboard_visible_records: list[dict[str, Any]],
    keyboard_hide_records: list[dict[str, Any]],
    text_focus_records: list[dict[str, Any]],
    text_focus_focused_commit_records: list[dict[str, Any]],
    final_visible: bool,
    keyboard_collapse_candidate: bool,
) -> dict[str, dict[str, Any]]:
    edit_entry_records = [record for record in keyboard_records if is_keyboard_edit_entry_record(record)]
    explicit_hide_records = [record for record in keyboard_records if is_explicit_hide_record(record)]
    hardware_keyboard_records = [record for record in keyboard_records if has_hardware_keyboard(record)]
    first_responder_owner_records = [
        record for record in keyboard_records if has_first_responder_owner(record)
    ]
    text_edit_first_responder_owner_records = [
        record for record in keyboard_records if has_text_edit_first_responder_owner(record)
    ]
    keyboard_input_records = [
        record for record in keyboard_records if is_keyboard_input_record(record)
    ]
    responder_lifecycle_records = [
        record for record in keyboard_records if is_keyboard_responder_lifecycle_record(record)
    ]
    first_responder_probe_records = [
        record for record in keyboard_records if is_first_responder_probe_record(record)
    ]
    text_navigation_lifecycle_records = [
        record for record in keyboard_records if is_text_navigation_lifecycle_record(record)
    ]
    route_coverage = external_keyboard_route_coverage(keyboard_input_records)
    missing_routes = route_coverage["missing_routes"]

    height_values = [
        value
        for record in keyboard_records
        for value in keyboard_height_values(record)
    ]
    max_height = max(height_values) if height_values else None
    software_lift_seen = max_height is not None and max_height > 80
    focus_committed = bool(text_focus_focused_commit_records)

    if edit_entry_records or text_focus_records:
        if keyboard_collapse_candidate:
            software_status = "failed_focus_uncommitted_zero_height"
        elif keyboard_visible_records or focus_committed:
            software_status = "passed_visible_or_committed"
        else:
            software_status = "failed_no_visible_keyboard_or_focus_commit"
    else:
        software_status = "not_observed"

    if explicit_hide_records or keyboard_hide_records:
        if final_visible:
            explicit_hide_status = "failed_keyboard_still_visible"
        elif any(bool_value(record.get("keyboard_hide_prevented")) for record in keyboard_hide_records):
            explicit_hide_status = "failed_hide_prevented"
        else:
            explicit_hide_status = "passed_hidden"
    else:
        explicit_hide_status = "not_observed"

    if hardware_keyboard_records:
        if software_lift_seen:
            hardware_status = "failed_software_keyboard_lift"
        elif focus_committed or text_edit_first_responder_owner_records:
            hardware_status = "passed_no_software_lift_first_responder_alive"
        else:
            hardware_status = "failed_first_responder_or_focus_missing"
    else:
        hardware_status = "not_observed"

    if keyboard_input_records or responder_lifecycle_records:
        external_route_chain_observed = (
            bool(keyboard_input_records)
            and bool(responder_lifecycle_records)
            and bool(first_responder_probe_records)
            and bool(text_navigation_lifecycle_records or first_responder_owner_records)
        )
        if external_route_chain_observed and not missing_routes:
            external_route_status = "passed_route_observed"
        elif external_route_chain_observed:
            external_route_status = "failed_required_routes_missing"
        else:
            external_route_status = "failed_route_incomplete"
    else:
        external_route_status = "not_observed"

    return {
        "software_keyboard_edit_mode_flicker_stabilization": matrix_lane(
            software_status,
            [
                "keyboard_edit_entry_requested",
                "focus_acquisition_scheduled",
                "keyboard_height|keyboard_visible",
                "text_focus_focused_committed",
            ],
            {
                "keyboard_collapse_candidate": keyboard_collapse_candidate,
                "focus_committed": focus_committed,
                "software_keyboard_visible": bool(keyboard_visible_records),
            },
            {
                "edit_entry_record_count": len(edit_entry_records),
                "text_focus_event_count": len(text_focus_records),
                "text_focus_focused_committed_count": len(text_focus_focused_commit_records),
                "keyboard_visible_record_count": len(keyboard_visible_records),
            },
        ),
        "explicit_keyboard_hide": matrix_lane(
            explicit_hide_status,
            [
                "keyboard_has_pending_explicit_hide|has_pending_explicit_keyboard_hide",
                "keyboard_hide_prevented",
                "final_keyboard_visible",
            ],
            {
                "final_keyboard_visible": final_visible,
                "hide_prevented": any(
                    bool_value(record.get("keyboard_hide_prevented"))
                    for record in keyboard_hide_records
                ),
            },
            {
                "explicit_hide_record_count": len(explicit_hide_records),
                "keyboard_hide_event_count": len(keyboard_hide_records),
            },
        ),
        "hardware_keyboard_inline_no_software_lift": matrix_lane(
            hardware_status,
            [
                "hardware_keyboard_present",
                "keyboard_height|applied_keyboard_height",
                "text_focus_focused_committed|first_responder",
            ],
            {
                "hardware_keyboard_observed": bool(hardware_keyboard_records),
                "software_lift_seen": software_lift_seen,
                "max_keyboard_or_applied_height": max_height,
                "focus_committed": focus_committed,
                "text_edit_first_responder_owner_observed": bool(text_edit_first_responder_owner_records),
                "shortcut_responder_owner_observed": any(
                    bool_value(record.get("shortcut_responder_is_first_responder"))
                    for record in first_responder_owner_records
                ),
            },
            {
                "hardware_keyboard_record_count": len(hardware_keyboard_records),
                "text_edit_first_responder_owner_record_count": len(text_edit_first_responder_owner_records),
                "first_responder_owner_record_count": len(first_responder_owner_records),
            },
        ),
        "external_keyboard_route_restore": matrix_lane(
            external_route_status,
            [
                "input_keyboard",
                "input_keyboard_responder_lifecycle",
                "input_first_responder_probe",
                "input_text_navigation_lifecycle|first_responder",
            ],
            {
                "keyboard_input_observed": bool(keyboard_input_records),
                "responder_lifecycle_observed": bool(responder_lifecycle_records),
                "first_responder_probe_observed": bool(first_responder_probe_records),
                "text_navigation_lifecycle_observed": bool(text_navigation_lifecycle_records),
                "required_routes": route_coverage["required_routes"],
                "observed_routes": route_coverage["observed_routes"],
                "missing_routes": missing_routes,
            },
            {
                "input_keyboard_count": len(keyboard_input_records),
                "responder_lifecycle_count": len(responder_lifecycle_records),
                "first_responder_probe_count": len(first_responder_probe_records),
                "text_navigation_lifecycle_count": len(text_navigation_lifecycle_records),
                "route_event_counts": route_coverage["route_event_counts"],
            },
        ),
    }


def keyboard_focus_matrix_requirement(
    matrix: dict[str, dict[str, Any]],
    required_lanes: list[str] | None = None,
) -> dict[str, Any]:
    required_lanes = required_lanes or []
    failed = [
        name
        for name, lane in matrix.items()
        if text_value(lane, "status").startswith("failed_")
    ]
    passed = [
        name
        for name, lane in matrix.items()
        if text_value(lane, "status").startswith("passed_")
    ]
    required_lane_failures = [
        f"{name}:{matrix.get(name, {}).get('status', 'missing_lane')}"
        for name in required_lanes
        if name not in passed
    ]
    has_required_lane_pass = not required_lanes or not required_lane_failures
    return {
        "status": "accepted" if passed and has_required_lane_pass and not failed else "blocked",
        "passed_lanes": passed,
        "failed_lanes": failed,
        "required_lanes": required_lanes,
        "required_lane_failures": required_lane_failures,
        "blocked_reasons": (
            [f"{name}:{matrix[name]['status']}" for name in failed]
            + required_lane_failures
            + ([] if passed else ["no_keyboard_focus_matrix_lane_passed"])
        ),
    }


def summarize(records: list[dict[str, Any]], max_events: int) -> dict[str, Any]:
    keyboard_records = [record for record in records if is_keyboard_related(record)]
    keyboard_heights = [
        value
        for record in keyboard_records
        for value in [numeric_value(record.get("keyboard_height"))]
        if value is not None
    ]
    keyboard_visible_records = [
        record for record in keyboard_records
        if bool_value(record.get("keyboard_visible"))
        or (numeric_value(record.get("keyboard_height")) or 0) > 80
    ]
    keyboard_hide_records = [
        record for record in keyboard_records
        if "keyboard_hide" in " ".join([
            text_value(record, "event"),
            text_value(record, "action"),
            text_value(record, "phase"),
        ]).lower()
    ]
    text_focus_records = [
        record for record in keyboard_records
        if is_text_focus_record(record)
    ]
    text_focus_focused_commit_records = [
        record for record in text_focus_records
        if is_text_focus_focused_commit(record)
    ]
    retention_records = [
        record for record in keyboard_records
        if bool_value(record.get("keyboard_retention_active"))
        or bool_value(record.get("is_keyboard_retention_active"))
        or bool_value(record.get("text_focus_keyboard_retention_active"))
    ]
    pending_hide_records = [
        record for record in keyboard_records
        if bool_value(record.get("keyboard_has_pending_explicit_hide"))
        or bool_value(record.get("text_focus_has_pending_explicit_hide"))
    ]
    first_responder_records = [
        record for record in keyboard_records
        if any("first_responder" in key for key in record)
    ]
    final_keyboard_record = keyboard_records[-1] if keyboard_records else None
    final_height = numeric_value(final_keyboard_record.get("keyboard_height")) if final_keyboard_record else None
    final_height_values = keyboard_height_values(final_keyboard_record) if final_keyboard_record else []
    final_zero_height = any(value == 0 for value in final_height_values)
    final_visible = False
    if final_keyboard_record:
        final_visible = bool_value(final_keyboard_record.get("keyboard_visible")) or (
            final_height is not None and final_height > 80
        )
    keyboard_focus_commit_missing = bool(text_focus_records) and not text_focus_focused_commit_records
    keyboard_collapse_candidate = (
        final_keyboard_record is not None
        and final_zero_height
        and not final_visible
        and keyboard_focus_commit_missing
    )
    keyboard_focus_matrix = classify_keyboard_focus_matrix(
        keyboard_records=keyboard_records,
        keyboard_visible_records=keyboard_visible_records,
        keyboard_hide_records=keyboard_hide_records,
        text_focus_records=text_focus_records,
        text_focus_focused_commit_records=text_focus_focused_commit_records,
        final_visible=final_visible,
        keyboard_collapse_candidate=keyboard_collapse_candidate,
    )

    return {
        "record_count": len(records),
        "keyboard_record_count": len(keyboard_records),
        "keyboard_visible_record_count": len(keyboard_visible_records),
        "keyboard_height_max": max(keyboard_heights) if keyboard_heights else None,
        "keyboard_height_zero_record_count": sum(
            1 for record in keyboard_records if has_zero_keyboard_height(record)
        ),
        "keyboard_hide_event_count": len(keyboard_hide_records),
        "keyboard_hide_prevented_count": sum(
            1 for record in keyboard_hide_records if bool_value(record.get("keyboard_hide_prevented"))
        ),
        "text_focus_event_count": len(text_focus_records),
        "text_focus_focused_count": sum(
            1 for record in text_focus_records if bool_value(record.get("text_focus_event_is_focused"))
        ),
        "text_focus_focused_committed_count": len(text_focus_focused_commit_records),
        "text_focus_blurred_count": sum(
            1
            for record in text_focus_records
            if "blur" in text_value(record, "phase").lower()
            or record.get("text_focus_event_is_focused") is False
        ),
        "keyboard_retention_active_record_count": len(retention_records),
        "pending_explicit_keyboard_hide_record_count": len(pending_hide_records),
        "first_responder_record_count": len(first_responder_records),
        "final_keyboard_visible": final_visible,
        "final_keyboard_height": final_height,
        "keyboard_focus_commit_missing": keyboard_focus_commit_missing,
        "keyboard_collapse_candidate": keyboard_collapse_candidate,
        "keyboard_focus_matrix": keyboard_focus_matrix,
        "stuck_candidate": final_visible and (
            bool_value(final_keyboard_record.get("keyboard_retention_active")) if final_keyboard_record else False
        ),
        "first_keyboard_timestamp": keyboard_records[0].get("timestamp") if keyboard_records else "",
        "last_keyboard_timestamp": keyboard_records[-1].get("timestamp") if keyboard_records else "",
        "events": [compact_record(record) for record in keyboard_records[-max_events:]],
    }


def session_id(record: dict[str, Any]) -> str:
    value = record.get("automation_session_id")
    return value if isinstance(value, str) else ""


def latest_session_id(records: list[dict[str, Any]]) -> str:
    latest_id = ""
    latest_timestamp = ""
    for record in records:
        current_id = session_id(record)
        if not current_id:
            continue
        timestamp = text_value(record, "timestamp")
        if not latest_id or timestamp >= latest_timestamp:
            latest_id = current_id
            latest_timestamp = timestamp
    return latest_id


def session_counts(records: list[dict[str, Any]]) -> dict[str, int]:
    counts: dict[str, int] = {}
    for record in records:
        current_id = session_id(record)
        if not current_id:
            continue
        counts[current_id] = counts.get(current_id, 0) + 1
    return counts


def record_sort_key(record: dict[str, Any]) -> tuple[str, str, int]:
    line_number = record.get("_line_number")
    return (
        text_value(record, "timestamp"),
        text_value(record, "_source_path"),
        line_number if isinstance(line_number, int) else 0,
    )


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--latest", required=True, help="Automation latest.jsonl path")
    parser.add_argument("--input", help="Optional automation input.jsonl path")
    parser.add_argument("--output", help="Optional JSON output path")
    parser.add_argument("--max-events", type=int, default=80, help="Maximum compact events to keep")
    parser.add_argument("--session-id", help="Only summarize records from this automation_session_id")
    parser.add_argument(
        "--latest-session",
        action="store_true",
        help="Only summarize the newest automation_session_id present in the logs",
    )
    parser.add_argument(
        "--require-keyboard-focus-matrix",
        action="store_true",
        help=(
            "Exit non-zero unless at least one keyboard/focus matrix lane passed "
            "and no observed lane failed."
        ),
    )
    parser.add_argument(
        "--require-matrix-lane",
        action="append",
        default=[],
        help=(
            "Require a specific keyboard/focus matrix lane to pass. Can be "
            "repeated for item-specific external-keyboard or dismissal proof."
        ),
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    paths = [Path(args.latest)]
    if args.input:
        paths.append(Path(args.input))
    records = [record for path in paths for record in load_jsonl(path)]
    records.sort(key=record_sort_key)
    all_session_counts = session_counts(records)
    selected_session_id = args.session_id or ""
    if args.latest_session:
        if selected_session_id:
            raise SystemExit("--session-id and --latest-session are mutually exclusive")
        selected_session_id = latest_session_id(records)
    if selected_session_id:
        records = [record for record in records if session_id(record) == selected_session_id]
    payload = summarize(records, max(0, args.max_events))
    payload["session_filter"] = "latest" if args.latest_session else ("explicit" if args.session_id else "none")
    payload["selected_session_id"] = selected_session_id
    payload["session_count"] = len(all_session_counts)
    payload["selected_session_record_count"] = len(records) if selected_session_id else None
    exit_code = 0
    if args.require_keyboard_focus_matrix or args.require_matrix_lane:
        requirement = keyboard_focus_matrix_requirement(
            payload["keyboard_focus_matrix"],
            args.require_matrix_lane,
        )
        payload["keyboard_focus_matrix_requirement"] = requirement
        if requirement["status"] != "accepted":
            exit_code = 4
    serialized = json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True)
    if args.output:
        Path(args.output).write_text(serialized + "\n", encoding="utf-8")
    else:
        print(serialized)
    return exit_code


if __name__ == "__main__":
    raise SystemExit(main())
