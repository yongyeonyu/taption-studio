import SwiftUI

extension SubtitleFrameTrackGestureManager {
    func beginBoundaryDrag(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior,
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState
    ) {
        let isContinuingSameBoundaryDrag =
            dragSegmentID(from: activeBoundaryDragKey) == segmentID
            && activeBoundaryDragKey?.contains("-\(edge.rawValue)-") == true
        let originalSubtitles = isContinuingSameBoundaryDrag
            ? (boundaryDragOriginalSubtitles ?? subtitles)
            : subtitles
        let previewFrameRanges = isContinuingSameBoundaryDrag
            ? (boundaryDragPreviewFrameRanges
                ?? SubtitleBoundaryAdjustment.frameRanges(from: subtitles, fps: videoState.normalizedFPS))
            : SubtitleBoundaryAdjustment.frameRanges(from: subtitles, fps: videoState.normalizedFPS)
        callbacks?.onCancelSubtitleSelectionMove()
        activeBoundaryDragKey = "\(segmentID.uuidString)-\(edge.rawValue)-\(behavior.rawValue)"
        activeBoundaryMergePreview = nil
        boundaryMergePauseSignature = nil
        boundaryMergePauseFrame = nil
        boundaryMergePauseUntil = nil
        activeBoundaryDragFrame = boundaryAnchorFrame(segmentID: segmentID, edge: edge, subtitles: subtitles, videoState: videoState)
        boundaryDragFrameSmoother.reset(anchorFrame: boundaryAnchorFrame(segmentID: segmentID, edge: edge, subtitles: subtitles, videoState: videoState))
        boundaryDragOriginalSubtitles = originalSubtitles
        boundaryDragPreviewFrameRanges = previewFrameRanges
        dragPreviewClock.beginInteraction()
        callbacks?.onUserNavigationStarted()
        callbacks?.onBeginSubtitleBoundaryDrag(segmentID, edge, behavior)
    }

    func updateBoundaryDrag(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior,
        targetFrame: Int,
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState,
        totalFrames: Int,
        speechRanges: [WaveformSpeechRange] = [],
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = 0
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
            totalFrames: totalFrames,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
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
                playheadFrame: playheadFrame,
                speechRanges: speechRanges,
                enableMagnetSnapping: enableMagnetSnapping,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep
            )
        )
        let effectiveTargetFrame = pausedBoundaryDragTargetFrame(
            requestedFrame: smoothedTargetFrame,
            pauseSignature: requestedPauseSignature
        )
        let resolvedSnapFeedback = SubtitleBoundarySnapFeedback.resolve(
            from: source,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            requestedFrame: effectiveTargetFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames,
            playheadFrame: playheadFrame,
            speechRanges: speechRanges,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        let adjustedTargetFrame = resolvedSnapFeedback?.snapFrame ?? effectiveTargetFrame
        let singleGapAttachmentFrame = Self.singleGapAttachmentFrameIfNearOneGapClose(
            source: source,
            segmentID: segmentID,
            edge: edge,
            requestedFrame: adjustedTargetFrame,
            fps: videoState.normalizedFPS,
            enableMagnetSnapping: enableMagnetSnapping
        )
        let previewTargetFrame = singleGapAttachmentFrame ?? adjustedTargetFrame
        activeBoundaryDragFrame = previewTargetFrame
        // Deletion/overwrite popups are only for real overwritten subtitle
        // segments. A single silence gap close must preview as a plain snap.
        let proposal = singleGapAttachmentFrame == nil
            ? SubtitleSegmentMergeProposal.resolveForDrag(
                from: source,
                segmentID: segmentID,
                edge: edge,
                behavior: behavior,
                targetFrame: previewTargetFrame,
                fps: videoState.normalizedFPS,
                totalFrames: totalFrames,
                enableMagnetSnapping: enableMagnetSnapping,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep
            )
            : nil
        let previewFrameRanges = SubtitleSegmentMergeProposal.previewFrameRangesRestoringCoveredSegment(
            proposal: proposal,
            previewFrameRanges: SubtitleBoundaryAdjustment.adjustedFrameRanges(
                from: source,
                segmentID: segmentID,
                edge: edge,
                targetFrame: previewTargetFrame,
                fps: videoState.normalizedFPS,
                totalFrames: totalFrames,
                playheadFrame: playheadFrame,
                behavior: behavior,
                enableMagnetSnapping: enableMagnetSnapping,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep
            ),
            from: source,
            fps: videoState.normalizedFPS
        )
        if behavior == .singleEdgeMove {
            let previewRange = previewFrameRanges[segmentID]
            let insertionCursorPreview = wholeSegmentInsertionCursorPreview(
                previewRange: previewRange,
                snappedFrame: resolvedSnapFeedback?.snapFrame,
                fallbackFrame: previewTargetFrame,
                dragFrame: effectiveTargetFrame,
                edge: edge,
                source: source,
                segmentID: segmentID,
                fps: videoState.normalizedFPS,
                totalFrames: totalFrames,
                enableMagnetSnapping: enableMagnetSnapping
            )
            activeBoundaryDragFrame = insertionCursorPreview.frame
            applySegmentMoveInsertionCursorFrame(insertionCursorPreview.frame)
            applySegmentMoveInsertionCursorRange(insertionCursorPreview.range)
        }
        updateBoundaryMergePreview(proposal)
        let displaySnapFeedback = SubtitleBoundarySnapFeedback.resolve(
            from: source,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            requestedFrame: previewTargetFrame,
            previewFrameRanges: previewFrameRanges,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames,
            playheadFrame: playheadFrame,
            speechRanges: speechRanges,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        if behavior == .singleEdgeMove,
           enableMagnetSnapping,
           let insertionCursorFrame = segmentMoveInsertionCursorFrame {
            let feedbackEdge: SubtitleBoundaryEdge =
                segmentMoveInsertionCursorRange?.startFrame == insertionCursorFrame ? .start : .end
            applyBoundarySnapFeedback(
                SubtitleBoundarySnapFeedback(
                    segmentID: segmentID,
                    edge: feedbackEdge,
                    behavior: behavior,
                    snapFrame: insertionCursorFrame,
                    candidateKind: displaySnapFeedback?.candidateKind ?? "subtitle"
                )
            )
        } else {
            applyBoundarySnapFeedback(displaySnapFeedback)
        }
        guard behavior != .singleEdgeMove else { return }
        guard previewFrameRanges != boundaryDragPreviewFrameRanges else { return }
        dragPreviewClock.scheduleBoundaryFrameRanges(previewFrameRanges)
    }

    func finishBoundaryDrag(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior,
        targetFrame: Int,
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState,
        totalFrames: Int,
        speechRanges: [WaveformSpeechRange] = [],
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = 0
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
            callbacks?.onCancelSubtitleBoundaryDrag()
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
            totalFrames: totalFrames,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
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
                playheadFrame: playheadFrame,
                speechRanges: speechRanges,
                enableMagnetSnapping: enableMagnetSnapping,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep
            )
        )
        let effectiveTargetFrame = pausedBoundaryDragTargetFrame(
            requestedFrame: smoothedTargetFrame,
            pauseSignature: requestedPauseSignature
        )
        let resolvedSnapFeedback = SubtitleBoundarySnapFeedback.resolve(
            from: source,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            requestedFrame: effectiveTargetFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames,
            playheadFrame: playheadFrame,
            speechRanges: speechRanges,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        let adjustedTargetFrame = resolvedSnapFeedback?.snapFrame ?? effectiveTargetFrame
        var finalTargetFrame = Self.singleGapAttachmentFrameIfNearOneGapClose(
            source: source,
            segmentID: segmentID,
            edge: edge,
            requestedFrame: targetFrame,
            fps: videoState.normalizedFPS,
            enableMagnetSnapping: enableMagnetSnapping
        ) ?? Self.correctedBoundaryDragFinishFrame(
            source: source,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            rawTargetFrame: targetFrame,
            candidateTargetFrame: adjustedTargetFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames,
            playheadFrame: playheadFrame,
            speechRanges: speechRanges,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        // [STRICT CONTRACT - DO NOT MODIFY WITHOUT CAUTION]
        // 자막 전체 이동 모드(singleEdgeMove) 릴리즈 시, 
        // 최종 targetStartFrame 결정은 raw finger frame이 아니라 
        // 화면에 표시한 segmentMoveInsertionCursorFrame을 그대로 source of truth로 활용합니다.
        // 이를 임의로 preview startFrame 등으로 강제 매핑할 경우 리오더링 및 이동 시 심각한 오차가 유발될 수 있습니다.
        if behavior == .singleEdgeMove,
           let cursorRange = segmentMoveInsertionCursorRange {
            finalTargetFrame = edge == .start ? cursorRange.startFrame : cursorRange.endFrame
        } else if behavior == .singleEdgeMove,
                  let insertionCursorFrame = segmentMoveInsertionCursorFrame {
            finalTargetFrame = insertionCursorFrame
        }
        if let proposal = SubtitleSegmentMergeProposal.resolveForDrag(
            from: source,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            targetFrame: finalTargetFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        ) {
            callbacks?.onCancelSubtitleBoundaryDrag()
            activeBoundaryDragFrame = nil
            clearBoundaryDragPreview()
            callbacks?.onRequestSubtitleMergeProposal(proposal)
            return
        }
        callbacks?.onFinishSubtitleBoundaryDrag(segmentID, edge, behavior, finalTargetFrame)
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
            segmentMoveInsertionCursorFrame = nil
            segmentMoveInsertionCursorRange = nil
            boundaryMergePauseSignature = nil
            boundaryMergePauseFrame = nil
            boundaryMergePauseUntil = nil
        }
        dragPreviewClock.clearBoundaryFrameRanges()
        dragPreviewClock.endInteraction()
        boundaryDragFrameSmoother.reset()
    }

    func wholeSegmentInsertionCursorPreview(
        previewRange: SubtitleBoundaryFrameRange?,
        snappedFrame: Int?,
        fallbackFrame: Int,
        dragFrame: Int,
        edge: SubtitleBoundaryEdge,
        source: [SubtitleSegment],
        segmentID: UUID,
        fps: Double,
        totalFrames: Int,
        enableMagnetSnapping: Bool
    ) -> (frame: Int, range: SubtitleBoundaryFrameRange?) {
        guard let segment = source.first(where: { $0.id == segmentID }) else {
            let anchorFrame = snappedFrame ?? fallbackFrame
            return (
                anchorFrame,
                previewRange
            )
        }

        let originalRange = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
        let durationFrames = previewRange.map { max(1, $0.endFrame - $0.startFrame) }
            ?? max(1, originalRange.upperBound - originalRange.lowerBound)
        if !enableMagnetSnapping {
            let targetStartFrame = edge == .start
                ? dragFrame
                : dragFrame - durationFrames
            let cursorFrame = SubtitleSegmentDragPreviewPolicy.wholeSegmentMoveInsertionCursorFrame(
                originalStartFrame: originalRange.lowerBound,
                durationFrames: durationFrames,
                targetStartFrame: targetStartFrame,
                totalFrames: totalFrames
            )
            let range = SubtitleSegmentDragPreviewPolicy.wholeSegmentMoveInsertionCursorRange(
                cursorFrame: cursorFrame,
                direction: targetStartFrame < originalRange.lowerBound
                    ? .left
                    : (targetStartFrame > originalRange.lowerBound ? .right : .none),
                durationFrames: durationFrames,
                totalFrames: totalFrames
            )
            return (cursorFrame, range)
        }
        let direction = wholeSegmentMoveDirection(
            previewRange: previewRange,
            originalRange: originalRange,
            fallbackFrame: snappedFrame ?? fallbackFrame,
            edge: edge
        )
        let anchorFrame = snappedFrame ?? {
            switch direction {
            case .left:
                return previewRange?.startFrame ?? fallbackFrame
            case .right:
                return previewRange?.endFrame ?? fallbackFrame
            }
        }()
        let sourceRows = SubtitleTimelineRows.renumber(source)
        let sourceFrameRanges = SubtitleBoundaryAdjustment.frameRangesByID(
            from: sourceRows,
            fps: fps
        )
        let resolvedAnchorFrame = {
            if enableMagnetSnapping,
               let coveredRowEndFrame = coveredSegmentMoveRowEndFrame(
                    cursorFrame: dragFrame,
                    sourceRows: sourceRows,
                    sourceFrameRanges: sourceFrameRanges,
                    totalFrames: totalFrames,
                    excluding: segmentID,
                    minimumFramesAfterStart: direction == .right ? 2 : 0
            ) {
                return coveredRowEndFrame
            }
            return anchorFrame
        }()
        let range: SubtitleBoundaryFrameRange = {
            switch direction {
            case .left:
                return SubtitleBoundaryFrameRange(
                    startFrame: resolvedAnchorFrame,
                    endFrame: resolvedAnchorFrame + durationFrames
                )
            case .right:
                return SubtitleBoundaryFrameRange(
                    startFrame: resolvedAnchorFrame - durationFrames,
                    endFrame: resolvedAnchorFrame
                )
            }
        }()
        return (resolvedAnchorFrame, range)
    }

    func wholeSegmentMoveDirection(
        previewRange: SubtitleBoundaryFrameRange?,
        originalRange: ClosedRange<Int>,
        fallbackFrame: Int,
        edge: SubtitleBoundaryEdge
    ) -> WholeSegmentMoveDirection {
        if let previewRange {
            if previewRange.startFrame < originalRange.lowerBound {
                return .left
            }
            if previewRange.startFrame > originalRange.lowerBound {
                return .right
            }
        }
        if fallbackFrame <= originalRange.lowerBound {
            return .left
        }
        if fallbackFrame >= originalRange.upperBound {
            return .right
        }
        return edge == .start ? .left : .right
    }

    func cancelBoundaryDrag() {
        callbacks?.onCancelSubtitleBoundaryDrag()
        activeBoundaryDragFrame = nil
        clearBoundaryDragPreview()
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

    static func singleGapAttachmentFrameIfNearOneGapClose(
        source: [SubtitleSegment],
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        requestedFrame: Int,
        fps: Double,
        enableMagnetSnapping: Bool = true,
        snapDistance: Int = 4
    ) -> Int? {
        guard enableMagnetSnapping else { return nil }
        let rows = SubtitleTimelineRows.renumber(source)
        let ranges = SubtitleBoundaryAdjustment.frameRangesByID(from: rows, fps: FrameClockSync.normalizeFPS(fps))
        guard let index = rows.firstIndex(where: { $0.id == segmentID && !$0.isGap }),
              let currentRange = ranges[segmentID] else {
            return nil
        }

        switch edge {
        case .start:
            guard let previousRealIndex = rows[..<index].lastIndex(where: { !$0.isGap }),
                  let previousRange = ranges[rows[previousRealIndex].id],
                  previousRange.endFrame < currentRange.startFrame else {
                return nil
            }
            let gapRows = rows[(previousRealIndex + 1)..<index].filter(\.isGap)
            guard gapRows.count <= 1 else { return nil }
            let attachmentFrame = previousRange.endFrame
            let closesExplicitGap = gapRows.count == 1
                && previousRange.startFrame <= requestedFrame
                && requestedFrame <= currentRange.startFrame
            let isNearAttachmentBoundary = abs(requestedFrame - attachmentFrame) <= snapDistance
            return (closesExplicitGap || isNearAttachmentBoundary) ? attachmentFrame : nil

        case .end:
            guard let nextRealIndex = rows[(index + 1)...].firstIndex(where: { !$0.isGap }),
                  let nextRange = ranges[rows[nextRealIndex].id],
                  nextRange.startFrame > currentRange.endFrame else {
                return nil
            }
            let gapRows = rows[(index + 1)..<nextRealIndex].filter(\.isGap)
            guard gapRows.count <= 1 else { return nil }
            let attachmentFrame = nextRange.startFrame
            let closesExplicitGap = gapRows.count == 1
                && currentRange.endFrame <= requestedFrame
                && requestedFrame <= nextRange.endFrame
            let isNearAttachmentBoundary = abs(requestedFrame - attachmentFrame) <= snapDistance
            return (closesExplicitGap || isNearAttachmentBoundary) ? attachmentFrame : nil
        }
    }

    func boundaryAnchorFrame(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState
    ) -> Int? {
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

    static func correctedBoundaryDragFinishFrame(
        source: [SubtitleSegment],
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior,
        rawTargetFrame: Int,
        candidateTargetFrame: Int,
        fps: Double,
        totalFrames: Int,
        playheadFrame: Int,
        speechRanges: [WaveformSpeechRange] = [],
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = 0
    ) -> Int {
        guard rawTargetFrame != candidateTargetFrame,
              SubtitleSegmentMergeProposal.resolveForDrag(
                from: source,
                segmentID: segmentID,
                edge: edge,
                behavior: behavior,
                targetFrame: candidateTargetFrame,
                fps: fps,
                totalFrames: totalFrames,
                enableMagnetSnapping: enableMagnetSnapping,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep
              ) != nil else {
            return candidateTargetFrame
        }

        if let singleGapAttachmentFrame = singleGapAttachmentFrameIfNearOneGapClose(
            source: source,
            segmentID: segmentID,
            edge: edge,
            requestedFrame: rawTargetFrame,
            fps: fps,
            enableMagnetSnapping: enableMagnetSnapping
        ) {
            return singleGapAttachmentFrame
        }

        let rawResolvedSnapFeedback = SubtitleBoundarySnapFeedback.resolve(
            from: source,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            requestedFrame: rawTargetFrame,
            fps: fps,
            totalFrames: totalFrames,
            playheadFrame: playheadFrame,
            speechRanges: speechRanges,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        let rawAdjustedTargetFrame = rawResolvedSnapFeedback?.snapFrame ?? rawTargetFrame
        let rawProposal = SubtitleSegmentMergeProposal.resolveForDrag(
            from: source,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            targetFrame: rawAdjustedTargetFrame,
            fps: fps,
            totalFrames: totalFrames,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )

        // Do not let drag smoothing keep a stale overwrite proposal alive when
        // the user's actual release point only closes a single gap.
        return rawProposal == nil ? rawAdjustedTargetFrame : candidateTargetFrame
    }
}

enum WholeSegmentMoveDirection {
    case left
    case right
}
