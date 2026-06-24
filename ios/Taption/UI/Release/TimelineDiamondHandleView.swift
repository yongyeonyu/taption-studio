import SwiftUI
import Foundation

struct DiamondGuideLineView: View {
    var body: some View {
        Path { path in
            path.move(to: CGPoint(x: 0.5, y: 0))
            path.addLine(to: CGPoint(x: 0.5, y: 1_000))
        }
        .trim(from: 0, to: 1)
        .stroke(
            Color.white.opacity(0.34),
            style: StrokeStyle(lineWidth: 0.7, lineCap: .round, dash: [2, 4])
        )
        .frame(width: 1)
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct SubtitleBoundaryArrowView: View {
    let edge: SubtitleBoundaryEdge

    var body: some View {
        SubtitleBoundaryArrowShape(edge: edge)
            .fill(Color.white.opacity(0.56))
            .overlay(
                SubtitleBoundaryArrowShape(edge: edge)
                    .stroke(Color.black.opacity(0.92), lineWidth: 1)
            )
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct SubtitleBoundaryArrowHandleView: View {
    let segmentID: UUID
    let edge: SubtitleBoundaryEdge
    let isMergePreviewActive: Bool
    let isErrorSegment: Bool
    let isMovingMode: Bool
    let allowsMovingMode: Bool
    let originX: CGFloat
    let contentWidth: CGFloat
    let totalFrames: Int
    let touchTargetHeight: CGFloat
    let visualOffsetY: CGFloat
    let preservesKeyboardOnTouch: Bool
    var showsVisualChrome = true
    let onTouchBegan: () -> Void
    let onTouchEnded: () -> Void
    let onBeginDrag: (SubtitleBoundaryDragBehavior) -> Void
    let onSelectSegment: () -> Void
    let onDragChanged: (Int, SubtitleBoundaryDragBehavior) -> Void
    let onDragEnded: (Int, SubtitleBoundaryDragBehavior) -> Void
    @State private var dragTouchOffsetX: CGFloat?
    @State private var dragTouchOffsetSource = ""
    @State private var isTouchActive = false
    @State private var isReleaseGraceActive = false
    @State private var releaseGraceToken = UUID()
    @State private var isHovered = false
    @State private var didSelectByTouch = false
    @State private var localIsMovingMode = false
    @State private var longPressWorkItem: DispatchWorkItem? = nil
    @State private var didBeginKeyboardPreservingTouch = false
    @State private var lastDispatchedDragFrame: Int?
    @State private var lastDispatchedDragBehavior: SubtitleBoundaryDragBehavior?
    @State private var lastLoggedInteractionUptime: TimeInterval?

    var body: some View {
        let originalWidth = BoundaryHandleInteractionTuning.touchTargetSize
        let compactEditingWidth = BoundaryHandleInteractionTuning.arrowVisibleWidth + 4
        let extraWidth: CGFloat = preservesKeyboardOnTouch ? 0 : 20
        let expandedWidth = preservesKeyboardOnTouch
            ? compactEditingWidth
            : originalWidth + extraWidth
        let offsetX = edge == .start ? (extraWidth / 2) : -(extraWidth / 2)
        let arrowOffsetX = edge == .start ? -(extraWidth / 2) : (extraWidth / 2)

        ZStack {
            Rectangle().fill(Color.clear)
            if showsVisualChrome {
                SubtitleBoundaryArrowShape(edge: edge)
                    .fill(Color(arrowVisualState.fill))
                    .overlay(
                        SubtitleBoundaryArrowShape(edge: edge)
                            .stroke(Color.black.opacity(0.94), lineWidth: isInteractionActive ? 1.4 : 1)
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
        .simultaneousGesture(keyboardPreservingTouchGesture)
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

    private var arrowVisualState: SubtitleBoundaryHandleVisualState {
        SubtitleBoundaryHandleVisualState.resolve(
            kind: .arrow,
            isSelected: isHovered || isTouchActive || isReleaseGraceActive,
            isMergePreviewActive: isMergePreviewActive,
            isErrorSegment: isErrorSegment,
            isMovingMode: isMovingMode || localIsMovingMode
        )
    }

    private var dragGesture: some Gesture {
        DragGesture(
            minimumDistance: 0,
            coordinateSpace: .named(TimelineBoundaryDragCoordinateSpace.name)
        )
            .onChanged { value in
                beginKeyboardPreservingTouchIfNeeded()
                let wasFirstDragChange = dragTouchOffsetX == nil
                let skipsTouchSelectForKeyboardPreservation = preservesKeyboardOnTouch
                if wasFirstDragChange {
                    logHandleInteraction(
                        phase: "boundary_drag_route_order",
                        behavior: localIsMovingMode ? .singleEdgeMove : .singleEdge,
                        targetFrame: nil,
                        value: value,
                        extraFields: [
                            "begin_drag_before_touch_select": .bool(skipsTouchSelectForKeyboardPreservation),
                            "skipped_touch_select_for_keyboard_preservation": .bool(skipsTouchSelectForKeyboardPreservation),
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
                    onBeginDrag(localIsMovingMode ? .singleEdgeMove : .singleEdge)
                    
                    let workItem = DispatchWorkItem {
                        guard allowsMovingMode else { return }
                        localIsMovingMode = true
                        EditorHaptics.triggerMediumFeedback()
                        logHandleInteraction(
                            phase: "move_mode_activated",
                            behavior: .singleEdgeMove,
                            targetFrame: nil
                        )
                        onBeginDrag(.singleEdgeMove)
                    }
                    longPressWorkItem = workItem
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: workItem)
                }
                
                if !localIsMovingMode {
                    let travel = sqrt(value.translation.width * value.translation.width + value.translation.height * value.translation.height)
                    if travel > 10 {
                        longPressWorkItem?.cancel()
                        longPressWorkItem = nil
                    }
                }
                
                let behavior: SubtitleBoundaryDragBehavior = localIsMovingMode ? .singleEdgeMove : .singleEdge
                let targetFrame = targetFrame(locationX: value.location.x)
                guard targetFrame != lastDispatchedDragFrame
                    || behavior != lastDispatchedDragBehavior else {
                    return
                }
                lastDispatchedDragFrame = targetFrame
                lastDispatchedDragBehavior = behavior
                logHandleInteraction(
                    phase: wasFirstDragChange ? "drag_begin" : "drag_changed",
                    behavior: behavior,
                    targetFrame: targetFrame,
                    value: value
                )
                onDragChanged(targetFrame, behavior)
            }
            .onEnded { value in
                longPressWorkItem?.cancel()
                longPressWorkItem = nil
                
                let behavior: SubtitleBoundaryDragBehavior = localIsMovingMode ? .singleEdgeMove : .singleEdge
                let targetFrame = targetFrame(locationX: value.location.x)
                logHandleInteraction(
                    phase: "drag_ended",
                    behavior: behavior,
                    targetFrame: targetFrame,
                    value: value,
                    flush: true
                )
                onDragEnded(targetFrame, behavior)
                dragTouchOffsetX = nil
                dragTouchOffsetSource = ""
                lastDispatchedDragFrame = nil
                lastDispatchedDragBehavior = nil
                endTouchFeedbackWithGrace()
                didSelectByTouch = false
                localIsMovingMode = false
                endKeyboardPreservingTouchIfNeeded()
            }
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
        let hadInteractionState = longPressWorkItem != nil
            || dragTouchOffsetX != nil
            || !dragTouchOffsetSource.isEmpty
            || lastDispatchedDragFrame != nil
            || lastDispatchedDragBehavior != nil
            || isTouchActive
            || isReleaseGraceActive
            || isHovered
            || didSelectByTouch
            || localIsMovingMode
            || didBeginKeyboardPreservingTouch
        longPressWorkItem?.cancel()
        longPressWorkItem = nil
        dragTouchOffsetX = nil
        dragTouchOffsetSource = ""
        lastDispatchedDragFrame = nil
        lastDispatchedDragBehavior = nil
        isTouchActive = false
        isReleaseGraceActive = false
        releaseGraceToken = UUID()
        isHovered = false
        didSelectByTouch = false
        localIsMovingMode = false
        lastLoggedInteractionUptime = nil
        if hadInteractionState {
            logHandleInteraction(phase: "reset", behavior: nil, targetFrame: nil, flush: true)
        }
        endKeyboardPreservingTouchIfNeeded()
    }

    private func beginKeyboardPreservingTouchIfNeeded() {
        guard preservesKeyboardOnTouch, !didBeginKeyboardPreservingTouch else { return }
        didBeginKeyboardPreservingTouch = true
        logHandleInteraction(phase: "keyboard_preserve_began", behavior: nil, targetFrame: nil)
        onTouchBegan()
    }

    private func endKeyboardPreservingTouchIfNeeded() {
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
        let now = ProcessInfo.processInfo.systemUptime
        let previousUptime = lastLoggedInteractionUptime
        lastLoggedInteractionUptime = now
        let eventDeltaMS = previousUptime.map { max(0, Int(((now - $0) * 1000).rounded())) } ?? -1
        var fields: [String: AutomationLogValue] = [
            "screen": .string("editor"),
            "input_kind": .string("touch"),
            "handle_kind": .string("arrow"),
            "drag_handle_kind": .string("arrow"),
            "phase": .string(phase),
            "drag_phase": .string(phase),
            "segment_id": .string(segmentID.uuidString),
            "edge": .string(edge.rawValue),
            "drag_edge": .string(edge.rawValue),
            "preserves_keyboard": .bool(preservesKeyboardOnTouch),
            "is_moving_mode": .bool(localIsMovingMode),
            "is_long_press_activated": .bool(localIsMovingMode),
            "allows_moving_mode": .bool(allowsMovingMode),
            "is_merge_preview_active": .bool(isMergePreviewActive),
            "is_error_segment": .bool(isErrorSegment),
            "is_touch_active": .bool(isTouchActive),
            "is_release_grace_active": .bool(isReleaseGraceActive),
            "original_edge_frame": .int(self.targetFrame(locationX: originX + (dragTouchOffsetX ?? 0))),
            "drag_touch_offset_initialized": .bool(dragTouchOffsetX != nil),
            "drag_touch_offset_source": .string(dragTouchOffsetSource),
            "interaction_event_delta_ms": .int(eventDeltaMS)
        ]
        if phase == "drag_changed" {
            fields["drag_changed_delta_ms"] = .int(eventDeltaMS)
        }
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
    let totalFrames: Int
    let preservesKeyboardOnTouch: Bool
    var showsVisualChrome = true
    let onTouchBegan: () -> Void
    let onTouchEnded: () -> Void
    let onBeginDrag: () -> Void
    let onDragChanged: (Int) -> Void
    let onDragEnded: (Int) -> Void
    @State private var dragTouchOffsetX: CGFloat?
    @State private var dragTouchOffsetSource = ""
    @State private var isTouchActive = false
    @State private var isReleaseGraceActive = false
    @State private var releaseGraceToken = UUID()
    @State private var isHovered = false
    @State private var didBeginKeyboardPreservingTouch = false
    @State private var lastDispatchedDragFrame: Int?
    @State private var lastLoggedInteractionUptime: TimeInterval?

    var body: some View {
        Group {
            if showsVisualChrome {
                DesktopLikeDiamondView(visualState: diamondVisualState)
                    .frame(width: 18, height: 18)
                    .scaleEffect(CGFloat(diamondVisualState.scale))
                    .shadow(
                        color: Color(diamondVisualState.fill).opacity(diamondShadowOpacity),
                        radius: diamondShadowRadius
                    )
            } else {
                Rectangle()
                    .fill(Color.clear)
                    .frame(width: 18, height: 18)
            }
        }
            .frame(
                width: BoundaryHandleInteractionTuning.touchTargetSize,
                height: BoundaryHandleInteractionTuning.touchTargetSize
            )
            .contentShape(Rectangle())
            .onHover { hovering in
                isHovered = hovering
            }
            .highPriorityGesture(dragGesture)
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
            .onChanged { value in
                beginKeyboardPreservingTouchIfNeeded()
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
                    onBeginDrag()
                }
                let targetFrame = targetFrame(locationX: value.location.x)
                guard targetFrame != lastDispatchedDragFrame else { return }
                lastDispatchedDragFrame = targetFrame
                logHandleInteraction(
                    phase: wasFirstDragChange ? "drag_begin" : "drag_changed",
                    targetFrame: targetFrame,
                    value: value
                )
                onDragChanged(targetFrame)
            }
            .onEnded { value in
                let targetFrame = targetFrame(locationX: value.location.x)
                logHandleInteraction(
                    phase: "drag_ended",
                    targetFrame: targetFrame,
                    value: value,
                    flush: true
                )
                onDragEnded(targetFrame)
                dragTouchOffsetX = nil
                dragTouchOffsetSource = ""
                lastDispatchedDragFrame = nil
                endTouchFeedbackWithGrace()
                endKeyboardPreservingTouchIfNeeded()
            }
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
        let hadInteractionState = dragTouchOffsetX != nil
            || !dragTouchOffsetSource.isEmpty
            || lastDispatchedDragFrame != nil
            || isTouchActive
            || isReleaseGraceActive
            || isHovered
            || didBeginKeyboardPreservingTouch
        dragTouchOffsetX = nil
        dragTouchOffsetSource = ""
        lastDispatchedDragFrame = nil
        isTouchActive = false
        isReleaseGraceActive = false
        releaseGraceToken = UUID()
        isHovered = false
        lastLoggedInteractionUptime = nil
        if hadInteractionState {
            logHandleInteraction(phase: "reset", targetFrame: nil, flush: true)
        }
        endKeyboardPreservingTouchIfNeeded()
    }

    private func beginKeyboardPreservingTouchIfNeeded() {
        guard preservesKeyboardOnTouch, !didBeginKeyboardPreservingTouch else { return }
        didBeginKeyboardPreservingTouch = true
        logHandleInteraction(phase: "keyboard_preserve_began", targetFrame: nil)
        onTouchBegan()
    }

    private func endKeyboardPreservingTouchIfNeeded() {
        guard didBeginKeyboardPreservingTouch else { return }
        didBeginKeyboardPreservingTouch = false
        logHandleInteraction(phase: "keyboard_preserve_ended", targetFrame: nil, flush: true)
        onTouchEnded()
    }

    private func logHandleInteraction(
        phase: String,
        targetFrame: Int?,
        value: DragGesture.Value? = nil,
        flush: Bool = false
    ) {
        let now = ProcessInfo.processInfo.systemUptime
        let previousUptime = lastLoggedInteractionUptime
        lastLoggedInteractionUptime = now
        let eventDeltaMS = previousUptime.map { max(0, Int(((now - $0) * 1000).rounded())) } ?? -1
        var fields: [String: AutomationLogValue] = [
            "screen": .string("editor"),
            "input_kind": .string("touch"),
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
            "drag_touch_offset_source": .string(dragTouchOffsetSource),
            "interaction_event_delta_ms": .int(eventDeltaMS)
        ]
        if phase == "drag_changed" {
            fields["drag_changed_delta_ms"] = .int(eventDeltaMS)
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
    static let diamondWidgetCenterY: CGFloat = touchTargetSize / 2
    static let arrowVisibleWidth: CGFloat = SubtitleBoundaryArrowMetrics.visibleWidth
    static let arrowVisibleHeight: CGFloat = SubtitleBoundaryArrowMetrics.visibleHeight
    static let arrowInteriorInset: CGFloat = 6
    static let arrowStackOffset: CGFloat = 12
    static let arrowStackShiftX: CGFloat = 8
    static let dragMinimumDistance: CGFloat = 3
    static let releaseGraceDuration: TimeInterval = 0.18
    static let mergeProposalPauseDuration: TimeInterval = 0.60
    static let mergeProposalPauseSnapDistance: Int = 4
}

enum TimelineBoundaryHandleInputTargetFactory {
    static func diamond(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        center: CGPoint,
        originX: CGFloat? = nil
    ) -> TimelineBoundaryHandleInputTarget {
        let size = BoundaryHandleInteractionTuning.touchTargetSize
        return TimelineBoundaryHandleInputTarget(
            segmentID: segmentID,
            edge: edge,
            kind: .diamond,
            initialBehavior: .pairedBoundary,
            allowsMovingMode: false,
            originX: originX,
            rect: CGRect(
                x: center.x - size / 2,
                y: center.y - size / 2,
                width: size,
                height: size
            )
        )
    }

    static func arrow(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        originX: CGFloat,
        centerX: CGFloat,
        touchTargetCenterY: CGFloat,
        touchTargetHeight: CGFloat,
        preservesKeyboardOnTouch: Bool,
        allowsMovingMode: Bool
    ) -> TimelineBoundaryHandleInputTarget {
        let originalWidth = BoundaryHandleInteractionTuning.touchTargetSize
        let compactEditingWidth = BoundaryHandleInteractionTuning.arrowVisibleWidth + 4
        let extraWidth: CGFloat = preservesKeyboardOnTouch ? 0 : 20
        let expandedWidth = preservesKeyboardOnTouch
            ? compactEditingWidth
            : originalWidth + extraWidth
        let offsetX = edge == .start ? (extraWidth / 2) : -(extraWidth / 2)
        return TimelineBoundaryHandleInputTarget(
            segmentID: segmentID,
            edge: edge,
            kind: .arrow,
            initialBehavior: .singleEdge,
            allowsMovingMode: allowsMovingMode,
            originX: originX,
            rect: CGRect(
                x: centerX + offsetX - expandedWidth / 2,
                y: touchTargetCenterY - touchTargetHeight / 2,
                width: expandedWidth,
                height: touchTargetHeight
            )
        )
    }
}

struct DesktopLikeDiamondView: View {
    let visualState: SubtitleBoundaryHandleVisualState

    var body: some View {
        ZStack {
            DiamondShape()
                .fill(Color(visualState.fill).opacity(visualState.fill == .fluorescentRed ? 0.7 : 1.0))
                .overlay(
                    DiamondShape()
                        .stroke(Color.black.opacity(0.94), lineWidth: visualState.isHighlighted ? 1.8 : 1.2)
                )
            Rectangle()
                .fill(Color.black.opacity(0.82))
                .frame(width: 8, height: 1)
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

struct TimelineBoundaryHandleRenderPrimitives {
    var rects: [TimelineRenderRectPrimitive] = []
    var polygons: [TimelineRenderPolygonPrimitive] = []

    var isEmpty: Bool {
        rects.isEmpty && polygons.isEmpty
    }

    mutating func append(_ other: TimelineBoundaryHandleRenderPrimitives) {
        rects.append(contentsOf: other.rects)
        polygons.append(contentsOf: other.polygons)
    }
}

@MainActor
enum SubtitleBoundaryHandlePrimitiveFactory {
    static func diamondGuide(
        x: CGFloat,
        minY: CGFloat,
        height: CGFloat
    ) -> TimelineBoundaryHandleRenderPrimitives {
        let safeHeight = max(0, height)
        guard safeHeight > 0 else { return TimelineBoundaryHandleRenderPrimitives() }
        var rects: [TimelineRenderRectPrimitive] = []
        let dashHeight: CGFloat = 2
        let dashGap: CGFloat = 4
        let color = TimelineRenderColor(red: 1, green: 1, blue: 1, alpha: 0.34)
        var y = minY
        let maxY = minY + safeHeight
        while y < maxY {
            let height = min(dashHeight, maxY - y)
            rects.append(
                TimelineRenderRectPrimitive(
                    role: .diamondGuide,
                    rect: CGRect(x: x - 0.35, y: y, width: 0.7, height: height),
                    fill: color
                )
            )
            y += dashHeight + dashGap
        }
        return TimelineBoundaryHandleRenderPrimitives(rects: rects)
    }

    static func diamond(
        center: CGPoint,
        visualState: SubtitleBoundaryHandleVisualState
    ) -> TimelineBoundaryHandleRenderPrimitives {
        let size = CGFloat(18 * visualState.scale)
        let strokeWidth: CGFloat = visualState.isHighlighted ? 1.8 : 1.2
        let outerRect = CGRect(
            x: center.x - size / 2,
            y: center.y - size / 2,
            width: size,
            height: size
        )
        let innerRect = outerRect.insetBy(dx: strokeWidth, dy: strokeWidth)
        let fillAlpha = visualState.fill == .fluorescentRed ? 0.7 : 1.0
        return TimelineBoundaryHandleRenderPrimitives(
            rects: [
                TimelineRenderRectPrimitive(
                    role: .diamondMark,
                    rect: CGRect(x: center.x - 4, y: center.y - 0.5, width: 8, height: 1),
                    fill: TimelineRenderColor(red: 0, green: 0, blue: 0, alpha: 0.82)
                )
            ],
            polygons: [
                TimelineRenderPolygonPrimitive(
                    role: .diamondStroke,
                    points: diamondPoints(in: outerRect),
                    fill: TimelineRenderColor(red: 0, green: 0, blue: 0, alpha: 0.94)
                ),
                TimelineRenderPolygonPrimitive(
                    role: .diamondFill,
                    points: diamondPoints(in: innerRect),
                    fill: color(visualState.fill, alpha: fillAlpha)
                )
            ]
        )
    }

    static func boundaryArrow(
        edge: SubtitleBoundaryEdge,
        center: CGPoint,
        size: CGSize,
        visualState: SubtitleBoundaryHandleVisualState
    ) -> TimelineBoundaryHandleRenderPrimitives {
        let lineWidth: CGFloat = visualState.isHighlighted ? 1.4 : 1
        let outerRect = CGRect(
            x: center.x - size.width / 2,
            y: center.y - size.height / 2,
            width: size.width,
            height: size.height
        )
        let innerRect = outerRect.insetBy(dx: lineWidth, dy: lineWidth)
        return TimelineBoundaryHandleRenderPrimitives(
            polygons: [
                TimelineRenderPolygonPrimitive(
                    role: .boundaryArrowStroke,
                    points: arrowPoints(edge: edge, in: outerRect),
                    fill: TimelineRenderColor(red: 0, green: 0, blue: 0, alpha: 0.94)
                ),
                TimelineRenderPolygonPrimitive(
                    role: .boundaryArrowFill,
                    points: arrowPoints(edge: edge, in: innerRect),
                    fill: color(visualState.fill)
                )
            ]
        )
    }

    private static func diamondPoints(in rect: CGRect) -> [CGPoint] {
        [
            CGPoint(x: rect.midX, y: rect.minY),
            CGPoint(x: rect.maxX, y: rect.midY),
            CGPoint(x: rect.midX, y: rect.maxY),
            CGPoint(x: rect.minX, y: rect.midY)
        ]
    }

    private static func arrowPoints(
        edge: SubtitleBoundaryEdge,
        in rect: CGRect
    ) -> [CGPoint] {
        let centerY = rect.midY
        let headX = edge == .start ? rect.minX : rect.maxX
        let neckX = edge == .start
            ? rect.minX + rect.width * SubtitleBoundaryArrowMetrics.headToNeckWidthRatio
            : rect.maxX - rect.width * SubtitleBoundaryArrowMetrics.headToNeckWidthRatio
        let tailX = edge == .start ? rect.maxX : rect.minX
        let shaftTopY = centerY - rect.height * SubtitleBoundaryArrowMetrics.shaftHalfHeightRatio
        let shaftBottomY = centerY + rect.height * SubtitleBoundaryArrowMetrics.shaftHalfHeightRatio
        return [
            CGPoint(x: headX, y: centerY),
            CGPoint(x: neckX, y: rect.minY),
            CGPoint(x: neckX, y: shaftTopY),
            CGPoint(x: tailX, y: shaftTopY),
            CGPoint(x: tailX, y: shaftBottomY),
            CGPoint(x: neckX, y: shaftBottomY),
            CGPoint(x: neckX, y: rect.maxY)
        ]
    }

    private static func color(
        _ rgb: SubtitleBoundaryHandleRGB,
        alpha: CGFloat = 1
    ) -> TimelineRenderColor {
        TimelineRenderColor(
            red: CGFloat(rgb.red),
            green: CGFloat(rgb.green),
            blue: CGFloat(rgb.blue),
            alpha: alpha
        )
    }
}
