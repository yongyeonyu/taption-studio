import SwiftUI

extension SubtitleFrameTrackGestureManager {
    func beginSegmentMove(
        segmentID: UUID,
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState
    ) {
        let anchorFrame = segmentStartAnchorFrame(segmentID: segmentID, subtitles: subtitles, videoState: videoState)
        activeSegmentMoveDragKey = "\(segmentID.uuidString)-center"
        segmentMoveFrameSmoother.reset(anchorFrame: anchorFrame)
        segmentMoveOriginalSubtitles = subtitles
        applySegmentMoveInsertionCursorFrame(anchorFrame)
        segmentMoveSuppressesGapCandidateAttachment = false
        let fallbackFrame = anchorFrame ?? 0
        applySegmentMoveInsertionCursorRange(segmentMoveInsertionCursorRange(
            segmentID: segmentID,
            source: subtitles,
            targetStartFrame: fallbackFrame,
            totalFrames: videoState.totalFrames,
            targetCursorFrame: fallbackFrame,
            videoState: videoState
        ))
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
        let originalStartFrame = source.first(where: { $0.id == segmentID }).map {
            FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).lowerBound
        }
        let moveDirection: (Int) -> SubtitleSegmentDragPreviewPolicy.MoveCursorDirection = { candidateStartFrame in
            guard let originalStartFrame else { return .none }
            if candidateStartFrame < originalStartFrame {
                return .left
            }
            if candidateStartFrame > originalStartFrame {
                return .right
            }
            return .none
        }
        let sourceRows = SubtitleTimelineRows.renumber(source)
        let sourceFrameRanges = SubtitleBoundaryAdjustment.frameRangesByID(
            from: sourceRows,
            fps: videoState.normalizedFPS
        )
        let requestedSuppressGapCandidateAttachment = SubtitleBoundaryAdjustment.shouldSuppressGapCandidateSnap(
            from: sourceRows,
            ranges: sourceFrameRanges,
            segmentID: segmentID,
            targetStartFrame: smoothedTargetStartFrame
        )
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
            direction: moveDirection(smoothedTargetStartFrame),
            enableMagnetSnapping: enableMagnetSnapping,
            suppressGapCandidateAttachment: requestedSuppressGapCandidateAttachment
        )
        let shouldUseSegmentMovePauseLock = enableMagnetSnapping && requestedMovedFrameRanges.count == 1
        if !shouldUseSegmentMovePauseLock {
            segmentMovePauseLock.reset()
        }
        let effectiveTargetStartFrame = shouldUseSegmentMovePauseLock
            ? segmentMovePauseLock.resolvedFrame(
                requestedFrame: smoothedTargetStartFrame,
                pauseSignature: segmentMovePauseSignature(
                    segmentID: segmentID,
                    snapFeedback: requestedSnapFeedback
                ),
                snappedFrame: requestedMovedFrameRanges[segmentID]?.startFrame,
                pauseDuration: BoundaryHandleInteractionTuning.mergeProposalPauseDuration,
                snapDistance: BoundaryHandleInteractionTuning.mergeProposalPauseSnapDistance
            )
            : smoothedTargetStartFrame
        let effectiveSuppressGapCandidateAttachment = SubtitleBoundaryAdjustment.shouldSuppressGapCandidateSnap(
            from: sourceRows,
            ranges: sourceFrameRanges,
            segmentID: segmentID,
            targetStartFrame: effectiveTargetStartFrame
        )
        segmentMoveSuppressesGapCandidateAttachment = effectiveSuppressGapCandidateAttachment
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
        let resolvedSnapFeedback = SubtitleBoundarySnapFeedback.resolveSegmentMove(
            from: source,
            segmentID: segmentID,
            previewFrameRanges: movedFrameRanges,
            direction: moveDirection(effectiveTargetStartFrame),
            enableMagnetSnapping: enableMagnetSnapping,
            suppressGapCandidateAttachment: effectiveSuppressGapCandidateAttachment
        )
        let insertionCursorFrame = segmentMoveCursorFrame(
            segmentID: segmentID,
            source: source,
            targetStartFrame: effectiveTargetStartFrame,
            videoState: videoState,
            totalFrames: totalFrames,
            enableMagnetSnapping: enableMagnetSnapping
        )
        let fallbackDurationFrames = source.first(where: { $0.id == segmentID }).map { segment in
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: videoState.normalizedFPS)
            return max(1, range.upperBound - range.lowerBound)
        } ?? 1
        let insertionCursorRange = segmentMoveInsertionCursorRange(
            segmentID: segmentID,
            source: source,
            targetStartFrame: effectiveTargetStartFrame,
            totalFrames: totalFrames,
            targetCursorFrame: insertionCursorFrame,
            videoState: videoState
        ) ?? SubtitleBoundaryFrameRange(
            startFrame: effectiveTargetStartFrame,
            endFrame: effectiveTargetStartFrame + fallbackDurationFrames
        )
        applyBoundaryPreviewFrameRanges(movedFrameRanges)
        dragPreviewClock.scheduleBoundaryFrameRanges(movedFrameRanges)
        // The red dashed cursor is the source of truth for move-mode preview chrome.
        // Keep the yellow preview box attached to that cursor instead of the compacted
        // moved range, so rightward moves end at the cursor and leftward moves start there.
        applySegmentMoveInsertionCursorFrame(insertionCursorFrame)
        applySegmentMoveInsertionCursorRange(insertionCursorRange)
        // Keep the red snap guide visible even when the preview temporarily
        // reorders neighboring subtitles, so leftward and rightward moves share
        // the same move-mode guide contract.
        applyBoundarySnapFeedback(resolvedSnapFeedback)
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
        let originalStartFrame = source.first(where: { $0.id == segmentID }).map {
            FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).lowerBound
        }
        let moveDirection: (Int) -> SubtitleSegmentDragPreviewPolicy.MoveCursorDirection = { candidateStartFrame in
            guard let originalStartFrame else { return .none }
            if candidateStartFrame < originalStartFrame {
                return .left
            }
            if candidateStartFrame > originalStartFrame {
                return .right
            }
            return .none
        }
        let sourceRows = SubtitleTimelineRows.renumber(source)
        let sourceFrameRanges = SubtitleBoundaryAdjustment.frameRangesByID(
            from: sourceRows,
            fps: videoState.normalizedFPS
        )
        let requestedSuppressGapCandidateAttachment = SubtitleBoundaryAdjustment.shouldSuppressGapCandidateSnap(
            from: sourceRows,
            ranges: sourceFrameRanges,
            segmentID: segmentID,
            targetStartFrame: smoothedTargetStartFrame
        )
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
            direction: moveDirection(smoothedTargetStartFrame),
            enableMagnetSnapping: enableMagnetSnapping,
            suppressGapCandidateAttachment: requestedSuppressGapCandidateAttachment
        )
        let shouldUseSegmentMovePauseLock = enableMagnetSnapping && requestedMovedFrameRanges.count == 1
        if !shouldUseSegmentMovePauseLock {
            segmentMovePauseLock.reset()
        }
        let effectiveTargetStartFrame = shouldUseSegmentMovePauseLock
            ? segmentMovePauseLock.resolvedFrame(
                requestedFrame: smoothedTargetStartFrame,
                pauseSignature: segmentMovePauseSignature(
                    segmentID: segmentID,
                    snapFeedback: requestedSnapFeedback
                ),
                snappedFrame: requestedMovedFrameRanges[segmentID]?.startFrame,
                pauseDuration: BoundaryHandleInteractionTuning.mergeProposalPauseDuration,
                snapDistance: BoundaryHandleInteractionTuning.mergeProposalPauseSnapDistance
            )
            : smoothedTargetStartFrame
        callbacks?.onFinishSubtitleSegmentMove(segmentID, effectiveTargetStartFrame)
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeSegmentMoveDragKey = nil
            activeBoundarySnapFeedback = nil
            segmentMoveOriginalSubtitles = nil
            segmentMoveInsertionCursorFrame = nil
            segmentMoveInsertionCursorRange = nil
            segmentMoveSuppressesGapCandidateAttachment = false
            boundaryDragPreviewFrameRanges = nil
        }
        dragPreviewClock.clearBoundaryFrameRanges()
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
            segmentMoveInsertionCursorFrame = nil
            segmentMoveInsertionCursorRange = nil
            segmentMoveSuppressesGapCandidateAttachment = false
            boundaryDragPreviewFrameRanges = nil
        }
        dragPreviewClock.clearBoundaryFrameRanges()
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
        let initialCursorFrame = selection.startFrame
        applySegmentMoveInsertionCursorFrame(initialCursorFrame)
        applySegmentMoveInsertionCursorRange(segmentMoveInsertionCursorRange(
            selection: selection,
            targetStartFrame: selection.startFrame,
            totalFrames: videoState.totalFrames,
            targetCursorFrame: initialCursorFrame,
            videoState: videoState
        ))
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
        let insertionCursorFrame = selectionMoveCursorFrame(
            selection,
            targetStartFrame: effectiveTargetStartFrame,
            videoState: videoState,
            totalFrames: totalFrames,
            enableMagnetSnapping: enableMagnetSnapping
        )
        applyBoundaryPreviewFrameRanges(movedFrameRanges)
        dragPreviewClock.scheduleBoundaryFrameRanges(movedFrameRanges)
        applySegmentMoveInsertionCursorFrame(insertionCursorFrame)
        let selectionMinStart = movedFrameRanges.values.map(\.startFrame).min() ?? effectiveTargetStartFrame
        let fallbackSelectionDurationFrames = max(1, selection.endFrame - selection.startFrame)
        let selectionMaxEnd = movedFrameRanges.values.map(\.endFrame).max()
            ?? (effectiveTargetStartFrame + fallbackSelectionDurationFrames)
        applySegmentMoveInsertionCursorRange(SubtitleBoundaryFrameRange(startFrame: selectionMinStart, endFrame: selectionMaxEnd))
        return minimumStartFrame(in: movedFrameRanges) ?? effectiveTargetStartFrame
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
            segmentMoveInsertionCursorFrame = nil
            segmentMoveInsertionCursorRange = nil
            boundaryDragPreviewFrameRanges = nil
        }
        dragPreviewClock.clearBoundaryFrameRanges()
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

    func segmentMoveCursorFrame(
        segmentID: UUID,
        source: [SubtitleSegment],
        targetStartFrame: Int,
        videoState: VideoPresentationState,
        totalFrames: Int,
        enableMagnetSnapping: Bool = true
    ) -> Int {
        guard let segment = source.first(where: { $0.id == segmentID }) else {
            return FrameClockSync.clampedFrame(targetStartFrame, totalFrames: totalFrames)
        }
        let originalRange = FrameClockSync.segmentFrameRange(for: segment, fps: videoState.normalizedFPS)
        let insertionCursorFrame = SubtitleSegmentDragPreviewPolicy.wholeSegmentMoveInsertionCursorFrame(
            originalStartFrame: originalRange.lowerBound,
            durationFrames: originalRange.upperBound - originalRange.lowerBound,
            targetStartFrame: targetStartFrame,
            totalFrames: totalFrames
        )

        guard enableMagnetSnapping else {
            return FrameClockSync.clampedFrame(insertionCursorFrame, totalFrames: totalFrames)
        }

        return SubtitleSegmentDragPreviewPolicy.constrainedMoveCursorFrame(
            cursorFrame: insertionCursorFrame,
            direction: targetStartFrame < originalRange.lowerBound
                ? .left
                : (targetStartFrame > originalRange.lowerBound ? .right : .none),
            source: source,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames,
            excluding: [segmentID]
        )
    }

    func segmentMoveInsertionCursorRange(
        segmentID: UUID,
        source: [SubtitleSegment],
        targetStartFrame: Int,
        totalFrames: Int,
        targetCursorFrame: Int,
        videoState: VideoPresentationState
    ) -> SubtitleBoundaryFrameRange? {
        guard let segment = source.first(where: { $0.id == segmentID }) else {
            return nil
        }
        let originalRange = FrameClockSync.segmentFrameRange(for: segment, fps: videoState.normalizedFPS)
        let durationFrames = originalRange.upperBound - originalRange.lowerBound
        let direction: SubtitleSegmentDragPreviewPolicy.MoveCursorDirection =
            targetStartFrame < originalRange.lowerBound
            ? .left
            : (targetStartFrame > originalRange.lowerBound ? .right : .none)

        return segmentMoveInsertionCursorRange(
            direction: direction,
            targetCursorFrame: targetCursorFrame,
            durationFrames: durationFrames,
            totalFrames: totalFrames
        )
    }

    func segmentMoveInsertionCursorRange(
        segmentID: UUID,
        source: [SubtitleSegment],
        snapFeedback: SubtitleBoundarySnapFeedback,
        totalFrames: Int,
        videoState: VideoPresentationState
    ) -> SubtitleBoundaryFrameRange? {
        guard snapFeedback.segmentID == segmentID,
              let segment = source.first(where: { $0.id == segmentID }) else {
            return nil
        }
        let originalRange = FrameClockSync.segmentFrameRange(for: segment, fps: videoState.normalizedFPS)
        let durationFrames = max(1, originalRange.upperBound - originalRange.lowerBound)
        let direction: SubtitleSegmentDragPreviewPolicy.MoveCursorDirection =
            snapFeedback.edge == .end ? .right : .left
        return segmentMoveInsertionCursorRange(
            direction: direction,
            targetCursorFrame: snapFeedback.snapFrame,
            durationFrames: durationFrames,
            totalFrames: totalFrames
        )
    }

    func segmentMoveInsertionCursorRange(
        selection: SubtitleSegmentSelectionActionState,
        targetStartFrame: Int,
        totalFrames: Int,
        targetCursorFrame: Int,
        videoState: VideoPresentationState
    ) -> SubtitleBoundaryFrameRange {
        let durationFrames = max(1, selection.endFrame - selection.startFrame)
        let direction: SubtitleSegmentDragPreviewPolicy.MoveCursorDirection =
            targetStartFrame < selection.startFrame
            ? .left
            : (targetStartFrame > selection.startFrame ? .right : .none)

        return segmentMoveInsertionCursorRange(
            direction: direction,
            targetCursorFrame: targetCursorFrame,
            durationFrames: durationFrames,
            totalFrames: totalFrames
        )
    }

    func segmentMoveInsertionCursorRange(
        direction: SubtitleSegmentDragPreviewPolicy.MoveCursorDirection,
        targetCursorFrame: Int,
        durationFrames: Int,
        totalFrames: Int
    ) -> SubtitleBoundaryFrameRange {
        return SubtitleSegmentDragPreviewPolicy.wholeSegmentMoveInsertionCursorRange(
            cursorFrame: targetCursorFrame,
            direction: direction,
            durationFrames: durationFrames,
            totalFrames: totalFrames
        )
    }

    func selectionMoveCursorFrame(
        _ selection: SubtitleSegmentSelectionActionState,
        targetStartFrame: Int,
        videoState: VideoPresentationState,
        totalFrames: Int,
        enableMagnetSnapping: Bool = true
    ) -> Int {
        guard let source = selectionMoveOriginalSubtitles else {
            return FrameClockSync.clampedFrame(targetStartFrame, totalFrames: totalFrames)
        }
        let insertionCursorFrame = SubtitleSegmentDragPreviewPolicy.wholeSegmentMoveInsertionCursorFrame(
            originalStartFrame: selection.startFrame,
            durationFrames: selection.endFrame - selection.startFrame,
            targetStartFrame: targetStartFrame,
            totalFrames: totalFrames
        )

        guard enableMagnetSnapping else {
            return FrameClockSync.clampedFrame(insertionCursorFrame, totalFrames: totalFrames)
        }

        return SubtitleSegmentDragPreviewPolicy.constrainedMoveCursorFrame(
            cursorFrame: insertionCursorFrame,
            direction: targetStartFrame < selection.startFrame
                ? .left
                : (targetStartFrame > selection.startFrame ? .right : .none),
            source: source,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames,
            excluding: Set(selection.selectedSegmentIDs)
        )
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
