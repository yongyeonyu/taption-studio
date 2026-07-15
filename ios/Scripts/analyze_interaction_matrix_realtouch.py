#!/usr/bin/env python3
"""Analyze the G1 real-touch matrix-extension series captured by
InteractionMatrixRealTouchUITests.

G1 layers real gestures (drag / scrub / pinch) on top of the 30min/1000-subtitle
editing-latency matrix, closing the cells the in-app matrix defers to XCUI
(B4 pinch, D2 nav drag, D3 global-canvas scrub). Each XCUI case appends an
`interaction_matrix_realtouch_series` JSONL row of {gesture, matrix_case,
before_frame, after_frame, delta, advanced, completed, [samples]}. This analyzer
reads those rows and decides, per gesture, whether the real touch actually
drove the editor:

    moving gestures (trackpad_navigation_drag, global_canvas_scrub)
        verdict "advanced"  -> after_frame > before_frame AND, when samples are
                               present, the playhead tracks monotonically   (PASS)
        verdict "stuck"     -> no forward travel / backward jump             (FAIL)

    responsiveness gestures (timeline_pinch_zoom)
        verdict "responsive" -> completed == true (editor kept surfacing the
                                playhead value after the pinch)             (PASS)
        verdict "unresponsive" -> completed == false                        (FAIL)

Fail-closed: an absent series, a malformed row, or any stuck/unresponsive
gesture produces a nonzero exit so a matrix regression cannot pass silently.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path
from typing import Any

MATRIX_EVENT = "interaction_matrix_realtouch_series"
MOVING_GESTURES = {"trackpad_navigation_drag", "global_canvas_scrub"}
RESPONSIVENESS_GESTURES = {"timeline_pinch_zoom"}


def iter_records(paths: list[Path]):
    for path in paths:
        with path.open("r", encoding="utf-8") as handle:
            for line_number, line in enumerate(handle, start=1):
                line = line.strip()
                if not line:
                    continue
                try:
                    payload = json.loads(line)
                except json.JSONDecodeError as exc:
                    yield {
                        "event": "invalid_json",
                        "log_path": str(path),
                        "line_number": line_number,
                        "error": str(exc),
                    }
                    continue
                if isinstance(payload, dict):
                    yield payload
                else:
                    yield {
                        "event": "invalid_json",
                        "log_path": str(path),
                        "line_number": line_number,
                        "error": "record is not an object",
                    }


def _int_field(record: dict[str, Any], key: str) -> int | None:
    value = record.get(key)
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return None
    return int(value)


def _monotonic_nondecreasing(samples: list[dict[str, Any]]) -> bool:
    frames = [_int_field(s, "frame") for s in samples if isinstance(s, dict)]
    frames = [f for f in frames if f is not None]
    return all(b >= a for a, b in zip(frames, frames[1:]))


def analyze_gesture(record: dict[str, Any]) -> dict[str, Any]:
    gesture = record.get("gesture")
    matrix_case = record.get("matrix_case")
    before = _int_field(record, "before_frame")
    after = _int_field(record, "after_frame")
    failures: list[str] = []

    if not isinstance(gesture, str) or before is None or after is None:
        return {
            "gesture": gesture,
            "matrix_case": matrix_case,
            "verdict": "malformed",
            "failures": ["malformed_interaction_matrix_realtouch_series"],
        }

    if gesture in MOVING_GESTURES:
        advanced = after > before
        if not advanced:
            failures.append(f"{gesture}_did_not_advance")
        samples = record.get("samples")
        if isinstance(samples, list) and samples and not _monotonic_nondecreasing(samples):
            failures.append(f"{gesture}_playhead_jumped_backward")
        verdict = "advanced" if not failures else "stuck"
    elif gesture in RESPONSIVENESS_GESTURES:
        completed = record.get("completed")
        if completed is not True:
            failures.append(f"{gesture}_editor_unresponsive_after_gesture")
        verdict = "responsive" if not failures else "unresponsive"
    else:
        failures.append(f"unknown_gesture:{gesture}")
        verdict = "unknown"

    return {
        "gesture": gesture,
        "matrix_case": matrix_case,
        "verdict": verdict,
        "before_frame": before,
        "after_frame": after,
        "delta": after - before,
        "failures": failures,
    }


def analyze(paths: list[Path]) -> dict[str, Any]:
    records = list(iter_records(paths))
    failures: list[str] = []
    invalid_json = [r for r in records if r.get("event") == "invalid_json"]
    if invalid_json:
        failures.append("invalid_json_record_present")

    matrix_records = [r for r in records if r.get("event") == MATRIX_EVENT]
    if not matrix_records:
        failures.append("missing_interaction_matrix_realtouch_series")
        return {
            "status": "failed",
            "failures": failures,
            "log_paths": [str(p) for p in paths],
            "record_count": len(records),
            "series": [],
        }

    series_results: list[dict[str, Any]] = []
    for record in matrix_records:
        result = analyze_gesture(record)
        failures.extend(result["failures"])
        series_results.append(result)

    return {
        "status": "ok" if not failures else "failed",
        "failures": failures,
        "log_paths": [str(p) for p in paths],
        "record_count": len(records),
        "invalid_json_record_count": len(invalid_json),
        "gesture_count": len(series_results),
        "series": series_results,
    }


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Analyze real-touch matrix-extension series (G1 drag/scrub/pinch gate)."
    )
    parser.add_argument("--log", action="append", required=True, type=Path)
    parser.add_argument("--summary", type=Path)
    args = parser.parse_args()

    payload = analyze(args.log)
    output = json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True)
    print(output)
    if args.summary:
        args.summary.parent.mkdir(parents=True, exist_ok=True)
        args.summary.write_text(output + "\n", encoding="utf-8")
    return 0 if not payload["failures"] else 5


if __name__ == "__main__":
    raise SystemExit(main())
