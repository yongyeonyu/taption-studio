import SwiftUI

struct DiamondGuideLineView: View {
    var body: some View {
        Path { path in
            path.move(to: CGPoint(x: 0.5, y: 0))
            path.addLine(to: CGPoint(x: 0.5, y: 1_000))
        }
        .trim(from: 0, to: 1)
        .stroke(
            (
                EditorAccentThemeRuntime.currentTheme.prefersLightAppearance
                    ? Color.black
                    : Color.white
            ).opacity(0.34),
            style: StrokeStyle(lineWidth: 0.7, lineCap: .round, dash: [2, 4])
        )
        .frame(width: 1)
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct SubtitleBoundaryArrowHandleView: View {
    let segmentID: UUID
    let edge: SubtitleBoundaryEdge
    var isSelectedSegment = false
    let isMergePreviewActive: Bool
    let isErrorSegment: Bool
    let originX: CGFloat
    let contentWidth: CGFloat
    /// Live viewport geometry of the timeline content this handle drags in.
    /// Used only by ``SubtitleBoundaryDragCoordinateContinuityPolicy`` to reject
    /// a drag sample whose location was resolved against a different coordinate
    /// space than the one the gesture started in (build 663 end-edge collapse).
    /// Zero width disables the check (fail-open).
    var dragViewportContentOffsetX: CGFloat = 0
    var dragViewportWidth: CGFloat = 0
    let totalFrames: Int
    let touchTargetHeight: CGFloat
    let visualOffsetY: CGFloat
    /// Owner directive 2026-07-29: a selected segment too narrow for the
    /// interior pair renders both arrows outside the block. The handle is then
    /// mirrored across its own boundary — glyph points back at that boundary
    /// and the touch target grows away from the block — while every size stays
    /// on `BoundaryHandleInteractionTuning`. Drag routing is unchanged.
    var isExteriorPlacement: Bool = false
    /// The retained vector subtitle scene can own the arrow pixels while this
    /// SwiftUI view remains mounted as the complete interactive hit target.
    var showsVisual: Bool = true
    /// The retained live overlay owns this active arrow at transient geometry.
    /// The SwiftUI target stays mounted but contributes no duplicate pixels.
    var liveOverlayOwnsVisual: Bool = false
    let preservesKeyboardOnTouch: Bool
    let isPlaying: Bool
    let onTouchBegan: () -> Void
    let onTouchEnded: () -> Void
    let onBeginDrag: (SubtitleBoundaryDragBehavior) -> Void
    let onSelectSegment: () -> Void
    let onDoubleTap: () -> Void
    let onDragChanged: (Int, SubtitleBoundaryDragBehavior) -> Void
    let onDragEnded: (Int, SubtitleBoundaryDragBehavior) -> Void
    /// A trim that ends without `.onEnded` (system cancel or unmount).
    let onDragCancelled: () -> Void
    let allowsLongPressReorder: Bool
    let onLongPressReorderBegan: (CGFloat) -> Void
    let onLongPressReorderChanged: (CGFloat) -> Void
    let onLongPressReorderEnded: (CGFloat) -> Void
    let onLongPressReorderCancelled: () -> Void
    @State private var dragTouchOffsetX: CGFloat?
    @State private var dragTouchOffsetSource = ""
    @State private var isTouchActive = false
    @State private var isReleaseGraceActive = false
    @State private var releaseGraceToken = UUID()
    @State private var isHovered = false
    @State private var didSelectByTouch = false
    @State private var didBeginKeyboardPreservingTouch = false
    @State private var longPressRouting = SubtitleBoundaryArrowLongPressRoutingState()
    @State private var longPressPromotionToken = UUID()
    /// Last drag sample that passed the coordinate-space continuity check.
    /// A rejected sample keeps this value and is not forwarded, so a mid-drag
    /// coordinate-space change can never move the boundary.
    @State private var lastAcceptedTargetFrame: Int?
    /// Reset on lift AND on system cancellation; only the lift runs `.onEnded`
    /// (`TimelineHandleGestureInterruptionPolicy`).
    @GestureState private var isDragGestureLive = false

    /// A cancelled drag left the touch offset and long-press route set, so the
    /// next drag skipped `onBeginDrag` (no boundary session begin, stale frame
    /// smoother) and a stale non-idle route blocked the next routing begin.
    private var holdsInterruptibleDragState: Bool {
        dragTouchOffsetX != nil
            || longPressRouting.route != .idle
            || didBeginKeyboardPreservingTouch
    }

    var body: some View {
        // Edit mode must use the exact normal-mode hit geometry. Keyboard
        // preservation is an input-lifecycle concern, never a reason to shrink
        // a 72-pt touch target down to the 16-pt arrow glyph.
        let extraWidth = SubtitleBoundaryArrowHandleLayoutPolicy.extraTouchWidth
        let expandedWidth = SubtitleBoundaryArrowHandleLayoutPolicy.touchTargetWidth
        // Interior handles grow their touch target toward the segment center;
        // an exterior handle mirrors that so the extra width lands outside the
        // block, keeping the two facing targets separable on a micro segment.
        let placementSign: CGFloat = isExteriorPlacement ? -1 : 1
        let offsetX = (edge == .start ? (extraWidth / 2) : -(extraWidth / 2)) * placementSign
        let arrowOffsetX = (edge == .start ? -(extraWidth / 2) : (extraWidth / 2)) * placementSign

        ZStack {
            Rectangle().fill(Color.clear)
            // The retained vector lane owns the resting normal-mode glyph. The
            // SwiftUI handle owns edit-mode/exterior pixels and transient press
            // feedback so an opaque text editor cannot cover the arrows and a
            // press still changes colour immediately.
            if !liveOverlayOwnsVisual
                && longPressRouting.route != .reorder
                && (showsVisual || isExteriorPlacement || isInteractionActive) {
                // SEGPRO1205: same end-cap as the retained lane, so a press
                // on an idle (unpainted) edge shows the handle it trims with.
                SubtitleBoundaryHandleEndCapShape(
                    edge: glyphEdge,
                    hugsMinX: (edge == .start) != isExteriorPlacement
                )
                    .fill(Color(arrowVisualState.fill))
                    .overlay(
                        SubtitleBoundaryHandleEndCapShape(
                            edge: glyphEdge,
                            hugsMinX: (edge == .start) != isExteriorPlacement
                        )
                            .stroke(
                                Color.black.opacity(0.94),
                                style: StrokeStyle(
                                    lineWidth: SubtitleSegmentVisualContract
                                        .boundaryHandleStrokeWidth,
                                    lineCap: .round,
                                    lineJoin: .round
                                )
                            )
                    )
                    .frame(
                        width: BoundaryHandleInteractionTuning.arrowVisibleWidth,
                        height: BoundaryHandleInteractionTuning.arrowVisibleHeight
                    )
                    .offset(x: arrowOffsetX, y: visualOffsetY)
            }
        }
        .frame(
            width: expandedWidth,
            height: touchTargetHeight
        )
        .contentShape(Rectangle())
        .offset(x: offsetX)
        .onHover { hovering in
            isHovered = hovering
        }
        .highPriorityGesture(dragGesture)
        .onChange(of: isDragGestureLive) { wasLive, isLive in
            DispatchQueue.main.async {
                guard TimelineHandleGestureInterruptionPolicy.isInterruption(
                    wasLive: wasLive,
                    isLive: isLive,
                    holdsDragState: holdsInterruptibleDragState
                ) else { return }
                lastAcceptedTargetFrame = nil
                resetInteractionState()
            }
        }
        .simultaneousGesture(keyboardPreservingTouchGesture)
        .simultaneousGesture(
            TapGesture(count: 2).onEnded {
                guard !isInteractionActive else { return }
                logHandleInteraction(phase: "double_tap_proposal", behavior: nil, targetFrame: nil, flush: true)
                onDoubleTap()
            }
        )
        .simultaneousGesture(
            TapGesture().onEnded {
                guard !isInteractionActive else { return }
                logHandleInteraction(phase: "tap_select", behavior: nil, targetFrame: nil, flush: true)
                onSelectSegment()
            }
        )
        .accessibilityLabel(edge == .start ? "Start segment arrow handle" : "End segment arrow handle")
        .accessibilityValue(arrowVisualState.accessibilityValue)
        .accessibilityIdentifier(edge == .start ? "handle.subtitle_arrow.start" : "handle.subtitle_arrow.end")
        .onDisappear {
            resetInteractionState()
        }
    }

    private var isInteractionActive: Bool {
        isHovered || isTouchActive || isReleaseGraceActive || isMergePreviewActive
    }

    /// Which way the glyph points. Every arrow keeps pointing at its own
    /// boundary, so mirroring the handle to the outside also mirrors the head.
    private var glyphEdge: SubtitleBoundaryEdge {
        guard isExteriorPlacement else { return edge }
        return edge == .start ? .end : .start
    }

    private var arrowVisualState: SubtitleBoundaryHandleVisualState {
        SubtitleBoundaryHandleVisualState.resolve(
            kind: .arrow,
            isSelected:
                isSelectedSegment
                || isHovered
                || isTouchActive
                || isReleaseGraceActive,
            isMergePreviewActive: isMergePreviewActive,
            isErrorSegment: isErrorSegment,
            isMovingMode: false
        )
    }

    private var dragGesture: some Gesture {
        DragGesture(
            minimumDistance: 0,
            coordinateSpace: .named(TimelineBoundaryDragCoordinateSpace.name)
        )
            .updating($isDragGestureLive) { _, isLive, _ in isLive = true }
            .onChanged { value in
                beginKeyboardPreservingTouchIfNeeded()
                beginLongPressRoutingIfNeeded(startLocationX: value.startLocation.x)
                longPressRouting.observePreactivationTravel(value.translation)
                if !longPressRouting.isPromotionArmed,
                   longPressRouting.route == .boundaryTrim {
                    longPressPromotionToken = UUID()
                }
                if longPressRouting.route == .reorder {
                    onLongPressReorderChanged(value.translation.width)
                    return
                }
                let continuity = dragSampleContinuity(locationX: value.location.x)
                guard continuity.isAccepted else {
                    logRejectedDragSample(
                        phase: "drag_changed",
                        reason: continuity.rejectionReason,
                        value: value
                    )
                    return
                }
                let wasFirstDragChange = dragTouchOffsetX == nil
                let skipsTouchSelectForKeyboardPreservation = preservesKeyboardOnTouch
                if wasFirstDragChange {
                    logHandleInteraction(
                        phase: "boundary_drag_route_order",
                        behavior: .singleEdge,
                        targetFrame: nil,
                        value: value,
                        extraFields: [
                            "begin_drag_before_touch_select": .bool(skipsTouchSelectForKeyboardPreservation),
                            "deferred_touch_select_for_keyboard_preservation": .bool(skipsTouchSelectForKeyboardPreservation),
                            "touch_select_was_already_sent": .bool(didSelectByTouch),
                            "route_order": .string(
                                skipsTouchSelectForKeyboardPreservation
                                    ? "begin_drag_before_touch_select"
                                    : "touch_select_before_begin_drag"
                            )
                        ]
                    )
                }
                if !skipsTouchSelectForKeyboardPreservation && !didSelectByTouch {
                    didSelectByTouch = true
                    onSelectSegment()
                }
                if dragTouchOffsetX == nil {
                    if value.translation.width != 0 {
                        dragTouchOffsetX = value.location.x - (originX + value.translation.width)
                        dragTouchOffsetSource = "translation_reconstructed"
                    } else {
                        dragTouchOffsetX = value.startLocation.x - originX
                        dragTouchOffsetSource = "start_location"
                    }
                    beginTouchFeedback()
                    onBeginDrag(.singleEdge)
                    // Edit mode begins its boundary-preservation session before
                    // changing selection so a different segment's arrow can
                    // become the active target without dropping the keyboard.
                    // Selection is still synchronous and precedes the first
                    // trim/whole-move preview below.
                    if skipsTouchSelectForKeyboardPreservation && !didSelectByTouch {
                        didSelectByTouch = true
                        onSelectSegment()
                    }
                    
                }

                let behavior: SubtitleBoundaryDragBehavior = .singleEdge
                let targetFrame = targetFrame(locationX: value.location.x)
                lastAcceptedTargetFrame = targetFrame
                logHandleInteraction(
                    phase: wasFirstDragChange ? "drag_begin" : "drag_changed",
                    behavior: behavior,
                    targetFrame: targetFrame,
                    value: value
                )
                onDragChanged(targetFrame, behavior)
            }
            .onEnded { value in
                let completedRoute = longPressRouting.end()
                longPressPromotionToken = UUID()
                if completedRoute == .reorder {
                    logHandleInteraction(
                        phase: "long_press_reorder_ended",
                        behavior: nil,
                        targetFrame: nil,
                        value: value,
                        flush: true
                    )
                    clearDragInteractionState()
                    onLongPressReorderEnded(value.translation.width)
                    return
                }
                let behavior: SubtitleBoundaryDragBehavior = .singleEdge
                let releaseContinuity = dragSampleContinuity(locationX: value.location.x)
                // Fail-closed release: a final sample from a different
                // coordinate space commits the last frame the drag actually
                // previewed instead of the impossible one.
                let targetFrame = releaseContinuity.isAccepted
                    ? targetFrame(locationX: value.location.x)
                    : (lastAcceptedTargetFrame ?? targetFrame(locationX: originX + (dragTouchOffsetX ?? 0)))
                if !releaseContinuity.isAccepted {
                    logRejectedDragSample(
                        phase: "drag_ended",
                        reason: releaseContinuity.rejectionReason,
                        value: value,
                        committedTargetFrame: targetFrame
                    )
                }
                logHandleInteraction(
                    phase: "drag_ended",
                    behavior: behavior,
                    targetFrame: targetFrame,
                    value: value,
                    flush: true
                )
                onDragEnded(targetFrame, behavior)
                clearDragInteractionState()
            }
    }

    private func beginLongPressRoutingIfNeeded(startLocationX: CGFloat) {
        guard longPressRouting.route == .idle else { return }
        longPressRouting.begin(allowsReorder: allowsLongPressReorder)
        guard longPressRouting.isPromotionArmed else { return }
        let token = UUID()
        longPressPromotionToken = token
        DispatchQueue.main.asyncAfter(
            deadline: .now() + SubtitleSegmentLongPressMergeGesturePolicy.activationDuration
        ) {
            guard longPressPromotionToken == token,
                  longPressRouting.promoteIfArmed() else {
                return
            }
            logHandleInteraction(
                phase: "long_press_reorder_began",
                behavior: nil,
                targetFrame: nil,
                extraFields: [
                    "input_route": .string(
                        SubtitleBoundaryArrowLongPressRoutingState.inputRoute(
                            for: edge
                        )
                    )
                ],
                flush: true
            )
            onLongPressReorderBegan(startLocationX)
        }
    }

    private func dragSampleContinuity(
        locationX: CGFloat
    ) -> SubtitleBoundaryDragCoordinateContinuityPolicy.Verdict {
        SubtitleBoundaryDragCoordinateContinuityPolicy.evaluate(
            locationX: locationX,
            contentOffsetX: dragViewportContentOffsetX,
            viewportWidth: dragViewportWidth,
            contentWidth: contentWidth
        )
    }

    private func logRejectedDragSample(
        phase: String,
        reason: String,
        value: DragGesture.Value,
        committedTargetFrame: Int? = nil
    ) {
        var extra: [String: AutomationLogValue] = [
            "rejected_sample_phase": .string(phase),
            "rejection_reason": .string(reason),
            "drag_viewport_content_offset_x": .double(Double(dragViewportContentOffsetX)),
            "drag_viewport_width": .double(Double(dragViewportWidth)),
            "last_accepted_target_frame": .int(lastAcceptedTargetFrame ?? -1)
        ]
        if let committedTargetFrame {
            extra["committed_target_frame"] = .int(committedTargetFrame)
        }
        logHandleInteraction(
            phase: "coordinate_space_sample_rejected",
            behavior: .singleEdge,
            targetFrame: nil,
            value: value,
            extraFields: extra,
            flush: true
        )
    }

    private var keyboardPreservingTouchGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { _ in
                beginKeyboardPreservingTouchIfNeeded()
            }
            .onEnded { _ in
                endKeyboardPreservingTouchIfNeeded()
            }
    }

    private func resetInteractionState() {
        let shouldLogReset = BoundaryHandleLifecycleDiagnosticsPolicy.shouldLogReset(
            hadInteractionState: hasActiveInteractionState
        )
        let cancelsReorder = longPressRouting.route == .reorder
        // `.onEnded` clears the touch offset, so one that is still set here
        // is a trim whose release never arrived.
        let cancelsTrim = !cancelsReorder && dragTouchOffsetX != nil
        longPressRouting.reset()
        longPressPromotionToken = UUID()
        dragTouchOffsetX = nil
        dragTouchOffsetSource = ""
        isTouchActive = false
        isReleaseGraceActive = false
        releaseGraceToken = UUID()
        isHovered = false
        didSelectByTouch = false
        if shouldLogReset {
            logHandleInteraction(phase: "reset", behavior: nil, targetFrame: nil, flush: true)
        }
        endKeyboardPreservingTouchIfNeeded()
        if cancelsReorder {
            onLongPressReorderCancelled()
        }
        if cancelsTrim {
            onDragCancelled()
        }
    }

    private func clearDragInteractionState() {
        dragTouchOffsetX = nil
        dragTouchOffsetSource = ""
        lastAcceptedTargetFrame = nil
        endTouchFeedbackWithGrace()
        didSelectByTouch = false
        endKeyboardPreservingTouchIfNeeded()
    }

    private var hasActiveInteractionState: Bool {
        dragTouchOffsetX != nil ||
            isTouchActive ||
            isReleaseGraceActive ||
            isHovered ||
            didSelectByTouch ||
            didBeginKeyboardPreservingTouch
    }

    private func beginKeyboardPreservingTouchIfNeeded() {
        let _ = logKeyboardLifecycleFunction()
        guard preservesKeyboardOnTouch, !didBeginKeyboardPreservingTouch else { return }
        didBeginKeyboardPreservingTouch = true
        logHandleInteraction(phase: "keyboard_preserve_began", behavior: nil, targetFrame: nil)
        onTouchBegan()
    }

    private func endKeyboardPreservingTouchIfNeeded() {
        let _ = logKeyboardLifecycleFunction()
        guard didBeginKeyboardPreservingTouch else { return }
        didBeginKeyboardPreservingTouch = false
        logHandleInteraction(phase: "keyboard_preserve_ended", behavior: nil, targetFrame: nil, flush: true)
        onTouchEnded()
    }

    private func logHandleInteraction(
        phase: String,
        behavior: SubtitleBoundaryDragBehavior?,
        targetFrame: Int?,
        value: DragGesture.Value? = nil,
        extraFields: [String: AutomationLogValue] = [:],
        flush: Bool = false
    ) {
        var fields: [String: AutomationLogValue] = [
            "screen": .string("editor"),
            "input_kind": .string("touch"),
            "touch_window_kind": .string("subtitle_boundary_handle"),
            "is_playing": .bool(isPlaying),
            "handle_kind": .string("arrow"),
            "drag_handle_kind": .string("arrow"),
            "phase": .string(phase),
            "drag_phase": .string(phase),
            "segment_id": .string(segmentID.uuidString),
            "edge": .string(edge.rawValue),
            "drag_edge": .string(edge.rawValue),
            "preserves_keyboard": .bool(preservesKeyboardOnTouch),
            "is_moving_mode": .bool(longPressRouting.route == .reorder),
            "is_long_press_activated": .bool(longPressRouting.route == .reorder),
            "allows_moving_mode": .bool(allowsLongPressReorder),
            "is_merge_preview_active": .bool(isMergePreviewActive),
            "is_error_segment": .bool(isErrorSegment),
            "is_touch_active": .bool(isTouchActive),
            "is_release_grace_active": .bool(isReleaseGraceActive),
            "original_edge_frame": .int(self.targetFrame(locationX: originX + (dragTouchOffsetX ?? 0))),
            "drag_touch_offset_initialized": .bool(dragTouchOffsetX != nil),
            "drag_touch_offset_source": .string(dragTouchOffsetSource)
        ]
        if let behavior {
            fields["behavior"] = .string(behavior.rawValue)
        }
        if let targetFrame {
            fields["target_frame"] = .int(targetFrame)
            fields["resolved_target_frame"] = .int(targetFrame)
            let originalFrame = self.targetFrame(locationX: originX + (dragTouchOffsetX ?? 0))
            fields["target_frame_delta_from_original"] = .int(targetFrame - originalFrame)
        }
        if let value {
            fields["start_location_x"] = .double(Double(value.startLocation.x))
            fields["drag_start_location_x"] = .double(Double(value.startLocation.x))
            fields["location_x"] = .double(Double(value.location.x))
            fields["drag_current_location_x"] = .double(Double(value.location.x))
            fields["location_y"] = .double(Double(value.location.y))
            fields["translation_x"] = .double(Double(value.translation.width))
            fields["drag_translation_x"] = .double(Double(value.translation.width))
            fields["translation_y"] = .double(Double(value.translation.height))
            let offset = dragTouchOffsetX ?? 0
            let computedTargetX = max(0, min(contentWidth, value.location.x - offset))
            fields["computed_target_x"] = .double(Double(computedTargetX))
        }
        if let dragTouchOffsetX {
            fields["drag_touch_offset_x"] = .double(Double(dragTouchOffsetX))
            fields["drag_offset_reconstructed"] = .bool(dragTouchOffsetSource == "translation_reconstructed")
        }
        fields.merge(extraFields, uniquingKeysWith: { _, new in new })
        InteractionDiagnosticsLogger.shared.log(
            "input_subtitle_boundary_handle",
            fields: fields,
            flush: flush
        )
    }

    private func beginTouchFeedback() {
        releaseGraceToken = UUID()
        isReleaseGraceActive = false
        isTouchActive = true
    }

    private func endTouchFeedbackWithGrace() {
        isTouchActive = false
        isReleaseGraceActive = true
        let token = UUID()
        releaseGraceToken = token
        DispatchQueue.main.asyncAfter(deadline: .now() + BoundaryHandleInteractionTuning.releaseGraceDuration) {
            guard releaseGraceToken == token else { return }
            isReleaseGraceActive = false
        }
    }

    private func targetFrame(locationX: CGFloat) -> Int {
        let offset = dragTouchOffsetX ?? 0
        let targetX = max(0, min(contentWidth, locationX - offset))
        let frame = Int((targetX / max(contentWidth, 1) * CGFloat(max(totalFrames, 1))).rounded())
        return FrameClockSync.clampedFrame(frame, totalFrames: max(totalFrames, 1))
    }
}

/// SwiftUI wrapper of the retained lane's end-cap handle path.
struct SubtitleBoundaryHandleEndCapShape: Shape {
    let edge: SubtitleBoundaryEdge
    let hugsMinX: Bool

    func path(in rect: CGRect) -> Path {
        Path(
            SubtitleSegmentVisualContract.boundaryHandlePath(
                edge: edge,
                hugsMinX: hugsMinX,
                in: rect
            )
        )
    }
}

struct SubtitleBoundaryArrowShape: Shape {
    let edge: SubtitleBoundaryEdge

    func path(in rect: CGRect) -> Path {
        let centerY = rect.midY
        let headX = edge == .start ? rect.minX : rect.maxX
        let neckX = edge == .start
            ? rect.minX + rect.width * SubtitleBoundaryArrowMetrics.headToNeckWidthRatio
            : rect.maxX - rect.width * SubtitleBoundaryArrowMetrics.headToNeckWidthRatio
        let tailX = edge == .start ? rect.maxX : rect.minX
        let pointTopY = rect.minY
        let pointBottomY = rect.maxY
        let shaftTopY = centerY - rect.height * SubtitleBoundaryArrowMetrics.shaftHalfHeightRatio
        let shaftBottomY = centerY + rect.height * SubtitleBoundaryArrowMetrics.shaftHalfHeightRatio

        let v0 = CGPoint(x: headX, y: centerY)
        let v1 = CGPoint(x: neckX, y: pointTopY)
        let v2 = CGPoint(x: neckX, y: shaftTopY)
        let v3 = CGPoint(x: tailX, y: shaftTopY)
        let v4 = CGPoint(x: tailX, y: shaftBottomY)
        let v5 = CGPoint(x: neckX, y: shaftBottomY)
        let v6 = CGPoint(x: neckX, y: pointBottomY)

        var path = Path()
        let r: CGFloat = 1.2

        path.move(to: CGPoint(x: (headX + neckX) / 2, y: (centerY + pointTopY) / 2))
        path.addArc(tangent1End: v1, tangent2End: v2, radius: r)
        path.addArc(tangent1End: v2, tangent2End: v3, radius: r)
        path.addArc(tangent1End: v3, tangent2End: v4, radius: r)
        path.addArc(tangent1End: v4, tangent2End: v5, radius: r)
        path.addArc(tangent1End: v5, tangent2End: v6, radius: r)
        path.addArc(tangent1End: v6, tangent2End: v0, radius: r)
        path.addArc(tangent1End: v0, tangent2End: v1, radius: r)
        path.closeSubpath()
        return path
    }
}

struct DiamondHandleView: View {
    let segmentID: UUID
    let edge: SubtitleBoundaryEdge
    let isSelectedSegment: Bool
    let isMergePreviewActive: Bool
    let originX: CGFloat
    let contentWidth: CGFloat
    /// The retained subtitle vector scene owns shipping diamond pixels. This
    /// SwiftUI view remains mounted as the full-size gesture/accessibility
    /// target; A/B fallback callers leave the visual enabled.
    var showsVisual: Bool = true
    /// See ``SubtitleBoundaryArrowHandleView/dragViewportContentOffsetX``.
    var dragViewportContentOffsetX: CGFloat = 0
    var dragViewportWidth: CGFloat = 0
    let totalFrames: Int
    let preservesKeyboardOnTouch: Bool
    let isPlaying: Bool
    let onTouchBegan: () -> Void
    let onTouchEnded: () -> Void
    let onBeginDrag: () -> Void
    let onSelectSegment: () -> Void
    let onDragChanged: (Int) -> Void
    let onDragEnded: (Int) -> Void
    /// A trim that ends without `.onEnded` (system cancel or unmount).
    let onDragCancelled: () -> Void
    @State private var dragTouchOffsetX: CGFloat?
    @State private var dragTouchOffsetSource = ""
    @State private var isTouchActive = false
    @State private var isReleaseGraceActive = false
    @State private var releaseGraceToken = UUID()
    @State private var isHovered = false
    @State private var didBeginKeyboardPreservingTouch = false
    @State private var lastAcceptedTargetFrame: Int?
    /// Reset on lift AND on system cancellation; only the lift runs `.onEnded`
    /// (`TimelineHandleGestureInterruptionPolicy`).
    @GestureState private var isDragGestureLive = false

    var body: some View {
        let quality = AdaptiveResourceGovernor.shared.currentBudget.editorPresentationQuality
        ZStack {
            Rectangle().fill(Color.clear)
            if showsVisual {
                DesktopLikeDiamondView(visualState: diamondVisualState)
                    .frame(width: 18, height: 18)
                    .scaleEffect(CGFloat(diamondVisualState.scale))
                    .shadow(
                        color: quality.decorativeOverlayEffectsEnabled
                            ? Color(diamondVisualState.fill).opacity(
                                diamondShadowOpacity * quality.shadowOpacityMultiplier
                            )
                            : .clear,
                        radius: quality.decorativeOverlayEffectsEnabled
                            ? diamondShadowRadius
                            : 0
                    )
            }
        }
            .frame(width: 18, height: 18)
            .frame(
                width: BoundaryHandleInteractionTuning.touchTargetSize,
                height: BoundaryHandleInteractionTuning.touchTargetSize
            )
            .contentShape(Rectangle())
            .onHover { hovering in
                isHovered = hovering
            }
            .highPriorityGesture(dragGesture)
            .onChange(of: isDragGestureLive) { wasLive, isLive in
                // A cancelled drag kept its touch offset, so the next drag
                // skipped `onBeginDrag` and reused the stale offset.
                DispatchQueue.main.async {
                    guard TimelineHandleGestureInterruptionPolicy.isInterruption(
                        wasLive: wasLive,
                        isLive: isLive,
                        holdsDragState: dragTouchOffsetX != nil
                            || didBeginKeyboardPreservingTouch
                    ) else { return }
                    lastAcceptedTargetFrame = nil
                    resetInteractionState()
                }
            }
            .simultaneousGesture(keyboardPreservingTouchGesture)
            .accessibilityLabel(edge == .start ? "Start diamond handle" : "End diamond handle")
            .accessibilityValue(diamondVisualState.accessibilityValue)
            .accessibilityIdentifier(edge == .start ? "handle.diamond.start" : "handle.diamond.end")
            .onDisappear {
                resetInteractionState()
            }
    }

    private var isInteractionActive: Bool {
        isHovered || isTouchActive || isReleaseGraceActive || isMergePreviewActive
    }

    private var diamondVisualState: SubtitleBoundaryHandleVisualState {
        SubtitleBoundaryHandleVisualState.resolve(
            kind: .diamond,
            isSelected: isSelectedSegment,
            isMergePreviewActive: isMergePreviewActive
        )
    }

    private var diamondShadowOpacity: Double {
        if isMergePreviewActive {
            return 0.76
        }
        return isInteractionActive || isSelectedSegment ? 0.28 : 0
    }

    private var diamondShadowRadius: CGFloat {
        if isMergePreviewActive {
            return 8
        }
        return isInteractionActive || isSelectedSegment ? 3 : 0
    }

    private var dragGesture: some Gesture {
        DragGesture(
            minimumDistance: BoundaryHandleInteractionTuning.dragMinimumDistance,
            coordinateSpace: .named(TimelineBoundaryDragCoordinateSpace.name)
        )
            .updating($isDragGestureLive) { _, isLive, _ in isLive = true }
            .onChanged { value in
                beginKeyboardPreservingTouchIfNeeded()
                let continuity = dragSampleContinuity(locationX: value.location.x)
                guard continuity.isAccepted else {
                    logRejectedDragSample(
                        phase: "drag_changed",
                        reason: continuity.rejectionReason,
                        value: value
                    )
                    return
                }
                let wasFirstDragChange = dragTouchOffsetX == nil
                if dragTouchOffsetX == nil {
                    if value.translation.width != 0 {
                        dragTouchOffsetX = value.location.x - (originX + value.translation.width)
                        dragTouchOffsetSource = "translation_reconstructed"
                    } else {
                        dragTouchOffsetX = value.startLocation.x - originX
                        dragTouchOffsetSource = "start_location"
                    }
                    beginTouchFeedback()
                    // Establish the paired-boundary session first, then select
                    // its segment synchronously. This preserves an active text
                    // editor while letting an idle neighbour diamond become the
                    // active red handle without waiting for a later gesture.
                    onBeginDrag()
                    onSelectSegment()
                }
                let targetFrame = targetFrame(locationX: value.location.x)
                lastAcceptedTargetFrame = targetFrame
                logHandleInteraction(
                    phase: wasFirstDragChange ? "drag_begin" : "drag_changed",
                    targetFrame: targetFrame,
                    value: value
                )
                onDragChanged(targetFrame)
            }
            .onEnded { value in
                let releaseContinuity = dragSampleContinuity(locationX: value.location.x)
                let targetFrame = releaseContinuity.isAccepted
                    ? targetFrame(locationX: value.location.x)
                    : (lastAcceptedTargetFrame ?? targetFrame(locationX: originX + (dragTouchOffsetX ?? 0)))
                if !releaseContinuity.isAccepted {
                    logRejectedDragSample(
                        phase: "drag_ended",
                        reason: releaseContinuity.rejectionReason,
                        value: value,
                        committedTargetFrame: targetFrame
                    )
                }
                logHandleInteraction(
                    phase: "drag_ended",
                    targetFrame: targetFrame,
                    value: value,
                    flush: true
                )
                onDragEnded(targetFrame)
                dragTouchOffsetX = nil
                dragTouchOffsetSource = ""
                lastAcceptedTargetFrame = nil
                endTouchFeedbackWithGrace()
                endKeyboardPreservingTouchIfNeeded()
            }
    }

    private func dragSampleContinuity(
        locationX: CGFloat
    ) -> SubtitleBoundaryDragCoordinateContinuityPolicy.Verdict {
        SubtitleBoundaryDragCoordinateContinuityPolicy.evaluate(
            locationX: locationX,
            contentOffsetX: dragViewportContentOffsetX,
            viewportWidth: dragViewportWidth,
            contentWidth: contentWidth
        )
    }

    private func logRejectedDragSample(
        phase: String,
        reason: String,
        value: DragGesture.Value,
        committedTargetFrame: Int? = nil
    ) {
        var extra: [String: AutomationLogValue] = [
            "rejected_sample_phase": .string(phase),
            "rejection_reason": .string(reason),
            "drag_viewport_content_offset_x": .double(Double(dragViewportContentOffsetX)),
            "drag_viewport_width": .double(Double(dragViewportWidth)),
            "last_accepted_target_frame": .int(lastAcceptedTargetFrame ?? -1)
        ]
        if let committedTargetFrame {
            extra["committed_target_frame"] = .int(committedTargetFrame)
        }
        logHandleInteraction(
            phase: "coordinate_space_sample_rejected",
            targetFrame: nil,
            value: value,
            extraFields: extra,
            flush: true
        )
    }

    private var keyboardPreservingTouchGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { _ in
                beginKeyboardPreservingTouchIfNeeded()
            }
            .onEnded { _ in
                endKeyboardPreservingTouchIfNeeded()
            }
    }

    private func resetInteractionState() {
        let shouldLogReset = BoundaryHandleLifecycleDiagnosticsPolicy.shouldLogReset(
            hadInteractionState: hasActiveInteractionState
        )
        let cancelsTrim = dragTouchOffsetX != nil
        dragTouchOffsetX = nil
        dragTouchOffsetSource = ""
        isTouchActive = false
        isReleaseGraceActive = false
        releaseGraceToken = UUID()
        isHovered = false
        if shouldLogReset {
            logHandleInteraction(phase: "reset", targetFrame: nil, flush: true)
        }
        endKeyboardPreservingTouchIfNeeded()
        if cancelsTrim {
            onDragCancelled()
        }
    }

    private var hasActiveInteractionState: Bool {
        dragTouchOffsetX != nil ||
            isTouchActive ||
            isReleaseGraceActive ||
            isHovered ||
            didBeginKeyboardPreservingTouch
    }

    private func beginKeyboardPreservingTouchIfNeeded() {
        let _ = logKeyboardLifecycleFunction()
        guard preservesKeyboardOnTouch, !didBeginKeyboardPreservingTouch else { return }
        didBeginKeyboardPreservingTouch = true
        logHandleInteraction(phase: "keyboard_preserve_began", targetFrame: nil)
        onTouchBegan()
    }

    private func endKeyboardPreservingTouchIfNeeded() {
        let _ = logKeyboardLifecycleFunction()
        guard didBeginKeyboardPreservingTouch else { return }
        didBeginKeyboardPreservingTouch = false
        logHandleInteraction(phase: "keyboard_preserve_ended", targetFrame: nil, flush: true)
        onTouchEnded()
    }

    private func logHandleInteraction(
        phase: String,
        targetFrame: Int?,
        value: DragGesture.Value? = nil,
        extraFields: [String: AutomationLogValue] = [:],
        flush: Bool = false
    ) {
        var fields: [String: AutomationLogValue] = [
            "screen": .string("editor"),
            "input_kind": .string("touch"),
            "touch_window_kind": .string("subtitle_boundary_handle"),
            "is_playing": .bool(isPlaying),
            "handle_kind": .string("diamond"),
            "drag_handle_kind": .string("diamond"),
            "phase": .string(phase),
            "drag_phase": .string(phase),
            "segment_id": .string(segmentID.uuidString),
            "edge": .string(edge.rawValue),
            "drag_edge": .string(edge.rawValue),
            "behavior": .string(SubtitleBoundaryDragBehavior.pairedBoundary.rawValue),
            "preserves_keyboard": .bool(preservesKeyboardOnTouch),
            "is_selected_segment": .bool(isSelectedSegment),
            "is_merge_preview_active": .bool(isMergePreviewActive),
            "is_touch_active": .bool(isTouchActive),
            "is_release_grace_active": .bool(isReleaseGraceActive),
            "original_edge_frame": .int(self.targetFrame(locationX: originX + (dragTouchOffsetX ?? 0))),
            "drag_touch_offset_initialized": .bool(dragTouchOffsetX != nil),
            "drag_touch_offset_source": .string(dragTouchOffsetSource)
        ]
        if let targetFrame {
            fields["target_frame"] = .int(targetFrame)
            fields["resolved_target_frame"] = .int(targetFrame)
            let originalFrame = self.targetFrame(locationX: originX + (dragTouchOffsetX ?? 0))
            fields["target_frame_delta_from_original"] = .int(targetFrame - originalFrame)
        }
        if let value {
            fields["start_location_x"] = .double(Double(value.startLocation.x))
            fields["drag_start_location_x"] = .double(Double(value.startLocation.x))
            fields["location_x"] = .double(Double(value.location.x))
            fields["drag_current_location_x"] = .double(Double(value.location.x))
            fields["location_y"] = .double(Double(value.location.y))
            fields["translation_x"] = .double(Double(value.translation.width))
            fields["drag_translation_x"] = .double(Double(value.translation.width))
            fields["translation_y"] = .double(Double(value.translation.height))
            let offset = dragTouchOffsetX ?? 0
            let computedTargetX = max(0, min(contentWidth, value.location.x - offset))
            fields["computed_target_x"] = .double(Double(computedTargetX))
        }
        if let dragTouchOffsetX {
            fields["drag_touch_offset_x"] = .double(Double(dragTouchOffsetX))
            fields["drag_offset_reconstructed"] = .bool(dragTouchOffsetSource == "translation_reconstructed")
        }
        fields.merge(extraFields) { _, new in new }
        InteractionDiagnosticsLogger.shared.log(
            "input_subtitle_boundary_handle",
            fields: fields,
            flush: flush
        )
    }

    private func beginTouchFeedback() {
        releaseGraceToken = UUID()
        isReleaseGraceActive = false
        isTouchActive = true
    }

    private func endTouchFeedbackWithGrace() {
        isTouchActive = false
        isReleaseGraceActive = true
        let token = UUID()
        releaseGraceToken = token
        DispatchQueue.main.asyncAfter(deadline: .now() + BoundaryHandleInteractionTuning.releaseGraceDuration) {
            guard releaseGraceToken == token else { return }
            isReleaseGraceActive = false
        }
    }

    private func targetFrame(locationX: CGFloat) -> Int {
        let offset = dragTouchOffsetX ?? 0
        let targetX = max(0, min(contentWidth, locationX - offset))
        let frame = Int((targetX / max(contentWidth, 1) * CGFloat(max(totalFrames, 1))).rounded())
        return FrameClockSync.clampedFrame(frame, totalFrames: max(totalFrames, 1))
    }
}

enum BoundaryHandleInteractionTuning {
    static let maxVisibleDurationForArrows: TimeInterval = 60
    static let touchTargetSize: CGFloat = 52
    static let arrowVisibleWidth: CGFloat = SubtitleBoundaryArrowMetrics.visibleWidth
    static let arrowVisibleHeight: CGFloat = SubtitleBoundaryArrowMetrics.visibleHeight
    static let arrowInteriorInset: CGFloat = 3
    static let arrowStackOffset: CGFloat = 12
    static let arrowStackShiftX: CGFloat = 8
    static let dragMinimumDistance: CGFloat = 3
    static let releaseGraceDuration: TimeInterval = 0.18
    static let mergeProposalPauseDuration: TimeInterval = 0.60
    static let mergeProposalPauseSnapDistance: Int = 4
}

enum SubtitleBoundaryArrowHandleLayoutPolicy {
    static let extraTouchWidth: CGFloat = 20
    static let touchTargetWidth =
        BoundaryHandleInteractionTuning.touchTargetSize + extraTouchWidth
}

nonisolated enum BoundaryHandleLifecycleDiagnosticsPolicy {
    /// Log a handle reset only when there was interaction state to reset.
    ///
    /// The old `hadInteractionState || !isPlaying` form logged EVERY paused
    /// reset — and every handle leaving the render window fires
    /// `.onDisappear -> resetInteractionState()`, so an edit-mode (always
    /// paused) trackpad drag emitted a synchronous-flush log per handle per
    /// window shift: 3,684 no-state resets in ~20s with 1,200/s bursts
    /// (94-100 per millisecond) in the 01.00.71 owner log, freezing the main
    /// thread (edit-mode lag) and terminating the app mid-drag. State-free
    /// resets carry no diagnostic value; every meaningful reset still logs.
    static func shouldLogReset(hadInteractionState: Bool) -> Bool {
        hadInteractionState
    }
}

struct DesktopLikeDiamondView: View {
    let visualState: SubtitleBoundaryHandleVisualState

    private var outlineWidth: CGFloat {
        SubtitleSegmentVisualContract.diamondOutlineWidth(
            isHighlighted: visualState.isHighlighted
        )
    }

    var body: some View {
        ZStack {
            DiamondShape()
                .fill(
                    Color(visualState.fill).opacity(
                        Double(
                            visualState.fill == EditorAccentThemeRuntime.currentTheme.boundaryHandleColors.diamondSelected
                                ? SubtitleSegmentVisualContract.selectedDiamondOpacity
                                : SubtitleSegmentVisualContract.sharpSegmentOpacity
                        )
                    )
                )
                .overlay(
                    DiamondShape()
                        .stroke(
                            Color.black.opacity(
                                Double(
                                    SubtitleSegmentVisualContract
                                        .diamondOutlineOpacity
                                )
                            ),
                            lineWidth: outlineWidth
                        )
                )
            // The retained lane strokes this mark as part of the diamond path,
            // so it always carries the outline width and alpha. Deriving both
            // from the shared contract keeps the two lanes identical instead of
            // leaving the page glyph a thinner, paler one-point copy.
            Rectangle()
                .fill(
                    Color.black.opacity(
                        Double(
                            SubtitleSegmentVisualContract.diamondOutlineOpacity
                        )
                    )
                )
                .frame(
                    width: SubtitleSegmentVisualContract.diamondMarkWidth,
                    height: outlineWidth
                )
        }
    }
}

private extension Color {
    init(_ rgb: SubtitleBoundaryHandleRGB) {
        self.init(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}

struct DiamondShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        path.closeSubpath()
        return path
    }
}
