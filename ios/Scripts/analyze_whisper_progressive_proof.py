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


def string_field(record: dict[str, Any] | None, name: str) -> str:
    value = field(record, name, "")
    return value if isinstance(value, str) else ""


def bool_field(record: dict[str, Any] | None, name: str) -> bool | None:
    value = field(record, name)
    return value if isinstance(value, bool) else None


def is_sha256_hex(value: str) -> bool:
    return len(value) == 64 and all(character in "0123456789abcdef" for character in value)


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
    parser.add_argument("--require-edited-text-hash-match", action="store_true")
    parser.add_argument("--require-progress-visible", action="store_true")
    parser.add_argument("--require-one-line-clean", action="store_true")
    parser.add_argument("--require-placeholder-timeline", action="store_true")
    parser.add_argument("--min-snapshot-count", type=int, default=0)
    parser.add_argument("--min-progressive-update-count", type=int, default=0)
    parser.add_argument("--max-first-visible-draft-latency-sec", type=float)
    parser.add_argument("--max-recognition-first-visible-draft-latency-sec", type=float)
    parser.add_argument("--max-placeholder-latency-sec", type=float)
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
    placeholders = [
        record
        for record in records
        if field(record, "event") == "whisper_progressive_placeholder_timeline_installed"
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
    edit_hash = string_field(selected_edit[1], "edited_text_hash") if selected_edit else ""
    edit_segment_id = string_field(selected_edit[1], "edited_segment_id") if selected_edit else ""
    edit_current_hash = string_field(selected_edit[1], "current_edited_text_hash") if selected_edit else ""
    edit_hash_algorithm = string_field(selected_edit[1], "edited_text_hash_algorithm") if selected_edit else ""
    edit_text_hash_matches = bool_field(selected_edit[1], "edited_text_hash_matches") if selected_edit else None
    edit_segment_found = bool_field(selected_edit[1], "edited_segment_found") if selected_edit else None
    if args.require_edited_text_hash_match:
        if not selected_edit:
            failures.append("missing_edited_text_hash_edit_event")
        elif edit_hash_algorithm != "sha256_utf8":
            failures.append(f"edited_text_hash_algorithm_{edit_hash_algorithm or 'missing'}")
        elif not is_sha256_hex(edit_hash):
            failures.append("invalid_edited_text_hash")
        if selected_edit and not edit_segment_id:
            failures.append("missing_edited_segment_id")
        if selected_edit and edit_current_hash != edit_hash:
            failures.append("edited_text_hash_current_mismatch_at_edit")
        if selected_edit and edit_segment_found is not True:
            failures.append("edited_segment_not_found_at_edit")
        if selected_edit and edit_text_hash_matches is not True:
            failures.append("edited_text_hash_mismatch_at_edit")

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

    later_hash_matched_snapshots = [
        record
        for line, record in snapshots
        if edit_line is not None
        and line > edit_line
        and field(record, "status") == "ok"
        and string_field(record, "edited_segment_id") == edit_segment_id
        and string_field(record, "edited_text_hash") == edit_hash
        and string_field(record, "current_edited_text_hash") == edit_hash
        and bool_field(record, "edited_segment_found") is True
        and bool_field(record, "edited_text_hash_matches") is True
    ]
    if args.require_edited_text_hash_match and not later_hash_matched_snapshots:
        failures.append("missing_later_edited_text_hash_match")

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

    final_snapshot_hash_matched = any(
        string_field(record, "edited_segment_id") == edit_segment_id
        and string_field(record, "edited_text_hash") == edit_hash
        and string_field(record, "current_edited_text_hash") == edit_hash
        and bool_field(record, "edited_segment_found") is True
        and bool_field(record, "edited_text_hash_matches") is True
        for record in final_snapshots
    )
    completed_hash_matched = (
        string_field(latest_completed, "edited_segment_id") == edit_segment_id
        and string_field(latest_completed, "edited_text_hash") == edit_hash
        and string_field(latest_completed, "current_edited_text_hash") == edit_hash
        and bool_field(latest_completed, "edited_segment_found") is True
        and bool_field(latest_completed, "edited_text_hash_matches") is True
    )
    if args.require_edited_text_hash_match and not (final_snapshot_hash_matched and completed_hash_matched):
        failures.append("missing_final_edited_text_hash_match")

    progress_visible_records = [
        record
        for _, record in snapshots
        if field(record, "progress_visible") is True
    ]
    completed_progress_visible = field(latest_completed, "progress_visible") is True
    if args.require_progress_visible and not (progress_visible_records and completed_progress_visible):
        failures.append("missing_progress_visible")

    latest_placeholder = placeholders[-1] if placeholders else None
    placeholder_gap_count = numeric_int(latest_placeholder, "placeholder_gap_count") if latest_placeholder else None
    placeholder_gap_coverage_sec = numeric_float(latest_placeholder, "placeholder_gap_coverage_sec") if latest_placeholder else None
    placeholder_latency_sec = numeric_float(latest_placeholder, "placeholder_latency_sec") if latest_placeholder else None
    if args.require_placeholder_timeline:
        if latest_placeholder is None:
            failures.append("missing_whisper_progressive_placeholder_timeline_installed")
        elif field(latest_placeholder, "status") != "ok":
            failures.append(f"placeholder_timeline_status_{field(latest_placeholder, 'status', 'missing')}")
        if placeholder_gap_count is None or placeholder_gap_count < 1:
            failures.append(f"placeholder_gap_count_{placeholder_gap_count}")
        if placeholder_gap_coverage_sec is None or placeholder_gap_coverage_sec <= 0:
            failures.append(f"placeholder_gap_coverage_sec_{placeholder_gap_coverage_sec}")
    if args.max_placeholder_latency_sec is not None:
        if placeholder_latency_sec is None:
            failures.append("missing_placeholder_latency_sec")
        elif placeholder_latency_sec > args.max_placeholder_latency_sec:
            failures.append(
                "placeholder_latency_sec_too_high_"
                f"value_{placeholder_latency_sec}_max_{args.max_placeholder_latency_sec}"
            )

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

    first_visible_draft_latency = numeric_float(
        latest_completed,
        "first_visible_draft_latency_sec",
    ) if latest_completed else None
    recognition_first_visible_draft_latency = numeric_float(
        latest_completed,
        "recognition_first_visible_draft_latency_sec",
    ) if latest_completed else None
    elapsed_sec = numeric_float(latest_completed, "elapsed_sec") if latest_completed else None
    model_prepare_elapsed_sec = (
        numeric_float(latest_completed, "model_prepare_elapsed_sec") if latest_completed else None
    )
    recognition_elapsed_after_prepare_sec = (
        max(0.0, elapsed_sec - model_prepare_elapsed_sec)
        if elapsed_sec is not None and model_prepare_elapsed_sec is not None
        else None
    )
    if args.max_first_visible_draft_latency_sec is not None:
        if first_visible_draft_latency is None:
            failures.append("missing_first_visible_draft_latency_sec")
        elif first_visible_draft_latency > args.max_first_visible_draft_latency_sec:
            failures.append(
                "first_visible_draft_latency_sec_too_high_"
                f"value_{first_visible_draft_latency}_max_{args.max_first_visible_draft_latency_sec}"
            )
    if args.max_recognition_first_visible_draft_latency_sec is not None:
        if recognition_first_visible_draft_latency is None:
            failures.append("missing_recognition_first_visible_draft_latency_sec")
        elif recognition_first_visible_draft_latency > args.max_recognition_first_visible_draft_latency_sec:
            failures.append(
                "recognition_first_visible_draft_latency_sec_too_high_"
                f"value_{recognition_first_visible_draft_latency}_max_{args.max_recognition_first_visible_draft_latency_sec}"
            )

    one_line_violation_max = max_value([record for _, record in snapshots] + completed, "one_line_violation_count")
    if args.require_one_line_clean and (one_line_violation_max is None or one_line_violation_max != 0):
        failures.append(f"one_line_violation_count_{one_line_violation_max}")

    summary = {
        "log": str(args.log),
        "record_count": len(records),
        "requested_count": len(requested),
        "placeholder_installed_count": len(placeholders),
        "placeholder_gap_count": placeholder_gap_count,
        "placeholder_gap_coverage_sec": placeholder_gap_coverage_sec,
        "placeholder_latency_sec": placeholder_latency_sec,
        "requested_simulate_user_edit": requested_simulate_edit,
        "user_edit_simulated_count": len(edits),
        "matching_user_edit_simulated_count": len(matching_edits),
        "edit_during_active_stream_count": len(active_edits),
        "edit_protected_row_count": edit_protected_row_count,
        "edit_hash_algorithm": edit_hash_algorithm,
        "edit_segment_id": edit_segment_id,
        "edit_text_hash_present": is_sha256_hex(edit_hash),
        "edit_current_text_hash_matched": edit_current_hash == edit_hash,
        "edit_text_hash_matches": edit_text_hash_matches,
        "edit_segment_found": edit_segment_found,
        "snapshot_count": snapshot_count,
        "later_protected_snapshot_count": len(later_protected_snapshots),
        "later_edited_text_hash_match_count": len(later_hash_matched_snapshots),
        "final_snapshot_count": len(final_snapshots),
        "final_snapshot_protected": final_snapshot_protected,
        "final_snapshot_edited_text_hash_matched": final_snapshot_hash_matched,
        "completed_count": len(completed),
        "completed_status": field(latest_completed, "status", ""),
        "completed_protected_row_count": numeric_int(latest_completed, "protected_row_count") if latest_completed else None,
        "completed_edited_text_hash_matched": completed_hash_matched,
        "progressive_update_count": progressive_update_count,
        "progress_visible_snapshot_count": len(progress_visible_records),
        "completed_progress_visible": completed_progress_visible,
        "one_line_violation_count_max": one_line_violation_max,
        "subtitle_count": numeric_int(latest_completed, "subtitle_count") if latest_completed else None,
        "recognized_subtitle_count": numeric_int(latest_completed, "recognized_subtitle_count") if latest_completed else None,
        "completed_placeholder_gap_count": numeric_int(latest_completed, "placeholder_gap_count") if latest_completed else None,
        "first_visible_draft_latency_sec": first_visible_draft_latency,
        "recognition_first_visible_draft_latency_sec": recognition_first_visible_draft_latency,
        "proof_prewarm_before_timer": bool_field(latest_completed, "proof_prewarm_before_timer") if latest_completed else None,
        "proof_timing_baseline": string_field(latest_completed, "proof_timing_baseline") if latest_completed else "",
        "prestart_prepare_elapsed_sec": numeric_float(latest_completed, "prestart_prepare_elapsed_sec") if latest_completed else None,
        "model_prepare_elapsed_sec": model_prepare_elapsed_sec,
        "elapsed_sec": elapsed_sec,
        "recognition_elapsed_after_prepare_sec": recognition_elapsed_after_prepare_sec,
        "runtime_audio_extraction_elapsed_sec": numeric_float(latest_completed, "runtime_audio_extraction_elapsed_sec") if latest_completed else None,
        "runtime_transcription_elapsed_sec": numeric_float(latest_completed, "runtime_transcription_elapsed_sec") if latest_completed else None,
        "runtime_window_elapsed_sec": numeric_float(latest_completed, "runtime_window_elapsed_sec") if latest_completed else None,
        "runtime_batch_window_count": numeric_int(latest_completed, "runtime_batch_window_count") if latest_completed else None,
        "whisper_full_pipeline_elapsed_sec": numeric_float(latest_completed, "whisper_full_pipeline_elapsed_sec") if latest_completed else None,
        "whisper_real_time_factor": numeric_float(latest_completed, "whisper_real_time_factor") if latest_completed else None,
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
