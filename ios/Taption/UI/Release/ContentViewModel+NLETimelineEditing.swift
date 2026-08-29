import Foundation
import TaptionCoreEngine

extension ContentViewModel {
    func currentNLETimelineEditSnapshot() -> NLETimelineEditSnapshot {
        NLETimelineEditSnapshot(
            nleTimelineClips: nleTimelineClips,
            timelineFillerState: timelineFillerState,
            nleClipTransitions: nleClipTransitions,
            nleClipTransitionDetails: nleClipTransitionDetails,
            nleClipTransitionSubtitleAdjustments:
                nleClipTransitionSubtitleAdjustmentByPair.values.sorted {
                    if $0.pair.leftClipID != $1.pair.leftClipID {
                        return $0.pair.leftClipID < $1.pair.leftClipID
                    }
                    return $0.pair.rightClipID < $1.pair.rightClipID
                },
            selectedNLEClipID: selectedNLEClipID,
            nleTimelinePrimaryFPS: nleTimelinePrimaryFPS,
            waveformSpeechRanges: waveformSpeechRanges,
            cutBoundaries: currentProjectCutBoundariesForPersistence(),
            markers: currentProjectMarkersForPersistence()
        )
    }

    func restoreNLETimelineEditSnapshot(
        _ snapshot: NLETimelineEditSnapshot,
        reason: String,
        restoresPlayback: Bool = true
    ) {
        guard let transitionDetailsByPair = NLEClipTransitionDetailsResolver
            .validatedIndex(
                snapshot.nleClipTransitionDetails,
                matching: snapshot.nleClipTransitions
            ) else {
            logAutomation(
                "nle_timeline_snapshot_restore_refused",
                fields: [
                    "reason": .string("invalid_transition_details"),
                    "status": .string("refused")
                ]
            )
            return
        }
        // Undo/redo restores document and clip topology, not transport intent.
        // Preserve the frame the owner is currently inspecting instead of
        // jumping forward/back to the restored selected clip's start.
        let preservedPlayheadFrame = videoState.currentFrame
        let previousClips = nleTimelineClips
        nleTimelinePrimaryFPS = FrameClockSync.normalizeFPS(snapshot.nleTimelinePrimaryFPS)
        reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: snapshot.nleTimelineClips)
        timelineFillerState = snapshot.timelineFillerState
        nleTimelineClips = snapshot.nleTimelineClips
        nleClipTransitions = snapshot.nleClipTransitions
        nleClipTransitionDetailsByPair = transitionDetailsByPair
        nleClipTransitionSubtitleAdjustmentByPair = Dictionary(
            snapshot.nleClipTransitionSubtitleAdjustments.map {
                ($0.pair, $0)
            },
            uniquingKeysWith: { first, _ in first }
        )
        selectedNLEClipID = snapshot.selectedNLEClipID
        waveformSpeechRanges = snapshot.waveformSpeechRanges
        resetWaveformSpeechRegionDisplayProgress()
        waveformSpeechRegionLoadState = snapshot.waveformSpeechRanges.isEmpty
            ? .idle
            : .loaded(
                requestID: UUID(),
                rangeCount: snapshot.waveformSpeechRanges.count,
                detectorLabel: "Reused VAD"
            )
        let restoredTotalFrames = NLEClipTransitionEngineAdapter.projection(
            clips: snapshot.nleTimelineClips,
            transitions: snapshot.nleClipTransitions,
            detailsByPair: transitionDetailsByPair
        ).totalFrames
        let restoredProjectTotalFrames = max(
            restoredTotalFrames,
            snapshot.timelineFillerState.totalFrames
        )
        let focusFrame = min(max(0, preservedPlayheadFrame), restoredProjectTotalFrames)
        refreshNLETimelineUnsavedChanges()
        refreshNLETimelinePresentation(
            focusFrame: focusFrame,
            sourceName: snapshot.selectedNLEClipID.flatMap { clipID in
                snapshot.nleTimelineClips.first(where: { $0.id == clipID })?.displayName
            } ?? videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        timelineCutBoundaryCandidates = TimelineCutBoundaryCandidateStore.projectMetadata(
            clips: snapshot.nleTimelineClips,
            cutBoundaries: snapshot.cutBoundaries,
            totalFrames: max(
                snapshot.timelineFillerState.totalFrames,
                snapshot.nleTimelineClips.map(\.timelineEndFrame).max() ?? 0,
                snapshot.cutBoundaries.map(\.frame).max() ?? 0
            )
        )
        applyLoadedProjectMarkers(snapshot.markers)
        if restoresPlayback {
            seek(toFrame: focusFrame, exact: true, clearsSelection: false)
            scheduleNLEMultisourcePlayerRebuild(
                reason: reason,
                focusFrame: focusFrame,
                preservesExistingSpeechRanges: true
            )
        }
    }

    func focusedNLEClipDeletionTargetResolution() -> NLEClipDeletionTargetResolution {
        let selectedClipIsValid = selectedNLEClipID.map { selectedID in
            nleTimelineClips.contains { $0.id == selectedID }
        } ?? false
        let playheadSyncedClipID = NLEMulticlipTimelinePlanner.syncedClipID(
            at: videoState.currentFrame,
            in: nleTimelineClips
        )
        let targetClipID = selectedClipIsValid ? selectedNLEClipID : playheadSyncedClipID
        let resolution = selectedClipIsValid
            ? "selected_clip"
            : (playheadSyncedClipID == nil ? "none" : "playhead_synced_clip")
        return NLEClipDeletionTargetResolution(
            clip: targetClipID.flatMap { id in
                nleTimelineClips.first(where: { $0.id == id })
            },
            playheadSyncedClipID: playheadSyncedClipID,
            resolution: resolution
        )
    }

    func nleTimelineDeletionTiming(for clip: AISSProjectMappedClip) -> NLETimelineDeletionTiming {
        let fps = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let startTime = FrameClockSync.time(for: max(0, clip.timelineStartFrame), fps: fps)
        let endTime = FrameClockSync.time(
            for: max(clip.timelineStartFrame, clip.timelineEndFrame),
            fps: fps
        )
        let duration = max(0, endTime - startTime)
        return NLETimelineDeletionTiming(start: startTime, end: endTime, duration: duration)
    }

    @discardableResult
    func applyNLESelectedClipGapSnapCleanup(
        gapStartTime: TimeInterval,
        gapEndTime: TimeInterval,
        selectedOriginalStartTime: TimeInterval,
        selectedOriginalEndTime: TimeInterval,
        removedDuration: TimeInterval
    ) -> NLETimelineGapCleanupResult {
        let subtitleResult = recalculatedSubtitlesAfterClosingSelectedClipGap(
            gapStartTime: gapStartTime,
            gapEndTime: gapEndTime,
            selectedOriginalStartTime: selectedOriginalStartTime,
            selectedOriginalEndTime: selectedOriginalEndTime,
            removedDuration: removedDuration,
            from: subtitles
        )
        let speechRangeResult = recalculatedSpeechRangesAfterClosingSelectedClipGap(
            gapStartTime: gapStartTime,
            gapEndTime: gapEndTime,
            selectedOriginalStartTime: selectedOriginalStartTime,
            selectedOriginalEndTime: selectedOriginalEndTime,
            removedDuration: removedDuration,
            from: waveformSpeechRanges
        )
        let subtitleCountBeforeGapClose = subtitles.count
        subtitles = subtitleResult.segments
        logNLESubtitleMutation(reason: "selected_clip_gap_close", before: subtitleCountBeforeGapClose)
        if let selectedSubtitleID,
           !subtitles.contains(where: { $0.id == selectedSubtitleID }) {
            self.selectedSubtitleID = nil
        }
        waveformSpeechRanges = speechRangeResult.ranges
        waveformSpeechRegionLoadState = waveformSpeechRanges.isEmpty
            ? .idle
            : .loaded(
                requestID: UUID(),
                rangeCount: waveformSpeechRanges.count,
                detectorLabel: "Reused VAD"
            )
        return NLETimelineGapCleanupResult(
            removedRealSubtitleCount: subtitleResult.removedRealSubtitleCount,
            shiftedSubtitleCount: subtitleResult.shiftedSubtitleCount,
            removedSpeechRangeCount: speechRangeResult.removedSpeechRangeCount,
            shiftedSpeechRangeCount: speechRangeResult.shiftedSpeechRangeCount
        )
    }

    func recalculatedSubtitlesAfterClosingSelectedClipGap(
        gapStartTime: TimeInterval,
        gapEndTime: TimeInterval,
        selectedOriginalStartTime: TimeInterval,
        selectedOriginalEndTime: TimeInterval,
        removedDuration: TimeInterval,
        from currentSubtitles: [SubtitleSegment]
    ) -> (segments: [SubtitleSegment], removedRealSubtitleCount: Int, shiftedSubtitleCount: Int) {
        guard gapEndTime > gapStartTime, removedDuration > 0 else {
            return (currentSubtitles, 0, 0)
        }
        var updated: [SubtitleSegment] = []
        updated.reserveCapacity(currentSubtitles.count)
        var removedRealSubtitleCount = 0
        var shiftedSubtitleCount = 0
        // Ripple surviving subtitles in the frame domain so the gap-close shift
        // lands on the clip frame grid instead of preserving sub-frame offsets.
        let fps = canvasVideoState.normalizedFPS
        let removedFrames = FrameClockSync.frame(for: removedDuration, fps: fps, mode: .nearest)
        for segment in currentSubtitles {
            if segment.end > gapStartTime, segment.start < gapEndTime {
                if !segment.isGap {
                    removedRealSubtitleCount += 1
                }
                continue
            }
            if segment.start >= selectedOriginalStartTime,
               segment.end <= selectedOriginalEndTime {
                let shiftedStartFrame = max(0, FrameClockSync.frame(for: segment.start, fps: fps, mode: .nearest) - removedFrames)
                let shiftedEndFrame = max(shiftedStartFrame + 1, FrameClockSync.frame(for: segment.end, fps: fps, mode: .nearest) - removedFrames)
                updated.append(segment.updatingTiming(startFrame: shiftedStartFrame, endFrame: shiftedEndFrame, fps: fps))
                shiftedSubtitleCount += 1
            } else {
                updated.append(segment)
            }
        }
        return (
            SubtitleTimelineRows.renumber(updated),
            removedRealSubtitleCount,
            shiftedSubtitleCount
        )
    }

    func recalculatedSpeechRangesAfterClosingSelectedClipGap(
        gapStartTime: TimeInterval,
        gapEndTime: TimeInterval,
        selectedOriginalStartTime: TimeInterval,
        selectedOriginalEndTime: TimeInterval,
        removedDuration: TimeInterval,
        from currentRanges: [WaveformSpeechRange]
    ) -> (ranges: [WaveformSpeechRange], removedSpeechRangeCount: Int, shiftedSpeechRangeCount: Int) {
        guard gapEndTime > gapStartTime, removedDuration > 0 else {
            return (currentRanges, 0, 0)
        }
        var updated: [WaveformSpeechRange] = []
        updated.reserveCapacity(currentRanges.count)
        var removedSpeechRangeCount = 0
        var shiftedSpeechRangeCount = 0
        for range in currentRanges {
            if range.end > gapStartTime, range.start < gapEndTime {
                removedSpeechRangeCount += 1
                continue
            }
            if range.start >= selectedOriginalStartTime,
               range.end <= selectedOriginalEndTime {
                updated.append(
                    WaveformSpeechRange(
                        start: range.start - removedDuration,
                        end: range.end - removedDuration
                    )
                )
                shiftedSpeechRangeCount += 1
            } else {
                updated.append(range)
            }
        }
        return (updated, removedSpeechRangeCount, shiftedSpeechRangeCount)
    }

    @discardableResult
    func closeSelectedNLEClipPreviousGap(source: String) -> Bool {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        guard let selectedNLEClipID,
              let result = NLEMulticlipTimelinePlanner.snappingClipToPreviousGap(
                clipID: selectedNLEClipID,
                in: nleTimelineClips,
                timelineFPS: nleTimelinePrimaryFPS
              ) else {
            logAutomation(
                "nle_clip_gap_snap_ignored",
                fields: [
                    "source": .string(source),
                    "clip_id": .string(selectedNLEClipID ?? ""),
                    "clip_count": .int(nleTimelineClips.count),
                    "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "clip_gap_snap_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "status": .string("unavailable")
                ]
            )
            return false
        }

        let fps = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let gapStartTime = FrameClockSync.time(for: result.removedGapStartFrame, fps: fps)
        let gapEndTime = FrameClockSync.time(for: result.removedGapEndFrame, fps: fps)
        let selectedOriginalStartTime = FrameClockSync.time(for: result.originalTimelineStartFrame, fps: fps)
        let selectedOriginalEndTime = FrameClockSync.time(for: result.originalTimelineEndFrame, fps: fps)
        let removedDuration = max(0, gapEndTime - gapStartTime)
        let editSnapshotBefore = currentNLETimelineEditSnapshot()
        let subtitlesBefore = subtitles
        let previousClips = nleTimelineClips
        let subtitleCountBefore = subtitles.count
        let speechRangeCountBefore = waveformSpeechRanges.count
        let cleanup = applyNLESelectedClipGapSnapCleanup(
            gapStartTime: gapStartTime,
            gapEndTime: gapEndTime,
            selectedOriginalStartTime: selectedOriginalStartTime,
            selectedOriginalEndTime: selectedOriginalEndTime,
            removedDuration: removedDuration
        )
        reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: result.clips)
        nleTimelineClips = result.clips
        self.selectedNLEClipID = result.clipID
        registerNLETimelineEdit(before: editSnapshotBefore, beforeSubtitles: subtitlesBefore)
        refreshNLETimelineUnsavedChanges()
        refreshNLETimelinePresentation(
            focusFrame: result.timelineStartFrame,
            sourceName: result.clips.first(where: { $0.id == result.clipID })?.displayName ?? videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        seek(toFrame: result.timelineStartFrame, exact: true, clearsSelection: false)
        scheduleNLEMultisourcePlayerRebuild(
            reason: "clip_gap_snap",
            focusFrame: result.timelineStartFrame,
            preservesExistingSpeechRanges: true
        )
        logAutomation(
            "nle_clip_gap_snapped",
            fields: [
                "source": .string(source),
                "clip_id": .string(result.clipID),
                "previous_clip_id": .string(result.previousClipID),
                "removed_gap_start_frame": .int(result.removedGapStartFrame),
                "removed_gap_end_frame": .int(result.removedGapEndFrame),
                "removed_gap_frame_count": .int(result.removedGapFrameCount),
                "removed_duration_ms": .int(max(0, Int((removedDuration * 1000).rounded()))),
                "original_timeline_start_frame": .int(result.originalTimelineStartFrame),
                "original_timeline_end_frame": .int(result.originalTimelineEndFrame),
                "timeline_start_frame": .int(result.timelineStartFrame),
                "timeline_end_frame": .int(result.timelineEndFrame),
                "timeline_total_frames": .int(result.timelineTotalFrames),
                "subtitle_count_before": .int(subtitleCountBefore),
                "subtitle_count_after": .int(subtitles.count),
                "deleted_subtitle_count": .int(cleanup.removedRealSubtitleCount),
                "shifted_subtitle_count": .int(cleanup.shiftedSubtitleCount),
                "speech_range_count_before": .int(speechRangeCountBefore),
                "speech_range_count_after": .int(waveformSpeechRanges.count),
                "deleted_speech_range_count": .int(cleanup.removedSpeechRangeCount),
                "shifted_speech_range_count": .int(cleanup.shiftedSpeechRangeCount),
                "vad_reused": .bool(true),
                "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "clip_gap_snap_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "status": .string("ok")
            ]
        )
        return true
    }

}
