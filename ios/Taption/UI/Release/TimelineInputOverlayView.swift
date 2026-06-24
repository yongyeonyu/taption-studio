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
    var boundaryInputTarget: TimelineBoundaryHandleInputTarget? = nil
    var boundaryBehaviorOverride: SubtitleBoundaryDragBehavior? = nil
    let commitLocation: CGPoint
    let commitUsesActualLocation: Bool
}

struct TimelineInputOverlayPlayheadRoute: Equatable {
    let frame: Int
    let finished: Bool
    let updatesScrubFrame: Bool
    let isMovementActive: Bool
    let startsNavigation: Bool
    let touchOffsetX: CGFloat
}

enum TimelineInputOverlayPlayheadRoutingPolicy {
    static func route(
        preview: TimelineInputOverlayPreview,
        layout: TimelineViewportLayout,
        totalFrames: Int,
        activeTouchOffsetX: CGFloat? = nil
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
        let touchOffsetX = activeTouchOffsetX ?? (viewportPoint.x - layout.playheadScreenX)
        let targetViewportX = viewportPoint.x - touchOffsetX
        let frame = layout.frame(atViewportX: targetViewportX, totalFrames: totalFrames)
        switch preview.phase {
        case .began:
            return TimelineInputOverlayPlayheadRoute(
                frame: frame,
                finished: false,
                updatesScrubFrame: true,
                isMovementActive: true,
                startsNavigation: true,
                touchOffsetX: touchOffsetX
            )
        case .moved:
            return TimelineInputOverlayPlayheadRoute(
                frame: frame,
                finished: false,
                updatesScrubFrame: true,
                isMovementActive: true,
                startsNavigation: false,
                touchOffsetX: touchOffsetX
            )
        case .ended:
            return TimelineInputOverlayPlayheadRoute(
                frame: frame,
                finished: true,
                updatesScrubFrame: true,
                isMovementActive: false,
                startsNavigation: false,
                touchOffsetX: touchOffsetX
            )
        case .cancelled:
            return TimelineInputOverlayPlayheadRoute(
                frame: frame,
                finished: true,
                updatesScrubFrame: false,
                isMovementActive: false,
                startsNavigation: false,
                touchOffsetX: touchOffsetX
            )
        }
    }
}

struct TimelineInputOverlayBoundaryRoute: Equatable {
    let segmentID: UUID
    let edge: SubtitleBoundaryEdge
    let kind: TimelineBoundaryHandleInputKind
    let behavior: SubtitleBoundaryDragBehavior
    let frame: Int
    let touchOffsetX: CGFloat
    let beginsTouchPreservation: Bool
    let endsTouchPreservation: Bool
    let beginsDrag: Bool
    let updatesDrag: Bool
    let finishesDrag: Bool
    let cancelsDrag: Bool
}

struct TimelineInputOverlayGlobalCanvasRoute: Equatable {
    let frame: Int
    let finished: Bool
    let startsNavigation: Bool
    let updatesScrubFrame: Bool
    let cancelsScrub: Bool
}

enum TimelineInputOverlayBoundaryRoutingPolicy {
    static func route(
        preview: TimelineInputOverlayPreview,
        layout: TimelineViewportLayout,
        totalFrames: Int,
        activeTouchOffsetX: CGFloat? = nil,
        hasActiveDragSession: Bool = false,
        currentBehavior: SubtitleBoundaryDragBehavior? = nil,
        activeBehavior: SubtitleBoundaryDragBehavior? = nil
    ) -> TimelineInputOverlayBoundaryRoute? {
        guard let target = preview.boundaryInputTarget,
              preview.target == .boundaryHandle(target.segmentID, target.edge) else {
            return nil
        }
        let location = preview.commitUsesActualLocation
            ? preview.commitLocation
            : preview.coalescedPreviewLocation
        let contentPoint = TimelineInputRouter.contentPoint(
            from: location,
            coordinateSpace: preview.coordinateSpace,
            layout: layout
        )
        let touchOffsetX = activeTouchOffsetX ?? (contentPoint.x - target.originX)
        let targetX = max(0, min(layout.contentWidth, contentPoint.x - touchOffsetX))
        let resolvedTotalFrames = max(1, totalFrames)
        let frame = FrameClockSync.clampedFrame(
            Int((targetX / max(layout.contentWidth, 1) * CGFloat(resolvedTotalFrames)).rounded()),
            totalFrames: resolvedTotalFrames
        )
        let behavior = resolvedBehavior(
            requested: preview.boundaryBehaviorOverride ?? activeBehavior,
            target: target
        )
        let shouldBeginDrag = !hasActiveDragSession || currentBehavior != nil && currentBehavior != behavior
        switch preview.phase {
        case .began:
            return TimelineInputOverlayBoundaryRoute(
                segmentID: target.segmentID,
                edge: target.edge,
                kind: target.kind,
                behavior: behavior,
                frame: frame,
                touchOffsetX: touchOffsetX,
                beginsTouchPreservation: true,
                endsTouchPreservation: false,
                beginsDrag: false,
                updatesDrag: false,
                finishesDrag: false,
                cancelsDrag: false
            )
        case .moved:
            return TimelineInputOverlayBoundaryRoute(
                segmentID: target.segmentID,
                edge: target.edge,
                kind: target.kind,
                behavior: behavior,
                frame: frame,
                touchOffsetX: touchOffsetX,
                beginsTouchPreservation: false,
                endsTouchPreservation: false,
                beginsDrag: shouldBeginDrag,
                updatesDrag: true,
                finishesDrag: false,
                cancelsDrag: false
            )
        case .ended:
            return TimelineInputOverlayBoundaryRoute(
                segmentID: target.segmentID,
                edge: target.edge,
                kind: target.kind,
                behavior: behavior,
                frame: frame,
                touchOffsetX: touchOffsetX,
                beginsTouchPreservation: false,
                endsTouchPreservation: true,
                beginsDrag: false,
                updatesDrag: false,
                finishesDrag: hasActiveDragSession,
                cancelsDrag: false
            )
        case .cancelled:
            return TimelineInputOverlayBoundaryRoute(
                segmentID: target.segmentID,
                edge: target.edge,
                kind: target.kind,
                behavior: behavior,
                frame: frame,
                touchOffsetX: touchOffsetX,
                beginsTouchPreservation: false,
                endsTouchPreservation: true,
                beginsDrag: false,
                updatesDrag: false,
                finishesDrag: false,
                cancelsDrag: hasActiveDragSession
            )
        }
    }

    private static func resolvedBehavior(
        requested: SubtitleBoundaryDragBehavior?,
        target: TimelineBoundaryHandleInputTarget
    ) -> SubtitleBoundaryDragBehavior {
        guard let requested else {
            return target.initialBehavior
        }
        if requested == .singleEdgeMove, !target.allowsMovingMode {
            return target.initialBehavior
        }
        return requested
    }
}

enum TimelineInputOverlayGlobalCanvasRoutingPolicy {
    static func route(
        preview: TimelineInputOverlayPreview,
        totalFrames: Int,
        width: CGFloat,
        hasActiveScrubSession: Bool = false
    ) -> TimelineInputOverlayGlobalCanvasRoute? {
        guard preview.target == .globalCanvas else { return nil }
        let location = preview.commitUsesActualLocation
            ? preview.commitLocation
            : preview.coalescedPreviewLocation
        let frame = frame(
            atViewportX: location.x,
            width: width,
            totalFrames: totalFrames
        )
        switch preview.phase {
        case .began:
            return TimelineInputOverlayGlobalCanvasRoute(
                frame: frame,
                finished: false,
                startsNavigation: false,
                updatesScrubFrame: false,
                cancelsScrub: false
            )
        case .moved:
            return TimelineInputOverlayGlobalCanvasRoute(
                frame: frame,
                finished: false,
                startsNavigation: !hasActiveScrubSession,
                updatesScrubFrame: true,
                cancelsScrub: false
            )
        case .ended:
            return TimelineInputOverlayGlobalCanvasRoute(
                frame: frame,
                finished: true,
                startsNavigation: !hasActiveScrubSession,
                updatesScrubFrame: true,
                cancelsScrub: false
            )
        case .cancelled:
            return TimelineInputOverlayGlobalCanvasRoute(
                frame: frame,
                finished: true,
                startsNavigation: false,
                updatesScrubFrame: false,
                cancelsScrub: hasActiveScrubSession
            )
        }
    }

    private static func frame(
        atViewportX x: CGFloat,
        width: CGFloat,
        totalFrames: Int
    ) -> Int {
        let safeWidth = max(1, width)
        let safeTotalFrames = max(1, totalFrames)
        let fraction = max(0, min(1, Double(x / safeWidth)))
        return FrameClockSync.clampedFrame(
            Int((Double(safeTotalFrames) * fraction).rounded()),
            totalFrames: safeTotalFrames
        )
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
    var packet: TimelineRenderPacket? {
        didSet {
            logBoundaryTargetSnapshotIfNeeded()
        }
    }
    var inputCoordinateSpace: TimelineInputRouter.CoordinateSpace = .viewport
    var onPreviewChanged: (TimelineInputOverlayPreview?) -> Void = { _ in }
    var onCapturedInput: (TimelineInputOverlayPreview) -> Void = { _ in }
    private var activeTouchStartedAt: CFTimeInterval?
    private var activeCapturedTarget: TimelineInputHitTarget?
    private var activeCapturedBoundaryTarget: TimelineBoundaryHandleInputTarget?
    private var activeBoundaryStartLocation: CGPoint?
    private var activeBoundaryBehaviorOverride: SubtitleBoundaryDragBehavior?
    private var activeBoundaryLongPressWorkItem: DispatchWorkItem?
    private var activeBoundaryLastPreview: TimelineInputOverlayPreview?
    private var boundaryTargetSnapshotThrottle = TimelineDiagnosticsLogThrottle(minimumInterval: 0.05)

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
        let localPoint = boundsNormalizedPoint(from: point)
        let target = router.hitTest(localPoint, coordinateSpace: inputCoordinateSpace)
        let boundaryTarget = router.boundaryHandleTarget(at: localPoint, coordinateSpace: inputCoordinateSpace)
        let isInsideBounds = bounds.contains(point)
        guard isInsideBounds || boundaryTarget != nil else {
            logPointInsideDecision(
                point: point,
                localPoint: localPoint,
                packet: packet,
                target: target,
                boundaryTarget: boundaryTarget,
                isInsideBounds: isInsideBounds,
                captures: false
            )
            return false
        }
        let captures = TimelineInputRouter.overlayCaptureDecision(
            for: target,
            interactionMode: packet.interactionMode,
            hasBoundaryInputTarget: boundaryTarget != nil
        ) == .capture
        logPointInsideDecision(
            point: point,
            localPoint: localPoint,
            packet: packet,
            target: target,
            boundaryTarget: boundaryTarget,
            isInsideBounds: isInsideBounds,
            captures: captures
        )
        return captures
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
        resetBoundaryCaptureState()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        logTouchPhase(.cancelled, touches: touches, event: event, commitUsesActualLocation: true)
        onPreviewChanged(nil)
        activeTouchStartedAt = nil
        activeCapturedTarget = nil
        resetBoundaryCaptureState()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            cancelActiveTouch(reason: "removed_from_window")
        } else {
            logBoundaryTargetSnapshotIfNeeded()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        logBoundaryTargetSnapshotIfNeeded()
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
        resetBoundaryCaptureState()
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
        let sample = contentCoordinateSample(
            from: TimelineInputRouter.sample(from: touch, event: event, in: self)
        )
        let router = TimelineInputRouter(packet: packet)
        let target = router.hitTest(sample.location, coordinateSpace: inputCoordinateSpace)
        let boundaryTarget = router.boundaryHandleTarget(
            at: sample.location,
            coordinateSpace: inputCoordinateSpace
        )
        let captureDecision = TimelineInputRouter.overlayCaptureDecision(
            for: target,
            interactionMode: packet.interactionMode,
            hasBoundaryInputTarget: boundaryTarget != nil
        )
        if phase == .began {
            activeCapturedTarget = captureDecision == .capture ? target : nil
            activeCapturedBoundaryTarget = activeCapturedTarget == nil ? nil : boundaryTarget
            beginBoundaryLongPressTrackingIfNeeded(
                target: activeCapturedBoundaryTarget,
                startLocation: sample.location
            )
        }
        let routedTarget = activeCapturedTarget ?? target
        let routedBoundaryTarget = activeCapturedBoundaryTarget ?? boundaryTarget
        updateBoundaryLongPressTrackingIfNeeded(
            phase: phase,
            location: sample.location
        )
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
            boundaryInputTarget: routedBoundaryTarget,
            boundaryBehaviorOverride: activeBoundaryBehaviorOverride,
            commitLocation: sample.commitLocation,
            commitUsesActualLocation: commitUsesActualLocation
        )
        if activeCapturedBoundaryTarget != nil {
            activeBoundaryLastPreview = preview
        }
        if !commitUsesActualLocation {
            onPreviewChanged(preview)
        }
        if activeCapturedTarget != nil {
            onCapturedInput(preview)
        }
        let effectiveCaptureDecision: TimelineInputOverlayCaptureDecision = activeCapturedTarget != nil
            ? .capture
            : captureDecision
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
            "capture_decision": .string(effectiveCaptureDecision == .capture ? "capture" : "pass_through"),
            "render_backend": .string(packet.backend.rawValue),
            "display_hz": .int(packet.metrics.displayHz)
        ]
        if let predictedPreviewLocation {
            fields["predicted_preview_x"] = .double(Double(predictedPreviewLocation.x))
            fields["predicted_preview_y"] = .double(Double(predictedPreviewLocation.y))
        }
        if let routedBoundaryTarget {
            fields["boundary_kind"] = .string(routedBoundaryTarget.kind.rawValue)
            fields["boundary_initial_behavior"] = .string(routedBoundaryTarget.initialBehavior.rawValue)
            fields["boundary_allows_moving_mode"] = .bool(routedBoundaryTarget.allowsMovingMode)
            fields["boundary_origin_x"] = .double(Double(routedBoundaryTarget.originX))
        }
        if let activeBoundaryBehaviorOverride {
            fields["boundary_behavior_override"] = .string(activeBoundaryBehaviorOverride.rawValue)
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

    private func contentCoordinateSample(from sample: TimelineInputSample) -> TimelineInputSample {
        TimelineInputSample(
            kind: sample.kind,
            location: boundsNormalizedPoint(from: sample.location),
            timestamp: sample.timestamp,
            coalescedLocations: sample.coalescedLocations.map { boundsNormalizedPoint(from: $0) },
            predictedLocations: sample.predictedLocations.map { boundsNormalizedPoint(from: $0) }
        )
    }

    private func boundsNormalizedPoint(from point: CGPoint) -> CGPoint {
        CGPoint(x: point.x - bounds.minX, y: point.y - bounds.minY)
    }

    private func logBoundaryTargetSnapshotIfNeeded() {
        guard TimelineRenderPerformanceTuning.usesTimelineRenderDiagnosticsLogging,
              let packet,
              window != nil,
              bounds.width > 0,
              bounds.height > 0 else {
            return
        }
        let representativeTarget = representativeBoundaryTarget(in: packet, bounds: bounds)
        if let target = representativeTarget {
            logBoundaryTargetSnapshot(
                role: "representative",
                target: target,
                packet: packet
            )
        }
        guard let movingArrowTarget = movingArrowBoundaryTarget(in: packet, bounds: bounds) else {
            return
        }
        logBoundaryTargetSnapshot(
            role: "moving_arrow",
            target: movingArrowTarget,
            packet: packet
        )
    }

    private func logBoundaryTargetSnapshot(
        role: String,
        target: TimelineBoundaryHandleInputTarget,
        packet: TimelineRenderPacket
    ) {
        let contentMidpoint = CGPoint(x: target.rect.midX, y: target.rect.midY)
        let windowMidpoint = convert(contentMidpoint, to: nil)
        let identitySignature = [
            role,
            packet.backend.rawValue,
            "\(packet.boundaryInputTargets.count)",
            target.segmentID.uuidString,
            target.edge.rawValue,
            target.kind.rawValue
        ].joined(separator: "|")
        let geometrySignature = [
            "\(roundedSignatureValue(contentMidpoint.x))",
            "\(roundedSignatureValue(contentMidpoint.y))",
            "\(roundedSignatureValue(windowMidpoint.x))",
            "\(roundedSignatureValue(windowMidpoint.y))",
            "\(roundedSignatureValue(packet.layout.contentOffsetX))"
        ].joined(separator: "|")
        guard boundaryTargetSnapshotThrottle.shouldLog(
            role: role,
            identitySignature: identitySignature,
            geometrySignature: geometrySignature,
            now: CACurrentMediaTime()
        ) else { return }
        let overlayWindowRect = convert(bounds, to: nil)
        AutomationLogger.shared.log(
            "timeline_input_overlay_boundary_target_snapshot",
            fields: [
                "boundary_snapshot_role": .string(role),
                "render_backend": .string(packet.backend.rawValue),
                "boundary_target_count": .int(packet.boundaryInputTargets.count),
                "boundary_segment_id": .string(target.segmentID.uuidString),
                "boundary_edge": .string(target.edge.rawValue),
                "boundary_kind": .string(target.kind.rawValue),
                "boundary_initial_behavior": .string(target.initialBehavior.rawValue),
                "boundary_allows_moving_mode": .bool(target.allowsMovingMode),
                "boundary_origin_x": .double(Double(target.originX)),
                "boundary_content_mid_x": .double(Double(contentMidpoint.x)),
                "boundary_content_mid_y": .double(Double(contentMidpoint.y)),
                "boundary_viewport_mid_x": .double(Double(contentMidpoint.x + packet.layout.contentOffsetX)),
                "boundary_viewport_mid_y": .double(Double(contentMidpoint.y)),
                "boundary_window_mid_x": .double(Double(windowMidpoint.x)),
                "boundary_window_mid_y": .double(Double(windowMidpoint.y)),
                "overlay_window_min_x": .double(Double(overlayWindowRect.minX)),
                "overlay_window_min_y": .double(Double(overlayWindowRect.minY)),
                "overlay_window_width": .double(Double(overlayWindowRect.width)),
                "overlay_window_height": .double(Double(overlayWindowRect.height)),
                "content_offset_x": .double(Double(packet.layout.contentOffsetX)),
                "viewport_width": .double(Double(packet.layout.viewportWidth)),
                "content_width": .double(Double(packet.layout.contentWidth))
            ]
        )
    }

    private func representativeBoundaryTarget(
        in packet: TimelineRenderPacket,
        bounds: CGRect
    ) -> TimelineBoundaryHandleInputTarget? {
        let visibleTargets = visibleBoundaryTargets(in: packet, bounds: bounds)
        return visibleTargets.first { $0.edge == .end && $0.kind == .diamond }
            ?? visibleTargets.first { $0.edge == .end && $0.kind == .arrow }
            ?? visibleTargets.first { $0.edge == .end }
            ?? visibleTargets.first
    }

    private func movingArrowBoundaryTarget(
        in packet: TimelineRenderPacket,
        bounds: CGRect
    ) -> TimelineBoundaryHandleInputTarget? {
        let visibleTargets = visibleBoundaryTargets(in: packet, bounds: bounds)
        return visibleTargets.first {
            $0.kind == .arrow && $0.allowsMovingMode && $0.edge == .end
        } ?? visibleTargets.first {
            $0.kind == .arrow && $0.allowsMovingMode
        }
    }

    private func visibleBoundaryTargets(
        in packet: TimelineRenderPacket,
        bounds: CGRect
    ) -> [TimelineBoundaryHandleInputTarget] {
        packet.boundaryInputTargets.filter {
            bounds.contains(CGPoint(x: $0.rect.midX, y: $0.rect.midY))
        }
    }

    private func roundedSignatureValue(_ value: CGFloat) -> Int {
        Int((Double(value) * 10).rounded())
    }

    private func logPointInsideDecision(
        point: CGPoint,
        localPoint: CGPoint,
        packet: TimelineRenderPacket,
        target: TimelineInputHitTarget,
        boundaryTarget: TimelineBoundaryHandleInputTarget?,
        isInsideBounds: Bool,
        captures: Bool
    ) {
        guard TimelineRenderPerformanceTuning.usesTimelineRenderDiagnosticsLogging else {
            return
        }
        var fields: [String: AutomationLogValue] = [
            "coordinate_space": .string(inputCoordinateSpace.rawValue),
            "point_x": .double(Double(point.x)),
            "point_y": .double(Double(point.y)),
            "local_point_x": .double(Double(localPoint.x)),
            "local_point_y": .double(Double(localPoint.y)),
            "bounds_width": .double(Double(bounds.width)),
            "bounds_height": .double(Double(bounds.height)),
            "inside_bounds": .bool(isInsideBounds),
            "captures": .bool(captures),
            "has_boundary_target": .bool(boundaryTarget != nil),
            "render_backend": .string(packet.backend.rawValue),
            "content_offset_x": .double(Double(packet.layout.contentOffsetX))
        ]
        if let boundaryTarget {
            fields["boundary_kind"] = .string(boundaryTarget.kind.rawValue)
            fields["boundary_edge"] = .string(boundaryTarget.edge.rawValue)
            fields["boundary_rect_mid_x"] = .double(Double(boundaryTarget.rect.midX))
            fields["boundary_rect_mid_y"] = .double(Double(boundaryTarget.rect.midY))
        }
        fields.merge(
            TimelineInputRouter.diagnosticFields(target: target),
            uniquingKeysWith: { _, new in new }
        )
        AutomationLogger.shared.log("timeline_input_overlay_point_inside", fields: fields)
    }

    private func beginBoundaryLongPressTrackingIfNeeded(
        target: TimelineBoundaryHandleInputTarget?,
        startLocation: CGPoint
    ) {
        activeBoundaryLongPressWorkItem?.cancel()
        activeBoundaryLongPressWorkItem = nil
        activeBoundaryStartLocation = nil
        activeBoundaryBehaviorOverride = nil
        activeBoundaryLastPreview = nil
        guard let target,
              target.kind == .arrow,
              target.allowsMovingMode else {
            return
        }
        activeBoundaryStartLocation = startLocation
        let workItem = DispatchWorkItem { [weak self] in
            guard let self,
                  let activeTarget = self.activeCapturedBoundaryTarget,
                  activeTarget.segmentID == target.segmentID,
                  activeTarget.edge == target.edge,
                  activeTarget.allowsMovingMode else {
                return
            }
            self.activeBoundaryBehaviorOverride = .singleEdgeMove
            EditorHaptics.triggerMediumFeedback()
            AutomationLogger.shared.log(
                "timeline_input_overlay_boundary_move_mode_activated",
                fields: [
                    "segment_id": .string(target.segmentID.uuidString),
                    "edge": .string(target.edge.rawValue),
                    "kind": .string(target.kind.rawValue)
                ]
            )
            guard let preview = self.activeBoundaryLastPreview else { return }
            let overridePreview = TimelineInputOverlayPreview(
                phase: .moved,
                actualLocation: preview.actualLocation,
                coalescedPreviewLocation: preview.coalescedPreviewLocation,
                predictedPreviewLocation: preview.predictedPreviewLocation,
                coordinateSpace: preview.coordinateSpace,
                target: preview.target,
                previewTarget: preview.previewTarget,
                predictedTarget: preview.predictedTarget,
                boundaryInputTarget: preview.boundaryInputTarget,
                boundaryBehaviorOverride: .singleEdgeMove,
                commitLocation: preview.commitLocation,
                commitUsesActualLocation: false
            )
            self.activeBoundaryLastPreview = overridePreview
            self.onCapturedInput(overridePreview)
        }
        activeBoundaryLongPressWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: workItem)
    }

    private func updateBoundaryLongPressTrackingIfNeeded(
        phase: TimelineInputOverlayPreview.Phase,
        location: CGPoint
    ) {
        guard phase == .moved,
              activeBoundaryBehaviorOverride == nil,
              activeBoundaryLongPressWorkItem != nil,
              let startLocation = activeBoundaryStartLocation else {
            return
        }
        let travelX = location.x - startLocation.x
        let travelY = location.y - startLocation.y
        let travel = sqrt(travelX * travelX + travelY * travelY)
        if travel > 10 {
            activeBoundaryLongPressWorkItem?.cancel()
            activeBoundaryLongPressWorkItem = nil
        }
    }

    private func resetBoundaryCaptureState() {
        activeBoundaryLongPressWorkItem?.cancel()
        activeBoundaryLongPressWorkItem = nil
        activeCapturedBoundaryTarget = nil
        activeBoundaryStartLocation = nil
        activeBoundaryBehaviorOverride = nil
        activeBoundaryLastPreview = nil
    }
}
