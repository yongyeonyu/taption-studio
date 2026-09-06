#!/usr/bin/env python3
"""Summarize and gate Taption real-device NLE timeline automation logs."""

from __future__ import annotations

import argparse
import datetime as dt
import json
import math
import pathlib
import sys
from collections import Counter
from typing import Any


SESSION_ANCHOR_EVENTS = {"app_launched", "diagnostic_session_started"}
SESSION_COMPLETION_EVENTS = {"beta_device_test_completed"}
CODEC_ROUTE_KEYS = {
    "codec_route_source_codec",
    "codec_route_decode_backend",
    "codec_route_encode_backend",
    "codec_route_execution_kind",
    "codec_route_output_codec",
    "codec_route_output_container",
    "codec_route_support",
    "codec_route_supports_av1_hardware_decode",
    "codec_route_supports_hevc_hardware_encode",
    "codec_route_supports_software_av1_decode",
    "codec_route_supports_software_hevc_encode",
}
C103_VISIBLE_RANGE_EVIDENCE_FIELDS = (
    "is_c103_visible_range_filtering_active",
    "visible_subtitle_render_node_count",
    "subtitle_render_node_skipped_count",
    "frame_time_widget_sync_sample_count",
)
C104_RETAINED_RENDER_PACKET_EVIDENCE_FIELDS = (
    "c104_render_window_lower_frame",
    "c104_render_window_upper_frame",
    "c104_render_window_frame_span",
    "c104_retained_render_window_state",
    "c104_retained_render_window_cache_hit",
    "c104_static_render_signature_id",
    "c104_render_packet_stability_key",
)
C105_TEXT_LAYOUT_MEASUREMENT_EVIDENCE_FIELDS = (
    "c105_text_measurement_static_block_count",
    "c105_text_measurement_editing_block_count",
    "c105_text_measurement_line_count",
    "c105_text_measurement_character_count",
    "c105_static_text_equatable_reuse_active",
    "c105_measurement_separated_from_packet_reuse",
)
C115_TEXT_MEASUREMENT_CACHE_EVIDENCE_FIELD_ALIASES = {
    "is_c115_text_measurement_cache_active": (
        "is_c115_text_measurement_cache_active",
        "is_c105b_text_measurement_cache_active",
        "is_c105b_visible_text_measurement_cache_active",
        "is_c105b_visible_text_cache_active",
    ),
    "c115_text_measurement_cache_hit_count": (
        "c115_text_measurement_cache_hit_count",
        "c105b_text_measurement_cache_hit_count",
        "c105b_visible_text_measurement_cache_hit_count",
        "c105b_visible_text_cache_hit_count",
    ),
    "c115_text_measurement_cache_miss_count": (
        "c115_text_measurement_cache_miss_count",
        "c105b_text_measurement_cache_miss_count",
        "c105b_visible_text_measurement_cache_miss_count",
        "c105b_visible_text_cache_miss_count",
    ),
}
C115_TEXT_MEASUREMENT_CACHE_EVIDENCE_FIELDS = tuple(
    C115_TEXT_MEASUREMENT_CACHE_EVIDENCE_FIELD_ALIASES
)
C116_RETAINED_STATIC_TEXT_LAYER_EVIDENCE_FIELDS = (
    "is_c116_retained_static_text_layer_active",
    "c116_retained_static_text_layer_primitive_count",
    "c116_swiftui_static_text_body_count",
    "c116_static_text_raster_layer_cache_lookup_count",
    "c116_static_text_raster_layer_cache_hit_count",
    "c116_static_text_raster_layer_cache_miss_count",
    "c116_static_text_raster_layer_rebuild_count",
    "c116_static_text_raster_layer_fallback_render_count",
    "c116_static_text_raster_layer_stability_key",
)
C117_BOUNDARY_POSITION_PUBLISH_REDUCER_EVIDENCE_FIELDS = (
    "is_c117_boundary_position_publish_reducer_active",
    "c117_boundary_position_publish_attempt_count",
    "c117_boundary_position_publish_suppressed_count",
    "c117_boundary_position_publish_sent_count",
    "c117_boundary_position_publish_suppression_window_ms",
    "c117_boundary_position_publish_owner_candidate",
)
C117_RENDER_CLOCK_SURFACE_EVIDENCE_FIELDS = (
    "is_c117_render_clock_surface_evidence_active",
    "c117_timeline_zoom_scale",
    "c117_content_width",
    "c117_render_clock_body_publish_count",
    "c117_render_clock_skipped_by_pixel_threshold_count",
    "c117_render_clock_publish_rate_hz",
    "c117_compositor_owner_candidate",
)
C117_COMPOSITOR_ATTRIBUTION_EVIDENCE_FIELDS = (
    "is_c117_compositor_attribution_active",
    "c117_static_canvas_draw_count",
    "c117_static_text_tile_draw_count",
    "c117_dynamic_overlay_draw_count",
    "c117_localized_playback_overlay_draw_count",
    "c117_compositor_stability_key",
    "c117_compositor_owner_candidate",
)
C117_OWNER_CANDIDATES = {
    "boundary_publish_fanout",
    "boundary_publish_fanout_reduced",
    "render_clock_high_zoom_publish",
    "pixel_threshold_coalesced",
    "retained_static_text_compositor",
    "static_canvas_surface_cache",
    "dynamic_overlay_fanout",
    "static_fill_compositor",
    "none",
}
C118_HIGH_ZOOM_RENDER_CLOCK_BUDGET_EVIDENCE_FIELDS = (
    "is_c118_high_zoom_render_clock_budget_active",
    "c118_render_clock_min_publish_delta_ms",
    "c118_render_clock_source_frame_delta_ms",
    "c118_render_clock_target_publish_rate_hz",
    "c118_render_clock_publish_rate_hz",
    "c118_render_clock_owner_candidate",
)
C118_RENDER_CLOCK_OWNER_CANDIDATES = {
    "high_zoom_render_clock_budgeted",
    "not_active",
}
C119_STATIC_TEXT_SURFACE_CACHE_EVIDENCE_FIELDS = (
    "is_c119_static_text_surface_cache_active",
    "c119_static_text_source_tile_count",
    "c119_static_text_composited_surface_count",
    "c119_static_text_composited_draw_count",
    "c119_static_text_tile_draw_reduction_count",
    "c119_static_text_tile_draw_reduction_ratio",
    "c119_static_text_surface_cache_lookup_count",
    "c119_static_text_surface_cache_hit_count",
    "c119_static_text_surface_cache_miss_count",
    "c119_static_text_surface_cache_rebuild_count",
    "c119_static_text_surface_cache_fallback_render_count",
    "c119_static_text_surface_cache_stability_key",
)
C120_VIEWPORT_OVERDRAW_EVIDENCE_FIELDS = (
    "is_c120_viewport_overdraw_attribution_active",
    "c120_viewport_width",
    "c120_content_width",
    "c120_visible_content_start_x",
    "c120_visible_content_end_x",
    "c120_visible_content_width",
    "c120_content_to_viewport_width_ratio",
    "c120_full_width_timeline_layer_count",
    "c120_full_width_layer_excess_width",
    "c120_full_width_layer_draw_area_ratio",
    "c120_viewport_overdraw_owner_candidate",
)
C120_VIEWPORT_OVERDRAW_OWNER_CANDIDATES = {
    "full_width_timeline_layers",
    "viewport_overdraw_watch",
    "none",
}
C121_VIEWPORT_LAYER_CLIPPING_EVIDENCE_FIELDS = (
    "is_c121_viewport_layer_clipping_active",
    "c121_viewport_layer_origin_x",
    "c121_viewport_layer_width",
    "c121_clipped_timeline_layer_count",
    "c121_full_width_timeline_layer_count_before",
    "c121_full_width_timeline_layer_count_after",
    "c121_layer_width_reduction_ratio",
    "c121_viewport_layer_draw_area_ratio",
    "c121_full_width_draw_area_reduction_ratio",
    "c121_visible_content_coverage_ratio",
    "c121_hit_test_overlay_preserved",
    "c121_viewport_layer_clipping_owner_candidate",
)
C121_VIEWPORT_LAYER_CLIPPING_OWNER_CANDIDATES = {
    "viewport_layer_clipping_applied",
    "full_width_layers_remaining",
    "none",
}
C122_STATIC_CANVAS_PAINT_CACHE_EVIDENCE_FIELDS = (
    "is_c122_static_canvas_paint_cache_attribution_active",
    "c122_static_canvas_source_fill_primitive_count",
    "c122_static_canvas_painted_fill_primitive_count",
    "c122_static_canvas_visible_fill_primitive_count",
    "c122_static_canvas_fill_paint_reduction_count",
    "c122_static_canvas_fill_paint_reduction_ratio",
    "c122_static_canvas_cache_lookup_count",
    "c122_static_canvas_cache_hit_count",
    "c122_static_canvas_cache_miss_count",
    "c122_static_canvas_cache_rebuild_count",
    "c122_static_canvas_cache_fallback_render_count",
    "c122_static_canvas_cache_stability_key",
    "c122_static_canvas_paint_cache_owner_candidate",
)
C122_STATIC_CANVAS_PAINT_CACHE_OWNER_CANDIDATES = {
    "static_canvas_fill_primitives",
    "viewport_page_static_canvas_cache",
    "static_canvas_cache_churn",
    "none",
}
C123_VIEWPORT_STATIC_CANVAS_SURFACE_PRUNING_EVIDENCE_FIELDS = (
    "is_c123_viewport_static_canvas_surface_pruning_active",
    "c123_static_canvas_resolved_surface_count",
    "c123_static_canvas_drawn_surface_count",
    "c123_static_canvas_pruned_surface_count",
    "c123_static_canvas_surface_pruned_ratio",
    "c123_static_canvas_viewport_min_x",
    "c123_static_canvas_viewport_max_x",
    "c123_viewport_static_canvas_surface_pruning_owner_candidate",
)
C123_VIEWPORT_STATIC_CANVAS_SURFACE_PRUNING_OWNER_CANDIDATES = {
    "viewport_static_canvas_surface_pruning",
    "static_canvas_surface_pruning_not_needed",
    "none",
}
C124_VIEWPORT_STATIC_TEXT_SURFACE_PRUNING_EVIDENCE_FIELDS = (
    "is_c124_viewport_static_text_surface_pruning_active",
    "c124_static_text_resolved_surface_count",
    "c124_static_text_drawn_surface_count",
    "c124_static_text_pruned_surface_count",
    "c124_static_text_surface_pruned_ratio",
    "c124_static_text_viewport_min_x",
    "c124_static_text_viewport_max_x",
    "c124_viewport_static_text_surface_pruning_owner_candidate",
)
C124_VIEWPORT_STATIC_TEXT_SURFACE_PRUNING_OWNER_CANDIDATES = {
    "viewport_static_text_surface_pruning",
    "static_text_surface_pruning_not_needed",
    "none",
}
C125_VIEWPORT_STATIC_TEXT_SOURCE_PRUNING_EVIDENCE_FIELDS = (
    "is_c125_viewport_static_text_source_pruning_active",
    "c125_static_text_baseline_source_block_count",
    "c125_static_text_prepared_source_block_count",
    "c125_static_text_source_block_skipped_count",
    "c125_static_text_source_block_skipped_ratio",
    "c125_static_text_critical_preserved_source_block_count",
    "c125_static_text_source_window_min_x",
    "c125_static_text_source_window_max_x",
    "c125_viewport_static_text_source_pruning_owner_candidate",
)
C125_VIEWPORT_STATIC_TEXT_SOURCE_PRUNING_OWNER_CANDIDATES = {
    "viewport_static_text_source_pruning",
    "static_text_source_pruning_not_needed",
    "none",
}
C132_RETAINED_VISIBLE_WINDOW_LAYOUT_CACHE_EVIDENCE_FIELDS = (
    "is_c132_retained_visible_window_layout_cache_active",
    "c132_retained_visible_window_layout_cache_lookup_count",
    "c132_retained_visible_window_layout_cache_hit_count",
    "c132_retained_visible_window_layout_cache_miss_count",
    "c132_retained_visible_window_layout_cache_hit",
    "c132_retained_visible_window_layout_cache_block_count",
    "c132_retained_visible_window_layout_cache_frame_span",
)
C128_PLAYBACK_BOUNDARY_SNAPSHOT_EVIDENCE_FIELDS = (
    "is_c128_playback_boundary_snapshot_active",
    "c128_playback_boundary_snapshot_hit_count",
    "c128_playback_boundary_snapshot_miss_count",
    "c128_playback_boundary_snapshot_steady_reuse_count",
    "c128_playback_boundary_snapshot_boundary_count",
    "c128_playback_boundary_snapshot_lookup_ms_max",
)
C129_PLAYBACK_DEFERRAL_EVIDENCE_FIELD_ALIASES = {
    "is_c129_playback_deferral_active": (
        "is_c129_playback_deferral_active",
    ),
    "c129_playback_snap_candidate_refresh_deferred_count": (
        "c129_playback_snap_candidate_refresh_deferred_count",
        "c129_playback_snapping_candidate_refresh_deferred_count",
        "c129_deferred_snap_candidate_refresh_count",
        "c129_deferred_snapping_refresh_count",
    ),
    "c129_playback_cache_invalidation_deferred_count": (
        "c129_playback_cache_invalidation_deferred_count",
        "c129_playback_cache_rebuild_deferred_count",
        "c129_deferred_cache_rebuild_count",
    ),
    "c129_playback_boundary_analysis_deferred_count": (
        "c129_playback_boundary_analysis_deferred_count",
        "c129_deferred_boundary_analysis_count",
    ),
}
C129_PLAYBACK_DEFERRAL_EVIDENCE_FIELDS = tuple(
    C129_PLAYBACK_DEFERRAL_EVIDENCE_FIELD_ALIASES
)
C106_OVERLAY_OWNERSHIP_EVIDENCE_FIELDS = (
    "c106_overlay_packet_stability_key",
    "c106_dynamic_overlay_count",
    "c106_dynamic_overlay_separated_from_static_signature",
    "c106_static_packet_ignores_dynamic_overlay_position",
)
C110_LOCALIZED_BOUNDARY_VISUAL_TRANSACTION_EVIDENCE_FIELDS = (
    "is_c110_localized_boundary_visual_transaction_active",
    "c110_boundary_visual_transaction_id",
    "c110_boundary_visual_transaction_kind",
    "c110_boundary_visual_transaction_cell_update_count",
    "c110_active_highlight_localized_update_count",
    "c110_active_highlight_previous_subtitle_id",
    "c110_active_highlight_next_subtitle_id",
    "c110_video_state_whole_surface_invalidation_count",
)
C111_ROOT_ACTIVE_SUBTITLE_SUPPRESSION_EVIDENCE_FIELDS = (
    "is_c111_playback_visual_active_subtitle_publish_suppressed",
    "c111_root_active_subtitle_publish_count",
    "c111_root_active_subtitle_publish_suppressed_count",
    "c111_visual_transaction_bus_publish_count",
    "c111_snap_state",
    "c111_snap_tick_budget_ms",
    "c111_boundary_near_visual_transaction_count",
)
C112_BOUNDARY_CPU_OWNER_SELECTION_EVIDENCE_FIELDS = (
    "is_c112_tick_scheduler_evidence_active",
    "is_c112_display_tick_skip_expected_by_pixel_threshold",
    "c112_display_link_tick_rate_hz",
    "c112_visual_publish_rate_hz",
    "c112_target_visual_publish_rate_hz",
    "c112_observed_tick_skip_ratio",
    "c112_expected_tick_skip_ratio",
    "c112_publish_delta_target_ms",
)
C112_BOUNDARY_CPU_OWNER_CANDIDATES = {
    "boundary_tick_skip",
    "overlay_fanout",
    "visible_density",
    "mixed",
    "none",
}
C113_VISIBLE_DENSITY_PRIMITIVE_PRESSURE_EVIDENCE_FIELDS = (
    "is_c113_visible_density_primitive_pressure_evidence_active",
    "c113_visible_density_count",
    "c113_static_primitive_count",
    "c113_primitive_pressure_score",
    "c113_primitive_pressure_violation_count",
    "c113_visible_density_primitive_pressure_owner_candidate",
)
C113_VISIBLE_DENSITY_PRIMITIVE_PRESSURE_OWNER_CANDIDATES = {
    "visible_density",
    "visible_density_static_primitives",
    "static_primitive_pressure",
    "dynamic_primitive_pressure",
    "dynamic_overlay_primitives",
    "primitive_pressure",
    "retained_static_geometry",
    "dense_subtitle_track_primitives",
    "mixed",
    "none",
}
C114_DENSE_SUBTITLE_TRACK_PRIMITIVE_REDUCER_EVIDENCE_FIELD_ALIASES = {
    "is_c114_dense_subtitle_track_primitive_reducer_active": (
        "is_c114_dense_subtitle_track_primitive_reducer_active",
        "is_c114_dense_track_primitive_reducer_active",
        "is_c114_primitive_reducer_active",
    ),
    "c114_interactive_primitive_reduction_count": (
        "c114_interactive_primitive_reduction_count",
        "c114_interactive_subtitle_primitive_reduction_count",
        "c114_interactive_segment_primitive_skipped_count",
    ),
    "c114_chrome_primitive_reduction_count": (
        "c114_chrome_primitive_reduction_count",
        "c114_track_chrome_primitive_reduction_count",
        "c114_chrome_overlay_primitive_skipped_count",
    ),
    "c114_reduced_static_primitive_count": (
        "c114_reduced_static_primitive_count",
        "c114_static_primitive_count_after_reducer",
        "c114_static_primitive_count_after_reduction",
        "c114_static_primitive_count",
    ),
    "c114_static_primitive_pressure_reduction_count": (
        "c114_static_primitive_pressure_reduction_count",
        "c114_static_primitive_reduction_count",
    ),
    "c114_reduced_static_primitive_pressure_score": (
        "c114_reduced_static_primitive_pressure_score",
        "c114_static_primitive_pressure_score_after_reducer",
    ),
    "c114_hit_test_only_primitive_count": (
        "c114_hit_test_only_primitive_count",
        "c114_input_hit_test_only_primitive_count",
    ),
    "c114_input_hit_test_primitive_count": (
        "c114_input_hit_test_primitive_count",
        "c114_preserved_input_hit_test_primitive_count",
    ),
    "c114_input_hit_test_coverage_count": (
        "c114_input_hit_test_coverage_count",
        "c114_preserved_input_hit_test_coverage_count",
    ),
    "c114_input_hit_test_preservation_violation_count": (
        "c114_input_hit_test_preservation_violation_count",
        "c114_input_hit_test_violation_count",
    ),
    "c114_dense_subtitle_track_primitive_reducer_owner_candidate": (
        "c114_dense_subtitle_track_primitive_reducer_owner_candidate",
        "c114_dense_track_primitive_reducer_owner_candidate",
        "c114_primitive_reducer_owner_candidate",
    ),
    "c114_dense_subtitle_track_primitive_reducer_violation_count": (
        "c114_dense_subtitle_track_primitive_reducer_violation_count",
        "c114_dense_track_primitive_reducer_violation_count",
        "c114_primitive_reducer_violation_count",
    ),
}
C114_DENSE_SUBTITLE_TRACK_PRIMITIVE_REDUCER_EVIDENCE_FIELDS = tuple(
    C114_DENSE_SUBTITLE_TRACK_PRIMITIVE_REDUCER_EVIDENCE_FIELD_ALIASES
)
C114_DENSE_SUBTITLE_TRACK_PRIMITIVE_REDUCER_OWNER_CANDIDATES = {
    "dense_subtitle_track_primitives",
    "dense_subtitle_track_primitives_reduced",
    "interactive_primitive_reducer",
    "chrome_primitive_reducer",
    "visible_density_static_primitives",
    "static_primitive_pressure",
    "primitive_pressure",
    "retained_static_geometry",
    "mixed",
    "none",
    "not_active",
}
C137_TRACK_HIT_TEST_OVERLAY_OWNER_CANDIDATES = {
    "track_level_hit_test_overlay",
    "per_segment_hit_test_overlay",
    "none",
}
C107_HOT_EVENT_NAMES = (
    "playhead_time_widget_placement_sample",
    "playback_active_subtitle_synced",
    "timeline_playback_tick_coalescing_budget",
    "timeline_render_packet_sample",
    "playback_performance_sample",
)


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Analyze real-device Taption NLE timeline logs."
    )
    parser.add_argument("--latest", required=True, help="Path to latest.jsonl")
    parser.add_argument("--input", help="Optional path to input.jsonl")
    parser.add_argument(
        "--max-age-seconds",
        type=int,
        default=7200,
        help="Maximum accepted age for the latest app launch/session anchor.",
    )
    parser.add_argument(
        "--require-fresh",
        action="store_true",
        help="Fail if the session anchor is missing, stale, or lacks an id.",
    )
    parser.add_argument(
        "--expected-version",
        help="Fail unless the latest session anchor reports this app version.",
    )
    parser.add_argument(
        "--expected-build",
        help="Fail unless the latest session anchor reports this app build.",
    )
    parser.add_argument(
        "--require-backend",
        choices=("swiftui", "layer", "metal"),
        help="Fail unless render samples use this backend.",
    )
    parser.add_argument(
        "--min-playback-samples",
        type=int,
        default=0,
        help="Fail unless at least this many playing playback samples exist.",
    )
    parser.add_argument(
        "--min-render-packet-samples",
        type=int,
        default=0,
        help="Fail unless at least this many timeline render packet samples exist.",
    )
    parser.add_argument(
        "--min-active-subtitle-projection-reuse-count",
        type=int,
        help=(
            "Fail unless playback budget samples prove at least this many "
            "active-subtitle projection reuses."
        ),
    )
    parser.add_argument(
        "--min-display-fps",
        type=float,
        help="Fail unless display_hz/display_fps evidence reaches this value.",
    )
    parser.add_argument(
        "--require-observer-source-bound",
        action="store_true",
        help="Fail if observer_fps exceeds source fps by more than tolerance.",
    )
    parser.add_argument(
        "--require-display-observer-decoupled",
        action="store_true",
        help=(
            "Fail unless display cadence stays above observer cadence when the "
            "source frame rate is below the display frame rate."
        ),
    )
    parser.add_argument(
        "--source-fps-tolerance",
        type=float,
        default=0.51,
        help="Tolerance for comparing observer_fps against source fps.",
    )
    parser.add_argument(
        "--max-cpu-p95",
        type=float,
        help="Fail when playback CPU p95 is above this threshold.",
    )
    parser.add_argument(
        "--max-frame-drop-count",
        type=int,
        help="Fail when frame-drop event count exceeds this threshold.",
    )
    parser.add_argument(
        "--require-frame-drop-evidence",
        action="store_true",
        help=(
            "Fail unless playback diagnostics include dropped_video_frames or "
            "timeline frame-drop records."
        ),
    )
    parser.add_argument(
        "--max-frame-drop-p95-ms",
        type=float,
        help="Fail when frame-drop p95 exceeds this threshold.",
    )
    parser.add_argument(
        "--require-codec-route",
        action="store_true",
        help="Fail unless a full codec_route_* record exists after launch.",
    )
    parser.add_argument(
        "--require-static-dynamic-render-evidence",
        action="store_true",
        help=(
            "Fail unless a static subtitle render diagnostic proves dynamic "
            "selection/editing state is excluded from the static signature."
        ),
    )
    parser.add_argument(
        "--max-keyboard-hide-events",
        type=int,
        help="Fail when keyboard-hide related events exceed this count.",
    )
    parser.add_argument(
        "--max-focus-acquire-events",
        type=int,
        help="Fail when focus-acquire related events exceed this count.",
    )
    parser.add_argument(
        "--max-cache-rebuild-events",
        type=int,
        help="Fail when static/render cache rebuild events exceed this count.",
    )
    parser.add_argument(
        "--require-cache-rebuild-counter-evidence",
        action="store_true",
        help="Fail unless static/cache rebuild diagnostics are present.",
    )
    parser.add_argument(
        "--max-playback-cache-rebuild-events",
        type=int,
        help="Fail when playing cache rebuild events exceed this count.",
    )
    parser.add_argument(
        "--max-swiftui-publish-events",
        type=int,
        help="Fail when SwiftUI/publish related playback events exceed this count.",
    )
    parser.add_argument(
        "--require-swiftui-publish-counter-evidence",
        action="store_true",
        help="Fail unless playback SwiftUI publish budget diagnostics are present.",
    )
    parser.add_argument(
        "--require-debug-av-only-cpu-probe",
        action="store_true",
        help=(
            "Fail unless swiftui_playback_publish_budget proves that the "
            "DEBUG AV-only CPU probe ran at least once."
        ),
    )
    parser.add_argument(
        "--require-timeline-playback-tick-coalescing",
        action="store_true",
        help=(
            "Fail unless timeline playback tick coalescing budget diagnostics "
            "prove nonzero skip and dispatch counts."
        ),
    )
    parser.add_argument(
        "--require-touch-latency-evidence",
        action="store_true",
        help="Fail unless input logs include touch latency diagnostics.",
    )
    parser.add_argument(
        "--require-touch-drag-summary-evidence",
        action="store_true",
        help="Fail unless input logs include a current-session touch drag summary.",
    )
    parser.add_argument(
        "--require-touch-drag-summary-detail-fields",
        "--require-compact-touch-drag-summary-fields",
        dest="require_touch_drag_summary_detail_fields",
        action="store_true",
        help=(
            "Fail unless current-session touch drag summaries include the compact "
            "diagnostic fields needed for UI latency triage."
        ),
    )
    parser.add_argument(
        "--require-touch-drag-retained-render-packet-evidence",
        action="store_true",
        help=(
            "Fail unless a current-session touch drag window overlaps retained "
            "timeline render packet samples with cache-hit evidence."
        ),
    )
    parser.add_argument(
        "--require-timeline-visible-follow-evidence",
        action="store_true",
        help=(
            "Fail unless input logs include timeline_visible_follow_sample records "
            "proving the navigation focus and scroll-follow owner moved with a scrub."
        ),
    )
    parser.add_argument(
        "--require-xcui-touch-keyboard-edit-proof",
        action="store_true",
        help=(
            "Fail unless input logs prove the XCUITest touch proof edited text, "
            "dragged the trackpad while preserving keyboard editing, followed the "
            "visible timeline owner, and explicitly dismissed the keyboard."
        ),
    )
    parser.add_argument(
        "--require-xcui-edit-l-handle-proof",
        action="store_true",
        help=(
            "Fail unless latest logs prove the physical-device XCUITest hit and "
            "dragged the landscape edit-mode bottom-left L-handle."
        ),
    )
    parser.add_argument(
        "--require-xcui-multitouch-pinch-proof",
        action="store_true",
        help=(
            "Fail unless input logs prove the physical-device XCUITest produced "
            "a real multi-touch pinch on the timeline trackpad."
        ),
    )
    parser.add_argument(
        "--require-xcui-subtitle-boundary-handle-proof",
        action="store_true",
        help="Fail unless input logs prove subtitle boundary handle drag evidence.",
    )
    parser.add_argument(
        "--require-xcui-trackpad-two-finger-slice-proof",
        action="store_true",
        help="Fail unless input logs prove trackpad two-finger slice evidence.",
    )
    parser.add_argument(
        "--require-xcui-trackpad-two-finger-slice-replay-source",
        action="store_true",
        help="Fail unless trackpad two-finger slice evidence is explicitly labeled as internal replay.",
    )
    parser.add_argument(
        "--require-xcui-trackpad-two-finger-slice-replay-proof",
        action="store_true",
        help="Fail unless internal replay logs prove the trackpad two-finger slice chain.",
    )
    parser.add_argument(
        "--require-touch-window-playback-state-split",
        action="store_true",
        help=(
            "Fail unless touch-window diagnostics include both playing and "
            "stopped windows with explicit touch_window_kind."
        ),
    )
    parser.add_argument(
        "--max-timeline-visible-follow-dispatch-ms",
        type=float,
        help="Fail when timeline visible follow dispatch exceeds this threshold.",
    )
    parser.add_argument(
        "--require-stt-prewarm-touch-overlap",
        "--require-stt-prewarm-touch-drag-overlap",
        "--require-prewarm-drag-overlap",
        dest="require_stt_prewarm_touch_overlap",
        action="store_true",
        help=(
            "Fail unless a completed STT prewarm window overlaps a current-session "
            "touch drag summary window."
        ),
    )
    parser.add_argument(
        "--min-stt-prewarm-touch-overlap-ms",
        "--min-prewarm-drag-overlap-ms",
        dest="min_stt_prewarm_touch_overlap_ms",
        type=float,
        default=0.0,
        help="Minimum required overlap between STT prewarm and touch drag windows.",
    )
    parser.add_argument(
        "--require-boundary-recomputation-summary-evidence",
        "--require-boundary-adjustment-summary-evidence",
        dest="require_boundary_recomputation_summary_evidence",
        action="store_true",
        help="Fail unless latest logs include a boundary-drag recomputation summary.",
    )
    parser.add_argument(
        "--max-boundary-recomputation-ms",
        "--max-recomputation-latency-ms",
        dest="max_boundary_recomputation_ms",
        type=float,
        help="Fail when boundary recomputation summary max latency exceeds this threshold.",
    )
    parser.add_argument(
        "--max-touch-first-preview-p95-ms",
        "--max-trackpad-first-preview-p95-ms",
        dest="max_touch_first_preview_p95_ms",
        type=float,
        help="Fail when touch-down to first preview p95 exceeds this threshold.",
    )
    parser.add_argument(
        "--max-touch-mode-lock-p95-ms",
        "--max-trackpad-first-mode-lock-p95-ms",
        dest="max_touch_mode_lock_p95_ms",
        type=float,
        help="Fail when touch-down to gesture intent lock p95 exceeds this threshold.",
    )
    parser.add_argument(
        "--min-subtitle-count",
        type=int,
        default=0,
        help="Fail unless subtitle_count/ui_subtitle_count evidence reaches this value.",
    )
    parser.add_argument(
        "--require-dense-paired-subtitles",
        action="store_true",
        help="Fail unless paired SRT evidence was loaded instead of synthetic subtitles.",
    )
    parser.add_argument(
        "--expected-magnetic-snapping",
        choices=("true", "false", "on", "off", "1", "0"),
        help="Fail unless effective magnet snapping evidence matches this state.",
    )
    parser.add_argument(
        "--min-boundary-crossings",
        type=int,
        default=0,
        help="Fail unless playback_active_subtitle_synced crosses this many segment boundaries.",
    )
    parser.add_argument(
        "--require-c103-visible-range-filtering-evidence",
        "--require-c103-evidence",
        dest="require_c103_visible_range_filtering_evidence",
        action="store_true",
        help=(
            "Fail unless current-session logs include the C103 visible-range "
            "subtitle render-node filtering evidence fields."
        ),
    )
    parser.add_argument(
        "--max-visible-subtitle-render-node-count",
        type=float,
        help="Fail when visible subtitle render-node count exceeds this threshold.",
    )
    parser.add_argument(
        "--min-subtitle-render-node-skipped-count",
        type=float,
        help="Fail unless skipped subtitle render-node count reaches this threshold.",
    )
    parser.add_argument(
        "--require-c104-retained-render-packet-evidence",
        "--require-c104-evidence",
        dest="require_c104_retained_render_packet_evidence",
        action="store_true",
        help=(
            "Fail unless current-session render packet logs include the C104 "
            "retained render-window and stable packet signature evidence fields."
        ),
    )
    parser.add_argument(
        "--require-c105-text-layout-measurement-evidence",
        "--require-c105-evidence",
        dest="require_c105_text_layout_measurement_evidence",
        action="store_true",
        help=(
            "Fail unless current-session logs include the C105 text/layout "
            "measurement evidence fields emitted by render packet or adjacent "
            "automation events."
        ),
    )
    parser.add_argument(
        "--min-c105-text-measurement-static-block-count",
        type=float,
        default=None,
        help=(
            "Fail unless C105 text/layout measurement evidence includes at "
            "least this many static text blocks."
        ),
    )
    parser.add_argument(
        "--min-c105-text-measurement-line-count",
        type=float,
        default=None,
        help=(
            "Fail unless C105 text/layout measurement evidence includes at "
            "least this many visible text lines."
        ),
    )
    parser.add_argument(
        "--min-c105-text-measurement-character-count",
        type=float,
        default=None,
        help=(
            "Fail unless C105 text/layout measurement evidence includes at "
            "least this many visible text characters."
        ),
    )
    parser.add_argument(
        "--require-c115-text-measurement-cache-evidence",
        "--require-c105b-text-measurement-cache-evidence",
        "--require-c105b-visible-text-cache-evidence",
        dest="require_c115_text_measurement_cache_evidence",
        action="store_true",
        help=(
            "Fail unless current-session logs include C115/C105b visible-text "
            "measurement cache hit/miss evidence."
        ),
    )
    parser.add_argument(
        "--min-c115-text-measurement-cache-hit-count",
        "--min-c105b-text-measurement-cache-hit-count",
        "--min-c105b-visible-text-cache-hit-count",
        dest="min_c115_text_measurement_cache_hit_count",
        type=float,
        default=None,
        help="Fail unless C115/C105b text measurement cache hits reach this count.",
    )
    parser.add_argument(
        "--min-c115-playback-text-measurement-cache-hit-count",
        "--min-c105b-playback-text-measurement-cache-hit-count",
        "--min-c105b-playback-visible-text-cache-hit-count",
        dest="min_c115_playback_text_measurement_cache_hit_count",
        type=float,
        default=None,
        help=(
            "Fail unless playback C115/C105b text measurement cache hits "
            "reach this count."
        ),
    )
    parser.add_argument(
        "--max-c115-text-measurement-cache-miss-count",
        "--max-c105b-text-measurement-cache-miss-count",
        "--max-c105b-visible-text-cache-miss-count",
        dest="max_c115_text_measurement_cache_miss_count",
        type=float,
        default=None,
        help="Fail when C115/C105b text measurement cache misses exceed this count.",
    )
    parser.add_argument(
        "--max-c115-playback-text-measurement-cache-miss-count",
        "--max-c105b-playback-text-measurement-cache-miss-count",
        "--max-c105b-playback-visible-text-cache-miss-count",
        dest="max_c115_playback_text_measurement_cache_miss_count",
        type=float,
        default=None,
        help=(
            "Fail when playback C115/C105b text measurement cache misses "
            "exceed this count."
        ),
    )
    parser.add_argument(
        "--require-c116-retained-static-text-layer-evidence",
        "--require-c116-retained-static-text-raster-layer-evidence",
        dest="require_c116_retained_static_text_layer_evidence",
        action="store_true",
        help=(
            "Fail unless current-session logs include C116 retained static "
            "subtitle text raster-layer evidence."
        ),
    )
    parser.add_argument(
        "--min-c116-retained-static-text-layer-primitive-count",
        "--min-c116-static-text-raster-layer-primitive-count",
        dest="min_c116_retained_static_text_layer_primitive_count",
        type=float,
        default=None,
        help=(
            "Fail unless C116 retained static text layer primitives reach "
            "this count."
        ),
    )
    parser.add_argument(
        "--max-c116-swiftui-static-text-body-count",
        "--max-c116-static-text-swiftui-text-block-count",
        dest="max_c116_swiftui_static_text_body_count",
        type=float,
        default=None,
        help="Fail when C116 remaining SwiftUI static text bodies exceed this count.",
    )
    parser.add_argument(
        "--min-c116-playback-static-text-raster-layer-cache-hit-count",
        dest="min_c116_playback_static_text_raster_layer_cache_hit_count",
        type=float,
        default=None,
        help=(
            "Fail unless playback C116 static text raster-layer cache hits "
            "reach this count."
        ),
    )
    parser.add_argument(
        "--max-c116-playback-static-text-raster-layer-cache-miss-count",
        dest="max_c116_playback_static_text_raster_layer_cache_miss_count",
        type=float,
        default=None,
        help="Fail when playback C116 static text raster cache misses exceed this count.",
    )
    parser.add_argument(
        "--max-c116-playback-static-text-raster-layer-rebuild-count",
        dest="max_c116_playback_static_text_raster_layer_rebuild_count",
        type=float,
        default=None,
        help="Fail when playback C116 static text raster rebuilds exceed this count.",
    )
    parser.add_argument(
        "--max-c116-playback-static-text-raster-layer-fallback-render-count",
        dest="max_c116_playback_static_text_raster_layer_fallback_render_count",
        type=float,
        default=None,
        help="Fail when playback C116 static text raster fallback renders exceed this count.",
    )
    parser.add_argument(
        "--max-c116-playback-static-text-raster-layer-stability-key-changes",
        dest="max_c116_playback_static_text_raster_layer_stability_key_changes",
        type=float,
        default=None,
        help=(
            "Fail when C116 static text raster-layer stability key changes "
            "during playback exceed this count."
        ),
    )
    parser.add_argument(
        "--require-c117-boundary-position-publish-reducer-evidence",
        "--require-c117-boundary-publish-evidence",
        dest="require_c117_boundary_position_publish_reducer_evidence",
        action="store_true",
        help=(
            "Fail unless current-session logs include C117 boundary position "
            "publish reducer evidence."
        ),
    )
    parser.add_argument(
        "--min-c117-boundary-position-publish-suppressed-count",
        dest="min_c117_boundary_position_publish_suppressed_count",
        type=float,
        default=None,
        help="Fail unless C117 suppresses at least this many boundary position publishes.",
    )
    parser.add_argument(
        "--max-c117-boundary-position-publish-sent-count",
        dest="max_c117_boundary_position_publish_sent_count",
        type=float,
        default=None,
        help="Fail when C117 boundary position publish sends exceed this count.",
    )
    parser.add_argument(
        "--max-c117-playback-position-publish-count",
        dest="max_c117_playback_position_publish_count",
        type=float,
        default=None,
        help="Fail when C117 playback position publish count exceeds this count.",
    )
    parser.add_argument(
        "--require-c117-render-clock-surface-evidence",
        dest="require_c117_render_clock_surface_evidence",
        action="store_true",
        help="Fail unless timeline render-clock C117 surface evidence is present.",
    )
    parser.add_argument(
        "--require-c117-compositor-attribution-evidence",
        "--require-c117-compositor-evidence",
        dest="require_c117_compositor_attribution_evidence",
        action="store_true",
        help="Fail unless render packets include C117 compositor attribution evidence.",
    )
    parser.add_argument(
        "--max-c117-compositor-stability-key-changes",
        dest="max_c117_compositor_stability_key_changes",
        type=float,
        default=None,
        help="Fail when C117 compositor stability key changes during playback exceed this count.",
    )
    parser.add_argument(
        "--require-c118-high-zoom-render-clock-budget-evidence",
        dest="require_c118_high_zoom_render_clock_budget_evidence",
        action="store_true",
        help="Fail unless current-session logs include C118 high-zoom render-clock budget evidence.",
    )
    parser.add_argument(
        "--min-c118-high-zoom-scale",
        dest="min_c118_high_zoom_scale",
        type=float,
        default=None,
        help="Fail unless C118 evidence was captured at or above this timeline zoom scale.",
    )
    parser.add_argument(
        "--max-c118-render-clock-publish-rate-hz",
        dest="max_c118_render_clock_publish_rate_hz",
        type=float,
        default=None,
        help="Fail when C118 render-clock publish rate exceeds this threshold.",
    )
    parser.add_argument(
        "--require-c119-static-text-surface-cache-evidence",
        dest="require_c119_static_text_surface_cache_evidence",
        action="store_true",
        help="Fail unless current-session logs include C119 static text surface cache evidence.",
    )
    parser.add_argument(
        "--max-c119-static-text-composited-draw-count",
        dest="max_c119_static_text_composited_draw_count",
        type=float,
        default=None,
        help="Fail when C119 composited static text draw count exceeds this threshold.",
    )
    parser.add_argument(
        "--min-c119-static-text-tile-draw-reduction-count",
        dest="min_c119_static_text_tile_draw_reduction_count",
        type=float,
        default=None,
        help="Fail unless C119 static text tile draw reduction reaches this count.",
    )
    parser.add_argument(
        "--min-c119-static-text-tile-draw-reduction-ratio",
        dest="min_c119_static_text_tile_draw_reduction_ratio",
        type=float,
        default=None,
        help="Fail unless C119 static text tile draw reduction ratio reaches this value.",
    )
    parser.add_argument(
        "--max-c119-playback-static-text-surface-cache-miss-count",
        dest="max_c119_playback_static_text_surface_cache_miss_count",
        type=float,
        default=None,
        help="Fail when playback C119 static text surface cache misses exceed this count.",
    )
    parser.add_argument(
        "--max-c119-playback-static-text-surface-cache-rebuild-count",
        dest="max_c119_playback_static_text_surface_cache_rebuild_count",
        type=float,
        default=None,
        help="Fail when playback C119 static text surface cache rebuilds exceed this count.",
    )
    parser.add_argument(
        "--max-c119-playback-static-text-surface-cache-fallback-render-count",
        dest="max_c119_playback_static_text_surface_cache_fallback_render_count",
        type=float,
        default=None,
        help="Fail when playback C119 static text surface fallback renders exceed this count.",
    )
    parser.add_argument(
        "--max-c119-static-text-surface-stability-key-changes",
        dest="max_c119_static_text_surface_stability_key_changes",
        type=float,
        default=None,
        help="Fail when C119 static text surface stability key changes during playback exceed this count.",
    )
    parser.add_argument(
        "--require-c120-viewport-overdraw-evidence",
        dest="require_c120_viewport_overdraw_evidence",
        action="store_true",
        help="Fail unless current-session logs include C120 viewport overdraw attribution evidence.",
    )
    parser.add_argument(
        "--min-c120-content-to-viewport-width-ratio",
        dest="min_c120_content_to_viewport_width_ratio",
        type=float,
        default=None,
        help="Fail unless C120 content-to-viewport width ratio reaches this value.",
    )
    parser.add_argument(
        "--min-c120-full-width-layer-draw-area-ratio",
        dest="min_c120_full_width_layer_draw_area_ratio",
        type=float,
        default=None,
        help="Fail unless C120 full-width layer draw-area ratio reaches this value.",
    )
    parser.add_argument(
        "--require-c121-viewport-layer-clipping-evidence",
        dest="require_c121_viewport_layer_clipping_evidence",
        action="store_true",
        help="Fail unless current-session logs include C121 viewport layer clipping evidence.",
    )
    parser.add_argument(
        "--min-c121-layer-width-reduction-ratio",
        dest="min_c121_layer_width_reduction_ratio",
        type=float,
        default=None,
        help="Fail unless C121 layer width reduction ratio reaches this value.",
    )
    parser.add_argument(
        "--min-c121-full-width-draw-area-reduction-ratio",
        dest="min_c121_full_width_draw_area_reduction_ratio",
        type=float,
        default=None,
        help="Fail unless C121 full-width draw-area reduction ratio reaches this value.",
    )
    parser.add_argument(
        "--max-c121-full-width-timeline-layer-count-after",
        dest="max_c121_full_width_timeline_layer_count_after",
        type=float,
        default=None,
        help="Fail when C121 post-clipping full-width timeline layer count exceeds this value.",
    )
    parser.add_argument(
        "--max-c121-viewport-layer-draw-area-ratio",
        dest="max_c121_viewport_layer_draw_area_ratio",
        type=float,
        default=None,
        help="Fail when C121 viewport layer draw-area ratio exceeds this value.",
    )
    parser.add_argument(
        "--min-c121-visible-content-coverage-ratio",
        dest="min_c121_visible_content_coverage_ratio",
        type=float,
        default=None,
        help="Fail unless C121 visible content coverage ratio reaches this value.",
    )
    parser.add_argument(
        "--min-c121-viewport-layer-clipping-active-record-ratio",
        dest="min_c121_viewport_layer_clipping_active_record_ratio",
        type=float,
        default=None,
        help="Fail unless the C121 active-record ratio reaches this value.",
    )
    parser.add_argument(
        "--require-c122-static-canvas-paint-cache-attribution-evidence",
        dest="require_c122_static_canvas_paint_cache_attribution_evidence",
        action="store_true",
        help="Fail unless current-session logs include C122 static canvas paint/cache attribution evidence.",
    )
    parser.add_argument(
        "--min-c122-playback-static-canvas-source-fill-primitive-count",
        dest="min_c122_playback_static_canvas_source_fill_primitive_count",
        type=float,
        default=None,
        help="Fail unless C122 playback source fill primitive count reaches this value.",
    )
    parser.add_argument(
        "--min-c122-playback-static-canvas-painted-fill-primitive-count",
        dest="min_c122_playback_static_canvas_painted_fill_primitive_count",
        type=float,
        default=None,
        help="Fail unless C122 playback painted fill primitive count reaches this value.",
    )
    parser.add_argument(
        "--max-c122-playback-static-canvas-painted-fill-primitive-count",
        dest="max_c122_playback_static_canvas_painted_fill_primitive_count",
        type=float,
        default=None,
        help="Fail when C122 playback painted fill primitive count exceeds this value.",
    )
    parser.add_argument(
        "--min-c122-static-canvas-fill-paint-reduction-count",
        dest="min_c122_static_canvas_fill_paint_reduction_count",
        type=float,
        default=None,
        help="Fail unless C122 static canvas fill paint reduction count reaches this value.",
    )
    parser.add_argument(
        "--min-c122-static-canvas-fill-paint-reduction-ratio",
        dest="min_c122_static_canvas_fill_paint_reduction_ratio",
        type=float,
        default=None,
        help="Fail unless C122 static canvas fill paint reduction ratio reaches this value.",
    )
    parser.add_argument(
        "--min-c122-playback-static-canvas-cache-hit-count",
        dest="min_c122_playback_static_canvas_cache_hit_count",
        type=float,
        default=None,
        help="Fail unless C122 playback static canvas cache hit count reaches this value.",
    )
    parser.add_argument(
        "--max-c122-playback-static-canvas-cache-miss-count",
        dest="max_c122_playback_static_canvas_cache_miss_count",
        type=float,
        default=None,
        help="Fail when C122 playback static canvas cache miss count exceeds this value.",
    )
    parser.add_argument(
        "--max-c122-playback-static-canvas-cache-rebuild-count",
        dest="max_c122_playback_static_canvas_cache_rebuild_count",
        type=float,
        default=None,
        help="Fail when C122 playback static canvas cache rebuild count exceeds this value.",
    )
    parser.add_argument(
        "--max-c122-playback-static-canvas-cache-fallback-render-count",
        dest="max_c122_playback_static_canvas_cache_fallback_render_count",
        type=float,
        default=None,
        help="Fail when C122 playback static canvas cache fallback render count exceeds this value.",
    )
    parser.add_argument(
        "--max-c122-static-canvas-cache-stability-key-changes",
        dest="max_c122_static_canvas_cache_stability_key_changes",
        type=float,
        default=None,
        help="Fail when C122 static canvas cache stability key changes during playback exceed this count.",
    )
    parser.add_argument(
        "--min-c122-static-canvas-paint-cache-active-record-ratio",
        dest="min_c122_static_canvas_paint_cache_active_record_ratio",
        type=float,
        default=None,
        help="Fail unless C122 active-record ratio reaches this value.",
    )
    parser.add_argument(
        "--require-c123-viewport-static-canvas-surface-pruning-evidence",
        dest="require_c123_viewport_static_canvas_surface_pruning_evidence",
        action="store_true",
        help="Fail unless current-session logs include C123 viewport static canvas surface pruning evidence.",
    )
    parser.add_argument(
        "--min-c123-playback-static-canvas-resolved-surface-count",
        dest="min_c123_playback_static_canvas_resolved_surface_count",
        type=float,
        default=None,
        help="Fail unless C123 playback resolved static canvas surface count reaches this value.",
    )
    parser.add_argument(
        "--max-c123-playback-static-canvas-drawn-surface-count",
        dest="max_c123_playback_static_canvas_drawn_surface_count",
        type=float,
        default=None,
        help="Fail when C123 playback drawn static canvas surface count exceeds this value.",
    )
    parser.add_argument(
        "--min-c123-playback-static-canvas-drawn-surface-count",
        dest="min_c123_playback_static_canvas_drawn_surface_count",
        type=float,
        default=None,
        help="Fail unless C123 playback drawn static canvas surface count reaches this value.",
    )
    parser.add_argument(
        "--min-c123-static-canvas-pruned-surface-count",
        dest="min_c123_static_canvas_pruned_surface_count",
        type=float,
        default=None,
        help="Fail unless C123 pruned static canvas surface count reaches this value.",
    )
    parser.add_argument(
        "--min-c123-static-canvas-surface-pruned-ratio",
        dest="min_c123_static_canvas_surface_pruned_ratio",
        type=float,
        default=None,
        help="Fail unless C123 static canvas surface pruning ratio reaches this value.",
    )
    parser.add_argument(
        "--min-c123-viewport-static-canvas-surface-pruning-active-record-ratio",
        dest="min_c123_viewport_static_canvas_surface_pruning_active_record_ratio",
        type=float,
        default=None,
        help="Fail unless the C123 active-record ratio reaches this value.",
    )
    parser.add_argument(
        "--require-c124-viewport-static-text-surface-pruning-evidence",
        dest="require_c124_viewport_static_text_surface_pruning_evidence",
        action="store_true",
        help="Fail unless current-session logs include C124 viewport static text surface pruning evidence.",
    )
    parser.add_argument(
        "--min-c124-playback-static-text-resolved-surface-count",
        dest="min_c124_playback_static_text_resolved_surface_count",
        type=float,
        default=None,
        help="Fail unless C124 playback resolved static text surface count reaches this value.",
    )
    parser.add_argument(
        "--min-c124-playback-static-text-drawn-surface-count",
        dest="min_c124_playback_static_text_drawn_surface_count",
        type=float,
        default=None,
        help="Fail unless C124 playback drawn static text surface count reaches this value.",
    )
    parser.add_argument(
        "--max-c124-playback-static-text-drawn-surface-count",
        dest="max_c124_playback_static_text_drawn_surface_count",
        type=float,
        default=None,
        help="Fail when C124 playback drawn static text surface count exceeds this value.",
    )
    parser.add_argument(
        "--min-c124-static-text-pruned-surface-count",
        dest="min_c124_static_text_pruned_surface_count",
        type=float,
        default=None,
        help="Fail unless C124 pruned static text surface count reaches this value.",
    )
    parser.add_argument(
        "--min-c124-static-text-surface-pruned-ratio",
        dest="min_c124_static_text_surface_pruned_ratio",
        type=float,
        default=None,
        help="Fail unless C124 static text surface pruning ratio reaches this value.",
    )
    parser.add_argument(
        "--min-c124-viewport-static-text-surface-pruning-active-record-ratio",
        dest="min_c124_viewport_static_text_surface_pruning_active_record_ratio",
        type=float,
        default=None,
        help="Fail unless the C124 active-record ratio reaches this value.",
    )
    parser.add_argument(
        "--require-c125-viewport-static-text-source-pruning-evidence",
        dest="require_c125_viewport_static_text_source_pruning_evidence",
        action="store_true",
        help="Fail unless current-session logs include C125 viewport static text source pruning evidence.",
    )
    parser.add_argument(
        "--min-c125-playback-static-text-baseline-source-block-count",
        dest="min_c125_playback_static_text_baseline_source_block_count",
        type=float,
        default=None,
        help="Fail unless C125 playback baseline static text source block count reaches this value.",
    )
    parser.add_argument(
        "--max-c125-playback-static-text-prepared-source-block-count",
        dest="max_c125_playback_static_text_prepared_source_block_count",
        type=float,
        default=None,
        help="Fail when C125 playback prepared static text source block count exceeds this value.",
    )
    parser.add_argument(
        "--min-c125-static-text-source-block-skipped-count",
        dest="min_c125_static_text_source_block_skipped_count",
        type=float,
        default=None,
        help="Fail unless C125 skipped static text source block count reaches this value.",
    )
    parser.add_argument(
        "--min-c125-static-text-source-block-skipped-ratio",
        dest="min_c125_static_text_source_block_skipped_ratio",
        type=float,
        default=None,
        help="Fail unless C125 static text source block skipped ratio reaches this value.",
    )
    parser.add_argument(
        "--min-c125-viewport-static-text-source-pruning-active-record-ratio",
        dest="min_c125_viewport_static_text_source_pruning_active_record_ratio",
        type=float,
        default=None,
        help="Fail unless the C125 active-record ratio reaches this value.",
    )
    parser.add_argument(
        "--require-c132-retained-visible-window-layout-cache-evidence",
        dest="require_c132_retained_visible_window_layout_cache_evidence",
        action="store_true",
        help="Fail unless current-session render packets include C132 retained visible-window layout cache evidence.",
    )
    parser.add_argument(
        "--min-c132-retained-visible-window-layout-cache-active-record-ratio",
        dest="min_c132_retained_visible_window_layout_cache_active_record_ratio",
        type=float,
        default=None,
        help="Fail unless the C132 active-record ratio reaches this value.",
    )
    parser.add_argument(
        "--min-c132-playback-retained-visible-window-layout-cache-lookup-count",
        dest="min_c132_playback_retained_visible_window_layout_cache_lookup_count",
        type=float,
        default=None,
        help="Fail unless C132 playback layout-cache lookup count reaches this value.",
    )
    parser.add_argument(
        "--min-c132-playback-retained-visible-window-layout-cache-hit-count",
        dest="min_c132_playback_retained_visible_window_layout_cache_hit_count",
        type=float,
        default=None,
        help="Fail unless C132 playback layout-cache hit count reaches this value.",
    )
    parser.add_argument(
        "--max-c132-playback-retained-visible-window-layout-cache-miss-count",
        dest="max_c132_playback_retained_visible_window_layout_cache_miss_count",
        type=float,
        default=None,
        help="Fail when C132 playback layout-cache miss count exceeds this value.",
    )
    parser.add_argument(
        "--min-c132-playback-retained-visible-window-layout-cache-block-count",
        dest="min_c132_playback_retained_visible_window_layout_cache_block_count",
        type=float,
        default=None,
        help="Fail unless C132 playback layout-cache block count reaches this value.",
    )
    parser.add_argument(
        "--min-c132-playback-retained-visible-window-layout-cache-frame-span",
        dest="min_c132_playback_retained_visible_window_layout_cache_frame_span",
        type=float,
        default=None,
        help="Fail unless C132 playback retained-window frame span reaches this value.",
    )
    parser.add_argument(
        "--require-c106-overlay-ownership-evidence",
        "--require-c106-evidence",
        dest="require_c106_overlay_ownership_evidence",
        action="store_true",
        help=(
            "Fail unless current-session render packet or adjacent overlay "
            "sample events include the C106 overlay ownership evidence fields."
        ),
    )
    parser.add_argument(
        "--require-c107-diagnostics-io-budget-evidence",
        "--require-c107-evidence",
        dest="require_c107_diagnostics_io_budget_evidence",
        action="store_true",
        help=(
            "Fail unless current-session logs can summarize C107 diagnostics "
            "I/O event rate, file size, and hot-event counts."
        ),
    )
    parser.add_argument(
        "--max-c107-records-per-second",
        type=float,
        help="Fail when current-session automation records/sec exceeds this threshold.",
    )
    parser.add_argument(
        "--max-c107-latest-file-bytes",
        type=int,
        help="Fail when the automation latest.jsonl file exceeds this byte size.",
    )
    parser.add_argument(
        "--max-c107-hot-event-rate",
        type=float,
        help=(
            "Fail when any C107 hot automation event exceeds this per-second "
            "current-session rate."
        ),
    )
    parser.add_argument(
        "--require-c107b-publish-coalescing-evidence",
        "--require-c107b-evidence",
        dest="require_c107b_publish_coalescing_evidence",
        action="store_true",
        help=(
            "Fail unless current-session logs include C107b playhead-widget "
            "diagnostic coalescing and selected-subtitle publish coalescing fields."
        ),
    )
    parser.add_argument(
        "--max-c107b-playhead-widget-rate",
        type=float,
        help="Fail when playhead_time_widget_placement_sample/sec exceeds this threshold.",
    )
    parser.add_argument(
        "--require-playhead-widget-width-contract",
        action="store_true",
        help="Fail unless playhead placement logs include the active width contract marker.",
    )
    parser.add_argument(
        "--require-playhead-widget-position-source-contract",
        action="store_true",
        help=(
            "Fail unless playhead placement logs prove widgets use the visible "
            "playhead position source."
        ),
    )
    parser.add_argument(
        "--max-c107b-active-subtitle-sync-rate",
        type=float,
        help="Fail when playback_active_subtitle_synced/sec exceeds this threshold.",
    )
    parser.add_argument(
        "--max-dense-playback-active-subtitle-syncs-per-boundary",
        type=float,
        help=(
            "Fail when current-session playback_active_subtitle_synced emissions "
            "per subtitle boundary crossing exceed this threshold."
        ),
    )
    parser.add_argument(
        "--require-c127-active-subtitle-sync-diagnostic-coalescing-evidence",
        "--require-c127-active-sync-diagnostic-evidence",
        dest="require_c127_active_subtitle_sync_diagnostic_coalescing_evidence",
        action="store_true",
        help=(
            "Fail unless playback budget samples prove active-subtitle sync "
            "diagnostics used compact payloads while preserving boundary records."
        ),
    )
    parser.add_argument(
        "--min-c127-active-subtitle-sync-diagnostic-compact-payload-count",
        type=int,
        help=(
            "Fail unless active-subtitle sync diagnostics used at least this "
            "many compact payload records."
        ),
    )
    parser.add_argument(
        "--require-c128-playback-boundary-snapshot-evidence",
        "--require-c128-evidence",
        dest="require_c128_playback_boundary_snapshot_evidence",
        action="store_true",
        help=(
            "Fail unless playback sync or publish budget logs include C128 "
            "playback boundary snapshot evidence fields."
        ),
    )
    parser.add_argument(
        "--min-c128-playback-boundary-snapshot-hit-count",
        type=int,
        help="Fail unless C128 playback boundary snapshot hit count reaches this value.",
    )
    parser.add_argument(
        "--min-c128-playback-boundary-snapshot-hit-ratio",
        type=float,
        help="Fail unless C128 playback boundary snapshot hit ratio reaches this value.",
    )
    parser.add_argument(
        "--min-c128-playback-boundary-snapshot-steady-reuse-count",
        type=int,
        help=(
            "Fail unless C128 steady playback reused the active-subtitle "
            "projection fast path at least this many times."
        ),
    )
    parser.add_argument(
        "--min-c128-playback-boundary-snapshot-fast-path-ratio",
        type=float,
        help=(
            "Fail unless C128 steady reuse accounts for at least this share of "
            "steady playback snapshot attempts."
        ),
    )
    parser.add_argument(
        "--max-c128-playback-boundary-snapshot-miss-count",
        type=int,
        help="Fail when C128 playback boundary snapshot miss count exceeds this value.",
    )
    parser.add_argument(
        "--min-c128-playback-boundary-snapshot-boundary-count",
        type=int,
        help="Fail unless C128 playback boundary snapshot boundary count reaches this value.",
    )
    parser.add_argument(
        "--max-c128-playback-boundary-snapshot-lookup-ms",
        type=float,
        help="Fail when C128 playback boundary snapshot lookup max ms exceeds this value.",
    )
    parser.add_argument(
        "--require-c129-playback-deferral-evidence",
        "--require-c129-evidence",
        dest="require_c129_playback_deferral_evidence",
        action="store_true",
        help=(
            "Fail unless playback logs include C129 policy fields for "
            "deferrable snap candidate refresh, cache invalidation, and "
            "boundary analysis work while playback is active."
        ),
    )
    parser.add_argument(
        "--min-c129-playback-snap-candidate-refresh-deferred-count",
        type=int,
        help=(
            "Fail unless C129 snap candidate refresh deferrals reach this count."
        ),
    )
    parser.add_argument(
        "--min-c129-playback-cache-invalidation-deferred-count",
        type=int,
        help=(
            "Fail unless C129 cache invalidation/rebuild deferrals reach this count."
        ),
    )
    parser.add_argument(
        "--min-c129-playback-boundary-analysis-deferred-count",
        type=int,
        help="Fail unless C129 boundary analysis deferrals reach this count.",
    )
    parser.add_argument(
        "--require-c108-boundary-transaction-evidence",
        "--require-c108-evidence",
        dest="require_c108_boundary_transaction_evidence",
        action="store_true",
        help=(
            "Fail unless subtitle boundary crossings have nearby C108 UI/update "
            "budget evidence: active sync, playhead widget, render packet, CPU, "
            "tick budget, publish budget, and frame-drop counter records."
        ),
    )
    parser.add_argument(
        "--c108-boundary-window-ms",
        type=float,
        default=250.0,
        help="Time window around each boundary crossing used for C108 correlation.",
    )
    parser.add_argument(
        "--min-c108-boundary-correlation-ratio",
        type=float,
        default=1.0,
        help=(
            "Fail when any C108 nearby evidence stream covers less than this "
            "fraction of boundary crossings."
        ),
    )
    parser.add_argument(
        "--max-c108-boundary-tick-skip-count",
        type=float,
        help="Fail when C108 boundary-nearby tick skip count exceeds this threshold.",
    )
    parser.add_argument(
        "--max-c108-boundary-swiftui-publish-events",
        type=float,
        help="Fail when C108 boundary-nearby SwiftUI publish events exceed this threshold.",
    )
    parser.add_argument(
        "--max-c108-boundary-playback-position-publishes",
        type=float,
        help="Fail when C108 boundary-nearby playback position publishes exceed this threshold.",
    )
    parser.add_argument(
        "--max-c108-boundary-cpu-p95",
        type=float,
        help="Fail when C108 boundary-nearby CPU p95 exceeds this threshold.",
    )
    parser.add_argument(
        "--require-c109-boundary-reducer-evidence",
        "--require-c109-evidence",
        dest="require_c109_boundary_reducer_evidence",
        action="store_true",
        help=(
            "Fail unless C108-correlated boundary windows include the C109 "
            "reducer budget streams for playback position publishes and "
            "timeline tick-skip bursts."
        ),
    )
    parser.add_argument(
        "--max-c109-boundary-playback-position-publish-count",
        type=float,
        help=(
            "Fail when C109 boundary-near playback_position_publish_count "
            "exceeds this threshold."
        ),
    )
    parser.add_argument(
        "--max-c109-boundary-tick-skip-burst",
        type=float,
        help=(
            "Fail when C109 boundary-near timeline_playback_tick_skip_count "
            "burst exceeds this threshold."
        ),
    )
    parser.add_argument(
        "--require-c110-localized-boundary-visual-transaction-evidence",
        "--require-c110-evidence",
        dest="require_c110_localized_boundary_visual_transaction_evidence",
        action="store_true",
        help=(
            "Fail unless C108-correlated boundary windows include C110 "
            "localized active-highlight visual transaction evidence and "
            "whole-surface videoState invalidation counters."
        ),
    )
    parser.add_argument(
        "--min-c110-boundary-localized-transaction-ratio",
        type=float,
        default=1.0,
        help=(
            "Fail when C110 localized visual transaction evidence covers less "
            "than this fraction of boundary crossings."
        ),
    )
    parser.add_argument(
        "--max-c110-boundary-whole-surface-invalidation-count",
        type=float,
        help=(
            "Fail when C110 boundary-near whole-surface videoState invalidation "
            "count exceeds this threshold."
        ),
    )
    parser.add_argument(
        "--max-c110-boundary-localized-cell-update-count",
        type=float,
        help=(
            "Fail when C110 boundary-near localized active-highlight cell update "
            "count exceeds this threshold."
        ),
    )
    parser.add_argument(
        "--require-c111-root-active-subtitle-suppression-evidence",
        "--require-c111-evidence",
        dest="require_c111_root_active_subtitle_suppression_evidence",
        action="store_true",
        help=(
            "Fail unless localized boundary windows include C111 evidence that "
            "active-subtitle root publishes were suppressed and the visual bus "
            "carried the transition."
        ),
    )
    parser.add_argument(
        "--max-c111-boundary-root-active-subtitle-publish-count",
        type=float,
        help=(
            "Fail when C111 boundary-near root active-subtitle publish count "
            "exceeds this threshold."
        ),
    )
    parser.add_argument(
        "--min-c111-boundary-near-visual-transaction-ratio",
        type=float,
        default=1.0,
        help=(
            "Fail when C111 snap CPU cause evidence covers less than this "
            "fraction of boundary crossings."
        ),
    )
    parser.add_argument(
        "--max-c111-localized-playback-bus-event-count",
        type=float,
        help=(
            "Fail when C111 boundary-near localized playback bus event count "
            "exceeds this threshold."
        ),
    )
    parser.add_argument(
        "--max-c111-snap-tick-budget-ms",
        type=float,
        help="Fail when C111 boundary-near snap-on/off tick budget exceeds this threshold.",
    )
    parser.add_argument(
        "--require-c112-boundary-cpu-owner-selection-evidence",
        "--require-c112-evidence",
        dest="require_c112_boundary_cpu_owner_selection_evidence",
        action="store_true",
        help=(
            "Fail unless boundary windows include C112 compact owner-selection "
            "evidence for tick-skip, overlay fan-out, and visible-density pressure."
        ),
    )
    parser.add_argument(
        "--min-c112-boundary-owner-selection-ratio",
        type=float,
        default=1.0,
        help=(
            "Fail when C112 owner-selection evidence covers less than this "
            "fraction of boundary crossings."
        ),
    )
    parser.add_argument(
        "--max-c112-boundary-tick-skip-burst",
        type=float,
        help="Fail when C112 boundary-near tick-skip burst count exceeds this threshold.",
    )
    parser.add_argument(
        "--max-c112-boundary-overlay-fanout-count",
        type=float,
        help="Fail when C112 boundary-near overlay fan-out count exceeds this threshold.",
    )
    parser.add_argument(
        "--max-c112-boundary-visible-density-count",
        type=float,
        help="Fail when C112 boundary-near visible-density count exceeds this threshold.",
    )
    parser.add_argument(
        "--require-boundary-stress-gate",
        action="store_true",
        help=(
            "Fail unless boundary-near stress metrics are available from the "
            "existing C108/C109/C112 evidence streams."
        ),
    )
    parser.add_argument(
        "--max-boundary-stress-tick-skip-burst",
        type=float,
        help="Fail when boundary-near tick-skip burst exceeds this stress threshold.",
    )
    parser.add_argument(
        "--max-boundary-stress-playback-position-publish-count",
        type=float,
        help=(
            "Fail when boundary-near playback_position_publish_count exceeds "
            "this stress threshold."
        ),
    )
    parser.add_argument(
        "--max-boundary-stress-cpu-p95",
        type=float,
        help="Fail when boundary-near CPU p95 exceeds this stress threshold.",
    )
    parser.add_argument(
        "--require-c113-visible-density-primitive-pressure-evidence",
        "--require-c113-evidence",
        dest="require_c113_visible_density_primitive_pressure_evidence",
        action="store_true",
        help=(
            "Fail unless boundary windows include C113 visible-density/static "
            "primitive pressure evidence and owner selection fields."
        ),
    )
    parser.add_argument(
        "--min-c113-boundary-primitive-pressure-ratio",
        type=float,
        default=1.0,
        help=(
            "Fail when C113 primitive-pressure evidence covers less than this "
            "fraction of boundary crossings."
        ),
    )
    parser.add_argument(
        "--max-c113-boundary-visible-density-count",
        type=float,
        help="Fail when C113 boundary-near visible-density count exceeds this threshold.",
    )
    parser.add_argument(
        "--max-c113-boundary-static-primitive-count",
        type=float,
        help="Fail when C113 boundary-near static primitive count exceeds this threshold.",
    )
    parser.add_argument(
        "--max-c113-boundary-primitive-pressure-score",
        type=float,
        help="Fail when C113 boundary-near primitive-pressure score exceeds this threshold.",
    )
    parser.add_argument(
        "--max-c113-boundary-primitive-pressure-violation-count",
        type=float,
        help=(
            "Fail when C113 boundary-near primitive-pressure violation count "
            "exceeds this threshold."
        ),
    )
    parser.add_argument(
        "--require-c114-dense-subtitle-track-primitive-reducer-evidence",
        "--require-c114-evidence",
        dest="require_c114_dense_subtitle_track_primitive_reducer_evidence",
        action="store_true",
        help=(
            "Fail unless boundary windows include C114 dense subtitle track "
            "primitive reducer evidence for interactive/chrome reductions, "
            "reduced static primitive pressure, owner selection, and violations."
        ),
    )
    parser.add_argument(
        "--min-c114-boundary-primitive-reducer-ratio",
        type=float,
        default=1.0,
        help=(
            "Fail when C114 primitive reducer evidence covers less than this "
            "fraction of boundary crossings."
        ),
    )
    parser.add_argument(
        "--max-c114-boundary-reduced-static-primitive-count",
        type=float,
        help=(
            "Fail when C114 boundary-near reduced static primitive count "
            "exceeds this threshold."
        ),
    )
    parser.add_argument(
        "--max-c114-boundary-reduced-static-primitive-pressure-score",
        type=float,
        help=(
            "Fail when C114 boundary-near reduced static primitive pressure score "
            "exceeds this threshold."
        ),
    )
    parser.add_argument(
        "--max-c114-boundary-primitive-reducer-violation-count",
        type=float,
        help=(
            "Fail when C114 boundary-near primitive reducer violation count "
            "exceeds this threshold."
        ),
    )
    return parser.parse_args()


def load_jsonl(path: pathlib.Path) -> list[dict[str, Any]]:
    records: list[dict[str, Any]] = []
    with path.open(encoding="utf-8", errors="ignore") as handle:
        for line in handle:
            line = line.strip()
            if not line:
                continue
            try:
                value = json.loads(line)
            except json.JSONDecodeError:
                continue
            if isinstance(value, dict):
                records.append(value)
    return records


def parse_timestamp(value: Any) -> dt.datetime | None:
    if not isinstance(value, str) or not value:
        return None
    try:
        return dt.datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        return None


def percentile(values: list[float], pct: float) -> float | None:
    if not values:
        return None
    ordered = sorted(values)
    index = int(round((len(ordered) - 1) * pct / 100.0))
    return ordered[min(max(index, 0), len(ordered) - 1)]


def numeric(record: dict[str, Any], *keys: str) -> float | None:
    for key in keys:
        value = record.get(key)
        if isinstance(value, bool):
            continue
        if isinstance(value, (int, float)) and math.isfinite(float(value)):
            return float(value)
    return None


def bool_value(record: dict[str, Any], *keys: str) -> bool | None:
    for key in keys:
        value = record.get(key)
        if isinstance(value, bool):
            return value
        if isinstance(value, str):
            lowered = value.strip().lower()
            if lowered in {"1", "true", "yes", "y", "on"}:
                return True
            if lowered in {"0", "false", "no", "n", "off"}:
                return False
    return None


def expected_bool(value: str | None) -> bool | None:
    if value is None:
        return None
    return value in {"true", "on", "1"}


def session_matches(record: dict[str, Any], session_id: Any) -> bool:
    if not isinstance(session_id, str) or not session_id:
        return True
    value = record.get("automation_session_id")
    return value in (None, "", session_id)


def overlap_ms(
    first: tuple[dt.datetime, dt.datetime],
    second: tuple[dt.datetime, dt.datetime],
) -> float:
    start = max(first[0], second[0])
    end = min(first[1], second[1])
    if end <= start:
        return 0.0
    return (end - start).total_seconds() * 1000.0


def latest_launch(records: list[dict[str, Any]]) -> dict[str, Any] | None:
    launches = [
        record
        for record in records
        if record.get("event") in SESSION_ANCHOR_EVENTS
    ]
    return launches[-1] if launches else None


def session_completion_timestamp(
    records: list[dict[str, Any]],
    session_id: Any,
    launch_timestamp: dt.datetime | None,
) -> dt.datetime | None:
    for record in records:
        if record.get("event") not in SESSION_COMPLETION_EVENTS:
            continue
        if not session_matches(record, session_id):
            continue
        timestamp = parse_timestamp(record.get("timestamp"))
        if timestamp is None:
            continue
        if launch_timestamp is not None and timestamp < launch_timestamp:
            continue
        return timestamp
    return None


def records_in_session_window(
    records: list[dict[str, Any]],
    launch_timestamp: dt.datetime | None,
    completion_timestamp: dt.datetime | None,
) -> list[dict[str, Any]]:
    if launch_timestamp is None and completion_timestamp is None:
        return records
    filtered: list[dict[str, Any]] = []
    for record in records:
        timestamp = parse_timestamp(record.get("timestamp"))
        if timestamp is None:
            filtered.append(record)
            continue
        if launch_timestamp is not None and timestamp < launch_timestamp:
            continue
        if completion_timestamp is not None and timestamp > completion_timestamp:
            continue
        filtered.append(record)
    return filtered


def token(record: dict[str, Any]) -> str:
    pieces = [
        record.get("event"),
        record.get("action"),
        record.get("phase"),
        record.get("reason"),
        record.get("source"),
    ]
    return " ".join(str(piece) for piece in pieces if piece is not None).lower()


def rounded_rate(count: int, duration_seconds: float | None) -> float | None:
    if duration_seconds is None or duration_seconds <= 0:
        return None
    return round(count / duration_seconds, 3)


def has_nearby_timestamp(
    timestamp: dt.datetime,
    candidates: list[dt.datetime],
    window_ms: float,
) -> bool:
    window_seconds = max(0.0, window_ms) / 1000.0
    return any(abs((candidate - timestamp).total_seconds()) <= window_seconds for candidate in candidates)


def nearby_count(
    source_timestamps: list[dt.datetime],
    candidate_timestamps: list[dt.datetime],
    window_ms: float,
) -> int:
    return sum(
        1
        for timestamp in source_timestamps
        if has_nearby_timestamp(timestamp, candidate_timestamps, window_ms)
    )


def nearby_ratio(count: int, total: int) -> float | None:
    if total <= 0:
        return None
    return round(count / total, 3)


def nearby_values(
    source_timestamps: list[dt.datetime],
    samples: list[tuple[dt.datetime, float]],
    window_ms: float,
) -> list[float]:
    window_seconds = max(0.0, window_ms) / 1000.0
    values: list[float] = []
    for source_timestamp in source_timestamps:
        for sample_timestamp, value in samples:
            if abs((sample_timestamp - source_timestamp).total_seconds()) <= window_seconds:
                values.append(value)
    return values


def c107_session_scope(
    records: list[dict[str, Any]],
    session_id: Any,
) -> tuple[list[dict[str, Any]], int, int]:
    if not isinstance(session_id, str) or not session_id:
        unscoped_count = sum(
            1 for record in records if record.get("automation_session_id") in (None, "")
        )
        mismatch_count = len(records) - unscoped_count
        return [], unscoped_count, mismatch_count
    session_records: list[dict[str, Any]] = []
    unscoped_count = 0
    mismatch_count = 0
    for record in records:
        value = record.get("automation_session_id")
        if value == session_id:
            session_records.append(record)
        elif value in (None, ""):
            unscoped_count += 1
        else:
            mismatch_count += 1
    return session_records, unscoped_count, mismatch_count


def has_full_codec_route(record: dict[str, Any]) -> bool:
    return all(record.get(key) not in (None, "") for key in CODEC_ROUTE_KEYS)


def main() -> int:
    args = parse_args()
    latest_path = pathlib.Path(args.latest)
    input_path = pathlib.Path(args.input) if args.input else None
    failures: list[str] = []

    if not latest_path.exists():
        print(f"missing latest log: {latest_path}", file=sys.stderr)
        return 2

    records = load_jsonl(latest_path)
    launch = latest_launch(records)
    launch_timestamp = parse_timestamp(launch.get("timestamp")) if launch else None
    session_id = launch.get("automation_session_id") if launch else None

    if not records:
        failures.append("latest log is empty")
    if launch is None:
        failures.append("missing app_launched or diagnostic_session_started")
    if launch is not None and not isinstance(session_id, str):
        failures.append("session anchor missing automation_session_id")
    if launch is not None and launch_timestamp is None:
        failures.append("session anchor missing parseable timestamp")
    if args.expected_version and (
        launch is None or launch.get("version") != args.expected_version
    ):
        failures.append(
            f"app version mismatch expected={args.expected_version} "
            f"actual={launch.get('version') if launch else None}"
        )
    if args.expected_build and (
        launch is None or launch.get("build") != args.expected_build
    ):
        failures.append(
            f"app build mismatch expected={args.expected_build} "
            f"actual={launch.get('build') if launch else None}"
        )

    age_seconds: int | None = None
    if launch_timestamp is not None:
        now = dt.datetime.now(dt.timezone.utc)
        age_seconds = int((now - launch_timestamp).total_seconds())
        if args.require_fresh and age_seconds > args.max_age_seconds:
            failures.append(
                f"session anchor stale age_seconds={age_seconds} "
                f"max={args.max_age_seconds}"
            )

    completion_timestamp = session_completion_timestamp(
        records,
        session_id,
        launch_timestamp,
    )
    window_completion_timestamp = completion_timestamp
    if (
        args.require_xcui_touch_keyboard_edit_proof
        or args.require_xcui_edit_l_handle_proof
        or args.require_xcui_multitouch_pinch_proof
        or args.require_xcui_subtitle_boundary_handle_proof
        or args.require_xcui_trackpad_two_finger_slice_proof
        or args.require_touch_window_playback_state_split
    ):
        window_completion_timestamp = None
    scoped_records = records_in_session_window(
        records,
        launch_timestamp,
        window_completion_timestamp,
    )
    latest_file_bytes = latest_path.stat().st_size if latest_path.exists() else 0
    (
        c107_session_records,
        c107_unscoped_record_count,
        c107_session_mismatch_record_count,
    ) = c107_session_scope(scoped_records, session_id)
    c107_session_timestamps = [
        timestamp
        for timestamp in (
            parse_timestamp(record.get("timestamp")) for record in c107_session_records
        )
        if timestamp is not None
    ]
    c107_session_duration_seconds: float | None = None
    if len(c107_session_timestamps) >= 2:
        c107_session_duration_seconds = max(
            0.0,
            (
                max(c107_session_timestamps) - min(c107_session_timestamps)
            ).total_seconds(),
        )
    c107_event_counts: Counter[str] = Counter(
        str(record.get("event") or "unknown") for record in c107_session_records
    )
    c107_top_event_counts = dict(c107_event_counts.most_common(8))
    c107_top_event_rates = {
        event: rate
        for event, count in c107_top_event_counts.items()
        if (rate := rounded_rate(count, c107_session_duration_seconds)) is not None
    }
    c107_hot_event_counts = {
        event: c107_event_counts[event]
        for event in C107_HOT_EVENT_NAMES
        if c107_event_counts[event] > 0
    }
    c107_hot_event_rates = {
        event: rate
        for event, count in c107_hot_event_counts.items()
        if (rate := rounded_rate(count, c107_session_duration_seconds)) is not None
    }
    c107_records_per_second = rounded_rate(
        len(c107_session_records),
        c107_session_duration_seconds,
    )

    backend_counts: Counter[str] = Counter()
    display_values: list[float] = []
    drop_values: list[float] = []
    dropped_video_frame_values: list[float] = []
    cpu_values: list[float] = []
    visible_counts: list[float] = []
    source_fps_values: list[float] = []
    observer_fps_values: list[float] = []
    codec_route_records = 0
    static_dynamic_render_records = 0
    static_dynamic_render_failures = 0
    frame_drop_evidence_records = 0
    cache_rebuild_counter_records = 0
    swiftui_publish_counter_records = 0
    keyboard_hide_events = 0
    focus_acquire_events = 0
    cache_rebuild_events = 0
    playback_cache_rebuild_events = 0
    cache_rebuild_events_by_surface: Counter[str] = Counter()
    swiftui_publish_events = 0
    active_subtitle_projection_reuse_count = 0
    c127_active_subtitle_sync_diagnostic_record_count = 0
    c127_active_subtitle_sync_diagnostic_total_count = 0
    c127_active_subtitle_sync_diagnostic_full_payload_count = 0
    c127_active_subtitle_sync_diagnostic_compact_payload_count = 0
    c127_active_subtitle_boundary_crossing_count = 0
    c127_active_subtitle_sync_diagnostic_payload_counts: Counter[str] = Counter()
    c128_required_field_counts: Counter[str] = Counter()
    c128_playback_boundary_snapshot_record_count = 0
    c128_playback_boundary_snapshot_active_record_count = 0
    c128_playback_boundary_snapshot_hit_count_values: list[float] = []
    c128_playback_boundary_snapshot_miss_count_values: list[float] = []
    c128_playback_boundary_snapshot_steady_reuse_count_values: list[float] = []
    c128_playback_boundary_snapshot_steady_reuse_count_sum = 0
    c128_playback_boundary_snapshot_boundary_count_values: list[float] = []
    c128_playback_boundary_snapshot_lookup_ms_max_values: list[float] = []
    c128_playback_boundary_snapshot_event_counts: Counter[str] = Counter()
    c129_required_field_counts: Counter[str] = Counter()
    c129_playback_deferral_record_count = 0
    c129_playback_deferral_active_record_count = 0
    c129_playback_snap_candidate_refresh_deferred_count_values: list[float] = []
    c129_playback_cache_invalidation_deferred_count_values: list[float] = []
    c129_playback_boundary_analysis_deferred_count_values: list[float] = []
    c129_playback_deferral_event_counts: Counter[str] = Counter()
    playback_position_publish_count = 0
    playback_position_publish_skip_count = 0
    c107b_playhead_widget_diagnostic_coalesced_count = 0
    c107b_playhead_widget_diagnostic_policy_counts: Counter[str] = Counter()
    c107b_playhead_widget_diagnostic_records = 0
    c107b_deferred_selected_subtitle_change_count = 0
    c107b_selected_subtitle_publish_count = 0
    c107b_pending_deferred_selected_subtitle_record_count = 0
    c107b_playback_active_sync_deferred_count = 0
    c107b_selection_sync_policy_counts: Counter[str] = Counter()
    c109_playback_position_coalescing_active_records = 0
    c109_playback_position_publish_coalesced_count = 0
    c109_boundary_position_publish_coalesced_count = 0
    c109_playback_position_publish_interval_ms_values: list[float] = []
    c110_required_field_counts: Counter[str] = Counter()
    c110_localized_visual_transaction_record_count = 0
    c110_localized_visual_transaction_active_count = 0
    c110_localized_visual_transaction_timestamps: list[dt.datetime] = []
    c110_boundary_visual_transaction_kind_counts: Counter[str] = Counter()
    c110_previous_next_cell_identity_record_count = 0
    c110_active_highlight_localized_update_count_values: list[float] = []
    c110_boundary_visual_transaction_cell_update_count_values: list[float] = []
    c110_video_state_whole_surface_invalidation_count_values: list[float] = []
    c110_active_highlight_localized_update_count_samples: list[tuple[dt.datetime, float]] = []
    c110_boundary_visual_transaction_cell_update_count_samples: list[tuple[dt.datetime, float]] = []
    c110_video_state_whole_surface_invalidation_count_samples: list[tuple[dt.datetime, float]] = []
    c111_required_field_counts: Counter[str] = Counter()
    c111_root_active_subtitle_suppression_record_count = 0
    c111_root_active_subtitle_suppression_active_count = 0
    c111_root_active_subtitle_publish_count_values: list[float] = []
    c111_root_active_subtitle_publish_suppressed_count_values: list[float] = []
    c111_visual_transaction_bus_publish_count_values: list[float] = []
    c111_root_active_subtitle_publish_count_samples: list[tuple[dt.datetime, float]] = []
    c111_root_active_subtitle_publish_suppressed_count_samples: list[tuple[dt.datetime, float]] = []
    c111_visual_transaction_bus_publish_count_samples: list[tuple[dt.datetime, float]] = []
    c111_snap_cpu_cause_timestamps: list[dt.datetime] = []
    c111_snap_state_counts: Counter[str] = Counter()
    c111_snap_tick_budget_ms_values: list[float] = []
    c111_snap_tick_budget_ms_samples: list[tuple[dt.datetime, float]] = []
    c111_snap_on_tick_budget_ms_values: list[float] = []
    c111_snap_off_tick_budget_ms_values: list[float] = []
    c111_boundary_near_visual_transaction_count_values: list[float] = []
    c111_boundary_near_visual_transaction_count_samples: list[tuple[dt.datetime, float]] = []
    c112_required_field_counts: Counter[str] = Counter()
    c112_boundary_cpu_owner_selection_record_count = 0
    c112_boundary_cpu_owner_selection_active_count = 0
    c112_boundary_cpu_owner_selection_timestamps: list[dt.datetime] = []
    c112_boundary_cpu_owner_candidate_counts: Counter[str] = Counter()
    c112_boundary_cpu_owner_unknown_candidate_counts: Counter[str] = Counter()
    c112_boundary_tick_skip_burst_count_values: list[float] = []
    c112_boundary_tick_skip_burst_count_samples: list[tuple[dt.datetime, float]] = []
    c112_overlay_fanout_count_values: list[float] = []
    c112_overlay_fanout_count_samples: list[tuple[dt.datetime, float]] = []
    c112_visible_density_count_values: list[float] = []
    c112_visible_density_count_samples: list[tuple[dt.datetime, float]] = []
    c112_display_tick_skip_expected_count = 0
    c112_display_tick_skip_unexpected_count = 0
    c112_display_link_tick_rate_values: list[float] = []
    c112_visual_publish_rate_values: list[float] = []
    c112_target_visual_publish_rate_values: list[float] = []
    c112_observed_tick_skip_ratio_values: list[float] = []
    c112_expected_tick_skip_ratio_values: list[float] = []
    c112_publish_delta_target_ms_values: list[float] = []
    c113_required_field_counts: Counter[str] = Counter()
    c113_visible_density_primitive_pressure_record_count = 0
    c113_visible_density_primitive_pressure_active_count = 0
    c113_visible_density_primitive_pressure_timestamps: list[dt.datetime] = []
    c113_owner_candidate_counts: Counter[str] = Counter()
    c113_unknown_owner_candidate_counts: Counter[str] = Counter()
    c113_visible_density_count_values: list[float] = []
    c113_visible_density_count_samples: list[tuple[dt.datetime, float]] = []
    c113_static_primitive_count_values: list[float] = []
    c113_static_primitive_count_samples: list[tuple[dt.datetime, float]] = []
    c113_dynamic_primitive_count_values: list[float] = []
    c113_dynamic_primitive_count_samples: list[tuple[dt.datetime, float]] = []
    c113_primitive_pressure_score_values: list[float] = []
    c113_primitive_pressure_score_samples: list[tuple[dt.datetime, float]] = []
    c113_primitive_pressure_violation_count_values: list[float] = []
    c113_primitive_pressure_violation_count_samples: list[tuple[dt.datetime, float]] = []
    c114_required_field_counts: Counter[str] = Counter()
    c114_dense_subtitle_track_primitive_reducer_record_count = 0
    c114_dense_subtitle_track_primitive_reducer_active_count = 0
    c114_dense_subtitle_track_primitive_reducer_timestamps: list[dt.datetime] = []
    c114_owner_candidate_counts: Counter[str] = Counter()
    c114_unknown_owner_candidate_counts: Counter[str] = Counter()
    c114_interactive_primitive_reduction_count_values: list[float] = []
    c114_interactive_primitive_reduction_count_samples: list[tuple[dt.datetime, float]] = []
    c114_chrome_primitive_reduction_count_values: list[float] = []
    c114_chrome_primitive_reduction_count_samples: list[tuple[dt.datetime, float]] = []
    c114_reduced_static_primitive_count_values: list[float] = []
    c114_reduced_static_primitive_count_samples: list[tuple[dt.datetime, float]] = []
    c114_static_primitive_pressure_reduction_count_values: list[float] = []
    c114_static_primitive_pressure_reduction_count_samples: list[tuple[dt.datetime, float]] = []
    c114_reduced_static_primitive_pressure_score_values: list[float] = []
    c114_reduced_static_primitive_pressure_score_samples: list[tuple[dt.datetime, float]] = []
    c114_hit_test_only_primitive_count_values: list[float] = []
    c114_hit_test_only_primitive_count_samples: list[tuple[dt.datetime, float]] = []
    c114_input_hit_test_primitive_count_values: list[float] = []
    c114_input_hit_test_primitive_count_samples: list[tuple[dt.datetime, float]] = []
    c114_input_hit_test_coverage_count_values: list[float] = []
    c114_input_hit_test_coverage_count_samples: list[tuple[dt.datetime, float]] = []
    c114_input_hit_test_preservation_violation_count_values: list[float] = []
    c114_input_hit_test_preservation_violation_count_samples: list[tuple[dt.datetime, float]] = []
    c114_primitive_reducer_violation_count_values: list[float] = []
    c114_primitive_reducer_violation_count_samples: list[tuple[dt.datetime, float]] = []
    c137_track_hit_test_overlay_active_count = 0
    c137_track_hit_test_overlay_record_count = 0
    c137_track_hit_test_overlay_primitive_count_values: list[float] = []
    c137_track_hit_test_overlay_target_count_values: list[float] = []
    c137_input_hit_test_primitive_reduction_count_values: list[float] = []
    c137_track_hit_test_overlay_owner_candidate_counts: Counter[str] = Counter()
    c137_track_hit_test_overlay_unknown_owner_candidate_counts: Counter[str] = Counter()
    debug_av_only_cpu_probe_tick_count = 0
    timeline_playback_tick_coalescing_budget_records = 0
    timeline_playback_tick_skip_count = 0
    timeline_playback_tick_dispatch_count = 0
    timeline_playback_display_tick_skip_count = 0
    timeline_playback_display_tick_dispatch_count = 0
    timeline_playback_source_sync_skip_count = 0
    c108_boundary_timestamps: list[dt.datetime] = []
    c108_active_sync_timestamps: list[dt.datetime] = []
    dense_playback_active_subtitle_sync_event_count = 0
    c108_playhead_widget_timestamps: list[dt.datetime] = []
    c108_render_packet_timestamps: list[dt.datetime] = []
    c108_cpu_samples: list[tuple[dt.datetime, float]] = []
    c108_tick_budget_timestamps: list[dt.datetime] = []
    c108_tick_skip_samples: list[tuple[dt.datetime, float]] = []
    c108_display_tick_skip_samples: list[tuple[dt.datetime, float]] = []
    c108_frame_drop_evidence_timestamps: list[dt.datetime] = []
    c108_dropped_video_frame_samples: list[tuple[dt.datetime, float]] = []
    c108_publish_budget_timestamps: list[dt.datetime] = []
    c108_swiftui_publish_samples: list[tuple[dt.datetime, float]] = []
    c108_playback_position_publish_samples: list[tuple[dt.datetime, float]] = []
    c108_boundary_identity_record_count = 0
    c108_transition_kind_counts: Counter[str] = Counter()
    playback_samples = 0
    render_packet_samples = 0
    c103_required_field_counts: Counter[str] = Counter()
    c103_visible_range_filtering_state_counts: Counter[str] = Counter()
    visible_subtitle_render_node_counts: list[float] = []
    subtitle_render_node_skipped_counts: list[float] = []
    frame_time_widget_sync_sample_counts: list[float] = []
    c104_required_field_counts: Counter[str] = Counter()
    c104_retained_render_window_state_counts: Counter[str] = Counter()
    c104_render_window_lower_frame_values: list[float] = []
    c104_render_window_upper_frame_values: list[float] = []
    c104_render_window_frame_span_values: list[float] = []
    c104_retained_render_window_cache_hit_count = 0
    c104_retained_render_window_cache_miss_count = 0
    c104_static_render_signature_ids: set[str] = set()
    c104_render_packet_stability_keys: list[str] = []
    c104_timeline_render_packet_records: list[tuple[dt.datetime, dict[str, Any]]] = []
    c104_playback_stability_key_change_count = 0
    previous_c104_playback_stability_key: str | None = None
    c105_required_field_counts: Counter[str] = Counter()
    c105_text_layout_measurement_event_counts: Counter[str] = Counter()
    c105_text_layout_measurement_record_count = 0
    c105_text_layout_measurement_playback_record_count = 0
    c105_static_text_equatable_reuse_active_count = 0
    c105_measurement_separated_from_packet_reuse_count = 0
    c105_text_measurement_static_block_count_values: list[float] = []
    c105_text_measurement_editing_block_count_values: list[float] = []
    c105_text_measurement_line_count_values: list[float] = []
    c105_text_measurement_character_count_values: list[float] = []
    c115_required_field_counts: Counter[str] = Counter()
    c115_text_measurement_cache_event_counts: Counter[str] = Counter()
    c115_text_measurement_cache_record_count = 0
    c115_text_measurement_cache_playback_record_count = 0
    c115_text_measurement_cache_active_count = 0
    c115_text_measurement_cache_hit_count_values: list[float] = []
    c115_text_measurement_cache_miss_count_values: list[float] = []
    c115_playback_text_measurement_cache_hit_count_values: list[float] = []
    c115_playback_text_measurement_cache_miss_count_values: list[float] = []
    c116_required_field_counts: Counter[str] = Counter()
    c116_retained_static_text_layer_event_counts: Counter[str] = Counter()
    c116_retained_static_text_layer_record_count = 0
    c116_retained_static_text_layer_playback_record_count = 0
    c116_retained_static_text_layer_active_count = 0
    c116_retained_static_text_layer_primitive_count_values: list[float] = []
    c116_swiftui_static_text_body_count_values: list[float] = []
    c116_playback_static_text_raster_layer_cache_hit_count_values: list[float] = []
    c116_playback_static_text_raster_layer_cache_miss_count_values: list[float] = []
    c116_playback_static_text_raster_layer_rebuild_count_values: list[float] = []
    c116_playback_static_text_raster_layer_fallback_render_count_values: list[float] = []
    c116_playback_static_text_raster_layer_stability_key_change_count = 0
    previous_c116_playback_static_text_raster_layer_stability_key: str | None = None
    c117_boundary_required_field_counts: Counter[str] = Counter()
    c117_render_clock_required_field_counts: Counter[str] = Counter()
    c117_compositor_required_field_counts: Counter[str] = Counter()
    c117_boundary_position_publish_reducer_record_count = 0
    c117_boundary_position_publish_reducer_active_count = 0
    c117_boundary_position_publish_attempt_count_values: list[float] = []
    c117_boundary_position_publish_suppressed_count_values: list[float] = []
    c117_boundary_position_publish_sent_count_values: list[float] = []
    c117_playback_position_publish_count_values: list[float] = []
    c117_render_clock_surface_record_count = 0
    c117_render_clock_surface_active_count = 0
    c117_render_clock_body_publish_count_values: list[float] = []
    c117_render_clock_skipped_by_pixel_threshold_count_values: list[float] = []
    c117_render_clock_publish_rate_values: list[float] = []
    c117_timeline_zoom_scale_values: list[float] = []
    c117_content_width_values: list[float] = []
    c117_compositor_record_count = 0
    c117_compositor_active_count = 0
    c117_static_canvas_draw_count_values: list[float] = []
    c117_static_text_tile_draw_count_values: list[float] = []
    c117_dynamic_overlay_draw_count_values: list[float] = []
    c117_localized_playback_overlay_draw_count_values: list[float] = []
    c117_owner_candidate_counts: Counter[str] = Counter()
    c117_unknown_owner_candidate_counts: Counter[str] = Counter()
    c117_compositor_stability_key_change_count = 0
    previous_c117_playback_compositor_stability_key: str | None = None
    c118_required_field_counts: Counter[str] = Counter()
    c118_high_zoom_render_clock_budget_record_count = 0
    c118_high_zoom_render_clock_budget_active_count = 0
    c118_render_clock_min_publish_delta_ms_values: list[float] = []
    c118_render_clock_source_frame_delta_ms_values: list[float] = []
    c118_render_clock_target_publish_rate_values: list[float] = []
    c118_render_clock_publish_rate_values: list[float] = []
    c118_render_clock_owner_candidate_counts: Counter[str] = Counter()
    c118_unknown_owner_candidate_counts: Counter[str] = Counter()
    c119_required_field_counts: Counter[str] = Counter()
    c119_static_text_surface_cache_record_count = 0
    c119_static_text_surface_cache_active_count = 0
    c119_static_text_source_tile_count_values: list[float] = []
    c119_static_text_composited_surface_count_values: list[float] = []
    c119_static_text_composited_draw_count_values: list[float] = []
    c119_static_text_tile_draw_reduction_count_values: list[float] = []
    c119_static_text_tile_draw_reduction_ratio_values: list[float] = []
    c119_playback_static_text_surface_cache_miss_count_values: list[float] = []
    c119_playback_static_text_surface_cache_rebuild_count_values: list[float] = []
    c119_playback_static_text_surface_cache_fallback_count_values: list[float] = []
    c119_static_text_surface_stability_key_change_count = 0
    previous_c119_playback_static_text_surface_stability_key: str | None = None
    c120_required_field_counts: Counter[str] = Counter()
    c120_viewport_overdraw_record_count = 0
    c120_viewport_overdraw_active_count = 0
    c120_viewport_width_values: list[float] = []
    c120_content_width_values: list[float] = []
    c120_visible_content_width_values: list[float] = []
    c120_content_to_viewport_width_ratio_values: list[float] = []
    c120_full_width_timeline_layer_count_values: list[float] = []
    c120_full_width_layer_excess_width_values: list[float] = []
    c120_full_width_layer_draw_area_ratio_values: list[float] = []
    c120_owner_candidate_counts: Counter[str] = Counter()
    c120_unknown_owner_candidate_counts: Counter[str] = Counter()
    c121_required_field_counts: Counter[str] = Counter()
    c121_viewport_layer_clipping_record_count = 0
    c121_viewport_layer_clipping_active_count = 0
    c121_viewport_layer_origin_x_values: list[float] = []
    c121_viewport_layer_width_values: list[float] = []
    c121_clipped_timeline_layer_count_values: list[float] = []
    c121_full_width_timeline_layer_count_before_values: list[float] = []
    c121_full_width_timeline_layer_count_after_values: list[float] = []
    c121_layer_width_reduction_ratio_values: list[float] = []
    c121_viewport_layer_draw_area_ratio_values: list[float] = []
    c121_full_width_draw_area_reduction_ratio_values: list[float] = []
    c121_visible_content_coverage_ratio_values: list[float] = []
    c121_hit_test_overlay_preserved_count = 0
    c121_hit_test_overlay_not_preserved_count = 0
    c121_owner_candidate_counts: Counter[str] = Counter()
    c121_unknown_owner_candidate_counts: Counter[str] = Counter()
    c122_required_field_counts: Counter[str] = Counter()
    c122_static_canvas_paint_cache_record_count = 0
    c122_static_canvas_paint_cache_active_count = 0
    c122_static_canvas_source_fill_primitive_count_values: list[float] = []
    c122_static_canvas_painted_fill_primitive_count_values: list[float] = []
    c122_static_canvas_visible_fill_primitive_count_values: list[float] = []
    c122_static_canvas_fill_paint_reduction_count_values: list[float] = []
    c122_static_canvas_fill_paint_reduction_ratio_values: list[float] = []
    c122_playback_static_canvas_source_fill_primitive_count_values: list[float] = []
    c122_playback_static_canvas_painted_fill_primitive_count_values: list[float] = []
    c122_playback_static_canvas_cache_hit_count_values: list[float] = []
    c122_playback_static_canvas_cache_miss_count_values: list[float] = []
    c122_playback_static_canvas_cache_rebuild_count_values: list[float] = []
    c122_playback_static_canvas_cache_fallback_render_count_values: list[float] = []
    c122_static_canvas_cache_stability_key_change_count = 0
    previous_c122_playback_static_canvas_cache_stability_key: str | None = None
    c122_owner_candidate_counts: Counter[str] = Counter()
    c122_unknown_owner_candidate_counts: Counter[str] = Counter()
    c123_required_field_counts: Counter[str] = Counter()
    c123_viewport_static_canvas_surface_pruning_record_count = 0
    c123_viewport_static_canvas_surface_pruning_active_count = 0
    c123_static_canvas_resolved_surface_count_values: list[float] = []
    c123_static_canvas_drawn_surface_count_values: list[float] = []
    c123_static_canvas_pruned_surface_count_values: list[float] = []
    c123_static_canvas_surface_pruned_ratio_values: list[float] = []
    c123_playback_static_canvas_resolved_surface_count_values: list[float] = []
    c123_playback_static_canvas_drawn_surface_count_values: list[float] = []
    c123_owner_candidate_counts: Counter[str] = Counter()
    c123_unknown_owner_candidate_counts: Counter[str] = Counter()
    c124_required_field_counts: Counter[str] = Counter()
    c124_viewport_static_text_surface_pruning_record_count = 0
    c124_viewport_static_text_surface_pruning_active_count = 0
    c124_static_text_resolved_surface_count_values: list[float] = []
    c124_static_text_drawn_surface_count_values: list[float] = []
    c124_static_text_pruned_surface_count_values: list[float] = []
    c124_static_text_surface_pruned_ratio_values: list[float] = []
    c124_playback_static_text_resolved_surface_count_values: list[float] = []
    c124_playback_static_text_drawn_surface_count_values: list[float] = []
    c124_owner_candidate_counts: Counter[str] = Counter()
    c124_unknown_owner_candidate_counts: Counter[str] = Counter()
    c125_required_field_counts: Counter[str] = Counter()
    c125_viewport_static_text_source_pruning_record_count = 0
    c125_viewport_static_text_source_pruning_active_count = 0
    c125_static_text_baseline_source_block_count_values: list[float] = []
    c125_static_text_prepared_source_block_count_values: list[float] = []
    c125_static_text_source_block_skipped_count_values: list[float] = []
    c125_static_text_source_block_skipped_ratio_values: list[float] = []
    c125_static_text_critical_preserved_source_block_count_values: list[float] = []
    c125_playback_static_text_baseline_source_block_count_values: list[float] = []
    c125_playback_static_text_prepared_source_block_count_values: list[float] = []
    c125_owner_candidate_counts: Counter[str] = Counter()
    c125_unknown_owner_candidate_counts: Counter[str] = Counter()
    c132_required_field_counts: Counter[str] = Counter()
    c132_retained_visible_window_layout_cache_record_count = 0
    c132_retained_visible_window_layout_cache_active_count = 0
    c132_retained_visible_window_layout_cache_hit_record_count = 0
    c132_playback_retained_visible_window_layout_cache_hit_record_count = 0
    c132_retained_visible_window_layout_cache_lookup_count_values: list[float] = []
    c132_retained_visible_window_layout_cache_hit_count_values: list[float] = []
    c132_retained_visible_window_layout_cache_miss_count_values: list[float] = []
    c132_retained_visible_window_layout_cache_block_count_values: list[float] = []
    c132_retained_visible_window_layout_cache_frame_span_values: list[float] = []
    c132_playback_retained_visible_window_layout_cache_lookup_count_values: list[float] = []
    c132_playback_retained_visible_window_layout_cache_hit_count_values: list[float] = []
    c132_playback_retained_visible_window_layout_cache_miss_count_values: list[float] = []
    c132_playback_retained_visible_window_layout_cache_block_count_values: list[float] = []
    c132_playback_retained_visible_window_layout_cache_frame_span_values: list[float] = []
    c106_required_field_counts: Counter[str] = Counter()
    c106_overlay_ownership_event_counts: Counter[str] = Counter()
    c106_overlay_ownership_record_count = 0
    c106_overlay_ownership_playback_record_count = 0
    c106_overlay_packet_stability_keys: list[str] = []
    c106_playback_overlay_packet_stability_key_change_count = 0
    previous_c106_playback_overlay_packet_stability_key: str | None = None
    c106_dynamic_overlay_count_values: list[float] = []
    c106_dynamic_overlay_separated_from_static_signature_count = 0
    c106_static_packet_ignores_dynamic_overlay_position_count = 0
    playhead_time_widget_placement_samples = 0
    playhead_time_widget_side_counts: Counter[str] = Counter()
    playhead_time_widget_out_of_bounds_count = 0
    playhead_time_widget_unexpected_right_side_count = 0
    playhead_time_widget_overlap_when_space_available_count = 0
    playhead_time_widget_min_width_violation_count = 0
    playhead_widget_width_contract_counts: Counter[str] = Counter()
    playhead_widget_position_source_counts: Counter[str] = Counter()
    playhead_live_projection_visual_position_suppressed_count = 0
    playhead_live_projection_lead_px_values: list[float] = []
    playhead_time_widget_origin_x_values: list[float] = []
    playhead_time_widget_width_values: list[float] = []
    playhead_time_widget_measured_width_values: list[float] = []
    playhead_time_widget_applied_width_values: list[float] = []
    playhead_time_widget_applied_below_measured_count = 0
    playhead_time_widget_applied_below_measured_deficit_values: list[float] = []
    subtitle_preview_widget_measured_width_values: list[float] = []
    subtitle_preview_widget_applied_width_values: list[float] = []
    subtitle_preview_widget_applied_below_measured_count = 0
    subtitle_preview_widget_applied_below_measured_deficit_values: list[float] = []
    subtitle_preview_widget_min_width_violation_count = 0
    playhead_line_x_values: list[float] = []
    playhead_handle_center_x_values: list[float] = []
    playhead_handle_center_y_values: list[float] = []
    playhead_grip_center_x_values: list[float] = []
    playhead_grip_center_y_values: list[float] = []
    playhead_grip_resting_center_y_values: list[float] = []
    playhead_handle_line_desync_px_values: list[float] = []
    playhead_grip_line_desync_px_values: list[float] = []
    playhead_handle_y_out_of_rail_count = 0
    playhead_grip_detached_while_idle_count = 0
    subtitle_count_values: list[float] = []
    paired_subtitle_exists_records = 0
    used_paired_subtitle_records = 0
    subtitle_source_counts: Counter[str] = Counter()
    magnet_snapping_states: list[bool] = []
    magnet_snapping_state_counts: Counter[str] = Counter()
    playback_active_subtitle_sync_events = 0
    playback_subtitle_boundary_crossings = 0
    previous_playback_segment_id: str | None = None
    boundary_adjustment_summary_records = 0
    boundary_adjustment_update_total = 0
    boundary_adjusted_frame_ranges_total = 0
    boundary_adjusted_frame_ranges_total_ms = 0.0
    boundary_adjusted_frame_ranges_max_ms_values: list[float] = []
    boundary_adjusted_rows_total = 0
    boundary_adjusted_rows_total_ms = 0.0
    boundary_adjusted_rows_max_ms_values: list[float] = []
    boundary_diagnostic_emission_count_records = 0
    boundary_diagnostic_emission_count_total = 0
    boundary_diagnostic_emission_count_values: list[float] = []
    boundary_frame_ranges_by_id_total = 0
    boundary_base_fields_total = 0
    boundary_snap_candidate_cache_build_total = 0
    boundary_snap_candidate_cache_reuse_total = 0
    boundary_snap_candidate_cache_candidate_count_values: list[float] = []
    boundary_snap_candidate_cache_cut_candidate_count_values: list[float] = []
    boundary_snap_candidate_cache_owner_counts: Counter[str] = Counter()
    boundary_preview_changed_total = 0
    boundary_preview_schedule_total = 0
    stt_prewarm_started_count = 0
    stt_prewarm_completed_count = 0
    stt_prewarm_lifecycle_window_count = 0
    stt_prewarm_recognition_prepare_window_count = 0
    stt_prewarm_windows: list[tuple[dt.datetime, dt.datetime]] = []
    pending_stt_prewarm_start: dt.datetime | None = None
    xcui_edit_l_handle_ready_count = 0
    xcui_edit_l_handle_ready_size_ok_count = 0
    xcui_edit_l_handle_drag_count = 0
    xcui_edit_l_handle_drag_phase_counts: Counter[str] = Counter()
    xcui_edit_l_handle_drag_hit_surface_counts: Counter[str] = Counter()
    xcui_edit_l_handle_drag_topmost_ok_count = 0
    xcui_edit_l_handle_drag_frontmost_count = 0
    xcui_edit_l_handle_drag_touch_target_size_ok_count = 0
    xcui_edit_l_handle_drag_nonzero_translation_count = 0
    xcui_edit_l_handle_drag_target_changed_count = 0

    for record in scoped_records:
        event_name = record.get("event")
        record_timestamp = parse_timestamp(record.get("timestamp"))
        if session_matches(record, session_id):
            if event_name == "whisper_menu_model_prewarm_started":
                stt_prewarm_started_count += 1
                if record_timestamp is not None:
                    pending_stt_prewarm_start = record_timestamp
            elif event_name == "whisper_menu_model_prewarm_completed":
                stt_prewarm_completed_count += 1
                if (
                    pending_stt_prewarm_start is not None
                    and record_timestamp is not None
                    and record_timestamp >= pending_stt_prewarm_start
                ):
                    stt_prewarm_windows.append(
                        (pending_stt_prewarm_start, record_timestamp)
                    )
                    stt_prewarm_lifecycle_window_count += 1
                pending_stt_prewarm_start = None
            elif event_name in {
                "whisper_menu_model_prewarm_cancelled",
                "whisper_menu_model_prewarm_failed",
            }:
                pending_stt_prewarm_start = None
            elif (
                event_name == "whisper_menu_model_recognition_prepare_completed"
                and record.get("recognition_prepare_source") == "prewarm_task"
                and record.get("recognition_prepare_cache_hit") is True
                and record.get("status") == "ok"
            ):
                wait_elapsed = numeric(record, "recognition_prepare_wait_elapsed_sec")
                if (
                    record_timestamp is not None
                    and wait_elapsed is not None
                    and wait_elapsed >= 0
                ):
                    stt_prewarm_windows.append(
                        (
                            record_timestamp - dt.timedelta(seconds=wait_elapsed),
                            record_timestamp,
                        )
                    )
                    stt_prewarm_recognition_prepare_window_count += 1
            if (
                event_name == "editor_layout_l_handle_hit_surface_ready"
                and record.get("mode") == "landscape_editing"
                and record.get("hit_target") == "video_bottom_left_resize"
            ):
                xcui_edit_l_handle_ready_count += 1
                width = numeric(record, "bounds_width", "frame_width")
                height = numeric(record, "bounds_height", "frame_height")
                if (
                    width is not None
                    and height is not None
                    and width >= 95.5
                    and height >= 95.5
                ):
                    xcui_edit_l_handle_ready_size_ok_count += 1
            if (
                event_name == "editor_layout_l_handle_drag"
                and record.get("mode") == "landscape_editing"
                and record.get("touch_source") == "l_handle"
                and record.get("hit_target") == "video_bottom_left_resize"
            ):
                xcui_edit_l_handle_drag_count += 1
                phase = record.get("phase")
                if not isinstance(phase, str) or not phase:
                    phase = "unknown"
                xcui_edit_l_handle_drag_phase_counts[phase] += 1
                hit_surface = record.get("hit_surface")
                if not isinstance(hit_surface, str) or not hit_surface:
                    hit_surface = "swiftui_gesture"
                xcui_edit_l_handle_drag_hit_surface_counts[hit_surface] += 1
                topmost = numeric(record, "topmost_z_index")
                if topmost is not None and topmost >= 10_000:
                    xcui_edit_l_handle_drag_topmost_ok_count += 1
                if record.get("hit_test_priority") == "frontmost_l_handle":
                    xcui_edit_l_handle_drag_frontmost_count += 1
                width = numeric(record, "touch_target_width")
                height = numeric(record, "touch_target_height")
                if (
                    width is not None
                    and height is not None
                    and width >= 95.5
                    and height >= 95.5
                ):
                    xcui_edit_l_handle_drag_touch_target_size_ok_count += 1
                translation_x = numeric(record, "translation_x")
                translation_y = numeric(record, "translation_y")
                if (
                    abs(translation_x or 0.0)
                    + abs(translation_y or 0.0)
                    > 0.001
                ):
                    xcui_edit_l_handle_drag_nonzero_translation_count += 1
                video_start_x = numeric(record, "video_start_x")
                target_video_start_x = numeric(
                    record,
                    "target_video_start_x_clamped",
                    "target_video_start_x",
                )
                if (
                    video_start_x is not None
                    and target_video_start_x is not None
                    and abs(target_video_start_x - video_start_x) > 0.001
                ):
                    xcui_edit_l_handle_drag_target_changed_count += 1

        backend = record.get("render_backend") or record.get("timeline_render_backend")
        if isinstance(backend, str) and backend:
            backend_counts[backend] += 1

        display_value = numeric(record, "display_hz", "display_fps")
        if display_value is not None:
            display_values.append(display_value)

        source_fps = numeric(record, "source_fps", "fps")
        if source_fps is not None:
            source_fps_values.append(source_fps)
        observer_fps = numeric(record, "observer_fps")
        if observer_fps is not None:
            observer_fps_values.append(observer_fps)

        if record.get("event") == "timeline_playback_render_frame_drop":
            frame_drop_evidence_records += 1
            if session_matches(record, session_id) and record_timestamp is not None:
                c108_frame_drop_evidence_timestamps.append(record_timestamp)
            value = numeric(record, "frame_drop_ms")
            if value is not None:
                drop_values.append(value)
            else:
                drop_values.append(0)
        dropped_video_frames = numeric(record, "dropped_video_frames")
        if dropped_video_frames is not None:
            frame_drop_evidence_records += 1
            if session_matches(record, session_id) and record_timestamp is not None:
                c108_frame_drop_evidence_timestamps.append(record_timestamp)
                c108_dropped_video_frame_samples.append((record_timestamp, dropped_video_frames))
            dropped_video_frame_values.append(dropped_video_frames)
            if dropped_video_frames > 0:
                drop_values.extend([0] * int(math.ceil(dropped_video_frames)))

        if record.get("event") == "playback_performance_sample":
            if record.get("is_playing") is True:
                playback_samples += 1
                cpu = numeric(record, "process_cpu_percent")
                if cpu is not None:
                    cpu_values.append(cpu)
                    if session_matches(record, session_id) and record_timestamp is not None:
                        c108_cpu_samples.append((record_timestamp, cpu))

        if record.get("event") == "timeline_render_packet_sample":
            render_packet_samples += 1
            visible = numeric(record, "visible_segment_count")
            if visible is not None:
                visible_counts.append(visible)
            if session_matches(record, session_id) and record_timestamp is not None:
                c108_render_packet_timestamps.append(record_timestamp)
                c104_timeline_render_packet_records.append((record_timestamp, record))
                c112_visible_density = numeric(
                    record,
                    "visible_subtitle_render_node_count",
                    "visible_segment_count",
                )
                if c112_visible_density is not None:
                    c112_visible_density_count_values.append(c112_visible_density)
                    c112_visible_density_count_samples.append(
                        (record_timestamp, c112_visible_density)
                    )

        if session_matches(record, session_id):
            c103_active = bool_value(record, "is_c103_visible_range_filtering_active")
            if c103_active is not None:
                c103_required_field_counts["is_c103_visible_range_filtering_active"] += 1
                c103_visible_range_filtering_state_counts[
                    "active" if c103_active else "inactive"
                ] += 1
            visible_node_count = numeric(record, "visible_subtitle_render_node_count")
            if visible_node_count is not None:
                c103_required_field_counts["visible_subtitle_render_node_count"] += 1
                visible_subtitle_render_node_counts.append(visible_node_count)
            skipped_node_count = numeric(record, "subtitle_render_node_skipped_count")
            if skipped_node_count is not None:
                c103_required_field_counts["subtitle_render_node_skipped_count"] += 1
                subtitle_render_node_skipped_counts.append(skipped_node_count)
            sync_sample_count = numeric(record, "frame_time_widget_sync_sample_count")
            if sync_sample_count is not None:
                c103_required_field_counts["frame_time_widget_sync_sample_count"] += 1
                frame_time_widget_sync_sample_counts.append(sync_sample_count)
            if event_name == "timeline_render_packet_sample":
                lower = numeric(record, "c104_render_window_lower_frame")
                if lower is not None:
                    c104_required_field_counts["c104_render_window_lower_frame"] += 1
                    c104_render_window_lower_frame_values.append(lower)
                upper = numeric(record, "c104_render_window_upper_frame")
                if upper is not None:
                    c104_required_field_counts["c104_render_window_upper_frame"] += 1
                    c104_render_window_upper_frame_values.append(upper)
                span = numeric(record, "c104_render_window_frame_span")
                if span is not None:
                    c104_required_field_counts["c104_render_window_frame_span"] += 1
                    c104_render_window_frame_span_values.append(span)
                state = record.get("c104_retained_render_window_state")
                if isinstance(state, str) and state:
                    c104_required_field_counts["c104_retained_render_window_state"] += 1
                    c104_retained_render_window_state_counts[state] += 1
                    if state == "miss":
                        c104_retained_render_window_cache_miss_count += 1
                cache_hit = bool_value(record, "c104_retained_render_window_cache_hit")
                if cache_hit is not None:
                    c104_required_field_counts["c104_retained_render_window_cache_hit"] += 1
                    if cache_hit:
                        c104_retained_render_window_cache_hit_count += 1
                signature_id = record.get("c104_static_render_signature_id")
                if isinstance(signature_id, str) and signature_id:
                    c104_required_field_counts["c104_static_render_signature_id"] += 1
                    c104_static_render_signature_ids.add(signature_id)
                stability_key = record.get("c104_render_packet_stability_key")
                if isinstance(stability_key, str) and stability_key:
                    c104_required_field_counts["c104_render_packet_stability_key"] += 1
                    c104_render_packet_stability_keys.append(stability_key)
                    if record.get("is_playing") is True:
                        if (
                            previous_c104_playback_stability_key is not None
                            and previous_c104_playback_stability_key != stability_key
                        ):
                            c104_playback_stability_key_change_count += 1
                        previous_c104_playback_stability_key = stability_key
            c105_record_has_measurement = False
            static_text_blocks = numeric(
                record,
                "c105_text_measurement_static_block_count",
            )
            if static_text_blocks is not None:
                c105_required_field_counts[
                    "c105_text_measurement_static_block_count"
                ] += 1
                c105_text_measurement_static_block_count_values.append(
                    static_text_blocks
                )
                c105_record_has_measurement = True
            editing_text_blocks = numeric(
                record,
                "c105_text_measurement_editing_block_count",
            )
            if editing_text_blocks is not None:
                c105_required_field_counts[
                    "c105_text_measurement_editing_block_count"
                ] += 1
                c105_text_measurement_editing_block_count_values.append(
                    editing_text_blocks
                )
                c105_record_has_measurement = True
            line_count = numeric(record, "c105_text_measurement_line_count")
            if line_count is not None:
                c105_required_field_counts[
                    "c105_text_measurement_line_count"
                ] += 1
                c105_text_measurement_line_count_values.append(line_count)
                c105_record_has_measurement = True
            character_count = numeric(
                record,
                "c105_text_measurement_character_count",
            )
            if character_count is not None:
                c105_required_field_counts[
                    "c105_text_measurement_character_count"
                ] += 1
                c105_text_measurement_character_count_values.append(character_count)
                c105_record_has_measurement = True
            equatable_reuse = bool_value(
                record,
                "c105_static_text_equatable_reuse_active",
            )
            if equatable_reuse is not None:
                c105_required_field_counts[
                    "c105_static_text_equatable_reuse_active"
                ] += 1
                if equatable_reuse:
                    c105_static_text_equatable_reuse_active_count += 1
                c105_record_has_measurement = True
            separated_from_packet_reuse = bool_value(
                record,
                "c105_measurement_separated_from_packet_reuse",
            )
            if separated_from_packet_reuse is not None:
                c105_required_field_counts[
                    "c105_measurement_separated_from_packet_reuse"
                ] += 1
                if separated_from_packet_reuse:
                    c105_measurement_separated_from_packet_reuse_count += 1
                c105_record_has_measurement = True
            if c105_record_has_measurement:
                c105_text_layout_measurement_record_count += 1
                if record.get("is_playing") is True or record.get("reason") == "playback_tick":
                    c105_text_layout_measurement_playback_record_count += 1
                event_key = event_name if isinstance(event_name, str) and event_name else "unknown"
                c105_text_layout_measurement_event_counts[event_key] += 1
            c115_record_has_cache = False
            c115_is_playback_record = (
                record.get("is_playing") is True or record.get("reason") == "playback_tick"
            )
            c115_cache_active = bool_value(
                record,
                *C115_TEXT_MEASUREMENT_CACHE_EVIDENCE_FIELD_ALIASES[
                    "is_c115_text_measurement_cache_active"
                ],
            )
            if c115_cache_active is not None:
                c115_required_field_counts[
                    "is_c115_text_measurement_cache_active"
                ] += 1
                if c115_cache_active:
                    c115_text_measurement_cache_active_count += 1
                c115_record_has_cache = True
            c115_cache_hits = numeric(
                record,
                *C115_TEXT_MEASUREMENT_CACHE_EVIDENCE_FIELD_ALIASES[
                    "c115_text_measurement_cache_hit_count"
                ],
            )
            if c115_cache_hits is not None:
                c115_required_field_counts[
                    "c115_text_measurement_cache_hit_count"
                ] += 1
                c115_text_measurement_cache_hit_count_values.append(c115_cache_hits)
                if c115_is_playback_record:
                    c115_playback_text_measurement_cache_hit_count_values.append(
                        c115_cache_hits
                    )
                c115_record_has_cache = True
            c115_cache_misses = numeric(
                record,
                *C115_TEXT_MEASUREMENT_CACHE_EVIDENCE_FIELD_ALIASES[
                    "c115_text_measurement_cache_miss_count"
                ],
            )
            if c115_cache_misses is not None:
                c115_required_field_counts[
                    "c115_text_measurement_cache_miss_count"
                ] += 1
                c115_text_measurement_cache_miss_count_values.append(c115_cache_misses)
                if c115_is_playback_record:
                    c115_playback_text_measurement_cache_miss_count_values.append(
                        c115_cache_misses
                    )
                c115_record_has_cache = True
            if c115_record_has_cache:
                c115_text_measurement_cache_record_count += 1
                if c115_is_playback_record:
                    c115_text_measurement_cache_playback_record_count += 1
                event_key = event_name if isinstance(event_name, str) and event_name else "unknown"
                c115_text_measurement_cache_event_counts[event_key] += 1
            c116_record_has_layer = False
            c116_is_playback_record = (
                record.get("is_playing") is True or record.get("reason") == "playback_tick"
            )
            c116_layer_active = bool_value(
                record,
                "is_c116_retained_static_text_layer_active",
                "is_c116_retained_static_text_raster_layer_active",
            )
            if c116_layer_active is not None:
                c116_required_field_counts[
                    "is_c116_retained_static_text_layer_active"
                ] += 1
                if c116_layer_active:
                    c116_retained_static_text_layer_active_count += 1
                c116_record_has_layer = True
            c116_primitive_count = numeric(
                record,
                "c116_retained_static_text_layer_primitive_count",
                "c116_static_text_raster_block_count",
            )
            if c116_primitive_count is not None:
                c116_required_field_counts[
                    "c116_retained_static_text_layer_primitive_count"
                ] += 1
                c116_retained_static_text_layer_primitive_count_values.append(
                    c116_primitive_count
                )
                c116_record_has_layer = True
            c116_swiftui_text_body_count = numeric(
                record,
                "c116_swiftui_static_text_body_count",
                "c116_static_text_swiftui_text_block_count",
            )
            if c116_swiftui_text_body_count is not None:
                c116_required_field_counts[
                    "c116_swiftui_static_text_body_count"
                ] += 1
                c116_swiftui_static_text_body_count_values.append(
                    c116_swiftui_text_body_count
                )
                c116_record_has_layer = True
            c116_lookup_count = numeric(
                record,
                "c116_static_text_raster_layer_cache_lookup_count",
            )
            if c116_lookup_count is not None:
                c116_required_field_counts[
                    "c116_static_text_raster_layer_cache_lookup_count"
                ] += 1
                c116_record_has_layer = True
            c116_cache_hits = numeric(
                record,
                "c116_static_text_raster_layer_cache_hit_count",
            )
            if c116_cache_hits is not None:
                c116_required_field_counts[
                    "c116_static_text_raster_layer_cache_hit_count"
                ] += 1
                if c116_is_playback_record:
                    c116_playback_static_text_raster_layer_cache_hit_count_values.append(
                        c116_cache_hits
                    )
                c116_record_has_layer = True
            c116_cache_misses = numeric(
                record,
                "c116_static_text_raster_layer_cache_miss_count",
            )
            if c116_cache_misses is not None:
                c116_required_field_counts[
                    "c116_static_text_raster_layer_cache_miss_count"
                ] += 1
                if c116_is_playback_record:
                    c116_playback_static_text_raster_layer_cache_miss_count_values.append(
                        c116_cache_misses
                    )
                c116_record_has_layer = True
            c116_rebuild_count = numeric(
                record,
                "c116_static_text_raster_layer_rebuild_count",
            )
            if c116_rebuild_count is not None:
                c116_required_field_counts[
                    "c116_static_text_raster_layer_rebuild_count"
                ] += 1
                if c116_is_playback_record:
                    c116_playback_static_text_raster_layer_rebuild_count_values.append(
                        c116_rebuild_count
                    )
                c116_record_has_layer = True
            c116_fallback_count = numeric(
                record,
                "c116_static_text_raster_layer_fallback_render_count",
            )
            if c116_fallback_count is not None:
                c116_required_field_counts[
                    "c116_static_text_raster_layer_fallback_render_count"
                ] += 1
                if c116_is_playback_record:
                    c116_playback_static_text_raster_layer_fallback_render_count_values.append(
                        c116_fallback_count
                    )
                c116_record_has_layer = True
            c116_stability_key = record.get(
                "c116_static_text_raster_layer_stability_key"
            )
            if isinstance(c116_stability_key, str) and c116_stability_key:
                c116_required_field_counts[
                    "c116_static_text_raster_layer_stability_key"
                ] += 1
                if c116_is_playback_record:
                    if (
                        previous_c116_playback_static_text_raster_layer_stability_key
                        is not None
                        and previous_c116_playback_static_text_raster_layer_stability_key
                        != c116_stability_key
                    ):
                        c116_playback_static_text_raster_layer_stability_key_change_count += 1
                    previous_c116_playback_static_text_raster_layer_stability_key = (
                        c116_stability_key
                    )
                c116_record_has_layer = True
            if c116_record_has_layer:
                c116_retained_static_text_layer_record_count += 1
                if c116_is_playback_record:
                    c116_retained_static_text_layer_playback_record_count += 1
                event_key = event_name if isinstance(event_name, str) and event_name else "unknown"
                c116_retained_static_text_layer_event_counts[event_key] += 1
            c119_record_has_surface_cache = False
            c119_surface_active = bool_value(
                record,
                "is_c119_static_text_surface_cache_active",
            )
            if c119_surface_active is not None:
                c119_required_field_counts[
                    "is_c119_static_text_surface_cache_active"
                ] += 1
                if c119_surface_active:
                    c119_static_text_surface_cache_active_count += 1
                c119_record_has_surface_cache = True
            for field_name, values in (
                (
                    "c119_static_text_source_tile_count",
                    c119_static_text_source_tile_count_values,
                ),
                (
                    "c119_static_text_composited_surface_count",
                    c119_static_text_composited_surface_count_values,
                ),
                (
                    "c119_static_text_composited_draw_count",
                    c119_static_text_composited_draw_count_values,
                ),
                (
                    "c119_static_text_tile_draw_reduction_count",
                    c119_static_text_tile_draw_reduction_count_values,
                ),
                (
                    "c119_static_text_tile_draw_reduction_ratio",
                    c119_static_text_tile_draw_reduction_ratio_values,
                ),
            ):
                value = numeric(record, field_name)
                if value is not None:
                    c119_required_field_counts[field_name] += 1
                    values.append(value)
                    c119_record_has_surface_cache = True
            for field_name, values in (
                (
                    "c119_static_text_surface_cache_lookup_count",
                    None,
                ),
                (
                    "c119_static_text_surface_cache_hit_count",
                    None,
                ),
                (
                    "c119_static_text_surface_cache_miss_count",
                    c119_playback_static_text_surface_cache_miss_count_values,
                ),
                (
                    "c119_static_text_surface_cache_rebuild_count",
                    c119_playback_static_text_surface_cache_rebuild_count_values,
                ),
                (
                    "c119_static_text_surface_cache_fallback_render_count",
                    c119_playback_static_text_surface_cache_fallback_count_values,
                ),
            ):
                value = numeric(record, field_name)
                if value is not None:
                    c119_required_field_counts[field_name] += 1
                    if c116_is_playback_record and values is not None:
                        values.append(value)
                    c119_record_has_surface_cache = True
            c119_surface_stability_key = record.get(
                "c119_static_text_surface_cache_stability_key"
            )
            if isinstance(c119_surface_stability_key, str) and c119_surface_stability_key:
                c119_required_field_counts[
                    "c119_static_text_surface_cache_stability_key"
                ] += 1
                if c116_is_playback_record:
                    if (
                        previous_c119_playback_static_text_surface_stability_key
                        is not None
                        and previous_c119_playback_static_text_surface_stability_key
                        != c119_surface_stability_key
                    ):
                        c119_static_text_surface_stability_key_change_count += 1
                    previous_c119_playback_static_text_surface_stability_key = (
                        c119_surface_stability_key
                    )
                c119_record_has_surface_cache = True
            if c119_record_has_surface_cache:
                c119_static_text_surface_cache_record_count += 1
            c120_record_has_overdraw = False
            c120_overdraw_active = bool_value(
                record,
                "is_c120_viewport_overdraw_attribution_active",
            )
            if c120_overdraw_active is not None:
                c120_required_field_counts[
                    "is_c120_viewport_overdraw_attribution_active"
                ] += 1
                if c120_overdraw_active:
                    c120_viewport_overdraw_active_count += 1
                c120_record_has_overdraw = True
            for field_name, values in (
                ("c120_viewport_width", c120_viewport_width_values),
                ("c120_content_width", c120_content_width_values),
                ("c120_visible_content_start_x", None),
                ("c120_visible_content_end_x", None),
                ("c120_visible_content_width", c120_visible_content_width_values),
                (
                    "c120_content_to_viewport_width_ratio",
                    c120_content_to_viewport_width_ratio_values,
                ),
                (
                    "c120_full_width_timeline_layer_count",
                    c120_full_width_timeline_layer_count_values,
                ),
                (
                    "c120_full_width_layer_excess_width",
                    c120_full_width_layer_excess_width_values,
                ),
                (
                    "c120_full_width_layer_draw_area_ratio",
                    c120_full_width_layer_draw_area_ratio_values,
                ),
            ):
                value = numeric(record, field_name)
                if value is not None:
                    c120_required_field_counts[field_name] += 1
                    if values is not None:
                        values.append(value)
                    c120_record_has_overdraw = True
            c120_owner_candidate = record.get("c120_viewport_overdraw_owner_candidate")
            if isinstance(c120_owner_candidate, str) and c120_owner_candidate:
                c120_required_field_counts[
                    "c120_viewport_overdraw_owner_candidate"
                ] += 1
                c120_owner_candidate_counts[c120_owner_candidate] += 1
                if c120_owner_candidate not in C120_VIEWPORT_OVERDRAW_OWNER_CANDIDATES:
                    c120_unknown_owner_candidate_counts[c120_owner_candidate] += 1
                c120_record_has_overdraw = True
            if c120_record_has_overdraw:
                c120_viewport_overdraw_record_count += 1
            c121_record_has_clipping = False
            c121_layer_clipping_active = bool_value(
                record,
                "is_c121_viewport_layer_clipping_active",
            )
            if c121_layer_clipping_active is not None:
                c121_required_field_counts[
                    "is_c121_viewport_layer_clipping_active"
                ] += 1
                if c121_layer_clipping_active:
                    c121_viewport_layer_clipping_active_count += 1
                c121_record_has_clipping = True
            for field_name, values in (
                ("c121_viewport_layer_origin_x", c121_viewport_layer_origin_x_values),
                ("c121_viewport_layer_width", c121_viewport_layer_width_values),
                (
                    "c121_clipped_timeline_layer_count",
                    c121_clipped_timeline_layer_count_values,
                ),
                (
                    "c121_full_width_timeline_layer_count_before",
                    c121_full_width_timeline_layer_count_before_values,
                ),
                (
                    "c121_full_width_timeline_layer_count_after",
                    c121_full_width_timeline_layer_count_after_values,
                ),
                (
                    "c121_layer_width_reduction_ratio",
                    c121_layer_width_reduction_ratio_values,
                ),
                (
                    "c121_viewport_layer_draw_area_ratio",
                    c121_viewport_layer_draw_area_ratio_values,
                ),
                (
                    "c121_full_width_draw_area_reduction_ratio",
                    c121_full_width_draw_area_reduction_ratio_values,
                ),
                (
                    "c121_visible_content_coverage_ratio",
                    c121_visible_content_coverage_ratio_values,
                ),
            ):
                value = numeric(record, field_name)
                if value is not None:
                    c121_required_field_counts[field_name] += 1
                    values.append(value)
                    c121_record_has_clipping = True
            c121_hit_test_overlay_preserved = bool_value(
                record,
                "c121_hit_test_overlay_preserved",
            )
            if c121_hit_test_overlay_preserved is not None:
                c121_required_field_counts[
                    "c121_hit_test_overlay_preserved"
                ] += 1
                if c121_hit_test_overlay_preserved:
                    c121_hit_test_overlay_preserved_count += 1
                else:
                    c121_hit_test_overlay_not_preserved_count += 1
                c121_record_has_clipping = True
            c121_owner_candidate = record.get(
                "c121_viewport_layer_clipping_owner_candidate"
            )
            if isinstance(c121_owner_candidate, str) and c121_owner_candidate:
                c121_required_field_counts[
                    "c121_viewport_layer_clipping_owner_candidate"
                ] += 1
                c121_owner_candidate_counts[c121_owner_candidate] += 1
                if (
                    c121_owner_candidate
                    not in C121_VIEWPORT_LAYER_CLIPPING_OWNER_CANDIDATES
                ):
                    c121_unknown_owner_candidate_counts[c121_owner_candidate] += 1
                c121_record_has_clipping = True
            if c121_record_has_clipping:
                c121_viewport_layer_clipping_record_count += 1
            c122_record_has_cache = False
            c122_active = bool_value(
                record,
                "is_c122_static_canvas_paint_cache_attribution_active",
            )
            if c122_active is not None:
                c122_required_field_counts[
                    "is_c122_static_canvas_paint_cache_attribution_active"
                ] += 1
                if c122_active:
                    c122_static_canvas_paint_cache_active_count += 1
                c122_record_has_cache = True
            for field_name, values, playback_values in (
                (
                    "c122_static_canvas_source_fill_primitive_count",
                    c122_static_canvas_source_fill_primitive_count_values,
                    c122_playback_static_canvas_source_fill_primitive_count_values,
                ),
                (
                    "c122_static_canvas_painted_fill_primitive_count",
                    c122_static_canvas_painted_fill_primitive_count_values,
                    c122_playback_static_canvas_painted_fill_primitive_count_values,
                ),
                (
                    "c122_static_canvas_visible_fill_primitive_count",
                    c122_static_canvas_visible_fill_primitive_count_values,
                    None,
                ),
                (
                    "c122_static_canvas_fill_paint_reduction_count",
                    c122_static_canvas_fill_paint_reduction_count_values,
                    None,
                ),
                (
                    "c122_static_canvas_fill_paint_reduction_ratio",
                    c122_static_canvas_fill_paint_reduction_ratio_values,
                    None,
                ),
                (
                    "c122_static_canvas_cache_hit_count",
                    None,
                    c122_playback_static_canvas_cache_hit_count_values,
                ),
                (
                    "c122_static_canvas_cache_miss_count",
                    None,
                    c122_playback_static_canvas_cache_miss_count_values,
                ),
                (
                    "c122_static_canvas_cache_rebuild_count",
                    None,
                    c122_playback_static_canvas_cache_rebuild_count_values,
                ),
                (
                    "c122_static_canvas_cache_fallback_render_count",
                    None,
                    c122_playback_static_canvas_cache_fallback_render_count_values,
                ),
                ("c122_static_canvas_cache_lookup_count", None, None),
            ):
                value = numeric(record, field_name)
                if value is not None:
                    c122_required_field_counts[field_name] += 1
                    if values is not None:
                        values.append(value)
                    if c116_is_playback_record and playback_values is not None:
                        playback_values.append(value)
                    c122_record_has_cache = True
            c122_cache_stability_key = record.get("c122_static_canvas_cache_stability_key")
            if isinstance(c122_cache_stability_key, str) and c122_cache_stability_key:
                c122_required_field_counts["c122_static_canvas_cache_stability_key"] += 1
                if c116_is_playback_record:
                    if (
                        previous_c122_playback_static_canvas_cache_stability_key is not None
                        and previous_c122_playback_static_canvas_cache_stability_key
                        != c122_cache_stability_key
                    ):
                        c122_static_canvas_cache_stability_key_change_count += 1
                    previous_c122_playback_static_canvas_cache_stability_key = (
                        c122_cache_stability_key
                    )
                c122_record_has_cache = True
            c122_owner_candidate = record.get(
                "c122_static_canvas_paint_cache_owner_candidate"
            )
            if isinstance(c122_owner_candidate, str) and c122_owner_candidate.strip():
                c122_required_field_counts[
                    "c122_static_canvas_paint_cache_owner_candidate"
                ] += 1
                normalized = (
                    c122_owner_candidate.strip().lower().replace("-", "_").replace(" ", "_")
                )
                if normalized in C122_STATIC_CANVAS_PAINT_CACHE_OWNER_CANDIDATES:
                    c122_owner_candidate_counts[normalized] += 1
                else:
                    c122_unknown_owner_candidate_counts[normalized] += 1
                c122_record_has_cache = True
            if c122_record_has_cache:
                c122_static_canvas_paint_cache_record_count += 1
            c123_record_has_pruning = False
            c123_active = bool_value(
                record,
                "is_c123_viewport_static_canvas_surface_pruning_active",
            )
            if c123_active is not None:
                c123_required_field_counts[
                    "is_c123_viewport_static_canvas_surface_pruning_active"
                ] += 1
                if c123_active:
                    c123_viewport_static_canvas_surface_pruning_active_count += 1
                c123_record_has_pruning = True
            for field_name, values, playback_values in (
                (
                    "c123_static_canvas_resolved_surface_count",
                    c123_static_canvas_resolved_surface_count_values,
                    c123_playback_static_canvas_resolved_surface_count_values,
                ),
                (
                    "c123_static_canvas_drawn_surface_count",
                    c123_static_canvas_drawn_surface_count_values,
                    c123_playback_static_canvas_drawn_surface_count_values,
                ),
                (
                    "c123_static_canvas_pruned_surface_count",
                    c123_static_canvas_pruned_surface_count_values,
                    None,
                ),
                (
                    "c123_static_canvas_surface_pruned_ratio",
                    c123_static_canvas_surface_pruned_ratio_values,
                    None,
                ),
                ("c123_static_canvas_viewport_min_x", None, None),
                ("c123_static_canvas_viewport_max_x", None, None),
            ):
                value = numeric(record, field_name)
                if value is not None:
                    c123_required_field_counts[field_name] += 1
                    if values is not None:
                        values.append(value)
                    if c116_is_playback_record and playback_values is not None:
                        playback_values.append(value)
                    c123_record_has_pruning = True
            c123_owner_candidate = record.get(
                "c123_viewport_static_canvas_surface_pruning_owner_candidate"
            )
            if isinstance(c123_owner_candidate, str) and c123_owner_candidate.strip():
                c123_required_field_counts[
                    "c123_viewport_static_canvas_surface_pruning_owner_candidate"
                ] += 1
                normalized = (
                    c123_owner_candidate.strip().lower().replace("-", "_").replace(" ", "_")
                )
                if normalized in C123_VIEWPORT_STATIC_CANVAS_SURFACE_PRUNING_OWNER_CANDIDATES:
                    c123_owner_candidate_counts[normalized] += 1
                else:
                    c123_unknown_owner_candidate_counts[normalized] += 1
                c123_record_has_pruning = True
            if c123_record_has_pruning:
                c123_viewport_static_canvas_surface_pruning_record_count += 1
            c124_record_has_pruning = False
            c124_active = bool_value(
                record,
                "is_c124_viewport_static_text_surface_pruning_active",
            )
            if c124_active is not None:
                c124_required_field_counts[
                    "is_c124_viewport_static_text_surface_pruning_active"
                ] += 1
                if c124_active:
                    c124_viewport_static_text_surface_pruning_active_count += 1
                c124_record_has_pruning = True
            for field_name, values, playback_values in (
                (
                    "c124_static_text_resolved_surface_count",
                    c124_static_text_resolved_surface_count_values,
                    c124_playback_static_text_resolved_surface_count_values,
                ),
                (
                    "c124_static_text_drawn_surface_count",
                    c124_static_text_drawn_surface_count_values,
                    c124_playback_static_text_drawn_surface_count_values,
                ),
                (
                    "c124_static_text_pruned_surface_count",
                    c124_static_text_pruned_surface_count_values,
                    None,
                ),
                (
                    "c124_static_text_surface_pruned_ratio",
                    c124_static_text_surface_pruned_ratio_values,
                    None,
                ),
                ("c124_static_text_viewport_min_x", None, None),
                ("c124_static_text_viewport_max_x", None, None),
            ):
                value = numeric(record, field_name)
                if value is not None:
                    c124_required_field_counts[field_name] += 1
                    if values is not None:
                        values.append(value)
                    if c116_is_playback_record and playback_values is not None:
                        playback_values.append(value)
                    c124_record_has_pruning = True
            c124_owner_candidate = record.get(
                "c124_viewport_static_text_surface_pruning_owner_candidate"
            )
            if isinstance(c124_owner_candidate, str) and c124_owner_candidate.strip():
                c124_required_field_counts[
                    "c124_viewport_static_text_surface_pruning_owner_candidate"
                ] += 1
                normalized = (
                    c124_owner_candidate.strip().lower().replace("-", "_").replace(" ", "_")
                )
                if normalized in C124_VIEWPORT_STATIC_TEXT_SURFACE_PRUNING_OWNER_CANDIDATES:
                    c124_owner_candidate_counts[normalized] += 1
                else:
                    c124_unknown_owner_candidate_counts[normalized] += 1
                c124_record_has_pruning = True
            if c124_record_has_pruning:
                c124_viewport_static_text_surface_pruning_record_count += 1
            c125_record_has_pruning = False
            c125_active = bool_value(
                record,
                "is_c125_viewport_static_text_source_pruning_active",
            )
            if c125_active is not None:
                c125_required_field_counts[
                    "is_c125_viewport_static_text_source_pruning_active"
                ] += 1
                if c125_active:
                    c125_viewport_static_text_source_pruning_active_count += 1
                c125_record_has_pruning = True
            for field_name, values, playback_values in (
                (
                    "c125_static_text_baseline_source_block_count",
                    c125_static_text_baseline_source_block_count_values,
                    c125_playback_static_text_baseline_source_block_count_values,
                ),
                (
                    "c125_static_text_prepared_source_block_count",
                    c125_static_text_prepared_source_block_count_values,
                    c125_playback_static_text_prepared_source_block_count_values,
                ),
                (
                    "c125_static_text_source_block_skipped_count",
                    c125_static_text_source_block_skipped_count_values,
                    None,
                ),
                (
                    "c125_static_text_source_block_skipped_ratio",
                    c125_static_text_source_block_skipped_ratio_values,
                    None,
                ),
                (
                    "c125_static_text_critical_preserved_source_block_count",
                    c125_static_text_critical_preserved_source_block_count_values,
                    None,
                ),
                ("c125_static_text_source_window_min_x", None, None),
                ("c125_static_text_source_window_max_x", None, None),
            ):
                value = numeric(record, field_name)
                if value is not None:
                    c125_required_field_counts[field_name] += 1
                    if values is not None:
                        values.append(value)
                    if c116_is_playback_record and playback_values is not None:
                        playback_values.append(value)
                    c125_record_has_pruning = True
            c125_owner_candidate = record.get(
                "c125_viewport_static_text_source_pruning_owner_candidate"
            )
            if isinstance(c125_owner_candidate, str) and c125_owner_candidate.strip():
                c125_required_field_counts[
                    "c125_viewport_static_text_source_pruning_owner_candidate"
                ] += 1
                normalized = (
                    c125_owner_candidate.strip().lower().replace("-", "_").replace(" ", "_")
                )
                if normalized in C125_VIEWPORT_STATIC_TEXT_SOURCE_PRUNING_OWNER_CANDIDATES:
                    c125_owner_candidate_counts[normalized] += 1
                else:
                    c125_unknown_owner_candidate_counts[normalized] += 1
                c125_record_has_pruning = True
            if c125_record_has_pruning:
                c125_viewport_static_text_source_pruning_record_count += 1
            c132_record_has_layout_cache = False
            c132_is_playback_record = (
                record.get("is_playing") is True or record.get("reason") == "playback_tick"
            )
            if event_name == "timeline_render_packet_sample":
                c132_active = bool_value(
                    record,
                    "is_c132_retained_visible_window_layout_cache_active",
                )
                if c132_active is not None:
                    c132_required_field_counts[
                        "is_c132_retained_visible_window_layout_cache_active"
                    ] += 1
                    if c132_active:
                        c132_retained_visible_window_layout_cache_active_count += 1
                    c132_record_has_layout_cache = True
                for field_name, values, playback_values in (
                    (
                        "c132_retained_visible_window_layout_cache_lookup_count",
                        c132_retained_visible_window_layout_cache_lookup_count_values,
                        c132_playback_retained_visible_window_layout_cache_lookup_count_values,
                    ),
                    (
                        "c132_retained_visible_window_layout_cache_hit_count",
                        c132_retained_visible_window_layout_cache_hit_count_values,
                        c132_playback_retained_visible_window_layout_cache_hit_count_values,
                    ),
                    (
                        "c132_retained_visible_window_layout_cache_miss_count",
                        c132_retained_visible_window_layout_cache_miss_count_values,
                        c132_playback_retained_visible_window_layout_cache_miss_count_values,
                    ),
                    (
                        "c132_retained_visible_window_layout_cache_block_count",
                        c132_retained_visible_window_layout_cache_block_count_values,
                        c132_playback_retained_visible_window_layout_cache_block_count_values,
                    ),
                    (
                        "c132_retained_visible_window_layout_cache_frame_span",
                        c132_retained_visible_window_layout_cache_frame_span_values,
                        c132_playback_retained_visible_window_layout_cache_frame_span_values,
                    ),
                ):
                    value = numeric(record, field_name)
                    if value is not None:
                        c132_required_field_counts[field_name] += 1
                        values.append(value)
                        if c132_is_playback_record:
                            playback_values.append(value)
                        c132_record_has_layout_cache = True
                c132_cache_hit = bool_value(
                    record,
                    "c132_retained_visible_window_layout_cache_hit",
                )
                if c132_cache_hit is not None:
                    c132_required_field_counts[
                        "c132_retained_visible_window_layout_cache_hit"
                    ] += 1
                    if c132_cache_hit:
                        c132_retained_visible_window_layout_cache_hit_record_count += 1
                        if c132_is_playback_record:
                            c132_playback_retained_visible_window_layout_cache_hit_record_count += 1
                    c132_record_has_layout_cache = True
            if c132_record_has_layout_cache:
                c132_retained_visible_window_layout_cache_record_count += 1
            c117_boundary_record_has_evidence = False
            c117_boundary_active = bool_value(
                record,
                "is_c117_boundary_position_publish_reducer_active",
            )
            if c117_boundary_active is not None:
                c117_boundary_required_field_counts[
                    "is_c117_boundary_position_publish_reducer_active"
                ] += 1
                if c117_boundary_active:
                    c117_boundary_position_publish_reducer_active_count += 1
                c117_boundary_record_has_evidence = True
            for field_name, values in (
                (
                    "c117_boundary_position_publish_attempt_count",
                    c117_boundary_position_publish_attempt_count_values,
                ),
                (
                    "c117_boundary_position_publish_suppressed_count",
                    c117_boundary_position_publish_suppressed_count_values,
                ),
                (
                    "c117_boundary_position_publish_sent_count",
                    c117_boundary_position_publish_sent_count_values,
                ),
            ):
                value = numeric(record, field_name)
                if value is not None:
                    c117_boundary_required_field_counts[field_name] += 1
                    values.append(value)
                    c117_boundary_record_has_evidence = True
            value = numeric(record, "c117_playback_position_publish_count")
            if value is not None:
                c117_playback_position_publish_count_values.append(value)
                c117_boundary_record_has_evidence = True
            value = numeric(record, "c117_boundary_position_publish_suppression_window_ms")
            if value is not None:
                c117_boundary_required_field_counts[
                    "c117_boundary_position_publish_suppression_window_ms"
                ] += 1
                c117_boundary_record_has_evidence = True
            c117_boundary_candidate = record.get(
                "c117_boundary_position_publish_owner_candidate"
            )
            if isinstance(c117_boundary_candidate, str) and c117_boundary_candidate.strip():
                c117_boundary_required_field_counts[
                    "c117_boundary_position_publish_owner_candidate"
                ] += 1
                normalized = c117_boundary_candidate.strip().lower().replace("-", "_").replace(" ", "_")
                if normalized in C117_OWNER_CANDIDATES:
                    c117_owner_candidate_counts[normalized] += 1
                else:
                    c117_unknown_owner_candidate_counts[normalized] += 1
                c117_boundary_record_has_evidence = True
            if c117_boundary_record_has_evidence:
                c117_boundary_position_publish_reducer_record_count += 1

            c117_render_clock_record_has_evidence = False
            c117_render_clock_active = bool_value(
                record,
                "is_c117_render_clock_surface_evidence_active",
            )
            if c117_render_clock_active is not None:
                c117_render_clock_required_field_counts[
                    "is_c117_render_clock_surface_evidence_active"
                ] += 1
                if c117_render_clock_active:
                    c117_render_clock_surface_active_count += 1
                c117_render_clock_record_has_evidence = True
            for field_name, values in (
                ("c117_timeline_zoom_scale", c117_timeline_zoom_scale_values),
                ("c117_content_width", c117_content_width_values),
                ("c117_render_clock_body_publish_count", c117_render_clock_body_publish_count_values),
                (
                    "c117_render_clock_skipped_by_pixel_threshold_count",
                    c117_render_clock_skipped_by_pixel_threshold_count_values,
                ),
                ("c117_render_clock_publish_rate_hz", c117_render_clock_publish_rate_values),
            ):
                value = numeric(record, field_name)
                if value is not None:
                    c117_render_clock_required_field_counts[field_name] += 1
                    values.append(value)
                    c117_render_clock_record_has_evidence = True
            c117_render_clock_candidate = record.get("c117_compositor_owner_candidate")
            if (
                event_name == "timeline_playback_tick_coalescing_budget"
                and isinstance(c117_render_clock_candidate, str)
                and c117_render_clock_candidate.strip()
            ):
                c117_render_clock_required_field_counts[
                    "c117_compositor_owner_candidate"
                ] += 1
                normalized = c117_render_clock_candidate.strip().lower().replace("-", "_").replace(" ", "_")
                if normalized in C117_OWNER_CANDIDATES:
                    c117_owner_candidate_counts[normalized] += 1
                else:
                    c117_unknown_owner_candidate_counts[normalized] += 1
                c117_render_clock_record_has_evidence = True
            if c117_render_clock_record_has_evidence:
                c117_render_clock_surface_record_count += 1

            c118_record_has_evidence = False
            c118_active = bool_value(
                record,
                "is_c118_high_zoom_render_clock_budget_active",
            )
            if c118_active is not None:
                c118_required_field_counts[
                    "is_c118_high_zoom_render_clock_budget_active"
                ] += 1
                if c118_active:
                    c118_high_zoom_render_clock_budget_active_count += 1
                c118_record_has_evidence = True
            for field_name, values in (
                (
                    "c118_render_clock_min_publish_delta_ms",
                    c118_render_clock_min_publish_delta_ms_values,
                ),
                (
                    "c118_render_clock_source_frame_delta_ms",
                    c118_render_clock_source_frame_delta_ms_values,
                ),
                (
                    "c118_render_clock_target_publish_rate_hz",
                    c118_render_clock_target_publish_rate_values,
                ),
                (
                    "c118_render_clock_publish_rate_hz",
                    c118_render_clock_publish_rate_values,
                ),
            ):
                value = numeric(record, field_name)
                if value is not None:
                    c118_required_field_counts[field_name] += 1
                    values.append(value)
                    c118_record_has_evidence = True
            c118_owner_candidate = record.get("c118_render_clock_owner_candidate")
            if isinstance(c118_owner_candidate, str) and c118_owner_candidate.strip():
                c118_required_field_counts["c118_render_clock_owner_candidate"] += 1
                normalized = c118_owner_candidate.strip().lower().replace("-", "_").replace(" ", "_")
                if normalized in C118_RENDER_CLOCK_OWNER_CANDIDATES:
                    c118_render_clock_owner_candidate_counts[normalized] += 1
                else:
                    c118_unknown_owner_candidate_counts[normalized] += 1
                c118_record_has_evidence = True
            if c118_record_has_evidence:
                c118_high_zoom_render_clock_budget_record_count += 1

            c117_compositor_record_has_evidence = False
            c117_compositor_active = bool_value(
                record,
                "is_c117_compositor_attribution_active",
            )
            if c117_compositor_active is not None:
                c117_compositor_required_field_counts[
                    "is_c117_compositor_attribution_active"
                ] += 1
                if c117_compositor_active:
                    c117_compositor_active_count += 1
                c117_compositor_record_has_evidence = True
            for field_name, values in (
                ("c117_static_canvas_draw_count", c117_static_canvas_draw_count_values),
                ("c117_static_text_tile_draw_count", c117_static_text_tile_draw_count_values),
                ("c117_dynamic_overlay_draw_count", c117_dynamic_overlay_draw_count_values),
                (
                    "c117_localized_playback_overlay_draw_count",
                    c117_localized_playback_overlay_draw_count_values,
                ),
            ):
                value = numeric(record, field_name)
                if value is not None:
                    c117_compositor_required_field_counts[field_name] += 1
                    values.append(value)
                    c117_compositor_record_has_evidence = True
            c117_compositor_stability_key = record.get("c117_compositor_stability_key")
            if isinstance(c117_compositor_stability_key, str) and c117_compositor_stability_key:
                c117_compositor_required_field_counts["c117_compositor_stability_key"] += 1
                if c116_is_playback_record:
                    if (
                        previous_c117_playback_compositor_stability_key is not None
                        and previous_c117_playback_compositor_stability_key
                        != c117_compositor_stability_key
                    ):
                        c117_compositor_stability_key_change_count += 1
                    previous_c117_playback_compositor_stability_key = (
                        c117_compositor_stability_key
                    )
                c117_compositor_record_has_evidence = True
            c117_compositor_candidate = record.get("c117_compositor_owner_candidate")
            if (
                event_name == "timeline_render_packet_sample"
                and isinstance(c117_compositor_candidate, str)
                and c117_compositor_candidate.strip()
            ):
                c117_compositor_required_field_counts[
                    "c117_compositor_owner_candidate"
                ] += 1
                normalized = c117_compositor_candidate.strip().lower().replace("-", "_").replace(" ", "_")
                if normalized in C117_OWNER_CANDIDATES:
                    c117_owner_candidate_counts[normalized] += 1
                else:
                    c117_unknown_owner_candidate_counts[normalized] += 1
                c117_compositor_record_has_evidence = True
            if c117_compositor_record_has_evidence:
                c117_compositor_record_count += 1
            c106_record_has_ownership = False
            overlay_packet_key = record.get("c106_overlay_packet_stability_key")
            if isinstance(overlay_packet_key, str) and overlay_packet_key:
                c106_required_field_counts["c106_overlay_packet_stability_key"] += 1
                c106_overlay_packet_stability_keys.append(overlay_packet_key)
                c106_record_has_ownership = True
                if record.get("is_playing") is True or record.get("reason") == "playback_tick":
                    if (
                        previous_c106_playback_overlay_packet_stability_key is not None
                        and previous_c106_playback_overlay_packet_stability_key != overlay_packet_key
                    ):
                        c106_playback_overlay_packet_stability_key_change_count += 1
                    previous_c106_playback_overlay_packet_stability_key = overlay_packet_key
            dynamic_overlay_count = numeric(record, "c106_dynamic_overlay_count")
            if dynamic_overlay_count is not None:
                c106_required_field_counts["c106_dynamic_overlay_count"] += 1
                c106_dynamic_overlay_count_values.append(dynamic_overlay_count)
                c106_record_has_ownership = True
            dynamic_overlay_separated = bool_value(
                record,
                "c106_dynamic_overlay_separated_from_static_signature",
            )
            if dynamic_overlay_separated is not None:
                c106_required_field_counts[
                    "c106_dynamic_overlay_separated_from_static_signature"
                ] += 1
                if dynamic_overlay_separated:
                    c106_dynamic_overlay_separated_from_static_signature_count += 1
                c106_record_has_ownership = True
            static_packet_ignores_dynamic = bool_value(
                record,
                "c106_static_packet_ignores_dynamic_overlay_position",
            )
            if static_packet_ignores_dynamic is not None:
                c106_required_field_counts[
                    "c106_static_packet_ignores_dynamic_overlay_position"
                ] += 1
                if static_packet_ignores_dynamic:
                    c106_static_packet_ignores_dynamic_overlay_position_count += 1
                c106_record_has_ownership = True
            if c106_record_has_ownership:
                c106_overlay_ownership_record_count += 1
                if record.get("is_playing") is True or record.get("reason") == "playback_tick":
                    c106_overlay_ownership_playback_record_count += 1
                event_key = event_name if isinstance(event_name, str) and event_name else "unknown"
                c106_overlay_ownership_event_counts[event_key] += 1
            c110_record_has_evidence = False
            c110_active = bool_value(
                record,
                "is_c110_localized_boundary_visual_transaction_active",
            )
            if c110_active is not None:
                c110_required_field_counts[
                    "is_c110_localized_boundary_visual_transaction_active"
                ] += 1
                if c110_active:
                    c110_localized_visual_transaction_active_count += 1
                c110_record_has_evidence = True
            transaction_id = record.get("c110_boundary_visual_transaction_id")
            if isinstance(transaction_id, str) and transaction_id:
                c110_required_field_counts["c110_boundary_visual_transaction_id"] += 1
                c110_record_has_evidence = True
            transaction_kind = record.get("c110_boundary_visual_transaction_kind")
            if isinstance(transaction_kind, str) and transaction_kind:
                c110_required_field_counts["c110_boundary_visual_transaction_kind"] += 1
                c110_boundary_visual_transaction_kind_counts[transaction_kind] += 1
                c110_record_has_evidence = True
            cell_update_count = numeric(
                record,
                "c110_boundary_visual_transaction_cell_update_count",
            )
            if cell_update_count is not None:
                c110_required_field_counts[
                    "c110_boundary_visual_transaction_cell_update_count"
                ] += 1
                c110_boundary_visual_transaction_cell_update_count_values.append(
                    cell_update_count
                )
                if record_timestamp is not None:
                    c110_boundary_visual_transaction_cell_update_count_samples.append(
                        (record_timestamp, cell_update_count)
                    )
                c110_record_has_evidence = True
            highlight_update_count = numeric(
                record,
                "c110_active_highlight_localized_update_count",
            )
            if highlight_update_count is not None:
                c110_required_field_counts[
                    "c110_active_highlight_localized_update_count"
                ] += 1
                c110_active_highlight_localized_update_count_values.append(
                    highlight_update_count
                )
                if record_timestamp is not None:
                    c110_active_highlight_localized_update_count_samples.append(
                        (record_timestamp, highlight_update_count)
                    )
                c110_record_has_evidence = True
            previous_subtitle_id = record.get("c110_active_highlight_previous_subtitle_id")
            next_subtitle_id = record.get("c110_active_highlight_next_subtitle_id")
            if isinstance(previous_subtitle_id, str) and previous_subtitle_id:
                c110_required_field_counts[
                    "c110_active_highlight_previous_subtitle_id"
                ] += 1
                c110_record_has_evidence = True
            if isinstance(next_subtitle_id, str) and next_subtitle_id:
                c110_required_field_counts[
                    "c110_active_highlight_next_subtitle_id"
                ] += 1
                c110_record_has_evidence = True
            if (
                isinstance(previous_subtitle_id, str)
                and previous_subtitle_id
                and isinstance(next_subtitle_id, str)
                and next_subtitle_id
            ):
                c110_previous_next_cell_identity_record_count += 1
            whole_surface_invalidation_count = numeric(
                record,
                "c110_video_state_whole_surface_invalidation_count",
            )
            if whole_surface_invalidation_count is not None:
                c110_required_field_counts[
                    "c110_video_state_whole_surface_invalidation_count"
                ] += 1
                c110_video_state_whole_surface_invalidation_count_values.append(
                    whole_surface_invalidation_count
                )
                if record_timestamp is not None:
                    c110_video_state_whole_surface_invalidation_count_samples.append(
                        (record_timestamp, whole_surface_invalidation_count)
                    )
                c110_record_has_evidence = True
            if c110_record_has_evidence:
                c110_localized_visual_transaction_record_count += 1
                if record_timestamp is not None:
                    c110_localized_visual_transaction_timestamps.append(record_timestamp)
            c111_record_has_evidence = False
            c111_suppressed = bool_value(
                record,
                "is_c111_playback_visual_active_subtitle_publish_suppressed",
            )
            if c111_suppressed is not None:
                c111_required_field_counts[
                    "is_c111_playback_visual_active_subtitle_publish_suppressed"
                ] += 1
                if c111_suppressed:
                    c111_root_active_subtitle_suppression_active_count += 1
                c111_record_has_evidence = True
            root_publish_count = numeric(
                record,
                "c111_root_active_subtitle_publish_count",
            )
            if root_publish_count is not None:
                c111_required_field_counts[
                    "c111_root_active_subtitle_publish_count"
                ] += 1
                c111_root_active_subtitle_publish_count_values.append(root_publish_count)
                if record_timestamp is not None:
                    c111_root_active_subtitle_publish_count_samples.append(
                        (record_timestamp, root_publish_count)
                    )
                c111_record_has_evidence = True
            suppressed_count = numeric(
                record,
                "c111_root_active_subtitle_publish_suppressed_count",
            )
            if suppressed_count is not None:
                c111_required_field_counts[
                    "c111_root_active_subtitle_publish_suppressed_count"
                ] += 1
                c111_root_active_subtitle_publish_suppressed_count_values.append(
                    suppressed_count
                )
                if record_timestamp is not None:
                    c111_root_active_subtitle_publish_suppressed_count_samples.append(
                        (record_timestamp, suppressed_count)
                    )
                c111_record_has_evidence = True
            bus_publish_count = numeric(
                record,
                "c111_visual_transaction_bus_publish_count",
            )
            if bus_publish_count is not None:
                c111_required_field_counts[
                    "c111_visual_transaction_bus_publish_count"
                ] += 1
                c111_visual_transaction_bus_publish_count_values.append(bus_publish_count)
                if record_timestamp is not None:
                    c111_visual_transaction_bus_publish_count_samples.append(
                        (record_timestamp, bus_publish_count)
                    )
                    c112_overlay_fanout_count_values.append(bus_publish_count)
                    c112_overlay_fanout_count_samples.append(
                        (record_timestamp, bus_publish_count)
                    )
                c111_record_has_evidence = True
            snap_state = record.get("c111_snap_state")
            if isinstance(snap_state, str) and snap_state:
                normalized_snap_state = snap_state.strip().lower()
                c111_required_field_counts["c111_snap_state"] += 1
                c111_snap_state_counts[normalized_snap_state] += 1
                c111_record_has_evidence = True
            else:
                normalized_snap_state = ""
            snap_tick_budget_ms = numeric(
                record,
                "c111_snap_tick_budget_ms",
                "c111_snap_on_tick_budget_ms",
                "c111_snap_off_tick_budget_ms",
            )
            if snap_tick_budget_ms is not None:
                c111_required_field_counts["c111_snap_tick_budget_ms"] += 1
                c111_snap_tick_budget_ms_values.append(snap_tick_budget_ms)
                if record_timestamp is not None:
                    c111_snap_tick_budget_ms_samples.append(
                        (record_timestamp, snap_tick_budget_ms)
                    )
                if normalized_snap_state in {"on", "true", "1", "snap_on"}:
                    c111_snap_on_tick_budget_ms_values.append(snap_tick_budget_ms)
                elif normalized_snap_state in {"off", "false", "0", "snap_off"}:
                    c111_snap_off_tick_budget_ms_values.append(snap_tick_budget_ms)
                c111_record_has_evidence = True
            snap_on_tick_budget_ms = numeric(record, "c111_snap_on_tick_budget_ms")
            if snap_on_tick_budget_ms is not None:
                c111_snap_on_tick_budget_ms_values.append(snap_on_tick_budget_ms)
            snap_off_tick_budget_ms = numeric(record, "c111_snap_off_tick_budget_ms")
            if snap_off_tick_budget_ms is not None:
                c111_snap_off_tick_budget_ms_values.append(snap_off_tick_budget_ms)
            boundary_visual_transaction_count = numeric(
                record,
                "c111_boundary_near_visual_transaction_count",
            )
            if boundary_visual_transaction_count is not None:
                c111_required_field_counts[
                    "c111_boundary_near_visual_transaction_count"
                ] += 1
                c111_boundary_near_visual_transaction_count_values.append(
                    boundary_visual_transaction_count
                )
                if record_timestamp is not None:
                    c111_boundary_near_visual_transaction_count_samples.append(
                        (record_timestamp, boundary_visual_transaction_count)
                    )
                c111_record_has_evidence = True
            if c111_record_has_evidence:
                c111_root_active_subtitle_suppression_record_count += 1
                if record_timestamp is not None:
                    c111_snap_cpu_cause_timestamps.append(record_timestamp)
            c112_record_has_evidence = False
            c112_active = bool_value(
                record,
                "is_c112_tick_scheduler_evidence_active",
                "is_c112_boundary_cpu_owner_selection_active",
            )
            if c112_active is not None:
                c112_required_field_counts[
                    "is_c112_tick_scheduler_evidence_active"
                ] += 1
                if c112_active:
                    c112_boundary_cpu_owner_selection_active_count += 1
                c112_record_has_evidence = True
            c112_expected_skip = bool_value(
                record,
                "is_c112_display_tick_skip_expected_by_pixel_threshold",
            )
            if c112_expected_skip is not None:
                c112_required_field_counts[
                    "is_c112_display_tick_skip_expected_by_pixel_threshold"
                ] += 1
                if c112_expected_skip:
                    c112_display_tick_skip_expected_count += 1
                else:
                    c112_display_tick_skip_unexpected_count += 1
                c112_record_has_evidence = True
            c112_tick_skip_burst = numeric(
                record,
                "timeline_playback_tick_skip_count",
                "c112_boundary_tick_skip_burst_count",
            )
            if c112_tick_skip_burst is not None:
                c112_boundary_tick_skip_burst_count_values.append(c112_tick_skip_burst)
                if record_timestamp is not None:
                    c112_boundary_tick_skip_burst_count_samples.append(
                        (record_timestamp, c112_tick_skip_burst)
                    )
                if "c112_boundary_tick_skip_burst_count" in record:
                    c112_record_has_evidence = True
            display_link_rate = numeric(record, "c112_display_link_tick_rate_hz")
            if display_link_rate is not None:
                c112_required_field_counts["c112_display_link_tick_rate_hz"] += 1
                c112_display_link_tick_rate_values.append(display_link_rate)
                c112_record_has_evidence = True
            visual_publish_rate = numeric(record, "c112_visual_publish_rate_hz")
            if visual_publish_rate is not None:
                c112_required_field_counts["c112_visual_publish_rate_hz"] += 1
                c112_visual_publish_rate_values.append(visual_publish_rate)
                c112_record_has_evidence = True
            target_publish_rate = numeric(record, "c112_target_visual_publish_rate_hz")
            if target_publish_rate is not None:
                c112_required_field_counts["c112_target_visual_publish_rate_hz"] += 1
                c112_target_visual_publish_rate_values.append(target_publish_rate)
                c112_record_has_evidence = True
            observed_skip_ratio = numeric(record, "c112_observed_tick_skip_ratio")
            if observed_skip_ratio is not None:
                c112_required_field_counts["c112_observed_tick_skip_ratio"] += 1
                c112_observed_tick_skip_ratio_values.append(observed_skip_ratio)
                c112_record_has_evidence = True
            expected_skip_ratio = numeric(record, "c112_expected_tick_skip_ratio")
            if expected_skip_ratio is not None:
                c112_required_field_counts["c112_expected_tick_skip_ratio"] += 1
                c112_expected_tick_skip_ratio_values.append(expected_skip_ratio)
                c112_record_has_evidence = True
            publish_delta_target_ms = numeric(record, "c112_publish_delta_target_ms")
            if publish_delta_target_ms is not None:
                c112_required_field_counts["c112_publish_delta_target_ms"] += 1
                c112_publish_delta_target_ms_values.append(publish_delta_target_ms)
                c112_record_has_evidence = True
            c112_overlay_fanout = numeric(record, "c112_overlay_fanout_count")
            if c112_overlay_fanout is not None:
                c112_overlay_fanout_count_values.append(c112_overlay_fanout)
                if record_timestamp is not None:
                    c112_overlay_fanout_count_samples.append(
                        (record_timestamp, c112_overlay_fanout)
                    )
                c112_record_has_evidence = True
            c112_visible_density = numeric(record, "c112_visible_density_count")
            if c112_visible_density is not None:
                c112_visible_density_count_values.append(c112_visible_density)
                if record_timestamp is not None:
                    c112_visible_density_count_samples.append(
                        (record_timestamp, c112_visible_density)
                    )
                c112_record_has_evidence = True
            c112_owner_candidate = record.get("c112_boundary_cpu_owner_candidate")
            if isinstance(c112_owner_candidate, str) and c112_owner_candidate.strip():
                normalized_c112_owner_candidate = (
                    c112_owner_candidate.strip().lower().replace("-", "_")
                )
                if normalized_c112_owner_candidate in C112_BOUNDARY_CPU_OWNER_CANDIDATES:
                    c112_boundary_cpu_owner_candidate_counts[
                        normalized_c112_owner_candidate
                    ] += 1
                else:
                    c112_boundary_cpu_owner_unknown_candidate_counts[
                        normalized_c112_owner_candidate
                    ] += 1
                c112_record_has_evidence = True
            elif c112_active is not None:
                if c112_expected_skip is True:
                    c112_boundary_cpu_owner_candidate_counts["none"] += 1
                elif c112_tick_skip_burst is not None and c112_tick_skip_burst > 0:
                    c112_boundary_cpu_owner_candidate_counts["boundary_tick_skip"] += 1
                else:
                    c112_boundary_cpu_owner_candidate_counts["none"] += 1
            if c112_record_has_evidence:
                c112_boundary_cpu_owner_selection_record_count += 1
                if record_timestamp is not None:
                    c112_boundary_cpu_owner_selection_timestamps.append(record_timestamp)
            c113_record_has_evidence = False
            c113_active = bool_value(
                record,
                "is_c113_visible_density_primitive_pressure_evidence_active",
                "is_c113_primitive_pressure_evidence_active",
            )
            if c113_active is not None:
                c113_required_field_counts[
                    "is_c113_visible_density_primitive_pressure_evidence_active"
                ] += 1
                if c113_active:
                    c113_visible_density_primitive_pressure_active_count += 1
                c113_record_has_evidence = True
            c113_visible_density = numeric(
                record,
                "c113_visible_density_count",
                "c113_visible_subtitle_render_node_count",
            )
            if c113_visible_density is not None:
                c113_required_field_counts["c113_visible_density_count"] += 1
                c113_visible_density_count_values.append(c113_visible_density)
                if record_timestamp is not None:
                    c113_visible_density_count_samples.append(
                        (record_timestamp, c113_visible_density)
                    )
                c113_record_has_evidence = True
            c113_static_primitive_count = numeric(
                record,
                "c113_static_primitive_count",
                "c113_retained_static_primitive_count",
            )
            if c113_static_primitive_count is not None:
                c113_required_field_counts["c113_static_primitive_count"] += 1
                c113_static_primitive_count_values.append(c113_static_primitive_count)
                if record_timestamp is not None:
                    c113_static_primitive_count_samples.append(
                        (record_timestamp, c113_static_primitive_count)
                    )
                c113_record_has_evidence = True
            c113_dynamic_primitive_count = numeric(
                record,
                "c113_dynamic_primitive_count",
            )
            if c113_dynamic_primitive_count is not None:
                c113_dynamic_primitive_count_values.append(c113_dynamic_primitive_count)
                if record_timestamp is not None:
                    c113_dynamic_primitive_count_samples.append(
                        (record_timestamp, c113_dynamic_primitive_count)
                    )
                c113_record_has_evidence = True
            c113_primitive_pressure_score = numeric(
                record,
                "c113_primitive_pressure_score",
                "c113_static_primitive_pressure_score",
            )
            if c113_primitive_pressure_score is not None:
                c113_required_field_counts["c113_primitive_pressure_score"] += 1
                c113_primitive_pressure_score_values.append(
                    c113_primitive_pressure_score
                )
                if record_timestamp is not None:
                    c113_primitive_pressure_score_samples.append(
                        (record_timestamp, c113_primitive_pressure_score)
                    )
                c113_record_has_evidence = True
            c113_violation_detected = bool_value(
                record,
                "is_c113_primitive_pressure_violation_detected",
                "is_c113_visible_density_primitive_pressure_violation_detected",
            )
            c113_violation_count = numeric(
                record,
                "c113_primitive_pressure_violation_count",
                "c113_visible_density_primitive_pressure_violation_count",
            )
            if c113_violation_count is None and c113_violation_detected is not None:
                c113_violation_count = 1.0 if c113_violation_detected else 0.0
            if c113_violation_count is not None:
                c113_required_field_counts[
                    "c113_primitive_pressure_violation_count"
                ] += 1
                c113_primitive_pressure_violation_count_values.append(
                    c113_violation_count
                )
                if record_timestamp is not None:
                    c113_primitive_pressure_violation_count_samples.append(
                        (record_timestamp, c113_violation_count)
                    )
                c113_record_has_evidence = True
            c113_owner_candidate = record.get(
                "c113_visible_density_primitive_pressure_owner_candidate",
                record.get("c113_primitive_pressure_owner_candidate"),
            )
            if isinstance(c113_owner_candidate, str) and c113_owner_candidate.strip():
                c113_required_field_counts[
                    "c113_visible_density_primitive_pressure_owner_candidate"
                ] += 1
                normalized_c113_owner_candidate = (
                    c113_owner_candidate.strip()
                    .lower()
                    .replace("-", "_")
                    .replace(" ", "_")
                )
                if (
                    normalized_c113_owner_candidate
                    in C113_VISIBLE_DENSITY_PRIMITIVE_PRESSURE_OWNER_CANDIDATES
                ):
                    c113_owner_candidate_counts[normalized_c113_owner_candidate] += 1
                else:
                    c113_unknown_owner_candidate_counts[
                        normalized_c113_owner_candidate
                    ] += 1
                c113_record_has_evidence = True
            if c113_record_has_evidence:
                c113_visible_density_primitive_pressure_record_count += 1
                if record_timestamp is not None:
                    c113_visible_density_primitive_pressure_timestamps.append(
                        record_timestamp
                    )
            c114_record_has_evidence = False
            c114_active = bool_value(
                record,
                *C114_DENSE_SUBTITLE_TRACK_PRIMITIVE_REDUCER_EVIDENCE_FIELD_ALIASES[
                    "is_c114_dense_subtitle_track_primitive_reducer_active"
                ],
            )
            if c114_active is not None:
                c114_required_field_counts[
                    "is_c114_dense_subtitle_track_primitive_reducer_active"
                ] += 1
                if c114_active:
                    c114_dense_subtitle_track_primitive_reducer_active_count += 1
                c114_record_has_evidence = True
            c114_interactive_reduction = numeric(
                record,
                *C114_DENSE_SUBTITLE_TRACK_PRIMITIVE_REDUCER_EVIDENCE_FIELD_ALIASES[
                    "c114_interactive_primitive_reduction_count"
                ],
            )
            if c114_interactive_reduction is not None:
                c114_required_field_counts[
                    "c114_interactive_primitive_reduction_count"
                ] += 1
                c114_interactive_primitive_reduction_count_values.append(
                    c114_interactive_reduction
                )
                if record_timestamp is not None:
                    c114_interactive_primitive_reduction_count_samples.append(
                        (record_timestamp, c114_interactive_reduction)
                    )
                c114_record_has_evidence = True
            c114_chrome_reduction = numeric(
                record,
                *C114_DENSE_SUBTITLE_TRACK_PRIMITIVE_REDUCER_EVIDENCE_FIELD_ALIASES[
                    "c114_chrome_primitive_reduction_count"
                ],
            )
            if c114_chrome_reduction is not None:
                c114_required_field_counts[
                    "c114_chrome_primitive_reduction_count"
                ] += 1
                c114_chrome_primitive_reduction_count_values.append(
                    c114_chrome_reduction
                )
                if record_timestamp is not None:
                    c114_chrome_primitive_reduction_count_samples.append(
                        (record_timestamp, c114_chrome_reduction)
                    )
                c114_record_has_evidence = True
            c114_reduced_static_primitive_count = numeric(
                record,
                *C114_DENSE_SUBTITLE_TRACK_PRIMITIVE_REDUCER_EVIDENCE_FIELD_ALIASES[
                    "c114_reduced_static_primitive_count"
                ],
            )
            if c114_reduced_static_primitive_count is not None:
                c114_required_field_counts[
                    "c114_reduced_static_primitive_count"
                ] += 1
                c114_reduced_static_primitive_count_values.append(
                    c114_reduced_static_primitive_count
                )
                if record_timestamp is not None:
                    c114_reduced_static_primitive_count_samples.append(
                        (record_timestamp, c114_reduced_static_primitive_count)
                    )
                c114_record_has_evidence = True
            c114_static_pressure_reduction = numeric(
                record,
                *C114_DENSE_SUBTITLE_TRACK_PRIMITIVE_REDUCER_EVIDENCE_FIELD_ALIASES[
                    "c114_static_primitive_pressure_reduction_count"
                ],
            )
            if c114_static_pressure_reduction is not None:
                c114_required_field_counts[
                    "c114_static_primitive_pressure_reduction_count"
                ] += 1
                c114_static_primitive_pressure_reduction_count_values.append(
                    c114_static_pressure_reduction
                )
                if record_timestamp is not None:
                    c114_static_primitive_pressure_reduction_count_samples.append(
                        (record_timestamp, c114_static_pressure_reduction)
                    )
                c114_record_has_evidence = True
            c114_reduced_static_pressure_score = numeric(
                record,
                *C114_DENSE_SUBTITLE_TRACK_PRIMITIVE_REDUCER_EVIDENCE_FIELD_ALIASES[
                    "c114_reduced_static_primitive_pressure_score"
                ],
            )
            if c114_reduced_static_pressure_score is not None:
                c114_required_field_counts[
                    "c114_reduced_static_primitive_pressure_score"
                ] += 1
                c114_reduced_static_primitive_pressure_score_values.append(
                    c114_reduced_static_pressure_score
                )
                if record_timestamp is not None:
                    c114_reduced_static_primitive_pressure_score_samples.append(
                        (record_timestamp, c114_reduced_static_pressure_score)
                    )
                c114_record_has_evidence = True
            c114_hit_test_only_count = numeric(
                record,
                *C114_DENSE_SUBTITLE_TRACK_PRIMITIVE_REDUCER_EVIDENCE_FIELD_ALIASES[
                    "c114_hit_test_only_primitive_count"
                ],
            )
            if c114_hit_test_only_count is not None:
                c114_required_field_counts["c114_hit_test_only_primitive_count"] += 1
                c114_hit_test_only_primitive_count_values.append(
                    c114_hit_test_only_count
                )
                if record_timestamp is not None:
                    c114_hit_test_only_primitive_count_samples.append(
                        (record_timestamp, c114_hit_test_only_count)
                    )
                c114_record_has_evidence = True
            c114_input_hit_test_count = numeric(
                record,
                *C114_DENSE_SUBTITLE_TRACK_PRIMITIVE_REDUCER_EVIDENCE_FIELD_ALIASES[
                    "c114_input_hit_test_primitive_count"
                ],
            )
            if c114_input_hit_test_count is not None:
                c114_required_field_counts["c114_input_hit_test_primitive_count"] += 1
                c114_input_hit_test_primitive_count_values.append(
                    c114_input_hit_test_count
                )
                if record_timestamp is not None:
                    c114_input_hit_test_primitive_count_samples.append(
                        (record_timestamp, c114_input_hit_test_count)
                    )
                c114_record_has_evidence = True
            c114_input_hit_test_coverage_count = numeric(
                record,
                *C114_DENSE_SUBTITLE_TRACK_PRIMITIVE_REDUCER_EVIDENCE_FIELD_ALIASES[
                    "c114_input_hit_test_coverage_count"
                ],
            )
            if c114_input_hit_test_coverage_count is not None:
                c114_required_field_counts["c114_input_hit_test_coverage_count"] += 1
                c114_input_hit_test_coverage_count_values.append(
                    c114_input_hit_test_coverage_count
                )
                if record_timestamp is not None:
                    c114_input_hit_test_coverage_count_samples.append(
                        (record_timestamp, c114_input_hit_test_coverage_count)
                    )
                c114_record_has_evidence = True
            c137_overlay_active = bool_value(
                record,
                "is_c137_track_hit_test_overlay_active",
            )
            c137_overlay_primitive_count = numeric(
                record,
                "c137_track_hit_test_overlay_primitive_count",
            )
            c137_overlay_target_count = numeric(
                record,
                "c137_track_hit_test_overlay_target_count",
            )
            c137_input_hit_test_reduction_count = numeric(
                record,
                "c137_input_hit_test_primitive_reduction_count",
            )
            c137_owner_candidate = next(
                (
                    value.strip()
                    for value in (
                        record.get("c137_track_hit_test_overlay_owner_candidate"),
                    )
                    if isinstance(value, str) and value.strip()
                ),
                None,
            )
            if (
                c137_overlay_active is not None
                or c137_overlay_primitive_count is not None
                or c137_overlay_target_count is not None
                or c137_input_hit_test_reduction_count is not None
                or c137_owner_candidate is not None
            ):
                c137_track_hit_test_overlay_record_count += 1
                c114_record_has_evidence = True
            if c137_overlay_active:
                c137_track_hit_test_overlay_active_count += 1
            if c137_overlay_primitive_count is not None:
                c137_track_hit_test_overlay_primitive_count_values.append(
                    c137_overlay_primitive_count
                )
            if c137_overlay_target_count is not None:
                c137_track_hit_test_overlay_target_count_values.append(
                    c137_overlay_target_count
                )
            if c137_input_hit_test_reduction_count is not None:
                c137_input_hit_test_primitive_reduction_count_values.append(
                    c137_input_hit_test_reduction_count
                )
            if c137_owner_candidate is not None:
                c137_track_hit_test_overlay_owner_candidate_counts[
                    c137_owner_candidate
                ] += 1
                if (
                    c137_owner_candidate
                    not in C137_TRACK_HIT_TEST_OVERLAY_OWNER_CANDIDATES
                ):
                    c137_track_hit_test_overlay_unknown_owner_candidate_counts[
                        c137_owner_candidate
                    ] += 1
            c114_input_hit_test_violation_count = numeric(
                record,
                *C114_DENSE_SUBTITLE_TRACK_PRIMITIVE_REDUCER_EVIDENCE_FIELD_ALIASES[
                    "c114_input_hit_test_preservation_violation_count"
                ],
            )
            if c114_input_hit_test_violation_count is not None:
                c114_required_field_counts[
                    "c114_input_hit_test_preservation_violation_count"
                ] += 1
                c114_input_hit_test_preservation_violation_count_values.append(
                    c114_input_hit_test_violation_count
                )
                if record_timestamp is not None:
                    c114_input_hit_test_preservation_violation_count_samples.append(
                        (record_timestamp, c114_input_hit_test_violation_count)
                    )
                c114_record_has_evidence = True
            c114_violation_detected = bool_value(
                record,
                "is_c114_dense_subtitle_track_primitive_reducer_violation_detected",
                "is_c114_dense_track_primitive_reducer_violation_detected",
                "is_c114_primitive_reducer_violation_detected",
            )
            c114_violation_count = numeric(
                record,
                *C114_DENSE_SUBTITLE_TRACK_PRIMITIVE_REDUCER_EVIDENCE_FIELD_ALIASES[
                    "c114_dense_subtitle_track_primitive_reducer_violation_count"
                ],
            )
            if c114_violation_count is None and c114_violation_detected is not None:
                c114_violation_count = 1.0 if c114_violation_detected else 0.0
            if c114_violation_count is not None:
                c114_required_field_counts[
                    "c114_dense_subtitle_track_primitive_reducer_violation_count"
                ] += 1
                c114_primitive_reducer_violation_count_values.append(
                    c114_violation_count
                )
                if record_timestamp is not None:
                    c114_primitive_reducer_violation_count_samples.append(
                        (record_timestamp, c114_violation_count)
                    )
                c114_record_has_evidence = True
            c114_owner_candidate = next(
                (
                    record.get(field_name)
                    for field_name in C114_DENSE_SUBTITLE_TRACK_PRIMITIVE_REDUCER_EVIDENCE_FIELD_ALIASES[
                        "c114_dense_subtitle_track_primitive_reducer_owner_candidate"
                    ]
                    if isinstance(record.get(field_name), str)
                    and record.get(field_name).strip()
                ),
                None,
            )
            if isinstance(c114_owner_candidate, str) and c114_owner_candidate.strip():
                c114_required_field_counts[
                    "c114_dense_subtitle_track_primitive_reducer_owner_candidate"
                ] += 1
                normalized_c114_owner_candidate = (
                    c114_owner_candidate.strip()
                    .lower()
                    .replace("-", "_")
                    .replace(" ", "_")
                )
                if (
                    normalized_c114_owner_candidate
                    in C114_DENSE_SUBTITLE_TRACK_PRIMITIVE_REDUCER_OWNER_CANDIDATES
                ):
                    c114_owner_candidate_counts[normalized_c114_owner_candidate] += 1
                else:
                    c114_unknown_owner_candidate_counts[
                        normalized_c114_owner_candidate
                    ] += 1
                c114_record_has_evidence = True
            if c114_record_has_evidence:
                c114_dense_subtitle_track_primitive_reducer_record_count += 1
                if record_timestamp is not None:
                    c114_dense_subtitle_track_primitive_reducer_timestamps.append(
                        record_timestamp
                    )
            if event_name == "playhead_time_widget_placement_sample":
                playhead_time_widget_placement_samples += 1
                if record_timestamp is not None:
                    c108_playhead_widget_timestamps.append(record_timestamp)
                if "c107b_playhead_widget_diagnostic_policy" in record:
                    c107b_playhead_widget_diagnostic_records += 1
                    policy = record.get("c107b_playhead_widget_diagnostic_policy")
                    if isinstance(policy, str) and policy:
                        c107b_playhead_widget_diagnostic_policy_counts[policy] += 1
                    value = numeric(record, "c107b_playhead_widget_diagnostic_coalesced_count")
                    if value is not None:
                        c107b_playhead_widget_diagnostic_coalesced_count += int(value)
                side = record.get("playhead_time_widget_placement_side")
                if isinstance(side, str) and side:
                    playhead_time_widget_side_counts[side] += 1
                width_contract = record.get("playhead_widget_width_contract")
                if isinstance(width_contract, str) and width_contract:
                    playhead_widget_width_contract_counts[width_contract] += 1
                position_source = record.get("playhead_widget_position_source")
                if isinstance(position_source, str) and position_source:
                    playhead_widget_position_source_counts[position_source] += 1
                if bool_value(record, "live_projection_visual_position_suppressed") is True:
                    playhead_live_projection_visual_position_suppressed_count += 1
                live_projection_lead_px = numeric(record, "playhead_live_projection_lead_px")
                if live_projection_lead_px is not None:
                    playhead_live_projection_lead_px_values.append(live_projection_lead_px)
                origin_x = numeric(record, "playhead_time_widget_origin_x")
                if origin_x is not None:
                    playhead_time_widget_origin_x_values.append(origin_x)
                width = numeric(record, "playhead_time_widget_width")
                if width is not None:
                    playhead_time_widget_width_values.append(width)
                measured_width = numeric(record, "playhead_time_widget_measured_width")
                if measured_width is not None:
                    playhead_time_widget_measured_width_values.append(measured_width)
                applied_width = numeric(
                    record,
                    "playhead_time_widget_applied_width",
                    "playhead_time_widget_width",
                )
                if applied_width is not None:
                    playhead_time_widget_applied_width_values.append(applied_width)
                viewport_width = numeric(record, "viewport_width")
                if (
                    measured_width is not None
                    and applied_width is not None
                    and viewport_width is not None
                ):
                    available_width = max(0.0, viewport_width - 8.0)
                    deficit = measured_width - applied_width
                    if measured_width <= available_width + 0.5 and deficit > 0.5:
                        playhead_time_widget_applied_below_measured_count += 1
                        playhead_time_widget_applied_below_measured_deficit_values.append(deficit)
                subtitle_measured_width = numeric(
                    record,
                    "subtitle_preview_widget_measured_width",
                )
                if subtitle_measured_width is not None:
                    subtitle_preview_widget_measured_width_values.append(subtitle_measured_width)
                subtitle_applied_width = numeric(
                    record,
                    "subtitle_preview_widget_applied_width",
                )
                if subtitle_applied_width is not None:
                    subtitle_preview_widget_applied_width_values.append(subtitle_applied_width)
                subtitle_visible = bool_value(record, "subtitle_preview_widget_visible")
                if (
                    subtitle_visible is not False
                    and subtitle_measured_width is not None
                    and subtitle_applied_width is not None
                    and viewport_width is not None
                ):
                    available_width = max(0.0, viewport_width - 8.0)
                    deficit = subtitle_measured_width - subtitle_applied_width
                    if subtitle_measured_width <= available_width + 0.5 and deficit > 0.5:
                        subtitle_preview_widget_applied_below_measured_count += 1
                        subtitle_preview_widget_applied_below_measured_deficit_values.append(deficit)
                line_x = numeric(record, "playhead_line_x", "playhead_x")
                if line_x is not None:
                    playhead_line_x_values.append(line_x)
                handle_center_x = numeric(record, "playhead_handle_center_x")
                if handle_center_x is not None:
                    playhead_handle_center_x_values.append(handle_center_x)
                handle_center_y = numeric(record, "playhead_handle_center_y")
                if handle_center_y is not None:
                    playhead_handle_center_y_values.append(handle_center_y)
                grip_center_x = numeric(record, "playhead_grip_center_x")
                if grip_center_x is not None:
                    playhead_grip_center_x_values.append(grip_center_x)
                grip_center_y = numeric(record, "playhead_grip_center_y")
                if grip_center_y is not None:
                    playhead_grip_center_y_values.append(grip_center_y)
                grip_resting_center_y = numeric(record, "playhead_grip_resting_center_y")
                if grip_resting_center_y is not None:
                    playhead_grip_resting_center_y_values.append(grip_resting_center_y)
                handle_line_desync_px = numeric(record, "playhead_handle_line_desync_px")
                if (
                    handle_line_desync_px is None
                    and line_x is not None
                    and handle_center_x is not None
                ):
                    handle_line_desync_px = abs(handle_center_x - line_x)
                if handle_line_desync_px is not None:
                    playhead_handle_line_desync_px_values.append(handle_line_desync_px)
                grip_line_desync_px = numeric(record, "playhead_grip_line_desync_px")
                if (
                    grip_line_desync_px is None
                    and line_x is not None
                    and grip_center_x is not None
                ):
                    grip_line_desync_px = abs(grip_center_x - line_x)
                if grip_line_desync_px is not None:
                    playhead_grip_line_desync_px_values.append(grip_line_desync_px)
                if bool_value(record, "playhead_time_widget_out_of_bounds") is True:
                    playhead_time_widget_out_of_bounds_count += 1
                if bool_value(record, "playhead_time_widget_unexpected_right_side") is True:
                    playhead_time_widget_unexpected_right_side_count += 1
                if bool_value(record, "playhead_time_widget_overlap_when_space_available") is True:
                    playhead_time_widget_overlap_when_space_available_count += 1
                if bool_value(record, "playhead_time_widget_min_width_violation") is True:
                    playhead_time_widget_min_width_violation_count += 1
                if bool_value(record, "subtitle_preview_widget_min_width_violation") is True:
                    subtitle_preview_widget_min_width_violation_count += 1
                if bool_value(record, "playhead_handle_y_out_of_rail") is True:
                    playhead_handle_y_out_of_rail_count += 1
                if bool_value(record, "playhead_grip_detached_while_idle") is True:
                    playhead_grip_detached_while_idle_count += 1

        subtitle_count = numeric(record, "subtitle_count", "ui_subtitle_count")
        if subtitle_count is not None:
            subtitle_count_values.append(subtitle_count)
        if record.get("paired_subtitle_exists") is True:
            paired_subtitle_exists_records += 1
        if record.get("used_paired_subtitle") is True:
            used_paired_subtitle_records += 1
        subtitle_source = record.get("subtitle_source")
        if isinstance(subtitle_source, str) and subtitle_source:
            subtitle_source_counts[subtitle_source] += 1

        record_event = record.get("event")
        magnet_snapping = bool_value(
            record,
            "effective_enable_magnet_snapping",
            "enable_magnet_snapping",
            "adjustment_uses_magnet_snapping",
            "proposal_uses_magnet_snapping",
        )
        if magnet_snapping is not None:
            magnet_snapping_states.append(magnet_snapping)
            magnet_snapping_state_counts["on" if magnet_snapping else "off"] += 1

        if record_event in {
            "swiftui_playback_publish_budget",
            "playback_active_subtitle_synced",
        } and record.get("is_playing") is not False:
            c128_record_has_snapshot = False
            c128_active = bool_value(record, "is_c128_playback_boundary_snapshot_active")
            if c128_active is not None:
                c128_required_field_counts[
                    "is_c128_playback_boundary_snapshot_active"
                ] += 1
                if c128_active:
                    c128_playback_boundary_snapshot_active_record_count += 1
                c128_record_has_snapshot = True
            for field_name, target_values in (
                (
                    "c128_playback_boundary_snapshot_hit_count",
                    c128_playback_boundary_snapshot_hit_count_values,
                ),
                (
                    "c128_playback_boundary_snapshot_miss_count",
                    c128_playback_boundary_snapshot_miss_count_values,
                ),
                (
                    "c128_playback_boundary_snapshot_steady_reuse_count",
                    c128_playback_boundary_snapshot_steady_reuse_count_values,
                ),
                (
                    "c128_playback_boundary_snapshot_boundary_count",
                    c128_playback_boundary_snapshot_boundary_count_values,
                ),
                (
                    "c128_playback_boundary_snapshot_lookup_ms_max",
                    c128_playback_boundary_snapshot_lookup_ms_max_values,
                ),
            ):
                value = numeric(record, field_name)
                if (
                    value is None
                    and field_name
                    == "c128_playback_boundary_snapshot_steady_reuse_count"
                ):
                    value = numeric(record, "active_subtitle_projection_reuse_count")
                if value is not None:
                    c128_required_field_counts[field_name] += 1
                    target_values.append(value)
                    if (
                        field_name
                        == "c128_playback_boundary_snapshot_steady_reuse_count"
                    ):
                        c128_playback_boundary_snapshot_steady_reuse_count_sum += int(
                            value
                        )
                    c128_record_has_snapshot = True
            if c128_record_has_snapshot:
                c128_playback_boundary_snapshot_record_count += 1
                c128_playback_boundary_snapshot_event_counts[str(record_event)] += 1

        c129_record_has_deferral = False
        c129_active = bool_value(
            record,
            *C129_PLAYBACK_DEFERRAL_EVIDENCE_FIELD_ALIASES[
                "is_c129_playback_deferral_active"
            ],
        )
        if c129_active is not None:
            c129_required_field_counts["is_c129_playback_deferral_active"] += 1
            c129_record_has_deferral = True
            if c129_active is True:
                c129_playback_deferral_active_record_count += 1
        for field_name, target_values in (
            (
                "c129_playback_snap_candidate_refresh_deferred_count",
                c129_playback_snap_candidate_refresh_deferred_count_values,
            ),
            (
                "c129_playback_cache_invalidation_deferred_count",
                c129_playback_cache_invalidation_deferred_count_values,
            ),
            (
                "c129_playback_boundary_analysis_deferred_count",
                c129_playback_boundary_analysis_deferred_count_values,
            ),
        ):
            value = numeric(
                record,
                *C129_PLAYBACK_DEFERRAL_EVIDENCE_FIELD_ALIASES[field_name],
            )
            if value is not None:
                c129_required_field_counts[field_name] += 1
                target_values.append(value)
                c129_record_has_deferral = True
        if c129_record_has_deferral:
            c129_playback_deferral_record_count += 1
            c129_playback_deferral_event_counts[str(record_event)] += 1

        if record_event == "playback_active_subtitle_synced":
            playback_active_subtitle_sync_events += 1
            payload_kind = record.get("c127_active_subtitle_sync_diagnostic_payload")
            if isinstance(payload_kind, str) and payload_kind:
                c127_active_subtitle_sync_diagnostic_payload_counts[payload_kind] += 1
            if session_matches(record, session_id) and record.get("is_playing") is not False:
                dense_playback_active_subtitle_sync_event_count += 1
            if session_matches(record, session_id) and record_timestamp is not None:
                c108_active_sync_timestamps.append(record_timestamp)
                if numeric(record, "c108_boundary_crossing_index") is not None:
                    c108_boundary_identity_record_count += 1
                    transition_kind = record.get("c108_transition_kind")
                    if isinstance(transition_kind, str) and transition_kind:
                        c108_transition_kind_counts[transition_kind] += 1
            policy = record.get("c107b_selection_sync_policy")
            if isinstance(policy, str) and policy:
                c107b_selection_sync_policy_counts[policy] += 1
            if bool_value(record, "c107b_selected_subtitle_publish_deferred") is True:
                c107b_playback_active_sync_deferred_count += 1
            segment_id = record.get("segment_id") or record.get("next_segment_id")
            if isinstance(segment_id, str) and segment_id:
                if (
                    previous_playback_segment_id is not None
                    and previous_playback_segment_id != segment_id
                    and record.get("is_playing") is not False
                ):
                    playback_subtitle_boundary_crossings += 1
                    if session_matches(record, session_id) and record_timestamp is not None:
                        c108_boundary_timestamps.append(record_timestamp)
                previous_playback_segment_id = segment_id

        if has_full_codec_route(record):
            codec_route_records += 1

        if record.get("event") in {
            "nle_boundary_recomputation_summary",
            "subtitle_boundary_drag_adjustment_summary",
        }:
            boundary_adjustment_summary_records += 1
            boundary_adjustment_update_total += int(numeric(record, "boundary_drag_update_count") or 0)
            boundary_adjusted_frame_ranges_total += int(numeric(record, "adjusted_frame_ranges_count") or 0)
            boundary_adjusted_frame_ranges_total_ms += numeric(record, "adjusted_frame_ranges_total_ms") or 0
            max_ms = numeric(record, "adjusted_frame_ranges_max_ms")
            if max_ms is not None:
                boundary_adjusted_frame_ranges_max_ms_values.append(max_ms)
            boundary_adjusted_rows_total += int(numeric(record, "adjusted_rows_count") or 0)
            boundary_adjusted_rows_total_ms += numeric(record, "adjusted_rows_total_ms") or 0
            rows_max_ms = numeric(record, "adjusted_rows_max_ms")
            if rows_max_ms is not None:
                boundary_adjusted_rows_max_ms_values.append(rows_max_ms)
            diagnostic_emission_count = numeric(
                record,
                "diagnostic_emission_count",
                "boundary_diagnostic_emission_count",
            )
            if diagnostic_emission_count is not None:
                boundary_diagnostic_emission_count_records += 1
                boundary_diagnostic_emission_count_total += int(diagnostic_emission_count)
                boundary_diagnostic_emission_count_values.append(diagnostic_emission_count)
            boundary_frame_ranges_by_id_total += int(numeric(record, "frame_ranges_by_id_count") or 0)
            boundary_base_fields_total += int(numeric(record, "base_boundary_fields_count") or 0)
            boundary_snap_candidate_cache_build_total += int(
                numeric(record, "snap_candidate_cache_build_count") or 0
            )
            boundary_snap_candidate_cache_reuse_total += int(
                numeric(record, "snap_candidate_cache_reuse_count") or 0
            )
            snap_candidate_count = numeric(record, "snap_candidate_cache_candidate_count")
            if snap_candidate_count is not None:
                boundary_snap_candidate_cache_candidate_count_values.append(snap_candidate_count)
            snap_cut_candidate_count = numeric(record, "snap_candidate_cache_cut_candidate_count")
            if snap_cut_candidate_count is not None:
                boundary_snap_candidate_cache_cut_candidate_count_values.append(snap_cut_candidate_count)
            snap_cache_owner = record.get("snap_candidate_cache_owner")
            if isinstance(snap_cache_owner, str) and snap_cache_owner:
                boundary_snap_candidate_cache_owner_counts[snap_cache_owner] += 1
            boundary_preview_changed_total += int(numeric(record, "preview_frame_ranges_changed_count") or 0)
            boundary_preview_schedule_total += int(numeric(record, "drag_preview_schedule_count") or 0)

        if "dynamic_selection_excluded_from_static_signature" in record:
            static_dynamic_render_records += 1
            if (
                record.get("event") != "subtitle_static_render_surface_rebuilt"
                or record.get("status") != "ok"
                or record.get("dynamic_selection_excluded_from_static_signature") is not True
            ):
                static_dynamic_render_failures += 1

        text = token(record)
        if "keyboard_hide" in text or "keyboard hide" in text:
            keyboard_hide_events += 1
        if "focus_acquired" in text or "focus acquired" in text:
            focus_acquire_events += 1
        if (
            ("cache" in text and ("rebuild" in text or "rebuilt" in text))
            or record.get("event") == "subtitle_static_render_surface_rebuilt"
        ):
            cache_rebuild_counter_records += 1
            cache_rebuild_events += 1
            surface = record.get("surface_role")
            if not isinstance(surface, str) or not surface:
                surface = "unknown"
            cache_rebuild_events_by_surface[surface] += 1
            if record.get("is_playing") is True:
                playback_cache_rebuild_events += 1
        if "swiftui_publish_event_count" in record:
            swiftui_publish_counter_records += 1
            if session_matches(record, session_id) and record_timestamp is not None:
                c108_publish_budget_timestamps.append(record_timestamp)
            value = numeric(record, "swiftui_publish_event_count")
            if value is not None:
                swiftui_publish_events += int(value)
                if session_matches(record, session_id) and record_timestamp is not None:
                    c108_swiftui_publish_samples.append((record_timestamp, value))
            value = numeric(record, "active_subtitle_projection_reuse_count")
            if value is not None:
                active_subtitle_projection_reuse_count += int(value)
            if bool_value(
                record,
                "is_c127_active_subtitle_sync_diagnostic_coalescing_active",
            ) is True:
                c127_active_subtitle_sync_diagnostic_record_count += 1
            value = numeric(record, "c127_active_subtitle_sync_diagnostic_total_count")
            if value is not None:
                c127_active_subtitle_sync_diagnostic_total_count += int(value)
            value = numeric(
                record,
                "c127_active_subtitle_sync_diagnostic_full_payload_count",
                "c127_active_subtitle_sync_diagnostic_logged_count",
            )
            if value is not None:
                c127_active_subtitle_sync_diagnostic_full_payload_count += int(value)
            value = numeric(
                record,
                "c127_active_subtitle_sync_diagnostic_compact_payload_count",
                "c127_active_subtitle_sync_diagnostic_skipped_count",
            )
            if value is not None:
                c127_active_subtitle_sync_diagnostic_compact_payload_count += int(value)
            value = numeric(record, "c127_active_subtitle_boundary_crossing_count")
            if value is not None:
                c127_active_subtitle_boundary_crossing_count += int(value)
            value = numeric(record, "playback_position_publish_count")
            if value is not None:
                playback_position_publish_count += int(value)
                if session_matches(record, session_id) and record_timestamp is not None:
                    c108_playback_position_publish_samples.append((record_timestamp, value))
            value = numeric(record, "playback_position_publish_skip_count")
            if value is not None:
                playback_position_publish_skip_count += int(value)
            if bool_value(record, "is_c109_playback_position_coalescing_active") is True:
                c109_playback_position_coalescing_active_records += 1
            value = numeric(record, "c109_playback_position_publish_interval_ms")
            if value is not None:
                c109_playback_position_publish_interval_ms_values.append(value)
            value = numeric(record, "c109_playback_position_publish_coalesced_count")
            if value is not None:
                c109_playback_position_publish_coalesced_count += int(value)
            value = numeric(record, "c109_boundary_position_publish_coalesced_count")
            if value is not None:
                c109_boundary_position_publish_coalesced_count += int(value)
            value = numeric(record, "c107b_deferred_selected_subtitle_change_count")
            if value is not None:
                c107b_deferred_selected_subtitle_change_count += int(value)
            value = numeric(record, "c107b_selected_subtitle_publish_count")
            if value is not None:
                c107b_selected_subtitle_publish_count += int(value)
            if bool_value(record, "c107b_has_pending_deferred_selected_subtitle") is True:
                c107b_pending_deferred_selected_subtitle_record_count += 1
            value = numeric(record, "debug_av_only_cpu_probe_tick_count")
            if value is not None:
                debug_av_only_cpu_probe_tick_count += int(value)
        elif record.get("event") == "timeline_playback_tick_coalescing_budget":
            timeline_playback_tick_coalescing_budget_records += 1
            if session_matches(record, session_id) and record_timestamp is not None:
                c108_tick_budget_timestamps.append(record_timestamp)
            value = numeric(record, "timeline_playback_tick_skip_count")
            if value is not None:
                timeline_playback_tick_skip_count += int(value)
                if session_matches(record, session_id) and record_timestamp is not None:
                    c108_tick_skip_samples.append((record_timestamp, value))
            value = numeric(record, "timeline_playback_tick_dispatch_count")
            if value is not None:
                timeline_playback_tick_dispatch_count += int(value)
            value = numeric(record, "timeline_playback_display_tick_skip_count")
            if value is not None:
                timeline_playback_display_tick_skip_count += int(value)
                if session_matches(record, session_id) and record_timestamp is not None:
                    c108_display_tick_skip_samples.append((record_timestamp, value))
            value = numeric(record, "timeline_playback_display_tick_dispatch_count")
            if value is not None:
                timeline_playback_display_tick_dispatch_count += int(value)
            value = numeric(record, "timeline_playback_source_sync_skip_count")
            if value is not None:
                timeline_playback_source_sync_skip_count += int(value)
        elif "swiftui" in text and "publish" in text:
            swiftui_publish_counter_records += 1
            swiftui_publish_events += 1

    if args.require_backend:
        if not backend_counts:
            failures.append(f"no render_backend samples for {args.require_backend}")
        elif set(backend_counts) != {args.require_backend}:
            failures.append(
                f"backend mismatch expected={args.require_backend} "
                f"actual={dict(backend_counts)}"
            )

    if playback_samples < args.min_playback_samples:
        failures.append(
            f"playback workload missing samples={playback_samples} "
            f"min={args.min_playback_samples}"
        )
    if render_packet_samples < args.min_render_packet_samples:
        failures.append(
            f"render packet evidence missing samples={render_packet_samples} "
            f"min={args.min_render_packet_samples}"
        )
    if (
        args.min_active_subtitle_projection_reuse_count is not None
        and active_subtitle_projection_reuse_count
        < args.min_active_subtitle_projection_reuse_count
    ):
        failures.append(
            "active_subtitle_projection_reuse_count too low "
            f"value={active_subtitle_projection_reuse_count} "
            f"min={args.min_active_subtitle_projection_reuse_count}"
        )

    if args.min_display_fps is not None:
        display_max = max(display_values) if display_values else None
        if display_max is None or display_max < args.min_display_fps:
            failures.append(
                f"display cadence too low max={display_max} "
                f"min={args.min_display_fps}"
            )

    if args.require_observer_source_bound:
        source_max = max(source_fps_values) if source_fps_values else None
        observer_max = max(observer_fps_values) if observer_fps_values else None
        if source_max is None or observer_max is None:
            failures.append("missing source_fps/fps or observer_fps evidence")
        elif observer_max > source_max + args.source_fps_tolerance:
            failures.append(
                f"observer_fps exceeds source_fps "
                f"observer_max={observer_max} source_max={source_max}"
            )

    display_observer_decoupled: bool | None = None
    if args.require_display_observer_decoupled:
        display_max = max(display_values) if display_values else None
        source_max = max(source_fps_values) if source_fps_values else None
        observer_max = max(observer_fps_values) if observer_fps_values else None
        if display_max is None or source_max is None or observer_max is None:
            failures.append("missing display_fps/display_hz, source_fps/fps, or observer_fps evidence")
        elif display_max <= source_max + args.source_fps_tolerance:
            display_observer_decoupled = True
        else:
            display_observer_decoupled = (
                display_max > observer_max + args.source_fps_tolerance
                and observer_max <= source_max + args.source_fps_tolerance
            )
            if not display_observer_decoupled:
                failures.append(
                    "display/observer cadence not decoupled "
                    f"display_max={display_max} observer_max={observer_max} source_max={source_max}"
                )

    cpu_p95 = percentile(cpu_values, 95)
    if args.max_cpu_p95 is not None and (
        cpu_p95 is None or cpu_p95 > args.max_cpu_p95
    ):
        failures.append(f"cpu_p95 too high value={cpu_p95} max={args.max_cpu_p95}")

    drop_p95 = percentile(drop_values, 95)
    if args.max_frame_drop_count is not None and len(drop_values) > args.max_frame_drop_count:
        failures.append(
            f"frame_drop_count too high value={len(drop_values)} "
            f"max={args.max_frame_drop_count}"
        )
    if args.require_frame_drop_evidence and frame_drop_evidence_records == 0:
        failures.append("missing frame-drop counter evidence")
    if args.max_frame_drop_p95_ms is not None and (
        drop_p95 is None or drop_p95 > args.max_frame_drop_p95_ms
    ):
        failures.append(
            f"frame_drop_p95_ms too high value={drop_p95} "
            f"max={args.max_frame_drop_p95_ms}"
        )

    if args.require_codec_route and codec_route_records == 0:
        failures.append("missing full codec_route_* evidence")

    subtitle_count_max = max(subtitle_count_values) if subtitle_count_values else None
    if args.min_subtitle_count > 0 and (
        subtitle_count_max is None or subtitle_count_max < args.min_subtitle_count
    ):
        failures.append(
            f"subtitle_count too low max={subtitle_count_max} "
            f"min={args.min_subtitle_count}"
        )
    if args.require_dense_paired_subtitles:
        if paired_subtitle_exists_records == 0 or used_paired_subtitle_records == 0:
            failures.append(
                "missing dense paired subtitle evidence "
                f"paired_exists_records={paired_subtitle_exists_records} "
                f"used_paired_records={used_paired_subtitle_records}"
            )
        if subtitle_source_counts and subtitle_source_counts.get("paired_srt", 0) == 0:
            failures.append(
                f"subtitle_source missing paired_srt actual={dict(subtitle_source_counts)}"
            )
    expected_magnet = expected_bool(args.expected_magnetic_snapping)
    if expected_magnet is not None:
        if not magnet_snapping_states:
            failures.append("missing effective magnet snapping evidence")
        elif any(state != expected_magnet for state in magnet_snapping_states):
            failures.append(
                "magnet snapping state mismatch "
                f"expected={'on' if expected_magnet else 'off'} "
                f"actual={dict(magnet_snapping_state_counts)}"
            )
    if playback_subtitle_boundary_crossings < args.min_boundary_crossings:
        failures.append(
            "playback subtitle boundary crossings too low "
            f"value={playback_subtitle_boundary_crossings} "
            f"min={args.min_boundary_crossings}"
        )
    if args.require_c103_visible_range_filtering_evidence:
        for field_name in C103_VISIBLE_RANGE_EVIDENCE_FIELDS:
            if c103_required_field_counts[field_name] == 0:
                failures.append(f"missing C103 evidence field {field_name}")
        if (
            c103_required_field_counts["is_c103_visible_range_filtering_active"] > 0
            and c103_visible_range_filtering_state_counts["active"] == 0
        ):
            failures.append("C103 visible range filtering never active")
    visible_subtitle_render_node_count_max = (
        max(visible_subtitle_render_node_counts)
        if visible_subtitle_render_node_counts
        else None
    )
    subtitle_render_node_skipped_count_max = (
        max(subtitle_render_node_skipped_counts)
        if subtitle_render_node_skipped_counts
        else None
    )
    if (
        args.max_visible_subtitle_render_node_count is not None
        and visible_subtitle_render_node_count_max is None
    ):
        failures.append("missing visible subtitle render-node count evidence")
    if (
        args.max_visible_subtitle_render_node_count is not None
        and visible_subtitle_render_node_count_max is not None
        and visible_subtitle_render_node_count_max
        > args.max_visible_subtitle_render_node_count
    ):
        failures.append(
            "visible subtitle render-node count too high "
            f"value={visible_subtitle_render_node_count_max} "
            f"max={args.max_visible_subtitle_render_node_count}"
        )
    if (
        args.min_subtitle_render_node_skipped_count is not None
        and subtitle_render_node_skipped_count_max is None
    ):
        failures.append("missing skipped subtitle render-node count evidence")
    if (
        args.min_subtitle_render_node_skipped_count is not None
        and subtitle_render_node_skipped_count_max is not None
        and subtitle_render_node_skipped_count_max
        < args.min_subtitle_render_node_skipped_count
    ):
        failures.append(
            "skipped subtitle render-node count too low "
            f"value={subtitle_render_node_skipped_count_max} "
            f"min={args.min_subtitle_render_node_skipped_count}"
        )
    if args.require_c104_retained_render_packet_evidence:
        for field_name in C104_RETAINED_RENDER_PACKET_EVIDENCE_FIELDS:
            if c104_required_field_counts[field_name] == 0:
                failures.append(f"missing C104 evidence field {field_name}")
    if args.require_c105_text_layout_measurement_evidence:
        if c105_text_layout_measurement_record_count == 0:
            failures.append("missing C105 text/layout measurement evidence")
        for field_name in C105_TEXT_LAYOUT_MEASUREMENT_EVIDENCE_FIELDS:
            if c105_required_field_counts[field_name] == 0:
                failures.append(f"missing C105 evidence field {field_name}")
        if (
            c105_required_field_counts["c105_static_text_equatable_reuse_active"] > 0
            and c105_static_text_equatable_reuse_active_count == 0
        ):
            failures.append("C105 static text equatable reuse never active")
        if (
            c105_required_field_counts[
                "c105_measurement_separated_from_packet_reuse"
            ]
            > 0
            and c105_measurement_separated_from_packet_reuse_count == 0
        ):
            failures.append("C105 text measurement never separated from packet reuse")
    c105_static_block_max = max(
        c105_text_measurement_static_block_count_values,
        default=None,
    )
    c105_line_count_max = max(
        c105_text_measurement_line_count_values,
        default=None,
    )
    c105_character_count_max = max(
        c105_text_measurement_character_count_values,
        default=None,
    )
    c115_cache_hit_count_max = max(
        c115_text_measurement_cache_hit_count_values,
        default=None,
    )
    c115_cache_miss_count_max = max(
        c115_text_measurement_cache_miss_count_values,
        default=None,
    )
    c115_playback_cache_hit_count_max = max(
        c115_playback_text_measurement_cache_hit_count_values,
        default=None,
    )
    c115_playback_cache_miss_count_max = max(
        c115_playback_text_measurement_cache_miss_count_values,
        default=None,
    )
    c116_retained_static_text_layer_primitive_count_max = max(
        c116_retained_static_text_layer_primitive_count_values,
        default=None,
    )
    c116_swiftui_static_text_body_count_max = max(
        c116_swiftui_static_text_body_count_values,
        default=None,
    )
    c116_playback_cache_hit_count_max = max(
        c116_playback_static_text_raster_layer_cache_hit_count_values,
        default=None,
    )
    c116_playback_cache_miss_count_max = max(
        c116_playback_static_text_raster_layer_cache_miss_count_values,
        default=None,
    )
    c116_playback_rebuild_count_max = max(
        c116_playback_static_text_raster_layer_rebuild_count_values,
        default=None,
    )
    c116_playback_fallback_render_count_max = max(
        c116_playback_static_text_raster_layer_fallback_render_count_values,
        default=None,
    )
    c119_source_tile_count_max = max(
        c119_static_text_source_tile_count_values,
        default=None,
    )
    c119_composited_surface_count_max = max(
        c119_static_text_composited_surface_count_values,
        default=None,
    )
    c119_composited_draw_count_max = max(
        c119_static_text_composited_draw_count_values,
        default=None,
    )
    c119_tile_draw_reduction_count_max = max(
        c119_static_text_tile_draw_reduction_count_values,
        default=None,
    )
    c119_tile_draw_reduction_ratio_max = max(
        c119_static_text_tile_draw_reduction_ratio_values,
        default=None,
    )
    c119_playback_surface_cache_miss_count_max = max(
        c119_playback_static_text_surface_cache_miss_count_values,
        default=None,
    )
    c119_playback_surface_cache_rebuild_count_max = max(
        c119_playback_static_text_surface_cache_rebuild_count_values,
        default=None,
    )
    c119_playback_surface_cache_fallback_count_max = max(
        c119_playback_static_text_surface_cache_fallback_count_values,
        default=None,
    )
    c120_viewport_width_max = max(c120_viewport_width_values, default=None)
    c120_content_width_max = max(c120_content_width_values, default=None)
    c120_visible_content_width_max = max(
        c120_visible_content_width_values,
        default=None,
    )
    c120_content_to_viewport_width_ratio_max = max(
        c120_content_to_viewport_width_ratio_values,
        default=None,
    )
    c120_full_width_timeline_layer_count_max = max(
        c120_full_width_timeline_layer_count_values,
        default=None,
    )
    c120_full_width_layer_excess_width_max = max(
        c120_full_width_layer_excess_width_values,
        default=None,
    )
    c120_full_width_layer_draw_area_ratio_max = max(
        c120_full_width_layer_draw_area_ratio_values,
        default=None,
    )
    c121_viewport_layer_origin_x_max = max(
        c121_viewport_layer_origin_x_values,
        default=None,
    )
    c121_viewport_layer_width_max = max(
        c121_viewport_layer_width_values,
        default=None,
    )
    c121_clipped_timeline_layer_count_max = max(
        c121_clipped_timeline_layer_count_values,
        default=None,
    )
    c121_full_width_timeline_layer_count_before_max = max(
        c121_full_width_timeline_layer_count_before_values,
        default=None,
    )
    c121_full_width_timeline_layer_count_after_max = max(
        c121_full_width_timeline_layer_count_after_values,
        default=None,
    )
    c121_layer_width_reduction_ratio_max = max(
        c121_layer_width_reduction_ratio_values,
        default=None,
    )
    c121_viewport_layer_draw_area_ratio_max = max(
        c121_viewport_layer_draw_area_ratio_values,
        default=None,
    )
    c121_full_width_draw_area_reduction_ratio_max = max(
        c121_full_width_draw_area_reduction_ratio_values,
        default=None,
    )
    c121_visible_content_coverage_ratio_min = min(
        c121_visible_content_coverage_ratio_values,
        default=None,
    )
    c121_viewport_layer_clipping_active_record_ratio = (
        c121_viewport_layer_clipping_active_count / c121_viewport_layer_clipping_record_count
        if c121_viewport_layer_clipping_record_count
        else None
    )
    c122_static_canvas_source_fill_primitive_count_max = max(
        c122_static_canvas_source_fill_primitive_count_values,
        default=None,
    )
    c122_static_canvas_painted_fill_primitive_count_max = max(
        c122_static_canvas_painted_fill_primitive_count_values,
        default=None,
    )
    c122_static_canvas_visible_fill_primitive_count_max = max(
        c122_static_canvas_visible_fill_primitive_count_values,
        default=None,
    )
    c122_static_canvas_fill_paint_reduction_count_max = max(
        c122_static_canvas_fill_paint_reduction_count_values,
        default=None,
    )
    c122_static_canvas_fill_paint_reduction_ratio_max = max(
        c122_static_canvas_fill_paint_reduction_ratio_values,
        default=None,
    )
    c122_playback_static_canvas_source_fill_primitive_count_max = max(
        c122_playback_static_canvas_source_fill_primitive_count_values,
        default=None,
    )
    c122_playback_static_canvas_painted_fill_primitive_count_max = max(
        c122_playback_static_canvas_painted_fill_primitive_count_values,
        default=None,
    )
    c122_playback_static_canvas_cache_hit_count_max = max(
        c122_playback_static_canvas_cache_hit_count_values,
        default=None,
    )
    c122_playback_static_canvas_cache_miss_count_max = max(
        c122_playback_static_canvas_cache_miss_count_values,
        default=None,
    )
    c122_playback_static_canvas_cache_rebuild_count_max = max(
        c122_playback_static_canvas_cache_rebuild_count_values,
        default=None,
    )
    c122_playback_static_canvas_cache_fallback_render_count_max = max(
        c122_playback_static_canvas_cache_fallback_render_count_values,
        default=None,
    )
    c122_static_canvas_paint_cache_active_record_ratio = (
        c122_static_canvas_paint_cache_active_count
        / c122_static_canvas_paint_cache_record_count
        if c122_static_canvas_paint_cache_record_count
        else None
    )
    c123_static_canvas_resolved_surface_count_max = max(
        c123_static_canvas_resolved_surface_count_values,
        default=None,
    )
    c123_static_canvas_drawn_surface_count_max = max(
        c123_static_canvas_drawn_surface_count_values,
        default=None,
    )
    c123_static_canvas_pruned_surface_count_max = max(
        c123_static_canvas_pruned_surface_count_values,
        default=None,
    )
    c123_static_canvas_surface_pruned_ratio_max = max(
        c123_static_canvas_surface_pruned_ratio_values,
        default=None,
    )
    c123_playback_static_canvas_resolved_surface_count_max = max(
        c123_playback_static_canvas_resolved_surface_count_values,
        default=None,
    )
    c123_playback_static_canvas_drawn_surface_count_max = max(
        c123_playback_static_canvas_drawn_surface_count_values,
        default=None,
    )
    c123_viewport_static_canvas_surface_pruning_active_record_ratio = (
        c123_viewport_static_canvas_surface_pruning_active_count
        / c123_viewport_static_canvas_surface_pruning_record_count
        if c123_viewport_static_canvas_surface_pruning_record_count
        else None
    )
    c124_static_text_resolved_surface_count_max = max(
        c124_static_text_resolved_surface_count_values,
        default=None,
    )
    c124_static_text_drawn_surface_count_max = max(
        c124_static_text_drawn_surface_count_values,
        default=None,
    )
    c124_static_text_pruned_surface_count_max = max(
        c124_static_text_pruned_surface_count_values,
        default=None,
    )
    c124_static_text_surface_pruned_ratio_max = max(
        c124_static_text_surface_pruned_ratio_values,
        default=None,
    )
    c124_playback_static_text_resolved_surface_count_max = max(
        c124_playback_static_text_resolved_surface_count_values,
        default=None,
    )
    c124_playback_static_text_drawn_surface_count_max = max(
        c124_playback_static_text_drawn_surface_count_values,
        default=None,
    )
    c124_viewport_static_text_surface_pruning_active_record_ratio = (
        c124_viewport_static_text_surface_pruning_active_count
        / c124_viewport_static_text_surface_pruning_record_count
        if c124_viewport_static_text_surface_pruning_record_count
        else None
    )
    c125_static_text_baseline_source_block_count_max = max(
        c125_static_text_baseline_source_block_count_values,
        default=None,
    )
    c125_static_text_prepared_source_block_count_max = max(
        c125_static_text_prepared_source_block_count_values,
        default=None,
    )
    c125_static_text_source_block_skipped_count_max = max(
        c125_static_text_source_block_skipped_count_values,
        default=None,
    )
    c125_static_text_source_block_skipped_ratio_max = max(
        c125_static_text_source_block_skipped_ratio_values,
        default=None,
    )
    c125_static_text_critical_preserved_source_block_count_max = max(
        c125_static_text_critical_preserved_source_block_count_values,
        default=None,
    )
    c125_playback_static_text_baseline_source_block_count_max = max(
        c125_playback_static_text_baseline_source_block_count_values,
        default=None,
    )
    c125_playback_static_text_prepared_source_block_count_max = max(
        c125_playback_static_text_prepared_source_block_count_values,
        default=None,
    )
    c125_viewport_static_text_source_pruning_active_record_ratio = (
        c125_viewport_static_text_source_pruning_active_count
        / c125_viewport_static_text_source_pruning_record_count
        if c125_viewport_static_text_source_pruning_record_count
        else None
    )
    c132_retained_visible_window_layout_cache_lookup_count_max = max(
        c132_retained_visible_window_layout_cache_lookup_count_values,
        default=None,
    )
    c132_retained_visible_window_layout_cache_hit_count_max = max(
        c132_retained_visible_window_layout_cache_hit_count_values,
        default=None,
    )
    c132_retained_visible_window_layout_cache_miss_count_max = max(
        c132_retained_visible_window_layout_cache_miss_count_values,
        default=None,
    )
    c132_retained_visible_window_layout_cache_block_count_max = max(
        c132_retained_visible_window_layout_cache_block_count_values,
        default=None,
    )
    c132_retained_visible_window_layout_cache_frame_span_max = max(
        c132_retained_visible_window_layout_cache_frame_span_values,
        default=None,
    )
    c132_playback_retained_visible_window_layout_cache_lookup_count_max = max(
        c132_playback_retained_visible_window_layout_cache_lookup_count_values,
        default=None,
    )
    c132_playback_retained_visible_window_layout_cache_hit_count_max = max(
        c132_playback_retained_visible_window_layout_cache_hit_count_values,
        default=None,
    )
    c132_playback_retained_visible_window_layout_cache_miss_count_max = max(
        c132_playback_retained_visible_window_layout_cache_miss_count_values,
        default=None,
    )
    c132_playback_retained_visible_window_layout_cache_block_count_max = max(
        c132_playback_retained_visible_window_layout_cache_block_count_values,
        default=None,
    )
    c132_playback_retained_visible_window_layout_cache_frame_span_max = max(
        c132_playback_retained_visible_window_layout_cache_frame_span_values,
        default=None,
    )
    c132_retained_visible_window_layout_cache_active_record_ratio = (
        c132_retained_visible_window_layout_cache_active_count
        / c132_retained_visible_window_layout_cache_record_count
        if c132_retained_visible_window_layout_cache_record_count
        else None
    )
    c128_playback_boundary_snapshot_hit_count = max(
        c128_playback_boundary_snapshot_hit_count_values,
        default=None,
    )
    c128_playback_boundary_snapshot_miss_count = max(
        c128_playback_boundary_snapshot_miss_count_values,
        default=None,
    )
    c128_playback_boundary_snapshot_steady_reuse_count = (
        float(c128_playback_boundary_snapshot_steady_reuse_count_sum)
        if c128_playback_boundary_snapshot_steady_reuse_count_sum > 0
        else None
    )
    c128_playback_boundary_snapshot_boundary_count = max(
        c128_playback_boundary_snapshot_boundary_count_values,
        default=None,
    )
    c128_playback_boundary_snapshot_lookup_ms_max = max(
        c128_playback_boundary_snapshot_lookup_ms_max_values,
        default=None,
    )
    c128_playback_boundary_snapshot_hit_ratio = None
    if (
        c128_playback_boundary_snapshot_hit_count is not None
        and c128_playback_boundary_snapshot_miss_count is not None
    ):
        c128_snapshot_total = (
            c128_playback_boundary_snapshot_hit_count
            + c128_playback_boundary_snapshot_miss_count
        )
        if c128_snapshot_total > 0:
            c128_playback_boundary_snapshot_hit_ratio = round(
                c128_playback_boundary_snapshot_hit_count / c128_snapshot_total,
                3,
            )
    c128_playback_boundary_snapshot_fast_path_ratio = None
    if (
        c128_playback_boundary_snapshot_steady_reuse_count is not None
        and c128_playback_boundary_snapshot_hit_count is not None
        and c128_playback_boundary_snapshot_miss_count is not None
    ):
        c128_fast_path_total = (
            c128_playback_boundary_snapshot_steady_reuse_count
            + c128_playback_boundary_snapshot_hit_count
            + c128_playback_boundary_snapshot_miss_count
        )
        if c128_fast_path_total > 0:
            c128_playback_boundary_snapshot_fast_path_ratio = round(
                c128_playback_boundary_snapshot_steady_reuse_count
                / c128_fast_path_total,
                3,
            )
    c129_playback_snap_candidate_refresh_deferred_count = max(
        c129_playback_snap_candidate_refresh_deferred_count_values,
        default=None,
    )
    c129_playback_cache_invalidation_deferred_count = max(
        c129_playback_cache_invalidation_deferred_count_values,
        default=None,
    )
    c129_playback_boundary_analysis_deferred_count = max(
        c129_playback_boundary_analysis_deferred_count_values,
        default=None,
    )
    c117_boundary_publish_suppressed_count_max = max(
        c117_boundary_position_publish_suppressed_count_values,
        default=None,
    )
    c117_boundary_publish_sent_count_max = max(
        c117_boundary_position_publish_sent_count_values,
        default=None,
    )
    c117_playback_position_publish_count_max = max(
        c117_playback_position_publish_count_values,
        default=None,
    )
    c117_render_clock_publish_rate_max = max(
        c117_render_clock_publish_rate_values,
        default=None,
    )
    c117_static_canvas_draw_count_max = max(
        c117_static_canvas_draw_count_values,
        default=None,
    )
    c117_static_text_tile_draw_count_max = max(
        c117_static_text_tile_draw_count_values,
        default=None,
    )
    if args.min_c105_text_measurement_static_block_count is not None:
        if c105_static_block_max is None:
            failures.append("missing C105 static text block count for threshold")
        elif c105_static_block_max < args.min_c105_text_measurement_static_block_count:
            failures.append(
                "C105 static text block count too low "
                f"value={c105_static_block_max} "
                f"min={args.min_c105_text_measurement_static_block_count}"
            )
    if args.min_c105_text_measurement_line_count is not None:
        if c105_line_count_max is None:
            failures.append("missing C105 visible text line count for threshold")
        elif c105_line_count_max < args.min_c105_text_measurement_line_count:
            failures.append(
                "C105 visible text line count too low "
                f"value={c105_line_count_max} "
                f"min={args.min_c105_text_measurement_line_count}"
            )
    if args.min_c105_text_measurement_character_count is not None:
        if c105_character_count_max is None:
            failures.append("missing C105 visible text character count for threshold")
        elif c105_character_count_max < args.min_c105_text_measurement_character_count:
            failures.append(
                "C105 visible text character count too low "
                f"value={c105_character_count_max} "
                f"min={args.min_c105_text_measurement_character_count}"
            )
    if args.require_c115_text_measurement_cache_evidence:
        if c115_text_measurement_cache_record_count == 0:
            failures.append("missing C115 text measurement cache evidence")
        for field_name in C115_TEXT_MEASUREMENT_CACHE_EVIDENCE_FIELDS:
            if c115_required_field_counts[field_name] == 0:
                failures.append(f"missing C115 evidence field {field_name}")
        if (
            c115_required_field_counts["is_c115_text_measurement_cache_active"] > 0
            and c115_text_measurement_cache_active_count == 0
        ):
            failures.append("C115 text measurement cache never active")
    if args.min_c115_text_measurement_cache_hit_count is not None:
        if c115_cache_hit_count_max is None:
            failures.append("missing C115 text measurement cache hit count for threshold")
        elif c115_cache_hit_count_max < args.min_c115_text_measurement_cache_hit_count:
            failures.append(
                "C115 text measurement cache hit count too low "
                f"value={c115_cache_hit_count_max} "
                f"min={args.min_c115_text_measurement_cache_hit_count}"
            )
    if args.min_c115_playback_text_measurement_cache_hit_count is not None:
        if c115_playback_cache_hit_count_max is None:
            failures.append(
                "missing C115 playback text measurement cache hit count for threshold"
            )
        elif (
            c115_playback_cache_hit_count_max
            < args.min_c115_playback_text_measurement_cache_hit_count
        ):
            failures.append(
                "C115 playback text measurement cache hit count too low "
                f"value={c115_playback_cache_hit_count_max} "
                f"min={args.min_c115_playback_text_measurement_cache_hit_count}"
            )
    if args.max_c115_text_measurement_cache_miss_count is not None:
        if c115_cache_miss_count_max is None:
            failures.append("missing C115 text measurement cache miss count for threshold")
        elif c115_cache_miss_count_max > args.max_c115_text_measurement_cache_miss_count:
            failures.append(
                "C115 text measurement cache miss count too high "
                f"value={c115_cache_miss_count_max} "
                f"max={args.max_c115_text_measurement_cache_miss_count}"
            )
    if args.max_c115_playback_text_measurement_cache_miss_count is not None:
        if c115_playback_cache_miss_count_max is None:
            failures.append(
                "missing C115 playback text measurement cache miss count for threshold"
            )
        elif (
            c115_playback_cache_miss_count_max
            > args.max_c115_playback_text_measurement_cache_miss_count
        ):
            failures.append(
                "C115 playback text measurement cache miss count too high "
                f"value={c115_playback_cache_miss_count_max} "
                f"max={args.max_c115_playback_text_measurement_cache_miss_count}"
            )
    if args.require_c116_retained_static_text_layer_evidence:
        if c116_retained_static_text_layer_record_count == 0:
            failures.append("missing C116 retained static text layer evidence")
        for field_name in C116_RETAINED_STATIC_TEXT_LAYER_EVIDENCE_FIELDS:
            if c116_required_field_counts[field_name] == 0:
                failures.append(f"missing C116 evidence field {field_name}")
        if (
            c116_required_field_counts[
                "is_c116_retained_static_text_layer_active"
            ] > 0
            and c116_retained_static_text_layer_active_count == 0
        ):
            failures.append("C116 retained static text layer never active")
    if args.min_c116_retained_static_text_layer_primitive_count is not None:
        if c116_retained_static_text_layer_primitive_count_max is None:
            failures.append("missing C116 retained static text layer primitive count")
        elif (
            c116_retained_static_text_layer_primitive_count_max
            < args.min_c116_retained_static_text_layer_primitive_count
        ):
            failures.append(
                "C116 retained static text layer primitive count too low "
                f"value={c116_retained_static_text_layer_primitive_count_max} "
                f"min={args.min_c116_retained_static_text_layer_primitive_count}"
            )
    if args.max_c116_swiftui_static_text_body_count is not None:
        if c116_swiftui_static_text_body_count_max is None:
            failures.append("missing C116 SwiftUI static text body count")
        elif (
            c116_swiftui_static_text_body_count_max
            > args.max_c116_swiftui_static_text_body_count
        ):
            failures.append(
                "C116 SwiftUI static text body count too high "
                f"value={c116_swiftui_static_text_body_count_max} "
                f"max={args.max_c116_swiftui_static_text_body_count}"
            )
    if args.min_c116_playback_static_text_raster_layer_cache_hit_count is not None:
        if c116_playback_cache_hit_count_max is None:
            failures.append("missing C116 playback static text raster cache hit count")
        elif (
            c116_playback_cache_hit_count_max
            < args.min_c116_playback_static_text_raster_layer_cache_hit_count
        ):
            failures.append(
                "C116 playback static text raster cache hit count too low "
                f"value={c116_playback_cache_hit_count_max} "
                f"min={args.min_c116_playback_static_text_raster_layer_cache_hit_count}"
            )
    if args.max_c116_playback_static_text_raster_layer_cache_miss_count is not None:
        if c116_playback_cache_miss_count_max is None:
            failures.append("missing C116 playback static text raster cache miss count")
        elif (
            c116_playback_cache_miss_count_max
            > args.max_c116_playback_static_text_raster_layer_cache_miss_count
        ):
            failures.append(
                "C116 playback static text raster cache miss count too high "
                f"value={c116_playback_cache_miss_count_max} "
                f"max={args.max_c116_playback_static_text_raster_layer_cache_miss_count}"
            )
    if args.max_c116_playback_static_text_raster_layer_rebuild_count is not None:
        if c116_playback_rebuild_count_max is None:
            failures.append("missing C116 playback static text raster rebuild count")
        elif (
            c116_playback_rebuild_count_max
            > args.max_c116_playback_static_text_raster_layer_rebuild_count
        ):
            failures.append(
                "C116 playback static text raster rebuild count too high "
                f"value={c116_playback_rebuild_count_max} "
                f"max={args.max_c116_playback_static_text_raster_layer_rebuild_count}"
            )
    if args.max_c116_playback_static_text_raster_layer_fallback_render_count is not None:
        if c116_playback_fallback_render_count_max is None:
            failures.append("missing C116 playback static text raster fallback render count")
        elif (
            c116_playback_fallback_render_count_max
            > args.max_c116_playback_static_text_raster_layer_fallback_render_count
        ):
            failures.append(
                "C116 playback static text raster fallback render count too high "
                f"value={c116_playback_fallback_render_count_max} "
                f"max={args.max_c116_playback_static_text_raster_layer_fallback_render_count}"
            )
    if args.max_c116_playback_static_text_raster_layer_stability_key_changes is not None:
        if (
            c116_playback_static_text_raster_layer_stability_key_change_count
            > args.max_c116_playback_static_text_raster_layer_stability_key_changes
        ):
            failures.append(
                "C116 playback static text raster stability key changes too high "
                f"value={c116_playback_static_text_raster_layer_stability_key_change_count} "
                f"max={args.max_c116_playback_static_text_raster_layer_stability_key_changes}"
            )
    if args.require_c119_static_text_surface_cache_evidence:
        if c119_static_text_surface_cache_record_count == 0:
            failures.append("missing C119 static text surface cache evidence")
        for field_name in C119_STATIC_TEXT_SURFACE_CACHE_EVIDENCE_FIELDS:
            if c119_required_field_counts[field_name] == 0:
                failures.append(f"missing C119 evidence field {field_name}")
        if (
            c119_required_field_counts[
                "is_c119_static_text_surface_cache_active"
            ] > 0
            and c119_static_text_surface_cache_active_count == 0
        ):
            failures.append("C119 static text surface cache never active")
    if args.max_c119_static_text_composited_draw_count is not None:
        if c119_composited_draw_count_max is None:
            failures.append("missing C119 static text composited draw count")
        elif c119_composited_draw_count_max > args.max_c119_static_text_composited_draw_count:
            failures.append(
                "C119 static text composited draw count too high "
                f"value={c119_composited_draw_count_max} "
                f"max={args.max_c119_static_text_composited_draw_count}"
            )
    if args.min_c119_static_text_tile_draw_reduction_count is not None:
        if c119_tile_draw_reduction_count_max is None:
            failures.append("missing C119 static text tile draw reduction count")
        elif (
            c119_tile_draw_reduction_count_max
            < args.min_c119_static_text_tile_draw_reduction_count
        ):
            failures.append(
                "C119 static text tile draw reduction count too low "
                f"value={c119_tile_draw_reduction_count_max} "
                f"min={args.min_c119_static_text_tile_draw_reduction_count}"
            )
    if args.min_c119_static_text_tile_draw_reduction_ratio is not None:
        if c119_tile_draw_reduction_ratio_max is None:
            failures.append("missing C119 static text tile draw reduction ratio")
        elif (
            c119_tile_draw_reduction_ratio_max
            < args.min_c119_static_text_tile_draw_reduction_ratio
        ):
            failures.append(
                "C119 static text tile draw reduction ratio too low "
                f"value={c119_tile_draw_reduction_ratio_max} "
                f"min={args.min_c119_static_text_tile_draw_reduction_ratio}"
            )
    if args.max_c119_playback_static_text_surface_cache_miss_count is not None:
        if c119_playback_surface_cache_miss_count_max is None:
            failures.append("missing C119 playback static text surface cache miss count")
        elif (
            c119_playback_surface_cache_miss_count_max
            > args.max_c119_playback_static_text_surface_cache_miss_count
        ):
            failures.append(
                "C119 playback static text surface cache miss count too high "
                f"value={c119_playback_surface_cache_miss_count_max} "
                f"max={args.max_c119_playback_static_text_surface_cache_miss_count}"
            )
    if args.max_c119_playback_static_text_surface_cache_rebuild_count is not None:
        if c119_playback_surface_cache_rebuild_count_max is None:
            failures.append("missing C119 playback static text surface cache rebuild count")
        elif (
            c119_playback_surface_cache_rebuild_count_max
            > args.max_c119_playback_static_text_surface_cache_rebuild_count
        ):
            failures.append(
                "C119 playback static text surface cache rebuild count too high "
                f"value={c119_playback_surface_cache_rebuild_count_max} "
                f"max={args.max_c119_playback_static_text_surface_cache_rebuild_count}"
            )
    if args.max_c119_playback_static_text_surface_cache_fallback_render_count is not None:
        if c119_playback_surface_cache_fallback_count_max is None:
            failures.append("missing C119 playback static text surface fallback render count")
        elif (
            c119_playback_surface_cache_fallback_count_max
            > args.max_c119_playback_static_text_surface_cache_fallback_render_count
        ):
            failures.append(
                "C119 playback static text surface fallback render count too high "
                f"value={c119_playback_surface_cache_fallback_count_max} "
                f"max={args.max_c119_playback_static_text_surface_cache_fallback_render_count}"
            )
    if args.max_c119_static_text_surface_stability_key_changes is not None:
        if (
            c119_static_text_surface_stability_key_change_count
            > args.max_c119_static_text_surface_stability_key_changes
        ):
            failures.append(
                "C119 static text surface stability key changes too high "
                f"value={c119_static_text_surface_stability_key_change_count} "
                f"max={args.max_c119_static_text_surface_stability_key_changes}"
            )
    if args.require_c120_viewport_overdraw_evidence:
        if c120_viewport_overdraw_record_count == 0:
            failures.append("missing C120 viewport overdraw evidence")
        for field_name in C120_VIEWPORT_OVERDRAW_EVIDENCE_FIELDS:
            if c120_required_field_counts[field_name] == 0:
                failures.append(f"missing C120 evidence field {field_name}")
        if (
            c120_required_field_counts[
                "is_c120_viewport_overdraw_attribution_active"
            ] > 0
            and c120_viewport_overdraw_active_count == 0
            and (
                args.min_c120_content_to_viewport_width_ratio is not None
                or args.min_c120_full_width_layer_draw_area_ratio is not None
            )
        ):
            failures.append("C120 viewport overdraw attribution never active")
        if c120_unknown_owner_candidate_counts:
            failures.append(
                "C120 unknown owner candidates "
                f"values={dict(c120_unknown_owner_candidate_counts)}"
            )
    if args.min_c120_content_to_viewport_width_ratio is not None:
        if c120_content_to_viewport_width_ratio_max is None:
            failures.append("missing C120 content-to-viewport width ratio")
        elif (
            c120_content_to_viewport_width_ratio_max
            < args.min_c120_content_to_viewport_width_ratio
        ):
            failures.append(
                "C120 content-to-viewport width ratio too low "
                f"value={c120_content_to_viewport_width_ratio_max} "
                f"min={args.min_c120_content_to_viewport_width_ratio}"
            )
    if args.min_c120_full_width_layer_draw_area_ratio is not None:
        if c120_full_width_layer_draw_area_ratio_max is None:
            failures.append("missing C120 full-width layer draw-area ratio")
        elif (
            c120_full_width_layer_draw_area_ratio_max
            < args.min_c120_full_width_layer_draw_area_ratio
        ):
            failures.append(
                "C120 full-width layer draw-area ratio too low "
                f"value={c120_full_width_layer_draw_area_ratio_max} "
                f"min={args.min_c120_full_width_layer_draw_area_ratio}"
            )
    if args.require_c121_viewport_layer_clipping_evidence:
        if c121_viewport_layer_clipping_record_count == 0:
            failures.append("missing C121 viewport layer clipping evidence")
        for field_name in C121_VIEWPORT_LAYER_CLIPPING_EVIDENCE_FIELDS:
            if c121_required_field_counts[field_name] == 0:
                failures.append(f"missing C121 evidence field {field_name}")
        if (
            c121_required_field_counts[
                "is_c121_viewport_layer_clipping_active"
            ] > 0
            and c121_viewport_layer_clipping_active_count == 0
            and (
                args.min_c121_layer_width_reduction_ratio is not None
                or args.min_c121_full_width_draw_area_reduction_ratio is not None
            )
        ):
            failures.append("C121 viewport layer clipping never active")
        if c121_hit_test_overlay_not_preserved_count > 0:
            failures.append(
                "C121 hit-test overlay not preserved "
                f"count={c121_hit_test_overlay_not_preserved_count}"
            )
        if c121_unknown_owner_candidate_counts:
            failures.append(
                "C121 unknown owner candidates "
                f"values={dict(c121_unknown_owner_candidate_counts)}"
            )
    if args.min_c121_layer_width_reduction_ratio is not None:
        if c121_layer_width_reduction_ratio_max is None:
            failures.append("missing C121 layer width reduction ratio")
        elif (
            c121_layer_width_reduction_ratio_max
            < args.min_c121_layer_width_reduction_ratio
        ):
            failures.append(
                "C121 layer width reduction ratio too low "
                f"value={c121_layer_width_reduction_ratio_max} "
                f"min={args.min_c121_layer_width_reduction_ratio}"
            )
    if args.min_c121_full_width_draw_area_reduction_ratio is not None:
        if c121_full_width_draw_area_reduction_ratio_max is None:
            failures.append("missing C121 full-width draw-area reduction ratio")
        elif (
            c121_full_width_draw_area_reduction_ratio_max
            < args.min_c121_full_width_draw_area_reduction_ratio
        ):
            failures.append(
                "C121 full-width draw-area reduction ratio too low "
                f"value={c121_full_width_draw_area_reduction_ratio_max} "
                f"min={args.min_c121_full_width_draw_area_reduction_ratio}"
            )
    if args.max_c121_full_width_timeline_layer_count_after is not None:
        if c121_full_width_timeline_layer_count_after_max is None:
            failures.append("missing C121 full-width layer count after clipping")
        elif (
            c121_full_width_timeline_layer_count_after_max
            > args.max_c121_full_width_timeline_layer_count_after
        ):
            failures.append(
                "C121 full-width timeline layer count after clipping too high "
                f"value={c121_full_width_timeline_layer_count_after_max} "
                f"max={args.max_c121_full_width_timeline_layer_count_after}"
            )
    if args.max_c121_viewport_layer_draw_area_ratio is not None:
        if c121_viewport_layer_draw_area_ratio_max is None:
            failures.append("missing C121 viewport layer draw-area ratio")
        elif (
            c121_viewport_layer_draw_area_ratio_max
            > args.max_c121_viewport_layer_draw_area_ratio
        ):
            failures.append(
                "C121 viewport layer draw-area ratio too high "
                f"value={c121_viewport_layer_draw_area_ratio_max} "
                f"max={args.max_c121_viewport_layer_draw_area_ratio}"
            )
    if args.min_c121_visible_content_coverage_ratio is not None:
        if c121_visible_content_coverage_ratio_min is None:
            failures.append("missing C121 visible content coverage ratio")
        elif (
            c121_visible_content_coverage_ratio_min
            < args.min_c121_visible_content_coverage_ratio
        ):
            failures.append(
                "C121 visible content coverage ratio too low "
                f"value={c121_visible_content_coverage_ratio_min} "
                f"min={args.min_c121_visible_content_coverage_ratio}"
            )
    if args.min_c121_viewport_layer_clipping_active_record_ratio is not None:
        if c121_viewport_layer_clipping_active_record_ratio is None:
            failures.append("missing C121 viewport layer clipping active-record ratio")
        elif (
            c121_viewport_layer_clipping_active_record_ratio
            < args.min_c121_viewport_layer_clipping_active_record_ratio
        ):
            failures.append(
                "C121 viewport layer clipping active-record ratio too low "
                f"value={c121_viewport_layer_clipping_active_record_ratio:.2f} "
                f"min={args.min_c121_viewport_layer_clipping_active_record_ratio}"
            )
    if args.require_c122_static_canvas_paint_cache_attribution_evidence:
        if c122_static_canvas_paint_cache_record_count == 0:
            failures.append("missing C122 static canvas paint/cache attribution evidence")
        for field_name in C122_STATIC_CANVAS_PAINT_CACHE_EVIDENCE_FIELDS:
            if c122_required_field_counts[field_name] == 0:
                failures.append(f"missing C122 evidence field {field_name}")
        if c122_static_canvas_paint_cache_active_count == 0:
            failures.append("C122 static canvas paint/cache attribution never active")
        if c122_unknown_owner_candidate_counts:
            failures.append(
                "C122 unknown owner candidates "
                f"values={dict(c122_unknown_owner_candidate_counts)}"
            )
    if args.min_c122_static_canvas_paint_cache_active_record_ratio is not None:
        if c122_static_canvas_paint_cache_active_record_ratio is None:
            failures.append("missing C122 static canvas paint/cache active-record ratio")
        elif (
            c122_static_canvas_paint_cache_active_record_ratio
            < args.min_c122_static_canvas_paint_cache_active_record_ratio
        ):
            failures.append(
                "C122 static canvas paint/cache active-record ratio too low "
                f"value={c122_static_canvas_paint_cache_active_record_ratio:.2f} "
                f"min={args.min_c122_static_canvas_paint_cache_active_record_ratio}"
            )
    if args.min_c122_playback_static_canvas_source_fill_primitive_count is not None:
        if c122_playback_static_canvas_source_fill_primitive_count_max is None:
            failures.append("missing C122 playback static canvas source fill primitive count")
        elif (
            c122_playback_static_canvas_source_fill_primitive_count_max
            < args.min_c122_playback_static_canvas_source_fill_primitive_count
        ):
            failures.append(
                "C122 playback static canvas source fill primitive count too low "
                f"value={c122_playback_static_canvas_source_fill_primitive_count_max} "
                f"min={args.min_c122_playback_static_canvas_source_fill_primitive_count}"
            )
    if args.min_c122_playback_static_canvas_painted_fill_primitive_count is not None:
        if c122_playback_static_canvas_painted_fill_primitive_count_max is None:
            failures.append("missing C122 playback static canvas painted fill primitive count")
        elif (
            c122_playback_static_canvas_painted_fill_primitive_count_max
            < args.min_c122_playback_static_canvas_painted_fill_primitive_count
        ):
            failures.append(
                "C122 playback static canvas painted fill primitive count too low "
                f"value={c122_playback_static_canvas_painted_fill_primitive_count_max} "
                f"min={args.min_c122_playback_static_canvas_painted_fill_primitive_count}"
            )
    if args.max_c122_playback_static_canvas_painted_fill_primitive_count is not None:
        if c122_playback_static_canvas_painted_fill_primitive_count_max is None:
            failures.append("missing C122 playback static canvas painted fill primitive count")
        elif (
            c122_playback_static_canvas_painted_fill_primitive_count_max
            > args.max_c122_playback_static_canvas_painted_fill_primitive_count
        ):
            failures.append(
                "C122 playback static canvas painted fill primitive count too high "
                f"value={c122_playback_static_canvas_painted_fill_primitive_count_max} "
                f"max={args.max_c122_playback_static_canvas_painted_fill_primitive_count}"
            )
    if args.min_c122_static_canvas_fill_paint_reduction_count is not None:
        if c122_static_canvas_fill_paint_reduction_count_max is None:
            failures.append("missing C122 static canvas fill paint reduction count")
        elif (
            c122_static_canvas_fill_paint_reduction_count_max
            < args.min_c122_static_canvas_fill_paint_reduction_count
        ):
            failures.append(
                "C122 static canvas fill paint reduction count too low "
                f"value={c122_static_canvas_fill_paint_reduction_count_max} "
                f"min={args.min_c122_static_canvas_fill_paint_reduction_count}"
            )
    if args.min_c122_static_canvas_fill_paint_reduction_ratio is not None:
        if c122_static_canvas_fill_paint_reduction_ratio_max is None:
            failures.append("missing C122 static canvas fill paint reduction ratio")
        elif (
            c122_static_canvas_fill_paint_reduction_ratio_max
            < args.min_c122_static_canvas_fill_paint_reduction_ratio
        ):
            failures.append(
                "C122 static canvas fill paint reduction ratio too low "
                f"value={c122_static_canvas_fill_paint_reduction_ratio_max} "
                f"min={args.min_c122_static_canvas_fill_paint_reduction_ratio}"
            )
    if args.min_c122_playback_static_canvas_cache_hit_count is not None:
        if c122_playback_static_canvas_cache_hit_count_max is None:
            failures.append("missing C122 playback static canvas cache hit count")
        elif (
            c122_playback_static_canvas_cache_hit_count_max
            < args.min_c122_playback_static_canvas_cache_hit_count
        ):
            failures.append(
                "C122 playback static canvas cache hit count too low "
                f"value={c122_playback_static_canvas_cache_hit_count_max} "
                f"min={args.min_c122_playback_static_canvas_cache_hit_count}"
            )
    if args.max_c122_playback_static_canvas_cache_miss_count is not None:
        if c122_playback_static_canvas_cache_miss_count_max is None:
            failures.append("missing C122 playback static canvas cache miss count")
        elif (
            c122_playback_static_canvas_cache_miss_count_max
            > args.max_c122_playback_static_canvas_cache_miss_count
        ):
            failures.append(
                "C122 playback static canvas cache miss count too high "
                f"value={c122_playback_static_canvas_cache_miss_count_max} "
                f"max={args.max_c122_playback_static_canvas_cache_miss_count}"
            )
    if args.max_c122_playback_static_canvas_cache_rebuild_count is not None:
        if c122_playback_static_canvas_cache_rebuild_count_max is None:
            failures.append("missing C122 playback static canvas cache rebuild count")
        elif (
            c122_playback_static_canvas_cache_rebuild_count_max
            > args.max_c122_playback_static_canvas_cache_rebuild_count
        ):
            failures.append(
                "C122 playback static canvas cache rebuild count too high "
                f"value={c122_playback_static_canvas_cache_rebuild_count_max} "
                f"max={args.max_c122_playback_static_canvas_cache_rebuild_count}"
            )
    if args.max_c122_playback_static_canvas_cache_fallback_render_count is not None:
        if c122_playback_static_canvas_cache_fallback_render_count_max is None:
            failures.append("missing C122 playback static canvas cache fallback render count")
        elif (
            c122_playback_static_canvas_cache_fallback_render_count_max
            > args.max_c122_playback_static_canvas_cache_fallback_render_count
        ):
            failures.append(
                "C122 playback static canvas cache fallback render count too high "
                f"value={c122_playback_static_canvas_cache_fallback_render_count_max} "
                f"max={args.max_c122_playback_static_canvas_cache_fallback_render_count}"
            )
    if args.max_c122_static_canvas_cache_stability_key_changes is not None:
        if (
            c122_static_canvas_cache_stability_key_change_count
            > args.max_c122_static_canvas_cache_stability_key_changes
        ):
            failures.append(
                "C122 static canvas cache stability key changes too high "
                f"value={c122_static_canvas_cache_stability_key_change_count} "
                f"max={args.max_c122_static_canvas_cache_stability_key_changes}"
            )
    if args.require_c123_viewport_static_canvas_surface_pruning_evidence:
        if c123_viewport_static_canvas_surface_pruning_record_count == 0:
            failures.append("missing C123 viewport static canvas surface pruning evidence")
        for field_name in C123_VIEWPORT_STATIC_CANVAS_SURFACE_PRUNING_EVIDENCE_FIELDS:
            if c123_required_field_counts[field_name] == 0:
                failures.append(f"missing C123 evidence field {field_name}")
        if c123_unknown_owner_candidate_counts:
            failures.append(
                "C123 unknown owner candidates "
                f"values={dict(c123_unknown_owner_candidate_counts)}"
            )
    if args.min_c123_viewport_static_canvas_surface_pruning_active_record_ratio is not None:
        if c123_viewport_static_canvas_surface_pruning_active_record_ratio is None:
            failures.append("missing C123 viewport static canvas surface pruning active-record ratio")
        elif (
            c123_viewport_static_canvas_surface_pruning_active_record_ratio
            < args.min_c123_viewport_static_canvas_surface_pruning_active_record_ratio
        ):
            failures.append(
                "C123 viewport static canvas surface pruning active-record ratio too low "
                f"value={c123_viewport_static_canvas_surface_pruning_active_record_ratio:.2f} "
                f"min={args.min_c123_viewport_static_canvas_surface_pruning_active_record_ratio}"
            )
    if args.min_c123_playback_static_canvas_resolved_surface_count is not None:
        if c123_playback_static_canvas_resolved_surface_count_max is None:
            failures.append("missing C123 playback static canvas resolved surface count")
        elif (
            c123_playback_static_canvas_resolved_surface_count_max
            < args.min_c123_playback_static_canvas_resolved_surface_count
        ):
            failures.append(
                "C123 playback static canvas resolved surface count too low "
                f"value={c123_playback_static_canvas_resolved_surface_count_max} "
                f"min={args.min_c123_playback_static_canvas_resolved_surface_count}"
            )
    if args.max_c123_playback_static_canvas_drawn_surface_count is not None:
        if c123_playback_static_canvas_drawn_surface_count_max is None:
            failures.append("missing C123 playback static canvas drawn surface count")
        elif (
            c123_playback_static_canvas_drawn_surface_count_max
            > args.max_c123_playback_static_canvas_drawn_surface_count
        ):
            failures.append(
                "C123 playback static canvas drawn surface count too high "
                f"value={c123_playback_static_canvas_drawn_surface_count_max} "
                f"max={args.max_c123_playback_static_canvas_drawn_surface_count}"
            )
    if args.min_c123_playback_static_canvas_drawn_surface_count is not None:
        if c123_playback_static_canvas_drawn_surface_count_max is None:
            failures.append("missing C123 playback static canvas drawn surface count")
        elif (
            c123_playback_static_canvas_drawn_surface_count_max
            < args.min_c123_playback_static_canvas_drawn_surface_count
        ):
            failures.append(
                "C123 playback static canvas drawn surface count too low "
                f"value={c123_playback_static_canvas_drawn_surface_count_max} "
                f"min={args.min_c123_playback_static_canvas_drawn_surface_count}"
            )
    if args.min_c123_static_canvas_pruned_surface_count is not None:
        if c123_static_canvas_pruned_surface_count_max is None:
            failures.append("missing C123 static canvas pruned surface count")
        elif (
            c123_static_canvas_pruned_surface_count_max
            < args.min_c123_static_canvas_pruned_surface_count
        ):
            failures.append(
                "C123 static canvas pruned surface count too low "
                f"value={c123_static_canvas_pruned_surface_count_max} "
                f"min={args.min_c123_static_canvas_pruned_surface_count}"
            )
    if args.min_c123_static_canvas_surface_pruned_ratio is not None:
        if c123_static_canvas_surface_pruned_ratio_max is None:
            failures.append("missing C123 static canvas surface pruned ratio")
        elif (
            c123_static_canvas_surface_pruned_ratio_max
            < args.min_c123_static_canvas_surface_pruned_ratio
        ):
            failures.append(
                "C123 static canvas surface pruned ratio too low "
                f"value={c123_static_canvas_surface_pruned_ratio_max} "
                f"min={args.min_c123_static_canvas_surface_pruned_ratio}"
            )
    if args.require_c124_viewport_static_text_surface_pruning_evidence:
        if c124_viewport_static_text_surface_pruning_record_count == 0:
            failures.append("missing C124 viewport static text surface pruning evidence")
        for field_name in C124_VIEWPORT_STATIC_TEXT_SURFACE_PRUNING_EVIDENCE_FIELDS:
            if c124_required_field_counts[field_name] == 0:
                failures.append(f"missing C124 evidence field {field_name}")
        if c124_unknown_owner_candidate_counts:
            failures.append(
                "C124 unknown owner candidates "
                f"values={dict(c124_unknown_owner_candidate_counts)}"
            )
    if args.min_c124_viewport_static_text_surface_pruning_active_record_ratio is not None:
        if c124_viewport_static_text_surface_pruning_active_record_ratio is None:
            failures.append("missing C124 viewport static text surface pruning active-record ratio")
        elif (
            c124_viewport_static_text_surface_pruning_active_record_ratio
            < args.min_c124_viewport_static_text_surface_pruning_active_record_ratio
        ):
            failures.append(
                "C124 viewport static text surface pruning active-record ratio too low "
                f"value={c124_viewport_static_text_surface_pruning_active_record_ratio:.2f} "
                f"min={args.min_c124_viewport_static_text_surface_pruning_active_record_ratio}"
            )
    if args.min_c124_playback_static_text_resolved_surface_count is not None:
        if c124_playback_static_text_resolved_surface_count_max is None:
            failures.append("missing C124 playback static text resolved surface count")
        elif (
            c124_playback_static_text_resolved_surface_count_max
            < args.min_c124_playback_static_text_resolved_surface_count
        ):
            failures.append(
                "C124 playback static text resolved surface count too low "
                f"value={c124_playback_static_text_resolved_surface_count_max} "
                f"min={args.min_c124_playback_static_text_resolved_surface_count}"
            )
    if args.max_c124_playback_static_text_drawn_surface_count is not None:
        if c124_playback_static_text_drawn_surface_count_max is None:
            failures.append("missing C124 playback static text drawn surface count")
        elif (
            c124_playback_static_text_drawn_surface_count_max
            > args.max_c124_playback_static_text_drawn_surface_count
        ):
            failures.append(
                "C124 playback static text drawn surface count too high "
                f"value={c124_playback_static_text_drawn_surface_count_max} "
                f"max={args.max_c124_playback_static_text_drawn_surface_count}"
            )
    if args.min_c124_playback_static_text_drawn_surface_count is not None:
        if c124_playback_static_text_drawn_surface_count_max is None:
            failures.append("missing C124 playback static text drawn surface count")
        elif (
            c124_playback_static_text_drawn_surface_count_max
            < args.min_c124_playback_static_text_drawn_surface_count
        ):
            failures.append(
                "C124 playback static text drawn surface count too low "
                f"value={c124_playback_static_text_drawn_surface_count_max} "
                f"min={args.min_c124_playback_static_text_drawn_surface_count}"
            )
    if args.min_c124_static_text_pruned_surface_count is not None:
        if c124_static_text_pruned_surface_count_max is None:
            failures.append("missing C124 static text pruned surface count")
        elif (
            c124_static_text_pruned_surface_count_max
            < args.min_c124_static_text_pruned_surface_count
        ):
            failures.append(
                "C124 static text pruned surface count too low "
                f"value={c124_static_text_pruned_surface_count_max} "
                f"min={args.min_c124_static_text_pruned_surface_count}"
            )
    if args.min_c124_static_text_surface_pruned_ratio is not None:
        if c124_static_text_surface_pruned_ratio_max is None:
            failures.append("missing C124 static text surface pruned ratio")
        elif (
            c124_static_text_surface_pruned_ratio_max
            < args.min_c124_static_text_surface_pruned_ratio
        ):
            failures.append(
                "C124 static text surface pruned ratio too low "
                f"value={c124_static_text_surface_pruned_ratio_max} "
                f"min={args.min_c124_static_text_surface_pruned_ratio}"
            )
    if args.require_c125_viewport_static_text_source_pruning_evidence:
        if c125_viewport_static_text_source_pruning_record_count == 0:
            failures.append("missing C125 viewport static text source pruning evidence")
        for field_name in C125_VIEWPORT_STATIC_TEXT_SOURCE_PRUNING_EVIDENCE_FIELDS:
            if c125_required_field_counts[field_name] == 0:
                failures.append(f"missing C125 evidence field {field_name}")
        if c125_unknown_owner_candidate_counts:
            failures.append(
                "C125 unknown owner candidates "
                f"values={dict(c125_unknown_owner_candidate_counts)}"
            )
    if args.min_c125_viewport_static_text_source_pruning_active_record_ratio is not None:
        if c125_viewport_static_text_source_pruning_active_record_ratio is None:
            failures.append("missing C125 viewport static text source pruning active-record ratio")
        elif (
            c125_viewport_static_text_source_pruning_active_record_ratio
            < args.min_c125_viewport_static_text_source_pruning_active_record_ratio
        ):
            failures.append(
                "C125 viewport static text source pruning active-record ratio too low "
                f"value={c125_viewport_static_text_source_pruning_active_record_ratio:.2f} "
                f"min={args.min_c125_viewport_static_text_source_pruning_active_record_ratio}"
            )
    if args.min_c125_playback_static_text_baseline_source_block_count is not None:
        if c125_playback_static_text_baseline_source_block_count_max is None:
            failures.append("missing C125 playback static text baseline source block count")
        elif (
            c125_playback_static_text_baseline_source_block_count_max
            < args.min_c125_playback_static_text_baseline_source_block_count
        ):
            failures.append(
                "C125 playback static text baseline source block count too low "
                f"value={c125_playback_static_text_baseline_source_block_count_max} "
                f"min={args.min_c125_playback_static_text_baseline_source_block_count}"
            )
    if args.max_c125_playback_static_text_prepared_source_block_count is not None:
        if c125_playback_static_text_prepared_source_block_count_max is None:
            failures.append("missing C125 playback static text prepared source block count")
        elif (
            c125_playback_static_text_prepared_source_block_count_max
            > args.max_c125_playback_static_text_prepared_source_block_count
        ):
            failures.append(
                "C125 playback static text prepared source block count too high "
                f"value={c125_playback_static_text_prepared_source_block_count_max} "
                f"max={args.max_c125_playback_static_text_prepared_source_block_count}"
            )
    if args.min_c125_static_text_source_block_skipped_count is not None:
        if c125_static_text_source_block_skipped_count_max is None:
            failures.append("missing C125 static text source block skipped count")
        elif (
            c125_static_text_source_block_skipped_count_max
            < args.min_c125_static_text_source_block_skipped_count
        ):
            failures.append(
                "C125 static text source block skipped count too low "
                f"value={c125_static_text_source_block_skipped_count_max} "
                f"min={args.min_c125_static_text_source_block_skipped_count}"
            )
    if args.min_c125_static_text_source_block_skipped_ratio is not None:
        if c125_static_text_source_block_skipped_ratio_max is None:
            failures.append("missing C125 static text source block skipped ratio")
        elif (
            c125_static_text_source_block_skipped_ratio_max
            < args.min_c125_static_text_source_block_skipped_ratio
        ):
            failures.append(
                "C125 static text source block skipped ratio too low "
                f"value={c125_static_text_source_block_skipped_ratio_max} "
                f"min={args.min_c125_static_text_source_block_skipped_ratio}"
            )
    if args.require_c132_retained_visible_window_layout_cache_evidence:
        if c132_retained_visible_window_layout_cache_record_count == 0:
            failures.append("missing C132 retained visible-window layout cache evidence")
        for field_name in C132_RETAINED_VISIBLE_WINDOW_LAYOUT_CACHE_EVIDENCE_FIELDS:
            if c132_required_field_counts[field_name] == 0:
                failures.append(f"missing C132 evidence field {field_name}")
        if (
            c132_required_field_counts[
                "is_c132_retained_visible_window_layout_cache_active"
            ] > 0
            and c132_retained_visible_window_layout_cache_active_count == 0
        ):
            failures.append("C132 retained visible-window layout cache never active")
    if args.min_c132_retained_visible_window_layout_cache_active_record_ratio is not None:
        if c132_retained_visible_window_layout_cache_active_record_ratio is None:
            failures.append("missing C132 retained visible-window layout cache active-record ratio")
        elif (
            c132_retained_visible_window_layout_cache_active_record_ratio
            < args.min_c132_retained_visible_window_layout_cache_active_record_ratio
        ):
            failures.append(
                "C132 retained visible-window layout cache active-record ratio too low "
                f"value={c132_retained_visible_window_layout_cache_active_record_ratio:.2f} "
                f"min={args.min_c132_retained_visible_window_layout_cache_active_record_ratio}"
            )
    if args.min_c132_playback_retained_visible_window_layout_cache_lookup_count is not None:
        if c132_playback_retained_visible_window_layout_cache_lookup_count_max is None:
            failures.append("missing C132 playback retained visible-window layout cache lookup count")
        elif (
            c132_playback_retained_visible_window_layout_cache_lookup_count_max
            < args.min_c132_playback_retained_visible_window_layout_cache_lookup_count
        ):
            failures.append(
                "C132 playback retained visible-window layout cache lookup count too low "
                f"value={c132_playback_retained_visible_window_layout_cache_lookup_count_max} "
                f"min={args.min_c132_playback_retained_visible_window_layout_cache_lookup_count}"
            )
    if args.min_c132_playback_retained_visible_window_layout_cache_hit_count is not None:
        if c132_playback_retained_visible_window_layout_cache_hit_count_max is None:
            failures.append("missing C132 playback retained visible-window layout cache hit count")
        elif (
            c132_playback_retained_visible_window_layout_cache_hit_count_max
            < args.min_c132_playback_retained_visible_window_layout_cache_hit_count
        ):
            failures.append(
                "C132 playback retained visible-window layout cache hit count too low "
                f"value={c132_playback_retained_visible_window_layout_cache_hit_count_max} "
                f"min={args.min_c132_playback_retained_visible_window_layout_cache_hit_count}"
            )
    if args.max_c132_playback_retained_visible_window_layout_cache_miss_count is not None:
        if c132_playback_retained_visible_window_layout_cache_miss_count_max is None:
            failures.append("missing C132 playback retained visible-window layout cache miss count")
        elif (
            c132_playback_retained_visible_window_layout_cache_miss_count_max
            > args.max_c132_playback_retained_visible_window_layout_cache_miss_count
        ):
            failures.append(
                "C132 playback retained visible-window layout cache miss count too high "
                f"value={c132_playback_retained_visible_window_layout_cache_miss_count_max} "
                f"max={args.max_c132_playback_retained_visible_window_layout_cache_miss_count}"
            )
    if args.min_c132_playback_retained_visible_window_layout_cache_block_count is not None:
        if c132_playback_retained_visible_window_layout_cache_block_count_max is None:
            failures.append("missing C132 playback retained visible-window layout cache block count")
        elif (
            c132_playback_retained_visible_window_layout_cache_block_count_max
            < args.min_c132_playback_retained_visible_window_layout_cache_block_count
        ):
            failures.append(
                "C132 playback retained visible-window layout cache block count too low "
                f"value={c132_playback_retained_visible_window_layout_cache_block_count_max} "
                f"min={args.min_c132_playback_retained_visible_window_layout_cache_block_count}"
            )
    if args.min_c132_playback_retained_visible_window_layout_cache_frame_span is not None:
        if c132_playback_retained_visible_window_layout_cache_frame_span_max is None:
            failures.append("missing C132 playback retained visible-window layout cache frame span")
        elif (
            c132_playback_retained_visible_window_layout_cache_frame_span_max
            < args.min_c132_playback_retained_visible_window_layout_cache_frame_span
        ):
            failures.append(
                "C132 playback retained visible-window layout cache frame span too low "
                f"value={c132_playback_retained_visible_window_layout_cache_frame_span_max} "
                f"min={args.min_c132_playback_retained_visible_window_layout_cache_frame_span}"
            )
    if args.require_c117_boundary_position_publish_reducer_evidence:
        if c117_boundary_position_publish_reducer_record_count == 0:
            failures.append("missing C117 boundary position publish reducer evidence")
        for field_name in C117_BOUNDARY_POSITION_PUBLISH_REDUCER_EVIDENCE_FIELDS:
            if c117_boundary_required_field_counts[field_name] == 0:
                failures.append(f"missing C117 boundary publish evidence field {field_name}")
        if (
            c117_boundary_required_field_counts[
                "is_c117_boundary_position_publish_reducer_active"
            ] > 0
            and c117_boundary_position_publish_reducer_active_count == 0
        ):
            failures.append("C117 boundary position publish reducer never active")
    if args.min_c117_boundary_position_publish_suppressed_count is not None:
        if c117_boundary_publish_suppressed_count_max is None:
            failures.append("missing C117 boundary position publish suppressed count")
        elif (
            c117_boundary_publish_suppressed_count_max
            < args.min_c117_boundary_position_publish_suppressed_count
        ):
            failures.append(
                "C117 boundary position publish suppressed count too low "
                f"value={c117_boundary_publish_suppressed_count_max} "
                f"min={args.min_c117_boundary_position_publish_suppressed_count}"
            )
    if args.max_c117_boundary_position_publish_sent_count is not None:
        if c117_boundary_publish_sent_count_max is None:
            failures.append("missing C117 boundary position publish sent count")
        elif (
            c117_boundary_publish_sent_count_max
            > args.max_c117_boundary_position_publish_sent_count
        ):
            failures.append(
                "C117 boundary position publish sent count too high "
                f"value={c117_boundary_publish_sent_count_max} "
                f"max={args.max_c117_boundary_position_publish_sent_count}"
            )
    if args.max_c117_playback_position_publish_count is not None:
        if c117_playback_position_publish_count_max is None:
            failures.append("missing C117 playback position publish count")
        elif (
            c117_playback_position_publish_count_max
            > args.max_c117_playback_position_publish_count
        ):
            failures.append(
                "C117 playback position publish count too high "
                f"value={c117_playback_position_publish_count_max} "
                f"max={args.max_c117_playback_position_publish_count}"
            )
    if args.require_c117_render_clock_surface_evidence:
        if c117_render_clock_surface_record_count == 0:
            failures.append("missing C117 render clock surface evidence")
        for field_name in C117_RENDER_CLOCK_SURFACE_EVIDENCE_FIELDS:
            if c117_render_clock_required_field_counts[field_name] == 0:
                failures.append(f"missing C117 render clock evidence field {field_name}")
        if (
            c117_render_clock_required_field_counts[
                "is_c117_render_clock_surface_evidence_active"
            ] > 0
            and c117_render_clock_surface_active_count == 0
        ):
            failures.append("C117 render clock surface evidence never active")
    if args.require_c117_compositor_attribution_evidence:
        if c117_compositor_record_count == 0:
            failures.append("missing C117 compositor attribution evidence")
        for field_name in C117_COMPOSITOR_ATTRIBUTION_EVIDENCE_FIELDS:
            if c117_compositor_required_field_counts[field_name] == 0:
                failures.append(f"missing C117 compositor evidence field {field_name}")
        if (
            c117_compositor_required_field_counts[
                "is_c117_compositor_attribution_active"
            ] > 0
            and c117_compositor_active_count == 0
        ):
            failures.append("C117 compositor attribution never active")
    if args.max_c117_compositor_stability_key_changes is not None:
        if (
            c117_compositor_stability_key_change_count
            > args.max_c117_compositor_stability_key_changes
        ):
            failures.append(
                "C117 compositor stability key changes too high "
                f"value={c117_compositor_stability_key_change_count} "
                f"max={args.max_c117_compositor_stability_key_changes}"
            )
    if c117_unknown_owner_candidate_counts:
        failures.append(
            "C117 unknown owner candidates "
            f"values={dict(c117_unknown_owner_candidate_counts)}"
        )
    if args.require_c118_high_zoom_render_clock_budget_evidence:
        if c118_high_zoom_render_clock_budget_record_count == 0:
            failures.append("missing C118 high-zoom render clock budget evidence")
        for field_name in C118_HIGH_ZOOM_RENDER_CLOCK_BUDGET_EVIDENCE_FIELDS:
            if c118_required_field_counts[field_name] == 0:
                failures.append(f"missing C118 render clock budget evidence field {field_name}")
        if (
            c118_required_field_counts[
                "is_c118_high_zoom_render_clock_budget_active"
            ] > 0
            and c118_high_zoom_render_clock_budget_active_count == 0
        ):
            failures.append("C118 high-zoom render clock budget never active")
    if args.min_c118_high_zoom_scale is not None:
        c118_zoom_scale_max = (
            max(c117_timeline_zoom_scale_values)
            if c117_timeline_zoom_scale_values
            else None
        )
        if c118_zoom_scale_max is None:
            failures.append("missing C118 high-zoom scale evidence")
        elif c118_zoom_scale_max < args.min_c118_high_zoom_scale:
            failures.append(
                "C118 high-zoom scale too low "
                f"value={c118_zoom_scale_max} min={args.min_c118_high_zoom_scale}"
            )
    if args.max_c118_render_clock_publish_rate_hz is not None:
        c118_publish_rate_max = (
            max(c118_render_clock_publish_rate_values)
            if c118_render_clock_publish_rate_values
            else None
        )
        if c118_publish_rate_max is None:
            failures.append("missing C118 render clock publish rate")
        elif c118_publish_rate_max > args.max_c118_render_clock_publish_rate_hz:
            failures.append(
                "C118 render clock publish rate too high "
                f"value={c118_publish_rate_max} "
                f"max={args.max_c118_render_clock_publish_rate_hz}"
            )
    if c118_unknown_owner_candidate_counts:
        failures.append(
            "C118 unknown owner candidates "
            f"values={dict(c118_unknown_owner_candidate_counts)}"
        )
    if args.require_c106_overlay_ownership_evidence:
        if c106_overlay_ownership_record_count == 0:
            failures.append("missing C106 overlay ownership evidence")
        for field_name in C106_OVERLAY_OWNERSHIP_EVIDENCE_FIELDS:
            if c106_required_field_counts[field_name] == 0:
                failures.append(f"missing C106 evidence field {field_name}")
        if (
            c106_required_field_counts["c106_dynamic_overlay_count"] > 0
            and max(c106_dynamic_overlay_count_values, default=0) <= 0
        ):
            failures.append("C106 dynamic overlay count never nonzero")
        if (
            c106_required_field_counts[
                "c106_dynamic_overlay_separated_from_static_signature"
            ]
            > 0
            and c106_dynamic_overlay_separated_from_static_signature_count == 0
        ):
            failures.append("C106 dynamic overlay never separated from static signature")
        if (
            c106_required_field_counts[
                "c106_static_packet_ignores_dynamic_overlay_position"
            ]
            > 0
            and c106_static_packet_ignores_dynamic_overlay_position_count == 0
        ):
            failures.append("C106 static packet never ignores dynamic overlay position")
        if c106_playback_overlay_packet_stability_key_change_count > 0:
            failures.append(
                "C106 overlay packet stability key changed during playback "
                f"count={c106_playback_overlay_packet_stability_key_change_count}"
            )
    if args.require_c107_diagnostics_io_budget_evidence:
        if not c107_session_records:
            failures.append("missing C107 diagnostics I/O current-session records")
        if c107_session_duration_seconds is None or c107_session_duration_seconds <= 0:
            failures.append("missing C107 diagnostics I/O duration evidence")
        if c107_records_per_second is None:
            failures.append("missing C107 diagnostics I/O records/sec evidence")
        if latest_file_bytes <= 0:
            failures.append("missing C107 diagnostics I/O latest file size evidence")
        if not c107_top_event_counts:
            failures.append("missing C107 diagnostics I/O event count evidence")
        if c107_unscoped_record_count > 0:
            failures.append(
                "C107 diagnostics I/O unscoped records present "
                f"count={c107_unscoped_record_count}"
            )
        if c107_session_mismatch_record_count > 0:
            failures.append(
                "C107 diagnostics I/O session mismatch records present "
                f"count={c107_session_mismatch_record_count}"
            )
    if (
        args.max_c107_records_per_second is not None
        and c107_records_per_second is None
    ):
        failures.append(
            "missing C107 diagnostics I/O records/sec evidence for threshold"
        )
    if (
        args.max_c107_records_per_second is not None
        and c107_records_per_second is not None
        and c107_records_per_second > args.max_c107_records_per_second
    ):
        failures.append(
            "C107 automation records/sec too high "
            f"value={c107_records_per_second} "
            f"max={args.max_c107_records_per_second}"
        )
    if (
        args.max_c107_latest_file_bytes is not None
        and latest_file_bytes > args.max_c107_latest_file_bytes
    ):
        failures.append(
            "C107 latest automation log file too large "
            f"bytes={latest_file_bytes} "
            f"max={args.max_c107_latest_file_bytes}"
        )
    if args.max_c107_hot_event_rate is not None:
        if (
            c107_session_duration_seconds is None
            or c107_session_duration_seconds <= 0
        ):
            failures.append(
                "missing C107 diagnostics I/O hot-event rate evidence for threshold"
            )
        hot_over_budget = {
            event: rate
            for event, rate in c107_hot_event_rates.items()
            if rate > args.max_c107_hot_event_rate
        }
        if hot_over_budget:
            failures.append(
                "C107 hot automation event rate too high "
                f"max={args.max_c107_hot_event_rate} "
                f"events={hot_over_budget}"
            )
    c107b_playhead_widget_rate = rounded_rate(
        playhead_time_widget_placement_samples,
        c107_session_duration_seconds,
    )
    c107b_active_subtitle_sync_rate = rounded_rate(
        playback_active_subtitle_sync_events,
        c107_session_duration_seconds,
    )
    if args.require_c107b_publish_coalescing_evidence:
        if c107b_playhead_widget_diagnostic_records == 0:
            failures.append("missing C107b playhead widget diagnostic coalescing evidence")
        if (
            c107b_deferred_selected_subtitle_change_count == 0
            and c107b_playback_active_sync_deferred_count == 0
            and c107b_selected_subtitle_publish_count == 0
            and not c107b_selection_sync_policy_counts
        ):
            failures.append("missing C107b selected-subtitle sync evidence")
        if c107b_playhead_widget_rate is None:
            failures.append("missing C107b playhead widget rate evidence")
        if c107b_active_subtitle_sync_rate is None:
            failures.append("missing C107b active subtitle sync rate evidence")
    if (
        args.max_c107b_playhead_widget_rate is not None
        and c107b_playhead_widget_rate is None
    ):
        failures.append("missing C107b playhead widget rate evidence for threshold")
    if (
        args.require_playhead_widget_width_contract
        and not playhead_widget_width_contract_counts
    ):
        failures.append("missing playhead widget width contract evidence")
    if args.require_playhead_widget_position_source_contract:
        if playhead_widget_position_source_counts["base_visible_playhead"] == 0:
            failures.append("missing playhead widget visible-position source evidence")
        unexpected_position_sources = {
            key: value
            for key, value in playhead_widget_position_source_counts.items()
            if key != "base_visible_playhead"
        }
        if unexpected_position_sources:
            failures.append(
                "unexpected playhead widget position source "
                f"counts={unexpected_position_sources}"
            )
    if (
        args.max_c107b_playhead_widget_rate is not None
        and c107b_playhead_widget_rate is not None
        and c107b_playhead_widget_rate > args.max_c107b_playhead_widget_rate
    ):
        failures.append(
            "C107b playhead widget placement rate too high "
            f"value={c107b_playhead_widget_rate} "
            f"max={args.max_c107b_playhead_widget_rate}"
        )
    if (
        args.max_c107b_active_subtitle_sync_rate is not None
        and c107b_active_subtitle_sync_rate is None
    ):
        failures.append("missing C107b active subtitle sync rate evidence for threshold")
    if (
        args.max_c107b_active_subtitle_sync_rate is not None
        and c107b_active_subtitle_sync_rate is not None
        and c107b_active_subtitle_sync_rate > args.max_c107b_active_subtitle_sync_rate
    ):
        failures.append(
            "C107b active subtitle sync rate too high "
            f"value={c107b_active_subtitle_sync_rate} "
            f"max={args.max_c107b_active_subtitle_sync_rate}"
        )
    c108_boundary_count = len(c108_boundary_timestamps)
    dense_playback_active_subtitle_syncs_per_boundary = (
        round(dense_playback_active_subtitle_sync_event_count / c108_boundary_count, 3)
        if c108_boundary_count > 0
        else None
    )
    if (
        args.max_dense_playback_active_subtitle_syncs_per_boundary is not None
        and dense_playback_active_subtitle_syncs_per_boundary is None
    ):
        failures.append(
            "missing dense playback active subtitle sync per-boundary evidence"
        )
    if (
        args.max_dense_playback_active_subtitle_syncs_per_boundary is not None
        and dense_playback_active_subtitle_syncs_per_boundary is not None
        and dense_playback_active_subtitle_syncs_per_boundary
        > args.max_dense_playback_active_subtitle_syncs_per_boundary
    ):
        failures.append(
            "dense playback active subtitle sync emissions per boundary too high "
            f"value={dense_playback_active_subtitle_syncs_per_boundary} "
            f"max={args.max_dense_playback_active_subtitle_syncs_per_boundary} "
            f"count={dense_playback_active_subtitle_sync_event_count} "
            f"boundaries={c108_boundary_count}"
        )
    if args.require_c127_active_subtitle_sync_diagnostic_coalescing_evidence:
        if c127_active_subtitle_sync_diagnostic_record_count == 0:
            failures.append(
                "missing C127 active subtitle sync diagnostic coalescing evidence"
            )
        if c127_active_subtitle_sync_diagnostic_total_count == 0:
            failures.append(
                "missing C127 active subtitle sync diagnostic total count evidence"
            )
        if c127_active_subtitle_sync_diagnostic_compact_payload_count == 0:
            failures.append(
                "missing C127 active subtitle sync compact payload evidence"
            )
        if c127_active_subtitle_boundary_crossing_count == 0:
            failures.append(
                "missing C127 active subtitle boundary crossing count evidence"
            )
    if (
        args.min_c127_active_subtitle_sync_diagnostic_compact_payload_count is not None
        and c127_active_subtitle_sync_diagnostic_compact_payload_count
        < args.min_c127_active_subtitle_sync_diagnostic_compact_payload_count
    ):
        failures.append(
            "C127 active subtitle sync compact payload count too low "
            f"value={c127_active_subtitle_sync_diagnostic_compact_payload_count} "
            "min="
            f"{args.min_c127_active_subtitle_sync_diagnostic_compact_payload_count}"
        )
    if args.require_c128_playback_boundary_snapshot_evidence:
        if c128_playback_boundary_snapshot_record_count == 0:
            failures.append("missing C128 playback boundary snapshot evidence")
        for field_name in C128_PLAYBACK_BOUNDARY_SNAPSHOT_EVIDENCE_FIELDS:
            if c128_required_field_counts[field_name] == 0:
                failures.append(f"missing C128 evidence field {field_name}")
        if c128_playback_boundary_snapshot_active_record_count == 0:
            failures.append("missing C128 playback boundary snapshot active evidence")
        if (
            c128_playback_boundary_snapshot_hit_count is None
            or c128_playback_boundary_snapshot_hit_count <= 0
        ):
            failures.append("missing C128 playback boundary snapshot hit evidence")
        if (
            c128_playback_boundary_snapshot_boundary_count is None
            or c128_playback_boundary_snapshot_boundary_count <= 0
        ):
            failures.append("missing C128 playback boundary snapshot boundary evidence")
        if (
            c128_playback_boundary_snapshot_steady_reuse_count is None
            or c128_playback_boundary_snapshot_steady_reuse_count <= 0
        ):
            failures.append(
                "missing C128 playback boundary snapshot steady reuse evidence"
            )
    if args.min_c128_playback_boundary_snapshot_hit_count is not None:
        if c128_playback_boundary_snapshot_hit_count is None:
            failures.append("missing C128 playback boundary snapshot hit count")
        elif (
            c128_playback_boundary_snapshot_hit_count
            < args.min_c128_playback_boundary_snapshot_hit_count
        ):
            failures.append(
                "C128 playback boundary snapshot hit count too low "
                f"value={c128_playback_boundary_snapshot_hit_count} "
                f"min={args.min_c128_playback_boundary_snapshot_hit_count}"
            )
    if args.min_c128_playback_boundary_snapshot_hit_ratio is not None:
        if c128_playback_boundary_snapshot_hit_ratio is None:
            failures.append("missing C128 playback boundary snapshot hit ratio")
        elif (
            c128_playback_boundary_snapshot_hit_ratio
            < args.min_c128_playback_boundary_snapshot_hit_ratio
        ):
            failures.append(
                "C128 playback boundary snapshot hit ratio too low "
                f"value={c128_playback_boundary_snapshot_hit_ratio} "
                f"min={args.min_c128_playback_boundary_snapshot_hit_ratio}"
            )
    if args.min_c128_playback_boundary_snapshot_steady_reuse_count is not None:
        if c128_playback_boundary_snapshot_steady_reuse_count is None:
            failures.append(
                "missing C128 playback boundary snapshot steady reuse count"
            )
        elif (
            c128_playback_boundary_snapshot_steady_reuse_count
            < args.min_c128_playback_boundary_snapshot_steady_reuse_count
        ):
            failures.append(
                "C128 playback boundary snapshot steady reuse count too low "
                f"value={c128_playback_boundary_snapshot_steady_reuse_count} "
                f"min="
                f"{args.min_c128_playback_boundary_snapshot_steady_reuse_count}"
            )
    if args.min_c128_playback_boundary_snapshot_fast_path_ratio is not None:
        if c128_playback_boundary_snapshot_fast_path_ratio is None:
            failures.append(
                "missing C128 playback boundary snapshot fast path ratio"
            )
        elif (
            c128_playback_boundary_snapshot_fast_path_ratio
            < args.min_c128_playback_boundary_snapshot_fast_path_ratio
        ):
            failures.append(
                "C128 playback boundary snapshot fast path ratio too low "
                f"value={c128_playback_boundary_snapshot_fast_path_ratio} "
                f"min={args.min_c128_playback_boundary_snapshot_fast_path_ratio}"
            )
    if args.max_c128_playback_boundary_snapshot_miss_count is not None:
        if c128_playback_boundary_snapshot_miss_count is None:
            failures.append("missing C128 playback boundary snapshot miss count")
        elif (
            c128_playback_boundary_snapshot_miss_count
            > args.max_c128_playback_boundary_snapshot_miss_count
        ):
            failures.append(
                "C128 playback boundary snapshot miss count too high "
                f"value={c128_playback_boundary_snapshot_miss_count} "
                f"max={args.max_c128_playback_boundary_snapshot_miss_count}"
            )
    if args.min_c128_playback_boundary_snapshot_boundary_count is not None:
        if c128_playback_boundary_snapshot_boundary_count is None:
            failures.append("missing C128 playback boundary snapshot boundary count")
        elif (
            c128_playback_boundary_snapshot_boundary_count
            < args.min_c128_playback_boundary_snapshot_boundary_count
        ):
            failures.append(
                "C128 playback boundary snapshot boundary count too low "
                f"value={c128_playback_boundary_snapshot_boundary_count} "
                f"min={args.min_c128_playback_boundary_snapshot_boundary_count}"
            )
    if args.max_c128_playback_boundary_snapshot_lookup_ms is not None:
        if c128_playback_boundary_snapshot_lookup_ms_max is None:
            failures.append("missing C128 playback boundary snapshot lookup max ms")
        elif (
            c128_playback_boundary_snapshot_lookup_ms_max
            > args.max_c128_playback_boundary_snapshot_lookup_ms
        ):
            failures.append(
                "C128 playback boundary snapshot lookup max ms too high "
                f"value={c128_playback_boundary_snapshot_lookup_ms_max} "
                f"max={args.max_c128_playback_boundary_snapshot_lookup_ms}"
            )
    if args.require_c129_playback_deferral_evidence:
        if c129_playback_deferral_record_count == 0:
            failures.append("missing C129 playback deferral evidence")
        for field_name in C129_PLAYBACK_DEFERRAL_EVIDENCE_FIELDS:
            if c129_required_field_counts[field_name] == 0:
                failures.append(f"missing C129 evidence field {field_name}")
        if c129_playback_deferral_active_record_count == 0:
            failures.append("missing C129 playback deferral active evidence")
    if args.min_c129_playback_snap_candidate_refresh_deferred_count is not None:
        if c129_playback_snap_candidate_refresh_deferred_count is None:
            failures.append("missing C129 snap candidate refresh deferred count")
        elif (
            c129_playback_snap_candidate_refresh_deferred_count
            < args.min_c129_playback_snap_candidate_refresh_deferred_count
        ):
            failures.append(
                "C129 snap candidate refresh deferred count too low "
                f"value={c129_playback_snap_candidate_refresh_deferred_count} "
                f"min={args.min_c129_playback_snap_candidate_refresh_deferred_count}"
            )
    if args.min_c129_playback_cache_invalidation_deferred_count is not None:
        if c129_playback_cache_invalidation_deferred_count is None:
            failures.append("missing C129 cache invalidation deferred count")
        elif (
            c129_playback_cache_invalidation_deferred_count
            < args.min_c129_playback_cache_invalidation_deferred_count
        ):
            failures.append(
                "C129 cache invalidation deferred count too low "
                f"value={c129_playback_cache_invalidation_deferred_count} "
                f"min={args.min_c129_playback_cache_invalidation_deferred_count}"
            )
    if args.min_c129_playback_boundary_analysis_deferred_count is not None:
        if c129_playback_boundary_analysis_deferred_count is None:
            failures.append("missing C129 boundary analysis deferred count")
        elif (
            c129_playback_boundary_analysis_deferred_count
            < args.min_c129_playback_boundary_analysis_deferred_count
        ):
            failures.append(
                "C129 boundary analysis deferred count too low "
                f"value={c129_playback_boundary_analysis_deferred_count} "
                f"min={args.min_c129_playback_boundary_analysis_deferred_count}"
            )
    c108_window_ms = max(0.0, args.c108_boundary_window_ms)
    c108_active_sync_nearby_count = nearby_count(
        c108_boundary_timestamps,
        c108_active_sync_timestamps,
        c108_window_ms,
    )
    c108_playhead_widget_nearby_count = nearby_count(
        c108_boundary_timestamps,
        c108_playhead_widget_timestamps,
        c108_window_ms,
    )
    c108_render_packet_nearby_count = nearby_count(
        c108_boundary_timestamps,
        c108_render_packet_timestamps,
        c108_window_ms,
    )
    c108_cpu_nearby_values = nearby_values(
        c108_boundary_timestamps,
        c108_cpu_samples,
        c108_window_ms,
    )
    c108_cpu_nearby_count = nearby_count(
        c108_boundary_timestamps,
        [timestamp for timestamp, _ in c108_cpu_samples],
        c108_window_ms,
    )
    c108_tick_budget_nearby_count = nearby_count(
        c108_boundary_timestamps,
        c108_tick_budget_timestamps,
        c108_window_ms,
    )
    c108_publish_budget_nearby_count = nearby_count(
        c108_boundary_timestamps,
        c108_publish_budget_timestamps,
        c108_window_ms,
    )
    c108_frame_drop_evidence_nearby_count = nearby_count(
        c108_boundary_timestamps,
        c108_frame_drop_evidence_timestamps,
        c108_window_ms,
    )
    c108_tick_skip_nearby_values = nearby_values(
        c108_boundary_timestamps,
        c108_tick_skip_samples,
        c108_window_ms,
    )
    c108_display_tick_skip_nearby_values = nearby_values(
        c108_boundary_timestamps,
        c108_display_tick_skip_samples,
        c108_window_ms,
    )
    c108_swiftui_publish_nearby_values = nearby_values(
        c108_boundary_timestamps,
        c108_swiftui_publish_samples,
        c108_window_ms,
    )
    c108_playback_position_publish_nearby_values = nearby_values(
        c108_boundary_timestamps,
        c108_playback_position_publish_samples,
        c108_window_ms,
    )
    c108_dropped_video_frame_nearby_values = nearby_values(
        c108_boundary_timestamps,
        c108_dropped_video_frame_samples,
        c108_window_ms,
    )
    c108_nearby_counts = {
        "active_sync": c108_active_sync_nearby_count,
        "playhead_widget": c108_playhead_widget_nearby_count,
        "render_packet": c108_render_packet_nearby_count,
        "cpu": c108_cpu_nearby_count,
        "tick_budget": c108_tick_budget_nearby_count,
        "publish_budget": c108_publish_budget_nearby_count,
        "frame_drop_evidence": c108_frame_drop_evidence_nearby_count,
    }
    c108_missing_nearby_counts = {
        key: max(0, c108_boundary_count - count)
        for key, count in c108_nearby_counts.items()
    }
    c108_nearby_ratios = {
        key: ratio
        for key, count in c108_nearby_counts.items()
        if (ratio := nearby_ratio(count, c108_boundary_count)) is not None
    }
    c108_boundary_cpu_nearby_p95 = percentile(c108_cpu_nearby_values, 95)
    c108_boundary_tick_skip_nearby_max = (
        max(c108_tick_skip_nearby_values)
        if c108_tick_skip_nearby_values
        else None
    )
    c108_boundary_swiftui_publish_nearby_max = (
        max(c108_swiftui_publish_nearby_values)
        if c108_swiftui_publish_nearby_values
        else None
    )
    c108_boundary_playback_position_publish_nearby_max = (
        max(c108_playback_position_publish_nearby_values)
        if c108_playback_position_publish_nearby_values
        else None
    )
    c109_boundary_playback_position_publish_count_max = (
        c108_boundary_playback_position_publish_nearby_max
    )
    c109_boundary_playback_position_publish_count_p95 = percentile(
        c108_playback_position_publish_nearby_values,
        95,
    )
    c109_boundary_tick_skip_burst_max = c108_boundary_tick_skip_nearby_max
    c109_boundary_tick_skip_burst_p95 = percentile(
        c108_tick_skip_nearby_values,
        95,
    )
    c110_boundary_localized_visual_transaction_nearby_count = nearby_count(
        c108_boundary_timestamps,
        c110_localized_visual_transaction_timestamps,
        c108_window_ms,
    )
    c110_boundary_localized_visual_transaction_nearby_ratio = nearby_ratio(
        c110_boundary_localized_visual_transaction_nearby_count,
        c108_boundary_count,
    )
    c110_boundary_active_highlight_localized_update_values = nearby_values(
        c108_boundary_timestamps,
        c110_active_highlight_localized_update_count_samples,
        c108_window_ms,
    )
    c110_boundary_localized_cell_update_values = nearby_values(
        c108_boundary_timestamps,
        c110_boundary_visual_transaction_cell_update_count_samples,
        c108_window_ms,
    )
    c110_boundary_whole_surface_invalidation_values = nearby_values(
        c108_boundary_timestamps,
        c110_video_state_whole_surface_invalidation_count_samples,
        c108_window_ms,
    )
    c111_boundary_root_publish_count_values = nearby_values(
        c108_boundary_timestamps,
        c111_root_active_subtitle_publish_count_samples,
        c108_window_ms,
    )
    c111_boundary_suppressed_count_values = nearby_values(
        c108_boundary_timestamps,
        c111_root_active_subtitle_publish_suppressed_count_samples,
        c108_window_ms,
    )
    c111_boundary_bus_publish_count_values = nearby_values(
        c108_boundary_timestamps,
        c111_visual_transaction_bus_publish_count_samples,
        c108_window_ms,
    )
    c111_boundary_snap_cpu_cause_nearby_count = nearby_count(
        c108_boundary_timestamps,
        c111_snap_cpu_cause_timestamps,
        c108_window_ms,
    )
    c111_boundary_snap_cpu_cause_nearby_ratio = nearby_ratio(
        c111_boundary_snap_cpu_cause_nearby_count,
        c108_boundary_count,
    )
    c111_boundary_snap_tick_budget_ms_values = nearby_values(
        c108_boundary_timestamps,
        c111_snap_tick_budget_ms_samples,
        c108_window_ms,
    )
    c111_boundary_near_visual_transaction_count_nearby_values = nearby_values(
        c108_boundary_timestamps,
        c111_boundary_near_visual_transaction_count_samples,
        c108_window_ms,
    )
    c112_boundary_owner_selection_nearby_count = nearby_count(
        c108_boundary_timestamps,
        c112_boundary_cpu_owner_selection_timestamps,
        c108_window_ms,
    )
    c112_boundary_owner_selection_nearby_ratio = nearby_ratio(
        c112_boundary_owner_selection_nearby_count,
        c108_boundary_count,
    )
    c112_boundary_tick_skip_burst_nearby_values = nearby_values(
        c108_boundary_timestamps,
        c112_boundary_tick_skip_burst_count_samples,
        c108_window_ms,
    )
    c112_boundary_overlay_fanout_nearby_values = nearby_values(
        c108_boundary_timestamps,
        c112_overlay_fanout_count_samples,
        c108_window_ms,
    )
    c112_boundary_visible_density_nearby_values = nearby_values(
        c108_boundary_timestamps,
        c112_visible_density_count_samples,
        c108_window_ms,
    )
    c113_boundary_primitive_pressure_nearby_count = nearby_count(
        c108_boundary_timestamps,
        c113_visible_density_primitive_pressure_timestamps,
        c108_window_ms,
    )
    c113_boundary_primitive_pressure_nearby_ratio = nearby_ratio(
        c113_boundary_primitive_pressure_nearby_count,
        c108_boundary_count,
    )
    c113_boundary_visible_density_nearby_values = nearby_values(
        c108_boundary_timestamps,
        c113_visible_density_count_samples,
        c108_window_ms,
    )
    c113_boundary_static_primitive_nearby_values = nearby_values(
        c108_boundary_timestamps,
        c113_static_primitive_count_samples,
        c108_window_ms,
    )
    c113_boundary_dynamic_primitive_nearby_values = nearby_values(
        c108_boundary_timestamps,
        c113_dynamic_primitive_count_samples,
        c108_window_ms,
    )
    c113_boundary_primitive_pressure_score_nearby_values = nearby_values(
        c108_boundary_timestamps,
        c113_primitive_pressure_score_samples,
        c108_window_ms,
    )
    c113_boundary_primitive_pressure_violation_nearby_values = nearby_values(
        c108_boundary_timestamps,
        c113_primitive_pressure_violation_count_samples,
        c108_window_ms,
    )
    c114_boundary_primitive_reducer_nearby_count = nearby_count(
        c108_boundary_timestamps,
        c114_dense_subtitle_track_primitive_reducer_timestamps,
        c108_window_ms,
    )
    c114_boundary_primitive_reducer_nearby_ratio = nearby_ratio(
        c114_boundary_primitive_reducer_nearby_count,
        c108_boundary_count,
    )
    c114_boundary_interactive_primitive_reduction_nearby_values = nearby_values(
        c108_boundary_timestamps,
        c114_interactive_primitive_reduction_count_samples,
        c108_window_ms,
    )
    c114_boundary_chrome_primitive_reduction_nearby_values = nearby_values(
        c108_boundary_timestamps,
        c114_chrome_primitive_reduction_count_samples,
        c108_window_ms,
    )
    c114_boundary_reduced_static_primitive_nearby_values = nearby_values(
        c108_boundary_timestamps,
        c114_reduced_static_primitive_count_samples,
        c108_window_ms,
    )
    c114_boundary_static_primitive_pressure_reduction_nearby_values = nearby_values(
        c108_boundary_timestamps,
        c114_static_primitive_pressure_reduction_count_samples,
        c108_window_ms,
    )
    c114_boundary_reduced_static_primitive_pressure_score_nearby_values = nearby_values(
        c108_boundary_timestamps,
        c114_reduced_static_primitive_pressure_score_samples,
        c108_window_ms,
    )
    c114_boundary_primitive_reducer_violation_nearby_values = nearby_values(
        c108_boundary_timestamps,
        c114_primitive_reducer_violation_count_samples,
        c108_window_ms,
    )
    c110_boundary_active_highlight_localized_update_count_max = (
        max(c110_boundary_active_highlight_localized_update_values)
        if c110_boundary_active_highlight_localized_update_values
        else None
    )
    c110_boundary_localized_cell_update_count_max = (
        max(c110_boundary_localized_cell_update_values)
        if c110_boundary_localized_cell_update_values
        else None
    )
    c110_boundary_whole_surface_invalidation_count_max = (
        max(c110_boundary_whole_surface_invalidation_values)
        if c110_boundary_whole_surface_invalidation_values
        else None
    )
    c111_boundary_root_active_subtitle_publish_count_max = (
        max(c111_boundary_root_publish_count_values)
        if c111_boundary_root_publish_count_values
        else None
    )
    c111_boundary_root_active_subtitle_publish_suppressed_count_max = (
        max(c111_boundary_suppressed_count_values)
        if c111_boundary_suppressed_count_values
        else None
    )
    c111_boundary_visual_transaction_bus_publish_count_max = (
        max(c111_boundary_bus_publish_count_values)
        if c111_boundary_bus_publish_count_values
        else None
    )
    c111_boundary_snap_tick_budget_ms_max = (
        max(c111_boundary_snap_tick_budget_ms_values)
        if c111_boundary_snap_tick_budget_ms_values
        else None
    )
    c111_boundary_near_visual_transaction_count_max = (
        max(c111_boundary_near_visual_transaction_count_nearby_values)
        if c111_boundary_near_visual_transaction_count_nearby_values
        else None
    )
    c112_boundary_tick_skip_burst_nearby_max = (
        max(c112_boundary_tick_skip_burst_nearby_values)
        if c112_boundary_tick_skip_burst_nearby_values
        else None
    )
    c112_boundary_overlay_fanout_nearby_max = (
        max(c112_boundary_overlay_fanout_nearby_values)
        if c112_boundary_overlay_fanout_nearby_values
        else None
    )
    c112_boundary_visible_density_nearby_max = (
        max(c112_boundary_visible_density_nearby_values)
        if c112_boundary_visible_density_nearby_values
        else None
    )
    c113_boundary_visible_density_nearby_max = (
        max(c113_boundary_visible_density_nearby_values)
        if c113_boundary_visible_density_nearby_values
        else None
    )
    c113_boundary_static_primitive_nearby_max = (
        max(c113_boundary_static_primitive_nearby_values)
        if c113_boundary_static_primitive_nearby_values
        else None
    )
    c113_boundary_dynamic_primitive_nearby_max = (
        max(c113_boundary_dynamic_primitive_nearby_values)
        if c113_boundary_dynamic_primitive_nearby_values
        else None
    )
    c113_boundary_primitive_pressure_score_nearby_max = (
        max(c113_boundary_primitive_pressure_score_nearby_values)
        if c113_boundary_primitive_pressure_score_nearby_values
        else None
    )
    c113_boundary_primitive_pressure_violation_nearby_max = (
        max(c113_boundary_primitive_pressure_violation_nearby_values)
        if c113_boundary_primitive_pressure_violation_nearby_values
        else None
    )
    c114_boundary_interactive_primitive_reduction_nearby_max = (
        max(c114_boundary_interactive_primitive_reduction_nearby_values)
        if c114_boundary_interactive_primitive_reduction_nearby_values
        else None
    )
    c114_boundary_chrome_primitive_reduction_nearby_max = (
        max(c114_boundary_chrome_primitive_reduction_nearby_values)
        if c114_boundary_chrome_primitive_reduction_nearby_values
        else None
    )
    c114_boundary_reduced_static_primitive_nearby_max = (
        max(c114_boundary_reduced_static_primitive_nearby_values)
        if c114_boundary_reduced_static_primitive_nearby_values
        else None
    )
    c114_boundary_static_primitive_pressure_reduction_nearby_max = (
        max(c114_boundary_static_primitive_pressure_reduction_nearby_values)
        if c114_boundary_static_primitive_pressure_reduction_nearby_values
        else None
    )
    c114_boundary_reduced_static_primitive_pressure_score_nearby_max = (
        max(c114_boundary_reduced_static_primitive_pressure_score_nearby_values)
        if c114_boundary_reduced_static_primitive_pressure_score_nearby_values
        else None
    )
    c114_boundary_primitive_reducer_violation_nearby_max = (
        max(c114_boundary_primitive_reducer_violation_nearby_values)
        if c114_boundary_primitive_reducer_violation_nearby_values
        else None
    )
    c112_expected_tick_skip_ratio_max = (
        max(c112_expected_tick_skip_ratio_values)
        if c112_expected_tick_skip_ratio_values
        else None
    )
    c112_observed_tick_skip_ratio_max = (
        max(c112_observed_tick_skip_ratio_values)
        if c112_observed_tick_skip_ratio_values
        else None
    )
    c112_tick_skip_burst_expected_by_pixel_threshold = (
        c112_display_tick_skip_expected_count > 0
        and c112_display_tick_skip_unexpected_count == 0
        and c112_expected_tick_skip_ratio_max is not None
        and c112_observed_tick_skip_ratio_max is not None
        and c112_observed_tick_skip_ratio_max <= c112_expected_tick_skip_ratio_max + 0.08
    )
    boundary_stress_tick_skip_burst_max = (
        c112_boundary_tick_skip_burst_nearby_max
        if c112_boundary_tick_skip_burst_nearby_max is not None
        else c109_boundary_tick_skip_burst_max
    )
    boundary_stress_playback_position_publish_count_max = (
        c109_boundary_playback_position_publish_count_max
        if c109_boundary_playback_position_publish_count_max is not None
        else c108_boundary_playback_position_publish_nearby_max
    )
    boundary_stress_cpu_p95 = c108_boundary_cpu_nearby_p95
    boundary_stress_threshold_requested = (
        args.max_boundary_stress_tick_skip_burst is not None
        or args.max_boundary_stress_playback_position_publish_count is not None
        or args.max_boundary_stress_cpu_p95 is not None
    )
    boundary_stress_gate_requested = (
        args.require_boundary_stress_gate or boundary_stress_threshold_requested
    )
    if (
        args.require_c108_boundary_transaction_evidence
        or args.require_c109_boundary_reducer_evidence
        or args.require_c110_localized_boundary_visual_transaction_evidence
        or args.require_c111_root_active_subtitle_suppression_evidence
        or args.require_c112_boundary_cpu_owner_selection_evidence
        or args.require_c113_visible_density_primitive_pressure_evidence
        or args.require_c114_dense_subtitle_track_primitive_reducer_evidence
    ):
        if c108_boundary_count == 0:
            failures.append("missing C108 boundary crossing timestamp evidence")
        if c108_boundary_count > 0 and c108_boundary_identity_record_count == 0:
            failures.append("missing C108 boundary transaction identity evidence")
        for key, count in c108_nearby_counts.items():
            if c108_boundary_count > 0 and count == 0:
                failures.append(f"missing C108 boundary-adjacent {key} evidence")
        if c108_boundary_count > 0:
            low_coverage = {
                key: ratio
                for key, ratio in c108_nearby_ratios.items()
                if key != "playhead_widget"
                and ratio < args.min_c108_boundary_correlation_ratio
            }
            if low_coverage:
                failures.append(
                    "C108 boundary correlation coverage too low "
                    f"min={args.min_c108_boundary_correlation_ratio} "
                    f"ratios={low_coverage}"
                )
    if args.require_c109_boundary_reducer_evidence:
        if c109_playback_position_coalescing_active_records == 0:
            failures.append("missing C109 playback position coalescing active evidence")
        if c109_playback_position_publish_coalesced_count == 0:
            failures.append("missing C109 playback position coalesced count evidence")
        if c108_boundary_count > 0 and c109_boundary_position_publish_coalesced_count == 0:
            failures.append("missing C109 boundary position coalesced count evidence")
        if c109_boundary_playback_position_publish_count_max is None:
            failures.append("missing C109 boundary reducer playback_position_publish_count evidence")
        if c109_boundary_tick_skip_burst_max is None:
            failures.append("missing C109 boundary reducer tick-skip evidence")
    if args.require_c110_localized_boundary_visual_transaction_evidence:
        if c110_localized_visual_transaction_record_count == 0:
            failures.append("missing C110 localized boundary visual transaction evidence")
        for field_name in C110_LOCALIZED_BOUNDARY_VISUAL_TRANSACTION_EVIDENCE_FIELDS:
            if c110_required_field_counts[field_name] == 0:
                failures.append(f"missing C110 evidence field {field_name}")
        if (
            c110_required_field_counts[
                "is_c110_localized_boundary_visual_transaction_active"
            ]
            > 0
            and c110_localized_visual_transaction_active_count == 0
        ):
            failures.append("C110 localized boundary visual transaction never active")
        if (
            c110_active_highlight_localized_update_count_values
            and max(c110_active_highlight_localized_update_count_values) <= 0
        ):
            failures.append("missing C110 active-highlight localized update evidence")
        if c110_previous_next_cell_identity_record_count == 0:
            failures.append("missing C110 previous/next active-highlight cell identity evidence")
        if c108_boundary_count > 0 and c110_boundary_localized_visual_transaction_nearby_count == 0:
            failures.append("missing C110 boundary-adjacent localized visual transaction evidence")
        if (
            c108_boundary_count > 0
            and c110_boundary_localized_visual_transaction_nearby_ratio is not None
            and c110_boundary_localized_visual_transaction_nearby_ratio
            < args.min_c110_boundary_localized_transaction_ratio
        ):
            failures.append(
                "C110 boundary localized visual transaction coverage too low "
                f"min={args.min_c110_boundary_localized_transaction_ratio} "
                f"ratio={c110_boundary_localized_visual_transaction_nearby_ratio}"
            )
    if args.require_c111_root_active_subtitle_suppression_evidence:
        if c111_root_active_subtitle_suppression_record_count == 0:
            failures.append("missing C111 root active-subtitle suppression evidence")
        for field_name in C111_ROOT_ACTIVE_SUBTITLE_SUPPRESSION_EVIDENCE_FIELDS:
            if c111_required_field_counts[field_name] == 0:
                failures.append(f"missing C111 evidence field {field_name}")
        if c111_root_active_subtitle_suppression_active_count == 0:
            failures.append("C111 active-subtitle root publish suppression never active")
        if not c111_root_active_subtitle_publish_suppressed_count_values:
            failures.append("missing C111 suppressed root publish count evidence")
        elif max(c111_root_active_subtitle_publish_suppressed_count_values) <= 0:
            failures.append("C111 suppressed root publish count never increments")
        if not c111_visual_transaction_bus_publish_count_values:
            failures.append("missing C111 visual transaction bus publish evidence")
        elif max(c111_visual_transaction_bus_publish_count_values) <= 0:
            failures.append("C111 visual transaction bus publish count never increments")
        if not c111_snap_tick_budget_ms_values:
            failures.append("missing C111 snap-on/off tick budget evidence")
        if not c111_boundary_near_visual_transaction_count_values:
            failures.append("missing C111 boundary-near visual transaction count evidence")
        if c108_boundary_count > 0 and c111_boundary_root_active_subtitle_publish_count_max is None:
            failures.append("missing C111 boundary root active-subtitle publish evidence")
        if c108_boundary_count > 0 and c111_boundary_snap_cpu_cause_nearby_count == 0:
            failures.append("missing C111 boundary-near snap CPU cause evidence")
        if (
            c108_boundary_count > 0
            and c111_boundary_snap_cpu_cause_nearby_ratio is not None
            and c111_boundary_snap_cpu_cause_nearby_ratio
            < args.min_c111_boundary_near_visual_transaction_ratio
        ):
            failures.append(
                "C111 boundary-near visual transaction coverage too low "
                f"min={args.min_c111_boundary_near_visual_transaction_ratio} "
                f"ratio={c111_boundary_snap_cpu_cause_nearby_ratio}"
            )
    if args.require_c112_boundary_cpu_owner_selection_evidence:
        if c112_boundary_cpu_owner_selection_record_count == 0:
            failures.append("missing C112 boundary CPU owner selection evidence")
        for field_name in C112_BOUNDARY_CPU_OWNER_SELECTION_EVIDENCE_FIELDS:
            if c112_required_field_counts[field_name] == 0:
                failures.append(f"missing C112 evidence field {field_name}")
        if c112_boundary_cpu_owner_selection_active_count == 0:
            failures.append("C112 boundary CPU owner selection never active")
        if not c112_boundary_cpu_owner_candidate_counts:
            failures.append("missing C112 boundary CPU owner candidate evidence")
        if c112_boundary_cpu_owner_unknown_candidate_counts:
            failures.append(
                "C112 boundary CPU owner candidate unknown "
                f"values={dict(c112_boundary_cpu_owner_unknown_candidate_counts)}"
            )
        if c108_boundary_count > 0 and c112_boundary_owner_selection_nearby_count == 0:
            failures.append("missing C112 boundary-adjacent owner selection evidence")
        if (
            c108_boundary_count > 0
            and c112_boundary_owner_selection_nearby_ratio is not None
            and c112_boundary_owner_selection_nearby_ratio
            < args.min_c112_boundary_owner_selection_ratio
        ):
            failures.append(
                "C112 boundary owner selection coverage too low "
                f"min={args.min_c112_boundary_owner_selection_ratio} "
                f"ratio={c112_boundary_owner_selection_nearby_ratio}"
            )
    if args.require_c113_visible_density_primitive_pressure_evidence:
        if c113_visible_density_primitive_pressure_record_count == 0:
            failures.append(
                "missing C113 visible-density primitive-pressure evidence"
            )
        for field_name in C113_VISIBLE_DENSITY_PRIMITIVE_PRESSURE_EVIDENCE_FIELDS:
            if c113_required_field_counts[field_name] == 0:
                failures.append(f"missing C113 evidence field {field_name}")
        if c113_visible_density_primitive_pressure_active_count == 0:
            failures.append("C113 visible-density primitive-pressure evidence never active")
        if not c113_owner_candidate_counts:
            failures.append("missing C113 primitive-pressure owner candidate evidence")
        if c113_unknown_owner_candidate_counts:
            failures.append(
                "C113 primitive-pressure owner candidate unknown "
                f"values={dict(c113_unknown_owner_candidate_counts)}"
            )
        if (
            c108_boundary_count > 0
            and c113_boundary_primitive_pressure_nearby_count == 0
        ):
            failures.append("missing C113 boundary-adjacent primitive-pressure evidence")
        if (
            c108_boundary_count > 0
            and c113_boundary_primitive_pressure_nearby_ratio is not None
            and c113_boundary_primitive_pressure_nearby_ratio
            < args.min_c113_boundary_primitive_pressure_ratio
        ):
            failures.append(
                "C113 boundary primitive-pressure coverage too low "
                f"min={args.min_c113_boundary_primitive_pressure_ratio} "
                f"ratio={c113_boundary_primitive_pressure_nearby_ratio}"
            )
        if (
            c113_primitive_pressure_violation_count_values
            and max(c113_primitive_pressure_violation_count_values) > 0
        ):
            failures.append(
                "C113 primitive-pressure violation count nonzero "
                f"value={max(c113_primitive_pressure_violation_count_values)}"
            )
    if args.require_c114_dense_subtitle_track_primitive_reducer_evidence:
        if c114_dense_subtitle_track_primitive_reducer_record_count == 0:
            failures.append(
                "missing C114 dense subtitle track primitive reducer evidence"
            )
        for field_name in C114_DENSE_SUBTITLE_TRACK_PRIMITIVE_REDUCER_EVIDENCE_FIELDS:
            if c114_required_field_counts[field_name] == 0:
                failures.append(f"missing C114 evidence field {field_name}")
        if c114_dense_subtitle_track_primitive_reducer_active_count == 0:
            failures.append("C114 dense subtitle track primitive reducer never active")
        if not c114_owner_candidate_counts:
            failures.append("missing C114 primitive reducer owner candidate evidence")
        if c114_unknown_owner_candidate_counts:
            failures.append(
                "C114 primitive reducer owner candidate unknown "
                f"values={dict(c114_unknown_owner_candidate_counts)}"
            )
        if not c114_interactive_primitive_reduction_count_values:
            failures.append("missing C114 interactive primitive reduction evidence")
        elif max(c114_interactive_primitive_reduction_count_values) <= 0:
            failures.append("C114 interactive primitive reduction count never increments")
        if not c114_chrome_primitive_reduction_count_values:
            failures.append("missing C114 chrome primitive reduction evidence")
        elif max(c114_chrome_primitive_reduction_count_values) <= 0:
            failures.append("C114 chrome primitive reduction count never increments")
        if not c114_static_primitive_pressure_reduction_count_values:
            failures.append("missing C114 static primitive pressure reduction evidence")
        elif max(c114_static_primitive_pressure_reduction_count_values) <= 0:
            failures.append(
                "C114 static primitive pressure reduction count never increments"
            )
        if not c114_hit_test_only_primitive_count_values:
            failures.append("missing C114 hit-test-only primitive evidence")
        elif max(c114_hit_test_only_primitive_count_values) <= 0:
            failures.append("C114 hit-test-only primitive count never increments")
        if not c114_input_hit_test_primitive_count_values:
            failures.append("missing C114 input hit-test primitive evidence")
        if (
            c114_input_hit_test_preservation_violation_count_values
            and max(c114_input_hit_test_preservation_violation_count_values) > 0
        ):
            failures.append(
                "C114 input hit-test preservation violation count nonzero "
                f"value={max(c114_input_hit_test_preservation_violation_count_values)}"
            )
        if (
            c108_boundary_count > 0
            and c114_boundary_primitive_reducer_nearby_count == 0
        ):
            failures.append("missing C114 boundary-adjacent primitive reducer evidence")
        if (
            c108_boundary_count > 0
            and c114_boundary_primitive_reducer_nearby_ratio is not None
            and c114_boundary_primitive_reducer_nearby_ratio
            < args.min_c114_boundary_primitive_reducer_ratio
        ):
            failures.append(
                "C114 boundary primitive reducer coverage too low "
                f"min={args.min_c114_boundary_primitive_reducer_ratio} "
                f"ratio={c114_boundary_primitive_reducer_nearby_ratio}"
            )
        if (
            c114_primitive_reducer_violation_count_values
            and max(c114_primitive_reducer_violation_count_values) > 0
        ):
            failures.append(
                "C114 primitive reducer violation count nonzero "
                f"value={max(c114_primitive_reducer_violation_count_values)}"
            )
    if (
        args.max_c108_boundary_tick_skip_count is not None
        and c108_boundary_tick_skip_nearby_max is None
    ):
        failures.append("missing C108 boundary tick-skip evidence for threshold")
    if (
        args.max_c108_boundary_tick_skip_count is not None
        and c108_boundary_tick_skip_nearby_max is not None
        and c108_boundary_tick_skip_nearby_max > args.max_c108_boundary_tick_skip_count
    ):
        failures.append(
            "C108 boundary tick skips too high "
            f"value={c108_boundary_tick_skip_nearby_max} "
            f"max={args.max_c108_boundary_tick_skip_count}"
        )
    if (
        args.max_c108_boundary_swiftui_publish_events is not None
        and c108_boundary_swiftui_publish_nearby_max is None
    ):
        failures.append("missing C108 boundary SwiftUI publish evidence for threshold")
    if (
        args.max_c108_boundary_swiftui_publish_events is not None
        and c108_boundary_swiftui_publish_nearby_max is not None
        and c108_boundary_swiftui_publish_nearby_max > args.max_c108_boundary_swiftui_publish_events
    ):
        failures.append(
            "C108 boundary SwiftUI publish events too high "
            f"value={c108_boundary_swiftui_publish_nearby_max} "
            f"max={args.max_c108_boundary_swiftui_publish_events}"
        )
    if (
        args.max_c108_boundary_playback_position_publishes is not None
        and c108_boundary_playback_position_publish_nearby_max is None
    ):
        failures.append("missing C108 boundary playback position publish evidence for threshold")
    if (
        args.max_c108_boundary_playback_position_publishes is not None
        and c108_boundary_playback_position_publish_nearby_max is not None
        and c108_boundary_playback_position_publish_nearby_max > args.max_c108_boundary_playback_position_publishes
    ):
        failures.append(
            "C108 boundary playback position publishes too high "
            f"value={c108_boundary_playback_position_publish_nearby_max} "
            f"max={args.max_c108_boundary_playback_position_publishes}"
        )
    if (
        args.max_c108_boundary_cpu_p95 is not None
        and c108_boundary_cpu_nearby_p95 is None
    ):
        failures.append("missing C108 boundary CPU evidence for threshold")
    if (
        args.max_c108_boundary_cpu_p95 is not None
        and c108_boundary_cpu_nearby_p95 is not None
        and c108_boundary_cpu_nearby_p95 > args.max_c108_boundary_cpu_p95
    ):
        failures.append(
            "C108 boundary CPU p95 too high "
            f"value={c108_boundary_cpu_nearby_p95} "
            f"max={args.max_c108_boundary_cpu_p95}"
        )
    if (
        args.max_c109_boundary_playback_position_publish_count is not None
        and c109_boundary_playback_position_publish_count_max is None
    ):
        failures.append(
            "missing C109 boundary reducer playback_position_publish_count "
            "evidence for threshold"
        )
    if (
        args.max_c109_boundary_playback_position_publish_count is not None
        and c109_boundary_playback_position_publish_count_max is not None
        and c109_boundary_playback_position_publish_count_max
        > args.max_c109_boundary_playback_position_publish_count
    ):
        failures.append(
            "C109 boundary reducer playback_position_publish_count burst too high "
            f"value={c109_boundary_playback_position_publish_count_max} "
            f"max={args.max_c109_boundary_playback_position_publish_count}"
        )
    if (
        args.max_c109_boundary_tick_skip_burst is not None
        and c109_boundary_tick_skip_burst_max is None
    ):
        failures.append(
            "missing C109 boundary reducer tick-skip evidence for threshold"
        )
    if (
        args.max_c109_boundary_tick_skip_burst is not None
        and c109_boundary_tick_skip_burst_max is not None
        and c109_boundary_tick_skip_burst_max > args.max_c109_boundary_tick_skip_burst
        and not c112_tick_skip_burst_expected_by_pixel_threshold
    ):
        failures.append(
            "C109 boundary reducer tick-skip burst too high "
            f"value={c109_boundary_tick_skip_burst_max} "
            f"max={args.max_c109_boundary_tick_skip_burst}"
        )
    if (
        args.max_c110_boundary_whole_surface_invalidation_count is not None
        and c110_boundary_whole_surface_invalidation_count_max is None
    ):
        failures.append(
            "missing C110 boundary whole-surface videoState invalidation "
            "evidence for threshold"
        )
    if (
        args.max_c110_boundary_whole_surface_invalidation_count is not None
        and c110_boundary_whole_surface_invalidation_count_max is not None
        and c110_boundary_whole_surface_invalidation_count_max
        > args.max_c110_boundary_whole_surface_invalidation_count
    ):
        failures.append(
            "C110 boundary whole-surface videoState invalidation count too high "
            f"value={c110_boundary_whole_surface_invalidation_count_max} "
            f"max={args.max_c110_boundary_whole_surface_invalidation_count}"
        )
    if (
        args.max_c110_boundary_localized_cell_update_count is not None
        and c110_boundary_localized_cell_update_count_max is None
    ):
        failures.append(
            "missing C110 boundary localized cell update evidence for threshold"
        )
    if (
        args.max_c110_boundary_localized_cell_update_count is not None
        and c110_boundary_localized_cell_update_count_max is not None
        and c110_boundary_localized_cell_update_count_max
        > args.max_c110_boundary_localized_cell_update_count
    ):
        failures.append(
            "C110 boundary localized cell update count too high "
            f"value={c110_boundary_localized_cell_update_count_max} "
            f"max={args.max_c110_boundary_localized_cell_update_count}"
        )
    if (
        args.max_c111_boundary_root_active_subtitle_publish_count is not None
        and c111_boundary_root_active_subtitle_publish_count_max is None
    ):
        failures.append(
            "missing C111 boundary root active-subtitle publish evidence for threshold"
        )
    if (
        args.max_c111_boundary_root_active_subtitle_publish_count is not None
        and c111_boundary_root_active_subtitle_publish_count_max is not None
        and c111_boundary_root_active_subtitle_publish_count_max
        > args.max_c111_boundary_root_active_subtitle_publish_count
    ):
        failures.append(
            "C111 boundary root active-subtitle publish count too high "
            f"value={c111_boundary_root_active_subtitle_publish_count_max} "
            f"max={args.max_c111_boundary_root_active_subtitle_publish_count}"
        )
    if (
        args.max_c111_localized_playback_bus_event_count is not None
        and c111_boundary_visual_transaction_bus_publish_count_max is None
    ):
        failures.append(
            "missing C111 localized playback bus event count evidence for threshold"
        )
    if (
        args.max_c111_localized_playback_bus_event_count is not None
        and c111_boundary_visual_transaction_bus_publish_count_max is not None
        and c111_boundary_visual_transaction_bus_publish_count_max
        > args.max_c111_localized_playback_bus_event_count
    ):
        failures.append(
            "C111 localized playback bus event count too high "
            f"value={c111_boundary_visual_transaction_bus_publish_count_max} "
            f"max={args.max_c111_localized_playback_bus_event_count}"
        )
    if (
        args.max_c111_snap_tick_budget_ms is not None
        and c111_boundary_snap_tick_budget_ms_max is None
    ):
        failures.append("missing C111 snap-on/off tick budget evidence for threshold")
    if (
        args.max_c111_snap_tick_budget_ms is not None
        and c111_boundary_snap_tick_budget_ms_max is not None
        and c111_boundary_snap_tick_budget_ms_max > args.max_c111_snap_tick_budget_ms
    ):
        failures.append(
            "C111 snap-on/off tick budget too high "
            f"value={c111_boundary_snap_tick_budget_ms_max} "
            f"max={args.max_c111_snap_tick_budget_ms}"
        )
    if (
        args.max_c112_boundary_tick_skip_burst is not None
        and c112_boundary_tick_skip_burst_nearby_max is None
    ):
        failures.append("missing C112 boundary tick-skip burst evidence for threshold")
    if (
        args.max_c112_boundary_tick_skip_burst is not None
        and c112_boundary_tick_skip_burst_nearby_max is not None
        and c112_boundary_tick_skip_burst_nearby_max
        > args.max_c112_boundary_tick_skip_burst
        and not c112_tick_skip_burst_expected_by_pixel_threshold
    ):
        failures.append(
            "C112 boundary tick-skip burst too high "
            f"value={c112_boundary_tick_skip_burst_nearby_max} "
            f"max={args.max_c112_boundary_tick_skip_burst}"
        )
    if (
        args.max_c112_boundary_overlay_fanout_count is not None
        and c112_boundary_overlay_fanout_nearby_max is None
    ):
        failures.append("missing C112 boundary overlay fan-out evidence for threshold")
    if (
        args.max_c112_boundary_overlay_fanout_count is not None
        and c112_boundary_overlay_fanout_nearby_max is not None
        and c112_boundary_overlay_fanout_nearby_max
        > args.max_c112_boundary_overlay_fanout_count
    ):
        failures.append(
            "C112 boundary overlay fan-out count too high "
            f"value={c112_boundary_overlay_fanout_nearby_max} "
            f"max={args.max_c112_boundary_overlay_fanout_count}"
        )
    if boundary_stress_gate_requested:
        if c108_boundary_count == 0:
            failures.append("missing boundary-stress boundary crossing evidence")
    if args.require_boundary_stress_gate:
        if boundary_stress_tick_skip_burst_max is None:
            failures.append("missing boundary-stress tick-skip burst evidence")
        if boundary_stress_playback_position_publish_count_max is None:
            failures.append(
                "missing boundary-stress playback_position_publish_count evidence"
            )
        if boundary_stress_cpu_p95 is None:
            failures.append("missing boundary-stress CPU p95 evidence")
    if (
        args.max_boundary_stress_tick_skip_burst is not None
        and boundary_stress_tick_skip_burst_max is None
        and not args.require_boundary_stress_gate
    ):
        failures.append("missing boundary-stress tick-skip burst evidence for threshold")
    if (
        args.max_boundary_stress_tick_skip_burst is not None
        and boundary_stress_tick_skip_burst_max is not None
        and boundary_stress_tick_skip_burst_max
        > args.max_boundary_stress_tick_skip_burst
    ):
        failures.append(
            "boundary-stress tick-skip burst too high "
            f"value={boundary_stress_tick_skip_burst_max} "
            f"max={args.max_boundary_stress_tick_skip_burst}"
        )
    if (
        args.max_boundary_stress_playback_position_publish_count is not None
        and boundary_stress_playback_position_publish_count_max is None
        and not args.require_boundary_stress_gate
    ):
        failures.append(
            "missing boundary-stress playback_position_publish_count "
            "evidence for threshold"
        )
    if (
        args.max_boundary_stress_playback_position_publish_count is not None
        and boundary_stress_playback_position_publish_count_max is not None
        and boundary_stress_playback_position_publish_count_max
        > args.max_boundary_stress_playback_position_publish_count
    ):
        failures.append(
            "boundary-stress playback_position_publish_count burst too high "
            f"value={boundary_stress_playback_position_publish_count_max} "
            f"max={args.max_boundary_stress_playback_position_publish_count}"
        )
    if (
        args.max_boundary_stress_cpu_p95 is not None
        and boundary_stress_cpu_p95 is None
        and not args.require_boundary_stress_gate
    ):
        failures.append("missing boundary-stress CPU p95 evidence for threshold")
    if (
        args.max_boundary_stress_cpu_p95 is not None
        and boundary_stress_cpu_p95 is not None
        and boundary_stress_cpu_p95 > args.max_boundary_stress_cpu_p95
    ):
        failures.append(
            "boundary-stress CPU p95 too high "
            f"value={boundary_stress_cpu_p95} "
            f"max={args.max_boundary_stress_cpu_p95}"
        )
    if (
        args.max_c112_boundary_visible_density_count is not None
        and c112_boundary_visible_density_nearby_max is None
    ):
        failures.append("missing C112 boundary visible-density evidence for threshold")
    if (
        args.max_c112_boundary_visible_density_count is not None
        and c112_boundary_visible_density_nearby_max is not None
        and c112_boundary_visible_density_nearby_max
        > args.max_c112_boundary_visible_density_count
    ):
        failures.append(
            "C112 boundary visible-density count too high "
            f"value={c112_boundary_visible_density_nearby_max} "
            f"max={args.max_c112_boundary_visible_density_count}"
        )
    if (
        args.max_c113_boundary_visible_density_count is not None
        and c113_boundary_visible_density_nearby_max is None
    ):
        failures.append("missing C113 boundary visible-density evidence for threshold")
    if (
        args.max_c113_boundary_visible_density_count is not None
        and c113_boundary_visible_density_nearby_max is not None
        and c113_boundary_visible_density_nearby_max
        > args.max_c113_boundary_visible_density_count
    ):
        failures.append(
            "C113 boundary visible-density count too high "
            f"value={c113_boundary_visible_density_nearby_max} "
            f"max={args.max_c113_boundary_visible_density_count}"
        )
    if (
        args.max_c113_boundary_static_primitive_count is not None
        and c113_boundary_static_primitive_nearby_max is None
    ):
        failures.append("missing C113 boundary static primitive evidence for threshold")
    if (
        args.max_c113_boundary_static_primitive_count is not None
        and c113_boundary_static_primitive_nearby_max is not None
        and c113_boundary_static_primitive_nearby_max
        > args.max_c113_boundary_static_primitive_count
    ):
        failures.append(
            "C113 boundary static primitive count too high "
            f"value={c113_boundary_static_primitive_nearby_max} "
            f"max={args.max_c113_boundary_static_primitive_count}"
        )
    if (
        args.max_c113_boundary_primitive_pressure_score is not None
        and c113_boundary_primitive_pressure_score_nearby_max is None
    ):
        failures.append(
            "missing C113 boundary primitive-pressure score evidence for threshold"
        )
    if (
        args.max_c113_boundary_primitive_pressure_score is not None
        and c113_boundary_primitive_pressure_score_nearby_max is not None
        and c113_boundary_primitive_pressure_score_nearby_max
        > args.max_c113_boundary_primitive_pressure_score
    ):
        failures.append(
            "C113 boundary primitive-pressure score too high "
            f"value={c113_boundary_primitive_pressure_score_nearby_max} "
            f"max={args.max_c113_boundary_primitive_pressure_score}"
        )
    if (
        args.max_c113_boundary_primitive_pressure_violation_count is not None
        and c113_boundary_primitive_pressure_violation_nearby_max is None
    ):
        failures.append(
            "missing C113 boundary primitive-pressure violation evidence for threshold"
        )
    if (
        args.max_c113_boundary_primitive_pressure_violation_count is not None
        and c113_boundary_primitive_pressure_violation_nearby_max is not None
        and c113_boundary_primitive_pressure_violation_nearby_max
        > args.max_c113_boundary_primitive_pressure_violation_count
    ):
        failures.append(
            "C113 boundary primitive-pressure violation count too high "
            f"value={c113_boundary_primitive_pressure_violation_nearby_max} "
            f"max={args.max_c113_boundary_primitive_pressure_violation_count}"
        )
    if (
        args.max_c114_boundary_reduced_static_primitive_count is not None
        and c114_boundary_reduced_static_primitive_nearby_max is None
    ):
        failures.append(
            "missing C114 boundary reduced static primitive evidence for threshold"
        )
    if (
        args.max_c114_boundary_reduced_static_primitive_count is not None
        and c114_boundary_reduced_static_primitive_nearby_max is not None
        and c114_boundary_reduced_static_primitive_nearby_max
        > args.max_c114_boundary_reduced_static_primitive_count
    ):
        failures.append(
            "C114 boundary reduced static primitive count too high "
            f"value={c114_boundary_reduced_static_primitive_nearby_max} "
            f"max={args.max_c114_boundary_reduced_static_primitive_count}"
        )
    if (
        args.max_c114_boundary_reduced_static_primitive_pressure_score is not None
        and c114_boundary_reduced_static_primitive_pressure_score_nearby_max is None
    ):
        failures.append(
            "missing C114 boundary reduced static primitive pressure score "
            "evidence for threshold"
        )
    if (
        args.max_c114_boundary_reduced_static_primitive_pressure_score is not None
        and c114_boundary_reduced_static_primitive_pressure_score_nearby_max is not None
        and c114_boundary_reduced_static_primitive_pressure_score_nearby_max
        > args.max_c114_boundary_reduced_static_primitive_pressure_score
    ):
        failures.append(
            "C114 boundary reduced static primitive pressure score too high "
            f"value={c114_boundary_reduced_static_primitive_pressure_score_nearby_max} "
            f"max={args.max_c114_boundary_reduced_static_primitive_pressure_score}"
        )
    if (
        args.max_c114_boundary_primitive_reducer_violation_count is not None
        and c114_boundary_primitive_reducer_violation_nearby_max is None
    ):
        failures.append(
            "missing C114 boundary primitive reducer violation evidence for threshold"
        )
    if (
        args.max_c114_boundary_primitive_reducer_violation_count is not None
        and c114_boundary_primitive_reducer_violation_nearby_max is not None
        and c114_boundary_primitive_reducer_violation_nearby_max
        > args.max_c114_boundary_primitive_reducer_violation_count
    ):
        failures.append(
            "C114 boundary primitive reducer violation count too high "
            f"value={c114_boundary_primitive_reducer_violation_nearby_max} "
            f"max={args.max_c114_boundary_primitive_reducer_violation_count}"
        )
    if playhead_time_widget_out_of_bounds_count > 0:
        failures.append(
            "playhead_time_widget_out_of_bounds "
            f"count={playhead_time_widget_out_of_bounds_count}"
        )
    if playhead_time_widget_unexpected_right_side_count > 0:
        failures.append(
            "playhead_time_widget_unexpected_right_side "
            f"count={playhead_time_widget_unexpected_right_side_count}"
        )
    if playhead_time_widget_overlap_when_space_available_count > 0:
        failures.append(
            "playhead_time_widget_overlap_when_space_available "
            f"count={playhead_time_widget_overlap_when_space_available_count}"
        )
    if playhead_time_widget_min_width_violation_count > 0:
        failures.append(
            "playhead_time_widget_min_width_violation "
            f"count={playhead_time_widget_min_width_violation_count}"
        )
    if subtitle_preview_widget_min_width_violation_count > 0:
        failures.append(
            "subtitle_preview_widget_min_width_violation "
            f"count={subtitle_preview_widget_min_width_violation_count}"
        )
    if playhead_time_widget_applied_below_measured_count > 0:
        failures.append(
            "playhead_time_widget_applied_below_measured "
            f"count={playhead_time_widget_applied_below_measured_count} "
            f"max_deficit={max(playhead_time_widget_applied_below_measured_deficit_values)}"
        )
    if subtitle_preview_widget_applied_below_measured_count > 0:
        failures.append(
            "subtitle_preview_widget_applied_below_measured "
            f"count={subtitle_preview_widget_applied_below_measured_count} "
            f"max_deficit={max(subtitle_preview_widget_applied_below_measured_deficit_values)}"
        )
    if (
        playhead_handle_line_desync_px_values
        and max(playhead_handle_line_desync_px_values) > 0.5
    ):
        failures.append(
            "playhead_handle_line_desync_px "
            f"max={max(playhead_handle_line_desync_px_values)}"
        )
    if (
        playhead_grip_line_desync_px_values
        and max(playhead_grip_line_desync_px_values) > 0.5
    ):
        failures.append(
            "playhead_grip_line_desync_px "
            f"max={max(playhead_grip_line_desync_px_values)}"
        )
    if playhead_handle_y_out_of_rail_count > 0:
        failures.append(
            "playhead_handle_y_out_of_rail "
            f"count={playhead_handle_y_out_of_rail_count}"
        )
    if playhead_grip_detached_while_idle_count > 0:
        failures.append(
            "playhead_grip_detached_while_idle "
            f"count={playhead_grip_detached_while_idle_count}"
        )

    if args.require_static_dynamic_render_evidence:
        if static_dynamic_render_records == 0:
            failures.append("missing static/dynamic render separation evidence")
        elif static_dynamic_render_failures > 0:
            failures.append(
                "static/dynamic render separation failed "
                f"invalid_records={static_dynamic_render_failures}"
            )

    if (
        args.max_keyboard_hide_events is not None
        and keyboard_hide_events > args.max_keyboard_hide_events
    ):
        failures.append(
            f"keyboard_hide_events too high value={keyboard_hide_events} "
            f"max={args.max_keyboard_hide_events}"
        )
    if (
        args.max_focus_acquire_events is not None
        and focus_acquire_events > args.max_focus_acquire_events
    ):
        failures.append(
            f"focus_acquire_events too high value={focus_acquire_events} "
            f"max={args.max_focus_acquire_events}"
        )
    if (
        args.max_cache_rebuild_events is not None
        and cache_rebuild_events > args.max_cache_rebuild_events
    ):
        failures.append(
            f"cache_rebuild_events too high value={cache_rebuild_events} "
            f"max={args.max_cache_rebuild_events}"
        )
    if args.require_cache_rebuild_counter_evidence and cache_rebuild_counter_records == 0:
        failures.append("missing cache rebuild counter evidence")
    if (
        args.max_playback_cache_rebuild_events is not None
        and playback_cache_rebuild_events > args.max_playback_cache_rebuild_events
    ):
        failures.append(
            "playback_cache_rebuild_events too high "
            f"value={playback_cache_rebuild_events} "
            f"max={args.max_playback_cache_rebuild_events}"
        )
    if (
        args.max_swiftui_publish_events is not None
        and swiftui_publish_events > args.max_swiftui_publish_events
    ):
        failures.append(
            f"swiftui_publish_events too high value={swiftui_publish_events} "
            f"max={args.max_swiftui_publish_events}"
        )
    if args.require_swiftui_publish_counter_evidence and swiftui_publish_counter_records == 0:
        failures.append("missing SwiftUI publish counter evidence")
    if args.require_debug_av_only_cpu_probe and debug_av_only_cpu_probe_tick_count <= 0:
        failures.append("missing debug AV-only CPU probe tick evidence")
    if args.require_timeline_playback_tick_coalescing:
        if timeline_playback_tick_coalescing_budget_records <= 0:
            failures.append("missing timeline playback tick coalescing budget evidence")
        if timeline_playback_tick_skip_count <= 0:
            failures.append("missing timeline playback tick coalescing skip evidence")
        if timeline_playback_tick_dispatch_count <= 0:
            failures.append("missing timeline playback tick coalescing dispatch evidence")
    if args.require_boundary_recomputation_summary_evidence:
        if boundary_adjustment_summary_records == 0:
            failures.append("missing boundary recomputation summary evidence")
        if boundary_adjustment_summary_records > 0 and boundary_adjustment_update_total == 0:
            failures.append("boundary recomputation summary missing update count")
        if (
            boundary_adjustment_summary_records > 0
            and boundary_adjusted_frame_ranges_total == 0
            and boundary_adjusted_rows_total == 0
        ):
            failures.append("boundary recomputation summary missing adjusted range/row count")
    boundary_recomputation_max_ms_values = (
        boundary_adjusted_frame_ranges_max_ms_values + boundary_adjusted_rows_max_ms_values
    )
    boundary_recomputation_max_ms = (
        max(boundary_recomputation_max_ms_values)
        if boundary_recomputation_max_ms_values
        else None
    )
    if args.max_boundary_recomputation_ms is not None and (
        boundary_recomputation_max_ms is None
        or boundary_recomputation_max_ms > args.max_boundary_recomputation_ms
    ):
        failures.append(
            "boundary_recomputation_max_ms too high "
            f"value={boundary_recomputation_max_ms} "
            f"max={args.max_boundary_recomputation_ms}"
        )

    input_sessions: Counter[str] = Counter()
    touch_latency_values: list[float] = []
    touch_first_preview_values: list[float] = []
    touch_mode_lock_values: list[float] = []
    touch_latency_kind_counts: Counter[str] = Counter()
    touch_trackpad_samples = 0
    touch_coalesced_count_sum = 0
    touch_predicted_count_sum = 0
    touch_coalesced_count_max = 0
    touch_predicted_count_max = 0
    touch_drag_summary_move_to_visual_values: list[float] = []
    touch_drag_summary_visual_callback_gap_values: list[float] = []
    touch_drag_summary_sample_rate_values: list[float] = []
    touch_drag_summary_records = 0
    touch_drag_summary_coalesced_total = 0
    touch_drag_summary_predicted_total = 0
    touch_drag_summary_model_commit_total = 0
    touch_drag_summary_model_commit_max = 0
    touch_drag_summary_snap_lookup_total = 0
    touch_drag_summary_snap_lookup_ms_values: list[float] = []
    touch_drag_summary_render_rebuild_total = 0
    touch_drag_summary_swiftui_publish_total = 0
    touch_drag_summary_detail_field_counts: Counter[str] = Counter()
    touch_latency_breakdown_values: dict[str, list[float]] = {
        "touch_down_to_two_finger_pending_ms": [],
        "two_finger_pending_to_first_move_ms": [],
        "two_finger_pending_to_mode_lock_ms": [],
        "first_move_to_mode_lock_ms": [],
        "mode_lock_to_first_preview_ms": [],
        "first_move_to_first_preview_ms": [],
        "gesture_arbitration_wait_ms": [],
        "gesture_classification_window_ms": [],
        "visual_callback_after_lock_ms": [],
        "first_move_to_pinch_scale_0p5_ms": [],
        "first_move_to_pinch_scale_1p0_ms": [],
        "first_move_to_pinch_scale_1p5_ms": [],
        "first_move_to_pinch_scale_2p0_ms": [],
    }
    two_finger_first_decision_counts: Counter[str] = Counter()
    two_finger_locked_decision_counts: Counter[str] = Counter()
    two_finger_first_blocking_condition_counts: Counter[str] = Counter()
    two_finger_locked_condition_failure_counts: Counter[str] = Counter()
    touch_drag_summary_missing_current_session_marker = 0
    touch_drag_summary_windows: list[tuple[dt.datetime, dt.datetime]] = []
    touch_drag_summary_missing_window_duration = 0
    touch_drag_summary_non_touch_input_kind = 0
    touch_trackpad_surface_state_records = 0
    touch_trackpad_surface_state_counts: Counter[str] = Counter()
    touch_trackpad_surface_disable_reason_counts: Counter[str] = Counter()
    touch_trackpad_surface_hit_testing_enabled_count = 0
    touch_trackpad_surface_two_finger_slice_enabled_count = 0
    touch_trackpad_surface_latest_state = ""
    touch_trackpad_surface_latest_disable_reason = ""
    timeline_visible_follow_sample_count = 0
    timeline_visible_follow_finished_count = 0
    timeline_visible_follow_dispatch_values: list[float] = []
    timeline_visible_follow_source_counts: Counter[str] = Counter()
    timeline_visible_follow_phase_counts: Counter[str] = Counter()
    timeline_visible_follow_focus_mismatch_count = 0
    timeline_visible_follow_scroll_source_mismatch_count = 0
    xcui_text_changed_count = 0
    xcui_text_changed_accessibility_ids: Counter[str] = Counter()
    xcui_trackpad_text_editing_drag_summary_count = 0
    xcui_timeline_trackpad_visible_follow_count = 0
    xcui_trackpad_sensitivity_contract_counts: Counter[str] = Counter()
    xcui_keyboard_hide_dismiss_count = 0
    xcui_multitouch_record_count = 0
    xcui_multitouch_mode_counts: Counter[str] = Counter()
    xcui_multitouch_pinch_mode_count = 0
    xcui_multitouch_pinch_latency_count = 0
    xcui_multitouch_pinch_drag_summary_count = 0
    xcui_multitouch_pinch_model_commit_count = 0
    xcui_multitouch_two_or_more_touch_count = 0
    xcui_subtitle_boundary_handle_drag_count = 0
    xcui_subtitle_boundary_handle_drag_phase_counts: Counter[str] = Counter()
    xcui_subtitle_boundary_handle_drag_handle_kind_counts: Counter[str] = Counter()
    xcui_subtitle_boundary_handle_drag_edge_counts: Counter[str] = Counter()
    xcui_subtitle_boundary_handle_drag_nonzero_translation_count = 0
    xcui_subtitle_boundary_handle_drag_target_changed_count = 0
    xcui_trackpad_two_finger_slice_mode_count = 0
    xcui_trackpad_two_finger_slice_visual_count = 0
    xcui_trackpad_two_finger_slice_requested_count = 0
    xcui_trackpad_two_finger_slice_drag_summary_count = 0
    xcui_trackpad_two_finger_slice_model_commit_count = 0
    xcui_trackpad_two_finger_slice_physical_source_count = 0
    xcui_trackpad_two_finger_slice_replay_source_count = 0
    xcui_trackpad_two_finger_slice_replay_mode_count = 0
    xcui_trackpad_two_finger_slice_replay_visual_count = 0
    xcui_trackpad_two_finger_slice_replay_requested_count = 0
    xcui_trackpad_two_finger_slice_replay_drag_summary_count = 0
    xcui_trackpad_two_finger_slice_replay_model_commit_count = 0
    touch_window_counts_by_kind_and_playback_state: Counter[str] = Counter()
    touch_window_latency_record_counts_by_kind_and_playback_state: Counter[str] = Counter()
    touch_window_first_preview_values_by_kind_and_playback_state: dict[str, list[float]] = {}
    touch_window_move_to_visual_values_by_kind_and_playback_state: dict[str, list[float]] = {}
    touch_drag_summary_window_metadata: list[tuple[dt.datetime, dt.datetime, str, str]] = []
    touch_window_render_packet_sample_counts_by_kind_and_playback_state: Counter[str] = Counter()
    touch_window_retained_render_cache_hit_counts_by_kind_and_playback_state: Counter[str] = Counter()
    touch_window_retained_leaf_no_publish_counts_by_kind_and_playback_state: Counter[str] = Counter()

    def playback_state(record: dict[str, Any]) -> str:
        if record.get("is_playing") is True:
            return "playing"
        if record.get("is_playing") is False:
            return "stopped"
        return "unknown"

    def touch_window_kind(record: dict[str, Any]) -> str:
        value = record.get("touch_window_kind")
        if isinstance(value, str) and value:
            if value == "trackpad_two_finger_slice":
                return "two_finger_slice"
            return value
        mode = record.get("mode") or record.get("drag_mode")
        if isinstance(mode, str):
            normalized = mode.replace("_", "").replace("-", "").lower()
            if "pinch" in normalized:
                return "pinch"
            if "twofinger" in normalized and "slice" in normalized:
                return "two_finger_slice"
            if "playhead" in normalized:
                return "playhead_drag"
            if "pan" in normalized:
                return "trackpad_pan"
        action = record.get("action")
        if action in {"trackpad_two_finger_slice", "trackpad_two_finger_slice_visual"}:
            return "two_finger_slice"
        return "unknown"

    def is_two_finger_slice_replay(record: dict[str, Any]) -> bool:
        source = record.get("touch_replay_source")
        return (
            isinstance(source, str)
            and source == "xcui_internal_two_finger_slice_replay"
            and touch_window_kind(record) == "two_finger_slice"
        )

    def is_two_finger_slice_physical_uitouch(record: dict[str, Any]) -> bool:
        return (
            not is_two_finger_slice_replay(record)
            and touch_window_kind(record) == "two_finger_slice"
            and record.get("touch_event_source") == "ui_touch"
            and record.get("touch_surface_event_path") == "physical_uikit_callback"
        )

    def is_two_finger_slice_visual_movement(record: dict[str, Any]) -> bool:
        offset_y = numeric(record, "offset_y")
        return (
            record.get("action") == "trackpad_two_finger_slice_visual"
            and record.get("phase") == "changed"
            and offset_y is not None
            and abs(offset_y) > 0
        )

    def touch_window_key(record: dict[str, Any]) -> str:
        return f"{touch_window_kind(record)}|{playback_state(record)}"

    def append_touch_window_value(
        target: dict[str, list[float]],
        key: str,
        value: float | None,
    ) -> None:
        if value is not None and value >= 0:
            target.setdefault(key, []).append(value)
    editor_selected_subtitle_change_count = 0
    editor_selected_subtitle_change_source_counts: Counter[str] = Counter()
    editor_selected_subtitle_change_phase_counts: Counter[str] = Counter()
    editor_selected_subtitle_change_flush_policy_counts: Counter[str] = Counter()
    playback_batched_selected_subtitle_change_count = 0
    stale_touch_latency_records = 0
    stale_touch_drag_summary_records = 0
    session_mismatch_touch_latency_records = 0
    session_mismatch_touch_drag_summary_records = 0
    touch_drag_render_packet_sample_count = 0
    touch_drag_retained_render_window_state_counts: Counter[str] = Counter()
    touch_drag_retained_render_cache_hit_count = 0
    touch_drag_retained_render_cache_miss_count = 0
    touch_drag_retained_layout_cache_hit_count = 0
    touch_drag_retained_leaf_no_publish_count = 0
    touch_drag_render_packet_stability_keys: set[str] = set()
    if input_path and input_path.exists():
        for record in load_jsonl(input_path):
            event_name = record.get("event")
            timestamp = parse_timestamp(record.get("timestamp"))
            if (
                event_name in {
                    "input_touch_trackpad_latency",
                    "input_touch_trackpad_drag_summary",
                }
                and launch_timestamp is not None
                and timestamp is not None
                and timestamp < launch_timestamp
            ):
                if event_name == "input_touch_trackpad_latency":
                    stale_touch_latency_records += 1
                else:
                    stale_touch_drag_summary_records += 1
                continue
            if launch_timestamp is not None and timestamp is not None and timestamp < launch_timestamp:
                continue
            value = record.get("automation_session_id")
            if isinstance(value, str) and value:
                input_sessions[value] += 1
            if isinstance(session_id, str) and value not in (None, "", session_id):
                if event_name == "input_touch_trackpad_latency":
                    session_mismatch_touch_latency_records += 1
                if event_name == "input_touch_trackpad_drag_summary":
                    session_mismatch_touch_drag_summary_records += 1
                continue
            if event_name == "input_touch_trackpad_surface_state":
                touch_trackpad_surface_state_records += 1
                surface_state = record.get("surface_state")
                if not isinstance(surface_state, str) or not surface_state:
                    surface_state = "unknown"
                disable_reason = record.get("disable_reason")
                if not isinstance(disable_reason, str) or not disable_reason:
                    disable_reason = "unknown"
                touch_trackpad_surface_state_counts[surface_state] += 1
                touch_trackpad_surface_disable_reason_counts[disable_reason] += 1
                touch_trackpad_surface_latest_state = surface_state
                touch_trackpad_surface_latest_disable_reason = disable_reason
                if bool_value(record, "allows_hit_testing") is True:
                    touch_trackpad_surface_hit_testing_enabled_count += 1
                if bool_value(record, "allows_two_finger_slice") is True:
                    touch_trackpad_surface_two_finger_slice_enabled_count += 1
            if event_name in {
                "input_touch_trackpad",
                "input_touch_trackpad_mode",
                "input_touch_trackpad_latency",
                "input_touch_trackpad_drag_summary",
                "input_subtitle_boundary_handle",
                "input_editor_trace",
            }:
                key = touch_window_key(record)
                if not key.startswith("unknown|") and not key.endswith("|unknown"):
                    touch_window_counts_by_kind_and_playback_state[key] += 1
            if (
                event_name == "input_editor_trace"
                and record.get("action") == "selected_subtitle_change"
            ):
                editor_selected_subtitle_change_count += 1
                source = record.get("source")
                if not isinstance(source, str) or not source:
                    source = "unknown"
                phase = record.get("phase")
                if not isinstance(phase, str) or not phase:
                    phase = "unknown"
                flush_policy = record.get("diagnostic_flush_policy")
                if not isinstance(flush_policy, str) or not flush_policy:
                    flush_policy = "unknown"
                editor_selected_subtitle_change_source_counts[source] += 1
                editor_selected_subtitle_change_phase_counts[phase] += 1
                editor_selected_subtitle_change_flush_policy_counts[flush_policy] += 1
                if flush_policy == "batched_playback_selection":
                    playback_batched_selected_subtitle_change_count += 1
            if (
                event_name == "input_editor_trace"
                and record.get("action") == "timeline_visible_follow_sample"
            ):
                timeline_visible_follow_sample_count += 1
                source = record.get("source")
                if not isinstance(source, str) or not source:
                    source = "unknown"
                phase = record.get("phase")
                if not isinstance(phase, str) or not phase:
                    phase = "unknown"
                timeline_visible_follow_source_counts[source] += 1
                timeline_visible_follow_phase_counts[phase] += 1
                if record.get("finished") is True:
                    timeline_visible_follow_finished_count += 1
                dispatch_ms = numeric(record, "follow_dispatch_elapsed_ms")
                if dispatch_ms is not None and dispatch_ms >= 0:
                    timeline_visible_follow_dispatch_values.append(dispatch_ms)
                if record.get("timeline_navigation_focus_matches_target") is False:
                    timeline_visible_follow_focus_mismatch_count += 1
                if record.get("scroll_follow_source_matches_expected") is False:
                    timeline_visible_follow_scroll_source_mismatch_count += 1
                sensitivity_contract = record.get("trackpad_global_canvas_pan_sensitivity_contract")
                if isinstance(sensitivity_contract, str) and sensitivity_contract:
                    xcui_trackpad_sensitivity_contract_counts[sensitivity_contract] += 1
                if source == "timeline_trackpad" or (
                    source == "global_canvas"
                    and isinstance(sensitivity_contract, str)
                    and sensitivity_contract
                ):
                    xcui_timeline_trackpad_visible_follow_count += 1
            if event_name == "input_editor_trace":
                action = record.get("action")
                if is_two_finger_slice_replay(record):
                    xcui_trackpad_two_finger_slice_replay_source_count += 1
                    if action == "trackpad_two_finger_slice_visual":
                        xcui_trackpad_two_finger_slice_replay_visual_count += 1
                    if action == "trackpad_two_finger_slice":
                        xcui_trackpad_two_finger_slice_replay_requested_count += 1
                elif is_two_finger_slice_physical_uitouch(record):
                    xcui_trackpad_two_finger_slice_physical_source_count += 1
                    if is_two_finger_slice_visual_movement(record):
                        xcui_trackpad_two_finger_slice_visual_count += 1
                    if action == "trackpad_two_finger_slice":
                        xcui_trackpad_two_finger_slice_requested_count += 1
            if event_name == "input_text_focus" and record.get("phase") == "text_changed":
                xcui_text_changed_count += 1
                accessibility_id = record.get("accessibility_id")
                if isinstance(accessibility_id, str) and accessibility_id:
                    xcui_text_changed_accessibility_ids[accessibility_id] += 1
            if (
                event_name == "input_editor_trace"
                and record.get("action") == "keyboard_hide"
                and (
                    record.get("phase") in {
                        "will_hide_dismiss_editing",
                        "responder_requested_terminal_editing_exit",
                    }
                    or record.get("should_dismiss_editing") is True
                    or record.get("focused_hide_treated_as_explicit") is True
                )
            ):
                xcui_keyboard_hide_dismiss_count += 1
            if event_name == "input_subtitle_boundary_handle":
                phase = record.get("phase")
                if not isinstance(phase, str) or not phase:
                    phase = "unknown"
                handle_kind = record.get("drag_handle_kind") or record.get("handle_kind")
                if not isinstance(handle_kind, str) or not handle_kind:
                    handle_kind = "unknown"
                edge = record.get("drag_edge") or record.get("edge")
                if not isinstance(edge, str) or not edge:
                    edge = "unknown"
                if phase in {"drag_begin", "drag_changed", "drag_ended", "began", "changed", "ended"}:
                    xcui_subtitle_boundary_handle_drag_count += 1
                    xcui_subtitle_boundary_handle_drag_phase_counts[phase] += 1
                    xcui_subtitle_boundary_handle_drag_handle_kind_counts[handle_kind] += 1
                    xcui_subtitle_boundary_handle_drag_edge_counts[edge] += 1
                    translation_x = numeric(record, "drag_translation_x", "translation_x")
                    translation_y = numeric(record, "translation_y")
                    if (
                        (translation_x is not None and abs(translation_x) > 0.01)
                        or (translation_y is not None and abs(translation_y) > 0.01)
                    ):
                        xcui_subtitle_boundary_handle_drag_nonzero_translation_count += 1
                    target_delta = numeric(record, "target_frame_delta_from_original")
                    if target_delta is not None and abs(target_delta) > 0:
                        xcui_subtitle_boundary_handle_drag_target_changed_count += 1
            if event_name == "input_touch_trackpad":
                touch_trackpad_samples += 1
                input_kind = record.get("input_kind")
                touch_count = numeric(record, "touch_count")
                if input_kind == "multi_touch" or (touch_count is not None and touch_count >= 2):
                    xcui_multitouch_record_count += 1
                    if touch_count is not None and touch_count >= 2:
                        xcui_multitouch_two_or_more_touch_count += 1
                coalesced = numeric(record, "coalesced_touch_count")
                if coalesced is not None:
                    touch_coalesced_count_sum += int(coalesced)
                    touch_coalesced_count_max = max(touch_coalesced_count_max, int(coalesced))
                predicted = numeric(record, "predicted_touch_count")
                if predicted is not None:
                    touch_predicted_count_sum += int(predicted)
                    touch_predicted_count_max = max(touch_predicted_count_max, int(predicted))
            if event_name == "input_touch_trackpad_mode":
                input_kind = record.get("input_kind")
                touch_count = numeric(record, "touch_count")
                mode_name = record.get("mode")
                if not isinstance(mode_name, str) or not mode_name:
                    mode_name = "unknown"
                if input_kind == "multi_touch" or (touch_count is not None and touch_count >= 2):
                    xcui_multitouch_record_count += 1
                    xcui_multitouch_mode_counts[mode_name] += 1
                    if touch_count is not None and touch_count >= 2:
                        xcui_multitouch_two_or_more_touch_count += 1
                    if mode_name == "pinch":
                        xcui_multitouch_pinch_mode_count += 1
                    if touch_window_kind(record) == "two_finger_slice":
                        if is_two_finger_slice_replay(record):
                            xcui_trackpad_two_finger_slice_replay_source_count += 1
                            xcui_trackpad_two_finger_slice_replay_mode_count += 1
                        elif is_two_finger_slice_physical_uitouch(record):
                            xcui_trackpad_two_finger_slice_physical_source_count += 1
                            xcui_trackpad_two_finger_slice_mode_count += 1
            if event_name == "input_touch_trackpad_latency":
                elapsed = numeric(record, "touch_down_elapsed_ms")
                if elapsed is None:
                    continue
                kind = record.get("latency_kind")
                if not isinstance(kind, str) or not kind:
                    kind = "unknown"
                touch_latency_kind_counts[kind] += 1
                touch_latency_values.append(elapsed)
                window_key = touch_window_key(record)
                if not window_key.startswith("unknown|") and not window_key.endswith("|unknown"):
                    touch_window_latency_record_counts_by_kind_and_playback_state[window_key] += 1
                    if kind.startswith("first_preview_"):
                        append_touch_window_value(
                            touch_window_first_preview_values_by_kind_and_playback_state,
                            window_key,
                            elapsed,
                        )
                if kind.startswith("first_preview_"):
                    touch_first_preview_values.append(elapsed)
                if kind == "first_mode_lock":
                    touch_mode_lock_values.append(elapsed)
                input_kind = record.get("input_kind")
                touch_count = numeric(record, "touch_count")
                if input_kind == "multi_touch" or (touch_count is not None and touch_count >= 2):
                    xcui_multitouch_record_count += 1
                    if touch_count is not None and touch_count >= 2:
                        xcui_multitouch_two_or_more_touch_count += 1
                    if kind.startswith("first_preview_pinch"):
                        xcui_multitouch_pinch_latency_count += 1
            if event_name == "input_touch_trackpad_drag_summary":
                touch_drag_summary_records += 1
                if (
                    record.get("current_session_marker") is not True
                    and record.get("has_current_session_marker") is not True
                ):
                    touch_drag_summary_missing_current_session_marker += 1
                drag_duration = numeric(record, "touch_down_elapsed_ms")
                input_kind = record.get("input_kind")
                if input_kind not in {"touch", "multi_touch"}:
                    touch_drag_summary_non_touch_input_kind += 1
                elif timestamp is not None and drag_duration is not None and drag_duration >= 0:
                    touch_drag_summary_windows.append(
                        (
                            timestamp - dt.timedelta(milliseconds=drag_duration),
                            timestamp,
                        )
                    )
                    window_key = touch_window_key(record)
                    if not window_key.startswith("unknown|") and not window_key.endswith("|unknown"):
                        touch_drag_summary_window_metadata.append(
                            (
                                timestamp - dt.timedelta(milliseconds=drag_duration),
                                timestamp,
                                touch_window_kind(record),
                                playback_state(record),
                            )
                        )
                else:
                    touch_drag_summary_missing_window_duration += 1
                if (
                    record.get("is_text_editing") is True
                    or record.get("preserves_keyboard") is True
                ):
                    xcui_trackpad_text_editing_drag_summary_count += 1
                drag_mode = record.get("drag_mode")
                if not isinstance(drag_mode, str) or not drag_mode:
                    drag_mode = record.get("mode")
                if drag_mode == "pinch":
                    xcui_multitouch_pinch_drag_summary_count += 1
                    model_commits = numeric(record, "model_commit_count_per_drag")
                    if model_commits is not None and model_commits > 0:
                        xcui_multitouch_pinch_model_commit_count += 1
                if touch_window_kind(record) == "two_finger_slice":
                    if is_two_finger_slice_replay(record):
                        xcui_trackpad_two_finger_slice_replay_source_count += 1
                        xcui_trackpad_two_finger_slice_replay_drag_summary_count += 1
                    elif is_two_finger_slice_physical_uitouch(record):
                        xcui_trackpad_two_finger_slice_physical_source_count += 1
                        xcui_trackpad_two_finger_slice_drag_summary_count += 1
                    model_commits = numeric(record, "model_commit_count_per_drag")
                    if model_commits is not None and model_commits > 0:
                        if is_two_finger_slice_replay(record):
                            xcui_trackpad_two_finger_slice_replay_model_commit_count += 1
                        elif is_two_finger_slice_physical_uitouch(record):
                            xcui_trackpad_two_finger_slice_model_commit_count += 1
                move_to_visual = numeric(record, "touch_move_to_visual_ms")
                if move_to_visual is not None and move_to_visual >= 0:
                    touch_drag_summary_detail_field_counts["touch_move_to_visual_ms"] += 1
                    touch_drag_summary_move_to_visual_values.append(move_to_visual)
                    window_key = touch_window_key(record)
                    if not window_key.startswith("unknown|") and not window_key.endswith("|unknown"):
                        append_touch_window_value(
                            touch_window_move_to_visual_values_by_kind_and_playback_state,
                            window_key,
                            move_to_visual,
                        )
                visual_callback_gap = numeric(
                    record,
                    "touch_visual_callback_gap_max_ms",
                    "touch_visual_callback_gap_ms",
                )
                if visual_callback_gap is not None and visual_callback_gap >= 0:
                    touch_drag_summary_detail_field_counts["touch_visual_callback_gap_max_ms"] += 1
                    touch_drag_summary_visual_callback_gap_values.append(visual_callback_gap)
                first_preview = numeric(record, "touch_down_to_first_preview_ms")
                if first_preview is not None and first_preview >= 0:
                    touch_drag_summary_detail_field_counts["touch_down_to_first_preview_ms"] += 1
                sample_rate = numeric(record, "touch_sample_rate_hz")
                if sample_rate is not None and sample_rate >= 0:
                    touch_drag_summary_detail_field_counts["touch_sample_rate_hz"] += 1
                    touch_drag_summary_sample_rate_values.append(sample_rate)
                touch_sample_count = numeric(record, "touch_sample_count")
                if touch_sample_count is not None:
                    touch_drag_summary_detail_field_counts["touch_sample_count"] += 1
                touch_move_event_count = numeric(record, "touch_move_event_count")
                if touch_move_event_count is not None:
                    touch_drag_summary_detail_field_counts["touch_move_event_count"] += 1
                gesture_intent_lock = numeric(record, "gesture_intent_lock_ms")
                if gesture_intent_lock is not None and gesture_intent_lock >= 0:
                    touch_drag_summary_detail_field_counts["gesture_intent_lock_ms"] += 1
                for field_name, values in touch_latency_breakdown_values.items():
                    value = numeric(record, field_name)
                    if value is not None:
                        touch_drag_summary_detail_field_counts[field_name] += 1
                        if value >= 0:
                            values.append(value)
                first_decision = record.get("two_finger_first_decision")
                if isinstance(first_decision, str) and first_decision != "unobserved":
                    two_finger_first_decision_counts[first_decision] += 1
                locked_decision = record.get("two_finger_locked_decision")
                if isinstance(locked_decision, str) and locked_decision != "unobserved":
                    two_finger_locked_decision_counts[locked_decision] += 1
                for condition in [
                    "pinch_scale_met",
                    "pinch_distance_met",
                    "pinch_centroid_dominance_met",
                    "pinch_vertical_dominance_met",
                ]:
                    if bool_value(record, f"two_finger_first_{condition}") is False:
                        two_finger_first_blocking_condition_counts[condition] += 1
                    if bool_value(record, f"two_finger_locked_{condition}") is False:
                        two_finger_locked_condition_failure_counts[condition] += 1
                coalesced_total = numeric(record, "coalesced_touch_total", "coalesced_touch_count")
                if coalesced_total is not None:
                    touch_drag_summary_detail_field_counts["coalesced_touch_total"] += 1
                    touch_drag_summary_coalesced_total += int(coalesced_total)
                predicted_total = numeric(record, "predicted_touch_total", "predicted_touch_count")
                if predicted_total is not None:
                    touch_drag_summary_detail_field_counts["predicted_touch_total"] += 1
                    touch_drag_summary_predicted_total += int(predicted_total)
                model_commits = numeric(record, "model_commit_count_per_drag")
                if model_commits is not None:
                    touch_drag_summary_detail_field_counts["model_commit_count_per_drag"] += 1
                    touch_drag_summary_model_commit_total += int(model_commits)
                    touch_drag_summary_model_commit_max = max(
                        touch_drag_summary_model_commit_max,
                        int(model_commits),
                    )
                snap_lookup = numeric(record, "snap_lookup_count", "snap_candidate_lookup_count")
                if snap_lookup is not None:
                    touch_drag_summary_detail_field_counts["snap_lookup_count"] += 1
                    touch_drag_summary_snap_lookup_total += int(snap_lookup)
                snap_lookup_ms = numeric(record, "snap_candidate_lookup_ms", "snap_lookup_ms")
                if snap_lookup_ms is not None:
                    touch_drag_summary_detail_field_counts["snap_candidate_lookup_ms"] += 1
                    touch_drag_summary_snap_lookup_ms_values.append(snap_lookup_ms)
                render_rebuilds = numeric(record, "render_packet_rebuild_count")
                if render_rebuilds is not None:
                    touch_drag_summary_detail_field_counts["render_packet_rebuild_count"] += 1
                    touch_drag_summary_render_rebuild_total += int(render_rebuilds)
                swiftui_publishes = numeric(record, "swiftui_publish_count_per_drag")
                if swiftui_publishes is not None:
                    touch_drag_summary_detail_field_counts["swiftui_publish_count_per_drag"] += 1
                    touch_drag_summary_swiftui_publish_total += int(swiftui_publishes)
                visual_callbacks = numeric(record, "visual_callback_count_per_drag")
                retained_layer_updates = numeric(
                    record,
                    "touch_indicator_layer_update_count_per_drag",
                )
                if (
                    swiftui_publishes == 0
                    and visual_callbacks is not None
                    and visual_callbacks > 0
                    and retained_layer_updates is not None
                    and retained_layer_updates > 0
                    and record.get("touch_indicator_layer_update_source")
                    == "trackpad_touch_indicator_calayer"
                ):
                    touch_drag_retained_leaf_no_publish_count += 1
                    window_key = touch_window_key(record)
                    if not window_key.startswith("unknown|") and not window_key.endswith("|unknown"):
                        touch_window_retained_leaf_no_publish_counts_by_kind_and_playback_state[
                            window_key
                        ] += 1

        for packet_timestamp, packet_record in c104_timeline_render_packet_records:
            if not any(
                start <= packet_timestamp <= end
                for start, end in touch_drag_summary_windows
            ):
                continue
            touch_drag_render_packet_sample_count += 1
            state = packet_record.get("c104_retained_render_window_state")
            if isinstance(state, str) and state:
                touch_drag_retained_render_window_state_counts[state] += 1
                if state == "miss":
                    touch_drag_retained_render_cache_miss_count += 1
            cache_hit = bool_value(packet_record, "c104_retained_render_window_cache_hit")
            retained_layout_cache_hit = (
                bool_value(
                    packet_record,
                    "is_c132_retained_visible_window_layout_cache_active",
                )
                is True
                and (
                    bool_value(
                        packet_record,
                        "c132_retained_visible_window_layout_cache_hit",
                    )
                    is True
                    or (
                        numeric(
                            packet_record,
                            "c132_retained_visible_window_layout_cache_hit_count",
                        )
                        or 0
                    )
                    > 0
                )
            )
            if cache_hit is not None:
                if cache_hit:
                    touch_drag_retained_render_cache_hit_count += 1
                elif state != "miss":
                    touch_drag_retained_render_cache_miss_count += 1
            if retained_layout_cache_hit:
                touch_drag_retained_layout_cache_hit_count += 1
            stability_key = packet_record.get("c104_render_packet_stability_key")
            if isinstance(stability_key, str) and stability_key:
                touch_drag_render_packet_stability_keys.add(stability_key)
            for start, end, kind, state_name in touch_drag_summary_window_metadata:
                if start <= packet_timestamp <= end:
                    window_key = f"{kind}|{state_name}"
                    touch_window_render_packet_sample_counts_by_kind_and_playback_state[window_key] += 1
                    if cache_hit is True or retained_layout_cache_hit:
                        touch_window_retained_render_cache_hit_counts_by_kind_and_playback_state[window_key] += 1
        input_mismatches = {
            key: value for key, value in input_sessions.items()
            if isinstance(session_id, str) and key != session_id
        }
        if isinstance(session_id, str) and input_mismatches:
            failures.append(
                f"input session mismatch expected={session_id} "
                f"actual={dict(input_mismatches)}"
            )
        if touch_drag_summary_missing_current_session_marker > 0:
            failures.append(
                "touch drag summary missing current-session marker "
                f"count={touch_drag_summary_missing_current_session_marker}"
            )

    touch_first_preview_p95 = percentile(touch_first_preview_values, 95)
    touch_mode_lock_p95 = percentile(touch_mode_lock_values, 95)

    def percentile_map(values_by_key: dict[str, list[float]], target: float) -> dict[str, float | None]:
        return {
            key: percentile(values, target)
            for key, values in sorted(values_by_key.items())
        }

    if args.require_touch_latency_evidence and not touch_latency_values:
        failures.append("missing touch latency evidence")
    if args.require_touch_drag_summary_evidence and touch_drag_summary_records == 0:
        failures.append("missing touch drag summary evidence")
    if args.require_touch_drag_summary_detail_fields:
        if touch_drag_summary_records == 0 and not args.require_touch_drag_summary_evidence:
            failures.append("missing touch drag summary evidence")
        required_touch_drag_summary_fields = [
            "touch_down_to_first_preview_ms",
            "touch_move_to_visual_ms",
            "touch_sample_rate_hz",
            "touch_sample_count",
            "touch_move_event_count",
            "gesture_intent_lock_ms",
            "coalesced_touch_total",
            "predicted_touch_total",
            "model_commit_count_per_drag",
            "snap_lookup_count",
            "snap_candidate_lookup_ms",
            "render_packet_rebuild_count",
            "swiftui_publish_count_per_drag",
        ]
        for field_name in required_touch_drag_summary_fields:
            if touch_drag_summary_records > 0 and touch_drag_summary_detail_field_counts[field_name] == 0:
                failures.append(f"missing touch drag summary detail field {field_name}")
    if args.require_touch_drag_retained_render_packet_evidence:
        if not touch_drag_summary_windows:
            failures.append("missing touch drag summary window evidence")
        if (
            touch_drag_render_packet_sample_count == 0
            and touch_drag_retained_leaf_no_publish_count == 0
        ):
            failures.append("missing touch drag retained render packet sample evidence")
        if (
            touch_drag_retained_render_cache_hit_count == 0
            and touch_drag_retained_layout_cache_hit_count == 0
            and touch_drag_retained_leaf_no_publish_count == 0
        ):
            failures.append("missing touch drag retained render packet cache-hit evidence")
    if args.require_timeline_visible_follow_evidence:
        if timeline_visible_follow_sample_count == 0:
            failures.append("missing timeline visible follow evidence")
        if timeline_visible_follow_focus_mismatch_count > 0:
            failures.append(
                "timeline visible follow focus mismatch "
                f"count={timeline_visible_follow_focus_mismatch_count}"
            )
        if timeline_visible_follow_scroll_source_mismatch_count > 0:
            failures.append(
                "timeline visible follow scroll source mismatch "
                f"count={timeline_visible_follow_scroll_source_mismatch_count}"
            )
    if args.require_xcui_touch_keyboard_edit_proof:
        if xcui_text_changed_count == 0:
            failures.append("missing XCUITest text edit/change evidence")
        if not touch_latency_values:
            failures.append("missing XCUITest touch latency evidence")
        if touch_drag_summary_records == 0:
            failures.append("missing XCUITest trackpad drag summary evidence")
        if xcui_trackpad_text_editing_drag_summary_count == 0:
            failures.append("missing keyboard-preserving trackpad drag evidence")
        if xcui_timeline_trackpad_visible_follow_count == 0:
            failures.append("missing timeline-trackpad visible follow evidence")
        if xcui_keyboard_hide_dismiss_count == 0:
            failures.append("missing explicit keyboard hide dismissal evidence")
    if args.require_xcui_edit_l_handle_proof:
        if xcui_edit_l_handle_ready_count == 0:
            failures.append("missing XCUITest edit L-handle hit-surface ready evidence")
        if xcui_edit_l_handle_ready_size_ok_count == 0:
            failures.append("missing XCUITest edit L-handle 96pt hit-surface evidence")
        if xcui_edit_l_handle_drag_count == 0:
            failures.append("missing XCUITest edit L-handle drag evidence")
        if xcui_edit_l_handle_drag_phase_counts["began"] == 0:
            failures.append("missing XCUITest edit L-handle drag began evidence")
        if xcui_edit_l_handle_drag_phase_counts["ended"] == 0:
            failures.append("missing XCUITest edit L-handle drag ended evidence")
        if xcui_edit_l_handle_drag_nonzero_translation_count == 0:
            failures.append("missing XCUITest edit L-handle nonzero translation evidence")
        if xcui_edit_l_handle_drag_target_changed_count == 0:
            failures.append("missing XCUITest edit L-handle video-start movement evidence")
        if xcui_edit_l_handle_drag_topmost_ok_count == 0:
            failures.append("missing XCUITest edit L-handle topmost z-index evidence")
        if xcui_edit_l_handle_drag_frontmost_count == 0:
            failures.append("missing XCUITest edit L-handle frontmost hit-priority evidence")
        if xcui_edit_l_handle_drag_touch_target_size_ok_count == 0:
            failures.append("missing XCUITest edit L-handle 96pt touch-target evidence")
    if args.require_xcui_multitouch_pinch_proof:
        if xcui_multitouch_record_count == 0:
            failures.append("missing XCUITest multi-touch trackpad evidence")
        if xcui_multitouch_two_or_more_touch_count == 0:
            failures.append("missing XCUITest two-or-more touch-count evidence")
        if xcui_multitouch_pinch_mode_count == 0:
            failures.append("missing XCUITest multi-touch pinch mode evidence")
        if xcui_multitouch_pinch_latency_count == 0:
            failures.append("missing XCUITest multi-touch pinch preview latency evidence")
        if xcui_multitouch_pinch_drag_summary_count == 0:
            failures.append("missing XCUITest multi-touch pinch drag summary evidence")
        if xcui_multitouch_pinch_model_commit_count == 0:
            failures.append("missing XCUITest multi-touch pinch model commit evidence")
    if args.require_xcui_subtitle_boundary_handle_proof:
        if xcui_subtitle_boundary_handle_drag_count == 0:
            failures.append("missing XCUITest subtitle boundary handle drag evidence")
        if xcui_subtitle_boundary_handle_drag_nonzero_translation_count == 0:
            failures.append("missing XCUITest subtitle boundary handle nonzero translation evidence")
        if xcui_subtitle_boundary_handle_drag_target_changed_count == 0:
            failures.append("missing XCUITest subtitle boundary handle target movement evidence")
    if args.require_xcui_trackpad_two_finger_slice_proof:
        if xcui_trackpad_two_finger_slice_physical_source_count == 0:
            failures.append("missing XCUITest trackpad two-finger slice physical UIKit touch source evidence")
        if xcui_trackpad_two_finger_slice_mode_count == 0:
            failures.append("missing XCUITest trackpad two-finger slice mode evidence")
        if xcui_trackpad_two_finger_slice_visual_count == 0:
            failures.append("missing XCUITest trackpad two-finger slice visual evidence")
        if xcui_trackpad_two_finger_slice_requested_count == 0:
            failures.append("missing XCUITest trackpad two-finger slice request evidence")
        if xcui_trackpad_two_finger_slice_drag_summary_count == 0:
            failures.append("missing XCUITest trackpad two-finger slice drag summary evidence")
        if xcui_trackpad_two_finger_slice_model_commit_count == 0:
            failures.append("missing XCUITest trackpad two-finger slice model commit evidence")
    if args.require_xcui_trackpad_two_finger_slice_replay_source:
        if xcui_trackpad_two_finger_slice_replay_source_count == 0:
            failures.append("missing XCUITest trackpad two-finger slice replay source evidence")
    if args.require_xcui_trackpad_two_finger_slice_replay_proof:
        if xcui_trackpad_two_finger_slice_replay_mode_count == 0:
            failures.append("missing XCUITest trackpad two-finger slice replay mode evidence")
        if xcui_trackpad_two_finger_slice_replay_visual_count == 0:
            failures.append("missing XCUITest trackpad two-finger slice replay visual evidence")
        if xcui_trackpad_two_finger_slice_replay_requested_count == 0:
            failures.append("missing XCUITest trackpad two-finger slice replay request evidence")
        if xcui_trackpad_two_finger_slice_replay_drag_summary_count == 0:
            failures.append("missing XCUITest trackpad two-finger slice replay drag summary evidence")
        if xcui_trackpad_two_finger_slice_replay_model_commit_count == 0:
            failures.append("missing XCUITest trackpad two-finger slice replay model commit evidence")
        if xcui_trackpad_two_finger_slice_replay_source_count == 0:
            failures.append("missing XCUITest trackpad two-finger slice replay source evidence")
    if args.require_touch_window_playback_state_split:
        for state_name in ("playing", "stopped"):
            state_keys = [
                key for key, count in touch_window_counts_by_kind_and_playback_state.items()
                if count > 0 and key.endswith(f"|{state_name}")
            ]
            if not state_keys:
                failures.append(f"missing {state_name} touch-window evidence")
                continue
            if not any(
                touch_window_latency_record_counts_by_kind_and_playback_state.get(key, 0) > 0
                for key in state_keys
            ):
                failures.append(f"missing {state_name} touch-window latency evidence")
            has_retained_leaf_no_publish = any(
                touch_window_retained_leaf_no_publish_counts_by_kind_and_playback_state.get(key, 0) > 0
                for key in state_keys
            )
            if not has_retained_leaf_no_publish and not any(
                touch_window_render_packet_sample_counts_by_kind_and_playback_state.get(key, 0) > 0
                for key in state_keys
            ):
                failures.append(f"missing {state_name} touch-window render packet evidence")
            if not has_retained_leaf_no_publish and not any(
                touch_window_retained_render_cache_hit_counts_by_kind_and_playback_state.get(key, 0) > 0
                for key in state_keys
            ):
                failures.append(f"missing {state_name} touch-window retained render cache-hit evidence")
    timeline_visible_follow_dispatch_max = (
        max(timeline_visible_follow_dispatch_values)
        if timeline_visible_follow_dispatch_values
        else None
    )
    if (
        args.max_timeline_visible_follow_dispatch_ms is not None
        and timeline_visible_follow_dispatch_max is not None
        and timeline_visible_follow_dispatch_max > args.max_timeline_visible_follow_dispatch_ms
    ):
        failures.append(
            "timeline_visible_follow_dispatch_ms too high "
            f"value={timeline_visible_follow_dispatch_max:.3f} "
            f"max={args.max_timeline_visible_follow_dispatch_ms:.3f}"
        )
    stt_prewarm_touch_overlap_values = [
        overlap
        for prewarm_window in stt_prewarm_windows
        for drag_window in touch_drag_summary_windows
        if (overlap := overlap_ms(prewarm_window, drag_window)) > 0
    ]
    stt_prewarm_touch_overlap_max = (
        max(stt_prewarm_touch_overlap_values)
        if stt_prewarm_touch_overlap_values
        else None
    )
    if args.require_stt_prewarm_touch_overlap:
        if not stt_prewarm_windows:
            failures.append("missing STT prewarm completed window evidence")
        if not touch_drag_summary_windows:
            failures.append("missing touch drag summary window evidence")
        if stt_prewarm_windows and touch_drag_summary_windows:
            if not stt_prewarm_touch_overlap_values:
                failures.append("missing STT prewarm/touch drag overlap evidence")
            elif (
                stt_prewarm_touch_overlap_max is None
                or stt_prewarm_touch_overlap_max
                < args.min_stt_prewarm_touch_overlap_ms
            ):
                failures.append(
                    "STT prewarm/touch drag overlap too short "
                    f"value={stt_prewarm_touch_overlap_max} "
                    f"min={args.min_stt_prewarm_touch_overlap_ms}"
                )
    if args.max_touch_first_preview_p95_ms is not None and (
        touch_first_preview_p95 is None
        or touch_first_preview_p95 > args.max_touch_first_preview_p95_ms
    ):
        failures.append(
            "touch_first_preview_p95_ms too high "
            f"value={touch_first_preview_p95} "
            f"max={args.max_touch_first_preview_p95_ms}"
        )
    if args.max_touch_mode_lock_p95_ms is not None and (
        touch_mode_lock_p95 is None
        or touch_mode_lock_p95 > args.max_touch_mode_lock_p95_ms
    ):
        failures.append(
            "touch_mode_lock_p95_ms too high "
            f"value={touch_mode_lock_p95} "
            f"max={args.max_touch_mode_lock_p95_ms}"
        )

    if xcui_trackpad_two_finger_slice_physical_source_count > 0:
        touch_trackpad_physical_slice_missing_hint = "physical_slice_observed"
    elif touch_trackpad_samples > 0 or touch_drag_summary_records > 0:
        touch_trackpad_physical_slice_missing_hint = "uitouch_seen_no_physical_slice"
    elif touch_trackpad_surface_state_records == 0:
        touch_trackpad_physical_slice_missing_hint = "surface_state_missing"
    elif touch_trackpad_surface_hit_testing_enabled_count == 0:
        touch_trackpad_physical_slice_missing_hint = "surface_never_hit_testable"
    elif touch_trackpad_surface_two_finger_slice_enabled_count == 0:
        touch_trackpad_physical_slice_missing_hint = "slice_never_enabled"
    else:
        touch_trackpad_physical_slice_missing_hint = "surface_enabled_no_uitouch"

    summary = {
        "latest_path": str(latest_path),
        "input_path": str(input_path) if input_path else "",
        "automation_session_id": session_id or "",
        "session_anchor_event": launch.get("event") if launch else "",
        "session_anchor_timestamp": launch.get("timestamp") if launch else "",
        "session_completion_event": (
            next(iter(SESSION_COMPLETION_EVENTS)) if completion_timestamp else ""
        ),
        "session_completion_timestamp": (
            completion_timestamp.isoformat().replace("+00:00", "Z")
            if completion_timestamp
            else ""
        ),
        "app_version": launch.get("version") if launch else None,
        "app_build": launch.get("build") if launch else None,
        "age_seconds": age_seconds,
        "record_count_after_launch": len(scoped_records),
        "c107_latest_file_bytes": latest_file_bytes,
        "c107_session_record_count": len(c107_session_records),
        "c107_unscoped_record_count": c107_unscoped_record_count,
        "c107_session_mismatch_record_count": c107_session_mismatch_record_count,
        "c107_session_duration_seconds": (
            round(c107_session_duration_seconds, 3)
            if c107_session_duration_seconds is not None
            else None
        ),
        "c107_records_per_second": c107_records_per_second,
        "c107_top_event_counts": c107_top_event_counts,
        "c107_top_event_rates_per_second": c107_top_event_rates,
        "c107_hot_event_counts": c107_hot_event_counts,
        "c107_hot_event_rates_per_second": c107_hot_event_rates,
        "backend_counts": dict(backend_counts),
        "xcui_edit_l_handle_ready_count": xcui_edit_l_handle_ready_count,
        "xcui_edit_l_handle_ready_size_ok_count": (
            xcui_edit_l_handle_ready_size_ok_count
        ),
        "xcui_edit_l_handle_drag_count": xcui_edit_l_handle_drag_count,
        "xcui_edit_l_handle_drag_phase_counts": dict(
            xcui_edit_l_handle_drag_phase_counts
        ),
        "xcui_edit_l_handle_drag_hit_surface_counts": dict(
            xcui_edit_l_handle_drag_hit_surface_counts
        ),
        "xcui_edit_l_handle_drag_topmost_ok_count": (
            xcui_edit_l_handle_drag_topmost_ok_count
        ),
        "xcui_edit_l_handle_drag_frontmost_count": (
            xcui_edit_l_handle_drag_frontmost_count
        ),
        "xcui_edit_l_handle_drag_touch_target_size_ok_count": (
            xcui_edit_l_handle_drag_touch_target_size_ok_count
        ),
        "xcui_edit_l_handle_drag_nonzero_translation_count": (
            xcui_edit_l_handle_drag_nonzero_translation_count
        ),
        "xcui_edit_l_handle_drag_target_changed_count": (
            xcui_edit_l_handle_drag_target_changed_count
        ),
        "display_fps_max": max(display_values) if display_values else None,
        "display_fps_counts": dict(Counter(str(value) for value in display_values)),
        "source_fps_max": max(source_fps_values) if source_fps_values else None,
        "observer_fps_max": max(observer_fps_values) if observer_fps_values else None,
        "display_observer_decoupled": display_observer_decoupled,
        "playback_sample_count": playback_samples,
        "render_packet_sample_count": render_packet_samples,
        "cpu_p50_percent": percentile(cpu_values, 50),
        "cpu_p95_percent": cpu_p95,
        "frame_drop_count": len(drop_values),
        "frame_drop_evidence_record_count": frame_drop_evidence_records,
        "dropped_video_frames_total": sum(dropped_video_frame_values) if dropped_video_frame_values else None,
        "frame_drop_p50_ms": percentile(drop_values, 50),
        "frame_drop_p95_ms": drop_p95,
        "frame_drop_max_ms": max(drop_values) if drop_values else None,
        "visible_segment_p95": percentile(visible_counts, 95),
        "visible_segment_max": max(visible_counts) if visible_counts else None,
        "c103_required_field_counts": dict(c103_required_field_counts),
        "c103_visible_range_filtering_record_count": (
            c103_required_field_counts["is_c103_visible_range_filtering_active"]
        ),
        "c103_visible_range_filtering_active_record_count": (
            c103_visible_range_filtering_state_counts["active"]
        ),
        "c103_visible_range_filtering_state_counts": dict(
            c103_visible_range_filtering_state_counts
        ),
        "visible_subtitle_render_node_count_record_count": len(
            visible_subtitle_render_node_counts
        ),
        "visible_subtitle_render_node_count_sum": int(
            sum(visible_subtitle_render_node_counts)
        ),
        "visible_subtitle_render_node_count_p95": percentile(
            visible_subtitle_render_node_counts,
            95,
        ),
        "visible_subtitle_render_node_count_max": (
            max(visible_subtitle_render_node_counts)
            if visible_subtitle_render_node_counts
            else None
        ),
        "subtitle_render_node_skipped_count_record_count": len(
            subtitle_render_node_skipped_counts
        ),
        "subtitle_render_node_skipped_count_sum": int(
            sum(subtitle_render_node_skipped_counts)
        ),
        "subtitle_render_node_skipped_count_p95": percentile(
            subtitle_render_node_skipped_counts,
            95,
        ),
        "subtitle_render_node_skipped_count_max": (
            max(subtitle_render_node_skipped_counts)
            if subtitle_render_node_skipped_counts
            else None
        ),
        "frame_time_widget_sync_sample_count_record_count": len(
            frame_time_widget_sync_sample_counts
        ),
        "frame_time_widget_sync_sample_count_sum": int(
            sum(frame_time_widget_sync_sample_counts)
        ),
        "frame_time_widget_sync_sample_count_p95": percentile(
            frame_time_widget_sync_sample_counts,
            95,
        ),
        "frame_time_widget_sync_sample_count_max": (
            max(frame_time_widget_sync_sample_counts)
            if frame_time_widget_sync_sample_counts
            else None
        ),
        "c104_required_field_counts": dict(c104_required_field_counts),
        "c104_retained_render_window_state_counts": dict(
            c104_retained_render_window_state_counts
        ),
        "c104_retained_render_window_cache_hit_count": (
            c104_retained_render_window_cache_hit_count
        ),
        "c104_retained_render_window_cache_miss_count": (
            c104_retained_render_window_cache_miss_count
        ),
        "c104_render_window_lower_frame_min": (
            min(c104_render_window_lower_frame_values)
            if c104_render_window_lower_frame_values
            else None
        ),
        "c104_render_window_lower_frame_max": (
            max(c104_render_window_lower_frame_values)
            if c104_render_window_lower_frame_values
            else None
        ),
        "c104_render_window_upper_frame_min": (
            min(c104_render_window_upper_frame_values)
            if c104_render_window_upper_frame_values
            else None
        ),
        "c104_render_window_upper_frame_max": (
            max(c104_render_window_upper_frame_values)
            if c104_render_window_upper_frame_values
            else None
        ),
        "c104_render_window_frame_span_p95": percentile(
            c104_render_window_frame_span_values,
            95,
        ),
        "c104_render_window_frame_span_max": (
            max(c104_render_window_frame_span_values)
            if c104_render_window_frame_span_values
            else None
        ),
        "c104_static_render_signature_unique_count": len(
            c104_static_render_signature_ids
        ),
        "c104_render_packet_stability_key_unique_count": len(
            set(c104_render_packet_stability_keys)
        ),
        "c104_playback_stability_key_change_count": (
            c104_playback_stability_key_change_count
        ),
        "c105_required_field_counts": dict(c105_required_field_counts),
        "c105_text_layout_measurement_record_count": (
            c105_text_layout_measurement_record_count
        ),
        "c105_text_layout_measurement_playback_record_count": (
            c105_text_layout_measurement_playback_record_count
        ),
        "c105_text_layout_measurement_event_counts": dict(
            c105_text_layout_measurement_event_counts
        ),
        "c105_text_measurement_static_block_count_p95": percentile(
            c105_text_measurement_static_block_count_values,
            95,
        ),
        "c105_text_measurement_static_block_count_max": (
            max(c105_text_measurement_static_block_count_values)
            if c105_text_measurement_static_block_count_values
            else None
        ),
        "c105_text_measurement_editing_block_count_p95": percentile(
            c105_text_measurement_editing_block_count_values,
            95,
        ),
        "c105_text_measurement_editing_block_count_max": (
            max(c105_text_measurement_editing_block_count_values)
            if c105_text_measurement_editing_block_count_values
            else None
        ),
        "c105_text_measurement_line_count_p95": percentile(
            c105_text_measurement_line_count_values,
            95,
        ),
        "c105_text_measurement_line_count_max": (
            max(c105_text_measurement_line_count_values)
            if c105_text_measurement_line_count_values
            else None
        ),
        "c105_text_measurement_character_count_p95": percentile(
            c105_text_measurement_character_count_values,
            95,
        ),
        "c105_text_measurement_character_count_max": (
            max(c105_text_measurement_character_count_values)
            if c105_text_measurement_character_count_values
            else None
        ),
        "c105_static_text_equatable_reuse_active_record_count": (
            c105_static_text_equatable_reuse_active_count
        ),
        "c105_measurement_separated_from_packet_reuse_record_count": (
            c105_measurement_separated_from_packet_reuse_count
        ),
        "c115_required_field_counts": dict(c115_required_field_counts),
        "c115_text_measurement_cache_record_count": (
            c115_text_measurement_cache_record_count
        ),
        "c115_text_measurement_cache_playback_record_count": (
            c115_text_measurement_cache_playback_record_count
        ),
        "c115_text_measurement_cache_event_counts": dict(
            c115_text_measurement_cache_event_counts
        ),
        "c115_text_measurement_cache_active_record_count": (
            c115_text_measurement_cache_active_count
        ),
        "c115_text_measurement_cache_hit_count_p95": percentile(
            c115_text_measurement_cache_hit_count_values,
            95,
        ),
        "c115_text_measurement_cache_hit_count_max": (
            c115_cache_hit_count_max
        ),
        "c115_text_measurement_cache_miss_count_p95": percentile(
            c115_text_measurement_cache_miss_count_values,
            95,
        ),
        "c115_text_measurement_cache_miss_count_max": (
            c115_cache_miss_count_max
        ),
        "c115_playback_text_measurement_cache_hit_count_p95": percentile(
            c115_playback_text_measurement_cache_hit_count_values,
            95,
        ),
        "c115_playback_text_measurement_cache_hit_count_max": (
            c115_playback_cache_hit_count_max
        ),
        "c115_playback_text_measurement_cache_miss_count_p95": percentile(
            c115_playback_text_measurement_cache_miss_count_values,
            95,
        ),
        "c115_playback_text_measurement_cache_miss_count_max": (
            c115_playback_cache_miss_count_max
        ),
        "c116_required_field_counts": dict(c116_required_field_counts),
        "c116_retained_static_text_layer_record_count": (
            c116_retained_static_text_layer_record_count
        ),
        "c116_retained_static_text_layer_playback_record_count": (
            c116_retained_static_text_layer_playback_record_count
        ),
        "c116_retained_static_text_layer_event_counts": dict(
            c116_retained_static_text_layer_event_counts
        ),
        "c116_retained_static_text_layer_active_record_count": (
            c116_retained_static_text_layer_active_count
        ),
        "c116_retained_static_text_layer_primitive_count_max": (
            c116_retained_static_text_layer_primitive_count_max
        ),
        "c116_swiftui_static_text_body_count_max": (
            c116_swiftui_static_text_body_count_max
        ),
        "c116_playback_static_text_raster_layer_cache_hit_count_p95": percentile(
            c116_playback_static_text_raster_layer_cache_hit_count_values,
            95,
        ),
        "c116_playback_static_text_raster_layer_cache_hit_count_max": (
            c116_playback_cache_hit_count_max
        ),
        "c116_playback_static_text_raster_layer_cache_miss_count_p95": percentile(
            c116_playback_static_text_raster_layer_cache_miss_count_values,
            95,
        ),
        "c116_playback_static_text_raster_layer_cache_miss_count_max": (
            c116_playback_cache_miss_count_max
        ),
        "c116_playback_static_text_raster_layer_rebuild_count_max": (
            c116_playback_rebuild_count_max
        ),
        "c116_playback_static_text_raster_layer_fallback_render_count_max": (
            c116_playback_fallback_render_count_max
        ),
        "c116_playback_static_text_raster_layer_stability_key_change_count": (
            c116_playback_static_text_raster_layer_stability_key_change_count
        ),
        "c119_required_field_counts": dict(c119_required_field_counts),
        "c119_static_text_surface_cache_record_count": (
            c119_static_text_surface_cache_record_count
        ),
        "c119_static_text_surface_cache_active_record_count": (
            c119_static_text_surface_cache_active_count
        ),
        "c119_static_text_source_tile_count_max": c119_source_tile_count_max,
        "c119_static_text_composited_surface_count_max": (
            c119_composited_surface_count_max
        ),
        "c119_static_text_composited_draw_count_max": (
            c119_composited_draw_count_max
        ),
        "c119_static_text_tile_draw_reduction_count_max": (
            c119_tile_draw_reduction_count_max
        ),
        "c119_static_text_tile_draw_reduction_ratio_max": (
            c119_tile_draw_reduction_ratio_max
        ),
        "c119_playback_static_text_surface_cache_miss_count_max": (
            c119_playback_surface_cache_miss_count_max
        ),
        "c119_playback_static_text_surface_cache_rebuild_count_max": (
            c119_playback_surface_cache_rebuild_count_max
        ),
        "c119_playback_static_text_surface_cache_fallback_render_count_max": (
            c119_playback_surface_cache_fallback_count_max
        ),
        "c119_static_text_surface_stability_key_change_count": (
            c119_static_text_surface_stability_key_change_count
        ),
        "c120_required_field_counts": dict(c120_required_field_counts),
        "c120_viewport_overdraw_record_count": (
            c120_viewport_overdraw_record_count
        ),
        "c120_viewport_overdraw_active_record_count": (
            c120_viewport_overdraw_active_count
        ),
        "c120_viewport_width_max": c120_viewport_width_max,
        "c120_content_width_max": c120_content_width_max,
        "c120_visible_content_width_max": c120_visible_content_width_max,
        "c120_content_to_viewport_width_ratio_max": (
            c120_content_to_viewport_width_ratio_max
        ),
        "c120_full_width_timeline_layer_count_max": (
            c120_full_width_timeline_layer_count_max
        ),
        "c120_full_width_layer_excess_width_max": (
            c120_full_width_layer_excess_width_max
        ),
        "c120_full_width_layer_draw_area_ratio_max": (
            c120_full_width_layer_draw_area_ratio_max
        ),
        "c120_viewport_overdraw_owner_candidate_counts": dict(
            c120_owner_candidate_counts
        ),
        "c120_viewport_overdraw_unknown_candidate_counts": dict(
            c120_unknown_owner_candidate_counts
        ),
        "c121_required_field_counts": dict(c121_required_field_counts),
        "c121_viewport_layer_clipping_record_count": (
            c121_viewport_layer_clipping_record_count
        ),
        "c121_viewport_layer_clipping_active_record_count": (
            c121_viewport_layer_clipping_active_count
        ),
        "c121_viewport_layer_clipping_active_record_ratio": (
            c121_viewport_layer_clipping_active_record_ratio
        ),
        "c121_viewport_layer_origin_x_max": c121_viewport_layer_origin_x_max,
        "c121_viewport_layer_width_max": c121_viewport_layer_width_max,
        "c121_clipped_timeline_layer_count_max": (
            c121_clipped_timeline_layer_count_max
        ),
        "c121_full_width_timeline_layer_count_before_max": (
            c121_full_width_timeline_layer_count_before_max
        ),
        "c121_full_width_timeline_layer_count_after_max": (
            c121_full_width_timeline_layer_count_after_max
        ),
        "c121_layer_width_reduction_ratio_max": (
            c121_layer_width_reduction_ratio_max
        ),
        "c121_viewport_layer_draw_area_ratio_max": (
            c121_viewport_layer_draw_area_ratio_max
        ),
        "c121_full_width_draw_area_reduction_ratio_max": (
            c121_full_width_draw_area_reduction_ratio_max
        ),
        "c121_visible_content_coverage_ratio_min": (
            c121_visible_content_coverage_ratio_min
        ),
        "c121_hit_test_overlay_preserved_count": (
            c121_hit_test_overlay_preserved_count
        ),
        "c121_hit_test_overlay_not_preserved_count": (
            c121_hit_test_overlay_not_preserved_count
        ),
        "c121_viewport_layer_clipping_owner_candidate_counts": dict(
            c121_owner_candidate_counts
        ),
        "c121_viewport_layer_clipping_unknown_candidate_counts": dict(
            c121_unknown_owner_candidate_counts
        ),
        "c122_required_field_counts": dict(c122_required_field_counts),
        "c122_static_canvas_paint_cache_record_count": (
            c122_static_canvas_paint_cache_record_count
        ),
        "c122_static_canvas_paint_cache_active_record_count": (
            c122_static_canvas_paint_cache_active_count
        ),
        "c122_static_canvas_paint_cache_active_record_ratio": (
            c122_static_canvas_paint_cache_active_record_ratio
        ),
        "c122_static_canvas_source_fill_primitive_count_max": (
            c122_static_canvas_source_fill_primitive_count_max
        ),
        "c122_static_canvas_painted_fill_primitive_count_max": (
            c122_static_canvas_painted_fill_primitive_count_max
        ),
        "c122_static_canvas_visible_fill_primitive_count_max": (
            c122_static_canvas_visible_fill_primitive_count_max
        ),
        "c122_static_canvas_fill_paint_reduction_count_max": (
            c122_static_canvas_fill_paint_reduction_count_max
        ),
        "c122_static_canvas_fill_paint_reduction_ratio_max": (
            c122_static_canvas_fill_paint_reduction_ratio_max
        ),
        "c122_playback_static_canvas_source_fill_primitive_count_max": (
            c122_playback_static_canvas_source_fill_primitive_count_max
        ),
        "c122_playback_static_canvas_painted_fill_primitive_count_max": (
            c122_playback_static_canvas_painted_fill_primitive_count_max
        ),
        "c122_playback_static_canvas_cache_hit_count_max": (
            c122_playback_static_canvas_cache_hit_count_max
        ),
        "c122_playback_static_canvas_cache_miss_count_max": (
            c122_playback_static_canvas_cache_miss_count_max
        ),
        "c122_playback_static_canvas_cache_rebuild_count_max": (
            c122_playback_static_canvas_cache_rebuild_count_max
        ),
        "c122_playback_static_canvas_cache_fallback_render_count_max": (
            c122_playback_static_canvas_cache_fallback_render_count_max
        ),
        "c122_static_canvas_cache_stability_key_change_count": (
            c122_static_canvas_cache_stability_key_change_count
        ),
        "c122_static_canvas_paint_cache_owner_candidate_counts": dict(
            c122_owner_candidate_counts
        ),
        "c122_static_canvas_paint_cache_unknown_candidate_counts": dict(
            c122_unknown_owner_candidate_counts
        ),
        "c123_required_field_counts": dict(c123_required_field_counts),
        "c123_viewport_static_canvas_surface_pruning_record_count": (
            c123_viewport_static_canvas_surface_pruning_record_count
        ),
        "c123_viewport_static_canvas_surface_pruning_active_record_count": (
            c123_viewport_static_canvas_surface_pruning_active_count
        ),
        "c123_viewport_static_canvas_surface_pruning_active_record_ratio": (
            c123_viewport_static_canvas_surface_pruning_active_record_ratio
        ),
        "c123_static_canvas_resolved_surface_count_max": (
            c123_static_canvas_resolved_surface_count_max
        ),
        "c123_static_canvas_drawn_surface_count_max": (
            c123_static_canvas_drawn_surface_count_max
        ),
        "c123_static_canvas_pruned_surface_count_max": (
            c123_static_canvas_pruned_surface_count_max
        ),
        "c123_static_canvas_surface_pruned_ratio_max": (
            c123_static_canvas_surface_pruned_ratio_max
        ),
        "c123_playback_static_canvas_resolved_surface_count_max": (
            c123_playback_static_canvas_resolved_surface_count_max
        ),
        "c123_playback_static_canvas_drawn_surface_count_max": (
            c123_playback_static_canvas_drawn_surface_count_max
        ),
        "c123_viewport_static_canvas_surface_pruning_owner_candidate_counts": dict(
            c123_owner_candidate_counts
        ),
        "c123_viewport_static_canvas_surface_pruning_unknown_candidate_counts": dict(
            c123_unknown_owner_candidate_counts
        ),
        "c124_required_field_counts": dict(c124_required_field_counts),
        "c124_viewport_static_text_surface_pruning_record_count": (
            c124_viewport_static_text_surface_pruning_record_count
        ),
        "c124_viewport_static_text_surface_pruning_active_record_count": (
            c124_viewport_static_text_surface_pruning_active_count
        ),
        "c124_viewport_static_text_surface_pruning_active_record_ratio": (
            c124_viewport_static_text_surface_pruning_active_record_ratio
        ),
        "c124_static_text_resolved_surface_count_max": (
            c124_static_text_resolved_surface_count_max
        ),
        "c124_static_text_drawn_surface_count_max": (
            c124_static_text_drawn_surface_count_max
        ),
        "c124_static_text_pruned_surface_count_max": (
            c124_static_text_pruned_surface_count_max
        ),
        "c124_static_text_surface_pruned_ratio_max": (
            c124_static_text_surface_pruned_ratio_max
        ),
        "c124_playback_static_text_resolved_surface_count_max": (
            c124_playback_static_text_resolved_surface_count_max
        ),
        "c124_playback_static_text_drawn_surface_count_max": (
            c124_playback_static_text_drawn_surface_count_max
        ),
        "c124_viewport_static_text_surface_pruning_owner_candidate_counts": dict(
            c124_owner_candidate_counts
        ),
        "c124_viewport_static_text_surface_pruning_unknown_candidate_counts": dict(
            c124_unknown_owner_candidate_counts
        ),
        "c125_required_field_counts": dict(c125_required_field_counts),
        "c125_viewport_static_text_source_pruning_record_count": (
            c125_viewport_static_text_source_pruning_record_count
        ),
        "c125_viewport_static_text_source_pruning_active_record_count": (
            c125_viewport_static_text_source_pruning_active_count
        ),
        "c125_viewport_static_text_source_pruning_active_record_ratio": (
            c125_viewport_static_text_source_pruning_active_record_ratio
        ),
        "c125_static_text_baseline_source_block_count_max": (
            c125_static_text_baseline_source_block_count_max
        ),
        "c125_static_text_prepared_source_block_count_max": (
            c125_static_text_prepared_source_block_count_max
        ),
        "c125_static_text_source_block_skipped_count_max": (
            c125_static_text_source_block_skipped_count_max
        ),
        "c125_static_text_source_block_skipped_ratio_max": (
            c125_static_text_source_block_skipped_ratio_max
        ),
        "c125_static_text_critical_preserved_source_block_count_max": (
            c125_static_text_critical_preserved_source_block_count_max
        ),
        "c125_playback_static_text_baseline_source_block_count_max": (
            c125_playback_static_text_baseline_source_block_count_max
        ),
        "c125_playback_static_text_prepared_source_block_count_max": (
            c125_playback_static_text_prepared_source_block_count_max
        ),
        "c125_viewport_static_text_source_pruning_owner_candidate_counts": dict(
            c125_owner_candidate_counts
        ),
        "c125_viewport_static_text_source_pruning_unknown_candidate_counts": dict(
            c125_unknown_owner_candidate_counts
        ),
        "c132_required_field_counts": dict(c132_required_field_counts),
        "c132_retained_visible_window_layout_cache_record_count": (
            c132_retained_visible_window_layout_cache_record_count
        ),
        "c132_retained_visible_window_layout_cache_active_record_count": (
            c132_retained_visible_window_layout_cache_active_count
        ),
        "c132_retained_visible_window_layout_cache_active_record_ratio": (
            c132_retained_visible_window_layout_cache_active_record_ratio
        ),
        "c132_retained_visible_window_layout_cache_lookup_count_max": (
            c132_retained_visible_window_layout_cache_lookup_count_max
        ),
        "c132_retained_visible_window_layout_cache_hit_count_max": (
            c132_retained_visible_window_layout_cache_hit_count_max
        ),
        "c132_retained_visible_window_layout_cache_miss_count_max": (
            c132_retained_visible_window_layout_cache_miss_count_max
        ),
        "c132_retained_visible_window_layout_cache_hit_record_count": (
            c132_retained_visible_window_layout_cache_hit_record_count
        ),
        "c132_playback_retained_visible_window_layout_cache_hit_record_count": (
            c132_playback_retained_visible_window_layout_cache_hit_record_count
        ),
        "c132_retained_visible_window_layout_cache_block_count_max": (
            c132_retained_visible_window_layout_cache_block_count_max
        ),
        "c132_retained_visible_window_layout_cache_frame_span_max": (
            c132_retained_visible_window_layout_cache_frame_span_max
        ),
        "c132_playback_retained_visible_window_layout_cache_lookup_count_max": (
            c132_playback_retained_visible_window_layout_cache_lookup_count_max
        ),
        "c132_playback_retained_visible_window_layout_cache_hit_count_max": (
            c132_playback_retained_visible_window_layout_cache_hit_count_max
        ),
        "c132_playback_retained_visible_window_layout_cache_miss_count_max": (
            c132_playback_retained_visible_window_layout_cache_miss_count_max
        ),
        "c132_playback_retained_visible_window_layout_cache_block_count_max": (
            c132_playback_retained_visible_window_layout_cache_block_count_max
        ),
        "c132_playback_retained_visible_window_layout_cache_frame_span_max": (
            c132_playback_retained_visible_window_layout_cache_frame_span_max
        ),
        "c117_boundary_required_field_counts": dict(c117_boundary_required_field_counts),
        "c117_render_clock_required_field_counts": dict(
            c117_render_clock_required_field_counts
        ),
        "c117_compositor_required_field_counts": dict(
            c117_compositor_required_field_counts
        ),
        "c117_boundary_position_publish_reducer_record_count": (
            c117_boundary_position_publish_reducer_record_count
        ),
        "c117_boundary_position_publish_reducer_active_record_count": (
            c117_boundary_position_publish_reducer_active_count
        ),
        "c117_boundary_position_publish_attempt_count_max": (
            max(c117_boundary_position_publish_attempt_count_values)
            if c117_boundary_position_publish_attempt_count_values
            else None
        ),
        "c117_boundary_position_publish_suppressed_count_max": (
            c117_boundary_publish_suppressed_count_max
        ),
        "c117_boundary_position_publish_sent_count_max": (
            c117_boundary_publish_sent_count_max
        ),
        "c117_playback_position_publish_count_max": (
            c117_playback_position_publish_count_max
        ),
        "c117_render_clock_surface_record_count": c117_render_clock_surface_record_count,
        "c117_render_clock_surface_active_record_count": (
            c117_render_clock_surface_active_count
        ),
        "c117_timeline_zoom_scale_max": (
            max(c117_timeline_zoom_scale_values)
            if c117_timeline_zoom_scale_values
            else None
        ),
        "c117_content_width_max": (
            max(c117_content_width_values)
            if c117_content_width_values
            else None
        ),
        "c117_render_clock_body_publish_count_max": (
            max(c117_render_clock_body_publish_count_values)
            if c117_render_clock_body_publish_count_values
            else None
        ),
        "c117_render_clock_skipped_by_pixel_threshold_count_max": (
            max(c117_render_clock_skipped_by_pixel_threshold_count_values)
            if c117_render_clock_skipped_by_pixel_threshold_count_values
            else None
        ),
        "c117_render_clock_publish_rate_hz_max": c117_render_clock_publish_rate_max,
        "c117_compositor_record_count": c117_compositor_record_count,
        "c117_compositor_active_record_count": c117_compositor_active_count,
        "c117_static_canvas_draw_count_max": c117_static_canvas_draw_count_max,
        "c117_static_text_tile_draw_count_max": c117_static_text_tile_draw_count_max,
        "c117_dynamic_overlay_draw_count_max": (
            max(c117_dynamic_overlay_draw_count_values)
            if c117_dynamic_overlay_draw_count_values
            else None
        ),
        "c117_localized_playback_overlay_draw_count_max": (
            max(c117_localized_playback_overlay_draw_count_values)
            if c117_localized_playback_overlay_draw_count_values
            else None
        ),
        "c117_compositor_stability_key_change_count": (
            c117_compositor_stability_key_change_count
        ),
        "c117_owner_candidate_counts": dict(c117_owner_candidate_counts),
        "c117_unknown_owner_candidate_counts": dict(c117_unknown_owner_candidate_counts),
        "c118_required_field_counts": dict(c118_required_field_counts),
        "c118_high_zoom_render_clock_budget_record_count": (
            c118_high_zoom_render_clock_budget_record_count
        ),
        "c118_high_zoom_render_clock_budget_active_record_count": (
            c118_high_zoom_render_clock_budget_active_count
        ),
        "c118_render_clock_min_publish_delta_ms_max": (
            max(c118_render_clock_min_publish_delta_ms_values)
            if c118_render_clock_min_publish_delta_ms_values
            else None
        ),
        "c118_render_clock_source_frame_delta_ms_max": (
            max(c118_render_clock_source_frame_delta_ms_values)
            if c118_render_clock_source_frame_delta_ms_values
            else None
        ),
        "c118_render_clock_target_publish_rate_hz_max": (
            max(c118_render_clock_target_publish_rate_values)
            if c118_render_clock_target_publish_rate_values
            else None
        ),
        "c118_render_clock_publish_rate_hz_max": (
            max(c118_render_clock_publish_rate_values)
            if c118_render_clock_publish_rate_values
            else None
        ),
        "c118_render_clock_owner_candidate_counts": dict(
            c118_render_clock_owner_candidate_counts
        ),
        "c118_unknown_owner_candidate_counts": dict(c118_unknown_owner_candidate_counts),
        "c106_required_field_counts": dict(c106_required_field_counts),
        "c106_overlay_ownership_record_count": c106_overlay_ownership_record_count,
        "c106_overlay_ownership_playback_record_count": (
            c106_overlay_ownership_playback_record_count
        ),
        "c106_overlay_ownership_event_counts": dict(
            c106_overlay_ownership_event_counts
        ),
        "c106_overlay_packet_stability_key_unique_count": len(
            set(c106_overlay_packet_stability_keys)
        ),
        "c106_playback_overlay_packet_stability_key_change_count": (
            c106_playback_overlay_packet_stability_key_change_count
        ),
        "c106_dynamic_overlay_count_p95": percentile(
            c106_dynamic_overlay_count_values,
            95,
        ),
        "c106_dynamic_overlay_count_max": (
            max(c106_dynamic_overlay_count_values)
            if c106_dynamic_overlay_count_values
            else None
        ),
        "c106_dynamic_overlay_separated_from_static_signature_record_count": (
            c106_dynamic_overlay_separated_from_static_signature_count
        ),
        "c106_static_packet_ignores_dynamic_overlay_position_record_count": (
            c106_static_packet_ignores_dynamic_overlay_position_count
        ),
        "playhead_time_widget_placement_sample_count": playhead_time_widget_placement_samples,
        "playhead_time_widget_placement_side_counts": dict(playhead_time_widget_side_counts),
        "playhead_widget_width_contract_counts": dict(playhead_widget_width_contract_counts),
        "playhead_widget_position_source_counts": dict(playhead_widget_position_source_counts),
        "playhead_live_projection_visual_position_suppressed_count": (
            playhead_live_projection_visual_position_suppressed_count
        ),
        "playhead_live_projection_lead_px_max": (
            max(playhead_live_projection_lead_px_values)
            if playhead_live_projection_lead_px_values
            else None
        ),
        "playhead_time_widget_origin_x_min": (
            min(playhead_time_widget_origin_x_values)
            if playhead_time_widget_origin_x_values
            else None
        ),
        "playhead_time_widget_origin_x_max": (
            max(playhead_time_widget_origin_x_values)
            if playhead_time_widget_origin_x_values
            else None
        ),
        "playhead_time_widget_width_max": (
            max(playhead_time_widget_width_values)
            if playhead_time_widget_width_values
            else None
        ),
        "playhead_time_widget_measured_width_max": (
            max(playhead_time_widget_measured_width_values)
            if playhead_time_widget_measured_width_values
            else None
        ),
        "playhead_time_widget_applied_width_min": (
            min(playhead_time_widget_applied_width_values)
            if playhead_time_widget_applied_width_values
            else None
        ),
        "playhead_time_widget_applied_below_measured_count": (
            playhead_time_widget_applied_below_measured_count
        ),
        "playhead_time_widget_applied_below_measured_px_max": (
            max(playhead_time_widget_applied_below_measured_deficit_values)
            if playhead_time_widget_applied_below_measured_deficit_values
            else None
        ),
        "playhead_time_widget_out_of_bounds_count": playhead_time_widget_out_of_bounds_count,
        "playhead_time_widget_unexpected_right_side_count": (
            playhead_time_widget_unexpected_right_side_count
        ),
        "playhead_time_widget_overlap_when_space_available_count": (
            playhead_time_widget_overlap_when_space_available_count
        ),
        "playhead_time_widget_min_width_violation_count": (
            playhead_time_widget_min_width_violation_count
        ),
        "subtitle_preview_widget_measured_width_max": (
            max(subtitle_preview_widget_measured_width_values)
            if subtitle_preview_widget_measured_width_values
            else None
        ),
        "subtitle_preview_widget_applied_width_min": (
            min(subtitle_preview_widget_applied_width_values)
            if subtitle_preview_widget_applied_width_values
            else None
        ),
        "subtitle_preview_widget_applied_below_measured_count": (
            subtitle_preview_widget_applied_below_measured_count
        ),
        "subtitle_preview_widget_applied_below_measured_px_max": (
            max(subtitle_preview_widget_applied_below_measured_deficit_values)
            if subtitle_preview_widget_applied_below_measured_deficit_values
            else None
        ),
        "subtitle_preview_widget_min_width_violation_count": (
            subtitle_preview_widget_min_width_violation_count
        ),
        "playhead_line_x_min": (
            min(playhead_line_x_values)
            if playhead_line_x_values
            else None
        ),
        "playhead_line_x_max": (
            max(playhead_line_x_values)
            if playhead_line_x_values
            else None
        ),
        "playhead_handle_center_x_min": (
            min(playhead_handle_center_x_values)
            if playhead_handle_center_x_values
            else None
        ),
        "playhead_handle_center_x_max": (
            max(playhead_handle_center_x_values)
            if playhead_handle_center_x_values
            else None
        ),
        "playhead_handle_center_y_min": (
            min(playhead_handle_center_y_values)
            if playhead_handle_center_y_values
            else None
        ),
        "playhead_handle_center_y_max": (
            max(playhead_handle_center_y_values)
            if playhead_handle_center_y_values
            else None
        ),
        "playhead_grip_center_x_min": (
            min(playhead_grip_center_x_values)
            if playhead_grip_center_x_values
            else None
        ),
        "playhead_grip_center_x_max": (
            max(playhead_grip_center_x_values)
            if playhead_grip_center_x_values
            else None
        ),
        "playhead_grip_center_y_min": (
            min(playhead_grip_center_y_values)
            if playhead_grip_center_y_values
            else None
        ),
        "playhead_grip_center_y_max": (
            max(playhead_grip_center_y_values)
            if playhead_grip_center_y_values
            else None
        ),
        "playhead_grip_resting_center_y_min": (
            min(playhead_grip_resting_center_y_values)
            if playhead_grip_resting_center_y_values
            else None
        ),
        "playhead_grip_resting_center_y_max": (
            max(playhead_grip_resting_center_y_values)
            if playhead_grip_resting_center_y_values
            else None
        ),
        "playhead_handle_line_desync_px_max": (
            max(playhead_handle_line_desync_px_values)
            if playhead_handle_line_desync_px_values
            else None
        ),
        "playhead_grip_line_desync_px_max": (
            max(playhead_grip_line_desync_px_values)
            if playhead_grip_line_desync_px_values
            else None
        ),
        "playhead_handle_y_out_of_rail_count": playhead_handle_y_out_of_rail_count,
        "playhead_grip_detached_while_idle_count": (
            playhead_grip_detached_while_idle_count
        ),
        "c107b_playhead_widget_placement_rate_per_second": c107b_playhead_widget_rate,
        "c107b_playhead_widget_diagnostic_record_count": (
            c107b_playhead_widget_diagnostic_records
        ),
        "c107b_playhead_widget_diagnostic_coalesced_count": (
            c107b_playhead_widget_diagnostic_coalesced_count
        ),
        "c107b_playhead_widget_diagnostic_policy_counts": dict(
            c107b_playhead_widget_diagnostic_policy_counts
        ),
        "subtitle_count_max": subtitle_count_max,
        "paired_subtitle_exists_record_count": paired_subtitle_exists_records,
        "used_paired_subtitle_record_count": used_paired_subtitle_records,
        "subtitle_source_counts": dict(subtitle_source_counts),
        "magnet_snapping_state_counts": dict(magnet_snapping_state_counts),
        "playback_active_subtitle_sync_event_count": playback_active_subtitle_sync_events,
        "c107b_active_subtitle_sync_rate_per_second": c107b_active_subtitle_sync_rate,
        "dense_playback_active_subtitle_sync_event_count": (
            dense_playback_active_subtitle_sync_event_count
        ),
        "dense_playback_active_subtitle_syncs_per_boundary": (
            dense_playback_active_subtitle_syncs_per_boundary
        ),
        "c107b_playback_active_sync_deferred_count": (
            c107b_playback_active_sync_deferred_count
        ),
        "c107b_selection_sync_policy_counts": dict(c107b_selection_sync_policy_counts),
        "playback_subtitle_boundary_crossing_count": playback_subtitle_boundary_crossings,
        "codec_route_record_count": codec_route_records,
        "static_dynamic_render_record_count": static_dynamic_render_records,
        "static_dynamic_render_failure_count": static_dynamic_render_failures,
        "keyboard_hide_event_count": keyboard_hide_events,
        "focus_acquire_event_count": focus_acquire_events,
        "cache_rebuild_event_count": cache_rebuild_events,
        "cache_rebuild_event_counts_by_surface": dict(cache_rebuild_events_by_surface),
        "cache_rebuild_counter_record_count": cache_rebuild_counter_records,
        "playback_cache_rebuild_event_count": playback_cache_rebuild_events,
        "swiftui_publish_event_count": swiftui_publish_events,
        "swiftui_publish_counter_record_count": swiftui_publish_counter_records,
        "active_subtitle_projection_reuse_count": active_subtitle_projection_reuse_count,
        "c127_active_subtitle_sync_diagnostic_record_count": (
            c127_active_subtitle_sync_diagnostic_record_count
        ),
        "c127_active_subtitle_sync_diagnostic_total_count": (
            c127_active_subtitle_sync_diagnostic_total_count
        ),
        "c127_active_subtitle_sync_diagnostic_full_payload_count": (
            c127_active_subtitle_sync_diagnostic_full_payload_count
        ),
        "c127_active_subtitle_sync_diagnostic_compact_payload_count": (
            c127_active_subtitle_sync_diagnostic_compact_payload_count
        ),
        "c127_active_subtitle_boundary_crossing_count": (
            c127_active_subtitle_boundary_crossing_count
        ),
        "c127_active_subtitle_sync_diagnostic_payload_counts": dict(
            c127_active_subtitle_sync_diagnostic_payload_counts
        ),
        "c128_required_field_counts": dict(c128_required_field_counts),
        "c128_playback_boundary_snapshot_record_count": (
            c128_playback_boundary_snapshot_record_count
        ),
        "c128_playback_boundary_snapshot_active_record_count": (
            c128_playback_boundary_snapshot_active_record_count
        ),
        "c128_playback_boundary_snapshot_event_counts": dict(
            c128_playback_boundary_snapshot_event_counts
        ),
        "is_c128_playback_boundary_snapshot_active": (
            c128_playback_boundary_snapshot_active_record_count > 0
        ),
        "c128_playback_boundary_snapshot_hit_count": (
            c128_playback_boundary_snapshot_hit_count
        ),
        "c128_playback_boundary_snapshot_miss_count": (
            c128_playback_boundary_snapshot_miss_count
        ),
        "c128_playback_boundary_snapshot_hit_ratio": (
            c128_playback_boundary_snapshot_hit_ratio
        ),
        "c128_playback_boundary_snapshot_steady_reuse_count": (
            c128_playback_boundary_snapshot_steady_reuse_count
        ),
        "c128_playback_boundary_snapshot_fast_path_ratio": (
            c128_playback_boundary_snapshot_fast_path_ratio
        ),
        "c128_playback_boundary_snapshot_boundary_count": (
            c128_playback_boundary_snapshot_boundary_count
        ),
        "c128_playback_boundary_snapshot_lookup_ms_max": (
            c128_playback_boundary_snapshot_lookup_ms_max
        ),
        "c129_required_field_counts": dict(c129_required_field_counts),
        "c129_playback_deferral_record_count": c129_playback_deferral_record_count,
        "c129_playback_deferral_active_record_count": (
            c129_playback_deferral_active_record_count
        ),
        "c129_playback_deferral_event_counts": dict(
            c129_playback_deferral_event_counts
        ),
        "is_c129_playback_deferral_active": (
            c129_playback_deferral_active_record_count > 0
        ),
        "c129_playback_snap_candidate_refresh_deferred_count": (
            c129_playback_snap_candidate_refresh_deferred_count
        ),
        "c129_playback_cache_invalidation_deferred_count": (
            c129_playback_cache_invalidation_deferred_count
        ),
        "c129_playback_boundary_analysis_deferred_count": (
            c129_playback_boundary_analysis_deferred_count
        ),
        "playback_position_publish_count": playback_position_publish_count,
        "playback_position_publish_skip_count": playback_position_publish_skip_count,
        "c107b_deferred_selected_subtitle_change_count": (
            c107b_deferred_selected_subtitle_change_count
        ),
        "c107b_selected_subtitle_publish_count": c107b_selected_subtitle_publish_count,
        "c107b_pending_deferred_selected_subtitle_record_count": (
            c107b_pending_deferred_selected_subtitle_record_count
        ),
        "c108_boundary_transaction_window_ms": c108_window_ms,
        "c108_boundary_transaction_count": c108_boundary_count,
        "c108_boundary_identity_record_count": c108_boundary_identity_record_count,
        "c108_boundary_transition_kind_counts": dict(c108_transition_kind_counts),
        "c108_boundary_nearby_counts": c108_nearby_counts,
        "c108_boundary_nearby_ratios": c108_nearby_ratios,
        "c108_boundary_missing_nearby_counts": c108_missing_nearby_counts,
        "c108_boundary_cpu_nearby_p95_percent": c108_boundary_cpu_nearby_p95,
        "c108_boundary_tick_skip_nearby_max": c108_boundary_tick_skip_nearby_max,
        "c108_boundary_display_tick_skip_nearby_max": (
            max(c108_display_tick_skip_nearby_values)
            if c108_display_tick_skip_nearby_values
            else None
        ),
        "c108_boundary_swiftui_publish_nearby_max": (
            c108_boundary_swiftui_publish_nearby_max
        ),
        "c108_boundary_playback_position_publish_nearby_max": (
            c108_boundary_playback_position_publish_nearby_max
        ),
        "c108_boundary_dropped_video_frames_nearby_total": (
            sum(c108_dropped_video_frame_nearby_values)
            if c108_dropped_video_frame_nearby_values
            else None
        ),
        "boundary_stress_window_ms": c108_window_ms,
        "boundary_stress_boundary_count": c108_boundary_count,
        "boundary_stress_tick_skip_burst_max": boundary_stress_tick_skip_burst_max,
        "boundary_stress_playback_position_publish_count_max": (
            boundary_stress_playback_position_publish_count_max
        ),
        "boundary_stress_cpu_p95_percent": boundary_stress_cpu_p95,
        "c109_boundary_reducer_window_ms": c108_window_ms,
        "c109_boundary_reducer_transaction_count": c108_boundary_count,
        "c109_playback_position_coalescing_active_record_count": (
            c109_playback_position_coalescing_active_records
        ),
        "c109_playback_position_publish_interval_ms_p95": percentile(
            c109_playback_position_publish_interval_ms_values,
            95,
        ),
        "c109_playback_position_publish_coalesced_count": (
            c109_playback_position_publish_coalesced_count
        ),
        "c109_boundary_position_publish_coalesced_count": (
            c109_boundary_position_publish_coalesced_count
        ),
        "c109_boundary_playback_position_publish_count_max": (
            c109_boundary_playback_position_publish_count_max
        ),
        "c109_boundary_playback_position_publish_count_p95": (
            c109_boundary_playback_position_publish_count_p95
        ),
        "c109_boundary_tick_skip_burst_max": c109_boundary_tick_skip_burst_max,
        "c109_boundary_tick_skip_burst_p95": c109_boundary_tick_skip_burst_p95,
        "c110_required_field_counts": dict(c110_required_field_counts),
        "c110_localized_boundary_visual_transaction_record_count": (
            c110_localized_visual_transaction_record_count
        ),
        "c110_localized_boundary_visual_transaction_active_record_count": (
            c110_localized_visual_transaction_active_count
        ),
        "c110_boundary_visual_transaction_kind_counts": dict(
            c110_boundary_visual_transaction_kind_counts
        ),
        "c110_active_highlight_previous_next_cell_identity_record_count": (
            c110_previous_next_cell_identity_record_count
        ),
        "c110_active_highlight_localized_update_count_sum": int(
            sum(c110_active_highlight_localized_update_count_values)
        ),
        "c110_active_highlight_localized_update_count_max": (
            max(c110_active_highlight_localized_update_count_values)
            if c110_active_highlight_localized_update_count_values
            else None
        ),
        "c110_boundary_visual_transaction_cell_update_count_p95": percentile(
            c110_boundary_visual_transaction_cell_update_count_values,
            95,
        ),
        "c110_boundary_visual_transaction_cell_update_count_max": (
            max(c110_boundary_visual_transaction_cell_update_count_values)
            if c110_boundary_visual_transaction_cell_update_count_values
            else None
        ),
        "c110_video_state_whole_surface_invalidation_count_sum": int(
            sum(c110_video_state_whole_surface_invalidation_count_values)
        ),
        "c110_video_state_whole_surface_invalidation_count_max": (
            max(c110_video_state_whole_surface_invalidation_count_values)
            if c110_video_state_whole_surface_invalidation_count_values
            else None
        ),
        "c110_boundary_localized_visual_transaction_nearby_count": (
            c110_boundary_localized_visual_transaction_nearby_count
        ),
        "c110_boundary_localized_visual_transaction_nearby_ratio": (
            c110_boundary_localized_visual_transaction_nearby_ratio
        ),
        "c110_boundary_active_highlight_localized_update_count_max": (
            c110_boundary_active_highlight_localized_update_count_max
        ),
        "c110_boundary_localized_cell_update_count_max": (
            c110_boundary_localized_cell_update_count_max
        ),
        "c110_boundary_whole_surface_video_state_invalidation_count_max": (
            c110_boundary_whole_surface_invalidation_count_max
        ),
        "c111_required_field_counts": dict(c111_required_field_counts),
        "c111_root_active_subtitle_suppression_record_count": (
            c111_root_active_subtitle_suppression_record_count
        ),
        "c111_root_active_subtitle_suppression_active_record_count": (
            c111_root_active_subtitle_suppression_active_count
        ),
        "c111_root_active_subtitle_publish_count_sum": int(
            sum(c111_root_active_subtitle_publish_count_values)
        ),
        "c111_root_active_subtitle_publish_count_max": (
            max(c111_root_active_subtitle_publish_count_values)
            if c111_root_active_subtitle_publish_count_values
            else None
        ),
        "c111_root_active_subtitle_publish_suppressed_count_sum": int(
            sum(c111_root_active_subtitle_publish_suppressed_count_values)
        ),
        "c111_root_active_subtitle_publish_suppressed_count_max": (
            max(c111_root_active_subtitle_publish_suppressed_count_values)
            if c111_root_active_subtitle_publish_suppressed_count_values
            else None
        ),
        "c111_visual_transaction_bus_publish_count_sum": int(
            sum(c111_visual_transaction_bus_publish_count_values)
        ),
        "c111_visual_transaction_bus_publish_count_max": (
            max(c111_visual_transaction_bus_publish_count_values)
            if c111_visual_transaction_bus_publish_count_values
            else None
        ),
        "c111_localized_playback_bus_event_count_sum": int(
            sum(c111_visual_transaction_bus_publish_count_values)
        ),
        "c111_localized_playback_bus_event_count_max": (
            max(c111_visual_transaction_bus_publish_count_values)
            if c111_visual_transaction_bus_publish_count_values
            else None
        ),
        "c111_snap_state_counts": dict(c111_snap_state_counts),
        "c111_snap_tick_budget_ms_p95": percentile(
            c111_snap_tick_budget_ms_values,
            95,
        ),
        "c111_snap_tick_budget_ms_max": (
            max(c111_snap_tick_budget_ms_values)
            if c111_snap_tick_budget_ms_values
            else None
        ),
        "c111_snap_on_tick_budget_ms_p95": percentile(
            c111_snap_on_tick_budget_ms_values,
            95,
        ),
        "c111_snap_on_tick_budget_ms_max": (
            max(c111_snap_on_tick_budget_ms_values)
            if c111_snap_on_tick_budget_ms_values
            else None
        ),
        "c111_snap_off_tick_budget_ms_p95": percentile(
            c111_snap_off_tick_budget_ms_values,
            95,
        ),
        "c111_snap_off_tick_budget_ms_max": (
            max(c111_snap_off_tick_budget_ms_values)
            if c111_snap_off_tick_budget_ms_values
            else None
        ),
        "c111_boundary_near_visual_transaction_count_sum": int(
            sum(c111_boundary_near_visual_transaction_count_values)
        ),
        "c111_boundary_near_visual_transaction_count_max": (
            max(c111_boundary_near_visual_transaction_count_values)
            if c111_boundary_near_visual_transaction_count_values
            else None
        ),
        "c111_boundary_snap_cpu_cause_nearby_count": (
            c111_boundary_snap_cpu_cause_nearby_count
        ),
        "c111_boundary_snap_cpu_cause_nearby_ratio": (
            c111_boundary_snap_cpu_cause_nearby_ratio
        ),
        "c111_boundary_root_active_subtitle_publish_count_max": (
            c111_boundary_root_active_subtitle_publish_count_max
        ),
        "c111_boundary_root_active_subtitle_publish_suppressed_count_max": (
            c111_boundary_root_active_subtitle_publish_suppressed_count_max
        ),
        "c111_boundary_visual_transaction_bus_publish_count_max": (
            c111_boundary_visual_transaction_bus_publish_count_max
        ),
        "c111_boundary_localized_playback_bus_event_count_max": (
            c111_boundary_visual_transaction_bus_publish_count_max
        ),
        "c111_boundary_snap_tick_budget_ms_max": c111_boundary_snap_tick_budget_ms_max,
        "c111_boundary_near_visual_transaction_count_nearby_max": (
            c111_boundary_near_visual_transaction_count_max
        ),
        "c112_required_field_counts": dict(c112_required_field_counts),
        "c112_boundary_cpu_owner_selection_record_count": (
            c112_boundary_cpu_owner_selection_record_count
        ),
        "c112_boundary_cpu_owner_selection_active_record_count": (
            c112_boundary_cpu_owner_selection_active_count
        ),
        "c112_boundary_cpu_owner_candidate_counts": dict(
            c112_boundary_cpu_owner_candidate_counts
        ),
        "c112_boundary_cpu_owner_unknown_candidate_counts": dict(
            c112_boundary_cpu_owner_unknown_candidate_counts
        ),
        "c112_display_tick_skip_expected_count": c112_display_tick_skip_expected_count,
        "c112_display_tick_skip_unexpected_count": c112_display_tick_skip_unexpected_count,
        "c112_boundary_owner_selection_nearby_count": (
            c112_boundary_owner_selection_nearby_count
        ),
        "c112_boundary_owner_selection_nearby_ratio": (
            c112_boundary_owner_selection_nearby_ratio
        ),
        "c112_display_link_tick_rate_hz_p95": percentile(
            c112_display_link_tick_rate_values,
            95,
        ),
        "c112_visual_publish_rate_hz_p95": percentile(
            c112_visual_publish_rate_values,
            95,
        ),
        "c112_target_visual_publish_rate_hz_p95": percentile(
            c112_target_visual_publish_rate_values,
            95,
        ),
        "c112_observed_tick_skip_ratio_p95": percentile(
            c112_observed_tick_skip_ratio_values,
            95,
        ),
        "c112_expected_tick_skip_ratio_p95": percentile(
            c112_expected_tick_skip_ratio_values,
            95,
        ),
        "c112_expected_tick_skip_ratio_max": c112_expected_tick_skip_ratio_max,
        "c112_observed_tick_skip_ratio_max": c112_observed_tick_skip_ratio_max,
        "c112_tick_skip_burst_expected_by_pixel_threshold": (
            c112_tick_skip_burst_expected_by_pixel_threshold
        ),
        "c112_publish_delta_target_ms_p95": percentile(
            c112_publish_delta_target_ms_values,
            95,
        ),
        "c112_boundary_tick_skip_burst_count_p95": percentile(
            c112_boundary_tick_skip_burst_count_values,
            95,
        ),
        "c112_boundary_tick_skip_burst_count_max": (
            max(c112_boundary_tick_skip_burst_count_values)
            if c112_boundary_tick_skip_burst_count_values
            else None
        ),
        "c112_boundary_tick_skip_burst_nearby_p95": percentile(
            c112_boundary_tick_skip_burst_nearby_values,
            95,
        ),
        "c112_boundary_tick_skip_burst_nearby_max": (
            c112_boundary_tick_skip_burst_nearby_max
        ),
        "c112_boundary_overlay_fanout_count_p95": percentile(
            c112_overlay_fanout_count_values,
            95,
        ),
        "c112_boundary_overlay_fanout_count_max": (
            max(c112_overlay_fanout_count_values)
            if c112_overlay_fanout_count_values
            else None
        ),
        "c112_boundary_overlay_fanout_nearby_p95": percentile(
            c112_boundary_overlay_fanout_nearby_values,
            95,
        ),
        "c112_boundary_overlay_fanout_nearby_max": (
            c112_boundary_overlay_fanout_nearby_max
        ),
        "c112_boundary_visible_density_count_p95": percentile(
            c112_visible_density_count_values,
            95,
        ),
        "c112_boundary_visible_density_count_max": (
            max(c112_visible_density_count_values)
            if c112_visible_density_count_values
            else None
        ),
        "c112_boundary_visible_density_nearby_p95": percentile(
            c112_boundary_visible_density_nearby_values,
            95,
        ),
        "c112_boundary_visible_density_nearby_max": (
            c112_boundary_visible_density_nearby_max
        ),
        "c113_required_field_counts": dict(c113_required_field_counts),
        "c113_visible_density_primitive_pressure_record_count": (
            c113_visible_density_primitive_pressure_record_count
        ),
        "c113_visible_density_primitive_pressure_active_record_count": (
            c113_visible_density_primitive_pressure_active_count
        ),
        "c113_visible_density_primitive_pressure_owner_candidate_counts": dict(
            c113_owner_candidate_counts
        ),
        "c113_visible_density_primitive_pressure_unknown_candidate_counts": dict(
            c113_unknown_owner_candidate_counts
        ),
        "c113_boundary_primitive_pressure_nearby_count": (
            c113_boundary_primitive_pressure_nearby_count
        ),
        "c113_boundary_primitive_pressure_nearby_ratio": (
            c113_boundary_primitive_pressure_nearby_ratio
        ),
        "c113_visible_density_count_p95": percentile(
            c113_visible_density_count_values,
            95,
        ),
        "c113_visible_density_count_max": (
            max(c113_visible_density_count_values)
            if c113_visible_density_count_values
            else None
        ),
        "c113_boundary_visible_density_nearby_p95": percentile(
            c113_boundary_visible_density_nearby_values,
            95,
        ),
        "c113_boundary_visible_density_nearby_max": (
            c113_boundary_visible_density_nearby_max
        ),
        "c113_static_primitive_count_p95": percentile(
            c113_static_primitive_count_values,
            95,
        ),
        "c113_static_primitive_count_max": (
            max(c113_static_primitive_count_values)
            if c113_static_primitive_count_values
            else None
        ),
        "c113_boundary_static_primitive_nearby_p95": percentile(
            c113_boundary_static_primitive_nearby_values,
            95,
        ),
        "c113_boundary_static_primitive_nearby_max": (
            c113_boundary_static_primitive_nearby_max
        ),
        "c113_dynamic_primitive_count_p95": percentile(
            c113_dynamic_primitive_count_values,
            95,
        ),
        "c113_dynamic_primitive_count_max": (
            max(c113_dynamic_primitive_count_values)
            if c113_dynamic_primitive_count_values
            else None
        ),
        "c113_boundary_dynamic_primitive_nearby_p95": percentile(
            c113_boundary_dynamic_primitive_nearby_values,
            95,
        ),
        "c113_boundary_dynamic_primitive_nearby_max": (
            c113_boundary_dynamic_primitive_nearby_max
        ),
        "c113_primitive_pressure_score_p95": percentile(
            c113_primitive_pressure_score_values,
            95,
        ),
        "c113_primitive_pressure_score_max": (
            max(c113_primitive_pressure_score_values)
            if c113_primitive_pressure_score_values
            else None
        ),
        "c113_boundary_primitive_pressure_score_nearby_p95": percentile(
            c113_boundary_primitive_pressure_score_nearby_values,
            95,
        ),
        "c113_boundary_primitive_pressure_score_nearby_max": (
            c113_boundary_primitive_pressure_score_nearby_max
        ),
        "c113_primitive_pressure_violation_count_sum": int(
            sum(c113_primitive_pressure_violation_count_values)
        ),
        "c113_primitive_pressure_violation_count_max": (
            max(c113_primitive_pressure_violation_count_values)
            if c113_primitive_pressure_violation_count_values
            else None
        ),
        "c113_boundary_primitive_pressure_violation_nearby_max": (
            c113_boundary_primitive_pressure_violation_nearby_max
        ),
        "c114_required_field_counts": dict(c114_required_field_counts),
        "c114_dense_subtitle_track_primitive_reducer_record_count": (
            c114_dense_subtitle_track_primitive_reducer_record_count
        ),
        "c114_dense_subtitle_track_primitive_reducer_active_record_count": (
            c114_dense_subtitle_track_primitive_reducer_active_count
        ),
        "c114_dense_subtitle_track_primitive_reducer_owner_candidate_counts": dict(
            c114_owner_candidate_counts
        ),
        "c114_dense_subtitle_track_primitive_reducer_unknown_candidate_counts": dict(
            c114_unknown_owner_candidate_counts
        ),
        "c114_boundary_primitive_reducer_nearby_count": (
            c114_boundary_primitive_reducer_nearby_count
        ),
        "c114_boundary_primitive_reducer_nearby_ratio": (
            c114_boundary_primitive_reducer_nearby_ratio
        ),
        "c114_interactive_primitive_reduction_count_p95": percentile(
            c114_interactive_primitive_reduction_count_values,
            95,
        ),
        "c114_interactive_primitive_reduction_count_max": (
            max(c114_interactive_primitive_reduction_count_values)
            if c114_interactive_primitive_reduction_count_values
            else None
        ),
        "c114_boundary_interactive_primitive_reduction_nearby_p95": percentile(
            c114_boundary_interactive_primitive_reduction_nearby_values,
            95,
        ),
        "c114_boundary_interactive_primitive_reduction_nearby_max": (
            c114_boundary_interactive_primitive_reduction_nearby_max
        ),
        "c114_chrome_primitive_reduction_count_p95": percentile(
            c114_chrome_primitive_reduction_count_values,
            95,
        ),
        "c114_chrome_primitive_reduction_count_max": (
            max(c114_chrome_primitive_reduction_count_values)
            if c114_chrome_primitive_reduction_count_values
            else None
        ),
        "c114_boundary_chrome_primitive_reduction_nearby_p95": percentile(
            c114_boundary_chrome_primitive_reduction_nearby_values,
            95,
        ),
        "c114_boundary_chrome_primitive_reduction_nearby_max": (
            c114_boundary_chrome_primitive_reduction_nearby_max
        ),
        "c114_reduced_static_primitive_count_p95": percentile(
            c114_reduced_static_primitive_count_values,
            95,
        ),
        "c114_reduced_static_primitive_count_max": (
            max(c114_reduced_static_primitive_count_values)
            if c114_reduced_static_primitive_count_values
            else None
        ),
        "c114_boundary_reduced_static_primitive_nearby_p95": percentile(
            c114_boundary_reduced_static_primitive_nearby_values,
            95,
        ),
        "c114_boundary_reduced_static_primitive_nearby_max": (
            c114_boundary_reduced_static_primitive_nearby_max
        ),
        "c114_static_primitive_pressure_reduction_count_p95": percentile(
            c114_static_primitive_pressure_reduction_count_values,
            95,
        ),
        "c114_static_primitive_pressure_reduction_count_max": (
            max(c114_static_primitive_pressure_reduction_count_values)
            if c114_static_primitive_pressure_reduction_count_values
            else None
        ),
        "c114_boundary_static_primitive_pressure_reduction_nearby_p95": percentile(
            c114_boundary_static_primitive_pressure_reduction_nearby_values,
            95,
        ),
        "c114_boundary_static_primitive_pressure_reduction_nearby_max": (
            c114_boundary_static_primitive_pressure_reduction_nearby_max
        ),
        "c114_reduced_static_primitive_pressure_score_p95": percentile(
            c114_reduced_static_primitive_pressure_score_values,
            95,
        ),
        "c114_reduced_static_primitive_pressure_score_max": (
            max(c114_reduced_static_primitive_pressure_score_values)
            if c114_reduced_static_primitive_pressure_score_values
            else None
        ),
        "c114_boundary_reduced_static_primitive_pressure_score_nearby_p95": percentile(
            c114_boundary_reduced_static_primitive_pressure_score_nearby_values,
            95,
        ),
        "c114_boundary_reduced_static_primitive_pressure_score_nearby_max": (
            c114_boundary_reduced_static_primitive_pressure_score_nearby_max
        ),
        "c114_hit_test_only_primitive_count_p95": percentile(
            c114_hit_test_only_primitive_count_values,
            95,
        ),
        "c114_hit_test_only_primitive_count_max": (
            max(c114_hit_test_only_primitive_count_values)
            if c114_hit_test_only_primitive_count_values
            else None
        ),
        "c114_input_hit_test_primitive_count_p95": percentile(
            c114_input_hit_test_primitive_count_values,
            95,
        ),
        "c114_input_hit_test_primitive_count_max": (
            max(c114_input_hit_test_primitive_count_values)
            if c114_input_hit_test_primitive_count_values
            else None
        ),
        "c114_input_hit_test_coverage_count_p95": percentile(
            c114_input_hit_test_coverage_count_values,
            95,
        ),
        "c114_input_hit_test_coverage_count_max": (
            max(c114_input_hit_test_coverage_count_values)
            if c114_input_hit_test_coverage_count_values
            else None
        ),
        "c114_input_hit_test_preservation_violation_count_sum": int(
            sum(c114_input_hit_test_preservation_violation_count_values)
        ),
        "c114_input_hit_test_preservation_violation_count_max": (
            max(c114_input_hit_test_preservation_violation_count_values)
            if c114_input_hit_test_preservation_violation_count_values
            else None
        ),
        "c114_primitive_reducer_violation_count_sum": int(
            sum(c114_primitive_reducer_violation_count_values)
        ),
        "c114_primitive_reducer_violation_count_max": (
            max(c114_primitive_reducer_violation_count_values)
            if c114_primitive_reducer_violation_count_values
            else None
        ),
        "c114_boundary_primitive_reducer_violation_nearby_max": (
            c114_boundary_primitive_reducer_violation_nearby_max
        ),
        "c137_track_hit_test_overlay_record_count": (
            c137_track_hit_test_overlay_record_count
        ),
        "c137_track_hit_test_overlay_active_record_count": (
            c137_track_hit_test_overlay_active_count
        ),
        "c137_track_hit_test_overlay_owner_candidate_counts": dict(
            c137_track_hit_test_overlay_owner_candidate_counts
        ),
        "c137_track_hit_test_overlay_unknown_owner_candidate_counts": dict(
            c137_track_hit_test_overlay_unknown_owner_candidate_counts
        ),
        "c137_track_hit_test_overlay_primitive_count_p95": percentile(
            c137_track_hit_test_overlay_primitive_count_values,
            95,
        ),
        "c137_track_hit_test_overlay_primitive_count_max": (
            max(c137_track_hit_test_overlay_primitive_count_values)
            if c137_track_hit_test_overlay_primitive_count_values
            else None
        ),
        "c137_track_hit_test_overlay_target_count_max": (
            max(c137_track_hit_test_overlay_target_count_values)
            if c137_track_hit_test_overlay_target_count_values
            else None
        ),
        "c137_input_hit_test_primitive_reduction_count_max": (
            max(c137_input_hit_test_primitive_reduction_count_values)
            if c137_input_hit_test_primitive_reduction_count_values
            else None
        ),
        "debug_av_only_cpu_probe_tick_count": debug_av_only_cpu_probe_tick_count,
        "timeline_playback_tick_coalescing_budget_record_count": timeline_playback_tick_coalescing_budget_records,
        "timeline_playback_tick_skip_count": timeline_playback_tick_skip_count,
        "timeline_playback_tick_dispatch_count": timeline_playback_tick_dispatch_count,
        "timeline_playback_display_tick_skip_count": timeline_playback_display_tick_skip_count,
        "timeline_playback_display_tick_dispatch_count": timeline_playback_display_tick_dispatch_count,
        "timeline_playback_source_sync_skip_count": timeline_playback_source_sync_skip_count,
        "stt_prewarm_started_count": stt_prewarm_started_count,
        "stt_prewarm_completed_count": stt_prewarm_completed_count,
        "stt_prewarm_window_count": len(stt_prewarm_windows),
        "stt_prewarm_lifecycle_window_count": stt_prewarm_lifecycle_window_count,
        "stt_prewarm_recognition_prepare_window_count": (
            stt_prewarm_recognition_prepare_window_count
        ),
        "input_session_counts": dict(input_sessions),
        "touch_latency_record_count": len(touch_latency_values),
        "input_touch_trackpad_latency_record_count": len(touch_latency_values),
        "touch_latency_kind_counts": dict(touch_latency_kind_counts),
        "input_touch_trackpad_latency_counts_by_kind": dict(touch_latency_kind_counts),
        "touch_latency_p50_ms": percentile(touch_latency_values, 50),
        "touch_latency_p95_ms": percentile(touch_latency_values, 95),
        "touch_latency_max_ms": max(touch_latency_values) if touch_latency_values else None,
        "touch_down_to_first_preview_p50_ms": percentile(touch_first_preview_values, 50),
        "touch_down_to_first_preview_p95_ms": touch_first_preview_p95,
        "touch_down_to_first_preview_max_ms": max(touch_first_preview_values) if touch_first_preview_values else None,
        "input_touch_trackpad_first_preview_count": len(touch_first_preview_values),
        "input_touch_trackpad_first_preview_p50_ms": percentile(touch_first_preview_values, 50),
        "input_touch_trackpad_first_preview_p95_ms": touch_first_preview_p95,
        "input_touch_trackpad_first_preview_max_ms": max(touch_first_preview_values) if touch_first_preview_values else None,
        "input_touch_trackpad_first_mode_lock_count": len(touch_mode_lock_values),
        "input_touch_trackpad_first_mode_lock_p50_ms": percentile(touch_mode_lock_values, 50),
        "input_touch_trackpad_first_mode_lock_p95_ms": touch_mode_lock_p95,
        "input_touch_trackpad_first_mode_lock_max_ms": max(touch_mode_lock_values) if touch_mode_lock_values else None,
        "gesture_intent_lock_p50_ms": percentile(touch_mode_lock_values, 50),
        "gesture_intent_lock_p95_ms": touch_mode_lock_p95,
        "gesture_intent_lock_max_ms": max(touch_mode_lock_values) if touch_mode_lock_values else None,
        "touch_latency_breakdown_p50_ms": {
            key: percentile(values, 50)
            for key, values in sorted(touch_latency_breakdown_values.items())
        },
        "touch_latency_breakdown_p95_ms": {
            key: percentile(values, 95)
            for key, values in sorted(touch_latency_breakdown_values.items())
        },
        "touch_latency_breakdown_max_ms": {
            key: max(values) if values else None
            for key, values in sorted(touch_latency_breakdown_values.items())
        },
        "two_finger_first_decision_counts": dict(two_finger_first_decision_counts),
        "two_finger_locked_decision_counts": dict(two_finger_locked_decision_counts),
        "two_finger_first_blocking_condition_counts": dict(
            two_finger_first_blocking_condition_counts
        ),
        "two_finger_locked_condition_failure_counts": dict(
            two_finger_locked_condition_failure_counts
        ),
        "touch_trackpad_sample_count": touch_trackpad_samples,
        "touch_coalesced_count_sum": touch_coalesced_count_sum,
        "touch_coalesced_count_max": touch_coalesced_count_max,
        "touch_predicted_count_sum": touch_predicted_count_sum,
        "touch_predicted_count_max": touch_predicted_count_max,
        "input_touch_trackpad_drag_summary_record_count": touch_drag_summary_records,
        "touch_drag_summary_record_count": touch_drag_summary_records,
        "touch_move_to_visual_p50_ms": percentile(
            touch_drag_summary_move_to_visual_values,
            50,
        ),
        "touch_move_to_visual_p95_ms": percentile(
            touch_drag_summary_move_to_visual_values,
            95,
        ),
        "touch_move_to_visual_max_ms": (
            max(touch_drag_summary_move_to_visual_values)
            if touch_drag_summary_move_to_visual_values
            else None
        ),
        "touch_visual_callback_gap_p50_ms": percentile(
            touch_drag_summary_visual_callback_gap_values,
            50,
        ),
        "touch_visual_callback_gap_p95_ms": percentile(
            touch_drag_summary_visual_callback_gap_values,
            95,
        ),
        "touch_visual_callback_gap_max_ms": (
            max(touch_drag_summary_visual_callback_gap_values)
            if touch_drag_summary_visual_callback_gap_values
            else None
        ),
        "touch_drag_summary_sample_rate_p50_hz": percentile(
            touch_drag_summary_sample_rate_values,
            50,
        ),
        "touch_drag_summary_sample_rate_p95_hz": percentile(
            touch_drag_summary_sample_rate_values,
            95,
        ),
        "touch_drag_summary_coalesced_touch_total": touch_drag_summary_coalesced_total,
        "touch_drag_summary_predicted_touch_total": touch_drag_summary_predicted_total,
        "touch_drag_summary_model_commit_total": touch_drag_summary_model_commit_total,
        "touch_drag_summary_model_commit_max": touch_drag_summary_model_commit_max,
        "touch_drag_summary_snap_lookup_total": touch_drag_summary_snap_lookup_total,
        "touch_drag_summary_snap_lookup_ms_max": (
            max(touch_drag_summary_snap_lookup_ms_values)
            if touch_drag_summary_snap_lookup_ms_values
            else None
        ),
        "touch_drag_summary_render_rebuild_total": touch_drag_summary_render_rebuild_total,
        "touch_drag_summary_swiftui_publish_total": touch_drag_summary_swiftui_publish_total,
        "touch_drag_summary_detail_field_counts": dict(touch_drag_summary_detail_field_counts),
        "touch_drag_summary_missing_current_session_marker_count": (
            touch_drag_summary_missing_current_session_marker
        ),
        "touch_drag_summary_window_count": len(touch_drag_summary_windows),
        "touch_drag_summary_missing_window_duration_count": (
            touch_drag_summary_missing_window_duration
        ),
        "touch_drag_summary_non_touch_input_kind_count": (
            touch_drag_summary_non_touch_input_kind
        ),
        "input_touch_trackpad_surface_state_record_count": (
            touch_trackpad_surface_state_records
        ),
        "touch_trackpad_surface_state_counts": dict(
            touch_trackpad_surface_state_counts
        ),
        "touch_trackpad_surface_disable_reason_counts": dict(
            touch_trackpad_surface_disable_reason_counts
        ),
        "touch_trackpad_surface_hit_testing_enabled_count": (
            touch_trackpad_surface_hit_testing_enabled_count
        ),
        "touch_trackpad_surface_two_finger_slice_enabled_count": (
            touch_trackpad_surface_two_finger_slice_enabled_count
        ),
        "touch_trackpad_surface_latest_state": touch_trackpad_surface_latest_state,
        "touch_trackpad_surface_latest_disable_reason": (
            touch_trackpad_surface_latest_disable_reason
        ),
        "touch_trackpad_physical_slice_missing_hint": (
            touch_trackpad_physical_slice_missing_hint
        ),
        "touch_drag_render_packet_sample_count": touch_drag_render_packet_sample_count,
        "touch_drag_retained_render_window_state_counts": dict(
            touch_drag_retained_render_window_state_counts
        ),
        "touch_drag_retained_render_cache_hit_count": (
            touch_drag_retained_render_cache_hit_count
        ),
        "touch_drag_retained_render_cache_miss_count": (
            touch_drag_retained_render_cache_miss_count
        ),
        "touch_drag_retained_layout_cache_hit_count": (
            touch_drag_retained_layout_cache_hit_count
        ),
        "touch_drag_retained_leaf_no_publish_count": (
            touch_drag_retained_leaf_no_publish_count
        ),
        "touch_drag_render_packet_stability_key_unique_count": len(
            touch_drag_render_packet_stability_keys
        ),
        "touch_window_counts_by_kind_and_playback_state": dict(
            touch_window_counts_by_kind_and_playback_state
        ),
        "touch_window_latency_record_counts_by_kind_and_playback_state": dict(
            touch_window_latency_record_counts_by_kind_and_playback_state
        ),
        "touch_window_first_preview_p95_ms_by_kind_and_playback_state": (
            percentile_map(touch_window_first_preview_values_by_kind_and_playback_state, 95)
        ),
        "touch_window_move_to_visual_p95_ms_by_kind_and_playback_state": (
            percentile_map(touch_window_move_to_visual_values_by_kind_and_playback_state, 95)
        ),
        "touch_window_render_packet_sample_counts_by_kind_and_playback_state": dict(
            touch_window_render_packet_sample_counts_by_kind_and_playback_state
        ),
        "touch_window_retained_render_cache_hit_counts_by_kind_and_playback_state": dict(
            touch_window_retained_render_cache_hit_counts_by_kind_and_playback_state
        ),
        "touch_window_retained_leaf_no_publish_counts_by_kind_and_playback_state": dict(
            touch_window_retained_leaf_no_publish_counts_by_kind_and_playback_state
        ),
        "xcui_multitouch_record_count": xcui_multitouch_record_count,
        "xcui_multitouch_two_or_more_touch_count": (
            xcui_multitouch_two_or_more_touch_count
        ),
        "xcui_multitouch_mode_counts": dict(xcui_multitouch_mode_counts),
        "xcui_multitouch_pinch_mode_count": xcui_multitouch_pinch_mode_count,
        "xcui_multitouch_pinch_latency_count": xcui_multitouch_pinch_latency_count,
        "xcui_multitouch_pinch_drag_summary_count": (
            xcui_multitouch_pinch_drag_summary_count
        ),
        "xcui_multitouch_pinch_model_commit_count": (
            xcui_multitouch_pinch_model_commit_count
        ),
        "xcui_subtitle_boundary_handle_drag_count": xcui_subtitle_boundary_handle_drag_count,
        "xcui_subtitle_boundary_handle_drag_phase_counts": dict(
            xcui_subtitle_boundary_handle_drag_phase_counts
        ),
        "xcui_subtitle_boundary_handle_drag_handle_kind_counts": dict(
            xcui_subtitle_boundary_handle_drag_handle_kind_counts
        ),
        "xcui_subtitle_boundary_handle_drag_edge_counts": dict(
            xcui_subtitle_boundary_handle_drag_edge_counts
        ),
        "xcui_subtitle_boundary_handle_drag_nonzero_translation_count": (
            xcui_subtitle_boundary_handle_drag_nonzero_translation_count
        ),
        "xcui_subtitle_boundary_handle_drag_target_changed_count": (
            xcui_subtitle_boundary_handle_drag_target_changed_count
        ),
        "xcui_trackpad_two_finger_slice_mode_count": xcui_trackpad_two_finger_slice_mode_count,
        "xcui_trackpad_two_finger_slice_visual_count": xcui_trackpad_two_finger_slice_visual_count,
        "xcui_trackpad_two_finger_slice_requested_count": (
            xcui_trackpad_two_finger_slice_requested_count
        ),
        "xcui_trackpad_two_finger_slice_drag_summary_count": (
            xcui_trackpad_two_finger_slice_drag_summary_count
        ),
        "xcui_trackpad_two_finger_slice_model_commit_count": (
            xcui_trackpad_two_finger_slice_model_commit_count
        ),
        "xcui_trackpad_two_finger_slice_physical_source_count": (
            xcui_trackpad_two_finger_slice_physical_source_count
        ),
        "xcui_trackpad_two_finger_slice_replay_source_count": (
            xcui_trackpad_two_finger_slice_replay_source_count
        ),
        "xcui_trackpad_two_finger_slice_replay_mode_count": (
            xcui_trackpad_two_finger_slice_replay_mode_count
        ),
        "xcui_trackpad_two_finger_slice_replay_visual_count": (
            xcui_trackpad_two_finger_slice_replay_visual_count
        ),
        "xcui_trackpad_two_finger_slice_replay_requested_count": (
            xcui_trackpad_two_finger_slice_replay_requested_count
        ),
        "xcui_trackpad_two_finger_slice_replay_drag_summary_count": (
            xcui_trackpad_two_finger_slice_replay_drag_summary_count
        ),
        "xcui_trackpad_two_finger_slice_replay_model_commit_count": (
            xcui_trackpad_two_finger_slice_replay_model_commit_count
        ),
        "timeline_visible_follow_sample_count": timeline_visible_follow_sample_count,
        "timeline_visible_follow_finished_count": timeline_visible_follow_finished_count,
        "timeline_visible_follow_source_counts": dict(timeline_visible_follow_source_counts),
        "timeline_visible_follow_phase_counts": dict(timeline_visible_follow_phase_counts),
        "timeline_visible_follow_dispatch_p50_ms": percentile(
            timeline_visible_follow_dispatch_values,
            50,
        ),
        "timeline_visible_follow_dispatch_p95_ms": percentile(
            timeline_visible_follow_dispatch_values,
            95,
        ),
        "timeline_visible_follow_dispatch_max_ms": timeline_visible_follow_dispatch_max,
        "timeline_visible_follow_focus_mismatch_count": (
            timeline_visible_follow_focus_mismatch_count
        ),
        "timeline_visible_follow_scroll_source_mismatch_count": (
            timeline_visible_follow_scroll_source_mismatch_count
        ),
        "xcui_touch_keyboard_text_changed_count": xcui_text_changed_count,
        "xcui_touch_keyboard_text_changed_accessibility_ids": dict(
            xcui_text_changed_accessibility_ids
        ),
        "xcui_touch_keyboard_trackpad_text_editing_drag_summary_count": (
            xcui_trackpad_text_editing_drag_summary_count
        ),
        "xcui_touch_keyboard_timeline_trackpad_visible_follow_count": (
            xcui_timeline_trackpad_visible_follow_count
        ),
        "xcui_touch_keyboard_trackpad_sensitivity_contract_counts": dict(
            xcui_trackpad_sensitivity_contract_counts
        ),
        "xcui_touch_keyboard_hide_dismiss_count": xcui_keyboard_hide_dismiss_count,
        "stt_prewarm_touch_overlap_count": len(stt_prewarm_touch_overlap_values),
        "stt_prewarm_touch_overlap_total_ms": sum(stt_prewarm_touch_overlap_values),
        "stt_prewarm_touch_overlap_max_ms": stt_prewarm_touch_overlap_max,
        "stt_prewarm_touch_overlap_required_min_ms": (
            args.min_stt_prewarm_touch_overlap_ms
        ),
        "input_editor_selected_subtitle_change_count": editor_selected_subtitle_change_count,
        "input_editor_selected_subtitle_change_source_counts": dict(
            editor_selected_subtitle_change_source_counts
        ),
        "input_editor_selected_subtitle_change_phase_counts": dict(
            editor_selected_subtitle_change_phase_counts
        ),
        "input_editor_selected_subtitle_change_flush_policy_counts": dict(
            editor_selected_subtitle_change_flush_policy_counts
        ),
        "playback_batched_selected_subtitle_change_count": (
            playback_batched_selected_subtitle_change_count
        ),
        "boundary_adjustment_summary_record_count": boundary_adjustment_summary_records,
        "nle_boundary_recomputation_summary_record_count": boundary_adjustment_summary_records,
        "subtitle_boundary_drag_adjustment_summary_record_count": boundary_adjustment_summary_records,
        "boundary_adjustment_update_total": boundary_adjustment_update_total,
        "boundary_adjusted_frame_ranges_total": boundary_adjusted_frame_ranges_total,
        "boundary_adjusted_frame_ranges_total_ms": boundary_adjusted_frame_ranges_total_ms,
        "boundary_adjusted_frame_ranges_max_ms": (
            max(boundary_adjusted_frame_ranges_max_ms_values)
            if boundary_adjusted_frame_ranges_max_ms_values
            else None
        ),
        "boundary_adjusted_rows_total": boundary_adjusted_rows_total,
        "boundary_adjusted_rows_total_ms": boundary_adjusted_rows_total_ms,
        "boundary_adjusted_rows_max_ms": (
            max(boundary_adjusted_rows_max_ms_values)
            if boundary_adjusted_rows_max_ms_values
            else None
        ),
        "boundary_recomputation_max_ms": boundary_recomputation_max_ms,
        "boundary_diagnostic_emission_count_record_count": (
            boundary_diagnostic_emission_count_records
        ),
        "boundary_diagnostic_emission_count_total": (
            boundary_diagnostic_emission_count_total
        ),
        "boundary_diagnostic_emission_count_max": (
            max(boundary_diagnostic_emission_count_values)
            if boundary_diagnostic_emission_count_values
            else None
        ),
        "boundary_frame_ranges_by_id_total": boundary_frame_ranges_by_id_total,
        "boundary_base_fields_total": boundary_base_fields_total,
        "boundary_snap_candidate_cache_build_total": boundary_snap_candidate_cache_build_total,
        "boundary_snap_candidate_cache_reuse_total": boundary_snap_candidate_cache_reuse_total,
        "boundary_snap_candidate_cache_candidate_count_max": (
            max(boundary_snap_candidate_cache_candidate_count_values)
            if boundary_snap_candidate_cache_candidate_count_values
            else None
        ),
        "boundary_snap_candidate_cache_cut_candidate_count_max": (
            max(boundary_snap_candidate_cache_cut_candidate_count_values)
            if boundary_snap_candidate_cache_cut_candidate_count_values
            else None
        ),
        "boundary_snap_candidate_cache_owner_counts": dict(
            boundary_snap_candidate_cache_owner_counts
        ),
        "boundary_preview_changed_total": boundary_preview_changed_total,
        "boundary_preview_schedule_total": boundary_preview_schedule_total,
        "stale_touch_latency_record_count": stale_touch_latency_records,
        "stale_touch_drag_summary_record_count": stale_touch_drag_summary_records,
        "session_mismatch_touch_latency_record_count": session_mismatch_touch_latency_records,
        "session_mismatch_touch_drag_summary_record_count": (
            session_mismatch_touch_drag_summary_records
        ),
        "excluded_touch_latency_record_count": (
            stale_touch_latency_records + session_mismatch_touch_latency_records
        ),
        "excluded_touch_drag_summary_record_count": (
            stale_touch_drag_summary_records + session_mismatch_touch_drag_summary_records
        ),
        "failures": failures,
    }

    print(json.dumps(summary, ensure_ascii=False, sort_keys=True, indent=2))
    print(
        "nle_device_timeline_summary "
        f"session={summary['automation_session_id']} "
        f"backend={summary['backend_counts']} "
        f"display_fps_max={summary['display_fps_max']} "
        f"source_fps_max={summary['source_fps_max']} "
        f"observer_fps_max={summary['observer_fps_max']} "
        f"playback_samples={playback_samples} "
        f"subtitle_count_max={summary['subtitle_count_max']} "
        f"boundary_crossings={playback_subtitle_boundary_crossings} "
        f"cpu_p95={summary['cpu_p95_percent']} "
        f"frame_drop_count={len(drop_values)} "
        f"codec_route_records={codec_route_records}",
        file=sys.stderr,
    )
    if failures:
        return 5
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
