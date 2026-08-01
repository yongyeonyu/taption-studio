import SwiftUI

extension SubtitleFrameTrackGestureManager {
    func beginSegmentMove(
        segmentID: UUID,
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState
    ) {
        let anchorFrame = segmentStartAnchorFrame(segmentID: segmentID, subtitles: subtitles, videoState: videoState)
        activeSegmentMoveDragKey = "\(segmentID.uuidString)-center"
        lastPublishedLiveVisualKind = .none
        lastPublishedLiveSelectedSegmentID = nil
        lastPublishedLiveMergePreviewSegmentIDs = []
        segmentMoveFrameSmoother.reset(anchorFrame: anchorFrame)
        segmentMoveOriginalSubtitles = subtitles
        segmentMoveContext = SubtitleBoundaryAdjustment.dragContext(
            from: subtitles,
            fps: videoState.normalizedFPS,
            totalFrames: videoState.totalFrames
        )
        lastSegmentMoveResolution = nil
        lastSegmentMoveDiagnosticSignature = nil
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
        var fields = segmentMoveFields(
            segmentID: segmentID,
            source: subtitles,
            videoState: videoState,
            totalFrames: videoState.totalFrames
        )
        fields["anchor_frame"] = .int(anchorFrame ?? -1)
        fields["active_segment_move_key"] = .string(activeSegmentMoveDragKey ?? "")
        fields["initial_cursor_frame"] = .int(segmentMoveInsertionCursorFrame ?? -1)
        fields.merge(AutomationLogger.rangeFields(prefix: "initial_cursor_range", range: segmentMoveInsertionCursorRange), uniquingKeysWith: { _, new in new })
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
        let acceptedTargetStartFrame = acceptedSegmentMoveTargetStartFrame(
            requestedFrame: targetStartFrame,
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
        lastSegmentMoveResolution = (segmentID: segmentID, resolution: resolution)
        segmentMoveSuppressesGapCandidateAttachment = resolution.suppressesGapCandidateAttachment
        let previewOverlay = SubtitleDragPreviewOverlay.changedFrameRanges(
            source: segmentMoveContext?.ranges ?? [:],
            preview: resolution.movedFrameRanges
        )
        applyBoundaryPreviewFrameRanges(previewOverlay)
        dragPreviewClock.scheduleBoundaryFrameRanges(previewOverlay)
        applySegmentMoveInsertionCursorFrame(resolution.cursorFrame)
        applySegmentMoveInsertionCursorRange(resolution.cursorRange)
        applyBoundarySnapFeedback(resolution.snapFeedback)
        // Diagnostic fields are only consumed by the signature-deduplicated log
        // below, but `segmentMoveFields` runs 3× O(n) over the full source
        // (`first(where:)` + two `filter { … }.count`) plus allocations. Build
        // the field dictionary only when the log actually fires, so a paused or
        // micro-moving finger (unchanged signature) pays nothing per tick.
        let signature = [
            String(Self.diagnosticFrameBucket(smoothedTargetStartFrame)),
            String(resolution.cursorFrame),
            String(resolution.commitTargetStartFrame),
            Self.moveDirectionName(resolution.direction),
            String(resolution.suppressesGapCandidateAttachment),
            resolution.snapFeedback?.candidateKind ?? "",
            String(resolution.snapFeedback?.snapFrame ?? -1)
        ].joined(separator: "|")
        if signature != lastSegmentMoveDiagnosticSignature {
            lastSegmentMoveDiagnosticSignature = signature
            var fields = segmentMoveFields(
                segmentID: segmentID,
                source: source,
                videoState: videoState,
                totalFrames: totalFrames
            )
            fields["raw_target_start_frame"] = .int(targetStartFrame)
            fields["accepted_target_start_frame"] = .int(acceptedTargetStartFrame)
            fields["smoothed_target_start_frame"] = .int(smoothedTargetStartFrame)
            fields["preview_start_frame"] = .int(resolution.previewStartFrame)
            fields["commit_target_start_frame"] = .int(resolution.commitTargetStartFrame)
            fields["cursor_frame"] = .int(resolution.cursorFrame)
            fields["direction"] = .string(Self.moveDirectionName(resolution.direction))
            fields["moved_range_count"] = .int(resolution.movedFrameRanges.count)
            fields["preview_overlay_range_count"] = .int(previewOverlay.count)
            fields["suppresses_gap_candidate_attachment"] = .bool(resolution.suppressesGapCandidateAttachment)
            fields["enable_magnet_snapping"] = .bool(enableMagnetSnapping)
            fields["magnet_snapping_strength_step"] = .int(magnetSnappingStrengthStep)
            fields.merge(AutomationLogger.rangeFields(prefix: "cursor_range", range: resolution.cursorRange), uniquingKeysWith: { _, new in new })
            fields.merge(AutomationLogger.rangeFields(prefix: "moved_segment_range", range: resolution.movedFrameRanges[segmentID]), uniquingKeysWith: { _, new in new })
            fields.merge(AutomationLogger.snapFields(prefix: "snap", feedback: resolution.snapFeedback), uniquingKeysWith: { _, new in new })
            AutomationLogger.shared.log("subtitle_segment_move_preview_updated", fields: fields)
        }
        return resolution.previewStartFrame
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
        let acceptedTargetStartFrame = acceptedSegmentMoveTargetStartFrame(
            requestedFrame: targetStartFrame,
            segmentID: segmentID,
            phase: "release",
            source: segmentMoveOriginalSubtitles ?? subtitles,
            videoState: videoState,
            totalFrames: totalFrames
        )
        let smoothedTargetStartFrame = segmentMoveFrameSmoother.filteredFrame(acceptedTargetStartFrame)
        let source = segmentMoveOriginalSubtitles ?? subtitles
        let resolution: SubtitleSegmentMoveResolution
        if let cachedResolution = lastSegmentMoveResolution,
           cachedResolution.segmentID == segmentID {
            resolution = cachedResolution.resolution
        } else {
            resolution = resolveSegmentMove(
                segmentID: segmentID,
                targetStartFrame: smoothedTargetStartFrame,
                source: source,
                fps: videoState.normalizedFPS,
                totalFrames: totalFrames,
                enableMagnetSnapping: enableMagnetSnapping,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep
            )
        }
        var fields = segmentMoveFields(
            segmentID: segmentID,
            source: source,
            videoState: videoState,
            totalFrames: totalFrames
        )
        fields["raw_target_start_frame"] = .int(targetStartFrame)
        fields["accepted_target_start_frame"] = .int(acceptedTargetStartFrame)
        fields["smoothed_target_start_frame"] = .int(smoothedTargetStartFrame)
        fields["preview_start_frame"] = .int(resolution.previewStartFrame)
        fields["commit_target_start_frame"] = .int(resolution.commitTargetStartFrame)
        fields["cursor_frame"] = .int(resolution.cursorFrame)
        fields["direction"] = .string(Self.moveDirectionName(resolution.direction))
        fields["used_cached_resolution"] = .bool(lastSegmentMoveResolution?.segmentID == segmentID)
        fields["moved_range_count"] = .int(resolution.movedFrameRanges.count)
        fields["suppresses_gap_candidate_attachment"] = .bool(resolution.suppressesGapCandidateAttachment)
        fields["enable_magnet_snapping"] = .bool(enableMagnetSnapping)
        fields["magnet_snapping_strength_step"] = .int(magnetSnappingStrengthStep)
        fields.merge(AutomationLogger.rangeFields(prefix: "cursor_range", range: resolution.cursorRange), uniquingKeysWith: { _, new in new })
        fields.merge(AutomationLogger.rangeFields(prefix: "moved_segment_range", range: resolution.movedFrameRanges[segmentID]), uniquingKeysWith: { _, new in new })
        fields.merge(AutomationLogger.snapFields(prefix: "snap", feedback: resolution.snapFeedback), uniquingKeysWith: { _, new in new })
        AutomationLogger.shared.log("subtitle_segment_move_release_resolved", fields: fields)
        callbacks?.onFinishSubtitleSegmentMove(segmentID, resolution.commitTargetStartFrame)
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeSegmentMoveDragKey = nil
            activeBoundarySnapFeedback = nil
            segmentMoveOriginalSubtitles = nil
            segmentMoveContext = nil
            segmentMoveInsertionCursorFrame = nil
            segmentMoveInsertionCursorRange = nil
            segmentMoveSuppressesGapCandidateAttachment = false
            lastSegmentMoveResolution = nil
            lastSegmentMoveDiagnosticSignature = nil
            resetSegmentMoveTargetStartFrameContinuity()
            boundaryDragPreviewFrameRanges = nil
        }
        lastPublishedLiveVisualKind = .none
        lastPublishedLiveSelectedSegmentID = nil
        lastPublishedLiveMergePreviewSegmentIDs = []
        dragPreviewClock.clearBoundaryFrameRanges()
        dragPreviewClock.endInteraction()
        _ = livePresentationCoordinator?.publishLive(
            phase: .cancelled,
            frameRanges: [:],
            selectedSegmentID: segmentID
        )
        segmentMoveFrameSmoother.reset()
        segmentMovePauseLock.reset()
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
        guard let segment = source.first(where: { $0.id == segmentID }) else {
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
                snapFeedback: nil,
                suppressesGapCandidateAttachment: false
            )
        }

        let originalRange = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
        let durationFrames = max(1, originalRange.upperBound - originalRange.lowerBound)
        let direction = segmentMoveDirection(
            originalStartFrame: originalRange.lowerBound,
            targetStartFrame: targetStartFrame
        )
        let rawCursorFrame = SubtitleSegmentDragPreviewPolicy.wholeSegmentMoveInsertionCursorFrame(
            originalStartFrame: originalRange.lowerBound,
            durationFrames: durationFrames,
            targetStartFrame: targetStartFrame,
            totalFrames: totalFrames
        )
        let suppressesGapCandidateAttachment = SubtitleBoundaryAdjustment.shouldSuppressGapCandidateSnap(
            from: sourceRows,
            ranges: sourceFrameRanges,
            segmentID: segmentID,
            targetStartFrame: targetStartFrame
        )
        let rawSuppressesGapCandidateAttachment = suppressesGapCandidateAttachment
        let cursorFrame = enableMagnetSnapping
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
            : rawCursorFrame
        let cursorRange = segmentMoveInsertionCursorRange(
            direction: direction,
            targetCursorFrame: cursorFrame,
            durationFrames: durationFrames,
            totalFrames: totalFrames
        )
        let commitTargetStartFrame = cursorRange.startFrame
        var movedFrameRanges = SubtitleBoundaryAdjustment.movedFrameRanges(
            from: source,
            segmentID: segmentID,
            targetStartFrame: commitTargetStartFrame,
            fps: fps,
            totalFrames: totalFrames,
            context: moveContext,
            enableMagnetSnapping: false,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        if suppressesGapCandidateAttachment {
            movedFrameRanges[segmentID] = cursorRange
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
        return SubtitleSegmentMoveResolution(
            direction: direction,
            cursorFrame: cursorFrame,
            cursorRange: cursorRange,
            commitTargetStartFrame: commitTargetStartFrame,
            previewStartFrame: movedFrameRanges[segmentID]?.startFrame ?? commitTargetStartFrame,
            movedFrameRanges: movedFrameRanges,
            snapFeedback: snapFeedback,
            suppressesGapCandidateAttachment: suppressesGapCandidateAttachment
        )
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
        guard suppressGapCandidateAttachment else {
            if direction == .left,
               let coveredRowEndFrame = coveredSegmentMoveRowEndFrame(
                   cursorFrame: rawCursorFrame,
                   sourceRows: sourceRows,
                   sourceFrameRanges: sourceFrameRanges,
                   totalFrames: totalFrames,
                   excluding: segmentID,
                   includingGapRows: false
               ) {
                return coveredRowEndFrame
            }
            if direction == .right,
               let coveredRowEndFrame = coveredSegmentMoveRowEndFrame(
                   cursorFrame: rawCursorFrame,
                   sourceRows: sourceRows,
                   sourceFrameRanges: sourceFrameRanges,
                   totalFrames: totalFrames,
                   excluding: segmentID,
                   includingGapRows: false,
                   minimumFramesAfterStart: 2
               ) {
                return coveredRowEndFrame
            }
            return SubtitleSegmentDragPreviewPolicy.constrainedMoveCursorFrame(
                cursorFrame: rawCursorFrame,
                direction: direction,
                source: sourceRows,
                fps: fps,
                totalFrames: totalFrames,
                excluding: [segmentID]
            )
        }

        let clampedCursor = FrameClockSync.clampedFrame(rawCursorFrame, totalFrames: max(1, totalFrames))
        let subtitleBoundaries = sourceRows
            .filter { $0.id != segmentID && !$0.isGap }
            .flatMap { segment -> [Int] in
                guard let range = sourceFrameRanges[segment.id] else { return [] }
                return [
                    FrameClockSync.clampedFrame(range.startFrame, totalFrames: max(1, totalFrames)),
                    FrameClockSync.clampedFrame(range.endFrame, totalFrames: max(1, totalFrames))
                ]
            }
        let directionalSubtitleBoundaries = switch direction {
        case .left:
            subtitleBoundaries.filter { $0 <= clampedCursor }
        case .right:
            subtitleBoundaries.filter { $0 >= clampedCursor }
        case .none:
            subtitleBoundaries
        }
        guard let nearestSubtitleBoundary = directionalSubtitleBoundaries.min(by: {
            abs($0 - clampedCursor) < abs($1 - clampedCursor)
        }) else {
            return clampedCursor
        }
        return nearestSubtitleBoundary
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
        let clampedCursor = FrameClockSync.clampedFrame(cursorFrame, totalFrames: max(1, totalFrames))
        let interiorStartOffset = max(0, minimumFramesAfterStart)
        return sourceRows
            .filter { $0.id != segmentID && (includingGapRows || !$0.isGap) }
            .compactMap { row -> SubtitleBoundaryFrameRange? in
                sourceFrameRanges[row.id]
            }
            .sorted {
                if $0.startFrame == $1.startFrame {
                    return $0.endFrame < $1.endFrame
                }
                return $0.startFrame < $1.startFrame
            }
            .first { range in
                range.startFrame + interiorStartOffset <= clampedCursor && clampedCursor <= range.endFrame
            }
            .map(\.endFrame)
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
        var bestKind: String?
        var bestPriority = Int.min
        for segment in sourceRows where segment.id != segmentID {
            guard let range = sourceFrameRanges[segment.id] else { continue }
            let isAttached = abs(range.startFrame - cursorFrame) <= 1
                || abs(range.endFrame - cursorFrame) <= 1
            guard isAttached else { continue }
            if suppressGapCandidateAttachment && segment.isGap {
                continue
            }
            let kind = segment.isGap ? "gap" : "subtitle"
            let priority = kind == "subtitle" ? 10 : 8
            if priority > bestPriority {
                bestKind = kind
                bestPriority = priority
            }
        }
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
    }

    static func segmentMoveTargetContinuityToleranceFrames(totalFrames: Int) -> Int {
        max(60, max(0, totalFrames) / 4)
    }

    func cancelSegmentMove() {
        let previousSegmentMoveKey = activeSegmentMoveDragKey
        AutomationLogger.shared.log(
            "subtitle_segment_move_session_cancelled",
            fields: [
                "active_segment_move_key": .string(activeSegmentMoveDragKey ?? ""),
                "segment_move_cursor_frame": .int(segmentMoveInsertionCursorFrame ?? -1),
                "status": .string("ok")
            ]
        )
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeSegmentMoveDragKey = nil
            activeBoundarySnapFeedback = nil
            segmentMoveOriginalSubtitles = nil
            segmentMoveContext = nil
            segmentMoveInsertionCursorFrame = nil
            segmentMoveInsertionCursorRange = nil
            segmentMoveSuppressesGapCandidateAttachment = false
            lastSegmentMoveResolution = nil
            lastSegmentMoveDiagnosticSignature = nil
            resetSegmentMoveTargetStartFrameContinuity()
            boundaryDragPreviewFrameRanges = nil
        }
        lastPublishedLiveVisualKind = .none
        lastPublishedLiveSelectedSegmentID = nil
        lastPublishedLiveMergePreviewSegmentIDs = []
        dragPreviewClock.clearBoundaryFrameRanges()
        dragPreviewClock.endInteraction()
        _ = livePresentationCoordinator?.publishLive(
            phase: .cancelled,
            frameRanges: [:],
            selectedSegmentID: dragSegmentID(from: previousSegmentMoveKey)
        )
        segmentMoveFrameSmoother.reset()
        segmentMovePauseLock.reset()
    }

    func beginSelectionMove(
        _ selection: SubtitleSegmentSelectionActionState,
        subtitles: [SubtitleSegment],
        videoState: VideoPresentationState
    ) {
        activeSelectionMoveDragKey = "\(selection.anchorSegmentID.uuidString)-selection"
        lastPublishedLiveVisualKind = .none
        lastPublishedLiveSelectedSegmentID = nil
        lastPublishedLiveMergePreviewSegmentIDs = []
        selectionMoveFrameSmoother.reset(anchorFrame: selection.startFrame)
        selectionMoveOriginalSubtitles = subtitles
        selectionMoveContext = SubtitleBoundaryAdjustment.dragContext(
            from: subtitles,
            fps: videoState.normalizedFPS,
            totalFrames: videoState.totalFrames
        )
        selectionMovePreviewContext = selectionMoveContext.flatMap {
            SubtitleBoundaryAdjustment.selectionMovePreviewContext(
                from: $0,
                selection: selection,
                totalFrames: videoState.totalFrames
            )
        }
        lastSelectionMoveDiagnosticSignature = nil
        segmentMovePauseLock.reset()
        dragPreviewClock.beginInteraction()
        callbacks?.onUserNavigationStarted()
        callbacks?.onBeginSubtitleSelectionMove(selection)
        let initialCursorFrame = selection.startFrame
        applySegmentMoveInsertionCursorFrame(initialCursorFrame)
        applySegmentMoveInsertionCursorRange(segmentMoveInsertionCursorRange(
            selection: selection,
            targetStartFrame: selection.startFrame,
            totalFrames: videoState.totalFrames,
            targetCursorFrame: initialCursorFrame
        ))
        var fields = AutomationLogger.selectionFields(prefix: "selection", selection: selection)
        fields["source_count"] = .int(subtitles.count)
        fields["source_real_count"] = .int(subtitles.filter { !$0.isGap }.count)
        fields["source_gap_count"] = .int(subtitles.filter(\.isGap).count)
        fields["fps"] = .double(videoState.normalizedFPS)
        fields["total_frames"] = .int(videoState.totalFrames)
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
        let smoothedTargetStartFrame = selectionMoveFrameSmoother.filteredFrame(targetStartFrame)
        let source = selectionMoveOriginalSubtitles ?? subtitles
        let requestedMovedFrameRanges = SubtitleBoundaryAdjustment.movedSelectionFrameRanges(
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
        let requestedMinStartFrame = minimumStartFrame(in: requestedMovedFrameRanges)
        let requestedSnapFeedback = SubtitleBoundarySnapFeedback.resolveSelectionMove(
            from: source,
            selection: selection,
            previewFrameRanges: requestedMovedFrameRanges,
            enableMagnetSnapping: enableMagnetSnapping
        )
        let effectiveTargetStartFrame = segmentMovePauseLock.resolvedFrame(
            requestedFrame: smoothedTargetStartFrame,
            pauseSignature: selectionMovePauseSignature(
                selection: selection,
                snapFeedback: requestedSnapFeedback
            ),
            snappedFrame: requestedMinStartFrame,
            pauseDuration: BoundaryHandleInteractionTuning.mergeProposalPauseDuration,
            snapDistance: BoundaryHandleInteractionTuning.mergeProposalPauseSnapDistance
        )
        let movedFrameRanges: [UUID: SubtitleBoundaryFrameRange]
        if effectiveTargetStartFrame == smoothedTargetStartFrame {
            movedFrameRanges = requestedMovedFrameRanges
        } else {
            movedFrameRanges = SubtitleBoundaryAdjustment.movedSelectionFrameRanges(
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
            : SubtitleBoundarySnapFeedback.resolveSelectionMove(
                from: source,
                selection: selection,
                previewFrameRanges: movedFrameRanges,
                enableMagnetSnapping: enableMagnetSnapping
            )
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
        let previewOverlay = SubtitleDragPreviewOverlay.changedFrameRanges(
            source: selectionMoveContext?.ranges ?? [:],
            preview: movedFrameRanges
        )
        applyBoundaryPreviewFrameRanges(previewOverlay)
        dragPreviewClock.scheduleBoundaryFrameRanges(previewOverlay)
        applySegmentMoveInsertionCursorFrame(insertionCursorFrame)
        var selectionMinStart = Int.max
        var selectionMaxEnd = Int.min
        for range in movedFrameRanges.values {
            selectionMinStart = min(selectionMinStart, range.startFrame)
            selectionMaxEnd = max(selectionMaxEnd, range.endFrame)
        }
        if selectionMinStart == Int.max {
            selectionMinStart = effectiveTargetStartFrame
        }
        let fallbackSelectionDurationFrames = max(1, selection.endFrame - selection.startFrame)
        if selectionMaxEnd == Int.min {
            selectionMaxEnd = effectiveTargetStartFrame + fallbackSelectionDurationFrames
        }
        applySegmentMoveInsertionCursorRange(
            SubtitleBoundaryFrameRange(
                startFrame: selectionMinStart,
                endFrame: selectionMaxEnd
            )
        )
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
            var fields = AutomationLogger.selectionFields(prefix: "selection", selection: selection)
            fields["raw_target_start_frame"] = .int(targetStartFrame)
            fields["smoothed_target_start_frame"] = .int(smoothedTargetStartFrame)
            fields["effective_target_start_frame"] = .int(effectiveTargetStartFrame)
            fields["insertion_cursor_frame"] = .int(insertionCursorFrame)
            fields["moved_range_count"] = .int(movedFrameRanges.count)
            fields["preview_overlay_range_count"] = .int(previewOverlay.count)
            fields["enable_magnet_snapping"] = .bool(enableMagnetSnapping)
            fields["magnet_snapping_strength_step"] = .int(magnetSnappingStrengthStep)
            fields.merge(AutomationLogger.snapFields(prefix: "requested_snap", feedback: requestedSnapFeedback), uniquingKeysWith: { _, new in new })
            fields.merge(AutomationLogger.snapFields(prefix: "active_snap", feedback: activeBoundarySnapFeedback), uniquingKeysWith: { _, new in new })
            fields.merge(AutomationLogger.rangeFields(prefix: "cursor_range", range: segmentMoveInsertionCursorRange), uniquingKeysWith: { _, new in new })
            AutomationLogger.shared.log("subtitle_selection_move_preview_updated", fields: fields)
        }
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
        let smoothedTargetStartFrame = selectionMoveFrameSmoother.filteredFrame(targetStartFrame)
        let source = selectionMoveOriginalSubtitles ?? subtitles
        let requestedMovedFrameRanges = SubtitleBoundaryAdjustment.movedSelectionFrameRanges(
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
        let requestedSnapFeedback = SubtitleBoundarySnapFeedback.resolveSelectionMove(
            from: source,
            selection: selection,
            previewFrameRanges: requestedMovedFrameRanges,
            enableMagnetSnapping: enableMagnetSnapping
        )
        let effectiveTargetStartFrame = segmentMovePauseLock.resolvedFrame(
            requestedFrame: smoothedTargetStartFrame,
            pauseSignature: selectionMovePauseSignature(
                selection: selection,
                snapFeedback: requestedSnapFeedback
            ),
            snappedFrame: minimumStartFrame(in: requestedMovedFrameRanges),
            pauseDuration: BoundaryHandleInteractionTuning.mergeProposalPauseDuration,
            snapDistance: BoundaryHandleInteractionTuning.mergeProposalPauseSnapDistance
        )
        var fields = AutomationLogger.selectionFields(prefix: "selection", selection: selection)
        fields["raw_target_start_frame"] = .int(targetStartFrame)
        fields["smoothed_target_start_frame"] = .int(smoothedTargetStartFrame)
        fields["effective_target_start_frame"] = .int(effectiveTargetStartFrame)
        fields["requested_moved_range_count"] = .int(requestedMovedFrameRanges.count)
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
            segmentMoveInsertionCursorFrame = nil
            segmentMoveInsertionCursorRange = nil
            lastSelectionMoveDiagnosticSignature = nil
            boundaryDragPreviewFrameRanges = nil
        }
        lastPublishedLiveVisualKind = .none
        lastPublishedLiveSelectedSegmentID = nil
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
            segmentMoveInsertionCursorFrame = nil
            segmentMoveInsertionCursorRange = nil
            lastSelectionMoveDiagnosticSignature = nil
            boundaryDragPreviewFrameRanges = nil
        }
        lastPublishedLiveVisualKind = .none
        lastPublishedLiveSelectedSegmentID = nil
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
        segmentID: UUID,
        source: [SubtitleSegment],
        snapFeedback: SubtitleBoundarySnapFeedback,
        totalFrames: Int,
        videoState: VideoPresentationState
    ) -> SubtitleBoundaryFrameRange? {
        guard snapFeedback.segmentID == segmentID,
              let segment = source.first(where: { $0.id == segmentID }) else {
            return nil
        }
        let originalRange = FrameClockSync.segmentFrameRange(for: segment, fps: videoState.normalizedFPS)
        let durationFrames = max(1, originalRange.upperBound - originalRange.lowerBound)
        let direction: SubtitleSegmentDragPreviewPolicy.MoveCursorDirection =
            snapFeedback.edge == .end ? .right : .left
        return segmentMoveInsertionCursorRange(
            direction: direction,
            targetCursorFrame: snapFeedback.snapFrame,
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

    func minimumStartFrame(
        in ranges: [UUID: SubtitleBoundaryFrameRange]
    ) -> Int? {
        let minStartFrame = ranges.values.map(\.startFrame).min()
        return minStartFrame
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
    let snapFeedback: SubtitleBoundarySnapFeedback?
    let suppressesGapCandidateAttachment: Bool
}
