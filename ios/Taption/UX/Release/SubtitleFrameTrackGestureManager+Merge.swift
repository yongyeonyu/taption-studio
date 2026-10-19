import SwiftUI

extension SubtitleFrameTrackGestureManager {
    func beginSegmentLongPressMerge(
        segmentID: UUID,
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState,
        inputRoute: String = "per_block_overlay",
        dragScreenX: CGFloat? = nil,
        contentWidth: CGFloat? = nil,
        totalFrames: Int? = nil,
        contentOffsetX: CGFloat = 0,
        pinsMidpointToPlayhead: Bool = true
    ) {
        guard activeSegmentMoveDragKey == nil,
              activeSegmentLongPressSelectionAction == nil else {
            return
        }
        guard let selectionRange = SubtitleBoundaryAdjustment.frameRanges(from: subtitles, fps: videoState.normalizedFPS)[segmentID] else {
            return
        }
        callbacks?.onCancelSubtitleSelectionMove()
        activeSegmentLongPressInputRoute = inputRoute
        activeSegmentLongPressCorrelationID = UUID().uuidString
        activeSegmentLongPressUpdateCount = 0
        activeSegmentLongPressStartedUptime = ProcessInfo.processInfo.systemUptime
        // Gesture adapters report the touch in timeline-content coordinates.
        // Convert it once to viewport coordinates so the center 60% remains a
        // fixed no-scroll zone regardless of the current pan position.
        let resolvedDragContentX = dragScreenX.flatMap { value in
            value.isFinite ? value : nil
        }
        let resolvedContentOffsetX = contentOffsetX.isFinite
            ? contentOffsetX
            : 0
        let resolvedDragViewportX = resolvedDragContentX.flatMap { value in
            let viewportX = value + resolvedContentOffsetX
            return viewportX.isFinite ? viewportX : nil
        }
        segmentMoveInitialDragScreenX = resolvedDragViewportX
        activeSegmentMoveDragScreenX = resolvedDragViewportX
        segmentMoveHasPhysicalHorizontalMovement = false
        segmentMoveGrabOffsetFrames = nil
        segmentMoveFingerContentWidth = nil
        segmentMoveInitialContentOffsetX = nil
        segmentMoveLatestFingerContentOffsetX = nil
        segmentMoveUsesFingerAnchoredGeometry = false
        segmentMovePinsMidpointToPlayhead = pinsMidpointToPlayhead
        segmentMovePinnedOriginalPlayheadFrame = pinsMidpointToPlayhead
            ? videoState.currentFrame
            : nil
        if let resolvedDragContentX,
           let contentWidth,
           contentWidth.isFinite,
           contentWidth > 0,
           let totalFrames,
           totalFrames > 0 {
            let transform = TimelineFrameXTransform(
                contentWidth: contentWidth,
                totalFrames: totalFrames
            )
            let touchedFrame = transform.contentFrame(
                atContentX: resolvedDragContentX
            )
            segmentMoveGrabOffsetFrames = touchedFrame - selectionRange.startFrame
            segmentMoveFingerContentWidth = contentWidth
            segmentMoveInitialContentOffsetX = resolvedContentOffsetX
            segmentMoveLatestFingerContentOffsetX = resolvedContentOffsetX
            segmentMoveUsesFingerAnchoredGeometry = true
        }
        if pinsMidpointToPlayhead {
            segmentMoveUsesFingerAnchoredGeometry = false
        }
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
        fields["input_route"] = .string(inputRoute)
        fields["interaction_id"] = .string(
            activeSegmentLongPressCorrelationID
        )
        AutomationLogger.shared.log("subtitle_segment_long_press_selection_began", fields: fields)
        // Every real or silence timeline block is a move target, regardless of
        // whether it was highlighted before the touch. Enter the move session
        // at long-press activation so the source is replaced immediately by
        // the lifted presentation; horizontal translation then only updates
        // that already-mounted preview.
        beginSegmentMove(
            segmentID: segmentID,
            subtitles: subtitles,
            videoState: videoState,
            visualKind: .segmentReorder
        )
        if pinsMidpointToPlayhead {
            callbacks?.onScrubToFrame(
                (selectionRange.startFrame + selectionRange.endFrame) / 2,
                false
            )
        }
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
        magnetSnappingStrengthStep: Int = 0,
        contentWidth: CGFloat? = nil,
        contentOffsetX: CGFloat? = nil
    ) -> Int? {
        guard activeSegmentLongPressSelectionAction?.anchorSegmentID == segmentID else { return nil }
        updateSegmentMoveDragScreenX(translationX: translationX)
        let moveDirection = SubtitleSegmentInteractionEngineAdapter.moveDirection(
            for: translationX
        )
        guard SubtitleSegmentInteractionEngineAdapter.shouldPublishReorderUpdate(
            direction: moveDirection,
            targetStartFrame: targetFrame,
            sourceStartFrame:
                activeSegmentLongPressSelectionAction?.startFrame ?? -1,
            priorUpdateCount: activeSegmentLongPressUpdateCount
        ) else {
            return nil
        }
        activeSegmentLongPressUpdateCount += 1
        if dragSegmentID(from: activeSegmentMoveDragKey) != segmentID {
            beginSegmentMove(
                segmentID: segmentID,
                subtitles: subtitles,
                videoState: videoState,
                visualKind: .segmentReorder
            )
        }
        let resolvedTargetStartFrame = fingerAnchoredTargetStartFrame(
            fallback: targetFrame,
            contentWidth: contentWidth,
            contentOffsetX: contentOffsetX,
            totalFrames: totalFrames
        )
        if let targetStartFrame = resolvedTargetStartFrame {
            let resolvedFrame = updateSegmentMove(
                segmentID: segmentID,
                targetStartFrame: targetStartFrame,
                subtitles: subtitles,
                videoState: videoState,
                totalFrames: totalFrames,
                enableMagnetSnapping: enableMagnetSnapping,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep
            )
            return resolvedFrame
        }
        return nil
    }

    func isBoundaryArrowReordering(
        _ segmentID: UUID,
        edge: SubtitleBoundaryEdge
    ) -> Bool {
        isSegmentReordering(segmentID)
            && activeSegmentLongPressSelectionAction?.anchorSegmentID == segmentID
            && activeSegmentLongPressInputRoute
                == SubtitleBoundaryArrowLongPressRoutingState.inputRoute(
                    for: edge
                )
    }

    func finishSegmentLongPressMerge(
        segmentID: UUID,
        translationX: CGFloat,
        targetFrame: Int?,
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState,
        totalFrames: Int,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = 0,
        contentWidth: CGFloat? = nil,
        contentOffsetX: CGFloat? = nil
    ) {
        updateSegmentMoveDragScreenX(translationX: translationX)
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
        guard SubtitleSegmentLongPressMergeGesturePolicy.direction(
            for: translationX
        ) != nil else {
            AutomationLogger.shared.log(
                "subtitle_segment_long_press_selection_release_rejected",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "reason": .string("below_horizontal_translation_threshold"),
                    "translation_x": .double(Double(translationX)),
                    "minimum_translation_x": .double(Double(
                        SubtitleSegmentLongPressMergeGesturePolicy.minimumHorizontalTranslation
                    )),
                    "target_frame": .int(targetFrame ?? -1)
                ]
            )
            cancelSegmentMove()
            clearSegmentLongPressMerge()
            return
        }
        let resolvedTargetStartFrame = fingerAnchoredTargetStartFrame(
            fallback: targetFrame,
            contentWidth: contentWidth,
            contentOffsetX: contentOffsetX,
            totalFrames: totalFrames
        )
        guard let targetStartFrame = resolvedTargetStartFrame,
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
        fields["input_route"] = .string(activeSegmentLongPressInputRoute)
        fields["interaction_id"] = .string(
            activeSegmentLongPressCorrelationID
        )
        fields["update_count"] = .int(activeSegmentLongPressUpdateCount)
        fields["hold_duration_ms"] = .double(
            max(
                0,
                ProcessInfo.processInfo.systemUptime
                    - (activeSegmentLongPressStartedUptime
                        ?? ProcessInfo.processInfo.systemUptime)
            ) * 1_000
        )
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
            "active_segment_move_key": .string(activeSegmentMoveDragKey ?? ""),
            "input_route": .string(activeSegmentLongPressInputRoute),
            "interaction_id": .string(activeSegmentLongPressCorrelationID),
            "update_count": .int(activeSegmentLongPressUpdateCount)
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

    func cancelSegmentMoveForSystemInterruption() {
        // An interruption can swallow the gesture's end callback, so any
        // other live drag preview is cancelled with the move. Idle sessions
        // are left alone: their cancel callbacks are not no-ops.
        if activeBoundaryDragKey != nil || activeBoundaryDragFrame != nil {
            cancelBoundaryDrag()
        }
        if activeSelectionMoveDragKey != nil {
            cancelSelectionMove()
        }
        if subtitleMoveModeSegmentID != nil {
            cancelSubtitleMoveMode()
            return
        }
        if let segmentID = activeSegmentLongPressSelectionAction?
            .anchorSegmentID {
            cancelSegmentLongPressMerge(segmentID: segmentID)
            return
        }
        guard activeSegmentMoveDragKey != nil else { return }
        cancelSegmentMove()
    }

    func clearSegmentLongPressMerge() {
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
        activeSegmentLongPressInputRoute = ""
        activeSegmentLongPressCorrelationID = ""
        activeSegmentLongPressUpdateCount = 0
        activeSegmentLongPressStartedUptime = nil
        segmentMoveInitialDragScreenX = nil
        activeSegmentMoveDragScreenX = nil
        segmentMoveHasPhysicalHorizontalMovement = false
        segmentMoveGrabOffsetFrames = nil
        segmentMoveFingerContentWidth = nil
        segmentMoveInitialContentOffsetX = nil
        segmentMoveLatestFingerContentOffsetX = nil
        segmentMoveUsesFingerAnchoredGeometry = false
        segmentMovePinsMidpointToPlayhead = false
        segmentMovePinnedOriginalPlayheadFrame = nil
    }

    private func updateSegmentMoveDragScreenX(translationX: CGFloat) {
        guard translationX.isFinite,
              let segmentMoveInitialDragScreenX else {
            return
        }
        if abs(translationX)
            >= SubtitleSegmentMoveEdgeAutoScrollPolicy
                .minimumHorizontalMovement {
            segmentMoveHasPhysicalHorizontalMovement = true
        }
        activeSegmentMoveDragScreenX =
            segmentMoveInitialDragScreenX + translationX
    }

    private func fingerAnchoredTargetStartFrame(
        fallback: Int?,
        contentWidth: CGFloat?,
        contentOffsetX: CGFloat?,
        totalFrames: Int
    ) -> Int? {
        let currentContentWidth = contentWidth.flatMap { value in
            value.isFinite && value > 0 ? value : nil
        } ?? segmentMoveFingerContentWidth
        guard segmentMoveUsesFingerAnchoredGeometry,
              let screenX = activeSegmentMoveDragScreenX,
              let grabOffsetFrames = segmentMoveGrabOffsetFrames,
              let currentContentWidth,
              let contentOffsetX,
              contentOffsetX.isFinite else {
            return fallback
        }
        let previousContentWidth = segmentMoveFingerContentWidth
        let previousContentOffsetX = segmentMoveLatestFingerContentOffsetX
        let transform = TimelineFrameXTransform(
            contentWidth: currentContentWidth,
            totalFrames: totalFrames
        )
        let touchedFrame = transform.viewportFrame(
            atViewportX: screenX,
            contentOffsetX: contentOffsetX
        )
        if let previousContentWidth,
           previousContentWidth != currentContentWidth,
           let previousContentOffsetX {
            let pendingFrameDelta = wholeSegmentMoveAutoScrollFrameDelta
            let previousTouchedFrame = TimelineFrameXTransform(
                contentWidth: previousContentWidth,
                totalFrames: totalFrames
            ).viewportFrame(
                atViewportX: screenX,
                contentOffsetX: previousContentOffsetX
            )
            let layoutReflectedPendingScroll = pendingFrameDelta != 0
                && touchedFrame == previousTouchedFrame + pendingFrameDelta
            segmentMoveInitialContentOffsetX = contentOffsetX
            segmentMoveLatestFingerContentOffsetX = contentOffsetX
            if layoutReflectedPendingScroll {
                wholeSegmentMoveAutoScrollContentOffsetDelta = 0
                wholeSegmentMoveAutoScrollFrameDelta = 0
            } else {
                wholeSegmentMoveAutoScrollContentOffsetDelta = -transform
                    .contentDelta(forFrameDelta: pendingFrameDelta)
            }
        }
        segmentMoveFingerContentWidth = currentContentWidth
        // Rebase only the auto-scroll distance that this layout snapshot
        // actually reflects. In fixed-center mode the playhead can advance
        // while this gesture closure still carries its old content offset;
        // clearing all compensation there made the viewport keep scrolling
        // while the held subtitle froze and then snapped back on release.
        segmentMoveLatestFingerContentOffsetX = contentOffsetX
        refreshFingerAnchoredAutoScrollFrameDelta(
            contentWidth: currentContentWidth,
            totalFrames: totalFrames
        )
        return touchedFrame - grabOffsetFrames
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
