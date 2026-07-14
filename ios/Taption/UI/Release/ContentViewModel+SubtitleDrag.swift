import Foundation
import Combine

// MARK: - Subtitle Boundary Drag & Segment Move Extension
extension ContentViewModel {
    func beginSubtitleBoundaryDrag(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior = .pairedBoundary
    ) {
        PerformanceInteractionIntervalRecorder.shared.begin(.drag)
        flushDeferredPlaybackTimelineCacheInvalidationIfNeeded(reason: "boundary_drag_started")
        flushDeferredPlayheadSnapCandidateRefreshIfNeeded(reason: "boundary_drag_started")
        selectedSubtitleID = segmentID
        let dragSource: [SubtitleSegment]
        let dragContext: SubtitleBoundaryDragContext
        if let session = timelineDragSession?.boundary,
           session.segmentID == segmentID,
           session.edge == edge {
            dragSource = session.originalSubtitles
            dragContext = session.dragContext
        } else {
            dragSource = subtitles
            dragContext = SubtitleBoundaryAdjustment.dragContext(
                from: subtitles,
                fps: videoState.normalizedFPS,
                totalFrames: editableTimelineTotalFrames
            )
        }
        timelineDragSession = .boundary(SubtitleBoundaryDragSession(
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            originalSubtitles: dragSource,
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
        guard subtitles.contains(where: { $0.id == segmentID && !$0.isGap }) else { return }
        PerformanceInteractionIntervalRecorder.shared.begin(.drag)
        flushDeferredPlaybackTimelineCacheInvalidationIfNeeded(reason: "segment_move_started")
        flushDeferredPlayheadSnapCandidateRefreshIfNeeded(reason: "segment_move_started")
        selectedSubtitleID = segmentID
        let moveContext = SubtitleBoundaryAdjustment.dragContext(
            from: subtitles,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames
        )
        timelineDragSession = .segmentMove(SubtitleSegmentMoveSession(
            segmentID: segmentID,
            originalSubtitles: subtitles,
            moveContext: moveContext
        ))
        let segment = subtitles.first(where: { $0.id == segmentID })
        logAutomation(
            "subtitle_segment_move_started",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "source_count": .int(subtitles.count),
                "source_real_count": .int(subtitles.filter { !$0.isGap }.count),
                "source_gap_count": .int(subtitles.filter(\.isGap).count),
                "segment_index": .int(segment?.index ?? -1),
                "segment_start_frame": .int(segment.map { FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).lowerBound } ?? -1),
                "segment_end_frame": .int(segment.map { FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).upperBound } ?? -1),
                "display_fps": .int(PlaybackRefreshClock.supportedDisplayFPS()),
                "status": .string("ok")
            ]
        )
    }

    func finishSubtitleSegmentMove(segmentID: UUID, targetStartFrame: Int) {
        defer { PerformanceInteractionIntervalRecorder.shared.end(.drag) }
        let before = subtitleSegmentMoveSource(segmentID: segmentID)
        let rows = finishedSubtitleSegmentMoveRows(
            from: before,
            segmentID: segmentID,
            targetStartFrame: targetStartFrame
        )
        timelineDragSession = nil
        selectedSubtitleID = segmentID
        // D1 v2: keep the timeline cache warm across timing-only move commits
        // (and fingerprint-reinstall it on unchanged releases).
        let previousTimelineCache = timelineCache
        guard rows != before else {
            subtitles = before
            installTimelineTimingSpliceAfterCommit(
                before: before,
                previousTimelineCache: previousTimelineCache
            )
            flushPendingWhisperProgressiveSnapshotAfterDrag(reason: "segment_move_unchanged")
            flushPendingSpeechAutoCaptionSegmentsAfterDrag(reason: "segment_move_unchanged")
            return
        }
        subtitles = preservingSubtitlePersistentIndices(rows, basedOn: before)
        installTimelineTimingSpliceAfterCommit(
            before: before,
            previousTimelineCache: previousTimelineCache
        )
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.subtitleSegmentMovedMessage
        let moved = subtitles.first(where: { $0.id == segmentID })
        logAutomation(
            "subtitle_segment_moved",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "target_start_frame": .int(targetStartFrame),
                "before_index": .int(before.first(where: { $0.id == segmentID })?.index ?? -1),
                "original_index": .int(before.first(where: { $0.id == segmentID })?.index ?? -1),
                "result_index": .int(moved?.index ?? -1),
                "reordered_index": .int(moved?.index ?? -1),
                "moving_segment_count": .int(1),
                "result_start_frame": .int(moved.map { FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).lowerBound } ?? -1),
                "result_end_frame": .int(moved.map { FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).upperBound } ?? -1),
                "before_count": .int(before.count),
                "after_count": .int(rows.count),
                "status": .string("ok")
            ]
        )
        flushPendingWhisperProgressiveSnapshotAfterDrag(reason: "segment_move_finished")
        flushPendingSpeechAutoCaptionSegmentsAfterDrag(
            reason: "segment_move_finished",
            preservingSegmentIDs: Self.changedSubtitleIDs(before: before, after: rows)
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
        let before = subtitleSelectionMoveSource(selection)
        let rows = movedSubtitleSelectionRows(
            from: before,
            selection: selection,
            targetStartFrame: targetStartFrame
        )
        timelineDragSession = nil
        selectedSubtitleID = selection.anchorSegmentID
        let previousTimelineCache = timelineCache
        guard rows != before else {
            subtitles = before
            installTimelineTimingSpliceAfterCommit(
                before: before,
                previousTimelineCache: previousTimelineCache
            )
            flushPendingWhisperProgressiveSnapshotAfterDrag(reason: "selection_move_unchanged")
            flushPendingSpeechAutoCaptionSegmentsAfterDrag(reason: "selection_move_unchanged")
            return
        }
        subtitles = preservingSubtitlePersistentIndices(rows, basedOn: before)
        installTimelineTimingSpliceAfterCommit(
            before: before,
            previousTimelineCache: previousTimelineCache
        )
        registerSubtitleEdit(before: before)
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

    func finishSubtitleBoundaryDrag(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior = .pairedBoundary,
        targetFrame: Int
    ) {
        defer { PerformanceInteractionIntervalRecorder.shared.end(.drag) }
        let before = subtitleBoundaryDragSource(segmentID: segmentID, edge: edge, behavior: behavior)
        recordContentBoundarySummaryUpdate(enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping)
        let singleGapStarted = ProcessInfo.processInfo.systemUptime
        let adjustedTargetFrame = singleGapCloseAdjustedTargetFrame(
            from: before,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            targetFrame: targetFrame
        )
        recordContentBoundarySingleGapAttachmentLookup(startedAt: singleGapStarted)
        let adjustedRowsStarted = ProcessInfo.processInfo.systemUptime
        let rows = adjustedSubtitleRows(
            from: before,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            targetFrame: adjustedTargetFrame
        )
        let resultingRealIDs = Set(rows.filter { !$0.isGap }.map(\.id))
        let overwrittenSegmentIDs = before
            .filter { !$0.isGap && $0.id != segmentID && !resultingRealIDs.contains($0.id) }
            .map(\.id)
        recordContentBoundaryAdjustedRows(startedAt: adjustedRowsStarted)
        timelineDragSession = nil
        selectedSubtitleID = segmentID
        let previousTimelineCache = timelineCache
        guard rows != before else {
            subtitles = before
            installTimelineTimingSpliceAfterCommit(
                before: before,
                previousTimelineCache: previousTimelineCache
            )
            emitContentBoundaryAdjustmentSummary(status: "unchanged")
            flushPendingWhisperProgressiveSnapshotAfterDrag(reason: "boundary_drag_unchanged")
            flushPendingSpeechAutoCaptionSegmentsAfterDrag(reason: "boundary_drag_unchanged")
            return
        }
        subtitles = preservingSubtitlePersistentIndices(rows, basedOn: before)
        installTimelineTimingSpliceAfterCommit(
            before: before,
            previousTimelineCache: previousTimelineCache
        )
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.segmentBoundaryAdjustedMessage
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
                "before_count": .int(before.count),
                "after_count": .int(rows.count),
                "result_start_frame": .int(rows.first(where: { $0.id == segmentID }).map { FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).lowerBound } ?? -1),
                "result_end_frame": .int(rows.first(where: { $0.id == segmentID }).map { FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).upperBound } ?? -1),
                "status": .string("ok")
            ]
        )
        emitContentBoundaryAdjustmentSummary(status: "finished")
        flushPendingWhisperProgressiveSnapshotAfterDrag(reason: "boundary_drag_finished")
        flushPendingSpeechAutoCaptionSegmentsAfterDrag(
            reason: "boundary_drag_finished",
            preservingSegmentIDs: Self.changedSubtitleIDs(before: before, after: rows)
        )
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
        let behavior: SubtitleBoundaryDragBehavior = sourceIsAttached ? .pairedBoundary : .singleEdge
        let preserveDetachedGapOverflowContract = currentIsAttached && !sourceIsAttached
        let proposalUsesMagnetSnapping =
            preserveDetachedGapOverflowContract
                ? false
                : editorInterfaceSettings.enableMagnetSnapping

        if let proposal = SubtitleSegmentMergeProposal.resolveForDrag(
            from: source,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            targetFrame: targetFrame,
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
            fields["current_is_attached"] = .bool(currentIsAttached)
            fields["source_is_attached"] = .bool(sourceIsAttached)
            fields["proposal_uses_magnet_snapping"] = .bool(proposalUsesMagnetSnapping)
            fields["is_overwrite_triggered"] = .bool(proposal.allowsOverwrite)
            fields["overwritten_segment_ids"] = .string(AutomationLogger.idList(proposal.coveredSegmentIDs))
            logAutomation("subtitle_boundary_adjustment_requested_merge_popup", fields: fields)
            emitContentBoundaryAdjustmentSummary(status: "merge_proposal_requested")
            return proposal
        }

        let singleGapStarted = ProcessInfo.processInfo.systemUptime
        let singleGapAttachmentFrame = SubtitleFrameTrackGestureManager.singleGapAttachmentFrameIfNearOneGapClose(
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
            magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
        )
        recordContentBoundaryAdjustedRows(startedAt: adjustedRowsStarted)
        guard rows != before else { return nil }
        let resultingRealIDs = Set(rows.filter { !$0.isGap }.map(\.id))
        let overwrittenSegmentIDs = before
            .filter { !$0.isGap && $0.id != segmentID && !resultingRealIDs.contains($0.id) }
            .map(\.id)
        let previousTimelineCache = timelineCache
        subtitles = preservingSubtitlePersistentIndices(rows, basedOn: before)
        installTimelineTimingSpliceAfterCommit(
            before: before,
            previousTimelineCache: previousTimelineCache
        )
        selectedSubtitleID = segmentID
        registerSubtitleEdit(before: before)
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
                "adjustment_uses_magnet_snapping": .bool(adjustmentUsesMagnetSnapping),
                "before_count": .int(before.count),
                "after_count": .int(rows.count),
                "status": .string("ok")
            ]
        )
        return nil
    }

    func subtitleBoundaryDragSource(segmentID: UUID, edge: SubtitleBoundaryEdge) -> [SubtitleSegment] {
        subtitleBoundaryDragSource(segmentID: segmentID, edge: edge, behavior: .pairedBoundary)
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
        let source = subtitles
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
            dragContext: dragContext
        ))
        return source
    }

    func singleGapCloseAdjustedTargetFrame(
        from source: [SubtitleSegment],
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior,
        targetFrame: Int
    ) -> Int {
        guard behavior == .singleEdge else { return targetFrame }
        return SubtitleFrameTrackGestureManager.singleGapAttachmentFrameIfNearOneGapClose(
            source: source,
            segmentID: segmentID,
            edge: edge,
            requestedFrame: targetFrame,
            fps: videoState.normalizedFPS,
            enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping
        ) ?? targetFrame
    }

    func adjustedSubtitleRows(
        from source: [SubtitleSegment],
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior = .pairedBoundary,
        targetFrame: Int
    ) -> [SubtitleSegment] {
        let usesBoundaryMoveMagnets = behavior == .singleEdgeMove
            ? true
            : editorInterfaceSettings.enableMagnetSnapping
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
            context: timelineDragSession?.boundary?.dragContext,
            enableMagnetSnapping: usesBoundaryMoveMagnets,
            magnetSnappingStrengthStep: boundaryMoveMagnetStrengthStep
        )
    }

    func subtitleSegmentMoveSource(segmentID: UUID) -> [SubtitleSegment] {
        if let session = timelineDragSession?.segmentMove,
           session.segmentID == segmentID {
            return session.originalSubtitles
        }
        let source = subtitles
        let moveContext = SubtitleBoundaryAdjustment.dragContext(
            from: source,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames
        )
        timelineDragSession = .segmentMove(SubtitleSegmentMoveSession(
            segmentID: segmentID,
            originalSubtitles: source,
            moveContext: moveContext
        ))
        return source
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

    func movedSubtitleRows(
        from source: [SubtitleSegment],
        segmentID: UUID,
        targetStartFrame: Int
    ) -> [SubtitleSegment] {
        let useWholeSegmentMoveMagnets = editorInterfaceSettings.enableMagnetSnapping
        return SubtitleBoundaryAdjustment.movedRows(
            from: source,
            segmentID: segmentID,
            targetStartFrame: targetStartFrame,
            fps: videoState.normalizedFPS,
            totalFrames: subtitleSegmentMoveTotalFrames(from: source, segmentID: segmentID),
            context: timelineDragSession?.segmentMove?.moveContext,
            enableMagnetSnapping: useWholeSegmentMoveMagnets,
            magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
        )
    }

    func finishedSubtitleSegmentMoveRows(
        from source: [SubtitleSegment],
        segmentID: UUID,
        targetStartFrame: Int
    ) -> [SubtitleSegment] {
        let useWholeSegmentMoveMagnets = editorInterfaceSettings.enableMagnetSnapping
        return SubtitleBoundaryAdjustment.finishedWholeSegmentMoveRows(
            from: source,
            segmentID: segmentID,
            targetStartFrame: targetStartFrame,
            fps: videoState.normalizedFPS,
            totalFrames: subtitleSegmentMoveTotalFrames(from: source, segmentID: segmentID),
            context: timelineDragSession?.segmentMove?.moveContext,
            enableMagnetSnapping: useWholeSegmentMoveMagnets,
            magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
        )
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
        targetFrame: Int
    ) {
        let before = subtitles
        let adjustedTargetFrame = singleGapCloseAdjustedTargetFrame(
            from: before,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            targetFrame: targetFrame
        )
        let rows = adjustedSubtitleRows(
            from: before,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            targetFrame: adjustedTargetFrame
        )
        guard rows != before else { return }
        let previousTimelineCache = timelineCache
        subtitles = preservingSubtitlePersistentIndices(rows, basedOn: before)
        installTimelineTimingSpliceAfterCommit(
            before: before,
            previousTimelineCache: previousTimelineCache
        )
        selectedSubtitleID = segmentID
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.segmentBoundaryAdjustedMessage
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
                "result_start_frame": .int(rows.first(where: { $0.id == segmentID }).map { FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).lowerBound } ?? -1),
                "result_end_frame": .int(rows.first(where: { $0.id == segmentID }).map { FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).upperBound } ?? -1),
                "status": .string("ok")
            ]
        )
    }

    func handleTabShortcutPressed(source: String = "keyboard_tab") -> SubtitleSegmentMergeProposal? {
        let playheadFrame = videoState.currentFrame
        let fps = videoState.normalizedFPS
        let totalFrames = editableTimelineTotalFrames

        let rows = SubtitleTimelineRows.renumber(subtitles)
        let ranges = SubtitleBoundaryAdjustment.frameRangesByID(from: rows, fps: fps)
        if applyTabTimingSilenceBridgeIfNeeded(
            source: source,
            rows: rows,
            ranges: ranges,
            playheadFrame: playheadFrame,
            fps: fps
        ) {
            return nil
        }

        guard let target = Self.resolveTabTimingTarget(
            rows: rows,
            ranges: ranges,
            playheadFrame: playheadFrame,
            fps: fps
        ) else {
            return nil
        }

        logAutomation(
            "subtitle_tab_timing_requested",
            fields: [
                "source": .string(source),
                "target_segment_id": .string(target.segmentID.uuidString),
                "target_edge": .string(target.edge.rawValue),
                "target_behavior": .string(target.behavior.rawValue),
                "target_reason": .string(target.reason),
                "playhead_frame": .int(playheadFrame),
                "distance_frames": .int(target.distanceFrames)
            ]
        )

        if let proposal = SubtitleSegmentMergeProposal.resolveForDrag(
            from: rows,
            segmentID: target.segmentID,
            edge: target.edge,
            behavior: target.behavior,
            targetFrame: playheadFrame,
            fps: fps,
            totalFrames: totalFrames,
            enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
            magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
        ) {
            return proposal
        }

        if target.behavior == .pairedBoundary {
            adjustSubtitleBoundary(
                segmentID: target.segmentID,
                edge: target.edge,
                behavior: .pairedBoundary,
                targetFrame: playheadFrame
            )
            return nil
        }

        adjustSubtitleBoundary(
            segmentID: target.segmentID,
            edge: target.edge,
            behavior: .singleEdge,
            targetFrame: playheadFrame
        )
        return nil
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

    struct TabTimingSilenceBridge {
        let rows: [SubtitleSegment]
        let leftSegmentID: UUID
        let rightSegmentID: UUID
        let removedGapIDs: [UUID]
    }

    func applyTabTimingSilenceBridgeIfNeeded(
        source: String,
        rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        playheadFrame: Int,
        fps: Double
    ) -> Bool {
        guard let bridge = Self.tabTimingSilenceBridge(
            rows: rows,
            ranges: ranges,
            playheadFrame: playheadFrame,
            fps: fps
        ) else {
            return false
        }

        let before = subtitles
        guard bridge.rows != before else { return false }

        let previousTimelineCache = timelineCache
        subtitles = preservingSubtitlePersistentIndices(bridge.rows, basedOn: before)
        installTimelineTimingSpliceAfterCommit(
            before: before,
            previousTimelineCache: previousTimelineCache
        )
        selectedSubtitleID = bridge.leftSegmentID
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.segmentBoundaryAdjustedMessage
        logAutomation(
            "subtitle_tab_timing_requested",
            fields: [
                "source": .string(source),
                "target_segment_id": .string(bridge.leftSegmentID.uuidString),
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
                "left_segment_id": .string(bridge.leftSegmentID.uuidString),
                "right_segment_id": .string(bridge.rightSegmentID.uuidString),
                "removed_gap_ids": .string(AutomationLogger.idList(bridge.removedGapIDs)),
                "removed_gap_count": .int(bridge.removedGapIDs.count),
                "playhead_frame": .int(playheadFrame),
                "before_count": .int(before.count),
                "after_count": .int(bridge.rows.count),
                "status": .string("ok")
            ]
        )
        return true
    }

    static func tabTimingSilenceBridge(
        rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        playheadFrame: Int,
        fps: Double
    ) -> TabTimingSilenceBridge? {
        guard rows.contains(where: \.isGap) else { return nil }
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        var leftIndex: Int?

        for index in rows.indices {
            if rows[index].isGap { continue }

            if let left = leftIndex {
                let gapRange = (left + 1)..<index
                let gapRows = rows[gapRange].filter(\.isGap)
                if !gapRows.isEmpty,
                   let leftFrameRange = ranges[rows[left].id],
                   let rightFrameRange = ranges[rows[index].id],
                   leftFrameRange.endFrame <= playheadFrame,
                   playheadFrame <= rightFrameRange.startFrame {
                    let playheadTime = FrameClockSync.time(for: playheadFrame, fps: normalizedFPS)
                    let gapIDs = Set(gapRows.map(\.id))
                    let adjusted = rows.compactMap { segment -> SubtitleSegment? in
                        if gapIDs.contains(segment.id) {
                            return nil
                        }
                        if segment.id == rows[left].id {
                            return segment.updatingTiming(start: segment.start, end: playheadTime)
                        }
                        if segment.id == rows[index].id {
                            return segment.updatingTiming(start: playheadTime, end: segment.end)
                        }
                        return segment
                    }
                    return TabTimingSilenceBridge(
                        rows: SubtitleTimelineRows.renumber(adjusted),
                        leftSegmentID: rows[left].id,
                        rightSegmentID: rows[index].id,
                        removedGapIDs: gapRows.map(\.id)
                    )
                }
            }
            leftIndex = index
        }
        return nil
    }

    static func resolveTabTimingTarget(
        rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        playheadFrame: Int,
        fps: Double
    ) -> TabTimingTarget? {
        if let attachedTarget = closestAttachedTabTimingTarget(
            rows: rows,
            ranges: ranges,
            playheadFrame: playheadFrame,
            fps: fps
        ) {
            return attachedTarget
        }

        if let containingTarget = containingSegmentTabTimingTarget(
            rows: rows,
            ranges: ranges,
            playheadFrame: playheadFrame,
            fps: fps
        ) {
            return containingTarget
        }

        if let gapTarget = gapExtensionTabTimingTarget(
            rows: rows,
            ranges: ranges,
            playheadFrame: playheadFrame
        ) {
            return gapTarget
        }

        return nearestSegmentTabTimingTarget(
            rows: rows,
            ranges: ranges,
            playheadFrame: playheadFrame,
            fps: fps
        )
    }

    static func closestAttachedTabTimingTarget(
        rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        playheadFrame: Int,
        fps: Double
    ) -> TabTimingTarget? {
        let searchFrames = max(1, FrameClockSync.frame(for: 0.75, fps: fps, mode: .ceil))
        var best: TabTimingTarget?
        for segment in rows where !segment.isGap {
            guard let range = ranges[segment.id] else { continue }
            for edge in [SubtitleBoundaryEdge.start, .end] {
                guard SubtitleBoundaryAdjustment.isAttachedBoundary(
                    from: rows,
                    segmentID: segment.id,
                    edge: edge,
                    fps: fps,
                    frameRanges: ranges
                ) else {
                    continue
                }
                let frame = edge == .start ? range.startFrame : range.endFrame
                let distance = abs(frame - playheadFrame)
                guard distance <= searchFrames else { continue }
                if best.map({ distance < $0.distanceFrames }) ?? true {
                    best = TabTimingTarget(
                        segmentID: segment.id,
                        edge: edge,
                        behavior: .pairedBoundary,
                        reason: "attached_diamond",
                        distanceFrames: distance
                    )
                }
            }
        }
        return best
    }

    static func containingSegmentTabTimingTarget(
        rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        playheadFrame: Int,
        fps: Double
    ) -> TabTimingTarget? {
        for segment in rows where !segment.isGap {
            guard let range = ranges[segment.id],
                  playheadFrame >= range.startFrame,
                  playheadFrame <= range.endFrame else {
                continue
            }
            let startDistance = abs(playheadFrame - range.startFrame)
            let endDistance = abs(range.endFrame - playheadFrame)
            let edge: SubtitleBoundaryEdge = startDistance <= endDistance ? .start : .end
            let isAttached = SubtitleBoundaryAdjustment.isAttachedBoundary(
                from: rows,
                segmentID: segment.id,
                edge: edge,
                fps: fps,
                frameRanges: ranges
            )
            return TabTimingTarget(
                segmentID: segment.id,
                edge: edge,
                behavior: isAttached ? .pairedBoundary : .singleEdge,
                reason: "containing_segment",
                distanceFrames: min(startDistance, endDistance)
            )
        }
        return nil
    }

    static func gapExtensionTabTimingTarget(
        rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        playheadFrame: Int
    ) -> TabTimingTarget? {
        let realRows = rows.filter { !$0.isGap }
        guard realRows.count >= 2 else { return nil }
        for index in 0..<(realRows.count - 1) {
            let left = realRows[index]
            let right = realRows[index + 1]
            guard let leftRange = ranges[left.id],
                  let rightRange = ranges[right.id],
                  leftRange.endFrame < rightRange.startFrame,
                  playheadFrame >= leftRange.endFrame,
                  playheadFrame <= rightRange.startFrame else {
                continue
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
            } else {
                return TabTimingTarget(
                    segmentID: right.id,
                    edge: .start,
                    behavior: .singleEdge,
                    reason: "gap_extension",
                    distanceFrames: rightDistance
                )
            }
        }
        return nil
    }

    static func nearestSegmentTabTimingTarget(
        rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        playheadFrame: Int,
        fps: Double
    ) -> TabTimingTarget? {
        let maximumDistanceFrames = max(1, FrameClockSync.frame(for: 0.75, fps: fps, mode: .ceil))
        var best: TabTimingTarget?
        for segment in rows where !segment.isGap {
            guard let range = ranges[segment.id] else { continue }
            for edge in [SubtitleBoundaryEdge.start, .end] {
                let frame = edge == .start ? range.startFrame : range.endFrame
                let distance = abs(frame - playheadFrame)
                let isAttached = SubtitleBoundaryAdjustment.isAttachedBoundary(
                    from: rows,
                    segmentID: segment.id,
                    edge: edge,
                    fps: fps,
                    frameRanges: ranges
                )
                if best.map({ distance < $0.distanceFrames }) ?? true {
                    best = TabTimingTarget(
                        segmentID: segment.id,
                        edge: edge,
                        behavior: isAttached ? .pairedBoundary : .singleEdge,
                        reason: "nearest_segment_edge",
                        distanceFrames: distance
                    )
                }
            }
        }
        guard let best, best.distanceFrames <= maximumDistanceFrames else { return nil }
        return best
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
