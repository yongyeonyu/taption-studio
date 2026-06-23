import QuartzCore
import SwiftUI
import UIKit

struct TimelineInputOverlayView: UIViewRepresentable {
    let packet: TimelineRenderPacket
    let coordinateSpace: TimelineInputRouter.CoordinateSpace
    let onPreviewChanged: (TimelineInputOverlayPreview?) -> Void
    var onCapturedInput: (TimelineInputOverlayPreview) -> Void = { _ in }

    func makeUIView(context: Context) -> TimelineInputOverlayUIView {
        TimelineInputOverlayUIView()
    }

    func updateUIView(_ uiView: TimelineInputOverlayUIView, context: Context) {
        uiView.packet = packet
        uiView.inputCoordinateSpace = coordinateSpace
        uiView.onPreviewChanged = onPreviewChanged
        uiView.onCapturedInput = onCapturedInput
    }

    static func dismantleUIView(_ uiView: TimelineInputOverlayUIView, coordinator: ()) {
        uiView.onPreviewChanged(nil)
        uiView.onCapturedInput = { _ in }
        uiView.cancelActiveTouch(reason: "dismantle")
    }
}

struct TimelineInputOverlayPreview: Equatable {
    enum Phase: String, Equatable {
        case began
        case moved
        case ended
        case cancelled
    }

    let phase: Phase
    let actualLocation: CGPoint
    let coalescedPreviewLocation: CGPoint
    let predictedPreviewLocation: CGPoint?
    let coordinateSpace: TimelineInputRouter.CoordinateSpace
    let target: TimelineInputHitTarget
    let previewTarget: TimelineInputHitTarget
    let predictedTarget: TimelineInputHitTarget?
    let commitLocation: CGPoint
    let commitUsesActualLocation: Bool
}

struct TimelineInputOverlayPlayheadRoute: Equatable {
    let frame: Int
    let finished: Bool
    let updatesScrubFrame: Bool
    let isMovementActive: Bool
    let startsNavigation: Bool
}

enum TimelineInputOverlayPlayheadRoutingPolicy {
    static func route(
        preview: TimelineInputOverlayPreview,
        layout: TimelineViewportLayout,
        totalFrames: Int
    ) -> TimelineInputOverlayPlayheadRoute? {
        guard preview.target == .playhead else { return nil }
        let location = preview.commitUsesActualLocation
            ? preview.commitLocation
            : preview.coalescedPreviewLocation
        let viewportPoint = TimelineInputRouter.viewportPoint(
            from: location,
            coordinateSpace: preview.coordinateSpace,
            layout: layout
        )
        let frame = layout.frame(atViewportX: viewportPoint.x, totalFrames: totalFrames)
        switch preview.phase {
        case .began:
            return TimelineInputOverlayPlayheadRoute(
                frame: frame,
                finished: false,
                updatesScrubFrame: true,
                isMovementActive: true,
                startsNavigation: true
            )
        case .moved:
            return TimelineInputOverlayPlayheadRoute(
                frame: frame,
                finished: false,
                updatesScrubFrame: true,
                isMovementActive: true,
                startsNavigation: false
            )
        case .ended:
            return TimelineInputOverlayPlayheadRoute(
                frame: frame,
                finished: true,
                updatesScrubFrame: true,
                isMovementActive: false,
                startsNavigation: false
            )
        case .cancelled:
            return TimelineInputOverlayPlayheadRoute(
                frame: frame,
                finished: true,
                updatesScrubFrame: false,
                isMovementActive: false,
                startsNavigation: false
            )
        }
    }
}

enum TimelineInputPreviewPrimitiveFactory {
    static func guidePrimitives(
        preview: TimelineInputOverlayPreview?,
        topY: CGFloat,
        bottomY: CGFloat
    ) -> [TimelineRenderRectPrimitive] {
        guard let preview,
              preview.phase == .began || preview.phase == .moved else {
            return []
        }
        var primitives = verticalGuidePrimitives(
            xPosition: preview.coalescedPreviewLocation.x,
            topY: topY,
            bottomY: bottomY,
            role: .inputCoalescedPreviewGuide,
            color: TimelineRenderColor(red: 0.15, green: 0.85, blue: 1.0, alpha: 0.52)
        )
        if let predictedPreviewLocation = preview.predictedPreviewLocation {
            primitives += verticalGuidePrimitives(
                xPosition: predictedPreviewLocation.x,
                topY: topY,
                bottomY: bottomY,
                role: .inputPredictedPreviewGuide,
                color: TimelineRenderColor(red: 1.0, green: 0.86, blue: 0.16, alpha: 0.36)
            )
        }
        return primitives
    }

    private static func verticalGuidePrimitives(
        xPosition: CGFloat,
        topY: CGFloat,
        bottomY: CGFloat,
        role: TimelineRenderPrimitiveRole,
        color: TimelineRenderColor
    ) -> [TimelineRenderRectPrimitive] {
        let height = max(1, bottomY - topY)
        let lineWidth: CGFloat = 2
        return [
            TimelineRenderRectPrimitive(
                role: role,
                rect: CGRect(x: xPosition - lineWidth / 2, y: topY, width: lineWidth, height: height),
                fill: color
            )
        ]
    }
}

final class TimelineInputOverlayUIView: UIView {
    var packet: TimelineRenderPacket?
    var inputCoordinateSpace: TimelineInputRouter.CoordinateSpace = .viewport
    var onPreviewChanged: (TimelineInputOverlayPreview?) -> Void = { _ in }
    var onCapturedInput: (TimelineInputOverlayPreview) -> Void = { _ in }
    private var activeTouchStartedAt: CFTimeInterval?
    private var activeCapturedTarget: TimelineInputHitTarget?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        isMultipleTouchEnabled = false
        isExclusiveTouch = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        guard let packet else { return false }
        let router = TimelineInputRouter(packet: packet)
        let target = router.hitTest(point, coordinateSpace: inputCoordinateSpace)
        return TimelineInputRouter.overlayCaptureDecision(
            for: target,
            interactionMode: packet.interactionMode
        ) == .capture
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        activeTouchStartedAt = CACurrentMediaTime()
        logTouchPhase(.began, touches: touches, event: event, commitUsesActualLocation: false)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        logTouchPhase(.moved, touches: touches, event: event, commitUsesActualLocation: false)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        logTouchPhase(.ended, touches: touches, event: event, commitUsesActualLocation: true)
        onPreviewChanged(nil)
        activeTouchStartedAt = nil
        activeCapturedTarget = nil
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        logTouchPhase(.cancelled, touches: touches, event: event, commitUsesActualLocation: true)
        onPreviewChanged(nil)
        activeTouchStartedAt = nil
        activeCapturedTarget = nil
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            cancelActiveTouch(reason: "removed_from_window")
        }
    }

    func cancelActiveTouch(reason: String) {
        guard activeTouchStartedAt != nil else { return }
        AutomationLogger.shared.log(
            "timeline_input_overlay_cancelled",
            fields: ["reason": .string(reason)]
        )
        onPreviewChanged(nil)
        activeTouchStartedAt = nil
        activeCapturedTarget = nil
    }

    private func logTouchPhase(
        _ phase: TimelineInputOverlayPreview.Phase,
        touches: Set<UITouch>,
        event: UIEvent?,
        commitUsesActualLocation: Bool
    ) {
        guard let touch = touches.first,
              let packet else {
            return
        }
        let sample = TimelineInputRouter.sample(from: touch, event: event, in: self)
        let router = TimelineInputRouter(packet: packet)
        let target = router.hitTest(sample.location, coordinateSpace: inputCoordinateSpace)
        let captureDecision = TimelineInputRouter.overlayCaptureDecision(
            for: target,
            interactionMode: packet.interactionMode
        )
        if phase == .began {
            activeCapturedTarget = captureDecision == .capture ? target : nil
        }
        let routedTarget = activeCapturedTarget ?? target
        let coalescedPreviewLocation = sample.previewLocations.last ?? sample.location
        let predictedPreviewLocation = sample.predictedPreviewLocations.last
        let previewTarget = router.hitTest(coalescedPreviewLocation, coordinateSpace: inputCoordinateSpace)
        let predictedTarget = predictedPreviewLocation
            .map { router.hitTest($0, coordinateSpace: inputCoordinateSpace) } ?? routedTarget
        let preview = TimelineInputOverlayPreview(
            phase: phase,
            actualLocation: sample.location,
            coalescedPreviewLocation: coalescedPreviewLocation,
            predictedPreviewLocation: predictedPreviewLocation,
            coordinateSpace: inputCoordinateSpace,
            target: routedTarget,
            previewTarget: previewTarget,
            predictedTarget: predictedPreviewLocation.map { _ in predictedTarget },
            commitLocation: sample.commitLocation,
            commitUsesActualLocation: commitUsesActualLocation
        )
        if !commitUsesActualLocation {
            onPreviewChanged(preview)
        }
        if activeCapturedTarget != nil {
            onCapturedInput(preview)
        }
        var fields: [String: AutomationLogValue] = [
            "phase": .string(phase.rawValue),
            "input_kind": .string(sample.kind.rawValue),
            "coordinate_space": .string(inputCoordinateSpace.rawValue),
            "location_x": .double(Double(sample.location.x)),
            "location_y": .double(Double(sample.location.y)),
            "coalesced_preview_x": .double(Double(coalescedPreviewLocation.x)),
            "coalesced_preview_y": .double(Double(coalescedPreviewLocation.y)),
            "coalesced_count": .int(sample.coalescedLocations.count),
            "preview_location_count": .int(sample.previewLocations.count),
            "predicted_preview_count": .int(sample.predictedPreviewLocations.count),
            "commit_location_source": .string(commitUsesActualLocation ? "actual" : "none"),
            "commit_location_x": .double(Double(sample.commitLocation.x)),
            "commit_location_y": .double(Double(sample.commitLocation.y)),
            "capture_decision": .string(captureDecision == .capture ? "capture" : "pass_through"),
            "render_backend": .string(packet.backend.rawValue),
            "display_hz": .int(packet.metrics.displayHz)
        ]
        if let predictedPreviewLocation {
            fields["predicted_preview_x"] = .double(Double(predictedPreviewLocation.x))
            fields["predicted_preview_y"] = .double(Double(predictedPreviewLocation.y))
        }
        if let activeTouchStartedAt {
            fields["touch_began_to_preview_ms"] = .double(
                max(0, (CACurrentMediaTime() - activeTouchStartedAt) * 1_000)
            )
        }
        fields.merge(
            TimelineInputRouter.diagnosticFields(target: target),
            uniquingKeysWith: { _, new in new }
        )
        fields.merge(
            TimelineInputRouter.diagnosticFields(target: previewTarget, prefix: "preview_target"),
            uniquingKeysWith: { _, new in new }
        )
        fields.merge(
            TimelineInputRouter.diagnosticFields(target: predictedTarget, prefix: "predicted_target"),
            uniquingKeysWith: { _, new in new }
        )
        AutomationLogger.shared.log("timeline_input_overlay_sample", fields: fields)
    }
}
