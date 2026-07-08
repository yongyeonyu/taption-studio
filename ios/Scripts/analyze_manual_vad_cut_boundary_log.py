#!/usr/bin/env python3
"""Fail-closed analyzer for manual VAD cut-boundary proof logs."""

from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path
from typing import Any


START_EVENT = "cut_boundary_manual_vad_scan_started"
CANDIDATE_EVENT = "cut_boundary_manual_vad_candidate_verified"
COMPLETE_EVENT = "cut_boundary_manual_vad_scan_completed"
STORE_EVENT = "cut_boundary_candidate_store_updated"
RULER_DRAG_EVENT = "cut_boundary_handle_drag_committed"
RULER_ADD_EVENT = "cut_boundary_manual_added"
RULER_DELETE_EVENT = "cut_boundary_manual_deleted"
RULER_NO_OVERWRITE_EVENT = "cut_boundary_edit_no_overwrite"

MANUAL_PROVISIONAL_SOURCE = "manual_vad_provisional_detection"
MANUAL_PRECISE_SOURCE = "manual_vad_precise_detection"
FOLLOWER_STAGE = "follower"
VALID_CANDIDATE_STATUSES = {"confirmed", "refine_pending", "rejected"}


def parse_record(line: str) -> dict[str, Any] | None:
    stripped = line.strip()
    if not stripped:
        return None
    start = stripped.find("{")
    if start < 0:
        return None
    try:
        payload = json.loads(stripped[start:])
    except json.JSONDecodeError:
        return {"event": "invalid_json", "raw": stripped}
    return payload if isinstance(payload, dict) else None


def iter_records(paths: list[Path]) -> list[dict[str, Any]]:
    records: list[dict[str, Any]] = []
    for path in paths:
        with path.open("r", encoding="utf-8") as handle:
            for line in handle:
                if record := parse_record(line):
                    records.append(record)
    return records


def number(record: dict[str, Any], key: str) -> float | None:
    value = record.get(key)
    if isinstance(value, bool):
        return None
    if isinstance(value, (int, float)) and math.isfinite(float(value)):
        return float(value)
    return None


def integer(record: dict[str, Any], key: str) -> int | None:
    value = number(record, key)
    if value is None:
        return None
    return int(value)


def boolean(record: dict[str, Any], key: str) -> bool | None:
    value = record.get(key)
    return value if isinstance(value, bool) else None


def manual_records(records: list[dict[str, Any]], event: str) -> list[dict[str, Any]]:
    return [record for record in records if record.get("event") == event]


def analyze(
    records: list[dict[str, Any]],
    *,
    require_confirmed: bool,
    require_refine_pending: bool,
    require_rejected: bool,
    require_preserved_existing_exact: bool,
    require_no_overwrite: bool,
    require_ruler_editing: bool,
    timeline_tolerance_sec: float,
) -> dict[str, Any]:
    failures: list[str] = []
    if not records:
        failures.append("no_log_records_present")
    if any(record.get("event") == "invalid_json" for record in records):
        failures.append("invalid_json_record_present")

    starts = manual_records(records, START_EVENT)
    candidates = manual_records(records, CANDIDATE_EVENT)
    completes = manual_records(records, COMPLETE_EVENT)
    stores = [
        record
        for record in manual_records(records, STORE_EVENT)
        if record.get("source") == MANUAL_PROVISIONAL_SOURCE
    ]
    ruler_drags = manual_records(records, RULER_DRAG_EVENT)
    ruler_adds = manual_records(records, RULER_ADD_EVENT)
    ruler_deletes = manual_records(records, RULER_DELETE_EVENT)
    ruler_no_overwrites = manual_records(records, RULER_NO_OVERWRITE_EVENT)

    if not starts:
        failures.append(f"missing_{START_EVENT}")
    if not candidates:
        failures.append(f"missing_{CANDIDATE_EVENT}")
    if not completes:
        failures.append(f"missing_{COMPLETE_EVENT}")
    if not stores:
        failures.append(f"missing_manual_{STORE_EVENT}")

    for record in starts:
        if record.get("source") != MANUAL_PROVISIONAL_SOURCE:
            failures.append("manual_vad_scan_started_source_mismatch")
        for key in ("fps", "total_frames", "duration_sec"):
            if number(record, key) is None:
                failures.append(f"manual_vad_scan_started_missing_numeric_{key}")

    status_counts: dict[str, int] = {status: 0 for status in sorted(VALID_CANDIDATE_STATUSES)}
    rejected_without_reason = 0
    timeline_semantics_failures = 0
    source_fps_values: list[float] = []
    provisional_frame_values: list[int] = []
    timeline_frame_values: list[int] = []

    for record in candidates:
        if record.get("source") != MANUAL_PRECISE_SOURCE:
            failures.append("manual_vad_candidate_source_mismatch")
        if record.get("detector_stage") != FOLLOWER_STAGE:
            failures.append("manual_vad_candidate_detector_stage_mismatch")
        status = record.get("status")
        if status not in VALID_CANDIDATE_STATUSES:
            failures.append(f"manual_vad_candidate_invalid_status_{status}")
            continue
        status_counts[str(status)] += 1

        timeline_frame = integer(record, "timeline_frame")
        provisional_frame = integer(record, "provisional_frame")
        timeline_sec = number(record, "timeline_sec")
        source_fps = number(record, "source_fps")
        total_frames = integer(record, "total_frames")
        if timeline_frame is None:
            failures.append("manual_vad_candidate_missing_timeline_frame")
        else:
            timeline_frame_values.append(timeline_frame)
        if provisional_frame is None:
            failures.append("manual_vad_candidate_missing_provisional_frame")
        else:
            provisional_frame_values.append(provisional_frame)
        if source_fps is None or source_fps <= 0:
            failures.append("manual_vad_candidate_missing_source_fps")
        else:
            source_fps_values.append(source_fps)
        if total_frames is None or total_frames <= 1:
            failures.append("manual_vad_candidate_missing_total_frames")
        elif timeline_frame is not None and not (0 < timeline_frame < total_frames):
            failures.append("manual_vad_candidate_timeline_frame_out_of_bounds")
        if timeline_frame is not None and timeline_sec is not None and source_fps:
            expected = timeline_frame / source_fps
            if abs(timeline_sec - expected) > timeline_tolerance_sec:
                timeline_semantics_failures += 1
        else:
            failures.append("manual_vad_candidate_missing_timeline_semantics_field")
        if status == "rejected" and "rejection_reason" not in record:
            rejected_without_reason += 1

    if timeline_semantics_failures:
        failures.append(
            f"manual_vad_candidate_timeline_sec_source_fps_mismatch_count_{timeline_semantics_failures}"
        )
    if rejected_without_reason:
        failures.append(f"manual_vad_rejected_candidate_missing_reason_count_{rejected_without_reason}")
    if require_confirmed and status_counts["confirmed"] == 0:
        failures.append("missing_confirmed_manual_vad_cut_candidate")
    if require_refine_pending and status_counts["refine_pending"] == 0:
        failures.append("missing_refine_pending_manual_vad_cut_candidate")
    if require_rejected and status_counts["rejected"] == 0:
        failures.append("missing_rejected_manual_vad_cut_candidate")

    completion_statuses = [str(record.get("status", "")) for record in completes]
    completion_confirmed_max = max((integer(record, "confirmed_frame_count") or 0 for record in completes), default=0)
    completion_refine_max = max((integer(record, "refine_pending_frame_count") or 0 for record in completes), default=0)
    completion_rejected_max = max((integer(record, "rejected_frame_count") or 0 for record in completes), default=0)
    for record in completes:
        if record.get("source") != MANUAL_PROVISIONAL_SOURCE:
            failures.append("manual_vad_scan_completed_source_mismatch")
        if record.get("status") not in {"ok", "rejected_no_confirmed_cuts", "empty_no_detected_cuts"}:
            failures.append(f"manual_vad_scan_completed_invalid_status_{record.get('status')}")
        for key in (
            "detected_frame_count",
            "confirmed_frame_count",
            "refine_pending_frame_count",
            "rejected_frame_count",
            "sample_count",
            "verification_sample_count",
            "elapsed_sec",
        ):
            if number(record, key) is None:
                failures.append(f"manual_vad_scan_completed_missing_numeric_{key}")

    preserved_exact_frames_values = [
        boolean(record, "preserved_existing_exact_candidate_frames") for record in stores
    ]
    preserved_exact_count_values = [
        boolean(record, "preserved_existing_exact_candidates") for record in stores
    ]
    immutable_values = [boolean(record, "immutable_candidate_array") for record in stores]
    for record in stores:
        if record.get("status") not in {"ok", "rejected_no_confirmed_cuts", "empty_no_detected_cuts"}:
            failures.append(f"manual_vad_store_update_invalid_status_{record.get('status')}")
        for key in (
            "candidate_count",
            "cut_exact_candidate_count",
            "cut_detected_candidate_count",
            "confirmed_frame_count",
            "refine_pending_frame_count",
            "rejected_frame_count",
            "sample_count",
            "verification_sample_count",
        ):
            if number(record, key) is None:
                failures.append(f"manual_vad_store_update_missing_numeric_{key}")

    if require_preserved_existing_exact:
        if not preserved_exact_frames_values or not all(value is True for value in preserved_exact_frames_values):
            failures.append("manual_vad_existing_exact_candidate_frames_not_preserved")
        if not preserved_exact_count_values or not all(value is True for value in preserved_exact_count_values):
            failures.append("manual_vad_existing_exact_candidate_count_not_preserved")
    if require_no_overwrite:
        if any(value is False for value in preserved_exact_frames_values):
            failures.append("manual_vad_store_overwrote_existing_exact_candidate_frames")
        if any(value is False for value in preserved_exact_count_values):
            failures.append("manual_vad_store_reduced_existing_exact_candidate_count")
    if immutable_values and not all(value is True for value in immutable_values):
        failures.append("manual_vad_store_update_not_immutable_candidate_array")

    if require_ruler_editing:
        if not ruler_drags:
            failures.append(f"missing_{RULER_DRAG_EVENT}")
        if not ruler_adds:
            failures.append(f"missing_{RULER_ADD_EVENT}")
        if not ruler_deletes:
            failures.append(f"missing_{RULER_DELETE_EVENT}")
        if not ruler_no_overwrites:
            failures.append(f"missing_{RULER_NO_OVERWRITE_EVENT}")

    ruler_edit_records = ruler_drags + ruler_adds + ruler_deletes
    for record in ruler_edit_records:
        event = str(record.get("event"))
        source_fps = number(record, "source_fps")
        if source_fps is None or source_fps <= 0:
            failures.append(f"{event}_missing_source_fps")
        if integer(record, "frame") is None:
            failures.append(f"{event}_missing_frame")
        if integer(record, "total_frames") is None:
            failures.append(f"{event}_missing_total_frames")
        if record.get("status") not in {"ok", "ignored", "refused"}:
            failures.append(f"{event}_invalid_status_{record.get('status')}")
        if boolean(record, "refused") is None:
            failures.append(f"{event}_missing_refused")
        if not isinstance(record.get("reason"), str):
            failures.append(f"{event}_missing_reason")

    for record in ruler_drags:
        if integer(record, "from_frame") is None:
            failures.append(f"{RULER_DRAG_EVENT}_missing_from_frame")
        if integer(record, "to_frame") is None:
            failures.append(f"{RULER_DRAG_EVENT}_missing_to_frame")

    for record in ruler_no_overwrites:
        source_fps = number(record, "source_fps")
        if source_fps is None or source_fps <= 0:
            failures.append(f"{RULER_NO_OVERWRITE_EVENT}_missing_source_fps")
        if integer(record, "frame") is None:
            failures.append(f"{RULER_NO_OVERWRITE_EVENT}_missing_frame")
        if integer(record, "blocked_by_exact_frame") is None:
            failures.append(f"{RULER_NO_OVERWRITE_EVENT}_missing_blocked_by_exact_frame")

    summary = {
        "status": "pass" if not failures else "fail",
        "failures": failures,
        "event_counts": {
            START_EVENT: len(starts),
            CANDIDATE_EVENT: len(candidates),
            COMPLETE_EVENT: len(completes),
            f"manual_{STORE_EVENT}": len(stores),
            RULER_DRAG_EVENT: len(ruler_drags),
            RULER_ADD_EVENT: len(ruler_adds),
            RULER_DELETE_EVENT: len(ruler_deletes),
            RULER_NO_OVERWRITE_EVENT: len(ruler_no_overwrites),
        },
        "candidate_status_counts": status_counts,
        "completion_statuses": sorted(set(filter(None, completion_statuses))),
        "completion_confirmed_frame_count_max": completion_confirmed_max,
        "completion_refine_pending_frame_count_max": completion_refine_max,
        "completion_rejected_frame_count_max": completion_rejected_max,
        "source_fps_values": sorted(set(round(value, 6) for value in source_fps_values)),
        "timeline_frame_min": min(timeline_frame_values) if timeline_frame_values else None,
        "timeline_frame_max": max(timeline_frame_values) if timeline_frame_values else None,
        "provisional_frame_min": min(provisional_frame_values) if provisional_frame_values else None,
        "provisional_frame_max": max(provisional_frame_values) if provisional_frame_values else None,
        "preserved_existing_exact_candidate_frames_all": (
            all(value is True for value in preserved_exact_frames_values)
            if preserved_exact_frames_values
            else None
        ),
        "preserved_existing_exact_candidates_all": (
            all(value is True for value in preserved_exact_count_values)
            if preserved_exact_count_values
            else None
        ),
        "proof_boundary": {
            "connected_ipad_manual_vad_behavior_required": True,
            "connected_ipad_ruler_cut_boundary_editing_required": require_ruler_editing,
            "ruler_snap_and_stt_alignment_not_proven": True,
            "device_visual_interaction_closure_not_claimed": True,
        },
    }
    return summary


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Analyze connected-iPad manual VAD cut-boundary automation logs."
    )
    parser.add_argument("logs", nargs="+", type=Path, help="Automation JSONL log path(s).")
    parser.add_argument("--require-confirmed", action="store_true")
    parser.add_argument("--require-refine-pending", action="store_true")
    parser.add_argument("--require-rejected", action="store_true")
    parser.add_argument("--require-preserved-existing-exact", action="store_true")
    parser.add_argument("--require-no-overwrite", action="store_true")
    parser.add_argument("--require-ruler-editing", action="store_true")
    parser.add_argument("--timeline-tolerance-sec", type=float, default=0.002)
    parser.add_argument("--summary", type=Path, help="Optional JSON summary output path.")
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    records = iter_records(args.logs)
    summary = analyze(
        records,
        require_confirmed=args.require_confirmed,
        require_refine_pending=args.require_refine_pending,
        require_rejected=args.require_rejected,
        require_preserved_existing_exact=args.require_preserved_existing_exact,
        require_no_overwrite=args.require_no_overwrite,
        require_ruler_editing=args.require_ruler_editing,
        timeline_tolerance_sec=args.timeline_tolerance_sec,
    )
    output = json.dumps(summary, indent=2, sort_keys=True)
    if args.summary:
        args.summary.parent.mkdir(parents=True, exist_ok=True)
        args.summary.write_text(output + "\n", encoding="utf-8")
    print(output)
    return 0 if summary["status"] == "pass" else 5


if __name__ == "__main__":
    raise SystemExit(main())
