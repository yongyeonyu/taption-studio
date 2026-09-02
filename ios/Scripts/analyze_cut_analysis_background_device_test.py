#!/usr/bin/env python3
"""Fail-closed evaluator for one physical-device background Cut Analysis run."""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
from typing import Any

from analyze_video_analysis_device_test import (
    evaluate_boundary_ground_truth,
    read_jsonl,
)


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def analyze(
    latest: Path,
    video: Path,
    expected_video_sha256: str,
    ground_truth: Path,
    expected_runtime_version: str,
    expected_runtime_contract_tag: str,
    expected_runtime_source_revision: str,
    expected_precision_step: int = 10,
    expected_cut_count: int = 63,
) -> dict[str, Any]:
    failures: list[str] = []
    records = read_jsonl(latest)
    requested = [record for record in records if record.get("event") == "beta_device_test_requested"]
    session_id = requested[-1].get("automation_session_id") if requested else None
    if not isinstance(session_id, str) or not session_id:
        failures.append("missing_latest_automation_session")
        session_records: list[dict[str, Any]] = []
    else:
        session_records = [
            record for record in records
            if record.get("automation_session_id") == session_id
        ]

    if not video.is_file():
        failures.append("source_video_missing")
        actual_video_sha256 = None
        source_video_size = None
    else:
        actual_video_sha256 = sha256_file(video)
        source_video_size = video.stat().st_size
        if actual_video_sha256 != expected_video_sha256:
            failures.append("source_video_sha256_mismatch")

    latest_request = requested[-1] if requested else {}
    if latest_request.get("media_file_exists") is not True:
        failures.append("device_fixture_missing")
    if source_video_size is not None and latest_request.get("media_file_size_bytes") != source_video_size:
        failures.append("device_fixture_size_mismatch")

    indexed = list(enumerate(session_records))
    all_starts = [
        (index, record)
        for index, record in indexed
        if record.get("event") == "clip_analysis_scan_started"
    ]
    if len(all_starts) != 1:
        failures.append(f"clip_analysis_total_run_count_{len(all_starts)}_expected_1")
    starts = [
        (index, record)
        for index, record in all_starts
        if record.get("precision_step") == expected_precision_step
    ]
    if len(starts) != 1:
        failures.append(f"clip_analysis_run_count_{len(starts)}_expected_1")

    start_index, start = starts[0] if len(starts) == 1 else (-1, {})
    next_start_index = next(
        (
            index for index, record in indexed
            if index > start_index and record.get("event") == "clip_analysis_scan_started"
        ),
        len(session_records),
    )
    run_records = session_records[start_index:next_start_index] if start_index >= 0 else []

    def positions(event: str) -> list[tuple[int, dict[str, Any]]]:
        return [
            (start_index + offset, record)
            for offset, record in enumerate(run_records)
            if record.get("event") == event
        ]

    completions = positions("clip_analysis_scan_completed")
    if len(completions) != 1:
        failures.append(f"clip_analysis_completion_count_{len(completions)}_expected_1")
    completion_index, completion = completions[0] if len(completions) == 1 else (-1, {})
    if completion.get("status") != "ok":
        failures.append("clip_analysis_completion_not_ok")
    if completion.get("runtime_version") != expected_runtime_version:
        failures.append("cut_analysis_runtime_version_mismatch")
    if completion.get("runtime_contract_tag") != expected_runtime_contract_tag:
        failures.append("cut_analysis_runtime_tag_mismatch")
    if completion.get("runtime_source_revision") != expected_runtime_source_revision:
        failures.append("cut_analysis_runtime_source_revision_mismatch")

    background_events = [
        item for item in positions("continued_analysis_scene_phase_changed")
        if item[1].get("scene_phase") == "background"
    ]
    background_index = background_events[0][0] if background_events else -1
    if not background_events or not (start_index < background_index < completion_index):
        failures.append("missing_background_transition_before_completion")

    submitted = [
        item for item in positions("continued_analysis_submitted")
        if "video_cut_analysis" in str(item[1].get("components", ""))
        and item[1].get("route") == "continued_processing"
        and item[1].get("status") == "submitted"
    ]
    if not submitted or submitted[0][0] >= background_index:
        failures.append("continued_processing_not_submitted_before_background")

    route_changes = [
        item for item in positions("clip_analysis_compute_route_changed")
        if item[1].get("route") == "vision_cpu_only"
        and item[1].get("background_safe_compute_preferred") is True
        and item[1].get("status") == "updated"
    ]
    if not route_changes or not (background_index <= route_changes[0][0] < completion_index):
        failures.append("missing_background_vision_cpu_route")

    inactive_samples = [
        (index, record)
        for index, record in indexed
        if background_index <= index <= completion_index
        and record.get("event") == "adaptive_resource_budget_changed"
        and record.get("app_active") is False
    ]
    if not inactive_samples:
        failures.append("missing_inactive_app_state_at_background_completion")
    if any(
        record.get("scene_phase") == "active"
        for index, record in indexed
        if background_index < index < completion_index
        and record.get("event") == "continued_analysis_scene_phase_changed"
    ):
        failures.append("foreground_returned_before_cut_completion")

    continued_completed = [
        item for item in positions("continued_analysis_completed")
        if item[1].get("status") == "ok" and item[0] >= completion_index
    ]
    if len(continued_completed) != 1:
        failures.append("continued_analysis_completion_not_ok")
    continued_completion_index = continued_completed[0][0] if continued_completed else -1

    active_after_completion = [
        (index, record)
        for index, record in indexed
        if index > continued_completion_index
        and record.get("event") == "continued_analysis_scene_phase_changed"
        and record.get("scene_phase") == "active"
    ]
    if not active_after_completion:
        failures.append("missing_foreground_return_after_background_completion")

    terminal_failure_events = {
        "clip_analysis_scan_failed",
        "continued_analysis_failed",
        "continued_analysis_expired",
        "continued_analysis_cancelled",
    }
    observed_failure_events = sorted({
        str(record.get("event")) for record in run_records
        if record.get("event") in terminal_failure_events
    })
    if observed_failure_events:
        failures.append("background_run_observed_terminal_failure")

    boundary_section, boundary_failures = evaluate_boundary_ground_truth(
        run_records,
        ground_truth,
        tolerance_ms=40.0,
        over_detection_threshold=0,
        require_exact_frames=True,
    )
    failures.extend(boundary_failures)
    if boundary_section.get("status") != "passed":
        failures.append("exact_boundary_gate_not_passed")
    if boundary_section.get("expected_cut_count") != expected_cut_count:
        failures.append("ground_truth_cut_count_mismatch")
    if boundary_section.get("detected_cut_count") != expected_cut_count:
        failures.append("detected_cut_count_mismatch")
    try:
        ground_truth_payload = json.loads(ground_truth.read_text(encoding="utf-8"))
        matched_ground_truth = ground_truth_payload["videos"][boundary_section["video_id"]]
    except (KeyError, OSError, TypeError, ValueError, json.JSONDecodeError):
        matched_ground_truth = {}
    ground_truth_sha256 = matched_ground_truth.get("source_sha256")
    if ground_truth_sha256 != expected_video_sha256:
        failures.append("ground_truth_source_sha256_mismatch")

    return {
        "status": "passed" if not failures else "failed",
        "latest_log": str(latest),
        "automation_session_id": session_id,
        "source_video": {
            "path": str(video),
            "size_bytes": source_video_size,
            "expected_sha256": expected_video_sha256,
            "actual_sha256": actual_video_sha256,
        },
        "expected_runtime": {
            "version": expected_runtime_version,
            "contract_tag": expected_runtime_contract_tag,
            "source_revision": expected_runtime_source_revision,
        },
        "run": {
            "run_id": start.get("run_id"),
            "precision_step": start.get("precision_step"),
            "completion_status": completion.get("status"),
            "elapsed_sec": completion.get("elapsed_sec"),
            "background_transition_timestamp": (
                background_events[0][1].get("timestamp") if background_events else None
            ),
            "completion_timestamp": completion.get("timestamp"),
            "foreground_return_timestamp": (
                active_after_completion[0][1].get("timestamp")
                if active_after_completion else None
            ),
            "observed_terminal_failure_events": observed_failure_events,
        },
        "boundary_ground_truth": boundary_section,
        "ground_truth_source_sha256": ground_truth_sha256,
        "failures": list(dict.fromkeys(failures)),
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--latest", type=Path, required=True)
    parser.add_argument("--video", type=Path, required=True)
    parser.add_argument("--expected-video-sha256", required=True)
    parser.add_argument("--ground-truth", type=Path, required=True)
    parser.add_argument("--expected-runtime-version", required=True)
    parser.add_argument("--expected-runtime-contract-tag", required=True)
    parser.add_argument("--expected-runtime-source-revision", required=True)
    parser.add_argument("--expected-precision-step", type=int, default=10)
    parser.add_argument("--expected-cut-count", type=int, default=63)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()

    payload = analyze(
        args.latest,
        args.video,
        args.expected_video_sha256,
        args.ground_truth,
        args.expected_runtime_version,
        args.expected_runtime_contract_tag,
        args.expected_runtime_source_revision,
        args.expected_precision_step,
        args.expected_cut_count,
    )
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(
        json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True) + "\n",
        encoding="utf-8",
    )
    print(json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True))
    return 0 if payload["status"] == "passed" else 1


if __name__ == "__main__":
    raise SystemExit(main())
