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

        guard let selectedNLEClipID,
              case let .success(.trimmed(result)) = NLESingleVideoTrackEditor.apply(
                .trim(
                    clipID: selectedNLEClipID,
                    edge: edge,
                    direction: direction,
                    frameDelta: snapResolution.frameDelta,
                    minimumFrameCount: minimumFrameCount
                ),
                to: nleTimelineClips,
                timelineFPS: nleTimelinePrimaryFPS
              ) else {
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
            let updatedSelectedClip = result.clips.first(where: { $0.id == result.clipID })
            let subtitleSync: NLEClipBoundarySubtitleSync.Result
            if let selectedClip, let updatedSelectedClip {
                subtitleSync = NLEClipBoundarySubtitleSync.applying(
                    previousClip: selectedClip,
                    updatedClip: updatedSelectedClip,
                    edge: edge,
                    subtitles: previousSubtitles,
                    fps: nleTimelinePrimaryFPS,
                    minimumFrameCount: minimumFrameCount
                )
            } else {
                subtitleSync = NLEClipBoundarySubtitleSync.Result(
                    subtitles: previousSubtitles,
                    outcome: .unchanged
                )
            }
            subtitles = subtitleSync.subtitles
            removedSubtitleCount = subtitleSync.subtitles.count < previousSubtitles.count
                ? previousSubtitles.count - subtitleSync.subtitles.count
                : 0
            shiftedSubtitleCount = subtitleSync.outcome == .unchanged ? 0 : 1
            subtitleSyncOutcome = "\(subtitleSync.outcome)"
            speechRangeRemap = applyNLETimelineSpeechRangeRemap(
                previousClips: previousClips,
                updatedClips: result.clips
            )
        }
        logNLESubtitleMutation(
            reason: direction == .shorten ? "clip_trim_ripple" : "clip_trim_sync",
            before: subtitleCountBeforeTrimSync
        )
        self.selectedNLEClipID = result.clipID
        // Pass the pre-trim subtitles so undo restores them (the default would
        // capture the already-recomputed value, losing the subtitle change).
        registerNLETimelineEdit(before: editSnapshotBefore, beforeSubtitles: previousSubtitles)
        refreshNLETimelineUnsavedChanges()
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
        seek(toFrame: focusedFrame, exact: true, clearsSelection: false)
        scheduleNLEMultisourcePlayerRebuild(
            reason: "clip_adjust",
            focusFrame: focusedFrame,
            preservesExistingSpeechRanges: true
        )
        logAutomation(
            "nle_clip_adjusted",
            fields: [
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
