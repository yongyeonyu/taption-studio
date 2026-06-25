import SwiftUI
import Combine

nonisolated enum TimelineSegmentBodyIdentity {
    static func bodyID(for segmentID: UUID) -> String {
        "\(segmentID.uuidString)-body"
    }
}

struct SubtitleFrameTrackView: View {
    let context: TimelinePresentationContext
    let callbacks: TimelineInteractionCallbacks
    let trackHeight: CGFloat

    @Environment(\.editorInterfaceSettings) var editorInterfaceSettings
    
    @StateObject var gestureManager = SubtitleFrameTrackGestureManager()
    @State private var blockCache = SubtitleFrameTrackBlockCache()
    @State private var visibleLayoutCache = SubtitleFrameTrackVisibleLayoutCache()
    @State private var renderPacketSegmentPrimitiveCache = TimelineRenderPacketSegmentPrimitiveCache()
    @State private var isSweepGestureAllowed = true
    @State var editModeSegmentPanAnchor: SubtitleEditModeSegmentPan.Anchor?
    @State var editModeSegmentPanLastFrame: Int?
    @State private var inputOverlayPreview: TimelineInputOverlayPreview?
    @State private var inputOverlayLastPlayheadFrame: Int?
    @State private var inputOverlayPlayheadTouchOffsetX: CGFloat?
    @State private var inputOverlayBoundaryTouchOffsetX: CGFloat?
    @State private var inputOverlayBoundaryDragKey: String?
    @State private var inputOverlayBoundaryBehavior: SubtitleBoundaryDragBehavior?
    @State private var inputOverlayBoundaryLastFrame: Int?
    @State private var inputOverlayBoundaryPreservesKeyboard = false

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
        let displayFrameRanges = gestureManager.boundaryDragPreviewFrameRanges ?? forcedSelectionMovePreviewFrameRanges
        let blockCollection = blockCache.collection(
            for: displaySubtitles,
            renderFingerprint: context.subtitleRenderFingerprint,
            splitPreview: context.splitPreview,
            totalFrames: totalFrames,
            fps: fps,
            frameRanges: displayFrameRanges
        ) {
            timelineBlocks(
                for: displaySubtitles,
                totalFrames: totalFrames,
                fps: fps,
                frameRanges: nil
            )
        }
        let blocks = blockCollection.blocks
        let focusedCenterFrame = focusedCenterFrame(
            in: blockCollection.blocksByID,
            totalFrames: totalFrames
        )
        let attachedDiamondHandleKeys = SubtitleBoundaryAdjustment.stableAttachedBoundaryHandleKeys(
            from: displaySubtitles,
            fps: fps,
            previewFrameRanges: gestureManager.activeBoundaryDragKey == nil ? nil : displayFrameRanges
        )
        let preservesKeyboardOnTouch = context.isTimelineTextEditingOrPreservingKeyboard
        let suppressVisualEditingHighlight = context.isPlaying
            || context.isTimelineScrubSessionActive
            || context.playheadVisualState == .moving
        let visualEditingSubtitleID = suppressVisualEditingHighlight ? nil : context.editingSubtitleID

        let segmentBlockHeight = EditorTextScaleMetrics.timelineSegmentBlockHeight(for: editorInterfaceSettings)
        let segmentTopY = (trackHeight / 2) - (segmentBlockHeight / 2)

        TimelineViewportCanvas(
            videoState: context.videoState,
            totalFrames: totalFrames,
            zoomState: context.zoomState,
            viewportState: context.viewportState,
            followsPlaybackCentered: context.followsPlaybackCentered,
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
            onUserNavigationStarted: callbacks.onUserNavigationStarted,
            emitsPlaybackHitchDiagnostics: TimelineRenderPerformanceTuning.usesTimelinePlaybackHitchDiagnostics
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
            let activeDragPreviewFrameRanges = gestureManager.boundaryDragPreviewFrameRanges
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
            let pinnedVisibleLayoutIDs = pinnedSegmentIDs(
                extraPinnedSegmentIDs: renderedBoundaryDragAdjustedSegmentIDs
            )
            let visibleLayoutKey = SubtitleFrameTrackVisibleLayoutCache.Key(
                renderFingerprint: context.subtitleRenderFingerprint,
                splitPreview: context.splitPreview,
                totalFrames: totalFrames,
                fps: fps,
                blockCount: blocks.count,
                layout: layout,
                trackHeight: size.height,
                segmentBlockHeight: segmentBlockHeight,
                arrowWidth: arrowSize.width,
                diamondSize: diamondSize,
                frameRanges: displayFrameRanges,
                pinnedIDs: pinnedVisibleLayoutIDs,
                attachedDiamondHandleKeys: attachedDiamondHandleKeys
            )
            let visibleLayoutResult = visibleLayoutCache.result(for: visibleLayoutKey) {
                let visibleBlocks = visibleTimelineBlocks(
                    blocks,
                    blockLookup: blockCollection.blocksByID,
                    pinnedIDs: pinnedVisibleLayoutIDs,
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
                return SubtitleFrameTrackVisibleLayoutCache.Result(
                    visibleBlockLayouts: visibleBlockLayouts,
                    visibleRenderBlocks: visibleRenderBlocks
                )
            }
            let visibleBlockLayouts = visibleLayoutResult.visibleBlockLayouts
            let visibleRenderBlocks = visibleLayoutResult.visibleRenderBlocks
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
                    enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
                    insertionCursorFrame: gestureManager.segmentMoveInsertionCursorFrame
                )
                : SubtitleTrackSnapGuideFramePolicy.resolvedFrame(
                    isGapCandidateInSegmentMove: isGapCandidateInSegmentMove,
                    isSingleSegmentMoveActive: isBoundaryWholeMovePreview,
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
            let requestedRenderBackend = TimelineRenderPerformanceTuning.timelineRenderBackend
            let renderBackend = TimelineRenderSurfaceView.resolvedBackend(requestedRenderBackend)
            let usesSubtitleTrack2DRenderer = TimelineRenderPerformanceTuning.usesSubtitleTrack2DRenderer(
                for: renderBackend
            )
            let usesUIKitTimelineInputOverlay = TimelineRenderPerformanceTuning.effectiveSubtitleTrackUsesUIKitInputOverlay(
                for: renderBackend,
                requestedUsesUIKitInputOverlay: TimelineRenderPerformanceTuning.usesUIKitTimelineInputOverlay,
                usesMetalBoundaryHandleChrome: TimelineRenderPerformanceTuning.usesMetalBoundaryHandleChrome
            )
            let pinnedBoundaryControlIDs = gestureManager.pinnedSegmentIDs(
                activeSubtitleID: context.activeSubtitleID,
                selectedSubtitleID: context.selectedSubtitleID,
                editingSubtitleID: visualEditingSubtitleID,
                subtitleSelectionMoveState: context.subtitleSelectionMoveState
            )
            .union(renderedBoundaryDragAdjustedSegmentIDsForDisplay)
            .union(renderedLongPressSelectionIDs)
            .union(renderedMergePreviewCandidateSegmentIDs)
            let clampsBoundaryHandleChromeForCompressedRestore = TimelineBoundaryHandleLayoutIdentity.isCompressedRestoreLayout(
                visibleSegmentCount: visibleRealBlockLayouts.count,
                viewportWidth: layout.viewportWidth,
                contentWidth: layout.contentWidth
            )
            let effectivePinnedBoundaryControlIDs: Set<UUID> = {
                guard clampsBoundaryHandleChromeForCompressedRestore else {
                    return pinnedBoundaryControlIDs
                }
                var ids = pinnedBoundaryControlIDs
                if let restoredLastEditedSubtitleID = context.restoredLastEditedSubtitleID {
                    ids.insert(restoredLastEditedSubtitleID)
                }
                return ids
            }()
            let onDemandPrimitiveSegmentIDs = TimelineInputRouter.onDemandPrimitiveSegmentIDs(
                visibleSegmentIDs: visibleRealBlockLayouts.map { $0.block.segment.id },
                orderedSegments: displaySubtitles,
                pinnedSegmentIDs: effectivePinnedBoundaryControlIDs,
                overlappingSegmentIDs: renderedOverlapSegmentIDs,
                restoredLastEditedSubtitleID: context.restoredLastEditedSubtitleID
            )
            let renderBlockLayouts = visibleBlockLayouts
            let boundaryControlBlockLayouts = (TimelineRenderPerformanceTuning.usesOnDemandTimelineHandleMounting
                || clampsBoundaryHandleChromeForCompressedRestore)
                ? visibleRealBlockLayouts.filter { onDemandPrimitiveSegmentIDs.boundaryControlSegmentIDs.contains($0.block.segment.id) }
                : visibleRealBlockLayouts
            let chromeOverlayBlockLayouts: [VisibleBlockLayout] = {
                guard TimelineRenderPerformanceTuning.usesSwiftUISegmentChromeOverlay(for: renderBackend) else {
                    return []
                }
                let candidateLayouts = TimelineRenderPerformanceTuning.usesOnDemandTimelineChromeOverlays
                    ? renderBlockLayouts.filter { onDemandPrimitiveSegmentIDs.chromeOverlaySegmentIDs.contains($0.block.segment.id) }
                    : renderBlockLayouts
                guard renderBackend == .metal else {
                    return candidateLayouts
                }
                return candidateLayouts.filter {
                    !renderedBoundaryDragAdjustedSegmentIDsForDisplay.contains($0.block.segment.id)
                        && !renderedMergePreviewCandidateSegmentIDs.contains($0.block.segment.id)
                }
            }()
            let rendersBoundaryHandleChromeInMetal = renderBackend != .swiftui
                && TimelineRenderPerformanceTuning.usesMetalBoundaryHandleChrome
            let rendersSnapFeedbackGuideInMetal = renderBackend != .swiftui
                && !usesSubtitleTrack2DRenderer
            let usesSwiftUIBoundaryHandleHitTargets = TimelineRenderPerformanceTuning.usesSwiftUIBoundaryHandleHitTargets(
                for: renderBackend,
                usesUIKitInputOverlay: usesUIKitTimelineInputOverlay
            )
            let mountsSwiftUIBoundaryHandleViews = TimelineRenderPerformanceTuning.mountsSwiftUIBoundaryHandleViews(
                for: renderBackend,
                usesUIKitInputOverlay: usesUIKitTimelineInputOverlay
            )
            let boundaryHandlePrimitives: TimelineBoundaryHandleRenderPrimitives = {
                guard rendersBoundaryHandleChromeInMetal else {
                    return TimelineBoundaryHandleRenderPrimitives()
                }
                var primitives = TimelineBoundaryHandleRenderPrimitives()
                for blockLayout in boundaryControlBlockLayouts {
                    let block = blockLayout.block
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
                    if supportsDirectBoundaryEditing && blockLayout.showsStartDiamond {
                        let visualState = SubtitleBoundaryHandleVisualState.resolve(
                            kind: .diamond,
                            isSelected: block.segment.id == context.selectedSubtitleID,
                            isMergePreviewActive: gestureManager.isMergePreviewActive(segmentID: block.segment.id, edge: .start)
                        )
                        if showsDiamondHandlesAbove {
                            primitives.append(SubtitleBoundaryHandlePrimitiveFactory.diamondGuide(
                                x: startSnapBoundaryX,
                                minY: 0,
                                height: topDiamondGuideHeight
                            ))
                            primitives.append(SubtitleBoundaryHandlePrimitiveFactory.diamond(
                                center: CGPoint(x: startDiamondCenterX, y: segmentTopY),
                                visualState: visualState
                            ))
                        }
                        if showsDiamondHandlesBelow {
                            primitives.append(SubtitleBoundaryHandlePrimitiveFactory.diamondGuide(
                                x: startSnapBoundaryX,
                                minY: segmentBottomY,
                                height: bottomDiamondGuideHeight
                            ))
                            primitives.append(SubtitleBoundaryHandlePrimitiveFactory.diamond(
                                center: CGPoint(x: startDiamondCenterX, y: segmentBottomY),
                                visualState: visualState
                            ))
                        }
                    }

                    let showsBoundaryArrows = SubtitleSegmentEditingPresentationPolicy.showsBoundaryArrows(
                        arrowsVisible: showsSegmentBoundaryArrows,
                        isEditing: preservesKeyboardOnTouch,
                        isGap: block.segment.isGap,
                        allowsEditingBoundaryControls: preservesKeyboardOnTouch
                    ) || gestureManager.isSegmentMovingAsWhole(block.segment.id)
                    if showsBoundaryArrows {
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
                        let startArrowVisualState = SubtitleBoundaryHandleVisualState.resolve(
                            kind: .arrow,
                            isSelected: false,
                            isMergePreviewActive: gestureManager.isMergePreviewActive(segmentID: block.segment.id, edge: .start),
                            isErrorSegment: context.overlappingSubtitleIDs.contains(block.segment.id),
                            isMovingMode: gestureManager.isSegmentMovingAsWhole(block.segment.id)
                        )
                        primitives.append(SubtitleBoundaryHandlePrimitiveFactory.boundaryArrow(
                            edge: .start,
                            center: CGPoint(
                                x: startArrowCenterX,
                                y: startArrowTouchLayout.touchTargetCenterY + startArrowTouchLayout.visualOffsetY
                            ),
                            size: arrowSize,
                            visualState: startArrowVisualState
                        ))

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
                        let endArrowVisualState = SubtitleBoundaryHandleVisualState.resolve(
                            kind: .arrow,
                            isSelected: false,
                            isMergePreviewActive: gestureManager.isMergePreviewActive(segmentID: block.segment.id, edge: .end),
                            isErrorSegment: context.overlappingSubtitleIDs.contains(block.segment.id),
                            isMovingMode: gestureManager.isSegmentMovingAsWhole(block.segment.id)
                        )
                        primitives.append(SubtitleBoundaryHandlePrimitiveFactory.boundaryArrow(
                            edge: .end,
                            center: CGPoint(
                                x: endArrowCenterX,
                                y: endArrowTouchLayout.touchTargetCenterY + endArrowTouchLayout.visualOffsetY
                            ),
                            size: arrowSize,
                            visualState: endArrowVisualState
                        ))
                    }

                    if supportsDirectBoundaryEditing && blockLayout.showsEndDiamond {
                        let visualState = SubtitleBoundaryHandleVisualState.resolve(
                            kind: .diamond,
                            isSelected: block.segment.id == context.selectedSubtitleID,
                            isMergePreviewActive: gestureManager.isMergePreviewActive(segmentID: block.segment.id, edge: .end)
                        )
                        if showsDiamondHandlesAbove {
                            primitives.append(SubtitleBoundaryHandlePrimitiveFactory.diamondGuide(
                                x: endSnapBoundaryX,
                                minY: 0,
                                height: topDiamondGuideHeight
                            ))
                            primitives.append(SubtitleBoundaryHandlePrimitiveFactory.diamond(
                                center: CGPoint(x: endDiamondCenterX, y: segmentTopY),
                                visualState: visualState
                            ))
                        }
                        if showsDiamondHandlesBelow {
                            primitives.append(SubtitleBoundaryHandlePrimitiveFactory.diamondGuide(
                                x: endSnapBoundaryX,
                                minY: segmentBottomY,
                                height: bottomDiamondGuideHeight
                            ))
                            primitives.append(SubtitleBoundaryHandlePrimitiveFactory.diamond(
                                center: CGPoint(x: endDiamondCenterX, y: segmentBottomY),
                                visualState: visualState
                            ))
                        }
                    }
                }
                return primitives
            }()
            let boundaryInputTargets: [TimelineBoundaryHandleInputTarget] = {
                guard usesUIKitTimelineInputOverlay else {
                    return []
                }
                var targets: [TimelineBoundaryHandleInputTarget] = []
                for blockLayout in boundaryControlBlockLayouts {
                    let block = blockLayout.block
                    let segmentID = block.segment.id
                    let allowsWholeSegmentMove = SubtitleBoundaryAdjustment.canEnterWholeSegmentMove(
                        from: displaySubtitles,
                        segmentID: segmentID,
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
                        segmentID: segmentID,
                        edge: .start,
                        boundaryFrame: block.startFrame,
                        subtitles: displaySubtitles,
                        fps: fps,
                        frameRanges: displayFrameRanges
                    )
                    let isEndPlayheadSnap = AttachedBoundaryPlayheadSnapPolicy.shouldUsePlayheadSnap(
                        feedback: renderedSnapFeedback,
                        segmentID: segmentID,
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
                    if supportsDirectBoundaryEditing && blockLayout.showsStartDiamond {
                        if showsDiamondHandlesAbove {
                            targets.append(TimelineBoundaryHandleInputTargetFactory.diamond(
                                segmentID: segmentID,
                                edge: .start,
                                center: CGPoint(x: startDiamondCenterX, y: segmentTopY),
                                originX: startSnapBoundaryX
                            ))
                        }
                        if showsDiamondHandlesBelow {
                            targets.append(TimelineBoundaryHandleInputTargetFactory.diamond(
                                segmentID: segmentID,
                                edge: .start,
                                center: CGPoint(x: startDiamondCenterX, y: segmentBottomY),
                                originX: startSnapBoundaryX
                            ))
                        }
                    }

                    let showsBoundaryArrows = SubtitleSegmentEditingPresentationPolicy.showsBoundaryArrows(
                        arrowsVisible: showsSegmentBoundaryArrows,
                        isEditing: preservesKeyboardOnTouch,
                        isGap: block.segment.isGap,
                        allowsEditingBoundaryControls: preservesKeyboardOnTouch
                    ) || gestureManager.isSegmentMovingAsWhole(segmentID)
                    if showsBoundaryArrows {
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
                        targets.append(TimelineBoundaryHandleInputTargetFactory.arrow(
                            segmentID: segmentID,
                            edge: .start,
                            originX: startSnapBoundaryX,
                            centerX: startArrowCenterX,
                            touchTargetCenterY: startArrowTouchLayout.touchTargetCenterY,
                            touchTargetHeight: startArrowTouchLayout.touchTargetHeight,
                            preservesKeyboardOnTouch: preservesKeyboardOnTouch,
                            allowsMovingMode: allowsWholeSegmentMove
                        ))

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
                        targets.append(TimelineBoundaryHandleInputTargetFactory.arrow(
                            segmentID: segmentID,
                            edge: .end,
                            originX: endSnapBoundaryX,
                            centerX: endArrowCenterX,
                            touchTargetCenterY: endArrowTouchLayout.touchTargetCenterY,
                            touchTargetHeight: endArrowTouchLayout.touchTargetHeight,
                            preservesKeyboardOnTouch: preservesKeyboardOnTouch,
                            allowsMovingMode: allowsWholeSegmentMove
                        ))
                    }

                    if supportsDirectBoundaryEditing && blockLayout.showsEndDiamond {
                        if showsDiamondHandlesAbove {
                            targets.append(TimelineBoundaryHandleInputTargetFactory.diamond(
                                segmentID: segmentID,
                                edge: .end,
                                center: CGPoint(x: endDiamondCenterX, y: segmentTopY),
                                originX: endSnapBoundaryX
                            ))
                        }
                        if showsDiamondHandlesBelow {
                            targets.append(TimelineBoundaryHandleInputTargetFactory.diamond(
                                segmentID: segmentID,
                                edge: .end,
                                center: CGPoint(x: endDiamondCenterX, y: segmentBottomY),
                                originX: endSnapBoundaryX
                            ))
                        }
                    }
                }
                return targets
            }()
            let snapFeedbackGuidePrimitives: [TimelineRenderRectPrimitive] = {
                guard rendersSnapFeedbackGuideInMetal,
                      let snapFeedbackFrame = renderedSnapFeedbackFrame else {
                    return []
                }
                let role: TimelineRenderPrimitiveRole = gestureManager.segmentMoveInsertionCursorFrame == snapFeedbackFrame
                    ? .insertionCursor
                    : .snapFeedbackGuide
                return SubtitleBoundarySnapFeedbackPrimitiveFactory.guidePrimitives(
                    xPosition: layout.xPosition(frame: snapFeedbackFrame, totalFrames: totalFrames),
                    topY: segmentCenterY - segmentBlockHeight / 2,
                    bottomY: segmentCenterY + segmentBlockHeight / 2,
                    role: role
                )
            }()
            let inputOverlayPreviewPrimitives: [TimelineRenderRectPrimitive] = {
                guard usesUIKitTimelineInputOverlay else {
                    return []
                }
                return TimelineInputPreviewPrimitiveFactory.guidePrimitives(
                    preview: inputOverlayPreview,
                    topY: segmentCenterY - segmentBlockHeight / 2,
                    bottomY: segmentCenterY + segmentBlockHeight / 2
                )
            }()
            let renderPacket = TimelineRenderPacket.make(
                backend: renderBackend,
                interactionMode: preservesKeyboardOnTouch ? .subtitleEditing : .normal,
                layout: layout,
                surfaceHeight: size.height,
                playheadLineEndY: segmentTopY,
                playheadVisualState: context.playheadVisualState,
                isPlayheadSnapped: context.isPlayheadSnapped,
                whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled,
                rectPrimitives: boundaryHandlePrimitives.rects + snapFeedbackGuidePrimitives + inputOverlayPreviewPrimitives,
                polygonPrimitives: boundaryHandlePrimitives.polygons,
                boundaryInputTargets: boundaryInputTargets,
                totalFrames: totalFrames,
                currentFrame: context.videoState.currentFrame,
                fps: fps,
                renderBlocks: visibleRenderBlocks,
                activeSubtitleID: context.activeSubtitleID,
                selectedSubtitleID: context.selectedSubtitleID,
                editingSubtitleID: visualEditingSubtitleID,
                restoredLastEditedSubtitleID: context.restoredLastEditedSubtitleID,
                overlappingSubtitleIDs: renderedOverlapSegmentIDs,
                boundaryDragAdjustedSegmentIDs: renderedBoundaryDragAdjustedSegmentIDsForDisplay,
                longPressSelectedSegmentIDs: renderedLongPressSelectionIDs,
                mergePreviewCandidateSegmentIDs: renderedMergePreviewCandidateSegmentIDs,
                palette: editorInterfaceSettings.palette,
                displayHz: PlaybackRefreshClock.supportedDisplayFPS(),
                segmentPrimitiveCache: renderPacketSegmentPrimitiveCache
            )
            ZStack(alignment: .topLeading) {
                Rectangle().fill(Color.clear)
                TimelineRenderSurfaceView(packet: renderPacket)
                    .frame(width: layout.contentWidth, height: size.height)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                if TimelineRenderPerformanceTuning.usesTimelineRenderDiagnosticsLogging {
                    TimelineRenderDiagnosticsView(packet: renderPacket)
                        .frame(width: 0, height: 0)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                if usesUIKitTimelineInputOverlay {
                    TimelineInputOverlayView(
                        packet: renderPacket,
                        coordinateSpace: .content,
                        onPreviewChanged: { inputOverlayPreview = $0 },
                        onCapturedInput: { preview in
                            handleTimelineInputOverlayCapturedInput(
                                preview,
                                layout: layout,
                                totalFrames: totalFrames,
                                preservesKeyboardOnTouch: preservesKeyboardOnTouch
                            )
                        }
                    )
                        .frame(width: layout.contentWidth, height: size.height)
                        .zIndex(80)
                }
                if usesSubtitleTrack2DRenderer {
                    SubtitleSegmentTrackCanvasLayer(
                        renderBlocks: visibleRenderBlocks,
                        activeSubtitleID: context.activeSubtitleID,
                        selectedSubtitleID: context.selectedSubtitleID,
                        editingSubtitleID: visualEditingSubtitleID,
                        restoredLastEditedSubtitleID: context.restoredLastEditedSubtitleID,
                        overlappingSubtitleIDs: renderedOverlapSegmentIDs,
                        boundaryDragAdjustedSegmentIDs: renderedBoundaryDragAdjustedSegmentIDsForDisplay,
                        longPressSelectedSegmentIDs: renderedLongPressSelectionIDs,
                        mergePreviewCandidateSegmentIDs: renderedMergePreviewCandidateSegmentIDs
                    )
                    .frame(width: layout.contentWidth, height: size.height)
                }
                ForEach(renderBlockLayouts) { blockLayout in
                    let block = blockLayout.block
                    let segmentID = block.segment.id
                    let isSelectionMoveParticipant = context.subtitleSelectionMoveState?.selectedSegmentIDs.contains(block.segment.id) == true
                    let isLongPressSelectionMoveParticipant = gestureManager.activeSegmentLongPressSelectionAction?.selectedSegmentIDs.contains(
                        block.segment.id
                    ) == true
                    // Whole-segment move is owned by boundary-arrow hold; body drag remains reserved for edit-mode surface pan.
                    let isSubtitleEditModeActive = preservesKeyboardOnTouch
                    let allowsSurfacePan = isSubtitleEditModeActive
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

                    let isActiveBlock = segmentID == context.activeSubtitleID || segmentID == context.selectedSubtitleID
                    let isSelectedBlock = segmentID == context.selectedSubtitleID
                    let isTextEditingBlock = context.editingSubtitleID == segmentID
                    let hasUnsavedTextChangeBlock = context.unsavedSubtitleChanges.hasTextChange(for: segmentID)
                    let isLongPressSelectedBlock = renderedLongPressSelectionIDs.contains(segmentID)
                    let isOverlappingSegmentBlock = renderedOverlapSegmentIDs.contains(segmentID)
                    let isBoundaryDragAdjustedSegmentBlock = renderedBoundaryDragAdjustedSegmentIDsForDisplay.contains(segmentID)
                    let isInteractionLockedBlock = !subtitleTrackInteractionState.allowsSubtitleTrackGestures
                    let showsPlayheadTailBlock =
                        TimelineRenderPerformanceTuning.usesSwiftUISegmentPlayheadTailOverlay(for: renderBackend)
                    let playheadContentXBlock = layout.playheadContentX
                    let playheadVisualStateBlock = context.playheadVisualState

                    SegmentTimelineBlockView(
                        block: block,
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
                        focusedEditingSegmentID: context.focusedEditingSubtitleID,
                        keyboardNavigationController: context.keyboardNavigationController,
                        suppressesTextFocusAcquisition: context.suppressesInlineTextFocusAcquisition,
                        onDismissEditingTouch: callbacks.onDismissEditingTouch,
                        onBeginTextEditing: callbacks.onBeginSubtitleTextEditing,
                        onEditText: callbacks.onEditSubtitleText,
                        onTextFocusChanged: callbacks.onTimelineTextFocusChanged,
                        onKeyboardEscapePressed: callbacks.onKeyboardEscapePressed,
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
                        allowsSurfacePan: allowsSurfacePan,
                        onBeginSurfacePan: { location in
                            beginSubtitleEditModeSegmentPan(
                                at: location,
                                layout: layout,
                                totalFrames: totalFrames
                            )
                        },
                        onUpdateSurfacePan: { location, finished in
                            updateSubtitleEditModeSegmentPan(
                                at: location,
                                finished: finished,
                                layout: layout,
                                totalFrames: totalFrames
                            )
                        },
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
                    .id(TimelineSegmentBodyIdentity.bodyID(for: segmentID))
                }
                ForEach(chromeOverlayBlockLayouts) { blockLayout in
                    SegmentTimelineChromeOverlayView(
                        segment: blockLayout.block.segment,
                        activeSubtitleID: context.activeSubtitleID,
                        selectedSubtitleID: context.selectedSubtitleID,
                        editingSubtitleID: visualEditingSubtitleID,
                        restoredLastEditedSubtitleID: context.restoredLastEditedSubtitleID,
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
                if usesSubtitleTrack2DRenderer, let snapFeedbackFrame = renderedSnapFeedbackFrame {
                    SubtitleBoundarySnapFeedbackView(
                        xPosition: layout.xPosition(frame: snapFeedbackFrame, totalFrames: totalFrames),
                        topY: segmentCenterY - segmentBlockHeight / 2,
                        bottomY: segmentCenterY + segmentBlockHeight / 2
                    )
                    .zIndex(14)
                }
                if mountsSwiftUIBoundaryHandleViews {
                    ForEach(boundaryControlBlockLayouts) { blockLayout in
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
                        if showsDiamondHandlesAbove && !rendersBoundaryHandleChromeInMetal {
                            DiamondGuideLineView()
                                .frame(height: topDiamondGuideHeight)
                                .position(x: startSnapBoundaryX, y: topDiamondGuideCenterY)
                        }
                        if showsDiamondHandlesAbove {
                            DiamondHandleView(
                                segmentID: block.segment.id,
                                edge: .start,
                                isSelectedSegment: block.segment.id == context.selectedSubtitleID,
                                isMergePreviewActive: gestureManager.isMergePreviewActive(segmentID: block.segment.id, edge: .start),
                                originX: startSnapBoundaryX,
                                contentWidth: layout.contentWidth,
                                totalFrames: totalFrames,
                                preservesKeyboardOnTouch: preservesKeyboardOnTouch,
                                showsVisualChrome: !rendersBoundaryHandleChromeInMetal,
                                onTouchBegan: callbacks.onKeyboardNavigationTouchBegan,
                                onTouchEnded: callbacks.onKeyboardNavigationTouchEnded,
                                onBeginDrag: {
                                    gestureManager.beginBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: .pairedBoundary, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames)
                                },
                                onDragChanged: { targetFrame in
                                    gestureManager.updateBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: .pairedBoundary, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: context.speechRanges, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                                },
                                onDragEnded: { targetFrame in
                                    gestureManager.finishBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: .pairedBoundary, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: context.speechRanges, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                                }
                             )
                            .id("\(block.segment.id)-start-diamond-above")
                            .position(x: startDiamondCenterX, y: segmentTopY)
                            .zIndex(block.segment.id == context.selectedSubtitleID ? 27 : 26)
                            .allowsHitTesting(usesSwiftUIBoundaryHandleHitTargets)
                            .accessibilityHidden(!usesSwiftUIBoundaryHandleHitTargets)
                        }
                        if showsDiamondHandlesBelow && !rendersBoundaryHandleChromeInMetal {
                            DiamondGuideLineView()
                                .frame(height: bottomDiamondGuideHeight)
                                .position(x: startSnapBoundaryX, y: bottomDiamondGuideCenterY)
                        }
                        if showsDiamondHandlesBelow {
                            DiamondHandleView(
                                segmentID: block.segment.id,
                                edge: .start,
                                isSelectedSegment: block.segment.id == context.selectedSubtitleID,
                                isMergePreviewActive: gestureManager.isMergePreviewActive(segmentID: block.segment.id, edge: .start),
                                originX: startSnapBoundaryX,
                                contentWidth: layout.contentWidth,
                                totalFrames: totalFrames,
                                preservesKeyboardOnTouch: preservesKeyboardOnTouch,
                                showsVisualChrome: !rendersBoundaryHandleChromeInMetal,
                                onTouchBegan: callbacks.onKeyboardNavigationTouchBegan,
                                onTouchEnded: callbacks.onKeyboardNavigationTouchEnded,
                                onBeginDrag: {
                                    gestureManager.beginBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: .pairedBoundary, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames)
                                },
                                onDragChanged: { targetFrame in
                                    gestureManager.updateBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: .pairedBoundary, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: context.speechRanges, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                                },
                                onDragEnded: { targetFrame in
                                    gestureManager.finishBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: .pairedBoundary, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: context.speechRanges, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                                }
                            )
                            .id("\(block.segment.id)-start-diamond-below")
                            .position(x: startDiamondCenterX, y: segmentBottomY)
                            .zIndex(block.segment.id == context.selectedSubtitleID ? 27 : 26)
                            .allowsHitTesting(usesSwiftUIBoundaryHandleHitTargets)
                            .accessibilityHidden(!usesSwiftUIBoundaryHandleHitTargets)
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
                        showsVisualChrome: !rendersBoundaryHandleChromeInMetal,
                        onTouchBegan: callbacks.onKeyboardNavigationTouchBegan,
                        onTouchEnded: callbacks.onKeyboardNavigationTouchEnded,
                        onBeginDrag: { behavior in
                            gestureManager.beginBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: behavior, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames)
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
                        .id("\(block.segment.id)-start-arrow")
                        .position(
                            x: startArrowCenterX,
                            y: startArrowTouchLayout.touchTargetCenterY
                        )
                        .zIndex(24)
                        .allowsHitTesting(usesSwiftUIBoundaryHandleHitTargets)
                        .accessibilityHidden(!usesSwiftUIBoundaryHandleHitTargets)
                    }
                    if supportsDirectBoundaryEditing && blockLayout.showsEndDiamond {
                        if showsDiamondHandlesAbove && !rendersBoundaryHandleChromeInMetal {
                            DiamondGuideLineView()
                                .frame(height: topDiamondGuideHeight)
                                .position(x: endSnapBoundaryX, y: topDiamondGuideCenterY)
                        }
                        if showsDiamondHandlesAbove {
                            DiamondHandleView(
                                segmentID: block.segment.id,
                                edge: .end,
                                isSelectedSegment: block.segment.id == context.selectedSubtitleID,
                                isMergePreviewActive: gestureManager.isMergePreviewActive(segmentID: block.segment.id, edge: .end),
                                originX: endSnapBoundaryX,
                                contentWidth: layout.contentWidth,
                                totalFrames: totalFrames,
                                preservesKeyboardOnTouch: preservesKeyboardOnTouch,
                                showsVisualChrome: !rendersBoundaryHandleChromeInMetal,
                                onTouchBegan: callbacks.onKeyboardNavigationTouchBegan,
                                onTouchEnded: callbacks.onKeyboardNavigationTouchEnded,
                                onBeginDrag: {
                                    gestureManager.beginBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: .pairedBoundary, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames)
                                },
                                onDragChanged: { targetFrame in
                                    gestureManager.updateBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: .pairedBoundary, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: context.speechRanges, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                                },
                                onDragEnded: { targetFrame in
                                    gestureManager.finishBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: .pairedBoundary, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: context.speechRanges, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                                }
                            )
                            .id("\(block.segment.id)-end-diamond-above")
                            .position(x: endDiamondCenterX, y: segmentTopY)
                            .zIndex(block.segment.id == context.selectedSubtitleID ? 27 : 26)
                            .allowsHitTesting(usesSwiftUIBoundaryHandleHitTargets)
                            .accessibilityHidden(!usesSwiftUIBoundaryHandleHitTargets)
                        }
                        if showsDiamondHandlesBelow && !rendersBoundaryHandleChromeInMetal {
                            DiamondGuideLineView()
                                .frame(height: bottomDiamondGuideHeight)
                                .position(x: endSnapBoundaryX, y: bottomDiamondGuideCenterY)
                        }
                        if showsDiamondHandlesBelow {
                            DiamondHandleView(
                                segmentID: block.segment.id,
                                edge: .end,
                                isSelectedSegment: block.segment.id == context.selectedSubtitleID,
                                isMergePreviewActive: gestureManager.isMergePreviewActive(segmentID: block.segment.id, edge: .end),
                                originX: endSnapBoundaryX,
                                contentWidth: layout.contentWidth,
                                totalFrames: totalFrames,
                                preservesKeyboardOnTouch: preservesKeyboardOnTouch,
                                showsVisualChrome: !rendersBoundaryHandleChromeInMetal,
                                onTouchBegan: callbacks.onKeyboardNavigationTouchBegan,
                                onTouchEnded: callbacks.onKeyboardNavigationTouchEnded,
                                onBeginDrag: {
                                    gestureManager.beginBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: .pairedBoundary, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames)
                                },
                                onDragChanged: { targetFrame in
                                    gestureManager.updateBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: .pairedBoundary, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: context.speechRanges, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                                },
                                onDragEnded: { targetFrame in
                                    gestureManager.finishBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: .pairedBoundary, targetFrame: targetFrame, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames, speechRanges: context.speechRanges, enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping, magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep)
                                }
                            )
                            .id("\(block.segment.id)-end-diamond-below")
                            .position(x: endDiamondCenterX, y: segmentBottomY)
                            .zIndex(block.segment.id == context.selectedSubtitleID ? 27 : 26)
                            .allowsHitTesting(usesSwiftUIBoundaryHandleHitTargets)
                            .accessibilityHidden(!usesSwiftUIBoundaryHandleHitTargets)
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
                            showsVisualChrome: !rendersBoundaryHandleChromeInMetal,
                            onTouchBegan: callbacks.onKeyboardNavigationTouchBegan,
                            onTouchEnded: callbacks.onKeyboardNavigationTouchEnded,
                            onBeginDrag: { behavior in
                                gestureManager.beginBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: behavior, subtitles: context.subtitles, videoState: context.videoState, totalFrames: totalFrames)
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
                        .id("\(block.segment.id)-end-arrow")
                            .position(
                                x: endArrowCenterX,
                                y: endArrowTouchLayout.touchTargetCenterY
                            )
                            .zIndex(24)
                            .allowsHitTesting(usesSwiftUIBoundaryHandleHitTargets)
                            .accessibilityHidden(!usesSwiftUIBoundaryHandleHitTargets)
                        }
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

    private func handleTimelineInputOverlayCapturedInput(
        _ preview: TimelineInputOverlayPreview,
        layout: TimelineViewportLayout,
        totalFrames: Int,
        preservesKeyboardOnTouch: Bool
    ) {
        if let boundaryTarget = preview.boundaryInputTarget,
           let route = TimelineInputOverlayBoundaryRoutingPolicy.route(
                preview: preview,
                layout: layout,
                totalFrames: totalFrames,
                activeTouchOffsetX: inputOverlayBoundaryTouchOffsetX,
                hasActiveDragSession: inputOverlayBoundaryDragKey == inputOverlayBoundaryKey(
                    segmentID: boundaryTarget.segmentID,
                    edge: boundaryTarget.edge
                ),
                currentBehavior: inputOverlayBoundaryBehavior
           ) {
            handleTimelineInputOverlayBoundaryRoute(
                route,
                totalFrames: totalFrames,
                preservesKeyboardOnTouch: preservesKeyboardOnTouch
            )
            return
        }
        guard let route = TimelineInputOverlayPlayheadRoutingPolicy.route(
            preview: preview,
            layout: layout,
            totalFrames: totalFrames,
            activeTouchOffsetX: inputOverlayPlayheadTouchOffsetX
        ) else {
            return
        }
        if route.startsNavigation {
            callbacks.onUserNavigationStarted()
            callbacks.onTrackpadPlayheadMovementModeChanged(true)
            inputOverlayPlayheadTouchOffsetX = route.touchOffsetX
        }
        if route.updatesScrubFrame {
            if route.finished || inputOverlayLastPlayheadFrame != route.frame {
                callbacks.onTrackpadPlayheadScrubToFrame(route.frame, route.finished)
            }
            inputOverlayLastPlayheadFrame = route.finished ? nil : route.frame
        } else if route.finished {
            inputOverlayLastPlayheadFrame = nil
        }
        if route.finished {
            callbacks.onTrackpadPlayheadMovementModeChanged(false)
            inputOverlayPlayheadTouchOffsetX = nil
        }
    }

    private func handleTimelineInputOverlayBoundaryRoute(
        _ route: TimelineInputOverlayBoundaryRoute,
        totalFrames: Int,
        preservesKeyboardOnTouch: Bool
    ) {
        let key = inputOverlayBoundaryKey(segmentID: route.segmentID, edge: route.edge)
        if route.beginsTouchPreservation, preservesKeyboardOnTouch, !inputOverlayBoundaryPreservesKeyboard {
            inputOverlayBoundaryPreservesKeyboard = true
            callbacks.onKeyboardNavigationTouchBegan()
            callbacks.onBeginSubtitleBoundaryKeyboardPreservation(
                route.segmentID,
                route.edge,
                route.behavior
            )
        }

        if route.beginsDrag {
            gestureManager.beginBoundaryDrag(
                segmentID: route.segmentID,
                edge: route.edge,
                behavior: route.behavior,
                subtitles: context.subtitles,
                videoState: context.videoState,
                totalFrames: totalFrames
            )
            inputOverlayBoundaryDragKey = key
            inputOverlayBoundaryBehavior = route.behavior
            inputOverlayBoundaryLastFrame = nil
        }

        if route.updatesDrag,
           inputOverlayBoundaryLastFrame != route.frame || inputOverlayBoundaryBehavior != route.behavior {
            gestureManager.updateBoundaryDrag(
                segmentID: route.segmentID,
                edge: route.edge,
                behavior: route.behavior,
                targetFrame: route.frame,
                subtitles: context.subtitles,
                videoState: context.videoState,
                totalFrames: max(totalFrames, 1),
                speechRanges: context.speechRanges,
                enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
                magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
            )
            inputOverlayBoundaryDragKey = key
            inputOverlayBoundaryBehavior = route.behavior
            inputOverlayBoundaryLastFrame = route.frame
        }

        if route.finishesDrag {
            gestureManager.finishBoundaryDrag(
                segmentID: route.segmentID,
                edge: route.edge,
                behavior: route.behavior,
                targetFrame: route.frame,
                subtitles: context.subtitles,
                videoState: context.videoState,
                totalFrames: max(totalFrames, 1),
                speechRanges: context.speechRanges,
                enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
                magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
            )
        } else if route.endsTouchPreservation,
                  route.kind == .arrow,
                  inputOverlayBoundaryDragKey == nil {
            callbacks.onTouchSelectSubtitleSegment(route.segmentID)
        }

        if route.cancelsDrag {
            gestureManager.cancelBoundaryDrag()
        }

        inputOverlayBoundaryTouchOffsetX = route.touchOffsetX

        if route.endsTouchPreservation {
            resetInputOverlayBoundaryRouteState(endingKeyboardPreservation: true)
        }
    }

    private func resetInputOverlayBoundaryRouteState(endingKeyboardPreservation: Bool) {
        inputOverlayBoundaryTouchOffsetX = nil
        inputOverlayBoundaryDragKey = nil
        inputOverlayBoundaryBehavior = nil
        inputOverlayBoundaryLastFrame = nil
        if endingKeyboardPreservation, inputOverlayBoundaryPreservesKeyboard {
            inputOverlayBoundaryPreservesKeyboard = false
            callbacks.onKeyboardNavigationTouchEnded()
        }
    }

    private func inputOverlayBoundaryKey(segmentID: UUID, edge: SubtitleBoundaryEdge) -> String {
        "\(segmentID.uuidString)-\(edge.rawValue)"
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
