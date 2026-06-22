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
            AutomationLogger.shared.log(
                "timeline_render_packet_sample",
                fields: [
                    "render_backend": .string(packet.backend.rawValue),
                    "display_hz": .int(packet.metrics.displayHz),
                    "visible_segment_count": .int(packet.metrics.visibleSegmentCount),
                    "swiftui_node_count_estimate": .int(packet.metrics.swiftUIOverlayNodeEstimate),
                    "current_frame": .int(packet.currentFrame),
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
