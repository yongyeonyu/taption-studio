#!/usr/bin/env python3
"""Analyze the real-touch cut-boundary drag series captured by CutBoundaryDragUITests.

OWNER PAIN #2 (KPD-199/201): "컷 경계 조절이 안돼" — the cut-boundary pin does not
move under a real drag. The CutBoundaryDragUITests XCUITest reads a ruler
cut-boundary pin's anchored frame, performs a REAL press-and-drag, then re-reads
the pin, emitting a `cut_boundary_drag_series` JSONL row of {before_frame,
after_frame, moved, pin_count_before, pin_count_after, added}. This analyzer
reads that series and decides whether the boundary actually MOVED (and, when
present, whether the long-press ADD produced a new pin):

    verdict "moved"     -> after_frame differs from before_frame          (PASS, exit 0)
    verdict "unchanged" -> after_frame equals before_frame (boundary stuck) (FAIL)

Fail-closed: an absent series, a malformed row, or an unchanged boundary all
produce a nonzero exit so a regression cannot pass silently.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path
from typing import Any

DRAG_EVENT = "cut_boundary_drag_series"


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


def analyze_drag(record: dict[str, Any]) -> dict[str, Any]:
    before = _int_field(record, "before_frame")
    after = _int_field(record, "after_frame")
    if before is None or after is None:
        return {
            "verdict": "unchanged",
            "before_frame": before,
            "after_frame": after,
            "failures": ["malformed_cut_boundary_drag_series"],
        }

    failures: list[str] = []
    moved = after != before
    if not moved:
        failures.append("cut_boundary_did_not_move")

    result: dict[str, Any] = {
        "verdict": "moved" if moved else "unchanged",
        "before_frame": before,
        "after_frame": after,
        "delta": after - before,
        "failures": failures,
    }

    # The long-press ADD is an OPTIONAL secondary signal: only judged when the
    # test recorded pin counts. A recorded add that did not increase the pin
    # count is a soft failure so the add regression is not silent either.
    count_before = _int_field(record, "pin_count_before")
    count_after = _int_field(record, "pin_count_after")
    if count_before is not None and count_after is not None:
        result["pin_count_before"] = count_before
        result["pin_count_after"] = count_after
        result["added"] = count_after > count_before
        if isinstance(record.get("added"), bool) and record["added"] and count_after <= count_before:
            failures.append("cut_boundary_add_reported_but_pin_count_did_not_increase")

    return result


def analyze(paths: list[Path]) -> dict[str, Any]:
    records = list(iter_records(paths))
    failures: list[str] = []
    invalid_json = [r for r in records if r.get("event") == "invalid_json"]
    if invalid_json:
        failures.append("invalid_json_record_present")

    drag_records = [r for r in records if r.get("event") == DRAG_EVENT]
    if not drag_records:
        failures.append("missing_cut_boundary_drag_series")
        return {
            "status": "failed",
            "verdict": "unchanged",
            "failures": failures,
            "log_paths": [str(p) for p in paths],
            "record_count": len(records),
            "series": [],
        }

    series_results: list[dict[str, Any]] = []
    for record in drag_records:
        result = analyze_drag(record)
        failures.extend(result["failures"])
        series_results.append(result)

    return {
        "status": "ok" if not failures else "failed",
        "verdict": worst_verdict(series_results),
        "failures": failures,
        "log_paths": [str(p) for p in paths],
        "record_count": len(records),
        "invalid_json_record_count": len(invalid_json),
        "series": series_results,
    }


VERDICT_RANK = {"moved": 0, "unchanged": 1}


def worst_verdict(series_results: list[dict[str, Any]]) -> str:
    if not series_results:
        return "unchanged"
    return max(
        (r.get("verdict", "unchanged") for r in series_results),
        key=lambda v: VERDICT_RANK.get(v, 1),
    )


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Analyze real-touch cut-boundary drag series (KPD-199 pin-move gate)."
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
