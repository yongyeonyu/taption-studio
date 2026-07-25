import Foundation

extension ContentViewModel {
    private struct NLEClipBoundarySnapResolution {
        let frameDelta: Int
        let snapFrame: Int?
        let snapKind: String?

        var didSnap: Bool {
            snapFrame != nil
        }
    }

    @discardableResult
    func adjustSelectedNLEClip(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        direction: NLEMulticlipTimelinePlanner.ClipAdjustmentDirection,
        frameDelta: Int,
        minimumFrameCount: Int = 1
    ) -> Bool {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        // Commit-phase marks (owner 2026-07-25, 538 log: `clip_trim_commit`
        // 24.8–28.5 ms as one opaque scope): each synchronous stage of the
        // commit stamps its elapsed time into `nle_clip_adjusted`, so the next
        // device log names the heavy stage instead of one lump sum. A commit
        // runs once per gesture; the marks are a handful of uptime reads.
        func phaseElapsedMS(since start: TimeInterval, until end: TimeInterval) -> Double {
            (max(0, end - start) * 100_000).rounded() / 100
        }
        let selectedClip = selectedNLEClipID.flatMap { selectedID in
            nleTimelineClips.first(where: { $0.id == selectedID })
        }
        let selectedAvailability = selectedNLEClipID.flatMap { selectedID in
            NLEMulticlipTimelinePlanner.adjustmentAvailability(
                for: selectedID,
                in: nleTimelineClips,
                timelineFPS: nleTimelinePrimaryFPS,
                minimumFrameCount: minimumFrameCount
            )
        }
        let snapResolution: NLEClipBoundarySnapResolution
        if let selectedClip, let selectedAvailability {
            snapResolution = resolvedNLEClipBoundarySnap(
                clip: selectedClip,
                availability: selectedAvailability,
                edge: edge,
                direction: direction,
                requestedFrameDelta: frameDelta,
                minimumFrameCount: minimumFrameCount
            )
        } else {
            snapResolution = NLEClipBoundarySnapResolution(
                frameDelta: frameDelta,
                snapFrame: nil,
                snapKind: nil
            )
        }
        let snapResolvedAt = ProcessInfo.processInfo.systemUptime

        let modelApplyOutcome = selectedNLEClipID.map { selectedID in
            NLESingleVideoTrackEditor.apply(
                .trim(
                    clipID: selectedID,
                    edge: edge,
                    direction: direction,
                    frameDelta: snapResolution.frameDelta,
                    minimumFrameCount: minimumFrameCount
                ),
                to: nleTimelineClips,
                timelineFPS: nleTimelinePrimaryFPS
            )
        }
        let modelAppliedAt = ProcessInfo.processInfo.systemUptime
        guard selectedNLEClipID != nil,
              case let .success(.trimmed(result)) = modelApplyOutcome else {
            logAutomation(
                "nle_clip_adjustment_ignored",
                fields: [
                    "clip_id": .string(selectedNLEClipID ?? ""),
                    "edge": .string("\(edge)"),
                    "direction": .string("\(direction)"),
                    "frame_delta": .int(frameDelta),
                    "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "clip_trim_adjust_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "status": .string("unavailable")
                ]
            )
            return false
        }

        let editSnapshotBefore = currentNLETimelineEditSnapshot()
        let previousClips = nleTimelineClips
        let previousSubtitles = subtitles
        let speechRangeCountBefore = waveformSpeechRanges.count
        reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: result.clips)
        nleTimelineClips = result.clips
        let runtimeReconciledAt = ProcessInfo.processInfo.systemUptime
        let previousSelectedClipIndex = previousClips.firstIndex {
            $0.id == result.clipID
        }
        let previousFollowingClip = previousSelectedClipIndex.flatMap { selectedIndex in
            let followingIndex = previousClips.index(after: selectedIndex)
            return followingIndex < previousClips.endIndex
                ? previousClips[followingIndex]
                : nil
        }
        let updatedSelectedClip = result.clips.first { $0.id == result.clipID }
        let updatedFollowingClip = previousFollowingClip.flatMap { followingClip in
            result.clips.first { $0.id == followingClip.id }
        }
        let selectedToFollowingGapFrames = updatedSelectedClip.flatMap { selectedClip in
            updatedFollowingClip.map { followingClip in
                followingClip.timelineStartFrame - selectedClip.timelineEndFrame
            }
        }
        let followingClipShiftedFrameDelta = previousFollowingClip.flatMap { previousFollowingClip in
            updatedFollowingClip.map { followingClip in
                previousFollowingClip.timelineStartFrame - followingClip.timelineStartFrame
            }
        }
        // Owner 2026-07-25: a lengthen that collides with the next clip pushes it
        // (and everything behind it) right. That push is the exact mirror of the
        // shorten ripple above, so the subtitles living on the pushed stretch
        // must travel the identical frame count.
        let lengthenRippleInsert: (insertFrame: Int, frameCount: Int)? = {
            guard direction == .lengthen, let selectedClip, let updatedSelectedClip else {
                return nil
            }
            switch edge {
            case .trailing:
                // Only the clips the planner actually moved count: a lengthen
                // that merely eats an existing gap pushes nothing.
                return nleTimelineRippleInsert(
                    after: selectedClip,
                    previousClips: previousClips,
                    updatedClips: result.clips
                )
            case .leading:
                // A leading lengthen pins the source out point, so every frame
                // the clip already showed — and every following clip — moves
                // right by the inserted frames.
                let insertedFrames = updatedSelectedClip.timelineEndFrame - selectedClip.timelineEndFrame
                guard insertedFrames > 0 else { return nil }
                return (selectedClip.timelineStartFrame, insertedFrames)
            }
        }()
        let subtitleCountBeforeTrimSync = subtitles.count
        let subtitleSyncOutcome: String
        let removedSubtitleCount: Int
        let shiftedSubtitleCount: Int
        let speechRangeRemap: (
            ranges: [WaveformSpeechRange],
            removedSpeechRangeCount: Int,
            shiftedSpeechRangeCount: Int
        )
        if direction == .shorten, let selectedClip {
            let deletingStartFrame: Int
            let deletingEndFrame: Int
            switch edge {
            case .leading:
                deletingStartFrame = selectedClip.timelineStartFrame
                deletingEndFrame = selectedClip.timelineStartFrame + result.appliedFrameDelta
            case .trailing:
                deletingStartFrame = selectedClip.timelineEndFrame - result.appliedFrameDelta
                deletingEndFrame = selectedClip.timelineEndFrame
            }
            let rippleResult = recalculatedSubtitlesAfterRippleTrimmingTimelineRange(
                deletingStartFrame: deletingStartFrame,
                deletingEndFrame: deletingEndFrame,
                from: previousSubtitles,
                minimumFrameCount: minimumFrameCount
            )
            subtitles = rippleResult.segments
            removedSubtitleCount = rippleResult.removedRealSubtitleCount
            shiftedSubtitleCount = rippleResult.shiftedSubtitleCount
            subtitleSyncOutcome = "ripple"
            speechRangeRemap = recalculatedSpeechRangesAfterRippleTrimmingTimelineRange(
                deletingStartFrame: deletingStartFrame,
                deletingEndFrame: deletingEndFrame,
                from: waveformSpeechRanges
            )
            waveformSpeechRanges = speechRangeRemap.ranges
            waveformSpeechRegionLoadState = waveformSpeechRanges.isEmpty
                ? .idle
                : .loaded(
                    requestID: UUID(),
                    rangeCount: waveformSpeechRanges.count,
                    detectorLabel: "Reused VAD"
                )
            if let selectedSubtitleID,
               !subtitles.contains(where: { $0.id == selectedSubtitleID }) {
                self.selectedSubtitleID = nil
            }
        } else {
            // Ripple the pushed stretch first, then let the boundary sync grow
            // the caption touching the moved edge: after the shift the next
            // caption is already out of the way, so the touching caption can
            // reach the clip's new boundary exactly.
            let rippleShifted: (segments: [SubtitleSegment], shiftedSubtitleCount: Int)
            if let lengthenRippleInsert {
                rippleShifted = recalculatedSubtitlesAfterRippleInsertingTimelineRange(
                    insertingAtFrame: lengthenRippleInsert.insertFrame,
                    insertedFrameCount: lengthenRippleInsert.frameCount,
                    from: previousSubtitles
                )
            } else {
                rippleShifted = (previousSubtitles, 0)
            }
            let subtitleSync: NLEClipBoundarySubtitleSync.Result
            if let selectedClip, let updatedSelectedClip {
                subtitleSync = NLEClipBoundarySubtitleSync.applying(
                    previousClip: selectedClip,
                    updatedClip: updatedSelectedClip,
                    edge: edge,
                    subtitles: rippleShifted.segments,
                    fps: nleTimelinePrimaryFPS,
                    minimumFrameCount: minimumFrameCount
                )
            } else {
                subtitleSync = NLEClipBoundarySubtitleSync.Result(
                    subtitles: rippleShifted.segments,
                    outcome: .unchanged
                )
            }
            subtitles = subtitleSync.subtitles
            // Source-subtitle structure: the boundary sync above is the one
            // clip-edit caption change that is a user intent (the trim arrows
            // adjust the touching caption as part of the same operation), so
            // it is recorded as a source-frame overlay revision here. The
            // plain move/shorten/reveal effects of the trim are NOT recorded —
            // the projection in `registerNLETimelineEdit` derives them from
            // the clip list. Legacy projects: no-op.
            recordSourceSubtitleClipBoundarySyncDeformation(
                outcome: subtitleSync.outcome,
                adjustedSubtitles: subtitleSync.subtitles,
                updatedClip: updatedSelectedClip,
                edge: edge
            )
            removedSubtitleCount = subtitleSync.subtitles.count < previousSubtitles.count
                ? previousSubtitles.count - subtitleSync.subtitles.count
                : 0
            shiftedSubtitleCount = rippleShifted.shiftedSubtitleCount
                + (subtitleSync.outcome == .unchanged ? 0 : 1)
            subtitleSyncOutcome = lengthenRippleInsert == nil
                ? "\(subtitleSync.outcome)"
                : "ripple"
            speechRangeRemap = applyNLETimelineSpeechRangeRemap(
                previousClips: previousClips,
                updatedClips: result.clips
            )
            if let selectedSubtitleID,
               !subtitles.contains(where: { $0.id == selectedSubtitleID }) {
                self.selectedSubtitleID = nil
            }
        }
        logNLESubtitleMutation(
            reason: direction == .shorten ? "clip_trim_ripple" : "clip_trim_sync",
            before: subtitleCountBeforeTrimSync
        )
        let subtitleSyncedAt = ProcessInfo.processInfo.systemUptime
        self.selectedNLEClipID = result.clipID
        // Pass the pre-trim subtitles so undo restores them (the default would
        // capture the already-recomputed value, losing the subtitle change).
        // This one call also re-projects source subtitles and refreshes every
        // unsaved-changes axis (including the NLE axis) via
        // `refreshSubtitleUnsavedChanges()`, so no separate refresh follows.
        registerNLETimelineEdit(before: editSnapshotBefore, beforeSubtitles: previousSubtitles)
        let undoRegisteredAt = ProcessInfo.processInfo.systemUptime
        let focusedFrame = min(
            max(videoState.currentFrame, result.timelineStartFrame),
            max(result.timelineStartFrame, result.timelineEndFrame - 1)
        )
        refreshNLETimelinePresentation(
            focusFrame: focusedFrame,
            sourceName: result.clips.first(where: { $0.id == result.clipID })?.displayName ?? videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        let presentationRefreshedAt = ProcessInfo.processInfo.systemUptime
        seek(toFrame: focusedFrame, exact: true, clearsSelection: false)
        let seekIssuedAt = ProcessInfo.processInfo.systemUptime
        scheduleNLEMultisourcePlayerRebuild(
            reason: "clip_adjust",
            focusFrame: focusedFrame,
            preservesExistingSpeechRanges: true
        )
        let rebuildScheduledAt = ProcessInfo.processInfo.systemUptime
        logAutomation(
            "nle_clip_adjusted",
            fields: [
                "commit_snap_resolve_elapsed_ms": .double(
                    phaseElapsedMS(since: operationStartedAt, until: snapResolvedAt)
                ),
                "commit_model_apply_elapsed_ms": .double(
                    phaseElapsedMS(since: snapResolvedAt, until: modelAppliedAt)
                ),
                "commit_runtime_reconcile_elapsed_ms": .double(
                    phaseElapsedMS(since: modelAppliedAt, until: runtimeReconciledAt)
                ),
                "commit_subtitle_sync_elapsed_ms": .double(
                    phaseElapsedMS(since: runtimeReconciledAt, until: subtitleSyncedAt)
                ),
                "commit_undo_reproject_elapsed_ms": .double(
                    phaseElapsedMS(since: subtitleSyncedAt, until: undoRegisteredAt)
                ),
                "commit_presentation_refresh_elapsed_ms": .double(
                    phaseElapsedMS(since: undoRegisteredAt, until: presentationRefreshedAt)
                ),
                "commit_seek_elapsed_ms": .double(
                    phaseElapsedMS(since: presentationRefreshedAt, until: seekIssuedAt)
                ),
                "commit_player_rebuild_schedule_elapsed_ms": .double(
                    phaseElapsedMS(since: seekIssuedAt, until: rebuildScheduledAt)
                ),
                "clip_id": .string(result.clipID),
                "edge": .string("\(result.edge)"),
                "direction": .string("\(result.direction)"),
                "requested_frame_delta": .int(frameDelta),
                "applied_frame_delta": .int(result.appliedFrameDelta),
                "clip_boundary_snapped": .bool(snapResolution.didSnap),
                "clip_boundary_snap_frame": .int(snapResolution.snapFrame ?? -1),
                "clip_boundary_snap_kind": .string(snapResolution.snapKind ?? ""),
                "subtitle_boundary_sync_outcome": .string(subtitleSyncOutcome),
                "deleted_subtitle_count": .int(removedSubtitleCount),
                "shifted_subtitle_count": .int(shiftedSubtitleCount),
                "timeline_start_frame": .int(result.timelineStartFrame),
                "timeline_end_frame": .int(result.timelineEndFrame),
                "timeline_total_frames": .int(result.timelineTotalFrames),
                "following_clip_id": .string(updatedFollowingClip?.id ?? ""),
                "following_clip_start_frame": .int(updatedFollowingClip?.timelineStartFrame ?? -1),
                "following_clip_shifted_frame_delta": .int(followingClipShiftedFrameDelta ?? 0),
                "selected_to_following_gap_frames": .int(selectedToFollowingGapFrames ?? -1),
                "vad_reused": .bool(true),
                "speech_range_count_before": .int(speechRangeCountBefore),
                "speech_range_count_after": .int(waveformSpeechRanges.count),
                "deleted_speech_range_count": .int(speechRangeRemap.removedSpeechRangeCount),
                "shifted_speech_range_count": .int(speechRangeRemap.shiftedSpeechRangeCount),
                "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "clip_trim_adjust_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "status": .string("ok")
            ]
        )
        return true
    }

    /// The timeline stretch a clip edit actually inserted, measured from the
    /// clips themselves: the earliest following clip that moved right, plus the
    /// exact frame count it moved by. Returns `nil` when nothing was pushed —
    /// a lengthen that only consumes an existing gap moves no neighbour, so no
    /// subtitle may move either.
    private func nleTimelineRippleInsert(
        after clip: AISSProjectMappedClip,
        previousClips: [AISSProjectMappedClip],
        updatedClips: [AISSProjectMappedClip]
    ) -> (insertFrame: Int, frameCount: Int)? {
        let updatedClipsByID = Dictionary(
            updatedClips.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var insertFrame: Int?
        var insertedFrameCount = 0
        for previousClip in previousClips where previousClip.id != clip.id {
            guard previousClip.timelineTrackID == clip.timelineTrackID,
                  previousClip.timelineTrackType == clip.timelineTrackType,
                  previousClip.timelineTrackOrder == clip.timelineTrackOrder,
                  previousClip.timelineStartFrame >= clip.timelineEndFrame,
                  let updatedClip = updatedClipsByID[previousClip.id] else {
                continue
            }
            let shiftedFrames = updatedClip.timelineStartFrame - previousClip.timelineStartFrame
            guard shiftedFrames > 0 else { continue }
            if let earliestInsertFrame = insertFrame,
               previousClip.timelineStartFrame >= earliestInsertFrame {
                continue
            }
            insertFrame = previousClip.timelineStartFrame
            insertedFrameCount = shiftedFrames
        }
        guard let insertFrame, insertedFrameCount > 0 else { return nil }
        return (insertFrame, insertedFrameCount)
    }

    private func resolvedNLEClipBoundarySnap(
        clip: AISSProjectMappedClip,
        availability: NLEMulticlipTimelinePlanner.ClipAdjustmentAvailability,
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        direction: NLEMulticlipTimelinePlanner.ClipAdjustmentDirection,
        requestedFrameDelta: Int,
        minimumFrameCount: Int
    ) -> NLEClipBoundarySnapResolution {
        let fallback = NLEClipBoundarySnapResolution(
            frameDelta: requestedFrameDelta,
            snapFrame: nil,
            snapKind: nil
        )
        guard requestedFrameDelta > 0,
              editorInterfaceSettings.enableMagnetSnapping else {
            return fallback
        }

        let currentStart = clip.timelineStartFrame
        let currentEnd = clip.timelineEndFrame
        let minimumFrames = max(1, minimumFrameCount)
        let normalizedFPS = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let boundaryRange: ClosedRange<Int>
        let requestedBoundaryFrame: Int

        switch (edge, direction) {
        case (.leading, .shorten):
            let maximumDelta = max(0, currentEnd - currentStart - minimumFrames)
            let requestedDelta = min(requestedFrameDelta, maximumDelta)
            guard requestedDelta > 0 else { return fallback }
            requestedBoundaryFrame = currentStart + requestedDelta
            boundaryRange = (currentStart + 1)...(currentEnd - minimumFrames)
        case (.trailing, .shorten):
            let maximumDelta = max(0, currentEnd - currentStart - minimumFrames)
            let requestedDelta = min(requestedFrameDelta, maximumDelta)
            guard requestedDelta > 0 else { return fallback }
            requestedBoundaryFrame = currentEnd - requestedDelta
            boundaryRange = (currentStart + minimumFrames)...(currentEnd - 1)
        case (.leading, .lengthen):
            let movableGapFrames = max(0, availability.previousGapFrames)
            guard movableGapFrames > 0 else { return fallback }
            // A request larger than the movable gap must keep the planner's
            // insert+ripple lengthen; clamping it to the gap here would silently
            // shrink the requested delta.
            guard requestedFrameDelta <= movableGapFrames else { return fallback }
            let requestedDelta = requestedFrameDelta
            guard requestedDelta > 0 else { return fallback }
            requestedBoundaryFrame = currentStart - requestedDelta
            boundaryRange = (currentStart - movableGapFrames)...(currentStart - 1)
        case (.trailing, .lengthen):
            let sourceAvailableFrames = nleTimelineFrameCount(
                sourceFrameCount: max(0, clip.sourceMediaFrameCount - clip.sourceEndFrame),
                sourceFPS: clip.fps,
                timelineFPS: normalizedFPS
            )
            guard sourceAvailableFrames > 0 else { return fallback }
            let requestedDelta = min(requestedFrameDelta, sourceAvailableFrames)
            guard requestedDelta > 0 else { return fallback }
            requestedBoundaryFrame = currentEnd + requestedDelta
            boundaryRange = (currentEnd + 1)...(currentEnd + sourceAvailableFrames)
        }

        let totalFrames = max(
            videoState.totalFrames,
            nleTimelineClips.map(\.timelineEndFrame).max() ?? 0,
            boundaryRange.upperBound
        )
        // Track C cross-track polish: clip-trim snapping considers the same
        // candidate classes as subtitle-boundary drags — subtitle edges, cut
        // and clip boundaries, plus the playhead and VAD speech edges. The
        // moving clip's own current edges stay excluded below so the drag can
        // always escape its origin.
        let candidates = SubtitleBoundarySnapping.clipTrimCandidates(
            subtitles: subtitles,
            fps: normalizedFPS,
            totalFrames: totalFrames,
            playheadFrame: max(0, videoState.currentFrame),
            speechRanges: waveformSpeechRanges,
            cutCandidates: timelineCutBoundaryCandidates
        )
        let result = SubtitleBoundarySnapping.snapResult(
            requestedFrame: requestedBoundaryFrame,
            candidates: candidates,
            fps: normalizedFPS,
            minimumFrame: boundaryRange.lowerBound,
            maximumFrame: boundaryRange.upperBound,
            excludedOriginalFrames: Set([currentStart, currentEnd]),
            enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
            magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
        )
        guard result.didSnap else {
            return fallback
        }

        let snappedDelta: Int
        switch (edge, direction) {
        case (.leading, .shorten):
            snappedDelta = result.snappedFrame - currentStart
        case (.trailing, .shorten):
            snappedDelta = currentEnd - result.snappedFrame
        case (.leading, .lengthen):
            snappedDelta = currentStart - result.snappedFrame
        case (.trailing, .lengthen):
            snappedDelta = result.snappedFrame - currentEnd
        }
        guard snappedDelta > 0 else {
            return fallback
        }
        return NLEClipBoundarySnapResolution(
            frameDelta: snappedDelta,
            snapFrame: result.snappedFrame,
            snapKind: result.candidate?.kind
        )
    }

    /// Static magnet targets for a LIVE clip-trim boundary drag (owner
    /// 2026-07-25 "컷 길이 조정 자석 스냅"): the exact candidate classes the
    /// release-side `resolvedNLEClipBoundarySnap` consults — subtitle/gap
    /// edges, cut and clip boundaries, VAD speech edges, timeline ends —
    /// WITHOUT the playhead, which the drag session merges live per sample so
    /// fixed-center edge auto-scroll cannot leave a stale playhead target.
    /// Built once per drag at handle touch-down, never per move sample.
    func nleClipTrimSnapCandidates() -> [SubtitleBoundarySnapCandidate] {
        let normalizedFPS = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let totalFrames = max(
            videoState.totalFrames,
            nleTimelineClips.map(\.timelineEndFrame).max() ?? 0
        )
        return SubtitleBoundarySnapping.clipTrimCandidates(
            subtitles: subtitles,
            fps: normalizedFPS,
            totalFrames: totalFrames,
            playheadFrame: nil,
            speechRanges: waveformSpeechRanges,
            cutCandidates: timelineCutBoundaryCandidates
        )
    }

    func nleTimelineFrameCount(
        sourceFrameCount: Int,
        sourceFPS: Double,
        timelineFPS: Double
    ) -> Int {
        let sourceDuration = FrameClockSync.time(
            for: max(0, sourceFrameCount),
            fps: FrameClockSync.normalizeFPS(sourceFPS)
        )
        return max(
            0,
            FrameClockSync.frameCount(
                duration: sourceDuration,
                fps: FrameClockSync.normalizeFPS(timelineFPS)
            )
        )
    }
}
