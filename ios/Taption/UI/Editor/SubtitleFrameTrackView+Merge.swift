import SwiftUI

extension SubtitleFrameTrackView {
    func beginSegmentLongPressMerge(segmentID: UUID) {
        guard let selectionRange = SubtitleBoundaryAdjustment.frameRanges(from: subtitles, fps: videoState.normalizedFPS)[segmentID] else {
            return
        }
        onCancelSubtitleSelectionMove()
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
        onUserNavigationStarted()
    }

    @discardableResult
    func updateSegmentLongPressMerge(
        segmentID: UUID,
        translationX: CGFloat,
        targetFrame: Int?,
        resolutionContext: SubtitleSegmentSelectionActionState.ResolutionContext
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
            beginSelectionMove(selection)
        }
        if let targetStartFrame = targetFrame {
            _ = updateSelectionMove(selection, targetStartFrame: targetStartFrame)
        }
        return selection
    }

    func finishSegmentLongPressMerge(
        segmentID: UUID,
        translationX: CGFloat,
        targetFrame: Int?,
        resolutionContext: SubtitleSegmentSelectionActionState.ResolutionContext
    ) {
        let _ = translationX
        let selection = updateSegmentLongPressMerge(
            segmentID: segmentID,
            translationX: translationX,
            targetFrame: targetFrame,
            resolutionContext: resolutionContext
        )
        guard let selection else {
            onCancelSubtitleSelectionMove()
            clearSegmentLongPressMerge()
            return
        }
        guard activeSelectionMoveDragKey == selectionDragKey(for: selection) else {
            onCancelSubtitleSelectionMove()
            clearSegmentLongPressMerge()
            return
        }
        let finalTargetStart = targetFrame ?? selection.startFrame
        finishSelectionMove(selection, targetStartFrame: finalTargetStart)
        clearSegmentLongPressMerge()
    }

    func cancelSegmentLongPressMerge(segmentID: UUID) {
        guard activeSegmentLongPressSelectionAction?.anchorSegmentID == segmentID else { return }
        if let selection = activeSegmentLongPressSelectionAction, activeSelectionMoveDragKey == selectionDragKey(for: selection) {
            onCancelSubtitleSelectionMove()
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
        fps: Double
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
