import Foundation
import Combine

private struct DirectTabTimingAdjustment {
    let rows: [SubtitleSegment]
    let changedSpan: ClosedRange<Int>
    let indexByID: [UUID: Int]
}

/// Release-only counterpart of the sparse boundary preview. The gesture
/// manager has already resolved snapping before this reaches the model, so a
/// normal trim only needs to write the changed rows back into the immutable
/// drag-begin array. Keeping this bounded avoids rebuilding and renumbering a
/// 1,000+ subtitle document just to commit one visible boundary.
private struct DirectBoundaryTimingAdjustment {
    let rows: [SubtitleSegment]
    let changedSpan: ClosedRange<Int>
}

// MARK: - Subtitle Boundary Drag & Segment Move Extension
extension ContentViewModel {
    func beginSubtitleBoundaryDrag(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior = .pairedBoundary
    ) {
        guard !whisperProgressivePlaceholderSegmentIDs.contains(segmentID) else { return }
        PerformanceInteractionIntervalRecorder.shared.begin(.drag)
        flushDeferredPlaybackTimelineCacheInvalidationIfNeeded(reason: "boundary_drag_started")
        flushDeferredPlayheadSnapCandidateRefreshIfNeeded(reason: "boundary_drag_started")
        selectedSubtitleID = segmentID
        let dragSource: [SubtitleSegment]
        let canonicalSource: [SubtitleSegment]
        let dragContext: SubtitleBoundaryDragContext
        if let session = timelineDragSession?.boundary,
           session.segmentID == segmentID,
           session.edge == edge {
            dragSource = session.originalSubtitles
            canonicalSource = session.canonicalSubtitles
            dragContext = session.dragContext
        } else {
            canonicalSource = subtitles
            let displayedRows = timelineSubtitles
            dragSource = displayedRows.first(where: { $0.id == segmentID })?.isGap == true
                ? displayedRows
                : canonicalSource
            dragContext = SubtitleBoundaryAdjustment.dragContext(
                from: dragSource,
                fps: videoState.normalizedFPS,
                totalFrames: editableTimelineTotalFrames
            )
        }
        timelineDragSession = .boundary(SubtitleBoundaryDragSession(
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            originalSubtitles: dragSource,
            canonicalSubtitles: canonicalSource,
            dragContext: dragContext
        ))
        boundaryDragAdjustmentSummary = SubtitleBoundaryDragAdjustmentSummary(
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            source: dragSource,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames,
            enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping
        )
        let segment = dragSource.first(where: { $0.id == segmentID })
        logAutomation(
            "subtitle_boundary_drag_started",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "edge": .string(edge.rawValue),
                "behavior": .string(behavior.rawValue),
                "source_count": .int(dragSource.count),
                "source_real_count": .int(dragSource.filter { !$0.isGap }.count),
                "source_gap_count": .int(dragSource.filter(\.isGap).count),
                "segment_index": .int(segment?.index ?? -1),
                "segment_start_frame": .int(segment.map { FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).lowerBound } ?? -1),
                "segment_end_frame": .int(segment.map { FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).upperBound } ?? -1),
                "display_fps": .int(PlaybackRefreshClock.supportedDisplayFPS()),
                "status": .string("ok")
            ]
        )
    }

    func beginSubtitleSegmentMove(segmentID: UUID) {
        guard !whisperProgressivePlaceholderSegmentIDs.contains(segmentID) else { return }
        let moveRows = subtitleSegmentMoveTimelineRows(segmentID: segmentID)
        guard moveRows.contains(where: { $0.id == segmentID }) else { return }
        PerformanceInteractionIntervalRecorder.shared.begin(.drag)
        flushDeferredPlaybackTimelineCacheInvalidationIfNeeded(reason: "segment_move_started")
        flushDeferredPlayheadSnapCandidateRefreshIfNeeded(reason: "segment_move_started")
        selectedSubtitleID = segmentID
        let moveContext = SubtitleBoundaryAdjustment.dragContext(
            from: moveRows,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames
        )
        timelineDragSession = .segmentMove(SubtitleSegmentMoveSession(
            segmentID: segmentID,
            originalSubtitles: moveRows,
            canonicalSubtitles: subtitles,
            moveContext: moveContext
        ))
        let segment = moveRows.first(where: { $0.id == segmentID })
        logAutomation(
            "subtitle_segment_move_started",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "source_count": .int(moveRows.count),
                "source_real_count": .int(moveRows.filter { !$0.isGap }.count),
                "source_gap_count": .int(moveRows.filter(\.isGap).count),
                "segment_index": .int(segment?.index ?? -1),
                "segment_start_frame": .int(segment.map { FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).lowerBound } ?? -1),
                "segment_end_frame": .int(segment.map { FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).upperBound } ?? -1),
                "display_fps": .int(PlaybackRefreshClock.supportedDisplayFPS()),
                "status": .string("ok")
            ]
        )
    }

    @discardableResult
    func finishSubtitleSegmentMove(
        segmentID: UUID,
        targetStartFrame: Int
    ) -> Int? {
        defer { PerformanceInteractionIntervalRecorder.shared.end(.drag) }
        // Same translation as the boundary drag: the strip moved the block to a
        // drawn frame, the rows it moves are stored.
        let targetStartFrame = storedStripStartFrame(
            segmentID: segmentID,
            drawnStartFrame: targetStartFrame
        ) ?? targetStartFrame
        let source = subtitleSegmentMoveSource(segmentID: segmentID)
        let canonicalBefore = timelineDragSession?.segmentMove?.canonicalSubtitles
            ?? subtitles
        let resolvedRows = finishedSubtitleSegmentMoveRows(
            from: source,
            segmentID: segmentID,
            targetStartFrame: targetStartFrame
        )
        let movingSourceSegment = source.first { $0.id == segmentID }
        let filtersProgressiveSyntheticGaps =
            movingSourceSegment?.source == Self.whisperProgressiveRecognitionSourceLabel
            && movingSourceSegment?.isGap == false
        let rows: [SubtitleSegment]
        let unchangedRows: [SubtitleSegment]
        if filtersProgressiveSyntheticGaps {
            let canonicalIDs = Set(canonicalBefore.map(\.id))
            rows = preservingSubtitlePersistentIndices(
                resolvedRows.filter { canonicalIDs.contains($0.id) },
                basedOn: canonicalBefore
            )
            unchangedRows = canonicalBefore
        } else {
            rows = resolvedRows
            unchangedRows = source
        }
        let preservesRealSubtitleSelection = movingSourceSegment?.isGap == false
        timelineDragSession = nil
        // Selection is part of the synchronous committed-presentation packet.
        // Publish the moved stable ID before assigning `subtitles`, otherwise
        // the retained lane and editor can commit the new geometry with no
        // selected/highlighted owner until an unrelated later input.
        selectedSubtitleID = preservesRealSubtitleSelection ? segmentID : nil
        guard rows != unchangedRows else {
            logAutomation(
                "subtitle_segment_move_unchanged",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "target_start_frame": .int(targetStartFrame),
                    "subtitles_revision": .int(subtitleSourceRevision),
                    "status": .string("unchanged")
                ]
            )
            flushPendingWhisperProgressiveSnapshotAfterDrag(reason: "segment_move_unchanged")
            flushPendingSpeechAutoCaptionSegmentsAfterDrag(reason: "segment_move_unchanged")
            return subtitles.first(where: { $0.id == segmentID }).map {
                FrameClockSync.segmentFrameRange(
                    for: $0,
                    fps: videoState.normalizedFPS
                ).lowerBound
            }
        }
        guard commitSubtitleDragRows(
            rows,
            before: canonicalBefore,
            rowsAlreadyPreservePersistentIndices: filtersProgressiveSyntheticGaps,
            rebasesClipTransitionSubtitleAdjustments: true
        ) else {
            selectedSubtitleID = nil
            flushPendingWhisperProgressiveSnapshotAfterDrag(
                reason: "segment_move_source_projection_failed"
            )
            flushPendingSpeechAutoCaptionSegmentsAfterDrag(
                reason: "segment_move_source_projection_failed"
            )
            return nil
        }
        statusMessage = AppUIStrings.subtitleSegmentMovedMessage
        let moved = subtitles.first(where: { $0.id == segmentID })
        logAutomation(
            "subtitle_segment_moved",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "target_start_frame": .int(targetStartFrame),
                "before_index": .int(source.first(where: { $0.id == segmentID })?.index ?? -1),
                "original_index": .int(source.first(where: { $0.id == segmentID })?.index ?? -1),
                "result_index": .int(moved?.index ?? -1),
                "reordered_index": .int(moved?.index ?? -1),
                "moving_segment_count": .int(1),
                "result_start_frame": .int(moved.map { FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).lowerBound } ?? -1),
                "result_end_frame": .int(moved.map { FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).upperBound } ?? -1),
                "before_count": .int(source.count),
                "after_count": .int(rows.count),
                "status": .string("ok")
            ]
        )
        flushPendingWhisperProgressiveSnapshotAfterDrag(reason: "segment_move_finished")
        flushPendingSpeechAutoCaptionSegmentsAfterDrag(
            reason: "segment_move_finished",
            preservingSegmentIDs: Self.changedSubtitleIDs(before: canonicalBefore, after: rows)
        )
        return moved.map {
            FrameClockSync.segmentFrameRange(
                for: $0,
                fps: videoState.normalizedFPS
            ).lowerBound
        }
    }

    func cancelSubtitleSegmentMove(segmentID: UUID) {
        guard timelineDragSession?.segmentMove?.segmentID == segmentID else {
            return
        }
        timelineDragSession = nil
        selectedSubtitleID = nil
        PerformanceInteractionIntervalRecorder.shared.end(.drag)
        flushPendingWhisperProgressiveSnapshotAfterDrag(
            reason: "segment_move_cancelled"
        )
        flushPendingSpeechAutoCaptionSegmentsAfterDrag(
            reason: "segment_move_cancelled"
        )
        logAutomation(
            "subtitle_segment_move_cancelled",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "subtitles_revision": .int(subtitleSourceRevision),
                "status": .string("cancelled")
            ]
        )
    }

    /// Publishes exactly one canonical subtitle document for a drag release.
    /// Source-backed projects stage the proposed timeline rows only as input to
    /// overlay write-back; the resulting projection is the first assignment to
    /// `subtitles`. Legacy projects keep their direct assignment path.
    @discardableResult
    func commitSubtitleDragRows(
        _ rows: [SubtitleSegment],
        before: [SubtitleSegment],
        rowsAlreadyPreservePersistentIndices: Bool = false,
        rebasesClipTransitionSubtitleAdjustments: Bool = false
    ) -> Bool {
        // A direct boundary release changes timing only and has already proved
        // both source order and persistent indices. Do not scan/rewrite every
        // untouched cue a second time before the source-overlay write-back.
        let stagedRows = rowsAlreadyPreservePersistentIndices
            ? rows
            : preservingSubtitlePersistentIndices(rows, basedOn: before)
        let beforeNLE = rebasesClipTransitionSubtitleAdjustments
                && !nleClipTransitionSubtitleAdjustmentByPair.isEmpty
            ? currentNLETimelineEditSnapshot()
            : nil
        let revisionBefore = subtitleSourceRevision
        guard stagedRows != before else {
            logAutomation(
                "subtitle_drag_canonical_transaction",
                fields: [
                    "subtitles_revision_before": .int(revisionBefore),
                    "subtitles_revision_after": .int(revisionBefore),
                    "canonical_revision_count": .int(0),
                    "source_backed": .bool(usesSourceSubtitleStructure),
                    "status": .string("unchanged")
                ]
            )
            return true
        }
        if usesSourceSubtitleStructure,
           latestSourceSubtitleProjection != nil {
            let writeBack = applySourceSubtitleWriteBackIfNeeded(
                before: before,
                after: stagedRows
            )
            guard let writeBack,
                  writeBack.projectionApplied,
                  subtitleSourceRevision - revisionBefore == 1 else {
                if let beforeOverlays = writeBack?.overlayCommit?.beforeOverlays {
                    restoreSourceSubtitleOverlays(beforeOverlays)
                    _ = reprojectSourceSubtitles(
                        reason: "subtitle_drag_projection_failure_rollback"
                    )
                }
                logAutomation(
                    "subtitle_drag_canonical_transaction",
                    fields: [
                        "subtitles_revision_before": .int(revisionBefore),
                        "subtitles_revision_after": .int(subtitleSourceRevision),
                        "canonical_revision_count": .int(
                            max(0, subtitleSourceRevision - revisionBefore)
                        ),
                        "source_backed": .bool(true),
                        "status": .string("projection_failed_closed")
                    ]
                )
                return false
            }
            if rebasesClipTransitionSubtitleAdjustments {
                rebaseNLEClipTransitionSubtitleAdjustments(
                    before: before,
                    after: subtitles
                )
            }
            registerSubtitleEditAfterSourceWriteBack(
                before: before,
                overlayCommit: writeBack.overlayCommit,
                beforeNLE: beforeNLE,
                afterNLE: beforeNLE == nil ? nil : currentNLETimelineEditSnapshot()
            )
        } else {
            subtitles = stagedRows
            if rebasesClipTransitionSubtitleAdjustments {
                rebaseNLEClipTransitionSubtitleAdjustments(
                    before: before,
                    after: subtitles
                )
            }
            registerSubtitleEditAfterSourceWriteBack(
                before: before,
                overlayCommit: nil,
                beforeNLE: beforeNLE,
                afterNLE: beforeNLE == nil ? nil : currentNLETimelineEditSnapshot()
            )
        }
        logAutomation(
            "subtitle_drag_canonical_transaction",
            fields: [
                "subtitles_revision_before": .int(revisionBefore),
                "subtitles_revision_after": .int(subtitleSourceRevision),
                "canonical_revision_count": .int(
                    max(0, subtitleSourceRevision - revisionBefore)
                ),
                "source_backed": .bool(usesSourceSubtitleStructure),
                "status": .string(
                    subtitleSourceRevision - revisionBefore == 1
                        ? "ok"
                        : "revision_count_mismatch"
                )
            ]
        )
        return subtitleSourceRevision - revisionBefore == 1
    }

    private func rebaseNLEClipTransitionSubtitleAdjustments(
        before: [SubtitleSegment],
        after: [SubtitleSegment]
    ) {
        let adjustments = Array(nleClipTransitionSubtitleAdjustmentByPair.values)
        guard !adjustments.isEmpty else { return }
        let result = NLEClipTransitionSubtitleProjector.rebasedAdjustments(
            sourceBefore: before,
            sourceAfter: after,
            transitions: nleClipTransitions,
            adjustments: adjustments,
            clips: nleTimelineClips,
            fps: nleTimelinePrimaryFPS
        )
        nleClipTransitionSubtitleAdjustmentByPair = result.adjustmentByPair
        logAutomation(
            "nle_clip_transition_subtitle_adjustments_rebased",
            fields: [
                "adjustment_count": .int(result.adjustmentByPair.count),
                "iteration_count": .int(result.iterationCount),
                "converged": .bool(result.converged),
                "status": .string(result.converged ? "ok" : "residual_mismatch")
            ]
        )
    }

    func beginSubtitleSelectionMove(_ selection: SubtitleSegmentSelectionActionState) {
        let selectedIDs = Set(selection.selectedSegmentIDs)
        guard !selectedIDs.isEmpty,
              subtitles.contains(where: { selectedIDs.contains($0.id) && !$0.isGap }) else {
            return
        }
        PerformanceInteractionIntervalRecorder.shared.begin(.drag)
        flushDeferredPlaybackTimelineCacheInvalidationIfNeeded(reason: "selection_move_started")
        flushDeferredPlayheadSnapCandidateRefreshIfNeeded(reason: "selection_move_started")
        selectedSubtitleID = selection.anchorSegmentID
        let moveContext = SubtitleBoundaryAdjustment.dragContext(
            from: subtitles,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames
        )
        timelineDragSession = .selectionMove(SubtitleSelectionMoveSession(
            selection: selection,
            originalSubtitles: subtitles,
            moveContext: moveContext
        ))
        logAutomation(
            "subtitle_selection_move_started",
            fields: [
                "anchor_segment_id": .string(selection.anchorSegmentID.uuidString),
                "selected_segment_ids": .string(AutomationLogger.idList(selection.selectedSegmentIDs)),
                "target_segment_id": .string(selection.targetSegmentID?.uuidString ?? ""),
                "direction": .string(selection.direction?.rawValue ?? ""),
                "selection_start_frame": .int(selection.startFrame),
                "selection_end_frame": .int(selection.endFrame),
                "selection_count": .int(selection.selectionCount),
                "display_fps": .int(PlaybackRefreshClock.supportedDisplayFPS()),
                "status": .string("ok")
            ]
        )
    }

    func finishSubtitleSelectionMove(_ selection: SubtitleSegmentSelectionActionState, targetStartFrame: Int) {
        defer { PerformanceInteractionIntervalRecorder.shared.end(.drag) }
        // A multi-row move is one block on screen and a set of stored rows in the
        // document; the block's leading edge is the anchor for both.
        let targetStartFrame = storedStripSelectionStartFrame(
            selection: selection,
            drawnStartFrame: targetStartFrame
        ) ?? targetStartFrame
        let before = subtitleSelectionMoveSource(selection)
        let rows = movedSubtitleSelectionRows(
            from: before,
            selection: selection,
            targetStartFrame: targetStartFrame
        )
        timelineDragSession = nil
        selectedSubtitleID = selection.anchorSegmentID
        guard rows != before else {
            flushPendingWhisperProgressiveSnapshotAfterDrag(reason: "selection_move_unchanged")
            flushPendingSpeechAutoCaptionSegmentsAfterDrag(reason: "selection_move_unchanged")
            return
        }
        guard commitSubtitleDragRows(rows, before: before) else {
            flushPendingWhisperProgressiveSnapshotAfterDrag(
                reason: "selection_move_source_projection_failed"
            )
            flushPendingSpeechAutoCaptionSegmentsAfterDrag(
                reason: "selection_move_source_projection_failed"
            )
            return
        }
        statusMessage = AppUIStrings.subtitleSegmentMovedMessage
        logAutomation(
            "subtitle_selection_moved",
            fields: [
                "anchor_segment_id": .string(selection.anchorSegmentID.uuidString),
                "selected_segment_ids": .string(AutomationLogger.idList(selection.selectedSegmentIDs)),
                "target_segment_id": .string(selection.targetSegmentID?.uuidString ?? ""),
                "direction": .string(selection.direction?.rawValue ?? ""),
                "selection_start_frame": .int(selection.startFrame),
                "selection_end_frame": .int(selection.endFrame),
                "selection_count": .int(selection.selectionCount),
                "moving_segment_count": .int(selection.selectionCount),
                "target_start_frame": .int(targetStartFrame),
                "before_count": .int(before.count),
                "after_count": .int(rows.count),
                "status": .string("ok")
            ]
        )
        flushPendingWhisperProgressiveSnapshotAfterDrag(reason: "selection_move_finished")
        flushPendingSpeechAutoCaptionSegmentsAfterDrag(
            reason: "selection_move_finished",
            preservingSegmentIDs: Self.changedSubtitleIDs(before: before, after: rows)
        )
    }

    /// Gap gestures project all holes for snapping. Unchanged holes outside
    /// the edit must remain derived, without a new persistent ID or index.
    private func boundaryRowsForStorage(
        _ adjusted: [SubtitleSegment], source: [SubtitleSegment], before: [SubtitleSegment]
    ) -> [SubtitleSegment] {
        guard source.count > before.count else { return adjusted }
        let stored = Set(before.map(\.id))
        var derived: [UUID: SubtitleSegment] = [:]
        for row in source where row.isGap && !stored.contains(row.id) {
            derived[row.id] = row
        }
        return adjusted.filter { row in
            guard row.isGap, let prior = derived[row.id] else { return true }
            return row.start != prior.start || row.end != prior.end
        }
    }

    func finishSubtitleBoundaryDrag(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior = .pairedBoundary,
        targetFrame: Int
    ) {
        guard !whisperProgressivePlaceholderSegmentIDs.contains(segmentID) else { return }
        defer { PerformanceInteractionIntervalRecorder.shared.end(.drag) }
        // The strip is the only caller and it speaks drawn frames, while the
        // source rows and every write below are stored ones. Translate once, here,
        // so nothing downstream has to know which timeline the finger was on.
        let targetFrame = storedStripBoundaryFrame(
            segmentID: segmentID,
            edge: edge,
            drawnFrame: targetFrame
        ) ?? targetFrame
        let source = subtitleBoundaryDragSource(segmentID: segmentID, edge: edge, behavior: behavior)
        let canonicalBefore = timelineDragSession?.boundary?.canonicalSubtitles
            ?? subtitles
        let dragContext = timelineDragSession?.boundary?.dragContext
        recordContentBoundarySummaryUpdate(enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping)
        let singleGapStarted = ProcessInfo.processInfo.systemUptime
        let adjustedTargetFrame = singleGapCloseAdjustedTargetFrame(
            from: source,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            targetFrame: targetFrame,
            context: dragContext
        )
        recordContentBoundarySingleGapAttachmentLookup(startedAt: singleGapStarted)
        let adjustedRowsStarted = ProcessInfo.processInfo.systemUptime
        // `SubtitleFrameTrackGestureManager` already applied the session snap
        // cache and published this exact target as the terminal preview. The
        // model phase must retain the physical clamp, but must not rescan every
        // subtitle for the same magnetic candidate a second time.
        let directAdjustment = directlyAdjustedBoundaryDragRows(
            from: source,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            targetFrame: adjustedTargetFrame,
            context: dragContext
        )
        let rows = directAdjustment?.rows ?? adjustedSubtitleRows(
            from: source,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            targetFrame: adjustedTargetFrame,
            context: dragContext,
            targetFrameIsAlreadySnapped: true
        )
        // The direct path has already proved it only retimed existing rows;
        // avoid two more full-document filters merely to rediscover that no
        // overwrite is possible. Structural/deletion cases retain the legacy
        // explicit proof before any source write-back is allowed.
        let overwrittenSegmentIDs: [UUID]
        if directAdjustment != nil {
            overwrittenSegmentIDs = []
        } else {
            let resultingRealIDs = Set(rows.filter { !$0.isGap }.map(\.id))
            overwrittenSegmentIDs = source
                .filter { !$0.isGap && $0.id != segmentID && !resultingRealIDs.contains($0.id) }
                .map(\.id)
        }
        recordContentBoundaryAdjustedRows(startedAt: adjustedRowsStarted)
        timelineDragSession = nil
        selectedSubtitleID = segmentID
        // A boundary release never has authority to delete a real subtitle.
        // The gesture owner must resolve that state into a visible overwrite
        // proposal first; only the proposal action may mutate covered rows.
        // This model-level guard prevents a missed presentation route from
        // silently applying the destructive adjustment (build 697 device log).
        guard overwrittenSegmentIDs.isEmpty else {
            logAutomation(
                "subtitle_boundary_commit_rejected_missing_overwrite_proposal",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "edge": .string(edge.rawValue),
                    "behavior": .string(behavior.rawValue),
                    "target_frame": .int(targetFrame),
                    "adjusted_target_frame": .int(adjustedTargetFrame),
                    "overwritten_segment_ids": .string(
                        AutomationLogger.idList(overwrittenSegmentIDs)
                    ),
                    "status": .string("rejected")
                ]
            )
            emitContentBoundaryAdjustmentSummary(
                status: "overwrite_proposal_required"
            )
            flushPendingWhisperProgressiveSnapshotAfterDrag(
                reason: "boundary_drag_overwrite_proposal_required"
            )
            flushPendingSpeechAutoCaptionSegmentsAfterDrag(
                reason: "boundary_drag_overwrite_proposal_required"
            )
            return
        }
        guard rows != source else {
            emitContentBoundaryAdjustmentSummary(status: "unchanged")
            flushPendingWhisperProgressiveSnapshotAfterDrag(reason: "boundary_drag_unchanged")
            flushPendingSpeechAutoCaptionSegmentsAfterDrag(reason: "boundary_drag_unchanged")
            return
        }
        guard commitSubtitleDragRows(
            boundaryRowsForStorage(rows, source: source, before: canonicalBefore),
            before: canonicalBefore,
            rowsAlreadyPreservePersistentIndices: directAdjustment != nil && source.count == canonicalBefore.count
        ) else {
            emitContentBoundaryAdjustmentSummary(
                status: "source_projection_failed_closed"
            )
            flushPendingWhisperProgressiveSnapshotAfterDrag(
                reason: "boundary_drag_source_projection_failed"
            )
            flushPendingSpeechAutoCaptionSegmentsAfterDrag(
                reason: "boundary_drag_source_projection_failed"
            )
            return
        }
        statusMessage = AppUIStrings.segmentBoundaryAdjustedMessage
        let committedPresentation =
            committedSubtitlePresentationCoordinator.latestCommittedPresentation
        logAutomation(
            "subtitle_boundary_adjusted",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "edge": .string(edge.rawValue),
                "behavior": .string(behavior.rawValue),
                "target_frame": .int(targetFrame),
                "adjusted_target_frame": .int(adjustedTargetFrame),
                "is_overwrite_triggered": .bool(!overwrittenSegmentIDs.isEmpty),
                "overwritten_segment_ids": .string(AutomationLogger.idList(overwrittenSegmentIDs)),
                "before_count": .int(source.count),
                "after_count": .int(rows.count),
                "result_start_frame": .int(rows.first(where: { $0.id == segmentID }).map { FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).lowerBound } ?? -1),
                "result_end_frame": .int(rows.first(where: { $0.id == segmentID }).map { FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).upperBound } ?? -1),
                "subtitles_revision": .int(subtitleSourceRevision),
                "committed_presentation_revision":
                    .int(committedPresentation?.revision ?? -1),
                "committed_presentation_mutation_id":
                    .string(committedPresentation?.mutationID ?? "missing"),
                "committed_presentation_consumer_count":
                    .int(committedPresentation?.consumerCount ?? -1),
                "committed_presentation_applied_consumer_count":
                    .int(committedPresentation?.appliedConsumerCount ?? -1),
                "committed_presentation_all_consumers_applied": .bool(
                    committedPresentation?.allMountedConsumersApplied ?? false
                ),
                "direct_timing_materialization": .bool(directAdjustment != nil),
                "direct_timing_changed_span_start": .int(
                    directAdjustment?.changedSpan.lowerBound ?? -1
                ),
                "direct_timing_changed_span_end": .int(
                    directAdjustment?.changedSpan.upperBound ?? -1
                ),
                "status": .string("ok")
            ]
        )
        emitContentBoundaryAdjustmentSummary(status: "finished")
        flushPendingWhisperProgressiveSnapshotAfterDrag(reason: "boundary_drag_finished")
        flushPendingSpeechAutoCaptionSegmentsAfterDrag(
            reason: "boundary_drag_finished",
            preservingSegmentIDs: Self.changedSubtitleIDs(before: canonicalBefore, after: rows)
        )
    }

    /// The yellow-arrow owner is the only caller allowed to apply its release.
    /// It passes the complete protected plan so this model never re-enters the
    /// generic trim/merge decision tree after overwrite mode was armed.
    func applySubtitleSegmentUXCommitPlan(
        _ plan: SubtitleSegmentUXCommitPlan,
        edge: SubtitleBoundaryEdge
    ) {
        switch plan {
        case .unchanged:
            cancelSubtitleBoundaryDrag()
        case let .applyMove(segmentID, drawnRange, sourceRevision):
            // The plan was built by the strip, so both the range and the revision
            // it carries describe the drawn timeline. Compare like with like —
            // the guard exists to catch the source moving under the drag, not to
            // catch the drawing having been projected — and translate the range
            // before anything is written.
            let drawnRows = timelineSubtitlesOnDrawnTimeline
            let currentRanges = SubtitleBoundaryAdjustment.frameRangesByID(
                from: drawnRows,
                fps: videoState.normalizedFPS
            )
            let currentRevision = SubtitleSegmentUXSourceRevision.resolve(
                source: drawnRows,
                sourceFrameRanges: currentRanges
            )
            guard currentRevision == sourceRevision else {
                logAutomation(
                    "subtitle_segment_ux_commit_rejected",
                    fields: [
                        "segment_id": .string(segmentID.uuidString),
                        "expected_source_revision": .string(
                            String(sourceRevision)
                        ),
                        "actual_source_revision": .string(
                            String(currentRevision)
                        ),
                        "status": .string("stale_source_revision")
                    ]
                )
                cancelSubtitleBoundaryDrag()
                return
            }
            // The range stays drawn here on purpose: only the dragged edge is
            // used, and `finishSubtitleBoundaryDrag` is the single place that
            // translates a strip frame. Converting twice would move the edge by
            // the hole's width a second time.
            finishSubtitleBoundaryDrag(
                segmentID: segmentID,
                edge: edge,
                behavior: .singleEdgeMove,
                targetFrame: edge == .start
                    ? drawnRange.startFrame
                    : drawnRange.endFrame
            )
        case .requestOverwriteConfirmation:
            // Popup presentation is owned by EditorCanvasView. The model only
            // mutates after its explicit Overwrite callback.
            break
        }
    }

    func cancelSubtitleBoundaryDrag() {
        PerformanceInteractionIntervalRecorder.shared.cancel(.drag)
        timelineDragSession = nil
        logAutomation("subtitle_boundary_drag_cancelled", fields: ["status": .string("ok")])
        emitContentBoundaryAdjustmentSummary(status: "cancelled")
        flushPendingWhisperProgressiveSnapshotAfterDrag(reason: "boundary_drag_cancelled")
        flushPendingSpeechAutoCaptionSegmentsAfterDrag(reason: "boundary_drag_cancelled")
    }

    @discardableResult
    func adjustSubtitleBoundary(segmentID: UUID, edge: SubtitleBoundaryEdge, targetFrame: Int) -> SubtitleSegmentMergeProposal? {
        let fps = videoState.normalizedFPS
        let totalFrames = editableTimelineTotalFrames
        let source = subtitleBoundaryDragSource(
            segmentID: segmentID,
            edge: edge,
            behavior: .singleEdge
        )
        let currentIsAttached = SubtitleBoundaryAdjustment.isAttachedBoundary(
            from: subtitles,
            segmentID: segmentID,
            edge: edge,
            fps: fps
        )
        let sourceIsAttached = SubtitleBoundaryAdjustment.isAttachedBoundary(
            from: source,
            segmentID: segmentID,
            edge: edge,
            fps: fps
        )
        let sourceRows = SubtitleTimelineRows.renumber(source)
        let sourceRanges = SubtitleBoundaryAdjustment.frameRanges(
            from: sourceRows,
            fps: fps
        )
        let sourceIndex = sourceRows.firstIndex {
            $0.id == segmentID
        }
        let sourceIsAttachedToGap = sourceIndex.map {
            SubtitleBoundaryAdjustment.isBoundaryAttachedToGap(
                rows: sourceRows,
                ranges: sourceRanges,
                index: $0,
                edge: edge
            )
        } ?? false
        let behavior: SubtitleBoundaryDragBehavior =
            sourceIsAttached || sourceIsAttachedToGap
            ? .pairedBoundary
            : .singleEdge
        let preserveDetachedGapOverflowContract = currentIsAttached && !sourceIsAttached
        let proposalUsesMagnetSnapping =
            preserveDetachedGapOverflowContract
                ? false
                : editorInterfaceSettings.enableMagnetSnapping
        // Resolve a single detached gap before overlap/overwrite detection.
        // Otherwise a drag crossing the neighbour's start is classified as an
        // overwrite proposal before the existing one-gap attachment policy can
        // clamp it to that start frame.
        let singleGapStarted = ProcessInfo.processInfo.systemUptime
        let singleGapAttachmentFrame = sourceIsAttached
            ? nil
            : SubtitleFrameTrackGestureManager.singleGapAttachmentFrameIfNearOneGapClose(
                source: source,
                segmentID: segmentID,
                edge: edge,
                requestedFrame: targetFrame,
                fps: fps,
                enableMagnetSnapping: true
            )
        recordContentBoundarySingleGapAttachmentLookup(startedAt: singleGapStarted)
        let adjustedTargetFrame = singleGapAttachmentFrame ?? targetFrame
        let adjustmentUsesMagnetSnapping = singleGapAttachmentFrame == nil
            ? proposalUsesMagnetSnapping
            : true

        if !sourceIsAttachedToGap,
           let proposal = SubtitleSegmentMergeProposal.resolveForDrag(
            from: source,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            targetFrame: adjustedTargetFrame,
            fps: fps,
            totalFrames: totalFrames,
            enableMagnetSnapping: proposalUsesMagnetSnapping,
            magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
        ) {
            recordContentBoundarySummaryUpdate(enableMagnetSnapping: proposalUsesMagnetSnapping)
            var fields = AutomationLogger.proposalFields(prefix: "proposal", proposal: proposal)
            fields["segment_id"] = .string(segmentID.uuidString)
            fields["edge"] = .string(edge.rawValue)
            fields["behavior"] = .string(behavior.rawValue)
            fields["target_frame"] = .int(targetFrame)
            fields["adjusted_target_frame"] = .int(adjustedTargetFrame)
            fields["current_is_attached"] = .bool(currentIsAttached)
            fields["source_is_attached"] = .bool(sourceIsAttached)
            fields["proposal_uses_magnet_snapping"] = .bool(proposalUsesMagnetSnapping)
            fields["is_overwrite_triggered"] = .bool(proposal.allowsOverwrite)
            fields["overwritten_segment_ids"] = .string(AutomationLogger.idList(proposal.coveredSegmentIDs))
            logAutomation("subtitle_boundary_adjustment_requested_merge_popup", fields: fields)
            emitContentBoundaryAdjustmentSummary(status: "merge_proposal_requested")
            return proposal
        }

        recordContentBoundarySummaryUpdate(enableMagnetSnapping: adjustmentUsesMagnetSnapping)

        let before = subtitles
        let adjustedRowsStarted = ProcessInfo.processInfo.systemUptime
        let rows = SubtitleBoundaryAdjustment.adjustedRows(
            from: source,
            segmentID: segmentID,
            edge: edge,
            targetFrame: adjustedTargetFrame,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames,
            playheadFrame: videoState.currentFrame,
            behavior: behavior,
            context: timelineDragSession?.boundary?.dragContext,
            enableMagnetSnapping: adjustmentUsesMagnetSnapping,
            magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep,
            allowAttachedGapPairing: sourceIsAttachedToGap
        )
        recordContentBoundaryAdjustedRows(startedAt: adjustedRowsStarted)
        timelineDragSession = nil
        // `source` includes synthetic silence rows when the requested boundary
        // belongs to a gap. Comparing against the real-only canonical document
        // would turn a fixed outer-edge no-op into a materialization edit.
        guard rows != source else { return nil }
        let resultingRealIDs = Set(rows.filter { !$0.isGap }.map(\.id))
        let overwrittenSegmentIDs = before
            .filter { !$0.isGap && $0.id != segmentID && !resultingRealIDs.contains($0.id) }
            .map(\.id)
        let staged = boundaryRowsForStorage(rows, source: source, before: before)
        guard commitSubtitleDragRows(staged, before: before) else { return nil }
        selectedSubtitleID = segmentID
        statusMessage = AppUIStrings.segmentBoundaryAdjustedMessage
        logAutomation(
            "subtitle_boundary_adjusted",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "edge": .string(edge.rawValue),
                "target_frame": .int(adjustedTargetFrame),
                "raw_target_frame": .int(targetFrame),
                "single_gap_attachment_frame": .int(singleGapAttachmentFrame ?? -1),
                "is_overwrite_triggered": .bool(!overwrittenSegmentIDs.isEmpty),
                "overwritten_segment_ids": .string(AutomationLogger.idList(overwrittenSegmentIDs)),
                "current_is_attached": .bool(currentIsAttached),
                "source_is_attached": .bool(sourceIsAttached),
                "source_is_attached_to_gap": .bool(
                    sourceIsAttachedToGap
                ),
                "adjustment_uses_magnet_snapping": .bool(adjustmentUsesMagnetSnapping),
                "before_count": .int(before.count),
                "after_count": .int(rows.count),
                "status": .string("ok")
            ]
        )
        return nil
    }

    func subtitleBoundaryDragSource(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior
    ) -> [SubtitleSegment] {
        if let session = timelineDragSession?.boundary,
           session.segmentID == segmentID,
           session.edge == edge {
            return session.originalSubtitles
        }
        let canonicalSource = subtitles
        let displayedRows = timelineSubtitles
        let source = displayedRows.first(where: { $0.id == segmentID })?.isGap == true
            ? displayedRows
            : canonicalSource
        let dragContext = SubtitleBoundaryAdjustment.dragContext(
            from: source,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames
        )
        timelineDragSession = .boundary(SubtitleBoundaryDragSession(
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            originalSubtitles: source,
            canonicalSubtitles: canonicalSource,
            dragContext: dragContext
        ))
        return source
    }

    func singleGapCloseAdjustedTargetFrame(
        from source: [SubtitleSegment],
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior,
        targetFrame: Int,
        context: SubtitleBoundaryDragContext? = nil
    ) -> Int {
        // Stretch-only. `.singleEdgeMove` must NOT be pre-snapped here: its
        // target frame also selects the move's insertion slot, and a frame
        // pre-snapped onto the neighbour's exact boundary lands inside that
        // neighbour's band (`rightMoveCoveredRowInsertionIndex`), turning an
        // intended gap close into a reorder. Moving closes its gap through the
        // move magnet in `adjustedSubtitleRows` instead.
        guard behavior == .singleEdge else { return targetFrame }
        return SubtitleFrameTrackGestureManager.singleGapAttachmentFrameIfNearOneGapClose(
            source: source,
            segmentID: segmentID,
            edge: edge,
            requestedFrame: targetFrame,
            fps: videoState.normalizedFPS,
            context: context,
            enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping
        ) ?? targetFrame
    }

    func adjustedSubtitleRows(
        from source: [SubtitleSegment],
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior = .pairedBoundary,
        targetFrame: Int,
        context: SubtitleBoundaryDragContext? = nil,
        renumberResult: Bool = true,
        targetFrameIsAlreadySnapped: Bool = false
    ) -> [SubtitleSegment] {
        // Stretch behaviours arrive already snapped by the gesture owner (plus
        // `singleGapCloseAdjustedTargetFrame`), so the release must not rescan
        // every subtitle for the same magnetic candidate. `.singleEdgeMove` has
        // no such pre-snap — its whole-segment gap close is produced only by the
        // move magnet inside `SubtitleBoundaryAdjustment.resolvedFrameMove`
        // (pinned by `endArrowGapClosingAttachesWithinFiveFramesWhenMagnetSnappingIsEnabled`
        // and `startArrowGapClosingMovesCurrentSegmentWithoutTrimmingPreviousSubtitle`),
        // so suppressing it on release committed the moved segment short of the
        // attachment the drag preview had already shown. Keep it for moves only,
        // and follow the owner's magnet setting so a magnets-off release still
        // commits exactly the previewed frames.
        let usesBoundaryMoveMagnets = targetFrameIsAlreadySnapped
            ? (behavior == .singleEdgeMove && editorInterfaceSettings.enableMagnetSnapping)
            : (behavior == .singleEdgeMove
                ? true
                : editorInterfaceSettings.enableMagnetSnapping)
        let boundaryMoveMagnetStrengthStep = behavior == .singleEdgeMove
            ? 0
            : editorInterfaceSettings.magnetSnappingStrengthStep
        return SubtitleBoundaryAdjustment.adjustedRows(
            from: source,
            segmentID: segmentID,
            edge: edge,
            targetFrame: targetFrame,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames,
            playheadFrame: videoState.currentFrame,
            behavior: behavior,
            context: context ?? timelineDragSession?.boundary?.dragContext,
            enableMagnetSnapping: usesBoundaryMoveMagnets,
            magnetSnappingStrengthStep: boundaryMoveMagnetStrengthStep,
            renumberResult: renumberResult
        )
    }

    /// Uses the drag-begin context to materialize only the rows actually
    /// touched by a non-reordering boundary trim. Deletes and topology-changing
    /// releases deliberately fall back to the canonical full policy below.
    private func directlyAdjustedBoundaryDragRows(
        from before: [SubtitleSegment],
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior,
        targetFrame: Int,
        context: SubtitleBoundaryDragContext?
    ) -> DirectBoundaryTimingAdjustment? {
        guard behavior != .singleEdgeMove,
              let context,
              context.rows.count == before.count,
              SubtitleTimelineRows.areSortedByStartTime(before) else {
            return nil
        }

        let adjustment = SubtitleBoundaryAdjustment.resolvedFrameAdjustment(
            from: before,
            segmentID: segmentID,
            edge: edge,
            targetFrame: targetFrame,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames,
            playheadFrame: videoState.currentFrame,
            behavior: behavior,
            context: context,
            // The gesture manager has already resolved the candidate cache for
            // this exact terminal frame. Retain clamp/overlap semantics while
            // avoiding a duplicate O(N) snap scan on release.
            enableMagnetSnapping: false,
            magnetSnappingStrengthStep: 0,
            materializeReorderedRows: false
        )
        guard adjustment.didAdjust,
              adjustment.deletedIDs.isEmpty,
              !adjustment.changedRanges.isEmpty,
              adjustment.affectedSegmentIDs == Set(adjustment.changedRanges.keys) else {
            return nil
        }

        let indexByID = resolvedSubtitleIndexByIDCache().indexByID
        var updated = before
        var changedOffsets: [Int] = []
        changedOffsets.reserveCapacity(adjustment.changedRanges.count)
        for (segmentID, range) in adjustment.changedRanges {
            guard let offset = indexByID[segmentID],
                  offset == context.rowIndexByID[segmentID],
                  updated.indices.contains(offset) else {
                return nil
            }
            let segment = updated[offset]
            // SEGEDT1130: a silence row shrunk under the row minimum is
            // removed by the full path, not padded here.
            guard SubtitleTimelineRows.storedSilenceRowSurvives(
                segment,
                startFrame: range.startFrame,
                endFrame: range.endFrame,
                fps: context.normalizedFPS
            ) else {
                return nil
            }
            updated[offset] = segment.updatingTiming(startFrame: range.startFrame, endFrame: range.endFrame, fps: context.normalizedFPS)
            changedOffsets.append(offset)
        }
        guard let lowerOffset = changedOffsets.min(),
              let upperOffset = changedOffsets.max() else {
            return nil
        }
        return DirectBoundaryTimingAdjustment(
            rows: updated,
            changedSpan: lowerOffset...upperOffset
        )
    }

    func subtitleSegmentMoveSource(segmentID: UUID) -> [SubtitleSegment] {
        if let session = timelineDragSession?.segmentMove,
           session.segmentID == segmentID {
            return session.originalSubtitles
        }
        let moveRows = subtitleSegmentMoveTimelineRows(segmentID: segmentID)
        let moveContext = SubtitleBoundaryAdjustment.dragContext(
            from: moveRows,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames
        )
        timelineDragSession = .segmentMove(SubtitleSegmentMoveSession(
            segmentID: segmentID,
            originalSubtitles: moveRows,
            canonicalSubtitles: subtitles,
            moveContext: moveContext
        ))
        return moveRows
    }

    private func subtitleSegmentMoveTimelineRows(segmentID: UUID) -> [SubtitleSegment] {
        let rows = timelineSubtitles
        return rows.contains(where: { $0.id == segmentID })
            ? rows
            : subtitles
    }

    func subtitleSelectionMoveSource(_ selection: SubtitleSegmentSelectionActionState) -> [SubtitleSegment] {
        if let session = timelineDragSession?.selectionMove,
           session.selection.selectedSegmentIDs == selection.selectedSegmentIDs,
           session.selection.anchorSegmentID == selection.anchorSegmentID {
            return session.originalSubtitles
        }
        let source = subtitles
        let moveContext = SubtitleBoundaryAdjustment.dragContext(
            from: source,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames
        )
        timelineDragSession = .selectionMove(SubtitleSelectionMoveSession(
            selection: selection,
            originalSubtitles: source,
            moveContext: moveContext
        ))
        return source
    }

    func finishedSubtitleSegmentMoveRows(
        from source: [SubtitleSegment],
        segmentID: UUID,
        targetStartFrame: Int
    ) -> [SubtitleSegment] {
        let useWholeSegmentMoveMagnets = editorInterfaceSettings.enableMagnetSnapping
        let context = timelineDragSession?.segmentMove?.moveContext
        let fps = videoState.normalizedFPS
        guard let movingSegment = source.first(where: { $0.id == segmentID }) else {
            return source
        }
        let movingRange = FrameClockSync.segmentFrameRange(
            for: movingSegment,
            fps: fps
        )
        let movingDurationFrames = max(1, movingRange.upperBound - movingRange.lowerBound)
        let totalFrames = max(
            subtitleSegmentMoveTotalFrames(
                from: source,
                segmentID: segmentID
            ),
            movingRange.upperBound
        )
        let boundedTargetStartFrame = min(
            max(0, targetStartFrame),
            max(0, totalFrames - movingDurationFrames)
        )
        let adjustment = SubtitleBoundaryAdjustment.resolvedFinishedWholeSegmentMove(
            from: source,
            segmentID: segmentID,
            targetStartFrame: boundedTargetStartFrame,
            fps: fps,
            totalFrames: totalFrames,
            context: context,
            enableMagnetSnapping: useWholeSegmentMoveMagnets,
            magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
        )
        guard adjustment.didAdjust else { return source }

        let rows = adjustment.rows.compactMap { row -> SubtitleSegment? in
            guard !adjustment.deletedIDs.contains(row.id) else { return nil }
            guard let range = adjustment.changedRanges[row.id] else {
                return row
            }
            // PROPTS1130: same rule as a boundary release (SEGEDT1130): a
            // silence row the move left under 0.1 s is removed.
            guard SubtitleTimelineRows.storedSilenceRowSurvives(
                row,
                startFrame: range.startFrame,
                endFrame: range.endFrame,
                fps: fps
            ) else { return nil }
            return row.updatingTiming(startFrame: range.startFrame, endFrame: range.endFrame, fps: fps)
        }
        return SubtitleTimelineRows.renumber(rows)
    }

    private func subtitleSegmentMoveTotalFrames(from source: [SubtitleSegment], segmentID: UUID) -> Int {
        guard let targetIndex = source.firstIndex(where: { $0.id == segmentID }),
              source[targetIndex].source == Self.whisperProgressiveRecognitionSourceLabel
        else {
            return editableTimelineTotalFrames
        }

        if targetIndex + 1 < source.endIndex {
            let hasFollowingRealSubtitle = source[(targetIndex + 1)...].contains { !$0.isGap }
            if hasFollowingRealSubtitle {
                return editableTimelineTotalFrames
            }
        }

        let fps = videoState.normalizedFPS
        let realRows = source.filter { !$0.isGap }
        let lastRealFrame = FrameClockSync.maxUpperFrame(for: realRows, fps: fps)
        let targetEndFrame = FrameClockSync.segmentFrameRange(for: source[targetIndex], fps: fps).upperBound
        return max(lastRealFrame, targetEndFrame)
    }

    func movedSubtitleSelectionRows(
        from source: [SubtitleSegment],
        selection: SubtitleSegmentSelectionActionState,
        targetStartFrame: Int
    ) -> [SubtitleSegment] {
        let useWholeSegmentMoveMagnets = editorInterfaceSettings.enableMagnetSnapping
        return SubtitleBoundaryAdjustment.movedSelectionRows(
            from: source,
            selection: selection,
            targetStartFrame: targetStartFrame,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames,
            context: timelineDragSession?.selectionMove?.moveContext,
            enableMagnetSnapping: useWholeSegmentMoveMagnets,
            magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
        )
    }

    func adjustSubtitleBoundary(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior,
        targetFrame: Int,
        context: SubtitleBoundaryDragContext? = nil,
        allowsSingleGapSnapping: Bool = true
    ) {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        let before = subtitles
        let adjustedTargetFrame = allowsSingleGapSnapping
            ? singleGapCloseAdjustedTargetFrame(
                from: before,
                segmentID: segmentID,
                edge: edge,
                behavior: behavior,
                targetFrame: targetFrame,
                context: context
            )
            : targetFrame
        let directAdjustment: DirectTabTimingAdjustment?
        let rows: [SubtitleSegment]
        if let context,
           let adjustment = directlyAdjustedTabTimingRows(
                from: before,
                segmentID: segmentID,
                edge: edge,
                behavior: behavior,
                targetFrame: adjustedTargetFrame,
                context: context
           ) {
            directAdjustment = adjustment
            rows = adjustment.rows
        } else {
            directAdjustment = nil
            rows = adjustedSubtitleRows(
                from: before,
                segmentID: segmentID,
                edge: edge,
                behavior: behavior,
                targetFrame: adjustedTargetFrame,
                context: context,
                renumberResult: context == nil
            )
        }
        let rowsReadyAt = ProcessInfo.processInfo.systemUptime
        guard rows != before else { return }
        if selectedSubtitleID != segmentID {
            selectedSubtitleID = segmentID
        }
        let subtitlesPublishedAt: TimeInterval
        if let directAdjustment {
            // IMPORTANT!! `I` changes a known one/two-row timing span. Hand
            // that exact span to cache/history/dirty-state owners instead of
            // rediscovering it with full-document prefix/suffix scans.
            pendingSubtitleTimelineEditScript = .timingOnly(
                span: directAdjustment.changedSpan
            )
            subtitles = directAdjustment.rows
            subtitlesPublishedAt = ProcessInfo.processInfo.systemUptime
            pendingSubtitleTimelineEditScript = nil
            subtitleIndexByIDCache = SubtitleIndexByIDCache(
                signature: subtitleSourceRevision,
                indexByID: directAdjustment.indexByID
            )
            let changedRange = directAdjustment.changedSpan.lowerBound..<(directAdjustment.changedSpan.upperBound + 1)
            registerSubtitleEdit(
                before: before,
                beforeRange: changedRange,
                afterRange: changedRange
            )
            scheduleTabTimingLookupContextPrewarm(
                revision: subtitleSourceRevision,
                rows: directAdjustment.rows,
                fps: context?.normalizedFPS ?? videoState.normalizedFPS,
                totalFrames: context?.totalFrames
                    ?? editableTimelineTotalFrames
            )
        } else {
            subtitles = context == nil
                ? preservingSubtitlePersistentIndices(rows, basedOn: before)
                : rows
            subtitlesPublishedAt = ProcessInfo.processInfo.systemUptime
            registerSubtitleEdit(before: before)
        }
        let modelCommitReadyAt = ProcessInfo.processInfo.systemUptime
        if statusMessage != AppUIStrings.segmentBoundaryAdjustedMessage {
            statusMessage = AppUIStrings.segmentBoundaryAdjustedMessage
        }
        let presentationStateReadyAt = ProcessInfo.processInfo.systemUptime
        let resultSegment: SubtitleSegment?
        if let directOffset = directAdjustment?.indexByID[segmentID],
           rows.indices.contains(directOffset) {
            resultSegment = rows[directOffset]
        } else {
            resultSegment = rows.first(where: { $0.id == segmentID })
        }
        let timingCommitProfile = latestSubtitleTimingCommitProfile.flatMap { profile in
            profile.revision == subtitleSourceRevision ? profile : nil
        }
        let timingSpliceOutcome = latestSubtitleTimingSpliceOutcome.flatMap { outcome in
            outcome.revision == subtitleSourceRevision ? outcome : nil
        }
        let resultFrameRange = resultSegment.map {
                FrameClockSync.segmentFrameRange(
                    for: $0,
                    fps: videoState.normalizedFPS
                )
            }
        logAutomation(
            "subtitle_boundary_adjusted",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "edge": .string(edge.rawValue),
                "behavior": .string(behavior.rawValue),
                "target_frame": .int(targetFrame),
                "adjusted_target_frame": .int(adjustedTargetFrame),
                "is_overwrite_triggered": .bool(false),
                "overwritten_segment_ids": .string(""),
                "before_count": .int(before.count),
                "after_count": .int(rows.count),
                "result_start_frame": .int(resultFrameRange?.lowerBound ?? -1),
                "result_end_frame": .int(resultFrameRange?.upperBound ?? -1),
                "rows_prepare_ms": .double(
                    max(0, rowsReadyAt - operationStartedAt) * 1_000
                ),
                "model_commit_ms": .double(
                    max(0, modelCommitReadyAt - rowsReadyAt) * 1_000
                ),
                "subtitle_publish_ms": .double(
                    max(0, subtitlesPublishedAt - rowsReadyAt) * 1_000
                ),
                "history_dirty_commit_ms": .double(
                    max(0, modelCommitReadyAt - subtitlesPublishedAt) * 1_000
                ),
                "subtitle_did_set_ms": .double(
                    timingCommitProfile?.didSetMilliseconds ?? -1
                ),
                "timeline_splice_ms": .double(
                    timingCommitProfile?.timelineSpliceMilliseconds ?? -1
                ),
                "timeline_splice_installed": .bool(
                    timingSpliceOutcome?.installed ?? false
                ),
                "presentation_state_ms": .double(
                    max(0, presentationStateReadyAt - modelCommitReadyAt)
                        * 1_000
                ),
                "status": .string("ok")
            ]
        )
    }

    /// `I` alignment changes one subtitle, or two attached neighbors. Reuse
    /// the prewarmed frame context and mutate only those rows; rebuilding and
    /// renumbering all 648 rows delayed the visible update beyond one frame.
    private func directlyAdjustedTabTimingRows(
        from before: [SubtitleSegment],
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior,
        targetFrame: Int,
        context: SubtitleBoundaryDragContext
    ) -> DirectTabTimingAdjustment? {
        guard behavior != .singleEdgeMove,
              let rowIndex = context.rowIndexByID[segmentID],
              context.rows.indices.contains(rowIndex) else {
            return nil
        }
        let adjustedRanges = SubtitleBoundaryAdjustment.adjustedFrameRanges(
            from: before,
            segmentID: segmentID,
            edge: edge,
            targetFrame: targetFrame,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames,
            playheadFrame: videoState.currentFrame,
            behavior: behavior,
            context: context,
            // IMPORTANT!! `I` already supplies the exact playhead frame. The
            // single-gap close rule was resolved above; rebuilding every
            // magnetic candidate here cannot change the target and only delays
            // the retained subtitle-surface update.
            enableMagnetSnapping: false,
            magnetSnappingStrengthStep: 0
        )
        var changedIDs = [segmentID]
        if behavior == .pairedBoundary {
            let neighborIndex = edge == .start ? rowIndex - 1 : rowIndex + 1
            guard context.rows.indices.contains(neighborIndex),
                  !context.rows[neighborIndex].isGap else {
                return nil
            }
            changedIDs.append(context.rows[neighborIndex].id)
        }

        let indexCache = resolvedSubtitleIndexByIDCache().indexByID
        var updated = before
        var changedOffsets: [Int] = []
        changedOffsets.reserveCapacity(changedIDs.count)
        for changedID in changedIDs {
            guard let offset = indexCache[changedID],
                  updated.indices.contains(offset),
                  let range = adjustedRanges[changedID] else {
                return nil
            }
            let segment = updated[offset]
            // SEGEDT1130: a silence row shrunk under the row minimum is
            // removed by the full path, not padded here.
            guard SubtitleTimelineRows.storedSilenceRowSurvives(
                segment,
                startFrame: range.startFrame,
                endFrame: range.endFrame,
                fps: context.normalizedFPS
            ) else {
                return nil
            }
            updated[offset] = segment.updatingTiming(startFrame: range.startFrame, endFrame: range.endFrame, fps: context.normalizedFPS)
            changedOffsets.append(offset)
        }
        guard let lowerOffset = changedOffsets.min(),
              let upperOffset = changedOffsets.max() else {
            return nil
        }
        return DirectTabTimingAdjustment(
            rows: updated,
            changedSpan: lowerOffset...upperOffset,
            indexByID: indexCache
        )
    }

    func handleTabShortcutPressed(source: String = "keyboard_tab") -> SubtitleSegmentMergeProposal? {
        let actionStartedAt = ProcessInfo.processInfo.systemUptime
        let inputSubtitleCount = subtitles.count
        let playheadFrame = videoState.currentFrame
        // Every lookup below is built from `timelineSubtitles` and every write is a
        // stored frame, so the search runs on the stored playhead. `playheadFrame`
        // stays drawn for the log, which is what the person actually saw.
        let storedPlayheadFrame = self.storedPlayheadFrame
        let fps = videoState.normalizedFPS
        let totalFrames = editableTimelineTotalFrames
        var contextReadyAt = actionStartedAt
        var targetReadyAt = actionStartedAt
        var outcome = "no_target"
        var lookupContextCacheHit = false
        defer {
            let finishedAt = ProcessInfo.processInfo.systemUptime
            let budgetMS = InteractionFrameBudgetPolicy.budgetMilliseconds()
            let contextBuildMS = max(0, contextReadyAt - actionStartedAt) * 1_000
            let targetLookupMS = max(0, targetReadyAt - contextReadyAt) * 1_000
            let totalMS = max(0, finishedAt - actionStartedAt) * 1_000
            logAutomation(
                "subtitle_tab_timing_budget",
                fields: [
                    "source": .string(source),
                    "subtitle_count": .int(inputSubtitleCount),
                    "playhead_frame": .int(playheadFrame),
                    "stored_playhead_frame": .int(storedPlayheadFrame),
                    "context_build_ms": .double(contextBuildMS),
                    "target_lookup_ms": .double(targetLookupMS),
                    "action_total_ms": .double(totalMS),
                    "frame_budget_ms": .double(budgetMS),
                    "lookup_over_240hz_budget": .bool(
                        contextBuildMS + targetLookupMS > budgetMS
                    ),
                    "lookup_context_cache_hit": .bool(lookupContextCacheHit),
                    "action_over_240hz_budget": .bool(totalMS > budgetMS),
                    "outcome": .string(outcome),
                    "status": .string(totalMS <= budgetMS ? "pass" : "over_budget")
                ]
            )
        }

        // IMPORTANT!! `I` alignment is a one-input-frame operation. Build the
        // immutable row/range/index context once, then reuse its O(1) ID lookup
        // for every attached-boundary candidate. Re-running `firstIndex` for
        // both edges of every subtitle made this path O(n²) on real projects.
        let lookupResolution = resolvedTabTimingLookupContext(
            fps: fps,
            totalFrames: totalFrames
        )
        let lookupContext = lookupResolution.context
        lookupContextCacheHit = lookupResolution.cacheHit
        let rows = lookupContext.rows
        let ranges = lookupContext.ranges
        contextReadyAt = ProcessInfo.processInfo.systemUptime
        if applyTabTimingSilenceBridgeIfNeeded(
            source: source,
            playheadFrame: storedPlayheadFrame,
            fps: fps
        ) {
            targetReadyAt = ProcessInfo.processInfo.systemUptime
            outcome = "silence_bridge"
            return nil
        }

        guard let target = Self.resolveTabTimingTarget(
            rows: rows,
            ranges: ranges,
            playheadFrame: storedPlayheadFrame,
            fps: fps,
            lookupContext: lookupContext
        ) else {
            targetReadyAt = ProcessInfo.processInfo.systemUptime
            return nil
        }
        targetReadyAt = ProcessInfo.processInfo.systemUptime

        logAutomation(
            "subtitle_tab_timing_requested",
            fields: [
                "source": .string(source),
                "target_segment_id": .string(target.segmentID.uuidString),
                "target_edge": .string(target.edge.rawValue),
                "target_behavior": .string(target.behavior.rawValue),
                "target_reason": .string(target.reason),
                "playhead_frame": .int(playheadFrame),
                "stored_playhead_frame": .int(storedPlayheadFrame),
                "distance_frames": .int(target.distanceFrames)
            ]
        )

        let targetRange = ranges[target.segmentID]
        let extendsOutsideCurrentSegment = target.behavior == .singleEdge
            && {
                guard let targetRange else { return true }
                switch target.edge {
                case .start:
                    return storedPlayheadFrame < targetRange.startFrame
                case .end:
                    return storedPlayheadFrame > targetRange.endFrame
                }
            }()
        if extendsOutsideCurrentSegment,
           let proposal = SubtitleSegmentMergeProposal.resolveForDrag(
            from: rows,
            segmentID: target.segmentID,
            edge: target.edge,
            behavior: target.behavior,
            targetFrame: storedPlayheadFrame,
            fps: fps,
            totalFrames: totalFrames,
            dragContext: lookupContext,
            enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
            magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
        ) {
            outcome = "merge_proposal"
            return proposal
        }

        if target.behavior == .pairedBoundary {
            adjustSubtitleBoundary(
                segmentID: target.segmentID,
                edge: target.edge,
                behavior: .pairedBoundary,
                targetFrame: storedPlayheadFrame,
                context: lookupContext
            )
            outcome = "paired_boundary"
            return nil
        }

        adjustSubtitleBoundary(
            segmentID: target.segmentID,
            edge: target.edge,
            behavior: target.behavior,
            targetFrame: storedPlayheadFrame,
            context: lookupContext
        )
        outcome = "single_edge"
        return nil
    }

    /// Two-finger double tap moves exactly one nearest subtitle arrow to the
    /// playhead. When that arrow belongs to an attached diamond, selecting the
    /// edge on the playhead-facing side deliberately breaks the pair; projected
    /// timeline rows then synthesize the newly exposed silence gap.
    @discardableResult
    func handleTrackpadNearestSubtitleBoundaryPressed(
        source: String = "trackpad_two_finger_double_tap_boundary_alignment"
    ) -> Bool {
        let playheadFrame = videoState.currentFrame
        // Same split as the Tab gesture: the lookup and the write are stored, the
        // log keeps the frame the person saw.
        let storedPlayheadFrame = self.storedPlayheadFrame
        let fps = videoState.normalizedFPS
        let totalFrames = editableTimelineTotalFrames
        let lookupContext = resolvedTabTimingLookupContext(
            fps: fps,
            totalFrames: totalFrames
        ).context
        guard let target = Self.nearestTrackpadBoundaryTarget(
            playheadFrame: storedPlayheadFrame,
            totalFrames: totalFrames,
            lookupContext: lookupContext
        ) else {
            logAutomation(
                "trackpad_subtitle_boundary_alignment",
                fields: [
                    "source": .string(source),
                    "playhead_frame": .int(playheadFrame),
                    "stored_playhead_frame": .int(storedPlayheadFrame),
                    "outcome": .string("no_change")
                ]
            )
            return false
        }

        let beforeRevision = subtitleSourceRevision
        adjustSubtitleBoundary(
            segmentID: target.segmentID,
            edge: target.edge,
            behavior: target.behavior,
            targetFrame: storedPlayheadFrame,
            context: lookupContext,
            // This command explicitly DETACHES a diamond. Do not let the
            // ordinary near-gap magnet pull the requested edge back onto it.
            allowsSingleGapSnapping: false
        )
        let didChange = subtitleSourceRevision != beforeRevision
        logAutomation(
            "trackpad_subtitle_boundary_alignment",
            fields: [
                "source": .string(source),
                "segment_id": .string(target.segmentID.uuidString),
                "edge": .string(target.edge.rawValue),
                "playhead_frame": .int(playheadFrame),
                "stored_playhead_frame": .int(storedPlayheadFrame),
                "distance_frames": .int(target.distanceFrames),
                "detached_attached_boundary": .bool(
                    target.reason == "attached_diamond_detach"
                ),
                "outcome": .string(didChange ? "applied" : "no_change")
            ]
        )
        return didChange
    }

    func resolvedTabTimingLookupContext(
        fps: Double,
        totalFrames: Int
    ) -> (context: SubtitleBoundaryDragContext, cacheHit: Bool) {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let fpsMilliframe = Int((normalizedFPS * 1_000).rounded())
        let resolvedTotalFrames = max(1, totalFrames)
        if let cached = subtitleBoundaryLookupContextCache,
           cached.signature == subtitleSourceRevision,
           cached.fpsMilliframe == fpsMilliframe,
           cached.totalFrames == resolvedTotalFrames {
            return (cached.context, true)
        }

        let context = SubtitleBoundaryAdjustment.lookupContext(
            from: subtitles,
            fps: normalizedFPS,
            totalFrames: resolvedTotalFrames
        )
        subtitleBoundaryLookupContextCache = SubtitleBoundaryLookupContextCache(
            signature: subtitleSourceRevision,
            fpsMilliframe: fpsMilliframe,
            totalFrames: resolvedTotalFrames,
            context: context
        )
        return (context, false)
    }

    private func scheduleTabTimingLookupContextPrewarm(
        revision: Int,
        rows: [SubtitleSegment],
        fps: Double,
        totalFrames: Int
    ) {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let fpsMilliframe = Int((normalizedFPS * 1_000).rounded())
        let resolvedTotalFrames = max(1, totalFrames)
        DispatchQueue.main.async { [weak self] in
            guard let self, self.subtitleSourceRevision == revision else {
                return
            }
            Task.detached(priority: .userInitiated) {
                let context = SubtitleBoundaryAdjustment.lookupContext(
                    from: rows,
                    fps: normalizedFPS,
                    totalFrames: resolvedTotalFrames
                )
                await MainActor.run { [weak self] in
                    guard let self,
                          self.subtitleSourceRevision == revision else {
                        return
                    }
                    self.subtitleBoundaryLookupContextCache =
                        SubtitleBoundaryLookupContextCache(
                            signature: revision,
                            fpsMilliframe: fpsMilliframe,
                            totalFrames: resolvedTotalFrames,
                            context: context
                        )
                }
            }
        }
    }
}

nonisolated enum SubtitleSeamAlignment {
    /// Aligns a leading silence to the playhead and ripples its complete
    /// following suffix. Persisted silence rows in that suffix move with the
    /// real cues, so no row is left behind at the old frame.
    static func leadingSilenceRippleRows(
        in source: [SubtitleSegment],
        gap: SilenceGapPlayheadPolicy.Resolution,
        playheadFrame: Int,
        fps: Double
    ) -> [SubtitleSegment]? {
        guard let followingSubtitleID = gap.followingSubtitleID,
              let followingOffset = source.firstIndex(where: {
                  $0.id == followingSubtitleID && !$0.isGap
              }),
              let delta = SilenceGapPlayheadPolicy.leadingGapRippleDelta(
                  gapStartFrame: gap.gapStartFrame,
                  gapEndFrame: gap.gapEndFrame,
                  playheadFrame: playheadFrame
              ) else {
            return nil
        }

        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        // A persisted silence can sit between the projected leading gap and
        // the first real cue. Move that row with the suffix too; otherwise
        // the first cue would move across a stale gap and create an overlap.
        let persistedGapOffset = source.firstIndex(where: {
            $0.id == gap.gapSegmentID && $0.isGap
        })
        let suffixStart = persistedGapOffset.map { $0 + 1 }
            ?? source.firstIndex(where: { segment in
                FrameClockSync.segmentFrameRange(
                    for: segment,
                    fps: normalizedFPS
                ).lowerBound >= gap.gapEndFrame
            })
            ?? followingOffset
        var adjusted = source
        for offset in suffixStart..<source.count {
            let segment = source[offset]
            let range = FrameClockSync.segmentFrameRange(
                for: segment,
                fps: normalizedFPS
            )
            let (startFrame, startOverflow) = range.lowerBound
                .addingReportingOverflow(delta)
            let (endFrame, endOverflow) = range.upperBound
                .addingReportingOverflow(delta)
            guard !startOverflow,
                  !endOverflow,
                  startFrame >= 0,
                  endFrame > startFrame else {
                return nil
            }
            adjusted[offset] = segment.updatingTiming(
                startFrame: startFrame,
                endFrame: endFrame,
                fps: normalizedFPS
            )
        }

        if let persistedGapOffset {
            if playheadFrame == gap.gapStartFrame {
                adjusted.remove(at: persistedGapOffset)
            } else {
                adjusted[persistedGapOffset] = source[persistedGapOffset].updatingTiming(
                    startFrame: gap.gapStartFrame,
                    endFrame: playheadFrame,
                    fps: normalizedFPS
                )
            }
        }

        return adjusted == source ? nil : adjusted
    }

    static func alignedRows(
        in source: [SubtitleSegment],
        leftSegmentID: UUID,
        rightSegmentID: UUID,
        seamFrame: Int,
        fps: Double,
        removingGapIDs: Set<UUID> = []
    ) -> [SubtitleSegment]? {
        guard let leftOffset = source.firstIndex(where: {
            $0.id == leftSegmentID && !$0.isGap
        }),
        let rightOffset = source.firstIndex(where: {
            $0.id == rightSegmentID && !$0.isGap
        }),
        leftOffset < rightOffset else {
            return nil
        }

        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let leftRange = FrameClockSync.segmentFrameRange(
            for: source[leftOffset],
            fps: normalizedFPS
        )
        let rightRange = FrameClockSync.segmentFrameRange(
            for: source[rightOffset],
            fps: normalizedFPS
        )
        guard seamFrame >= leftRange.lowerBound + 1,
              seamFrame <= rightRange.upperBound - 1 else {
            return nil
        }

        var adjusted: [SubtitleSegment] = []
        adjusted.reserveCapacity(source.count - removingGapIDs.count)
        for segment in source {
            if removingGapIDs.contains(segment.id) {
                continue
            }
            if segment.id == leftSegmentID {
                adjusted.append(
                    segment.updatingTiming(
                        startFrame: leftRange.lowerBound,
                        endFrame: seamFrame,
                        fps: normalizedFPS
                    )
                )
            } else if segment.id == rightSegmentID {
                adjusted.append(
                    segment.updatingTiming(
                        startFrame: seamFrame,
                        endFrame: rightRange.upperBound,
                        fps: normalizedFPS
                    )
                )
            } else {
                adjusted.append(segment)
            }
        }
        return adjusted == source ? nil : adjusted
    }
}

private extension ContentViewModel {
    struct TabTimingTarget {
        let segmentID: UUID
        let edge: SubtitleBoundaryEdge
        let behavior: SubtitleBoundaryDragBehavior
        let reason: String
        let distanceFrames: Int
    }

    /// Owner (2026-07-29): "[자막][무음][자막] 인 경우 무음세그먼트에서 `I` 아이콘을
    /// 누르면 양쪽 자막이 현재 플레이해드에 맞춰지게 수정".
    ///
    /// IMPORTANT!! Timing alignment changes visible timeline truth, and the
    /// silence paths may change multiple rows at once, so each path must stay
    /// a single commit: one `subtitles` assignment plus one
    /// `registerSubtitleEdit`, or Undo would need multiple presses to restore
    /// the edit.
    ///
    /// The silence is resolved through `SilenceGapPlayheadPolicy` — the same
    /// projected rows and gap-inclusive frame projection that publish the
    /// editor highlight. The previous implementation walked the RAW document
    /// instead, where ordinary silence between two captions is not a row at
    /// all, so it only ever fired on documents whose silence had been persisted
    /// by a split/delete. Highlighted silence and aligned silence are now the
    /// same row by construction.
    ///
    /// Leading silence ripples the complete following caption suffix to the
    /// playhead. Trailing silence remains one-sided: with no following caption
    /// there is no suffix to align, so it falls through to nearest-edge logic.
    func applyTabTimingSilenceBridgeIfNeeded(
        source: String,
        playheadFrame: Int,
        fps: Double
    ) -> Bool {
        guard let gap = silenceGapAtPlayhead(
            using: timelineDerivedState(),
            playheadFrame: playheadFrame
        ) else {
            return false
        }

        let before = subtitles
        if gap.precedingSubtitleID == nil,
           let followingSubtitleID = gap.followingSubtitleID,
           let adjusted = SubtitleSeamAlignment.leadingSilenceRippleRows(
               in: before,
               gap: gap,
               playheadFrame: playheadFrame,
               fps: fps
           ) {
            subtitles = preservingSubtitlePersistentIndices(adjusted, basedOn: before)
            selectedSubtitleID = followingSubtitleID
            registerSubtitleEdit(before: before)
            statusMessage = AppUIStrings.segmentBoundaryAdjustedMessage
            logAutomation(
                "subtitle_tab_timing_requested",
                fields: [
                    "source": .string(source),
                    "target_segment_id": .string(followingSubtitleID.uuidString),
                    "target_edge": .string(SubtitleBoundaryEdge.start.rawValue),
                    "target_behavior": .string(SubtitleBoundaryDragBehavior.singleEdgeMove.rawValue),
                    "target_reason": .string("leading_silence_ripple"),
                    "playhead_frame": .int(playheadFrame),
                    "distance_frames": .int(gap.gapEndFrame - playheadFrame)
                ]
            )
            logAutomation(
                "subtitle_tab_timing_leading_silence_ripple_applied",
                fields: [
                    "source": .string(source),
                    "gap_segment_id": .string(gap.gapSegmentID.uuidString),
                    "gap_start_frame": .int(gap.gapStartFrame),
                    "gap_end_frame": .int(gap.gapEndFrame),
                    "playhead_frame": .int(playheadFrame),
                    "ripple_delta_frames": .int(playheadFrame - gap.gapEndFrame),
                    "following_segment_id": .string(followingSubtitleID.uuidString),
                    "before_count": .int(before.count),
                    "after_count": .int(adjusted.count),
                    "status": .string("ok")
                ]
            )
            return true
        }

        guard gap.bridgesTwoSubtitles,
              let leftSegmentID = gap.precedingSubtitleID,
              let rightSegmentID = gap.followingSubtitleID,
              // Fail closed: only retime when the playhead provably grows BOTH
              // captions, so this branch can never author a zero-length caption.
              SilenceGapPlayheadPolicy.alignmentGrowsBothCaptions(
                  leftEndFrame: gap.gapStartFrame,
                  rightStartFrame: gap.gapEndFrame,
                  playheadFrame: playheadFrame
              ) else {
            return false
        }

        guard let leftOffset = before.firstIndex(where: { $0.id == leftSegmentID }),
              let rightOffset = before.firstIndex(where: { $0.id == rightSegmentID }),
              leftOffset < rightOffset else {
            return false
        }

        // Persisted silence rows inside the pair (a split/delete materialized
        // them) disappear with the gap they describe. Synthesized silence has
        // no row to remove — closing the two captions is enough.
        let removedGapIDs = before[(leftOffset + 1)..<rightOffset]
            .filter(\.isGap)
            .map(\.id)
        let removedGapIDSet = Set(removedGapIDs)

        // 계약 8: transition insertion/resizing and the `I` action share this
        // exact frame-native seam operation. Keeping the pure mutation here
        // prevents either caller from drifting onto a seconds-based minimum.
        guard let adjusted = SubtitleSeamAlignment.alignedRows(
            in: before,
            leftSegmentID: leftSegmentID,
            rightSegmentID: rightSegmentID,
            seamFrame: playheadFrame,
            fps: fps,
            removingGapIDs: removedGapIDSet
        ) else {
            return false
        }
        let resolvedRows = removedGapIDs.isEmpty
            ? adjusted
            : SubtitleTimelineRows.renumber(adjusted)

        subtitles = preservingSubtitlePersistentIndices(resolvedRows, basedOn: before)
        selectedSubtitleID = leftSegmentID
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.segmentBoundaryAdjustedMessage
        logAutomation(
            "subtitle_tab_timing_requested",
            fields: [
                "source": .string(source),
                "target_segment_id": .string(leftSegmentID.uuidString),
                "target_edge": .string(SubtitleBoundaryEdge.end.rawValue),
                "target_behavior": .string(SubtitleBoundaryDragBehavior.pairedBoundary.rawValue),
                "target_reason": .string("silence_bridge"),
                "playhead_frame": .int(playheadFrame),
                "distance_frames": .int(0)
            ]
        )
        logAutomation(
            "subtitle_tab_timing_silence_bridge_applied",
            fields: [
                "source": .string(source),
                "left_segment_id": .string(leftSegmentID.uuidString),
                "right_segment_id": .string(rightSegmentID.uuidString),
                "gap_segment_id": .string(gap.gapSegmentID.uuidString),
                "gap_start_frame": .int(gap.gapStartFrame),
                "gap_end_frame": .int(gap.gapEndFrame),
                "removed_gap_ids": .string(AutomationLogger.idList(removedGapIDs)),
                "removed_gap_count": .int(removedGapIDs.count),
                "playhead_frame": .int(playheadFrame),
                "before_count": .int(before.count),
                "after_count": .int(resolvedRows.count),
                "status": .string("ok")
            ]
        )
        return true
    }

    static func resolveTabTimingTarget(
        rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        playheadFrame: Int,
        fps: Double,
        lookupContext: SubtitleBoundaryDragContext
    ) -> TabTimingTarget? {
        if let attachedTarget = closestAttachedTabTimingTarget(
            playheadFrame: playheadFrame,
            fps: fps,
            lookupContext: lookupContext
        ) {
            return attachedTarget
        }

        if let containingTarget = containingSegmentTabTimingTarget(
            rows: rows,
            ranges: ranges,
            playheadFrame: playheadFrame,
            fps: fps,
            lookupContext: lookupContext
        ) {
            return containingTarget
        }

        if let gapTarget = gapExtensionTabTimingTarget(
            rows: rows,
            ranges: ranges,
            playheadFrame: playheadFrame,
            lookupContext: lookupContext
        ) {
            return gapTarget
        }

        return nearestSegmentTabTimingTarget(
            rows: rows,
            playheadFrame: playheadFrame,
            fps: fps,
            lookupContext: lookupContext
        )
    }

    static func nearestTrackpadBoundaryTarget(
        playheadFrame: Int,
        totalFrames: Int,
        lookupContext: SubtitleBoundaryDragContext
    ) -> TabTimingTarget? {
        guard var candidate = closestTabTimingBoundaryCandidate(
            in: lookupContext.orderedBoundaryCandidates,
            to: playheadFrame,
            maximumDistanceFrames: max(1, totalFrames)
        ),
        lookupContext.rows.indices.contains(candidate.rowIndex),
        candidate.frame != playheadFrame else {
            return nil
        }

        if candidate.isAttached {
            if playheadFrame < candidate.frame,
               candidate.edge == .start {
                let previousIndex = candidate.rowIndex - 1
                guard lookupContext.rows.indices.contains(previousIndex),
                      !lookupContext.rows[previousIndex].isGap,
                      let previousRange = lookupContext.ranges[
                        lookupContext.rows[previousIndex].id
                      ] else {
                    return nil
                }
                candidate = .init(
                    rowIndex: previousIndex,
                    frame: previousRange.endFrame,
                    edge: .end,
                    isAttached: true
                )
            } else if playheadFrame > candidate.frame,
                      candidate.edge == .end {
                let nextIndex = candidate.rowIndex + 1
                guard lookupContext.rows.indices.contains(nextIndex),
                      !lookupContext.rows[nextIndex].isGap,
                      let nextRange = lookupContext.ranges[
                        lookupContext.rows[nextIndex].id
                      ] else {
                    return nil
                }
                candidate = .init(
                    rowIndex: nextIndex,
                    frame: nextRange.startFrame,
                    edge: .start,
                    isAttached: true
                )
            }
        }

        guard candidate.frame != playheadFrame else { return nil }
        return TabTimingTarget(
            segmentID: lookupContext.rows[candidate.rowIndex].id,
            edge: candidate.edge,
            // This command owns one arrow only. The detached-diamond policy
            // clamps the edge to its surrounding silence and never trims,
            // merges, pushes, or deletes another subtitle.
            behavior: .diamondMove,
            reason: candidate.isAttached
                ? "attached_diamond_detach"
                : "nearest_segment_edge",
            distanceFrames: abs(candidate.frame - playheadFrame)
        )
    }

    static func closestAttachedTabTimingTarget(
        playheadFrame: Int,
        fps: Double,
        lookupContext: SubtitleBoundaryDragContext
    ) -> TabTimingTarget? {
        let searchFrames = max(1, FrameClockSync.frame(for: 0.75, fps: fps, mode: .ceil))
        guard let candidate = closestTabTimingBoundaryCandidate(
            in: lookupContext.orderedAttachedBoundaryCandidates,
            to: playheadFrame,
            maximumDistanceFrames: searchFrames
        ),
        lookupContext.rows.indices.contains(candidate.rowIndex) else {
            return nil
        }
        return TabTimingTarget(
            segmentID: lookupContext.rows[candidate.rowIndex].id,
            edge: candidate.edge,
            behavior: .pairedBoundary,
            reason: "attached_diamond",
            distanceFrames: abs(candidate.frame - playheadFrame)
        )
    }

    static func containingSegmentTabTimingTarget(
        rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        playheadFrame: Int,
        fps: Double,
        lookupContext: SubtitleBoundaryDragContext
    ) -> TabTimingTarget? {
        let starts = lookupContext.realRowStartFrames
        guard !starts.isEmpty else { return nil }
        var position = upperBoundFrameIndex(in: starts, frame: playheadFrame) - 1
        var firstContainingPosition: Int?
        while position >= 0 {
            let rowIndex = lookupContext.realRowIndices[position]
            guard lookupContext.rows.indices.contains(rowIndex) else {
                return nil
            }
            let segment = lookupContext.rows[rowIndex]
            if let range = lookupContext.ranges[segment.id],
               playheadFrame >= range.startFrame,
               playheadFrame <= range.endFrame {
                firstContainingPosition = position
            }
            guard position > 0,
                  lookupContext.realRowPrefixMaxEndFrames[position - 1]
                    >= playheadFrame else {
                break
            }
            position -= 1
        }
        guard let firstContainingPosition else { return nil }
        let rowIndex = lookupContext.realRowIndices[firstContainingPosition]
        let segment = lookupContext.rows[rowIndex]
        guard let range = lookupContext.ranges[segment.id] else { return nil }
        let startDistance = abs(playheadFrame - range.startFrame)
        let endDistance = abs(range.endFrame - playheadFrame)
        let edge: SubtitleBoundaryEdge =
            startDistance <= endDistance ? .start : .end
        let isAttached = SubtitleBoundaryAdjustment.isAttachedBoundary(
            from: rows,
            segmentID: segment.id,
            edge: edge,
            fps: fps,
            frameRanges: ranges,
            context: lookupContext
        )
        return TabTimingTarget(
            segmentID: segment.id,
            edge: edge,
            behavior: isAttached ? .pairedBoundary : .singleEdge,
            reason: "containing_segment",
            distanceFrames: min(startDistance, endDistance)
        )
    }

    static func gapExtensionTabTimingTarget(
        rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        playheadFrame: Int,
        lookupContext: SubtitleBoundaryDragContext
    ) -> TabTimingTarget? {
        let starts = lookupContext.realRowStartFrames
        guard starts.count >= 2 else { return nil }
        let rightPosition = lowerBoundFrameIndex(
            in: starts,
            frame: playheadFrame
        )
        guard rightPosition > 0,
              rightPosition < lookupContext.realRowIndices.count else {
            return nil
        }
        let leftRowIndex = lookupContext.realRowIndices[rightPosition - 1]
        let rightRowIndex = lookupContext.realRowIndices[rightPosition]
        guard rows.indices.contains(leftRowIndex),
              rows.indices.contains(rightRowIndex) else {
            return nil
        }
        let left = rows[leftRowIndex]
        let right = rows[rightRowIndex]
        guard let leftRange = ranges[left.id],
              let rightRange = ranges[right.id],
              leftRange.endFrame < rightRange.startFrame,
              playheadFrame >= leftRange.endFrame,
              playheadFrame <= rightRange.startFrame else {
            return nil
        }
        let leftDistance = abs(playheadFrame - leftRange.endFrame)
        let rightDistance = abs(rightRange.startFrame - playheadFrame)
        if leftDistance <= rightDistance {
            return TabTimingTarget(
                segmentID: left.id,
                edge: .end,
                behavior: .singleEdge,
                reason: "gap_extension",
                distanceFrames: leftDistance
            )
        }
        return TabTimingTarget(
            segmentID: right.id,
            edge: .start,
            behavior: .singleEdge,
            reason: "gap_extension",
            distanceFrames: rightDistance
        )
    }

    static func nearestSegmentTabTimingTarget(
        rows: [SubtitleSegment],
        playheadFrame: Int,
        fps: Double,
        lookupContext: SubtitleBoundaryDragContext
    ) -> TabTimingTarget? {
        let maximumDistanceFrames = max(1, FrameClockSync.frame(for: 0.75, fps: fps, mode: .ceil))
        guard let candidate = closestTabTimingBoundaryCandidate(
            in: lookupContext.orderedBoundaryCandidates,
            to: playheadFrame,
            maximumDistanceFrames: maximumDistanceFrames
        ),
        rows.indices.contains(candidate.rowIndex) else {
            return nil
        }
        return TabTimingTarget(
            segmentID: rows[candidate.rowIndex].id,
            edge: candidate.edge,
            behavior: candidate.isAttached ? .pairedBoundary : .singleEdge,
            reason: "nearest_segment_edge",
            distanceFrames: abs(candidate.frame - playheadFrame)
        )
    }

    static func closestTabTimingBoundaryCandidate(
        in candidates: [SubtitleBoundaryDragContext.BoundaryLookupCandidate],
        to playheadFrame: Int,
        maximumDistanceFrames: Int
    ) -> SubtitleBoundaryDragContext.BoundaryLookupCandidate? {
        guard !candidates.isEmpty else { return nil }
        let lowerFrame = playheadFrame - max(0, maximumDistanceFrames)
        let upperFrame = playheadFrame + max(0, maximumDistanceFrames)
        var index = lowerBoundBoundaryCandidateIndex(
            in: candidates,
            frame: lowerFrame
        )
        var best:
            SubtitleBoundaryDragContext.BoundaryLookupCandidate?
        var bestDistance = Int.max
        while index < candidates.count {
            let candidate = candidates[index]
            guard candidate.frame <= upperFrame else { break }
            let distance = abs(candidate.frame - playheadFrame)
            let isEarlierDocumentCandidate: Bool
            if let best {
                isEarlierDocumentCandidate =
                    candidate.rowIndex < best.rowIndex
                    || (
                        candidate.rowIndex == best.rowIndex
                        && candidate.edge == .start
                        && best.edge == .end
                    )
            } else {
                isEarlierDocumentCandidate = true
            }
            if distance < bestDistance
                || (
                    distance == bestDistance
                    && isEarlierDocumentCandidate
                ) {
                best = candidate
                bestDistance = distance
            }
            index += 1
        }
        return best
    }

    static func lowerBoundBoundaryCandidateIndex(
        in candidates: [SubtitleBoundaryDragContext.BoundaryLookupCandidate],
        frame: Int
    ) -> Int {
        var lower = 0
        var upper = candidates.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if candidates[middle].frame < frame {
                lower = middle + 1
            } else {
                upper = middle
            }
        }
        return lower
    }

    static func lowerBoundFrameIndex(
        in frames: [Int],
        frame: Int
    ) -> Int {
        var lower = 0
        var upper = frames.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if frames[middle] < frame {
                lower = middle + 1
            } else {
                upper = middle
            }
        }
        return lower
    }

    static func upperBoundFrameIndex(
        in frames: [Int],
        frame: Int
    ) -> Int {
        var lower = 0
        var upper = frames.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if frames[middle] <= frame {
                lower = middle + 1
            } else {
                upper = middle
            }
        }
        return lower
    }

    func recordContentBoundarySummaryUpdate(enableMagnetSnapping: Bool) {
        boundaryDragAdjustmentSummary?.recordUpdate(enableMagnetSnapping: enableMagnetSnapping)
    }

    func recordContentBoundaryAdjustedRows(startedAt: TimeInterval) {
        boundaryDragAdjustmentSummary?.recordAdjustedRows(
            elapsedMS: (ProcessInfo.processInfo.systemUptime - startedAt) * 1_000
        )
    }

    func recordContentBoundarySingleGapAttachmentLookup(startedAt: TimeInterval) {
        boundaryDragAdjustmentSummary?.recordSingleGapAttachmentLookup(
            elapsedMS: (ProcessInfo.processInfo.systemUptime - startedAt) * 1_000
        )
    }

    func emitContentBoundaryAdjustmentSummary(status: String) {
        guard let summary = boundaryDragAdjustmentSummary else { return }
        boundaryDragAdjustmentSummary = nil
        logAutomation(
            "nle_boundary_recomputation_summary",
            fields: summary.fields(status: status)
        )
    }
}
