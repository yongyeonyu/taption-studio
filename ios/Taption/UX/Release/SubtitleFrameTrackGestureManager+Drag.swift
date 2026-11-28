import SwiftUI

extension SubtitleFrameTrackGestureManager {
    func beginBoundaryDrag(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior,
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState
    ) {
        completeCommittedBoundaryPreviewIfNeeded()
        let isSameBoundaryDrag =
            dragSegmentID(from: activeBoundaryDragKey) == segmentID
            && activeBoundaryDragKey?.contains("-\(edge.rawValue)-") == true
        let isContinuingSameBoundaryDrag = isSameBoundaryDrag
            && activeBoundaryDragKey?.hasSuffix("-\(behavior.rawValue)") == true
        let originalSubtitles = isSameBoundaryDrag
            ? (boundaryDragOriginalSubtitles ?? subtitles)
            : subtitles
        let dragContext = isSameBoundaryDrag
            ? (boundaryDragContext
                ?? SubtitleBoundaryAdjustment.dragContext(
                    from: originalSubtitles,
                    fps: videoState.normalizedFPS,
                    totalFrames: videoState.totalFrames
                ))
            : SubtitleBoundaryAdjustment.dragContext(
                from: originalSubtitles,
                fps: videoState.normalizedFPS,
                totalFrames: videoState.totalFrames
            )
        let realRowsContext = isSameBoundaryDrag
            ? (boundaryDragRealRowsContext
                ?? SubtitleBoundaryAdjustment.dragContext(
                    from: originalSubtitles.filter { !$0.isGap },
                    fps: videoState.normalizedFPS,
                    totalFrames: videoState.totalFrames
                ))
            : SubtitleBoundaryAdjustment.dragContext(
                from: originalSubtitles.filter { !$0.isGap },
                fps: videoState.normalizedFPS,
                totalFrames: videoState.totalFrames
            )
        let previewFrameRanges = isContinuingSameBoundaryDrag
            ? (boundaryDragPreviewFrameRanges ?? [:])
            : [:]
        callbacks?.onCancelSubtitleSelectionMove()
        activeBoundaryDragKey = "\(segmentID.uuidString)-\(edge.rawValue)-\(behavior.rawValue)"
        if !isContinuingSameBoundaryDrag {
            lastPublishedLiveVisualKind = .none
            lastPublishedLiveBoundaryEdge = nil
            lastPublishedLiveSelectedSegmentID = nil
            lastPublishedLiveMovingSegmentID = nil
            lastPublishedLiveMergePreviewSegmentIDs = []
            lastPublishedSourceGhostFrameRanges = [:]
            lastPublishedOverwriteBoundaryFrames = []
            lastPublishedSharpSegmentIDs = []
            lastPublishedDimmedSegmentIDs = []
        }
        activeBoundaryMergePreview = nil
        boundaryMergePauseSignature = nil
        boundaryMergePauseFrame = nil
        boundaryMergePauseUntil = nil
        activeBoundaryDragFrame = boundaryAnchorFrame(segmentID: segmentID, edge: edge, subtitles: subtitles, videoState: videoState)
        boundaryDragFrameSmoother.reset(anchorFrame: boundaryAnchorFrame(segmentID: segmentID, edge: edge, subtitles: subtitles, videoState: videoState))
        boundaryDragOriginalSubtitles = originalSubtitles
        boundaryDragContext = dragContext
        boundaryDragRealRowsContext = realRowsContext
        boundaryDragPreviewFrameRanges = previewFrameRanges
        if behavior == .singleEdgeMove,
           let sourceRange = realRowsContext.ranges[segmentID] {
            subtitleSegmentUXController.begin(
                SubtitleSegmentUXSession(
                    segmentID: segmentID,
                    phase: .overwriteSweep,
                    sourceRange: sourceRange,
                    sourceFrameRanges: realRowsContext.ranges,
                    source: originalSubtitles
                )
            )
            activeOverwriteSweepResolution = .empty
            // Long-press promotion is a new visual state. A trim delta from the
            // preceding quick-arrow contact must never become the yellow
            // fixed-duration release target when the finger has not moved yet.
            applySegmentMoveInsertionCursorRange(sourceRange)
            applySegmentMoveInsertionCursorFrame(
                edge == .start ? sourceRange.startFrame : sourceRange.endFrame
            )
        } else if !isContinuingSameBoundaryDrag {
            subtitleSegmentUXController.cancel()
            activeOverwriteSweepResolution = nil
        }
        if !isContinuingSameBoundaryDrag {
            boundaryDragSnapCandidateCache = nil
            boundaryDragRawTargetFrameSpan = nil
            lastBoundaryDragRawTargetFrame = nil
        }
        lastBoundaryDragDiagnosticSignature = nil
        boundaryDragAdjustmentSummary = SubtitleBoundaryDragAdjustmentSummary(
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            source: originalSubtitles,
            fps: videoState.normalizedFPS,
            totalFrames: videoState.totalFrames,
            enableMagnetSnapping: true
        )
        dragPreviewClock.beginInteraction()
        var routeFields = baseBoundaryDragFields(
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            source: originalSubtitles,
            fps: videoState.normalizedFPS,
            totalFrames: videoState.totalFrames,
            context: dragContext
        )
        routeFields["phase"] = .string("begin_callbacks")
        routeFields["is_continuing_same_drag"] = .bool(isContinuingSameBoundaryDrag)
        routeFields["begin_callback_before_user_navigation"] = .bool(true)
        routeFields["boundary_preservation_started_before_navigation"] = .bool(true)
        AutomationLogger.shared.log("subtitle_boundary_drag_route_order", fields: routeFields)
        callbacks?.onBeginSubtitleBoundaryDrag(segmentID, edge, behavior)
        // Selection chrome belongs to the same 240-Hz visible contract as the
        // boundary preview. Publish it before waiting for SwiftUI context rebuild.
        applyBoundaryPreviewFrameRanges(previewFrameRanges)
        callbacks?.onUserNavigationStarted()
        var fields = baseBoundaryDragFields(
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            source: originalSubtitles,
            fps: videoState.normalizedFPS,
            totalFrames: videoState.totalFrames,
            context: dragContext
        )
        fields["is_continuing_same_drag"] = .bool(isContinuingSameBoundaryDrag)
        fields["anchor_frame"] = .int(activeBoundaryDragFrame ?? -1)
        fields["active_drag_key"] = .string(activeBoundaryDragKey ?? "")
        AutomationLogger.shared.log("subtitle_boundary_drag_session_began", fields: fields)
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
        cutCandidates: TimelineCutBoundaryCandidateStore = .empty,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = 0
    ) {
        let smoothedTargetFrame = boundaryDragFrameSmoother.filteredFrame(targetFrame)
        let playheadFrame = FrameClockSync.clampedFrame(videoState.currentFrame, totalFrames: totalFrames)
        let source = boundaryDragOriginalSubtitles ?? subtitles
        recordBoundaryAdjustmentUpdate(enableMagnetSnapping: enableMagnetSnapping)
        if behavior == .pairedBoundary,
           !SubtitleBoundaryAdjustment.isAttachedBoundary(
                from: source,
                segmentID: segmentID,
                edge: edge,
                fps: videoState.normalizedFPS,
                context: boundaryDragContext
           ) {
            logBoundaryDragDecision(
                "subtitle_boundary_drag_preview_rejected",
                segmentID: segmentID,
                edge: edge,
                behavior: behavior,
                source: source,
                videoState: videoState,
                totalFrames: totalFrames,
                extra: [
                    "reason": .string("paired_boundary_detached"),
                    "raw_target_frame": .int(targetFrame),
                    "smoothed_target_frame": .int(smoothedTargetFrame)
                ]
            )
            updateBoundaryMergePreview(nil)
            applyBoundarySnapFeedback(nil)
            return
        }
        recordBoundaryDragRawTargetFrame(targetFrame)
        let snapCandidateCache = resolvedBoundaryDragSnapCandidateCache(
            enableMagnetSnapping: enableMagnetSnapping,
            source: source,
            fps: videoState.normalizedFPS,
            totalFrames: max(totalFrames, playheadFrame),
            excluding: segmentID,
            playheadFrame: playheadFrame,
            speechRanges: speechRanges,
            cutCandidates: cutCandidates
        )
        let requestedSnapFeedback = SubtitleBoundarySnapFeedback.resolve(
            from: source,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            requestedFrame: smoothedTargetFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames,
            playheadFrame: playheadFrame,
            speechRanges: speechRanges,
            cutCandidates: cutCandidates,
            context: boundaryDragContext,
            candidateCache: snapCandidateCache,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        let requestedProposal = SubtitleSegmentMergeProposal.resolveForDrag(
            from: source,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            targetFrame: requestedSnapFeedback?.snapFrame ?? smoothedTargetFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames,
            dragContext: boundaryDragContext,
            realRowsContext: boundaryDragRealRowsContext,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep,
            targetFrameIsAlreadySnapped: true
        )
        let requestedPauseSignature = boundaryDragPauseSignature(
            segmentID: segmentID,
            edge: edge,
            requestedFrame: smoothedTargetFrame,
            proposal: requestedProposal,
            snapFeedback: requestedSnapFeedback
        )
        let effectiveTargetFrame = pausedBoundaryDragTargetFrame(
            requestedFrame: smoothedTargetFrame,
            pauseSignature: requestedPauseSignature
        )
        let resolvedSnapFeedback = effectiveTargetFrame == smoothedTargetFrame
            ? requestedSnapFeedback
            : SubtitleBoundarySnapFeedback.resolve(
                from: source,
                segmentID: segmentID,
                edge: edge,
                behavior: behavior,
                requestedFrame: effectiveTargetFrame,
                fps: videoState.normalizedFPS,
                totalFrames: totalFrames,
                playheadFrame: playheadFrame,
                speechRanges: speechRanges,
                cutCandidates: cutCandidates,
                context: boundaryDragContext,
                candidateCache: snapCandidateCache,
                enableMagnetSnapping: enableMagnetSnapping,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep
            )
        let adjustedTargetFrame = resolvedSnapFeedback?.snapFrame ?? effectiveTargetFrame
        let singleGapLookupStarted = ProcessInfo.processInfo.systemUptime
        let singleGapAttachmentFrame = Self.singleGapAttachmentFrameIfNearOneGapClose(
            source: source,
            segmentID: segmentID,
            edge: edge,
            requestedFrame: adjustedTargetFrame,
            fps: videoState.normalizedFPS,
            context: boundaryDragContext,
            enableMagnetSnapping: enableMagnetSnapping
        )
        recordBoundarySingleGapAttachmentLookup(startedAt: singleGapLookupStarted)
        let previewTargetFrame = singleGapAttachmentFrame ?? adjustedTargetFrame
        activeBoundaryDragFrame = previewTargetFrame
        // Deletion/overwrite popups are only for real overwritten subtitle
        // segments. A zero-or-one-gap attachment must preview as a plain snap.
        let proposal: SubtitleSegmentMergeProposal?
        if singleGapAttachmentFrame != nil {
            proposal = nil
        } else if previewTargetFrame == smoothedTargetFrame {
            proposal = requestedProposal
        } else {
            proposal = SubtitleSegmentMergeProposal.resolveForDrag(
                from: source,
                segmentID: segmentID,
                edge: edge,
                behavior: behavior,
                targetFrame: previewTargetFrame,
                fps: videoState.normalizedFPS,
                totalFrames: totalFrames,
                dragContext: boundaryDragContext,
                realRowsContext: boundaryDragRealRowsContext,
                enableMagnetSnapping: enableMagnetSnapping,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep,
                targetFrameIsAlreadySnapped: true
            )
        }
        let adjustedFrameRangesStarted = ProcessInfo.processInfo.systemUptime
        let adjustedFrameRanges = SubtitleBoundaryAdjustment.adjustedFrameRangeDelta(
            from: source,
            segmentID: segmentID,
            edge: edge,
            targetFrame: previewTargetFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames,
            playheadFrame: playheadFrame,
            behavior: behavior,
            context: boundaryDragContext,
            // The preview target has already passed the session-level candidate
            // cache above. Re-running the full 2N candidate scan here made each
            // 1,000-subtitle drag tick miss the 120-Hz budget.
            enableMagnetSnapping: false,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        recordBoundaryAdjustedFrameRanges(startedAt: adjustedFrameRangesStarted)
        let previewFrameRanges = SubtitleSegmentMergeProposal.previewDeltaRestoringCoveredSegment(
            proposal: proposal,
            previewDelta: adjustedFrameRanges
        )
        if behavior == .singleEdgeMove {
            let previewRange = previewFrameRanges[segmentID]
            let wholeSegmentCursorStarted = ProcessInfo.processInfo.systemUptime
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
                context: boundaryDragContext,
                enableMagnetSnapping: enableMagnetSnapping
            )
            recordBoundaryWholeSegmentCursorLookup(startedAt: wholeSegmentCursorStarted)
            activeBoundaryDragFrame = insertionCursorPreview.frame
            applySegmentMoveInsertionCursorFrame(insertionCursorPreview.frame)
            applySegmentMoveInsertionCursorRange(insertionCursorPreview.range)
        }
        if behavior == .singleEdgeMove,
           let movingRange = previewFrameRanges[segmentID]
                ?? boundaryDragRealRowsContext?.ranges[segmentID]
                ?? boundaryDragContext?.ranges[segmentID] {
            let overwriteResolution = subtitleSegmentUXController
                .updateOverwriteSweep(
                    targetRange: movingRange
                )
            activeOverwriteSweepResolution = overwriteResolution
            updateBoundaryMergePreview(overwriteResolution.proposal)
        } else {
            activeOverwriteSweepResolution = nil
            updateBoundaryMergePreview(proposal)
        }
        let resolvedDisplaySnapFeedback = previewTargetFrame == adjustedTargetFrame && resolvedSnapFeedback != nil
            ? resolvedSnapFeedback
            : SubtitleBoundarySnapFeedback.resolve(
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
                cutCandidates: cutCandidates,
                context: boundaryDragContext,
                candidateCache: snapCandidateCache,
                enableMagnetSnapping: enableMagnetSnapping,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep
            )
        let displaySnapFeedback = resolvedDisplaySnapFeedback
            ?? singleGapAttachmentFrame.map { attachmentFrame in
                SubtitleBoundarySnapFeedback(
                    segmentID: segmentID,
                    edge: edge,
                    behavior: behavior,
                    snapFrame: attachmentFrame,
                    candidateKind: "subtitle"
                )
            }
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
        // Cheap change-detection signature: hash the same components the
        // diagnostic line depends on instead of building a 9-part joined String
        // (incl. UUID->String idList) every tick. A diagnostic line is still
        // emitted only when this value changes; a rare hash collision merely
        // suppresses a single line, which is acceptable here.
        var signatureHasher = Hasher()
        signatureHasher.combine(behavior.rawValue)
        signatureHasher.combine(Self.diagnosticFrameBucket(smoothedTargetFrame))
        signatureHasher.combine(Self.diagnosticFrameBucket(previewTargetFrame))
        signatureHasher.combine(singleGapAttachmentFrame ?? -1)
        signatureHasher.combine(segmentMoveInsertionCursorFrame ?? -1)
        signatureHasher.combine(segmentMoveInsertionCursorRange?.startFrame ?? -1)
        signatureHasher.combine(segmentMoveInsertionCursorRange?.endFrame ?? -1)
        signatureHasher.combine(displaySnapFeedback?.candidateKind ?? "")
        signatureHasher.combine(displaySnapFeedback?.snapFrame ?? -1)
        if let proposal {
            signatureHasher.combine(true)
            signatureHasher.combine(proposal.target.rawValue)
            signatureHasher.combine(proposal.coveredSegmentIDs.count)
            for coveredID in proposal.coveredSegmentIDs {
                signatureHasher.combine(coveredID)
            }
        } else {
            signatureHasher.combine(false)
        }
        let signature = String(signatureHasher.finalize())
        if signature != lastBoundaryDragDiagnosticSignature {
            lastBoundaryDragDiagnosticSignature = signature
            var fields = baseBoundaryDragFields(
                segmentID: segmentID,
                edge: edge,
                behavior: behavior,
                source: source,
                fps: videoState.normalizedFPS,
                totalFrames: totalFrames,
                context: boundaryDragContext
            )
            fields["raw_target_frame"] = .int(targetFrame)
            fields["smoothed_target_frame"] = .int(smoothedTargetFrame)
            fields["effective_target_frame"] = .int(effectiveTargetFrame)
            fields["adjusted_target_frame"] = .int(adjustedTargetFrame)
            fields["preview_target_frame"] = .int(previewTargetFrame)
            fields["playhead_frame"] = .int(playheadFrame)
            fields["single_gap_attachment_frame"] = .int(singleGapAttachmentFrame ?? -1)
            fields["enable_magnet_snapping"] = .bool(enableMagnetSnapping)
            fields["magnet_snapping_strength_step"] = .int(magnetSnappingStrengthStep)
            fields["cut_candidate_count"] = .int(cutCandidates.count)
            fields["cut_exact_candidate_count"] = .int(cutCandidates.exactCount)
            fields["cut_detected_candidate_count"] = .int(cutCandidates.detectedCount)
            fields.merge(boundaryDragSnapCandidateCacheFields(), uniquingKeysWith: { _, new in new })
            fields["drag_time_decode_count"] = .int(0)
            fields["drag_time_analysis_count"] = .int(0)
            fields["active_boundary_drag_frame"] = .int(activeBoundaryDragFrame ?? -1)
            fields["segment_move_cursor_frame"] = .int(segmentMoveInsertionCursorFrame ?? -1)
            fields.merge(AutomationLogger.rangeFields(prefix: "segment_move_cursor_range", range: segmentMoveInsertionCursorRange), uniquingKeysWith: { _, new in new })
            fields.merge(AutomationLogger.rangeFields(prefix: "preview_range", range: previewFrameRanges[segmentID]), uniquingKeysWith: { _, new in new })
            fields.merge(AutomationLogger.snapFields(prefix: "resolved_snap", feedback: resolvedSnapFeedback), uniquingKeysWith: { _, new in new })
            fields.merge(AutomationLogger.snapFields(prefix: "display_snap", feedback: displaySnapFeedback), uniquingKeysWith: { _, new in new })
            fields.merge(AutomationLogger.proposalFields(prefix: "requested_proposal", proposal: requestedProposal), uniquingKeysWith: { _, new in new })
            fields.merge(AutomationLogger.proposalFields(prefix: "proposal", proposal: proposal), uniquingKeysWith: { _, new in new })
            AutomationLogger.shared.log("subtitle_boundary_drag_preview_updated", fields: fields)
        }
        let previewRangesChanged =
            previewFrameRanges != boundaryDragPreviewFrameRanges
        if previewRangesChanged {
            recordBoundaryPreviewFrameRangesChanged()
            recordBoundaryDragPreviewSchedule(rangeCount: previewFrameRanges.count)
        }
        // The visible preview is an input-frame contract, not a display-clock
        // optimization. Publish before this main-actor input callback returns;
        // the clock remains only as the terminal-sample buffer used on release.
        applyBoundaryPreviewFrameRanges(previewFrameRanges)
        if previewRangesChanged {
            dragPreviewClock.scheduleBoundaryFrameRanges(previewFrameRanges)
        }
    }

    /// Records a raw handle target frame this drag previewed. The release guard
    /// below can only commit inside the span these samples covered.
    func recordBoundaryDragRawTargetFrame(_ frame: Int) {
        lastBoundaryDragRawTargetFrame = frame
        guard let span = boundaryDragRawTargetFrameSpan else {
            boundaryDragRawTargetFrameSpan = frame...frame
            return
        }
        boundaryDragRawTargetFrameSpan = min(span.lowerBound, frame)...max(span.upperBound, frame)
    }

    /// 5% of the timeline: far wider than any single input frame of finger
    /// travel at any zoom, so only a gross discontinuity ever fails closed.
    static func boundaryDragReleaseToleranceFrames(totalFrames: Int) -> Int {
        max(60, max(0, totalFrames) / 20)
    }

    func finishBoundaryDrag(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior,
        targetFrame requestedTargetFrame: Int,
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState,
        totalFrames: Int,
        speechRanges: [WaveformSpeechRange] = [],
        cutCandidates: TimelineCutBoundaryCandidateStore = .empty,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = 0
    ) {
        // Build 663 fail-closed release: the drag may only commit a frame it
        // previewed. A release sample resolved against a different coordinate
        // space lands far outside that span and is replaced by the last frame
        // the user actually saw, with the substitution recorded.
        let releaseGuard = SubtitleBoundaryDragCoordinateContinuityPolicy.committedFrame(
            releaseFrame: requestedTargetFrame,
            lastAcceptedPreviewFrame: lastBoundaryDragRawTargetFrame,
            previewRange: boundaryDragRawTargetFrameSpan,
            toleranceFrames: Self.boundaryDragReleaseToleranceFrames(totalFrames: totalFrames)
        )
        let targetFrame = releaseGuard.frame
        if releaseGuard.didFailClosed {
            logBoundaryDragDecision(
                "subtitle_boundary_drag_release_out_of_preview_range",
                segmentID: segmentID,
                edge: edge,
                behavior: behavior,
                source: boundaryDragOriginalSubtitles ?? subtitles,
                videoState: videoState,
                totalFrames: totalFrames,
                extra: [
                    "reason": .string("release_frame_outside_preview_range"),
                    "requested_target_frame": .int(requestedTargetFrame),
                    "committed_target_frame": .int(targetFrame),
                    "preview_range_start_frame": .int(
                        boundaryDragRawTargetFrameSpan?.lowerBound ?? -1
                    ),
                    "preview_range_end_frame": .int(
                        boundaryDragRawTargetFrameSpan?.upperBound ?? -1
                    ),
                    "release_tolerance_frames": .int(
                        Self.boundaryDragReleaseToleranceFrames(totalFrames: totalFrames)
                    )
                ]
            )
        }
        let smoothedTargetFrame = boundaryDragFrameSmoother.filteredFrame(targetFrame)
        let playheadFrame = FrameClockSync.clampedFrame(videoState.currentFrame, totalFrames: totalFrames)
        let source = boundaryDragOriginalSubtitles ?? subtitles
        if behavior == .pairedBoundary,
           !SubtitleBoundaryAdjustment.isAttachedBoundary(
                from: source,
                segmentID: segmentID,
                edge: edge,
                fps: videoState.normalizedFPS,
                context: boundaryDragContext
           ) {
            logBoundaryDragDecision(
                "subtitle_boundary_drag_release_rejected",
                segmentID: segmentID,
                edge: edge,
                behavior: behavior,
                source: source,
                videoState: videoState,
                totalFrames: totalFrames,
                extra: [
                    "reason": .string("paired_boundary_detached"),
                    "raw_target_frame": .int(targetFrame),
                    "smoothed_target_frame": .int(smoothedTargetFrame)
                ]
            )
            callbacks?.onCancelSubtitleBoundaryDrag()
            clearBoundaryDragPreview()
            return
        }
        let snapCandidateCache = resolvedBoundaryDragSnapCandidateCache(
            enableMagnetSnapping: enableMagnetSnapping,
            source: source,
            fps: videoState.normalizedFPS,
            totalFrames: max(totalFrames, playheadFrame),
            excluding: segmentID,
            playheadFrame: playheadFrame,
            speechRanges: speechRanges,
            cutCandidates: cutCandidates
        )
        let requestedSnapFeedback = SubtitleBoundarySnapFeedback.resolve(
            from: source,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            requestedFrame: smoothedTargetFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames,
            playheadFrame: playheadFrame,
            speechRanges: speechRanges,
            cutCandidates: cutCandidates,
            context: boundaryDragContext,
            candidateCache: snapCandidateCache,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        let requestedProposal = SubtitleSegmentMergeProposal.resolveForDrag(
            from: source,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            targetFrame: requestedSnapFeedback?.snapFrame ?? smoothedTargetFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames,
            dragContext: boundaryDragContext,
            realRowsContext: boundaryDragRealRowsContext,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep,
            targetFrameIsAlreadySnapped: true
        )
        let requestedPauseSignature = boundaryDragPauseSignature(
            segmentID: segmentID,
            edge: edge,
            requestedFrame: smoothedTargetFrame,
            proposal: requestedProposal,
            snapFeedback: requestedSnapFeedback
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
            cutCandidates: cutCandidates,
            context: boundaryDragContext,
            candidateCache: snapCandidateCache,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        let adjustedTargetFrame = resolvedSnapFeedback?.snapFrame ?? effectiveTargetFrame
        let singleGapAttachmentFrame = Self.singleGapAttachmentFrameIfNearOneGapClose(
            source: source,
            segmentID: segmentID,
            edge: edge,
            requestedFrame: targetFrame,
            fps: videoState.normalizedFPS,
            context: boundaryDragContext,
            enableMagnetSnapping: enableMagnetSnapping
        )
        let correctedTargetFrame = Self.correctedBoundaryDragFinishFrame(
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
            cutCandidates: cutCandidates,
            dragContext: boundaryDragContext,
            realRowsContext: boundaryDragRealRowsContext,
            candidateCache: snapCandidateCache,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        var finalTargetFrame = singleGapAttachmentFrame ?? correctedTargetFrame
        var finalTargetSource = singleGapAttachmentFrame == nil ? "corrected" : "single_gap_attachment"
        // [STRICT CONTRACT - DO NOT MODIFY WITHOUT CAUTION]
        // 자막 전체 이동 모드(singleEdgeMove) 릴리즈 시, 
        // 최종 targetStartFrame 결정은 raw finger frame이 아니라 
        // 화면에 표시한 segmentMoveInsertionCursorFrame을 그대로 source of truth로 활용합니다.
        // 이를 임의로 preview startFrame 등으로 강제 매핑할 경우 리오더링 및 이동 시 심각한 오차가 유발될 수 있습니다.
        if behavior == .singleEdgeMove,
           let cursorRange = segmentMoveInsertionCursorRange {
            finalTargetFrame = edge == .start ? cursorRange.startFrame : cursorRange.endFrame
            finalTargetSource = "segment_move_cursor_range"
        } else if behavior == .singleEdgeMove,
                  let insertionCursorFrame = segmentMoveInsertionCursorFrame {
            finalTargetFrame = insertionCursorFrame
            finalTargetSource = "segment_move_cursor_frame"
        }
        // Deletion/overwrite popups are only for real overwritten subtitle
        // segments. When the release lands on a zero-or-one-gap attachment
        // (finalTargetFrame == the neighbouring real subtitle boundary), the
        // drag must finish as a plain snap-extend — never a 덮치기/overwrite
        // proposal. This
        // mirrors the preview path's `singleGapAttachmentFrame == nil` gating
        // so preview and release agree.
        let usesSingleGapAttachment =
            singleGapAttachmentFrame != nil && finalTargetSource == "single_gap_attachment"
        let standardReleaseProposal = usesSingleGapAttachment
            ? nil
            : SubtitleSegmentMergeProposal.resolveForDrag(
                from: source,
                segmentID: segmentID,
                edge: edge,
                behavior: behavior,
                targetFrame: finalTargetFrame,
                fps: videoState.normalizedFPS,
                totalFrames: totalFrames,
                dragContext: boundaryDragContext,
                realRowsContext: boundaryDragRealRowsContext,
                enableMagnetSnapping: enableMagnetSnapping,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep,
                targetFrameIsAlreadySnapped: true
            )
        let overwriteCommitPlan: SubtitleSegmentUXCommitPlan? = {
            guard behavior == .singleEdgeMove else { return nil }
            let sourceRange = boundaryDragRealRowsContext?.ranges[segmentID]
                ?? boundaryDragContext?.ranges[segmentID]
            let targetRange = segmentMoveInsertionCursorRange
                ?? boundaryDragPreviewFrameRanges?[segmentID]
                ?? sourceRange
            guard let targetRange else { return nil }
            return subtitleSegmentUXController.endOverwriteSweep(
                targetRange: targetRange
            )
        }()
        let releaseProposal: SubtitleSegmentMergeProposal? = {
            guard let overwriteCommitPlan else {
                return standardReleaseProposal
            }
            switch overwriteCommitPlan {
            case let .requestOverwriteConfirmation(proposal, seams, _):
                activeOverwriteSweepResolution = SubtitleOverwriteSweepResolution(
                    proposal: proposal,
                    crossedSegmentIDs: proposal.coveredSegmentIDs,
                    crossedBoundaryFrames: seams
                )
                return proposal
            case .unchanged, .applyMove:
                activeOverwriteSweepResolution = .empty
                return nil
            }
        }()
        var fields = baseBoundaryDragFields(
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            source: source,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames,
            context: boundaryDragContext
        )
        fields["raw_target_frame"] = .int(targetFrame)
        fields["smoothed_target_frame"] = .int(smoothedTargetFrame)
        fields["effective_target_frame"] = .int(effectiveTargetFrame)
        fields["adjusted_target_frame"] = .int(adjustedTargetFrame)
        fields["corrected_target_frame"] = .int(correctedTargetFrame)
        fields["final_target_frame"] = .int(finalTargetFrame)
        fields["final_target_source"] = .string(finalTargetSource)
        fields["playhead_frame"] = .int(playheadFrame)
        fields["single_gap_attachment_frame"] = .int(singleGapAttachmentFrame ?? -1)
        fields["enable_magnet_snapping"] = .bool(enableMagnetSnapping)
        fields["magnet_snapping_strength_step"] = .int(magnetSnappingStrengthStep)
        fields["cut_candidate_count"] = .int(cutCandidates.count)
        fields["cut_exact_candidate_count"] = .int(cutCandidates.exactCount)
        fields["cut_detected_candidate_count"] = .int(cutCandidates.detectedCount)
        fields.merge(boundaryDragSnapCandidateCacheFields(), uniquingKeysWith: { _, new in new })
        fields["drag_time_decode_count"] = .int(0)
        fields["drag_time_analysis_count"] = .int(0)
        fields["segment_move_cursor_frame"] = .int(segmentMoveInsertionCursorFrame ?? -1)
        fields.merge(AutomationLogger.rangeFields(prefix: "segment_move_cursor_range", range: segmentMoveInsertionCursorRange), uniquingKeysWith: { _, new in new })
        fields.merge(AutomationLogger.snapFields(prefix: "resolved_snap", feedback: resolvedSnapFeedback), uniquingKeysWith: { _, new in new })
        fields.merge(AutomationLogger.proposalFields(prefix: "requested_proposal", proposal: requestedProposal), uniquingKeysWith: { _, new in new })
        fields.merge(AutomationLogger.proposalFields(prefix: "release_proposal", proposal: releaseProposal), uniquingKeysWith: { _, new in new })
        fields["is_overwrite_triggered"] = .bool(releaseProposal?.allowsOverwrite ?? false)
        fields["overwritten_segment_ids"] = .string(AutomationLogger.idList(releaseProposal?.coveredSegmentIDs ?? []))
        fields["result"] = .string(releaseProposal == nil ? "finish_requested" : "merge_popup_requested")
        AutomationLogger.shared.log("subtitle_boundary_drag_release_resolved", fields: fields)
        if let proposal = releaseProposal {
            let protectedPopupDelta = subtitleSegmentUXController.latestDelta
            let overwriteBoundaryFrames =
                activeOverwriteSweepResolution?.crossedBoundaryFrames ?? []
            let sourceGhostFrameRanges: [UUID: SubtitleBoundaryFrameRange] =
                (boundaryDragRealRowsContext?.ranges[proposal.draggedSegmentID])
                    .map { [proposal.draggedSegmentID: $0] } ?? [:]
            callbacks?.onCancelSubtitleBoundaryDrag()
            activeBoundaryDragFrame = nil
            emitBoundaryAdjustmentSummary(status: "merge_proposal_requested")
            // The popup handoff is one 240 Hz surface transition. Do not first
            // paint a canonical cancelled frame and then repaint the identical
            // geometry with merge emphasis inside the same release callback.
            clearBoundaryDragPreview(publishesLiveCancellation: false)
            // The popup owns the next decision. Restore canonical geometry but
            // keep the covered real subtitle highlighted synchronously; never
            // let a later SwiftUI sheet transaction be the first indication
            // that an overwrite is pending.
            _ = livePresentationCoordinator?.publishLive(
                phase: .mergeProposal,
                visualKind: .segmentMove,
                frameRanges: [
                    proposal.draggedSegmentID: SubtitleBoundaryFrameRange(
                        startFrame: proposal.proposedStartFrame,
                        endFrame: proposal.proposedEndFrame
                    )
                ],
                sourceGhostFrameRanges: sourceGhostFrameRanges,
                overwriteBoundaryFrames: overwriteBoundaryFrames,
                selectedSegmentID: proposal.draggedSegmentID,
                movingSegmentID: proposal.draggedSegmentID,
                mergePreviewSegmentIDs: Set(
                    proposal.coveredSegmentIDs + [proposal.draggedSegmentID]
                ),
                sharpSegmentIDs:
                    protectedPopupDelta?.sharpSegmentIDs
                    ?? [proposal.draggedSegmentID],
                dimmedSegmentIDs:
                    protectedPopupDelta?.dimmedSegmentIDs
                    ?? Set(proposal.coveredSegmentIDs)
            )
            if let overwriteCommitPlan {
                callbacks?.onApplySubtitleSegmentUXCommitPlan(
                    overwriteCommitPlan,
                    edge
                )
            } else {
                callbacks?.onRequestSubtitleMergeProposal(proposal)
            }
            return
        }
        // Publish UIKit's terminal sample before the model commit. SwiftUI may
        // not present the resulting subtitle revision until the next render
        // transaction, so this exact preview bridges that gap without ever
        // showing the previous duration again.
        dragPreviewClock.flushBoundaryFrameRanges()
        boundaryCommitPreviewAwaitingModel = true
        // The model's `subtitles` observer publishes a committed retained
        // packet inline.  Remember the preceding revision so this release can
        // drop its terminal preview as soon as that exact packet has reached
        // every mounted surface, rather than waiting for SwiftUI's later
        // `onChange(of: subtitles)` reconciliation.
        let committedRevisionBeforeRelease =
            livePresentationCoordinator?.latestCommittedPresentation?.revision
        if let overwriteCommitPlan {
            callbacks?.onApplySubtitleSegmentUXCommitPlan(
                overwriteCommitPlan,
                edge
            )
        } else if behavior == .singleEdgeMove {
            callbacks?.onCancelSubtitleBoundaryDrag()
            AutomationLogger.shared.log(
                "subtitle_overwrite_sweep_release_rejected",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "edge": .string(edge.rawValue),
                    "reason": .string("missing_commit_plan"),
                    "status": .string("rejected")
                ]
            )
        } else {
            callbacks?.onFinishSubtitleBoundaryDrag(
                segmentID,
                edge,
                behavior,
                finalTargetFrame
            )
        }
        activeBoundaryDragFrame = nil
        emitBoundaryAdjustmentSummary(status: "finished")
        let committedRevisionAfterRelease =
            livePresentationCoordinator?.latestCommittedPresentation?.revision
        let didPublishCommittedRevision: Bool
        switch (committedRevisionBeforeRelease, committedRevisionAfterRelease) {
        case let (.some(before), .some(after)):
            didPublishCommittedRevision = after > before
        case (.none, .some):
            didPublishCommittedRevision = true
        default:
            didPublishCommittedRevision = false
        }
        // A coordinator-backed release either publishes its canonical packet
        // before this callback returns or did not commit at all. In the latter
        // case (unchanged/safely rejected plan), restore canonical pixels
        // immediately instead of leaving a terminal preview for a later,
        // unrelated SwiftUI transaction.
        if livePresentationCoordinator != nil && !didPublishCommittedRevision {
            clearBoundaryDragPreview()
        } else {
            clearBoundaryDragPreview(preservingTerminalPreview: true)
            completeCommittedBoundaryPreviewIfNeeded(
                requiringRevisionAfter: committedRevisionBeforeRelease
            )
        }
    }

    func clearBoundaryDragPreview(
        preservingTerminalPreview: Bool = false,
        publishesLiveCancellation: Bool = true
    ) {
        let previousDragKey = activeBoundaryDragKey
        let previousSegmentMoveKey = activeSegmentMoveDragKey
        let previousSelectionMoveKey = activeSelectionMoveDragKey
        let hadPreviewState = activeBoundaryDragKey != nil
            || activeBoundaryMergePreview != nil
            || activeBoundarySnapFeedback != nil
            || activeBoundaryDragFrame != nil
            || boundaryDragPreviewFrameRanges != nil
            || segmentMoveInsertionCursorFrame != nil
            || segmentMoveInsertionCursorRange != nil
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeBoundaryDragKey = nil
            activeBoundaryMergePreview = nil
            activeBoundarySnapFeedback = nil
            activeBoundaryDragFrame = nil
            boundaryDragOriginalSubtitles = nil
            if !preservingTerminalPreview {
                boundaryDragPreviewFrameRanges = nil
                clearLiveWholeSegmentMoveReplacementSegmentIDs()
            }
            boundaryDragContext = nil
            boundaryDragRealRowsContext = nil
            boundaryDragSnapCandidateCache = nil
            segmentMoveInsertionCursorFrame = nil
            segmentMoveInsertionCursorRange = nil
            lastBoundaryDragDiagnosticSignature = nil
            boundaryMergePauseSignature = nil
            boundaryMergePauseFrame = nil
            boundaryMergePauseUntil = nil
            boundaryDragRawTargetFrameSpan = nil
            lastBoundaryDragRawTargetFrame = nil
        }
        subtitleSegmentUXController.cancel()
        activeOverwriteSweepResolution = nil
        lastPublishedLiveVisualKind = .none
        lastPublishedLiveBoundaryEdge = nil
        lastPublishedLiveSelectedSegmentID = nil
        lastPublishedLiveMovingSegmentID = nil
        lastPublishedLiveMergePreviewSegmentIDs = []
        lastPublishedSourceGhostFrameRanges = [:]
        lastPublishedOverwriteBoundaryFrames = []
        lastPublishedSharpSegmentIDs = []
        lastPublishedDimmedSegmentIDs = []
        if !preservingTerminalPreview {
            boundaryCommitPreviewAwaitingModel = false
            dragPreviewClock.clearBoundaryFrameRanges()
            if publishesLiveCancellation {
                let selectedSegmentID = dragSegmentID(from: previousDragKey)
                    ?? dragSegmentID(from: previousSegmentMoveKey)
                    ?? dragSegmentID(from: previousSelectionMoveKey)
                lastPublishedLiveSelectedSegmentID = selectedSegmentID
                _ = livePresentationCoordinator?.publishLive(
                    phase: .cancelled,
                    frameRanges: [:],
                    selectedSegmentID: selectedSegmentID
                )
            }
        }
        dragPreviewClock.endInteraction()
        boundaryDragFrameSmoother.reset()
        guard hadPreviewState else { return }
        emitBoundaryAdjustmentSummary(status: "cleared")
        AutomationLogger.shared.log(
            "subtitle_boundary_drag_preview_cleared",
            fields: [
                "previous_boundary_drag_key": .string(previousDragKey ?? ""),
                "previous_segment_move_key": .string(previousSegmentMoveKey ?? ""),
                "previous_selection_move_key": .string(previousSelectionMoveKey ?? ""),
                "status": .string("ok")
            ]
        )
    }

    /// Clears a terminal drag preview only after the committed subtitle array
    /// has reached the view. Until then the preview is the newest visible truth.
    func completeCommittedBoundaryPreviewIfNeeded(
        requiringRevisionAfter precedingRevision: Int? = nil
    ) {
        guard boundaryCommitPreviewAwaitingModel else { return }
        let terminalRanges = boundaryDragPreviewFrameRanges ?? [:]
        let latestPresentation =
            livePresentationCoordinator?.latestCommittedPresentation
        // A terminal preview may disappear only once the canonical packet was
        // synchronously accepted by every mounted retained surface.  This is
        // deliberately independent of SwiftUI reconciliation: the coordinator
        // is the input-callback publication authority, while SwiftUI can arrive
        // hundreds of milliseconds later under a busy editor tree.
        guard let latestPresentation,
              latestPresentation.allMountedConsumersApplied,
              precedingRevision.map({ latestPresentation.revision > $0 }) ?? true
        else {
            return
        }
        let mismatchIDs = terminalRanges.keys.filter { segmentID in
            latestPresentation.frameRange(for: segmentID)
                != terminalRanges[segmentID]
        }.sorted { $0.uuidString < $1.uuidString }
        boundaryCommitPreviewAwaitingModel = false
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            boundaryDragPreviewFrameRanges = nil
            clearLiveWholeSegmentMoveReplacementSegmentIDs()
        }
        dragPreviewClock.clearBoundaryFrameRanges()
        AutomationLogger.shared.log(
            "subtitle_boundary_commit_preview_reconciled",
            fields: [
                "mutation_id":
                    .string(latestPresentation.mutationID),
                "subtitles_revision":
                    .int(latestPresentation.revision),
                "terminal_preview_range_count":
                    .int(terminalRanges.count),
                "terminal_preview_segment_ids": .string(
                    terminalRanges.keys
                        .sorted { $0.uuidString < $1.uuidString }
                        .prefix(8)
                        .map(\.uuidString)
                        .joined(separator: ",")
                ),
                "terminal_preview_matches_committed_packet":
                    .bool(mismatchIDs.isEmpty),
                "terminal_preview_mismatch_count": .int(mismatchIDs.count),
                "terminal_preview_mismatch_ids": .string(
                    mismatchIDs.prefix(8)
                        .map(\.uuidString)
                        .joined(separator: ",")
                ),
                "mounted_consumer_count":
                    .int(latestPresentation.consumerCount),
                "applied_consumer_count":
                    .int(latestPresentation.appliedConsumerCount),
                "all_mounted_consumers_applied": .bool(
                    latestPresentation.allMountedConsumersApplied
                ),
                "status": .string(
                    mismatchIDs.isEmpty
                        ? "committed_revision_presented"
                        : "committed_packet_replaced_terminal_preview"
                )
            ]
        )
    }

    func resolvedBoundaryDragSnapCandidateCache(
        enableMagnetSnapping: Bool,
        source: [SubtitleSegment],
        fps: Double,
        totalFrames: Int,
        excluding segmentID: UUID,
        playheadFrame: Int,
        speechRanges: [WaveformSpeechRange],
        cutCandidates: TimelineCutBoundaryCandidateStore
    ) -> SubtitleBoundarySnapCandidateCache? {
        guard enableMagnetSnapping else { return nil }
        if let cache = boundaryDragSnapCandidateCache {
            boundaryDragAdjustmentSummary?.recordSnapCandidateCacheReused(
                candidateCount: cache.candidates.count,
                cutCandidateCount: cache.cutCandidateCount
            )
            return cache
        }
        let cache = SubtitleBoundarySnapCandidateCache(
            subtitles: source,
            fps: fps,
            totalFrames: totalFrames,
            excluding: segmentID,
            playheadFrame: playheadFrame,
            speechRanges: speechRanges,
            cutCandidates: cutCandidates
        )
        boundaryDragSnapCandidateCache = cache
        boundaryDragAdjustmentSummary?.recordSnapCandidateCacheBuilt(
            candidateCount: cache.candidates.count,
            cutCandidateCount: cache.cutCandidateCount
        )
        return cache
    }

    func boundaryDragSnapCandidateCacheFields() -> [String: AutomationLogValue] {
        let cache = boundaryDragSnapCandidateCache
        let summary = boundaryDragAdjustmentSummary
        return [
            "snap_candidate_cache_owner": .string("boundary_drag_session"),
            "snap_candidate_cache_state": .string(cache == nil ? "disabled" : "session_snapshot"),
            "snap_candidate_cache_candidate_count": .int(cache?.candidates.count ?? 0),
            "snap_candidate_cache_build_count": .int(summary?.snapCandidateCacheBuildCount ?? 0),
            "snap_candidate_cache_reuse_count": .int(summary?.snapCandidateCacheReuseCount ?? 0),
            "snap_candidate_cache_cut_candidate_count": .int(
                summary?.snapCandidateCacheCutCandidateCount ?? 0
            )
        ]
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
        context: SubtitleBoundaryDragContext? = nil,
        enableMagnetSnapping: Bool
    ) -> (frame: Int, range: SubtitleBoundaryFrameRange?) {
        let sourceRows = context?.rows ?? source
        let segment = context?.rowIndexByID[segmentID].flatMap { index in
            sourceRows.indices.contains(index) ? sourceRows[index] : nil
        } ?? source.first(where: { $0.id == segmentID })
        guard let segment else {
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
        let sourceFrameRanges = context?.ranges
            ?? SubtitleBoundaryAdjustment.frameRangesByID(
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
                    includingGapRows: false,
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

    /// A handle lost its trim without a release. Only the session that handle
    /// owns is cancelled, so a reset from another handle leaves it alone.
    func cancelInterruptedBoundaryDrag(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge
    ) {
        guard activeBoundaryDragKey?.hasPrefix(
            "\(segmentID.uuidString)-\(edge.rawValue)-"
        ) == true else { return }
        cancelBoundaryDrag()
    }

    func cancelBoundaryDrag() {
        AutomationLogger.shared.log(
            "subtitle_boundary_drag_session_cancelled",
            fields: [
                "active_boundary_drag_key": .string(activeBoundaryDragKey ?? ""),
                "active_segment_move_key": .string(activeSegmentMoveDragKey ?? ""),
                "active_selection_move_key": .string(activeSelectionMoveDragKey ?? ""),
                "status": .string("ok")
            ]
        )
        callbacks?.onCancelSubtitleBoundaryDrag()
        activeBoundaryDragFrame = nil
        emitBoundaryAdjustmentSummary(status: "cancelled")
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
        context: SubtitleBoundaryDragContext? = nil,
        enableMagnetSnapping: Bool = true,
        snapDistance: Int = 4
    ) -> Int? {
        guard enableMagnetSnapping else { return nil }
        let rows = context?.rows ?? SubtitleTimelineRows.renumber(source)
        let ranges = context?.ranges
            ?? SubtitleBoundaryAdjustment.frameRangesByID(
                from: rows,
                fps: FrameClockSync.normalizeFPS(fps)
            )
        guard let index = context?.rowIndexByID[segmentID]
            ?? rows.firstIndex(where: { $0.id == segmentID && !$0.isGap }),
              !rows[index].isGap,
              let currentRange = ranges[segmentID] else {
            return nil
        }

        switch edge {
        case .start:
            guard let previousRealIndex = rows[..<index].lastIndex(where: { !$0.isGap }),
                  let previousRange = ranges[rows[previousRealIndex].id],
                  previousRange.endFrame <= currentRange.startFrame else {
                return nil
            }
            let gapRows = rows[(previousRealIndex + 1)..<index].filter(\.isGap)
            guard gapRows.count <= 1 else { return nil }
            let attachmentFrame = previousRange.endFrame
            let isNearAttachmentBoundary = abs(requestedFrame - attachmentFrame) <= snapDistance
            return isNearAttachmentBoundary ? attachmentFrame : nil

        case .end:
            guard let nextRealIndex = rows[(index + 1)...].firstIndex(where: { !$0.isGap }),
                  let nextRange = ranges[rows[nextRealIndex].id],
                  nextRange.startFrame >= currentRange.endFrame else {
                return nil
            }
            let gapRows = rows[(index + 1)..<nextRealIndex].filter(\.isGap)
            guard gapRows.count <= 1 else { return nil }
            let attachmentFrame = nextRange.startFrame
            let isNearAttachmentBoundary = abs(requestedFrame - attachmentFrame) <= snapDistance
            return isNearAttachmentBoundary ? attachmentFrame : nil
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
        cutCandidates: TimelineCutBoundaryCandidateStore = .empty,
        dragContext: SubtitleBoundaryDragContext? = nil,
        realRowsContext: SubtitleBoundaryDragContext? = nil,
        candidateCache: SubtitleBoundarySnapCandidateCache? = nil,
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
                dragContext: dragContext,
                realRowsContext: realRowsContext,
                enableMagnetSnapping: enableMagnetSnapping,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep,
                targetFrameIsAlreadySnapped: true
              ) != nil else {
            return candidateTargetFrame
        }

        if let singleGapAttachmentFrame = singleGapAttachmentFrameIfNearOneGapClose(
            source: source,
            segmentID: segmentID,
            edge: edge,
            requestedFrame: rawTargetFrame,
            fps: fps,
            context: dragContext,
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
            cutCandidates: cutCandidates,
            context: dragContext,
            candidateCache: candidateCache,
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
            dragContext: dragContext,
            realRowsContext: realRowsContext,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep,
            targetFrameIsAlreadySnapped: true
        )

        // Do not let drag smoothing keep a stale overwrite proposal alive when
        // the user's actual release point only closes a single gap.
        return rawProposal == nil ? rawAdjustedTargetFrame : candidateTargetFrame
    }
}

private extension SubtitleFrameTrackGestureManager {
    func baseBoundaryDragFields(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior,
        source: [SubtitleSegment],
        fps: Double,
        totalFrames: Int,
        context: SubtitleBoundaryDragContext? = nil
    ) -> [String: AutomationLogValue] {
        let startedAt = ProcessInfo.processInfo.systemUptime
        let rows = context?.rows ?? SubtitleTimelineRows.renumber(source)
        let ranges: [UUID: SubtitleBoundaryFrameRange]
        if let context {
            ranges = context.ranges
        } else {
            let frameRangesStarted = ProcessInfo.processInfo.systemUptime
            ranges = SubtitleBoundaryAdjustment.frameRangesByID(from: rows, fps: fps)
            recordBoundaryFrameRangesByID(startedAt: frameRangesStarted)
        }
        let segment = context?.rowIndexByID[segmentID].flatMap { index in
            rows.indices.contains(index) ? rows[index] : nil
        } ?? source.first(where: { $0.id == segmentID })
        let sourceGapCount = boundaryDragAdjustmentSummary?.sourceGapCount
            ?? source.filter(\.isGap).count
        var fields: [String: AutomationLogValue] = [
            "segment_id": .string(segmentID.uuidString),
            "edge": .string(edge.rawValue),
            "behavior": .string(behavior.rawValue),
            "source_count": .int(source.count),
            "source_real_count": .int(source.count - sourceGapCount),
            "source_gap_count": .int(sourceGapCount),
            "fps": .double(fps),
            "total_frames": .int(totalFrames),
            "is_attached_boundary": .bool(SubtitleBoundaryAdjustment.isAttachedBoundary(
                from: rows,
                segmentID: segmentID,
                edge: edge,
                fps: fps,
                frameRanges: ranges,
                context: context
            ))
        ]
        fields.merge(
            AutomationLogger.segmentFields(prefix: "segment", segment: segment, fps: fps),
            uniquingKeysWith: { _, new in new }
        )
        fields.merge(
            AutomationLogger.rangeFields(prefix: "source_range", range: ranges[segmentID]),
            uniquingKeysWith: { _, new in new }
        )
        recordBoundaryBaseBoundaryFields(startedAt: startedAt)
        return fields
    }

    func recordBoundaryAdjustmentUpdate(enableMagnetSnapping: Bool) {
        boundaryDragAdjustmentSummary?.recordUpdate(enableMagnetSnapping: enableMagnetSnapping)
    }

    func recordBoundaryAdjustedFrameRanges(startedAt: TimeInterval) {
        boundaryDragAdjustmentSummary?.recordAdjustedFrameRanges(
            elapsedMS: (ProcessInfo.processInfo.systemUptime - startedAt) * 1_000
        )
    }

    func recordBoundaryFrameRangesByID(startedAt: TimeInterval) {
        boundaryDragAdjustmentSummary?.recordFrameRangesByID(
            elapsedMS: (ProcessInfo.processInfo.systemUptime - startedAt) * 1_000
        )
    }

    func recordBoundaryBaseBoundaryFields(startedAt: TimeInterval) {
        boundaryDragAdjustmentSummary?.recordBaseBoundaryFields(
            elapsedMS: (ProcessInfo.processInfo.systemUptime - startedAt) * 1_000
        )
    }

    func recordBoundarySingleGapAttachmentLookup(startedAt: TimeInterval) {
        boundaryDragAdjustmentSummary?.recordSingleGapAttachmentLookup(
            elapsedMS: (ProcessInfo.processInfo.systemUptime - startedAt) * 1_000
        )
    }

    func recordBoundaryWholeSegmentCursorLookup(startedAt: TimeInterval) {
        boundaryDragAdjustmentSummary?.recordWholeSegmentCursorLookup(
            elapsedMS: (ProcessInfo.processInfo.systemUptime - startedAt) * 1_000
        )
    }

    func recordBoundaryPreviewFrameRangesChanged() {
        boundaryDragAdjustmentSummary?.recordPreviewFrameRangesChanged()
    }

    func recordBoundaryDragPreviewSchedule(rangeCount: Int) {
        boundaryDragAdjustmentSummary?.recordDragPreviewSchedule(rangeCount: rangeCount)
    }

    func emitBoundaryAdjustmentSummary(status: String) {
        guard let summary = boundaryDragAdjustmentSummary else { return }
        boundaryDragAdjustmentSummary = nil
        AutomationLogger.shared.log(
            "nle_boundary_recomputation_summary",
            fields: summary.fields(status: status)
        )
    }

    func logBoundaryDragDecision(
        _ event: String,
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior,
        source: [SubtitleSegment],
        videoState: VideoPresentationState,
        totalFrames: Int,
        extra: [String: AutomationLogValue]
    ) {
        var fields = baseBoundaryDragFields(
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            source: source,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames
        )
        fields.merge(extra, uniquingKeysWith: { _, new in new })
        AutomationLogger.shared.log(event, fields: fields)
    }

    static func diagnosticFrameBucket(_ frame: Int) -> Int {
        frame / 5
    }
}

enum WholeSegmentMoveDirection {
    case left
    case right
}
