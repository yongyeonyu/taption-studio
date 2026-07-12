#!/usr/bin/env python3
"""Validate real XCTOSSignpostMetric output against paired app interval logs."""

import argparse
import json
import sys
from pathlib import Path


REQUIRED_METRICS = {
    "Frame Rate (scrub)",
    "Duration (scrub)",
    "Hitch Time Ratio (scrub)",
}


def evaluate(
    metrics_payload,
    log_records,
    *,
    minimum_measurements=5,
    minimum_frame_rate_mean=None,
    maximum_hitch_ratio_mean=None,
):
    metric_rows = []
    for test in metrics_payload:
        for run in test.get("testRuns", []):
            metric_rows.extend(run.get("metrics", []))
    by_name = {row.get("displayName"): row for row in metric_rows}
    scrub_started = [
        row for row in log_records
        if row.get("event") == "performance_interaction_interval_started"
        and row.get("interaction") == "scrub"
    ]
    scrub_completed = [
        row for row in log_records
        if row.get("event") == "performance_interaction_interval_completed"
        and row.get("interaction") == "scrub"
    ]
    checks = []
    for name in sorted(REQUIRED_METRICS):
        measurements = by_name.get(name, {}).get("measurements", [])
        checks.append({
            "check": f"metric_{name}",
            "passed": len(measurements) >= minimum_measurements,
            "measurement_count": len(measurements),
        })
    completed_durations = [float(row.get("duration_ms") or 0) for row in scrub_completed]
    checks.extend([
        {
            "check": "scrub_interval_pairs",
            "passed": len(scrub_started) == len(scrub_completed)
            and len(scrub_completed) >= minimum_measurements,
            "started": len(scrub_started),
            "completed": len(scrub_completed),
        },
        {
            "check": "positive_completed_durations",
            "passed": bool(completed_durations)
            and all(value > 0 for value in completed_durations),
        },
    ])
    summaries = {}
    for name, row in by_name.items():
        values = [float(value) for value in row.get("measurements", [])]
        if not values:
            continue
        summaries[name] = {
            "count": len(values),
            "minimum": min(values),
            "maximum": max(values),
            "mean": sum(values) / len(values),
            "unit": row.get("unitOfMeasurement", ""),
        }
    frame_rate_mean = summaries.get("Frame Rate (scrub)", {}).get("mean")
    hitch_ratio_mean = summaries.get("Hitch Time Ratio (scrub)", {}).get("mean")
    if minimum_frame_rate_mean is not None:
        checks.append({
            "check": "minimum_frame_rate_mean",
            "passed": frame_rate_mean is not None
            and frame_rate_mean >= minimum_frame_rate_mean,
            "actual": frame_rate_mean,
            "minimum": minimum_frame_rate_mean,
        })
    if maximum_hitch_ratio_mean is not None:
        checks.append({
            "check": "maximum_hitch_ratio_mean",
            "passed": hitch_ratio_mean is not None
            and hitch_ratio_mean <= maximum_hitch_ratio_mean,
            "actual": hitch_ratio_mean,
            "maximum": maximum_hitch_ratio_mean,
        })
    return {
        "passed": all(check["passed"] for check in checks),
        "checks": checks,
        "metric_summaries": summaries,
        "app_interval_duration_ms": {
            "count": len(completed_durations),
            "minimum": min(completed_durations, default=0),
            "maximum": max(completed_durations, default=0),
            "mean": (
                sum(completed_durations) / len(completed_durations)
                if completed_durations else 0
            ),
        },
    }


def _read_jsonl(path):
    return [
        json.loads(line)
        for line in Path(path).read_text(encoding="utf-8").splitlines()
        if line.strip()
    ]


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--metrics", required=True)
    parser.add_argument("--app-log", required=True)
    parser.add_argument("--minimum-measurements", type=int, default=5)
    parser.add_argument("--minimum-frame-rate-mean", type=float)
    parser.add_argument("--maximum-hitch-ratio-mean", type=float)
    parser.add_argument("--output")
    args = parser.parse_args(argv)
    try:
        result = evaluate(
            json.loads(Path(args.metrics).read_text(encoding="utf-8")),
            _read_jsonl(args.app_log),
            minimum_measurements=args.minimum_measurements,
            minimum_frame_rate_mean=args.minimum_frame_rate_mean,
            maximum_hitch_ratio_mean=args.maximum_hitch_ratio_mean,
        )
    except (OSError, ValueError, json.JSONDecodeError) as error:
        result = {"passed": False, "error": str(error)}
    payload = json.dumps(result, indent=2, sort_keys=True) + "\n"
    if args.output:
        Path(args.output).write_text(payload, encoding="utf-8")
    sys.stdout.write(payload)
    return 0 if result.get("passed") else 5


if __name__ == "__main__":
    raise SystemExit(main())
