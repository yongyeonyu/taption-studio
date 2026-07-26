import SwiftUI

extension SegmentTimelineBlockView {
    var segmentTouchSelectionGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { _ in
                guard !isInteractionLocked, !isTextEditing else { return }
                primeTouchSelectionIfNeeded()
            }
            .onEnded { value in
                handleTouchSelectionEnded(value)
                didPrimeTouchSelection = false
            }
    }

    var gapSingleTapGesture: some Gesture {
        SpatialTapGesture(coordinateSpace: .local)
            .onEnded { value in
                guard !isInteractionLocked, !isTextEditing, block.segment.isGap else { return }
                handleGapSingleTap(value.location.x)
            }
    }

    var segmentDoubleTapEditingGesture: some Gesture {
        TapGesture(count: 2)
            .onEnded {
                guard !isInteractionLocked, !isTextEditing, !block.segment.isGap else { return }
                // Owner (07-18): entry is pencil/F2-only — double tap only
                // retargets an active session (selection was already primed
                // by the touch-selection gesture).
                guard shouldTransferEditingSessionOnSingleTap else { return }
                onBeginTextEditing(block.segment.id)
            }
    }

    var segmentBodyGesture: some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .named(TimelineBoundaryDragCoordinateSpace.name))
            .onChanged { value in
                guard !isInteractionLocked, !isTextEditing else { return }
                guard !allowsSurfacePan else { return }
                if bodyDragMode == nil {
                    guard allowsBodyDrag, !isLongPressMergeActive else { return }
                    let intent = SubtitleSegmentSliceGesture.intentForChanged(
                        translation: value.translation
                    )
                    if intent == .move {
                        bodyDragMode = .move
                        bodyMoveFrameSmoother = .immediateResponse()
                        bodyMoveAnchorStartFrame = block.startFrame
                        lastBodyMoveFrame = nil
                        bodyMoveFrameSmoother.reset(anchorFrame: block.startFrame)
                        onBeginSegmentMove()
                    }
                }
                guard bodyDragMode == .move else { return }
                let requestedStartFrame = unclampedTargetStartFrame(for: value)
                let frame = bodyMoveFrameSmoother.filteredFrame(requestedStartFrame)
                guard frame != lastBodyMoveFrame else { return }
                lastBodyMoveFrame = frame
                _ = onUpdateSegmentMove(frame, requestedStartFrame)
                if usesLiveMovePreview {
                    resetBodyMoveVisualOffset()
                } else {
                    updateBodyMoveVisualOffset(targetStartFrame: requestedStartFrame)
                }
            }
            .onEnded { value in
                defer {
                    bodyDragMode = nil
                    bodyMoveAnchorStartFrame = nil
                    lastBodyMoveFrame = nil
                    bodyMoveFrameSmoother.reset()
                    resetBodyMoveVisualOffset()
                }
                guard !isInteractionLocked, !isTextEditing else { return }
                guard !allowsSurfacePan else { return }
                guard bodyDragMode == .move else { return }
                onFinishSegmentMove(unclampedTargetStartFrame(for: value))
            }
    }

    var segmentSurfacePanGesture: some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .named(TimelineBoundaryDragCoordinateSpace.name))
            .onChanged { value in
                guard !isInteractionLocked,
                      !isTextEditing,
                      allowsSurfacePan,
                      !isLongPressMergeActive else {
                    return
                }
                if !isSurfacePanning {
                    isSurfacePanning = true
                    onBeginSurfacePan(value.startLocation)
                }
                onUpdateSurfacePan(value.location, false)
            }
            .onEnded { value in
                defer { isSurfacePanning = false }
                guard !isInteractionLocked,
                      !isTextEditing,
                      allowsSurfacePan,
                      !isLongPressMergeActive else {
                    return
                }
                if !isSurfacePanning {
                    onBeginSurfacePan(value.startLocation)
                }
                onUpdateSurfacePan(value.location, true)
            }
    }

    var segmentLongPressMergeGesture: some Gesture {
        LongPressGesture(
            minimumDuration: SubtitleSegmentLongPressMergeGesturePolicy.activationDuration,
            maximumDistance: SubtitleSegmentLongPressMergeGesturePolicy.maximumTouchTravel
        )
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named(TimelineBoundaryDragCoordinateSpace.name)))
            .onChanged { value in
                guard !isInteractionLocked, allowsLongPressMerge, !isTextEditing else { return }
                switch value {
                case .first(true):
                    beginLongPressMergeIfNeeded()
                case .second(true, let dragValue):
                    beginLongPressMergeIfNeeded()
                    guard let dragValue else { return }
                    let targetFrame = filteredLongPressTargetStartFrame(for: dragValue)
                    guard shouldDispatchLongPressMergeUpdate(
                        translationX: dragValue.translation.width,
                        targetFrame: targetFrame
                    ) else {
                        return
                    }
                    recordLongPressMergeUpdate(
                        translationX: dragValue.translation.width,
                        targetFrame: targetFrame
                    )
                    if let previewFrame = onUpdateLongPressMerge(dragValue.translation.width, targetFrame) {
                        if usesLiveMovePreview {
                            resetBodyMoveVisualOffset()
                        } else {
                            updateBodyMoveVisualOffset(targetStartFrame: previewFrame)
                        }
                    }
                default:
                    break
                }
            }
            .onEnded { value in
                defer {
                    isLongPressMergeActive = false
                    resetLongPressMergeUpdateTracking()
                    bodyMoveFrameSmoother.reset()
                    longPressMoveAnchorStartFrame = nil
                    resetBodyMoveVisualOffset()
                }
                guard !isInteractionLocked, allowsLongPressMerge, !isTextEditing else {
                    onCancelLongPressMerge()
                    return
                }
                switch value {
                case .second(true, let dragValue):
                    if let dragValue {
                        let targetFrame = filteredLongPressTargetStartFrame(for: dragValue)
                        onFinishLongPressMerge(dragValue.translation.width, targetFrame)
                    } else {
                        onCancelLongPressMerge()
                    }
                default:
                    onCancelLongPressMerge()
                }
            }
    }

    func beginLongPressMergeIfNeeded() {
        guard !isLongPressMergeActive else { return }
        resetLongPressMergeUpdateTracking()
        isLongPressMergeActive = true
        longPressMoveAnchorStartFrame = block.startFrame
        bodyMoveFrameSmoother.reset(anchorFrame: block.startFrame)
        EditorHaptics.triggerMediumFeedback()
        onBeginLongPressMerge()
    }

    func primeTouchSelectionIfNeeded() {
        guard TimelineSubtitleSegmentTouchSelectionPolicy.shouldPrimeSelection(
            isGap: block.segment.isGap,
            isTextEditing: isTextEditing,
            isSelected: isSelected,
            didPrimeCurrentTouch: didPrimeTouchSelection
        ) else { return }
        didPrimeTouchSelection = true
        onTouchSelectSegment(block.segment.id)
    }

    func handleTouchSelectionEnded(_ value: DragGesture.Value) {
        guard !isInteractionLocked, !isTextEditing, !block.segment.isGap else { return }
        guard abs(value.translation.width) < 8, abs(value.translation.height) < 8 else { return }
        let isDoubleTap = SharedDoubleTapLocationFilterStore.shared.shouldTreatTapAsDoubleTap(
            key: "timeline-subtitle:\(block.segment.id.uuidString)",
            location: value.location,
            timestamp: value.time.timeIntervalSinceReferenceDate
        )
        guard isDoubleTap else { return }
        guard shouldTransferEditingSessionOnSingleTap else { return }
        onBeginTextEditing(block.segment.id)
    }

    func longPressTargetStartFrame(for value: DragGesture.Value) -> Int {
        longPressTargetStartFrame(translationX: value.translation.width)
    }

    func longPressTargetStartFrame(translationX: CGFloat) -> Int {
        SubtitleSegmentDragPreviewPolicy.wholeSegmentMoveTargetStartFrame(
            originalStartFrame: longPressMoveAnchorStartFrame ?? block.startFrame,
            translationX: translationX,
            totalFrames: totalFrames,
            contentWidth: contentWidth
        )
    }

    func filteredLongPressTargetStartFrame(for value: DragGesture.Value) -> Int {
        bodyMoveFrameSmoother.filteredFrame(longPressTargetStartFrame(for: value))
    }

    func filteredLongPressTargetStartFrame(translationX: CGFloat) -> Int {
        bodyMoveFrameSmoother.filteredFrame(longPressTargetStartFrame(translationX: translationX))
    }

    func updateOverlayLongPressMove(startX: CGFloat, currentX: CGFloat) {
        let translationX = currentX - startX
        let filteredTargetFrame = filteredLongPressTargetStartFrame(translationX: translationX)
        guard shouldDispatchLongPressMergeUpdate(
            translationX: translationX,
            targetFrame: filteredTargetFrame
        ) else {
            return
        }
        recordLongPressMergeUpdate(
            translationX: translationX,
            targetFrame: filteredTargetFrame
        )
        if let previewFrame = onUpdateLongPressMerge(translationX, filteredTargetFrame) {
            if usesLiveMovePreview {
                resetBodyMoveVisualOffset()
            } else {
                updateBodyMoveVisualOffset(targetStartFrame: previewFrame)
            }
        }
    }

    func finishOverlayLongPressMove(startX: CGFloat, currentX: CGFloat) {
        let translationX = currentX - startX
        let targetFrame = filteredLongPressTargetStartFrame(translationX: translationX)
        onFinishLongPressMerge(translationX, targetFrame)
    }

    func shouldDispatchLongPressMergeUpdate(
        translationX: CGFloat,
        targetFrame: Int?
    ) -> Bool {
        let direction = SubtitleSegmentLongPressMergeGesturePolicy.direction(for: translationX)
        return targetFrame != lastLongPressUpdateFrame || direction != lastLongPressUpdateDirection
    }

    func recordLongPressMergeUpdate(
        translationX: CGFloat,
        targetFrame: Int?
    ) {
        lastLongPressUpdateFrame = targetFrame
        lastLongPressUpdateDirection = SubtitleSegmentLongPressMergeGesturePolicy.direction(for: translationX)
    }

    func resetLongPressMergeUpdateTracking() {
        lastLongPressUpdateFrame = nil
        lastLongPressUpdateDirection = nil
    }

    func targetStartFrame(for value: DragGesture.Value) -> Int {
        return SubtitleSegmentDragPreviewPolicy.wholeSegmentMoveTargetStartFrame(
            originalStartFrame: bodyMoveAnchorStartFrame ?? block.startFrame,
            translationX: value.translation.width,
            totalFrames: totalFrames,
            contentWidth: contentWidth
        )
    }

    func unclampedTargetStartFrame(for value: DragGesture.Value) -> Int {
        return SubtitleSegmentDragPreviewPolicy.wholeSegmentMoveUnclampedTargetStartFrame(
            originalStartFrame: bodyMoveAnchorStartFrame ?? block.startFrame,
            translationX: value.translation.width,
            totalFrames: totalFrames,
            contentWidth: contentWidth
        )
    }

    func updateBodyMoveVisualOffset(targetStartFrame: Int) {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            bodyMoveVisualOffsetX = SubtitleSegmentDragPreviewPolicy.visualOffsetX(
                originalStartFrame: block.startFrame,
                targetStartFrame: targetStartFrame,
                totalFrames: totalFrames,
                contentWidth: contentWidth
            )
        }
    }

    func resetBodyMoveVisualOffset() {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            bodyMoveVisualOffsetX = 0
        }
    }
}

enum SegmentBodyDragMode {
    case move
}

struct SilencePlayheadInlineArrowView: View {
    let draft: SilencePlayheadAddDraftState
    let xPosition: CGFloat
    let restingY: CGFloat
    let contentWidth: CGFloat
    let onCancel: () -> Void
    let onAdd: (SilencePlayheadAddDirection) -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.opacity(0.001)
                .contentShape(Rectangle())
                .onTapGesture(perform: onCancel)
                .accessibilityHidden(true)

            inlineArrow(direction: .previous)
                .position(
                    x: SilencePlayheadInlineArrowPresentation.centerX(
                        playheadX: xPosition,
                        direction: .previous,
                        contentWidth: contentWidth
                    ),
                    y: restingY
                )

            inlineArrow(direction: .next)
                .position(
                    x: SilencePlayheadInlineArrowPresentation.centerX(
                        playheadX: xPosition,
                        direction: .next,
                        contentWidth: contentWidth
                    ),
                    y: restingY
                )
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(AppUIStrings.silencePlayheadAddTitle)
        .accessibilityIdentifier("popup.silence_playhead_add")
    }

    private func inlineArrow(direction: SilencePlayheadAddDirection) -> some View {
        let isEnabled = draft.subtitleSegment(direction: direction) != nil
        let edge: SubtitleBoundaryEdge = direction == .previous ? .start : .end
        let label = direction == .previous
            ? AppUIStrings.silencePlayheadPreviousTitle
            : AppUIStrings.silencePlayheadNextTitle
        let identifier = direction == .previous
            ? "button.silence_playhead_add.previous"
            : "button.silence_playhead_add.next"

        return Button {
            onAdd(direction)
        } label: {
            SubtitleBoundaryArrowShape(edge: edge)
                .fill(
                    EditorAccentThemeRuntime.currentTheme.menuSelectionAccent
                        .opacity(isEnabled ? 0.98 : 0.24)
                )
                .overlay(
                    SubtitleBoundaryArrowShape(edge: edge)
                        .stroke(Color.black.opacity(0.94), lineWidth: 1.2)
                )
                .frame(
                    width: SilencePlayheadInlineArrowPresentation.arrowWidth,
                    height: SilencePlayheadInlineArrowPresentation.arrowHeight
                )
                .frame(
                    width: SilencePlayheadInlineArrowPresentation.touchTargetSize,
                    height: SilencePlayheadInlineArrowPresentation.touchTargetSize
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }
}

struct SubtitleBoundaryArrowLayout: Equatable, Sendable {
    let inset: CGFloat
    let stackOffset: CGFloat
    let stackShift: CGFloat
}

struct SubtitleBoundaryArrowTouchLayout: Equatable, Sendable {
    let touchTargetCenterY: CGFloat
    let touchTargetHeight: CGFloat
    let visualOffsetY: CGFloat
}

struct SegmentTimelineBlockChromeLayout: Equatable {
    let width: CGFloat
    let visualX: CGFloat
    let visualWidth: CGFloat
    let arrowInset: CGFloat
    let arrowStackOffset: CGFloat
    let arrowStackShift: CGFloat
}

enum SegmentTimelineBlockChromeLayoutPolicy {
    static func resolve(
        startX: CGFloat,
        endX: CGFloat,
        arrowWidth: CGFloat,
        diamondSize: CGFloat
    ) -> SegmentTimelineBlockChromeLayout {
        let width = max(2, endX - startX)
        let horizontalInset = segmentVisualInset(width: width, diamondSize: diamondSize)
        let arrowLayout = SubtitleBoundaryArrowLayoutPolicy.resolve(
            width: width,
            arrowWidth: arrowWidth
        )
        return SegmentTimelineBlockChromeLayout(
            width: width,
            visualX: startX + horizontalInset,
            visualWidth: max(2, width - horizontalInset * 2),
            arrowInset: arrowLayout.inset,
            arrowStackOffset: arrowLayout.stackOffset,
            arrowStackShift: arrowLayout.stackShift
        )
    }

    private static func segmentVisualInset(width: CGFloat, diamondSize: CGFloat) -> CGFloat {
        0
    }
}

enum SubtitleBoundaryArrowLayoutPolicy {
    static func resolve(width: CGFloat, arrowWidth: CGFloat) -> SubtitleBoundaryArrowLayout {
        let inset = min(
            BoundaryHandleInteractionTuning.arrowInteriorInset,
            max(0, width / 2 - arrowWidth / 2)
        )
        let stacks = width < (arrowWidth * 1.9) + BoundaryHandleInteractionTuning.arrowStackShiftX * 2
        return SubtitleBoundaryArrowLayout(
            inset: inset,
            stackOffset: stacks ? BoundaryHandleInteractionTuning.arrowStackOffset : 0,
            stackShift: stacks ? BoundaryHandleInteractionTuning.arrowStackShiftX : 0
        )
    }
}

nonisolated enum SubtitleSegmentTextSafeAreaPolicy {
    static let minimumEdgeInset: CGFloat = 5

    static func edgeInset(
        segmentWidth: CGFloat,
        arrowInset: CGFloat,
        arrowWidth: CGFloat
    ) -> CGFloat {
        let requestedInset = max(minimumEdgeInset, arrowInset + arrowWidth)
        let maximumInset = max(0, (max(1, segmentWidth) - 1) / 2)
        return min(requestedInset, maximumInset)
    }
}

enum SubtitleBoundaryArrowTouchLayoutPolicy {
    static func resolve(
        segmentCenterY: CGFloat,
        segmentBlockHeight: CGFloat,
        visualCenterY: CGFloat,
        isStacked: Bool
    ) -> SubtitleBoundaryArrowTouchLayout {
        guard isStacked else {
            return SubtitleBoundaryArrowTouchLayout(
                touchTargetCenterY: visualCenterY,
                touchTargetHeight: BoundaryHandleInteractionTuning.touchTargetSize,
                visualOffsetY: 0
            )
        }

        let halfHeight = max(
            SubtitleBoundaryArrowMetrics.visibleHeight,
            segmentBlockHeight / 2
        )
        let touchTargetCenterY = visualCenterY < segmentCenterY
            ? segmentCenterY - segmentBlockHeight / 4
            : segmentCenterY + segmentBlockHeight / 4
        return SubtitleBoundaryArrowTouchLayout(
            touchTargetCenterY: touchTargetCenterY,
            touchTargetHeight: halfHeight,
            visualOffsetY: visualCenterY - touchTargetCenterY
        )
    }
}
