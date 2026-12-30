import Foundation

struct NLEClipDeletionTargetResolution {
    let clip: AISSProjectMappedClip?
    let playheadSyncedClipID: String?
    let resolution: String
}

extension ContentViewModel {
    /// The clip the video panel's delete button will hide, or nil when the button
    /// means "close the video" instead.
    ///
    /// FEAT-027: deleting hides. The clip keeps its frames and only stops being
    /// drawn, so the button has two meanings — hide the focused clip, or close the
    /// video when there is nothing left to hide. "Nothing left" is the drawn count,
    /// not the stored count: a project of one visible clip plus tombstones has one
    /// thing to close and nothing to hide.
    func currentNLEClipHideTarget() -> VideoPlayerClipHideTarget? {
        guard nleTimelineDrawnClips.count > 1 else { return nil }
        guard let clip = focusedNLEClipDeletionTargetResolution().clip else { return nil }
        let trimmedName = clip.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return VideoPlayerClipHideTarget(
            clipID: clip.id,
            clipName: trimmedName.isEmpty ? AppUIStrings.videoPlayerPlaceholderText : trimmedName
        )
    }

    func closeVideoOrHideFocusedNLEClip() {
        if nleTimelineDrawnClips.count <= 1 {
            closeCurrentVideo()
            return
        }
        _ = hideFocusedNLEClip(source: "video_player_close_button")
    }

    @discardableResult
    func hideFocusedNLEClipFromVideoPlayer() -> Bool {
        hideFocusedNLEClip(source: "video_player_clip_delete_button")
    }

    @discardableResult
    private func hideFocusedNLEClip(source: String) -> Bool {
        let target = focusedNLEClipDeletionTargetResolution()
        // Hiding the last visible clip would leave nothing to draw, and the editor
        // has no state for that: `refreshNLETimelinePresentation` refuses a zero
        // length, so the envelope would silently keep the old one. The engine can
        // express an all-hidden project; the editor cannot, so it does not ask.
        guard nleTimelineDrawnClips.count > 1 else {
            logNLEClipVisibilityIgnored(
                source: source,
                target: target,
                status: "single_visible_clip"
            )
            return false
        }
        guard let targetClipID = target.clip?.id else {
            logNLEClipVisibilityIgnored(
                source: source,
                target: target,
                status: "no_selected_or_playhead_synced_clip"
            )
            return false
        }
        return applyNLEClipVisibility(
            .markDeleted(clipID: targetClipID),
            source: source,
            target: target,
            logEvent: "nle_clip_deleted",
            status: "ok"
        )
    }

    /// Shows hidden clip(s) that `hideFocusedNLEClip` hid, at the frames they kept.
    ///
    /// The strip collapses a contiguous run of hidden clips into one marker at
    /// the join they share (`nleTimelineHiddenMarkers`). Tapping that marker
    /// restores the entire collapsed run in one atomic edit and one undo step,
    /// so the footage reconnects cleanly without leaving partial gaps behind.
    @discardableResult
    func restoreHiddenNLEClip(id: String) -> Bool {
        let targetIDs = nleTimelineHiddenMarkers
            .first(where: { $0.clipIDs.contains(id) })?
            .clipIDs ?? [id]
        if targetIDs.count > 1 {
            return restoreHiddenNLEClips(
                ids: targetIDs,
                source: "hidden_clip_marker"
            )
        }
        return applyNLEClipVisibility(
            .restore(clipID: id),
            source: "hidden_clip_marker",
            target: nil,
            logEvent: "nle_clip_restored",
            status: "ok"
        )
    }

    @discardableResult
    private func restoreHiddenNLEClips(
        ids: [String],
        source: String
    ) -> Bool {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        var workingClips = nleTimelineClips
        var lastResult: NLEMulticlipTimelinePlanner.ClipVisibilityResult?
        for clipID in ids {
            guard case let .success(.visibilityChanged(result)) = NLESingleVideoTrackEditor.apply(
                .restore(clipID: clipID),
                to: workingClips,
                timelineFPS: nleTimelinePrimaryFPS
            ) else {
                logNLEClipVisibilityIgnored(
                    source: source,
                    target: nil,
                    status: "visibility_command_rejected"
                )
                return false
            }
            workingClips = result.clips
            lastResult = result
        }
        guard let lastResult else {
            logNLEClipVisibilityIgnored(
                source: source,
                target: nil,
                status: "visibility_command_rejected"
            )
            return false
        }
        let firstRestoredClip = ids.first.flatMap { firstID in
            nleTimelineClips.first(where: { $0.id == firstID })
        }
        let lastRestoredClip = ids.last.flatMap { lastID in
            nleTimelineClips.first(where: { $0.id == lastID })
        }
        let editSnapshotBefore = currentNLETimelineEditSnapshot()
        let subtitlesBefore = subtitles
        let previousClips = nleTimelineClips
        let subtitleCountBefore = subtitles.count
        let speechRangeCountBefore = waveformSpeechRanges.count
        let focusFrameBefore = videoState.currentFrame

        reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: workingClips)
        nleTimelineClips = workingClips
        let drawnClips = nleTimelineDrawnClips
        selectedNLEClipID = ids.first
        registerNLETimelineEdit(before: editSnapshotBefore, beforeSubtitles: subtitlesBefore, linkedEdit: .visibility)
        refreshNLETimelineUnsavedChanges()
        refreshTimelinePrimaryFPS(source: "clip_visibility")
        refreshNLETimelinePresentation(
            focusFrame: focusFrameBefore,
            sourceName: drawnClips.count > 1
                ? "\(drawnClips.count) clips"
                : (drawnClips.first?.displayName ?? videoState.sourceName),
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        publishCurrentCommittedSubtitlePresentationForDrawnTimelineChange()
        scheduleNLEMultisourcePlayerRebuild(
            reason: "clip_restore",
            focusFrame: videoState.currentFrame,
            preservesExistingSpeechRanges: true
        )
        logAutomation(
            "nle_clip_restored",
            fields: [
                "source": .string(source),
                "hidden_clip_id": .string(ids.first ?? ""),
                "restored_clip_count": .int(ids.count),
                "restored_clip_ids": .string(ids.joined(separator: ",")),
                "is_deleted": .bool(false),
                "selected_clip_id_after": .string(selectedNLEClipID ?? ""),
                "playhead_synced_clip_id": .string(""),
                "target_resolution": .string("hidden_clip_marker"),
                "clip_count_after": .int(lastResult.clips.count),
                "visible_clip_count_after": .int(lastResult.visibleVideoClipCount),
                "drawn_clip_count_after": .int(drawnClips.count),
                "focus_frame": .int(videoState.currentFrame),
                "timeline_total_frames": .int(lastResult.timelineTotalFrames),
                "drawn_total_frames": .int(nleTimelineDrawnTotalFrames),
                "hidden_clip_start_frame": .int(firstRestoredClip?.timelineStartFrame ?? 0),
                "hidden_clip_end_frame": .int(lastRestoredClip?.timelineEndFrame ?? 0),
                "subtitle_count_before": .int(subtitleCountBefore),
                "subtitle_count_after": .int(subtitles.count),
                "speech_range_count_before": .int(speechRangeCountBefore),
                "speech_range_count_after": .int(waveformSpeechRanges.count),
                "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "clip_visibility_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "status": .string("ok")
            ]
        )
        return true
    }

    /// The one path that flips a clip's visibility, for both directions.
    ///
    /// Nothing is removed, moved or renumbered, so this deliberately runs **no**
    /// timeline-range cleanup. Cleanup exists to close a gap, and hiding does not
    /// open one; shifting subtitles or speech ranges here would write the shift
    /// into the document and make the restore lossy. What the user sees change is
    /// the drawn timeline, which `refreshNLETimelinePresentation` rebuilds from
    /// the drawn clips, and the composition, which is rebuilt from the same set.
    @discardableResult
    private func applyNLEClipVisibility(
        _ command: NLESingleVideoTrackEditor.Command,
        source: String,
        target: NLEClipDeletionTargetResolution?,
        logEvent: String,
        status: String
    ) -> Bool {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        guard case let .success(.visibilityChanged(result)) = NLESingleVideoTrackEditor.apply(
            command,
            to: nleTimelineClips,
            timelineFPS: nleTimelinePrimaryFPS
        ) else {
            logNLEClipVisibilityIgnored(
                source: source,
                target: target,
                status: "visibility_command_rejected"
            )
            return false
        }

        let hiddenClip = nleTimelineClips.first { $0.id == result.clipID }
        let editSnapshotBefore = currentNLETimelineEditSnapshot()
        let subtitlesBefore = subtitles
        let previousClips = nleTimelineClips
        let subtitleCountBefore = subtitles.count
        let speechRangeCountBefore = waveformSpeechRanges.count
        // The join this clip collapses to, measured before the hide lands. That is
        // not an accident: the hole starts exactly at the clip's own start, so every
        // frame the hide removes lies at or after this position and the position
        // itself does not move. Reading it afterwards would give the same number.
        let collapseFrame = hiddenClip.map {
            nleTimelineDisplay.displayFrame(forTimelineFrame: $0.timelineStartFrame)
        }
        let focusFrameBefore = videoState.currentFrame

        reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: result.clips)
        nleTimelineClips = result.clips
        // Selection cannot stay on a clip the strip no longer draws. It follows the
        // footage that took the hidden clip's place — the clip starting at the join
        // the hide collapsed to, or the last drawn clip when that join is the end.
        let drawnClips = nleTimelineDrawnClips
        if !result.isDeleted {
            // Restoring puts the clip back on the strip, so it becomes the thing
            // the owner is looking at — they tapped the marker to get it.
            selectedNLEClipID = result.clipID
        } else if let collapseFrame,
                  let replacement = NLEMulticlipTimelinePlanner.syncedClipID(
                      at: collapseFrame,
                      in: drawnClips
                  ) {
            selectedNLEClipID = replacement
        } else if !drawnClips.contains(where: { $0.id == selectedNLEClipID }) {
            selectedNLEClipID = drawnClips.last?.id
        }
        registerNLETimelineEdit(before: editSnapshotBefore, beforeSubtitles: subtitlesBefore, linkedEdit: .visibility)
        refreshNLETimelineUnsavedChanges()
        refreshTimelinePrimaryFPS(source: "clip_visibility")
        // The playhead keeps its drawn frame. It is clamped to the new drawn length
        // rather than moved to the join: the owner may have hidden a clip somewhere
        // else entirely, and a viewport that jumps on an unrelated hide is worse
        // than one that stays put while the timeline shortens under it.
        refreshNLETimelinePresentation(
            focusFrame: focusFrameBefore,
            sourceName: drawnClips.count > 1
                ? "\(drawnClips.count) clips"
                : (drawnClips.first?.displayName ?? videoState.sourceName),
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        publishCurrentCommittedSubtitlePresentationForDrawnTimelineChange()
        scheduleNLEMultisourcePlayerRebuild(
            reason: result.isDeleted ? "clip_hide" : "clip_restore",
            focusFrame: videoState.currentFrame,
            preservesExistingSpeechRanges: true
        )
        logAutomation(
            logEvent,
            fields: [
                "source": .string(source),
                "hidden_clip_id": .string(result.clipID),
                "is_deleted": .bool(result.isDeleted),
                "selected_clip_id_after": .string(selectedNLEClipID ?? ""),
                "playhead_synced_clip_id": .string(target?.playheadSyncedClipID ?? ""),
                "target_resolution": .string(target?.resolution ?? "hidden_clip_marker"),
                "clip_count_after": .int(result.clips.count),
                "visible_clip_count_after": .int(result.visibleVideoClipCount),
                "drawn_clip_count_after": .int(drawnClips.count),
                "focus_frame": .int(videoState.currentFrame),
                "timeline_total_frames": .int(result.timelineTotalFrames),
                "drawn_total_frames": .int(nleTimelineDrawnTotalFrames),
                "hidden_clip_start_frame": .int(hiddenClip?.timelineStartFrame ?? 0),
                "hidden_clip_end_frame": .int(hiddenClip?.timelineEndFrame ?? 0),
                // Equal by construction, and logged so a reader can see that a hide
                // did not touch the subtitles rather than having to assume it.
                "subtitle_count_before": .int(subtitleCountBefore),
                "subtitle_count_after": .int(subtitles.count),
                "speech_range_count_before": .int(speechRangeCountBefore),
                "speech_range_count_after": .int(waveformSpeechRanges.count),
                "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "clip_visibility_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "status": .string(status)
            ]
        )
        return true
    }

    private func logNLEClipVisibilityIgnored(
        source: String,
        target: NLEClipDeletionTargetResolution?,
        status: String
    ) {
        logAutomation(
            "nle_clip_visibility_ignored",
            fields: [
                "source": .string(source),
                "selected_clip_id": .string(selectedNLEClipID ?? ""),
                "playhead_synced_clip_id": .string(target?.playheadSyncedClipID ?? ""),
                "target_resolution": .string(target?.resolution ?? "none"),
                "current_frame": .int(videoState.currentFrame),
                "clip_count": .int(nleTimelineClips.count),
                "drawn_clip_count": .int(nleTimelineDrawnClips.count),
                "status": .string(status)
            ]
        )
    }
}
