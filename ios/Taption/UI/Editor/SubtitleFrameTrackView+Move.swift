import SwiftUI

extension SubtitleFrameTrackView {
    func beginSegmentMove(segmentID: UUID) {
        activeSegmentMoveDragKey = "\(segmentID.uuidString)-center"
        segmentMoveFrameSmoother.reset(anchorFrame: segmentStartAnchorFrame(segmentID: segmentID))
        segmentMoveOriginalSubtitles = subtitles
        segmentMovePreviewFrameRanges = SubtitleBoundaryAdjustment.frameRanges(from: subtitles, fps: videoState.normalizedFPS)
        segmentMovePauseLock.reset()
        dragPreviewClock.beginInteraction()
        onUserNavigationStarted()
        onBeginSubtitleSegmentMove(segmentID)
    }

    @discardableResult
    func updateSegmentMove(segmentID: UUID, targetStartFrame: Int) -> Int {
        let smoothedTargetStartFrame = segmentMoveFrameSmoother.filteredFrame(targetStartFrame)
        let source = segmentMoveOriginalSubtitles ?? subtitles
        let requestedMovedFrameRanges = SubtitleBoundaryAdjustment.movedFrameRanges(
            from: source,
            segmentID: segmentID,
            targetStartFrame: smoothedTargetStartFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames
        )
        let requestedSnapFeedback = SubtitleBoundarySnapFeedback.resolveSegmentMove(
            from: source,
            segmentID: segmentID,
            previewFrameRanges: requestedMovedFrameRanges
        )
        let effectiveTargetStartFrame = segmentMovePauseLock.resolvedFrame(
            requestedFrame: smoothedTargetStartFrame,
            pauseSignature: segmentMovePauseSignature(
                segmentID: segmentID,
                snapFeedback: requestedSnapFeedback
            ),
            snappedFrame: requestedMovedFrameRanges[segmentID]?.startFrame,
            pauseDuration: BoundaryHandleInteractionTuning.mergeProposalPauseDuration,
            snapDistance: BoundaryHandleInteractionTuning.mergeProposalPauseSnapDistance
        )
        let movedFrameRanges: [UUID: SubtitleBoundaryFrameRange]
        if effectiveTargetStartFrame == smoothedTargetStartFrame {
            movedFrameRanges = requestedMovedFrameRanges
        } else {
            movedFrameRanges = SubtitleBoundaryAdjustment.movedFrameRanges(
                from: source,
                segmentID: segmentID,
                targetStartFrame: effectiveTargetStartFrame,
                fps: videoState.normalizedFPS,
                totalFrames: totalFrames
            )
        }
        var previewFrameRanges = movedFrameRanges
        let originalRange = (segmentMovePreviewFrameRanges ?? SubtitleBoundaryAdjustment.frameRanges(from: source, fps: videoState.normalizedFPS))[segmentID]
        if let originalRange {
            previewFrameRanges[segmentID] = originalRange
        }
        applyBoundarySnapFeedback(
            SubtitleBoundarySnapFeedback.resolveSegmentMove(
                from: source,
                segmentID: segmentID,
                previewFrameRanges: movedFrameRanges
            )
        )
        guard previewFrameRanges != segmentMovePreviewFrameRanges else {
            return movedFrameRanges[segmentID]?.startFrame ?? effectiveTargetStartFrame
        }
        dragPreviewClock.scheduleSegmentMoveFrameRanges(previewFrameRanges)
        return movedFrameRanges[segmentID]?.startFrame ?? effectiveTargetStartFrame
    }

    func finishSegmentMove(segmentID: UUID, targetStartFrame: Int) {
        let smoothedTargetStartFrame = segmentMoveFrameSmoother.filteredFrame(targetStartFrame)
        let source = segmentMoveOriginalSubtitles ?? subtitles
        let requestedMovedFrameRanges = SubtitleBoundaryAdjustment.movedFrameRanges(
            from: source,
            segmentID: segmentID,
            targetStartFrame: smoothedTargetStartFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames
        )
        let requestedSnapFeedback = SubtitleBoundarySnapFeedback.resolveSegmentMove(
            from: source,
            segmentID: segmentID,
            previewFrameRanges: requestedMovedFrameRanges
        )
        let effectiveTargetStartFrame = segmentMovePauseLock.resolvedFrame(
            requestedFrame: smoothedTargetStartFrame,
            pauseSignature: segmentMovePauseSignature(
                segmentID: segmentID,
                snapFeedback: requestedSnapFeedback
            ),
            snappedFrame: requestedMovedFrameRanges[segmentID]?.startFrame,
            pauseDuration: BoundaryHandleInteractionTuning.mergeProposalPauseDuration,
            snapDistance: BoundaryHandleInteractionTuning.mergeProposalPauseSnapDistance
        )
        onFinishSubtitleSegmentMove(segmentID, effectiveTargetStartFrame)
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeSegmentMoveDragKey = nil
            activeBoundarySnapFeedback = nil
            segmentMoveOriginalSubtitles = nil
            segmentMovePreviewFrameRanges = nil
        }
        dragPreviewClock.clearSegmentMoveFrameRanges()
        dragPreviewClock.endInteraction()
        segmentMoveFrameSmoother.reset()
        segmentMovePauseLock.reset()
    }

    func beginSelectionMove(_ selection: SubtitleSegmentSelectionActionState) {
        activeSelectionMoveDragKey = "\(selection.anchorSegmentID.uuidString)-selection"
        selectionMoveFrameSmoother.reset(anchorFrame: selection.startFrame)
        selectionMoveOriginalSubtitles = subtitles
        segmentMovePauseLock.reset()
        dragPreviewClock.beginInteraction()
        onUserNavigationStarted()
        onBeginSubtitleSelectionMove(selection)
    }

    @discardableResult
    func updateSelectionMove(_ selection: SubtitleSegmentSelectionActionState, targetStartFrame: Int) -> Int {
        let smoothedTargetStartFrame = selectionMoveFrameSmoother.filteredFrame(targetStartFrame)
        let source = selectionMoveOriginalSubtitles ?? subtitles
        let requestedMovedFrameRanges = SubtitleBoundaryAdjustment.movedSelectionFrameRanges(
            from: source,
            selection: selection,
            targetStartFrame: smoothedTargetStartFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames
        )
        let requestedMinStartFrame = minimumStartFrame(in: requestedMovedFrameRanges)
        let requestedSnapFeedback = SubtitleBoundarySnapFeedback.resolveSelectionMove(
            from: source,
            selection: selection,
            previewFrameRanges: requestedMovedFrameRanges
        )
        let effectiveTargetStartFrame = segmentMovePauseLock.resolvedFrame(
            requestedFrame: smoothedTargetStartFrame,
            pauseSignature: selectionMovePauseSignature(
                selection: selection,
                snapFeedback: requestedSnapFeedback
            ),
            snappedFrame: requestedMinStartFrame,
            pauseDuration: BoundaryHandleInteractionTuning.mergeProposalPauseDuration,
            snapDistance: BoundaryHandleInteractionTuning.mergeProposalPauseSnapDistance
        )
        let movedFrameRanges: [UUID: SubtitleBoundaryFrameRange]
        if effectiveTargetStartFrame == smoothedTargetStartFrame {
            movedFrameRanges = requestedMovedFrameRanges
        } else {
            movedFrameRanges = SubtitleBoundaryAdjustment.movedSelectionFrameRanges(
                from: source,
                selection: selection,
                targetStartFrame: effectiveTargetStartFrame,
                fps: videoState.normalizedFPS,
                totalFrames: totalFrames
            )
        }
        applyBoundarySnapFeedback(
            SubtitleBoundarySnapFeedback.resolveSelectionMove(
                from: source,
                selection: selection,
                previewFrameRanges: movedFrameRanges
            )
        )
        onUpdateSubtitleSelectionMove(selection, effectiveTargetStartFrame)
        let minStartFrame = minimumStartFrame(in: movedFrameRanges)
        return minStartFrame ?? effectiveTargetStartFrame
    }

    func finishSelectionMove(_ selection: SubtitleSegmentSelectionActionState, targetStartFrame: Int) {
        let smoothedTargetStartFrame = selectionMoveFrameSmoother.filteredFrame(targetStartFrame)
        let source = selectionMoveOriginalSubtitles ?? subtitles
        let requestedMovedFrameRanges = SubtitleBoundaryAdjustment.movedSelectionFrameRanges(
            from: source,
            selection: selection,
            targetStartFrame: smoothedTargetStartFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames
        )
        let requestedSnapFeedback = SubtitleBoundarySnapFeedback.resolveSelectionMove(
            from: source,
            selection: selection,
            previewFrameRanges: requestedMovedFrameRanges
        )
        let effectiveTargetStartFrame = segmentMovePauseLock.resolvedFrame(
            requestedFrame: smoothedTargetStartFrame,
            pauseSignature: selectionMovePauseSignature(
                selection: selection,
                snapFeedback: requestedSnapFeedback
            ),
            snappedFrame: minimumStartFrame(in: requestedMovedFrameRanges),
            pauseDuration: BoundaryHandleInteractionTuning.mergeProposalPauseDuration,
            snapDistance: BoundaryHandleInteractionTuning.mergeProposalPauseSnapDistance
        )
        onFinishSubtitleSelectionMove(selection, effectiveTargetStartFrame)
        onCancelSubtitleSelectionMove()
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeSelectionMoveDragKey = nil
            activeBoundarySnapFeedback = nil
            selectionMoveOriginalSubtitles = nil
        }
        dragPreviewClock.endInteraction()
        selectionMoveFrameSmoother.reset()
        segmentMovePauseLock.reset()
    }

    func applySegmentMovePreviewFrameRanges(_ ranges: [UUID: SubtitleBoundaryFrameRange]) {
        guard ranges != segmentMovePreviewFrameRanges else { return }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            segmentMovePreviewFrameRanges = ranges
        }
    }

    func segmentStartAnchorFrame(segmentID: UUID) -> Int? {
        guard let segment = subtitles.first(where: { $0.id == segmentID }) else {
            return nil
        }
        return FrameClockSync.segmentFrameRange(for: segment, fps: videoState.normalizedFPS).lowerBound
    }

    func minimumStartFrame(
        in ranges: [UUID: SubtitleBoundaryFrameRange]
    ) -> Int? {
        let minStartFrame = ranges.values.map(\.startFrame).min()
        return minStartFrame
    }

    func segmentMovePauseSignature(
        segmentID: UUID,
        snapFeedback: SubtitleBoundarySnapFeedback?
    ) -> String? {
        guard let snapFeedback,
              snapFeedback.segmentID == segmentID,
              snapFeedback.candidateKind != "timeline" else {
            return nil
        }
        return "segment-move|\(segmentID.uuidString)|\(snapFeedback.edge.rawValue)|\(snapFeedback.snapFrame)"
    }

    func selectionMovePauseSignature(
        selection: SubtitleSegmentSelectionActionState,
        snapFeedback: SubtitleBoundarySnapFeedback?
    ) -> String? {
        guard let snapFeedback,
              snapFeedback.candidateKind != "timeline" else {
            return nil
        }
        let selectedIDs = selection.selectedSegmentIDs
            .map(\.uuidString)
            .sorted()
            .joined(separator: ",")
        return "selection-move|\(selection.anchorSegmentID.uuidString)|\(selectedIDs)|\(snapFeedback.edge.rawValue)|\(snapFeedback.snapFrame)"
    }

    func revealMovingSegment(
        segmentID: UUID,
        targetStartFrame: Int,
        resolutionContext: SubtitleSegmentSelectionActionState.ResolutionContext
    ) -> SubtitleSegmentSelectionActionState? {
        guard let segmentRange = resolutionContext.frameRanges[segmentID] else {
            return nil
        }
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: segmentID,
            selectedSegmentIDs: [segmentID],
            targetSegmentID: nil,
            direction: nil,
            startFrame: segmentRange.startFrame,
            endFrame: segmentRange.endFrame
        )
        updateSegmentLongPressSelectionAction(selection)
        if activeSelectionMoveDragKey == nil {
            beginSelectionMove(selection)
        }
        _ = updateSelectionMove(selection, targetStartFrame: targetStartFrame)
        return selection
    }
}
