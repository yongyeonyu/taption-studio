import SwiftUI

extension SubtitleFrameTrackView {
    func beginBoundaryDrag(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior
    ) {
        onCancelSubtitleSelectionMove()
        activeBoundaryDragKey = "\(segmentID.uuidString)-\(edge.rawValue)-\(behavior.rawValue)"
        activeBoundaryMergePreview = nil
        boundaryMergePauseSignature = nil
        boundaryMergePauseFrame = nil
        boundaryMergePauseUntil = nil
        activeBoundaryDragFrame = boundaryAnchorFrame(segmentID: segmentID, edge: edge)
        boundaryDragFrameSmoother.reset(anchorFrame: boundaryAnchorFrame(segmentID: segmentID, edge: edge))
        boundaryDragOriginalSubtitles = subtitles
        boundaryDragPreviewFrameRanges = SubtitleBoundaryAdjustment.frameRanges(from: subtitles, fps: videoState.normalizedFPS)
        dragPreviewClock.beginInteraction()
        onUserNavigationStarted()
        onBeginSubtitleBoundaryDrag(segmentID, edge, behavior)
    }

    func updateBoundaryDrag(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior,
        targetFrame: Int
    ) {
        let smoothedTargetFrame = boundaryDragFrameSmoother.filteredFrame(targetFrame)
        let playheadFrame = FrameClockSync.clampedFrame(videoState.currentFrame, totalFrames: totalFrames)
        let source = boundaryDragOriginalSubtitles ?? subtitles
        if behavior == .pairedBoundary,
           !SubtitleBoundaryAdjustment.isAttachedBoundary(
                from: source,
                segmentID: segmentID,
                edge: edge,
                fps: videoState.normalizedFPS
           ) {
            updateBoundaryMergePreview(nil)
            applyBoundarySnapFeedback(nil)
            return
        }
        let requestedProposal = SubtitleSegmentMergeProposal.resolveForDrag(
            from: source,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            targetFrame: smoothedTargetFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames
        )
        let requestedPauseSignature = boundaryDragPauseSignature(
            segmentID: segmentID,
            edge: edge,
            requestedFrame: smoothedTargetFrame,
            proposal: requestedProposal,
            snapFeedback: SubtitleBoundarySnapFeedback.resolve(
                from: source,
                segmentID: segmentID,
                edge: edge,
                behavior: behavior,
                requestedFrame: smoothedTargetFrame,
                fps: videoState.normalizedFPS,
                totalFrames: totalFrames,
                playheadFrame: playheadFrame
            )
        )
        let effectiveTargetFrame = pausedBoundaryDragTargetFrame(
            requestedFrame: smoothedTargetFrame,
            pauseSignature: requestedPauseSignature
        )
        activeBoundaryDragFrame = effectiveTargetFrame
        let proposal = SubtitleSegmentMergeProposal.resolveForDrag(
            from: source,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            targetFrame: effectiveTargetFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames
        )
        let previewFrameRanges = SubtitleSegmentMergeProposal.previewFrameRangesRestoringCoveredSegment(
            proposal: proposal,
            previewFrameRanges: SubtitleBoundaryAdjustment.adjustedFrameRanges(
                from: source,
                segmentID: segmentID,
                edge: edge,
                targetFrame: effectiveTargetFrame,
                fps: videoState.normalizedFPS,
                totalFrames: totalFrames,
                playheadFrame: playheadFrame,
                behavior: behavior
            ),
            from: source,
            fps: videoState.normalizedFPS
        )
        updateBoundaryMergePreview(proposal)
        applyBoundarySnapFeedback(
            SubtitleBoundarySnapFeedback.resolve(
                from: source,
                segmentID: segmentID,
                edge: edge,
                behavior: behavior,
                requestedFrame: effectiveTargetFrame,
                previewFrameRanges: previewFrameRanges,
                fps: videoState.normalizedFPS,
                totalFrames: totalFrames,
                playheadFrame: playheadFrame
            )
        )
        guard previewFrameRanges != boundaryDragPreviewFrameRanges else { return }
        dragPreviewClock.scheduleBoundaryFrameRanges(previewFrameRanges)
    }

    func finishBoundaryDrag(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior,
        targetFrame: Int
    ) {
        let smoothedTargetFrame = boundaryDragFrameSmoother.filteredFrame(targetFrame)
        let playheadFrame = FrameClockSync.clampedFrame(videoState.currentFrame, totalFrames: totalFrames)
        let source = boundaryDragOriginalSubtitles ?? subtitles
        if behavior == .pairedBoundary,
           !SubtitleBoundaryAdjustment.isAttachedBoundary(
                from: source,
                segmentID: segmentID,
                edge: edge,
                fps: videoState.normalizedFPS
           ) {
            onCancelSubtitleBoundaryDrag()
            clearBoundaryDragPreview()
            return
        }
        let requestedProposal = SubtitleSegmentMergeProposal.resolveForDrag(
            from: source,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            targetFrame: smoothedTargetFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames
        )
        let requestedPauseSignature = boundaryDragPauseSignature(
            segmentID: segmentID,
            edge: edge,
            requestedFrame: smoothedTargetFrame,
            proposal: requestedProposal,
            snapFeedback: SubtitleBoundarySnapFeedback.resolve(
                from: source,
                segmentID: segmentID,
                edge: edge,
                behavior: behavior,
                requestedFrame: smoothedTargetFrame,
                fps: videoState.normalizedFPS,
                totalFrames: totalFrames,
                playheadFrame: playheadFrame
            )
        )
        let effectiveTargetFrame = pausedBoundaryDragTargetFrame(
            requestedFrame: smoothedTargetFrame,
            pauseSignature: requestedPauseSignature
        )
        if let proposal = SubtitleSegmentMergeProposal.resolveForDrag(
            from: source,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            targetFrame: effectiveTargetFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames
        ) {
            onCancelSubtitleBoundaryDrag()
            activeBoundaryDragFrame = nil
            clearBoundaryDragPreview()
            onRequestSubtitleMergeProposal(proposal)
            return
        }
        onFinishSubtitleBoundaryDrag(segmentID, edge, behavior, effectiveTargetFrame)
        activeBoundaryDragFrame = nil
        clearBoundaryDragPreview()
    }

    func clearBoundaryDragPreview() {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeBoundaryDragKey = nil
            activeBoundaryMergePreview = nil
            activeBoundarySnapFeedback = nil
            activeBoundaryDragFrame = nil
            boundaryDragOriginalSubtitles = nil
            boundaryDragPreviewFrameRanges = nil
            boundaryMergePauseSignature = nil
            boundaryMergePauseFrame = nil
            boundaryMergePauseUntil = nil
        }
        dragPreviewClock.clearBoundaryFrameRanges()
        dragPreviewClock.endInteraction()
        boundaryDragFrameSmoother.reset()
    }

    func pausedBoundaryDragTargetFrame(
        requestedFrame: Int,
        pauseSignature: String?
    ) -> Int {
        let now = Date()
        guard let signature = pauseSignature else {
            boundaryMergePauseSignature = nil
            boundaryMergePauseFrame = nil
            boundaryMergePauseUntil = nil
            return requestedFrame
        }

        guard let pausedFrame = boundaryMergePauseFrame,
              let pausedUntil = boundaryMergePauseUntil else {
            boundaryMergePauseSignature = signature
            boundaryMergePauseFrame = requestedFrame
            boundaryMergePauseUntil = now.addingTimeInterval(BoundaryHandleInteractionTuning.mergeProposalPauseDuration)
            return requestedFrame
        }

        if boundaryMergePauseSignature == signature {
            let isStillHuggingSnap = abs(requestedFrame - pausedFrame) <= BoundaryHandleInteractionTuning.mergeProposalPauseSnapDistance
            if now < pausedUntil {
                boundaryMergePauseUntil = now.addingTimeInterval(BoundaryHandleInteractionTuning.mergeProposalPauseDuration)
                return pausedFrame
            }

            if isStillHuggingSnap {
                boundaryMergePauseUntil = now.addingTimeInterval(BoundaryHandleInteractionTuning.mergeProposalPauseDuration)
                return pausedFrame
            }
        }

        boundaryMergePauseSignature = signature
        boundaryMergePauseFrame = requestedFrame
        boundaryMergePauseUntil = now.addingTimeInterval(BoundaryHandleInteractionTuning.mergeProposalPauseDuration)
        return requestedFrame
    }

    func boundaryDragPauseSignature(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        requestedFrame: Int,
        proposal: SubtitleSegmentMergeProposal?,
        snapFeedback: SubtitleBoundarySnapFeedback?
    ) -> String? {
        if let proposal {
            return "proposal|\(proposal.draggedSegmentID.uuidString)|\(proposal.target.rawValue)|\(proposal.coveredSegmentIDs.map(\.uuidString).joined(separator: ","))"
        }
        guard let snapFeedback,
              snapFeedback.candidateKind != "timeline",
              abs(snapFeedback.snapFrame - requestedFrame) <= BoundaryHandleInteractionTuning.mergeProposalPauseSnapDistance,
              snapFeedback.edge == edge,
              snapFeedback.segmentID == segmentID else {
            return nil
        }
        return "snap|\(segmentID.uuidString)|\(edge.rawValue)|\(snapFeedback.snapFrame)"
    }

    func applyBoundaryPreviewFrameRanges(_ ranges: [UUID: SubtitleBoundaryFrameRange]) {
        guard ranges != boundaryDragPreviewFrameRanges else { return }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            boundaryDragPreviewFrameRanges = ranges
        }
    }

    func applyBoundarySnapFeedback(_ feedback: SubtitleBoundarySnapFeedback?) {
        guard feedback != activeBoundarySnapFeedback else { return }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeBoundarySnapFeedback = feedback
        }
    }

    func isPlayheadSnapFeedback(
        _ feedback: SubtitleBoundarySnapFeedback?,
        segmentID: UUID,
        edge: SubtitleBoundaryEdge
    ) -> Bool {
        guard let feedback else { return false }
        return feedback.segmentID == segmentID
            && feedback.edge == edge
            && feedback.candidateKind == "playhead"
    }

    func forcedBoundarySnapFeedback(
        in blocks: [SegmentTimelineBlock],
        totalFrames: Int
    ) -> SubtitleBoundarySnapFeedback? {
        guard ProcessInfo.processInfo.environment["AISS_FORCE_SUBTITLE_SNAP_FEEDBACK"] == "1",
              let block = blocks.first(where: { !$0.segment.isGap }) else {
            return nil
        }
        let candidateKind = ProcessInfo.processInfo.environment["AISS_FORCE_SUBTITLE_SNAP_FEEDBACK_KIND"]
            .flatMap { $0.isEmpty ? nil : $0 }
            ?? "snapshot"
        return SubtitleBoundarySnapFeedback(
            segmentID: block.segment.id,
            edge: .end,
            behavior: .singleEdge,
            snapFrame: FrameClockSync.clampedFrame(block.endFrame, totalFrames: max(totalFrames, 1)),
            candidateKind: candidateKind
        )
    }

    func boundaryAnchorFrame(segmentID: UUID, edge: SubtitleBoundaryEdge) -> Int? {
        guard let segment = subtitles.first(where: { $0.id == segmentID }) else {
            return nil
        }
        let range = FrameClockSync.segmentFrameRange(for: segment, fps: videoState.normalizedFPS)
        switch edge {
        case .start:
            return range.lowerBound
        case .end:
            return range.upperBound
        }
    }

    func configureDragPreviewClock() {
        dragPreviewClock.configure(
            displayFPS: PlaybackRefreshClock.supportedDisplayFPS(),
            onBoundaryFrameRanges: { ranges in
                applyBoundaryPreviewFrameRanges(ranges)
            },
            onSegmentMoveFrameRanges: { ranges in
                applySegmentMovePreviewFrameRanges(ranges)
            }
        )
    }
}
