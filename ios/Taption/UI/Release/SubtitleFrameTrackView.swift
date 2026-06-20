import SwiftUI
import Combine

struct SubtitleFrameTrackView: View {
    let context: TimelinePresentationContext
    let callbacks: TimelineInteractionCallbacks
    let trackHeight: CGFloat

    @Environment(\.editorInterfaceSettings) var editorInterfaceSettings
    
    @StateObject var gestureManager = SubtitleFrameTrackGestureManager()
    @State private var isSweepGestureAllowed = true
    @State private var isSegmentSelectionKeyboardPreservingTouchActive = false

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
        let isTouchWidgetPopupPresented = context.subtitleSplitDraft != nil
            || context.silencePlayheadAddDraft != nil
            || context.subtitleMergeProposal != nil
            || context.subtitleSelectionActionState != nil
        return isTouchWidgetPopupPresented ? .popupPresented : .idle
    }

    var body: some View {
        let fps = context.videoState.normalizedFPS
        let displaySubtitles = SubtitleSegmentSplitPreview.rows(
            from: context.subtitles,
            preview: context.splitPreview,
            fps: fps
        )
        let totalFrames = max(context.timelineTotalFrames, inferredTotalFrames(for: displaySubtitles, fps: fps), 1)
        let forcedSelectionMoveState = forceSegmentSelectionMovePreview
            ? forcedSelectionMoveState(in: displaySubtitles, fps: fps)
            : nil
        let forcedSelectionMovePreviewFrameRanges = forcedSelectionMoveState.map {
            forcedSelectionMoveFrameRanges(
                for: $0,
                in: displaySubtitles,
                fps: fps,
                totalFrames: totalFrames,
                magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
            )
        }
        let isBoundaryWholeMovePreview = gestureManager.activeBoundaryDragKey?.hasSuffix("singleEdgeMove") == true
        let displayFrameRanges = isBoundaryWholeMovePreview
            ? forcedSelectionMovePreviewFrameRanges
            : (gestureManager.boundaryDragPreviewFrameRanges ?? forcedSelectionMovePreviewFrameRanges)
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
        let preservesKeyboardOnTouch = context.isTimelineTextEditingOrPreservingKeyboard

        let segmentBlockHeight = EditorTextScaleMetrics.timelineSegmentBlockHeight(for: editorInterfaceSettings)
        let segmentTopY = (trackHeight / 2) - (segmentBlockHeight / 2)

        TimelineViewportCanvas(
            videoState: context.videoState,
            totalFrames: totalFrames,
            zoomState: context.zoomState,
            viewportState: context.viewportState,
            followsPlaybackCentered: context.isPlaying,
            circleY: CGFloat(PlayheadVisualState.subtitleTrackRestingY),
            allowsPan: false,
            allowsPinch: false,
            showsPlayheadMarker: false,
            showsPlayheadLine: context.showsPlayheadLine,
            playheadLineEndY: segmentTopY,
            playheadVisualState: context.playheadVisualState,
            isPlayheadSnapped: context.isPlayheadSnapped,
            selectionFocusFrame: context.isPlaying ? nil : focusedCenterFrame,
            selectionFocusToken: context.isPlaying ? nil : context.selectionFocusToken,
            selectionFollowBehavior: context.selectionFollowBehavior,
            onUserNavigationStarted: callbacks.onUserNavigationStarted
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
            let activeDragPreviewFrameRanges = isBoundaryWholeMovePreview
                ? nil
                : gestureManager.boundaryDragPreviewFrameRanges
            let sourceFrameRangesForPreviewComparison: [UUID: SubtitleBoundaryFrameRange] = {
                guard activeDragPreviewFrameRanges != nil else { return [:] }
                return SubtitleBoundaryAdjustment.frameRanges(
                    from: displaySubtitles,
                    fps: context.videoState.normalizedFPS
                )
            }()
            let renderedBoundaryDragAdjustedSegmentIDs = changedSegmentIDs(
                sourceFrameRanges: sourceFrameRangesForPreviewComparison,
                previewFrameRanges: activeDragPreviewFrameRanges
            )
            let visibleBlocks = visibleTimelineBlocks(
                blocks,
                blockLookup: blockCollection.blocksByID,
                pinnedIDs: pinnedSegmentIDs(
                    extraPinnedSegmentIDs: renderedBoundaryDragAdjustedSegmentIDs
                ),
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
            let visibleRealBlockLayouts = visibleBlockLayouts
            let visibleRealBlocks = visibleRealBlockLayouts.map(\.block)
            let visibleTimeRange = layout.visibleTimeRange(duration: context.videoState.durationFrameTime)
            let visibleDurationSeconds = max(0, visibleTimeRange.upperBound - visibleTimeRange.lowerBound)
            let showsSegmentBoundaryArrows = visibleDurationSeconds <= BoundaryHandleInteractionTuning.maxVisibleDurationForArrows
            let renderedSnapFeedback = gestureManager.activeBoundarySnapFeedback ?? gestureManager.forcedBoundarySnapFeedback(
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
                ? gestureManager.forcedSegmentSelectionAction(in: visibleRealBlocks, fps: fps, subtitles: context.subtitles)
                : nil
            let renderedOverlapSegmentIDs: Set<UUID> = {
                var visibleRealIDs: Set<UUID> = []
                visibleRealIDs.reserveCapacity(visibleRealBlocks.count)
                for block in visibleRealBlocks {
                    visibleRealIDs.insert(block.segment.id)
                }
                let shouldReuseBaseOverlaps =
                    context.splitPreview == nil &&
                    gestureManager.boundaryDragPreviewFrameRanges == nil &&
                    forcedSelectionMovePreviewFrameRanges == nil
                if shouldReuseBaseOverlaps {
                    return context.overlappingSubtitleIDs.intersection(visibleRealIDs)
                }
                return overlappingIDsForBlocks(
                    visibleBlockLayouts.map(\.block),
                    fps: context.videoState.normalizedFPS,
                    constrainedTo: gestureManager.boundaryDragPreviewFrameRanges == nil ? nil : renderedBoundaryDragAdjustedSegmentIDs
                )
            }()
            let isSegmentMoveActive = gestureManager.activeSegmentMoveDragKey != nil
                || context.subtitleSelectionMoveState != nil
            let hidesBoundaryAdjustedPreview = isSegmentMoveActive || isBoundaryWholeMovePreview
            let renderedBoundaryDragAdjustedSegmentIDsForDisplay = (activeDragPreviewFrameRanges == nil || hidesBoundaryAdjustedPreview)
                ? Set<UUID>()
                : renderedBoundaryDragAdjustedSegmentIDs
            let renderedLongPressSelectionIDs = resolvedLongPressSelectionIDs(
                forcedSelectionMoveState: forcedSelectionMoveState,
                forcedLongPressSelectionState: forcedLongPressSelectionState
            )
            // CORE UX FEATURE: keep merge-candidate highlight visible during drag and while the merge popup is open.
            // Do not remove without explicit product sign-off.
            let renderedMergePreviewCandidateSegmentIDs = Set(
                (gestureManager.activeBoundaryMergePreview?.coveredSegmentIDs ?? []) +
                (context.subtitleMergeProposal?.coveredSegmentIDs ?? [])
            )
            let isSingleSegmentMoveActive = gestureManager.activeSegmentMoveDragKey != nil
            let isGapCandidateInSegmentMove = isSingleSegmentMoveActive
                && gestureManager.segmentMoveSuppressesGapCandidateAttachment
                && renderedSnapFeedback?.candidateKind != "subtitle"
            let renderedSnapFeedbackFrame = isSingleSegmentMoveActive
                ? SubtitleTrackSnapGuideFramePolicy.segmentMoveGuideFrame(
                    isGapCandidateInSegmentMove: isGapCandidateInSegmentMove,
                    insertionCursorFrame: gestureManager.segmentMoveInsertionCursorFrame
                )
                : SubtitleTrackSnapGuideFramePolicy.resolvedFrame(
                    isGapCandidateInSegmentMove: isGapCandidateInSegmentMove,
                    isSingleSegmentMoveActive: isSingleSegmentMoveActive,
                    snapFeedback: renderedSnapFeedback,
                    activeBoundaryDragFrame: gestureManager.activeBoundaryDragFrame,
                    sourceFrameRanges: sourceFrameRangesForPreviewComparison,
                    previewFrameRanges: activeDragPreviewFrameRanges
                )
            let selectionResolutionContext = gestureManager.cachedSelectionResolutionContext
                ?? SubtitleSegmentSelectionActionState.ResolutionContext(
                    from: context.subtitles,
                    fps: context.videoState.normalizedFPS
                )
            let beginSegmentSelectionKeyboardPreservation = {
                guard preservesKeyboardOnTouch,
                      !isSegmentSelectionKeyboardPreservingTouchActive else { return }
                isSegmentSelectionKeyboardPreservingTouchActive = true
                callbacks.onKeyboardNavigationTouchBegan()
            }
            let endSegmentSelectionKeyboardPreservation = {
                guard isSegmentSelectionKeyboardPreservingTouchActive else { return }
                isSegmentSelectionKeyboardPreservingTouchActive = false
                callbacks.onKeyboardNavigationTouchEnded()
            }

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
                    gestureManager.clearTrackSegmentSelectionDrag()
                    gestureManager.clearSegmentLongPressMerge()
                    callbacks.onCancelSubtitleSelectionAction()
                    callbacks.onCancelSubtitleSelectionMove()
                }

            let segmentSweepSelectionGesture = DragGesture(
                minimumDistance: 8,
                coordinateSpace: .named(TimelineBoundaryDragCoordinateSpace.name)
            )
            .onChanged { value in
                guard subtitleTrackInteractionState.allowsSubtitleTrackGestures else { return }
                guard isSweepGestureAllowed else { return }
                guard gestureManager.activeBoundaryDragKey == nil,
                      gestureManager.activeSegmentMoveDragKey == nil,
                      gestureManager.activeSelectionMoveDragKey == nil else {
                    return
                }
                if !gestureManager.isDragSelectionActive {
                    let isNearBoundary = visibleRealBlockLayouts.contains { blockLayout in
                        let startDiff = abs(value.startLocation.x - blockLayout.startX)
                        let endDiff = abs(value.startLocation.x - blockLayout.endX)
                        let threshold: CGFloat = 36.0
                        return startDiff <= threshold || endDiff <= threshold
                    }
                    if isNearBoundary {
                        isSweepGestureAllowed = false
                        return
                    }
                }
                let segmentCenterYRange = (
                    lower: segmentCenterY - segmentBlockHeight / 2 - 2,
                    upper: segmentCenterY + segmentBlockHeight / 2 + 2
                )
                guard value.location.y >= segmentCenterYRange.lower && value.location.y <= segmentCenterYRange.upper else { return }
                let targetFrame = layout.frame(atViewportX: value.location.x, totalFrames: totalFrames)
                let clampedTargetFrame = FrameClockSync.clampedFrame(targetFrame, totalFrames: max(totalFrames, 1))
                if !gestureManager.isDragSelectionActive {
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
                    callbacks.onCancelSubtitleSelectionMove()
                    let selection = resolveTrackSegmentSelectionState(
                        anchorSegmentID: anchorSegmentID,
                        targetFrame: clampedTargetFrame,
                        resolutionContext: selectionResolutionContext
                    )
                    guard let selection else { return }
                    let transaction = Transaction(animation: nil)
                    beginSegmentSelectionKeyboardPreservation()
                    gestureManager.updateSegmentDragSelection(selection, animated: false)
                    callbacks.onTouchSelectSubtitleSegment(selection.anchorSegmentID)
                    gestureManager.isDragSelectionActive = true
                    withTransaction(transaction) {
                        gestureManager.dragSelectionAnchorSegmentID = anchorSegmentID
                        gestureManager.dragSelectionLastTargetFrame = clampedTargetFrame
                    }
                    return
                }
                guard let anchorSegmentID = gestureManager.dragSelectionAnchorSegmentID else { return }
                guard gestureManager.dragSelectionLastTargetFrame != clampedTargetFrame else { return }
                gestureManager.dragSelectionLastTargetFrame = clampedTargetFrame
                let selection = resolveTrackSegmentSelectionState(
                    anchorSegmentID: anchorSegmentID,
                    targetFrame: clampedTargetFrame,
                    resolutionContext: selectionResolutionContext
                )
                guard let selection else {
                    gestureManager.clearTrackSegmentSelectionDrag()
                    return
                }
                gestureManager.updateSegmentDragSelection(selection, animated: false)
            }
            .onEnded { _ in
                defer { endSegmentSelectionKeyboardPreservation() }
                isSweepGestureAllowed = true
                guard subtitleTrackInteractionState.allowsSubtitleTrackGestures else {
                    gestureManager.clearTrackSegmentSelectionDrag()
                    return
                }
                defer {
                    if let selection = gestureManager.activeSegmentDragSelectionAction,
                       selection.selectionCount >= 2 {
                        callbacks.onRequestSubtitleSelectionActionFromDrag(selection)
                    }
                    gestureManager.clearTrackSegmentSelectionDrag()
                }
                guard gestureManager.activeSegmentDragSelectionAction?.selectionCount ?? 0 >= 2 else { return }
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
            let chromeActiveSubtitleID = context.activeSubtitleID
            let chromeEditingSubtitleID = context.isPlaying ? nil : context.editingSubtitleID
            ZStack(alignment: .topLeading) {
                Rectangle().fill(Color.clear)
                SubtitleSegmentTrackCanvasLayer(
                    renderBlocks: visibleRenderBlocks,
                    activeSubtitleID: chromeActiveSubtitleID,
                    selectedSubtitleID: context.selectedSubtitleID,
                    editingSubtitleID: chromeEditingSubtitleID,
                    overlappingSubtitleIDs: renderedOverlapSegmentIDs,
                    boundaryDragAdjustedSegmentIDs: renderedBoundaryDragAdjustedSegmentIDsForDisplay,
                    longPressSelectedSegmentIDs: renderedLongPressSelectionIDs,
                    mergePreviewCandidateSegmentIDs: renderedMergePreviewCandidateSegmentIDs
                )
                .frame(width: layout.contentWidth, height: size.height)
                ForEach(visibleBlockLayouts) { blockLayout in
                    let block = blockLayout.block
                    let segmentID = block.segment.id
                    let isSelectionMoveParticipant = context.subtitleSelectionMoveState?.selectedSegmentIDs.contains(block.segment.id) == true
                    let isLongPressSelectionMoveParticipant = gestureManager.activeSegmentLongPressSelectionAction?.selectedSegmentIDs.contains(
                        block.segment.id
                    ) == true
                    let canMoveSegment = !block.segment.isGap
                    let blockDurationFrames = max(1, block.endFrame - block.startFrame)
                    let displayWidth = blockLayout.block.segment.isGap ? blockLayout.width : blockLayout.visualWidth
                    let contentStartX = blockLayout.block.segment.isGap ? blockLayout.startX : blockLayout.visualX
                    let isSliceDeleteActive = {
                        guard let selectedSubtitleID = context.selectedSubtitleID, selectedSubtitleID == segmentID else { return false }
                        let playheadFrame = context.videoState.currentFrame
                        let fps = context.videoState.normalizedFPS
                        let startFrame = FrameClockSync.frame(for: block.segment.start, fps: fps)
                        let endFrame = FrameClockSync.frame(for: block.segment.end, fps: fps)
                        let playheadInsideSegment = playheadFrame >= startFrame && playheadFrame <= endFrame
                        return context.trackpadSliceVisualOffsetY <= -6 && playheadInsideSegment
                    }()
                    let handleSelectSegment: (UUID, Int?) -> Void = { selectedSegmentID, preferredFrame in
                        if !isSelectionMoveParticipant && !isLongPressSelectionMoveParticipant {
                            callbacks.onCancelSubtitleSelectionMove()
                        }
                        callbacks.onSelectSubtitleSegment(selectedSegmentID, preferredFrame)
                    }
                    let beginLongPressMerge = {
                        guard canMoveSegment else { return }
                        gestureManager.beginSegmentLongPressMerge(
                            segmentID: segmentID,
                            subtitles: context.subtitles,
                            videoState: context.videoState
                        )
                    }
                    let updateLongPressMerge: (CGFloat, Int?) -> Int? = { translationX, targetFrame in
                        guard canMoveSegment,
                              let targetFrame else { return nil }
                        guard let previewStartFrame = gestureManager.updateSegmentLongPressMerge(
                            segmentID: segmentID,
                            translationX: translationX,
                            targetFrame: targetFrame,
                            subtitles: context.subtitles,
                            videoState: context.videoState,
                            totalFrames: totalFrames,
                            enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
                            magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
                        ) else {
                            return nil
                        }
                        revealMovingSegment(
                            targetStartFrame: previewStartFrame,
                            durationFrames: blockDurationFrames,
                            totalFrames: totalFrames,
                            layout: layout,
                            requestedStartFrame: targetFrame
                        )
                        return previewStartFrame
                    }
                    let finishLongPressMerge: (CGFloat, Int?) -> Void = { translationX, targetFrame in
                        guard canMoveSegment else { return }
                        gestureManager.finishSegmentLongPressMerge(
                            segmentID: segmentID,
                            translationX: translationX,
                            targetFrame: targetFrame,
                            subtitles: context.subtitles,
                            videoState: context.videoState,
                            totalFrames: totalFrames,
                            enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
                            magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
                        )
                    }
                    let cancelLongPressMerge = {
                        guard canMoveSegment else { return }
                        gestureManager.cancelSegmentLongPressMerge(segmentID: segmentID)
                    }
                    let beginBodySegmentMove = {
                        if let selection = context.subtitleSelectionMoveState,
                           isSelectionMoveParticipant {
                            gestureManager.beginSelectionMove(
                                selection,
                                subtitles: context.subtitles,
                                videoState: context.videoState
                            )
                        } else if canMoveSegment {
                            gestureManager.beginSegmentMove(
                                segmentID: segmentID,
                                subtitles: context.subtitles,
                                videoState: context.videoState
                            )
                        }
                    }
                    let updateBodySegmentMove: (Int, Int) -> Int = { targetStartFrame, _ in
                        if let selection = context.subtitleSelectionMoveState,
                           isSelectionMoveParticipant {
                            let previewStartFrame = gestureManager.updateSelectionMove(
                                selection,
                                targetStartFrame: targetStartFrame,
                                subtitles: context.subtitles,
                                videoState: context.videoState,
                                totalFrames: totalFrames,
                                enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
                                magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
                            )
                            revealMovingSegment(
                                targetStartFrame: previewStartFrame,
                                durationFrames: max(1, selection.endFrame - selection.startFrame),
                                totalFrames: totalFrames,
                                layout: layout
                            )
                            return previewStartFrame
                        }
                        guard canMoveSegment else { return targetStartFrame }
                        let previewStartFrame = gestureManager.updateSegmentMove(
                            segmentID: segmentID,
                            targetStartFrame: targetStartFrame,
                            subtitles: context.subtitles,
                            videoState: context.videoState,
                            totalFrames: totalFrames,
                            enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
                            magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
                        )
                        revealMovingSegment(
                            targetStartFrame: previewStartFrame,
                            durationFrames: blockDurationFrames,
                            totalFrames: totalFrames,
                            layout: layout
                        )
                        return previewStartFrame
                    }
                    let finishBodySegmentMove: (Int) -> Void = { targetStartFrame in
                        if let selection = context.subtitleSelectionMoveState,
                           isSelectionMoveParticipant {
                            gestureManager.finishSelectionMove(
                                selection,
                                targetStartFrame: targetStartFrame,
                                subtitles: context.subtitles,
                                videoState: context.videoState,
                                totalFrames: totalFrames,
                                enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
                                magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
                            )
                        } else if canMoveSegment {
                            gestureManager.finishSegmentMove(
                                segmentID: segmentID,
                                targetStartFrame: targetStartFrame,
                                subtitles: context.subtitles,
                                videoState: context.videoState,
                                totalFrames: totalFrames,
                                enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
                                magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
                            )
                        }
                    }

                    let isActiveBlock = segmentID == chromeActiveSubtitleID || segmentID == context.selectedSubtitleID
                    let isSelectedBlock = segmentID == context.selectedSubtitleID
                    let isTextEditingBlock = context.editingSubtitleID == segmentID
                    let hasUnsavedTextChangeBlock = context.unsavedSubtitleChanges.hasTextChange(for: segmentID)
                    let isLongPressSelectedBlock = renderedLongPressSelectionIDs.contains(segmentID)
                    let isOverlappingSegmentBlock = renderedOverlapSegmentIDs.contains(segmentID)
                    let isBoundaryDragAdjustedSegmentBlock = renderedBoundaryDragAdjustedSegmentIDsForDisplay.contains(segmentID)
                    let isInteractionLockedBlock = !subtitleTrackInteractionState.allowsSubtitleTrackGestures
                    let showsPlayheadTailBlock = context.showsPlayheadLine
                    let playheadContentXBlock = layout.playheadContentX
                    let playheadVisualStateBlock = context.playheadVisualState

                    SegmentTimelineBlockView(
                        block: block,
                        gestureManager: gestureManager,
                        isActive: isActiveBlock,
                        isSelected: isSelectedBlock,
                        isTextEditing: isTextEditingBlock,
                        isSliceDeleteActive: isSliceDeleteActive,
                        hasUnsavedTextChange: hasUnsavedTextChangeBlock,
                        isLongPressSelected: isLongPressSelectedBlock,
                        isOverlappingSegment: isOverlappingSegmentBlock,
                        isBoundaryDragAdjustedSegment: isBoundaryDragAdjustedSegmentBlock,
                        onTouchSelectSegment: callbacks.onTouchSelectSubtitleSegment,
                        onSelectSegment: handleSelectSegment,
                        onAddSubtitleFromSilenceSegment: callbacks.onAddSubtitleFromSilenceSegment,
                        activeEditingSegmentID: context.editingSubtitleID,
                        keyboardNavigationController: context.keyboardNavigationController,
                        suppressesTextFocusAcquisition: context.suppressesInlineTextFocusAcquisition,
                        onDismissEditingTouch: callbacks.onDismissEditingTouch,
                        onBeginTextEditing: callbacks.onBeginSubtitleTextEditing,
                        onEditText: callbacks.onEditSubtitleText,
                        onTextFocusChanged: callbacks.onTimelineTextFocusChanged,
                        onKeyboardEscapePressed: callbacks.onKeyboardEscapePressed,
                        onKeyboardNavigationTouchBegan: callbacks.onKeyboardNavigationTouchBegan,
                        onKeyboardNavigationTouchEnded: callbacks.onKeyboardNavigationTouchEnded,
                        displayWidth: displayWidth,
                        contentWidth: layout.contentWidth,
                        contentStartX: contentStartX,
                        contentTopY: segmentCenterY - segmentBlockHeight / 2,
                        totalFrames: totalFrames,
                        drawsCanvasChrome: false,
                        isInteractionLocked: isInteractionLockedBlock,
                        showsPlayheadTail: showsPlayheadTailBlock,
                        playheadContentX: playheadContentXBlock,
                        playheadVisualState: playheadVisualStateBlock,
                        allowsBodyDrag: canMoveSegment,
                        allowsSurfacePan: false,
                        usesLiveMovePreview: false,
                        allowsLongPressMerge: canMoveSegment,
                        onBeginLongPressMerge: beginLongPressMerge,
                        onUpdateLongPressMerge: updateLongPressMerge,
                        onFinishLongPressMerge: finishLongPressMerge,
                        onCancelLongPressMerge: cancelLongPressMerge,
                        onBeginSegmentMove: beginBodySegmentMove,
                        onUpdateSegmentMove: updateBodySegmentMove,
                        onFinishSegmentMove: finishBodySegmentMove,
                        onAssignNextSpeaker: {
                            callbacks.onAssignNextSpeaker(segmentID)
                        }
                    )
                    .frame(
                        width: displayWidth,
                        height: segmentBlockHeight
                    )
                    .position(
                        x: blockLayout.block.segment.isGap
                            ? blockLayout.startX + blockLayout.width / 2
                            : blockLayout.visualX + blockLayout.visualWidth / 2,
                        y: segmentCenterY
                    )
                }
                ForEach(visibleBlockLayouts) { blockLayout in
                    SegmentTimelineChromeOverlayView(
                        segment: blockLayout.block.segment,
                        activeSubtitleID: chromeActiveSubtitleID,
                        selectedSubtitleID: context.selectedSubtitleID,
                        editingSubtitleID: chromeEditingSubtitleID,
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
                // Temporarily hide the yellow move preview box until the move-mode
                // preview contract is redesigned and re-enabled.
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
                    let allowsWholeSegmentMove = SubtitleBoundaryAdjustment.canEnterWholeSegmentMove(
                        from: displaySubtitles,
                        segmentID: block.segment.id,
                        fps: fps,
                        frameRanges: displayFrameRanges
                    )
                    let supportsDirectBoundaryEditing = SubtitleSegmentEditingPresentationPolicy.supportsDirectBoundaryEditing(
                        isGap: block.segment.isGap,
                        isEditing: preservesKeyboardOnTouch,
                        allowsEditingBoundaryControls: preservesKeyboardOnTouch
                    )
                    let isStartPlayheadSnap = AttachedBoundaryPlayheadSnapPolicy.shouldUsePlayheadSnap(
                        feedback: renderedSnapFeedback,
                        segmentID: block.segment.id,
                        edge: .start,
                        boundaryFrame: block.startFrame,
                        subtitles: displaySubtitles,
                        fps: fps,
                        frameRanges: displayFrameRanges
                    )
                    let isEndPlayheadSnap = AttachedBoundaryPlayheadSnapPolicy.shouldUsePlayheadSnap(
                        feedback: renderedSnapFeedback,
                        segmentID: block.segment.id,
                        edge: .end,
                        boundaryFrame: block.endFrame,
                        subtitles: displaySubtitles,
                        fps: fps,
                        frameRanges: displayFrameRanges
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
                    if supportsDirectBoundaryEditing && blockLayout.showsStartDiamond {
                        if showsDiamondHandlesAbove {
                            DiamondGuideLineView()
                                .frame(height: topDiamondGuideHeight)
                                .position(x: startSnapBoundaryX, y: topDiamondGuideCenterY)
                            DiamondHandleView(
                                segmentID: block.segment.id,
                                edge: .start,
                                isSelectedSegment: block.segment.id == context.selectedSubtitleID,
                                isMergePreviewActive: gestureManager.isMergePreviewActive(segmentID: block.segment.id, edge: .start),
                                originX: startSnapBoundaryX,
                                contentWidth: layout.contentWidth,
                                totalFrames: totalFrames,
                                preservesKeyboardOnTouch: preservesKeyboardOnTouch,
                                onTouchBegan: callbacks.onKeyboardNavigationTouchBegan,
                                onTouchEnded: callbacks.onKeyboardNavigationTouchEnded,
                                onBeginDrag: {
                                    gestureManager.beginBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: .pairedBoundary, subtitles: context.subtitles, videoState: context.videoState)
                                },
                                onDragChanged: { targetFrame in
                                    gestureManager.updateBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: .pairedBoundary, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: context.speechRanges, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                                },
                                onDragEnded: { targetFrame in
                                    gestureManager.finishBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: .pairedBoundary, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: context.speechRanges, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                                }
                             )
                            .position(x: startDiamondCenterX, y: segmentTopY)
                            .zIndex(block.segment.id == context.selectedSubtitleID ? 27 : 26)
                        }
                        if showsDiamondHandlesBelow {
                            DiamondGuideLineView()
                                .frame(height: bottomDiamondGuideHeight)
                                .position(x: startSnapBoundaryX, y: bottomDiamondGuideCenterY)
                            DiamondHandleView(
                                segmentID: block.segment.id,
                                edge: .start,
                                isSelectedSegment: block.segment.id == context.selectedSubtitleID,
                                isMergePreviewActive: gestureManager.isMergePreviewActive(segmentID: block.segment.id, edge: .start),
                                originX: startSnapBoundaryX,
                                contentWidth: layout.contentWidth,
                                totalFrames: totalFrames,
                                preservesKeyboardOnTouch: preservesKeyboardOnTouch,
                                onTouchBegan: callbacks.onKeyboardNavigationTouchBegan,
                                onTouchEnded: callbacks.onKeyboardNavigationTouchEnded,
                                onBeginDrag: {
                                    gestureManager.beginBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: .pairedBoundary, subtitles: context.subtitles, videoState: context.videoState)
                                },
                                onDragChanged: { targetFrame in
                                    gestureManager.updateBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: .pairedBoundary, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: context.speechRanges, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                                },
                                onDragEnded: { targetFrame in
                                    gestureManager.finishBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: .pairedBoundary, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: context.speechRanges, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                                }
                            )
                            .position(x: startDiamondCenterX, y: segmentBottomY)
                            .zIndex(block.segment.id == context.selectedSubtitleID ? 27 : 26)
                        }
                    }

                    if SubtitleSegmentEditingPresentationPolicy.showsBoundaryArrows(
                        arrowsVisible: showsSegmentBoundaryArrows,
                        isEditing: preservesKeyboardOnTouch,
                        isGap: block.segment.isGap,
                        allowsEditingBoundaryControls: preservesKeyboardOnTouch
                    ) || gestureManager.isSegmentMovingAsWhole(block.segment.id) {
                    SubtitleBoundaryArrowHandleView(
                        segmentID: block.segment.id,
                        edge: .start,
                        isMergePreviewActive: gestureManager.isMergePreviewActive(segmentID: block.segment.id, edge: .start),
                        isErrorSegment: context.overlappingSubtitleIDs.contains(block.segment.id),
                        isMovingMode: gestureManager.isSegmentMovingAsWhole(block.segment.id),
                        allowsMovingMode: allowsWholeSegmentMove,
                        originX: startSnapBoundaryX,
                        contentWidth: layout.contentWidth,
                        totalFrames: totalFrames,
                        touchTargetHeight: startArrowTouchLayout.touchTargetHeight,
                        visualOffsetY: startArrowTouchLayout.visualOffsetY,
                        preservesKeyboardOnTouch: preservesKeyboardOnTouch,
                        onTouchBegan: callbacks.onKeyboardNavigationTouchBegan,
                        onTouchEnded: callbacks.onKeyboardNavigationTouchEnded,
                        onBeginDrag: { behavior in
                            gestureManager.beginBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: behavior, subtitles: context.subtitles, videoState: context.videoState)
                        },
                        onSelectSegment: {
                            callbacks.onTouchSelectSubtitleSegment(block.segment.id)
                        },
                        onDragChanged: { targetFrame, behavior in
                            gestureManager.updateBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: behavior, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: context.speechRanges, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                        },
                        onDragEnded: { targetFrame, behavior in
                            gestureManager.finishBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: behavior, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: context.speechRanges, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                        }
                    )
                        .position(
                            x: startArrowCenterX,
                            y: startArrowTouchLayout.touchTargetCenterY
                        )
                        .zIndex(24)
                    }
                    if supportsDirectBoundaryEditing && blockLayout.showsEndDiamond {
                        if showsDiamondHandlesAbove {
                            DiamondGuideLineView()
                                .frame(height: topDiamondGuideHeight)
                                .position(x: endSnapBoundaryX, y: topDiamondGuideCenterY)
                            DiamondHandleView(
                                segmentID: block.segment.id,
                                edge: .end,
                                isSelectedSegment: block.segment.id == context.selectedSubtitleID,
                                isMergePreviewActive: gestureManager.isMergePreviewActive(segmentID: block.segment.id, edge: .end),
                                originX: endSnapBoundaryX,
                                contentWidth: layout.contentWidth,
                                totalFrames: totalFrames,
                                preservesKeyboardOnTouch: preservesKeyboardOnTouch,
                                onTouchBegan: callbacks.onKeyboardNavigationTouchBegan,
                                onTouchEnded: callbacks.onKeyboardNavigationTouchEnded,
                                onBeginDrag: {
                                    gestureManager.beginBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: .pairedBoundary, subtitles: context.subtitles, videoState: context.videoState)
                                },
                                onDragChanged: { targetFrame in
                                    gestureManager.updateBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: .pairedBoundary, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: context.speechRanges, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                                },
                                onDragEnded: { targetFrame in
                                    gestureManager.finishBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: .pairedBoundary, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: context.speechRanges, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                                }
                            )
                            .position(x: endDiamondCenterX, y: segmentTopY)
                            .zIndex(block.segment.id == context.selectedSubtitleID ? 27 : 26)
                        }
                        if showsDiamondHandlesBelow {
                            DiamondGuideLineView()
                                .frame(height: bottomDiamondGuideHeight)
                                .position(x: endSnapBoundaryX, y: bottomDiamondGuideCenterY)
                            DiamondHandleView(
                                segmentID: block.segment.id,
                                edge: .end,
                                isSelectedSegment: block.segment.id == context.selectedSubtitleID,
                                isMergePreviewActive: gestureManager.isMergePreviewActive(segmentID: block.segment.id, edge: .end),
                                originX: endSnapBoundaryX,
                                contentWidth: layout.contentWidth,
                                totalFrames: totalFrames,
                                preservesKeyboardOnTouch: preservesKeyboardOnTouch,
                                onTouchBegan: callbacks.onKeyboardNavigationTouchBegan,
                                onTouchEnded: callbacks.onKeyboardNavigationTouchEnded,
                                onBeginDrag: {
                                    gestureManager.beginBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: .pairedBoundary, subtitles: context.subtitles, videoState: context.videoState)
                                },
                                onDragChanged: { targetFrame in
                                    gestureManager.updateBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: .pairedBoundary, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: context.speechRanges, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                                },
                                onDragEnded: { targetFrame in
                                    gestureManager.finishBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: .pairedBoundary, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: context.speechRanges, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                                }
                            )
                            .position(x: endDiamondCenterX, y: segmentBottomY)
                            .zIndex(block.segment.id == context.selectedSubtitleID ? 27 : 26)
                        }
                    }
                    if SubtitleSegmentEditingPresentationPolicy.showsBoundaryArrows(
                        arrowsVisible: showsSegmentBoundaryArrows,
                        isEditing: preservesKeyboardOnTouch,
                        isGap: block.segment.isGap,
                        allowsEditingBoundaryControls: preservesKeyboardOnTouch
                    ) || gestureManager.isSegmentMovingAsWhole(block.segment.id) {
                    SubtitleBoundaryArrowHandleView(
                        segmentID: block.segment.id,
                        edge: .end,
                        isMergePreviewActive: gestureManager.isMergePreviewActive(segmentID: block.segment.id, edge: .end),
                        isErrorSegment: context.overlappingSubtitleIDs.contains(block.segment.id),
                        isMovingMode: gestureManager.isSegmentMovingAsWhole(block.segment.id),
                        allowsMovingMode: allowsWholeSegmentMove,
                        originX: endSnapBoundaryX,
                        contentWidth: layout.contentWidth,
                        totalFrames: totalFrames,
                        touchTargetHeight: endArrowTouchLayout.touchTargetHeight,
                        visualOffsetY: endArrowTouchLayout.visualOffsetY,
                        preservesKeyboardOnTouch: preservesKeyboardOnTouch,
                        onTouchBegan: callbacks.onKeyboardNavigationTouchBegan,
                        onTouchEnded: callbacks.onKeyboardNavigationTouchEnded,
                        onBeginDrag: { behavior in
                            gestureManager.beginBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: behavior, subtitles: context.subtitles, videoState: context.videoState)
                        },
                        onSelectSegment: {
                            callbacks.onTouchSelectSubtitleSegment(block.segment.id)
                        },
                        onDragChanged: { targetFrame, behavior in
                            gestureManager.updateBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: behavior, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: context.speechRanges, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                        },
                        onDragEnded: { targetFrame, behavior in
                            gestureManager.finishBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: behavior, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: context.speechRanges, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                        }
                    )
                        .position(
                            x: endArrowCenterX,
                            y: endArrowTouchLayout.touchTargetCenterY
                        )
                        .zIndex(24)
                    }
                }
            }
            .coordinateSpace(name: TimelineBoundaryDragCoordinateSpace.name)
            .transaction { transaction in
                transaction.disablesAnimations = true
                transaction.animation = nil
            }
            .onAppear {
                let callbacks = SubtitleFrameTrackGestureCallbacks(
                    onCancelSubtitleSelectionMove: callbacks.onCancelSubtitleSelectionMove,
                    onBeginSubtitleBoundaryDrag: callbacks.onBeginSubtitleBoundaryDrag,
                    onFinishSubtitleBoundaryDrag: callbacks.onFinishSubtitleBoundaryDrag,
                    onCancelSubtitleBoundaryDrag: callbacks.onCancelSubtitleBoundaryDrag,
                    onRequestSubtitleMergeProposal: callbacks.onRequestSubtitleMergeProposal,
                    onBeginSubtitleSelectionMove: callbacks.onBeginSubtitleSelectionMove,
                    onUpdateSubtitleSelectionMove: callbacks.onUpdateSubtitleSelectionMove,
                    onFinishSubtitleSelectionMove: callbacks.onFinishSubtitleSelectionMove,
                    onBeginSubtitleSegmentMove: callbacks.onBeginSubtitleSegmentMove,
                    onFinishSubtitleSegmentMove: callbacks.onFinishSubtitleSegmentMove,
                    onTouchSelectSubtitleSegment: callbacks.onTouchSelectSubtitleSegment,
                    onCancelSubtitleSelectionAction: callbacks.onCancelSubtitleSelectionAction,
                    onUserNavigationStarted: callbacks.onUserNavigationStarted
                )
                gestureManager.configureCallbacks(callbacks)
                gestureManager.configureDragPreviewClock()
                gestureManager.refreshSelectionResolutionContext(subtitles: context.subtitles, videoState: context.videoState, force: true)
            }
            .onChange(of: gestureManager.cachedSelectionResolutionRefreshToken) { _, _ in
                gestureManager.refreshSelectionResolutionContext(subtitles: context.subtitles, videoState: context.videoState)
            }
            .onChange(of: context.subtitles) { _, newSubtitles in
                gestureManager.refreshSelectionResolutionContext(subtitles: newSubtitles, videoState: context.videoState, force: true)
            }
            .onDisappear {
                gestureManager.stopDragPreviewClock()
            }
            .simultaneousGesture(segmentSweepSelectionGesture)
            .simultaneousGesture(cancelSegmentSelectionGesture)
            .onChange(of: renderedSnapFeedback) { _, newValue in
                let snapped = newValue?.candidateKind == "playhead"
                callbacks.onPlayheadSnapChanged(snapped)
            }
        }
    }

    private func resolvedLongPressSelectionIDs(
        forcedSelectionMoveState: SubtitleSegmentSelectionActionState?,
        forcedLongPressSelectionState: SubtitleSegmentSelectionActionState?
    ) -> Set<UUID> {
        var ids: Set<UUID> = []
        if let selection = gestureManager.activeSegmentLongPressSelectionAction,
           gestureManager.dragSegmentID(from: gestureManager.activeSegmentMoveDragKey) == selection.anchorSegmentID {
            ids.formUnion(selection.selectedSegmentIDs)
        }
        if let selection = context.subtitleSelectionActionState {
            ids.formUnion(selection.selectedSegmentIDs)
        }
        if let selection = context.subtitleSelectionMoveState {
            ids.formUnion(selection.selectedSegmentIDs)
        }
        if let selection = forcedSelectionMoveState {
            ids.formUnion(selection.selectedSegmentIDs)
        }
        if let selection = forcedLongPressSelectionState {
            ids.formUnion(selection.selectedSegmentIDs)
        }
        if let selection = gestureManager.activeSegmentDragSelectionAction {
            ids.formUnion(selection.selectedSegmentIDs)
        }
        return ids
    }
}

struct SubtitleSegmentMoveInsertionCursorView: View {
    let startX: CGFloat
    let endX: CGFloat
    let topY: CGFloat
    let bottomY: CGFloat

    var body: some View {
        let height = max(1, bottomY - topY)
        let leftX = min(startX, endX)
        let rightX = max(startX, endX)
        let width = max(2, rightX - leftX)

        ZStack {
            Rectangle()
                .fill(Color.yellow.opacity(0.28))
                .overlay(
                    Rectangle()
                        .stroke(Color.yellow.opacity(0.96), lineWidth: 2)
                )
                .frame(width: width, height: height)
        }
        .position(x: leftX + width / 2, y: topY + height / 2)
        .shadow(color: Color.yellow.opacity(0.42), radius: 5, x: 0, y: 0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

enum TimelineBoundaryDragCoordinateSpace {
    static let name = "subtitle-boundary-drag-content"
}
