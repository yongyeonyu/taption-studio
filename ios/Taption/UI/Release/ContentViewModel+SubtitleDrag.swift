import Foundation
import Combine

// MARK: - Subtitle Boundary Drag & Segment Move Extension
extension ContentViewModel {
    func beginSubtitleBoundaryDrag(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior = .pairedBoundary
    ) {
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
        lastSubtitleDragModelPreviewSignature = nil
        timelineDragSession = .boundary(SubtitleBoundaryDragSession(
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            originalSubtitles: dragSource,
            dragContext: dragContext
        ))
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
        selectedSubtitleID = segmentID
        let moveContext = SubtitleBoundaryAdjustment.dragContext(
            from: subtitles,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames
        )
        lastSubtitleDragModelPreviewSignature = nil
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

    func updateSubtitleSegmentMove(segmentID: UUID, targetStartFrame: Int) {
        let source = subtitleSegmentMoveSource(segmentID: segmentID)
        let signature = SubtitleDragModelPreviewSignature(
            kind: .segmentMove,
            primaryID: segmentID,
            selectedIDs: [],
            edge: nil,
            behavior: nil,
            targetFrame: targetStartFrame
        )
        guard shouldApplySubtitleDragModelPreview(signature) else { return }
        let rows = movedSubtitleRows(
            from: source,
            segmentID: segmentID,
            targetStartFrame: targetStartFrame
        )
        if usesRenderOnlySubtitleDragModelPreview {
            applySubtitleDragRenderOnlyPreview(
                rows,
                event: "subtitle_segment_move_render_preview_applied",
                primaryID: segmentID,
                selectedIDs: [],
                edge: nil,
                behavior: nil,
                targetFrame: targetStartFrame,
                sourceCount: source.count
            )
            return
        }
        guard rows != subtitles else { return }
        subtitles = rows
        selectedSubtitleID = segmentID
        let moved = rows.first(where: { $0.id == segmentID })
        logAutomation(
            "subtitle_segment_move_model_preview_applied",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "target_start_frame": .int(targetStartFrame),
                "result_index": .int(moved?.index ?? -1),
                "reordered_index": .int(moved?.index ?? -1),
                "moving_segment_count": .int(1),
                "result_start_frame": .int(moved.map { FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).lowerBound } ?? -1),
                "result_end_frame": .int(moved.map { FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).upperBound } ?? -1),
                "row_count": .int(rows.count),
                "status": .string("ok")
            ]
        )
    }

    func finishSubtitleSegmentMove(segmentID: UUID, targetStartFrame: Int) {
        let before = subtitleSegmentMoveSource(segmentID: segmentID)
        let rows = finishedSubtitleSegmentMoveRows(
            from: before,
            segmentID: segmentID,
            targetStartFrame: targetStartFrame
        )
        timelineDragSession = nil
        lastSubtitleDragModelPreviewSignature = nil
        clearSubtitleDragRenderOnlyPreview()
        selectedSubtitleID = segmentID
        guard rows != before else {
            subtitles = before
            return
        }
        subtitles = rows
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.subtitleSegmentMovedMessage
        let moved = rows.first(where: { $0.id == segmentID })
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
    }

    func beginSubtitleSelectionMove(_ selection: SubtitleSegmentSelectionActionState) {
        let selectedIDs = Set(selection.selectedSegmentIDs)
        guard !selectedIDs.isEmpty,
              subtitles.contains(where: { selectedIDs.contains($0.id) && !$0.isGap }) else {
            return
        }
        selectedSubtitleID = selection.anchorSegmentID
        let moveContext = SubtitleBoundaryAdjustment.dragContext(
            from: subtitles,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames
        )
        lastSubtitleDragModelPreviewSignature = nil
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

    func updateSubtitleSelectionMove(_ selection: SubtitleSegmentSelectionActionState, targetStartFrame: Int) {
        let source = subtitleSelectionMoveSource(selection)
        let signature = SubtitleDragModelPreviewSignature(
            kind: .selectionMove,
            primaryID: selection.anchorSegmentID,
            selectedIDs: selection.selectedSegmentIDs,
            edge: nil,
            behavior: nil,
            targetFrame: targetStartFrame
        )
        guard shouldApplySubtitleDragModelPreview(signature) else { return }
        let rows = movedSubtitleSelectionRows(
            from: source,
            selection: selection,
            targetStartFrame: targetStartFrame
        )
        if usesRenderOnlySubtitleDragModelPreview {
            applySubtitleDragRenderOnlyPreview(
                rows,
                event: "subtitle_selection_move_render_preview_applied",
                primaryID: selection.anchorSegmentID,
                selectedIDs: selection.selectedSegmentIDs,
                edge: nil,
                behavior: nil,
                targetFrame: targetStartFrame,
                sourceCount: source.count
            )
            return
        }
        guard rows != subtitles else { return }
        subtitles = rows
        selectedSubtitleID = selection.anchorSegmentID
        logAutomation(
            "subtitle_selection_move_model_preview_applied",
            fields: [
                "anchor_segment_id": .string(selection.anchorSegmentID.uuidString),
                "selected_segment_ids": .string(AutomationLogger.idList(selection.selectedSegmentIDs)),
                "selection_count": .int(selection.selectionCount),
                "moving_segment_count": .int(selection.selectionCount),
                "target_start_frame": .int(targetStartFrame),
                "row_count": .int(rows.count),
                "status": .string("ok")
            ]
        )
    }

    func finishSubtitleSelectionMove(_ selection: SubtitleSegmentSelectionActionState, targetStartFrame: Int) {
        let before = subtitleSelectionMoveSource(selection)
        let rows = movedSubtitleSelectionRows(
            from: before,
            selection: selection,
            targetStartFrame: targetStartFrame
        )
        timelineDragSession = nil
        lastSubtitleDragModelPreviewSignature = nil
        clearSubtitleDragRenderOnlyPreview()
        selectedSubtitleID = selection.anchorSegmentID
        guard rows != before else {
            subtitles = before
            return
        }
        subtitles = rows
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
    }

    func updateSubtitleBoundaryDrag(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior = .pairedBoundary,
        targetFrame: Int
    ) {
        let source = subtitleBoundaryDragSource(segmentID: segmentID, edge: edge, behavior: behavior)
        let signature = SubtitleDragModelPreviewSignature(
            kind: .boundary,
            primaryID: segmentID,
            selectedIDs: [],
            edge: edge,
            behavior: behavior,
            targetFrame: targetFrame
        )
        guard shouldApplySubtitleDragModelPreview(signature) else { return }
        let adjustedTargetFrame = singleGapCloseAdjustedTargetFrame(
            from: source,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            targetFrame: targetFrame
        )
        let rows = adjustedSubtitleRows(
            from: source,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            targetFrame: adjustedTargetFrame
        )
        if usesRenderOnlySubtitleDragModelPreview {
            applySubtitleDragRenderOnlyPreview(
                rows,
                event: "subtitle_boundary_drag_render_preview_applied",
                primaryID: segmentID,
                selectedIDs: [],
                edge: edge,
                behavior: behavior,
                targetFrame: adjustedTargetFrame,
                sourceCount: source.count
            )
            return
        }
        guard rows != subtitles else { return }
        subtitles = rows
        selectedSubtitleID = segmentID
    }

    func finishSubtitleBoundaryDrag(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior = .pairedBoundary,
        targetFrame: Int
    ) {
        let before = subtitleBoundaryDragSource(segmentID: segmentID, edge: edge, behavior: behavior)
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
        timelineDragSession = nil
        lastSubtitleDragModelPreviewSignature = nil
        clearSubtitleDragRenderOnlyPreview()
        selectedSubtitleID = segmentID
        guard rows != before else {
            subtitles = before
            return
        }
        subtitles = rows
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

    func cancelSubtitleBoundaryDrag() {
        timelineDragSession = nil
        lastSubtitleDragModelPreviewSignature = nil
        clearSubtitleDragRenderOnlyPreview()
        logAutomation("subtitle_boundary_drag_cancelled", fields: ["status": .string("ok")])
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
        let singleGapAttachmentFrame = SubtitleFrameTrackGestureManager.singleGapAttachmentFrameIfNearOneGapClose(
            source: source,
            segmentID: segmentID,
            edge: edge,
            requestedFrame: targetFrame,
            fps: fps,
            enableMagnetSnapping: true
        )
        let adjustedTargetFrame = singleGapAttachmentFrame ?? targetFrame
        let adjustmentUsesMagnetSnapping = singleGapAttachmentFrame == nil
            ? proposalUsesMagnetSnapping
            : true

        if singleGapAttachmentFrame == nil,
           let proposal = SubtitleSegmentMergeProposal.resolveForDrag(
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
            return proposal
        }

        let before = subtitles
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
        guard rows != before else { return nil }
        subtitles = rows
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
                "is_overwrite_triggered": .bool(false),
                "overwritten_segment_ids": .string(""),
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

    func shouldApplySubtitleDragModelPreview(_ signature: SubtitleDragModelPreviewSignature) -> Bool {
        guard signature != lastSubtitleDragModelPreviewSignature else { return false }
        lastSubtitleDragModelPreviewSignature = signature
        return true
    }

    var usesRenderOnlySubtitleDragModelPreview: Bool {
        subtitleDragRenderOnlyPreviewOverride
            ?? TimelineRenderPerformanceTuning.usesRenderOnlySubtitleDragPreview
    }

    func applySubtitleDragRenderOnlyPreview(
        _ rows: [SubtitleSegment],
        event: String,
        primaryID: UUID,
        selectedIDs: [UUID],
        edge: SubtitleBoundaryEdge?,
        behavior: SubtitleBoundaryDragBehavior?,
        targetFrame: Int,
        sourceCount: Int
    ) {
        if rows != subtitleDragPreviewSubtitles {
            subtitleDragPreviewSubtitles = rows
            invalidateTimelineCache()
            subtitleDragPreviewRevision &+= 1
        }
        selectedSubtitleID = primaryID
        logAutomation(
            event,
            fields: [
                "primary_segment_id": .string(primaryID.uuidString),
                "selected_segment_ids": .string(AutomationLogger.idList(selectedIDs)),
                "edge": .string(edge?.rawValue ?? ""),
                "behavior": .string(behavior?.rawValue ?? ""),
                "target_frame": .int(targetFrame),
                "source_count": .int(sourceCount),
                "preview_count": .int(rows.count),
                "reason": .string("render_only_preview"),
                "status": .string("ok")
            ]
        )
    }

    func clearSubtitleDragRenderOnlyPreview() {
        guard subtitleDragPreviewSubtitles != nil else { return }
        subtitleDragPreviewSubtitles = nil
        invalidateTimelineCache()
        subtitleDragPreviewRevision &+= 1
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
            totalFrames: editableTimelineTotalFrames,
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
            totalFrames: editableTimelineTotalFrames,
            context: timelineDragSession?.segmentMove?.moveContext,
            enableMagnetSnapping: useWholeSegmentMoveMagnets,
            magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
        )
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
        subtitles = rows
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

    func handleTabShortcutPressed() -> SubtitleSegmentMergeProposal? {
        let playheadFrame = videoState.currentFrame
        let fps = videoState.normalizedFPS
        let totalFrames = editableTimelineTotalFrames
        let minimumFrames = max(1, FrameClockSync.frame(for: 0.1, fps: fps, mode: .ceil))

        let rows = SubtitleTimelineRows.renumber(subtitles)
        let ranges = SubtitleBoundaryAdjustment.frameRangesByID(from: rows, fps: fps)

        let targetSegmentID: UUID
        let targetEdge: SubtitleBoundaryEdge
        let targetBehavior: SubtitleBoundaryDragBehavior

        if let selectedID = selectedSubtitleID,
           let selectedRange = ranges[selectedID],
           rows.contains(where: { $0.id == selectedID && !$0.isGap }) {

            targetSegmentID = selectedID

            let hasStartDiamond = SubtitleBoundaryAdjustment.isAttachedBoundary(from: rows, segmentID: selectedID, edge: .start, fps: fps, frameRanges: ranges)
            let hasEndDiamond = SubtitleBoundaryAdjustment.isAttachedBoundary(from: rows, segmentID: selectedID, edge: .end, fps: fps, frameRanges: ranges)

            let startDist = abs(selectedRange.startFrame - playheadFrame)
            let endDist = abs(selectedRange.endFrame - playheadFrame)

            targetEdge = startDist < endDist ? .start : .end
            let isAttached = targetEdge == .start ? hasStartDiamond : hasEndDiamond
            targetBehavior = isAttached ? .pairedBoundary : .singleEdge
        } else {
            var closestSegmentID: UUID? = nil
            var closestEdge: SubtitleBoundaryEdge = .start
            var closestDist = Int.max
            var isClosestAttached = false

            for index in rows.indices where !rows[index].isGap {
                let segment = rows[index]
                guard let range = ranges[segment.id] else { continue }

                let startDist = abs(range.startFrame - playheadFrame)
                let endDist = abs(range.endFrame - playheadFrame)

                let startAttached = SubtitleBoundaryAdjustment.isAttachedBoundary(from: rows, segmentID: segment.id, edge: .start, fps: fps, frameRanges: ranges)
                let endAttached = SubtitleBoundaryAdjustment.isAttachedBoundary(from: rows, segmentID: segment.id, edge: .end, fps: fps, frameRanges: ranges)

                if startDist < closestDist {
                    closestDist = startDist
                    closestSegmentID = segment.id
                    closestEdge = .start
                    isClosestAttached = startAttached
                }
                if endDist < closestDist {
                    closestDist = endDist
                    closestSegmentID = segment.id
                    closestEdge = .end
                    isClosestAttached = endAttached
                }
            }

            guard let resolvedID = closestSegmentID else { return nil }
            targetSegmentID = resolvedID
            targetEdge = closestEdge
            targetBehavior = isClosestAttached ? .pairedBoundary : .singleEdge
        }

        guard let targetIndex = rows.firstIndex(where: { $0.id == targetSegmentID }),
              let targetRange = ranges[targetSegmentID] else {
            return nil
        }

        if targetBehavior == .pairedBoundary {
            adjustSubtitleBoundary(segmentID: targetSegmentID, edge: targetEdge, behavior: .pairedBoundary, targetFrame: playheadFrame)
            return nil
        } else {
            if targetEdge == .start {
                if targetIndex > 0 {
                    let previousSegment = rows[targetIndex - 1]
                    if let previousRange = ranges[previousSegment.id] {
                        if playheadFrame <= previousRange.endFrame {
                            let before = subtitles
                            var newRanges = ranges
                            newRanges[targetSegmentID] = SubtitleBoundaryFrameRange(startFrame: playheadFrame, endFrame: targetRange.endFrame)
                            SubtitleBoundaryAdjustment.setEndAndPushLeft(
                                ranges: &newRanges,
                                rows: rows,
                                index: targetIndex - 1,
                                endFrame: playheadFrame,
                                minimumFrames: minimumFrames
                            )
                            let updatedRows = rows.map { segment -> SubtitleSegment in
                                guard let range = newRanges[segment.id] else { return segment }
                                return segment.updatingTiming(
                                    start: FrameClockSync.time(for: range.startFrame, fps: fps),
                                    end: FrameClockSync.time(for: range.endFrame, fps: fps)
                                )
                            }
                            let correctedRows = SubtitleTimelineRows.renumber(updatedRows)
                            if correctedRows != before {
                                subtitles = correctedRows
                                selectedSubtitleID = targetSegmentID
                                registerSubtitleEdit(before: before)
                                statusMessage = AppUIStrings.segmentBoundaryAdjustedMessage
                            }
                            return nil
                        }
                    }
                }
            } else {
                if targetIndex + 1 < rows.count {
                    let nextSegment = rows[targetIndex + 1]
                    if let nextRange = ranges[nextSegment.id] {
                        if playheadFrame >= nextRange.startFrame {
                            let before = subtitles
                            var newRanges = ranges
                            newRanges[targetSegmentID] = SubtitleBoundaryFrameRange(startFrame: targetRange.startFrame, endFrame: playheadFrame)
                            SubtitleBoundaryAdjustment.setStartAndPushRight(
                                ranges: &newRanges,
                                rows: rows,
                                index: targetIndex + 1,
                                startFrame: playheadFrame,
                                minimumFrames: minimumFrames
                            )
                            let updatedRows = rows.map { segment -> SubtitleSegment in
                                guard let range = newRanges[segment.id] else { return segment }
                                return segment.updatingTiming(
                                    start: FrameClockSync.time(for: range.startFrame, fps: fps),
                                    end: FrameClockSync.time(for: range.endFrame, fps: fps)
                                )
                            }
                            let correctedRows = SubtitleTimelineRows.renumber(updatedRows)
                            if correctedRows != before {
                                subtitles = correctedRows
                                selectedSubtitleID = targetSegmentID
                                registerSubtitleEdit(before: before)
                                statusMessage = AppUIStrings.segmentBoundaryAdjustedMessage
                            }
                            return nil
                        }
                    }
                }
            }

            if let proposal = SubtitleSegmentMergeProposal.resolveForDrag(
                from: subtitles,
                segmentID: targetSegmentID,
                edge: targetEdge,
                behavior: .singleEdge,
                targetFrame: playheadFrame,
                fps: fps,
                totalFrames: totalFrames,
                enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
                magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
            ) {
                return proposal
            }

            adjustSubtitleBoundary(segmentID: targetSegmentID, edge: targetEdge, behavior: .singleEdge, targetFrame: playheadFrame)
            return nil
        }
    }
}
