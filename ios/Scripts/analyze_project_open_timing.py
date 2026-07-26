#!/usr/bin/env python3
"""Analyze Taption project-open time-to-interactive automation logs."""

from __future__ import annotations

import argparse
import datetime as dt
import json
import math
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Iterable


SCHEMA = "taption.project_open_timing.v1"

EVENT_ALIASES: dict[str, tuple[str, ...]] = {
    "project_row_touch_down": ("project_row_touch_down",),
    "project_browser_dismiss_started": ("project_browser_dismiss_started",),
    "project_shell_interactive": ("project_shell_interactive",),
    "project_subtitles_first_painted": ("project_subtitles_first_painted",),
    "media_attach_started": ("media_attach_started",),
    "media_attach_ready": ("media_attach_ready", "media_attach_completed"),
    "waveform_deferred_started": ("waveform_deferred_started",),
    "project_open_complete": ("project_open_complete",),
}

REQUIRED_EVENTS: tuple[str, ...] = tuple(EVENT_ALIASES)

ORDER_REQUIREMENTS: tuple[tuple[str, str], ...] = (
    ("project_row_touch_down", "project_browser_dismiss_started"),
    ("project_row_touch_down", "project_shell_interactive"),
    ("project_row_touch_down", "project_subtitles_first_painted"),
    ("project_shell_interactive", "project_subtitles_first_painted"),
    ("project_row_touch_down", "media_attach_started"),
    ("media_attach_started", "media_attach_ready"),
    ("project_row_touch_down", "waveform_deferred_started"),
    ("project_row_touch_down", "project_open_complete"),
    ("project_browser_dismiss_started", "project_open_complete"),
    ("project_subtitles_first_painted", "project_open_complete"),
    ("media_attach_ready", "project_open_complete"),
    ("waveform_deferred_started", "project_open_complete"),
)

TRACE_ID_FIELDS = (
    "project_open_trace_id",
    "project_open_session_id",
    "project_open_id",
    "open_trace_id",
)

SESSION_ID_FIELDS = (
    "automation_session_id",
    "session_id",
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

APP_LAUNCH_EVENTS = (
    "app_launched",
)

# Two-scenario threshold matrix. Each scenario supplies its own per-stage
# tap-to-shell and first-paint budgets (plus the surrounding stage budgets) so
# Dex's device gate is one command per scenario:
#   --scenario large_subtitle_reference   (a large reference subtitle set:
#       heavier first paint, still-fast interactive shell)
#   --scenario photos_backed              (Photos-library-backed media:
#       heavier media attach, moderate first paint)
# Explicit --max-* flags always override the scenario budget for that stage, so
# the pre-existing single-run behavior (no scenario, thresholds from flags) is
# unchanged.
SCENARIO_THRESHOLDS: dict[str, dict[str, float]] = {
    "large_subtitle_reference": {
        "tap_to_browser_dismiss_started_ms": 40.0,
        "tap_to_shell_interactive_ms": 150.0,
        "tap_to_first_subtitle_paint_ms": 400.0,
        "media_attach_duration_ms": 250.0,
        "tap_to_project_open_complete_ms": 900.0,
    },
    "photos_backed": {
        "tap_to_browser_dismiss_started_ms": 40.0,
        "tap_to_shell_interactive_ms": 180.0,
        "tap_to_first_subtitle_paint_ms": 300.0,
        "media_attach_duration_ms": 600.0,
        "tap_to_project_open_complete_ms": 1200.0,
    },
}

SCENARIO_FIELDS = (
    "project_open_scenario",
    "scenario",
)


def resolve_scenario(
    records: list[dict[str, Any]],
    scenario_flag: str | None,
) -> tuple[str | None, str | None, list[str]]:
    """Resolve the active scenario from the --scenario flag or an input field.

    Returns (scenario, source, distinct_input_values). ``source`` is "flag" when
    the flag selected it, "input" when a scenario field in the log selected it,
    or None when no scenario is active. ``distinct_input_values`` reports every
    distinct scenario value seen in the log so callers can flag ambiguity.
    """

    distinct: list[str] = []
    for record in records:
        for field in SCENARIO_FIELDS:
            value = record.get(field)
            if isinstance(value, str) and value and value not in distinct:
                distinct.append(value)

    if scenario_flag is not None:
        return scenario_flag, "flag", distinct

    if len(distinct) == 1:
        return distinct[0], "input", distinct

    return None, None, distinct


@dataclass(frozen=True)
class InvalidJSONLine:
    path: Path
    line_number: int
    message: str


@dataclass(frozen=True)
class TimedEvent:
    alias: str
    event_name: str
    timestamp_ms: float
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


def text_value(record: dict[str, Any], field: str) -> str:
    value = record.get(field)
    return value if isinstance(value, str) else ""


def event_alias(record: dict[str, Any]) -> tuple[str | None, str]:
    event_name = text_value(record, "event") or text_value(record, "name")
    for alias, names in EVENT_ALIASES.items():
        if event_name in names:
            return alias, event_name
    return None, event_name


def trace_id(record: dict[str, Any]) -> str | None:
    for field in TRACE_ID_FIELDS + SESSION_ID_FIELDS:
        value = record.get(field)
        if isinstance(value, str) and value:
            return value
    return None


def is_valid_timestamp(value: float) -> bool:
    return math.isfinite(value)


def project_open_events(records: list[dict[str, Any]]) -> list[TimedEvent]:
    events: list[TimedEvent] = []
    for record in records:
        alias, event_name = event_alias(record)
        if alias is None:
            continue
        event_timestamp = timestamp_ms(record)
        if event_timestamp is None:
            events.append(
                TimedEvent(
                    alias=alias,
                    event_name=event_name,
                    timestamp_ms=math.nan,
                    trace_id=trace_id(record),
                    source_path=str(record.get("_source_path", "")),
                    line_number=int(record.get("_line_number", 0)),
                    record=record,
                )
            )
            continue
        events.append(
            TimedEvent(
                alias=alias,
                event_name=event_name,
                timestamp_ms=event_timestamp,
                trace_id=trace_id(record),
                source_path=str(record.get("_source_path", "")),
                line_number=int(record.get("_line_number", 0)),
                record=record,
            )
        )
    return events


def latest_app_launch_timestamp_ms(records: list[dict[str, Any]]) -> float | None:
    launch_timestamps = [
        value
        for record in records
        if (text_value(record, "event") or text_value(record, "name")) in APP_LAUNCH_EVENTS
        for value in [timestamp_ms(record)]
        if value is not None and is_valid_timestamp(value)
    ]
    return max(launch_timestamps) if launch_timestamps else None


def select_events(
    events: list[TimedEvent],
    *,
    requested_trace_id: str | None,
    latest_trace: bool,
    latest_app_launch_timestamp_ms: float | None,
) -> tuple[list[TimedEvent], str | None, dict[str, int], list[str]]:
    trace_counts: dict[str, int] = {}
    for event in events:
        if event.trace_id is not None:
            trace_counts[event.trace_id] = trace_counts.get(event.trace_id, 0) + 1

    if requested_trace_id:
        return (
            [event for event in events if event.trace_id == requested_trace_id],
            requested_trace_id,
            trace_counts,
            [],
        )

    if latest_trace and trace_counts:
        def latest_timestamp(candidate: str) -> float:
            values = [
                event.timestamp_ms
                for event in events
                if event.trace_id == candidate and is_valid_timestamp(event.timestamp_ms)
            ]
            return max(values) if values else float("-inf")

        candidate_trace_ids = list(trace_counts)
        stale_trace_ids: list[str] = []
        if latest_app_launch_timestamp_ms is not None:
            fresh_trace_ids = []
            for candidate in candidate_trace_ids:
                if latest_timestamp(candidate) >= latest_app_launch_timestamp_ms:
                    fresh_trace_ids.append(candidate)
                else:
                    stale_trace_ids.append(candidate)
            candidate_trace_ids = fresh_trace_ids
            if not candidate_trace_ids:
                return [], None, trace_counts, stale_trace_ids

        latest_id = max(
            candidate_trace_ids,
            key=latest_timestamp,
        )
        return [event for event in events if event.trace_id == latest_id], latest_id, trace_counts, stale_trace_ids

    return events, None, trace_counts, []


def first_event_by_alias(events: list[TimedEvent]) -> dict[str, TimedEvent]:
    first_events: dict[str, TimedEvent] = {}
    for event in sorted(
        events,
        key=lambda item: item.timestamp_ms if is_valid_timestamp(item.timestamp_ms) else float("inf"),
    ):
        if event.alias not in first_events:
            first_events[event.alias] = event
    return first_events


def fmt_number(value: float) -> str:
    if value == int(value):
        return str(int(value))
    return f"{value:.3f}".rstrip("0").rstrip(".")


def duration_ms(events: dict[str, TimedEvent], start: str, end: str) -> float | None:
    if start not in events or end not in events:
        return None
    if not is_valid_timestamp(events[start].timestamp_ms):
        return None
    if not is_valid_timestamp(events[end].timestamp_ms):
        return None
    return events[end].timestamp_ms - events[start].timestamp_ms


def compact_event(event: TimedEvent, base_timestamp_ms: float | None) -> dict[str, Any]:
    event_timestamp = event.timestamp_ms if is_valid_timestamp(event.timestamp_ms) else None
    offset = (
        event.timestamp_ms - base_timestamp_ms
        if base_timestamp_ms is not None and event_timestamp is not None
        else None
    )
    return {
        "alias": event.alias,
        "event": event.event_name,
        "offset_ms": offset,
        "timestamp_ms": event_timestamp,
        "trace_id": event.trace_id,
        "source_path": event.source_path,
        "line_number": event.line_number,
    }


def threshold_failure(name: str, value: float | None, threshold: float | None) -> str | None:
    if value is None or threshold is None or value <= threshold:
        return None
    return f"{name}_too_high_value_{fmt_number(value)}_max_{fmt_number(threshold)}"


def analyze(
    paths: list[Path],
    *,
    trace_id_filter: str | None = None,
    latest_trace: bool = False,
    allow_invalid_json: bool = False,
    max_browser_dismiss_start_ms: float | None = None,
    max_tap_to_shell_ms: float | None = None,
    max_tap_to_first_subtitle_paint_ms: float | None = None,
    max_media_attach_duration_ms: float | None = None,
    max_tap_to_project_open_complete_ms: float | None = None,
    require_deferred_work_after_shell: bool = False,
    scenario: str | None = None,
) -> dict[str, Any]:
    records, invalid_json = load_jsonl(paths)
    events = project_open_events(records)
    latest_launch_ms = latest_app_launch_timestamp_ms(records) if latest_trace else None
    selected_events, selected_trace_id, trace_counts, stale_trace_ids = select_events(
        events,
        requested_trace_id=trace_id_filter,
        latest_trace=latest_trace,
        latest_app_launch_timestamp_ms=latest_launch_ms,
    )
    events_by_alias = first_event_by_alias(selected_events)
    failures: list[str] = []

    resolved_scenario, scenario_source, scenario_input_values = resolve_scenario(
        records, scenario
    )
    if scenario is None and len(scenario_input_values) > 1:
        failures.append(
            "ambiguous_project_open_scenario_" + "_".join(sorted(scenario_input_values))
        )
        resolved_scenario = None
        scenario_source = None
    if resolved_scenario is not None and resolved_scenario not in SCENARIO_THRESHOLDS:
        failures.append(f"unknown_project_open_scenario_{resolved_scenario}")
        resolved_scenario = None
        scenario_source = None
    scenario_budget = SCENARIO_THRESHOLDS.get(resolved_scenario or "", {})

    if invalid_json and not allow_invalid_json:
        failures.append(f"invalid_json_record_count_{len(invalid_json)}")

    if trace_id_filter and not selected_events:
        failures.append(f"missing_project_open_trace_id_{trace_id_filter}")

    if latest_trace and latest_launch_ms is not None and stale_trace_ids and not selected_events:
        failures.append("no_current_project_open_attempt_after_latest_app_launch")

    for alias in REQUIRED_EVENTS:
        if alias not in events_by_alias:
            failures.append(f"missing_{alias}")
            continue
        event = events_by_alias[alias]
        if not is_valid_timestamp(event.timestamp_ms):
            failures.append(f"missing_timestamp_{alias}")

    for before, after in ORDER_REQUIREMENTS:
        value = duration_ms(events_by_alias, before, after)
        if value is not None and value < 0:
            failures.append(f"event_order_{after}_before_{before}")

    if require_deferred_work_after_shell:
        for alias in ("media_attach_started", "waveform_deferred_started"):
            value = duration_ms(events_by_alias, "project_shell_interactive", alias)
            if value is not None and value < 0:
                failures.append(f"{alias}_started_before_project_shell_interactive")

    durations = {
        "tap_to_browser_dismiss_started_ms": duration_ms(
            events_by_alias,
            "project_row_touch_down",
            "project_browser_dismiss_started",
        ),
        "tap_to_shell_interactive_ms": duration_ms(
            events_by_alias,
            "project_row_touch_down",
            "project_shell_interactive",
        ),
        "tap_to_first_subtitle_paint_ms": duration_ms(
            events_by_alias,
            "project_row_touch_down",
            "project_subtitles_first_painted",
        ),
        "shell_to_first_subtitle_paint_ms": duration_ms(
            events_by_alias,
            "project_shell_interactive",
            "project_subtitles_first_painted",
        ),
        "tap_to_media_attach_started_ms": duration_ms(
            events_by_alias,
            "project_row_touch_down",
            "media_attach_started",
        ),
        "tap_to_media_attach_ready_ms": duration_ms(
            events_by_alias,
            "project_row_touch_down",
            "media_attach_ready",
        ),
        "media_attach_duration_ms": duration_ms(
            events_by_alias,
            "media_attach_started",
            "media_attach_ready",
        ),
        "tap_to_waveform_deferred_started_ms": duration_ms(
            events_by_alias,
            "project_row_touch_down",
            "waveform_deferred_started",
        ),
        "tap_to_project_open_complete_ms": duration_ms(
            events_by_alias,
            "project_row_touch_down",
            "project_open_complete",
        ),
    }
    browser_dismiss_event = events_by_alias.get("project_browser_dismiss_started")
    browser_dismiss_required = True
    if browser_dismiss_event is not None:
        browser_presented = browser_dismiss_event.record.get("browser_presented")
        dismiss_status = browser_dismiss_event.record.get("status")
        browser_dismiss_required = not (
            browser_presented is False or dismiss_status == "not_presented"
        )

    explicit_thresholds = {
        "tap_to_browser_dismiss_started_ms": max_browser_dismiss_start_ms,
        "tap_to_shell_interactive_ms": max_tap_to_shell_ms,
        "tap_to_first_subtitle_paint_ms": max_tap_to_first_subtitle_paint_ms,
        "media_attach_duration_ms": max_media_attach_duration_ms,
        "tap_to_project_open_complete_ms": max_tap_to_project_open_complete_ms,
    }
    # Effective threshold per stage: an explicit --max-* flag always wins;
    # otherwise fall back to the selected scenario's budget (or None when no
    # scenario is active, which preserves the original single-run behavior).
    thresholds = {
        name: (
            explicit_value
            if explicit_value is not None
            else scenario_budget.get(name)
        )
        for name, explicit_value in explicit_thresholds.items()
    }
    for name, threshold in thresholds.items():
        if (
            name == "tap_to_browser_dismiss_started_ms"
            and not browser_dismiss_required
        ):
            continue
        failure = threshold_failure(name, durations.get(name), threshold)
        if failure:
            failures.append(failure)

    base_event = events_by_alias.get("project_row_touch_down")
    base_timestamp_ms = (
        base_event.timestamp_ms
        if base_event and is_valid_timestamp(base_event.timestamp_ms)
        else None
    )
    event_offsets = {
        alias: compact_event(event, base_timestamp_ms)
        for alias, event in sorted(events_by_alias.items())
    }

    return {
        "schema": SCHEMA,
        "status": "pass" if not failures else "fail",
        "failures": failures,
        "log_paths": [str(path) for path in paths],
        "record_count": len(records),
        "project_open_event_count": len(events),
        "selected_project_open_event_count": len(selected_events),
        "invalid_json_record_count": len(invalid_json),
        "invalid_json_records": [
            {
                "source_path": str(item.path),
                "line_number": item.line_number,
                "message": item.message,
            }
            for item in invalid_json[:10]
        ],
        "trace_counts": trace_counts,
        "selected_trace_id": selected_trace_id,
        "latest_app_launch_timestamp_ms": latest_launch_ms,
        "stale_trace_ids_ignored_after_latest_app_launch": stale_trace_ids,
        "required_events": list(REQUIRED_EVENTS),
        "event_offsets": event_offsets,
        "durations_ms": durations,
        "browser_dismiss_required": browser_dismiss_required,
        "thresholds_ms": thresholds,
        "explicit_thresholds_ms": explicit_thresholds,
        "scenario": resolved_scenario,
        "scenario_source": scenario_source,
        "scenario_thresholds_ms": scenario_budget or None,
        "available_scenarios": sorted(SCENARIO_THRESHOLDS),
        "require_deferred_work_after_shell": require_deferred_work_after_shell,
    }


def main() -> int:
    parser = argparse.ArgumentParser(
        description=(
            "Analyze project-open timing JSONL logs for tap feedback, "
            "time-to-interactive shell, first subtitle paint, media attach, "
            "waveform defer, and full open completion."
        )
    )
    parser.add_argument("--log", action="append", required=True, type=Path)
    parser.add_argument("--trace-id")
    parser.add_argument(
        "--scenario",
        help=(
            "Select a scenario threshold budget: "
            + ", ".join(sorted(SCENARIO_THRESHOLDS))
            + ". When omitted, a scenario may be read from a "
            "project_open_scenario/scenario field in the log. Explicit --max-* "
            "flags override the scenario budget for that stage."
        ),
    )
    parser.add_argument("--latest-trace", action="store_true")
    parser.add_argument("--allow-invalid-json", action="store_true")
    parser.add_argument("--max-browser-dismiss-start-ms", type=float)
    parser.add_argument("--max-tap-to-shell-ms", type=float)
    parser.add_argument("--max-tap-to-first-subtitle-paint-ms", type=float)
    parser.add_argument("--max-media-attach-duration-ms", type=float)
    parser.add_argument("--max-tap-to-project-open-complete-ms", type=float)
    parser.add_argument("--require-deferred-work-after-shell", action="store_true")
    parser.add_argument("--summary", type=Path)
    args = parser.parse_args()

    payload = analyze(
        args.log,
        trace_id_filter=args.trace_id,
        latest_trace=args.latest_trace,
        allow_invalid_json=args.allow_invalid_json,
        max_browser_dismiss_start_ms=args.max_browser_dismiss_start_ms,
        max_tap_to_shell_ms=args.max_tap_to_shell_ms,
        max_tap_to_first_subtitle_paint_ms=args.max_tap_to_first_subtitle_paint_ms,
        max_media_attach_duration_ms=args.max_media_attach_duration_ms,
        max_tap_to_project_open_complete_ms=args.max_tap_to_project_open_complete_ms,
        require_deferred_work_after_shell=args.require_deferred_work_after_shell,
        scenario=args.scenario,
    )
    output = json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True)
    print(output)
    if args.summary:
        args.summary.parent.mkdir(parents=True, exist_ok=True)
        args.summary.write_text(output + "\n", encoding="utf-8")
    return 0 if not payload["failures"] else 5


if __name__ == "__main__":
    raise SystemExit(main())
