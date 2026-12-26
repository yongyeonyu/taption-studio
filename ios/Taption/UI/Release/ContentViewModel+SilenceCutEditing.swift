import Foundation

/// What a silence-cut apply actually did.
///
/// The apply used to answer yes/no, which was enough for its only callers:
/// both were steps inside a larger run that reports its own status. The
/// 컷 분석 tab's delete button is a standalone press, so it has to be able to
/// tell "the timeline lost frames" from "there was nothing long enough to
/// delete" — otherwise a press that changes nothing is indistinguishable from
/// one that worked.
nonisolated enum SilenceCutApplyOutcome: Equatable {
    /// Frames were removed and the composition was rebuilt from them.
    case applied(removedFrameCount: Int)
    /// Frames were removed, but the composition could not be confirmed
    /// ready, so playback would not match the clips yet.
    case appliedWithoutComposition(removedFrameCount: Int)
    /// VAD ran, but no silence met the current thresholds. No edit.
    case nothingToDelete
    /// 무음 컷 분할 is off, so nothing was attempted.
    case featureDisabled
    /// Stale document, missing VAD or existing transitions. No edit.
    case refused
}

/// The 컷 분석 delete button's routing decision.
///
/// Extracted for the same reason `VADDisplayAnalysisPolicy` is: the decision
/// "reuse the VAD result that is already here, or run one first" is the part
/// that can be wrong, and it is worth testing without paying for a real VAD
/// run. The apply that follows is the existing, already-tested path.
nonisolated enum SilenceCutDeleteRoutingPolicy {
    enum Step: Equatable {
        /// A VAD result describing the current speech ranges is ready.
        case applyNow
        /// No usable result, so VAD has to run before anything can be deleted.
        case runVADFirst
    }

    /// `count == speechRangeCount` is the same condition the apply itself
    /// guards on. A result whose range count no longer matches the ranges the
    /// app is holding is stale — a reload, a project swap or an audio
    /// enhancement can leave one behind — and deleting from it would trim the
    /// timeline at boundaries that no longer describe this media.
    static func step(
        loadState: WaveformSpeechRegionLoadState,
        speechRangeCount: Int
    ) -> Step {
        guard case .loaded(_, let count, _) = loadState,
              count > 0,
              count == speechRangeCount else {
            return .runVADFirst
        }
        return .applyNow
    }
}

extension ContentViewModel {
    /// Runs only after an explicitly started VAD pass has completed. A stale
    /// planner result cannot mutate a newer media, speech or timeline revision.
    ///
    /// `autoDelete` overrides the saved auto-delete preference for this one
    /// apply. The automatic post-VAD step passes nil so it keeps honouring the
    /// switch; the 컷 분석 tab's delete button passes `true`, because the press
    /// itself is the request to delete.
    @discardableResult
    func applySilenceCutEditsAfterVAD(autoDelete: Bool? = nil) async -> Bool {
        switch await performSilenceCutApply(autoDelete: autoDelete) {
        case .applied, .nothingToDelete, .featureDisabled:
            return true
        case .appliedWithoutComposition, .refused:
            return false
        }
    }

    /// The 컷 분석 tab's 「무음 컷 삭제 시작」 button.
    ///
    /// This is a fire-and-forget starter so the popup can stay open and watch
    /// `silenceCutDeleteInProgress`; tests await the returned task through
    /// `runSilenceCutDeleteFromCutAnalysis()` instead.
    func startSilenceCutDeleteFromCutAnalysis() {
        guard !silenceCutDeleteInProgress else { return }
        Task { @MainActor [weak self] in
            await self?.runSilenceCutDeleteFromCutAnalysis()
        }
    }

    /// Deletes qualifying silence now, running VAD first when it has not run.
    ///
    /// The automatic post-VAD step has to stay silent when the user has not
    /// asked for silence editing — it acts on the user's behalf. A press on
    /// this button *is* that ask, so it makes the request true instead of
    /// refusing it: 무음 컷 분할 is switched on (and reported as on, so the tab
    /// keeps describing the timeline it now produced) and the delete follows.
    @discardableResult
    func runSilenceCutDeleteFromCutAnalysis() async -> SilenceCutApplyOutcome {
        guard !silenceCutDeleteInProgress else { return .refused }
        silenceCutDeleteInProgress = true
        defer { silenceCutDeleteInProgress = false }

        // Checked before anything is switched on: a press with no media must
        // not leave the tab's settings changed behind it.
        guard selectedVideoURL != nil || player?.currentItem?.asset != nil else {
            statusMessage = AppUIStrings.waveformVADNeedsVideoMessage
            EditorStatusEventCenter.post(AppUIStrings.waveformVADNeedsVideoMessage)
            logAutomation("silence_cut_delete_refused", fields: [
                "reason": .string("missing_media"),
                "status": .string("refused")
            ])
            return .refused
        }

        if !silenceCutSplitEnabled {
            updateSilenceCutSplitEnabled(true)
        }

        // VAD is this button's input, not a chore the user has to satisfy
        // first. A matching result lets the delete start immediately;
        // otherwise run one and wait for exactly that request to terminate,
        // the same handoff the combined Auto Caption run uses for its VAD
        // stage. Both waits are request-qualified, so a late result from an
        // older request cannot advance this press.
        if SilenceCutDeleteRoutingPolicy.step(
            loadState: waveformSpeechRegionLoadState,
            speechRangeCount: waveformSpeechRanges.count
        ) == .runVADFirst {
            guard await runVADForSilenceCutDelete() else { return .refused }
        }
        let outcome = await performSilenceCutApply(autoDelete: true)
        reportSilenceCutDeleteOutcome(outcome)
        return outcome
    }

    private func runVADForSilenceCutDelete() async -> Bool {
        // VAD has its own switch and the delete cannot run without it, so the
        // press turns it on rather than failing silently. This is the same
        // coupling the two silence-cut toggles already apply in the popup.
        if !editorInterfaceSettings.waveformVADEnabled {
            applyEditorInterfaceSettings(
                editorInterfaceSettings.updatingWaveformVADEnabled(true)
            )
        }
        startManualWaveformSpeechRegionDetection(reason: .recognitionPreflight)
        guard case .loading = waveformSpeechRegionLoadState else {
            logAutomation("silence_cut_delete_refused", fields: [
                "reason": .string("vad_did_not_start"),
                "status": .string("refused")
            ])
            return false
        }
        let requestID = waveformSpeechRegionSession.requestID
        if let deferredTask = waveformSpeechRegionSession.deferredStartTask {
            await deferredTask.value
        }
        guard !Task.isCancelled,
              let terminalTask = waveformSpeechRegionSession.terminalTask else {
            return false
        }
        let terminalRequestID = await terminalTask.value
        guard !Task.isCancelled, terminalRequestID == requestID else {
            logAutomation("silence_cut_delete_refused", fields: [
                "reason": .string("vad_request_superseded"),
                "status": .string("refused")
            ])
            return false
        }
        guard case .loaded(_, let count, _) = waveformSpeechRegionLoadState,
              count > 0 else {
            // An empty or cancelled VAD pass is not an error the user caused;
            // the delete simply has nothing to work from.
            logAutomation("silence_cut_delete_refused", fields: [
                "reason": .string("vad_empty_or_cancelled"),
                "status": .string("refused")
            ])
            return false
        }
        return true
    }

    private func reportSilenceCutDeleteOutcome(_ outcome: SilenceCutApplyOutcome) {
        let message: String?
        switch outcome {
        case .applied:
            message = nil
        case .appliedWithoutComposition:
            message = AppUIStrings.silenceCutDeleteFailedMessage
        case .nothingToDelete:
            message = AppUIStrings.silenceCutDeleteNoSilenceMessage
        case .featureDisabled, .refused:
            message = AppUIStrings.silenceCutDeleteFailedMessage
        }
        guard let message else { return }
        statusMessage = message
        EditorStatusEventCenter.post(message)
    }

    private func performSilenceCutApply(
        autoDelete: Bool?
    ) async -> SilenceCutApplyOutcome {
        guard silenceCutSplitEnabled else { return .featureDisabled }
        guard case .loaded(_, let count, _) = waveformSpeechRegionLoadState,
              count == waveformSpeechRanges.count,
              count > 0,
              nleClipTransitions.isEmpty,
              nleClipTransitionDetailsByPair.isEmpty else {
            logAutomation("silence_cut_apply_refused", fields: [
                "reason": .string("missing_vad_or_transitions"),
                "status": .string("refused")
            ])
            return .refused
        }
        // `videoState.totalFrames` is the drawn length (FEAT-027). Silence is
        // found on the drawn timeline — what the owner sees and hears — and
        // then re-expressed in stored frames for the planner, split at every
        // hidden clip so no range ever touches one.
        let totalFrames = videoState.totalFrames
        let fps = nleTimelinePrimaryFPS
        let display = nleTimelineDisplay
        let drawnSilence = SilenceCutFramePolicy.removableRanges(
            speechRanges: display.isCompressed
                ? waveformSpeechRangesOnDrawnTimeline
                : waveformSpeechRanges,
            totalFrames: totalFrames,
            fps: fps,
            minimumSilenceSeconds: silenceCutMinimumSeconds,
            speechGuardSeconds: silenceCutSpeechGuardSeconds
        )
        let silence = ContentViewModel.storedSilenceRanges(
            fromDrawn: drawnSilence,
            display: display
        )
        let storedTotalFrames = totalFrames
            + max(0, display.timelineFrameCount - display.displayFrameCount)
        guard !silence.isEmpty else {
            logAutomation("silence_cut_apply_completed", fields: [
                "range_count": .int(0), "status": .string("no_qualifying_silence")
            ])
            return .nothingToDelete
        }
        let requestedDelete = autoDelete ?? silenceCutAutoDeleteEnabled
        let sourceRevision = metadataRequestID
        let timelineRevision = nleTimelineClipsRevision
        let vadRevision = waveformSpeechRangesRevision
        let originalClips = nleTimelineClips
        let packageClips = originalClips.map(packageClip)
        let planningTask = Task.detached(priority: .userInitiated) {
            try SilenceCutEditPlanner.plan(
                clips: packageClips,
                silenceRanges: silence,
                totalFrames: storedTotalFrames,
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
            return .refused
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
            return .refused
        }
        let beforeTimeline = currentNLETimelineEditSnapshot()
        let beforeSubtitles = subtitles
        let beforeCandidates = timelineCutBoundaryCandidates
        // Drawn bookkeeping: the candidate store and the playhead are drawn,
        // so they are carried across the removal with the drawn ranges. The
        // plan's own ranges are stored and equal these while nothing is hidden.
        let drawnRemovedRanges = plan.removedRanges.isEmpty
            ? []
            : drawnSilence.sorted { $0.lowerBound < $1.lowerBound }
        let remainingFrames = totalFrames - plan.removedFrameCount
        let mappedCandidates = beforeCandidates.candidates.compactMap { candidate
            -> TimelineCutBoundaryCandidate? in
            guard let mapped = SilenceCutEditPlanner.survivingFrame(
                candidate.frame, removedRanges: drawnRemovedRanges
            ), mapped > 0, mapped < remainingFrames else { return nil }
            return TimelineCutBoundaryCandidate(
                frame: mapped, kind: candidate.kind, origin: candidate.origin
            )
        }
        reconcileNLERuntimeAssets(previousClips: originalClips, updatedClips: rebuilt)
        nleTimelineClips = rebuilt
        // The plan's boundaries are stored frames of the edited timeline; the
        // store wants them where the strip now draws them.
        let displayAfter = nleTimelineDisplay
        let silenceBoundaries = (requestedDelete ? plan.joinFrames : plan.splitFrames)
            .map { displayAfter.displayFrame(forTimelineFrame: $0) }
        let updatedCutCandidates = TimelineCutBoundaryCandidateStore(
            candidates: mappedCandidates + silenceBoundaries.map {
                TimelineCutBoundaryCandidate(frame: $0, kind: .exact, origin: .silence)
            },
            totalFrames: remainingFrames
        )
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
            afterRemoving: drawnRemovedRanges,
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
        registerNLETimelineEdit(
            before: beforeTimeline, beforeSubtitles: beforeSubtitles, decorTimeEdit: .cut(drawnRemovedRanges))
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
            ? .applied(removedFrameCount: plan.removedFrameCount)
            : .appliedWithoutComposition(removedFrameCount: plan.removedFrameCount)
    }

    /// Drawn silence ranges re-expressed in stored frames.
    ///
    /// A drawn range that runs across the join a hidden clip collapsed to is
    /// two stretches of footage on the stored timeline with the hidden clip
    /// between them, so it is split at every join. Each piece then lies on kept
    /// footage, where the drawn and the stored length are the same number of
    /// frames; only its start is mapped. No result overlaps a hidden clip, which
    /// is what keeps the planner from cutting or removing one.
    nonisolated static func storedSilenceRanges(
        fromDrawn ranges: [Range<Int>],
        display: NLETimelineDisplay
    ) -> [Range<Int>] {
        guard display.isCompressed else { return ranges }
        let joins = Set(display.deletedFrameRanges.map {
            display.displayFrame(forTimelineFrame: $0.lowerBound)
        }).sorted()
        var stored: [Range<Int>] = []
        for range in ranges where range.lowerBound < range.upperBound {
            var cursor = range.lowerBound
            for join in joins where join > cursor && join < range.upperBound {
                let start = display.timelineFrame(forDisplayFrame: cursor)
                stored.append(start..<(start + join - cursor))
                cursor = join
            }
            let start = display.timelineFrame(forDisplayFrame: cursor)
            stored.append(start..<(start + range.upperBound - cursor))
        }
        return stored
    }
}
