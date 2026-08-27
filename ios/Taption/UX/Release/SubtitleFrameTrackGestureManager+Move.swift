import SwiftUI

extension SubtitleFrameTrackGestureManager {
    @discardableResult
    func beginSubtitleMoveMode(
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState
    ) -> Bool {
        guard activeSegmentMoveDragKey == nil else { return false }
        let ranges = SubtitleBoundaryAdjustment.frameRanges(
            from: subtitles,
            fps: videoState.normalizedFPS
        )
        let realIDs = subtitles
            .filter { !$0.isGap && ranges[$0.id] != nil }
            .sorted {
                (ranges[$0.id]?.startFrame ?? 0)
                    < (ranges[$1.id]?.startFrame ?? 0)
            }
            .map(\.id)
        let containingID = realIDs.first { id in
            guard let range = ranges[id] else { return false }
            return range.startFrame <= videoState.currentFrame
                && videoState.currentFrame < range.endFrame
        }
        guard let segmentID = containingID,
              let index = realIDs.firstIndex(of: segmentID) else {
            return false
        }
        subtitleMoveModeSegmentID = segmentID
        // Keep only stationary neighbors here. `subtitleMoveModeIndex` is the
        // moving cue's insertion position among them, so multi-step reversals
        // never mistake the moving cue's original ID for the current neighbor.
        subtitleMoveModeRealSegmentIDs = realIDs.filter { $0 != segmentID }
        subtitleMoveModeOriginalIndex = index
        subtitleMoveModeIndex = index
        subtitleMoveModeLatestTargetStartFrame = ranges[segmentID]?.startFrame
        subtitleMoveModeCommitBoundaryFrame = ranges[segmentID]?.startFrame
        subtitleMoveModePreviewDirection = nil
        subtitleMoveModeDidPreview = false
        callbacks?.onTouchSelectSubtitleSegment(segmentID)
        beginSegmentLongPressMerge(
            segmentID: segmentID,
            subtitles: subtitles,
            videoState: videoState,
            inputRoute: "special_subtitle_move_mode",
            pinsMidpointToPlayhead: true
        )
        let didBegin = dragSegmentID(from: activeSegmentMoveDragKey) == segmentID
        guard didBegin else {
            cancelSegmentLongPressMerge(segmentID: segmentID)
            clearSubtitleMoveMode()
            return false
        }
        return true
    }

    func advanceSubtitleMoveMode(
        direction: SubtitleTransportMoveDirection,
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState
    ) {
        guard let segmentID = subtitleMoveModeSegmentID,
              let originalIndex = subtitleMoveModeOriginalIndex,
              let currentIndex = subtitleMoveModeIndex,
              dragSegmentID(from: activeSegmentMoveDragKey) == segmentID else {
            return
        }
        let nextIndex = direction == .previous
            ? currentIndex - 1
            : currentIndex + 1
        guard nextIndex >= 0,
              nextIndex <= subtitleMoveModeRealSegmentIDs.count else {
            return
        }
        guard let movingRange = segmentMoveContext?.ranges[segmentID] else {
            return
        }
        let commitBoundaryFrame: Int
        if nextIndex == originalIndex {
            // Returning through the source slot must resolve as an exact
            // no-op even after one or more button steps in either direction.
            commitBoundaryFrame = movingRange.startFrame
        } else if nextIndex < originalIndex {
            guard subtitleMoveModeRealSegmentIDs.indices.contains(nextIndex),
                  let followingRange = segmentMoveContext?.ranges[
                    subtitleMoveModeRealSegmentIDs[nextIndex]
                  ] else {
                return
            }
            commitBoundaryFrame = followingRange.startFrame
        } else {
            let precedingIndex = nextIndex - 1
            guard subtitleMoveModeRealSegmentIDs.indices.contains(precedingIndex),
                  let precedingRange = segmentMoveContext?.ranges[
                    subtitleMoveModeRealSegmentIDs[precedingIndex]
                  ] else {
                return
            }
            commitBoundaryFrame = precedingRange.endFrame
        }
        // A button step owns the ordered slot and direction independently of
        // the moving cue's width. This is required when a long cue reverses
        // through its original slot: geometry alone can otherwise infer the
        // opposite direction from the insertion boundary.
        subtitleMoveModeLatestTargetStartFrame = commitBoundaryFrame
        subtitleMoveModeCommitBoundaryFrame = commitBoundaryFrame
        subtitleMoveModePreviewDirection = direction == .previous
            ? .left
            : .right
        subtitleMoveModeDidPreview = true
        _ = updateSegmentMove(
            segmentID: segmentID,
            targetStartFrame: commitBoundaryFrame,
            subtitles: subtitles,
            videoState: videoState,
            totalFrames: videoState.totalFrames,
            enableMagnetSnapping: false
        )
        subtitleMoveModeIndex = nextIndex
        AutomationLogger.shared.log(
            "subtitle_move_mode_step_applied",
            fields: [
                "move_uuid": .string(segmentID.uuidString),
                "active_drag_uuid": .string(
                    dragSegmentID(from: activeSegmentMoveDragKey)?.uuidString ?? ""
                ),
                "direction": .string(
                    direction == .previous ? "previous" : "next"
                ),
                "insertion_slot": .int(nextIndex),
                "insertion_neighbor_id": .string(
                    subtitleMoveModeInsertionNeighborID(at: nextIndex)?.uuidString
                        ?? ""
                ),
                "editor_projection_revision": .string(
                    lastWholeSegmentMoveLiveGeneration.map { String($0) } ?? ""
                ),
                "editor_move_highlight_uuid": .string(
                    lastPublishedLiveMovingSegmentID?.uuidString ?? ""
                )
            ]
        )
    }

    func finishSubtitleMoveMode(
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState
    ) {
        guard let segmentID = subtitleMoveModeSegmentID else { return }
        if subtitleMoveModeDidPreview,
           let targetStartFrame = subtitleMoveModeLatestTargetStartFrame {
            finishSegmentMove(
                segmentID: segmentID,
                targetStartFrame: targetStartFrame,
                subtitles: subtitles,
                videoState: videoState,
                totalFrames: videoState.totalFrames,
                enableMagnetSnapping: false
            )
            clearSegmentLongPressMerge()
        } else {
            cancelSegmentLongPressMerge(segmentID: segmentID)
        }
        clearSubtitleMoveMode()
    }

    func cancelSubtitleMoveMode() {
        if let segmentID = subtitleMoveModeSegmentID {
            cancelSegmentLongPressMerge(segmentID: segmentID)
        }
        clearSubtitleMoveMode()
    }

    func clearSubtitleMoveMode() {
        subtitleMoveModeSegmentID = nil
        subtitleMoveModeRealSegmentIDs = []
        subtitleMoveModeOriginalIndex = nil
        subtitleMoveModeIndex = nil
        subtitleMoveModeLatestTargetStartFrame = nil
        subtitleMoveModeCommitBoundaryFrame = nil
        subtitleMoveModePreviewDirection = nil
        subtitleMoveModeDidPreview = false
    }

    private func subtitleMoveModeInsertionNeighborID(
        at slot: Int?
    ) -> UUID? {
        guard let slot else { return nil }
        if subtitleMoveModeRealSegmentIDs.indices.contains(slot) {
            return subtitleMoveModeRealSegmentIDs[slot]
        }
        let precedingSlot = slot - 1
        guard subtitleMoveModeRealSegmentIDs.indices.contains(precedingSlot) else {
            return nil
        }
        return subtitleMoveModeRealSegmentIDs[precedingSlot]
    }

    func beginSegmentMove(
        segmentID: UUID,
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState,
        visualKind: SubtitleTimelineLivePresentationPacket.VisualKind = .segmentMove
    ) {
        subtitleSegmentUXController.cancel()
        activeOverwriteSweepResolution = nil
        clearLiveWholeSegmentMoveReplacementSegmentIDs()
        resetWholeSegmentMoveAutoScrollState()
        let anchorFrame = segmentStartAnchorFrame(segmentID: segmentID, subtitles: subtitles, videoState: videoState)
        activeSegmentMoveDragKey = "\(segmentID.uuidString)-center"
        activeSegmentMoveVisualKind = visualKind
        lastPublishedLiveVisualKind = .none
        lastPublishedLiveSelectedSegmentID = nil
        lastPublishedLiveMovingSegmentID = nil
        lastPublishedLiveMergePreviewSegmentIDs = []
        lastPublishedSourceGhostFrameRanges = [:]
        lastPublishedOverwriteBoundaryFrames = []
        lastPublishedSharpSegmentIDs = []
        lastPublishedDimmedSegmentIDs = []
        segmentMoveFrameSmoother.reset(anchorFrame: anchorFrame)
        segmentMoveOriginalSubtitles = subtitles
        segmentMoveContext = SubtitleBoundaryAdjustment.dragContext(
            from: subtitles,
            fps: videoState.normalizedFPS,
            totalFrames: videoState.totalFrames
        )
        segmentMoveBoundaryIndex = segmentMoveContext.map {
            SubtitleSegmentMoveBoundaryIndex(
                context: $0,
                excluding: segmentID
            )
        }
        segmentMoveVisibleSegmentIDs = Set(
            (segmentMoveContext?.rows ?? subtitles)
                .lazy
                .map(\.id)
        )
        segmentMoveSourceSessionRevision &+= 1
        lastSegmentMoveResolution = nil
        wholeSegmentMoveObservedAffectedSegmentIDs = [segmentID]
        wholeSegmentMovePresentationPublishCount = 0
        lastWholeSegmentMoveLiveGeneration = nil
        lastSegmentMoveInputDiagnostic = nil
        lastWholeSegmentMovePresentationDiagnosticIDs = []
        lastWholeSegmentMovePresentationCheapAnomaly = false
        resetSegmentMoveTargetStartFrameContinuity()
        if let anchorFrame {
            recordSegmentMoveTargetStartFrame(anchorFrame)
        }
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
        var initialPublishSummary:
            SubtitleTimelineCommittedPresentationCoordinator.PublishSummary? = nil
        if let sourceRange = segmentMoveContext?.ranges[segmentID] {
            initialPublishSummary = applyBoundaryPreviewFrameRanges([
                segmentID: sourceRange
            ])
            dragPreviewClock.scheduleBoundaryFrameRanges([segmentID: sourceRange])
        }
        var fields = segmentMoveFields(
            segmentID: segmentID,
            source: subtitles,
            videoState: videoState,
            totalFrames: videoState.totalFrames
        )
        fields["anchor_frame"] = .int(anchorFrame ?? -1)
        fields["active_segment_move_key"] = .string(activeSegmentMoveDragKey ?? "")
        fields["visual_kind"] = .string(activeSegmentMoveVisualKind.rawValue)
        fields["move_session_revision"] = .string(
            String(segmentMoveSourceSessionRevision)
        )
        fields["source_frame_range_count"] = .int(
            segmentMoveContext?.ranges.count ?? 0
        )
        fields["source_segment_ids"] = .string(
            AutomationLogger.sortedIDList(
                segmentMoveVisibleSegmentIDs
            )
        )
        fields["source_frame_ranges"] = .string(
            AutomationLogger.sortedFrameRangeMap(
                segmentMoveContext?.ranges ?? [:]
            )
        )
        fields["initial_cursor_frame"] = .int(segmentMoveInsertionCursorFrame ?? -1)
        fields.merge(AutomationLogger.rangeFields(prefix: "initial_cursor_range", range: segmentMoveInsertionCursorRange), uniquingKeysWith: { _, new in new })
        let initialSlot = subtitleMoveModeIndex
            ?? segmentMoveContext?.rowIndexByID[segmentID]
        fields["move_uuid"] = .string(segmentID.uuidString)
        fields["active_drag_uuid"] = .string(
            dragSegmentID(from: activeSegmentMoveDragKey)?.uuidString ?? ""
        )
        fields["insertion_slot"] = .int(initialSlot ?? -1)
        fields["insertion_neighbor_id"] = .string(
            subtitleMoveModeInsertionNeighborID(at: initialSlot)?.uuidString ?? ""
        )
        fields["editor_projection_revision"] = .string(
            initialPublishSummary?.liveGeneration.map { String($0) }
                ?? lastWholeSegmentMoveLiveGeneration.map { String($0) }
                ?? ""
        )
        fields["editor_move_highlight_uuid"] = .string(
            lastPublishedLiveMovingSegmentID?.uuidString ?? ""
        )
        fields["grab_offset_frames"] = .int(segmentMoveGrabOffsetFrames ?? -1)
        AutomationLogger.shared.log("subtitle_segment_move_session_began", fields: fields)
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
        latestSegmentMoveGestureTargetStartFrame = targetStartFrame
        let autoScrollAdjustedTargetStartFrame =
            targetStartFrame + wholeSegmentMoveAutoScrollFrameDelta
        let acceptedTargetStartFrame = acceptedSegmentMoveTargetStartFrame(
            requestedFrame: autoScrollAdjustedTargetStartFrame,
            segmentID: segmentID,
            phase: "preview",
            source: segmentMoveOriginalSubtitles ?? subtitles,
            videoState: videoState,
            totalFrames: totalFrames
        )
        let smoothedTargetStartFrame = segmentMoveFrameSmoother.filteredFrame(acceptedTargetStartFrame)
        let source = segmentMoveOriginalSubtitles ?? subtitles
        let resolution = resolveSegmentMove(
            segmentID: segmentID,
            targetStartFrame: smoothedTargetStartFrame,
            source: source,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        lastSegmentMoveResolution = SubtitleSegmentMoveResolutionCache(
            segmentID: segmentID,
            targetStartFrame: smoothedTargetStartFrame,
            sourceSessionRevision: segmentMoveSourceSessionRevision,
            totalFrames: totalFrames,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep,
            resolution: resolution
        )
        segmentMoveSuppressesGapCandidateAttachment = resolution.suppressesGapCandidateAttachment
        let previewOverlay = SubtitleDragPreviewOverlay.changedFrameRanges(
            source: segmentMoveContext?.ranges ?? [:],
            preview: resolution.movedFrameRanges
        )
        let publishSummary = applyBoundaryPreviewFrameRanges(
            previewOverlay,
            wholeSegmentMoveAffectedSegmentIDs: resolution.affectedSegmentIDs
        )
        dragPreviewClock.scheduleBoundaryFrameRanges(previewOverlay)
        applySegmentMoveInsertionCursorFrame(resolution.cursorFrame)
        applySegmentMoveInsertionCursorRange(resolution.cursorRange)
        applyBoundarySnapFeedback(resolution.snapFeedback)
        publishPinnedSegmentMidpoint(
            segmentID: segmentID,
            ranges: resolution.movedFrameRanges
        )
        recordFingerAnchoredSegmentMoveInput(
            segmentID: segmentID,
            rawTargetStartFrame: targetStartFrame,
            acceptedTargetStartFrame: smoothedTargetStartFrame,
            resolution: resolution,
            liveGeneration: publishSummary?.liveGeneration
                ?? lastWholeSegmentMoveLiveGeneration
        )
        return resolution.previewStartFrame
    }

    private func recordFingerAnchoredSegmentMoveInput(
        segmentID: UUID,
        rawTargetStartFrame: Int,
        acceptedTargetStartFrame: Int,
        resolution: SubtitleSegmentMoveResolution,
        liveGeneration: UInt64?
    ) {
        guard segmentMoveUsesFingerAnchoredGeometry,
              let grabOffsetFrames = segmentMoveGrabOffsetFrames,
              let liftedRange = resolution.movedFrameRanges[segmentID] else {
            return
        }
        let diagnostic = SubtitleSegmentMoveInputDiagnostic(
            movingSegmentID: segmentID,
            rawTargetStartFrame: rawTargetStartFrame,
            acceptedTargetStartFrame: acceptedTargetStartFrame,
            fingerScreenX: Double(activeSegmentMoveDragScreenX ?? -1),
            grabOffsetFrames: grabOffsetFrames,
            liftedRange: liftedRange,
            insertionCursorFrame: resolution.cursorFrame,
            insertionCursorRange: resolution.cursorRange,
            destinationIndex: resolution.destinationIndex,
            crossedRowKind: resolution.crossedRowKind,
            crossedSubtitleCount: resolution.crossedSubtitleCount,
            crossedGapCount: resolution.crossedGapCount,
            presentationRevision: wholeSegmentMovePresentationPublishCount,
            liveGeneration: liveGeneration,
            moveSessionRevision: segmentMoveSourceSessionRevision
        )
        lastSegmentMoveInputDiagnostic = diagnostic
        AutomationLogger.shared.log(
            "subtitle_segment_move_finger_sample",
            fields: [
                "moving_segment_id": .string(segmentID.uuidString),
                "raw_finger_target_start_frame": .int(rawTargetStartFrame),
                "accepted_target_start_frame": .int(acceptedTargetStartFrame),
                "finger_screen_x": .double(diagnostic.fingerScreenX),
                "grab_offset_frames": .int(grabOffsetFrames),
                "lifted_start_frame": .int(liftedRange.startFrame),
                "lifted_end_frame": .int(liftedRange.endFrame),
                "insertion_cursor_frame": .int(resolution.cursorFrame),
                "cursor_start_frame": .int(resolution.cursorRange.startFrame),
                "cursor_end_frame": .int(resolution.cursorRange.endFrame),
                "destination_index": .int(resolution.destinationIndex ?? -1),
                "crossed_row_kind": .string(resolution.crossedRowKind),
                "crossed_subtitle_count": .int(
                    resolution.crossedSubtitleCount
                ),
                "crossed_gap_count": .int(resolution.crossedGapCount),
                "presentation_revision": .int(
                    wholeSegmentMovePresentationPublishCount
                ),
                "live_generation": .string(
                    liveGeneration.map { String($0) } ?? ""
                ),
                "move_session_revision": .string(
                    String(segmentMoveSourceSessionRevision)
                )
            ]
        )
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
        latestSegmentMoveGestureTargetStartFrame = targetStartFrame
        let autoScrollAdjustedTargetStartFrame =
            targetStartFrame + wholeSegmentMoveAutoScrollFrameDelta
        let acceptedTargetStartFrame = acceptedSegmentMoveTargetStartFrame(
            requestedFrame: autoScrollAdjustedTargetStartFrame,
            segmentID: segmentID,
            phase: "release",
            source: segmentMoveOriginalSubtitles ?? subtitles,
            videoState: videoState,
            totalFrames: totalFrames
        )
        let smoothedTargetStartFrame = segmentMoveFrameSmoother.filteredFrame(acceptedTargetStartFrame)
        let source = segmentMoveOriginalSubtitles ?? subtitles
        let resolution: SubtitleSegmentMoveResolution
        let usedCachedResolution: Bool
        if let cachedResolution = lastSegmentMoveResolution,
           cachedResolution.matches(
            segmentID: segmentID,
            targetStartFrame: smoothedTargetStartFrame,
            sourceSessionRevision: segmentMoveSourceSessionRevision,
            totalFrames: totalFrames,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
           ),
           isValidSegmentMoveResolution(
            cachedResolution.resolution,
            segmentID: segmentID,
            source: source,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames
           ) {
            resolution = cachedResolution.resolution
            usedCachedResolution = true
        } else {
            let recomputed = resolveSegmentMove(
                segmentID: segmentID,
                targetStartFrame: smoothedTargetStartFrame,
                source: source,
                fps: videoState.normalizedFPS,
                totalFrames: totalFrames,
                enableMagnetSnapping: enableMagnetSnapping,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep
            )
            resolution = isValidSegmentMoveResolution(
                recomputed,
                segmentID: segmentID,
                source: source,
                fps: videoState.normalizedFPS,
                totalFrames: totalFrames
            ) ? recomputed : noOpSegmentMoveResolution(
                segmentID: segmentID,
                source: source,
                fps: videoState.normalizedFPS,
                totalFrames: totalFrames
            )
            usedCachedResolution = false
        }
        // The release sample is part of the gesture. If it differs from the
        // last preview, publish its exact bounded delta before model commit so
        // the user never sees a hidden terminal jump or waits for another
        // input to reveal the final geometry.
        let terminalPreviewOverlay = SubtitleDragPreviewOverlay.changedFrameRanges(
            source: segmentMoveContext?.ranges ?? [:],
            preview: resolution.movedFrameRanges
        )
        applyBoundaryPreviewFrameRanges(
            terminalPreviewOverlay,
            wholeSegmentMoveAffectedSegmentIDs: resolution.affectedSegmentIDs
        )
        dragPreviewClock.scheduleBoundaryFrameRanges(terminalPreviewOverlay)
        dragPreviewClock.flushBoundaryFrameRanges()
        applySegmentMoveInsertionCursorFrame(resolution.cursorFrame)
        applySegmentMoveInsertionCursorRange(resolution.cursorRange)
        applyBoundarySnapFeedback(resolution.snapFeedback)
        publishPinnedSegmentMidpoint(
            segmentID: segmentID,
            ranges: resolution.movedFrameRanges
        )
        var fields = segmentMoveFields(
            segmentID: segmentID,
            source: source,
            videoState: videoState,
            totalFrames: totalFrames
        )
        fields["raw_target_start_frame"] = .int(targetStartFrame)
        fields["auto_scroll_adjusted_target_start_frame"] = .int(
            autoScrollAdjustedTargetStartFrame
        )
        fields["accepted_target_start_frame"] = .int(acceptedTargetStartFrame)
        fields["smoothed_target_start_frame"] = .int(smoothedTargetStartFrame)
        fields["preview_start_frame"] = .int(resolution.previewStartFrame)
        fields["commit_target_start_frame"] = .int(resolution.commitTargetStartFrame)
        fields["cursor_frame"] = .int(resolution.cursorFrame)
        fields["direction"] = .string(Self.moveDirectionName(resolution.direction))
        fields["used_cached_resolution"] = .bool(usedCachedResolution)
        fields["moved_range_count"] = .int(resolution.movedFrameRanges.count)
        fields["affected_segment_count"] = .int(resolution.affectedSegmentIDs.count)
        fields["affected_segment_ids"] = .string(
            AutomationLogger.sortedIDList(resolution.affectedSegmentIDs)
        )
        fields["moved_frame_ranges"] = .string(
            AutomationLogger.sortedFrameRangeMap(resolution.movedFrameRanges)
        )
        fields["terminal_preview_overlay_ranges"] = .string(
            AutomationLogger.sortedFrameRangeMap(terminalPreviewOverlay)
        )
        fields["replacement_segment_ids"] = .string(
            AutomationLogger.sortedIDList(
                liveWholeSegmentMoveReplacementSegmentIDs
            )
        )
        fields["move_session_revision"] = .string(
            String(segmentMoveSourceSessionRevision)
        )
        fields["suppresses_gap_candidate_attachment"] = .bool(resolution.suppressesGapCandidateAttachment)
        fields["enable_magnet_snapping"] = .bool(enableMagnetSnapping)
        fields["magnet_snapping_strength_step"] = .int(magnetSnappingStrengthStep)
        fields.merge(AutomationLogger.rangeFields(prefix: "cursor_range", range: resolution.cursorRange), uniquingKeysWith: { _, new in new })
        fields.merge(AutomationLogger.rangeFields(prefix: "moved_segment_range", range: resolution.movedFrameRanges[segmentID]), uniquingKeysWith: { _, new in new })
        fields.merge(AutomationLogger.snapFields(prefix: "snap", feedback: resolution.snapFeedback), uniquingKeysWith: { _, new in new })
        AutomationLogger.shared.log("subtitle_segment_move_release_resolved", fields: fields)
        let committedStartFrame = callbacks?.onFinishSubtitleSegmentMove(
            segmentID,
            resolution.commitTargetStartFrame
        )
        publishPinnedSegmentStart(
            committedStartFrame: committedStartFrame
        )
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeSegmentMoveDragKey = nil
            activeSegmentMoveVisualKind = .segmentMove
            activeBoundarySnapFeedback = nil
            segmentMoveOriginalSubtitles = nil
            segmentMoveContext = nil
            segmentMoveBoundaryIndex = nil
            segmentMoveVisibleSegmentIDs = []
            segmentMoveInsertionCursorFrame = nil
            segmentMoveInsertionCursorRange = nil
            segmentMoveSuppressesGapCandidateAttachment = false
            lastSegmentMoveResolution = nil
            resetSegmentMoveTargetStartFrameContinuity()
            boundaryDragPreviewFrameRanges = nil
            clearLiveWholeSegmentMoveReplacementSegmentIDs()
            resetWholeSegmentMoveAutoScrollState()
            segmentMoveInitialDragScreenX = nil
            activeSegmentMoveDragScreenX = nil
            segmentMoveHasPhysicalHorizontalMovement = false
            segmentMovePinsMidpointToPlayhead = false
            segmentMovePinnedOriginalPlayheadFrame = nil
        }
        lastPublishedLiveVisualKind = .none
        lastPublishedLiveSelectedSegmentID = nil
        lastPublishedLiveMovingSegmentID = nil
        lastPublishedLiveMergePreviewSegmentIDs = []
        dragPreviewClock.clearBoundaryFrameRanges()
        dragPreviewClock.endInteraction()
        _ = livePresentationCoordinator?.publishLive(
            phase: .cancelled,
            frameRanges: [:],
            selectedSegmentID: committedStartFrame == nil ? nil : segmentID
        )
        segmentMoveFrameSmoother.reset()
        segmentMovePauseLock.reset()
        wholeSegmentMoveObservedAffectedSegmentIDs = []
        wholeSegmentMovePresentationPublishCount = 0
        lastWholeSegmentMoveLiveGeneration = nil
        lastSegmentMoveInputDiagnostic = nil
        lastWholeSegmentMovePresentationDiagnosticIDs = []
        lastWholeSegmentMovePresentationCheapAnomaly = false
    }

    func resolveSegmentMove(
        segmentID: UUID,
        targetStartFrame: Int,
        source: [SubtitleSegment],
        fps: Double,
        totalFrames: Int,
        enableMagnetSnapping: Bool,
        magnetSnappingStrengthStep: Int
    ) -> SubtitleSegmentMoveResolution {
        let moveContext = segmentMoveContext
            ?? SubtitleBoundaryAdjustment.dragContext(
                from: source,
                fps: fps,
                totalFrames: totalFrames
            )
        let sourceRows = moveContext.rows
        let sourceFrameRanges = moveContext.ranges
        guard let segmentIndex = moveContext.rowIndexByID[segmentID],
              sourceRows.indices.contains(segmentIndex) else {
            let fallbackFrame = FrameClockSync.clampedFrame(targetStartFrame, totalFrames: totalFrames)
            let fallbackRange = SubtitleBoundaryFrameRange(
                startFrame: fallbackFrame,
                endFrame: fallbackFrame
            )
            return SubtitleSegmentMoveResolution(
                direction: .none,
                cursorFrame: fallbackFrame,
                cursorRange: fallbackRange,
                commitTargetStartFrame: fallbackFrame,
                previewStartFrame: fallbackFrame,
                movedFrameRanges: [:],
                affectedSegmentIDs: [],
                snapFeedback: nil,
                suppressesGapCandidateAttachment: false,
                destinationIndex: nil,
                crossedRowKind: "unknown",
                crossedSubtitleCount: 0,
                crossedGapCount: 0
            )
        }
        let segment = sourceRows[segmentIndex]

        let originalRange = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
        let durationFrames = max(1, originalRange.upperBound - originalRange.lowerBound)
        let isDiscreteMoveModePreview = subtitleMoveModeSegmentID == segmentID
            && subtitleMoveModeDidPreview
        let direction = isDiscreteMoveModePreview
            ? (subtitleMoveModePreviewDirection ?? .none)
            : segmentMoveDirection(
                originalStartFrame: originalRange.lowerBound,
                targetStartFrame: targetStartFrame
            )
        if direction == .none {
            let unchangedRange = SubtitleBoundaryFrameRange(
                startFrame: originalRange.lowerBound,
                endFrame: originalRange.upperBound
            )
            return SubtitleSegmentMoveResolution(
                direction: .none,
                cursorFrame: originalRange.lowerBound,
                cursorRange: unchangedRange,
                commitTargetStartFrame: originalRange.lowerBound,
                previewStartFrame: originalRange.lowerBound,
                movedFrameRanges: [segmentID: unchangedRange],
                affectedSegmentIDs: [segmentID],
                snapFeedback: nil,
                suppressesGapCandidateAttachment: false,
                destinationIndex: segmentIndex,
                crossedRowKind: "none",
                crossedSubtitleCount: 0,
                crossedGapCount: 0
            )
        }
        let rawCursorFrame: Int
        if isDiscreteMoveModePreview,
           let commitBoundaryFrame = subtitleMoveModeCommitBoundaryFrame {
            rawCursorFrame = FrameClockSync.clampedFrame(
                commitBoundaryFrame,
                totalFrames: totalFrames
            )
        } else {
            rawCursorFrame = SubtitleSegmentDragPreviewPolicy
                .wholeSegmentMoveInsertionCursorFrame(
                    originalStartFrame: originalRange.lowerBound,
                    durationFrames: durationFrames,
                    targetStartFrame: targetStartFrame,
                    totalFrames: totalFrames
                )
        }
        let suppressesGapCandidateAttachment = segmentMoveBoundaryIndex?
            .suppressesGapAttachment(
                targetStartFrame: targetStartFrame,
                originalStartFrame: originalRange.lowerBound
            ) ?? SubtitleBoundaryAdjustment.shouldSuppressGapCandidateSnap(
                from: sourceRows,
                ranges: sourceFrameRanges,
                segmentID: segmentID,
                targetStartFrame: targetStartFrame
            )
        let rawSuppressesGapCandidateAttachment = suppressesGapCandidateAttachment
        let terminalSlot = terminalSubtitleMoveSlot(
            direction: direction,
            rawCursorFrame: rawCursorFrame,
            movingSegmentID: segmentID,
            movingRange: sourceFrameRanges[segmentID]
        )
        let cursorFrame = terminalSlot?.cursorFrame
            ?? (enableMagnetSnapping
            ? constrainedSegmentMoveCursorFrame(
                rawCursorFrame: rawCursorFrame,
                direction: direction,
                sourceRows: sourceRows,
                sourceFrameRanges: sourceFrameRanges,
                fps: fps,
                totalFrames: totalFrames,
                excluding: segmentID,
                suppressGapCandidateAttachment: rawSuppressesGapCandidateAttachment
            )
            : rawCursorFrame)
        let cursorRange = isDiscreteMoveModePreview
                && subtitleMoveModeCommitBoundaryFrame
                    == originalRange.lowerBound
            ? SubtitleBoundaryFrameRange(
                startFrame: originalRange.lowerBound,
                endFrame: originalRange.upperBound
            )
            : segmentMoveInsertionCursorRange(
                direction: direction,
                targetCursorFrame: cursorFrame,
                durationFrames: durationFrames,
                totalFrames: totalFrames
            )
        let discreteMoveModeCommitFrame = subtitleMoveModeSegmentID == segmentID
                && subtitleMoveModeDidPreview
            ? subtitleMoveModeCommitBoundaryFrame
            : nil
        let commitTargetStartFrame = terminalSlot?.commitFrame
            ?? discreteMoveModeCommitFrame
            ?? cursorRange.startFrame
        let destinationIndex = segmentMoveBoundaryIndex?.destinationIndex(
            targetStartFrame: commitTargetStartFrame,
            originalStartFrame: originalRange.lowerBound
        ) ?? SubtitleBoundaryAdjustment.finishedWholeSegmentMoveInsertionIndex(
            rows: sourceRows,
            ranges: sourceFrameRanges,
            movingIndex: segmentIndex,
            targetStartFrame: commitTargetStartFrame
        )
        let finishedMove = SubtitleBoundaryAdjustment.resolvedFinishedWholeSegmentMove(
            from: source,
            segmentID: segmentID,
            targetStartFrame: commitTargetStartFrame,
            fps: fps,
            totalFrames: totalFrames,
            context: moveContext,
            enableMagnetSnapping: false,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep,
            precomputedDestinationIndex: destinationIndex,
            materializeReorderedRows: false
        )
        // Every crossed row owns visible geometry, including silence. Publish
        // the complete sparse replacement set so neither a stale gap body nor
        // stale subtitle text can remain at its canonical position.
        let visibleSegmentIDs = segmentMoveVisibleSegmentIDs.isEmpty
            ? Set(sourceRows.lazy.map(\.id))
            : segmentMoveVisibleSegmentIDs
        var movedFrameRanges = finishedMove.changedRanges.filter {
            visibleSegmentIDs.contains($0.key)
        }
        var affectedSegmentIDs = finishedMove.affectedSegmentIDs
            .intersection(visibleSegmentIDs)
        if segmentMoveUsesFingerAnchoredGeometry && !isDiscreteMoveModePreview {
            let fingerAnchoredStartFrame = min(
                max(0, targetStartFrame),
                max(0, totalFrames - durationFrames)
            )
            movedFrameRanges[segmentID] = SubtitleBoundaryFrameRange(
                startFrame: fingerAnchoredStartFrame,
                endFrame: fingerAnchoredStartFrame + durationFrames
            )
            affectedSegmentIDs.insert(segmentID)
        } else if suppressesGapCandidateAttachment {
            movedFrameRanges[segmentID] = cursorRange
            affectedSegmentIDs.insert(segmentID)
        }
        if movedFrameRanges[segmentID] == nil {
            movedFrameRanges[segmentID] = cursorRange
            affectedSegmentIDs.insert(segmentID)
        }
        let snapFeedback = segmentMoveCursorSnapFeedback(
            segmentID: segmentID,
            sourceRows: sourceRows,
            sourceFrameRanges: sourceFrameRanges,
            cursorFrame: cursorFrame,
            direction: direction,
            enableMagnetSnapping: enableMagnetSnapping,
            suppressGapCandidateAttachment: suppressesGapCandidateAttachment
        )
        var crossedSubtitleCount = 0
        var crossedGapCount = 0
        for crossedID in finishedMove.affectedSegmentIDs where crossedID != segmentID {
            guard let crossedIndex = moveContext.rowIndexByID[crossedID],
                  sourceRows.indices.contains(crossedIndex) else {
                continue
            }
            if sourceRows[crossedIndex].isGap {
                crossedGapCount += 1
            } else {
                crossedSubtitleCount += 1
            }
        }
        let crossedRowKind: String
        switch (crossedSubtitleCount > 0, crossedGapCount > 0) {
        case (true, true): crossedRowKind = "mixed"
        case (true, false): crossedRowKind = "subtitle"
        case (false, true): crossedRowKind = "gap"
        case (false, false): crossedRowKind = "none"
        }
        return SubtitleSegmentMoveResolution(
            direction: direction,
            cursorFrame: cursorFrame,
            cursorRange: cursorRange,
            commitTargetStartFrame: commitTargetStartFrame,
            previewStartFrame: movedFrameRanges[segmentID]?.startFrame ?? commitTargetStartFrame,
            movedFrameRanges: movedFrameRanges,
            affectedSegmentIDs: affectedSegmentIDs,
            snapFeedback: snapFeedback,
            suppressesGapCandidateAttachment: suppressesGapCandidateAttachment,
            destinationIndex: destinationIndex,
            crossedRowKind: crossedRowKind,
            crossedSubtitleCount: crossedSubtitleCount,
            crossedGapCount: crossedGapCount
        )
    }

    /// Long-press and special-button moves target ordered subtitle slots, not
    /// the timeline's outer silence. At either extreme keep the lifted body on
    /// the first/last real subtitle geometry while the commit marker names the
    /// insertion boundary that puts it before the first or after the last cue.
    func terminalSubtitleMoveSlot(
        direction: SubtitleSegmentDragPreviewPolicy.MoveCursorDirection,
        rawCursorFrame: Int,
        movingSegmentID: UUID,
        movingRange: SubtitleBoundaryFrameRange?
    ) -> (cursorFrame: Int, commitFrame: Int)? {
        guard segmentMovePinsMidpointToPlayhead,
              let movingRange,
              let boundaryIndex = segmentMoveBoundaryIndex,
              let firstRealSegmentID = boundaryIndex.firstRealSegmentID,
              let firstRealStartFrame = boundaryIndex.firstRealStartFrame,
              let firstRealMidpointFrame =
                boundaryIndex.firstRealMidpointFrame,
              let lastRealSegmentID = boundaryIndex.lastRealSegmentID,
              let lastRealEndFrame = boundaryIndex.lastRealEndFrame,
              let lastRealMidpointFrame =
                boundaryIndex.lastRealMidpointFrame else {
            return nil
        }
        switch direction {
        case .left where rawCursorFrame <= firstRealMidpointFrame:
            return (
                cursorFrame: firstRealStartFrame,
                commitFrame: firstRealSegmentID == movingSegmentID
                    ? movingRange.startFrame
                    : firstRealStartFrame
            )
        case .right where rawCursorFrame >= lastRealMidpointFrame:
            return (
                cursorFrame: lastRealEndFrame,
                commitFrame: lastRealSegmentID == movingSegmentID
                    ? movingRange.startFrame
                    : lastRealEndFrame
            )
        default:
            return nil
        }
    }

    func constrainedSegmentMoveCursorFrame(
        rawCursorFrame: Int,
        direction: SubtitleSegmentDragPreviewPolicy.MoveCursorDirection,
        sourceRows: [SubtitleSegment],
        sourceFrameRanges: [UUID: SubtitleBoundaryFrameRange],
        fps: Double,
        totalFrames: Int,
        excluding segmentID: UUID,
        suppressGapCandidateAttachment: Bool
    ) -> Int {
        _ = fps
        let boundaryIndex = segmentMoveBoundaryIndex
            ?? SubtitleSegmentMoveBoundaryIndex(
                rows: sourceRows,
                frameRanges: sourceFrameRanges,
                totalFrames: totalFrames,
                excluding: segmentID
            )
        guard suppressGapCandidateAttachment else {
            if direction == .left,
               let coveredRowEndFrame = boundaryIndex.containingRealRowEndFrame(
                   cursorFrame: rawCursorFrame
               ) {
                return coveredRowEndFrame
            }
            if direction == .right,
               let coveredRowEndFrame = boundaryIndex.containingRealRowEndFrame(
                   cursorFrame: rawCursorFrame,
                   minimumFramesAfterStart: 2
               ) {
                return coveredRowEndFrame
            }
            return boundaryIndex.nearestBoundary(
                to: rawCursorFrame,
                direction: .none,
                subtitlesOnly: false
            )
        }

        return boundaryIndex.nearestBoundary(
            to: rawCursorFrame,
            direction: direction,
            subtitlesOnly: true,
            clampOutsideCandidates: false
        )
    }

    func coveredSegmentMoveRowEndFrame(
        cursorFrame: Int,
        sourceRows: [SubtitleSegment],
        sourceFrameRanges: [UUID: SubtitleBoundaryFrameRange],
        totalFrames: Int,
        excluding segmentID: UUID,
        includingGapRows: Bool = true,
        minimumFramesAfterStart: Int = 0
    ) -> Int? {
        let index = segmentMoveBoundaryIndex
            ?? SubtitleSegmentMoveBoundaryIndex(
                rows: sourceRows,
                frameRanges: sourceFrameRanges,
                totalFrames: totalFrames,
                excluding: segmentID
            )
        if includingGapRows {
            return index.containingRowEndFrame(
                cursorFrame: cursorFrame,
                minimumFramesAfterStart: minimumFramesAfterStart
            )
        }
        return index.containingRealRowEndFrame(
            cursorFrame: cursorFrame,
            minimumFramesAfterStart: minimumFramesAfterStart
        )
    }

    func segmentMoveDirection(
        originalStartFrame: Int,
        targetStartFrame: Int
    ) -> SubtitleSegmentDragPreviewPolicy.MoveCursorDirection {
        if targetStartFrame < originalStartFrame {
            return .left
        }
        if targetStartFrame > originalStartFrame {
            return .right
        }
        return .none
    }

    func isValidSegmentMoveResolution(
        _ resolution: SubtitleSegmentMoveResolution,
        segmentID: UUID,
        source: [SubtitleSegment],
        fps: Double,
        totalFrames: Int
    ) -> Bool {
        guard let segment = source.first(where: { $0.id == segmentID }),
              let movedRange = resolution.movedFrameRanges[segmentID] else {
            return false
        }
        let normalizedTotalFrames = max(1, totalFrames)
        guard movedRange.startFrame >= 0,
              movedRange.endFrame > movedRange.startFrame,
              movedRange.endFrame <= normalizedTotalFrames,
              resolution.previewStartFrame == movedRange.startFrame,
              resolution.commitTargetStartFrame >= 0,
              resolution.commitTargetStartFrame <= normalizedTotalFrames,
              (
                  resolution.commitTargetStartFrame
                      == resolution.cursorRange.startFrame
                  || resolution.commitTargetStartFrame
                      == resolution.cursorRange.endFrame
              ) else {
            return false
        }
        if resolution.direction == .none {
            let original = FrameClockSync.segmentFrameRange(
                for: segment,
                fps: fps
            )
            return movedRange.startFrame == original.lowerBound
                && movedRange.endFrame == original.upperBound
                && resolution.commitTargetStartFrame == original.lowerBound
        }
        return true
    }

    func noOpSegmentMoveResolution(
        segmentID: UUID,
        source: [SubtitleSegment],
        fps: Double,
        totalFrames: Int
    ) -> SubtitleSegmentMoveResolution {
        guard let segment = source.first(where: { $0.id == segmentID }) else {
            let frame = FrameClockSync.clampedFrame(0, totalFrames: max(1, totalFrames))
            let range = SubtitleBoundaryFrameRange(startFrame: frame, endFrame: min(max(1, totalFrames), frame + 1))
            return SubtitleSegmentMoveResolution(
                direction: .none,
                cursorFrame: frame,
                cursorRange: range,
                commitTargetStartFrame: frame,
                previewStartFrame: frame,
                movedFrameRanges: [:],
                affectedSegmentIDs: [],
                snapFeedback: nil,
                suppressesGapCandidateAttachment: false,
                destinationIndex: nil,
                crossedRowKind: "unknown",
                crossedSubtitleCount: 0,
                crossedGapCount: 0
            )
        }
        let frameRange = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
        let range = SubtitleBoundaryFrameRange(
            startFrame: frameRange.lowerBound,
            endFrame: frameRange.upperBound
        )
        return SubtitleSegmentMoveResolution(
            direction: .none,
            cursorFrame: range.startFrame,
            cursorRange: range,
            commitTargetStartFrame: range.startFrame,
            previewStartFrame: range.startFrame,
            movedFrameRanges: [segmentID: range],
            affectedSegmentIDs: [segmentID],
            snapFeedback: nil,
            suppressesGapCandidateAttachment: false,
            destinationIndex: source.firstIndex { $0.id == segmentID },
            crossedRowKind: "none",
            crossedSubtitleCount: 0,
            crossedGapCount: 0
        )
    }

    func segmentMoveCursorSnapFeedback(
        segmentID: UUID,
        sourceRows: [SubtitleSegment],
        sourceFrameRanges: [UUID: SubtitleBoundaryFrameRange],
        cursorFrame: Int,
        direction: SubtitleSegmentDragPreviewPolicy.MoveCursorDirection,
        enableMagnetSnapping: Bool,
        suppressGapCandidateAttachment: Bool
    ) -> SubtitleBoundarySnapFeedback? {
        guard enableMagnetSnapping else { return nil }
        let boundaryIndex = segmentMoveBoundaryIndex
            ?? SubtitleSegmentMoveBoundaryIndex(
                rows: sourceRows,
                frameRanges: sourceFrameRanges,
                totalFrames: max(1, sourceFrameRanges.values.map(\.endFrame).max() ?? 1),
                excluding: segmentID
            )
        let bestKind = boundaryIndex.candidateKind(
            at: cursorFrame,
            excludesGaps: suppressGapCandidateAttachment
        )
        guard let bestKind else { return nil }
        let edge: SubtitleBoundaryEdge = direction == .right ? .end : .start
        return SubtitleBoundarySnapFeedback(
            segmentID: segmentID,
            edge: edge,
            behavior: .pairedBoundary,
            snapFrame: cursorFrame,
            candidateKind: bestKind
        )
    }

    /// Segment-move touches are resolved from a long-lived content-space
    /// overlay. If SwiftUI relays out that overlay during the gesture, a
    /// stationary finger can suddenly report the far left/right edge of the
    /// whole timeline. Keep the preview continuous and fail closed to the last
    /// accepted target frame; the release path then commits only a destination
    /// the user actually saw.
    func acceptedSegmentMoveTargetStartFrame(
        requestedFrame: Int,
        segmentID: UUID,
        phase: String,
        source: [SubtitleSegment],
        videoState: VideoPresentationState,
        totalFrames: Int
    ) -> Int {
        let clampedFrame = FrameClockSync.clampedFrame(
            requestedFrame,
            totalFrames: max(1, totalFrames)
        )
        // The anchor is gesture-begin state, not a sampled touch coordinate.
        // Accept the first real preview unconditionally; discontinuity checks
        // become meaningful only after one content-space sample was shown.
        if phase == "preview", !hasAcceptedSegmentMovePreviewSample {
            hasAcceptedSegmentMovePreviewSample = true
            recordSegmentMoveTargetStartFrame(clampedFrame)
            return clampedFrame
        }
        let verdict = SubtitleBoundaryDragCoordinateContinuityPolicy.committedFrame(
            releaseFrame: clampedFrame,
            lastAcceptedPreviewFrame: lastSegmentMoveTargetStartFrame,
            previewRange: segmentMoveTargetStartFrameSpan,
            toleranceFrames: Self.segmentMoveTargetContinuityToleranceFrames(totalFrames: totalFrames)
        )
        guard verdict.didFailClosed else {
            recordSegmentMoveTargetStartFrame(clampedFrame)
            return clampedFrame
        }
        var fields = segmentMoveFields(
            segmentID: segmentID,
            source: source,
            videoState: videoState,
            totalFrames: totalFrames
        )
        fields["phase"] = .string(phase)
        fields["reason"] = .string("target_start_frame_outside_preview_span")
        fields["requested_target_start_frame"] = .int(requestedFrame)
        fields["clamped_requested_target_start_frame"] = .int(clampedFrame)
        fields["accepted_target_start_frame"] = .int(verdict.frame)
        fields["preview_span_start_frame"] = .int(segmentMoveTargetStartFrameSpan?.lowerBound ?? -1)
        fields["preview_span_end_frame"] = .int(segmentMoveTargetStartFrameSpan?.upperBound ?? -1)
        fields["last_previewed_target_start_frame"] = .int(lastSegmentMoveTargetStartFrame ?? -1)
        fields["target_continuity_tolerance_frames"] = .int(
            Self.segmentMoveTargetContinuityToleranceFrames(totalFrames: totalFrames)
        )
        AutomationLogger.shared.log(
            "subtitle_segment_move_target_out_of_preview_span",
            fields: fields
        )
        return verdict.frame
    }

    func recordSegmentMoveTargetStartFrame(_ frame: Int) {
        lastSegmentMoveTargetStartFrame = frame
        guard let span = segmentMoveTargetStartFrameSpan else {
            segmentMoveTargetStartFrameSpan = frame...frame
            return
        }
        segmentMoveTargetStartFrameSpan = min(span.lowerBound, frame)...max(span.upperBound, frame)
    }

    func resetSegmentMoveTargetStartFrameContinuity() {
        segmentMoveTargetStartFrameSpan = nil
        lastSegmentMoveTargetStartFrame = nil
        hasAcceptedSegmentMovePreviewSample = false
    }

    static func segmentMoveTargetContinuityToleranceFrames(totalFrames: Int) -> Int {
        max(60, max(0, totalFrames) / 4)
    }

    func cancelSegmentMove() {
        let pinnedRestoreFrame = segmentMovePinsMidpointToPlayhead
            ? segmentMovePinnedOriginalPlayheadFrame
            : nil
        let previousSegmentMoveKey = activeSegmentMoveDragKey
        let canonicalRestoreSegmentIDs =
            liveWholeSegmentMoveReplacementSegmentIDs
        AutomationLogger.shared.log(
            "subtitle_segment_move_session_cancelled",
            fields: [
                "active_segment_move_key": .string(activeSegmentMoveDragKey ?? ""),
                "segment_move_cursor_frame": .int(segmentMoveInsertionCursorFrame ?? -1),
                "move_session_revision": .string(
                    String(segmentMoveSourceSessionRevision)
                ),
                "replacement_segment_ids": .string(
                    AutomationLogger.sortedIDList(
                        liveWholeSegmentMoveReplacementSegmentIDs
                    )
                ),
                "status": .string("ok")
            ]
        )
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeSegmentMoveDragKey = nil
            activeSegmentMoveVisualKind = .segmentMove
            activeBoundarySnapFeedback = nil
            segmentMoveOriginalSubtitles = nil
            segmentMoveContext = nil
            segmentMoveBoundaryIndex = nil
            segmentMoveVisibleSegmentIDs = []
            segmentMoveInsertionCursorFrame = nil
            segmentMoveInsertionCursorRange = nil
            segmentMoveSuppressesGapCandidateAttachment = false
            lastSegmentMoveResolution = nil
            resetSegmentMoveTargetStartFrameContinuity()
            boundaryDragPreviewFrameRanges = nil
            clearLiveWholeSegmentMoveReplacementSegmentIDs()
            resetWholeSegmentMoveAutoScrollState()
            segmentMoveInitialDragScreenX = nil
            activeSegmentMoveDragScreenX = nil
            segmentMovePinsMidpointToPlayhead = false
            segmentMovePinnedOriginalPlayheadFrame = nil
        }
        lastPublishedLiveVisualKind = .none
        lastPublishedLiveSelectedSegmentID = nil
        lastPublishedLiveMovingSegmentID = nil
        lastPublishedLiveMergePreviewSegmentIDs = []
        dragPreviewClock.clearBoundaryFrameRanges()
        dragPreviewClock.endInteraction()
        _ = livePresentationCoordinator?.publishCanonicalRestore(
            segmentIDs: canonicalRestoreSegmentIDs,
            selectedSegmentID: dragSegmentID(from: previousSegmentMoveKey)
        )
        segmentMoveFrameSmoother.reset()
        segmentMovePauseLock.reset()
        wholeSegmentMoveObservedAffectedSegmentIDs = []
        if let segmentID = dragSegmentID(from: previousSegmentMoveKey) {
            callbacks?.onCancelSubtitleSegmentMove(segmentID)
        }
        if let pinnedRestoreFrame {
            callbacks?.onScrubToFrame(pinnedRestoreFrame, false)
        }
        wholeSegmentMovePresentationPublishCount = 0
        lastWholeSegmentMoveLiveGeneration = nil
        lastSegmentMoveInputDiagnostic = nil
        lastWholeSegmentMovePresentationDiagnosticIDs = []
        lastWholeSegmentMovePresentationCheapAnomaly = false
    }

    private func publishPinnedSegmentMidpoint(
        segmentID: UUID,
        ranges: [UUID: SubtitleBoundaryFrameRange]
    ) {
        guard segmentMovePinsMidpointToPlayhead,
              let range = ranges[segmentID] else { return }
        callbacks?.onScrubToFrame(
            (range.startFrame + range.endFrame) / 2,
            false
        )
    }

    /// Preview keeps the moved body centered under the fixed playhead. Once the
    /// document commit returns synchronously, release transfers the playhead to
    /// the moved subtitle's exact start frame as the final navigation truth.
    /// A failed commit restores the pre-gesture playhead immediately instead
    /// of leaving it stranded at the last transient preview midpoint.
    private func publishPinnedSegmentStart(committedStartFrame: Int?) {
        guard segmentMovePinsMidpointToPlayhead else { return }
        if let committedStartFrame {
            callbacks?.onCommitSubtitleMoveToFrame(committedStartFrame)
        } else if let segmentMovePinnedOriginalPlayheadFrame {
            callbacks?.onScrubToFrame(
                segmentMovePinnedOriginalPlayheadFrame,
                false
            )
        }
    }

    func beginSelectionMove(
        _ selection: SubtitleSegmentSelectionActionState,
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState,
        totalFrames: Int? = nil
    ) {
        subtitleSegmentUXController.cancel()
        activeOverwriteSweepResolution = nil
        clearLiveWholeSegmentMoveReplacementSegmentIDs()
        resetWholeSegmentMoveAutoScrollState()
        segmentMoveSourceSessionRevision &+= 1
        wholeSegmentMoveObservedAffectedSegmentIDs = Set(
            selection.selectedSegmentIDs
        )
        wholeSegmentMovePresentationPublishCount = 0
        lastWholeSegmentMoveLiveGeneration = nil
        lastWholeSegmentMovePresentationDiagnosticIDs = []
        lastWholeSegmentMovePresentationCheapAnomaly = false
        activeSelectionMoveDragKey = "\(selection.anchorSegmentID.uuidString)-selection"
        activeSelectionMoveAction = selection
        lastPublishedLiveVisualKind = .none
        lastPublishedLiveSelectedSegmentID = nil
        lastPublishedLiveMovingSegmentID = nil
        lastPublishedLiveMergePreviewSegmentIDs = []
        lastPublishedSourceGhostFrameRanges = [:]
        lastPublishedOverwriteBoundaryFrames = []
        lastPublishedSharpSegmentIDs = []
        lastPublishedDimmedSegmentIDs = []
        selectionMoveFrameSmoother.reset(anchorFrame: selection.startFrame)
        selectionMoveOriginalSubtitles = subtitles
        let resolvedTotalFrames = max(videoState.totalFrames, totalFrames ?? 0)
        selectionMoveContext = SubtitleBoundaryAdjustment.dragContext(
            from: subtitles,
            fps: videoState.normalizedFPS,
            totalFrames: resolvedTotalFrames
        )
        selectionMovePreviewContext = selectionMoveContext.flatMap {
            SubtitleBoundaryAdjustment.selectionMovePreviewContext(
                from: $0,
                selection: selection,
                totalFrames: resolvedTotalFrames
            )
        }
        #if DEBUG
        selectionMoveLatencyStageProbe.reset()
        #endif
        lastSelectionMoveDiagnosticSignature = nil
        lastSelectionMoveDiagnosticUptime = 0
        segmentMovePauseLock.reset()
        dragPreviewClock.beginInteraction()
        callbacks?.onUserNavigationStarted()
        callbacks?.onBeginSubtitleSelectionMove(selection)
        let initialCursorFrame = selection.startFrame
        applySegmentMoveInsertionCursorFrame(initialCursorFrame)
        applySegmentMoveInsertionCursorRange(segmentMoveInsertionCursorRange(
            selection: selection,
            targetStartFrame: selection.startFrame,
            totalFrames: resolvedTotalFrames,
            targetCursorFrame: initialCursorFrame
        ))
        var fields = AutomationLogger.selectionFields(prefix: "selection", selection: selection)
        fields["source_count"] = .int(subtitles.count)
        fields["source_real_count"] = .int(subtitles.filter { !$0.isGap }.count)
        fields["source_gap_count"] = .int(subtitles.filter(\.isGap).count)
        fields["fps"] = .double(videoState.normalizedFPS)
        fields["total_frames"] = .int(resolvedTotalFrames)
        fields["active_selection_move_key"] = .string(activeSelectionMoveDragKey ?? "")
        fields["initial_cursor_frame"] = .int(initialCursorFrame)
        fields.merge(AutomationLogger.rangeFields(prefix: "initial_cursor_range", range: segmentMoveInsertionCursorRange), uniquingKeysWith: { _, new in new })
        AutomationLogger.shared.log("subtitle_selection_move_session_began", fields: fields)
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
        #if DEBUG
        let measuresSelectionMoveStages = SelectionMoveLatencyStageProbe.isEnabled
        let stageStarted = measuresSelectionMoveStages ? CACurrentMediaTime() : 0
        #endif
        latestSelectionMoveGestureTargetStartFrame = targetStartFrame
        let autoScrollAdjustedTargetStartFrame =
            targetStartFrame + wholeSegmentMoveAutoScrollFrameDelta
        let smoothedTargetStartFrame = selectionMoveFrameSmoother.filteredFrame(
            autoScrollAdjustedTargetStartFrame
        )
        #if DEBUG
        let stagePreflightEnded = measuresSelectionMoveStages
            ? CACurrentMediaTime()
            : stageStarted
        #endif
        let source = selectionMoveOriginalSubtitles ?? subtitles
        let requestedMovedFrameRangeDelta = SubtitleBoundaryAdjustment.movedSelectionFrameRangeDelta(
            from: source,
            selection: selection,
            targetStartFrame: smoothedTargetStartFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames,
            context: selectionMoveContext,
            previewContext: selectionMovePreviewContext,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        #if DEBUG
        let stagePolicyEnded = measuresSelectionMoveStages
            ? CACurrentMediaTime()
            : stagePreflightEnded
        #endif
        let requestedSelectionSpan = selectionMoveSelectedSpan(
            selection: selection,
            previewFrameRangeDelta: requestedMovedFrameRangeDelta
        )
        let requestedSnapFeedback = selectionMoveSnapFeedback(
            selection: selection,
            previewFrameRangeDelta: requestedMovedFrameRangeDelta,
            enableMagnetSnapping: enableMagnetSnapping
        )
        let effectiveTargetStartFrame = segmentMovePauseLock.resolvedFrame(
            requestedFrame: smoothedTargetStartFrame,
            pauseSignature: selectionMovePauseSignature(
                selection: selection,
                snapFeedback: requestedSnapFeedback
            ),
            snappedFrame: requestedSelectionSpan?.startFrame,
            pauseDuration: BoundaryHandleInteractionTuning.mergeProposalPauseDuration,
            snapDistance: BoundaryHandleInteractionTuning.mergeProposalPauseSnapDistance
        )
        let movedFrameRangeDelta: [UUID: SubtitleBoundaryFrameRange]
        if effectiveTargetStartFrame == smoothedTargetStartFrame {
            movedFrameRangeDelta = requestedMovedFrameRangeDelta
        } else {
            movedFrameRangeDelta = SubtitleBoundaryAdjustment.movedSelectionFrameRangeDelta(
                from: source,
                selection: selection,
                targetStartFrame: effectiveTargetStartFrame,
                fps: videoState.normalizedFPS,
                totalFrames: totalFrames,
                context: selectionMoveContext,
                previewContext: selectionMovePreviewContext,
                enableMagnetSnapping: enableMagnetSnapping,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep
            )
        }
        let activeSnapFeedback = effectiveTargetStartFrame == smoothedTargetStartFrame
            ? requestedSnapFeedback
            : selectionMoveSnapFeedback(
                selection: selection,
                previewFrameRangeDelta: movedFrameRangeDelta,
                enableMagnetSnapping: enableMagnetSnapping
            )
        #if DEBUG
        let stageSnapPauseEnded = measuresSelectionMoveStages
            ? CACurrentMediaTime()
            : stagePolicyEnded
        #endif
        applyBoundarySnapFeedback(
            activeSnapFeedback
        )
        let insertionCursorFrame = selectionMoveCursorFrame(
            selection,
            targetStartFrame: effectiveTargetStartFrame,
            videoState: videoState,
            totalFrames: totalFrames,
            enableMagnetSnapping: enableMagnetSnapping
        )
        #if DEBUG
        let stageCursorEnded = measuresSelectionMoveStages
            ? CACurrentMediaTime()
            : stageSnapPauseEnded
        #endif
        applyBoundaryPreviewFrameRanges(movedFrameRangeDelta)
        #if DEBUG
        let stageLivePublishEnded = measuresSelectionMoveStages
            ? CACurrentMediaTime()
            : stageCursorEnded
        #endif
        dragPreviewClock.scheduleBoundaryFrameRanges(movedFrameRangeDelta)
        applySegmentMoveInsertionCursorFrame(insertionCursorFrame)
        let movedSelectionSpan = selectionMoveSelectedSpan(
            selection: selection,
            previewFrameRangeDelta: movedFrameRangeDelta
        )
        let selectionMinStart = movedSelectionSpan?.startFrame ?? effectiveTargetStartFrame
        let fallbackSelectionDurationFrames = max(1, selection.endFrame - selection.startFrame)
        let selectionMaxEnd = movedSelectionSpan?.endFrame
            ?? (effectiveTargetStartFrame + fallbackSelectionDurationFrames)
        applySegmentMoveInsertionCursorRange(
            SubtitleBoundaryFrameRange(
                startFrame: selectionMinStart,
                endFrame: selectionMaxEnd
            )
        )
        #if DEBUG
        let stagePresentationStateEnded = measuresSelectionMoveStages
            ? CACurrentMediaTime()
            : stageLivePublishEnded
        #endif
        let diagnosticUptime = ProcessInfo.processInfo.systemUptime
        if lastSelectionMoveDiagnosticUptime == 0
            || diagnosticUptime - lastSelectionMoveDiagnosticUptime >= 0.125 {
            lastSelectionMoveDiagnosticUptime = diagnosticUptime
            let signature = [
                String(Self.diagnosticFrameBucket(smoothedTargetStartFrame)),
                String(Self.diagnosticFrameBucket(effectiveTargetStartFrame)),
                String(insertionCursorFrame),
                requestedSnapFeedback?.candidateKind ?? "",
                String(requestedSnapFeedback?.snapFrame ?? -1),
                "\(segmentMoveInsertionCursorRange?.startFrame ?? -1)-\(segmentMoveInsertionCursorRange?.endFrame ?? -1)"
            ].joined(separator: "|")
            if signature != lastSelectionMoveDiagnosticSignature {
                lastSelectionMoveDiagnosticSignature = signature
                var fields = AutomationLogger.selectionFields(
                    prefix: "selection",
                    selection: selection
                )
                fields["raw_target_start_frame"] = .int(targetStartFrame)
                fields["smoothed_target_start_frame"] = .int(
                    smoothedTargetStartFrame
                )
                fields["effective_target_start_frame"] = .int(
                    effectiveTargetStartFrame
                )
                fields["insertion_cursor_frame"] = .int(insertionCursorFrame)
                fields["moved_range_count"] = .int(movedFrameRangeDelta.count)
                fields["preview_overlay_range_count"] = .int(
                    movedFrameRangeDelta.count
                )
                fields["enable_magnet_snapping"] = .bool(
                    enableMagnetSnapping
                )
                fields["magnet_snapping_strength_step"] = .int(
                    magnetSnappingStrengthStep
                )
                fields.merge(
                    AutomationLogger.snapFields(
                        prefix: "requested_snap",
                        feedback: requestedSnapFeedback
                    ),
                    uniquingKeysWith: { _, new in new }
                )
                fields.merge(
                    AutomationLogger.snapFields(
                        prefix: "active_snap",
                        feedback: activeBoundarySnapFeedback
                    ),
                    uniquingKeysWith: { _, new in new }
                )
                fields.merge(
                    AutomationLogger.rangeFields(
                        prefix: "cursor_range",
                        range: segmentMoveInsertionCursorRange
                    ),
                    uniquingKeysWith: { _, new in new }
                )
                AutomationLogger.shared.log(
                    "subtitle_selection_move_preview_updated",
                    fields: fields
                )
            }
        }
        #if DEBUG
        if measuresSelectionMoveStages {
            let stageFinished = CACurrentMediaTime()
            selectionMoveLatencyStageProbe.record(
                preflight: max(0, stagePreflightEnded - stageStarted) * 1_000,
                policy: max(0, stagePolicyEnded - stagePreflightEnded) * 1_000,
                snapPause: max(0, stageSnapPauseEnded - stagePolicyEnded) * 1_000,
                cursor: max(0, stageCursorEnded - stageSnapPauseEnded) * 1_000,
                livePublish: max(0, stageLivePublishEnded - stageCursorEnded) * 1_000,
                presentationState: max(
                    0,
                    stagePresentationStateEnded - stageLivePublishEnded
                ) * 1_000,
                diagnostics: max(0, stageFinished - stagePresentationStateEnded) * 1_000,
                total: max(0, stageFinished - stageStarted) * 1_000
            )
        }
        #endif
        return selectionMinStart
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
        latestSelectionMoveGestureTargetStartFrame = targetStartFrame
        let autoScrollAdjustedTargetStartFrame =
            targetStartFrame + wholeSegmentMoveAutoScrollFrameDelta
        let smoothedTargetStartFrame = selectionMoveFrameSmoother.filteredFrame(
            autoScrollAdjustedTargetStartFrame
        )
        let source = selectionMoveOriginalSubtitles ?? subtitles
        let requestedMovedFrameRangeDelta = SubtitleBoundaryAdjustment.movedSelectionFrameRangeDelta(
            from: source,
            selection: selection,
            targetStartFrame: smoothedTargetStartFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames,
            context: selectionMoveContext,
            previewContext: selectionMovePreviewContext,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        let requestedSnapFeedback = selectionMoveSnapFeedback(
            selection: selection,
            previewFrameRangeDelta: requestedMovedFrameRangeDelta,
            enableMagnetSnapping: enableMagnetSnapping
        )
        let effectiveTargetStartFrame = segmentMovePauseLock.resolvedFrame(
            requestedFrame: smoothedTargetStartFrame,
            pauseSignature: selectionMovePauseSignature(
                selection: selection,
                snapFeedback: requestedSnapFeedback
            ),
            snappedFrame: selectionMoveSelectedSpan(
                selection: selection,
                previewFrameRangeDelta: requestedMovedFrameRangeDelta
            )?.startFrame,
            pauseDuration: BoundaryHandleInteractionTuning.mergeProposalPauseDuration,
            snapDistance: BoundaryHandleInteractionTuning.mergeProposalPauseSnapDistance
        )
        var fields = AutomationLogger.selectionFields(prefix: "selection", selection: selection)
        fields["raw_target_start_frame"] = .int(targetStartFrame)
        fields["auto_scroll_adjusted_target_start_frame"] = .int(
            autoScrollAdjustedTargetStartFrame
        )
        fields["smoothed_target_start_frame"] = .int(smoothedTargetStartFrame)
        fields["effective_target_start_frame"] = .int(effectiveTargetStartFrame)
        fields["requested_moved_range_count"] = .int(requestedMovedFrameRangeDelta.count)
        fields["enable_magnet_snapping"] = .bool(enableMagnetSnapping)
        fields["magnet_snapping_strength_step"] = .int(magnetSnappingStrengthStep)
        fields.merge(AutomationLogger.snapFields(prefix: "requested_snap", feedback: requestedSnapFeedback), uniquingKeysWith: { _, new in new })
        AutomationLogger.shared.log("subtitle_selection_move_release_resolved", fields: fields)
        callbacks?.onFinishSubtitleSelectionMove(selection, effectiveTargetStartFrame)
        callbacks?.onCancelSubtitleSelectionMove()
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeSelectionMoveDragKey = nil
            activeBoundarySnapFeedback = nil
            selectionMoveOriginalSubtitles = nil
            selectionMoveContext = nil
            selectionMovePreviewContext = nil
            activeSelectionMoveAction = nil
            segmentMoveInsertionCursorFrame = nil
            segmentMoveInsertionCursorRange = nil
            lastSelectionMoveDiagnosticSignature = nil
            lastSelectionMoveDiagnosticUptime = 0
            boundaryDragPreviewFrameRanges = nil
            clearLiveWholeSegmentMoveReplacementSegmentIDs()
            resetWholeSegmentMoveAutoScrollState()
        }
        lastPublishedLiveVisualKind = .none
        lastPublishedLiveSelectedSegmentID = nil
        lastPublishedLiveMovingSegmentID = nil
        lastPublishedLiveMergePreviewSegmentIDs = []
        dragPreviewClock.clearBoundaryFrameRanges()
        dragPreviewClock.endInteraction()
        _ = livePresentationCoordinator?.publishLive(
            phase: .cancelled,
            frameRanges: [:],
            selectedSegmentID: selection.anchorSegmentID
        )
        selectionMoveFrameSmoother.reset()
        segmentMovePauseLock.reset()
        wholeSegmentMoveObservedAffectedSegmentIDs = []
        wholeSegmentMovePresentationPublishCount = 0
        lastWholeSegmentMoveLiveGeneration = nil
        lastWholeSegmentMovePresentationDiagnosticIDs = []
        lastWholeSegmentMovePresentationCheapAnomaly = false
    }

    func cancelSelectionMove() {
        let previousSelectionMoveKey = activeSelectionMoveDragKey
        AutomationLogger.shared.log(
            "subtitle_selection_move_session_cancelled",
            fields: [
                "active_selection_move_key": .string(activeSelectionMoveDragKey ?? ""),
                "status": .string("ok")
            ]
        )
        callbacks?.onCancelSubtitleSelectionMove()
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeSelectionMoveDragKey = nil
            activeBoundarySnapFeedback = nil
            selectionMoveOriginalSubtitles = nil
            selectionMoveContext = nil
            selectionMovePreviewContext = nil
            activeSelectionMoveAction = nil
            segmentMoveInsertionCursorFrame = nil
            segmentMoveInsertionCursorRange = nil
            lastSelectionMoveDiagnosticSignature = nil
            lastSelectionMoveDiagnosticUptime = 0
            boundaryDragPreviewFrameRanges = nil
            clearLiveWholeSegmentMoveReplacementSegmentIDs()
            resetWholeSegmentMoveAutoScrollState()
        }
        lastPublishedLiveVisualKind = .none
        lastPublishedLiveSelectedSegmentID = nil
        lastPublishedLiveMovingSegmentID = nil
        lastPublishedLiveMergePreviewSegmentIDs = []
        dragPreviewClock.clearBoundaryFrameRanges()
        dragPreviewClock.endInteraction()
        _ = livePresentationCoordinator?.publishLive(
            phase: .cancelled,
            frameRanges: [:],
            selectedSegmentID: dragSegmentID(from: previousSelectionMoveKey)
        )
        selectionMoveFrameSmoother.reset()
        segmentMovePauseLock.reset()
        wholeSegmentMoveObservedAffectedSegmentIDs = []
        wholeSegmentMovePresentationPublishCount = 0
        lastWholeSegmentMoveLiveGeneration = nil
        lastWholeSegmentMovePresentationDiagnosticIDs = []
        lastWholeSegmentMovePresentationCheapAnomaly = false
    }

    /// Advances the active whole-subtitle/selection preview by the distance
    /// the viewport actually scrolled. Re-running the existing update path
    /// publishes the retained replacement synchronously on every display-link
    /// tick; document/undo/save still commit only once on release.
    func consumeWholeSegmentMoveAutoScroll(
        _ consumedContentOffsetDelta: CGFloat,
        contentWidth: CGFloat,
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState,
        totalFrames: Int,
        enableMagnetSnapping: Bool,
        magnetSnappingStrengthStep: Int
    ) {
        guard activeSegmentMoveDragKey != nil || activeSelectionMoveDragKey != nil else {
            return
        }
        let frameDelta = TimelineDragEdgeAutoScrollPolicy
            .frameDeltaForConsumedContentOffset(
                consumedContentOffsetDelta,
                contentWidth: contentWidth,
                totalFrames: totalFrames
            )
        guard frameDelta != 0 else { return }
        let accumulatedContentOffsetDelta =
            wholeSegmentMoveAutoScrollContentOffsetDelta
            + consumedContentOffsetDelta
        guard accumulatedContentOffsetDelta.isFinite else { return }
        wholeSegmentMoveAutoScrollContentOffsetDelta =
            accumulatedContentOffsetDelta
        if segmentMoveUsesFingerAnchoredGeometry {
            refreshFingerAnchoredAutoScrollFrameDelta(
                contentWidth: contentWidth,
                totalFrames: totalFrames
            )
        } else {
            let (accumulatedFrameDelta, overflow) =
                wholeSegmentMoveAutoScrollFrameDelta
                .addingReportingOverflow(frameDelta)
            wholeSegmentMoveAutoScrollFrameDelta = overflow
                ? (frameDelta >= 0 ? Int.max : Int.min)
                : accumulatedFrameDelta
        }

        if let segmentID = dragSegmentID(from: activeSegmentMoveDragKey),
           let rawTargetStartFrame = latestSegmentMoveGestureTargetStartFrame {
            _ = updateSegmentMove(
                segmentID: segmentID,
                targetStartFrame: rawTargetStartFrame,
                subtitles: subtitles,
                videoState: videoState,
                totalFrames: totalFrames,
                enableMagnetSnapping: enableMagnetSnapping,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep
            )
            return
        }

        if activeSelectionMoveDragKey != nil,
           let selection = activeSelectionMoveAction,
           let rawTargetStartFrame = latestSelectionMoveGestureTargetStartFrame {
            _ = updateSelectionMove(
                selection,
                targetStartFrame: rawTargetStartFrame,
                subtitles: subtitles,
                videoState: videoState,
                totalFrames: totalFrames,
                enableMagnetSnapping: enableMagnetSnapping,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep
            )
        }
    }

    func resetWholeSegmentMoveAutoScrollState() {
        wholeSegmentMoveAutoScrollFrameDelta = 0
        wholeSegmentMoveAutoScrollContentOffsetDelta = 0
        latestSegmentMoveGestureTargetStartFrame = nil
        latestSelectionMoveGestureTargetStartFrame = nil
    }

    func refreshFingerAnchoredAutoScrollFrameDelta(
        contentWidth: CGFloat,
        totalFrames: Int
    ) {
        guard segmentMoveUsesFingerAnchoredGeometry,
              let initialContentOffsetX =
                segmentMoveInitialContentOffsetX,
              let latestFingerContentOffsetX =
                segmentMoveLatestFingerContentOffsetX else {
            return
        }
        let reflectedContentOffsetDelta =
            latestFingerContentOffsetX - initialContentOffsetX
        let consumedContentOffsetDelta =
            wholeSegmentMoveAutoScrollContentOffsetDelta
        guard reflectedContentOffsetDelta.isFinite,
              consumedContentOffsetDelta.isFinite else {
            return
        }
        let boundedReflectedContentOffsetDelta: CGFloat
        if consumedContentOffsetDelta > 0 {
            boundedReflectedContentOffsetDelta = min(
                consumedContentOffsetDelta,
                max(0, reflectedContentOffsetDelta)
            )
        } else if consumedContentOffsetDelta < 0 {
            boundedReflectedContentOffsetDelta = max(
                consumedContentOffsetDelta,
                min(0, reflectedContentOffsetDelta)
            )
        } else {
            boundedReflectedContentOffsetDelta = 0
        }
        let unreflectedContentOffsetDelta =
            consumedContentOffsetDelta
            - boundedReflectedContentOffsetDelta
        wholeSegmentMoveAutoScrollFrameDelta =
            TimelineDragEdgeAutoScrollPolicy
            .frameDeltaForConsumedContentOffset(
                unreflectedContentOffsetDelta,
                contentWidth: contentWidth,
                totalFrames: totalFrames
            )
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
        selection: SubtitleSegmentSelectionActionState,
        targetStartFrame: Int,
        totalFrames: Int,
        targetCursorFrame: Int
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

        if let selectionMovePreviewContext,
           selectionMovePreviewContext.matches(
               selection: selection,
               totalFrames: totalFrames
           ) {
            let boundaries = selectionMovePreviewContext.cursorBoundaryFrames
            guard !boundaries.isEmpty else {
                return FrameClockSync.clampedFrame(
                    insertionCursorFrame,
                    totalFrames: totalFrames
                )
            }
            let clampedCursor = FrameClockSync.clampedFrame(
                insertionCursorFrame,
                totalFrames: totalFrames
            )
            var lower = 0
            var upper = boundaries.count
            while lower < upper {
                let middle = (lower + upper) / 2
                if boundaries[middle] < clampedCursor {
                    lower = middle + 1
                } else {
                    upper = middle
                }
            }
            let rightIndex = min(lower, boundaries.count - 1)
            let leftIndex = max(0, rightIndex - 1)
            let leftFrame = boundaries[leftIndex]
            let rightFrame = boundaries[rightIndex]
            return abs(clampedCursor - leftFrame) <= abs(rightFrame - clampedCursor)
                ? leftFrame
                : rightFrame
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

    func selectionMoveSelectedSpan(
        selection: SubtitleSegmentSelectionActionState,
        previewFrameRangeDelta: [UUID: SubtitleBoundaryFrameRange]
    ) -> SubtitleBoundaryFrameRange? {
        var minimumStartFrame = Int.max
        var maximumEndFrame = Int.min
        for segmentID in selection.selectedSegmentIDs {
            guard let range = previewFrameRangeDelta[segmentID]
                    ?? selectionMoveContext?.ranges[segmentID] else {
                continue
            }
            minimumStartFrame = min(minimumStartFrame, range.startFrame)
            maximumEndFrame = max(maximumEndFrame, range.endFrame)
        }
        guard minimumStartFrame != Int.max,
              maximumEndFrame != Int.min else {
            return nil
        }
        return SubtitleBoundaryFrameRange(
            startFrame: minimumStartFrame,
            endFrame: maximumEndFrame
        )
    }

    func selectionMoveSnapFeedback(
        selection: SubtitleSegmentSelectionActionState,
        previewFrameRangeDelta: [UUID: SubtitleBoundaryFrameRange],
        enableMagnetSnapping: Bool
    ) -> SubtitleBoundarySnapFeedback? {
        guard enableMagnetSnapping,
              let previewContext = selectionMovePreviewContext,
              let selectionSpan = selectionMoveSelectedSpan(
                selection: selection,
                previewFrameRangeDelta: previewFrameRangeDelta
              ) else {
            return nil
        }
        if let kind = previewContext.attachedSubtitleCandidateKind(
            at: selectionSpan.startFrame
        ) {
            return SubtitleBoundarySnapFeedback(
                segmentID: selection.anchorSegmentID,
                edge: .start,
                behavior: .pairedBoundary,
                snapFrame: selectionSpan.startFrame,
                candidateKind: kind
            )
        }
        guard let kind = previewContext.attachedSubtitleCandidateKind(
            at: selectionSpan.endFrame
        ) else {
            return nil
        }
        return SubtitleBoundarySnapFeedback(
            segmentID: selection.anchorSegmentID,
            edge: .end,
            behavior: .pairedBoundary,
            snapFrame: selectionSpan.endFrame,
            candidateKind: kind
        )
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

}

private extension SubtitleFrameTrackGestureManager {
    static func moveDirectionName(_ direction: SubtitleSegmentDragPreviewPolicy.MoveCursorDirection) -> String {
        switch direction {
        case .left:
            return "left"
        case .right:
            return "right"
        case .none:
            return "none"
        }
    }

    func segmentMoveFields(
        segmentID: UUID,
        source: [SubtitleSegment],
        videoState: VideoPresentationState,
        totalFrames: Int
    ) -> [String: AutomationLogValue] {
        let segment = source.first(where: { $0.id == segmentID })
        var fields: [String: AutomationLogValue] = [
            "segment_id": .string(segmentID.uuidString),
            "source_count": .int(source.count),
            "source_real_count": .int(source.filter { !$0.isGap }.count),
            "source_gap_count": .int(source.filter(\.isGap).count),
            "fps": .double(videoState.normalizedFPS),
            "total_frames": .int(totalFrames)
        ]
        fields.merge(
            AutomationLogger.segmentFields(prefix: "segment", segment: segment, fps: videoState.normalizedFPS),
            uniquingKeysWith: { _, new in new }
        )
        return fields
    }

    static func diagnosticFrameBucket(_ frame: Int) -> Int {
        frame / 5
    }
}

struct SubtitleSegmentMoveResolution {
    let direction: SubtitleSegmentDragPreviewPolicy.MoveCursorDirection
    let cursorFrame: Int
    let cursorRange: SubtitleBoundaryFrameRange
    let commitTargetStartFrame: Int
    let previewStartFrame: Int
    let movedFrameRanges: [UUID: SubtitleBoundaryFrameRange]
    let affectedSegmentIDs: Set<UUID>
    let snapFeedback: SubtitleBoundarySnapFeedback?
    let suppressesGapCandidateAttachment: Bool
    let destinationIndex: Int?
    let crossedRowKind: String
    let crossedSubtitleCount: Int
    let crossedGapCount: Int
}

struct SubtitleSegmentMoveInputDiagnostic: Equatable {
    let movingSegmentID: UUID
    let rawTargetStartFrame: Int
    let acceptedTargetStartFrame: Int
    let fingerScreenX: Double
    let grabOffsetFrames: Int
    let liftedRange: SubtitleBoundaryFrameRange
    let insertionCursorFrame: Int
    let insertionCursorRange: SubtitleBoundaryFrameRange
    let destinationIndex: Int?
    let crossedRowKind: String
    let crossedSubtitleCount: Int
    let crossedGapCount: Int
    let presentationRevision: Int
    let liveGeneration: UInt64?
    let moveSessionRevision: UInt64
}

/// Gesture-begin immutable index for whole-segment snapping. Building sorted
/// boundaries and row ranges once removes the former filter/flatMap/sort work
/// from every 240-Hz input sample.
struct SubtitleSegmentMoveBoundaryIndex {
    struct Entry {
        let id: UUID
        let range: SubtitleBoundaryFrameRange
        let isGap: Bool
    }

    struct Boundary {
        let frame: Int
        let kind: String?
    }

    let totalFrames: Int
    let sourceRowCount: Int
    let movingSourceIndex: Int?
    let immediateNextStartFrame: Int?
    let sortedStartFrames: [Int]
    let sortedEndFrames: [Int]
    let suppressesLeftGapAttachment: Bool
    let suppressesRightGapAttachment: Bool
    let entries: [Entry]
    let realEntries: [Entry]
    let firstRealSegmentID: UUID?
    let firstRealStartFrame: Int?
    let firstRealMidpointFrame: Int?
    let lastRealSegmentID: UUID?
    let lastRealEndFrame: Int?
    let lastRealMidpointFrame: Int?
    let boundaries: [Boundary]
    let subtitleBoundaries: [Boundary]

    init(
        context: SubtitleBoundaryDragContext,
        excluding segmentID: UUID
    ) {
        self.init(
            rows: context.rows,
            frameRanges: context.ranges,
            totalFrames: context.totalFrames,
            excluding: segmentID
        )
    }

    init(
        rows: [SubtitleSegment],
        frameRanges: [UUID: SubtitleBoundaryFrameRange],
        totalFrames: Int,
        excluding segmentID: UUID
    ) {
        let resolvedTotalFrames = max(1, totalFrames)
        self.totalFrames = resolvedTotalFrames
        sourceRowCount = rows.count
        movingSourceIndex = rows.firstIndex { $0.id == segmentID }
        let sourceEntries: [Entry] = rows.compactMap { row in
            guard let range = frameRanges[row.id] else { return nil }
            return Entry(
                id: row.id,
                range: range,
                isGap: row.isGap
            )
        }
        let allEntries = sourceEntries.sorted { lhs, rhs in
            if lhs.range.startFrame == rhs.range.startFrame {
                return lhs.range.endFrame < rhs.range.endFrame
            }
            return lhs.range.startFrame < rhs.range.startFrame
        }
        let allRealEntries = allEntries.filter { !$0.isGap }
        firstRealSegmentID = allRealEntries.first?.id
        firstRealStartFrame = allRealEntries.first?.range.startFrame
        firstRealMidpointFrame = allRealEntries.first.map {
            ($0.range.startFrame + $0.range.endFrame) / 2
        }
        lastRealSegmentID = allRealEntries.last?.id
        lastRealEndFrame = allRealEntries.last?.range.endFrame
        lastRealMidpointFrame = allRealEntries.last.map {
            ($0.range.startFrame + $0.range.endFrame) / 2
        }
        let entries = allEntries.filter { $0.id != segmentID }
        self.entries = entries
        sortedStartFrames = entries.map(\.range.startFrame)
        sortedEndFrames = entries.map(\.range.endFrame).sorted()
        realEntries = entries.filter { !$0.isGap }
        if let movingSourceIndex,
           rows.indices.contains(movingSourceIndex + 1) {
            immediateNextStartFrame = frameRanges[
                rows[movingSourceIndex + 1].id
            ]?.startFrame
        } else {
            immediateNextStartFrame = nil
        }
        if let movingSourceIndex {
            let precedingRows = rows[..<movingSourceIndex]
            if let previousRealIndex = precedingRows.lastIndex(where: { !$0.isGap }) {
                suppressesLeftGapAttachment = rows[
                    (previousRealIndex + 1)..<movingSourceIndex
                ].contains(where: \.isGap)
            } else {
                suppressesLeftGapAttachment = precedingRows.contains(where: \.isGap)
            }

            if rows.indices.contains(movingSourceIndex + 1) {
                let followingRows = rows[(movingSourceIndex + 1)...]
                if let nextRealIndex = followingRows.firstIndex(where: { !$0.isGap }) {
                    suppressesRightGapAttachment = rows[
                        (movingSourceIndex + 1)..<nextRealIndex
                    ].contains(where: \.isGap)
                } else {
                    suppressesRightGapAttachment = followingRows.contains(where: \.isGap)
                }
            } else {
                suppressesRightGapAttachment = false
            }
        } else {
            suppressesLeftGapAttachment = false
            suppressesRightGapAttachment = false
        }

        var kindByFrame: [Int: String?] = [
            0: nil,
            resolvedTotalFrames: nil
        ]
        for entry in entries {
            let kind = entry.isGap ? "gap" : "subtitle"
            for rawFrame in [entry.range.startFrame, entry.range.endFrame] {
                let frame = FrameClockSync.clampedFrame(
                    rawFrame,
                    totalFrames: resolvedTotalFrames
                )
                if kindByFrame[frame] == "subtitle" {
                    continue
                }
                kindByFrame[frame] = kind
            }
        }
        boundaries = kindByFrame.map {
            Boundary(frame: $0.key, kind: $0.value)
        }.sorted { $0.frame < $1.frame }
        subtitleBoundaries = boundaries.filter { $0.kind == "subtitle" }
    }

    func destinationIndex(
        targetStartFrame: Int,
        originalStartFrame: Int
    ) -> Int? {
        guard let movingSourceIndex else { return nil }
        let clampedFrame = max(0, targetStartFrame)
        let insertionIndex: Int
        if targetStartFrame < originalStartFrame {
            insertionIndex = upperBound(in: sortedEndFrames, frame: clampedFrame)
        } else if targetStartFrame > originalStartFrame {
            insertionIndex = lowerBound(in: sortedStartFrames, frame: clampedFrame)
                + (immediateNextStartFrame == clampedFrame ? 1 : 0)
        } else {
            return movingSourceIndex
        }
        return min(max(insertionIndex, 0), max(0, sourceRowCount - 1))
    }

    func suppressesGapAttachment(
        targetStartFrame: Int,
        originalStartFrame: Int
    ) -> Bool {
        if targetStartFrame < originalStartFrame {
            return suppressesLeftGapAttachment
        }
        if targetStartFrame > originalStartFrame {
            return suppressesRightGapAttachment
        }
        return false
    }

    func nearestBoundary(
        to rawFrame: Int,
        direction: SubtitleSegmentDragPreviewPolicy.MoveCursorDirection,
        subtitlesOnly: Bool,
        clampOutsideCandidates: Bool = true
    ) -> Int {
        let candidates = subtitlesOnly ? subtitleBoundaries : boundaries
        let frame = FrameClockSync.clampedFrame(
            rawFrame,
            totalFrames: totalFrames
        )
        guard !candidates.isEmpty else { return frame }
        let insertion = lowerBound(in: candidates, frame: frame)
        if insertion < candidates.count,
           candidates[insertion].frame == frame {
            return frame
        }
        switch direction {
        case .left:
            guard insertion > 0 else {
                return clampOutsideCandidates ? candidates[0].frame : frame
            }
            return candidates[min(insertion - 1, candidates.count - 1)].frame
        case .right:
            guard insertion < candidates.count else {
                return clampOutsideCandidates
                    ? candidates[candidates.count - 1].frame
                    : frame
            }
            return candidates[insertion].frame
        case .none:
            let rightIndex = min(insertion, candidates.count - 1)
            let leftIndex = max(0, min(insertion - 1, candidates.count - 1))
            let left = candidates[leftIndex].frame
            let right = candidates[rightIndex].frame
            return abs(left - frame) <= abs(right - frame) ? left : right
        }
    }

    func containingRowEndFrame(
        cursorFrame: Int,
        minimumFramesAfterStart: Int = 0
    ) -> Int? {
        containingEndFrame(
            in: entries,
            cursorFrame: cursorFrame,
            minimumFramesAfterStart: minimumFramesAfterStart
        )
    }

    func containingRealRowEndFrame(
        cursorFrame: Int,
        minimumFramesAfterStart: Int = 0
    ) -> Int? {
        containingEndFrame(
            in: realEntries,
            cursorFrame: cursorFrame,
            minimumFramesAfterStart: minimumFramesAfterStart
        )
    }

    func candidateKind(at frame: Int, excludesGaps: Bool) -> String? {
        let lower = lowerBound(in: boundaries, frame: frame - 1)
        var best: String?
        var index = lower
        while index < boundaries.count,
              boundaries[index].frame <= frame + 1 {
            let kind = boundaries[index].kind
            if kind == "subtitle" {
                return kind
            }
            if !excludesGaps, kind == "gap" {
                best = kind
            }
            index += 1
        }
        return best
    }

    private func containingEndFrame(
        in source: [Entry],
        cursorFrame rawFrame: Int,
        minimumFramesAfterStart: Int
    ) -> Int? {
        let frame = FrameClockSync.clampedFrame(
            rawFrame,
            totalFrames: totalFrames
        )
        let offset = max(0, minimumFramesAfterStart)
        var lower = 0
        var upper = source.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if source[middle].range.startFrame + offset <= frame {
                lower = middle + 1
            } else {
                upper = middle
            }
        }
        var index = lower - 1
        var earliestMatch: Entry?
        while index >= 0 {
            let entry = source[index]
            if entry.range.endFrame < frame {
                break
            }
            if entry.range.startFrame + offset <= frame,
               frame <= entry.range.endFrame {
                earliestMatch = entry
            }
            index -= 1
        }
        return earliestMatch?.range.endFrame
    }

    private func lowerBound(in source: [Boundary], frame: Int) -> Int {
        var lower = 0
        var upper = source.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if source[middle].frame < frame {
                lower = middle + 1
            } else {
                upper = middle
            }
        }
        return lower
    }

    private func lowerBound(in source: [Int], frame: Int) -> Int {
        var lower = 0
        var upper = source.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if source[middle] < frame {
                lower = middle + 1
            } else {
                upper = middle
            }
        }
        return lower
    }

    private func upperBound(in source: [Int], frame: Int) -> Int {
        var lower = 0
        var upper = source.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if source[middle] <= frame {
                lower = middle + 1
            } else {
                upper = middle
            }
        }
        return lower
    }
}

struct SubtitleSegmentMoveResolutionCache {
    let segmentID: UUID
    let targetStartFrame: Int
    let sourceSessionRevision: UInt64
    let totalFrames: Int
    let enableMagnetSnapping: Bool
    let magnetSnappingStrengthStep: Int
    let resolution: SubtitleSegmentMoveResolution

    func matches(
        segmentID: UUID,
        targetStartFrame: Int,
        sourceSessionRevision: UInt64,
        totalFrames: Int,
        enableMagnetSnapping: Bool,
        magnetSnappingStrengthStep: Int
    ) -> Bool {
        self.segmentID == segmentID
            && self.targetStartFrame == targetStartFrame
            && self.sourceSessionRevision == sourceSessionRevision
            && self.totalFrames == totalFrames
            && self.enableMagnetSnapping == enableMagnetSnapping
            && self.magnetSnappingStrengthStep == magnetSnappingStrengthStep
    }
}
