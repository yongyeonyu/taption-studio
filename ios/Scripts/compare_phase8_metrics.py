#!/usr/bin/env python3
"""Compare Taption Phase8 playback metric JSON files."""

from __future__ import annotations

import argparse
import json
import math
import pathlib
import sys
from typing import Any


REQUIRED_NUMERIC_KEYS = (
    "sample_count",
    "cpu_p95",
    "rss_p95",
    "frame_drop_count",
    "frame_drop_p95_ms",
    "max_elapsed_ms",
)

OPTIONAL_LESS_OR_EQUAL_KEYS = (
    "timeline_render_packet_sample_count",
    "timeline_packet_invalidation_trace_count",
    "timeline_render_cadence_trace_count",
    "timeline_metal_frame_trace_count",
    "metal_command_buffer_commit_count_max",
    "metal_static_geometry_rebuild_count_max",
    "metal_buffer_realloc_count_max",
    "subtitle_surface_timeline_metal_frame_trace_count",
    "subtitle_surface_command_buffer_commit_count_max",
    "subtitle_surface_static_geometry_rebuild_count_max",
    "subtitle_surface_buffer_realloc_count_max",
)

OPTIONAL_GREATER_OR_EQUAL_KEYS = (
    "timeline_metal_drawable_skip_trace_count",
    "metal_drawable_skip_count_max",
)

OPTIONAL_LESS_OR_EQUAL_TOLERANCES = {
    # 60s UI metric windows can include/exclude one diagnostic tick at the
    # sample boundary even when playback behavior is unchanged.
    "timeline_render_packet_sample_count": 1.0,
    "timeline_packet_invalidation_trace_count": 1.0,
    "timeline_render_cadence_trace_count": 1.0,
    "subtitle_surface_timeline_metal_frame_trace_count": 1.0,
    # Metal frame/commit maxima can drift a few frames with simulator launch and
    # timer alignment. Keep this below known rejected deltas so real regressions
    # still fail.
    "timeline_metal_frame_trace_count": 10.0,
    "metal_command_buffer_commit_count_max": 10.0,
    "metal_static_geometry_rebuild_count_max": 10.0,
    "subtitle_surface_command_buffer_commit_count_max": 10.0,
    # Static rebuild and realloc counters are low-cardinality owner signals.
    "subtitle_surface_static_geometry_rebuild_count_max": 1.0,
    "metal_buffer_realloc_count_max": 0.0,
    "subtitle_surface_buffer_realloc_count_max": 0.0,
}


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Fail when a Phase8 candidate metric regresses from baseline."
    )
    parser.add_argument("baseline", help="Path to baseline Phase8 metric JSON")
    parser.add_argument("candidate", help="Path to candidate Phase8 metric JSON")
    parser.add_argument(
        "--cpu-p95-tolerance",
        type=float,
        default=0.0,
        help="Allowed candidate CPU p95 increase before failing.",
    )
    parser.add_argument(
        "--rss-p95-tolerance-bytes",
        type=float,
        default=0.0,
        help="Allowed candidate RSS p95 increase in bytes before failing.",
    )
    parser.add_argument(
        "--frame-drop-p95-tolerance-ms",
        type=float,
        default=0.0,
        help="Allowed candidate frame-drop p95 increase before failing.",
    )
    parser.add_argument(
        "--json",
        action="store_true",
        help="Emit machine-readable JSON summary.",
    )
    return parser.parse_args()


def load_metric(path: pathlib.Path) -> dict[str, Any]:
    try:
        with path.open(encoding="utf-8") as handle:
            value = json.load(handle)
    except OSError as error:
        raise ValueError(f"failed to read {path}: {error}") from error
    except json.JSONDecodeError as error:
        raise ValueError(f"failed to parse {path}: {error}") from error
    if not isinstance(value, dict):
        raise ValueError(f"{path} must contain a JSON object")
    return value


def numeric_value(metric: dict[str, Any], key: str, path: pathlib.Path) -> float:
    value = metric.get(key)
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise ValueError(f"{path} missing numeric metric: {key}")
    number = float(value)
    if not math.isfinite(number):
        raise ValueError(f"{path} has non-finite metric {key}: {value}")
    return number


def compare_less_or_equal(
    name: str,
    baseline: float,
    candidate: float,
    tolerance: float = 0.0,
) -> dict[str, Any]:
    delta = candidate - baseline
    passed = delta <= tolerance
    return {
        "metric": name,
        "baseline": baseline,
        "candidate": candidate,
        "delta": delta,
        "tolerance": tolerance,
        "passed": passed,
        "tolerated_regression": passed and delta > 0 and tolerance > 0,
    }


def compare_greater_or_equal(
    name: str,
    baseline: float,
    candidate: float,
    tolerance: float = 0.0,
) -> dict[str, Any]:
    delta = candidate - baseline
    passed = delta + tolerance >= 0
    return {
        "metric": name,
        "baseline": baseline,
        "candidate": candidate,
        "delta": delta,
        "tolerance": tolerance,
        "passed": passed,
        "tolerated_regression": passed and delta < 0 and tolerance > 0,
    }


def compare_metrics(
    baseline_metric: dict[str, Any],
    candidate_metric: dict[str, Any],
    baseline_path: pathlib.Path,
    candidate_path: pathlib.Path,
    args: argparse.Namespace,
) -> dict[str, Any]:
    baseline_values = {
        key: numeric_value(baseline_metric, key, baseline_path)
        for key in REQUIRED_NUMERIC_KEYS
    }
    candidate_values = {
        key: numeric_value(candidate_metric, key, candidate_path)
        for key in REQUIRED_NUMERIC_KEYS
    }
    comparisons = [
        compare_less_or_equal(
            "cpu_p95",
            baseline_values["cpu_p95"],
            candidate_values["cpu_p95"],
            args.cpu_p95_tolerance,
        ),
        compare_less_or_equal(
            "rss_p95",
            baseline_values["rss_p95"],
            candidate_values["rss_p95"],
            args.rss_p95_tolerance_bytes,
        ),
        compare_less_or_equal(
            "frame_drop_count",
            baseline_values["frame_drop_count"],
            candidate_values["frame_drop_count"],
        ),
        compare_less_or_equal(
            "frame_drop_p95_ms",
            baseline_values["frame_drop_p95_ms"],
            candidate_values["frame_drop_p95_ms"],
            args.frame_drop_p95_tolerance_ms,
        ),
    ]
    sample_count = compare_greater_or_equal(
        "sample_count_shortfall",
        baseline_values["sample_count"],
        candidate_values["sample_count"],
    )
    comparisons.append(sample_count)
    for key in OPTIONAL_LESS_OR_EQUAL_KEYS:
        if key in baseline_metric and key in candidate_metric:
            comparisons.append(
                compare_less_or_equal(
                    key,
                    numeric_value(baseline_metric, key, baseline_path),
                    numeric_value(candidate_metric, key, candidate_path),
                    OPTIONAL_LESS_OR_EQUAL_TOLERANCES.get(key, 0.0),
                )
            )
    for key in OPTIONAL_GREATER_OR_EQUAL_KEYS:
        if key in baseline_metric and key in candidate_metric:
            comparisons.append(
                compare_greater_or_equal(
                    f"{key}_shortfall",
                    numeric_value(baseline_metric, key, baseline_path),
                    numeric_value(candidate_metric, key, candidate_path),
                )
            )
    passed = all(comparison["passed"] for comparison in comparisons)
    tolerated_regressions = [
        comparison
        for comparison in comparisons
        if comparison.get("tolerated_regression")
    ]
    return {
        "status": "pass" if passed else "fail",
        "baseline": str(baseline_path),
        "candidate": str(candidate_path),
        "baseline_backend": baseline_metric.get("backend"),
        "candidate_backend": candidate_metric.get("backend"),
        "baseline_test_name": baseline_metric.get("test_name"),
        "candidate_test_name": candidate_metric.get("test_name"),
        "comparisons": comparisons,
        "warning_count": len(tolerated_regressions),
        "warnings": tolerated_regressions,
        "max_elapsed_ms": {
            "baseline": baseline_values["max_elapsed_ms"],
            "candidate": candidate_values["max_elapsed_ms"],
            "delta": candidate_values["max_elapsed_ms"]
            - baseline_values["max_elapsed_ms"],
        },
    }


def emit_text(summary: dict[str, Any]) -> None:
    print(f"status={summary['status']}")
    print(f"baseline={summary['baseline']}")
    print(f"candidate={summary['candidate']}")
    for comparison in summary["comparisons"]:
        marker = "PASS" if comparison["passed"] else "FAIL"
        print(
            f"{marker} {comparison['metric']}: "
            f"baseline={comparison['baseline']:.3f} "
            f"candidate={comparison['candidate']:.3f} "
            f"delta={comparison['delta']:.3f} "
            f"tolerance={comparison['tolerance']:.3f}"
        )
        if comparison.get("tolerated_regression"):
            print(
                f"WARN tolerated_regression {comparison['metric']}: "
                f"delta={comparison['delta']:.3f} "
                f"within_tolerance={comparison['tolerance']:.3f}"
            )
    elapsed = summary["max_elapsed_ms"]
    print(
        "INFO max_elapsed_ms: "
        f"baseline={elapsed['baseline']:.3f} "
        f"candidate={elapsed['candidate']:.3f} "
        f"delta={elapsed['delta']:.3f}"
    )


def main() -> int:
    args = parse_args()
    baseline_path = pathlib.Path(args.baseline)
    candidate_path = pathlib.Path(args.candidate)
    try:
        baseline_metric = load_metric(baseline_path)
        candidate_metric = load_metric(candidate_path)
        summary = compare_metrics(
            baseline_metric,
            candidate_metric,
            baseline_path,
            candidate_path,
            args,
        )
    except ValueError as error:
        print(f"error: {error}", file=sys.stderr)
        return 2
    if args.json:
        print(json.dumps(summary, indent=2, sort_keys=True))
    else:
        emit_text(summary)
    return 0 if summary["status"] == "pass" else 1


if __name__ == "__main__":
    raise SystemExit(main())
