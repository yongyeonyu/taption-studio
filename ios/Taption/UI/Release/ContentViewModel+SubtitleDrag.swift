import Foundation
import Combine

// MARK: - Subtitle Boundary Drag & Segment Move Extension
extension ContentViewModel {
    func beginSubtitleBoundaryDrag(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior = .pairedBoundary
    ) {
        subtitleSegmentMoveSession = nil
        subtitleSelectionMoveSession = nil
        selectedSubtitleID = segmentID
        let dragContext = SubtitleBoundaryAdjustment.dragContext(
            from: subtitles,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames
        )
        subtitleBoundaryDragSession = SubtitleBoundaryDragSession(
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            originalSubtitles: subtitles,
            dragContext: dragContext
        )
        logAutomation(
            "subtitle_boundary_drag_started",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "edge": .string(edge.rawValue),
                "behavior": .string(behavior.rawValue),
                "display_fps": .int(PlaybackRefreshClock.supportedDisplayFPS()),
                "status": .string("ok")
            ]
        )
    }

    func beginSubtitleSegmentMove(segmentID: UUID) {
        guard subtitles.contains(where: { $0.id == segmentID && !$0.isGap }) else { return }
        subtitleBoundaryDragSession = nil
        subtitleSelectionMoveSession = nil
        selectedSubtitleID = segmentID
        let moveContext = SubtitleBoundaryAdjustment.dragContext(
            from: subtitles,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames
        )
        subtitleSegmentMoveSession = SubtitleSegmentMoveSession(
            segmentID: segmentID,
            originalSubtitles: subtitles,
            moveContext: moveContext
        )
        logAutomation(
            "subtitle_segment_move_started",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "display_fps": .int(PlaybackRefreshClock.supportedDisplayFPS()),
                "status": .string("ok")
            ]
        )
    }

    func updateSubtitleSegmentMove(segmentID: UUID, targetStartFrame: Int) {
        let source = subtitleSegmentMoveSource(segmentID: segmentID)
        let rows = movedSubtitleRows(
            from: source,
            segmentID: segmentID,
            targetStartFrame: targetStartFrame
        )
        guard rows != subtitles else { return }
        subtitles = rows
        selectedSubtitleID = segmentID
    }

    func finishSubtitleSegmentMove(segmentID: UUID, targetStartFrame: Int) {
        let before = subtitleSegmentMoveSource(segmentID: segmentID)
        let rows = movedSubtitleRows(
            from: before,
            segmentID: segmentID,
            targetStartFrame: targetStartFrame
        )
        subtitleSegmentMoveSession = nil
        subtitleSelectionMoveSession = nil
        selectedSubtitleID = segmentID
        guard rows != before else {
            subtitles = before
            return
        }
        subtitles = rows
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.subtitleSegmentMovedMessage
        logAutomation(
            "subtitle_segment_moved",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "target_start_frame": .int(targetStartFrame),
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
        subtitleBoundaryDragSession = nil
        subtitleSegmentMoveSession = nil
        selectedSubtitleID = selection.anchorSegmentID
        let moveContext = SubtitleBoundaryAdjustment.dragContext(
            from: subtitles,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames
        )
        subtitleSelectionMoveSession = SubtitleSelectionMoveSession(
            selection: selection,
            originalSubtitles: subtitles,
            moveContext: moveContext
        )
        logAutomation(
            "subtitle_selection_move_started",
            fields: [
                "anchor_segment_id": .string(selection.anchorSegmentID.uuidString),
                "selection_count": .int(selection.selectionCount),
                "display_fps": .int(PlaybackRefreshClock.supportedDisplayFPS()),
                "status": .string("ok")
            ]
        )
    }

    func updateSubtitleSelectionMove(_ selection: SubtitleSegmentSelectionActionState, targetStartFrame: Int) {
        let source = subtitleSelectionMoveSource(selection)
        let rows = movedSubtitleSelectionRows(
            from: source,
            selection: selection,
            targetStartFrame: targetStartFrame
        )
        guard rows != subtitles else { return }
        subtitles = rows
        selectedSubtitleID = selection.anchorSegmentID
    }

    func finishSubtitleSelectionMove(_ selection: SubtitleSegmentSelectionActionState, targetStartFrame: Int) {
        let before = subtitleSelectionMoveSource(selection)
        let rows = movedSubtitleSelectionRows(
            from: before,
            selection: selection,
            targetStartFrame: targetStartFrame
        )
        subtitleSelectionMoveSession = nil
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
                "selection_count": .int(selection.selectionCount),
                "target_start_frame": .int(targetStartFrame),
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
        let rows = adjustedSubtitleRows(
            from: source,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            targetFrame: targetFrame
        )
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
        let rows = adjustedSubtitleRows(
            from: before,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            targetFrame: targetFrame
        )
        subtitleBoundaryDragSession = nil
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
                "status": .string("ok")
            ]
        )
    }

    func cancelSubtitleBoundaryDrag() {
        subtitleBoundaryDragSession = nil
        subtitleSelectionMoveSession = nil
        logAutomation("subtitle_boundary_drag_cancelled", fields: ["status": .string("ok")])
    }

    func adjustSubtitleBoundary(segmentID: UUID, edge: SubtitleBoundaryEdge, targetFrame: Int) {
        let before = subtitles
        let rows = adjustedSubtitleRows(from: before, segmentID: segmentID, edge: edge, targetFrame: targetFrame)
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
                "target_frame": .int(targetFrame),
                "status": .string("ok")
            ]
        )
    }

    func subtitleBoundaryDragSource(segmentID: UUID, edge: SubtitleBoundaryEdge) -> [SubtitleSegment] {
        subtitleBoundaryDragSource(segmentID: segmentID, edge: edge, behavior: .pairedBoundary)
    }

    func subtitleBoundaryDragSource(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior
    ) -> [SubtitleSegment] {
        if let session = subtitleBoundaryDragSession,
           session.segmentID == segmentID,
           session.edge == edge,
           session.behavior == behavior {
            return session.originalSubtitles
        }
        let source = subtitles
        let dragContext = SubtitleBoundaryAdjustment.dragContext(
            from: source,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames
        )
        subtitleBoundaryDragSession = SubtitleBoundaryDragSession(
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            originalSubtitles: source,
            dragContext: dragContext
        )
        return source
    }

    func adjustedSubtitleRows(
        from source: [SubtitleSegment],
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior = .pairedBoundary,
        targetFrame: Int
    ) -> [SubtitleSegment] {
        SubtitleBoundaryAdjustment.adjustedRows(
            from: source,
            segmentID: segmentID,
            edge: edge,
            targetFrame: targetFrame,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames,
            playheadFrame: videoState.currentFrame,
            behavior: behavior,
            context: subtitleBoundaryDragSession?.dragContext
        )
    }

    func subtitleSegmentMoveSource(segmentID: UUID) -> [SubtitleSegment] {
        if let session = subtitleSegmentMoveSession,
           session.segmentID == segmentID {
            return session.originalSubtitles
        }
        let source = subtitles
        let moveContext = SubtitleBoundaryAdjustment.dragContext(
            from: source,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames
        )
        subtitleSegmentMoveSession = SubtitleSegmentMoveSession(
            segmentID: segmentID,
            originalSubtitles: source,
            moveContext: moveContext
        )
        return source
    }

    func subtitleSelectionMoveSource(_ selection: SubtitleSegmentSelectionActionState) -> [SubtitleSegment] {
        if let session = subtitleSelectionMoveSession,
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
        subtitleSelectionMoveSession = SubtitleSelectionMoveSession(
            selection: selection,
            originalSubtitles: source,
            moveContext: moveContext
        )
        return source
    }

    func movedSubtitleRows(
        from source: [SubtitleSegment],
        segmentID: UUID,
        targetStartFrame: Int
    ) -> [SubtitleSegment] {
        SubtitleBoundaryAdjustment.movedRows(
            from: source,
            segmentID: segmentID,
            targetStartFrame: targetStartFrame,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames,
            context: subtitleSegmentMoveSession?.moveContext
        )
    }

    func movedSubtitleSelectionRows(
        from source: [SubtitleSegment],
        selection: SubtitleSegmentSelectionActionState,
        targetStartFrame: Int
    ) -> [SubtitleSegment] {
        SubtitleBoundaryAdjustment.movedSelectionRows(
            from: source,
            selection: selection,
            targetStartFrame: targetStartFrame,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames,
            context: subtitleSelectionMoveSession?.moveContext
        )
    }
}
