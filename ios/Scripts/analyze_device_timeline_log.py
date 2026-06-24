#!/usr/bin/env python3
"""Summarize Taption real-device timeline automation logs."""

from __future__ import annotations

import argparse
import datetime as dt
import json
import math
import pathlib
import sys
from collections import Counter
from typing import Any


SESSION_ANCHOR_EVENTS = {"app_launched", "diagnostic_session_started"}


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Analyze real-device Taption timeline logs."
    )
    parser.add_argument("--latest", required=True, help="Path to latest.jsonl")
    parser.add_argument("--input", help="Optional path to input.jsonl")
    parser.add_argument(
        "--max-age-seconds",
        type=int,
        default=7200,
        help="Maximum accepted age for the latest app_launched event.",
    )
    parser.add_argument(
        "--require-backend",
        choices=("swiftui", "layer", "metal"),
        help="Fail unless render samples use this backend.",
    )
    parser.add_argument(
        "--require-fresh",
        action="store_true",
        help="Fail if app_launched is missing, stale, or has no session id.",
    )
    parser.add_argument(
        "--min-playback-samples",
        type=int,
        default=0,
        help=(
            "Fail unless at least this many playing playback_performance_sample "
            "events are present after app_launched."
        ),
    )
    return parser.parse_args()


def load_jsonl(path: pathlib.Path) -> list[dict[str, Any]]:
    records: list[dict[str, Any]] = []
    with path.open(encoding="utf-8", errors="ignore") as handle:
        for line in handle:
            line = line.strip()
            if not line:
                continue
            try:
                record = json.loads(line)
            except json.JSONDecodeError:
                continue
            if isinstance(record, dict):
                records.append(record)
    return records


def parse_timestamp(value: Any) -> dt.datetime | None:
    if not isinstance(value, str) or not value:
        return None
    try:
        return dt.datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        return None


def percentile(values: list[float], pct: float) -> float | None:
    if not values:
        return None
    ordered = sorted(values)
    index = int(round((len(ordered) - 1) * pct / 100.0))
    return ordered[min(max(index, 0), len(ordered) - 1)]


def fmt(value: float | None) -> str:
    if value is None:
        return "n/a"
    if math.isfinite(value):
        return f"{value:.2f}"
    return str(value)


def latest_launch(records: list[dict[str, Any]]) -> dict[str, Any] | None:
    launches = [
        record
        for record in records
        if record.get("event") in SESSION_ANCHOR_EVENTS
    ]
    return launches[-1] if launches else None


def records_after_launch(
    records: list[dict[str, Any]],
    launch_timestamp: dt.datetime | None,
) -> list[dict[str, Any]]:
    if launch_timestamp is None:
        return records
    filtered: list[dict[str, Any]] = []
    for record in records:
        timestamp = parse_timestamp(record.get("timestamp"))
        if timestamp is None or timestamp >= launch_timestamp:
            filtered.append(record)
    return filtered


def main() -> int:
    args = parse_args()
    latest_path = pathlib.Path(args.latest)
    input_path = pathlib.Path(args.input) if args.input else None
    if not latest_path.exists():
        print(f"missing latest log: {latest_path}", file=sys.stderr)
        return 2

    records = load_jsonl(latest_path)
    launch = latest_launch(records)
    launch_timestamp = parse_timestamp(launch.get("timestamp")) if launch else None
    session_id = launch.get("automation_session_id") if launch else None
    failures: list[str] = []

    if not records:
        failures.append("latest log is empty")
    if launch is None:
        failures.append("missing app_launched or diagnostic_session_started")
    if launch is not None and not isinstance(session_id, str):
        failures.append("session anchor missing automation_session_id")
    if launch is not None and launch_timestamp is None:
        failures.append("session anchor missing parseable timestamp")

    age_seconds: int | None = None
    if launch_timestamp is not None:
        now = dt.datetime.now(dt.timezone.utc)
        age_seconds = int((now - launch_timestamp).total_seconds())
        if args.require_fresh and age_seconds > args.max_age_seconds:
            failures.append(
                f"app_launched stale age_seconds={age_seconds} "
                f"max={args.max_age_seconds}"
            )

    scoped_records = records_after_launch(records, launch_timestamp)
    backend_counts: Counter[str] = Counter()
    display_hz_counts: Counter[str] = Counter()
    drop_values: list[float] = []
    cpu_values: list[float] = []
    visible_counts: list[float] = []
    playback_samples = 0

    for record in scoped_records:
        backend = record.get("render_backend") or record.get("timeline_render_backend")
        if isinstance(backend, str):
            backend_counts[backend] += 1
        display_hz = record.get("display_hz")
        if display_hz is not None:
            display_hz_counts[str(display_hz)] += 1
        if record.get("event") == "timeline_playback_render_frame_drop":
            value = record.get("frame_drop_ms")
            if isinstance(value, (int, float)):
                drop_values.append(float(value))
        if record.get("event") == "playback_performance_sample":
            if record.get("is_playing") is True:
                playback_samples += 1
                cpu = record.get("process_cpu_percent")
                if isinstance(cpu, (int, float)):
                    cpu_values.append(float(cpu))
        if record.get("event") == "timeline_render_packet_sample":
            visible = record.get("visible_segment_count")
            if isinstance(visible, (int, float)):
                visible_counts.append(float(visible))

    if args.require_backend:
        if backend_counts and set(backend_counts) != {args.require_backend}:
            failures.append(
                f"backend mismatch expected={args.require_backend} "
                f"actual={dict(backend_counts)}"
            )
        elif not backend_counts:
            failures.append(f"no render_backend samples for {args.require_backend}")

    if playback_samples < args.min_playback_samples:
        failures.append(
            f"playback workload missing samples={playback_samples} "
            f"min={args.min_playback_samples}"
        )

    input_sessions: Counter[str] = Counter()
    if input_path and input_path.exists():
        for record in load_jsonl(input_path):
            value = record.get("automation_session_id")
            if isinstance(value, str) and value:
                input_sessions[value] += 1
        if isinstance(session_id, str) and input_sessions and set(input_sessions) != {session_id}:
            failures.append(
                f"input session mismatch expected={session_id} "
                f"actual={dict(input_sessions)}"
            )

    summary = {
        "latest_path": str(latest_path),
        "input_path": str(input_path) if input_path else "",
        "automation_session_id": session_id or "",
        "session_anchor_event": launch.get("event") if launch else "",
        "app_launched": launch.get("timestamp") if launch else "",
        "age_seconds": age_seconds,
        "record_count_after_launch": len(scoped_records),
        "backend_counts": dict(backend_counts),
        "display_hz_counts": dict(display_hz_counts),
        "frame_drop_count": len(drop_values),
        "frame_drop_p50_ms": percentile(drop_values, 50),
        "frame_drop_p95_ms": percentile(drop_values, 95),
        "frame_drop_max_ms": max(drop_values) if drop_values else None,
        "playback_sample_count": playback_samples,
        "cpu_p50_percent": percentile(cpu_values, 50),
        "cpu_p95_percent": percentile(cpu_values, 95),
        "visible_segment_p95": percentile(visible_counts, 95),
        "visible_segment_max": max(visible_counts) if visible_counts else None,
        "input_session_counts": dict(input_sessions),
        "failures": failures,
    }

    print(json.dumps(summary, ensure_ascii=False, sort_keys=True, indent=2))
    if drop_values:
        print(
            "timeline_summary "
            f"backend={dict(backend_counts)} "
            f"display_hz={dict(display_hz_counts)} "
            f"frame_drop_p95_ms={fmt(summary['frame_drop_p95_ms'])} "
            f"cpu_p95_percent={fmt(summary['cpu_p95_percent'])} "
            f"visible_segment_max={fmt(summary['visible_segment_max'])}"
        )
    if failures:
        return 5
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
