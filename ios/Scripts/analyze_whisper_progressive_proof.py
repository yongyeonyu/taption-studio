#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json
from pathlib import Path
from typing import Any


def iter_records(path: Path):
    with path.open("r", encoding="utf-8") as handle:
        for line_number, line in enumerate(handle, start=1):
            line = line.strip()
            if not line:
                continue
            try:
                payload = json.loads(line)
            except json.JSONDecodeError as exc:
                yield line_number, {"event": "invalid_json", "error": str(exc)}
                continue
            if isinstance(payload, dict):
                yield line_number, payload
            else:
                yield line_number, {"event": "invalid_json", "error": "record is not an object"}


def field(record: dict[str, Any] | None, name: str, default: Any = None) -> Any:
    if record is None:
        return default
    return record.get(name, default)


def numeric_int(record: dict[str, Any], name: str) -> int | None:
    value = field(record, name)
    if isinstance(value, bool):
        return None
    if isinstance(value, int):
        return value
    if isinstance(value, float) and value.is_integer():
        return int(value)
    return None


def numeric_float(record: dict[str, Any], name: str) -> float | None:
    value = field(record, name)
    if isinstance(value, bool):
        return None
    if isinstance(value, (int, float)):
        return float(value)
    return None


def max_value(records: list[dict[str, Any]], name: str) -> float | None:
    values = [
        value
        for record in records
        for value in (numeric_float(record, name),)
        if value is not None
    ]
    return max(values) if values else None


def main() -> int:
    parser = argparse.ArgumentParser(description="Analyze Taption Whisper progressive proof logs.")
    parser.add_argument("--log", "--proof-log", dest="log", required=True, type=Path)
    parser.add_argument("--summary", type=Path)
    parser.add_argument("--require-ok", action="store_true")
    parser.add_argument("--require-user-edit-simulated", action="store_true")
    parser.add_argument("--require-edit-during-active-stream", action="store_true")
    parser.add_argument("--require-later-protected-snapshot", action="store_true")
    parser.add_argument("--require-final-protected-row", action="store_true")
    parser.add_argument("--require-progress-visible", action="store_true")
    parser.add_argument("--require-one-line-clean", action="store_true")
    parser.add_argument("--min-snapshot-count", type=int, default=0)
    parser.add_argument("--min-progressive-update-count", type=int, default=0)
    args = parser.parse_args()

    if not args.log.is_file():
        print(f"missing log: {args.log}")
        return 2

    numbered_records = list(iter_records(args.log))
    records = [record for _, record in numbered_records]
    requested = [record for record in records if field(record, "event") == "whisper_progressive_proof_requested"]
    edits = [
        (line, record)
        for line, record in numbered_records
        if field(record, "event") == "whisper_progressive_proof_user_edit_simulated"
    ]
    snapshots = [
        (line, record)
        for line, record in numbered_records
        if field(record, "event") == "whisper_progressive_review_snapshot"
    ]
    completed = [record for record in records if field(record, "event") == "whisper_progressive_proof_completed"]
    failed = [record for record in records if field(record, "event") == "whisper_progressive_proof_failed"]
    invalid = [record for record in records if field(record, "event") == "invalid_json"]

    failures: list[str] = []
    if invalid:
        failures.append(f"invalid_json_record_count_{len(invalid)}")

    latest_completed = completed[-1] if completed else None
    if args.require_ok:
        if latest_completed is None:
            failures.append("missing_whisper_progressive_proof_completed")
        elif field(latest_completed, "status") != "ok":
            failures.append(f"completed_status_{field(latest_completed, 'status', 'missing')}")
        if failed:
            failures.append(f"failed_event_count_{len(failed)}")

    requested_simulate_edit = any(field(record, "simulate_user_edit") is True for record in requested)
    if args.require_user_edit_simulated and not requested_simulate_edit:
        failures.append("missing_requested_simulate_user_edit_true")

    matching_edits = [
        (line, record)
        for line, record in edits
        if field(record, "status") == "ok"
        and (numeric_int(record, "protected_row_count") or 0) >= 1
    ]
    if args.require_user_edit_simulated and not matching_edits:
        failures.append("missing_whisper_progressive_proof_user_edit_simulated")

    active_edits = [
        (line, record)
        for line, record in matching_edits
        if field(record, "recognition_stream_active") is True
    ]
    if args.require_edit_during_active_stream and not active_edits:
        failures.append("missing_user_edit_during_active_stream")

    selected_edit = active_edits[0] if active_edits else (matching_edits[0] if matching_edits else None)
    edit_line = selected_edit[0] if selected_edit else None
    edit_protected_row_count = (
        numeric_int(selected_edit[1], "protected_row_count") if selected_edit else None
    )
    later_protected_snapshots = [
        record
        for line, record in snapshots
        if edit_line is not None
        and line > edit_line
        and field(record, "status") == "ok"
        and (numeric_int(record, "protected_row_count") or 0) >= (edit_protected_row_count or 1)
    ]
    if args.require_later_protected_snapshot and not later_protected_snapshots:
        failures.append("missing_later_protected_snapshot")

    final_snapshots = [
        record
        for _, record in snapshots
        if field(record, "is_final") is True
    ]
    required_final_protected_count = edit_protected_row_count or 1
    final_snapshot_protected = any(
        (numeric_int(record, "protected_row_count") or 0) >= required_final_protected_count
        for record in final_snapshots
    )
    completed_protected = (
        numeric_int(latest_completed, "protected_row_count") or 0
    ) >= required_final_protected_count
    if args.require_final_protected_row and not (completed_protected and final_snapshot_protected):
        failures.append("missing_final_protected_row")

    progress_visible_records = [
        record
        for _, record in snapshots
        if field(record, "progress_visible") is True
    ]
    completed_progress_visible = field(latest_completed, "progress_visible") is True
    if args.require_progress_visible and not (progress_visible_records and completed_progress_visible):
        failures.append("missing_progress_visible")

    snapshot_count = len(snapshots)
    if args.min_snapshot_count and snapshot_count < args.min_snapshot_count:
        failures.append(f"snapshot_count_below_min_{snapshot_count}_min_{args.min_snapshot_count}")

    progressive_update_count = numeric_int(latest_completed, "progressive_update_count") if latest_completed else None
    if args.min_progressive_update_count and (
        progressive_update_count is None or progressive_update_count < args.min_progressive_update_count
    ):
        failures.append(
            f"progressive_update_count_below_min_{progressive_update_count}_min_{args.min_progressive_update_count}"
        )

    one_line_violation_max = max_value([record for _, record in snapshots] + completed, "one_line_violation_count")
    if args.require_one_line_clean and (one_line_violation_max is None or one_line_violation_max != 0):
        failures.append(f"one_line_violation_count_{one_line_violation_max}")

    summary = {
        "log": str(args.log),
        "record_count": len(records),
        "requested_count": len(requested),
        "requested_simulate_user_edit": requested_simulate_edit,
        "user_edit_simulated_count": len(edits),
        "matching_user_edit_simulated_count": len(matching_edits),
        "edit_during_active_stream_count": len(active_edits),
        "edit_protected_row_count": edit_protected_row_count,
        "snapshot_count": snapshot_count,
        "later_protected_snapshot_count": len(later_protected_snapshots),
        "final_snapshot_count": len(final_snapshots),
        "final_snapshot_protected": final_snapshot_protected,
        "completed_count": len(completed),
        "completed_status": field(latest_completed, "status", ""),
        "completed_protected_row_count": numeric_int(latest_completed, "protected_row_count") if latest_completed else None,
        "progressive_update_count": progressive_update_count,
        "progress_visible_snapshot_count": len(progress_visible_records),
        "completed_progress_visible": completed_progress_visible,
        "one_line_violation_count_max": one_line_violation_max,
        "subtitle_count": numeric_int(latest_completed, "subtitle_count") if latest_completed else None,
        "first_visible_draft_latency_sec": numeric_float(latest_completed, "first_visible_draft_latency_sec") if latest_completed else None,
        "recognition_first_visible_draft_latency_sec": numeric_float(
            latest_completed,
            "recognition_first_visible_draft_latency_sec",
        ) if latest_completed else None,
        "failures": failures,
    }

    output = json.dumps(summary, ensure_ascii=False, indent=2, sort_keys=True)
    if args.summary:
        args.summary.parent.mkdir(parents=True, exist_ok=True)
        args.summary.write_text(output + "\n", encoding="utf-8")
    print(output)
    return 5 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
