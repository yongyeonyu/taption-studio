import Foundation

extension ContentViewModel {
    /// Records every mutation of the `subtitles` array from NLE timeline edits so a
    /// captured log pins exactly which path emptied the track (owner C1-1: clip
    /// split/delete "전체 자막이 날라가는" data loss). `real_count` excludes silence
    /// placeholders so a drop to zero real subtitles is unmistakable.
    func logNLESubtitleMutation(reason: String, before: Int) {
        let after = subtitles.count
        let realAfter = subtitles.filter { !$0.isGap }.count
        logAutomation(
            "nle_subtitle_mutation",
            fields: [
                "reason": .string(reason),
                "subtitle_count_before": .int(before),
                "subtitle_count_after": .int(after),
                "real_subtitle_count_after": .int(realAfter),
                "wiped_all": .bool(before > 0 && realAfter == 0),
                "status": .string(before > 0 && realAfter == 0 ? "all_subtitles_cleared" : "ok")
            ]
        )
    }

    func joinSelectedNLEClip(_ direction: NLEMulticlipTimelinePlanner.ClipJoinDirection) -> Bool {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        guard let selectedNLEClipID,
              let result = NLEMulticlipTimelinePlanner.joiningAdjacentClip(
                clipID: selectedNLEClipID,
                direction: direction,
                in: nleTimelineClips,
                timelineFPS: nleTimelinePrimaryFPS
              ) else {
            logAutomation(
                "nle_clip_join_ignored",
                fields: [
                    "clip_id": .string(selectedNLEClipID ?? ""),
                    "direction": .string("\(direction)"),
                    "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "clip_join_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "status": .string("unavailable")
                ]
            )
            return false
        }

        let previousClips = nleTimelineClips
        let editSnapshotBefore = currentNLETimelineEditSnapshot()
        let subtitlesBefore = subtitles
        let speechRangeCountBefore = waveformSpeechRanges.count
        reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: result.clips)
        nleTimelineClips = result.clips
        let speechRangeRemap = applyNLETimelineSpeechRangeRemap(
            previousClips: previousClips,
            updatedClips: result.clips
        )
        self.selectedNLEClipID = result.keptClipID
        registerNLETimelineEdit(before: editSnapshotBefore, beforeSubtitles: subtitlesBefore)
        refreshNLETimelineUnsavedChanges()
        let focusedFrame = min(
            max(videoState.currentFrame, result.timelineStartFrame),
            max(result.timelineStartFrame, result.timelineEndFrame - 1)
        )
        refreshNLETimelinePresentation(
            focusFrame: focusedFrame,
            sourceName: result.clips.first(where: { $0.id == result.keptClipID })?.displayName ?? videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        seek(toFrame: focusedFrame, exact: true, clearsSelection: false)
        scheduleNLEMultisourcePlayerRebuild(
            reason: "clip_join",
            focusFrame: focusedFrame,
            preservesExistingSpeechRanges: true
        )
        logAutomation(
            "nle_clip_joined",
            fields: [
                "kept_clip_id": .string(result.keptClipID),
                "removed_clip_id": .string(result.removedClipID),
                "left_clip_id": .string(result.leftClipID),
                "right_clip_id": .string(result.rightClipID),
                "direction": .string("\(direction)"),
                "timeline_start_frame": .int(result.timelineStartFrame),
                "timeline_end_frame": .int(result.timelineEndFrame),
                "timeline_total_frames": .int(result.timelineTotalFrames),
                "vad_reused": .bool(true),
                "speech_range_count_before": .int(speechRangeCountBefore),
                "speech_range_count_after": .int(waveformSpeechRanges.count),
                "deleted_speech_range_count": .int(speechRangeRemap.removedSpeechRangeCount),
                "shifted_speech_range_count": .int(speechRangeRemap.shiftedSpeechRangeCount),
                "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "clip_join_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "status": .string("ok")
            ]
        )
        return true
    }

    @discardableResult
    func joinNLEClipBoundaryNearFrame(
        _ frame: Int,
        toleranceFrames: Int,
        source: String
    ) -> Bool {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        guard let target = NLEMulticlipTimelinePlanner.nearestJoinableClipBoundaryTarget(
            atFrame: frame,
            toleranceFrames: toleranceFrames,
            in: nleTimelineClips,
            timelineFPS: nleTimelinePrimaryFPS
        ) else {
            // Owner (07-18, log 00:59): distinguish "no boundary in reach"
            // from "boundary exists but is not heal-joinable" (independent
            // import seam / source gap) — the log previously collapsed both
            // into one reason, and the user saw a silent no-op.
            // Review B8: a "boundary" is a SEAM (some clip ends exactly
            // where another starts) — outer edges / gap edges / frame 0 are
            // not seams, and counting them fired the not-joinable toast on
            // single-clip timelines and at the timeline start.
            let videoClips = nleTimelineClips
                .filter { $0.kind == .video || $0.timelineTrackType == "video" }
            let clipStartFrames = Set(videoClips.map { $0.timelineStartFrame })
            let seamFrames = Set(
                videoClips.map { $0.timelineEndFrame }.filter { clipStartFrames.contains($0) }
            )
            let nearestBoundary = seamFrames.min { abs($0 - frame) < abs($1 - frame) }
            let nearestDistance = nearestBoundary.map { abs($0 - frame) }
            let boundaryInReach = (nearestDistance ?? Int.max) <= max(0, toleranceFrames)
            let blockReason = boundaryInReach
                ? "non_joinable_boundary"
                : "no_boundary_in_tolerance"
            if boundaryInReach {
                statusMessage = AppUIStrings.clipBoundaryNotJoinableMessage
            }
            logAutomation(
                "nle_clip_boundary_join_ignored",
                fields: [
                    "source": .string(source),
                    "playhead_frame": .int(frame),
                    "tolerance_frames": .int(max(0, toleranceFrames)),
                    "selected_clip_id": .string(selectedNLEClipID ?? ""),
                    "ignore_reason": .string("no_joinable_cut_boundary_near_playhead"),
                    "join_block_reason": .string(blockReason),
                    "nearest_boundary_frame": .int(nearestBoundary ?? -1),
                    "nearest_boundary_distance_frames": .int(nearestDistance ?? -1),
                    "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "clip_boundary_join_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "status": .string("unavailable")
                ]
            )
            return false
        }

        selectedNLEClipID = target.selectedClipID
        let didJoin = joinSelectedNLEClip(target.joinDirection)
        logAutomation(
            didJoin ? "nle_clip_boundary_joined" : "nle_clip_boundary_join_ignored",
            fields: [
                "source": .string(source),
                "playhead_frame": .int(frame),
                "boundary_frame": .int(target.boundaryFrame),
                "boundary_distance_frames": .int(target.frameDistance),
                "tolerance_frames": .int(max(0, toleranceFrames)),
                "selected_clip_id": .string(target.selectedClipID),
                "left_clip_id": .string(target.leftClipID),
                "right_clip_id": .string(target.rightClipID),
                "edge": .string("\(target.edge)"),
                "join_direction": .string("\(target.joinDirection)"),
                "ignore_reason": .string(didJoin ? "" : "join_failed"),
                "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "clip_boundary_join_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "status": .string(didJoin ? "ok" : "unavailable")
            ]
        )
        return didJoin
    }

}
