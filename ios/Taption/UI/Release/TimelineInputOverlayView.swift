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
            logPacketChangeDuringActiveTouchIfNeeded(oldPacket: oldValue, newPacket: packet)
            if let packet {
                logTimelineUIIntegrityIfNeeded(packet: packet, role: "input_overlay_packet")
            }
            logBoundaryTargetSnapshotIfNeeded()
        }
    }
    var inputCoordinateSpace: TimelineInputRouter.CoordinateSpace = .viewport
    var onPreviewChanged: (TimelineInputOverlayPreview?) -> Void = { _ in }
    var onCapturedInput: (TimelineInputOverlayPreview) -> Void = { _ in }
    private var activeTouchSequence = 0
    private var activeTouchStartedAt: CFTimeInterval?
    private var activeCapturedTarget: TimelineInputHitTarget?
    private var activeCapturedBoundaryTarget: TimelineBoundaryHandleInputTarget?
    private var activeTouchPacketSignature: String?
    private var activeTouchPacketChanged = false
    private var activeBoundaryMovedDuringTouch = false
    private var activeBoundaryStartLocation: CGPoint?
    private var activeBoundaryBehaviorOverride: SubtitleBoundaryDragBehavior?
    private var activeBoundaryLongPressWorkItem: DispatchWorkItem?
    private var activeBoundaryLastPreview: TimelineInputOverlayPreview?
    private var activeBoundaryMoveModeBlockedReason: String?
    private var boundaryTargetSnapshotThrottle = TimelineDiagnosticsLogThrottle(minimumInterval: 0.05)
    private var uiIntegrityThrottle = TimelineDiagnosticsLogThrottle(minimumInterval: 0.25)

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
        activeTouchSequence += 1
        activeTouchStartedAt = CACurrentMediaTime()
        activeTouchPacketSignature = packet.map { packetSignature(for: $0) }
        activeTouchPacketChanged = false
        activeBoundaryMovedDuringTouch = false
        logTouchPhase(.began, touches: touches, event: event, commitUsesActualLocation: false)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        logTouchPhase(.moved, touches: touches, event: event, commitUsesActualLocation: false)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        logTouchPhase(.ended, touches: touches, event: event, commitUsesActualLocation: true)
        onPreviewChanged(nil)
        clearActiveTouchState()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        let promotedToEnd = finishActiveBoundaryTouchOnCancelIfNeeded(reason: "ui_touch_cancelled")
        if !promotedToEnd {
            logTouchPhase(.cancelled, touches: touches, event: event, commitUsesActualLocation: true)
        }
        logTouchCancelled(reason: "ui_touch_cancelled", promotedToEnd: promotedToEnd)
        onPreviewChanged(nil)
        clearActiveTouchState()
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
        let promotedToEnd = finishActiveBoundaryTouchOnCancelIfNeeded(reason: reason)
        AutomationLogger.shared.log(
            "timeline_input_overlay_cancelled",
            fields: activeTouchDiagnosticFields(
                extra: [
                    "reason": .string(reason),
                    "promoted_to_end": .bool(promotedToEnd)
                ]
            )
        )
        logTouchCancelled(reason: reason, promotedToEnd: promotedToEnd)
        onPreviewChanged(nil)
        clearActiveTouchState()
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
        if phase == .moved, activeCapturedBoundaryTarget != nil {
            activeBoundaryMovedDuringTouch = true
        }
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
            "display_hz": .int(packet.metrics.displayHz),
            "touch_sequence_id": .string("\(activeTouchSequence)"),
            "active_touch_sequence": .int(activeTouchSequence),
            "active_captured_target_key": .string(targetKey(activeCapturedTarget)),
            "active_boundary_target_key": .string(boundaryTargetKey(activeCapturedBoundaryTarget)),
            "active_boundary_moved_during_touch": .bool(activeBoundaryMovedDuringTouch),
            "active_touch_packet_signature": .string(activeTouchPacketSignature ?? ""),
            "current_packet_signature": .string(packetSignature(for: packet)),
            "active_touch_packet_changed": .bool(activeTouchPacketChanged),
            "long_press_pending": .bool(activeBoundaryLongPressWorkItem != nil),
            "move_mode_blocked_reason": .string(activeBoundaryMoveModeBlockedReason ?? ""),
            "bounds_width": .double(Double(bounds.width)),
            "bounds_height": .double(Double(bounds.height))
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
        if let routedBoundaryTarget {
            logBoundaryMoveTrace(
                phase: phase,
                packet: packet,
                target: routedBoundaryTarget,
                preview: preview,
                location: sample.location
            )
        }
    }

    private func finishActiveBoundaryTouchOnCancelIfNeeded(reason: String) -> Bool {
        guard activeBoundaryMovedDuringTouch,
              let lastPreview = activeBoundaryLastPreview,
              lastPreview.phase == .moved,
              let boundaryTarget = activeCapturedBoundaryTarget ?? lastPreview.boundaryInputTarget else {
            return false
        }
        let hitTarget = TimelineInputHitTarget.boundaryHandle(boundaryTarget.segmentID, boundaryTarget.edge)
        let endedPreview = TimelineInputOverlayPreview(
            phase: .ended,
            actualLocation: lastPreview.actualLocation,
            coalescedPreviewLocation: lastPreview.coalescedPreviewLocation,
            predictedPreviewLocation: nil,
            coordinateSpace: lastPreview.coordinateSpace,
            target: hitTarget,
            previewTarget: hitTarget,
            predictedTarget: nil,
            boundaryInputTarget: boundaryTarget,
            boundaryBehaviorOverride: lastPreview.boundaryBehaviorOverride,
            commitLocation: lastPreview.coalescedPreviewLocation,
            commitUsesActualLocation: false
        )
        activeBoundaryLastPreview = endedPreview
        onCapturedInput(endedPreview)
        AutomationLogger.shared.log(
            "timeline_input_overlay_boundary_cancel_promoted_to_end",
            fields: activeTouchDiagnosticFields(
                extra: [
                    "reason": .string(reason),
                    "segment_id": .string(boundaryTarget.segmentID.uuidString),
                    "edge": .string(boundaryTarget.edge.rawValue),
                    "kind": .string(boundaryTarget.kind.rawValue),
                    "behavior": .string(resolvedBoundaryBehavior(requested: endedPreview.boundaryBehaviorOverride, target: boundaryTarget).rawValue),
                    "commit_x": .double(Double(endedPreview.commitLocation.x)),
                    "commit_y": .double(Double(endedPreview.commitLocation.y))
                ]
            )
        )
        return true
    }

    private func logTouchCancelled(reason: String, promotedToEnd: Bool) {
        AutomationLogger.shared.log(
            "timeline_input_overlay_touch_cancelled",
            fields: activeTouchDiagnosticFields(
                extra: [
                    "reason": .string(reason),
                    "promoted_to_end": .bool(promotedToEnd),
                    "last_preview_phase": .string(activeBoundaryLastPreview?.phase.rawValue ?? ""),
                    "had_boundary_last_preview": .bool(activeBoundaryLastPreview != nil)
                ]
            )
        )
    }

    private func logPacketChangeDuringActiveTouchIfNeeded(
        oldPacket: TimelineRenderPacket?,
        newPacket: TimelineRenderPacket?
    ) {
        guard activeTouchStartedAt != nil,
              let oldPacket,
              let newPacket else {
            return
        }
        let oldSignature = packetSignature(for: oldPacket)
        let newSignature = packetSignature(for: newPacket)
        guard oldSignature != newSignature else { return }
        activeTouchPacketChanged = true
        AutomationLogger.shared.log(
            "timeline_input_overlay_packet_changed_during_touch",
            fields: activeTouchDiagnosticFields(
                extra: [
                    "old_packet_signature": .string(oldSignature),
                    "new_packet_signature": .string(newSignature),
                    "old_boundary_target_count": .int(oldPacket.boundaryInputTargets.count),
                    "new_boundary_target_count": .int(newPacket.boundaryInputTargets.count),
                    "old_visible_segment_count": .int(oldPacket.metrics.visibleSegmentCount),
                    "new_visible_segment_count": .int(newPacket.metrics.visibleSegmentCount),
                    "old_content_offset_x": .double(Double(oldPacket.layout.contentOffsetX)),
                    "new_content_offset_x": .double(Double(newPacket.layout.contentOffsetX)),
                    "old_current_frame": .int(oldPacket.currentFrame),
                    "new_current_frame": .int(newPacket.currentFrame)
                ]
            )
        )
    }

    private func logBoundaryMoveTrace(
        phase: TimelineInputOverlayPreview.Phase,
        packet: TimelineRenderPacket,
        target: TimelineBoundaryHandleInputTarget,
        preview: TimelineInputOverlayPreview,
        location: CGPoint
    ) {
        let resolvedBehavior = resolvedBoundaryBehavior(
            requested: preview.boundaryBehaviorOverride,
            target: target
        )
        let travel: CGFloat
        if let startLocation = activeBoundaryStartLocation {
            let dx = location.x - startLocation.x
            let dy = location.y - startLocation.y
            travel = sqrt(dx * dx + dy * dy)
        } else {
            travel = 0
        }
        let status = activeBoundaryMoveModeBlockedReason == nil ? "ok" : "move_mode_blocked"
        AutomationLogger.shared.log(
            "timeline_input_overlay_boundary_move_trace",
            fields: activeTouchDiagnosticFields(
                extra: [
                    "phase": .string(phase.rawValue),
                    "status": .string(status),
                    "segment_id": .string(target.segmentID.uuidString),
                    "edge": .string(target.edge.rawValue),
                    "kind": .string(target.kind.rawValue),
                    "initial_behavior": .string(target.initialBehavior.rawValue),
                    "resolved_behavior": .string(resolvedBehavior.rawValue),
                    "behavior_override": .string(preview.boundaryBehaviorOverride?.rawValue ?? ""),
                    "allows_moving_mode": .bool(target.allowsMovingMode),
                    "long_press_pending": .bool(activeBoundaryLongPressWorkItem != nil),
                    "move_mode_blocked_reason": .string(activeBoundaryMoveModeBlockedReason ?? ""),
                    "travel_from_start": .double(Double(travel)),
                    "target_origin_x": .double(Double(target.originX)),
                    "target_rect_mid_x": .double(Double(target.rect.midX)),
                    "touch_x": .double(Double(location.x)),
                    "touch_y": .double(Double(location.y)),
                    "commit_x": .double(Double(preview.commitLocation.x)),
                    "commit_y": .double(Double(preview.commitLocation.y)),
                    "render_backend": .string(packet.backend.rawValue),
                    "packet_signature": .string(packetSignature(for: packet))
                ]
            )
        )
    }

    private func logTimelineUIIntegrityIfNeeded(packet: TimelineRenderPacket, role: String) {
        let tailRects = packet.playhead.rects.filter { $0.role == .playheadTail }
        let tailRect = tailRects.first?.rect
        let visibleGapSegmentCount = packet.segments.filter(\.isGap).count
        let dashedSegmentCount = packet.segments.filter(\.usesDashedStroke).count
        let selectedSegmentCount = packet.segments.filter(\.isSelected).count
        let editingSegmentCount = packet.segments.filter(\.isEditing).count
        let boundaryAdjustedSegmentCount = packet.segments.filter(\.isBoundaryDragAdjusted).count
        let longPressSelectedSegmentCount = packet.segments.filter(\.isLongPressSelected).count
        let mergePreviewCandidateSegmentCount = packet.segments.filter(\.isMergePreviewCandidate).count
        let overlappingSegmentCount = packet.segments.filter(\.isOverlapping).count
        let leadingOverflowSegmentCount = packet.segments.filter { $0.rect.minX < -0.5 }.count
        let trailingOverflowSegmentCount = packet.segments.filter {
            $0.rect.maxX > packet.layout.viewportWidth + 0.5
        }.count
        let reasons = timelineUIIntegrityReasons(
            packet: packet,
            tailRectCount: tailRects.count,
            tailHeight: tailRect?.height ?? 0,
            dashedSegmentCount: dashedSegmentCount,
            selectedSegmentCount: selectedSegmentCount,
            editingSegmentCount: editingSegmentCount,
            boundaryAdjustedSegmentCount: boundaryAdjustedSegmentCount,
            longPressSelectedSegmentCount: longPressSelectedSegmentCount,
            mergePreviewCandidateSegmentCount: mergePreviewCandidateSegmentCount
        )
        let status = reasons.isEmpty ? "ok" : "abnormal"
        let identitySignature = [
            role,
            packet.backend.rawValue,
            packet.interactionMode.rawValue,
            "segments\(packet.metrics.visibleSegmentCount)",
            "targets\(packet.boundaryInputTargets.count)",
            "dashed\(dashedSegmentCount)",
            "adjusted\(boundaryAdjustedSegmentCount)",
            "reasons\(reasons.joined(separator: ","))"
        ].joined(separator: "|")
        let geometrySignature = [
            "\(roundedSignatureValue(packet.layout.contentOffsetX))",
            "\(roundedSignatureValue(packet.playhead.viewportX))",
            "\(packet.currentFrame / 30)",
            "\(roundedSignatureValue(bounds.width))",
            "\(roundedSignatureValue(bounds.height))"
        ].joined(separator: "|")
        guard uiIntegrityThrottle.shouldLog(
            role: role,
            identitySignature: identitySignature,
            geometrySignature: geometrySignature,
            now: CACurrentMediaTime()
        ) else { return }
        AutomationLogger.shared.log(
            "timeline_ui_integrity_trace",
            fields: activeTouchDiagnosticFields(
                extra: [
                    "trace_schema_version": .int(2),
                    "role": .string(role),
                    "status": .string(status),
                    "abnormal_reasons": .string(reasons.joined(separator: ",")),
                    "render_backend": .string(packet.backend.rawValue),
                    "interaction_mode": .string(packet.interactionMode.rawValue),
                    "packet_signature": .string(packetSignature(for: packet)),
                    "visible_segment_count": .int(packet.metrics.visibleSegmentCount),
                    "visible_gap_segment_count": .int(visibleGapSegmentCount),
                    "dashed_segment_count": .int(dashedSegmentCount),
                    "selected_segment_count": .int(selectedSegmentCount),
                    "editing_segment_count": .int(editingSegmentCount),
                    "boundary_adjusted_segment_count": .int(boundaryAdjustedSegmentCount),
                    "long_press_selected_segment_count": .int(longPressSelectedSegmentCount),
                    "merge_preview_candidate_segment_count": .int(mergePreviewCandidateSegmentCount),
                    "overlapping_segment_count": .int(overlappingSegmentCount),
                    "leading_overflow_segment_count": .int(leadingOverflowSegmentCount),
                    "trailing_overflow_segment_count": .int(trailingOverflowSegmentCount),
                    "boundary_input_target_count": .int(packet.boundaryInputTargets.count),
                    "arrow_target_count": .int(packet.boundaryInputTargets.filter { $0.kind == .arrow }.count),
                    "diamond_target_count": .int(packet.boundaryInputTargets.filter { $0.kind == .diamond }.count),
                    "moving_mode_arrow_target_count": .int(packet.boundaryInputTargets.filter { $0.kind == .arrow && $0.allowsMovingMode }.count),
                    "playhead_visible": .bool(packet.playhead.isVisible),
                    "playhead_tail_rect_count": .int(tailRects.count),
                    "playhead_tail_height": .double(Double(tailRect?.height ?? 0)),
                    "playhead_tail_min_y": .double(Double(tailRect?.minY ?? 0)),
                    "playhead_tail_max_y": .double(Double(tailRect?.maxY ?? 0)),
                    "metal_boundary_handle_chrome_enabled": .bool(TimelineRenderPerformanceTuning.usesMetalBoundaryHandleChrome),
                    "uikit_input_overlay_enabled": .bool(TimelineRenderPerformanceTuning.usesUIKitTimelineInputOverlay),
                    "active_touch_present": .bool(activeTouchStartedAt != nil),
                    "active_boundary_present": .bool(activeCapturedBoundaryTarget != nil),
                    "viewport_width": .double(Double(packet.layout.viewportWidth)),
                    "content_width": .double(Double(packet.layout.contentWidth)),
                    "content_offset_x": .double(Double(packet.layout.contentOffsetX)),
                    "current_frame": .int(packet.currentFrame)
                ]
            )
        )
    }

    private func timelineUIIntegrityReasons(
        packet: TimelineRenderPacket,
        tailRectCount: Int,
        tailHeight: CGFloat,
        dashedSegmentCount: Int,
        selectedSegmentCount: Int,
        editingSegmentCount: Int,
        boundaryAdjustedSegmentCount: Int,
        longPressSelectedSegmentCount: Int,
        mergePreviewCandidateSegmentCount: Int
    ) -> [String] {
        var reasons: [String] = []
        if packet.playhead.isVisible, tailRectCount != 1 {
            reasons.append("playhead_tail_rect_count")
        }
        if packet.playhead.isVisible, tailHeight <= 0 {
            reasons.append("playhead_tail_zero_height")
        }
        if packet.metrics.visibleSegmentCount > 0, packet.boundaryInputTargets.isEmpty {
            reasons.append("boundary_targets_missing")
        }
        if selectedSegmentCount > 1 {
            reasons.append("multiple_selected_segments")
        }
        if editingSegmentCount > 1 {
            reasons.append("multiple_editing_segments")
        }
        if dashedSegmentCount != boundaryAdjustedSegmentCount {
            reasons.append("dashed_boundary_adjusted_mismatch")
        }
        if activeTouchStartedAt == nil,
           boundaryAdjustedSegmentCount > 0,
           longPressSelectedSegmentCount == 0,
           mergePreviewCandidateSegmentCount == 0 {
            reasons.append("boundary_adjusted_without_active_touch")
        }
        return reasons
    }

    private func activeTouchDiagnosticFields(
        extra: [String: AutomationLogValue] = [:]
    ) -> [String: AutomationLogValue] {
        var fields = extra
        fields["touch_sequence_id"] = .string("\(activeTouchSequence)")
        fields["active_touch_sequence"] = .int(activeTouchSequence)
        fields["active_touch_present"] = .bool(activeTouchStartedAt != nil)
        fields["active_captured_target_key"] = .string(targetKey(activeCapturedTarget))
        fields["active_boundary_target_key"] = .string(boundaryTargetKey(activeCapturedBoundaryTarget))
        fields["active_boundary_moved_during_touch"] = .bool(activeBoundaryMovedDuringTouch)
        fields["active_touch_packet_signature"] = .string(activeTouchPacketSignature ?? "")
        fields["active_touch_packet_changed"] = .bool(activeTouchPacketChanged)
        fields["long_press_pending"] = .bool(activeBoundaryLongPressWorkItem != nil)
        fields["move_mode_blocked_reason"] = .string(activeBoundaryMoveModeBlockedReason ?? "")
        if let packet {
            fields["current_packet_signature"] = .string(packetSignature(for: packet))
            fields["current_frame"] = .int(packet.currentFrame)
            fields["render_backend"] = .string(packet.backend.rawValue)
            fields["content_offset_x"] = .double(Double(packet.layout.contentOffsetX))
        }
        if let activeTouchStartedAt {
            fields["active_touch_age_ms"] = .double(max(0, (CACurrentMediaTime() - activeTouchStartedAt) * 1_000))
        }
        return fields
    }

    private func packetSignature(for packet: TimelineRenderPacket) -> String {
        let dashedSegmentCount = packet.segments.filter(\.usesDashedStroke).count
        let boundaryAdjustedSegmentCount = packet.segments.filter(\.isBoundaryDragAdjusted).count
        return [
            packet.backend.rawValue,
            packet.interactionMode.rawValue,
            "segments\(packet.metrics.visibleSegmentCount)",
            "targets\(packet.boundaryInputTargets.count)",
            "dashed\(dashedSegmentCount)",
            "adjusted\(boundaryAdjustedSegmentCount)",
            "offset\(roundedSignatureValue(packet.layout.contentOffsetX))",
            "playhead\(roundedSignatureValue(packet.playhead.viewportX))",
            "frame\(packet.currentFrame / 30)"
        ].joined(separator: "|")
    }

    private func boundaryTargetKey(_ target: TimelineBoundaryHandleInputTarget?) -> String {
        guard let target else { return "" }
        return [
            target.segmentID.uuidString,
            target.edge.rawValue,
            target.kind.rawValue
        ].joined(separator: "|")
    }

    private func targetKey(_ target: TimelineInputHitTarget?) -> String {
        guard let target else { return "" }
        switch target {
        case .none:
            return "none"
        case .playhead:
            return "playhead"
        case .globalCanvas:
            return "global_canvas"
        case .segment(let id):
            return "segment|\(id.uuidString)"
        case .boundaryHandle(let id, let edge):
            return "boundary_handle|\(id.uuidString)|\(edge.rawValue)"
        }
    }

    private func resolvedBoundaryBehavior(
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

    private func clearActiveTouchState() {
        activeTouchStartedAt = nil
        activeCapturedTarget = nil
        activeTouchPacketSignature = nil
        activeTouchPacketChanged = false
        activeBoundaryMovedDuringTouch = false
        resetBoundaryCaptureState()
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
        activeBoundaryMoveModeBlockedReason = nil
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
            self.activeBoundaryMoveModeBlockedReason = nil
            EditorHaptics.triggerMediumFeedback()
            AutomationLogger.shared.log(
                "timeline_input_overlay_boundary_move_mode_activated",
                fields: self.activeTouchDiagnosticFields(
                    extra: [
                        "segment_id": .string(target.segmentID.uuidString),
                        "edge": .string(target.edge.rawValue),
                        "kind": .string(target.kind.rawValue)
                    ]
                )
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
            activeBoundaryMoveModeBlockedReason = "travel_before_hold_threshold"
            AutomationLogger.shared.log(
                "timeline_input_overlay_boundary_move_mode_cancelled",
                fields: activeTouchDiagnosticFields(
                    extra: [
                        "reason": .string("travel_before_hold_threshold"),
                        "travel_from_start": .double(Double(travel)),
                        "travel_threshold": .double(10)
                    ]
                )
            )
        }
    }

    private func resetBoundaryCaptureState() {
        activeBoundaryLongPressWorkItem?.cancel()
        activeBoundaryLongPressWorkItem = nil
        activeCapturedBoundaryTarget = nil
        activeBoundaryStartLocation = nil
        activeBoundaryBehaviorOverride = nil
        activeBoundaryLastPreview = nil
        activeBoundaryMoveModeBlockedReason = nil
    }
}
