import SwiftUI

extension SubtitleFrameTrackGestureManager {
    func beginSegmentLongPressMerge(
        segmentID: UUID,
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState
    ) {
        guard let selectionRange = SubtitleBoundaryAdjustment.frameRanges(from: subtitles, fps: videoState.normalizedFPS)[segmentID] else {
            return
        }
        lastSegmentLongPressMergeDiagnosticSignature = nil
        callbacks?.onCancelSubtitleSelectionMove()
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeSegmentLongPressSelectionAction = SubtitleSegmentSelectionActionState(
                anchorSegmentID: segmentID,
                selectedSegmentIDs: [segmentID],
                targetSegmentID: nil,
                direction: nil,
                startFrame: selectionRange.startFrame,
                endFrame: selectionRange.endFrame
            )
        }
        callbacks?.onUserNavigationStarted()
        var fields = AutomationLogger.selectionFields(
            prefix: "selection",
            selection: activeSegmentLongPressSelectionAction ?? SubtitleSegmentSelectionActionState(
                anchorSegmentID: segmentID,
                selectedSegmentIDs: [segmentID],
                targetSegmentID: nil,
                direction: nil,
                startFrame: selectionRange.startFrame,
                endFrame: selectionRange.endFrame
            )
        )
        fields["segment_id"] = .string(segmentID.uuidString)
        fields["fps"] = .double(videoState.normalizedFPS)
        fields["source_count"] = .int(subtitles.count)
        AutomationLogger.shared.log("subtitle_segment_long_press_selection_began", fields: fields)
    }

    @discardableResult
    func updateSegmentLongPressMerge(
        segmentID: UUID,
        translationX: CGFloat,
        targetFrame: Int?,
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState,
        totalFrames: Int,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = 0
    ) -> Int? {
        let _ = translationX
        guard activeSegmentLongPressSelectionAction?.anchorSegmentID == segmentID else { return nil }
        if dragSegmentID(from: activeSegmentMoveDragKey) != segmentID {
            beginSegmentMove(
                segmentID: segmentID,
                subtitles: subtitles,
                videoState: videoState
            )
        }
        let resolvedFrame: Int?
        if let targetStartFrame = targetFrame {
            resolvedFrame = updateSegmentMove(
                segmentID: segmentID,
                targetStartFrame: targetStartFrame,
                subtitles: subtitles,
                videoState: videoState,
                totalFrames: totalFrames,
                enableMagnetSnapping: enableMagnetSnapping,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep
            )
        } else {
            resolvedFrame = nil
        }
        // Signature-dedup the per-drag-change diagnostic, matching the sibling
        // `updateSegmentMove` / `updateSelectionMove` gestures: a paused finger
        // keeps the same (segment, target, resolved) tuple, so skip rebuilding
        // the O(n) selection field dictionary and the disk write when nothing
        // material changed. The move side effects above always run.
        let signature = "\(segmentID.uuidString)|\(targetFrame ?? -1)|\(resolvedFrame ?? -1)"
        if signature != lastSegmentLongPressMergeDiagnosticSignature {
            lastSegmentLongPressMergeDiagnosticSignature = signature
            var fields: [String: AutomationLogValue] = [
                "segment_id": .string(segmentID.uuidString),
                "translation_x": .double(Double(translationX)),
                "target_frame": .int(targetFrame ?? -1),
                "source_count": .int(subtitles.count),
                "total_frames": .int(totalFrames),
                "enable_magnet_snapping": .bool(enableMagnetSnapping),
                "magnet_snapping_strength_step": .int(magnetSnappingStrengthStep)
            ]
            if let selection = activeSegmentLongPressSelectionAction {
                fields.merge(AutomationLogger.selectionFields(prefix: "selection", selection: selection), uniquingKeysWith: { _, new in new })
            }
            fields["resolved_preview_start_frame"] = .int(resolvedFrame ?? -1)
            AutomationLogger.shared.log("subtitle_segment_long_press_selection_updated", fields: fields)
        }
        return resolvedFrame
    }

    func finishSegmentLongPressMerge(
        segmentID: UUID,
        translationX: CGFloat,
        targetFrame: Int?,
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState,
        totalFrames: Int,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = 0
    ) {
        let _ = translationX
        guard activeSegmentLongPressSelectionAction?.anchorSegmentID == segmentID else {
            AutomationLogger.shared.log(
                "subtitle_segment_long_press_selection_release_rejected",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "reason": .string("missing_active_selection"),
                    "translation_x": .double(Double(translationX)),
                    "target_frame": .int(targetFrame ?? -1)
                ]
            )
            clearSegmentLongPressMerge()
            return
        }
        guard let targetStartFrame = targetFrame,
              dragSegmentID(from: activeSegmentMoveDragKey) == segmentID else {
            AutomationLogger.shared.log(
                "subtitle_segment_long_press_selection_release_rejected",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "reason": .string("missing_target_or_move_drag"),
                    "translation_x": .double(Double(translationX)),
                    "target_frame": .int(targetFrame ?? -1),
                    "active_segment_move_key": .string(activeSegmentMoveDragKey ?? "")
                ]
            )
            cancelSegmentMove()
            clearSegmentLongPressMerge()
            return
        }
        var fields: [String: AutomationLogValue] = [
            "segment_id": .string(segmentID.uuidString),
            "translation_x": .double(Double(translationX)),
            "target_start_frame": .int(targetStartFrame),
            "total_frames": .int(totalFrames),
            "enable_magnet_snapping": .bool(enableMagnetSnapping),
            "magnet_snapping_strength_step": .int(magnetSnappingStrengthStep)
        ]
        if let selection = activeSegmentLongPressSelectionAction {
            fields.merge(AutomationLogger.selectionFields(prefix: "selection", selection: selection), uniquingKeysWith: { _, new in new })
        }
        AutomationLogger.shared.log("subtitle_segment_long_press_selection_release_resolved", fields: fields)
        finishSegmentMove(
            segmentID: segmentID,
            targetStartFrame: targetStartFrame,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: totalFrames,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        clearSegmentLongPressMerge()
    }

    func cancelSegmentLongPressMerge(segmentID: UUID) {
        guard activeSegmentLongPressSelectionAction?.anchorSegmentID == segmentID else { return }
        var fields: [String: AutomationLogValue] = [
            "segment_id": .string(segmentID.uuidString),
            "active_segment_move_key": .string(activeSegmentMoveDragKey ?? "")
        ]
        if let selection = activeSegmentLongPressSelectionAction {
            fields.merge(AutomationLogger.selectionFields(prefix: "selection", selection: selection), uniquingKeysWith: { _, new in new })
        }
        AutomationLogger.shared.log("subtitle_segment_long_press_selection_cancelled", fields: fields)
        if dragSegmentID(from: activeSegmentMoveDragKey) == segmentID {
            cancelSegmentMove()
        }
        clearSegmentLongPressMerge()
    }

    func selectionDragKey(for selection: SubtitleSegmentSelectionActionState) -> String {
        "\(selection.anchorSegmentID.uuidString)-selection"
    }

    func updateSegmentLongPressSelectionAction(_ selection: SubtitleSegmentSelectionActionState?) {
        guard selection != activeSegmentLongPressSelectionAction else { return }
        if let selection {
            AutomationLogger.shared.log(
                "subtitle_segment_long_press_selection_state_updated",
                fields: AutomationLogger.selectionFields(prefix: "selection", selection: selection)
            )
        } else if let previous = activeSegmentLongPressSelectionAction {
            AutomationLogger.shared.log(
                "subtitle_segment_long_press_selection_state_cleared",
                fields: AutomationLogger.selectionFields(prefix: "selection", selection: previous)
            )
        }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeSegmentLongPressSelectionAction = selection
        }
    }

    func clearSegmentLongPressMerge() {
        lastSegmentLongPressMergeDiagnosticSignature = nil
        if let selection = activeSegmentLongPressSelectionAction {
            AutomationLogger.shared.log(
                "subtitle_segment_long_press_selection_cleared",
                fields: AutomationLogger.selectionFields(prefix: "selection", selection: selection)
            )
        }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeSegmentLongPressSelectionAction = nil
        }
    }

    func forcedSegmentSelectionAction(
        in visibleRealBlocks: [SegmentTimelineBlock],
        fps: Double,
        subtitles: [SubtitleSegment]
    ) -> SubtitleSegmentSelectionActionState? {
        guard let anchor = visibleRealBlocks.first?.segment,
              let target = visibleRealBlocks.dropFirst().first?.segment else {
            return nil
        }
        let targetFrame = FrameClockSync.segmentFrameRange(for: target, fps: fps).lowerBound
        return SubtitleSegmentSelectionActionState.resolve(
            from: subtitles,
            anchorSegmentID: anchor.id,
            translationX: SubtitleSegmentLongPressMergeGesturePolicy.minimumHorizontalTranslation + 8,
            targetFrame: targetFrame,
            fps: fps
        )
    }

    func isMergePreviewActive(segmentID: UUID, edge: SubtitleBoundaryEdge) -> Bool {
        guard let preview = activeBoundaryMergePreview,
              preview.draggedSegmentID == segmentID else {
            return false
        }
        switch (preview.target, edge) {
        case (.previous, .start), (.next, .end):
            return true
        default:
            return false
        }
    }

    func updateBoundaryMergePreview(_ preview: SubtitleSegmentMergeProposal?) {
        guard preview != activeBoundaryMergePreview else { return }
        AutomationLogger.shared.log(
            preview == nil ? "subtitle_boundary_merge_preview_cleared" : "subtitle_boundary_merge_preview_updated",
            fields: AutomationLogger.proposalFields(prefix: "proposal", proposal: preview)
        )
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeBoundaryMergePreview = preview
        }
    }
}
