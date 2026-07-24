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
}
