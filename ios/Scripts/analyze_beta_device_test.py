#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json
import unicodedata
from pathlib import Path


def iter_records(path: Path):
    with path.open("r", encoding="utf-8") as handle:
        for line_number, line in enumerate(handle, start=1):
            line = line.strip()
            if not line:
                continue
            try:
                yield line_number, json.loads(line)
            except json.JSONDecodeError as exc:
                yield line_number, {"event": "invalid_json", "error": str(exc)}


def field(record, name, default=None):
    return record.get(name, default)


def normalized_text(value) -> str:
    return unicodedata.normalize("NFC", str(value or ""))


def find_artifact(artifact_dir: Path | None, filename: str) -> Path | None:
    if not artifact_dir or not filename:
        return None
    direct = artifact_dir / filename
    if direct.exists():
        return direct
    matches = list(artifact_dir.rglob(filename))
    return matches[0] if matches else None


def truthy(record, name) -> bool:
    return field(record, name) is True


def numeric_int(record, name) -> int | None:
    value = field(record, name)
    if isinstance(value, bool):
        return None
    if isinstance(value, int):
        return value
    if isinstance(value, float) and value.is_integer():
        return int(value)
    return None


def numeric_float(record, name) -> float | None:
    value = field(record, name)
    if isinstance(value, bool):
        return None
    if isinstance(value, (int, float)):
        return float(value)
    return None


def first_assertion(assertions: list[dict], name: str) -> dict | None:
    return next((record for record in assertions if field(record, "assertion") == name), None)


def validate_blank_state_assertion(
    record: dict | None,
    assertion: str,
    failures: list[str],
    *,
    expects_paired_close: bool = True,
) -> bool:
    if record is None:
        failures.append(f"missing_assertion_{assertion}")
        return False
    passed = True
    required = {
        "status": "ok",
        "subtitle_count_after_close": 0,
        "video_still_loaded": True,
        "blank_state_status": "blank_state_ready",
    }
    if expects_paired_close:
        required["close_required"] = True
        required["used_paired_subtitle"] = True
    else:
        required["close_required"] = False
        required["used_paired_subtitle"] = False
    for key, expected in required.items():
        if field(record, key) != expected:
            failures.append(f"{assertion}_{key}_{field(record, key, 'missing')}")
            passed = False
    before_close = field(record, "subtitle_count_before_close")
    if expects_paired_close and (not isinstance(before_close, int) or before_close <= 0):
        failures.append(f"{assertion}_subtitle_count_before_close_{before_close}")
        passed = False
    elif not expects_paired_close and (not isinstance(before_close, int) or before_close < 0):
        failures.append(f"{assertion}_subtitle_count_before_close_{before_close}")
        passed = False
    return passed


def main() -> int:
    parser = argparse.ArgumentParser(description="Analyze Taption beta device test proof logs.")
    parser.add_argument("--log", required=True, type=Path)
    parser.add_argument("--artifact-dir", type=Path)
    parser.add_argument("--summary", type=Path)
    parser.add_argument("--require-ok", action="store_true")
    parser.add_argument("--min-subtitle-count", type=int, default=0)
    parser.add_argument("--require-whisper-menu-prepare-proof", action="store_true")
    parser.add_argument(
        "--expected-whisper-menu-prepare-source",
        choices=("direct_prepare", "prewarm_task"),
    )
    parser.add_argument("--require-whisper-menu-prepare-cache-hit", action="store_true")
    parser.add_argument("--expected-whisper-menu-prepare-model-id")
    parser.add_argument("--max-whisper-menu-prepare-wait-sec", type=float)
    parser.add_argument("--require-whisper-menu-recognition-progress-visible", action="store_true")
    parser.add_argument("--min-whisper-menu-recognition-progress-fraction", type=float, default=0.08)
    parser.add_argument("--require-whisper-menu-prewarm-ui-responsiveness", action="store_true")
    parser.add_argument("--max-whisper-menu-prewarm-heartbeat-p95-ms", type=float)
    parser.add_argument("--max-whisper-menu-prewarm-heartbeat-max-ms", type=float)
    parser.add_argument("--require-whisper-progressive-live-snapshot", action="store_true")
    parser.add_argument("--require-whisper-progressive-one-line-clean", action="store_true")
    parser.add_argument("--require-whisper-progressive-live-editable", action="store_true")
    parser.add_argument("--max-whisper-progressive-live-snapshot-sec", type=float)
    parser.add_argument("--require-whisper-model-installed-before-test", action="store_true")
    parser.add_argument("--require-whisper-model-version-info", action="store_true")
    parser.add_argument("--require-whisper-runtime-metrics", action="store_true")
    parser.add_argument("--require-whisper-vad-runtime", action="store_true")
    parser.add_argument("--require-whisper-resource-governor-throttle", action="store_true")
    parser.add_argument("--require-stt-large-post-completion-playback", action="store_true")
    parser.add_argument("--required-media-filename-prefix")
    parser.add_argument("--max-stt-large-playback-start-latency-ms", type=float)
    parser.add_argument("--max-stt-large-playback-heartbeat-p95-ms", type=float)
    parser.add_argument("--max-stt-large-playback-heartbeat-max-ms", type=float)
    args = parser.parse_args()

    records = list(iter_records(args.log))
    completed = [record for _, record in records if field(record, "event") == "beta_device_test_completed"]
    failed = [record for _, record in records if field(record, "event") == "beta_device_test_failed"]
    assertions = [record for _, record in records if field(record, "event") == "beta_device_test_assertion"]
    snapshots = [record for _, record in records if field(record, "event") == "beta_device_test_visual_snapshot"]
    requested = [record for _, record in records if field(record, "event") == "beta_device_test_requested"]
    test_plan = str(field(requested[-1], "test_plan", "")) if requested else ""
    requested_media_filename = str(field(requested[-1], "media_filename", "")) if requested else ""
    subtitle_counts = [
        value
        for _, record in records
        for value in (
            numeric_int(record, "subtitle_count"),
            numeric_int(record, "ui_subtitle_count"),
        )
        if value is not None
    ]
    subtitle_count_max = max(subtitle_counts) if subtitle_counts else None
    workflow_completed = [
        record
        for _, record in records
        if str(field(record, "event", "")).startswith("beta_device_test_")
        and str(field(record, "event", "")).endswith("_completed")
    ]
    whisper_menu_prepare_records = [
        record
        for _, record in records
        if field(record, "event") == "whisper_menu_model_recognition_prepare_completed"
    ]
    matching_whisper_menu_prepare_records = list(whisper_menu_prepare_records)
    if args.expected_whisper_menu_prepare_model_id:
        matching_whisper_menu_prepare_records = [
            record for record in matching_whisper_menu_prepare_records
            if field(record, "model_id") == args.expected_whisper_menu_prepare_model_id
        ]
    if args.expected_whisper_menu_prepare_source:
        matching_whisper_menu_prepare_records = [
            record for record in matching_whisper_menu_prepare_records
            if field(record, "recognition_prepare_source") == args.expected_whisper_menu_prepare_source
        ]
    if args.require_whisper_menu_prepare_cache_hit:
        matching_whisper_menu_prepare_records = [
            record for record in matching_whisper_menu_prepare_records
            if field(record, "recognition_prepare_cache_hit") is True
        ]
    whisper_menu_recognition_started_records = [
        record
        for _, record in records
        if field(record, "event") in (
            "whisper_menu_recognition_started",
            "whisper_recognition_started",
        )
    ]
    matching_whisper_menu_recognition_started_records = list(whisper_menu_recognition_started_records)
    if args.expected_whisper_menu_prepare_model_id:
        matching_whisper_menu_recognition_started_records = [
            record for record in matching_whisper_menu_recognition_started_records
            if field(record, "model_id") == args.expected_whisper_menu_prepare_model_id
        ]
    progress_visible_records = [
        record
        for record in matching_whisper_menu_recognition_started_records
        if field(record, "progress_visible") is True
        and (numeric_float(record, "progress_fraction") or 0) >= args.min_whisper_menu_recognition_progress_fraction
        and (numeric_float(record, "progress_fraction") or 0) <= 1
        and field(record, "progress_surface") == "bottom_menu"
        and field(record, "progress_accessibility_id") == "progress.stt_recognition"
        and field(record, "progress_sample_after_render_turn") is True
    ]
    prewarm_ui_responsiveness_records = [
        record
        for record in assertions
        if field(record, "assertion") == "stt_installed_small_prewarm_ui_responsiveness"
    ]
    model_available_records = [
        record
        for record in assertions
        if field(record, "assertion") == "stt_installed_small_model_available"
    ]
    matching_model_available_records = list(model_available_records)
    if args.expected_whisper_menu_prepare_model_id:
        matching_model_available_records = [
            record for record in matching_model_available_records
            if field(record, "model_id") == args.expected_whisper_menu_prepare_model_id
        ]
    installed_before_test_records = [
        record for record in matching_model_available_records
        if field(record, "status") == "ok" and field(record, "installed_before_test") is True
    ]
    matching_prewarm_ui_responsiveness_records = [
        record
        for record in prewarm_ui_responsiveness_records
        if field(record, "status") == "ok"
        and (numeric_int(record, "main_actor_heartbeat_sample_count") or 0) > 0
    ]
    prewarm_heartbeat_p95_values = [
        value
        for record in matching_prewarm_ui_responsiveness_records
        for value in (numeric_float(record, "main_actor_heartbeat_p95_ms"),)
        if value is not None
    ]
    prewarm_heartbeat_max_values = [
        value
        for record in matching_prewarm_ui_responsiveness_records
        for value in (numeric_float(record, "main_actor_heartbeat_max_ms"),)
        if value is not None
    ]
    prewarm_heartbeat_p95_max = max(prewarm_heartbeat_p95_values) if prewarm_heartbeat_p95_values else None
    prewarm_heartbeat_max_max = max(prewarm_heartbeat_max_values) if prewarm_heartbeat_max_values else None
    whisper_progressive_live_snapshot_records = [
        record
        for _, record in records
        if field(record, "event") == "whisper_progressive_review_snapshot"
    ]
    matching_whisper_progressive_live_snapshot_records = [
        record
        for record in whisper_progressive_live_snapshot_records
        if field(record, "status") == "ok"
        and field(record, "recognition_task_active") is True
        and (numeric_int(record, "visible_generated_row_count") or 0) > 0
        and (numeric_float(record, "progress_fraction") or 0) > 0
        and (numeric_float(record, "progress_fraction") or 0) <= 1
    ]
    whisper_progressive_one_line_violation_values = [
        value
        for record in whisper_progressive_live_snapshot_records
        for value in (numeric_int(record, "one_line_violation_count"),)
        if value is not None
    ]
    whisper_progressive_one_line_violation_max = (
        max(whisper_progressive_one_line_violation_values)
        if whisper_progressive_one_line_violation_values
        else None
    )
    whisper_progressive_live_snapshot_elapsed_values = [
        value
        for record in matching_whisper_progressive_live_snapshot_records
        for value in (numeric_float(record, "live_snapshot_elapsed_sec"),)
        if value is not None
    ]
    whisper_progressive_live_snapshot_elapsed_min = (
        min(whisper_progressive_live_snapshot_elapsed_values)
        if whisper_progressive_live_snapshot_elapsed_values
        else None
    )
    runtime_metric_required_fields = [
        "runtime_audio_extraction_elapsed_sec",
        "runtime_clip_audio_cache_elapsed_sec",
        "runtime_vad_elapsed_sec",
        "runtime_transcription_elapsed_sec",
        "real_time_factor",
    ]
    runtime_metric_required_true_fields = [
        "runtime_clip_audio_cache_used",
    ]
    whisper_runtime_metric_records = [
        record
        for _, record in records
        if any(numeric_float(record, required) is not None for required in runtime_metric_required_fields)
        or any(field(record, required) is True for required in runtime_metric_required_true_fields)
    ]
    whisper_runtime_metric_complete_records = [
        record
        for record in whisper_runtime_metric_records
        if all(numeric_float(record, required) is not None for required in runtime_metric_required_fields)
        and all(field(record, required) is True for required in runtime_metric_required_true_fields)
    ]
    whisper_runtime_metric_missing_records = [
        record
        for record in whisper_runtime_metric_records
        if any(numeric_float(record, required) is None for required in runtime_metric_required_fields)
        or any(field(record, required) is not True for required in runtime_metric_required_true_fields)
    ]
    whisper_vad_runtime_records = [
        record
        for _, record in records
        if field(record, "vad_runtime_status") not in (None, "")
    ]
    whisper_vad_runtime_complete_records = [
        record
        for record in whisper_vad_runtime_records
        if field(record, "vad_runtime_status") == "complete"
        and (numeric_int(record, "vad_range_count") or 0) > 0
        and numeric_float(record, "runtime_vad_elapsed_sec") is not None
    ]
    whisper_vad_shared_clip_audio_cache_records = [
        record
        for record in whisper_vad_runtime_complete_records
        if field(record, "vad_uses_shared_clip_audio_cache") is True
        and numeric_float(record, "vad_shared_clip_audio_cache_elapsed_sec") is not None
    ]
    whisper_vad_runtime_not_run_records = [
        record
        for record in whisper_vad_runtime_records
        if field(record, "vad_runtime_status") == "not_run"
    ]
    whisper_clip_audio_cache_used_records = [
        record
        for record in whisper_runtime_metric_records
        if field(record, "runtime_clip_audio_cache_used") is True
    ]
    whisper_clip_audio_cache_elapsed_values = [
        value
        for record in whisper_clip_audio_cache_used_records
        for value in (numeric_float(record, "runtime_clip_audio_cache_elapsed_sec"),)
        if value is not None
    ]
    whisper_resource_governor_throttle_records = [
        record
        for record in whisper_runtime_metric_complete_records
        if (
            field(record, "resource_governor_throttled") is True
            and field(record, "resource_governor_policy") == "interactive_throttle"
            and (numeric_int(record, "resource_governor_worker_count") or 0) == 1
            and (
                field(record, "resource_governor_playback_active") is True
                or field(record, "resource_governor_edit_active") is True
            )
        )
        or (
            field(record, "resource_governor_throttled_during_recognition") is True
            and field(record, "resource_governor_throttle_policy_during_recognition")
            == "interactive_throttle"
            and (numeric_int(record, "resource_governor_worker_count_during_recognition") or 0)
            == 1
            and (
                field(record, "resource_governor_playback_active_during_recognition") is True
                or field(record, "resource_governor_edit_active_during_recognition") is True
            )
        )
    ]
    whisper_progressive_live_edit_records = [
        record
        for record in assertions
        if field(record, "assertion") == "stt_installed_small_live_subtitle_editable_before_final"
    ]
    matching_whisper_progressive_live_edit_records = [
        record
        for record in whisper_progressive_live_edit_records
        if field(record, "status") == "ok"
        and field(record, "recognition_task_active") is True
        and field(record, "edited_segment_found") is True
        and field(record, "edited_text_hash_matches") is True
        and field(record, "edited_segment_protected") is True
    ]
    model_version_records = [
        record
        for record in matching_whisper_menu_recognition_started_records
        if field(record, "installed_version") not in (None, "")
        and field(record, "available_version") not in (None, "")
    ]
    stt_large_playback_records = [
        record
        for record in assertions
        if field(record, "assertion") == "stt_large_post_completion_playback_responsive"
    ]
    stt_playback_subtitle_follow_records = [
        record
        for record in assertions
        if field(record, "assertion")
        in {
            "stt_playback_subtitle_editor_follow_during_recognition",
            "stt_large_post_completion_playback_responsive",
        }
        and field(record, "playback_subtitle_editor_follow_active") is True
        and field(record, "playback_follow_active_subtitle_id")
        == field(record, "playback_follow_selected_subtitle_id")
        and field(record, "playback_follow_selected_subtitle_id") not in (None, "")
    ]
    stt_playback_subtitle_follow_during_recognition_records = [
        record
        for record in stt_playback_subtitle_follow_records
        if field(record, "assertion")
        == "stt_playback_subtitle_editor_follow_during_recognition"
        and field(record, "recognition_task_active") is True
    ]
    matching_stt_large_playback_records = [
        record
        for record in stt_large_playback_records
        if field(record, "status") == "ok"
        and field(record, "playback_active_after_start") is True
    ]
    measured_stt_large_playback_records = [
        record
        for record in stt_large_playback_records
        if field(record, "playback_active_after_start") is True
    ]
    stt_large_playback_start_latency_values = [
        value
        for record in measured_stt_large_playback_records
        for value in (numeric_float(record, "playback_start_latency_ms"),)
        if value is not None
    ]
    stt_large_playback_heartbeat_p95_values = [
        value
        for record in measured_stt_large_playback_records
        for value in (numeric_float(record, "main_actor_heartbeat_p95_ms"),)
        if value is not None
    ]
    stt_large_playback_heartbeat_max_values = [
        value
        for record in measured_stt_large_playback_records
        for value in (numeric_float(record, "main_actor_heartbeat_max_ms"),)
        if value is not None
    ]
    stt_large_playback_start_latency_max = (
        max(stt_large_playback_start_latency_values)
        if stt_large_playback_start_latency_values else None
    )
    stt_large_playback_heartbeat_p95_max = (
        max(stt_large_playback_heartbeat_p95_values)
        if stt_large_playback_heartbeat_p95_values else None
    )
    stt_large_playback_heartbeat_max_max = (
        max(stt_large_playback_heartbeat_max_values)
        if stt_large_playback_heartbeat_max_values else None
    )

    failures: list[str] = []
    if not completed:
        failures.append("missing_completed_event")
    elif field(completed[-1], "status") != "ok":
        failures.append(f"completed_status_{field(completed[-1], 'status', 'missing')}")

    if failed:
        failures.append(f"failed_event_count_{len(failed)}")

    assertion_failures = [record for record in assertions if field(record, "status") != "ok"]
    if assertion_failures:
        failures.append(f"assertion_failure_count_{len(assertion_failures)}")

    workflow_failures = [record for record in workflow_completed if field(record, "status") != "ok"]
    if workflow_failures:
        failures.append(f"workflow_failure_count_{len(workflow_failures)}")

    snapshot_failures = [
        record for record in snapshots
        if field(record, "status") not in ("ok",)
    ]
    if snapshot_failures:
        failures.append(f"visual_snapshot_failure_count_{len(snapshot_failures)}")

    missing_snapshot_files = []
    for record in snapshots:
        filename = str(field(record, "filename", ""))
        if field(record, "status") == "ok" and args.artifact_dir and not find_artifact(args.artifact_dir, filename):
            missing_snapshot_files.append(filename)
    if missing_snapshot_files:
        failures.append(f"missing_snapshot_files_{len(missing_snapshot_files)}")
    if args.min_subtitle_count > 0 and (
        subtitle_count_max is None or subtitle_count_max < args.min_subtitle_count
    ):
        failures.append(
            f"subtitle_count_below_min_max_{subtitle_count_max}_min_{args.min_subtitle_count}"
        )
    if args.require_whisper_menu_prepare_proof and not matching_whisper_menu_prepare_records:
        failures.append("missing_whisper_menu_model_recognition_prepare_completed")
    whisper_menu_prepare_wait_values = [
        value
        for record in matching_whisper_menu_prepare_records
        for value in (numeric_float(record, "recognition_prepare_wait_elapsed_sec"),)
        if value is not None
    ]
    whisper_menu_prepare_wait_max = max(whisper_menu_prepare_wait_values) if whisper_menu_prepare_wait_values else None
    if args.max_whisper_menu_prepare_wait_sec is not None and (
        whisper_menu_prepare_wait_max is None
        or whisper_menu_prepare_wait_max > args.max_whisper_menu_prepare_wait_sec
    ):
        failures.append(
            "whisper_menu_prepare_wait_elapsed_sec too high "
            f"value={whisper_menu_prepare_wait_max} "
            f"max={args.max_whisper_menu_prepare_wait_sec}"
        )
    if args.require_whisper_menu_recognition_progress_visible and not progress_visible_records:
        failures.append("missing_whisper_menu_recognition_started_progress_visible")
    if args.require_whisper_menu_prewarm_ui_responsiveness and not matching_prewarm_ui_responsiveness_records:
        failures.append("missing_stt_installed_small_prewarm_ui_responsiveness")
    if args.max_whisper_menu_prewarm_heartbeat_p95_ms is not None and (
        prewarm_heartbeat_p95_max is None
        or prewarm_heartbeat_p95_max > args.max_whisper_menu_prewarm_heartbeat_p95_ms
    ):
        failures.append(
            "main_actor_heartbeat_p95_ms too high "
            f"value={prewarm_heartbeat_p95_max} "
            f"max={args.max_whisper_menu_prewarm_heartbeat_p95_ms}"
        )
    if args.max_whisper_menu_prewarm_heartbeat_max_ms is not None and (
        prewarm_heartbeat_max_max is None
        or prewarm_heartbeat_max_max > args.max_whisper_menu_prewarm_heartbeat_max_ms
    ):
        failures.append(
            "main_actor_heartbeat_max_ms too high "
            f"value={prewarm_heartbeat_max_max} "
            f"max={args.max_whisper_menu_prewarm_heartbeat_max_ms}"
        )
    if args.require_whisper_progressive_live_snapshot and not matching_whisper_progressive_live_snapshot_records:
        failures.append("missing_whisper_progressive_live_snapshot")
    if args.require_whisper_progressive_one_line_clean and (
        whisper_progressive_one_line_violation_max is None
        or whisper_progressive_one_line_violation_max != 0
    ):
        failures.append(
            f"whisper_progressive_one_line_violation_count_{whisper_progressive_one_line_violation_max}"
        )
    if args.require_whisper_progressive_live_editable and not matching_whisper_progressive_live_edit_records:
        failures.append("missing_whisper_progressive_live_editable")
    if args.max_whisper_progressive_live_snapshot_sec is not None and (
        whisper_progressive_live_snapshot_elapsed_min is None
        or whisper_progressive_live_snapshot_elapsed_min > args.max_whisper_progressive_live_snapshot_sec
    ):
        failures.append(
            "whisper_progressive_live_snapshot_elapsed_sec too high "
            f"value={whisper_progressive_live_snapshot_elapsed_min} "
            f"max={args.max_whisper_progressive_live_snapshot_sec}"
        )
    if args.require_whisper_model_installed_before_test and not installed_before_test_records:
        failures.append("missing_whisper_model_installed_before_test")
    if args.require_whisper_model_version_info and not model_version_records:
        failures.append("missing_whisper_model_version_info")
    if args.require_whisper_runtime_metrics:
        if not whisper_runtime_metric_complete_records:
            failures.append("missing_whisper_runtime_metric_records")
        elif whisper_runtime_metric_missing_records:
            failures.append(
                f"whisper_runtime_metric_missing_field_count_{len(whisper_runtime_metric_missing_records)}"
            )
    if args.require_whisper_vad_runtime:
        if not whisper_vad_runtime_complete_records:
            failures.append("missing_whisper_vad_runtime_complete_record")
        elif not whisper_vad_shared_clip_audio_cache_records:
            failures.append("missing_whisper_vad_shared_clip_audio_cache_record")
    if args.require_whisper_resource_governor_throttle and not whisper_resource_governor_throttle_records:
        failures.append("missing_whisper_resource_governor_throttle_record")
    if args.require_stt_large_post_completion_playback and not measured_stt_large_playback_records:
        failures.append("missing_stt_large_post_completion_playback")
    if args.require_stt_large_post_completion_playback and not stt_playback_subtitle_follow_records:
        failures.append("missing_stt_playback_subtitle_editor_follow_record")
    if (
        args.require_whisper_resource_governor_throttle
        and not stt_playback_subtitle_follow_during_recognition_records
    ):
        failures.append("missing_stt_playback_subtitle_editor_follow_during_recognition_record")
    if args.required_media_filename_prefix:
        normalized_requested_media_filename = normalized_text(requested_media_filename)
        normalized_required_media_filename_prefix = normalized_text(args.required_media_filename_prefix)
        if not requested:
            failures.append("missing_requested_event_for_required_media_filename_prefix")
        elif not normalized_requested_media_filename.startswith(normalized_required_media_filename_prefix):
            failures.append(
                "media_filename_prefix_mismatch "
                f"filename={requested_media_filename} "
                f"prefix={args.required_media_filename_prefix}"
            )
    if args.max_stt_large_playback_start_latency_ms is not None and (
        stt_large_playback_start_latency_max is None
        or stt_large_playback_start_latency_max > args.max_stt_large_playback_start_latency_ms
    ):
        failures.append(
            "stt_large_playback_start_latency_ms too high "
            f"value={stt_large_playback_start_latency_max} "
            f"max={args.max_stt_large_playback_start_latency_ms}"
        )
    if args.max_stt_large_playback_heartbeat_p95_ms is not None and (
        stt_large_playback_heartbeat_p95_max is None
        or stt_large_playback_heartbeat_p95_max > args.max_stt_large_playback_heartbeat_p95_ms
    ):
        failures.append(
            "stt_large_playback_heartbeat_p95_ms too high "
            f"value={stt_large_playback_heartbeat_p95_max} "
            f"max={args.max_stt_large_playback_heartbeat_p95_ms}"
        )
    if args.max_stt_large_playback_heartbeat_max_ms is not None and (
        stt_large_playback_heartbeat_max_max is None
        or stt_large_playback_heartbeat_max_max > args.max_stt_large_playback_heartbeat_max_ms
    ):
        failures.append(
            "stt_large_playback_heartbeat_max_ms too high "
            f"value={stt_large_playback_heartbeat_max_max} "
            f"max={args.max_stt_large_playback_heartbeat_max_ms}"
        )

    required_blank_state_assertions: list[str] = []
    if test_plan == "speech_recognition":
        required_blank_state_assertions.append("speech_recognition_blank_subtitle_state_before_generation")
    elif test_plan in (
        "stt_menu_actions",
        "stt_installed_small_prewarm",
        "stt_large_document_picker_repro",
    ):
        required_blank_state_assertions.append("stt_menu_pair_subtitles_closed_before_generation")

    blank_state_failures_before = len(failures)
    for assertion in required_blank_state_assertions:
        blank_state_record = first_assertion(assertions, assertion)
        expects_paired_close = test_plan != "stt_large_document_picker_repro"
        if test_plan == "stt_installed_small_prewarm" and blank_state_record is not None:
            expects_paired_close = field(blank_state_record, "close_required") is True
        validate_blank_state_assertion(
            blank_state_record,
            assertion,
            failures,
            expects_paired_close=expects_paired_close,
        )
    blank_state_required_passed = len(failures) == blank_state_failures_before

    summary = {
        "log": str(args.log),
        "artifact_dir": str(args.artifact_dir) if args.artifact_dir else "",
        "test_plan": test_plan,
        "media_filename": requested_media_filename,
        "required_media_filename_prefix": args.required_media_filename_prefix or "",
        "record_count": len(records),
        "completed_count": len(completed),
        "completed_status": field(completed[-1], "status") if completed else "",
        "workflow_completed_count": len(workflow_completed),
        "workflow_failure_count": len(workflow_failures),
        "failed_event_count": len(failed),
        "assertion_count": len(assertions),
        "assertion_failure_count": len(assertion_failures),
        "subtitle_count_max": subtitle_count_max,
        "visual_snapshot_count": len(snapshots),
        "visual_snapshot_failure_count": len(snapshot_failures),
        "missing_snapshot_files": missing_snapshot_files,
        "whisper_menu_prepare_record_count": len(whisper_menu_prepare_records),
        "matching_whisper_menu_prepare_record_count": len(matching_whisper_menu_prepare_records),
        "whisper_menu_prepare_sources": sorted({
            str(field(record, "recognition_prepare_source"))
            for record in whisper_menu_prepare_records
            if field(record, "recognition_prepare_source") not in (None, "")
        }),
        "whisper_menu_prepare_cache_hit_count": sum(
            1 for record in whisper_menu_prepare_records
            if field(record, "recognition_prepare_cache_hit") is True
        ),
        "required_whisper_menu_prepare_source": args.expected_whisper_menu_prepare_source or "",
        "required_whisper_menu_prepare_model_id": args.expected_whisper_menu_prepare_model_id or "",
        "whisper_menu_prepare_cache_hit_required": args.require_whisper_menu_prepare_cache_hit,
        "whisper_menu_prepare_wait_elapsed_sec_max": whisper_menu_prepare_wait_max,
        "whisper_menu_prepare_wait_elapsed_sec_required_max": (
            args.max_whisper_menu_prepare_wait_sec
        ),
        "whisper_menu_recognition_started_count": len(whisper_menu_recognition_started_records),
        "matching_whisper_menu_recognition_started_count": len(matching_whisper_menu_recognition_started_records),
        "whisper_menu_recognition_progress_visible_count": len(progress_visible_records),
        "required_whisper_menu_recognition_progress_fraction": (
            args.min_whisper_menu_recognition_progress_fraction
            if args.require_whisper_menu_recognition_progress_visible else None
        ),
        "whisper_menu_prewarm_ui_responsiveness_record_count": len(prewarm_ui_responsiveness_records),
        "whisper_model_available_record_count": len(model_available_records),
        "matching_whisper_model_available_record_count": len(matching_model_available_records),
        "whisper_model_installed_before_test_record_count": len(installed_before_test_records),
        "whisper_model_version_info_record_count": len(model_version_records),
        "matching_whisper_menu_prewarm_ui_responsiveness_record_count": (
            len(matching_prewarm_ui_responsiveness_records)
        ),
        "main_actor_heartbeat_p95_ms_max": prewarm_heartbeat_p95_max,
        "main_actor_heartbeat_p95_ms_required_max": (
            args.max_whisper_menu_prewarm_heartbeat_p95_ms
        ),
        "main_actor_heartbeat_max_ms_max": prewarm_heartbeat_max_max,
        "main_actor_heartbeat_max_ms_required_max": (
            args.max_whisper_menu_prewarm_heartbeat_max_ms
        ),
        "whisper_progressive_live_snapshot_record_count": len(whisper_progressive_live_snapshot_records),
        "matching_whisper_progressive_live_snapshot_record_count": (
            len(matching_whisper_progressive_live_snapshot_records)
        ),
        "whisper_progressive_live_snapshot_elapsed_sec_min": (
            whisper_progressive_live_snapshot_elapsed_min
        ),
        "whisper_progressive_live_snapshot_elapsed_sec_required_max": (
            args.max_whisper_progressive_live_snapshot_sec
        ),
        "whisper_progressive_one_line_violation_count_max": (
            whisper_progressive_one_line_violation_max
        ),
        "whisper_runtime_metric_record_count": len(whisper_runtime_metric_records),
        "whisper_runtime_metric_complete_record_count": len(whisper_runtime_metric_complete_records),
        "whisper_runtime_metric_missing_record_count": len(whisper_runtime_metric_missing_records),
        "whisper_clip_audio_cache_used_record_count": len(whisper_clip_audio_cache_used_records),
        "whisper_clip_audio_cache_elapsed_sec_max": (
            max(whisper_clip_audio_cache_elapsed_values)
            if whisper_clip_audio_cache_elapsed_values
            else None
        ),
        "whisper_vad_runtime_record_count": len(whisper_vad_runtime_records),
        "whisper_vad_runtime_complete_record_count": len(whisper_vad_runtime_complete_records),
        "whisper_vad_runtime_not_run_record_count": len(whisper_vad_runtime_not_run_records),
        "whisper_vad_shared_clip_audio_cache_record_count": (
            len(whisper_vad_shared_clip_audio_cache_records)
        ),
        "whisper_resource_governor_throttle_record_count": (
            len(whisper_resource_governor_throttle_records)
        ),
        "whisper_progressive_live_editable_record_count": len(whisper_progressive_live_edit_records),
        "matching_whisper_progressive_live_editable_record_count": (
            len(matching_whisper_progressive_live_edit_records)
        ),
        "stt_large_post_completion_playback_record_count": len(stt_large_playback_records),
        "matching_stt_large_post_completion_playback_record_count": (
            len(matching_stt_large_playback_records)
        ),
        "measured_stt_large_post_completion_playback_record_count": (
            len(measured_stt_large_playback_records)
        ),
        "stt_playback_subtitle_editor_follow_record_count": (
            len(stt_playback_subtitle_follow_records)
        ),
        "stt_playback_subtitle_editor_follow_during_recognition_record_count": (
            len(stt_playback_subtitle_follow_during_recognition_records)
        ),
        "stt_large_playback_start_latency_ms_max": stt_large_playback_start_latency_max,
        "stt_large_playback_start_latency_ms_required_max": (
            args.max_stt_large_playback_start_latency_ms
        ),
        "stt_large_playback_heartbeat_p95_ms_max": stt_large_playback_heartbeat_p95_max,
        "stt_large_playback_heartbeat_p95_ms_required_max": (
            args.max_stt_large_playback_heartbeat_p95_ms
        ),
        "stt_large_playback_heartbeat_max_ms_max": stt_large_playback_heartbeat_max_max,
        "stt_large_playback_heartbeat_max_ms_required_max": (
            args.max_stt_large_playback_heartbeat_max_ms
        ),
        "required_blank_state_assertions": required_blank_state_assertions,
        "blank_state_required_passed": blank_state_required_passed,
        "failures": failures,
    }

    text = json.dumps(summary, ensure_ascii=False, indent=2, sort_keys=True)
    print(text)
    if args.summary:
        args.summary.write_text(text + "\n", encoding="utf-8")

    if args.require_ok and failures:
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
