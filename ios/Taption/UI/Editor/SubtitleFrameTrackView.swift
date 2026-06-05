import SwiftUI
import Combine

struct SubtitleFrameTrackView: View {
    let subtitles: [SubtitleSegment]
    let videoState: VideoPresentationState
    let totalFrames: Int
    let activeSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let baseOverlappingSubtitleIDs: Set<UUID>
    let unsavedSubtitleChanges: SubtitleUnsavedChangeSet
    let selectionFocusToken: String?
    let navigationFocusFrame: Int?
    let isPlaying: Bool
    let editingSubtitleID: UUID?
    let splitPreview: SubtitleSegmentSplitPreview?
    let silencePlayheadAddDraft: SilencePlayheadAddDraftState?
    let subtitleMergeProposal: SubtitleSegmentMergeProposal?
    let subtitleSelectionActionState: SubtitleSegmentSelectionActionState?
    let subtitleSelectionMoveState: SubtitleSegmentSelectionActionState?
    let playheadVisualState: PlayheadVisualState
    let showsPlayheadLine: Bool
    let interactionState: TouchWidgetPopupInteractionState
    let trackHeight: CGFloat
    @Binding var zoomState: TimelineZoomState
    @Binding var viewportState: TimelineViewportState
    let onTouchSelectSubtitleSegment: (UUID) -> Void
    let onSelectSubtitleSegment: (UUID, Int?) -> Void
    let onAddSubtitleFromSilenceSegment: (SubtitleSegment) -> Void
    let onRequestSilencePlayheadAdd: (SubtitleSegment, Int) -> Void
    let keyboardNavigationController: EditorTextInputNavigationController
    let onBeginSubtitleTextEditing: (UUID) -> Void
    let onEditSubtitleText: (UUID, String) -> Void
    let onTimelineTextFocusChanged: (UUID, Bool) -> Void
    let onRequestSubtitleSplit: (UUID, Int) -> Void
    let onCancelSilencePlayheadAdd: () -> Void
    let onConfirmSilencePlayheadAdd: (SilencePlayheadAddDirection) -> Void
    let onBeginSubtitleBoundaryDrag: (UUID, SubtitleBoundaryEdge, SubtitleBoundaryDragBehavior) -> Void
    let onFinishSubtitleBoundaryDrag: (UUID, SubtitleBoundaryEdge, SubtitleBoundaryDragBehavior, Int) -> Void
    let onCancelSubtitleBoundaryDrag: () -> Void
    let onRequestSubtitleMergeProposal: (SubtitleSegmentMergeProposal) -> Void
    let onCancelSubtitleSelectionMove: () -> Void
    let onCancelSubtitleSelectionAction: () -> Void
    let onBeginSubtitleSelectionMove: (SubtitleSegmentSelectionActionState) -> Void
    let onUpdateSubtitleSelectionMove: (SubtitleSegmentSelectionActionState, Int) -> Void
    let onFinishSubtitleSelectionMove: (SubtitleSegmentSelectionActionState, Int) -> Void
    let onBeginSubtitleSegmentMove: (UUID) -> Void
    let onFinishSubtitleSegmentMove: (UUID, Int) -> Void
    let onAssignNextSpeaker: (UUID) -> Void
    let onRequestSubtitleSelectionActionFromDrag: (SubtitleSegmentSelectionActionState) -> Void
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    let onUserNavigationStarted: () -> Void
    @State var activeBoundaryDragKey: String?
    @State var activeBoundaryMergePreview: SubtitleSegmentMergeProposal?
    @State var activeBoundarySnapFeedback: SubtitleBoundarySnapFeedback?
    @State var boundaryDragFrameSmoother = SubtitleDragFrameSmoother()
    @State var boundaryDragOriginalSubtitles: [SubtitleSegment]?
    @State var boundaryDragPreviewFrameRanges: [UUID: SubtitleBoundaryFrameRange]?
    @State var activeSegmentMoveDragKey: String?
    @State var segmentMoveFrameSmoother = SubtitleDragFrameSmoother.immediateResponse()
    @State var segmentMoveOriginalSubtitles: [SubtitleSegment]?
    @State var segmentMovePreviewFrameRanges: [UUID: SubtitleBoundaryFrameRange]?
    @State var activeSelectionMoveDragKey: String?
    @State var selectionMoveFrameSmoother = SubtitleDragFrameSmoother.immediateResponse()
    @State var selectionMoveOriginalSubtitles: [SubtitleSegment]?
    // CORE UX FEATURE: zoom level must not disable magnetic snap + stop when
    // body-dragging subtitle segments. Keep this frame-based pause lock alive
    // for segment move and selection move paths even when boundary arrows hide.
    // 삭제 금지: zoom-independent magnetic attach behavior depends on this.
    @State var segmentMovePauseLock = SubtitleMagneticPauseLock()
    // 삭제 금지: 긴 터치로 생성되는 이동 제어 상태.
    // 이 상태는 멀티 선택 이동의 핵심 플로우이므로 유지한다.
    @State var activeSegmentLongPressSelectionAction: SubtitleSegmentSelectionActionState?
    @State var activeSegmentDragSelectionAction: SubtitleSegmentSelectionActionState?
    @State var dragSelectionAnchorSegmentID: UUID?
    @State var dragSelectionLastTargetFrame: Int?
    @State var isDragSelectionActive = false
    @StateObject var dragPreviewClock = TimelineDragPreviewClock()
    @State var activeBoundaryDragFrame: Int?
    // CORE UX FEATURE: keep magnet-stop state for this drag so merge candidates remain
    // visible and user-confirmable when a subtitle boundary is snapping.
    @State var boundaryMergePauseSignature: String?
    @State var boundaryMergePauseFrame: Int?
    @State var boundaryMergePauseUntil: Date?
    // Keep the pause lock alive while the cursor is hugging the snapped attach point
    // so the magnetic stop is perceptible and doesn't drop out immediately.
    // CORE UX: do not remove without explicit product confirmation.
    @State var cachedSelectionResolutionContext: SubtitleSegmentSelectionActionState.ResolutionContext?
    @State var cachedSelectionResolutionSignature: TimelineSubtitleSegmentTouchSelectionPolicy.ResolutionInvalidationSignature?
    @State var cachedSelectionResolutionRefreshToken: TimelineSubtitleSegmentTouchSelectionPolicy.ResolutionRefreshToken?

    struct VisibleBlockLayout: Identifiable {
        let id: UUID
        let block: SegmentTimelineBlock
        let startX: CGFloat
        let endX: CGFloat
        let width: CGFloat
        let visualX: CGFloat
        let visualWidth: CGFloat
        let arrowInset: CGFloat
        let arrowStackOffset: CGFloat
        let arrowStackShift: CGFloat
        let showsStartDiamond: Bool
        let showsEndDiamond: Bool
    }

    private var subtitleTrackInteractionState: TouchWidgetPopupInteractionState {
        interactionState
    }

    var body: some View {
        let fps = videoState.normalizedFPS
        let displaySubtitles = SubtitleSegmentSplitPreview.rows(
            from: subtitles,
            preview: splitPreview,
            fps: fps
        )
        let totalFrames = max(totalFrames, inferredTotalFrames(for: displaySubtitles, fps: fps), 1)
        let forcedSelectionMoveState = forceSegmentSelectionMovePreview
            ? forcedSelectionMoveState(in: displaySubtitles, fps: fps)
            : nil
        let forcedSelectionMovePreviewFrameRanges = forcedSelectionMoveState.map {
            forcedSelectionMoveFrameRanges(
                for: $0,
                in: displaySubtitles,
                fps: fps,
                totalFrames: totalFrames
            )
        }
        let displayFrameRanges = boundaryDragPreviewFrameRanges
            ?? segmentMovePreviewFrameRanges
            ?? forcedSelectionMovePreviewFrameRanges
        let blockCollection = timelineBlocks(
            for: displaySubtitles,
            totalFrames: totalFrames,
            fps: fps,
            frameRanges: displayFrameRanges
        )
        let blocks = blockCollection.blocks
        let attachedDiamondHandleKeys = SubtitleBoundaryAdjustment.attachedBoundaryHandleKeys(
            from: displaySubtitles,
            fps: fps,
            frameRanges: displayFrameRanges
        )
        let focusedCenterFrame = focusedCenterFrame(
            in: blockCollection.blocksByID,
            totalFrames: totalFrames
        )

        let segmentBlockHeight = EditorTextScaleMetrics.timelineSegmentBlockHeight(for: editorInterfaceSettings)
        let segmentTopY = (trackHeight / 2) - (segmentBlockHeight / 2)

        TimelineViewportCanvas(
            videoState: videoState,
            totalFrames: totalFrames,
            zoomState: $zoomState,
            viewportState: $viewportState,
            followsPlaybackCentered: isPlaying,
            circleY: CGFloat(PlayheadVisualState.subtitleTrackRestingY),
            allowsPan: false,
            allowsPinch: false,
            showsPlayheadMarker: false,
            showsPlayheadLine: showsPlayheadLine,
            playheadLineEndY: segmentTopY,
            playheadVisualState: playheadVisualState,
            selectionFocusFrame: isPlaying ? nil : focusedCenterFrame,
            selectionFocusToken: isPlaying ? nil : selectionFocusToken,
            onUserNavigationStarted: onUserNavigationStarted
        ) { layout, size in
            let segmentBlockHeight = EditorTextScaleMetrics.timelineSegmentBlockHeight(for: editorInterfaceSettings)
            let segmentCenterY: CGFloat = size.height / 2
            let segmentTopY = segmentCenterY - segmentBlockHeight / 2
            let segmentBottomY = segmentCenterY + segmentBlockHeight / 2
            let diamondHandlePresentation = DiamondHandlePresentationPolicy.resolve(
                position: editorInterfaceSettings.diamondHandlePosition
            )
            let showsDiamondHandlesAbove = diamondHandlePresentation.showsAbove
            let showsDiamondHandlesBelow = diamondHandlePresentation.showsBelow
            let topDiamondGuideHeight = max(1, segmentTopY)
            let topDiamondGuideCenterY = topDiamondGuideHeight / 2
            let bottomDiamondGuideHeight = max(1, size.height - segmentBottomY)
            let bottomDiamondGuideCenterY = segmentBottomY + bottomDiamondGuideHeight / 2
            let arrowSize = CGSize(
                width: BoundaryHandleInteractionTuning.arrowVisibleWidth,
                height: BoundaryHandleInteractionTuning.arrowVisibleHeight
            )
            let diamondSize: CGFloat = 18
            let pinnedIDs = pinnedSegmentIDs()
            let visibleBlocks = visibleTimelineBlocks(
                blocks,
                blockLookup: blockCollection.blocksByID,
                pinnedIDs: pinnedIDs,
                layout: layout,
                totalFrames: totalFrames
            )
            let visibleBlockLayouts = visibleBlocks.map { block in
                let startX = layout.xPosition(frame: block.startFrame, totalFrames: totalFrames)
                let endX = layout.xPosition(frame: block.endFrame, totalFrames: totalFrames)
                let showsStartDiamond = attachedDiamondHandleKeys.contains(
                    SubtitleBoundaryHandleKey(segmentID: block.segment.id, edge: .start)
                )
                let showsEndDiamond = attachedDiamondHandleKeys.contains(
                    SubtitleBoundaryHandleKey(segmentID: block.segment.id, edge: .end)
                )
                let chromeLayout = SegmentTimelineBlockChromeLayoutPolicy.resolve(
                    startX: startX,
                    endX: endX,
                    arrowWidth: arrowSize.width,
                    diamondSize: diamondSize
                )
                return VisibleBlockLayout(
                    id: block.id,
                    block: block,
                    startX: startX,
                    endX: endX,
                    width: chromeLayout.width,
                    visualX: chromeLayout.visualX,
                    visualWidth: chromeLayout.visualWidth,
                    arrowInset: chromeLayout.arrowInset,
                    arrowStackOffset: chromeLayout.arrowStackOffset,
                    arrowStackShift: chromeLayout.arrowStackShift,
                    showsStartDiamond: showsStartDiamond,
                    showsEndDiamond: showsEndDiamond
                )
            }
            let visibleRealBlockLayouts = visibleBlockLayouts.filter { !$0.block.segment.isGap }
            let visibleRealBlocks = visibleRealBlockLayouts.map(\.block)
            let visibleTimeRange = layout.visibleTimeRange(duration: videoState.durationFrameTime)
            let visibleDurationSeconds = max(0, visibleTimeRange.upperBound - visibleTimeRange.lowerBound)
            let showsSegmentBoundaryArrows = visibleDurationSeconds <= BoundaryHandleInteractionTuning.maxVisibleDurationForArrows
            let renderedSnapFeedback = activeBoundarySnapFeedback ?? forcedBoundarySnapFeedback(
                in: visibleRealBlocks,
                totalFrames: totalFrames
            ) ?? forcedSelectionMoveState.flatMap { selection in
                forcedSelectionMovePreviewFrameRanges.flatMap { previewFrameRanges in
                    SubtitleBoundarySnapFeedback.resolveSelectionMove(
                        from: displaySubtitles,
                        selection: selection,
                        previewFrameRanges: previewFrameRanges
                    )
                }
            }
            let forcedLongPressSelectionState = forceSegmentLongPressMergePreview
                ? forcedSegmentSelectionAction(in: visibleRealBlocks, fps: fps)
                : nil
            let sourceFrameRangesForPreviewComparison: [UUID: SubtitleBoundaryFrameRange] = {
                guard boundaryDragPreviewFrameRanges != nil else { return [:] }
                return SubtitleBoundaryAdjustment.frameRanges(
                    from: displaySubtitles,
                    fps: videoState.normalizedFPS
                )
            }()
            let renderedBoundaryDragAdjustedSegmentIDs = changedSegmentIDs(
                sourceFrameRanges: sourceFrameRangesForPreviewComparison,
                previewFrameRanges: boundaryDragPreviewFrameRanges,
            )
            let renderedOverlapSegmentIDs: Set<UUID> = {
                var visibleRealIDs: Set<UUID> = []
                visibleRealIDs.reserveCapacity(visibleRealBlocks.count)
                for block in visibleRealBlocks {
                    visibleRealIDs.insert(block.segment.id)
                }
                let shouldReuseBaseOverlaps =
                    splitPreview == nil &&
                    boundaryDragPreviewFrameRanges == nil &&
                    segmentMovePreviewFrameRanges == nil &&
                    forcedSelectionMovePreviewFrameRanges == nil
                if shouldReuseBaseOverlaps {
                    return baseOverlappingSubtitleIDs.intersection(visibleRealIDs)
                }
                return overlappingIDsForBlocks(
                    visibleBlockLayouts.map(\.block),
                    fps: videoState.normalizedFPS,
                    constrainedTo: boundaryDragPreviewFrameRanges == nil ? nil : renderedBoundaryDragAdjustedSegmentIDs
                )
            }()
            let renderedBoundaryDragAdjustedSegmentIDsForDisplay = boundaryDragPreviewFrameRanges == nil
                ? Set<UUID>()
                : renderedBoundaryDragAdjustedSegmentIDs
            let renderedLongPressSelectionIDs = Set(
                activeSegmentLongPressSelectionAction?.selectedSegmentIDs
                    ?? subtitleSelectionActionState?.selectedSegmentIDs
                    ?? subtitleSelectionMoveState?.selectedSegmentIDs
                    ?? forcedSelectionMoveState?.selectedSegmentIDs
                    ?? forcedLongPressSelectionState?.selectedSegmentIDs
                    ?? activeSegmentDragSelectionAction?.selectedSegmentIDs
                    ?? []
            )
            // CORE UX FEATURE: keep merge-candidate highlight visible during drag and while the merge popup is open.
            // Do not remove without explicit product sign-off.
            let renderedMergePreviewCandidateSegmentIDs = Set(
                (activeBoundaryMergePreview?.coveredSegmentIDs ?? []) +
                (subtitleMergeProposal?.coveredSegmentIDs ?? [])
            )
            let renderedSnapFeedbackFrame: Int? = {
                return renderedSnapFeedback?.snapFrame ?? activeBoundaryDragFrame
            }()
            let selectionResolutionContext = cachedSelectionResolutionContext
                ?? SubtitleSegmentSelectionActionState.ResolutionContext(
                    from: subtitles,
                    fps: videoState.normalizedFPS
                )

            let cancelSegmentSelectionGesture = SpatialTapGesture(count: 1)
                .onEnded { value in
                    guard subtitleTrackInteractionState.allowsSubtitleTrackGestures else { return }
                    let segmentHit = segmentForLocation(
                        value.location,
                        in: visibleRealBlocks,
                        layout: layout,
                        totalFrames: totalFrames,
                        segmentCenterY: segmentCenterY,
                        segmentBlockHeight: segmentBlockHeight
                    )
                    guard segmentHit?.isOnSegment != true else { return }
                    clearTrackSegmentSelectionDrag()
                    clearSegmentLongPressMerge()
                    onCancelSubtitleSelectionAction()
                    onCancelSubtitleSelectionMove()
                }

            let segmentSweepSelectionGesture = DragGesture(
                minimumDistance: 8,
                coordinateSpace: .named(TimelineBoundaryDragCoordinateSpace.name)
            )
            .onChanged { value in
                guard subtitleTrackInteractionState.allowsSubtitleTrackGestures else { return }
                let segmentCenterYRange = (
                    lower: segmentCenterY - segmentBlockHeight / 2 - 2,
                    upper: segmentCenterY + segmentBlockHeight / 2 + 2
                )
                guard value.location.y >= segmentCenterYRange.lower && value.location.y <= segmentCenterYRange.upper else { return }
                let targetFrame = layout.frame(atViewportX: value.location.x, totalFrames: totalFrames)
                let clampedTargetFrame = FrameClockSync.clampedFrame(targetFrame, totalFrames: max(totalFrames, 1))
                if !isDragSelectionActive {
                    guard let anchorSegmentID = segmentIDForLocation(
                        value.startLocation,
                        in: visibleRealBlocks,
                        layout: layout,
                        totalFrames: totalFrames,
                        segmentCenterY: segmentCenterY,
                        segmentBlockHeight: segmentBlockHeight
                    ) else {
                        return
                    }
                    onCancelSubtitleSelectionMove()
                    let selection = resolveTrackSegmentSelectionState(
                        anchorSegmentID: anchorSegmentID,
                        targetFrame: clampedTargetFrame,
                        resolutionContext: selectionResolutionContext
                    )
                    guard let selection else { return }
                    let transaction = Transaction(animation: nil)
                    updateSegmentDragSelection(selection, animated: false)
                    onTouchSelectSubtitleSegment(selection.anchorSegmentID)
                    isDragSelectionActive = true
                    withTransaction(transaction) {
                        dragSelectionAnchorSegmentID = anchorSegmentID
                        dragSelectionLastTargetFrame = clampedTargetFrame
                    }
                    return
                }
                guard let anchorSegmentID = dragSelectionAnchorSegmentID else { return }
                guard dragSelectionLastTargetFrame != clampedTargetFrame else { return }
                dragSelectionLastTargetFrame = clampedTargetFrame
                let selection = resolveTrackSegmentSelectionState(
                    anchorSegmentID: anchorSegmentID,
                    targetFrame: clampedTargetFrame,
                    resolutionContext: selectionResolutionContext
                )
                guard let selection else {
                    clearTrackSegmentSelectionDrag()
                    return
                }
                updateSegmentDragSelection(selection, animated: false)
            }
            .onEnded { _ in
                guard subtitleTrackInteractionState.allowsSubtitleTrackGestures else {
                    clearTrackSegmentSelectionDrag()
                    return
                }
                defer {
                    if let selection = activeSegmentDragSelectionAction,
                       selection.selectionCount >= 2 {
                        onRequestSubtitleSelectionActionFromDrag(selection)
                    }
                    clearTrackSegmentSelectionDrag()
                }
                guard activeSegmentDragSelectionAction?.selectionCount ?? 0 >= 2 else { return }
            }
            let visibleRenderBlocks: [SegmentTimelineRenderBlock] = visibleBlockLayouts.map { blockLayout in
                let resolvedWidth = max(2, abs(blockLayout.endX - blockLayout.startX))
                let resolvedX = min(blockLayout.startX, blockLayout.endX)
                return SegmentTimelineRenderBlock(
                    id: blockLayout.id,
                    segment: blockLayout.block.segment,
                    rect: CGRect(
                        x: resolvedX,
                        y: segmentCenterY - segmentBlockHeight / 2,
                        width: resolvedWidth,
                        height: segmentBlockHeight
                    )
                )
            }
            ZStack(alignment: .topLeading) {
                Rectangle().fill(Color.clear)
                SubtitleSegmentTrackCanvasLayer(
                    renderBlocks: visibleRenderBlocks,
                    activeSubtitleID: activeSubtitleID,
                    selectedSubtitleID: selectedSubtitleID,
                    editingSubtitleID: editingSubtitleID,
                    overlappingSubtitleIDs: renderedOverlapSegmentIDs,
                    boundaryDragAdjustedSegmentIDs: renderedBoundaryDragAdjustedSegmentIDsForDisplay,
                    longPressSelectedSegmentIDs: renderedLongPressSelectionIDs,
                    mergePreviewCandidateSegmentIDs: renderedMergePreviewCandidateSegmentIDs
                )
                .frame(width: layout.contentWidth, height: size.height)
                ForEach(visibleBlockLayouts) { blockLayout in
                    let block = blockLayout.block
                    let isSelectionMoveParticipant = subtitleSelectionMoveState?.selectedSegmentIDs.contains(block.segment.id) == true
                    let isLongPressSelectionMoveParticipant = activeSegmentLongPressSelectionAction?.selectedSegmentIDs.contains(
                        block.segment.id
                    ) == true
                SegmentTimelineBlockView(
                        block: block,
                        isActive: block.segment.id == activeSubtitleID || block.segment.id == selectedSubtitleID,
                        isSelected: block.segment.id == selectedSubtitleID,
                        isTextEditing: block.segment.id == editingSubtitleID,
                        hasUnsavedTextChange: unsavedSubtitleChanges.hasTextChange(for: block.segment.id),
                        isLongPressSelected: renderedLongPressSelectionIDs.contains(block.segment.id),
                        isOverlappingSegment: renderedOverlapSegmentIDs.contains(block.segment.id),
                        isBoundaryDragAdjustedSegment: renderedBoundaryDragAdjustedSegmentIDsForDisplay.contains(block.segment.id),
                        onTouchSelectSegment: onTouchSelectSubtitleSegment,
                        onSelectSegment: { segmentID, preferredFrame in
                            // 삭제 금지: 긴 터치 기반 선택 이동 중에는 선택 상태가 바뀌어도 이동 유지를 위해
                            // 이동 모드를 임의로 취소하지 않는다.
                            if isSelectionMoveParticipant != true && isLongPressSelectionMoveParticipant != true {
                                onCancelSubtitleSelectionMove()
                            }
                            onSelectSubtitleSegment(segmentID, preferredFrame)
                        },
                        onAddSubtitleFromSilenceSegment: onAddSubtitleFromSilenceSegment,
                        keyboardNavigationController: keyboardNavigationController,
                        onBeginTextEditing: onBeginSubtitleTextEditing,
                        onEditText: onEditSubtitleText,
                        onTextFocusChanged: onTimelineTextFocusChanged,
                        displayWidth: blockLayout.visualWidth,
                        contentWidth: layout.contentWidth,
                        contentStartX: blockLayout.visualX,
                        contentTopY: segmentCenterY - segmentBlockHeight / 2,
                        totalFrames: totalFrames,
                        drawsCanvasChrome: false,
                        isInteractionLocked: !subtitleTrackInteractionState.allowsSubtitleTrackGestures,
                        showsPlayheadTail: showsPlayheadLine,
                        playheadContentX: layout.playheadContentX,
                        playheadVisualState: playheadVisualState,
                        // CORE UX: long-press move mode keeps subtitle anchored while dragging.
                        allowsBodyDrag: isSelectionMoveParticipant || isLongPressSelectionMoveParticipant,
                        usesLiveMovePreview: isSelectionMoveParticipant || isLongPressSelectionMoveParticipant,
                        allowsLongPressMerge: subtitleSelectionMoveState == nil,
                        onBeginLongPressMerge: {
                            beginSegmentLongPressMerge(segmentID: block.segment.id)
                        },
                        onUpdateLongPressMerge: { translationX, targetFrame in
                            updateSegmentLongPressMerge(
                                segmentID: block.segment.id,
                                translationX: translationX,
                                targetFrame: targetFrame,
                                resolutionContext: selectionResolutionContext
                            )
                        },
                        onFinishLongPressMerge: { translationX, targetFrame in
                            finishSegmentLongPressMerge(
                                segmentID: block.segment.id,
                                translationX: translationX,
                                targetFrame: targetFrame,
                                resolutionContext: selectionResolutionContext
                            )
                        },
                        onCancelLongPressMerge: {
                            cancelSegmentLongPressMerge(segmentID: block.segment.id)
                        },
                        onBeginSegmentMove: {
                            // 삭제 금지: Long-press 멀티선택 이동 경로를 기존처럼 복원한다.
                            if let selection = subtitleSelectionMoveState, isSelectionMoveParticipant {
                                beginSelectionMove(selection)
                            } else if let selection = activeSegmentLongPressSelectionAction, isLongPressSelectionMoveParticipant {
                                beginSelectionMove(selection)
                            } else {
                                beginSegmentMove(segmentID: block.segment.id)
                            }
                        },
                        onUpdateSegmentMove: { targetStartFrame in
                            if let selection = subtitleSelectionMoveState, isSelectionMoveParticipant {
                                let previewStartFrame = updateSelectionMove(selection, targetStartFrame: targetStartFrame)
                                revealMovingSegment(
                                    targetStartFrame: previewStartFrame,
                                    durationFrames: max(1, selection.endFrame - selection.startFrame),
                                    totalFrames: totalFrames,
                                    layout: layout
                                )
                                return previewStartFrame
                            } else if let selection = activeSegmentLongPressSelectionAction, isLongPressSelectionMoveParticipant {
                                let previewStartFrame = updateSelectionMove(
                                    selection,
                                    targetStartFrame: targetStartFrame
                                )
                                revealMovingSegment(
                                    targetStartFrame: previewStartFrame,
                                    durationFrames: max(1, selection.endFrame - selection.startFrame),
                                    totalFrames: totalFrames,
                                    layout: layout
                                )
                                return previewStartFrame
                            } else {
                                let previewStartFrame = updateSegmentMove(segmentID: block.segment.id, targetStartFrame: targetStartFrame)
                                revealMovingSegment(
                                    targetStartFrame: previewStartFrame,
                                    durationFrames: max(1, blockLayout.block.endFrame - blockLayout.block.startFrame),
                                    totalFrames: totalFrames,
                                    layout: layout
                                )
                                return previewStartFrame
                            }
                        },
                        onFinishSegmentMove: { targetStartFrame in
                            if let selection = subtitleSelectionMoveState, isSelectionMoveParticipant {
                                finishSelectionMove(selection, targetStartFrame: targetStartFrame)
                            } else if let selection = activeSegmentLongPressSelectionAction, isLongPressSelectionMoveParticipant {
                                finishSelectionMove(selection, targetStartFrame: targetStartFrame)
                            } else {
                                finishSegmentMove(segmentID: block.segment.id, targetStartFrame: targetStartFrame)
                            }
                        },
                        onAssignNextSpeaker: {
                            onAssignNextSpeaker(block.segment.id)
                        }
                    )
                    .frame(width: blockLayout.visualWidth, height: segmentBlockHeight)
                    .position(x: blockLayout.visualX + blockLayout.visualWidth / 2, y: segmentCenterY)
                }
                ForEach(visibleBlockLayouts) { blockLayout in
                    SegmentTimelineChromeOverlayView(
                        segment: blockLayout.block.segment,
                        activeSubtitleID: activeSubtitleID,
                        selectedSubtitleID: selectedSubtitleID,
                        editingSubtitleID: editingSubtitleID,
                        overlappingSubtitleIDs: renderedOverlapSegmentIDs,
                        boundaryDragAdjustedSegmentIDs: renderedBoundaryDragAdjustedSegmentIDsForDisplay,
                        longPressSelectedSegmentIDs: renderedLongPressSelectionIDs,
                        mergePreviewCandidateSegmentIDs: renderedMergePreviewCandidateSegmentIDs
                    )
                    .frame(
                        width: blockLayout.block.segment.isGap ? blockLayout.width : blockLayout.visualWidth,
                        height: segmentBlockHeight
                    )
                    .position(
                        x: blockLayout.block.segment.isGap
                            ? blockLayout.startX + blockLayout.width / 2
                            : blockLayout.visualX + blockLayout.visualWidth / 2,
                        y: segmentCenterY
                    )
                }
                if let snapFeedbackFrame = renderedSnapFeedbackFrame {
                    SubtitleBoundarySnapFeedbackView(
                        xPosition: layout.xPosition(frame: snapFeedbackFrame, totalFrames: totalFrames),
                        topY: segmentCenterY - segmentBlockHeight / 2,
                        bottomY: segmentCenterY + segmentBlockHeight / 2
                    )
                    .zIndex(14)
                }
                ForEach(visibleRealBlockLayouts) { blockLayout in
                    let block = blockLayout.block
                    let isStartPlayheadSnap = isPlayheadSnapFeedback(
                        renderedSnapFeedback,
                        segmentID: block.segment.id,
                        edge: .start
                    )
                    let isEndPlayheadSnap = isPlayheadSnapFeedback(
                        renderedSnapFeedback,
                        segmentID: block.segment.id,
                        edge: .end
                    )
                    let visiblePlayheadTailX = PlayheadVisualState.subtitleTrackSegmentTailGlobalX(
                        playheadContentX: layout.playheadContentX,
                        segmentStartX: blockLayout.visualX,
                        segmentWidth: blockLayout.visualWidth
                    )
                    let startSnapBoundaryX = isStartPlayheadSnap
                        ? (visiblePlayheadTailX ?? blockLayout.startX)
                        : blockLayout.startX
                    let endSnapBoundaryX = isEndPlayheadSnap
                        ? (visiblePlayheadTailX ?? blockLayout.endX)
                        : blockLayout.endX
                    let startDiamondCenterX = SubtitleBoundaryHandleSnapAnchorPolicy.diamondCenterX(
                        boundaryX: startSnapBoundaryX,
                        edge: .start,
                        isSnappedToPlayhead: isStartPlayheadSnap
                    )
                    let endDiamondCenterX = SubtitleBoundaryHandleSnapAnchorPolicy.diamondCenterX(
                        boundaryX: endSnapBoundaryX,
                        edge: .end,
                        isSnappedToPlayhead: isEndPlayheadSnap
                    )
                    let startArrowCenterX = SubtitleBoundaryHandleSnapAnchorPolicy.arrowCenterX(
                        boundaryX: startSnapBoundaryX,
                        edge: .start,
                        inset: blockLayout.arrowInset,
                        arrowWidth: arrowSize.width,
                        stackShift: blockLayout.arrowStackShift,
                        isSnappedToPlayhead: isStartPlayheadSnap
                    )
                    let startArrowVisualCenterY = segmentCenterY - blockLayout.arrowStackOffset
                    let startArrowTouchLayout = SubtitleBoundaryArrowTouchLayoutPolicy.resolve(
                        segmentCenterY: segmentCenterY,
                        segmentBlockHeight: segmentBlockHeight,
                        visualCenterY: startArrowVisualCenterY,
                        isStacked: blockLayout.arrowStackOffset > 0
                    )
                    let endArrowCenterX = SubtitleBoundaryHandleSnapAnchorPolicy.arrowCenterX(
                        boundaryX: endSnapBoundaryX,
                        edge: .end,
                        inset: blockLayout.arrowInset,
                        arrowWidth: arrowSize.width,
                        stackShift: blockLayout.arrowStackShift,
                        isSnappedToPlayhead: isEndPlayheadSnap
                    )
                    let endArrowVisualCenterY = segmentCenterY + blockLayout.arrowStackOffset
                    let endArrowTouchLayout = SubtitleBoundaryArrowTouchLayoutPolicy.resolve(
                        segmentCenterY: segmentCenterY,
                        segmentBlockHeight: segmentBlockHeight,
                        visualCenterY: endArrowVisualCenterY,
                        isStacked: blockLayout.arrowStackOffset > 0
                    )
                    if blockLayout.showsStartDiamond {
                        if showsDiamondHandlesAbove {
                            DiamondGuideLineView()
                                .frame(height: topDiamondGuideHeight)
                                .position(x: startSnapBoundaryX, y: topDiamondGuideCenterY)
                            DiamondHandleView(
                                segmentID: block.segment.id,
                                edge: .start,
                                isSelectedSegment: block.segment.id == selectedSubtitleID,
                                isMergePreviewActive: isMergePreviewActive(segmentID: block.segment.id, edge: .start),
                                originX: startSnapBoundaryX,
                                contentWidth: layout.contentWidth,
                                totalFrames: totalFrames,
                                onBeginDrag: {
                                    beginBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: .pairedBoundary)
                                },
                                onDragChanged: { targetFrame in
                                    updateBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: .pairedBoundary, targetFrame: targetFrame)
                                },
                                onDragEnded: { targetFrame in
                                    finishBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: .pairedBoundary, targetFrame: targetFrame)
                                }
                            )
                            .position(x: startDiamondCenterX, y: segmentTopY)
                            .zIndex(block.segment.id == selectedSubtitleID ? 27 : 26)
                        }
                        if showsDiamondHandlesBelow {
                            DiamondGuideLineView()
                                .frame(height: bottomDiamondGuideHeight)
                                .position(x: startSnapBoundaryX, y: bottomDiamondGuideCenterY)
                            DiamondHandleView(
                                segmentID: block.segment.id,
                                edge: .start,
                                isSelectedSegment: block.segment.id == selectedSubtitleID,
                                isMergePreviewActive: isMergePreviewActive(segmentID: block.segment.id, edge: .start),
                                originX: startSnapBoundaryX,
                                contentWidth: layout.contentWidth,
                                totalFrames: totalFrames,
                                onBeginDrag: {
                                    beginBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: .pairedBoundary)
                                },
                                onDragChanged: { targetFrame in
                                    updateBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: .pairedBoundary, targetFrame: targetFrame)
                                },
                                onDragEnded: { targetFrame in
                                    finishBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: .pairedBoundary, targetFrame: targetFrame)
                                }
                            )
                            .position(x: startDiamondCenterX, y: segmentBottomY)
                            .zIndex(block.segment.id == selectedSubtitleID ? 27 : 26)
                        }
                    }

                    if SubtitleSegmentEditingPresentationPolicy.showsBoundaryArrows(
                        arrowsVisible: showsSegmentBoundaryArrows,
                        isEditing: block.segment.id == editingSubtitleID
                    ) {
                    SubtitleBoundaryArrowHandleView(
                        segmentID: block.segment.id,
                        edge: .start,
                        isMergePreviewActive: isMergePreviewActive(segmentID: block.segment.id, edge: .start),
                        isErrorSegment: baseOverlappingSubtitleIDs.contains(block.segment.id),
                        originX: startSnapBoundaryX,
                        contentWidth: layout.contentWidth,
                        totalFrames: totalFrames,
                        touchTargetHeight: startArrowTouchLayout.touchTargetHeight,
                        visualOffsetY: startArrowTouchLayout.visualOffsetY,
                        onBeginDrag: {
                            beginBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: .singleEdge)
                        },
                        onSelectSegment: {
                            onTouchSelectSubtitleSegment(block.segment.id)
                        },
                        onDragChanged: { targetFrame in
                            updateBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: .singleEdge, targetFrame: targetFrame)
                        },
                        onDragEnded: { targetFrame in
                            finishBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: .singleEdge, targetFrame: targetFrame)
                        }
                    )
                        .position(
                            x: startArrowCenterX,
                            y: startArrowTouchLayout.touchTargetCenterY
                        )
                        .zIndex(24)
                    }
                    if blockLayout.showsEndDiamond {
                        if showsDiamondHandlesAbove {
                            DiamondGuideLineView()
                                .frame(height: topDiamondGuideHeight)
                                .position(x: endSnapBoundaryX, y: topDiamondGuideCenterY)
                            DiamondHandleView(
                                segmentID: block.segment.id,
                                edge: .end,
                                isSelectedSegment: block.segment.id == selectedSubtitleID,
                                isMergePreviewActive: isMergePreviewActive(segmentID: block.segment.id, edge: .end),
                                originX: endSnapBoundaryX,
                                contentWidth: layout.contentWidth,
                                totalFrames: totalFrames,
                                onBeginDrag: {
                                    beginBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: .pairedBoundary)
                                },
                                onDragChanged: { targetFrame in
                                    updateBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: .pairedBoundary, targetFrame: targetFrame)
                                },
                                onDragEnded: { targetFrame in
                                    finishBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: .pairedBoundary, targetFrame: targetFrame)
                                }
                            )
                            .position(x: endDiamondCenterX, y: segmentTopY)
                            .zIndex(block.segment.id == selectedSubtitleID ? 27 : 26)
                        }
                        if showsDiamondHandlesBelow {
                            DiamondGuideLineView()
                                .frame(height: bottomDiamondGuideHeight)
                                .position(x: endSnapBoundaryX, y: bottomDiamondGuideCenterY)
                            DiamondHandleView(
                                segmentID: block.segment.id,
                                edge: .end,
                                isSelectedSegment: block.segment.id == selectedSubtitleID,
                                isMergePreviewActive: isMergePreviewActive(segmentID: block.segment.id, edge: .end),
                                originX: endSnapBoundaryX,
                                contentWidth: layout.contentWidth,
                                totalFrames: totalFrames,
                                onBeginDrag: {
                                    beginBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: .pairedBoundary)
                                },
                                onDragChanged: { targetFrame in
                                    updateBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: .pairedBoundary, targetFrame: targetFrame)
                                },
                                onDragEnded: { targetFrame in
                                    finishBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: .pairedBoundary, targetFrame: targetFrame)
                                }
                            )
                            .position(x: endDiamondCenterX, y: segmentBottomY)
                            .zIndex(block.segment.id == selectedSubtitleID ? 27 : 26)
                        }
                    }
                    if SubtitleSegmentEditingPresentationPolicy.showsBoundaryArrows(
                        arrowsVisible: showsSegmentBoundaryArrows,
                        isEditing: block.segment.id == editingSubtitleID
                    ) {
                    SubtitleBoundaryArrowHandleView(
                        segmentID: block.segment.id,
                        edge: .end,
                        isMergePreviewActive: isMergePreviewActive(segmentID: block.segment.id, edge: .end),
                        isErrorSegment: baseOverlappingSubtitleIDs.contains(block.segment.id),
                        originX: endSnapBoundaryX,
                        contentWidth: layout.contentWidth,
                        totalFrames: totalFrames,
                        touchTargetHeight: endArrowTouchLayout.touchTargetHeight,
                        visualOffsetY: endArrowTouchLayout.visualOffsetY,
                        onBeginDrag: {
                            beginBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: .singleEdge)
                        },
                        onSelectSegment: {
                            onTouchSelectSubtitleSegment(block.segment.id)
                        },
                        onDragChanged: { targetFrame in
                            updateBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: .singleEdge, targetFrame: targetFrame)
                        },
                        onDragEnded: { targetFrame in
                            finishBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: .singleEdge, targetFrame: targetFrame)
                        }
                    )
                        .position(
                            x: endArrowCenterX,
                            y: endArrowTouchLayout.touchTargetCenterY
                        )
                        .zIndex(24)
                    }
                }
                if let silencePlayheadAddDraft {
                    SilencePlayheadInlineArrowView(
                        draft: silencePlayheadAddDraft,
                        xPosition: layout.xPosition(
                            frame: silencePlayheadAddDraft.playheadFrame,
                            totalFrames: totalFrames
                        ),
                        restingY: CGFloat(PlayheadVisualState.subtitleTrackRestingY),
                        contentWidth: layout.contentWidth,
                        onCancel: onCancelSilencePlayheadAdd,
                        onAdd: onConfirmSilencePlayheadAdd
                    )
                    .frame(width: layout.contentWidth, height: size.height)
                    .zIndex(34)
                }
            }
            .coordinateSpace(name: TimelineBoundaryDragCoordinateSpace.name)
            .transaction { transaction in
                transaction.disablesAnimations = true
                transaction.animation = nil
            }
            .onAppear {
                configureDragPreviewClock()
                refreshSelectionResolutionContext(force: true)
            }
            .onChange(of: selectionResolutionRefreshToken) { _, _ in
                refreshSelectionResolutionContext()
            }
            .onDisappear {
                    dragPreviewClock.stop()
            }
            .simultaneousGesture(segmentSweepSelectionGesture)
            .simultaneousGesture(cancelSegmentSelectionGesture)
        }
    }

    private func inferredTotalFrames(for subtitles: [SubtitleSegment], fps: Double) -> Int {
        FrameClockSync.maxUpperFrame(for: subtitles, fps: fps)
    }

    private func focusedCenterFrame(
        in blockByID: [UUID: SegmentTimelineBlock],
        totalFrames: Int
    ) -> Int? {
        guard selectionFocusToken != nil else { return nil }
        if let navigationFocusFrame {
            return FrameClockSync.clampedFrame(navigationFocusFrame, totalFrames: totalFrames)
        }
        let focusedSegmentID = selectedSubtitleID ?? activeSubtitleID
        return focusedSegmentID.flatMap { focusID in
            guard let block = blockByID[focusID], !block.segment.isGap else { return nil }
            return block.centerFrame
        }
    }

    private func overlappingIDsForBlocks(
        _ blocks: [SegmentTimelineBlock],
        fps: Double,
        constrainedTo constrainedIDs: Set<UUID>? = nil
    ) -> Set<UUID> {
        guard !blocks.isEmpty else { return [] }
        if let constrainedIDs, constrainedIDs.isEmpty {
            return []
        }

        var subtitleSegments: [SubtitleSegment] = []
        subtitleSegments.reserveCapacity(blocks.count)
        for block in blocks {
            let segment = block.segment
            guard !segment.isGap else { continue }
            if let constrainedIDs, !constrainedIDs.contains(segment.id) {
                continue
            }
            subtitleSegments.append(segment)
        }
        guard subtitleSegments.count >= 2 else { return [] }
        let overlapping = SubtitleTimelineRows.overlappingSegmentIDs(for: subtitleSegments, fps: fps)
        guard let constrainedIDs else {
            return overlapping
        }
        return overlapping.intersection(constrainedIDs)
    }

    private func changedSegmentIDs(
        sourceFrameRanges: [UUID: SubtitleBoundaryFrameRange],
        previewFrameRanges: [UUID: SubtitleBoundaryFrameRange]?,
    ) -> Set<UUID> {
        guard let previewFrameRanges else {
            return []
        }
        return Set(previewFrameRanges.compactMap { segmentID, previewRange in
            guard let sourceRange = sourceFrameRanges[segmentID] else { return nil }
            return sourceRange == previewRange ? nil : segmentID
        })
    }

    private func resolveTrackSegmentSelectionState(
        anchorSegmentID: UUID,
        targetFrame: Int,
        resolutionContext: SubtitleSegmentSelectionActionState.ResolutionContext
    ) -> SubtitleSegmentSelectionActionState? {
        guard let anchorRange = resolutionContext.frameRanges[anchorSegmentID] else {
            return nil
        }
        let translationX = targetFrame == anchorRange.startFrame
            ? 0
            : (targetFrame < anchorRange.startFrame ? -1 : 1)
        return SubtitleSegmentSelectionActionState.resolve(
            using: resolutionContext,
            anchorSegmentID: anchorSegmentID,
            translationX: CGFloat(translationX),
            targetFrame: targetFrame
        )
    }

    private func segmentIDForLocation(
        _ location: CGPoint,
        in blocks: [SegmentTimelineBlock],
        layout: TimelineViewportLayout,
        totalFrames: Int,
        segmentCenterY: CGFloat,
        segmentBlockHeight: CGFloat
    ) -> UUID? {
        guard let segmentHit = segmentForLocation(
            location,
            in: blocks,
            layout: layout,
            totalFrames: totalFrames,
            segmentCenterY: segmentCenterY,
            segmentBlockHeight: segmentBlockHeight
        ) else {
            return nil
        }
        return segmentHit.segment.id
    }

    private func segmentForLocation(
        _ location: CGPoint,
        in blocks: [SegmentTimelineBlock],
        layout: TimelineViewportLayout,
        totalFrames: Int,
        segmentCenterY: CGFloat,
        segmentBlockHeight: CGFloat
    ) -> (segment: SegmentTimelineBlock, isOnSegment: Bool)? {
        let segmentCenterYRange = (
            lower: segmentCenterY - segmentBlockHeight / 2,
            upper: segmentCenterY + segmentBlockHeight / 2
        )
        guard location.y >= segmentCenterYRange.lower && location.y <= segmentCenterYRange.upper else {
            return nil
        }
        let clampedX = min(max(location.x, 0), max(layout.viewportWidth, 1))
        let targetFrame = layout.frame(atViewportX: clampedX, totalFrames: max(totalFrames, 1))
        let clampedFrame = FrameClockSync.clampedFrame(targetFrame, totalFrames: max(totalFrames, 1))
        let blockIndexLookup = TimelineSubtitleSegmentTouchSelectionPolicy.segmentIndexForFrame(
            clampedFrame,
            blockCount: blocks.count,
            startFrameAt: { blocks[$0].startFrame },
            endFrameAt: { blocks[$0].endFrame },
            centerFrameAt: { blocks[$0].centerFrame }
        )
        guard let blockLookup = blockIndexLookup else { return nil }

        return (segment: blocks[blockLookup.index], isOnSegment: blockLookup.isInside)
    }

    private func segmentIDForFrame(
        _ targetFrame: Int,
        in blocks: [SegmentTimelineBlock],
        totalFrames: Int,
        segmentCenterY: CGFloat,
        segmentBlockHeight: CGFloat,
        locationY: CGFloat
    ) -> UUID? {
        let segmentCenterYRange = (
            lower: segmentCenterY - segmentBlockHeight / 2,
            upper: segmentCenterY + segmentBlockHeight / 2
        )
        guard locationY >= segmentCenterYRange.lower && locationY <= segmentCenterYRange.upper else { return nil }
        let clampedFrame = FrameClockSync.clampedFrame(targetFrame, totalFrames: max(totalFrames, 1))
        return TimelineSubtitleSegmentTouchSelectionPolicy.segmentIDForFrame(
            clampedFrame,
            blockCount: blocks.count,
            startFrameAt: { blocks[$0].startFrame },
            endFrameAt: { blocks[$0].endFrame },
            centerFrameAt: { blocks[$0].centerFrame },
            idAt: { blocks[$0].segment.id }
        )
    }

    private func updateSegmentDragSelection(_ selection: SubtitleSegmentSelectionActionState?, animated: Bool) {
        guard activeSegmentDragSelectionAction != selection else { return }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = !animated
        withTransaction(transaction) {
            activeSegmentDragSelectionAction = selection
        }
    }

    private func clearTrackSegmentSelectionDrag() {
        guard activeSegmentDragSelectionAction != nil
            || dragSelectionAnchorSegmentID != nil
            || dragSelectionLastTargetFrame != nil
            || isDragSelectionActive else {
            return
        }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeSegmentDragSelectionAction = nil
            dragSelectionAnchorSegmentID = nil
            dragSelectionLastTargetFrame = nil
            isDragSelectionActive = false
        }
    }

    private func pinnedSegmentIDs() -> Set<UUID> {
        var ids = Set([activeSubtitleID, selectedSubtitleID, editingSubtitleID].compactMap { $0 })
        if let id = dragSegmentID(from: activeBoundaryDragKey) {
            ids.insert(id)
        }
        if let id = dragSegmentID(from: activeSegmentMoveDragKey) {
            ids.insert(id)
        }
        if let id = dragSegmentID(from: activeSelectionMoveDragKey) {
            ids.insert(id)
        }
        if let subtitleSelectionMoveState {
            ids.formUnion(subtitleSelectionMoveState.selectedSegmentIDs)
        }
        return ids
    }

    private func dragSegmentID(from key: String?) -> UUID? {
        guard let key, key.count >= 36 else { return nil }
        return UUID(uuidString: String(key.prefix(36)))
    }

    private func visibleTimelineBlocks(
        _ blocks: [SegmentTimelineBlock],
        blockLookup: [UUID: SegmentTimelineBlock],
        pinnedIDs: Set<UUID>,
        layout: TimelineViewportLayout,
        totalFrames: Int
    ) -> [SegmentTimelineBlock] {
        guard !blocks.isEmpty else { return [] }
        let renderFrameRange = SubtitleSegmentRenderWindow.frameRange(
            for: layout,
            totalFrames: totalFrames
        )
        let visibleRange = SubtitleSegmentRenderWindow.visibleBlockIndexRange(
            count: blocks.count,
            lowerBoundFrame: renderFrameRange.lowerBound,
            upperBoundFrame: renderFrameRange.upperBound,
            startFrameAt: { blocks[$0].startFrame },
            endFrameAt: { blocks[$0].endFrame }
        )
        var visible: [SegmentTimelineBlock] = []
        if let visibleRange {
            visible.reserveCapacity(visibleRange.count)
            visible.append(contentsOf: blocks[visibleRange])
        }

        guard !pinnedIDs.isEmpty else {
            return visible
        }

        var visibleIDs = Set<UUID>()
        visibleIDs.reserveCapacity(visible.count)
        for block in visible {
            visibleIDs.insert(block.segment.id)
        }

        for pinnedID in pinnedIDs where !visibleIDs.contains(pinnedID) {
            if let pinnedBlock = blockLookup[pinnedID] {
                insertPinnedBlock(
                    pinnedBlock,
                    into: &visible,
                    visibleIDs: &visibleIDs
                )
            }
        }

        return visible
    }

    private func frameSpan(of ranges: [ClosedRange<Int>]) -> (min: Int, max: Int) {
        var minFrame = Int.max
        var maxFrame = Int.min
        for range in ranges {
            minFrame = min(minFrame, range.lowerBound)
            maxFrame = max(maxFrame, range.upperBound)
        }

        if minFrame == Int.max {
            return (0, 0)
        }

        return (minFrame, maxFrame)
    }

    private func frameSpan(
        of ranges: [(startFrame: Int, endFrame: Int)]
    ) -> (min: Int, max: Int) {
        var minFrame = Int.max
        var maxFrame = Int.min
        for range in ranges {
            minFrame = min(minFrame, range.startFrame)
            maxFrame = max(maxFrame, range.endFrame)
        }

        if minFrame == Int.max {
            return (0, 0)
        }

        return (minFrame, maxFrame)
    }

    private func frameSpan(
        of ranges: [(startFrame: Int, endFrame: Int)],
        default: (min: Int, max: Int)
    ) -> (min: Int, max: Int) {
        guard !ranges.isEmpty else {
            return `default`
        }

        return frameSpan(of: ranges)
    }

    private func forcedSelectionMoveState(
        in subtitles: [SubtitleSegment],
        fps: Double
    ) -> SubtitleSegmentSelectionActionState? {
        let realSubtitles = subtitles.filter { !$0.isGap }.sorted {
            if $0.start == $1.start { return $0.index < $1.index }
            return $0.start < $1.start
        }
        guard realSubtitles.count >= 3 else { return nil }
        let selected = Array(realSubtitles.prefix(2))
        let third = realSubtitles[2]
        let selectionRanges = selected.map { FrameClockSync.segmentFrameRange(for: $0, fps: fps) }
        let selectionSpan = frameSpan(of: selectionRanges)
        let selectionStart = selectionSpan.min
        let selectionEnd = selectionSpan.max
        return SubtitleSegmentSelectionActionState(
            anchorSegmentID: selected[0].id,
            selectedSegmentIDs: selected.map(\.id),
            targetSegmentID: third.id,
            direction: .next,
            startFrame: selectionStart,
            endFrame: selectionEnd
        )
    }

    private func forcedSelectionMoveFrameRanges(
        for selection: SubtitleSegmentSelectionActionState,
        in subtitles: [SubtitleSegment],
        fps: Double,
        totalFrames: Int
    ) -> [UUID: SubtitleBoundaryFrameRange] {
        let realSubtitles = subtitles.filter { !$0.isGap }.sorted {
            if $0.start == $1.start { return $0.index < $1.index }
            return $0.start < $1.start
        }
        guard let targetSegmentID = selection.targetSegmentID,
              let targetSegment = realSubtitles.first(where: { $0.id == targetSegmentID }) else {
            return SubtitleBoundaryAdjustment.frameRanges(from: subtitles, fps: fps)
        }
        let targetRange = FrameClockSync.segmentFrameRange(for: targetSegment, fps: fps)
        let selectionDuration = max(1, selection.endFrame - selection.startFrame)
        let movedStartFrame = max(0, targetRange.lowerBound - selectionDuration)
        return SubtitleBoundaryAdjustment.movedSelectionFrameRanges(
            from: realSubtitles,
            selection: selection,
            targetStartFrame: movedStartFrame,
            fps: fps,
            totalFrames: totalFrames
        )
    }

    private var forceSegmentLongPressMergePreview: Bool {
        ProcessInfo.processInfo.environment["AISS_FORCE_SEGMENT_LONG_PRESS_MERGE_POPUP"] == "1" ||
            ProcessInfo.processInfo.environment["AISS_FORCE_SEGMENT_LONG_PRESS_MERGE_PREVIEW"] == "1"
    }

    private var forceSegmentSelectionMovePreview: Bool {
        ProcessInfo.processInfo.environment["AISS_FORCE_SEGMENT_SELECTION_MOVE"] == "1"
    }

    private func revealMovingSegment(
        targetStartFrame: Int,
        durationFrames: Int,
        totalFrames: Int,
        layout: TimelineViewportLayout
    ) {
        guard !zoomState.isFitToView else { return }
        let safeTotalFrames = max(totalFrames, 1)
        let safeDurationFrames = max(1, durationFrames)
        let previewCenterFrame = FrameClockSync.clampedFrame(
            targetStartFrame + safeDurationFrames / 2,
            totalFrames: safeTotalFrames
        )
        viewportState.centerOnFrame(
            previewCenterFrame,
            totalFrames: safeTotalFrames,
            viewportWidth: layout.viewportWidth,
            contentWidth: layout.contentWidth
        )
    }

    private func timelineBlocks(
        for subtitles: [SubtitleSegment],
        totalFrames: Int,
        fps: Double,
        frameRanges: [UUID: SubtitleBoundaryFrameRange]?
    ) -> SegmentTimelineBlockCollection {
        let sortedSubtitles: [SubtitleSegment]
        if subtitles.count <= 1 || subtitles.indices.dropFirst().allSatisfy({
            let previous = subtitles[$0 - 1]
            let current = subtitles[$0]
            if previous.start == current.start {
                if previous.end == current.end {
                    return previous.index <= current.index
                }
                return previous.end <= current.end
            }
            return previous.start <= current.start
        }) {
            sortedSubtitles = subtitles
        } else {
            sortedSubtitles = subtitles.sorted {
                if $0.start == $1.start {
                    if $0.end == $1.end {
                        return $0.index < $1.index
                    }
                    return $0.end < $1.end
                }
                return $0.start < $1.start
            }
        }

        var blocks: [SegmentTimelineBlock] = []
        var blocksByID: [UUID: SegmentTimelineBlock] = [:]
        blocks.reserveCapacity(sortedSubtitles.count)
        blocksByID.reserveCapacity(sortedSubtitles.count)
        for segment in sortedSubtitles {
            let overrideRange = frameRanges?[segment.id]
            let startFrame: Int
            let endFrame: Int
            if let overrideRange {
                startFrame = FrameClockSync.clampedFrame(overrideRange.startFrame, totalFrames: totalFrames)
                endFrame = FrameClockSync.clampedFrame(overrideRange.endFrame, totalFrames: totalFrames)
            } else {
                let segmentRange = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
                startFrame = FrameClockSync.clampedFrame(segmentRange.lowerBound, totalFrames: totalFrames)
                endFrame = FrameClockSync.clampedFrame(segmentRange.upperBound, totalFrames: totalFrames)
            }
            let block = SegmentTimelineBlock(
                id: segment.id,
                segment: segment,
                startFrame: startFrame,
                endFrame: max(startFrame + 1, endFrame)
            )
            blocks.append(block)
            blocksByID[segment.id] = block
        }
        return SegmentTimelineBlockCollection(
            blocks: blocks,
            blocksByID: blocksByID
        )
    }

    private func refreshSelectionResolutionContext(force: Bool = false) {
        let refreshToken = selectionResolutionRefreshToken
        guard force || refreshToken != cachedSelectionResolutionRefreshToken else { return }
        cachedSelectionResolutionRefreshToken = refreshToken

        let prepared = TimelineSubtitleSegmentTouchSelectionPolicy.prepareSelectionResolution(
            for: subtitles,
            fps: videoState.normalizedFPS
        )
        guard force || prepared.signature != cachedSelectionResolutionSignature else { return }
        cachedSelectionResolutionSignature = prepared.signature
        cachedSelectionResolutionContext = prepared.context
    }

    private var selectionResolutionRefreshToken: TimelineSubtitleSegmentTouchSelectionPolicy.ResolutionRefreshToken {
        TimelineSubtitleSegmentTouchSelectionPolicy.resolutionRefreshToken(
            for: subtitles,
            fps: videoState.normalizedFPS
        )
    }

    private func insertPinnedBlock(
        _ pinnedBlock: SegmentTimelineBlock,
        into visible: inout [SegmentTimelineBlock],
        visibleIDs: inout Set<UUID>
    ) {
        guard !visibleIDs.contains(pinnedBlock.segment.id) else { return }
        let insertionIndex = insertionIndexForBlock(pinnedBlock, in: visible)
        visible.insert(pinnedBlock, at: insertionIndex)
        visibleIDs.insert(pinnedBlock.segment.id)
    }

    private func insertionIndexForBlock(
        _ candidate: SegmentTimelineBlock,
        in visible: [SegmentTimelineBlock]
    ) -> Int {
        guard !visible.isEmpty else { return 0 }
        var low = 0
        var high = visible.count
        while low < high {
            let mid = (low + high) / 2
            let current = visible[mid]
            if shouldOrderBlock(current, before: candidate) {
                low = mid + 1
            } else {
                high = mid
            }
        }
        return low
    }

    private func shouldOrderBlock(
        _ lhs: SegmentTimelineBlock,
        before rhs: SegmentTimelineBlock
    ) -> Bool {
        if lhs.startFrame == rhs.startFrame {
            return lhs.segment.index < rhs.segment.index
        }
        return lhs.startFrame < rhs.startFrame
    }
}

enum TimelineBoundaryDragCoordinateSpace {
    static let name = "subtitle-boundary-drag-content"
}

