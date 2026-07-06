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


def is_text_focus_record(record: dict[str, Any]) -> bool:
    return "text_focus" in " ".join([
        text_value(record, "event"),
        text_value(record, "action"),
        text_value(record, "phase"),
    ]).lower()


def is_text_focus_focused_commit(record: dict[str, Any]) -> bool:
    haystack = " ".join([
        text_value(record, "event"),
        text_value(record, "action"),
        text_value(record, "phase"),
    ]).lower()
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
    haystack = " ".join([event, action, phase, source]).lower()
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
        "editor_mode_kind",
        "keyboard_height",
        "keyboard_visible",
        "notification_keyboard_height",
        "applied_keyboard_height",
        "keyboard_hide_prevented",
        "keyboard_retention_active",
        "keyboard_has_pending_explicit_hide",
        "keyboard_has_active_registration",
        "keyboard_has_focused_registration",
        "keyboard_focus_acquisition_pending",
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
        "active_text_view_is_first_responder",
        "keyboard_retention_text_field_is_first_responder",
    ]
    return {key: record[key] for key in keep_keys if key in record}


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
    serialized = json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True)
    if args.output:
        Path(args.output).write_text(serialized + "\n", encoding="utf-8")
    else:
        print(serialized)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
