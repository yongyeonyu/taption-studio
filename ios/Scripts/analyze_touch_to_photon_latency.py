#!/usr/bin/env python3
"""Analyze Taption touch-to-photon latency automation logs.

This is the p95 log analyzer that run_physical_two_finger_slice_manual_gate.sh
lacks: the manual gate stages a physical two-finger slice and collects the
automation log, but never computes a latency distribution. This tool parses the
collected JSONL, groups rows by gesture, asserts the per-gesture acceptance row
set (mode / visual / request / drag-summary / model-commit) is present, requires
genuine physical UITouch evidence (touch_event_source == "ui_touch" and
touch_surface_event_path == "physical_uikit_callback", never internal replay),
computes the touch-to-photon latency per gesture (photon/visual row timestamp
minus physical-touch row timestamp) and the p95 across gestures, and fails closed
when required rows are missing or the p95 exceeds --max-p95-ms.
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import math
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Iterable


SCHEMA = "taption.touch_to_photon_latency.v1"


@dataclass(frozen=True)
class AcceptanceRole:
    """One required row role inside a single touch gesture."""

    role: str
    event_names: tuple[str, ...]
    actions: tuple[str, ...] = ()
    is_touch_anchor: bool = False
    is_photon_anchor: bool = False


# The acceptance row set the manual gate expects per physical gesture. The
# request row is the physical touch-down (the touch-to-photon start anchor); the
# visual row is the on-screen photon movement (the end anchor).
ACCEPTANCE_ROLES: tuple[AcceptanceRole, ...] = (
    AcceptanceRole("mode", ("input_touch_trackpad_mode",)),
    AcceptanceRole(
        "request",
        ("input_editor_trace",),
        ("trackpad_two_finger_slice",),
        is_touch_anchor=True,
    ),
    AcceptanceRole(
        "visual",
        ("input_editor_trace",),
        ("trackpad_two_finger_slice_visual",),
        is_photon_anchor=True,
    ),
    AcceptanceRole("drag_summary", ("input_touch_trackpad_drag_summary",)),
    AcceptanceRole(
        "model_commit",
        ("input_editor_trace",),
        ("trackpad_two_finger_slice_model_commit",),
    ),
)

REQUIRED_ROLES: tuple[str, ...] = tuple(role.role for role in ACCEPTANCE_ROLES)

TOUCH_ANCHOR_ROLE = next(role.role for role in ACCEPTANCE_ROLES if role.is_touch_anchor)
PHOTON_ANCHOR_ROLE = next(role.role for role in ACCEPTANCE_ROLES if role.is_photon_anchor)

GESTURE_ID_FIELDS = (
    "touch_gesture_id",
    "gesture_id",
    "slice_gesture_id",
    "touch_window_id",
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

PHYSICAL_TOUCH_EVENT_SOURCE = "ui_touch"
PHYSICAL_TOUCH_SURFACE_EVENT_PATH = "physical_uikit_callback"
INTERNAL_REPLAY_SOURCE = "xcui_internal_two_finger_slice_replay"


@dataclass(frozen=True)
class InvalidJSONLine:
    path: Path
    line_number: int
    message: str


@dataclass(frozen=True)
class TouchRow:
    role: str
    event_name: str
    action: str
    timestamp_ms: float
    gesture_id: str | None
    is_physical_uitouch: bool
    is_internal_replay: bool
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


def is_valid_timestamp(value: float) -> bool:
    return math.isfinite(value)


def record_role(record: dict[str, Any]) -> str | None:
    event_name = text_value(record, "event") or text_value(record, "name")
    action = text_value(record, "action")
    for role in ACCEPTANCE_ROLES:
        if event_name not in role.event_names:
            continue
        if role.actions and action not in role.actions:
            continue
        return role.role
    return None


def gesture_id(record: dict[str, Any]) -> str | None:
    for field in GESTURE_ID_FIELDS:
        value = record.get(field)
        if isinstance(value, str) and value:
            return value
    return None


def is_physical_uitouch(record: dict[str, Any]) -> bool:
    return (
        record.get("touch_event_source") == PHYSICAL_TOUCH_EVENT_SOURCE
        and record.get("touch_surface_event_path") == PHYSICAL_TOUCH_SURFACE_EVENT_PATH
    )


def is_internal_replay(record: dict[str, Any]) -> bool:
    return record.get("touch_replay_source") == INTERNAL_REPLAY_SOURCE


def touch_rows(records: list[dict[str, Any]]) -> list[TouchRow]:
    rows: list[TouchRow] = []
    for record in records:
        role = record_role(record)
        if role is None:
            continue
        event_timestamp = timestamp_ms(record)
        rows.append(
            TouchRow(
                role=role,
                event_name=text_value(record, "event") or text_value(record, "name"),
                action=text_value(record, "action"),
                timestamp_ms=event_timestamp if event_timestamp is not None else math.nan,
                gesture_id=gesture_id(record),
                is_physical_uitouch=is_physical_uitouch(record),
                is_internal_replay=is_internal_replay(record),
                source_path=str(record.get("_source_path", "")),
                line_number=int(record.get("_line_number", 0)),
                record=record,
            )
        )
    return rows


def percentile(values: list[float], fraction: float) -> float | None:
    if not values:
        return None
    ordered = sorted(values)
    index = max(0, min(len(ordered) - 1, math.ceil(len(ordered) * fraction) - 1))
    return ordered[index]


def fmt_number(value: float) -> str:
    if value == int(value):
        return str(int(value))
    return f"{value:.3f}".rstrip("0").rstrip(".")


def first_row_by_role(rows: list[TouchRow]) -> dict[str, TouchRow]:
    first_rows: dict[str, TouchRow] = {}
    for row in sorted(
        rows,
        key=lambda item: item.timestamp_ms if is_valid_timestamp(item.timestamp_ms) else float("inf"),
    ):
        if row.role not in first_rows:
            first_rows[row.role] = row
    return first_rows


@dataclass
class GestureResult:
    gesture_id: str
    roles_present: list[str]
    missing_roles: list[str]
    physical_uitouch: bool
    internal_replay: bool
    touch_timestamp_ms: float | None
    photon_timestamp_ms: float | None
    touch_to_photon_ms: float | None
    failures: list[str]


def analyze_gesture(gesture_id_value: str, rows: list[TouchRow]) -> GestureResult:
    by_role = first_row_by_role(rows)
    roles_present = [role for role in REQUIRED_ROLES if role in by_role]
    missing_roles = [role for role in REQUIRED_ROLES if role not in by_role]
    physical = any(row.is_physical_uitouch for row in rows)
    replay = any(row.is_internal_replay for row in rows)
    failures: list[str] = []

    for role in missing_roles:
        failures.append(f"missing_{role}_row_for_gesture_{gesture_id_value}")

    if replay:
        failures.append(f"internal_replay_not_accepted_for_gesture_{gesture_id_value}")
    if not physical:
        failures.append(f"missing_physical_uitouch_for_gesture_{gesture_id_value}")

    touch_ts: float | None = None
    photon_ts: float | None = None
    anchor = by_role.get(TOUCH_ANCHOR_ROLE)
    if anchor is not None:
        if is_valid_timestamp(anchor.timestamp_ms):
            touch_ts = anchor.timestamp_ms
        else:
            failures.append(f"missing_timestamp_{TOUCH_ANCHOR_ROLE}_row_for_gesture_{gesture_id_value}")
    photon = by_role.get(PHOTON_ANCHOR_ROLE)
    if photon is not None:
        if is_valid_timestamp(photon.timestamp_ms):
            photon_ts = photon.timestamp_ms
        else:
            failures.append(f"missing_timestamp_{PHOTON_ANCHOR_ROLE}_row_for_gesture_{gesture_id_value}")

    touch_to_photon: float | None = None
    if touch_ts is not None and photon_ts is not None:
        touch_to_photon = photon_ts - touch_ts
        if touch_to_photon < 0:
            failures.append(f"photon_before_touch_for_gesture_{gesture_id_value}")

    return GestureResult(
        gesture_id=gesture_id_value,
        roles_present=roles_present,
        missing_roles=missing_roles,
        physical_uitouch=physical,
        internal_replay=replay,
        touch_timestamp_ms=touch_ts,
        photon_timestamp_ms=photon_ts,
        touch_to_photon_ms=touch_to_photon,
        failures=failures,
    )


def analyze(
    paths: list[Path],
    *,
    gesture_id_filter: str | None = None,
    allow_invalid_json: bool = False,
    min_gestures: int = 1,
    max_p95_ms: float | None = None,
    max_touch_to_photon_ms: float | None = None,
) -> dict[str, Any]:
    records, invalid_json = load_jsonl(paths)
    rows = touch_rows(records)

    grouped: dict[str, list[TouchRow]] = {}
    ungrouped_row_count = 0
    for row in rows:
        if row.gesture_id is None:
            ungrouped_row_count += 1
            continue
        if gesture_id_filter is not None and row.gesture_id != gesture_id_filter:
            continue
        grouped.setdefault(row.gesture_id, []).append(row)

    failures: list[str] = []
    if invalid_json and not allow_invalid_json:
        failures.append(f"invalid_json_record_count_{len(invalid_json)}")

    if gesture_id_filter is not None and gesture_id_filter not in grouped:
        failures.append(f"missing_touch_gesture_{gesture_id_filter}")

    if ungrouped_row_count:
        failures.append(f"touch_rows_without_gesture_id_{ungrouped_row_count}")

    gesture_results = [
        analyze_gesture(gesture, grouped[gesture])
        for gesture in sorted(grouped)
    ]
    for result in gesture_results:
        failures.extend(result.failures)

    complete_gestures = [
        result
        for result in gesture_results
        if not result.missing_roles
        and result.physical_uitouch
        and not result.internal_replay
        and result.touch_to_photon_ms is not None
        and result.touch_to_photon_ms >= 0
    ]

    if len(complete_gestures) < min_gestures:
        failures.append(
            f"too_few_complete_touch_gestures_value_{len(complete_gestures)}_min_{min_gestures}"
        )

    latencies = [result.touch_to_photon_ms for result in complete_gestures]
    latencies = [value for value in latencies if value is not None]
    p95 = percentile(latencies, 0.95)
    p50 = percentile(latencies, 0.50)
    max_latency = max(latencies) if latencies else None
    mean_latency = sum(latencies) / len(latencies) if latencies else None

    if max_p95_ms is not None and p95 is not None and p95 > max_p95_ms:
        failures.append(
            f"touch_to_photon_p95_ms_too_high_value_{fmt_number(p95)}_max_{fmt_number(max_p95_ms)}"
        )
    if (
        max_touch_to_photon_ms is not None
        and max_latency is not None
        and max_latency > max_touch_to_photon_ms
    ):
        failures.append(
            f"touch_to_photon_max_ms_too_high_value_{fmt_number(max_latency)}_max_{fmt_number(max_touch_to_photon_ms)}"
        )

    gestures_payload = {
        result.gesture_id: {
            "roles_present": result.roles_present,
            "missing_roles": result.missing_roles,
            "physical_uitouch": result.physical_uitouch,
            "internal_replay": result.internal_replay,
            "touch_timestamp_ms": result.touch_timestamp_ms,
            "photon_timestamp_ms": result.photon_timestamp_ms,
            "touch_to_photon_ms": result.touch_to_photon_ms,
            "failures": result.failures,
        }
        for result in gesture_results
    }

    return {
        "schema": SCHEMA,
        "status": "pass" if not failures else "fail",
        "failures": failures,
        "log_paths": [str(path) for path in paths],
        "record_count": len(records),
        "touch_row_count": len(rows),
        "gesture_count": len(grouped),
        "complete_gesture_count": len(complete_gestures),
        "touch_rows_without_gesture_id": ungrouped_row_count,
        "invalid_json_record_count": len(invalid_json),
        "invalid_json_records": [
            {
                "source_path": str(item.path),
                "line_number": item.line_number,
                "message": item.message,
            }
            for item in invalid_json[:10]
        ],
        "required_roles": list(REQUIRED_ROLES),
        "gesture_id_filter": gesture_id_filter,
        "min_gestures": min_gestures,
        "touch_to_photon_ms": {
            "count": len(latencies),
            "p50_ms": p50,
            "p95_ms": p95,
            "max_ms": max_latency,
            "mean_ms": mean_latency,
            "values_ms": latencies,
        },
        "thresholds_ms": {
            "touch_to_photon_p95_ms": max_p95_ms,
            "touch_to_photon_max_ms": max_touch_to_photon_ms,
        },
        "gestures": gestures_payload,
    }


def main() -> int:
    parser = argparse.ArgumentParser(
        description=(
            "Analyze touch-to-photon latency JSONL logs for physical two-finger "
            "slice gestures: assert the per-gesture acceptance row set "
            "(mode / visual / request / drag-summary / model-commit), require "
            "genuine physical UITouch evidence, and gate the touch-to-photon p95."
        )
    )
    parser.add_argument("--log", action="append", required=True, type=Path)
    parser.add_argument("--gesture-id")
    parser.add_argument("--allow-invalid-json", action="store_true")
    parser.add_argument("--min-gestures", type=int, default=1)
    parser.add_argument("--max-p95-ms", type=float)
    parser.add_argument("--max-touch-to-photon-ms", type=float)
    parser.add_argument("--summary", type=Path)
    args = parser.parse_args()

    payload = analyze(
        args.log,
        gesture_id_filter=args.gesture_id,
        allow_invalid_json=args.allow_invalid_json,
        min_gestures=args.min_gestures,
        max_p95_ms=args.max_p95_ms,
        max_touch_to_photon_ms=args.max_touch_to_photon_ms,
    )
    output = json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True)
    print(output)
    if args.summary:
        args.summary.parent.mkdir(parents=True, exist_ok=True)
        args.summary.write_text(output + "\n", encoding="utf-8")
    return 0 if not payload["failures"] else 5


if __name__ == "__main__":
    raise SystemExit(main())
