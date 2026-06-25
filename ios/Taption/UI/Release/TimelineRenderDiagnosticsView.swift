import QuartzCore
import UIKit
import SwiftUI

struct TimelineRenderDiagnosticsView: UIViewRepresentable {
    let packet: TimelineRenderPacket

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.isHidden = true
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.record(packet)
    }

    final class Coordinator {
        private var lastSignature: TimelineRenderDiagnosticsSignature?
        private var lastLogUptime: TimeInterval = 0
        private let interval: TimeInterval = 2.0

        func record(_ packet: TimelineRenderPacket) {
            let signature = TimelineRenderDiagnosticsSignature(packet)
            let previousSignature = lastSignature
            let now = CACurrentMediaTime()
            guard signature != lastSignature || now - lastLogUptime >= interval else { return }
            lastSignature = signature
            lastLogUptime = now
            let effectiveUIKitInputOverlay = TimelineRenderPerformanceTuning.effectiveSubtitleTrackUsesUIKitInputOverlay(
                for: packet.backend,
                requestedUsesUIKitInputOverlay: TimelineRenderPerformanceTuning.usesUIKitTimelineInputOverlay,
                usesMetalBoundaryHandleChrome: TimelineRenderPerformanceTuning.usesMetalBoundaryHandleChrome
            )
            let tailRect = packet.playhead.rects.first { $0.role == .playheadTail }?.rect
            let visibleGapSegmentCount = packet.segments.filter(\.isGap).count
            let restoredVisibleSegmentCount = packet.segments.filter(\.isRestoredLastEdited).count
            let boundaryInputTargetCount = packet.boundaryInputTargets.count
            let arrowTargetCount = packet.boundaryInputTargets.filter { $0.kind == .arrow }.count
            let movingModeArrowTargetCount = packet.boundaryInputTargets.filter {
                $0.kind == .arrow && $0.allowsMovingMode
            }.count
            let diamondTargetCount = packet.boundaryInputTargets.filter { $0.kind == .diamond }.count
            let dashedSegmentCount = packet.segments.filter(\.usesDashedStroke).count
            let selectedSegmentCount = packet.segments.filter(\.isSelected).count
            let editingSegmentCount = packet.segments.filter(\.isEditing).count
            let boundaryAdjustedSegmentCount = packet.segments.filter(\.isBoundaryDragAdjusted).count
            let overlappingSegmentCount = packet.segments.filter(\.isOverlapping).count
            let underfilledSegmentCount = packet.segments.filter { $0.rect.minX > 0.5 }.count
            let leadingOverflowSegmentCount = packet.segments.filter { $0.rect.minX < -0.5 }.count
            let trailingOverflowSegmentCount = packet.segments.filter {
                $0.rect.maxX > packet.layout.viewportWidth + 0.5
            }.count
            AutomationLogger.shared.log(
                "timeline_render_packet_sample",
                fields: [
                    "render_backend": .string(packet.backend.rawValue),
                    "display_hz": .int(packet.metrics.displayHz),
                    "playback_render_fps_cap": .int(TimelineRenderPerformanceTuning.playbackRenderFPSCap),
                    "uikit_input_overlay_enabled": .bool(effectiveUIKitInputOverlay),
                    "metal_boundary_handle_chrome_enabled": .bool(TimelineRenderPerformanceTuning.usesMetalBoundaryHandleChrome),
                    "subtitle_track_2d_renderer_enabled": .bool(TimelineRenderPerformanceTuning.usesSubtitleTrack2DRenderer(for: packet.backend)),
                    "metal_subtitle_segment_primitives_enabled": .bool(TimelineRenderPerformanceTuning.usesMetalSubtitleSegmentPrimitives(for: packet.backend)),
                    "on_demand_handles_enabled": .bool(TimelineRenderPerformanceTuning.usesOnDemandTimelineHandleMounting),
                    "on_demand_chrome_overlays_enabled": .bool(TimelineRenderPerformanceTuning.usesOnDemandTimelineChromeOverlays),
                    "render_only_drag_preview_enabled": .bool(TimelineRenderPerformanceTuning.usesRenderOnlySubtitleDragPreview),
                    "visible_segment_count": .int(packet.metrics.visibleSegmentCount),
                    "visible_gap_segment_count": .int(visibleGapSegmentCount),
                    "restored_last_edited_visible": .bool(restoredVisibleSegmentCount > 0),
                    "restored_last_edited_visible_segment_count": .int(restoredVisibleSegmentCount),
                    "dashed_segment_count": .int(dashedSegmentCount),
                    "selected_segment_count": .int(selectedSegmentCount),
                    "editing_segment_count": .int(editingSegmentCount),
                    "boundary_adjusted_segment_count": .int(boundaryAdjustedSegmentCount),
                    "overlapping_segment_count": .int(overlappingSegmentCount),
                    "leading_overflow_segment_count": .int(leadingOverflowSegmentCount),
                    "trailing_overflow_segment_count": .int(trailingOverflowSegmentCount),
                    "underfilled_segment_count": .int(underfilledSegmentCount),
                    "boundary_input_target_count": .int(boundaryInputTargetCount),
                    "arrow_target_count": .int(arrowTargetCount),
                    "moving_mode_arrow_target_count": .int(movingModeArrowTargetCount),
                    "diamond_target_count": .int(diamondTargetCount),
                    "swiftui_node_count_estimate": .int(packet.metrics.swiftUIOverlayNodeEstimate),
                    "current_frame": .int(packet.currentFrame),
                    "viewport_width": .double(Double(packet.layout.viewportWidth)),
                    "content_width": .double(Double(packet.layout.contentWidth)),
                    "content_offset_x": .double(Double(packet.layout.contentOffsetX)),
                    "playhead_content_x": .double(Double(packet.playhead.contentX)),
                    "playhead_viewport_x": .double(Double(packet.playhead.viewportX)),
                    "playhead_visible": .bool(packet.playhead.isVisible),
                    "playhead_tail_height": .double(Double(tailRect?.height ?? 0)),
                    "playhead_tail_min_y": .double(Double(tailRect?.minY ?? 0)),
                    "playhead_tail_max_y": .double(Double(tailRect?.maxY ?? 0)),
                    "status": .string("diagnostic")
                ]
            )
            AutomationLogger.shared.log(
                "timeline_ui_state_trace",
                fields: [
                    "trace_schema_version": .int(1),
                    "screen": .string("editor"),
                    "screen_mode": .string("editor"),
                    "interaction_mode": .string(packet.interactionMode.rawValue),
                    "render_backend": .string(packet.backend.rawValue),
                    "uikit_input_overlay_enabled": .bool(effectiveUIKitInputOverlay),
                    "metal_boundary_handle_chrome_enabled": .bool(TimelineRenderPerformanceTuning.usesMetalBoundaryHandleChrome),
                    "subtitle_track_2d_renderer_enabled": .bool(TimelineRenderPerformanceTuning.usesSubtitleTrack2DRenderer(for: packet.backend)),
                    "metal_subtitle_segment_primitives_enabled": .bool(TimelineRenderPerformanceTuning.usesMetalSubtitleSegmentPrimitives(for: packet.backend)),
                    "signature_changed": .bool(previousSignature != nil && previousSignature != signature),
                    "previous_signature": .string(previousSignature?.traceDescription ?? ""),
                    "current_signature": .string(signature.traceDescription),
                    "visible_segment_count": .int(packet.metrics.visibleSegmentCount),
                    "visible_gap_segment_count": .int(visibleGapSegmentCount),
                    "dashed_segment_count": .int(dashedSegmentCount),
                    "selected_segment_count": .int(selectedSegmentCount),
                    "editing_segment_count": .int(editingSegmentCount),
                    "boundary_adjusted_segment_count": .int(boundaryAdjustedSegmentCount),
                    "overlapping_segment_count": .int(overlappingSegmentCount),
                    "leading_overflow_segment_count": .int(leadingOverflowSegmentCount),
                    "trailing_overflow_segment_count": .int(trailingOverflowSegmentCount),
                    "underfilled_segment_count": .int(underfilledSegmentCount),
                    "boundary_input_target_count": .int(boundaryInputTargetCount),
                    "arrow_target_count": .int(arrowTargetCount),
                    "moving_mode_arrow_target_count": .int(movingModeArrowTargetCount),
                    "diamond_target_count": .int(diamondTargetCount),
                    "playhead_visible": .bool(packet.playhead.isVisible),
                    "playhead_tail_height": .double(Double(tailRect?.height ?? 0)),
                    "playhead_tail_min_y": .double(Double(tailRect?.minY ?? 0)),
                    "playhead_tail_max_y": .double(Double(tailRect?.maxY ?? 0)),
                    "viewport_width": .double(Double(packet.layout.viewportWidth)),
                    "content_width": .double(Double(packet.layout.contentWidth)),
                    "content_offset_x": .double(Double(packet.layout.contentOffsetX)),
                    "playhead_viewport_x": .double(Double(packet.playhead.viewportX)),
                    "status": .string("diagnostic")
                ]
            )
            if let previousSignature, previousSignature != signature {
                AutomationLogger.shared.log(
                    "timeline_packet_invalidation_trace",
                    fields: [
                        "trace_schema_version": .int(1),
                        "screen": .string("editor"),
                        "render_backend": .string(packet.backend.rawValue),
                        "old_fingerprint": .string(previousSignature.traceDescription),
                        "new_fingerprint": .string(signature.traceDescription),
                        "invalidation_reason": .string("diagnostics_signature_changed"),
                        "visible_range_hash": .string(
                            "offset\(signature.contentOffsetBucket)|frame\(signature.currentFrameBucket)"
                        ),
                        "segment_count": .int(packet.segments.count),
                        "visible_segment_count": .int(packet.metrics.visibleSegmentCount),
                        "static_geometry_rebuilt": .bool(true),
                        "primitive_cache_hit": .bool(false),
                        "primitive_cache_miss": .bool(true),
                        "status": .string("diagnostic")
                    ]
                )
            }
            AutomationLogger.shared.log(
                "timeline_render_cadence_trace",
                fields: [
                    "trace_schema_version": .int(1),
                    "screen": .string("editor"),
                    "render_backend": .string(packet.backend.rawValue),
                    "source_tick": .string("timeline_render_diagnostics_update"),
                    "coalesced": .bool(false),
                    "playhead_only_update": .bool(
                        previousSignature?.contentOffsetBucket == signature.contentOffsetBucket
                            && previousSignature?.visibleSegmentCount == signature.visibleSegmentCount
                    ),
                    "viewport_changed": .bool(previousSignature?.contentOffsetBucket != signature.contentOffsetBucket),
                    "packet_changed": .bool(previousSignature != signature),
                    "draw_requested": .bool(true),
                    "draw_committed": .bool(false),
                    "display_hz": .int(packet.metrics.displayHz),
                    "fps_cap": .int(TimelineRenderPerformanceTuning.playbackRenderFPSCap),
                    "status": .string("diagnostic")
                ]
            )
            AutomationLogger.shared.log(
                "timeline_interaction_state_trace",
                fields: [
                    "trace_schema_version": .int(1),
                    "screen": .string("editor"),
                    "screen_mode": .string("editor"),
                    "interaction_kind": .string(packet.interactionMode.rawValue),
                    "phase": .string("diagnostic_sample"),
                    "segment_id": .string(""),
                    "edge": .string(""),
                    "drag_sequence_id": .string(""),
                    "touch_sequence_id": .string(""),
                    "preview_active": .bool(boundaryAdjustedSegmentCount > 0),
                    "input_event_count": .int(boundaryInputTargetCount),
                    "reset_count_since_begin": .int(0),
                    "boundary_input_target_count": .int(boundaryInputTargetCount),
                    "arrow_target_count": .int(arrowTargetCount),
                    "diamond_target_count": .int(diamondTargetCount),
                    "dashed_segment_count": .int(dashedSegmentCount),
                    "status": .string("diagnostic")
                ]
            )
        }
    }
}

private struct TimelineRenderDiagnosticsSignature: Equatable {
    let backend: TimelineRenderBackend
    let displayHz: Int
    let visibleSegmentCount: Int
    let swiftUINodeCountEstimate: Int
    let contentOffsetBucket: Int
    let currentFrameBucket: Int

    init(_ packet: TimelineRenderPacket) {
        backend = packet.backend
        displayHz = packet.metrics.displayHz
        visibleSegmentCount = packet.metrics.visibleSegmentCount
        swiftUINodeCountEstimate = packet.metrics.swiftUIOverlayNodeEstimate
        contentOffsetBucket = Int((Double(packet.layout.contentOffsetX) * 10).rounded())
        currentFrameBucket = packet.currentFrame / 30
    }

    var traceDescription: String {
        [
            backend.rawValue,
            "hz\(displayHz)",
            "segments\(visibleSegmentCount)",
            "nodes\(swiftUINodeCountEstimate)",
            "offset\(contentOffsetBucket)",
            "frame\(currentFrameBucket)"
        ].joined(separator: "|")
    }
}
