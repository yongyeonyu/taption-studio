import SwiftUI

extension SubtitleFrameTrackGestureManager {
    func beginSegmentMove(
        segmentID: UUID,
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState
    ) {
        activeSegmentMoveDragKey = "\(segmentID.uuidString)-center"
        segmentMoveFrameSmoother.reset(anchorFrame: segmentStartAnchorFrame(segmentID: segmentID, subtitles: subtitles, videoState: videoState))
        segmentMoveOriginalSubtitles = subtitles
        segmentMovePreviewFrameRanges = SubtitleBoundaryAdjustment.frameRanges(from: subtitles, fps: videoState.normalizedFPS)
        segmentMovePauseLock.reset()
        dragPreviewClock.beginInteraction()
        callbacks?.onUserNavigationStarted()
        callbacks?.onBeginSubtitleSegmentMove(segmentID)
    }

    @discardableResult
    func updateSegmentMove(
        segmentID: UUID,
        targetStartFrame: Int,
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState,
        totalFrames: Int,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = 0
    ) -> Int {
        let smoothedTargetStartFrame = segmentMoveFrameSmoother.filteredFrame(targetStartFrame)
        let source = segmentMoveOriginalSubtitles ?? subtitles
        let requestedMovedFrameRanges = SubtitleBoundaryAdjustment.movedFrameRanges(
            from: source,
            segmentID: segmentID,
            targetStartFrame: smoothedTargetStartFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        let requestedSnapFeedback = SubtitleBoundarySnapFeedback.resolveSegmentMove(
            from: source,
            segmentID: segmentID,
            previewFrameRanges: requestedMovedFrameRanges,
            enableMagnetSnapping: enableMagnetSnapping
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
                totalFrames: totalFrames,
                enableMagnetSnapping: enableMagnetSnapping,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep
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
                previewFrameRanges: movedFrameRanges,
                enableMagnetSnapping: enableMagnetSnapping
            )
        )
        guard previewFrameRanges != segmentMovePreviewFrameRanges else {
            return movedFrameRanges[segmentID]?.startFrame ?? effectiveTargetStartFrame
        }
        dragPreviewClock.scheduleSegmentMoveFrameRanges(previewFrameRanges)
        return movedFrameRanges[segmentID]?.startFrame ?? effectiveTargetStartFrame
    }

    func finishSegmentMove(
        segmentID: UUID,
        targetStartFrame: Int,
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState,
        totalFrames: Int,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = 0
    ) {
        let smoothedTargetStartFrame = segmentMoveFrameSmoother.filteredFrame(targetStartFrame)
        let source = segmentMoveOriginalSubtitles ?? subtitles
        let requestedMovedFrameRanges = SubtitleBoundaryAdjustment.movedFrameRanges(
            from: source,
            segmentID: segmentID,
            targetStartFrame: smoothedTargetStartFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        let requestedSnapFeedback = SubtitleBoundarySnapFeedback.resolveSegmentMove(
            from: source,
            segmentID: segmentID,
            previewFrameRanges: requestedMovedFrameRanges,
            enableMagnetSnapping: enableMagnetSnapping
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
        callbacks?.onFinishSubtitleSegmentMove(segmentID, effectiveTargetStartFrame)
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

    func cancelSegmentMove() {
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

    func beginSelectionMove(
        _ selection: SubtitleSegmentSelectionActionState,
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState
    ) {
        activeSelectionMoveDragKey = "\(selection.anchorSegmentID.uuidString)-selection"
        selectionMoveFrameSmoother.reset(anchorFrame: selection.startFrame)
        selectionMoveOriginalSubtitles = subtitles
        segmentMovePauseLock.reset()
        dragPreviewClock.beginInteraction()
        callbacks?.onUserNavigationStarted()
        callbacks?.onBeginSubtitleSelectionMove(selection)
    }

    @discardableResult
    func updateSelectionMove(
        _ selection: SubtitleSegmentSelectionActionState,
        targetStartFrame: Int,
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState,
        totalFrames: Int,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = 0
    ) -> Int {
        let smoothedTargetStartFrame = selectionMoveFrameSmoother.filteredFrame(targetStartFrame)
        let source = selectionMoveOriginalSubtitles ?? subtitles
        let requestedMovedFrameRanges = SubtitleBoundaryAdjustment.movedSelectionFrameRanges(
            from: source,
            selection: selection,
            targetStartFrame: smoothedTargetStartFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        let requestedMinStartFrame = minimumStartFrame(in: requestedMovedFrameRanges)
        let requestedSnapFeedback = SubtitleBoundarySnapFeedback.resolveSelectionMove(
            from: source,
            selection: selection,
            previewFrameRanges: requestedMovedFrameRanges,
            enableMagnetSnapping: enableMagnetSnapping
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
                totalFrames: totalFrames,
                enableMagnetSnapping: enableMagnetSnapping,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep
            )
        }
        applyBoundarySnapFeedback(
            SubtitleBoundarySnapFeedback.resolveSelectionMove(
                from: source,
                selection: selection,
                previewFrameRanges: movedFrameRanges,
                enableMagnetSnapping: enableMagnetSnapping
            )
        )
        callbacks?.onUpdateSubtitleSelectionMove(selection, effectiveTargetStartFrame)
        let minStartFrame = minimumStartFrame(in: movedFrameRanges)
        return minStartFrame ?? effectiveTargetStartFrame
    }

    func finishSelectionMove(
        _ selection: SubtitleSegmentSelectionActionState,
        targetStartFrame: Int,
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState,
        totalFrames: Int,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = 0
    ) {
        let smoothedTargetStartFrame = selectionMoveFrameSmoother.filteredFrame(targetStartFrame)
        let source = selectionMoveOriginalSubtitles ?? subtitles
        let requestedMovedFrameRanges = SubtitleBoundaryAdjustment.movedSelectionFrameRanges(
            from: source,
            selection: selection,
            targetStartFrame: smoothedTargetStartFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        let requestedSnapFeedback = SubtitleBoundarySnapFeedback.resolveSelectionMove(
            from: source,
            selection: selection,
            previewFrameRanges: requestedMovedFrameRanges,
            enableMagnetSnapping: enableMagnetSnapping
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
        callbacks?.onFinishSubtitleSelectionMove(selection, effectiveTargetStartFrame)
        callbacks?.onCancelSubtitleSelectionMove()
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

    func segmentStartAnchorFrame(
        segmentID: UUID,
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState
    ) -> Int? {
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
        resolutionContext: SubtitleSegmentSelectionActionState.ResolutionContext,
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState,
        totalFrames: Int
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
            beginSelectionMove(selection, subtitles: subtitles, videoState: videoState)
        }
        _ = updateSelectionMove(selection, targetStartFrame: targetStartFrame, subtitles: subtitles, videoState: videoState, totalFrames: totalFrames)
        return selection
    }
}
