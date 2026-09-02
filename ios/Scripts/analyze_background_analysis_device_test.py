#!/usr/bin/env python3
"""Fail-closed evaluator for one non-Cut physical-device background analysis run."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
from typing import Any, Callable, NamedTuple

from analyze_video_analysis_device_test import int_field, read_jsonl


class ComponentContract(NamedTuple):
    start_event: str
    terminal_events: tuple[str, ...]
    identity_field: str
    continued_component: str
    workflow: str
    validate_result: Callable[[dict[str, Any], dict[str, Any]], list[str]]


def positive_int(record: dict[str, Any], key: str) -> bool:
    value = int_field(record, key)
    return value is not None and value > 0


def validate_stt(terminal: dict[str, Any], runner: dict[str, Any]) -> list[str]:
    failures: list[str] = []
    if terminal.get("status") != "ok" or not positive_int(terminal, "subtitle_count"):
        failures.append("stt_terminal_result_invalid")
    if not positive_int(runner, "recognized_subtitle_count"):
        failures.append("stt_recognized_subtitle_count_empty")
    if not positive_int(runner, "whisper_source_subtitle_count"):
        failures.append("stt_whisper_source_subtitle_count_empty")
    if not str(runner.get("recognized_srt_filename", "")).strip():
        failures.append("stt_recognized_srt_missing")
    return failures


def validate_vad(terminal: dict[str, Any], runner: dict[str, Any]) -> list[str]:
    failures: list[str] = []
    if terminal.get("status") != "ok" or not positive_int(terminal, "range_count"):
        failures.append("vad_terminal_result_invalid")
    if not str(terminal.get("detector_source", "")).strip():
        failures.append("vad_detector_source_missing")
    if not str(terminal.get("vad_schema", "")).strip() or not positive_int(
        terminal, "vad_component_count"
    ):
        failures.append("vad_provenance_missing")
    if not positive_int(runner, "speech_region_count"):
        failures.append("vad_runner_speech_region_count_empty")
    return failures


def validate_speaker(terminal: dict[str, Any], runner: dict[str, Any]) -> list[str]:
    failures: list[str] = []
    if terminal.get("event") == "speaker_diarization_completed":
        before = int_field(terminal, "real_subtitle_count_before")
        after = int_field(terminal, "real_subtitle_count_after")
        if (
            terminal.get("status") != "ok"
            or terminal.get("real_rows_timing_text_preserved") is not True
            or before is None
            or before <= 0
            or after != before
            or not positive_int(terminal, "speaker_count")
        ):
            failures.append("speaker_terminal_result_invalid")
    elif (
        terminal.get("status") != "indeterminate"
        or terminal.get("subtitle_count_unchanged") is not True
        or terminal.get("speaker_attributes_unchanged") is not True
    ):
        failures.append("speaker_indeterminate_result_invalid")

    before = int_field(runner, "subtitle_count_before")
    after = int_field(runner, "subtitle_count_after")
    if (
        before is None
        or before <= 0
        or after != before
        or runner.get("timing_envelope_preserved") is not True
        or runner.get("subtitle_truth_preserved") is not True
        or not positive_int(runner, "speaker_count")
    ):
        failures.append("speaker_runner_truth_contract_invalid")
    return failures


def validate_translation(terminal: dict[str, Any], runner: dict[str, Any]) -> list[str]:
    failures: list[str] = []
    completed = int_field(terminal, "completed_target_count")
    failed = int_field(terminal, "failed_target_count")
    if terminal.get("status") != "ok" or completed is None or completed <= 0 or failed != 0:
        failures.append("translation_terminal_result_invalid")
    if (
        int_field(runner, "translation_track_count") != 1
        or runner.get("paired_subtitle_used") is not True
        or runner.get("source_language") != "ko"
        or runner.get("target_language") != "en"
        or runner.get("translation_source_language_tags") != "ko"
        or runner.get("translation_target_language_tags") != "en"
        or runner.get("translation_tracks_complete") is not True
    ):
        failures.append("translation_runner_provenance_invalid")
    return failures


CONTRACTS = {
    "stt": ComponentContract(
        start_event="whisper_menu_recognition_started",
        terminal_events=("whisper_menu_recognition_completed",),
        identity_field="analysis_run_id",
        continued_component="auto_caption",
        workflow="stt_whisper_recognition",
        validate_result=validate_stt,
    ),
    "vad": ComponentContract(
        start_event="waveform_speech_region_load_started",
        terminal_events=("waveform_speech_region_loaded",),
        identity_field="request_id",
        continued_component="vad",
        workflow="vad_background",
        validate_result=validate_vad,
    ),
    "speaker": ComponentContract(
        start_event="speaker_diarization_started",
        terminal_events=(
            "speaker_diarization_completed",
            "speaker_diarization_indeterminate",
        ),
        identity_field="request_id",
        continued_component="speaker_diarization",
        workflow="speaker_diarization",
        validate_result=validate_speaker,
    ),
    "translation": ComponentContract(
        start_event="subtitle_translation_started",
        terminal_events=("subtitle_translation_completed",),
        identity_field="generation_id",
        continued_component="translation",
        workflow="translation_background",
        validate_result=validate_translation,
    ),
}


def analyze(
    latest: Path,
    component: str,
    expected_app_version: str,
    expected_app_build: str,
) -> dict[str, Any]:
    contract = CONTRACTS[component]
    records = read_jsonl(latest)
    failures: list[str] = []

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
    indexed = list(enumerate(session_records))

    app_launches = [record for record in records if record.get("event") == "app_launched"]
    app_launch = app_launches[-1] if app_launches else {}
    if app_launch.get("version") != expected_app_version:
        failures.append("app_version_mismatch")
    if str(app_launch.get("build", "")) != str(expected_app_build):
        failures.append("app_build_mismatch")

    starts = [item for item in indexed if item[1].get("event") == contract.start_event]
    if len(starts) != 1:
        failures.append(f"component_start_count_{len(starts)}_expected_1")
    start_index, start = starts[0] if len(starts) == 1 else (-1, {})
    identity = start.get(contract.identity_field)
    if not isinstance(identity, str) or not identity:
        failures.append("component_start_identity_missing")

    terminals = [
        item for item in indexed
        if item[1].get("event") in contract.terminal_events
        and item[1].get(contract.identity_field) == identity
    ]
    if len(terminals) != 1:
        failures.append(f"component_terminal_count_{len(terminals)}_expected_1")
    terminal_index, terminal = terminals[0] if len(terminals) == 1 else (-1, {})

    submissions = [
        item for item in indexed
        if item[1].get("event") == "continued_analysis_submitted"
        and contract.continued_component in str(item[1].get("components", "")).split(",")
        and item[1].get("route") == "continued_processing"
        and item[1].get("status") == "submitted"
    ]
    backgrounds = [
        item for item in indexed
        if item[1].get("event") == "continued_analysis_scene_phase_changed"
        and item[1].get("scene_phase") == "background"
    ]
    background_index = backgrounds[0][0] if backgrounds else -1
    if not submissions or not backgrounds or submissions[0][0] >= background_index:
        failures.append("continued_processing_not_submitted_before_background")
    if not (start_index < background_index < terminal_index):
        failures.append("component_did_not_complete_after_background_transition")

    continued_terminals = [
        item for item in indexed
        if item[1].get("event") == "continued_analysis_completed"
        and item[1].get("status") == "ok"
        and str(item[1].get("failed_components", "")) == ""
        and item[0] > background_index
    ]
    if len(continued_terminals) != 1:
        failures.append("continued_analysis_completion_not_ok")
    continued_index = continued_terminals[0][0] if continued_terminals else -1
    background_work_end = max(terminal_index, continued_index)

    inactive_samples = [
        record for index, record in indexed
        if background_index <= index <= background_work_end
        and record.get("event") == "adaptive_resource_budget_changed"
        and record.get("app_active") is False
    ]
    if not inactive_samples:
        failures.append("missing_inactive_app_state_during_background_work")

    active_before_completion = [
        record for index, record in indexed
        if background_index < index < background_work_end
        and record.get("event") == "continued_analysis_scene_phase_changed"
        and record.get("scene_phase") == "active"
    ]
    if active_before_completion:
        failures.append("foreground_returned_before_background_completion")
    foreground_returns = [
        item for item in indexed
        if item[0] > background_work_end
        and item[1].get("event") == "continued_analysis_scene_phase_changed"
        and item[1].get("scene_phase") == "active"
    ]
    if not foreground_returns:
        failures.append("missing_foreground_return_after_background_completion")

    runner_terminals = [
        item for item in indexed
        if item[1].get("event") == "beta_device_test_completed"
        and item[1].get("workflow") == contract.workflow
    ]
    if len(runner_terminals) != 1 or runner_terminals[0][1].get("status") != "ok":
        failures.append("beta_device_test_terminal_not_ok")
    runner_terminal = runner_terminals[0][1] if len(runner_terminals) == 1 else {}

    failure_events = {
        "continued_analysis_expired",
        "continued_analysis_failed",
        "continued_analysis_cancelled",
        "beta_device_test_failed",
        "whisper_menu_recognition_failed",
        "whisper_menu_recognition_cancelled",
        "waveform_speech_region_load_failed",
        "waveform_speech_region_load_cancelled",
        "speaker_diarization_failed",
        "speaker_diarization_cancelled",
        "subtitle_translation_failed",
        "subtitle_translation_cancelled",
        "subtitle_translation_cancellation_requested",
    }
    observed_failure_events = sorted({
        str(record.get("event")) for record in session_records
        if record.get("event") in failure_events
    })
    if observed_failure_events:
        failures.append("background_run_observed_terminal_failure")

    failures.extend(contract.validate_result(terminal, runner_terminal))
    failures = list(dict.fromkeys(failures))
    return {
        "status": "passed" if not failures else "failed",
        "component": component,
        "latest_log": str(latest),
        "automation_session_id": session_id,
        "expected_app": {
            "version": expected_app_version,
            "build": str(expected_app_build),
        },
        "observed_app": {
            "version": app_launch.get("version"),
            "build": app_launch.get("build"),
        },
        "run": {
            "identity_field": contract.identity_field,
            "identity": identity,
            "start_event": contract.start_event,
            "terminal_event": terminal.get("event"),
            "terminal_status": terminal.get("status"),
            "runner_workflow": runner_terminal.get("workflow"),
            "runner_status": runner_terminal.get("status"),
            "inactive_sample_count": len(inactive_samples),
            "observed_terminal_failure_events": observed_failure_events,
        },
        "failures": failures,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--latest", type=Path, required=True)
    parser.add_argument("--component", choices=sorted(CONTRACTS), required=True)
    parser.add_argument("--expected-app-version", required=True)
    parser.add_argument("--expected-app-build", required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()

    payload = analyze(
        args.latest,
        args.component,
        args.expected_app_version,
        args.expected_app_build,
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
