import SwiftUI

extension SegmentTimelineBlockView {
    var segmentTouchSelectionGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { _ in
                guard !isInteractionLocked, !isTextEditing else { return }
                primeTouchSelectionIfNeeded()
            }
            .onEnded { _ in
                didPrimeTouchSelection = false
            }
    }

    var segmentBodyGesture: some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .named(TimelineBoundaryDragCoordinateSpace.name))
            .onChanged { value in
                guard !isInteractionLocked, !isTextEditing else { return }
                if bodyDragMode == nil {
                    guard allowsBodyDrag, !isLongPressMergeActive else { return }
                    let intent = SubtitleSegmentSliceGesture.intentForChanged(
                        translation: value.translation
                    )
                    if intent == .move {
                        bodyDragMode = .move
                        bodyDragTouchOffsetX = value.startLocation.x - contentStartX
                        lastBodyMoveFrame = nil
                        bodyMoveFrameSmoother.reset(anchorFrame: block.startFrame)
                        onBeginSegmentMove()
                    }
                }
                guard bodyDragMode == .move else { return }
                let frame = bodyMoveFrameSmoother.filteredFrame(targetStartFrame(for: value))
                guard frame != lastBodyMoveFrame else { return }
                lastBodyMoveFrame = frame
                let previewFrame = onUpdateSegmentMove(frame)
                if usesLiveMovePreview {
                    resetBodyMoveVisualOffset()
                } else {
                    updateBodyMoveVisualOffset(targetStartFrame: previewFrame)
                }
            }
            .onEnded { value in
                defer {
                    bodyDragMode = nil
                    lastBodyMoveFrame = nil
                    bodyDragTouchOffsetX = nil
                    bodyMoveFrameSmoother.reset()
                    resetBodyMoveVisualOffset()
                }
                guard !isInteractionLocked, !isTextEditing else { return }
                guard bodyDragMode == .move else { return }
                onFinishSegmentMove(bodyMoveFrameSmoother.filteredFrame(targetStartFrame(for: value)))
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
                    beginLongPressMergeIfNeeded(
                        touchLocationX: dragValue?.startLocation.x
                    )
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

    func beginLongPressMergeIfNeeded(touchLocationX: CGFloat? = nil) {
        guard !isLongPressMergeActive else { return }
        resetLongPressMergeUpdateTracking()
        isLongPressMergeActive = true
        if let touchLocationX {
            longPressTouchOffsetX = touchLocationX - contentStartX
        }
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

    func longPressTargetStartFrame(for value: DragGesture.Value) -> Int {
        let durationFrames = max(1, block.endFrame - block.startFrame)
        guard let touchOffsetX = longPressTouchOffsetX else {
            return longPressTargetStartFrame(translationX: value.translation.width)
        }
        return SubtitleSegmentDragPreviewPolicy.targetStartFrame(
            contentLocationX: value.location.x,
            touchOffsetX: touchOffsetX,
            durationFrames: durationFrames,
            totalFrames: totalFrames,
            contentWidth: contentWidth
        )
    }

    func longPressTargetStartFrame(translationX: CGFloat) -> Int {
        SubtitleSegmentDragPreviewPolicy.wholeSegmentMoveTargetStartFrame(
            originalStartFrame: block.startFrame,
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
        longPressTouchOffsetX = nil
    }

    func targetStartFrame(for value: DragGesture.Value) -> Int {
        let durationFrames = max(1, block.endFrame - block.startFrame)
        guard let bodyDragTouchOffsetX else {
            return SubtitleSegmentDragPreviewPolicy.wholeSegmentMoveTargetStartFrame(
                originalStartFrame: block.startFrame,
                translationX: value.translation.width,
                totalFrames: totalFrames,
                contentWidth: contentWidth
            )
        }
        return SubtitleSegmentDragPreviewPolicy.targetStartFrame(
            contentLocationX: value.location.x,
            touchOffsetX: bodyDragTouchOffsetX,
            durationFrames: durationFrames,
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
                .fill(Color(red: 1.0, green: 0.04, blue: 0.66).opacity(isEnabled ? 0.98 : 0.24))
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
