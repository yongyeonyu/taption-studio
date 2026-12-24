@preconcurrency import AVFoundation
import Foundation
import TaptionCoreEngine

extension ContentViewModel {
    private func beginSpeakerDiarizationContinuedAnalysis() {
        finishSpeakerDiarizationContinuedAnalysis(success: false)
        speakerDiarizationContinuedAnalysisLease =
            ContinuedAnalysisTaskCoordinator.shared.begin(
                components: [.speakerDiarization]
            )
    }

    private func updateSpeakerDiarizationContinuedAnalysis(progress: Double) {
        guard let lease = speakerDiarizationContinuedAnalysisLease else { return }
        ContinuedAnalysisTaskCoordinator.shared.update(
            .speakerDiarization,
            progress: progress,
            lease: lease
        )
    }

    private func finishSpeakerDiarizationContinuedAnalysis(success: Bool) {
        guard let lease = speakerDiarizationContinuedAnalysisLease else { return }
        ContinuedAnalysisTaskCoordinator.shared.finish(
            .speakerDiarization,
            success: success,
            lease: lease
        )
        speakerDiarizationContinuedAnalysisLease = nil
    }

    /// The owner's Settings gate. Every diarization entry point funnels through
    /// `startSpeakerDiarization()`, so checking it first is what makes the off
    /// state cost exactly zero: no audio decode, no detached task, no
    /// continued-analysis registration and no speaker attribute on any subtitle.
    var isSpeakerRecognitionEnabled: Bool {
        editorInterfaceSettings.speakerRecognitionEnabled
    }

    /// 화자학습. Off means the store is never read and never written, so the run
    /// produces exactly the same assignments it did before the feature existed.
    var isSpeakerLearningEnabled: Bool {
        editorInterfaceSettings.resolvedSpeakerLearningEnabled
    }

    /// The engine the owner picked in the 화자 인식 tab. Persisted, but never
    /// authoritative on its own — see `effectiveSpeakerDiarizationEngine`.
    var selectedSpeakerDiarizationEngine: SpeakerDiarizationEngineID {
        batchCaptionQueueSpeakerEngine ?? SpeakerDiarizationEngineSelectionStore.loadSelectedEngine()
    }

    /// Install state read from disk every time: a model the user removed via
    /// Settings › iPhone Storage must read as missing, not as a stale flag.
    func speakerDiarizationEngineInstallState(
        for engine: SpeakerDiarizationEngineID
    ) -> WhisperRecognitionModelInstallState {
        SpeakerDiarizationEngineModelInstaller.installState(for: engine)
    }

    func speakerDiarizationEngineReadiness(
        for engine: SpeakerDiarizationEngineID
    ) -> SpeakerDiarizationEngineReadiness {
        SpeakerDiarizationEngineStartPolicy.readiness(
            for: engine,
            installState: speakerDiarizationEngineInstallState(for: engine)
        )
    }

    /// The engine a run actually executes on. A picked-but-unusable engine falls
    /// back to the bundled clusterer instead of failing the run, and both values
    /// are logged so a diagnosis never has to guess which one ran.
    var effectiveSpeakerDiarizationEngine: SpeakerDiarizationEngineID {
        let requested = selectedSpeakerDiarizationEngine
        return SpeakerDiarizationEngineStartPolicy.effectiveEngine(
            requested: requested,
            installState: speakerDiarizationEngineInstallState(for: requested)
        )
    }

    @discardableResult
    func setSelectedSpeakerDiarizationEngine(_ engine: SpeakerDiarizationEngineID) -> Bool {
        SpeakerDiarizationEngineSelectionStore.saveSelectedEngine(engine)
        refreshProjectUserSettingsUnsavedChanges()
        let readiness = speakerDiarizationEngineReadiness(for: engine)
        if case let .unavailable(reason) = readiness {
            statusMessage = AppUIStrings.speakerEngineUnavailableDetail
            logAutomation(
                "speaker_diarization_engine_selected",
                fields: [
                    "requested_engine": .string(engine.rawValue),
                    "effective_engine": .string(effectiveSpeakerDiarizationEngine.rawValue),
                    "readiness": .string("unavailable"),
                    "reason": .string(reason),
                    "status": .string("fallback")
                ]
            )
            return false
        }
        logAutomation(
            "speaker_diarization_engine_selected",
            fields: [
                "requested_engine": .string(engine.rawValue),
                "effective_engine": .string(effectiveSpeakerDiarizationEngine.rawValue),
                "readiness": .string(readiness == .ready ? "ready" : "needs_download"),
                "status": .string("ok")
            ]
        )
        return true
    }

    /// Owner instruction (2026-07-25): remembered voices live inside the
    /// project bundle. A loaded project resolves to
    /// `<project>.assets/Speakers/voice-profiles.json`; the app-global library
    /// remains only as the no-project fallback and as the one-time seed a
    /// fresh project copies in.
    func resolvedSpeakerVoiceProfileStore(
        globalStore: SpeakerVoiceProfileStore = .shared
    ) -> SpeakerVoiceProfileStore {
        guard let projectURL = loadedAISSProjectURL else { return globalStore }
        let projectStore = SpeakerDiarizationProjectAssetStore.voiceProfileStore(
            projectURL: projectURL
        )
        if projectStore.loadLibrary().profiles.isEmpty {
            let global = globalStore.loadLibrary()
            if !global.profiles.isEmpty, (try? projectStore.saveLibrary(global)) != nil {
                logAutomation(
                    "speaker_profiles_copied_into_project",
                    fields: [
                        "project": .string(projectURL.lastPathComponent),
                        "profile_count": .int(global.profiles.count),
                        "status": .string("ok")
                    ]
                )
            }
        }
        return projectStore
    }

    /// Owner-facing forget button for remembered voices. Clears the project's
    /// memory and the app-global seed together, so a forgotten voice cannot
    /// come back through the next copy-in.
    @discardableResult
    func resetLearnedSpeakerVoiceProfiles() -> Bool {
        do {
            if let projectURL = loadedAISSProjectURL {
                try SpeakerDiarizationProjectAssetStore.voiceProfileStore(
                    projectURL: projectURL
                ).reset()
            }
            try SpeakerVoiceProfileStore.shared.reset()
            statusMessage = AppUIStrings.speakerLearningResetMessage
            logAutomation(
                "speaker_learning_reset",
                fields: ["status": .string("ok")]
            )
            return true
        } catch {
            statusMessage = AppUIStrings.speakerLearningResetFailedMessage(
                error.localizedDescription
            )
            logAutomation(
                "speaker_learning_reset",
                fields: [
                    "error": .string(String(reflecting: error)),
                    "status": .string("failed")
                ]
            )
            return false
        }
    }

    @discardableResult
    func startSpeakerDiarization() -> Bool {
        guard speakerDiarizationTask == nil else { return true }
        speakerDiarizationLastRunSucceeded = nil
        speakerDiarizationLastRunFailureDetail = nil
        speakerDiarizationLastRunEvidence = nil
        speakerDiarizationLastTerminalRequestID = nil
        guard isSpeakerRecognitionEnabled else {
            statusMessage = AppUIStrings.speakerRecognitionDisabledMessage
            logAutomation(
                "speaker_diarization_skipped",
                fields: [
                    "status": .string("disabled_in_settings"),
                    "setting": .string("speaker_recognition_enabled"),
                    "engine_started": .bool(false)
                ]
            )
            return false
        }
        let sourceSubtitles = speakerDiarizationSourceSubtitles()
        guard !sourceSubtitles.isEmpty else {
            statusMessage = AppUIStrings.speakerRecognitionNeedsSubtitlesMessage
            logAutomation(
                "speaker_diarization_skipped",
                fields: ["status": .string("missing_subtitles")]
            )
            return false
        }
        guard let resolvedAsset = resolvedSpeakerDiarizationAsset() else {
            statusMessage = AppUIStrings.speakerRecognitionNeedsAudioMessage
            logAutomation(
                "speaker_diarization_skipped",
                fields: ["status": .string("missing_audio_asset")]
            )
            return false
        }

        let requestID = UUID()
        let mediaRequestID = photoLibraryVideoLoadRequestID
        let totalFrames = videoState.totalFrames
        let duration = videoState.durationFrameTime
        let sourceName = resolvedAsset.sourceName
        // Read the remembered voices once, on the gate, so the off state performs
        // no profile I/O at all. Project-scoped profiles outrank the global seed.
        let learningEnabled = isSpeakerLearningEnabled
        let learnedProfiles = learningEnabled
            ? resolvedSpeakerVoiceProfileStore().loadLibrary()
            : .empty
        let requestedEngine = selectedSpeakerDiarizationEngine
        let effectiveEngine = effectiveSpeakerDiarizationEngine
        let effectiveEngineDescriptor = SpeakerDiarizationEngineCatalog.descriptor(
            for: effectiveEngine
        )
        let maximumSpeakerCount = editorInterfaceSettings
            .speakerRecognitionMaximumSpeakerCount
        speakerDiarizationRequestID = requestID
        speakerDiarizationProgress = 0
        statusMessage = AppUIStrings.speakerRecognitionStartedMessage
        beginSpeakerDiarizationContinuedAnalysis()
        logAutomation(
            "speaker_diarization_started",
            fields: [
                "request_id": .string(requestID.uuidString),
                "source_name": .string(sourceName),
                "subtitle_count": .int(sourceSubtitles.count),
                "duration_sec": .double(duration),
                "engine": .string(effectiveEngine.rawValue),
                "requested_engine": .string(requestedEngine.rawValue),
                "engine_fallback_applied": .bool(requestedEngine != effectiveEngine),
                "analysis_window_sec": .double(OnDeviceSpeakerDiarizer.analysisWindowSeconds),
                "analysis_hop_sec": .double(OnDeviceSpeakerDiarizer.analysisWindowHopSeconds),
                "assignment": .string("maximum_accumulated_overlap"),
                "existing_speaker_anchor": .bool(
                    sourceSubtitles.contains {
                        SpeakerPresentation.normalizedID($0.speaker) != nil
                    }
                ),
                "external_model": .bool(
                    effectiveEngineDescriptor?.requiresModelDownload ?? false
                ),
                "engine_package_version": .string(
                    effectiveEngineDescriptor?.packageVersion ?? ""
                ),
                "engine_package_revision": .string(
                    effectiveEngineDescriptor?.packageRevision ?? ""
                ),
                "engine_artifact_checksum_algorithm": .string(
                    effectiveEngineDescriptor?.checksumAlgorithm ?? ""
                ),
                "engine_artifact_sha256": .string(
                    effectiveEngineDescriptor?.checksum ?? ""
                ),
                "engine_model_license": .string(
                    effectiveEngineDescriptor?.modelLicense ?? ""
                ),
                "engine_code_license": .string(
                    effectiveEngineDescriptor?.codeLicense ?? ""
                ),
                "engine_artifact_source": .string(
                    effectiveEngineDescriptor?.artifactSourceURL ?? ""
                ),
                "engine_requires_attribution_notice": .bool(
                    effectiveEngineDescriptor?.requiresAttributionNotice ?? false
                ),
                "engine_runtime_bound": .bool(
                    effectiveEngineDescriptor?.isRuntimeBound ?? false
                ),
                "cloud_upload": .bool(false),
                "maximum_speakers": .int(OnDeviceSpeakerDiarizer.maximumSpeakerCount),
                "requested_maximum_speakers": .int(maximumSpeakerCount),
                "speaker_learning_enabled": .bool(learningEnabled),
                "learned_profile_count": .int(learnedProfiles.profiles.count),
                "status": .string("running")
            ]
        )

        let request = SpeakerDiarizationAssetRequest(
            asset: resolvedAsset.asset,
            duration: duration,
            subtitles: sourceSubtitles,
            learnedProfiles: learnedProfiles,
            maximumSpeakerCount: maximumSpeakerCount,
            engine: effectiveEngine,
            engineModelDirectory: SpeakerDiarizationEngineModelInstaller.installDirectoryURL(
                for: effectiveEngine
            ),
            projectURL: loadedAISSProjectURL
        )
        let owner = WeakSpeakerDiarizationOwner(self)
        let drainingTask = speakerDiarizationDrainingTask
        speakerDiarizationDrainingTask = nil
        speakerDiarizationTask = Task.detached(priority: .utility) {
            _ = await drainingTask?.value
            do {
                let audio = try await SpeakerDiarizationAudioExtractor.load(
                    from: request.asset,
                    durationHint: request.duration,
                    onProgress: { fraction in
                        Task { @MainActor in
                            guard let model = owner.value,
                                  model.speakerDiarizationRequestID == requestID else { return }
                            let progress = min(0.35, max(0, fraction) * 0.35)
                            model.speakerDiarizationProgress = progress
                            model.reportSpeakerDiarizationProgress(progress)
                            model.updateSpeakerDiarizationContinuedAnalysis(
                                progress: progress
                            )
                        }
                    }
                )
                let reportProgress: @Sendable (Double) -> Void = { fraction in
                    Task { @MainActor in
                        guard let model = owner.value,
                              model.speakerDiarizationRequestID == requestID else { return }
                        let progress = 0.35 + min(1, max(0, fraction)) * 0.65
                        model.speakerDiarizationProgress = progress
                        model.reportSpeakerDiarizationProgress(progress)
                        model.updateSpeakerDiarizationContinuedAnalysis(
                            progress: progress
                        )
                    }
                }
                // Re-run semantics (owner, 2026-08-05: 다시하면 오버라이트). The
                // previous run's own rows must not anchor this one, or a wrong
                // run pins every later run's slot numbering. Manual and imported
                // assignments still anchor, because they are not in this set.
                let previousRunSubtitleIDs = request.previousRunSubtitleIDs()
                // Routing. Both engines return the same result type and go
                // through the same commit + provisional/indeterminate
                // presentation below, so nothing downstream knows which ran.
                let result: SpeakerDiarizationAnalysisResult
                switch request.engine {
                case .fluidAudioPyannoteCommunity1:
                    result = try await FluidAudioSpeakerDiarizer.analyze(
                        audio: audio,
                        subtitles: request.subtitles,
                        maximumSpeakers: request.maximumSpeakerCount,
                        modelDirectory: request.engineModelDirectory,
                        previousRunSubtitleIDs: previousRunSubtitleIDs,
                        onProgress: reportProgress
                    )
                case .acousticWindowClusterV2:
                    result = try await OnDeviceSpeakerDiarizer.analyze(
                        audio: audio,
                        subtitles: request.subtitles,
                        maximumSpeakers: request.maximumSpeakerCount,
                        learnedProfiles: request.learnedProfiles,
                        previousRunSubtitleIDs: previousRunSubtitleIDs,
                        onProgress: reportProgress
                    )
                }
                await MainActor.run {
                    guard let model = owner.value,
                          model.speakerDiarizationRequestID == requestID,
                          model.photoLibraryVideoLoadRequestID == mediaRequestID,
                          model.videoState.totalFrames == totalFrames else {
                        owner.value?.finishStaleSpeakerDiarization(requestID: requestID)
                        return
                    }
                    model.applySpeakerDiarizationResult(
                        result,
                        sourceSubtitles: request.subtitles,
                        sourceName: sourceName,
                        requestID: requestID
                    )
                }
            } catch {
                await MainActor.run {
                    guard let model = owner.value,
                          model.speakerDiarizationRequestID == requestID else { return }
                    model.speakerDiarizationTask = nil
                    model.speakerDiarizationRequestID = nil
                    model.speakerDiarizationProgress = nil
                    model.speakerDiarizationLastRunSucceeded = false
                    if Task.isCancelled || error as? SpeakerDiarizationError == .cancelled {
                        model.statusMessage = AppUIStrings.speakerRecognitionCancelledMessage
                        model.speakerDiarizationLastRunFailureDetail = model.statusMessage
                        model.logAutomation(
                            "speaker_diarization_cancelled",
                            fields: [
                                "request_id": .string(requestID.uuidString),
                                "status": .string("cancelled")
                            ]
                        )
                    } else {
                        model.statusMessage = AppUIStrings.speakerRecognitionFailedMessage(
                            error.localizedDescription
                        )
                        model.speakerDiarizationLastRunFailureDetail = model.statusMessage
                        model.logAutomation(
                            "speaker_diarization_failed",
                            fields: [
                                "request_id": .string(requestID.uuidString),
                                "error": .string(String(reflecting: error)),
                                "status": .string("failed")
                            ]
                        )
                    }
                    model.finishSpeakerDiarizationContinuedAnalysis(success: false)
                }
            }
        }
        return true
    }

    func cancelSpeakerDiarization(reason: String) {
        guard speakerDiarizationTask != nil || speakerDiarizationRequestID != nil else { return }
        let requestID = speakerDiarizationRequestID
        speakerDiarizationTask?.cancel()
        if let cancelledTask = speakerDiarizationTask {
            speakerDiarizationDrainingTask = cancelledTask
        }
        speakerDiarizationTask = nil
        speakerDiarizationRequestID = nil
        speakerDiarizationProgress = nil
        statusMessage = AppUIStrings.speakerRecognitionCancelledMessage
        speakerDiarizationLastRunSucceeded = false
        speakerDiarizationLastRunFailureDetail = statusMessage
        logAutomation(
            "speaker_diarization_cancelled",
            fields: [
                "request_id": .string(requestID?.uuidString ?? ""),
                "reason": .string(reason),
                "status": .string("cancelled")
            ]
        )
        if reason != "background_pause_checkpoint", !autoCaptionMenuRunState.isRunning {
            clearActiveAnalysisResumeCheckpoint(reason: "speaker_diarization_cancelled")
        }
        finishSpeakerDiarizationContinuedAnalysis(success: false)
    }

    private func resolvedSpeakerDiarizationAsset() -> (asset: AVAsset, sourceName: String)? {
        if let runtimeOverrides = loadedMediaRuntimeOverrides,
           runtimeOverrides.prefersPlayerAssetWaveformReload,
           let asset = player?.currentItem?.asset,
           let sourceID = runtimeOverrides.waveformSourceID {
            return (asset, sourceID)
        }
        if let selectedVideoURL {
            return (
                audioEnhancementPlaybackAsset(for: selectedVideoURL),
                AutomationLogger.pathTail(selectedVideoURL)
            )
        }
        if let asset = player?.currentItem?.asset {
            return (
                asset,
                selectedPhotoLibraryVideoIdentifier ?? videoState.sourceName
            )
        }
        return nil
    }

    private func speakerDiarizationSourceSubtitles() -> [SubtitleSegment] {
        subtitles.filter {
            !$0.isGap
                && $0.end > $0.start
                && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    /// Merges this run's voices into the remembered library. Failure is reported
    /// but never fails the analysis: a memory that cannot be written is a lost
    /// convenience, not a lost result.
    private func persistLearnedSpeakerVoiceProfiles(
        from result: SpeakerDiarizationAnalysisResult
    ) {
        guard isSpeakerLearningEnabled,
              SpeakerDiarizationResultCommitPolicy.shouldPersistLearnedVoices(result),
              !result.learnedObservations.isEmpty else { return }
        let store = resolvedSpeakerVoiceProfileStore()
        let merged = store.loadLibrary().merging(result.learnedObservations)
        do {
            try store.saveLibrary(merged)
            logAutomation(
                "speaker_learning_updated",
                fields: [
                    "observed_speaker_count": .int(result.learnedObservations.count),
                    "stored_profile_count": .int(merged.profiles.count),
                    "reidentified_speaker_count": .int(result.reidentifiedSpeakerCount),
                    "profile_scope": .string(
                        loadedAISSProjectURL == nil ? "global" : "project"
                    ),
                    "on_device_only": .bool(true),
                    "status": .string("ok")
                ]
            )
        } catch {
            logAutomation(
                "speaker_learning_updated",
                fields: [
                    "error": .string(String(reflecting: error)),
                    "status": .string("failed")
                ]
            )
        }
    }

    private func applySpeakerDiarizationResult(
        _ result: SpeakerDiarizationAnalysisResult,
        sourceSubtitles: [SubtitleSegment],
        sourceName: String,
        requestID: UUID
    ) {
        let before = subtitles
        speakerDiarizationLastRunEvidence = SpeakerDiarizationRunEvidence(result: result)
        speakerDiarizationLastTerminalRequestID = requestID
        guard SpeakerDiarizationResultCommitPolicy.shouldApply(result) else {
            speakerDiarizationTask = nil
            speakerDiarizationRequestID = nil
            speakerDiarizationProgress = nil
            statusMessage = AppUIStrings.speakerRecognitionIndeterminateMessage
            speakerDiarizationLastRunSucceeded = true
            speakerDiarizationLastRunFailureDetail = nil
            var fields: [String: AutomationLogValue] = [
                "request_id": .string(requestID.uuidString),
                "source_name": .string(sourceName),
                "cluster_score": .double(result.clusterScore),
                "cluster_score_gate": .double(OnDeviceSpeakerDiarizer.minimumAcceptedClusterScore),
                "cluster_score_floor": .double(
                    SpeakerDiarizationSeparationPolicy.provisionalClusterScoreFloor
                ),
                "minority_window_share": .double(result.minorityWindowShare),
                "minority_window_share_floor": .double(
                    SpeakerDiarizationSeparationPolicy.minimumProvisionalMinorityWindowShare
                ),
                "selected_cluster_count": .int(result.selectedClusterCount),
                "separation_confidence": .string(result.separationConfidence.rawValue),
                "provisional": .bool(false),
                "analysis_window_count": .int(result.analyzedWindowCount),
                "subtitle_window_count": .int(result.subtitleWindowCount),
                "speech_window_count": .int(result.speechWindowCount),
                "subtitle_count_unchanged": .bool(true),
                "speaker_attributes_unchanged": .bool(true),
                "learned_profiles_written": .bool(false),
                "status": .string("indeterminate")
            ]
            for (clusterCount, score) in result.clusterScoreByCount {
                fields["cluster_score_k\(clusterCount)"] = .double(score)
            }
            logAutomation("speaker_diarization_indeterminate", fields: fields)
            finishSpeakerDiarizationContinuedAnalysis(success: true)
            return
        }
        let applicableAssignments = SpeakerDiarizationSubtitleAssembler
            .assignmentsPreservingConcurrentEdits(
                result.assignments,
                sourceSubtitles: sourceSubtitles,
                currentSubtitles: before
            )
        let assembly = SpeakerDiarizationSubtitleAssembler.apply(
            assignments: applicableAssignments,
            to: before
        )
        // The analysis ran either way, so the voices it heard are worth
        // remembering even when the subtitles happen to be unchanged.
        persistLearnedSpeakerVoiceProfiles(from: result)
        guard assembly.subtitles != before else {
            speakerDiarizationTask = nil
            speakerDiarizationRequestID = nil
            speakerDiarizationProgress = nil
            statusMessage = SpeakerDiarizationOutcomePresentation.statusMessage(for: result)
            speakerDiarizationLastRunSucceeded = true
            speakerDiarizationLastRunFailureDetail = nil
            persistSpeakerRecognitionSidecar(result: result)
            finishSpeakerDiarizationContinuedAnalysis(success: true)
            return
        }

        // Attribute-only assembly (owner decision): no row is removed or merged,
        // so there is no voice-script re-parenting and no selection to remap —
        // the selected subtitle still exists with the same id.
        subtitles = preservingSubtitlePersistentIndices(
            assembly.subtitles,
            basedOn: before
        )
        registerSubtitleEdit(before: before)
        speakerDiarizationTask = nil
        speakerDiarizationRequestID = nil
        speakerDiarizationProgress = nil
        statusMessage = SpeakerDiarizationOutcomePresentation.statusMessage(for: result)
        speakerDiarizationLastRunSucceeded = true
        speakerDiarizationLastRunFailureDetail = nil
        // Honest accounting (2026-07-25, session 91076A14, "179 → 174"): the
        // totals may legitimately differ because `registerSubtitleEdit`'s
        // source-structure write-back re-derives the displayed array from
        // projection, which never carries presentation gap/silence rows. The
        // owner's contract protects REAL rows — count, timing, text — so the
        // real/gap split and the preservation proof are logged explicitly
        // instead of leaving a total-count delta that reads as deletion.
        let after = subtitles
        let realBefore = before.filter { !$0.isGap }
        let realAfter = after.filter { !$0.isGap }
        let realAfterByID = Dictionary(
            realAfter.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let realRowsPreserved = realBefore.count == realAfter.count
            && realBefore.allSatisfy { row in
                guard let counterpart = realAfterByID[row.id] else { return false }
                return counterpart.start == row.start
                    && counterpart.end == row.end
                    && counterpart.text == row.text
            }
        var fields: [String: AutomationLogValue] = [
            "request_id": .string(requestID.uuidString),
            "source_name": .string(sourceName),
            "speaker_count": .int(result.speakerCount),
            "cluster_score": .double(result.clusterScore),
            "cluster_score_gate": .double(OnDeviceSpeakerDiarizer.minimumAcceptedClusterScore),
            "cluster_score_floor": .double(
                SpeakerDiarizationSeparationPolicy.provisionalClusterScoreFloor
            ),
            "minority_window_share": .double(result.minorityWindowShare),
            "selected_cluster_count": .int(result.selectedClusterCount),
            "separation_confidence": .string(result.separationConfidence.rawValue),
            "provisional": .bool(result.isProvisionalSpeakerSeparation),
            "learned_profiles_written": .bool(
                isSpeakerLearningEnabled
                    && SpeakerDiarizationResultCommitPolicy
                        .shouldPersistLearnedVoices(result)
                    && !result.learnedObservations.isEmpty
            ),
            "analyzed_subtitle_count": .int(result.analyzedSegmentCount),
            "applicable_assignment_count": .int(applicableAssignments.count),
            "concurrent_edit_skipped_assignment_count": .int(
                max(0, result.assignments.count - applicableAssignments.count)
            ),
            "analysis_window_count": .int(result.analyzedWindowCount),
            "subtitle_window_count": .int(result.subtitleWindowCount),
            "speech_window_count": .int(result.speechWindowCount),
            "two_line_dialogue_count": .int(assembly.twoLineDialogueCount),
            "multi_speaker_subtitle_count": .int(
                result.assignments.filter { !$0.coSpeakerIDs.isEmpty }.count
            ),
            "subtitle_count_before": .int(before.count),
            "subtitle_count_after": .int(after.count),
            "real_subtitle_count_before": .int(realBefore.count),
            "real_subtitle_count_after": .int(realAfter.count),
            "gap_row_count_before": .int(before.count - realBefore.count),
            "gap_row_count_after": .int(after.count - realAfter.count),
            "assembled_subtitle_count": .int(assembly.subtitles.count),
            "real_rows_timing_text_preserved": .bool(realRowsPreserved),
            "single_undo_commit": .bool(true),
            "status": .string("ok")
        ]
        for (clusterCount, score) in result.clusterScoreByCount {
            fields["cluster_score_k\(clusterCount)"] = .double(score)
        }
        logAutomation("speaker_diarization_completed", fields: fields)
        persistSpeakerRecognitionSidecar(result: result)
        if !autoCaptionMenuRunState.isRunning {
            clearActiveAnalysisResumeCheckpoint(reason: "speaker_diarization_completed")
        }
        finishSpeakerDiarizationContinuedAnalysis(success: true)
    }

    // MARK: - Project persistence (화자인식 결과 사이드카)

    /// Persists the completed run into the project bundle so reopening the
    /// project restores speaker attribution without re-running recognition.
    /// No project loaded → nothing to bind to, nothing written.
    private func persistSpeakerRecognitionSidecar(
        result: SpeakerDiarizationAnalysisResult
    ) {
        guard let projectURL = loadedAISSProjectURL else { return }
        let records = SpeakerDiarizationProjectAssetStore.assignmentRecords(
            subtitles: subtitles,
            fps: sourceSubtitleTimelineFPS
        )
        guard !records.isEmpty else { return }
        let rate = FrameTimeQuantizer.rate(for: sourceSubtitleTimelineFPS)
        let sidecar = SpeakerDiarizationProjectAssetStore.Sidecar(
            schema: SpeakerDiarizationProjectAssetStore.schema,
            projectIdentity: projectURL.lastPathComponent,
            saveGeneration: SpeakerDiarizationProjectAssetStore.nextSaveGeneration(
                projectURL: projectURL
            ),
            engine: effectiveSpeakerDiarizationEngine.rawValue,
            featureLayoutVersion: SpeakerVoiceProfileLibrary.currentFeatureLayoutVersion,
            fpsNumerator: Int(rate.numerator),
            fpsDenominator: Int(rate.denominator),
            speakerCount: result.speakerCount,
            clusterScore: result.clusterScore,
            clusterScoreByCount: Dictionary(
                uniqueKeysWithValues: result.clusterScoreByCount.map { (String($0.key), $0.value) }
            ),
            analyzedSegmentCount: result.analyzedSegmentCount,
            analyzedWindowCount: result.analyzedWindowCount,
            speechWindowCount: result.speechWindowCount,
            reidentifiedSpeakerCount: result.reidentifiedSpeakerCount,
            separationConfidence: result.separationConfidence.rawValue,
            selectedClusterCount: result.selectedClusterCount,
            minorityWindowShare: result.minorityWindowShare,
            createdAtEpochSeconds: Int(Date().timeIntervalSince1970),
            records: records
        )
        let projectName = projectURL.lastPathComponent
        Task.detached(priority: .utility) { [weak self] in
            let saved = SpeakerDiarizationProjectAssetStore.save(
                sidecar: sidecar,
                projectURL: projectURL
            )
            await MainActor.run { [weak self] in
                self?.logAutomation(
                    "speaker_recognition_project_asset_saved",
                    fields: [
                        "saved": .bool(saved),
                        "project": .string(projectName),
                        "record_count": .int(sidecar.records.count),
                        "save_generation": .int(sidecar.saveGeneration),
                        "status": .string(saved ? "ok" : "encode_or_write_failed")
                    ]
                )
            }
        }
    }

    /// Project open: re-attaches persisted speaker attribution to rows that
    /// lost it (plain SRT round-trips carry no speaker). Pairing is
    /// exact-or-nothing — subtitle UUID first, then half-open frame range plus
    /// text SHA-256 — and only rows with NO current speaker are touched, so a
    /// manual assignment always outranks the sidecar and timing/text/count are
    /// untouched by construction.
    func restoreProjectSpeakerRecognitionIfAvailable(projectURL: URL) {
        Task { [weak self] in
            let outcome = await Task.detached(priority: .utility) {
                SpeakerDiarizationProjectAssetStore.restore(
                    projectURL: projectURL,
                    expectedProjectIdentity: projectURL.lastPathComponent
                )
            }.value
            guard let self else { return }
            guard self.loadedAISSProjectURL?.standardizedFileURL
                == projectURL.standardizedFileURL else {
                return
            }
            switch outcome {
            case .miss(let reason):
                if reason != "manifest_missing" {
                    self.logAutomation(
                        "speaker_recognition_project_asset_fallback",
                        fields: [
                            "project": .string(projectURL.lastPathComponent),
                            "reason": .string(reason),
                            "status": .string("miss")
                        ]
                    )
                }
            case .restored(let sidecar):
                self.applyRestoredSpeakerRecognition(sidecar, projectURL: projectURL)
            }
        }
    }

    func applyRestoredSpeakerRecognition(
        _ sidecar: SpeakerDiarizationProjectAssetStore.Sidecar,
        projectURL: URL
    ) {
        let fps = sourceSubtitleTimelineFPS
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        var recordByID: [String: SpeakerDiarizationProjectAssetStore.AssignmentRecord] = [:]
        var recordByShape: [String: SpeakerDiarizationProjectAssetStore.AssignmentRecord] = [:]
        for record in sidecar.records {
            recordByID[record.subtitleID] = record
            recordByShape["\(record.startFrame)-\(record.endFrame)-\(record.textSHA256)"] = record
        }
        var appliedCount = 0
        var updated = subtitles
        for offset in updated.indices {
            let segment = updated[offset]
            guard !segment.isGap,
                  SpeakerPresentation.normalizedID(segment.speaker) == nil,
                  segment.speakerLineAssignments == nil else { continue }
            let record: SpeakerDiarizationProjectAssetStore.AssignmentRecord?
            if let byID = recordByID[segment.id.uuidString] {
                record = byID
            } else {
                let range = FrameClockSync.segmentFrameRange(for: segment, fps: normalizedFPS)
                let shape = "\(range.lowerBound)-\(range.upperBound)-"
                    + SpeakerDiarizationProjectAssetStore.textDigest(segment.text)
                record = recordByShape[shape]
            }
            guard let record else { continue }
            appliedCount += 1
            if let lineAssignments = record.speakerLineAssignments {
                updated[offset] = segment.updatingSpeakerLineAssignments(lineAssignments)
            } else {
                updated[offset] = segment.updatingSpeaker(record.speakerID)
            }
        }
        guard appliedCount > 0 else { return }
        // Open-time hydration: no undo entry and no write-back — the sidecar
        // itself is the durable copy, and it re-applies on every open until a
        // real edit persists the attributes through the normal save paths.
        subtitles = updated
        logAutomation(
            "speaker_recognition_project_asset_restored",
            fields: [
                "project": .string(projectURL.lastPathComponent),
                "record_count": .int(sidecar.records.count),
                "applied_subtitle_count": .int(appliedCount),
                "save_generation": .int(sidecar.saveGeneration),
                "speaker_count": .int(sidecar.speakerCount),
                "status": .string("ok")
            ]
        )
    }

    private func finishStaleSpeakerDiarization(requestID: UUID) {
        guard speakerDiarizationRequestID == requestID else { return }
        speakerDiarizationTask = nil
        speakerDiarizationRequestID = nil
        speakerDiarizationProgress = nil
        speakerDiarizationLastRunSucceeded = false
        speakerDiarizationLastRunFailureDetail = nil
        logAutomation(
            "speaker_diarization_stale",
            fields: [
                "request_id": .string(requestID.uuidString),
                "status": .string("discarded")
            ]
        )
        finishSpeakerDiarizationContinuedAnalysis(success: false)
    }
}

private nonisolated struct SpeakerDiarizationAssetRequest: @unchecked Sendable {
    let asset: AVAsset
    let duration: TimeInterval
    let subtitles: [SubtitleSegment]
    let learnedProfiles: SpeakerVoiceProfileLibrary
    let maximumSpeakerCount: Int
    /// Resolved on the main actor before the task starts, so the detached run
    /// cannot observe a selection the owner changed mid-analysis.
    let engine: SpeakerDiarizationEngineID
    /// Root handed to the engine SDK. Already digest-verified.
    let engineModelDirectory: URL
    /// Captured on the main actor so the detached run reads the project the
    /// owner actually had open when they pressed start.
    let projectURL: URL?

    /// Rows the last completed run attributed, read off the project's own
    /// diarization section. Empty when there is no project or no previous run,
    /// which is exactly the first-run behavior.
    func previousRunSubtitleIDs() -> Set<UUID> {
        guard let projectURL else { return [] }
        guard case let .restored(sidecar) = SpeakerDiarizationProjectAssetStore.restore(
            projectURL: projectURL,
            expectedProjectIdentity: projectURL.lastPathComponent
        ) else {
            return []
        }
        return sidecar.assignedSubtitleIDs
    }
}

private nonisolated final class WeakSpeakerDiarizationOwner: @unchecked Sendable {
    weak var value: ContentViewModel?

    init(_ value: ContentViewModel) {
        self.value = value
    }
}
