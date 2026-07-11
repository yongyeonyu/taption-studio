#!/usr/bin/env python3
"""Analyze the real-touch playhead-motion series captured by PlaybackMotionUITests.

OWNER PAIN #1 (KPD-211): playback freeze. The PlaybackMotionUITests XCUITest taps
the real Play control and samples the on-screen playhead frame over ~2-3 seconds,
emitting a `playhead_motion_series` JSONL row of {t, frame} samples. This analyzer
reads that series and decides whether the playhead was actually MOVING:

    verdict "moving"  -> playhead advanced with no long stall  (PASS, exit 0)
    verdict "stalled" -> playhead advanced but had a long no-advance gap (FAIL)
    verdict "frozen"  -> playhead never advanced across the series (FAIL)

Fail-closed: an absent series, a non-monotonic series (playhead jumped backward),
or a frozen/stalled series all produce a nonzero exit so a regression cannot pass
silently.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path
from typing import Any

MOTION_EVENT = "playhead_motion_series"

# A run with a no-advance gap longer than this many consecutive samples is flagged
# "stalled" — the playhead paused visibly mid-playback even though it eventually
# moved. Kept conservative so an ordinary inter-frame sample does not trip it.
DEFAULT_MAX_STALL_SAMPLES = 3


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


def extract_frames(record: dict[str, Any]) -> list[int] | None:
    """Return the ordered frame values from a motion-series record, or None."""
    samples = record.get("samples")
    if not isinstance(samples, list):
        return None
    frames: list[int] = []
    for sample in samples:
        if not isinstance(sample, dict):
            return None
        value = sample.get("frame")
        if isinstance(value, bool) or not isinstance(value, (int, float)):
            return None
        frames.append(int(value))
    return frames


def max_stall_gap(frames: list[int]) -> int:
    """Longest run of consecutive samples with no forward advance."""
    longest = 0
    current = 0
    for index in range(1, len(frames)):
        if frames[index] <= frames[index - 1]:
            current += 1
            longest = max(longest, current)
        else:
            current = 0
    return longest


def analyze_series(
    frames: list[int],
    *,
    max_stall_samples: int,
) -> dict[str, Any]:
    if not frames:
        return {
            "verdict": "frozen",
            "sample_count": 0,
            "strictly_increasing": False,
            "monotonic": True,
            "total_travel": 0,
            "max_stall_gap": 0,
            "failures": ["no_playhead_frame_samples"],
        }

    monotonic = all(frames[i] >= frames[i - 1] for i in range(1, len(frames)))
    strictly_increasing = all(frames[i] > frames[i - 1] for i in range(1, len(frames)))
    total_travel = frames[-1] - frames[0]
    stall_gap = max_stall_gap(frames)

    failures: list[str] = []
    if not monotonic:
        failures.append("playhead_went_backward")

    if total_travel <= 0:
        verdict = "frozen"
        failures.append("playhead_frozen_no_advance")
    elif stall_gap > max_stall_samples:
        verdict = "stalled"
        failures.append(
            f"playhead_stalled_gap_{stall_gap}_max_{max_stall_samples}"
        )
    elif not monotonic:
        verdict = "regressed"
    else:
        verdict = "moving"

    return {
        "verdict": verdict,
        "sample_count": len(frames),
        "strictly_increasing": strictly_increasing,
        "monotonic": monotonic,
        "total_travel": total_travel,
        "max_stall_gap": stall_gap,
        "frames": frames,
        "failures": failures,
    }


def analyze(
    paths: list[Path],
    *,
    max_stall_samples: int,
) -> dict[str, Any]:
    records = list(iter_records(paths))
    failures: list[str] = []
    invalid_json = [r for r in records if r.get("event") == "invalid_json"]
    if invalid_json:
        failures.append("invalid_json_record_present")

    motion_records = [r for r in records if r.get("event") == MOTION_EVENT]
    if not motion_records:
        failures.append("missing_playhead_motion_series")
        return {
            "status": "failed",
            "verdict": "frozen",
            "failures": failures,
            "log_paths": [str(p) for p in paths],
            "record_count": len(records),
            "series": [],
        }

    series_results: list[dict[str, Any]] = []
    for record in motion_records:
        frames = extract_frames(record)
        if frames is None:
            failures.append("malformed_playhead_motion_series")
            series_results.append({"verdict": "frozen", "failures": ["malformed_samples"]})
            continue
        result = analyze_series(frames, max_stall_samples=max_stall_samples)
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


VERDICT_RANK = {"moving": 0, "stalled": 1, "regressed": 2, "frozen": 3}


def worst_verdict(series_results: list[dict[str, Any]]) -> str:
    if not series_results:
        return "frozen"
    return max(
        (r.get("verdict", "frozen") for r in series_results),
        key=lambda v: VERDICT_RANK.get(v, 3),
    )


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Analyze real-touch playhead-motion series (KPD-211 freeze gate)."
    )
    parser.add_argument("--log", action="append", required=True, type=Path)
    parser.add_argument(
        "--max-stall-samples",
        type=int,
        default=DEFAULT_MAX_STALL_SAMPLES,
        help="Longest tolerated no-advance run before the verdict is 'stalled'.",
    )
    parser.add_argument("--summary", type=Path)
    args = parser.parse_args()

    payload = analyze(args.log, max_stall_samples=args.max_stall_samples)
    output = json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True)
    print(output)
    if args.summary:
        args.summary.parent.mkdir(parents=True, exist_ok=True)
        args.summary.write_text(output + "\n", encoding="utf-8")
    return 0 if not payload["failures"] else 5


if __name__ == "__main__":
    raise SystemExit(main())
