import Foundation

struct NLEClipDeletionTargetResolution {
    let clip: AISSProjectMappedClip?
    let playheadSyncedClipID: String?
    let resolution: String
}

struct NLETimelineDeletionTiming {
    let start: TimeInterval
    let end: TimeInterval
    let duration: TimeInterval
}

struct NLETimelineGapCleanupResult {
    let removedRealSubtitleCount: Int
    let shiftedSubtitleCount: Int
    let removedSpeechRangeCount: Int
    let shiftedSpeechRangeCount: Int
}

extension ContentViewModel {
    func currentNLEClipDeletionConfirmation() -> VideoPlayerClipDeletionConfirmation? {
        guard nleTimelineClips.count > 1 else { return nil }
        let target = focusedNLEClipDeletionTargetResolution()
        guard let targetClip = target.clip else { return nil }
        let timing = nleTimelineDeletionTiming(for: targetClip)
        let cleanup = nleTimelineGapCleanupPreview(
            deletingStartTime: timing.start,
            deletingEndTime: timing.end,
            removedDuration: timing.duration
        )
        return VideoPlayerClipDeletionConfirmation(
            clipID: targetClip.id,
            clipName: targetClip.displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? AppUIStrings.videoPlayerPlaceholderText
                : targetClip.displayName,
            removedDurationSeconds: timing.duration,
            subtitleCleanupCount: cleanup.removedRealSubtitleCount,
            speechRangeCleanupCount: cleanup.removedSpeechRangeCount
        )
    }

    func closeVideoOrDeleteFocusedNLEClip() {
        if nleTimelineClips.count <= 1 {
            closeCurrentVideo()
            return
        }
        _ = deleteFocusedNLEClip(source: "video_player_close_button")
    }

    @discardableResult
    func deleteFocusedNLEClipFromVideoPlayer() -> Bool {
        deleteFocusedNLEClip(source: "video_player_clip_delete_button")
    }

    @discardableResult
    private func deleteFocusedNLEClip(source: String) -> Bool {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        guard nleTimelineClips.count > 1 else {
            logAutomation(
                "nle_clip_delete_ignored",
                fields: [
                    "source": .string(source),
                    "selected_clip_id": .string(selectedNLEClipID ?? ""),
                    "playhead_synced_clip_id": .string(""),
                    "target_resolution": .string("none"),
                    "current_frame": .int(videoState.currentFrame),
                    "clip_count": .int(nleTimelineClips.count),
                    "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "clip_delete_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "status": .string("single_clip_or_no_multiclip_target")
                ]
            )
            return false
        }
        let target = focusedNLEClipDeletionTargetResolution()
        guard let targetClipID = target.clip?.id,
              case let .success(.deleted(result)) = NLESingleVideoTrackEditor.apply(
                .delete(clipID: targetClipID),
                to: nleTimelineClips,
                timelineFPS: nleTimelinePrimaryFPS
              ) else {
            logAutomation(
                "nle_clip_delete_ignored",
                fields: [
                    "source": .string(source),
                    "selected_clip_id": .string(selectedNLEClipID ?? ""),
                    "playhead_synced_clip_id": .string(target.playheadSyncedClipID ?? ""),
                    "target_resolution": .string(target.resolution),
                    "current_frame": .int(videoState.currentFrame),
                    "clip_count": .int(nleTimelineClips.count),
                    "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "clip_delete_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "status": .string("no_selected_or_playhead_synced_clip")
                ]
            )
            return false
        }

        guard let deletedClip = nleTimelineClips.first(where: { $0.id == result.deletedClipID }) else {
            return false
        }
        let editSnapshotBefore = currentNLETimelineEditSnapshot()
        let subtitlesBefore = subtitles
        let previousClips = nleTimelineClips
        let speechRangeCountBefore = waveformSpeechRanges.count
        let subtitleCountBefore = subtitles.count
        let timing = nleTimelineDeletionTiming(for: deletedClip)
        let cleanup = applyNLETimelineGapCleanup(
            deletingStartTime: timing.start,
            deletingEndTime: timing.end,
            removedDuration: timing.duration
        )
        reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: result.clips)
        nleTimelineClips = result.clips
        selectedNLEClipID = result.focusedClipID
        registerNLETimelineEdit(before: editSnapshotBefore, beforeSubtitles: subtitlesBefore)
        refreshNLETimelineUnsavedChanges()
        // Owner O1: re-derive the canvas from the remaining highest clip.
        recomputeAutoCanvasResolution(source: "clip_delete", postsStatus: true)
        refreshNLETimelinePresentation(
            focusFrame: result.focusFrame,
            sourceName: result.focusedClipID.flatMap { id in
                result.clips.first(where: { $0.id == id })?.displayName
            } ?? videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        if result.timelineTotalFrames > 0 {
            seek(toFrame: result.focusFrame, exact: true, clearsSelection: false)
        }
        scheduleNLEMultisourcePlayerRebuild(
            reason: "clip_delete",
            focusFrame: result.focusFrame,
            preservesExistingSpeechRanges: true
        )
        logAutomation(
            "nle_clip_deleted",
            fields: [
                "source": .string(source),
                "deleted_clip_id": .string(result.deletedClipID),
                "selected_clip_id_after": .string(selectedNLEClipID ?? ""),
                "playhead_synced_clip_id": .string(target.playheadSyncedClipID ?? ""),
                "target_resolution": .string(target.resolution),
                "clip_count_after": .int(nleTimelineClips.count),
                "focus_frame": .int(result.focusFrame),
                "timeline_total_frames": .int(result.timelineTotalFrames),
                "deleted_clip_start_frame": .int(deletedClip.timelineStartFrame),
                "deleted_clip_end_frame": .int(deletedClip.timelineEndFrame),
                "removed_duration_ms": .int(max(0, Int((timing.duration * 1000).rounded()))),
                "subtitle_count_before": .int(subtitleCountBefore),
                "subtitle_count_after": .int(subtitles.count),
                "deleted_subtitle_count": .int(cleanup.removedRealSubtitleCount),
                "shifted_subtitle_count": .int(cleanup.shiftedSubtitleCount),
                "speech_range_count_before": .int(speechRangeCountBefore),
                "speech_range_count_after": .int(waveformSpeechRanges.count),
                "deleted_speech_range_count": .int(cleanup.removedSpeechRangeCount),
                "shifted_speech_range_count": .int(cleanup.shiftedSpeechRangeCount),
                "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "clip_delete_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "status": .string("ok")
            ]
        )
        return true
    }
}
