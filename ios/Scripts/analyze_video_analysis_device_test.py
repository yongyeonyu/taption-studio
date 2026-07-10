#!/usr/bin/env python3
"""Validate the KPD-068/069/070 connected-iPad proof artifacts."""

from __future__ import annotations

import argparse
import gzip
import json
from pathlib import Path
from typing import Any


def read_jsonl(path: Path) -> list[dict[str, Any]]:
    records: list[dict[str, Any]] = []
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        try:
            value = json.loads(line)
        except json.JSONDecodeError:
            continue
        if isinstance(value, dict):
            records.append(value)
    return records


def read_package(path: Path) -> str:
    if path.suffix == ".gz":
        with gzip.open(path, "rt", encoding="utf-8", errors="replace") as handle:
            return handle.read()
    return path.read_text(encoding="utf-8", errors="replace")


def event_records(records: list[dict[str, Any]], event: str) -> list[dict[str, Any]]:
    return [record for record in records if record.get("event") == event]


def int_field(record: dict[str, Any], key: str) -> int | None:
    value = record.get(key)
    if isinstance(value, bool):
        return None
    if isinstance(value, (int, float)):
        return int(value)
    return None


def storage_audit(text: str) -> dict[str, Any]:
    marker = "## storage_audit"
    if marker not in text:
        return {"present": False}
    section = text.split(marker, 1)[1]
    if "\n## " in section:
        section = section.split("\n## ", 1)[0]
    lines = [line.strip() for line in section.splitlines() if line.strip()]
    container_line = next((line for line in lines if line.startswith("container_total_bytes=")), None)
    directory_lines = [line for line in lines if line.startswith("dir=")]
    subtree_lines = [line for line in lines if line.startswith("subtree=")]
    file_lines = [line for line in lines if line.startswith("file=")]
    subtree_labels = [line.split(" ", 1)[0].split("=", 1)[1] for line in subtree_lines]
    return {
        "present": True,
        "status_ok": "status=ok" in lines,
        "container_total_bytes": int(container_line.split("=", 1)[1]) if container_line else None,
        "directory_count": len(directory_lines),
        "subtree_labels": subtree_labels,
        "largest_file_count": len(file_lines),
        "largest_files": file_lines[:15],
    }


def analyze(latest: Path, input_log: Path | None, log_package: Path) -> dict[str, Any]:
    records = read_jsonl(latest)
    input_records = read_jsonl(input_log) if input_log and input_log.exists() else []
    requested = event_records(records, "beta_device_test_requested")
    session_id = requested[-1].get("automation_session_id") if requested else None
    session_records = [
        record for record in records
        if session_id is None or record.get("automation_session_id") == session_id
    ]
    starts = event_records(session_records, "clip_analysis_scan_started")
    completions = event_records(session_records, "clip_analysis_scan_completed")
    runs: list[dict[str, Any]] = []
    for index, start in enumerate(starts):
        completion = completions[index] if index < len(completions) else {}
        runs.append(
            {
                "precision_step": int_field(start, "precision_step"),
                "did_reset_existing_splits": start.get("did_reset_existing_splits"),
                "refined_frame_count": int_field(completion, "refined_frame_count"),
                "applied_split_count": int_field(completion, "applied_split_count"),
                "status": completion.get("status"),
            }
        )

    high_run = max((run for run in runs if run["precision_step"] is not None), key=lambda run: run["precision_step"], default=None)
    low_run = min((run for run in runs if run["precision_step"] is not None), key=lambda run: run["precision_step"], default=None)
    wiped = [
        record
        for record in event_records(session_records, "nle_subtitle_mutation")
        if record.get("wiped_all") is True
    ]
    vad_auto_splits = event_records(session_records, "nle_clip_vad_auto_split_completed")
    replay_input = [
        record
        for record in input_records
        if record.get("touch_replay_source") == "xcui_internal_two_finger_slice_replay"
    ]
    assertions = {
        str(record.get("assertion")): record
        for record in event_records(session_records, "beta_device_test_assertion")
        if isinstance(record.get("assertion"), str)
    }
    required_assertions = (
        "video_analysis_menu_and_vad_tab",
        "video_analysis_vad_controls",
        "video_analysis_vad_auto_cut_off",
        "video_analysis_vad_auto_cut_on",
        "video_analysis_precision_comparison",
        "video_analysis_progress_visible",
        "video_analysis_fresh_rerun",
        "video_analysis_detent_policy",
        "video_analysis_split_delete_no_wipe",
        "video_analysis_storage_audit_package",
    )
    audit = storage_audit(read_package(log_package))

    failures: list[str] = []
    warnings: list[str] = []
    if len(runs) < 3:
        failures.append(f"clip_analysis_run_count_{len(runs)}_expected_at_least_3")
    if not high_run or high_run["precision_step"] != 10:
        failures.append("missing_precision_plus10_run")
    if not low_run or low_run["precision_step"] != -10:
        failures.append("missing_precision_minus10_run")
    if high_run and low_run:
        high_count = high_run["refined_frame_count"]
        low_count = low_run["refined_frame_count"]
        if high_count is None or low_count is None or high_count <= low_count:
            failures.append("higher_precision_did_not_increase_refined_frame_count")
    reruns = runs[1:]
    if not any(
        run["did_reset_existing_splits"] is True
        and (run["applied_split_count"] or 0) > 0
        for run in reruns
    ):
        failures.append("missing_successful_cut_rerun_reset")
    if not vad_auto_splits:
        failures.append("missing_vad_auto_split_completion")
    if wiped:
        failures.append("subtitle_track_wiped_all")
    for assertion in required_assertions:
        record = assertions.get(assertion)
        if not record:
            failures.append(f"missing_assertion_{assertion}")
        elif record.get("status") != "ok":
            failures.append(f"failed_assertion_{assertion}")
    if not replay_input:
        warnings.append("xcui_two_finger_replay_unavailable_used_on_device_policy_probe")
    if not audit.get("present") or not audit.get("status_ok"):
        failures.append("storage_audit_missing_or_failed")
    if audit.get("container_total_bytes") is None:
        failures.append("storage_audit_missing_container_total_bytes")
    if (audit.get("directory_count") or 0) == 0:
        failures.append("storage_audit_missing_directory_rows")
    if (audit.get("largest_file_count") or 0) == 0:
        failures.append("storage_audit_missing_largest_file_rows")
    for expected_subtree in ("whisper_models", "caches", "tmp"):
        if expected_subtree not in audit.get("subtree_labels", []):
            warnings.append(f"storage_audit_subtree_absent_{expected_subtree}")

    return {
        "status": "passed" if not failures else "failed",
        "latest_log": str(latest),
        "automation_session_id": session_id,
        "input_log": str(input_log) if input_log else None,
        "log_package": str(log_package),
        "clip_analysis_runs": runs,
        "vad_auto_split_completion_count": len(vad_auto_splits),
        "two_finger_slice_replay_record_count": len(replay_input),
        "assertions": {
            name: {
                "status": record.get("status"),
                "fields": {
                    key: value
                    for key, value in record.items()
                    if key not in {"event", "assertion", "status", "timestamp"}
                },
            }
            for name, record in sorted(assertions.items())
            if name.startswith("video_analysis_")
        },
        "subtitle_mutation_count": len(event_records(session_records, "nle_subtitle_mutation")),
        "wiped_all_count": len(wiped),
        "wiped_all_reasons": [record.get("reason") for record in wiped],
        "storage_audit": audit,
        "warnings": warnings,
        "failures": failures,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--latest", type=Path, required=True)
    parser.add_argument("--input", type=Path)
    parser.add_argument("--log-package", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()

    payload = analyze(args.latest, args.input, args.log_package)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    print(json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True))
    return 0 if payload["status"] == "passed" else 1


if __name__ == "__main__":
    raise SystemExit(main())
