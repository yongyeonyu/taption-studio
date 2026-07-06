#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json
from pathlib import Path
from typing import Any


def first_json_object(text: str) -> dict[str, Any]:
    start = text.find("{")
    if start < 0:
        raise ValueError("no JSON object found")
    depth = 0
    in_string = False
    escaped = False
    for index in range(start, len(text)):
        char = text[index]
        if in_string:
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == '"':
                in_string = False
            continue
        if char == '"':
            in_string = True
        elif char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                payload = json.loads(text[start : index + 1])
                if not isinstance(payload, dict):
                    raise ValueError("JSON payload is not an object")
                return payload
    raise ValueError("unterminated JSON object")


def load_summary(path: Path) -> dict[str, Any]:
    return first_json_object(path.read_text(encoding="utf-8"))


def number(summary: dict[str, Any], key: str) -> float | None:
    value = summary.get(key)
    if isinstance(value, bool):
        return None
    if isinstance(value, (int, float)):
        return float(value)
    return None


def compare(
    baseline_path: Path,
    candidate_path: Path,
    *,
    cpu_tolerance_percent: float,
) -> dict[str, Any]:
    baseline = load_summary(baseline_path)
    candidate = load_summary(candidate_path)
    failures: list[str] = []

    baseline_cpu = number(baseline, "cpu_p95_percent")
    candidate_cpu = number(candidate, "cpu_p95_percent")
    if baseline_cpu is None:
        failures.append("baseline_cpu_p95_missing")
    if candidate_cpu is None:
        failures.append("candidate_cpu_p95_missing")
    if baseline_cpu is not None and candidate_cpu is not None:
        allowed = baseline_cpu + cpu_tolerance_percent
        if candidate_cpu > allowed:
            failures.append(
                "candidate_cpu_p95_above_baseline_"
                f"value_{candidate_cpu:g}_baseline_{baseline_cpu:g}_"
                f"tolerance_{cpu_tolerance_percent:g}"
            )

    for key in ("display_fps_max", "frame_drop_count", "frame_drop_evidence_record_count"):
        if key not in baseline:
            failures.append(f"baseline_{key}_missing")
        if key not in candidate:
            failures.append(f"candidate_{key}_missing")

    return {
        "status": "ok" if not failures else "failed",
        "failures": failures,
        "baseline_path": str(baseline_path),
        "candidate_path": str(candidate_path),
        "baseline_cpu_p95_percent": baseline_cpu,
        "candidate_cpu_p95_percent": candidate_cpu,
        "cpu_tolerance_percent": cpu_tolerance_percent,
        "candidate_cpu_delta_percent": (
            None if baseline_cpu is None or candidate_cpu is None else candidate_cpu - baseline_cpu
        ),
        "baseline_display_fps_max": baseline.get("display_fps_max"),
        "candidate_display_fps_max": candidate.get("display_fps_max"),
        "baseline_frame_drop_count": baseline.get("frame_drop_count"),
        "candidate_frame_drop_count": candidate.get("frame_drop_count"),
        "proof_boundary": {
            "requires_flag_off_baseline": True,
            "requires_flag_on_candidate": True,
            "candidate_cpu_p95_must_not_exceed_baseline": True,
        },
    }


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Compare retained-engine playhead flag-off and flag-on device summaries."
    )
    parser.add_argument("--baseline-device-summary", required=True, type=Path)
    parser.add_argument("--candidate-device-summary", required=True, type=Path)
    parser.add_argument("--summary", type=Path)
    parser.add_argument("--cpu-tolerance-percent", type=float, default=0.0)
    args = parser.parse_args()

    payload = compare(
        args.baseline_device_summary,
        args.candidate_device_summary,
        cpu_tolerance_percent=args.cpu_tolerance_percent,
    )
    output = json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True)
    print(output)
    if args.summary:
        args.summary.parent.mkdir(parents=True, exist_ok=True)
        args.summary.write_text(output + "\n", encoding="utf-8")
    return 0 if payload["status"] == "ok" else 5


if __name__ == "__main__":
    raise SystemExit(main())
