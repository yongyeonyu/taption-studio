#!/usr/bin/env python3
from __future__ import annotations

import argparse
import hashlib
import json
import unicodedata
from pathlib import Path
from typing import Any


# `vad_source` values that prove the VAD pass reused already-decoded audio.
# `waveform_loaded_ranges` and `waveform_existing_task` come from an open
# project whose waveform speech ranges are cached or in flight; both skip audio
# extraction entirely. `shared_clip_audio_cache` is the cold-start path that
# shares one extracted clip-audio file with the recognizer. `speech_region_loader`
# is deliberately absent: it extracts audio without sharing it.
WHISPER_VAD_WAVEFORM_REUSE_SOURCES = frozenset(
    {"waveform_loaded_ranges", "waveform_existing_task"}
)


# Two known SwiftUI runtime-issue diagnostics that print ONLY to the device
# console / os_log — never into the app-container JSONL (nothing in the app
# process intercepts them; see VALIDATION.md "Console / runtime-warning
# capture"). A count read from the JSONL proof log is not evidence either way;
# this signature list only ever applies to an actual console-stream capture.
SWIFTUI_VIEW_UPDATE_WARNING_SIGNATURES = (
    "Modifying state during view update",
    "Publishing changes from within view updates",
)

# Lines `devicectl device process launch --console` itself writes to frame the
# attach/detach of the session (not app output). Their presence is what
# distinguishes "we actually attached to the device console for this window"
# from an empty/missing file that never captured anything — an empty file with
# none of these markers proves nothing, and must not be read as "zero warnings".
CONSOLE_CAPTURE_SESSION_MARKERS = (
    "Launched application with",
    "Waiting for the application to terminate",
    "App terminated due to signal",
)


def analyze_console_capture(console_log_path: "Path | None") -> dict[str, Any]:
    """Fail-closed console-capture summary for the SwiftUI view-update gate.

    `console_swiftui_view_update_warning_count` is only ever an int when
    `console_capture_status == "captured"` (an actual attached console window
    with proof it attached). Every other status leaves the count `None` so a
    caller cannot mistake "we never looked" for "we looked and saw zero" —
    the exact confusion that made 664/665's JSONL-derived `0` unprovable.
    """
    result: dict[str, Any] = {
        "console_capture_log_path": str(console_log_path) if console_log_path else None,
        "console_capture_status": "no_capture_path_provided",
        "console_capture_line_count": None,
        "console_swiftui_view_update_warning_count": None,
        "console_swiftui_view_update_warning_lines": [],
    }
    if console_log_path is None:
        return result
    if not console_log_path.is_file():
        result["console_capture_status"] = "capture_file_missing"
        return result
    try:
        text = console_log_path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        result["console_capture_status"] = "capture_file_unreadable"
        return result
    lines = text.splitlines()
    result["console_capture_line_count"] = len(lines)
    has_session_marker = any(
        marker in line
        for line in lines
        for marker in CONSOLE_CAPTURE_SESSION_MARKERS
    )
    if not has_session_marker:
        result["console_capture_status"] = "capture_unconfirmed"
        return result
    matched = [
        line
        for line in lines
        if any(signature in line for signature in SWIFTUI_VIEW_UPDATE_WARNING_SIGNATURES)
    ]
    result["console_capture_status"] = "captured"
    result["console_swiftui_view_update_warning_count"] = len(matched)
    result["console_swiftui_view_update_warning_lines"] = matched[:20]
    return result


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


def waveform_partial_record_applies_render(record: dict[str, Any]) -> bool:
    if field(record, "event") != "waveform_partial_loaded":
        return False
    if field(record, "render_applied") is False:
        return False
    if field(record, "render_applied") is True:
        return True
    cache_level_count = numeric_float(record, "cache_level_count")
    return cache_level_count is not None and cache_level_count > 0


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


def validate_close_indicator_visual_contract(record: dict | None, failures: list[str]) -> bool:
    assertion = "close_indicator_red_dim_visual_contract"
    if record is None:
        failures.append(f"missing_assertion_{assertion}")
        return False
    passed = True
    required = {
        "status": "ok",
        "proof_kind": "shared_view_contract_plus_loaded_snapshot",
        "shared_view_type": "EditorCloseIndicatorView",
        "video_close_control_identifier": "button.video.close",
        "subtitle_close_control_identifier": "button.subtitle_editor.close_subtitles",
        "red_dim_scope": "x_indicator_only",
    }
    for name, expected in required.items():
        actual = field(record, name)
        if actual != expected:
            failures.append(f"{assertion}_{name}_{actual}_expected_{expected}")
            passed = False
    boolean_fields = (
        "snapshot_covers_loaded_video_and_subtitle",
        "red_dim_inside_hit_target",
        "preserves_close_action",
        "preserves_z_index",
        "loaded_video_visible",
        "loaded_subtitle_visible",
    )
    for name in boolean_fields:
        if field(record, name) is not True:
            failures.append(f"{assertion}_{name}_not_true")
            passed = False
    numeric_required = {
        "red_dim_opacity": 0.50,
        "red_dim_diameter": 24.0,
        "hit_target_size": 34.0,
        "symbol_size": 13.0,
    }
    for name, expected in numeric_required.items():
        actual = numeric_float(record, name)
        if actual != expected:
            failures.append(f"{assertion}_{name}_{actual}_expected_{expected}")
            passed = False
    return passed


def main() -> int:
    parser = argparse.ArgumentParser(description="Analyze Taption beta device test proof logs.")
    parser.add_argument("--log", required=True, type=Path)
    parser.add_argument("--artifact-dir", type=Path)
    parser.add_argument(
        "--paired-artifact-dir",
        action="append",
        type=Path,
        default=[],
        help=(
            "additional lane artifact directory whose PNGs join the "
            "duplicate-content hash check (KPD-144 paired PASS/FAIL lanes); "
            "may repeat"
        ),
    )
    parser.add_argument(
        "--allow-duplicate-snapshots",
        action="store_true",
        help=(
            "report duplicate snapshot content hashes in the summary instead "
            "of hard-failing (escape hatch for plans that legitimately "
            "capture identical frames)"
        ),
    )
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
    parser.add_argument("--min-whisper-menu-recognition-progress-fraction", type=float, default=0.0)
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
    parser.add_argument("--require-whisper-background-lane-priority", action="store_true")
    parser.add_argument("--expected-whisper-background-task-priority")
    parser.add_argument("--require-stt-large-post-completion-playback", action="store_true")
    parser.add_argument("--require-whisper-model-lifecycle-post-relaunch", action="store_true")
    parser.add_argument(
        "--require-apple-recognition",
        action="store_true",
        help=(
            "gate the stt_apple_recognition lane: the Apple recognition "
            "workflow must complete ok, produce recognized subtitles, export "
            "the recognized-subtitles/ SRT, and emit engine=apple "
            "stt_window_accuracy_probe records. confidence_sample_count is "
            "REPORTED (0 records the honest 'Apple provided no confidence "
            "samples' fact for the owner and is not a failure). An honest "
            "skipped terminal (e.g. needs_ios26_speechanalyzer) exempts the "
            "gate."
        ),
    )
    parser.add_argument("--min-apple-recognized-subtitle-count", type=int, default=1)
    parser.add_argument(
        "--require-whisper-recognition",
        action="store_true",
        help=(
            "gate the stt_whisper_recognition lane, symmetric to "
            "--require-apple-recognition: the Whisper WHOLE-MEDIA recognition "
            "workflow must complete ok, produce recognized subtitles, export "
            "the recognized-subtitles/ SRT, and emit engine=whisper "
            "stt_window_accuracy_probe records. confidence_sample_count is "
            "REPORTED (0 records the honest 'Whisper provided no confidence "
            "samples' fact for the owner and is not a failure). An honest "
            "skipped terminal (e.g. needs_installed_whisper_model) exempts the "
            "gate. Cue COUNT/SHAPE is our shared packaging policy, not an "
            "engine-quality signal — only the exported SRT text is comparable "
            "across engines, and stt_installed_small_prewarm (which stops "
            "recognition on purpose) is not a valid Whisper comparison point."
        ),
    )
    parser.add_argument("--min-whisper-recognized-subtitle-count", type=int, default=1)
    parser.add_argument(
        "--require-requested-flag",
        action="append",
        default=[],
        metavar="AISS_NAME=VALUE",
        help=(
            "assert the app actually resolved this launch flag to this value, "
            "read from the run's beta_device_test_flag_snapshot. A mismatch "
            "(or a missing snapshot) is a PRECONDITION failure: the 664 opt-in "
            "A/B forwarded no flag at all, both arms ran with it off, and the "
            "run still reported a settle difference as if measured. May repeat."
        ),
    )
    parser.add_argument("--require-medium-manifest-download-rejection", action="store_true")
    parser.add_argument("--require-close-indicator-red-dim-visual-contract", action="store_true")
    parser.add_argument("--require-portrait-loaded-video-snapshot", action="store_true")
    parser.add_argument("--require-media-open-waveform-vad-auto-start", action="store_true")
    parser.add_argument("--require-portrait-media-open-waveform-vad-auto-start", action="store_true")
    parser.add_argument("--require-media-open-waveform-vad-idle", action="store_true")
    parser.add_argument("--require-portrait-media-open-waveform-vad-idle", action="store_true")
    parser.add_argument("--require-portrait-real-device-keyboard-flow", action="store_true")
    parser.add_argument("--require-portrait-touch-target-overlap-proof", action="store_true")
    parser.add_argument("--required-media-filename-prefix")
    parser.add_argument("--max-stt-large-playback-start-latency-ms", type=float)
    parser.add_argument("--max-stt-large-playback-heartbeat-p95-ms", type=float)
    parser.add_argument("--max-stt-large-playback-heartbeat-max-ms", type=float)
    parser.add_argument("--require-adaptive-resource-budget-stage")
    parser.add_argument("--require-adaptive-resource-forced-stage", action="store_true")
    parser.add_argument("--adaptive-aux-log", type=Path)
    parser.add_argument(
        "--console-log",
        type=Path,
        help=(
            "path to a device console/os_log capture (e.g. the "
            "console-stream.log a devicectl `--console` launch writes) taken "
            "during the exact interaction window. SwiftUI runtime warnings "
            "such as 'Modifying state during view update' never reach the "
            "app-container JSONL, so a gate that depends on their absence "
            "requires this file; omitting it reports "
            "console_capture_status=no_capture_path_provided, never a 0 count."
        ),
    )
    parser.add_argument(
        "--require-console-capture",
        action="store_true",
        help="hard-fail unless --console-log names a file with proof of an attached capture session",
    )
    parser.add_argument(
        "--max-console-swiftui-view-update-warning-count",
        type=int,
        help="hard-fail if the captured console shows more than this many SwiftUI view-update warning lines (requires a confirmed capture)",
    )
    args = parser.parse_args()

    records = list(iter_records(args.log))
    completed = [record for _, record in records if field(record, "event") == "beta_device_test_completed"]
    failed = [record for _, record in records if field(record, "event") == "beta_device_test_failed"]
    assertions = [record for _, record in records if field(record, "event") == "beta_device_test_assertion"]
    snapshots = [record for _, record in records if field(record, "event") == "beta_device_test_visual_snapshot"]
    adaptive_budget_records = [
        record for _, record in records
        if field(record, "event") == "adaptive_resource_budget_changed"
    ]
    # Governor events live in the app-wide automation log, not the beta proof
    # log (DEX-121). When an aux log is provided, take its
    # adaptive_resource_budget_changed rows filtered to the LATEST app session
    # (automation_session_id of the last app_launched row) so stale sessions
    # in the copied log cannot satisfy or poison the gate.
    aux_records: list[dict] = []
    aux_latest_session = None
    if args.adaptive_aux_log and args.adaptive_aux_log.exists():
        aux_records = [record for _, record in iter_records(args.adaptive_aux_log)]
        launch_sessions = [
            field(record, "automation_session_id")
            for record in aux_records
            if field(record, "event") == "app_launched"
            and field(record, "automation_session_id")
        ]
        aux_latest_session = launch_sessions[-1] if launch_sessions else None
        adaptive_budget_records += [
            record for record in aux_records
            if field(record, "event") == "adaptive_resource_budget_changed"
            and (
                aux_latest_session is None
                or field(record, "automation_session_id") == aux_latest_session
            )
        ]
    basic_video_loaded_snapshots = [
        record
        for record in snapshots
        if field(record, "label") == "basic_video_loaded"
    ]
    portrait_loaded_video_snapshots = [
        record
        for record in basic_video_loaded_snapshots
        if field(record, "status") == "ok"
        and field(record, "required_interface_orientation") == "portrait"
        and field(record, "required_interface_orientation_passed") is True
        and field(record, "interface_orientation") == "portrait"
        and field(record, "viewport_orientation") == "portrait"
    ]
    requested = [record for _, record in records if field(record, "event") == "beta_device_test_requested"]
    test_plan = str(field(requested[-1], "test_plan", "")) if requested else ""
    requested_media_filename = str(field(requested[-1], "media_filename", "")) if requested else ""
    waveform_auto_start_records = [
        record
        for _, record in records
        if field(record, "event") == "waveform_speech_region_auto_start_requested"
        and field(record, "status") == "starting_on_media_open"
    ]
    waveform_load_started_records = [
        record for _, record in records
        if field(record, "event") == "waveform_load_started"
    ]
    waveform_partial_loaded_records = [
        record for _, record in records
        if field(record, "event") == "waveform_partial_loaded"
    ]
    waveform_visible_partial_loaded_records = [
        record for record in waveform_partial_loaded_records
        if waveform_partial_record_applies_render(record)
    ]
    waveform_loaded_records = [
        record for _, record in records
        if field(record, "event") == "waveform_loaded"
        and field(record, "status") in ("ok", "empty")
    ]
    waveform_visible_or_final_loaded_records = (
        waveform_visible_partial_loaded_records + waveform_loaded_records
    )
    waveform_speech_region_load_started_records = [
        record for _, record in records
        if field(record, "event") == "waveform_speech_region_load_started"
    ]
    media_open_waveform_vad_assertions = [
        record for record in assertions
        if field(record, "assertion") == "media_open_waveform_vad_auto_start"
    ]
    media_open_waveform_vad_idle_assertions = [
        record for record in assertions
        if field(record, "assertion") == "media_open_waveform_vad_idle"
    ]
    media_open_waveform_vad_assertion_passed = any(
        field(record, "status") == "ok"
        and truthy(record, "vad_enabled")
        and truthy(record, "waveform_started_or_available")
        and truthy(record, "speech_region_started_or_available")
        for record in media_open_waveform_vad_assertions
    )
    media_open_waveform_event_proof_passed = (
        bool(waveform_auto_start_records)
        and bool(waveform_speech_region_load_started_records)
        and bool(waveform_load_started_records)
        and bool(waveform_visible_or_final_loaded_records)
    )
    media_open_waveform_vad_auto_start_passed = (
        media_open_waveform_event_proof_passed
        or media_open_waveform_vad_assertion_passed
    )
    media_open_waveform_vad_idle_assertion_passed = any(
        field(record, "status") == "ok"
        and truthy(record, "vad_enabled")
        and truthy(record, "waveform_started_or_available")
        and not truthy(record, "speech_region_started_or_available")
        and truthy(record, "speech_region_idle_on_media_open")
        and (numeric_float(record, "speech_region_range_count") or 0) == 0
        for record in media_open_waveform_vad_idle_assertions
    )
    media_open_waveform_vad_idle_event_proof_passed = (
        not waveform_auto_start_records
        and not waveform_speech_region_load_started_records
        and bool(waveform_load_started_records or waveform_partial_loaded_records or waveform_loaded_records)
    )
    media_open_waveform_vad_idle_passed = (
        media_open_waveform_vad_idle_event_proof_passed
        or media_open_waveform_vad_idle_assertion_passed
    )
    portrait_media_open_waveform_vad_auto_start_passed = (
        bool(portrait_loaded_video_snapshots)
        and media_open_waveform_vad_auto_start_passed
    )
    portrait_media_open_waveform_vad_idle_passed = (
        bool(portrait_loaded_video_snapshots)
        and media_open_waveform_vad_idle_passed
    )
    portrait_real_device_keyboard_snapshots = [
        record
        for record in snapshots
        if field(record, "label") == "real_device_09_edit_mode_subtitle_editor"
        and field(record, "status") == "ok"
        and field(record, "required_interface_orientation") == "portrait"
        and field(record, "required_interface_orientation_passed") is True
        and field(record, "interface_orientation") == "portrait"
        and field(record, "viewport_orientation") == "portrait"
    ]
    keyboard_focus_assertions = [
        record for record in assertions
        if field(record, "assertion") == "real_device_edit_mode_subtitle_editor_focus"
        and field(record, "status") == "ok"
        and field(record, "probe_surface") == "subtitleEditor"
    ]
    keyboard_playback_highlight_assertions = [
        record for record in assertions
        if field(record, "assertion") == "real_device_edit_mode_playback_highlight"
        and field(record, "status") == "ok"
        and field(record, "selected_subtitle_id") not in (None, "")
        and field(record, "selected_subtitle_id") == field(record, "active_subtitle_id")
    ]
    keyboard_hide_assertions = [
        record for record in assertions
        if field(record, "assertion") == "real_device_keyboard_hide_routes"
        and field(record, "status") == "ok"
        and field(record, "playback_continued_before_hide_model") is True
        and field(record, "normal_mode_after_stopped_hide_model") is True
    ]
    portrait_real_device_keyboard_flow_passed = (
        bool(portrait_real_device_keyboard_snapshots)
        and bool(keyboard_focus_assertions)
        and bool(keyboard_playback_highlight_assertions)
        and bool(keyboard_hide_assertions)
    )
    portrait_touch_target_snapshots = [
        record
        for record in snapshots
        if field(record, "label") == "real_device_14_layout_visual_probe"
        and field(record, "status") == "ok"
        and field(record, "required_interface_orientation") == "portrait"
        and field(record, "required_interface_orientation_passed") is True
        and field(record, "interface_orientation") == "portrait"
        and field(record, "viewport_orientation") == "portrait"
    ]
    portrait_touch_target_assertions = [
        record for record in assertions
        if field(record, "assertion") == "real_device_subtitle_editor_drag_and_resize_handle_visual_probe"
        and field(record, "status") == "ok"
        and numeric_float(record, "normal_l_handle_touch_target_width") is not None
        and (numeric_float(record, "normal_l_handle_touch_target_width") or 0) >= 44
        and (numeric_float(record, "normal_l_handle_touch_target_height") or 0) >= 44
        and (numeric_float(record, "editing_l_handle_touch_target_width") or 0) >= 96
        and (numeric_float(record, "editing_l_handle_touch_target_height") or 0) >= 96
        and (numeric_float(record, "l_handle_topmost_z_index") or 0) >= 10_000
        and field(record, "l_handle_hit_test_priority") == "frontmost_l_handle"
        and field(record, "l_handle_normal_visible_l_shape_covered") is True
        and field(record, "l_handle_editing_visible_l_shape_covered") is True
    ]
    portrait_touch_target_overlap_passed = (
        bool(portrait_touch_target_snapshots)
        and bool(portrait_touch_target_assertions)
    )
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
    whisper_background_lane_records = [
        record
        for _, record in records
        if field(record, "event") == "whisper_menu_recognition_background_lane_started"
    ]
    matching_whisper_background_lane_records = list(whisper_background_lane_records)
    if args.expected_whisper_menu_prepare_model_id:
        matching_whisper_background_lane_records = [
            record for record in matching_whisper_background_lane_records
            if field(record, "model_id") == args.expected_whisper_menu_prepare_model_id
        ]
    allowed_background_priorities = {
        "user_initiated_waiting",
        "utility_interactive",
        "utility_heavy_model",
    }
    matching_whisper_background_lane_priority_records = [
        record
        for record in matching_whisper_background_lane_records
        if field(record, "status") == "started"
        and field(record, "shared_clip_audio_cache_task_priority") in allowed_background_priorities
        and (
            not args.expected_whisper_background_task_priority
            or field(record, "shared_clip_audio_cache_task_priority")
            == args.expected_whisper_background_task_priority
        )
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
    # A project that is already open has the waveform speech ranges loaded (or a
    # load task in flight), so `prepareWhisperRecognitionVADWindowPlan` returns
    # from `waveform_loaded_ranges` / `waveform_existing_task` and never builds a
    # shared clip-audio cache. That path decodes NO extra audio at all, i.e. it
    # is strictly cheaper than the shared cache the gate was written for. Gating
    # only on `vad_uses_shared_clip_audio_cache` therefore failed structurally
    # for every warm-cache cycle. `speech_region_loader` stays excluded: it is
    # the cold path that extracts audio without sharing it.
    whisper_vad_waveform_reuse_records = [
        record
        for record in whisper_vad_runtime_complete_records
        if field(record, "vad_source") in WHISPER_VAD_WAVEFORM_REUSE_SOURCES
    ]
    whisper_vad_audio_reuse_records = (
        whisper_vad_shared_clip_audio_cache_records + whisper_vad_waveform_reuse_records
    )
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
    # A probe whose timeline had no recognized subtitles measured an EMPTY
    # document, so its heartbeat/latency numbers describe nothing the gate
    # cares about (664: p95 22.9 ms over 0 subtitles, reported as a pass).
    # Such records are excluded from the measured set and counted separately,
    # so the gate reports "not measured" instead of a false pass.
    precondition_unmet_stt_large_playback_records = [
        record
        for record in stt_large_playback_records
        if field(record, "heartbeat_precondition_met") is False
        or field(record, "status") == "precondition_unmet"
    ]
    measured_stt_large_playback_records = [
        record
        for record in stt_large_playback_records
        if field(record, "playback_active_after_start") is True
        and field(record, "heartbeat_precondition_met") is not False
        and field(record, "status") != "precondition_unmet"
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
    # 658: the heartbeat gate failed at p95 103.37 / max 178.55 ms with 730
    # subtitles while nothing inside the failing window was logged. These carry
    # the main-run-loop pass attribution so a repeat run names the owning scope
    # instead of leaving the stall unexplained.
    stt_large_playback_main_thread_busy_values = [
        value
        for record in measured_stt_large_playback_records
        for value in (numeric_float(record, "playback_main_thread_busy_max_ms"),)
        if value is not None
    ]
    stt_large_playback_main_thread_busy_max = (
        max(stt_large_playback_main_thread_busy_values)
        if stt_large_playback_main_thread_busy_values else None
    )
    stt_large_playback_main_thread_busy_attributions = sorted({
        str(field(record, "playback_main_thread_busy_attribution"))
        for record in measured_stt_large_playback_records
        if field(record, "playback_main_thread_busy_attribution") not in (None, "")
    })
    stt_large_playback_main_thread_unattributed_values = [
        value
        for record in measured_stt_large_playback_records
        for value in (numeric_float(record, "playback_main_thread_busy_unattributed_ms"),)
        if value is not None
    ]
    stt_large_playback_main_thread_unattributed_max = (
        max(stt_large_playback_main_thread_unattributed_values)
        if stt_large_playback_main_thread_unattributed_values else None
    )
    stt_large_playback_timeline_full_rebuild_values = [
        value
        for record in measured_stt_large_playback_records
        for value in (numeric_float(record, "playback_timeline_full_rebuild_count"),)
        if value is not None
    ]
    stt_large_playback_timeline_full_rebuild_max = (
        max(stt_large_playback_timeline_full_rebuild_values)
        if stt_large_playback_timeline_full_rebuild_values else None
    )
    stt_large_playback_residual_recognition_task_active_count = len([
        record
        for record in measured_stt_large_playback_records
        if field(record, "post_stt_residual_recognition_task_active") is True
    ])
    model_lifecycle_relaunch_completed = [
        record
        for _, record in records
        if field(record, "event") == "beta_device_test_stt_model_lifecycle_relaunch_completed"
    ]
    model_lifecycle_required_model_ids = {
        "small_multilingual",
        "medium_multilingual",
        "large_multilingual",
    }
    model_lifecycle_model_assertions = [
        record
        for record in assertions
        if str(field(record, "assertion", "")).startswith(
            "stt_model_lifecycle_post_relaunch_model_available_"
        )
    ]
    model_lifecycle_ok_model_ids = {
        str(field(record, "model_id"))
        for record in model_lifecycle_model_assertions
        if field(record, "status") == "ok"
        and field(record, "installed_after_hydrate") is True
        and field(record, "model_directory_complete") is True
        and field(record, "install_info_checksum_present") is True
        and field(record, "download_attempted_in_plan") is False
    }
    model_lifecycle_download_events = [
        record
        for _, record in records
        if field(record, "event") in {
            "whisper_menu_model_download_progress",
            "whisper_menu_model_download_completed",
            "whisper_menu_model_prepare_started",
        }
    ]
    medium_manifest_download_rejection_records = [
        record
        for record in assertions
        if field(record, "assertion")
        == "stt_installed_small_model_download_unavailable_medium_multilingual"
        and field(record, "status") == "ok"
        and field(record, "model_id") == "medium_multilingual"
        and field(record, "runtime_download_supported") is False
        and field(record, "model_gate_reason") == "medium_manifest_missing"
        and field(record, "manifest_gate_reason") == "medium_manifest_missing"
        and field(record, "phase") == "failed"
        and field(record, "download_task_present") is False
        and field(record, "status_detail") == "download_blocked_without_wait"
    ]
    def is_expected_medium_manifest_available_failure(record: dict[str, Any]) -> bool:
        return (
            args.require_medium_manifest_download_rejection
            and bool(medium_manifest_download_rejection_records)
            and field(record, "assertion") == "stt_installed_small_model_available"
            and field(record, "status") == "failed"
            and field(record, "model_id") == "medium_multilingual"
            and field(record, "runtime_download_supported") is False
            and field(record, "model_gate_reason") == "medium_manifest_missing"
            and field(record, "manifest_gate_reason") == "medium_manifest_missing"
            and field(record, "manifest_gate_blocks_current_operation") is True
            and field(record, "model_directory_complete") is False
        )

    def is_expected_medium_manifest_completion_failure(record: dict[str, Any]) -> bool:
        return (
            args.require_medium_manifest_download_rejection
            and bool(medium_manifest_download_rejection_records)
            and field(record, "status") == "failed"
            and field(record, "model_id") == "medium_multilingual"
            and numeric_int(record, "assertion_failure_count") == 1
        )

    # --- Apple real-recognition lane (stt_apple_recognition) evidence. ---
    # The lane's terminal row carries the recognized/probe/confidence facts;
    # probe records themselves live in the app-wide automation log and are
    # mirrored into the proof log by the runner. The aux automation log
    # (latest-session filtered) is accepted as an additional probe source so a
    # proof-log mirror regression cannot silently zero the count.
    apple_recognition_completed = [
        record
        for _, record in records
        if field(record, "event") == "beta_device_test_stt_apple_recognition_completed"
    ]
    apple_last_completed = apple_recognition_completed[-1] if apple_recognition_completed else None
    apple_probe_summary_records = [
        record
        for _, record in records
        if field(record, "event") == "stt_apple_probe_window_summary"
    ]
    apple_probe_engine_records = [
        record
        for _, record in records
        if field(record, "event") == "stt_window_accuracy_probe"
        and field(record, "engine") == "apple"
    ]
    aux_apple_probe_records = [
        record
        for record in aux_records
        if field(record, "event") == "stt_window_accuracy_probe"
        and field(record, "engine") == "apple"
        and (
            aux_latest_session is None
            or field(record, "automation_session_id") == aux_latest_session
        )
    ]
    apple_probe_summary_counts = [
        value
        for record in apple_probe_summary_records
        for value in (numeric_int(record, "apple_probe_record_count"),)
        if value is not None
    ]
    apple_probe_record_count = max(
        [
            max(apple_probe_summary_counts) if apple_probe_summary_counts else 0,
            len(apple_probe_engine_records),
            len(aux_apple_probe_records),
        ]
    )
    apple_confidence_candidates = [
        value
        for record in apple_probe_summary_records
        for value in (numeric_int(record, "confidence_sample_count_max"),)
        if value is not None
    ] + [
        value
        for record in apple_probe_engine_records + aux_apple_probe_records
        for value in (numeric_int(record, "confidence_sample_count"),)
        if value is not None
    ]
    if apple_last_completed is not None:
        terminal_confidence = numeric_int(apple_last_completed, "confidence_sample_count_max")
        if terminal_confidence is not None:
            apple_confidence_candidates.append(terminal_confidence)
    apple_confidence_sample_count_max = (
        max(apple_confidence_candidates) if apple_confidence_candidates else None
    )
    apple_confidence_provided = (
        apple_confidence_sample_count_max > 0
        if apple_confidence_sample_count_max is not None
        else None
    )
    # Owner-judgment fact, not a gate: 0 means Apple returned no
    # per-cue confidence despite the 658 `.transcriptionConfidence` request.
    if apple_confidence_provided is True:
        apple_confidence_note = "confidence_samples_present"
    elif apple_confidence_provided is False:
        apple_confidence_note = "apple_reported_no_confidence_samples"
    else:
        apple_confidence_note = ""
    apple_recognized_subtitle_count = (
        numeric_int(apple_last_completed, "recognized_subtitle_count")
        if apple_last_completed is not None
        else None
    )
    apple_source_subtitle_count = (
        numeric_int(apple_last_completed, "apple_source_subtitle_count")
        if apple_last_completed is not None
        else None
    )
    apple_recognized_srt_ok_records = [
        record
        for _, record in records
        if field(record, "event") == "beta_device_test_recognized_subtitles_exported"
        and field(record, "recognition_engine") == "apple"
        and field(record, "status") == "ok"
        and (numeric_int(record, "subtitle_count") or 0) > 0
        and field(record, "filename") not in (None, "")
    ]
    apple_recognized_srt_filename = (
        str(field(apple_recognized_srt_ok_records[-1], "filename"))
        if apple_recognized_srt_ok_records
        else ""
    )

    # --- Whisper WHOLE-MEDIA recognition lane (stt_whisper_recognition). ---
    # Deliberately symmetric to the Apple block above: same derivation, same
    # suffixes, only the engine prefix swapped, so the owner's Whisper-vs-Apple
    # contrast table can join the two lanes field for field. No Apple field is
    # renamed or reused.
    #
    # NOTE FOR WHOEVER READS THESE NUMBERS: cue COUNT and cue SHAPE are governed
    # by our shared packaging policy (WhisperSubtitlePackagingProfile
    # .genericInitial), which is applied identically to both engines, so they are
    # NOT an engine-quality signal. The comparable artifact is the recognized SRT
    # text at `*_recognized_srt_filename`. Also do not contrast this lane against
    # `stt_installed_small_prewarm`: that plan stops recognition on purpose after
    # its live snapshot (666: decoded_cue_count 2, no_attrition) and is not a
    # whole-media run.
    whisper_recognition_completed = [
        record
        for _, record in records
        if field(record, "event") == "beta_device_test_stt_whisper_recognition_completed"
    ]
    whisper_last_completed = (
        whisper_recognition_completed[-1] if whisper_recognition_completed else None
    )
    whisper_probe_summary_records = [
        record
        for _, record in records
        if field(record, "event") == "stt_whisper_probe_window_summary"
    ]
    whisper_probe_engine_records = [
        record
        for _, record in records
        if field(record, "event") == "stt_window_accuracy_probe"
        and field(record, "engine") == "whisper"
    ]
    aux_whisper_probe_records = [
        record
        for record in aux_records
        if field(record, "event") == "stt_window_accuracy_probe"
        and field(record, "engine") == "whisper"
        and (
            aux_latest_session is None
            or field(record, "automation_session_id") == aux_latest_session
        )
    ]
    whisper_probe_summary_counts = [
        value
        for record in whisper_probe_summary_records
        for value in (numeric_int(record, "whisper_probe_record_count"),)
        if value is not None
    ]
    whisper_probe_record_count = max(
        [
            max(whisper_probe_summary_counts) if whisper_probe_summary_counts else 0,
            len(whisper_probe_engine_records),
            len(aux_whisper_probe_records),
        ]
    )
    whisper_confidence_candidates = [
        value
        for record in whisper_probe_summary_records
        for value in (numeric_int(record, "confidence_sample_count_max"),)
        if value is not None
    ] + [
        value
        for record in whisper_probe_engine_records + aux_whisper_probe_records
        for value in (numeric_int(record, "confidence_sample_count"),)
        if value is not None
    ]
    if whisper_last_completed is not None:
        whisper_terminal_confidence = numeric_int(
            whisper_last_completed, "confidence_sample_count_max"
        )
        if whisper_terminal_confidence is not None:
            whisper_confidence_candidates.append(whisper_terminal_confidence)
    whisper_confidence_sample_count_max = (
        max(whisper_confidence_candidates) if whisper_confidence_candidates else None
    )
    whisper_recognition_confidence_provided = (
        whisper_confidence_sample_count_max > 0
        if whisper_confidence_sample_count_max is not None
        else None
    )
    # Owner-judgment fact, not a gate — the Apple lane's confidence_note contract.
    if whisper_recognition_confidence_provided is True:
        whisper_confidence_note = "confidence_samples_present"
    elif whisper_recognition_confidence_provided is False:
        whisper_confidence_note = "whisper_reported_no_confidence_samples"
    else:
        whisper_confidence_note = ""
    whisper_mean_confidence_candidates = [
        value
        for record in whisper_probe_summary_records
        for value in (numeric_float(record, "mean_confidence_max"),)
        if value is not None
    ] + [
        value
        for record in whisper_probe_engine_records + aux_whisper_probe_records
        for value in (numeric_float(record, "mean_confidence"),)
        if value is not None
    ]
    whisper_mean_confidence_max = (
        max(whisper_mean_confidence_candidates)
        if whisper_mean_confidence_candidates
        else None
    )
    whisper_recognized_subtitle_count = (
        numeric_int(whisper_last_completed, "recognized_subtitle_count")
        if whisper_last_completed is not None
        else None
    )
    whisper_source_subtitle_count = (
        numeric_int(whisper_last_completed, "whisper_source_subtitle_count")
        if whisper_last_completed is not None
        else None
    )
    whisper_recognized_srt_ok_records = [
        record
        for _, record in records
        if field(record, "event") == "beta_device_test_recognized_subtitles_exported"
        and field(record, "recognition_engine") == "whisper"
        and field(record, "status") == "ok"
        and (numeric_int(record, "subtitle_count") or 0) > 0
        and field(record, "filename") not in (None, "")
    ]
    whisper_recognized_srt_filename = (
        str(field(whisper_recognized_srt_ok_records[-1], "filename"))
        if whisper_recognized_srt_ok_records
        else ""
    )

    # --- Launch-flag delivery (664 invalid-A/B guard). ---
    flag_snapshots = [
        record
        for _, record in records
        if field(record, "event") == "beta_device_test_flag_snapshot"
    ]
    flag_snapshot = flag_snapshots[-1] if flag_snapshots else None
    flag_mismatch_count = (
        numeric_int(flag_snapshot, "flag_mismatch_count") if flag_snapshot else None
    )
    flag_mismatches = (
        str(field(flag_snapshot, "flag_mismatches", "")) if flag_snapshot else ""
    )
    forwarded_flag_names = (
        str(field(flag_snapshot, "forwarded_aiss_flag_names", "")) if flag_snapshot else ""
    )

    def requested_flag_effective(name: str):
        if flag_snapshot is None:
            return None
        return field(flag_snapshot, f"flag_{name.lower()}_effective")

    requested_flag_checks: list[dict[str, Any]] = []
    for spec in args.require_requested_flag:
        name, _, expected_raw = spec.partition("=")
        name = name.strip()
        expected = expected_raw.strip().lower() in {"1", "true", "yes", "on"}
        actual = requested_flag_effective(name)
        requested_flag_checks.append(
            {
                "flag": name,
                "expected": expected,
                "effective": actual,
                "matched": actual is expected,
            }
        )

    failures: list[str] = []
    # DEX-190/owner "실제 샘플 영상 번들": a terminal completed row with
    # status "skipped" is an INTENTIONAL, honestly-recorded skip (e.g. an AV1
    # plan when no real AV1 asset is bundled — `needs_bundled_av1_asset`). It is
    # not a defect, so it must not fail the verdict, and the plan's own
    # pre-skip assertion/failed rows for the same run are not counted against it.
    # Every other non-"ok" terminal status still fails closed.
    is_intentional_skip = bool(completed) and field(completed[-1], "status") == "skipped"
    if not completed:
        failures.append("missing_completed_event")
    elif field(completed[-1], "status") not in ("ok", "skipped") and not is_expected_medium_manifest_completion_failure(completed[-1]):
        failures.append(f"completed_status_{field(completed[-1], 'status', 'missing')}")

    if completed and field(completed[-1], "workflow") == "burned_subtitle_export":
        encoded_export = completed[-1]
        hardware_unavailable_expected = bool(
            field(encoded_export, "hardware_unavailable_expected", False)
        )
        if hardware_unavailable_expected:
            if not field(encoded_export, "hardware_unavailable_failed_closed", False):
                failures.append("encoded_video_hardware_unavailable_not_failed_closed")
            if not field(encoded_export, "hardware_unavailable_notice_visible", False):
                failures.append("encoded_video_hardware_unavailable_notice_missing")
        else:
            export_mode = str(field(encoded_export, "export_mode", ""))
            expected_codec = str(field(encoded_export, "expected_codec", ""))
            output_codec = str(field(encoded_export, "output_codec_fourcc", ""))
            if export_mode == "alpha":
                codec_matches = output_codec in {"hvc1", "hev1"}
            elif expected_codec == "h264":
                codec_matches = output_codec in {"avc1", "avc3"}
            elif expected_codec == "hevc":
                codec_matches = output_codec in {"hvc1", "hev1"}
            else:
                codec_matches = output_codec in {"avc1", "avc3", "hvc1", "hev1"}
            if not codec_matches:
                failures.append(
                    f"encoded_video_codec_mismatch:{expected_codec}:{output_codec}"
                )

            source_audio_count = int(
                field(encoded_export, "source_audio_track_count", 0) or 0
            )
            source_audio_codec = str(
                field(encoded_export, "source_audio_codec_fourcc", "")
            )
            output_audio_count = int(
                field(encoded_export, "output_audio_track_count", 0) or 0
            )
            output_audio_codec = str(
                field(encoded_export, "output_audio_codec_fourcc", "")
            )
            audio_mode = str(field(encoded_export, "audio_mode", ""))
            if source_audio_count <= 0 or not source_audio_codec:
                failures.append("encoded_video_source_audio_missing")
            if not field(encoded_export, "audio_contract_preserved", False):
                failures.append("encoded_video_audio_contract_failed")
            if export_mode == "alpha":
                if output_audio_count != 0:
                    failures.append("encoded_video_alpha_audio_track_present")
            elif audio_mode == "edited_aac":
                if output_audio_count <= 0 or output_audio_codec not in {
                    "aac ", "aach", "aacl", "aacp"
                }:
                    failures.append("encoded_video_aac_contract_failed")
            elif audio_mode == "passthrough" and not field(
                encoded_export, "audio_passthrough_format_matches", False
            ):
                failures.append("encoded_video_passthrough_format_mismatch")

            if export_mode == "alpha":
                alpha_probe_count = int(
                    field(encoded_export, "alpha_frame_probe_count", 0) or 0
                )
                alpha_pass_count = int(
                    field(encoded_export, "alpha_frame_pass_count", 0) or 0
                )
                alpha_sample_count = int(
                    field(encoded_export, "alpha_sample_count", 0) or 0
                )
                alpha_sample_pass_count = int(
                    field(encoded_export, "alpha_sample_pass_count", 0) or 0
                )
                if (
                    not field(encoded_export, "alpha_channel_preserved", False)
                    or alpha_probe_count != 3
                    or alpha_pass_count != 3
                    or alpha_sample_count != 9
                    or alpha_sample_pass_count != 9
                ):
                    failures.append("encoded_video_alpha_multiframe_contract_failed")
            if not field(encoded_export, "cancellation_clean", False):
                failures.append("encoded_video_cancellation_cleanup_failed")

    if failed and not is_intentional_skip:
        failures.append(f"failed_event_count_{len(failed)}")

    assertion_failures = [
        record for record in assertions
        if field(record, "status") != "ok"
        and not is_expected_medium_manifest_available_failure(record)
    ]
    if assertion_failures and not is_intentional_skip:
        failures.append(f"assertion_failure_count_{len(assertion_failures)}")
    background_cut_detection_assertions = [
        record
        for record in assertions
        if field(record, "assertion") == "background_cut_detection"
    ]
    background_cut_detection_sample_count_failures = [
        record
        for record in background_cut_detection_assertions
        if field(record, "failure_reason") == "sample_count_missing"
    ]
    background_cut_detection_app_logic_failures = [
        record
        for record in background_cut_detection_assertions
        if field(record, "failure_category") == "app_logic"
    ]

    workflow_failures = [
        record for record in workflow_completed
        if field(record, "status") != "ok"
        and not is_expected_medium_manifest_completion_failure(record)
    ]
    if workflow_failures and not is_intentional_skip:
        failures.append(f"workflow_failure_count_{len(workflow_failures)}")

    # DEX-177: `skipped_console_surface` is an honest, narrowly-scoped skip that
    # an editor-state snapshot records when the editor is not the front surface
    # (e.g. the Test Console sheet covers it during a console autorun). No PNG is
    # written for a skip, so it cannot enter the duplicate-content gate below and
    # it is not an evidence-pipeline defect. Every other non-`ok` status still
    # fails closed.
    snapshot_failures = [
        record for record in snapshots
        if field(record, "status") not in ("ok", "skipped_console_surface")
    ]
    if snapshot_failures:
        failures.append(f"visual_snapshot_failure_count_{len(snapshot_failures)}")

    # KPD-144 snapshot artifact integrity. These failures are objective
    # evidence-pipeline defects (copy races, stale/duplicated artifacts), so
    # they hard-fail the analyzer even without --require-ok: a judgment made
    # on missing or duplicated evidence cannot be trusted either way.
    snapshot_integrity_failures: list[str] = []
    missing_snapshot_files = []
    for record in snapshots:
        filename = str(field(record, "filename", ""))
        if field(record, "status") == "ok" and args.artifact_dir and not find_artifact(args.artifact_dir, filename):
            missing_snapshot_files.append(filename)
    if missing_snapshot_files:
        snapshot_integrity_failures.append(f"missing_snapshot_files_{len(missing_snapshot_files)}")
    # Duplicate-content detection: hash every snapshot PNG referenced by this
    # run's proof log, plus every PNG in any paired lane directory. Two
    # distinct files with the same md5 mean duplicated evidence — a FAIL
    # screenshot byte-identical to a PASS baseline (the KPD-144 incident) or
    # a copy race that judged one frame twice.
    snapshot_hash_by_path: dict[str, str] = {}
    for record in snapshots:
        filename = str(field(record, "filename", ""))
        artifact = find_artifact(args.artifact_dir, filename)
        if artifact is None or not artifact.is_file():
            continue
        path_key = str(artifact.resolve())
        if path_key not in snapshot_hash_by_path:
            snapshot_hash_by_path[path_key] = hashlib.md5(artifact.read_bytes()).hexdigest()
    for lane_dir in args.paired_artifact_dir:
        if not lane_dir.is_dir():
            snapshot_integrity_failures.append(f"missing_paired_artifact_dir_{lane_dir}")
            continue
        for artifact in sorted(lane_dir.rglob("*.png")):
            if not artifact.is_file():
                continue
            path_key = str(artifact.resolve())
            if path_key not in snapshot_hash_by_path:
                snapshot_hash_by_path[path_key] = hashlib.md5(artifact.read_bytes()).hexdigest()
    paths_by_content_hash: dict[str, list[str]] = {}
    for path_key, content_hash in snapshot_hash_by_path.items():
        paths_by_content_hash.setdefault(content_hash, []).append(path_key)
    duplicate_snapshot_content_groups = [
        {"md5": content_hash, "files": sorted(paths)}
        for content_hash, paths in sorted(paths_by_content_hash.items())
        if len(paths) > 1
    ]
    if duplicate_snapshot_content_groups and not args.allow_duplicate_snapshots:
        snapshot_integrity_failures.append(
            f"duplicate_snapshot_content_group_count_{len(duplicate_snapshot_content_groups)}"
        )
    failures.extend(snapshot_integrity_failures)
    if args.require_portrait_loaded_video_snapshot and not portrait_loaded_video_snapshots:
        failures.append("missing_portrait_basic_video_loaded_snapshot")
    # Adaptive-resource governor stage gate (DEX-112 forced-stage device runs):
    # the run must show the requested memory stage with the policy-contract
    # shedding level, and --require-adaptive-resource-forced-stage additionally
    # proves the runner override actually reached the app.
    adaptive_stage_records = []
    if args.require_adaptive_resource_budget_stage:
        stage = str(args.require_adaptive_resource_budget_stage)
        expected_shedding = {"normal": 0, "warning": 1, "critical": 2}.get(stage)
        adaptive_stage_records = [
            record for record in adaptive_budget_records
            if field(record, "memory_pressure_stage") == stage
        ]
        if not adaptive_stage_records:
            failures.append(f"missing_adaptive_resource_budget_stage_{stage}")
        else:
            if expected_shedding is not None and not any(
                field(record, "cache_shedding_level") == expected_shedding
                for record in adaptive_stage_records
            ):
                failures.append(
                    f"adaptive_resource_budget_stage_{stage}_shedding_mismatch_expected_{expected_shedding}"
                )
            if args.require_adaptive_resource_forced_stage and not any(
                field(record, "forced_stage") is True
                for record in adaptive_stage_records
            ):
                failures.append(f"adaptive_resource_budget_stage_{stage}_not_forced")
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
        elif not whisper_vad_audio_reuse_records:
            failures.append("missing_whisper_vad_shared_clip_audio_cache_record")
    if args.require_whisper_resource_governor_throttle and not whisper_resource_governor_throttle_records:
        failures.append("missing_whisper_resource_governor_throttle_record")
    if args.require_whisper_background_lane_priority and not matching_whisper_background_lane_priority_records:
        failures.append("missing_whisper_background_lane_priority_record")
    if args.require_stt_large_post_completion_playback and not measured_stt_large_playback_records:
        failures.append("missing_stt_large_post_completion_playback")
    if args.require_stt_large_post_completion_playback and not stt_playback_subtitle_follow_records:
        failures.append("missing_stt_playback_subtitle_editor_follow_record")
    if args.require_whisper_model_lifecycle_post_relaunch:
        if not model_lifecycle_relaunch_completed:
            failures.append("missing_stt_model_lifecycle_relaunch_completed")
        elif field(model_lifecycle_relaunch_completed[-1], "post_relaunch_all_models_available") is not True:
            failures.append("stt_model_lifecycle_post_relaunch_models_not_all_available")
        missing_model_ids = sorted(model_lifecycle_required_model_ids - model_lifecycle_ok_model_ids)
        if missing_model_ids:
            failures.append(
                "stt_model_lifecycle_post_relaunch_missing_models_"
                + ",".join(missing_model_ids)
            )
        if model_lifecycle_download_events:
            failures.append(
                f"stt_model_lifecycle_post_relaunch_download_event_count_{len(model_lifecycle_download_events)}"
            )
    # A flag the app resolved differently from the request invalidates whatever
    # the lane measured, so it fails closed even when the lane's own assertions
    # all passed. This is not exempted by an intentional skip: a run that could
    # not receive its inputs is precondition-unmet, full stop.
    if flag_mismatch_count is not None and flag_mismatch_count > 0:
        failures.append(f"requested_flag_did_not_reach_app_{flag_mismatches}")
    for check in requested_flag_checks:
        if check["effective"] is None:
            failures.append(f"missing_flag_snapshot_for_{check['flag']}")
        elif not check["matched"]:
            failures.append(
                f"requested_flag_mismatch_{check['flag']}_"
                f"expected_{check['expected']}_effective_{check['effective']}"
            )
    if args.require_medium_manifest_download_rejection and not medium_manifest_download_rejection_records:
        failures.append("missing_medium_manifest_download_rejection")
    # Apple real-recognition gates. An honest owner-free skipped terminal
    # (needs_ios26_speechanalyzer / needs_speech_recognition_permission /
    # needs_apple_speech_language_asset / needs_bundled_speech_sample) exempts
    # them, mirroring how `is_intentional_skip` exempts the pre-skip
    # assertion/workflow failures: the precondition cannot be cleared
    # owner-free, and the skip itself stays visible in the summary.
    if args.require_apple_recognition and not is_intentional_skip:
        if apple_last_completed is None:
            failures.append("missing_stt_apple_recognition_completed")
        elif field(apple_last_completed, "status") != "ok":
            failures.append(
                f"stt_apple_recognition_completed_status_{field(apple_last_completed, 'status', 'missing')}"
            )
        if (apple_recognized_subtitle_count or 0) < args.min_apple_recognized_subtitle_count:
            failures.append(
                "apple_recognized_subtitle_count_below_min_"
                f"{apple_recognized_subtitle_count}_min_{args.min_apple_recognized_subtitle_count}"
            )
        if apple_probe_record_count <= 0:
            failures.append("missing_apple_probe_engine_records")
        if not apple_recognized_srt_ok_records:
            failures.append("missing_apple_recognized_srt_record")
        elif args.artifact_dir and not find_artifact(
            args.artifact_dir, apple_recognized_srt_filename
        ):
            failures.append("missing_apple_recognized_srt_artifact")
    # Whisper whole-media recognition gates — the same five checks as the Apple
    # block above, engine prefix swapped. An honest owner-free skipped terminal
    # (needs_installed_whisper_model / needs_decodable_media /
    # needs_bundled_speech_sample) exempts them, so a missing model never becomes
    # a forced PASS or a false red.
    if args.require_whisper_recognition and not is_intentional_skip:
        if whisper_last_completed is None:
            failures.append("missing_stt_whisper_recognition_completed")
        elif field(whisper_last_completed, "status") != "ok":
            failures.append(
                "stt_whisper_recognition_completed_status_"
                f"{field(whisper_last_completed, 'status', 'missing')}"
            )
        if (whisper_recognized_subtitle_count or 0) < args.min_whisper_recognized_subtitle_count:
            failures.append(
                "whisper_recognized_subtitle_count_below_min_"
                f"{whisper_recognized_subtitle_count}_min_{args.min_whisper_recognized_subtitle_count}"
            )
        if whisper_probe_record_count <= 0:
            failures.append("missing_whisper_probe_engine_records")
        if not whisper_recognized_srt_ok_records:
            failures.append("missing_whisper_recognized_srt_record")
        elif args.artifact_dir and not find_artifact(
            args.artifact_dir, whisper_recognized_srt_filename
        ):
            failures.append("missing_whisper_recognized_srt_artifact")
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

    close_indicator_visual_contract_record = first_assertion(
        assertions,
        "close_indicator_red_dim_visual_contract",
    )
    close_indicator_visual_contract_failures_before = len(failures)
    if args.require_close_indicator_red_dim_visual_contract:
        validate_close_indicator_visual_contract(
            close_indicator_visual_contract_record,
            failures,
        )
        if args.require_portrait_loaded_video_snapshot:
            if close_indicator_visual_contract_record is None:
                failures.append("missing_portrait_close_indicator_visual_contract")
            elif not (
                field(close_indicator_visual_contract_record, "required_interface_orientation") == "portrait"
                and field(close_indicator_visual_contract_record, "required_interface_orientation_passed") is True
                and field(close_indicator_visual_contract_record, "interface_orientation") == "portrait"
                and field(close_indicator_visual_contract_record, "viewport_orientation") == "portrait"
            ):
                failures.append("close_indicator_visual_contract_not_portrait")
    close_indicator_visual_contract_passed = (
        len(failures) == close_indicator_visual_contract_failures_before
    )

    if args.require_media_open_waveform_vad_auto_start:
        if not media_open_waveform_event_proof_passed and not media_open_waveform_vad_assertion_passed:
            if not waveform_auto_start_records:
                failures.append("missing_waveform_speech_region_auto_start_requested")
            if not waveform_speech_region_load_started_records:
                failures.append("missing_waveform_speech_region_load_started")
            if not waveform_load_started_records:
                failures.append("missing_waveform_load_started")
            if not waveform_visible_or_final_loaded_records:
                failures.append("missing_waveform_visible_or_final_loaded")
            if not media_open_waveform_vad_assertions:
                failures.append("missing_assertion_media_open_waveform_vad_auto_start")
            else:
                failures.append("media_open_waveform_vad_auto_start_assertion_failed")
    if (
        args.require_portrait_media_open_waveform_vad_auto_start
        and not portrait_media_open_waveform_vad_auto_start_passed
    ):
        if not portrait_loaded_video_snapshots:
            failures.append("missing_portrait_basic_video_loaded_snapshot_for_waveform_vad")
        if not media_open_waveform_vad_auto_start_passed:
            failures.append("missing_portrait_media_open_waveform_vad_auto_start")
    if args.require_media_open_waveform_vad_idle:
        if not media_open_waveform_vad_idle_passed:
            if waveform_auto_start_records:
                failures.append("unexpected_waveform_speech_region_auto_start_requested")
            if waveform_speech_region_load_started_records:
                failures.append("unexpected_waveform_speech_region_load_started")
            if not waveform_load_started_records and not waveform_partial_loaded_records and not waveform_loaded_records:
                failures.append("missing_waveform_load_started")
            if not media_open_waveform_vad_idle_assertions:
                failures.append("missing_assertion_media_open_waveform_vad_idle")
            else:
                failures.append("media_open_waveform_vad_idle_assertion_failed")
    if (
        args.require_portrait_media_open_waveform_vad_idle
        and not portrait_media_open_waveform_vad_idle_passed
    ):
        if not portrait_loaded_video_snapshots:
            failures.append("missing_portrait_basic_video_loaded_snapshot_for_waveform_vad_idle")
        if not media_open_waveform_vad_idle_passed:
            failures.append("missing_portrait_media_open_waveform_vad_idle")
    if args.require_portrait_real_device_keyboard_flow and not portrait_real_device_keyboard_flow_passed:
        if not portrait_real_device_keyboard_snapshots:
            failures.append("missing_portrait_real_device_keyboard_snapshot")
        if not keyboard_focus_assertions:
            failures.append("missing_portrait_real_device_edit_focus")
        if not keyboard_playback_highlight_assertions:
            failures.append("missing_portrait_real_device_playback_highlight")
        if not keyboard_hide_assertions:
            failures.append("missing_portrait_real_device_keyboard_hide_routes")
    if args.require_portrait_touch_target_overlap_proof and not portrait_touch_target_overlap_passed:
        if not portrait_touch_target_snapshots:
            failures.append("missing_portrait_touch_target_visual_probe")
        if not portrait_touch_target_assertions:
            failures.append("missing_portrait_touch_target_overlap_assertion")

    console_capture = analyze_console_capture(args.console_log)
    if args.require_console_capture and console_capture["console_capture_status"] != "captured":
        failures.append(
            "console_capture_not_confirmed:" + console_capture["console_capture_status"]
        )
    if (
        args.max_console_swiftui_view_update_warning_count is not None
        and console_capture["console_swiftui_view_update_warning_count"] is not None
        and console_capture["console_swiftui_view_update_warning_count"]
        > args.max_console_swiftui_view_update_warning_count
    ):
        failures.append(
            "console_swiftui_view_update_warning_count_exceeded:"
            f"{console_capture['console_swiftui_view_update_warning_count']}"
            f">{args.max_console_swiftui_view_update_warning_count}"
        )

    summary = {
        "log": str(args.log),
        "artifact_dir": str(args.artifact_dir) if args.artifact_dir else "",
        "test_plan": test_plan,
        "media_filename": requested_media_filename,
        "required_media_filename_prefix": args.required_media_filename_prefix or "",
        "record_count": len(records),
        "adaptive_resource_budget_event_count": len(adaptive_budget_records),
        "adaptive_resource_budget_stage_match_count": len(adaptive_stage_records),
        "adaptive_resource_budget_required_stage": args.require_adaptive_resource_budget_stage or "",
        "completed_count": len(completed),
        "completed_status": field(completed[-1], "status") if completed else "",
        "encoded_video_export_mode": field(completed[-1], "export_mode", "") if completed else "",
        "encoded_video_audio_mode": field(completed[-1], "audio_mode", "") if completed else "",
        "encoded_video_expected_codec": field(completed[-1], "expected_codec", "") if completed else "",
        "encoded_video_output_codec_fourcc": field(completed[-1], "output_codec_fourcc", "") if completed else "",
        "encoded_video_source_audio_codec_fourcc": field(completed[-1], "source_audio_codec_fourcc", "") if completed else "",
        "encoded_video_output_audio_codec_fourcc": field(completed[-1], "output_audio_codec_fourcc", "") if completed else "",
        "encoded_video_alpha_channel_preserved": field(completed[-1], "alpha_channel_preserved") if completed else None,
        "encoded_video_alpha_frame_probe_count": field(completed[-1], "alpha_frame_probe_count") if completed else None,
        "encoded_video_alpha_frame_pass_count": field(completed[-1], "alpha_frame_pass_count") if completed else None,
        "encoded_video_alpha_sample_count": field(completed[-1], "alpha_sample_count") if completed else None,
        "encoded_video_alpha_sample_pass_count": field(completed[-1], "alpha_sample_pass_count") if completed else None,
        "encoded_video_cancellation_clean": field(completed[-1], "cancellation_clean") if completed else None,
        "workflow_completed_count": len(workflow_completed),
        "workflow_failure_count": len(workflow_failures),
        "failed_event_count": len(failed),
        "assertion_count": len(assertions),
        "assertion_failure_count": len(assertion_failures),
        "background_cut_detection_assertion_count": len(background_cut_detection_assertions),
        "background_cut_detection_sample_count_failure_count": len(
            background_cut_detection_sample_count_failures
        ),
        "background_cut_detection_app_logic_failure_count": len(
            background_cut_detection_app_logic_failures
        ),
        "subtitle_count_max": subtitle_count_max,
        "visual_snapshot_count": len(snapshots),
        "visual_snapshot_failure_count": len(snapshot_failures),
        "basic_video_loaded_snapshot_count": len(basic_video_loaded_snapshots),
        "portrait_loaded_video_snapshot_count": len(portrait_loaded_video_snapshots),
        "portrait_loaded_video_snapshot_required": args.require_portrait_loaded_video_snapshot,
        "missing_snapshot_files": missing_snapshot_files,
        "paired_artifact_dirs": [str(path) for path in args.paired_artifact_dir],
        "snapshot_artifact_hash_count": len(snapshot_hash_by_path),
        "duplicate_snapshot_content_group_count": len(duplicate_snapshot_content_groups),
        "duplicate_snapshot_content_groups": duplicate_snapshot_content_groups,
        "duplicate_snapshots_allowed": args.allow_duplicate_snapshots,
        "snapshot_integrity_failures": snapshot_integrity_failures,
        "waveform_speech_region_auto_start_requested_count": len(waveform_auto_start_records),
        "waveform_speech_region_load_started_count": len(waveform_speech_region_load_started_records),
        "waveform_load_started_count": len(waveform_load_started_records),
        "waveform_partial_loaded_count": len(waveform_partial_loaded_records),
        "waveform_visible_partial_loaded_count": len(waveform_visible_partial_loaded_records),
        "waveform_loaded_count": len(waveform_loaded_records),
        "media_open_waveform_vad_auto_start_assertion_count": len(media_open_waveform_vad_assertions),
        "media_open_waveform_vad_auto_start_assertion_passed": media_open_waveform_vad_assertion_passed,
        "media_open_waveform_vad_auto_start_required": args.require_media_open_waveform_vad_auto_start,
        "media_open_waveform_vad_idle_assertion_count": len(media_open_waveform_vad_idle_assertions),
        "media_open_waveform_vad_idle_assertion_passed": media_open_waveform_vad_idle_assertion_passed,
        "media_open_waveform_vad_idle_required": args.require_media_open_waveform_vad_idle,
        "media_open_waveform_vad_idle_passed": media_open_waveform_vad_idle_passed,
        "portrait_media_open_waveform_vad_auto_start_required": (
            args.require_portrait_media_open_waveform_vad_auto_start
        ),
        "portrait_media_open_waveform_vad_auto_start_passed": (
            portrait_media_open_waveform_vad_auto_start_passed
        ),
        "portrait_media_open_waveform_vad_idle_required": (
            args.require_portrait_media_open_waveform_vad_idle
        ),
        "portrait_media_open_waveform_vad_idle_passed": (
            portrait_media_open_waveform_vad_idle_passed
        ),
        "portrait_real_device_keyboard_flow_required": args.require_portrait_real_device_keyboard_flow,
        "portrait_real_device_keyboard_flow_passed": portrait_real_device_keyboard_flow_passed,
        "portrait_real_device_keyboard_snapshot_count": len(portrait_real_device_keyboard_snapshots),
        "portrait_real_device_keyboard_focus_count": len(keyboard_focus_assertions),
        "portrait_real_device_playback_highlight_count": len(keyboard_playback_highlight_assertions),
        "portrait_real_device_keyboard_hide_count": len(keyboard_hide_assertions),
        "portrait_touch_target_overlap_required": args.require_portrait_touch_target_overlap_proof,
        "portrait_touch_target_overlap_passed": portrait_touch_target_overlap_passed,
        "portrait_touch_target_visual_probe_count": len(portrait_touch_target_snapshots),
        "portrait_touch_target_overlap_assertion_count": len(portrait_touch_target_assertions),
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
        "whisper_background_lane_record_count": len(whisper_background_lane_records),
        "matching_whisper_background_lane_record_count": len(matching_whisper_background_lane_records),
        "matching_whisper_background_lane_priority_record_count": (
            len(matching_whisper_background_lane_priority_records)
        ),
        "expected_whisper_background_task_priority": (
            args.expected_whisper_background_task_priority or ""
        ),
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
        "whisper_vad_waveform_reuse_record_count": (
            len(whisper_vad_waveform_reuse_records)
        ),
        "whisper_vad_audio_reuse_record_count": len(whisper_vad_audio_reuse_records),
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
        "precondition_unmet_stt_large_post_completion_playback_record_count": (
            len(precondition_unmet_stt_large_playback_records)
        ),
        # Owner note carried into every summary so a 0 is never misread as a
        # regression: release-seek priming cannot be judged by the automated
        # bench, whose sweep is constant-velocity and therefore emits no
        # deceleration for the primer to detect. Only a real finger drag can.
        "release_seek_priming_measurable_by_bench": False,
        "release_seek_priming_note": (
            "priming_issued=0 is expected under the constant-velocity bench "
            "sweep; a real decelerating finger drag is required to judge this "
            "gate"
        ),
        "stt_playback_subtitle_editor_follow_record_count": (
            len(stt_playback_subtitle_follow_records)
        ),
        "stt_playback_subtitle_editor_follow_during_recognition_record_count": (
            len(stt_playback_subtitle_follow_during_recognition_records)
        ),
        "flag_snapshot_present": flag_snapshot is not None,
        "flag_mismatch_count": flag_mismatch_count,
        "flag_mismatches": flag_mismatches,
        "forwarded_aiss_flag_names": forwarded_flag_names,
        "requested_flag_checks": requested_flag_checks,
        "apple_recognition_required": args.require_apple_recognition,
        "apple_recognition_completed_count": len(apple_recognition_completed),
        "apple_recognition_completed_status": (
            str(field(apple_last_completed, "status", ""))
            if apple_last_completed is not None
            else ""
        ),
        "apple_recognized_subtitle_count": apple_recognized_subtitle_count,
        "apple_source_subtitle_count": apple_source_subtitle_count,
        "apple_probe_record_count": apple_probe_record_count,
        "apple_probe_summary_record_count": len(apple_probe_summary_records),
        "apple_confidence_sample_count_max": apple_confidence_sample_count_max,
        "apple_confidence_provided": apple_confidence_provided,
        "apple_confidence_note": apple_confidence_note,
        "apple_recognized_srt_record_count": len(apple_recognized_srt_ok_records),
        "apple_recognized_srt_filename": apple_recognized_srt_filename,
        # Whisper whole-media lane, field-for-field symmetric to the apple_* keys
        # above so the owner's engine contrast table is a direct join.
        # `*_recognized_subtitle_count` is a PACKAGING-POLICY output shared by
        # both engines, not an accuracy score; compare
        # `*_recognized_srt_filename` contents instead.
        "whisper_recognition_required": args.require_whisper_recognition,
        "whisper_recognition_completed_count": len(whisper_recognition_completed),
        "whisper_recognition_completed_status": (
            str(field(whisper_last_completed, "status", ""))
            if whisper_last_completed is not None
            else ""
        ),
        "whisper_recognition_skip_reason": (
            str(field(whisper_last_completed, "reason", ""))
            if whisper_last_completed is not None
            else ""
        ),
        "whisper_recognized_subtitle_count": whisper_recognized_subtitle_count,
        "whisper_source_subtitle_count": whisper_source_subtitle_count,
        "whisper_probe_record_count": whisper_probe_record_count,
        "whisper_probe_summary_record_count": len(whisper_probe_summary_records),
        "whisper_confidence_sample_count_max": whisper_confidence_sample_count_max,
        "whisper_recognition_confidence_provided": whisper_recognition_confidence_provided,
        "whisper_confidence_note": whisper_confidence_note,
        "whisper_mean_confidence_max": whisper_mean_confidence_max,
        "whisper_recognized_srt_record_count": len(whisper_recognized_srt_ok_records),
        "whisper_recognized_srt_filename": whisper_recognized_srt_filename,
        "engine_comparison_scope": "recognized_text_only",
        "engine_cue_shape_owner": "WhisperSubtitlePackagingProfile.genericInitial",
        "stt_model_lifecycle_post_relaunch_completed_count": len(model_lifecycle_relaunch_completed),
        "stt_model_lifecycle_post_relaunch_ok_model_ids": sorted(model_lifecycle_ok_model_ids),
        "stt_model_lifecycle_post_relaunch_download_event_count": len(model_lifecycle_download_events),
        "medium_manifest_download_rejection_record_count": len(
            medium_manifest_download_rejection_records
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
        "stt_large_playback_main_thread_busy_max_ms_max": (
            stt_large_playback_main_thread_busy_max
        ),
        "stt_large_playback_main_thread_busy_attributions": (
            stt_large_playback_main_thread_busy_attributions
        ),
        "stt_large_playback_main_thread_busy_unattributed_ms_max": (
            stt_large_playback_main_thread_unattributed_max
        ),
        "stt_large_playback_timeline_full_rebuild_count_max": (
            stt_large_playback_timeline_full_rebuild_max
        ),
        "stt_large_playback_residual_recognition_task_active_count": (
            stt_large_playback_residual_recognition_task_active_count
        ),
        "required_blank_state_assertions": required_blank_state_assertions,
        "blank_state_required_passed": blank_state_required_passed,
        "close_indicator_visual_contract_required": (
            args.require_close_indicator_red_dim_visual_contract
        ),
        "close_indicator_visual_contract_present": (
            close_indicator_visual_contract_record is not None
        ),
        "close_indicator_visual_contract_passed": close_indicator_visual_contract_passed,
        "console_capture_log_path": console_capture["console_capture_log_path"],
        "console_capture_status": console_capture["console_capture_status"],
        "console_capture_line_count": console_capture["console_capture_line_count"],
        "console_swiftui_view_update_warning_count": (
            console_capture["console_swiftui_view_update_warning_count"]
        ),
        "console_swiftui_view_update_warning_lines": (
            console_capture["console_swiftui_view_update_warning_lines"]
        ),
        "console_capture_required": args.require_console_capture,
        "console_swiftui_view_update_warning_count_max": (
            args.max_console_swiftui_view_update_warning_count
        ),
        "failures": failures,
    }

    text = json.dumps(summary, ensure_ascii=False, indent=2, sort_keys=True)
    print(text)
    if args.summary:
        args.summary.write_text(text + "\n", encoding="utf-8")

    if args.require_ok and failures:
        return 1
    # Snapshot artifact integrity is a hard gate: even permissive
    # (non --require-ok) invocations must not report success over missing or
    # duplicated evidence files (KPD-144).
    if snapshot_integrity_failures:
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
