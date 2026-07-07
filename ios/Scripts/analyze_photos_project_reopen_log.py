#!/usr/bin/env python3
"""Classify Photos-backed project reopen proof logs."""

from __future__ import annotations

import argparse
import datetime as dt
import json
import math
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Iterable


SCHEMA = "taption.photos_project_reopen_log.v1"

TRACE_ID_FIELDS = (
    "project_open_trace_id",
    "project_open_session_id",
    "project_open_id",
    "open_trace_id",
)

NUMERIC_TIMESTAMP_FIELDS = (
    "timestamp_ms",
    "event_time_ms",
    "monotonic_ms",
    "uptime_ms",
)

TEXT_TIMESTAMP_FIELDS = (
    "timestamp",
    "event_time",
    "created_at",
)

PROJECT_FILE_EVENTS = (
    "project_loaded",
)

RECENT_PROJECT_EVENTS = (
    "recent_project_opened",
)

AUTOSAVE_RECOVERY_EVENTS = (
    "nle_multiclip_autosave_restored",
)

DIRECT_PICKER_CONTROL_EVENTS = (
    "photo_video_open_requested",
    "photo_video_loaded",
    "photo_video_batch_loaded",
)

APP_LAUNCH_EVENTS = (
    "app_launched",
)

REQUIRED_PROJECT_REOPEN_CHAIN = (
    "project_loaded",
    "project_photo_video_restore_requested",
    "project_photo_video_loaded",
    "project_photo_video_restored",
    "nle_runtime_asset_attached_or_reattached",
    "composition_rebuild_completed",
    "player_ready",
)

DIRECT_PROJECT_REOPEN_CHAIN = (
    "project_loaded",
    "project_photo_video_restore_requested",
    "project_photo_video_loaded",
    "project_photo_video_restored",
    "player_ready",
)

EVENT_ALIAS_NAMES: dict[str, tuple[str, ...]] = {
    "project_loaded": ("project_loaded",),
    "project_photo_video_restore_requested": ("project_photo_video_restore_requested",),
    "project_photo_video_loaded": ("project_photo_video_loaded",),
    "project_photo_video_restored": ("project_photo_video_restored",),
    "project_photo_video_restore_failed": ("project_photo_video_restore_failed",),
    "nle_photo_library_runtime_asset_attached": ("nle_photo_library_runtime_asset_attached",),
    "nle_photo_library_runtime_reattachment_completed": (
        "nle_photo_library_runtime_reattachment_completed",
    ),
    "nle_photo_library_runtime_reattachment_recovery_needed": (
        "nle_photo_library_runtime_reattachment_recovery_needed",
    ),
    "composition_rebuild_started": ("nle_multisource_composition_rebuild_started",),
    "composition_rebuild_completed": ("nle_multisource_composition_rebuild_completed",),
    "composition_rebuild_skipped": ("nle_multisource_composition_rebuild_skipped",),
    "composition_rebuild_failed": ("nle_multisource_composition_rebuild_failed",),
    "photo_library_access_checked": ("photo_library_access_checked",),
    "photo_library_limited_picker_presented": ("photo_library_limited_picker_presented",),
    "recent_project_opened": ("recent_project_opened",),
    "recent_project_unavailable": ("recent_project_unavailable",),
    "nle_multiclip_autosave_restored": ("nle_multiclip_autosave_restored",),
    "nle_multiclip_autosave_restore_failed": ("nle_multiclip_autosave_restore_failed",),
    "photo_video_open_requested": ("photo_video_open_requested",),
    "photo_video_loaded": ("photo_video_loaded",),
    "photo_video_batch_loaded": ("photo_video_batch_loaded",),
    "photo_video_open_failed": ("photo_video_open_failed",),
    "beta_device_test_player_ready": ("beta_device_test_player_ready",),
    "nle_multisource_player_ready": ("nle_multisource_player_ready",),
    "project_photo_video_player_ready": ("project_photo_video_player_ready",),
}


@dataclass(frozen=True)
class InvalidJSONLine:
    path: Path
    line_number: int
    message: str


@dataclass(frozen=True)
class LogEvent:
    event_name: str
    alias: str
    timestamp_ms: float | None
    trace_id: str | None
    source_path: str
    line_number: int
    record: dict[str, Any]


def merged_record(raw: dict[str, Any]) -> dict[str, Any]:
    fields = raw.get("fields")
    if isinstance(fields, dict):
        merged = dict(fields)
        merged.update(raw)
        return merged
    return raw


def load_jsonl(paths: Iterable[Path]) -> tuple[list[dict[str, Any]], list[InvalidJSONLine]]:
    records: list[dict[str, Any]] = []
    invalid_json: list[InvalidJSONLine] = []
    for path in paths:
        with path.open("r", encoding="utf-8") as handle:
            for line_number, line in enumerate(handle, start=1):
                line = line.strip()
                if not line:
                    continue
                try:
                    raw = json.loads(line)
                except json.JSONDecodeError as error:
                    invalid_json.append(InvalidJSONLine(path, line_number, error.msg))
                    continue
                if not isinstance(raw, dict):
                    continue
                record = merged_record(raw)
                record["_source_path"] = str(path)
                record["_line_number"] = line_number
                records.append(record)
    return records, invalid_json


def numeric_value(value: Any) -> float | None:
    if isinstance(value, bool):
        return None
    if isinstance(value, (int, float)):
        return float(value)
    if isinstance(value, str):
        try:
            return float(value)
        except ValueError:
            return None
    return None


def int_value(value: Any) -> int | None:
    number = numeric_value(value)
    return int(number) if number is not None else None


def bool_value(value: Any) -> bool:
    if isinstance(value, bool):
        return value
    if isinstance(value, (int, float)):
        return value != 0
    if isinstance(value, str):
        return value.lower() in {"1", "true", "yes"}
    return False


def text_value(record: dict[str, Any], field: str) -> str:
    value = record.get(field)
    return value if isinstance(value, str) else ""


def parse_iso_timestamp_ms(value: str) -> float | None:
    normalized = value.strip()
    if not normalized:
        return None
    if normalized.endswith("Z"):
        normalized = normalized[:-1] + "+00:00"
    try:
        parsed = dt.datetime.fromisoformat(normalized)
    except ValueError:
        return None
    if parsed.tzinfo is None:
        parsed = parsed.replace(tzinfo=dt.timezone.utc)
    return parsed.timestamp() * 1000.0


def timestamp_ms(record: dict[str, Any]) -> float | None:
    for field in NUMERIC_TIMESTAMP_FIELDS:
        value = numeric_value(record.get(field))
        if value is not None:
            return value

    timestamp = record.get("timestamp")
    numeric_timestamp = numeric_value(timestamp)
    if numeric_timestamp is not None:
        if abs(numeric_timestamp) >= 1_000_000_000_000:
            return numeric_timestamp
        if abs(numeric_timestamp) >= 1_000_000_000:
            return numeric_timestamp * 1000.0
        return numeric_timestamp

    for field in TEXT_TIMESTAMP_FIELDS:
        value = record.get(field)
        if isinstance(value, str):
            parsed = parse_iso_timestamp_ms(value)
            if parsed is not None:
                return parsed
    return None


def trace_id(record: dict[str, Any]) -> str | None:
    for field in TRACE_ID_FIELDS:
        value = record.get(field)
        if isinstance(value, str) and value:
            return value
    return None


def project_open_trace_id(record: dict[str, Any]) -> str | None:
    return trace_id(record)


def alias_for_event_name(event_name: str) -> str:
    for alias, names in EVENT_ALIAS_NAMES.items():
        if event_name in names:
            return alias
    return event_name


def records_to_events(records: list[dict[str, Any]]) -> list[LogEvent]:
    events: list[LogEvent] = []
    for record in records:
        event_name = text_value(record, "event") or text_value(record, "name")
        if not event_name:
            continue
        alias = alias_for_event_name(event_name)
        events.append(
            LogEvent(
                event_name=event_name,
                alias=alias,
                timestamp_ms=timestamp_ms(record),
                trace_id=trace_id(record),
                source_path=text_value(record, "_source_path"),
                line_number=int(record.get("_line_number", 0)),
                record=record,
            )
        )
    return events


def is_valid_timestamp(value: float | None) -> bool:
    return value is not None and math.isfinite(value)


def select_events(
    events: list[LogEvent],
    *,
    requested_trace_id: str | None,
    latest_trace: bool,
) -> tuple[list[LogEvent], str | None, dict[str, int], float | None, list[str]]:
    trace_counts: dict[str, int] = {}
    for event in events:
        if event.trace_id:
            trace_counts[event.trace_id] = trace_counts.get(event.trace_id, 0) + 1

    if requested_trace_id:
        return (
            [event for event in events if event.trace_id == requested_trace_id],
            requested_trace_id,
            trace_counts,
            None,
            [],
        )

    if latest_trace and trace_counts:
        launch_timestamps = [
            event.timestamp_ms
            for event in events
            if event.event_name in APP_LAUNCH_EVENTS and is_valid_timestamp(event.timestamp_ms)
        ]
        latest_app_launch_timestamp = max(launch_timestamps) if launch_timestamps else None

        def latest_timestamp(candidate: str) -> float:
            values = [
                event.timestamp_ms
                for event in events
                if event.trace_id == candidate and is_valid_timestamp(event.timestamp_ms)
            ]
            return max(values) if values else float("-inf")

        candidate_trace_ids = list(trace_counts)
        stale_trace_ids: list[str] = []
        if latest_app_launch_timestamp is not None:
            fresh_trace_ids = []
            for candidate in candidate_trace_ids:
                if latest_timestamp(candidate) >= latest_app_launch_timestamp:
                    fresh_trace_ids.append(candidate)
                else:
                    stale_trace_ids.append(candidate)
            candidate_trace_ids = fresh_trace_ids
            if not candidate_trace_ids:
                return [], None, trace_counts, latest_app_launch_timestamp, stale_trace_ids

        latest_id = max(candidate_trace_ids, key=latest_timestamp)
        return (
            [event for event in events if event.trace_id == latest_id],
            latest_id,
            trace_counts,
            latest_app_launch_timestamp,
            stale_trace_ids,
        )

    return events, None, trace_counts, None, []


def first_event(events: list[LogEvent], alias: str) -> LogEvent | None:
    candidates = [event for event in events if event.alias == alias]
    if not candidates:
        return None
    return sorted(
        candidates,
        key=lambda item: item.timestamp_ms if is_valid_timestamp(item.timestamp_ms) else float("inf"),
    )[0]


def events_for_alias(events: list[LogEvent], alias: str) -> list[LogEvent]:
    return [event for event in events if event.alias == alias]


def compact_event(event: LogEvent | None) -> dict[str, Any] | None:
    if event is None:
        return None
    keep_fields = (
        "status",
        "source",
        "reason",
        "context",
        "source_kind",
        "photo_access_status",
        "status_resolved",
        "failure_reasons",
        "nle_runtime_attached_clip_count",
        "nle_video_clip_count",
        "attached_clip_count",
        "requested_clip_count",
        "reattached_clip_count",
        "failed_clip_count",
        "missing_clip_ids",
        "is_player_ready",
        "player_ready",
        "ui_player_ready",
        "item_status",
        "time_control_status",
        "reason_for_waiting",
        "playback_source",
        "project_open_trace_id",
    )
    fields = {field: event.record[field] for field in keep_fields if field in event.record}
    return {
        "event": event.event_name,
        "alias": event.alias,
        "timestamp_ms": event.timestamp_ms,
        "trace_id": event.trace_id,
        "source_path": event.source_path,
        "line_number": event.line_number,
        "fields": fields,
    }


SUCCESS_STATUSES = {
    "ok",
    "requested",
    "current_signature_ready",
    "recovered_project_level_fallback",
}


def successful_status(event: LogEvent | None, *, allow_missing_status: bool = False) -> bool:
    if event is None:
        return False
    status = text_value(event.record, "status")
    if not status:
        return allow_missing_status
    return status in SUCCESS_STATUSES


def player_ready(event: LogEvent | None) -> bool:
    if event is None:
        return False
    item_status = text_value(event.record, "item_status")
    if item_status:
        return item_status in {"ready_to_play", "readyToPlay", "ready"}
    # Without AVPlayerItem status, player != nil is not strong enough to
    # prove the album-backed project video actually became playable.
    return False


def event_names(events: list[LogEvent]) -> set[str]:
    return {event.event_name for event in events}


def source_values(events: list[LogEvent]) -> set[str]:
    return {text_value(event.record, "source") for event in events if text_value(event.record, "source")}


def has_project_file_open(events: list[LogEvent]) -> bool:
    return any(event.event_name in PROJECT_FILE_EVENTS for event in events)


def has_recent_project_open(events: list[LogEvent]) -> bool:
    return any(event.event_name in RECENT_PROJECT_EVENTS for event in events)


def has_autosave_recovery(events: list[LogEvent]) -> bool:
    return any(event.event_name in AUTOSAVE_RECOVERY_EVENTS for event in events)


def has_direct_picker_control(events: list[LogEvent]) -> bool:
    return any(event.event_name in DIRECT_PICKER_CONTROL_EVENTS for event in events)


def chain_step_events(events: list[LogEvent]) -> dict[str, LogEvent | None]:
    runtime_attach = (
        first_event(events, "nle_photo_library_runtime_asset_attached")
        or first_event(events, "nle_photo_library_runtime_reattachment_completed")
    )
    composition_complete = first_event(events, "composition_rebuild_completed")
    player_event = first_ready_event(events, "nle_multisource_player_ready") or first_ready_event(
        events,
        "project_photo_video_player_ready",
    )
    return {
        "project_loaded": first_event(events, "project_loaded"),
        "project_photo_video_restore_requested": first_event(events, "project_photo_video_restore_requested"),
        "project_photo_video_loaded": first_event(events, "project_photo_video_loaded"),
        "project_photo_video_restored": first_event(events, "project_photo_video_restored"),
        "nle_runtime_asset_attached_or_reattached": runtime_attach,
        "composition_rebuild_completed": composition_complete,
        "player_ready": player_event,
    }


def first_ready_event(events: list[LogEvent], alias: str) -> LogEvent | None:
    for event in events_for_alias(events, alias):
        if player_ready(event):
            return event
    return None


def restored_nle_video_clip_count(steps: dict[str, LogEvent | None]) -> int | None:
    restored = steps.get("project_photo_video_restored")
    if restored is None:
        return None
    return int_value(restored.record.get("nle_video_clip_count"))


def event_occurs_after(candidate: LogEvent, reference: LogEvent) -> bool:
    if is_valid_timestamp(candidate.timestamp_ms) and is_valid_timestamp(reference.timestamp_ms):
        return candidate.timestamp_ms > reference.timestamp_ms
    if candidate.source_path == reference.source_path:
        return candidate.line_number > reference.line_number
    return False


def has_successful_composition_rebuild_after(events: list[LogEvent], reference: LogEvent) -> bool:
    return any(
        event_occurs_after(event, reference) and successful_status(event, allow_missing_status=True)
        for event in events_for_alias(events, "composition_rebuild_completed")
    )


def has_project_level_fallback_recovery(events: list[LogEvent]) -> bool:
    return any(
        text_value(event.record, "status") == "recovered_project_level_fallback"
        for event in events_for_alias(events, "nle_photo_library_runtime_reattachment_completed")
    )


def required_chain_for_steps(steps: dict[str, LogEvent | None]) -> tuple[str, ...]:
    video_count = restored_nle_video_clip_count(steps)
    if video_count is not None and video_count <= 1:
        return DIRECT_PROJECT_REOPEN_CHAIN
    return REQUIRED_PROJECT_REOPEN_CHAIN


def missing_chain_steps(
    steps: dict[str, LogEvent | None],
    required_chain: tuple[str, ...],
) -> list[str]:
    return [step for step in required_chain if steps.get(step) is None]


def classify_failure(
    events: list[LogEvent],
    steps: dict[str, LogEvent | None],
    required_chain: tuple[str, ...],
) -> tuple[str, list[str]]:
    failures: list[str] = []
    names = event_names(events)

    if steps["project_loaded"] is None and has_direct_picker_control(events):
        return "direct_photos_picker_control_only", ["direct_photos_picker_control_only"]

    if "photo_library_access_checked" in names:
        bad_access = [
            event
            for event in events_for_alias(events, "photo_library_access_checked")
            if text_value(event.record, "status_resolved") in {"denied", "restricted", "notDetermined"}
        ]
        if bad_access:
            failures.append("photos_permission_blocked")

    restore_failed = first_event(events, "project_photo_video_restore_failed")
    if restore_failed is not None:
        reason = text_value(restore_failed.record, "reason").lower()
        if "permission" in reason or "authorized" in reason or "denied" in reason:
            failures.append("photos_permission_blocked")
        elif "not found" in reason or "limited" in reason or "asset" in reason:
            failures.append("photos_limited_library_or_asset_missing")
        else:
            failures.append("project_level_restore_failed")

    if "photo_library_limited_picker_presented" in names:
        failures.append("manual_photos_limited_picker_required")

    trace_ids: list[str] = []
    missing_trace_steps: list[str] = []
    for step_name in required_chain:
        event = steps.get(step_name)
        if event is None:
            continue
        event_trace_id = project_open_trace_id(event.record)
        if event_trace_id:
            trace_ids.append(event_trace_id)
        else:
            missing_trace_steps.append(step_name)
    if missing_trace_steps:
        failures.append("missing_per_reopen_project_open_trace_id")
    elif len(set(trace_ids)) > 1:
        failures.append("mixed_project_open_trace_ids")

    if steps["project_photo_video_restore_requested"] is None and steps["project_loaded"] is not None:
        failures.append("ph_identifier_mapping_missing")

    restored = steps["project_photo_video_restored"]
    if restored is not None:
        status = text_value(restored.record, "status")
        attached_count = int_value(restored.record.get("nle_runtime_attached_clip_count")) or 0
        video_count = int_value(restored.record.get("nle_video_clip_count")) or 0
        if status in {"failed_runtime_attach", "partial_runtime_attach"}:
            failures.append("project_runtime_asset_attach_failed")
        elif video_count > 0 and attached_count < video_count:
            failures.append("project_runtime_asset_attach_incomplete")

    reattach = first_event(events, "nle_photo_library_runtime_reattachment_completed")
    if reattach is not None:
        status = text_value(reattach.record, "status")
        if status == "recovered_project_level_fallback":
            pass
        elif status in {"failed", "partial"}:
            reasons = text_value(reattach.record, "failure_reasons")
            if "not_authorized" in reasons:
                failures.append("photos_permission_blocked")
            elif "asset_not_found" in reasons:
                failures.append("photos_limited_library_or_asset_missing")
            elif "missing_identifier" in reasons:
                failures.append("ph_identifier_mapping_missing")
            elif "av_asset_unavailable" in reasons:
                failures.append("per_clip_avasset_attach_failed")
            else:
                failures.append("per_clip_avasset_attach_failed")

    recovery = first_event(events, "nle_photo_library_runtime_reattachment_recovery_needed")
    if recovery is not None:
        status = text_value(recovery.record, "status")
        failures.append(
            "photos_limited_library_or_asset_missing"
            if status == "missing_photo_asset"
            else "per_clip_avasset_attach_failed"
        )

    missing_runtime_skips = [
        event for event in events_for_alias(events, "composition_rebuild_skipped")
        if text_value(event.record, "status") == "missing_runtime_asset"
    ]
    if any(
        not has_successful_composition_rebuild_after(events, event)
        for event in missing_runtime_skips
    ):
        failures.append("composition_rebuild_blocked_missing_runtime_asset")

    failed_rebuild = first_event(events, "composition_rebuild_failed")
    if failed_rebuild is not None:
        failures.append("composition_rebuild_failed")

    completed = steps["composition_rebuild_completed"]
    requires_multisource_ready = "composition_rebuild_completed" in required_chain
    if completed is not None and steps["player_ready"] is None:
        nle_player_event = first_event(events, "nle_multisource_player_ready")
        if nle_player_event is None:
            failures.append("nle_multisource_player_ready_missing")
        else:
            failures.append("player_not_ready_after_composition_rebuild")

    if requires_multisource_ready and completed is None and not any(
        failure.startswith("composition_rebuild") for failure in failures
    ):
        failures.append("composition_rebuild_missing")

    if not requires_multisource_ready and steps["player_ready"] is None:
        direct_player_event = first_event(events, "project_photo_video_player_ready")
        if direct_player_event is None:
            failures.append("project_photo_video_player_ready_missing")
        else:
            failures.append("player_not_ready_after_direct_restore")

    if not failures:
        for step in missing_chain_steps(steps, required_chain):
            failures.append(f"missing_{step}")

    primary = failures[0] if failures else "none"
    return primary, sorted(set(failures), key=failures.index)


def lane(status: str, observed: bool, required_events: tuple[str, ...], notes: list[str]) -> dict[str, Any]:
    return {
        "status": status,
        "observed": observed,
        "required_events": list(required_events),
        "notes": notes,
    }


def classify_reopen_type_lanes(events: list[LogEvent]) -> dict[str, Any]:
    direct_picker_observed = has_direct_picker_control(events)
    direct_picker_success = bool(
        first_event(events, "photo_video_loaded")
        or first_event(events, "photo_video_batch_loaded")
    )
    return {
        "project_file_open": lane(
            "observed" if has_project_file_open(events) else "not_observed",
            has_project_file_open(events),
            ("project_loaded",),
            ["Project-file open is the primary reopen path."],
        ),
        "recent_project_open": lane(
            "observed" if has_recent_project_open(events) else "not_observed",
            has_recent_project_open(events),
            ("recent_project_opened", "project_loaded"),
            ["Recent project open must still reach the same Photos restore chain."],
        ),
        "autosave_recovery": lane(
            "observed" if has_autosave_recovery(events) else "not_observed",
            has_autosave_recovery(events),
            ("nle_multiclip_autosave_restored",),
            ["Autosave recovery is a separate entry point, not proof of project-file reopen by itself."],
        ),
        "direct_photos_picker_control": lane(
            "control_passed_not_reopen_closure"
            if direct_picker_success
            else ("control_failed" if direct_picker_observed else "not_observed"),
            direct_picker_observed,
            ("photo_video_open_requested", "photo_video_loaded|photo_video_batch_loaded"),
            ["Direct picker success is only a Photos pipeline control, not project reopen closure."],
        ),
    }


def classify_project_reopen(events: list[LogEvent]) -> dict[str, Any]:
    steps = chain_step_events(events)
    required_chain = required_chain_for_steps(steps)
    missing_steps = missing_chain_steps(steps, required_chain)
    recovered_project_level_fallback = has_project_level_fallback_recovery(events)
    has_project_reopen_activity = (
        has_project_file_open(events)
        or has_recent_project_open(events)
        or has_autosave_recovery(events)
    )
    if not has_project_reopen_activity and not has_direct_picker_control(events):
        return {
            "status": "not_observed",
            "primary_failure_class": "no_current_project_reopen_attempt",
            "failure_classes": ["no_current_project_reopen_attempt"],
            "missing_required_steps": missing_steps,
            "required_chain": list(required_chain),
            "requires_project_open_trace_id": True,
            "requires_nle_multisource_player_ready": required_chain == REQUIRED_PROJECT_REOPEN_CHAIN,
            "requires_project_photo_video_player_ready": required_chain == DIRECT_PROJECT_REOPEN_CHAIN,
            "recovered_project_level_fallback_observed": recovered_project_level_fallback,
            "project_open_trace_id_present": False,
            "steps": {
                step: compact_event(event)
                for step, event in steps.items()
            },
        }
    primary_failure, failures = classify_failure(events, steps, required_chain)
    has_reopen_trace_id = any(event.trace_id for event in events)
    if has_project_reopen_activity and not has_reopen_trace_id:
        failures.append("project_open_trace_id_missing")
        primary_failure = "project_open_trace_id_missing"
    success = not missing_steps and not failures
    if success:
        status = "passed"
    elif not has_project_file_open(events) and has_direct_picker_control(events):
        status = "control_only_not_project_reopen"
    elif first_event(events, "photo_library_limited_picker_presented") is not None:
        status = "manual_required"
    else:
        status = "failed"
    if status == "failed" and any(failure.startswith("manual_") for failure in failures):
        status = "manual_required"

    return {
        "status": status,
        "primary_failure_class": "none" if success else primary_failure,
        "failure_classes": [] if success else failures,
        "missing_required_steps": [] if success else missing_steps,
        "required_chain": list(required_chain),
        "requires_project_open_trace_id": True,
        "requires_nle_multisource_player_ready": required_chain == REQUIRED_PROJECT_REOPEN_CHAIN,
        "requires_project_photo_video_player_ready": required_chain == DIRECT_PROJECT_REOPEN_CHAIN,
        "recovered_project_level_fallback_observed": recovered_project_level_fallback,
        "success_mode": (
            "recovered_project_level_fallback"
            if success and recovered_project_level_fallback
            else ("direct_project_restore" if success and required_chain == DIRECT_PROJECT_REOPEN_CHAIN else ("multiclip_nle_ready" if success else "none"))
        ),
        "project_open_trace_id_present": has_reopen_trace_id,
        "steps": {
            step: compact_event(event)
            for step, event in steps.items()
        },
    }


def analyze(
    paths: list[Path],
    *,
    trace_id_filter: str | None = None,
    latest_trace: bool = False,
    allow_invalid_json: bool = False,
) -> dict[str, Any]:
    records, invalid_json = load_jsonl(paths)
    all_events = records_to_events(records)
    (
        selected_events,
        selected_trace_id,
        trace_counts,
        latest_app_launch_timestamp_ms,
        stale_trace_ids,
    ) = select_events(
        all_events,
        requested_trace_id=trace_id_filter,
        latest_trace=latest_trace,
    )
    selected_events = sorted(
        selected_events,
        key=lambda event: event.timestamp_ms if is_valid_timestamp(event.timestamp_ms) else float("inf"),
    )
    matrix = classify_project_reopen(selected_events)
    failures = list(matrix["failure_classes"])
    if invalid_json and not allow_invalid_json:
        failures.append(f"invalid_json_record_count_{len(invalid_json)}")
    if trace_id_filter and not selected_events:
        failures.append(f"missing_trace_id_{trace_id_filter}")

    status = matrix["status"]
    if failures and status == "passed":
        status = "failed"
    if status == "control_only_not_project_reopen" and not failures:
        failures.append("direct_photos_picker_control_only")

    return {
        "schema": SCHEMA,
        "status": status,
        "failures": failures,
        "proof_boundary": {
            "direct_picker_success_closes_project_reopen": False,
            "simulator_source_or_build_closes_project_reopen": False,
            "requires_connected_ipad_project_reopen_logs": True,
            "requires_project_open_trace_id": True,
            "requires_nle_multisource_player_ready": matrix["requires_nle_multisource_player_ready"],
            "requires_project_photo_video_player_ready": matrix[
                "requires_project_photo_video_player_ready"
            ],
            "recovered_project_level_fallback_observed": matrix[
                "recovered_project_level_fallback_observed"
            ],
            "pre_heal_source_project_required_for_fallback_recovery_proof": matrix[
                "recovered_project_level_fallback_observed"
            ],
            "recovered_project_level_fallback_requires_per_clip_visual_proof": matrix[
                "recovered_project_level_fallback_observed"
            ],
            "manual_photos_selection_required_when_automation_cannot_drive_picker": (
                status == "manual_required"
            ),
        },
        "log_paths": [str(path) for path in paths],
        "record_count": len(records),
        "event_count": len(all_events),
        "selected_event_count": len(selected_events),
        "selected_trace_id": selected_trace_id,
        "latest_app_launch_timestamp_ms": latest_app_launch_timestamp_ms,
        "stale_trace_ids_ignored_after_latest_app_launch": stale_trace_ids,
        "trace_counts": trace_counts,
        "invalid_json_record_count": len(invalid_json),
        "invalid_json_records": [
            {
                "source_path": str(item.path),
                "line_number": item.line_number,
                "message": item.message,
            }
            for item in invalid_json[:10]
        ],
        "reopen_type_matrix": classify_reopen_type_lanes(selected_events),
        "project_reopen_matrix": matrix,
        "event_names_observed": sorted(event_names(selected_events)),
        "source_values_observed": sorted(source_values(selected_events)),
        "recommended_device_harness": [
            "Start with a connected iPad app-container automation log capture.",
            "Run project-file open, recent-project open, autosave recovery, and direct Photos picker control separately.",
            "For project reopen closure, require the full project->Photos restore->runtime asset->composition rebuild->player ready chain.",
            "When recovered_project_level_fallback is observed, use a pre-heal project copy and keep per-clip visual proof separate from player-ready restore proof.",
            "If Photos picker selection cannot be automated, mark manual-required and collect the post-selection app-container log.",
        ],
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--log", action="append", required=True, type=Path)
    parser.add_argument("--trace-id")
    parser.add_argument("--latest-trace", action="store_true")
    parser.add_argument("--allow-invalid-json", action="store_true")
    parser.add_argument("--summary", type=Path)
    args = parser.parse_args()

    payload = analyze(
        args.log,
        trace_id_filter=args.trace_id,
        latest_trace=args.latest_trace,
        allow_invalid_json=args.allow_invalid_json,
    )
    output = json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True)
    print(output)
    if args.summary:
        args.summary.parent.mkdir(parents=True, exist_ok=True)
        args.summary.write_text(output + "\n", encoding="utf-8")
    return 0 if payload["status"] == "passed" and not payload["failures"] else 5


if __name__ == "__main__":
    raise SystemExit(main())
