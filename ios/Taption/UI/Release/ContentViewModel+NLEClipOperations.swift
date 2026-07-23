import Foundation

extension ContentViewModel {
    @discardableResult
    func mergeNLEClipProposal(_ proposal: NLEMulticlipTimelinePlanner.ClipMergeProposal) -> Bool {
        guard proposal.clipID == selectedNLEClipID, proposal.allowsMerge else {
            logAutomation(
                "nle_clip_merge_proposal_ignored",
                fields: [
                    "clip_id": .string(proposal.clipID),
                    "covered_clip_id": .string(proposal.coveredClipID),
                    "action": .string("merge"),
                    "status": .string("unavailable")
                ]
            )
            return false
        }
        let didJoin = joinSelectedNLEClip(proposal.joinDirection)
        if didJoin {
            logAutomation(
                "nle_clip_merge_proposal_merged",
                fields: nleClipMergeProposalFields(proposal, action: "merge", status: "ok")
            )
        }
        return didJoin
    }

    @discardableResult
    func overwriteNLEClipProposal(_ proposal: NLEMulticlipTimelinePlanner.ClipMergeProposal) -> Bool {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        guard proposal.clipID == selectedNLEClipID,
              let result = NLEMulticlipTimelinePlanner.overwritingClip(
                proposal: proposal,
                in: nleTimelineClips,
                timelineFPS: nleTimelinePrimaryFPS
              ) else {
            logAutomation(
                "nle_clip_overwrite_ignored",
                fields: nleClipMergeProposalFields(
                    proposal,
                    action: "overwrite",
                    status: "unavailable",
                    startedAt: operationStartedAt
                )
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
        let subtitleCountBeforeOverwriteSync = subtitles.count
        subtitles = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previousClips,
            updatedClips: result.clips,
            subtitles: subtitlesBefore,
            fps: nleTimelinePrimaryFPS
        )
        logNLESubtitleMutation(
            reason: "clip_overwrite_sync",
            before: subtitleCountBeforeOverwriteSync
        )
        selectedNLEClipID = result.keptClipID
        registerNLETimelineEdit(before: editSnapshotBefore, beforeSubtitles: subtitlesBefore)
        refreshNLETimelineUnsavedChanges()
        let focusedFrame = min(
            max(videoState.currentFrame, result.proposedStartFrame),
            max(result.proposedStartFrame, result.proposedEndFrame - 1)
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
            reason: "clip_overwrite",
            focusFrame: focusedFrame,
            preservesExistingSpeechRanges: true
        )
        var fields = nleClipMergeProposalFields(
            proposal,
            action: "overwrite",
            status: "ok",
            startedAt: operationStartedAt
        )
        fields["kept_clip_id"] = .string(result.keptClipID)
        fields["removed_clip_id"] = .string(result.removedClipID)
        fields["timeline_total_frames"] = .int(result.timelineTotalFrames)
        fields["clip_count_after"] = .int(nleTimelineClips.count)
        fields["vad_reused"] = .bool(true)
        fields["speech_range_count_before"] = .int(speechRangeCountBefore)
        fields["speech_range_count_after"] = .int(waveformSpeechRanges.count)
        fields["deleted_speech_range_count"] = .int(speechRangeRemap.removedSpeechRangeCount)
        fields["shifted_speech_range_count"] = .int(speechRangeRemap.shiftedSpeechRangeCount)
        logAutomation("nle_clip_overwrite_applied", fields: fields)
        return true
    }

    @discardableResult
    func deleteNLEClipMergeProposal(_ proposal: NLEMulticlipTimelinePlanner.ClipMergeProposal) -> Bool {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        guard proposal.clipID == selectedNLEClipID,
              let result = NLEMulticlipTimelinePlanner.deletingClip(
            targetClipID: proposal.coveredClipID,
            from: nleTimelineClips,
            timelineFPS: nleTimelinePrimaryFPS
        ) else {
            logAutomation(
                "nle_clip_merge_proposal_delete_ignored",
                fields: nleClipMergeProposalFields(
                    proposal,
                    action: "delete",
                    status: "unavailable",
                    startedAt: operationStartedAt
                )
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
        // Same source-anchored re-derivation as the trim path: deleting the
        // covered clip ripples later clips left, so subtitles must follow the
        // source content they cover (previously only speech ranges moved).
        let subtitleCountBeforeMergeDeleteSync = subtitles.count
        subtitles = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previousClips,
            updatedClips: result.clips,
            subtitles: subtitlesBefore,
            fps: nleTimelinePrimaryFPS
        )
        logNLESubtitleMutation(
            reason: "clip_merge_proposal_delete_sync",
            before: subtitleCountBeforeMergeDeleteSync
        )
        selectedNLEClipID = result.clips.contains { $0.id == proposal.keepClipID }
            ? proposal.keepClipID
            : result.focusedClipID
        // Pass the pre-delete subtitles so undo restores them alongside the clips.
        registerNLETimelineEdit(before: editSnapshotBefore, beforeSubtitles: subtitlesBefore)
        refreshNLETimelineUnsavedChanges()
        let focusFrame = selectedNLEClipID
            .flatMap { id in result.clips.first(where: { $0.id == id })?.timelineStartFrame }
            ?? result.focusFrame
        refreshNLETimelinePresentation(
            focusFrame: focusFrame,
            sourceName: selectedNLEClipID.flatMap { id in
                result.clips.first(where: { $0.id == id })?.displayName
            } ?? videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        if result.timelineTotalFrames > 0 {
            seek(toFrame: focusFrame, exact: true, clearsSelection: false)
        }
        scheduleNLEMultisourcePlayerRebuild(
            reason: "clip_merge_proposal_delete",
            focusFrame: focusFrame,
            preservesExistingSpeechRanges: true
        )
        var fields = nleClipMergeProposalFields(
            proposal,
            action: "delete",
            status: "ok",
            startedAt: operationStartedAt
        )
        fields["deleted_clip_id"] = .string(result.deletedClipID)
        fields["selected_clip_id_after"] = .string(selectedNLEClipID ?? "")
        fields["timeline_total_frames"] = .int(result.timelineTotalFrames)
        fields["clip_count_after"] = .int(nleTimelineClips.count)
        fields["vad_reused"] = .bool(true)
        fields["speech_range_count_before"] = .int(speechRangeCountBefore)
        fields["speech_range_count_after"] = .int(waveformSpeechRanges.count)
        fields["deleted_speech_range_count"] = .int(speechRangeRemap.removedSpeechRangeCount)
        fields["shifted_speech_range_count"] = .int(speechRangeRemap.shiftedSpeechRangeCount)
        logAutomation("nle_clip_merge_proposal_deleted", fields: fields)
        return true
    }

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

    func nleClipMergeProposalFields(
        _ proposal: NLEMulticlipTimelinePlanner.ClipMergeProposal,
        action: String,
        status: String,
        startedAt: TimeInterval? = nil
    ) -> [String: AutomationLogValue] {
        var fields: [String: AutomationLogValue] = [
            "clip_id": .string(proposal.clipID),
            "covered_clip_id": .string(proposal.coveredClipID),
            "keep_clip_id": .string(proposal.keepClipID),
            "left_clip_id": .string(proposal.leftClipID),
            "right_clip_id": .string(proposal.rightClipID),
            "target": .string(proposal.target.rawValue),
            "edge": .string("\(proposal.edge)"),
            "action": .string(action),
            "proposed_start_frame": .int(proposal.proposedStartFrame),
            "proposed_end_frame": .int(proposal.proposedEndFrame),
            "allows_merge": .bool(proposal.allowsMerge),
            "allows_overwrite": .bool(proposal.allowsOverwrite),
            "status": .string(status)
        ]
        if let startedAt {
            fields["operation_elapsed_ms"] = .int(nleMulticlipOperationElapsedMilliseconds(since: startedAt))
            fields["clip_merge_proposal_elapsed_ms"] = .int(nleMulticlipOperationElapsedMilliseconds(since: startedAt))
        }
        return fields
    }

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
