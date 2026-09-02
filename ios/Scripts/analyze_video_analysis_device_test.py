#!/usr/bin/env python3
"""Validate the KPD-068/069/070 connected-iPad proof artifacts."""

from __future__ import annotations

import argparse
import gzip
import json
import unicodedata
from pathlib import Path
from typing import Any


VAD_EXPLICIT_START_EVENTS = {
    "beta_device_test_vad_start_requested",
    "cut_boundary_manual_vad_scan_started",
}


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


def evaluate_vad_explicit_contract(records: list[dict[str, Any]]) -> tuple[dict[str, Any], list[str]]:
    """Prove media-open/Apply stay idle until the explicit VAD Start action."""
    failures: list[str] = []
    explicit_start_indices = [
        index
        for index, record in enumerate(records)
        if record.get("event") in VAD_EXPLICIT_START_EVENTS
    ]
    first_manual_index = explicit_start_indices[0] if explicit_start_indices else None
    pre_start_records = records[:first_manual_index] if first_manual_index is not None else records
    premature_events = [
        str(record.get("event"))
        for record in pre_start_records
        if record.get("event") in {
            "waveform_speech_region_auto_start_requested",
            "waveform_speech_region_load_started",
            "beta_device_test_vad_start_requested",
            "cut_boundary_manual_vad_scan_started",
        }
    ]
    assertions = {
        record.get("assertion"): record
        for record in event_records(records, "beta_device_test_assertion")
    }
    controls = assertions.get("video_analysis_vad_controls", {})
    vad_only = assertions.get("manual_vad_empty_no_detected_cuts", {})
    separated_cut = assertions.get(
        "manual_vad_auto_cut_setting_keeps_visual_cuts_separate", {}
    )
    completed_explicit_start_count = 0
    for position, start_index in enumerate(explicit_start_indices):
        end_index = (
            explicit_start_indices[position + 1]
            if position + 1 < len(explicit_start_indices)
            else len(records)
        )
        if any(
            record.get("event") == "waveform_speech_region_loaded"
            and record.get("status") == "ok"
            for record in records[start_index + 1:end_index]
        ):
            completed_explicit_start_count += 1
    apply_start_distinct = controls.get("apply_start_are_distinct") is True
    vad_only_preserved_clips = (
        int_field(vad_only, "clip_count_before") is not None
        and int_field(vad_only, "clip_count_before") == int_field(vad_only, "clip_count_after")
    )
    separated_cut_preserved_clips = (
        int_field(separated_cut, "clip_count_before") is not None
        and int_field(separated_cut, "clip_count_before")
        == int_field(separated_cut, "clip_count_after")
    )

    if premature_events:
        failures.append("vad_started_before_explicit_start")
    if not apply_start_distinct:
        failures.append("vad_apply_start_controls_not_distinct")
    if not explicit_start_indices or completed_explicit_start_count != len(explicit_start_indices):
        failures.append("vad_explicit_start_did_not_complete")
    if vad_only.get("status") != "ok" or not vad_only_preserved_clips:
        failures.append("vad_only_changed_clip_count")
    if separated_cut.get("status") != "ok" or not separated_cut_preserved_clips:
        failures.append("vad_auto_cut_setting_joined_visual_cut_work")

    return {
        "status": "failed" if failures else "passed",
        "premature_start_events": premature_events,
        "apply_start_are_distinct": apply_start_distinct,
        "explicit_start_event_present": first_manual_index is not None,
        "explicit_start_count": len(explicit_start_indices),
        "completed_explicit_start_count": completed_explicit_start_count,
        "speech_load_completed": completed_explicit_start_count == len(explicit_start_indices),
        "vad_only_preserved_clip_count": vad_only_preserved_clips,
        "auto_cut_setting_preserved_clip_count": separated_cut_preserved_clips,
    }, failures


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


BOUNDARY_CANDIDATE_EVENT = "cut_boundary_manual_vad_candidate_verified"
BOUNDARY_ACCEPTED_STATUSES = {"confirmed", "audio_confirmed", "refine_pending"}
CLIP_ANALYSIS_STARTED_EVENT = "clip_analysis_scan_started"
CLIP_ANALYSIS_COMPLETED_EVENT = "clip_analysis_scan_completed"
CLIP_ANALYSIS_BOUNDARY_EVENT = "clip_analysis_boundary_detected"
CLIP_SPLIT_EVENT = "nle_clip_split"


def load_boundary_ground_truth(path: Path) -> dict[str, Any] | None:
    """Load a taption_cut_boundary_ground_truth_v1 file; None when unreadable."""
    try:
        payload = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return None
    if not isinstance(payload, dict) or not isinstance(payload.get("videos"), dict):
        return None
    return payload


def detected_clip_analysis_boundaries(records: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Boundaries committed by the latest successful +10 Video Analysis run."""
    completed_runs: list[dict[str, Any]] = []
    active_run: dict[str, Any] | None = None
    for record in records:
        event = record.get("event")
        if event == CLIP_ANALYSIS_STARTED_EVENT:
            if int_field(record, "precision_step") != 10:
                active_run = None
                continue
            active_run = {
                "source_name": record.get("source_name"),
                "source_fps": record.get("fps"),
                "boundary_frames": [],
                "frames": [],
            }
            continue
        if active_run is None:
            continue
        if event == CLIP_ANALYSIS_BOUNDARY_EVENT and record.get("status") == "confirmed":
            frame = int_field(record, "timeline_frame")
            if frame is not None:
                active_run["boundary_frames"].append(frame)
            continue
        if event == CLIP_SPLIT_EVENT and record.get("status") == "ok":
            frame = int_field(record, "split_frame")
            if frame is not None:
                active_run["frames"].append(frame)
            continue
        if event == CLIP_ANALYSIS_COMPLETED_EVENT:
            if record.get("status") == "ok":
                completed_runs.append(active_run)
            active_run = None

    if not completed_runs:
        return []
    latest = completed_runs[-1]
    frames = latest["boundary_frames"] or latest["frames"]
    return [
        {
            "event": "clip_analysis_boundary_detected",
            "source": "clip_analysis_precise_detection",
            "source_name": latest.get("source_name"),
            "source_fps": latest.get("source_fps"),
            "status": "confirmed",
            "timeline_frame": frame,
        }
        for frame in sorted(set(frames))
    ]


def detected_boundaries(records: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Unique +10 Video Analysis boundaries, with legacy manual-VAD fallback."""
    clip_analysis = detected_clip_analysis_boundaries(records)
    if clip_analysis:
        return clip_analysis
    by_frame: dict[int, dict[str, Any]] = {}
    for record in event_records(records, BOUNDARY_CANDIDATE_EVENT):
        if record.get("status") not in BOUNDARY_ACCEPTED_STATUSES:
            continue
        frame = int_field(record, "timeline_frame")
        if frame is None:
            continue
        by_frame.setdefault(frame, record)
    return [by_frame[frame] for frame in sorted(by_frame)]


def match_ground_truth_entry(
    ground_truth: dict[str, Any], records: list[dict[str, Any]]
) -> tuple[str, dict[str, Any]] | None:
    videos = ground_truth.get("videos")
    if not isinstance(videos, dict):
        return None
    source_names: list[str] = []
    source_records = detected_boundaries(records) + [
        record
        for record in records
        if record.get("event") in {CLIP_ANALYSIS_STARTED_EVENT, BOUNDARY_CANDIDATE_EVENT}
    ]
    for record in source_records:
        for field in ("source_name", "ground_truth_video_id"):
            name = record.get(field)
            if isinstance(name, str) and name and name not in source_names:
                source_names.append(name)
    for record in records:
        name = record.get("media_filename")
        if isinstance(name, str) and name and name not in source_names:
            source_names.append(name)
    for video_id, entry in videos.items():
        if not isinstance(entry, dict):
            continue
        for name in source_names:
            normalized_name = unicodedata.normalize("NFC", Path(name).name)
            normalized_video_id = unicodedata.normalize("NFC", Path(video_id).name)
            if normalized_name == normalized_video_id:
                return video_id, entry
    return None


def evaluate_boundary_ground_truth(
    records: list[dict[str, Any]],
    ground_truth_path: Path,
    tolerance_ms: float,
    over_detection_threshold: int,
    require_exact_frames: bool = False,
) -> tuple[dict[str, Any], list[str]]:
    """FEC/MSC/OVER boundary-accuracy gate against a ground-truth fixture.

    NDS (noise-as-speech / near-duplicate suppression) is deliberately omitted:
    the automation events carry no NMS/suppression fields to derive it from.
    Returns (summary_section, failures).
    """
    failures: list[str] = []
    section: dict[str, Any] = {
        "ground_truth_path": str(ground_truth_path),
        "tolerance_ms": tolerance_ms,
        "over_detection_threshold": over_detection_threshold,
        "require_exact_frames": require_exact_frames,
        "nds": None,
        "nds_note": "not derivable: automation events carry no NMS/suppression fields",
    }
    if not ground_truth_path.exists():
        section.update({"status": "skipped", "reason": "ground_truth_file_missing"})
        if require_exact_frames:
            failures.append("boundary_ground_truth_file_missing_for_exact_gate")
        return section, failures
    ground_truth = load_boundary_ground_truth(ground_truth_path)
    if ground_truth is None:
        section.update({"status": "failed", "reason": "ground_truth_file_invalid"})
        failures.append("boundary_ground_truth_file_invalid")
        return section, failures
    matched_entry = match_ground_truth_entry(ground_truth, records)
    if matched_entry is None:
        section.update({"status": "skipped", "reason": "video_id_not_in_ground_truth"})
        if require_exact_frames:
            failures.append("boundary_ground_truth_video_id_missing_for_exact_gate")
        return section, failures

    video_id, entry = matched_entry
    provenance_records = event_records(records, "beta_device_test_media_provenance")
    provenance = provenance_records[-1] if provenance_records else {}
    expected_sha256 = entry.get("source_sha256")
    expected_frame_count = int_field(entry, "source_frame_count")
    expected_duration = entry.get("source_duration_seconds")
    expected_fps = entry.get("source_fps")
    provenance_failures: list[str] = []
    if isinstance(expected_sha256, str) and expected_sha256:
        if provenance.get("status") != "ok" or provenance.get("source_sha256") != expected_sha256:
            provenance_failures.append("boundary_ground_truth_source_sha256_mismatch")
    if expected_frame_count is not None:
        if int_field(provenance, "source_frame_count") != expected_frame_count:
            provenance_failures.append("boundary_ground_truth_source_frame_count_mismatch")
    if isinstance(expected_duration, (int, float)) and not isinstance(expected_duration, bool):
        actual_duration = provenance.get("source_duration_seconds")
        tolerance_seconds = (
            1.0 / float(expected_fps)
            if isinstance(expected_fps, (int, float))
            and not isinstance(expected_fps, bool)
            and expected_fps > 0
            else 0.001
        )
        if (
            not isinstance(actual_duration, (int, float))
            or isinstance(actual_duration, bool)
            or abs(float(actual_duration) - float(expected_duration)) > tolerance_seconds
        ):
            provenance_failures.append("boundary_ground_truth_source_duration_mismatch")
    failures.extend(provenance_failures)
    section["source_provenance"] = {
        "expected_sha256": expected_sha256,
        "actual_sha256": provenance.get("source_sha256"),
        "expected_frame_count": expected_frame_count,
        "actual_frame_count": int_field(provenance, "source_frame_count"),
        "expected_duration_seconds": expected_duration,
        "actual_duration_seconds": provenance.get("source_duration_seconds"),
        "status": "passed" if not provenance_failures else "failed",
    }
    expected_frames = sorted(
        int(frame)
        for frame in entry.get("expected_cut_frames", [])
        if isinstance(frame, (int, float)) and not isinstance(frame, bool)
    )
    if require_exact_frames and not expected_frames:
        section.update({
            "status": "failed",
            "reason": "expected_cut_frames_empty_for_exact_gate",
            "video_id": video_id,
        })
        failures.append("boundary_ground_truth_expected_frames_empty_for_exact_gate")
        return section, failures
    detections = detected_boundaries(records)
    fps = None
    for record in detections:
        value = record.get("source_fps")
        if isinstance(value, (int, float)) and not isinstance(value, bool) and value > 0:
            fps = float(value)
            break
    if fps is None:
        value = entry.get("source_fps")
        fps = float(value) if isinstance(value, (int, float)) and value > 0 else 30.0
    frame_duration_ms = 1000.0 / fps
    # R5 gate: <=40 ms or <=1 source frame, whichever is larger.
    effective_tolerance_ms = max(tolerance_ms, frame_duration_ms)

    detected_frames = [int_field(record, "timeline_frame") for record in detections]
    detected_frames = sorted(frame for frame in detected_frames if frame is not None)

    # One-to-one nearest-first matching within the effective tolerance.
    candidate_pairs = sorted(
        (abs(detected - expected) * frame_duration_ms, expected, detected)
        for expected in expected_frames
        for detected in detected_frames
    )
    matched_expected: dict[int, tuple[int, float]] = {}
    used_detected: set[int] = set()
    for error_ms, expected, detected in candidate_pairs:
        if error_ms > effective_tolerance_ms:
            break
        if expected in matched_expected or detected in used_detected:
            continue
        matched_expected[expected] = (detected, error_ms)
        used_detected.add(detected)

    per_boundary = []
    for expected in expected_frames:
        match = matched_expected.get(expected)
        per_boundary.append(
            {
                "expected_frame": expected,
                "detected_frame": match[0] if match else None,
                "abs_error_ms": round(match[1], 3) if match else None,
                "status": "matched" if match else "missed",
            }
        )
    over_frames = [frame for frame in detected_frames if frame not in used_detected]
    errors_ms = [match[1] for match in matched_expected.values()]
    frame_error_count = sum(
        1 for expected, (detected, _) in matched_expected.items() if detected != expected
    )
    mean_abs_error_ms = sum(errors_ms) / len(errors_ms) if errors_ms else 0.0
    max_abs_error_ms = max(errors_ms) if errors_ms else 0.0
    missed_count = len(expected_frames) - len(matched_expected)
    over_count = len(over_frames)

    if missed_count > 0:
        failures.append(f"boundary_ground_truth_missed_cuts_{missed_count}")
    if over_count > over_detection_threshold:
        failures.append(
            f"boundary_ground_truth_over_detections_{over_count}_exceeds_{over_detection_threshold}"
        )
    if require_exact_frames and frame_error_count > 0:
        failures.append(f"boundary_ground_truth_frame_errors_{frame_error_count}")
    if errors_ms and mean_abs_error_ms > effective_tolerance_ms:
        failures.append("boundary_ground_truth_mean_error_exceeds_tolerance")
    if errors_ms and max_abs_error_ms > effective_tolerance_ms:
        failures.append("boundary_ground_truth_max_error_exceeds_tolerance")

    section.update(
        {
            "status": "failed" if failures else "passed",
            "video_id": video_id,
            "source_fps": fps,
            "effective_tolerance_ms": round(effective_tolerance_ms, 3),
            "expected_cut_count": len(expected_frames),
            "detected_cut_count": len(detected_frames),
            "per_boundary": per_boundary,
            "fec": frame_error_count,
            "mean_abs_error_ms": round(mean_abs_error_ms, 3),
            "max_abs_error_ms": round(max_abs_error_ms, 3),
            "msc": missed_count,
            "over": over_count,
            "over_detected_frames": over_frames,
        }
    )
    return section, failures


def analyze(
    latest: Path,
    input_log: Path | None,
    log_package: Path,
    boundary_ground_truth: Path | None = None,
    boundary_tolerance_ms: float = 40.0,
    boundary_over_detection_threshold: int = 0,
    boundary_require_exact_frames: bool = False,
    expected_runtime_version: str = "1.2.0",
    expected_runtime_contract_tag: str = "cut-analysis-v1.2.0",
    expected_runtime_source_revision: str = "dabadc0b646f43ce22330ae1e43be84125176260",
) -> dict[str, Any]:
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
                "decoded_frame_count": int_field(completion, "decoded_frame_count"),
                "candidate_frame_count": int_field(completion, "candidate_frame_count"),
                "confirmed_frame_count": int_field(completion, "confirmed_frame_count"),
                "rejected_frame_count": int_field(completion, "rejected_frame_count"),
                "runtime_version": completion.get("runtime_version"),
                "runtime_contract_tag": completion.get("runtime_contract_tag"),
                "runtime_source_revision": completion.get("runtime_source_revision"),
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
        "manual_vad_empty_no_detected_cuts",
        "manual_vad_auto_cut_setting_keeps_visual_cuts_separate",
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
    precision_assertion = assertions.get("video_analysis_precision_comparison", {})
    if precision_assertion.get("higher_level_preserved_lower_frames") is not True:
        failures.append("higher_precision_did_not_preserve_lower_exact_frames")
    for run in runs:
        if run["runtime_version"] != expected_runtime_version:
            failures.append("cut_analysis_runtime_version_mismatch")
            break
        if run["runtime_contract_tag"] != expected_runtime_contract_tag:
            failures.append("cut_analysis_runtime_tag_mismatch")
            break
        if run["runtime_source_revision"] != expected_runtime_source_revision:
            failures.append("cut_analysis_runtime_source_revision_mismatch")
            break
        if any(
            run[field] is None
            for field in (
                "decoded_frame_count",
                "candidate_frame_count",
                "confirmed_frame_count",
                "rejected_frame_count",
            )
        ):
            failures.append("cut_analysis_runtime_counts_missing")
            break
    reruns = runs[1:]
    if not any(
        run["did_reset_existing_splits"] is True
        and (run["applied_split_count"] or 0) > 0
        for run in reruns
    ):
        failures.append("missing_successful_cut_rerun_reset")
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

    boundary_section: dict[str, Any] | None = None
    if boundary_ground_truth is not None:
        boundary_section, boundary_failures = evaluate_boundary_ground_truth(
            session_records,
            boundary_ground_truth,
            boundary_tolerance_ms,
            boundary_over_detection_threshold,
            boundary_require_exact_frames,
        )
        failures.extend(boundary_failures)

    vad_explicit_contract, vad_contract_failures = evaluate_vad_explicit_contract(session_records)
    failures.extend(vad_contract_failures)

    return {
        "status": "passed" if not failures else "failed",
        "latest_log": str(latest),
        "automation_session_id": session_id,
        "input_log": str(input_log) if input_log else None,
        "log_package": str(log_package),
        "clip_analysis_runs": runs,
        "expected_runtime": {
            "version": expected_runtime_version,
            "contract_tag": expected_runtime_contract_tag,
            "source_revision": expected_runtime_source_revision,
        },
        "vad_auto_split_completion_count": 0,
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
            if name.startswith("video_analysis_") or name.startswith("manual_vad_")
        },
        "subtitle_mutation_count": len(event_records(session_records, "nle_subtitle_mutation")),
        "wiped_all_count": len(wiped),
        "wiped_all_reasons": [record.get("reason") for record in wiped],
        "storage_audit": audit,
        "boundary_ground_truth": boundary_section,
        "vad_explicit_contract": vad_explicit_contract,
        "warnings": warnings,
        "failures": failures,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--latest", type=Path, required=True)
    parser.add_argument("--input", type=Path)
    parser.add_argument("--log-package", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument(
        "--boundary-ground-truth",
        type=Path,
        help="taption_cut_boundary_ground_truth_v1 JSON; enables the FEC/MSC/OVER boundary-accuracy gate",
    )
    parser.add_argument(
        "--boundary-tolerance-ms",
        type=float,
        default=40.0,
        help="max boundary error in ms; effective tolerance is max(this, one source frame)",
    )
    parser.add_argument(
        "--boundary-over-detection-threshold",
        type=int,
        default=0,
        help="max allowed over-detections (false-positive cuts) before the gate fails",
    )
    parser.add_argument(
        "--require-exact-boundary-frames",
        action="store_true",
        help="fail when any matched boundary differs from its expected source frame",
    )
    parser.add_argument("--expected-runtime-version", required=True)
    parser.add_argument("--expected-runtime-contract-tag", required=True)
    parser.add_argument("--expected-runtime-source-revision", required=True)
    args = parser.parse_args()

    payload = analyze(
        args.latest,
        args.input,
        args.log_package,
        boundary_ground_truth=args.boundary_ground_truth,
        boundary_tolerance_ms=args.boundary_tolerance_ms,
        boundary_over_detection_threshold=args.boundary_over_detection_threshold,
        boundary_require_exact_frames=args.require_exact_boundary_frames,
        expected_runtime_version=args.expected_runtime_version,
        expected_runtime_contract_tag=args.expected_runtime_contract_tag,
        expected_runtime_source_revision=args.expected_runtime_source_revision,
    )
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    print(json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True))
    return 0 if payload["status"] == "passed" else 1


if __name__ == "__main__":
    raise SystemExit(main())
