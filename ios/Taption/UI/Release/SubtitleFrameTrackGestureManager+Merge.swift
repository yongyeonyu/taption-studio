import SwiftUI

extension SubtitleFrameTrackGestureManager {
    func beginSegmentLongPressMerge(
        segmentID: UUID,
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState
    ) {
        guard let selectionRange = SubtitleBoundaryAdjustment.frameRanges(from: subtitles, fps: videoState.normalizedFPS)[segmentID] else {
            return
        }
        callbacks?.onCancelSubtitleSelectionMove()
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeSegmentLongPressSelectionAction = SubtitleSegmentSelectionActionState(
                anchorSegmentID: segmentID,
                selectedSegmentIDs: [segmentID],
                targetSegmentID: nil,
                direction: nil,
                startFrame: selectionRange.startFrame,
                endFrame: selectionRange.endFrame
            )
        }
        callbacks?.onUserNavigationStarted()
    }

    @discardableResult
    func updateSegmentLongPressMerge(
        segmentID: UUID,
        translationX: CGFloat,
        targetFrame: Int?,
        resolutionContext: SubtitleSegmentSelectionActionState.ResolutionContext,
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState,
        totalFrames: Int
    ) -> SubtitleSegmentSelectionActionState? {
        let _ = translationX
        guard activeSegmentLongPressSelectionAction?.anchorSegmentID == segmentID else { return nil }
        guard let selectionRange = resolutionContext.frameRanges[segmentID] else {
            return nil
        }
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: segmentID,
            selectedSegmentIDs: [segmentID],
            targetSegmentID: nil,
            direction: nil,
            startFrame: selectionRange.startFrame,
            endFrame: selectionRange.endFrame,
            id: activeSegmentLongPressSelectionAction?.id ?? UUID()
        )
        updateSegmentLongPressSelectionAction(selection)
        if activeSelectionMoveDragKey == nil {
            beginSelectionMove(selection, subtitles: subtitles, videoState: videoState)
        }
        if let targetStartFrame = targetFrame {
            _ = updateSelectionMove(selection, targetStartFrame: targetStartFrame, subtitles: subtitles, videoState: videoState, totalFrames: totalFrames)
        }
        return selection
    }

    func finishSegmentLongPressMerge(
        segmentID: UUID,
        translationX: CGFloat,
        targetFrame: Int?,
        resolutionContext: SubtitleSegmentSelectionActionState.ResolutionContext,
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState,
        totalFrames: Int
    ) {
        let _ = translationX
        let selection = updateSegmentLongPressMerge(
            segmentID: segmentID,
            translationX: translationX,
            targetFrame: targetFrame,
            resolutionContext: resolutionContext,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: totalFrames
        )
        guard let selection else {
            callbacks?.onCancelSubtitleSelectionMove()
            clearSegmentLongPressMerge()
            return
        }
        guard activeSelectionMoveDragKey == selectionDragKey(for: selection) else {
            callbacks?.onCancelSubtitleSelectionMove()
            clearSegmentLongPressMerge()
            return
        }
        let finalTargetStart = targetFrame ?? selection.startFrame
        finishSelectionMove(selection, targetStartFrame: finalTargetStart, subtitles: subtitles, videoState: videoState, totalFrames: totalFrames)
        clearSegmentLongPressMerge()
    }

    func cancelSegmentLongPressMerge(segmentID: UUID) {
        guard activeSegmentLongPressSelectionAction?.anchorSegmentID == segmentID else { return }
        if let selection = activeSegmentLongPressSelectionAction, activeSelectionMoveDragKey == selectionDragKey(for: selection) {
            callbacks?.onCancelSubtitleSelectionMove()
        }
        clearSegmentLongPressMerge()
    }

    func selectionDragKey(for selection: SubtitleSegmentSelectionActionState) -> String {
        "\(selection.anchorSegmentID.uuidString)-selection"
    }

    func updateSegmentLongPressSelectionAction(_ selection: SubtitleSegmentSelectionActionState?) {
        guard selection != activeSegmentLongPressSelectionAction else { return }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeSegmentLongPressSelectionAction = selection
        }
    }

    func clearSegmentLongPressMerge() {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeSegmentLongPressSelectionAction = nil
        }
    }

    func forcedSegmentSelectionAction(
        in visibleRealBlocks: [SegmentTimelineBlock],
        fps: Double,
        subtitles: [SubtitleSegment]
    ) -> SubtitleSegmentSelectionActionState? {
        guard let anchor = visibleRealBlocks.first?.segment,
              let target = visibleRealBlocks.dropFirst().first?.segment else {
            return nil
        }
        let targetFrame = FrameClockSync.segmentFrameRange(for: target, fps: fps).lowerBound
        return SubtitleSegmentSelectionActionState.resolve(
            from: subtitles,
            anchorSegmentID: anchor.id,
            translationX: SubtitleSegmentLongPressMergeGesturePolicy.minimumHorizontalTranslation + 8,
            targetFrame: targetFrame,
            fps: fps
        )
    }

    func isMergePreviewActive(segmentID: UUID, edge: SubtitleBoundaryEdge) -> Bool {
        guard let preview = activeBoundaryMergePreview,
              preview.draggedSegmentID == segmentID else {
            return false
        }
        switch (preview.target, edge) {
        case (.previous, .start), (.next, .end):
            return true
        default:
            return false
        }
    }

    func updateBoundaryMergePreview(_ preview: SubtitleSegmentMergeProposal?) {
        guard preview != activeBoundaryMergePreview else { return }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeBoundaryMergePreview = preview
        }
    }
}
