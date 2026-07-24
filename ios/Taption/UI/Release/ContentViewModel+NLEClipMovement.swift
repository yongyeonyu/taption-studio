import Foundation

extension ContentViewModel {
    @discardableResult
    func moveSelectedNLEClip(_ direction: NLEMulticlipTimelinePlanner.ClipMoveDirection) -> Bool {
        guard let selectedNLEClipID else {
            logNLEClipMoveIgnored(
                clipID: "",
                direction: "\(direction)",
                targetIndex: nil,
                startedAt: ProcessInfo.processInfo.systemUptime
            )
            return false
        }
        return applyNLEClipMove(
            clipID: selectedNLEClipID,
            command: .move(clipID: selectedNLEClipID, direction: direction),
            requestedDirection: "\(direction)",
            requestedTargetIndex: nil
        )
    }

    /// Direct drag/drop entry point. The dragged clip need not already be
    /// selected; selection, subtitle/speech remap, undo registration and the
    /// player rebuild all land in this single release commit.
    @discardableResult
    func moveNLEClip(_ clipID: String, toSameTrackIndex targetIndex: Int) -> Bool {
        applyNLEClipMove(
            clipID: clipID,
            command: .moveToIndex(clipID: clipID, sameTrackIndex: targetIndex),
            requestedDirection: "drop",
            requestedTargetIndex: targetIndex
        )
    }

    private func applyNLEClipMove(
        clipID: String,
        command: NLESingleVideoTrackEditor.Command,
        requestedDirection: String,
        requestedTargetIndex: Int?
    ) -> Bool {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        guard case let .success(.moved(result)) = NLESingleVideoTrackEditor.apply(
                command,
                to: nleTimelineClips,
                timelineFPS: nleTimelinePrimaryFPS
              ) else {
            logNLEClipMoveIgnored(
                clipID: clipID,
                direction: requestedDirection,
                targetIndex: requestedTargetIndex,
                startedAt: operationStartedAt
            )
            return false
        }

        let editSnapshotBefore = currentNLETimelineEditSnapshot()
        let previousClips = nleTimelineClips
        let subtitlesBefore = subtitles
        let speechRangeCountBefore = waveformSpeechRanges.count
        reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: result.clips)
        nleTimelineClips = result.clips
        let speechRangeRemap = applyNLETimelineSpeechRangeRemap(
            previousClips: previousClips,
            updatedClips: result.clips
        )
        // Same source-anchored re-derivation as the trim path: a reordered clip
        // carries the subtitles covering its source content to its new timeline
        // position (previously only speech ranges were remapped, leaving the
        // subtitle track stale after a move).
        let subtitleCountBeforeMoveSync = subtitles.count
        subtitles = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previousClips,
            updatedClips: result.clips,
            subtitles: subtitlesBefore,
            fps: nleTimelinePrimaryFPS
        )
        logNLESubtitleMutation(reason: "clip_move_sync", before: subtitleCountBeforeMoveSync)
        self.selectedNLEClipID = result.movedClipID
        // Pass the pre-move subtitles so undo restores them alongside the clips.
        registerNLETimelineEdit(before: editSnapshotBefore, beforeSubtitles: subtitlesBefore)
        refreshNLETimelineUnsavedChanges()
        let focusedFrame = result.timelineStartFrame
        refreshNLETimelinePresentation(
            focusFrame: focusedFrame,
            sourceName: result.clips.first(where: { $0.id == result.movedClipID })?.displayName ?? videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        seek(toFrame: focusedFrame, exact: true, clearsSelection: false)
        scheduleNLEMultisourcePlayerRebuild(
            reason: "clip_move",
            focusFrame: focusedFrame,
            preservesExistingSpeechRanges: true
        )
        logAutomation(
            "nle_clip_moved",
            fields: [
                "clip_id": .string(result.movedClipID),
                "moved_clip_id": .string(result.movedClipID),
                "displaced_clip_id": .string(result.displacedClipID),
                "direction": .string("\(result.direction)"),
                "from_index": .int(result.fromIndex),
                "to_index": .int(result.toIndex),
                "timeline_start_frame": .int(result.timelineStartFrame),
                "timeline_end_frame": .int(result.timelineEndFrame),
                "timeline_total_frames": .int(result.timelineTotalFrames),
                "clip_count_after": .int(nleTimelineClips.count),
                "vad_reused": .bool(true),
                "speech_range_count_before": .int(speechRangeCountBefore),
                "speech_range_count_after": .int(waveformSpeechRanges.count),
                "deleted_speech_range_count": .int(speechRangeRemap.removedSpeechRangeCount),
                "shifted_speech_range_count": .int(speechRangeRemap.shiftedSpeechRangeCount),
                "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "clip_move_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "status": .string("ok")
            ]
        )
        return true
    }

    private func logNLEClipMoveIgnored(
        clipID: String,
        direction: String,
        targetIndex: Int?,
        startedAt: TimeInterval
    ) {
        var fields: [String: AutomationLogValue] = [
            "clip_id": .string(clipID),
            "direction": .string(direction),
            "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: startedAt)),
            "clip_move_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: startedAt)),
            "status": .string("unavailable")
        ]
        if let targetIndex {
            fields["to_index"] = .int(targetIndex)
        }
        logAutomation("nle_clip_move_ignored", fields: fields)
    }
}
