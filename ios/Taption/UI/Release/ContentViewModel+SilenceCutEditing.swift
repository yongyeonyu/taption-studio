import Foundation

extension ContentViewModel {
    /// Runs only after an explicitly started VAD pass has completed. A stale
    /// planner result cannot mutate a newer media, speech or timeline revision.
    func applySilenceCutEditsAfterVAD() async -> Bool {
        guard silenceCutSplitEnabled else { return true }
        guard case .loaded(_, let count, _) = waveformSpeechRegionLoadState,
              count == waveformSpeechRanges.count,
              count > 0,
              nleClipTransitions.isEmpty,
              nleClipTransitionDetailsByPair.isEmpty else {
            logAutomation("silence_cut_apply_refused", fields: [
                "reason": .string("missing_vad_or_transitions"),
                "status": .string("refused")
            ])
            return false
        }
        let totalFrames = videoState.totalFrames
        let fps = nleTimelinePrimaryFPS
        let silence = SilenceCutFramePolicy.removableRanges(
            speechRanges: waveformSpeechRanges,
            totalFrames: totalFrames,
            fps: fps,
            minimumSilenceSeconds: silenceCutMinimumSeconds,
            speechGuardSeconds: silenceCutSpeechGuardSeconds
        )
        guard !silence.isEmpty else {
            logAutomation("silence_cut_apply_completed", fields: [
                "range_count": .int(0), "status": .string("no_qualifying_silence")
            ])
            return true
        }
        let requestedDelete = silenceCutAutoDeleteEnabled
        let sourceRevision = metadataRequestID
        let timelineRevision = nleTimelineClipsRevision
        let vadRevision = waveformSpeechRangesRevision
        let originalClips = nleTimelineClips
        let packageClips = originalClips.map(packageClip)
        let planningTask = Task.detached(priority: .userInitiated) {
            try SilenceCutEditPlanner.plan(
                clips: packageClips,
                silenceRanges: silence,
                totalFrames: totalFrames,
                fps: fps,
                autoDelete: requestedDelete
            )
        }
        let plan: SilenceCutEditPlan
        do {
            plan = try await withTaskCancellationHandler {
                try await planningTask.value
            } onCancel: {
                planningTask.cancel()
            }
        } catch {
            logAutomation("silence_cut_apply_refused", fields: [
                "reason": .string("planner_failed"),
                "error_type": .string(String(reflecting: type(of: error))),
                "status": .string("refused")
            ])
            return false
        }
        guard !Task.isCancelled,
              metadataRequestID == sourceRevision,
              nleTimelineClipsRevision == timelineRevision,
              waveformSpeechRangesRevision == vadRevision,
              let rebuilt = NLESingleVideoTrackEngineAdapter.rebuild(
                plan.clips,
                originals: originalClips,
                timelineFPS: fps
              ) else {
            logAutomation("silence_cut_apply_refused", fields: [
                "reason": .string("stale_document_or_invalid_mapping"),
                "status": .string("refused")
            ])
            return false
        }
        let beforeTimeline = currentNLETimelineEditSnapshot()
        let beforeSubtitles = subtitles
        let beforeCandidates = timelineCutBoundaryCandidates
        let remainingFrames = totalFrames - plan.removedFrameCount
        let mappedCandidates = beforeCandidates.candidates.compactMap { candidate
            -> TimelineCutBoundaryCandidate? in
            guard let mapped = SilenceCutEditPlanner.survivingFrame(
                candidate.frame, removedRanges: plan.removedRanges
            ), mapped > 0, mapped < remainingFrames else { return nil }
            return TimelineCutBoundaryCandidate(
                frame: mapped, kind: candidate.kind, origin: candidate.origin
            )
        }
        let silenceBoundaries = requestedDelete ? plan.joinFrames : plan.splitFrames
        let updatedCutCandidates = TimelineCutBoundaryCandidateStore(
            candidates: mappedCandidates + silenceBoundaries.map {
                TimelineCutBoundaryCandidate(frame: $0, kind: .exact, origin: .silence)
            },
            totalFrames: remainingFrames
        )
        reconcileNLERuntimeAssets(previousClips: originalClips, updatedClips: rebuilt)
        nleTimelineClips = rebuilt
        if requestedDelete {
            _ = applyNLETimelineSpeechRangeRemap(
                previousClips: originalClips, updatedClips: rebuilt
            )
            subtitles = NLESubtitleTrimSync.recomputedSubtitles(
                previousClips: originalClips,
                updatedClips: rebuilt,
                subtitles: beforeSubtitles,
                fps: fps
            )
        }
        if let selectedNLEClipID,
           !rebuilt.contains(where: { $0.id == selectedNLEClipID }) {
            self.selectedNLEClipID = rebuilt.first?.id
        }
        let focusFrame = SilenceCutEditPlanner.playbackFrame(
            afterRemoving: plan.removedRanges,
            previousFrame: videoState.currentFrame,
            remainingFrames: remainingFrames
        )
        refreshNLETimelinePresentation(
            focusFrame: focusFrame,
            sourceName: rebuilt.first(where: { $0.id == selectedNLEClipID })?.displayName
                ?? videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode,
            cutCandidatesOverride: updatedCutCandidates
        )
        registerNLETimelineEdit(before: beforeTimeline, beforeSubtitles: beforeSubtitles)
        refreshCutBoundaryUnsavedChanges(scheduleAutosave: false)
        refreshNLETimelineUnsavedChanges()
        scheduleNLEMultisourcePlayerRebuild(
            reason: "silence_cut_edit",
            focusFrame: focusFrame,
            preservesExistingSpeechRanges: true,
            forcesEditedQueueComposition: requestedDelete
        )
        if let rebuildTask = nleMultisourceCompositionTask {
            await rebuildTask.value
        }
        let compositionReady = !Task.isCancelled
            && metadataRequestID == sourceRevision
            && currentWhisperMenuRecognitionSource()?
            .recognitionMediaSource == "nle_player_asset"
        logAutomation("silence_cut_apply_completed", fields: [
            "silence_range_count": .int(silence.count),
            "split_boundary_count": .int(plan.splitFrames.count),
            "deleted_frame_count": .int(plan.removedFrameCount),
            "clip_count_after": .int(rebuilt.count),
            "subtitle_auto_snap_allowed": .bool(false),
            "composition_ready": .bool(compositionReady),
            "status": .string(compositionReady ? "ok" : "composition_not_ready")
        ])
        return compositionReady
    }
}
