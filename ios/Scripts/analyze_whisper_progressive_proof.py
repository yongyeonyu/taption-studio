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


def append_max_metric_failure(
    failures: list[str],
    *,
    metric_name: str,
    value: float | None,
    limit: float | None,
) -> None:
    if limit is None:
        return
    if value is None:
        failures.append(f"missing_{metric_name}")
    elif value > limit:
        failures.append(f"{metric_name}_too_high_value_{value}_max_{limit}")


def is_ratio(value: float | None) -> bool:
    return value is not None and 0 <= value <= 1


def is_known_state(value: str, allowed: set[str]) -> bool:
    return bool(value) and value in allowed


MEMORY_PRESSURE_ORDER = {
    "normal": 0,
    "warning": 1,
    "critical": 2,
}


def normalize_vad_policy(value: Any) -> str:
    if not isinstance(value, str):
        return ""
    normalized = value.strip().lower().replace("-", "_")
    if normalized in {
        "disabled",
        "no_vad",
        "baseline_no_vad_windows",
        "fixed_windows",
        "duration_windows",
    }:
        return "disabled"
    if normalized in {"raw", "enabled_raw", "vad_raw", "vad_raw_windows", "raw_detector_ranges"}:
        return "raw"
    if normalized in {
        "overlap_merge",
        "enabled_overlap_merge",
        "vad_overlap_merge",
        "vad_overlap_merge_windows",
        "vad_windows_with_overlap_merge",
        "padded_overlap_merge",
        "enabled",
    }:
        return "overlap_merge"
    return ""


def record_vad_policy(record: dict[str, Any] | None) -> str:
    for key in ("proof_vad_policy", "vad_window_policy", "vad_policy", "vad_stt_window_policy"):
        policy = normalize_vad_policy(field(record, key))
        if policy:
            return policy
    return ""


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
    parser.add_argument("--require-accuracy-first-live-publish", action="store_true")
    parser.add_argument("--require-one-line-clean", action="store_true")
    parser.add_argument("--require-placeholder-timeline", action="store_true")
    parser.add_argument("--require-playback-edit-measured", action="store_true")
    parser.add_argument("--require-resource-governor-throttle-during-recognition", action="store_true")
    parser.add_argument("--require-edit-active-resource-governor", action="store_true")
    parser.add_argument("--require-memory-pressure-resource-governor", action="store_true")
    parser.add_argument("--require-whisperkit-runtime-cache-release-under-memory-pressure", action="store_true")
    parser.add_argument("--require-subtitle-patch-publish", action="store_true")
    parser.add_argument("--require-stt2-candidate-executed", action="store_true")
    parser.add_argument("--require-connected-device-resource-proof", action="store_true")
    parser.add_argument("--require-connected-device-memory-pressure-evidence", action="store_true")
    parser.add_argument("--require-vad-runtime-evidence", action="store_true")
    parser.add_argument("--require-high-tier-final-assembly-selection-proof", action="store_true")
    parser.add_argument("--require-model-install-checksum-cache-hit", action="store_true")
    parser.add_argument("--require-model-install-manifest-fields", action="store_true")
    parser.add_argument("--expect-vad-policy", choices=("disabled", "raw", "overlap_merge"))
    parser.add_argument("--min-snapshot-count", type=int, default=0)
    parser.add_argument("--min-progressive-update-count", type=int, default=0)
    parser.add_argument("--max-first-visible-draft-latency-sec", type=float)
    parser.add_argument("--max-recognition-first-visible-draft-latency-sec", type=float)
    parser.add_argument("--max-placeholder-latency-sec", type=float)
    parser.add_argument("--max-edit-responsiveness-p95-ms", type=float)
    parser.add_argument("--max-seek-responsiveness-p95-ms", type=float)
    parser.add_argument("--max-playback-toggle-responsiveness-p95-ms", type=float)
    parser.add_argument("--max-playback-toggle-start-command-p95-ms", type=float)
    parser.add_argument("--max-snapshot-main-actor-publish-ms", type=float)
    parser.add_argument("--max-main-actor-heartbeat-p95-ms", type=float)
    parser.add_argument("--max-main-actor-heartbeat-max-ms", type=float)
    parser.add_argument("--max-memory-pressure-stage", choices=tuple(MEMORY_PRESSURE_ORDER))
    parser.add_argument("--max-stt2-vad-alignment-error-sec", type=float, default=0.12)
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
    recognition_completed = [
        record
        for record in records
        if field(record, "event") == "whisper_menu_recognition_completed"
    ]
    stt2_candidate_completed = [
        record
        for record in records
        if field(record, "event") == "whisper_progressive_proof_stt2_candidate_completed"
    ]
    stt2_candidate_failed = [
        record
        for record in records
        if field(record, "event") == "whisper_progressive_proof_stt2_candidate_failed"
    ]
    failed = [record for record in records if field(record, "event") == "whisper_progressive_proof_failed"]
    invalid = [record for record in records if field(record, "event") == "invalid_json"]

    failures: list[str] = []
    if invalid:
        failures.append(f"invalid_json_record_count_{len(invalid)}")

    latest_completed = completed[-1] if completed else None
    latest_recognition_completed = recognition_completed[-1] if recognition_completed else None
    if args.require_ok:
        if latest_completed is None:
            failures.append("missing_whisper_progressive_proof_completed")
        elif field(latest_completed, "status") != "ok":
            failures.append(f"completed_status_{field(latest_completed, 'status', 'missing')}")
        if failed:
            failures.append(f"failed_event_count_{len(failed)}")

    model_install_checksum_source_record = latest_recognition_completed or latest_completed
    model_install_checksum_source_event = string_field(
        model_install_checksum_source_record,
        "event",
    )
    model_install_checksum_source = string_field(
        model_install_checksum_source_record,
        "model_install_checksum_source",
    )
    if args.require_model_install_checksum_cache_hit:
        if not model_install_checksum_source:
            failures.append("missing_model_install_checksum_source")
        elif model_install_checksum_source != "cached_install_info":
            failures.append(
                "model_install_checksum_source_"
                f"{model_install_checksum_source}_expected_cached_install_info"
            )

    model_install_actual_checksum = string_field(latest_completed, "model_install_actual_checksum")
    model_install_actual_byte_count = (
        numeric_int(latest_completed, "model_install_actual_byte_count") if latest_completed else None
    )
    model_install_local_path = string_field(latest_completed, "model_install_local_path")
    model_install_local_path_tail = string_field(latest_completed, "model_install_local_path_tail")
    model_install_checksum_algorithm = string_field(latest_completed, "model_install_checksum_algorithm")
    if args.require_model_install_manifest_fields:
        if not is_sha256_hex(model_install_actual_checksum):
            failures.append("missing_model_install_actual_checksum")
        if model_install_actual_byte_count is None or model_install_actual_byte_count <= 0:
            failures.append("missing_model_install_actual_byte_count")
        if not model_install_local_path:
            failures.append("missing_model_install_local_path")
        if not model_install_local_path_tail:
            failures.append("missing_model_install_local_path_tail")
        if model_install_checksum_algorithm != "sha256-directory-v1":
            failures.append("missing_model_install_checksum_algorithm")

    requested_simulate_edit = any(field(record, "simulate_user_edit") is True for record in requested)
    requested_stt2_execute = any(
        field(record, "stt2_execute_candidate_benchmark") is True for record in requested
    )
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

    snapshot_records = [record for _, record in snapshots]
    snapshot_main_actor_publish_elapsed_ms_max = max_value(
        snapshot_records,
        "snapshot_main_actor_publish_elapsed_ms",
    )
    append_max_metric_failure(
        failures,
        metric_name="snapshot_main_actor_publish_elapsed_ms_max",
        value=snapshot_main_actor_publish_elapsed_ms_max,
        limit=args.max_snapshot_main_actor_publish_ms,
    )
    one_line_violation_max = max_value(snapshot_records + completed, "one_line_violation_count")
    if args.require_one_line_clean and (one_line_violation_max is None or one_line_violation_max != 0):
        failures.append(f"one_line_violation_count_{one_line_violation_max}")

    accepted_live_accuracy_policies = {
        "stable_rows_only",
        "playback_visible_recognizing_rows",
    }
    live_accuracy_policy_snapshot_count = sum(
        1
        for record in snapshot_records
        if string_field(record, "live_accuracy_policy") in accepted_live_accuracy_policies
    )
    live_accuracy_policy_missing_count = sum(
        1 for record in snapshot_records if not string_field(record, "live_accuracy_policy")
    )
    live_accuracy_policy_invalid_values = sorted(
        {
            string_field(record, "live_accuracy_policy")
            for record in snapshot_records
            if string_field(record, "live_accuracy_policy")
            and string_field(record, "live_accuracy_policy") not in accepted_live_accuracy_policies
        }
    )
    published_recognizing_row_count_values = [
        value
        for record in snapshot_records
        for value in (numeric_int(record, "published_recognizing_row_count"),)
        if value is not None
    ]
    published_recognizing_row_count_max = (
        max(published_recognizing_row_count_values)
        if published_recognizing_row_count_values
        else None
    )
    published_recognizing_row_count_missing_count = sum(
        1 for record in snapshot_records if numeric_int(record, "published_recognizing_row_count") is None
    )
    recognizing_row_count_values = [
        value
        for record in snapshot_records
        for value in (numeric_int(record, "recognizing_row_count"),)
        if value is not None
    ]
    recognizing_row_count_max = max(recognizing_row_count_values) if recognizing_row_count_values else None
    recognizing_rows_hidden_for_accuracy_values = [
        value
        for record in snapshot_records
        for value in (numeric_int(record, "recognizing_rows_hidden_for_accuracy"),)
        if value is not None
    ]
    recognizing_rows_hidden_for_accuracy_max = (
        max(recognizing_rows_hidden_for_accuracy_values)
        if recognizing_rows_hidden_for_accuracy_values
        else None
    )
    recognizing_rows_hidden_for_accuracy_missing_count = sum(
        1
        for record in snapshot_records
        if numeric_int(record, "recognizing_rows_hidden_for_accuracy") is None
    )
    recognizing_rows_hidden_for_accuracy_violation_count = 0
    published_recognizing_row_count_violation_count = 0
    for record in snapshot_records:
        recognizing_count = numeric_int(record, "recognizing_row_count")
        hidden_count = numeric_int(record, "recognizing_rows_hidden_for_accuracy")
        published_count = numeric_int(record, "published_recognizing_row_count")
        policy = string_field(record, "live_accuracy_policy")
        playback_active = bool_field(record, "playback_active") is True
        allows_live_recognizing = policy == "playback_visible_recognizing_rows" and playback_active
        if published_count is not None and published_count > 0 and not allows_live_recognizing:
            published_recognizing_row_count_violation_count += 1
        if recognizing_count is None or hidden_count is None:
            continue
        if allows_live_recognizing:
            visible_count = max(0, published_count or 0)
            if recognizing_count > hidden_count + visible_count:
                recognizing_rows_hidden_for_accuracy_violation_count += 1
        elif recognizing_count > hidden_count:
            recognizing_rows_hidden_for_accuracy_violation_count += 1
    if args.require_accuracy_first_live_publish:
        if not snapshot_records:
            failures.append("missing_whisper_progressive_review_snapshot")
        if live_accuracy_policy_missing_count:
            failures.append(
                f"missing_live_accuracy_policy_count_{live_accuracy_policy_missing_count}"
            )
        if live_accuracy_policy_invalid_values:
            failures.append(
                "live_accuracy_policy_not_allowed_"
                + "_".join(live_accuracy_policy_invalid_values)
            )
        if published_recognizing_row_count_missing_count:
            failures.append(
                "missing_published_recognizing_row_count_"
                f"count_{published_recognizing_row_count_missing_count}"
            )
        elif published_recognizing_row_count_violation_count:
            failures.append(
                "published_recognizing_row_count_max_"
                f"{published_recognizing_row_count_max}"
            )
        if recognizing_rows_hidden_for_accuracy_missing_count:
            failures.append(
                "missing_recognizing_rows_hidden_for_accuracy_"
                f"count_{recognizing_rows_hidden_for_accuracy_missing_count}"
            )
        if recognizing_rows_hidden_for_accuracy_violation_count:
            failures.append(
                "recognizing_rows_hidden_for_accuracy_violation_count_"
                f"{recognizing_rows_hidden_for_accuracy_violation_count}"
            )

    playback_stutter_status = string_field(latest_completed, "playback_stutter_status") if latest_completed else ""
    scrub_stutter_status = string_field(latest_completed, "scrub_stutter_status") if latest_completed else ""
    playback_ready_sample_count = (
        numeric_int(latest_completed, "playback_ready_sample_count") if latest_completed else None
    )
    playback_frame_progressed_count = (
        numeric_int(latest_completed, "playback_frame_progressed_count") if latest_completed else None
    )
    playback_time_delta_max_sec = (
        numeric_float(latest_completed, "playback_time_delta_max_sec") if latest_completed else None
    )
    edit_responsiveness_sample_count = (
        numeric_int(latest_completed, "edit_responsiveness_sample_count") if latest_completed else None
    )
    edit_responsiveness_p95_ms = (
        numeric_float(latest_completed, "edit_responsiveness_p95_ms") if latest_completed else None
    )
    seek_responsiveness_sample_count = (
        numeric_int(latest_completed, "seek_responsiveness_sample_count") if latest_completed else None
    )
    seek_responsiveness_p95_ms = (
        numeric_float(latest_completed, "seek_responsiveness_p95_ms") if latest_completed else None
    )
    playback_toggle_sample_count = (
        numeric_int(latest_completed, "playback_toggle_sample_count") if latest_completed else None
    )
    playback_toggle_responsiveness_p95_ms = (
        numeric_float(latest_completed, "playback_toggle_responsiveness_p95_ms") if latest_completed else None
    )
    playback_toggle_start_command_sample_count = (
        numeric_int(latest_completed, "playback_toggle_start_command_sample_count") if latest_completed else None
    )
    playback_toggle_start_command_p95_ms = (
        numeric_float(latest_completed, "playback_toggle_start_command_p95_ms") if latest_completed else None
    )
    playback_frame_progress_wait_sample_count = (
        numeric_int(latest_completed, "playback_frame_progress_wait_sample_count") if latest_completed else None
    )
    playback_frame_progress_wait_p95_ms = (
        numeric_float(latest_completed, "playback_frame_progress_wait_p95_ms") if latest_completed else None
    )
    main_actor_heartbeat_sample_count = (
        numeric_int(latest_completed, "main_actor_heartbeat_sample_count") if latest_completed else None
    )
    main_actor_heartbeat_p95_ms = (
        numeric_float(latest_completed, "main_actor_heartbeat_p95_ms") if latest_completed else None
    )
    main_actor_heartbeat_max_ms = (
        numeric_float(latest_completed, "main_actor_heartbeat_max_ms") if latest_completed else None
    )
    if args.require_playback_edit_measured:
        if playback_stutter_status != "measured_ok":
            failures.append(f"playback_stutter_status_{playback_stutter_status or 'missing'}")
        if scrub_stutter_status != "measured_ok":
            failures.append(f"scrub_stutter_status_{scrub_stutter_status or 'missing'}")
        if playback_ready_sample_count is None or playback_ready_sample_count <= 0:
            failures.append(f"playback_ready_sample_count_{playback_ready_sample_count}")
        if playback_frame_progressed_count is None or playback_frame_progressed_count <= 0:
            failures.append(f"playback_frame_progressed_count_{playback_frame_progressed_count}")
        if playback_time_delta_max_sec is None or playback_time_delta_max_sec <= 0:
            failures.append(f"playback_time_delta_max_sec_{playback_time_delta_max_sec}")
        if edit_responsiveness_sample_count is None or edit_responsiveness_sample_count <= 0:
            failures.append(f"edit_responsiveness_sample_count_{edit_responsiveness_sample_count}")
        if edit_responsiveness_p95_ms is None:
            failures.append("missing_edit_responsiveness_p95_ms")
        if main_actor_heartbeat_sample_count is None or main_actor_heartbeat_sample_count <= 0:
            failures.append(f"main_actor_heartbeat_sample_count_{main_actor_heartbeat_sample_count}")
        if main_actor_heartbeat_p95_ms is None:
            failures.append("missing_main_actor_heartbeat_p95_ms")
        if main_actor_heartbeat_max_ms is None:
            failures.append("missing_main_actor_heartbeat_max_ms")
    append_max_metric_failure(
        failures,
        metric_name="edit_responsiveness_p95_ms",
        value=edit_responsiveness_p95_ms,
        limit=args.max_edit_responsiveness_p95_ms,
    )
    append_max_metric_failure(
        failures,
        metric_name="seek_responsiveness_p95_ms",
        value=seek_responsiveness_p95_ms,
        limit=args.max_seek_responsiveness_p95_ms,
    )
    append_max_metric_failure(
        failures,
        metric_name="playback_toggle_responsiveness_p95_ms",
        value=playback_toggle_responsiveness_p95_ms,
        limit=args.max_playback_toggle_responsiveness_p95_ms,
    )
    append_max_metric_failure(
        failures,
        metric_name="playback_toggle_start_command_p95_ms",
        value=playback_toggle_start_command_p95_ms,
        limit=args.max_playback_toggle_start_command_p95_ms,
    )
    append_max_metric_failure(
        failures,
        metric_name="main_actor_heartbeat_p95_ms",
        value=main_actor_heartbeat_p95_ms,
        limit=args.max_main_actor_heartbeat_p95_ms,
    )
    append_max_metric_failure(
        failures,
        metric_name="main_actor_heartbeat_max_ms",
        value=main_actor_heartbeat_max_ms,
        limit=args.max_main_actor_heartbeat_max_ms,
    )

    resource_governor_throttled_during_recognition = (
        bool_field(latest_completed, "resource_governor_throttled_during_recognition")
        if latest_completed else None
    )
    resource_governor_throttle_policy_during_recognition = (
        string_field(latest_completed, "resource_governor_throttle_policy_during_recognition")
        if latest_completed else ""
    )
    resource_governor_worker_count_during_recognition = (
        numeric_int(latest_completed, "resource_governor_worker_count_during_recognition")
        if latest_completed else None
    )
    resource_governor_playback_active_during_recognition = (
        bool_field(latest_completed, "resource_governor_playback_active_during_recognition")
        if latest_completed else None
    )
    resource_governor_edit_active_during_recognition = (
        bool_field(latest_completed, "resource_governor_edit_active_during_recognition")
        if latest_completed else None
    )
    resource_governor_memory_pressure_stage_during_recognition = (
        string_field(latest_completed, "resource_governor_memory_pressure_stage_during_recognition")
        if latest_completed else ""
    )
    runtime_batch_window_count = numeric_int(latest_completed, "runtime_batch_window_count") if latest_completed else None
    if args.require_resource_governor_throttle_during_recognition:
        if resource_governor_throttled_during_recognition is not True:
            failures.append("missing_resource_governor_throttled_during_recognition")
        if resource_governor_throttle_policy_during_recognition not in {
            "interactive_throttle",
            "memory_pressure_throttle",
        }:
            failures.append(
                "resource_governor_throttle_policy_during_recognition_"
                f"{resource_governor_throttle_policy_during_recognition or 'missing'}"
            )
        if resource_governor_worker_count_during_recognition != 1:
            failures.append(
                "resource_governor_worker_count_during_recognition_"
                f"{resource_governor_worker_count_during_recognition}"
            )
        if runtime_batch_window_count is None:
            failures.append("missing_resource_governor_runtime_batch_window_count")
        elif runtime_batch_window_count > 1:
            failures.append(f"resource_governor_throttled_batch_window_count_{runtime_batch_window_count}")
        if (
            resource_governor_throttle_policy_during_recognition == "interactive_throttle"
            and not (
                resource_governor_playback_active_during_recognition is True
                or resource_governor_edit_active_during_recognition is True
            )
        ):
            failures.append("missing_resource_governor_interactive_lane_during_recognition")
        if (
            resource_governor_throttle_policy_during_recognition == "memory_pressure_throttle"
            and resource_governor_memory_pressure_stage_during_recognition not in {"warning", "critical"}
        ):
            failures.append(
                "resource_governor_memory_pressure_stage_during_recognition_"
                f"{resource_governor_memory_pressure_stage_during_recognition or 'missing'}"
            )
    if args.require_edit_active_resource_governor:
        if resource_governor_throttled_during_recognition is not True:
            failures.append("missing_edit_active_resource_governor_throttle")
        if resource_governor_throttle_policy_during_recognition != "interactive_throttle":
            failures.append(
                "edit_active_resource_governor_policy_"
                f"{resource_governor_throttle_policy_during_recognition or 'missing'}"
            )
        if resource_governor_worker_count_during_recognition != 1:
            failures.append(
                "edit_active_resource_governor_worker_count_"
                f"{resource_governor_worker_count_during_recognition}"
            )
        if resource_governor_edit_active_during_recognition is not True:
            failures.append("missing_resource_governor_edit_active_during_recognition")
    if args.require_memory_pressure_resource_governor:
        if resource_governor_throttled_during_recognition is not True:
            failures.append("missing_memory_pressure_resource_governor_throttle")
        if resource_governor_throttle_policy_during_recognition != "memory_pressure_throttle":
            failures.append(
                "memory_pressure_resource_governor_policy_"
                f"{resource_governor_throttle_policy_during_recognition or 'missing'}"
            )
        if resource_governor_worker_count_during_recognition != 1:
            failures.append(
                "memory_pressure_resource_governor_worker_count_"
                f"{resource_governor_worker_count_during_recognition}"
            )
        if resource_governor_memory_pressure_stage_during_recognition not in {"warning", "critical"}:
            failures.append(
                "memory_pressure_resource_governor_stage_"
                f"{resource_governor_memory_pressure_stage_during_recognition or 'missing'}"
            )

    physical_memory_bytes = numeric_int(latest_completed, "physical_memory_bytes") if latest_completed else None
    available_memory_start_bytes = (
        numeric_int(latest_completed, "available_memory_start_bytes") if latest_completed else None
    )
    available_memory_end_bytes = (
        numeric_int(latest_completed, "available_memory_end_bytes") if latest_completed else None
    )
    available_memory_ratio_start = (
        numeric_float(latest_completed, "available_memory_ratio_start") if latest_completed else None
    )
    available_memory_ratio_end = (
        numeric_float(latest_completed, "available_memory_ratio_end") if latest_completed else None
    )
    process_rss_start_bytes = (
        numeric_int(latest_completed, "process_rss_start_bytes") if latest_completed else None
    )
    process_rss_end_bytes = numeric_int(latest_completed, "process_rss_end_bytes") if latest_completed else None
    process_rss_peak_bytes = numeric_int(latest_completed, "process_rss_peak_bytes") if latest_completed else None
    peak_memory_mb = numeric_float(latest_completed, "peak_memory_mb") if latest_completed else None
    memory_peak_sample_source = string_field(latest_completed, "memory_peak_sample_source") if latest_completed else ""
    process_cpu_percent_end = numeric_float(latest_completed, "process_cpu_percent_end") if latest_completed else None
    memory_pressure_stage_start = (
        string_field(latest_completed, "memory_pressure_stage_start") if latest_completed else ""
    )
    memory_pressure_stage_end = (
        string_field(latest_completed, "memory_pressure_stage_end") if latest_completed else ""
    )
    whisperkit_runtime_cache_released = (
        bool_field(latest_completed, "whisperkit_runtime_cache_released") if latest_completed else None
    )
    whisperkit_runtime_cache_release_status = (
        string_field(latest_completed, "whisperkit_runtime_cache_release_status") if latest_completed else ""
    )
    whisperkit_runtime_cache_release_trigger = (
        string_field(latest_completed, "whisperkit_runtime_cache_release_trigger") if latest_completed else ""
    )
    whisperkit_runtime_cache_release_memory_pressure_stage = (
        string_field(latest_completed, "whisperkit_runtime_cache_release_memory_pressure_stage")
        if latest_completed else ""
    )
    whisperkit_runtime_cache_release_memory_pressure_stage_before = (
        string_field(latest_completed, "whisperkit_runtime_cache_release_memory_pressure_stage_before")
        if latest_completed else ""
    )
    whisperkit_runtime_cache_release_deleted_model_files = (
        bool_field(latest_completed, "whisperkit_runtime_cache_release_deleted_model_files")
        if latest_completed else None
    )
    battery_level_start = numeric_float(latest_completed, "battery_level_start") if latest_completed else None
    battery_level_end = numeric_float(latest_completed, "battery_level_end") if latest_completed else None
    battery_delta_percent = numeric_float(latest_completed, "battery_delta_percent") if latest_completed else None
    battery_level_status = string_field(latest_completed, "battery_level_status") if latest_completed else ""
    battery_state_start = string_field(latest_completed, "battery_state_start") if latest_completed else ""
    battery_state_end = string_field(latest_completed, "battery_state_end") if latest_completed else ""
    thermal_state_start = string_field(latest_completed, "thermal_state_start") if latest_completed else ""
    thermal_state_end = string_field(latest_completed, "thermal_state_end") if latest_completed else ""
    thermal_state_max = string_field(latest_completed, "thermal_state_max") if latest_completed else ""
    require_memory_pressure_evidence = (
        args.require_connected_device_resource_proof
        or args.require_connected_device_memory_pressure_evidence
    )
    if require_memory_pressure_evidence:
        if physical_memory_bytes is None or physical_memory_bytes <= 0:
            failures.append(f"physical_memory_bytes_{physical_memory_bytes}")
        if available_memory_start_bytes is None or available_memory_start_bytes <= 0:
            failures.append(f"available_memory_start_bytes_{available_memory_start_bytes}")
        if available_memory_end_bytes is None or available_memory_end_bytes <= 0:
            failures.append(f"available_memory_end_bytes_{available_memory_end_bytes}")
        if not is_ratio(available_memory_ratio_start):
            failures.append(f"available_memory_ratio_start_{available_memory_ratio_start}")
        if not is_ratio(available_memory_ratio_end):
            failures.append(f"available_memory_ratio_end_{available_memory_ratio_end}")
        if process_rss_start_bytes is None or process_rss_start_bytes <= 0:
            failures.append(f"process_rss_start_bytes_{process_rss_start_bytes}")
        if process_rss_end_bytes is None or process_rss_end_bytes <= 0:
            failures.append(f"process_rss_end_bytes_{process_rss_end_bytes}")
        if process_rss_peak_bytes is None or process_rss_peak_bytes <= 0:
            failures.append(f"process_rss_peak_bytes_{process_rss_peak_bytes}")
        elif (
            process_rss_start_bytes is not None
            and process_rss_end_bytes is not None
            and process_rss_peak_bytes < max(process_rss_start_bytes, process_rss_end_bytes)
        ):
            failures.append("process_rss_peak_below_start_or_end")
        if peak_memory_mb is None or peak_memory_mb <= 0:
            failures.append(f"peak_memory_mb_{peak_memory_mb}")
        if memory_peak_sample_source != "start_end_process_rss":
            failures.append(f"memory_peak_sample_source_{memory_peak_sample_source or 'missing'}")
        if process_cpu_percent_end is None or process_cpu_percent_end < 0:
            failures.append(f"process_cpu_percent_end_{process_cpu_percent_end}")
        if memory_pressure_stage_start not in {"normal", "warning", "critical"}:
            failures.append(f"memory_pressure_stage_start_{memory_pressure_stage_start or 'missing'}")
        if memory_pressure_stage_end not in {"normal", "warning", "critical"}:
            failures.append(f"memory_pressure_stage_end_{memory_pressure_stage_end or 'missing'}")
    if args.require_connected_device_resource_proof:
        if not is_ratio(battery_level_start):
            failures.append(f"battery_level_start_{battery_level_start}")
        if not is_ratio(battery_level_end):
            failures.append(f"battery_level_end_{battery_level_end}")
        if battery_delta_percent is None:
            failures.append("missing_battery_delta_percent")
        if battery_level_status != "sampled":
            failures.append(f"battery_level_status_{battery_level_status or 'missing'}")
        if not is_known_state(battery_state_start, {"unplugged", "charging", "full"}):
            failures.append(f"battery_state_start_{battery_state_start or 'missing'}")
        if not is_known_state(battery_state_end, {"unplugged", "charging", "full"}):
            failures.append(f"battery_state_end_{battery_state_end or 'missing'}")
        if not is_known_state(thermal_state_start, {"nominal", "fair", "serious", "critical"}):
            failures.append(f"thermal_state_start_{thermal_state_start or 'missing'}")
        if not is_known_state(thermal_state_end, {"nominal", "fair", "serious", "critical"}):
            failures.append(f"thermal_state_end_{thermal_state_end or 'missing'}")
        if not is_known_state(thermal_state_max, {"nominal", "fair", "serious", "critical"}):
            failures.append(f"thermal_state_max_{thermal_state_max or 'missing'}")
    if args.max_memory_pressure_stage is not None:
        max_allowed_memory_pressure = MEMORY_PRESSURE_ORDER[args.max_memory_pressure_stage]
        observed_memory_pressure = MEMORY_PRESSURE_ORDER.get(memory_pressure_stage_end)
        if observed_memory_pressure is None:
            failures.append(f"memory_pressure_stage_end_{memory_pressure_stage_end or 'missing'}")
        elif observed_memory_pressure > max_allowed_memory_pressure:
            failures.append(
                "memory_pressure_stage_end_too_high_"
                f"value_{memory_pressure_stage_end}_max_{args.max_memory_pressure_stage}"
            )
    if args.require_whisperkit_runtime_cache_release_under_memory_pressure:
        if whisperkit_runtime_cache_released is not True:
            failures.append("missing_whisperkit_runtime_cache_released")
        if whisperkit_runtime_cache_release_status != "released":
            failures.append(
                "whisperkit_runtime_cache_release_status_"
                f"{whisperkit_runtime_cache_release_status or 'missing'}"
            )
        if not whisperkit_runtime_cache_release_trigger:
            failures.append("missing_whisperkit_runtime_cache_release_trigger")
        if whisperkit_runtime_cache_release_memory_pressure_stage not in {"warning", "critical"}:
            failures.append(
                "whisperkit_runtime_cache_release_memory_pressure_stage_"
                f"{whisperkit_runtime_cache_release_memory_pressure_stage or 'missing'}"
            )
        if whisperkit_runtime_cache_release_memory_pressure_stage_before not in {"warning", "critical"}:
            failures.append(
                "whisperkit_runtime_cache_release_memory_pressure_stage_before_"
                f"{whisperkit_runtime_cache_release_memory_pressure_stage_before or 'missing'}"
            )
        if whisperkit_runtime_cache_release_deleted_model_files is not False:
            failures.append(
                "whisperkit_runtime_cache_release_deleted_model_files_"
                f"{whisperkit_runtime_cache_release_deleted_model_files}"
            )

    vad_status = string_field(latest_completed, "vad_status") if latest_completed else ""
    vad_runtime_status = string_field(latest_completed, "vad_runtime_status") if latest_completed else ""
    runtime_vad_elapsed_sec = numeric_float(latest_completed, "runtime_vad_elapsed_sec") if latest_completed else None
    vad_segment_count = numeric_int(latest_completed, "vad_segment_count") if latest_completed else None
    completed_vad_policy = record_vad_policy(latest_completed)
    expected_vad_policy = normalize_vad_policy(args.expect_vad_policy)
    if expected_vad_policy:
        if not completed_vad_policy:
            failures.append("vad_policy_missing")
        elif completed_vad_policy != expected_vad_policy:
            failures.append(f"vad_policy_{completed_vad_policy}_expected_{expected_vad_policy}")
    if args.require_vad_runtime_evidence:
        if vad_status != "complete":
            failures.append(f"vad_status_{vad_status or 'missing'}")
        if vad_runtime_status and vad_runtime_status != "complete":
            failures.append(f"vad_runtime_status_{vad_runtime_status}")
        if runtime_vad_elapsed_sec is None or runtime_vad_elapsed_sec <= 0:
            failures.append(f"runtime_vad_elapsed_sec_{runtime_vad_elapsed_sec}")
        if vad_segment_count is None or vad_segment_count < 0:
            failures.append(f"vad_segment_count_{vad_segment_count}")

    patch_snapshots = [
        record
        for _, record in snapshots
        if string_field(record, "subtitle_patch_publish_mode") == "id_diff_reuse_skip_noop"
    ]
    patch_noop_snapshots = [
        record
        for record in patch_snapshots
        if bool_field(record, "subtitle_patch_noop") is True
    ]
    patch_changed_or_inserted_snapshots = [
        record
        for record in patch_snapshots
        if (numeric_int(record, "subtitle_patch_changed_count") or 0) > 0
        or (numeric_int(record, "subtitle_patch_inserted_count") or 0) > 0
        or (numeric_int(record, "subtitle_patch_removed_count") or 0) > 0
    ]
    patch_invalid_count = 0
    for record in patch_snapshots:
        required_counts = [
            "subtitle_patch_reused_count",
            "subtitle_patch_changed_count",
            "subtitle_patch_inserted_count",
            "subtitle_patch_removed_count",
        ]
        if any(numeric_int(record, name) is None for name in required_counts):
            patch_invalid_count += 1
            continue
        noop = bool_field(record, "subtitle_patch_noop")
        applied = bool_field(record, "subtitle_patch_applied")
        if noop is None or applied is None or noop == applied:
            patch_invalid_count += 1
    if args.require_subtitle_patch_publish:
        if not patch_snapshots:
            failures.append("missing_subtitle_patch_publish_snapshot")
        if patch_invalid_count:
            failures.append(f"invalid_subtitle_patch_publish_snapshot_count_{patch_invalid_count}")
        if not patch_changed_or_inserted_snapshots:
            failures.append("missing_subtitle_patch_changed_or_inserted_snapshot")

    stt2_runtime_status = string_field(latest_completed, "stt2_runtime_status") if latest_completed else ""
    stt2_status = string_field(latest_completed, "stt2_status") if latest_completed else ""
    stt2_latency_sec = numeric_float(latest_completed, "stt2_latency_sec") if latest_completed else None
    stt2_memory_bytes_peak = numeric_int(latest_completed, "stt2_memory_bytes_peak") if latest_completed else None
    stt2_snapshot_count = numeric_int(latest_completed, "stt2_snapshot_count") if latest_completed else None
    stt2_recognized_subtitle_count = (
        numeric_int(latest_completed, "stt2_recognized_subtitle_count") if latest_completed else None
    )
    stt2_worker_count = numeric_int(latest_completed, "stt2_worker_count") if latest_completed else None
    stt2_benchmark_status = string_field(latest_completed, "stt2_benchmark_status") if latest_completed else ""
    stt2_release_gate = string_field(latest_completed, "stt2_release_gate") if latest_completed else ""
    stt2_download_elapsed_sec = (
        numeric_float(latest_completed, "stt2_download_elapsed_sec") if latest_completed else None
    )
    stt2_prepare_elapsed_sec = (
        numeric_float(latest_completed, "stt2_prepare_elapsed_sec") if latest_completed else None
    )
    stt2_whisperkit_prepare_elapsed_sec = (
        numeric_float(latest_completed, "stt2_whisperkit_prepare_elapsed_sec") if latest_completed else None
    )
    stt2_whisperkit_cache_hit = (
        bool_field(latest_completed, "stt2_whisperkit_cache_hit") if latest_completed else None
    )
    stt2_dedicated_prewarm_status = (
        string_field(latest_completed, "stt2_dedicated_prewarm_status") if latest_completed else ""
    )
    stt2_prepare_mitigation_policy = (
        string_field(latest_completed, "stt2_prepare_mitigation_policy") if latest_completed else ""
    )
    stt2_prepare_mitigation_status = (
        string_field(latest_completed, "stt2_prepare_mitigation_status") if latest_completed else ""
    )
    stt2_selected_source_ratio = (
        numeric_float(latest_completed, "stt2_selected_source_ratio") if latest_completed else None
    )
    stt2_event_ok = any(field(record, "status") == "ok" for record in stt2_candidate_completed)
    if args.require_stt2_candidate_executed:
        if not requested_stt2_execute:
            failures.append("missing_requested_stt2_candidate_execute_true")
        if not stt2_event_ok:
            failures.append("missing_stt2_candidate_completed_event")
        if stt2_candidate_failed:
            failures.append(f"stt2_candidate_failed_event_count_{len(stt2_candidate_failed)}")
        if stt2_runtime_status != "complete":
            failures.append(f"stt2_runtime_status_{stt2_runtime_status or 'missing'}")
        if stt2_status != "complete":
            failures.append(f"stt2_status_{stt2_status or 'missing'}")
        if stt2_benchmark_status != "ok":
            failures.append(f"stt2_benchmark_status_{stt2_benchmark_status or 'missing'}")
        if stt2_latency_sec is None or stt2_latency_sec <= 0:
            failures.append("missing_positive_stt2_latency_sec")
        if stt2_memory_bytes_peak is None or stt2_memory_bytes_peak <= 0:
            failures.append("missing_positive_stt2_memory_bytes_peak")
        if stt2_snapshot_count is None or stt2_snapshot_count <= 0:
            failures.append("missing_positive_stt2_snapshot_count")
        if stt2_recognized_subtitle_count is None or stt2_recognized_subtitle_count <= 0:
            failures.append("missing_positive_stt2_recognized_subtitle_count")
        if stt2_worker_count is None or stt2_worker_count <= 0:
            failures.append("missing_positive_stt2_worker_count")

    final_assembly_status = string_field(latest_completed, "final_assembly_status") if latest_completed else ""
    final_assembly_output_policy = (
        string_field(latest_completed, "final_assembly_output_policy") if latest_completed else ""
    )
    selected_source_behavior_status = (
        string_field(latest_completed, "selected_source_behavior_status") if latest_completed else ""
    )
    selected_source_decision_count = (
        numeric_int(latest_completed, "selected_source_decision_count") if latest_completed else None
    )
    stt2_vad_alignment_status = (
        string_field(latest_completed, "stt2_vad_alignment_status") if latest_completed else ""
    )
    stt2_vad_alignment_max_error_sec = (
        numeric_float(latest_completed, "stt2_vad_alignment_max_error_sec") if latest_completed else None
    )
    if args.require_high_tier_final_assembly_selection_proof:
        if stt2_release_gate == "proof_only_benchmark":
            failures.append("stt2_release_gate_proof_only_benchmark")
        if final_assembly_status != "complete":
            failures.append(f"final_assembly_status_{final_assembly_status or 'missing'}")
        if final_assembly_output_policy != "stt1_protected_stt2_vad_aligned_patch":
            failures.append(
                "final_assembly_output_policy_"
                f"{final_assembly_output_policy or 'missing'}"
            )
        if selected_source_behavior_status != "ok":
            failures.append(
                "selected_source_behavior_status_"
                f"{selected_source_behavior_status or 'missing'}"
            )
        if selected_source_decision_count is None or selected_source_decision_count <= 0:
            failures.append(f"selected_source_decision_count_{selected_source_decision_count}")
        if stt2_selected_source_ratio is None or not 0 < stt2_selected_source_ratio <= 1:
            failures.append(f"stt2_selected_source_ratio_{stt2_selected_source_ratio}")
        if stt2_vad_alignment_status != "ok":
            failures.append(f"stt2_vad_alignment_status_{stt2_vad_alignment_status or 'missing'}")
        if (
            stt2_vad_alignment_max_error_sec is None
            or stt2_vad_alignment_max_error_sec < 0
            or stt2_vad_alignment_max_error_sec > args.max_stt2_vad_alignment_error_sec
        ):
            failures.append(f"stt2_vad_alignment_max_error_sec_{stt2_vad_alignment_max_error_sec}")

    summary = {
        "log": str(args.log),
        "record_count": len(records),
        "requested_count": len(requested),
        "requested_stt2_execute": requested_stt2_execute,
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
        "recognition_completed_count": len(recognition_completed),
        "model_install_checksum_source_event": model_install_checksum_source_event,
        "model_install_checksum_source": model_install_checksum_source,
        "model_install_checksum_algorithm": model_install_checksum_algorithm,
        "model_install_actual_checksum": model_install_actual_checksum,
        "model_install_actual_checksum_valid": is_sha256_hex(model_install_actual_checksum),
        "model_install_actual_byte_count": model_install_actual_byte_count,
        "model_install_local_path": model_install_local_path,
        "model_install_local_path_tail": model_install_local_path_tail,
        "completed_protected_row_count": numeric_int(latest_completed, "protected_row_count") if latest_completed else None,
        "completed_edited_text_hash_matched": completed_hash_matched,
        "progressive_update_count": progressive_update_count,
        "progress_visible_snapshot_count": len(progress_visible_records),
        "completed_progress_visible": completed_progress_visible,
        "one_line_violation_count_max": one_line_violation_max,
        "live_accuracy_policy_snapshot_count": live_accuracy_policy_snapshot_count,
        "live_accuracy_policy_missing_count": live_accuracy_policy_missing_count,
        "live_accuracy_policy_invalid_values": live_accuracy_policy_invalid_values,
        "published_recognizing_row_count_max": published_recognizing_row_count_max,
        "published_recognizing_row_count_missing_count": (
            published_recognizing_row_count_missing_count
        ),
        "published_recognizing_row_count_violation_count": (
            published_recognizing_row_count_violation_count
        ),
        "recognizing_row_count_max": recognizing_row_count_max,
        "recognizing_rows_hidden_for_accuracy_max": (
            recognizing_rows_hidden_for_accuracy_max
        ),
        "recognizing_rows_hidden_for_accuracy_missing_count": (
            recognizing_rows_hidden_for_accuracy_missing_count
        ),
        "recognizing_rows_hidden_for_accuracy_violation_count": (
            recognizing_rows_hidden_for_accuracy_violation_count
        ),
        "snapshot_main_actor_publish_elapsed_ms_max": snapshot_main_actor_publish_elapsed_ms_max,
        "subtitle_count": numeric_int(latest_completed, "subtitle_count") if latest_completed else None,
        "recognized_subtitle_count": numeric_int(latest_completed, "recognized_subtitle_count") if latest_completed else None,
        "completed_placeholder_gap_count": numeric_int(latest_completed, "placeholder_gap_count") if latest_completed else None,
        "hypothesis_transcript_status": string_field(latest_completed, "hypothesis_transcript_status") if latest_completed else "",
        "hypothesis_transcript_filename": string_field(latest_completed, "hypothesis_transcript_filename") if latest_completed else "",
        "hypothesis_transcript_sha256": string_field(latest_completed, "hypothesis_transcript_sha256") if latest_completed else "",
        "hypothesis_transcript_utf8_byte_count": numeric_int(latest_completed, "hypothesis_transcript_utf8_byte_count") if latest_completed else None,
        "hypothesis_transcript_row_count": numeric_int(latest_completed, "hypothesis_transcript_row_count") if latest_completed else None,
        "hypothesis_timed_transcript_filename": string_field(latest_completed, "hypothesis_timed_transcript_filename") if latest_completed else "",
        "hypothesis_timed_transcript_sha256": string_field(latest_completed, "hypothesis_timed_transcript_sha256") if latest_completed else "",
        "hypothesis_timed_transcript_byte_count": numeric_int(latest_completed, "hypothesis_timed_transcript_byte_count") if latest_completed else None,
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
        "runtime_batch_window_count": runtime_batch_window_count,
        "whisper_full_pipeline_elapsed_sec": numeric_float(latest_completed, "whisper_full_pipeline_elapsed_sec") if latest_completed else None,
        "whisper_real_time_factor": numeric_float(latest_completed, "whisper_real_time_factor") if latest_completed else None,
        "playback_stutter_status": playback_stutter_status,
        "scrub_stutter_status": scrub_stutter_status,
        "playback_ready_sample_count": playback_ready_sample_count,
        "playback_frame_progressed_count": playback_frame_progressed_count,
        "playback_time_delta_max_sec": playback_time_delta_max_sec,
        "edit_responsiveness_sample_count": edit_responsiveness_sample_count,
        "edit_responsiveness_p95_ms": edit_responsiveness_p95_ms,
        "seek_responsiveness_sample_count": seek_responsiveness_sample_count,
        "seek_responsiveness_p95_ms": seek_responsiveness_p95_ms,
        "playback_toggle_sample_count": playback_toggle_sample_count,
        "playback_toggle_responsiveness_p95_ms": playback_toggle_responsiveness_p95_ms,
        "playback_toggle_start_command_sample_count": playback_toggle_start_command_sample_count,
        "playback_toggle_start_command_p95_ms": playback_toggle_start_command_p95_ms,
        "playback_frame_progress_wait_sample_count": playback_frame_progress_wait_sample_count,
        "playback_frame_progress_wait_p95_ms": playback_frame_progress_wait_p95_ms,
        "main_actor_heartbeat_sample_count": main_actor_heartbeat_sample_count,
        "main_actor_heartbeat_p95_ms": main_actor_heartbeat_p95_ms,
        "main_actor_heartbeat_max_ms": main_actor_heartbeat_max_ms,
        "resource_governor_throttled_during_recognition": resource_governor_throttled_during_recognition,
        "resource_governor_throttle_policy_during_recognition": (
            resource_governor_throttle_policy_during_recognition
        ),
        "resource_governor_worker_count_during_recognition": (
            resource_governor_worker_count_during_recognition
        ),
        "resource_governor_playback_active_during_recognition": (
            resource_governor_playback_active_during_recognition
        ),
        "resource_governor_edit_active_during_recognition": (
            resource_governor_edit_active_during_recognition
        ),
        "physical_memory_bytes": physical_memory_bytes,
        "available_memory_start_bytes": available_memory_start_bytes,
        "available_memory_end_bytes": available_memory_end_bytes,
        "available_memory_ratio_start": available_memory_ratio_start,
        "available_memory_ratio_end": available_memory_ratio_end,
        "process_rss_start_bytes": process_rss_start_bytes,
        "process_rss_end_bytes": process_rss_end_bytes,
        "process_rss_peak_bytes": process_rss_peak_bytes,
        "peak_memory_mb": peak_memory_mb,
        "memory_peak_sample_source": memory_peak_sample_source,
        "process_cpu_percent_end": process_cpu_percent_end,
        "memory_pressure_stage_start": memory_pressure_stage_start,
        "memory_pressure_stage_end": memory_pressure_stage_end,
        "whisperkit_runtime_cache_released": whisperkit_runtime_cache_released,
        "whisperkit_runtime_cache_release_status": whisperkit_runtime_cache_release_status,
        "whisperkit_runtime_cache_release_trigger": whisperkit_runtime_cache_release_trigger,
        "whisperkit_runtime_cache_release_memory_pressure_stage": (
            whisperkit_runtime_cache_release_memory_pressure_stage
        ),
        "whisperkit_runtime_cache_release_memory_pressure_stage_before": (
            whisperkit_runtime_cache_release_memory_pressure_stage_before
        ),
        "whisperkit_runtime_cache_release_deleted_model_files": (
            whisperkit_runtime_cache_release_deleted_model_files
        ),
        "resource_governor_memory_pressure_stage_during_recognition": (
            resource_governor_memory_pressure_stage_during_recognition
        ),
        "battery_level_start": battery_level_start,
        "battery_level_end": battery_level_end,
        "battery_delta_percent": battery_delta_percent,
        "battery_level_status": battery_level_status,
        "battery_state_start": battery_state_start,
        "battery_state_end": battery_state_end,
        "thermal_state_start": thermal_state_start,
        "thermal_state_end": thermal_state_end,
        "thermal_state_max": thermal_state_max,
        "vad_status": vad_status,
        "vad_runtime_status": vad_runtime_status,
        "vad_policy": completed_vad_policy,
        "expected_vad_policy": expected_vad_policy,
        "runtime_vad_elapsed_sec": runtime_vad_elapsed_sec,
        "vad_segment_count": vad_segment_count,
        "subtitle_patch_snapshot_count": len(patch_snapshots),
        "subtitle_patch_noop_snapshot_count": len(patch_noop_snapshots),
        "subtitle_patch_changed_or_inserted_snapshot_count": len(patch_changed_or_inserted_snapshots),
        "subtitle_patch_invalid_snapshot_count": patch_invalid_count,
        "stt2_candidate_completed_count": len(stt2_candidate_completed),
        "stt2_candidate_failed_count": len(stt2_candidate_failed),
        "stt2_runtime_status": stt2_runtime_status,
        "stt2_status": stt2_status,
        "stt2_benchmark_status": stt2_benchmark_status,
        "stt2_release_gate": stt2_release_gate,
        "stt2_latency_sec": stt2_latency_sec,
        "stt2_download_elapsed_sec": stt2_download_elapsed_sec,
        "stt2_prepare_elapsed_sec": stt2_prepare_elapsed_sec,
        "stt2_whisperkit_prepare_elapsed_sec": stt2_whisperkit_prepare_elapsed_sec,
        "stt2_whisperkit_cache_hit": stt2_whisperkit_cache_hit,
        "stt2_dedicated_prewarm_status": stt2_dedicated_prewarm_status,
        "stt2_prepare_mitigation_policy": stt2_prepare_mitigation_policy,
        "stt2_prepare_mitigation_status": stt2_prepare_mitigation_status,
        "stt2_memory_bytes_peak": stt2_memory_bytes_peak,
        "stt2_snapshot_count": stt2_snapshot_count,
        "stt2_recognized_subtitle_count": stt2_recognized_subtitle_count,
        "stt2_worker_count": stt2_worker_count,
        "stt2_selected_source_ratio": stt2_selected_source_ratio,
        "final_assembly_status": final_assembly_status,
        "final_assembly_output_policy": final_assembly_output_policy,
        "selected_source_behavior_status": selected_source_behavior_status,
        "selected_source_decision_count": selected_source_decision_count,
        "stt2_vad_alignment_status": stt2_vad_alignment_status,
        "stt2_vad_alignment_max_error_sec": stt2_vad_alignment_max_error_sec,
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
