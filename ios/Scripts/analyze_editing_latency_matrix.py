#!/usr/bin/env python3
"""Validate and summarize Taption's 39-case editing-latency device matrix."""

from __future__ import annotations

import argparse
import csv
import json
from pathlib import Path
from typing import Any, Iterable


CASE_IDS = (
    "A1", "A2", "A3", "A4",
    "B1", "B2", "B3", "B4", "B5",
    "C1", "C2", "C3", "C4",
    "D1", "D2", "D3", "D4",
    "E1", "E2", "E3", "E4", "E5", "E6", "E7", "E8", "E9",
    "F1", "F2", "F3", "F4", "F5",
    "G1", "G2",
    "I1", "I2", "I3", "I4",
    "H1", "H2",
)

TSV_FIELDS = (
    "case_id",
    "case_name",
    "verdict",
    "tier_a_p95_ms",
    "tier_b_input_p95_ms",
    "tier_b_dropped_frame_count",
    "tier_b_worst_hitch_ms",
    "tier_b_body_eval_count",
    "tier_b_top_body_eval_surface",
    "tier_b_main_hops_per_tick",
    "tier_b_allocated_main_hop_ratio",
    "d1_full_rebuild_count",
    "tier_c_cpu_p95_percent",
    "tier_c_rss_drift_mb",
    "tier_c_thermal_worst",
    "felt_lag_signal_tier_a_pass_tier_b_drop",
    "verdict_reason",
)


def load_case_records(path: Path) -> dict[str, dict[str, Any]]:
    records: dict[str, dict[str, Any]] = {}
    with path.open(encoding="utf-8") as handle:
        for line_number, raw_line in enumerate(handle, start=1):
            if not raw_line.strip():
                continue
            try:
                event = json.loads(raw_line)
            except json.JSONDecodeError as error:
                raise ValueError(f"invalid JSON at line {line_number}: {error}") from error
            if event.get("event") != "editing_latency_case":
                continue
            case_id = event.get("case_id")
            if case_id not in CASE_IDS:
                raise ValueError(f"unknown editing-latency case at line {line_number}: {case_id!r}")
            if case_id in records:
                raise ValueError(f"duplicate editing-latency case: {case_id}")
            records[case_id] = event
    return records


def ordered_rows(records: dict[str, dict[str, Any]]) -> Iterable[dict[str, Any]]:
    for case_id in CASE_IDS:
        event = records.get(case_id)
        if event is None:
            continue
        row = {field: event.get(field, "") for field in TSV_FIELDS}
        rss_start = int(event.get("tier_c_rss_start_bytes") or 0)
        rss_end = int(event.get("tier_c_rss_end_bytes") or 0)
        row["tier_c_rss_drift_mb"] = round((rss_end - rss_start) / (1024 * 1024), 2)
        yield row


def build_summary(records: dict[str, dict[str, Any]]) -> dict[str, Any]:
    missing = [case_id for case_id in CASE_IDS if case_id not in records]
    ordered = [records[case_id] for case_id in CASE_IDS if case_id in records]
    return {
        "expected_case_count": len(CASE_IDS),
        "recorded_case_count": len(ordered),
        "missing_case_ids": missing,
        "pass_case_count": sum(event.get("verdict") == "PASS" for event in ordered),
        "open_case_count": sum(event.get("verdict") != "PASS" for event in ordered),
        "felt_lag_signal_case_count": sum(
            event.get("felt_lag_signal_tier_a_pass_tier_b_drop") is True
            for event in ordered
        ),
        "d1_rebuild_case_ids": [
            event["case_id"]
            for event in ordered
            if int(event.get("d1_full_rebuild_count") or 0) > 0
        ],
        "step1_contract_failure_case_ids": [
            event["case_id"]
            for event in ordered
            if event.get("step1_mid_scrub_publish_contract_passed") is False
            or event.get("single_release_commit_contract_passed") is False
        ],
    }


def write_tsv(path: Path, rows: Iterable[dict[str, Any]]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=TSV_FIELDS, delimiter="\t")
        writer.writeheader()
        writer.writerows(rows)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("log", type=Path)
    parser.add_argument("--output-tsv", type=Path)
    parser.add_argument("--summary-json", type=Path)
    parser.add_argument("--allow-incomplete", action="store_true")
    args = parser.parse_args()

    records = load_case_records(args.log)
    summary = build_summary(records)
    if args.output_tsv:
        write_tsv(args.output_tsv, ordered_rows(records))
    if args.summary_json:
        args.summary_json.parent.mkdir(parents=True, exist_ok=True)
        args.summary_json.write_text(
            json.dumps(summary, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
    print(json.dumps(summary, ensure_ascii=False, sort_keys=True))
    if summary["missing_case_ids"] and not args.allow_incomplete:
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
