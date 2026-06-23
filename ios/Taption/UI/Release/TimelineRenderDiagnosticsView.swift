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
            let now = CACurrentMediaTime()
            guard signature != lastSignature || now - lastLogUptime >= interval else { return }
            lastSignature = signature
            lastLogUptime = now
            let tailRect = packet.playhead.rects.first { $0.role == .playheadTail }?.rect
            AutomationLogger.shared.log(
                "timeline_render_packet_sample",
                fields: [
                    "render_backend": .string(packet.backend.rawValue),
                    "display_hz": .int(packet.metrics.displayHz),
                    "playback_render_fps_cap": .int(TimelineRenderPerformanceTuning.playbackRenderFPSCap),
                    "uikit_input_overlay_enabled": .bool(TimelineRenderPerformanceTuning.usesUIKitTimelineInputOverlay),
                    "on_demand_handles_enabled": .bool(TimelineRenderPerformanceTuning.usesOnDemandTimelineHandleMounting),
                    "on_demand_chrome_overlays_enabled": .bool(TimelineRenderPerformanceTuning.usesOnDemandTimelineChromeOverlays),
                    "render_only_drag_preview_enabled": .bool(TimelineRenderPerformanceTuning.usesRenderOnlySubtitleDragPreview),
                    "visible_segment_count": .int(packet.metrics.visibleSegmentCount),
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
        }
    }
}

private struct TimelineRenderDiagnosticsSignature: Equatable {
    let backend: TimelineRenderBackend
    let displayHz: Int
    let visibleSegmentCount: Int
    let swiftUINodeCountEstimate: Int
    let currentFrameBucket: Int

    init(_ packet: TimelineRenderPacket) {
        backend = packet.backend
        displayHz = packet.metrics.displayHz
        visibleSegmentCount = packet.metrics.visibleSegmentCount
        swiftUINodeCountEstimate = packet.metrics.swiftUIOverlayNodeEstimate
        currentFrameBucket = packet.currentFrame / 30
    }
}
