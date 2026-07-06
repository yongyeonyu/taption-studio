#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json
import math
from dataclasses import dataclass
from pathlib import Path
from typing import Any


@dataclass(frozen=True)
class RequiredEvent:
    alias: str
    event: str
    elapsed_field: str | None = None
    require_status_ok: bool = True
    required_fields: tuple[str, ...] = ()
    required_values: tuple[tuple[str, Any], ...] = ()
    allowed_values: tuple[tuple[str, tuple[Any, ...]], ...] = ()
    numeric_fields: tuple[str, ...] = ()


@dataclass(frozen=True)
class GateProfile:
    name: str
    required_aliases: tuple[str, ...]
    description: str


REQUIRED_EVENTS: dict[str, RequiredEvent] = {
    "multiclip_import": RequiredEvent(
        alias="multiclip_import",
        event="nle_multiclip_timeline_updated",
        elapsed_field="multiclip_import_elapsed_ms",
    ),
    "clip_focus": RequiredEvent(
        alias="clip_focus",
        event="nle_clip_focus_changed",
        elapsed_field="clip_focus_elapsed_ms",
    ),
    "clip_delete": RequiredEvent(
        alias="clip_delete",
        event="nle_clip_deleted",
        elapsed_field="clip_delete_elapsed_ms",
        required_values=(("source", "video_player_close_button"),),
        allowed_values=(("target_resolution", ("selected_clip", "playhead_synced_clip")),),
    ),
    "clip_split": RequiredEvent(
        alias="clip_split",
        event="nle_clip_split",
        elapsed_field="clip_split_elapsed_ms",
    ),
    "clip_trim_adjust": RequiredEvent(
        alias="clip_trim_adjust",
        event="nle_clip_adjusted",
        elapsed_field="clip_trim_adjust_elapsed_ms",
    ),
    "clip_move": RequiredEvent(
        alias="clip_move",
        event="nle_clip_moved",
        elapsed_field="clip_move_elapsed_ms",
    ),
    "clip_join": RequiredEvent(
        alias="clip_join",
        event="nle_clip_joined",
        elapsed_field="clip_join_elapsed_ms",
    ),
    "clip_merge_popup": RequiredEvent(
        alias="clip_merge_popup",
        event="nle_clip_merge_proposal_popup_presented",
        require_status_ok=False,
    ),
    "composition_rebuild": RequiredEvent(
        alias="composition_rebuild",
        event="nle_multisource_composition_rebuild_completed",
        elapsed_field="composition_rebuild_elapsed_ms",
    ),
    "composition_topology": RequiredEvent(
        alias="composition_topology",
        event="nle_multisource_composition_rebuild_completed",
        elapsed_field="composition_rebuild_elapsed_ms",
        numeric_fields=(
            "clip_count",
            "timeline_track_count",
            "composition_video_track_count",
            "composition_video_segment_count",
        ),
    ),
    "waveform_load": RequiredEvent(
        alias="waveform_load",
        event="waveform_loaded",
        elapsed_field="elapsed_ms",
    ),
    "waveform_first_visible": RequiredEvent(
        alias="waveform_first_visible",
        event="waveform_partial_loaded",
        elapsed_field="elapsed_ms",
        require_status_ok=False,
    ),
    "vad_load": RequiredEvent(
        alias="vad_load",
        event="waveform_speech_region_loaded",
        elapsed_field="elapsed_ms",
    ),
    "combined_waveform_vad_load": RequiredEvent(
        alias="combined_waveform_vad_load",
        event="nle_multisource_waveform_vad_combined_load_completed",
        elapsed_field="waveform_elapsed_ms",
        required_fields=("cache_hit",),
        required_values=(
            ("load_mode", "combined_waveform_speech_region"),
            ("used_combined_reader", True),
        ),
        numeric_fields=("speech_region_elapsed_ms", "peak_count", "range_count"),
    ),
    "playback_publish": RequiredEvent(
        alias="playback_publish",
        event="swiftui_playback_publish_budget",
        required_values=(
            ("is_playing", True),
            ("is_c109_playback_position_coalescing_active", True),
            ("is_c110_localized_boundary_visual_transaction_active", True),
            ("is_c111_root_active_subtitle_publish_suppression_active", True),
            ("is_c117_boundary_position_publish_reducer_active", True),
            ("is_c127_active_subtitle_sync_diagnostic_coalescing_active", True),
            ("is_c129_playback_deferral_active", True),
        ),
        numeric_fields=(
            "current_frame",
            "swiftui_publish_event_count",
            "active_subtitle_projection_reuse_count",
            "playback_position_publish_count",
            "playback_position_publish_skip_count",
            "c109_playback_position_publish_interval_ms",
            "c109_playback_position_publish_coalesced_count",
            "c109_boundary_position_publish_coalesced_count",
            "c117_playback_position_publish_count",
            "c117_boundary_position_publish_attempt_count",
            "c117_boundary_position_publish_suppressed_count",
            "c117_boundary_position_publish_sent_count",
            "c111_budget_root_active_subtitle_publish_count",
            "c111_budget_root_active_subtitle_publish_suppressed_count",
            "c111_budget_visual_transaction_bus_publish_count",
            "c128_playback_boundary_snapshot_lookup_ms_max",
        ),
    ),
    "playback_start": RequiredEvent(
        alias="playback_start",
        event="whisper_progressive_proof_completed",
        required_values=(
            ("proof_interaction_sample_source", "proof_simulated_edit_seek_playback_toggle"),
            ("playback_stutter_status", "measured_ok"),
        ),
        numeric_fields=(
            "playback_toggle_start_command_sample_count",
            "playback_toggle_start_command_p95_ms",
            "playback_frame_progress_wait_sample_count",
            "playback_frame_progressed_count",
        ),
    ),
    "interaction_frame_budget": RequiredEvent(
        alias="interaction_frame_budget",
        event="swiftui_playback_publish_budget",
        numeric_fields=(
            "frame_time_p95_ms",
            "frame_time_max_ms",
            "frame_sample_count",
            "source_fps",
            "observer_fps",
            "display_fps",
            "dropped_video_frames",
            "playback_position_publish_count",
            "layout_count",
            "avplayer_item_rebuild_count",
        ),
    ),
    "engine_render_profile": RequiredEvent(
        alias="engine_render_profile",
        event="timeline_engine_profile_sample",
        required_fields=("surface_role",),
        allowed_values=(("timeline_render_backend", ("calayer", "metal")),),
        numeric_fields=(
            "layer_node_count",
            "layer_pool_reuse_count",
            "tile_cache_hit_count",
            "tile_cache_miss_count",
            "frame_input_sample_count",
            "display_fps",
        ),
    ),
    "timeline_drag": RequiredEvent(
        alias="timeline_drag",
        event="input_touch_trackpad_drag_summary",
        elapsed_field="touch_move_to_visual_ms",
        require_status_ok=False,
        required_values=(
            ("screen", "editor"),
            ("phase", "ended"),
            ("current_session_marker", True),
            ("has_current_session_marker", True),
            ("input_kind", "touch"),
        ),
        allowed_values=(("touch_window_kind", ("playhead_drag", "trackpad_pan")),),
        numeric_fields=(
            "touch_down_elapsed_ms",
            "touch_down_to_first_preview_ms",
            "touch_move_to_visual_ms",
            "touch_move_to_visual_p95_ms",
            "touch_visual_callback_gap_max_ms",
            "touch_sample_rate_hz",
            "touch_sample_count",
            "touch_move_event_count",
            "gesture_intent_lock_ms",
            "coalesced_touch_total",
            "predicted_touch_total",
            "visual_callback_count_per_drag",
            "model_commit_count_per_drag",
            "snap_lookup_count",
            "snap_candidate_lookup_ms",
            "render_packet_rebuild_count",
            "swiftui_publish_count_per_drag",
        ),
    ),
    "recognition_start": RequiredEvent(
        alias="recognition_start",
        event="whisper_menu_recognition_started",
        require_status_ok=False,
        required_values=(
            ("status", "started"),
            ("recognition_media_source", "nle_player_asset"),
            ("progress_visible", True),
            ("live_accuracy_policy", "stable_rows_only"),
            ("recognizing_rows_published", False),
        ),
        numeric_fields=(
            "duration_sec",
            "clip_limit_sec",
            "worker_count",
            "progress_fraction",
        ),
    ),
    "recognition_placeholder": RequiredEvent(
        alias="recognition_placeholder",
        event="whisper_progressive_placeholder_timeline_installed",
        numeric_fields=(
            "placeholder_latency_sec",
            "placeholder_gap_count",
            "placeholder_gap_coverage_sec",
        ),
    ),
    "recognition_snapshot_publish": RequiredEvent(
        alias="recognition_snapshot_publish",
        event="whisper_progressive_review_snapshot",
        required_values=(("progress_visible", True),),
        allowed_values=(
            ("live_accuracy_policy", ("stable_rows_only", "playback_visible_recognizing_rows")),
        ),
        numeric_fields=(
            "snapshot_main_actor_publish_elapsed_ms",
            "first_visible_draft_latency_sec",
            "recognition_first_visible_draft_latency_sec",
            "runtime_audio_extraction_elapsed_sec",
            "runtime_vad_elapsed_sec",
            "runtime_transcription_elapsed_sec",
            "runtime_window_elapsed_sec",
        ),
    ),
    "recognition_first_visible_draft": RequiredEvent(
        alias="recognition_first_visible_draft",
        event="whisper_progressive_proof_completed",
        required_values=(("live_accuracy_policy", "stable_rows_only"),),
        numeric_fields=(
            "first_visible_draft_latency_sec",
            "recognition_first_visible_draft_latency_sec",
            "model_prepare_elapsed_sec",
            "runtime_audio_extraction_elapsed_sec",
            "runtime_vad_elapsed_sec",
            "runtime_transcription_elapsed_sec",
            "runtime_window_elapsed_sec",
        ),
    ),
}

GATE_PROFILES: dict[str, GateProfile] = {
    "legacy-c1xx-v1": GateProfile(
        name="legacy-c1xx-v1",
        required_aliases=(
            "playback_publish",
            "playback_start",
            "interaction_frame_budget",
        ),
        description="SwiftUI/C1xx cache-lane playback budget profile.",
    ),
    "retained-engine-v1": GateProfile(
        name="retained-engine-v1",
        required_aliases=(
            "engine_render_profile",
            "interaction_frame_budget",
        ),
        description="Retained-surface engine profile for layer/tile/frame-input evidence.",
    ),
}

PLAYBACK_PUBLISH_MAX_THRESHOLDS: dict[str, float] = {
    "swiftui_publish_event_count": 0,
    "playback_position_publish_count": 32,
    "c117_playback_position_publish_count": 32,
    "c117_boundary_position_publish_sent_count": 1,
    "c111_budget_visual_transaction_bus_publish_count": 1,
    "c109_playback_position_publish_interval_ms": 75,
    "c128_playback_boundary_snapshot_lookup_ms_max": 8,
}

TIMELINE_DRAG_MAX_THRESHOLDS: dict[str, float] = {
    "touch_move_to_visual_ms": 16.7,
    "touch_move_to_visual_p95_ms": 8.3,
    "touch_down_to_first_preview_ms": 30,
    "gesture_intent_lock_ms": 12,
}

TIMELINE_DRAG_MIN_THRESHOLDS: dict[str, float] = {
    "touch_sample_count": 1,
    "touch_move_event_count": 1,
    "visual_callback_count_per_drag": 1,
    "model_commit_count_per_drag": 1,
}

PLAYBACK_START_MIN_THRESHOLDS: dict[str, float] = {
    "playback_toggle_start_command_sample_count": 1,
    "playback_frame_progress_wait_sample_count": 1,
    "playback_frame_progressed_count": 1,
}

DEFAULT_PLAYBACK_START_COMMAND_P95_MS = 33.4

ENGINE_RENDER_PROFILE_MIN_THRESHOLDS: dict[str, float] = {
    "layer_node_count": 1,
    "frame_input_sample_count": 1,
}


def iter_records(paths: list[Path]):
    for path in paths:
        with path.open("r", encoding="utf-8") as handle:
            for line_number, line in enumerate(handle, start=1):
                line = line.strip()
                if not line:
                    continue
                try:
                    payload = json.loads(line)
                except json.JSONDecodeError as exc:
                    yield {
                        "event": "invalid_json",
                        "log_path": str(path),
                        "line_number": line_number,
                        "error": str(exc),
                    }
                    continue
                if isinstance(payload, dict):
                    payload.setdefault("log_path", str(path))
                    payload.setdefault("line_number", line_number)
                    yield payload
                else:
                    yield {
                        "event": "invalid_json",
                        "log_path": str(path),
                        "line_number": line_number,
                        "error": "record is not an object",
                    }


def numeric_float(record: dict[str, Any], field_name: str) -> float | None:
    value = record.get(field_name)
    if isinstance(value, bool):
        return None
    if isinstance(value, (int, float)):
        return float(value)
    return None


def waveform_visible_record(record: dict[str, Any]) -> bool:
    event = record.get("event")
    if event == "waveform_loaded" and record.get("status") in ("ok", "empty", None):
        return True
    if event != "waveform_partial_loaded":
        return False
    if record.get("render_applied") is False:
        return False
    if record.get("render_applied") is True:
        return True
    cache_level_count = numeric_float(record, "cache_level_count")
    return cache_level_count is not None and cache_level_count > 0


def matching_records(
    records: list[dict[str, Any]],
    required: RequiredEvent,
) -> list[dict[str, Any]]:
    if required.alias == "waveform_first_visible":
        return [record for record in records if waveform_visible_record(record)]
    return [record for record in records if record.get("event") == required.event]


def percentile(values: list[float], fraction: float) -> float | None:
    if not values:
        return None
    ordered = sorted(values)
    index = max(0, min(len(ordered) - 1, math.ceil(len(ordered) * fraction) - 1))
    return ordered[index]


def fmt_number(value: float) -> str:
    if value.is_integer():
        return str(int(value))
    return f"{value:.3f}".rstrip("0").rstrip(".")


def event_summary(
    records: list[dict[str, Any]],
    required: RequiredEvent,
) -> dict[str, Any]:
    matches = matching_records(records, required)
    summary: dict[str, Any] = {
        "event": (
            "waveform_partial_loaded_or_loaded"
            if required.alias == "waveform_first_visible"
            else required.event
        ),
        "count": len(matches),
    }
    if required.elapsed_field:
        values = [
            value
            for record in matches
            if (value := numeric_float(record, required.elapsed_field)) is not None
        ]
        summary.update(
            {
                "elapsed_field": required.elapsed_field,
                "elapsed_count": len(values),
                "elapsed_min_ms": min(values) if values else None,
                "elapsed_max_ms": max(values) if values else None,
                "elapsed_p95_ms": percentile(values, 0.95),
            }
        )
    numeric_field_summaries: dict[str, Any] = {}
    for field_name in required.numeric_fields:
        values = [
            value
            for record in matches
            if (value := numeric_float(record, field_name)) is not None
        ]
        numeric_field_summaries[field_name] = {
            "count": len(values),
            "max": max(values) if values else None,
            "p95": percentile(values, 0.95),
        }
    if numeric_field_summaries:
        summary["numeric_fields"] = numeric_field_summaries
    return summary


def threshold_elapsed_value(alias: str, values: list[float]) -> float:
    if alias == "waveform_first_visible":
        return min(values)
    return max(values)


def analyze(
    paths: list[Path],
    required_aliases: list[str],
    *,
    gate_profile: str | None = None,
    max_operation_elapsed_ms: float | None,
    max_composition_rebuild_elapsed_ms: float | None,
    max_waveform_elapsed_ms: float | None,
    max_vad_elapsed_ms: float | None,
    max_playback_start_command_p95_ms: float | None,
    max_frame_time_p95_ms: float | None,
    max_recognition_placeholder_latency_sec: float | None,
    max_recognition_first_visible_draft_latency_sec: float | None,
    max_recognition_snapshot_publish_elapsed_ms: float | None,
) -> dict[str, Any]:
    records = list(iter_records(paths))
    failures: list[str] = []
    if not required_aliases:
        failures.append("missing_required_event_contract")
    if not records:
        failures.append("no_log_records_present")
    invalid_json = [record for record in records if record.get("event") == "invalid_json"]
    if invalid_json:
        failures.append("invalid_json_record_present")

    summaries: dict[str, Any] = {}
    for alias in required_aliases:
        required = REQUIRED_EVENTS[alias]
        matches = matching_records(records, required)
        summaries[alias] = event_summary(records, required)
        if not matches:
            failures.append(f"missing_required_event_{alias}")
            continue
        if required.require_status_ok and not any(record.get("status") == "ok" for record in matches):
            failures.append(f"missing_ok_status_{alias}")
        for field_name in required.required_fields:
            if not any(field_name in record for record in matches):
                failures.append(f"missing_required_field_{alias}_{field_name}")
        for field_name, expected_value in required.required_values:
            if not any(record.get(field_name) == expected_value for record in matches):
                failures.append(
                    f"missing_required_value_{alias}_{field_name}_{str(expected_value).lower()}"
                )
        for field_name, allowed_values in required.allowed_values:
            if not any(record.get(field_name) in allowed_values for record in matches):
                failures.append(
                    f"missing_allowed_value_{alias}_{field_name}_"
                    f"{'_or_'.join(str(value).lower() for value in allowed_values)}"
                )
        for field_name in required.numeric_fields:
            values = [
                value
                for record in matches
                if (value := numeric_float(record, field_name)) is not None
            ]
            if not values:
                failures.append(f"missing_numeric_field_{alias}_{field_name}")
        if required.elapsed_field:
            values = [
                value
                for record in matches
                if (value := numeric_float(record, required.elapsed_field)) is not None
            ]
            if not values:
                failures.append(f"missing_elapsed_field_{alias}_{required.elapsed_field}")
                continue
            measured_elapsed = threshold_elapsed_value(alias, values)
            threshold = None
            if alias in {"composition_rebuild", "composition_topology"}:
                threshold = max_composition_rebuild_elapsed_ms
            elif alias in {"waveform_load", "waveform_first_visible", "combined_waveform_vad_load"}:
                threshold = max_waveform_elapsed_ms
            elif alias == "vad_load":
                threshold = max_vad_elapsed_ms
            else:
                threshold = max_operation_elapsed_ms
            if threshold is not None and measured_elapsed > threshold:
                failures.append(
                    f"{alias}_{required.elapsed_field}_too_high_"
                    f"value_{fmt_number(measured_elapsed)}_max_{fmt_number(float(threshold))}"
                )
        if alias == "combined_waveform_vad_load" and max_vad_elapsed_ms is not None:
            speech_elapsed_values = [
                value
                for record in matches
                if (value := numeric_float(record, "speech_region_elapsed_ms")) is not None
            ]
            if speech_elapsed_values:
                max_speech_elapsed = max(speech_elapsed_values)
                if max_speech_elapsed > max_vad_elapsed_ms:
                    failures.append(
                        "combined_waveform_vad_load_speech_region_elapsed_ms_too_high_"
                        f"value_{fmt_number(max_speech_elapsed)}_max_"
                        f"{fmt_number(float(max_vad_elapsed_ms))}"
                    )
        if alias == "playback_publish":
            for field_name, threshold in PLAYBACK_PUBLISH_MAX_THRESHOLDS.items():
                values = [
                    value
                    for record in matches
                    if (value := numeric_float(record, field_name)) is not None
                ]
                if values:
                    max_value = max(values)
                    if max_value > threshold:
                        failures.append(
                            f"playback_publish_{field_name}_too_high_"
                            f"value_{fmt_number(max_value)}_max_{fmt_number(float(threshold))}"
                        )
        if alias == "playback_start":
            playback_start_command_threshold = (
                max_playback_start_command_p95_ms
                if max_playback_start_command_p95_ms is not None
                else DEFAULT_PLAYBACK_START_COMMAND_P95_MS
            )
            start_command_values = [
                value
                for record in matches
                if (
                    value := numeric_float(record, "playback_toggle_start_command_p95_ms")
                )
                is not None
            ]
            if start_command_values:
                max_value = max(start_command_values)
                if max_value > playback_start_command_threshold:
                    failures.append(
                        "playback_start_playback_toggle_start_command_p95_ms_too_high_"
                        f"value_{fmt_number(max_value)}_max_"
                        f"{fmt_number(float(playback_start_command_threshold))}"
                    )
            for field_name, threshold in PLAYBACK_START_MIN_THRESHOLDS.items():
                values = [
                    value
                    for record in matches
                    if (value := numeric_float(record, field_name)) is not None
                ]
                if values:
                    max_value = max(values)
                    if max_value < threshold:
                        failures.append(
                            f"playback_start_{field_name}_too_low_"
                            f"value_{fmt_number(max_value)}_min_{fmt_number(float(threshold))}"
                        )
        if alias == "interaction_frame_budget" and max_frame_time_p95_ms is not None:
            frame_p95_values = [
                value
                for record in matches
                if (value := numeric_float(record, "frame_time_p95_ms")) is not None
            ]
            if frame_p95_values:
                max_value = max(frame_p95_values)
                if max_value > max_frame_time_p95_ms:
                    failures.append(
                        "interaction_frame_budget_frame_time_p95_ms_too_high_"
                        f"value_{fmt_number(max_value)}_max_"
                        f"{fmt_number(float(max_frame_time_p95_ms))}"
                    )
        if alias == "engine_render_profile":
            for field_name, threshold in ENGINE_RENDER_PROFILE_MIN_THRESHOLDS.items():
                values = [
                    value
                    for record in matches
                    if (value := numeric_float(record, field_name)) is not None
                ]
                if values:
                    max_value = max(values)
                    if max_value < threshold:
                        failures.append(
                            f"engine_render_profile_{field_name}_too_low_"
                            f"value_{fmt_number(max_value)}_min_{fmt_number(float(threshold))}"
                        )
        if alias == "composition_topology":
            for record in matches:
                timeline_track_count = numeric_float(record, "timeline_track_count")
                composition_video_track_count = numeric_float(record, "composition_video_track_count")
                composition_video_segment_count = numeric_float(record, "composition_video_segment_count")
                clip_count = numeric_float(record, "clip_count")
                if (
                    timeline_track_count is not None
                    and composition_video_track_count is not None
                    and timeline_track_count > 1
                    and composition_video_track_count < timeline_track_count
                ):
                    failures.append(
                        "composition_topology_video_track_count_too_low_"
                        f"value_{fmt_number(composition_video_track_count)}_min_"
                        f"{fmt_number(timeline_track_count)}"
                    )
                if (
                    clip_count is not None
                    and composition_video_segment_count is not None
                    and clip_count > 0
                    and composition_video_segment_count < clip_count
                ):
                    failures.append(
                        "composition_topology_video_segment_count_too_low_"
                        f"value_{fmt_number(composition_video_segment_count)}_min_"
                        f"{fmt_number(clip_count)}"
                    )
        if alias == "timeline_drag":
            for field_name, threshold in TIMELINE_DRAG_MAX_THRESHOLDS.items():
                values = [
                    value
                    for record in matches
                    if (value := numeric_float(record, field_name)) is not None
                ]
                if values:
                    max_value = max(values)
                    if max_value > threshold:
                        failures.append(
                            f"timeline_drag_{field_name}_too_high_"
                            f"value_{fmt_number(max_value)}_max_{fmt_number(float(threshold))}"
                        )
            for field_name, threshold in TIMELINE_DRAG_MIN_THRESHOLDS.items():
                values = [
                    value
                    for record in matches
                    if (value := numeric_float(record, field_name)) is not None
                ]
                if values:
                    max_value = max(values)
                    if max_value < threshold:
                        failures.append(
                            f"timeline_drag_{field_name}_too_low_"
                            f"value_{fmt_number(max_value)}_min_{fmt_number(float(threshold))}"
                        )
        if alias == "recognition_placeholder" and max_recognition_placeholder_latency_sec is not None:
            placeholder_latency_values = [
                value
                for record in matches
                if (value := numeric_float(record, "placeholder_latency_sec")) is not None
            ]
            if placeholder_latency_values:
                max_placeholder_latency = max(placeholder_latency_values)
                if max_placeholder_latency > max_recognition_placeholder_latency_sec:
                    failures.append(
                        "recognition_placeholder_placeholder_latency_sec_too_high_"
                        f"value_{fmt_number(max_placeholder_latency)}_max_"
                        f"{fmt_number(float(max_recognition_placeholder_latency_sec))}"
                    )
        if alias in {"recognition_snapshot_publish", "recognition_first_visible_draft"}:
            if max_recognition_first_visible_draft_latency_sec is not None:
                for field_name in (
                    "first_visible_draft_latency_sec",
                    "recognition_first_visible_draft_latency_sec",
                ):
                    values = [
                        value
                        for record in matches
                        if (value := numeric_float(record, field_name)) is not None
                    ]
                    if values:
                        max_latency = max(values)
                        if max_latency > max_recognition_first_visible_draft_latency_sec:
                            failures.append(
                                f"{alias}_{field_name}_too_high_"
                                f"value_{fmt_number(max_latency)}_max_"
                                f"{fmt_number(float(max_recognition_first_visible_draft_latency_sec))}"
                            )
            if (
                alias == "recognition_snapshot_publish"
                and max_recognition_snapshot_publish_elapsed_ms is not None
            ):
                snapshot_publish_values = [
                    value
                    for record in matches
                    if (value := numeric_float(record, "snapshot_main_actor_publish_elapsed_ms")) is not None
                ]
                if snapshot_publish_values:
                    max_snapshot_publish = max(snapshot_publish_values)
                    if max_snapshot_publish > max_recognition_snapshot_publish_elapsed_ms:
                        failures.append(
                            "recognition_snapshot_publish_snapshot_main_actor_publish_elapsed_ms_too_high_"
                            f"value_{fmt_number(max_snapshot_publish)}_max_"
                            f"{fmt_number(float(max_recognition_snapshot_publish_elapsed_ms))}"
                        )

    return {
        "status": "ok" if not failures else "failed",
        "failures": failures,
        "gate_profile": gate_profile or "manual",
        "gate_profile_required_events": (
            list(GATE_PROFILES[gate_profile].required_aliases) if gate_profile else []
        ),
        "log_paths": [str(path) for path in paths],
        "record_count": len(records),
        "invalid_json_record_count": len(invalid_json),
        "required_events": required_aliases,
        "summaries": summaries,
    }


def resolve_required_aliases(gate_profile: str | None, explicit_aliases: list[str]) -> list[str]:
    required_aliases: list[str] = []
    if gate_profile:
        required_aliases.extend(GATE_PROFILES[gate_profile].required_aliases)
    required_aliases.extend(explicit_aliases)
    return list(dict.fromkeys(required_aliases))


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Analyze local/simulator NLE perceived-delay automation logs."
    )
    parser.add_argument("--log", action="append", required=True, type=Path)
    parser.add_argument(
        "--require-event",
        action="append",
        default=[],
        choices=sorted(REQUIRED_EVENTS),
    )
    parser.add_argument(
        "--gate-profile",
        choices=sorted(GATE_PROFILES),
        help="Named required-event profile for versioned NLE evidence gates.",
    )
    parser.add_argument("--max-operation-elapsed-ms", type=float)
    parser.add_argument("--max-composition-rebuild-elapsed-ms", type=float)
    parser.add_argument("--max-waveform-elapsed-ms", type=float)
    parser.add_argument("--max-vad-elapsed-ms", type=float)
    parser.add_argument("--max-playback-start-command-p95-ms", type=float)
    parser.add_argument(
        "--max-frame-time-p95-ms",
        "--max-interaction-frame-p95-ms",
        dest="max_frame_time_p95_ms",
        type=float,
    )
    parser.add_argument("--max-recognition-placeholder-latency-sec", type=float)
    parser.add_argument("--max-recognition-first-visible-draft-latency-sec", type=float)
    parser.add_argument("--max-recognition-snapshot-publish-elapsed-ms", type=float)
    parser.add_argument("--summary", type=Path)
    args = parser.parse_args()
    required_aliases = resolve_required_aliases(args.gate_profile, args.require_event)

    payload = analyze(
        args.log,
        required_aliases,
        gate_profile=args.gate_profile,
        max_operation_elapsed_ms=args.max_operation_elapsed_ms,
        max_composition_rebuild_elapsed_ms=args.max_composition_rebuild_elapsed_ms,
        max_waveform_elapsed_ms=args.max_waveform_elapsed_ms,
        max_vad_elapsed_ms=args.max_vad_elapsed_ms,
        max_playback_start_command_p95_ms=args.max_playback_start_command_p95_ms,
        max_frame_time_p95_ms=args.max_frame_time_p95_ms,
        max_recognition_placeholder_latency_sec=args.max_recognition_placeholder_latency_sec,
        max_recognition_first_visible_draft_latency_sec=args.max_recognition_first_visible_draft_latency_sec,
        max_recognition_snapshot_publish_elapsed_ms=args.max_recognition_snapshot_publish_elapsed_ms,
    )
    output = json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True)
    print(output)
    if args.summary:
        args.summary.parent.mkdir(parents=True, exist_ok=True)
        args.summary.write_text(output + "\n", encoding="utf-8")
    return 0 if not payload["failures"] else 5


if __name__ == "__main__":
    raise SystemExit(main())
