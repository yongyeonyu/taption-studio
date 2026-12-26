@preconcurrency import AVFoundation
import Foundation
import TaptionSpeechPolicy
import TaptionSpeechRuntimeKit
import TaptionSubtitlePolicy
import UIKit

nonisolated struct AppleSpeechTranscriberSTT2PostpassOutput: Sendable {
    let rows: [WhisperRecognitionDraftRow]
    let wordTimings: [SubtitleWordTiming]
    let elapsed: TimeInterval
    let preparedRangeCount: Int
    let transcriptionChunkCount: Int
    let producedChunkCount: Int
    let analyzedDurationSeconds: TimeInterval
    let resolvedLocaleIdentifiers: [String]
    let installedAssetsDuringRecognition: Bool
}

extension ContentViewModel {
    func beginAutoCaptionContinuedAnalysis(
        components: Set<ContinuedAnalysisComponent>
    ) {
        finishAutoCaptionContinuedAnalysis(success: false)
        autoCaptionContinuedAnalysisLease = ContinuedAnalysisTaskCoordinator.shared.begin(
            components: components
        )
    }

    func updateAutoCaptionContinuedAnalysis(
        _ component: ContinuedAnalysisComponent,
        progress: Double
    ) {
        guard let lease = autoCaptionContinuedAnalysisLease else { return }
        ContinuedAnalysisTaskCoordinator.shared.update(
            component,
            progress: progress,
            lease: lease
        )
    }

    func finishAutoCaptionContinuedAnalysisComponent(
        _ component: ContinuedAnalysisComponent,
        success: Bool
    ) {
        guard let lease = autoCaptionContinuedAnalysisLease else { return }
        ContinuedAnalysisTaskCoordinator.shared.finish(
            component,
            success: success,
            lease: lease
        )
    }

    func finishAutoCaptionContinuedAnalysis(success: Bool) {
        guard let lease = autoCaptionContinuedAnalysisLease else { return }
        for component in lease.components {
            ContinuedAnalysisTaskCoordinator.shared.finish(
                component,
                success: success,
                lease: lease
            )
        }
        autoCaptionContinuedAnalysisLease = nil
    }

    @discardableResult
    func beginWhisperRecognitionRequest() -> UUID {
        let requestID = UUID()
        whisperRecognitionRequestID = requestID
        return requestID
    }

    func isCurrentWhisperRecognitionRequest(_ requestID: UUID) -> Bool {
        whisperRecognitionRequestID == requestID
    }

    func checkWhisperRecognitionRequest(_ requestID: UUID) throws {
        try Task.checkCancellation()
        guard isCurrentWhisperRecognitionRequest(requestID) else {
            throw CancellationError()
        }
    }

    func invalidateWhisperRecognitionRequest() {
        whisperRecognitionRequestID = nil
        cancelAutoCaptionCutBoundaryMagnetArm()
    }

    func finishWhisperRecognitionRequest(_ requestID: UUID) {
        guard isCurrentWhisperRecognitionRequest(requestID) else { return }
        // Owner 2026-11-30 20:02: a failed engine may have a second engine to
        // run. This is the last moment the failed run is still current, so the
        // fallback starts here: it opens a new request id, which turns the
        // cleanup below into a no-op and keeps the combined run's canonical
        // terminal waiter open for the engine that actually publishes.
        if applySTTEngineFallbackIfNeeded(failedRequestID: requestID) {
            return
        }
        sttEngineRunPlan = nil
        // A combined run may be waiting for a canonical terminal result. A
        // nil result closes the waiter on failure/cancellation; successful
        // canonical publication already consumed it below.
        signalCombinedAutoCaptionMenuCanonicalTerminal(requestID: nil)
        cancelAutoCaptionCutBoundaryMagnetArm()
        whisperRecognitionRequestID = nil
        whisperUserRecognitionTask = nil
    }

    /// A media/project replacement owns a new caption document generation.
    /// Invalidate the request before cancelling its tasks so cooperative
    /// cancellation can never publish into the replacement document.
    func cancelWhisperRecognitionForProjectTransition(
        reason: String,
        clearsProgressiveDocumentState: Bool = true
    ) {
        let cancelledRequestID = whisperRecognitionRequestID
        let hadActiveRecognition = cancelledRequestID != nil
            || whisperUserRecognitionTask != nil
            || whisperProgressiveProofTask != nil
            || whisperDeviceProofTask != nil

        invalidateWhisperRecognitionRequest()
        cancelSourceSubtitleRecognition()
        _ = requestCancelWhisperMenuModelPrewarm(
            reason: "project_transition:\(reason)"
        )
        // A user-started model install is app-owned, not document-owned, and
        // intentionally survives project replacement. Recognition-owned model
        // downloads run inside `whisperUserRecognitionTask`; their ticker uses
        // the recognition request ID and is cancelled below.
        if let cancelledRequestID,
           whisperModelDownloadProgressRequestID == cancelledRequestID {
            whisperModelDownloadProgressTask?.cancel()
            whisperModelDownloadProgressTask = nil
            whisperModelDownloadProgressRequestID = nil
        }
        whisperUserRecognitionTask?.cancel()
        whisperUserRecognitionTask = nil
        whisperProgressiveProofTask?.cancel()
        whisperProgressiveProofTask = nil
        whisperDeviceProofTask?.cancel()
        whisperDeviceProofTask = nil

        pendingWhisperProgressiveSnapshot = nil
        latestWhisperProgressiveSnapshot = nil
        pendingSpeechAutoCaptionReplacement = nil
        if clearsProgressiveDocumentState {
            whisperProgressiveProtectedRanges.removeAll()
            whisperProgressiveRecognizingSegmentIDs.removeAll()
            whisperProgressivePlaceholderSegmentIDs.removeAll()
            whisperLowConfidenceSegmentIDs.removeAll()
        }
        whisperProgressiveRecognitionDuration = nil
        whisperProgressiveRecognitionStartUptime = nil
        whisperProgressivePlaceholderInstalledUptime = nil
        whisperProgressiveLatestRuntimeMetricFields = [:]
        whisperProgressiveLatestVADMetricFields = [:]
        whisperProgressiveInteractiveEditActiveUntilUptime = nil

        guard hadActiveRecognition else { return }
        finishAutoCaptionContinuedAnalysis(success: false)
        let stt2Status: WhisperRecognitionEnsembleLaneStatus =
            whisperRecognitionMenuState.usesSTT2Candidate ? .queued : .off
        updateWhisperRecognitionMenuState(
            phase: .cancelled,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: AppUIStrings.autoCaptionStoppedMessage,
            ensembleIndicators: Self.whisperMenuEnsembleIndicators(
                stt1: .off,
                stt2: stt2Status,
                vad: .on
            )
        )
        logAutomation(
            "whisper_recognition_cancelled_for_project_transition",
            fields: [
                "reason": .string(reason),
                "request_owned": .bool(cancelledRequestID != nil),
                "status": .string("cancelled")
            ]
        )
    }

    func startWhisperRecognition(
        powerAuthorization: AutoCaptionPowerRunAuthorization? = nil
    ) {
        guard canRunWhisperMenuModelOperation else { return }
        let authorization = powerAuthorization ?? AutoCaptionPowerRunPolicy.authorization(
            route: AutoCaptionPowerDeviceSnapshot.currentRoute(),
            requestedCutPrecisionStep: clipAnalysisPrecisionStep
        )
        logAutomation(
            "auto_caption_power_authorized",
            fields: [
                "power_route": .string(authorization.route.rawValue),
                "requested_cut_precision_step": .int(authorization.requestedCutPrecisionStep),
                "effective_cut_precision_step": .int(authorization.effectiveCutPrecisionStep),
                "cut_precision_clamped": .bool(authorization.didClampCutPrecision),
                "status": .string("authorized")
            ]
        )
        // Owner 2026-08-05: the run starts on the engine the menu resolved, so
        // a pick whose model disappeared between menu open and start lands on
        // the Apple engine here instead of failing the pass.
        resolveWhisperRecognitionSelectionForInstalledModels(reason: "recognition_start")
        // Owner 2026-07-30: an empty selection is legal, and it must fail
        // closed here. Reading `selectedModelID` would silently start the
        // launch-default model the user just deselected.
        // CTR1208A03: a run armed for the Cohere engine needs no default
        // model. With none installed the selection above resolves to empty,
        // and the Cohere branch below must still be reached.
        // STTUNI1213: an armed run belongs to the combined run or to the
        // tab-only start that armed it. The tab-only token is good for this
        // start alone.
        let engineGateGenerationID = sttEngineGateGenerationID
        tabOnlySTTEngineRunGenerationID = nil
        let usesCohere = cohereTranscribeRunGate.hasArmedRun(
            forGeneration: engineGateGenerationID
        )
        guard let stt1ModelID = whisperRecognitionMenuState.stt1ModelID
            ?? (usesCohere ? WhisperRecognitionModelID.smallMultilingual : nil) else {
            rejectWhisperMenuAction(
                "start_recognition",
                modelID: .smallMultilingual,
                reason: "no_model_selected"
            )
            return
        }
        // FNR1207A01: only a run the user just confirmed in the send prompt is
        // armed. Queue runs and every other caller never are.
        if let cloudRun = cartesiaInkRunGate.consumeArmedRun(
            currentGeneration: engineGateGenerationID
        ) {
            cohereTranscribeRunGate.disarm()
            startAppleSpeechTranscriberRecognition(
                powerAuthorization: authorization,
                cloudRun: cloudRun
            )
            return
        }
        // CTR1208A03: the user's optional on-device engine, armed only for a
        // run started from the Auto Caption menu while its model is ready.
        if let cohereRun = cohereTranscribeRunGate.consumeArmedRun(
            currentGeneration: engineGateGenerationID
        ) {
            startAppleSpeechTranscriberRecognition(
                powerAuthorization: authorization,
                cohereRun: cohereRun
            )
            return
        }
        // STTUNI1213: STT1 holds a Cohere or cloud model but no run is armed
        // for it: the send was declined, the engine failed and this is its
        // fallback start, or the caller is one that never uses those engines.
        // The run executes on the device with the user's on-device pick, or
        // the launch default, and the log says which.
        let modelID: WhisperRecognitionModelID
        if stt1ModelID.isOptionalEngine {
            guard let onDeviceModelID = SpeechRecognitionInstalledModelResolution.onDeviceExecutionModelID(
                order: whisperRecognitionMenuState.modelSelectionOrder,
                installedModelIDs: whisperRecognitionMenuState.installedModelIDs,
                appleSpeechEnabled: AppleSpeechTranscriberModelAvailability.isEnabledOnCurrentDevice
            ) else {
                rejectWhisperMenuAction(
                    "start_recognition",
                    modelID: stt1ModelID,
                    reason: "no_on_device_model"
                )
                return
            }
            logAutomation(
                "stt1_optional_engine_runs_on_device",
                fields: [
                    "requested_model_id": .string(stt1ModelID.rawValue),
                    "effective_model_id": .string(onDeviceModelID.rawValue),
                    "status": .string("fallback")
                ]
            )
            modelID = onDeviceModelID
        } else {
            modelID = stt1ModelID
        }
        if modelID == .appleSpeechTranscriber {
            startAppleSpeechTranscriberRecognition(powerAuthorization: authorization)
            return
        }
        guard whisperMenuModelIsReadyForRecognition(modelID) || whisperMenuModelCanDownload(modelID) else {
            rejectWhisperMenuAction("start_recognition", modelID: modelID, reason: "model_gate")
            return
        }
        guard let recognitionSource = currentWhisperMenuRecognitionSource() else {
            rejectWhisperMenuAction("start_recognition", modelID: modelID, reason: "missing_video")
            return
        }
        guard !rejectWhisperMenuRecognitionIfMediaIsNotDecodable(
            recognitionSource,
            modelID: modelID
        ) else {
            return
        }

        // A user-started pass owns the runtime; park the background source
        // scheduler (it resumes from persisted coverage on the next trigger).
        cancelSourceSubtitleRecognition()

        let combinedMenuOwnsSequence = combinedAutoCaptionMenuOwnsAutoCaptionStage
        let cutAnalysisRequested = editorInterfaceSettings.clipAnalysisEnabled
        // A VAD silence edit changes the media timebase. Its scene analysis
        // must follow completed recognition, never overlap the old source.
        let shouldRunConcurrentCutAnalysis = cutAnalysisRequested
            && !silenceCutSplitEnabled
        let requestedCutAnalysisRoute = cutAnalysisRequested
            ? (silenceCutSplitEnabled ? "sequential_after_silence" : "automatic_concurrent")
            : "not_requested"
        let mediaSourceRevision = metadataRequestID
        let sourceRevision = mediaSourceRevision.uuidString
        beginAutoCaptionContinuedAnalysis(
            components: combinedMenuOwnsSequence
                ? [.autoCaption]
                : [.autoCaption, .vad]
        )
        // Owner contract: Auto Caption and precise video-cut analysis share one
        // foreground user action and run concurrently. Preserve existing clip
        // edits; the cut lane adds newly confirmed boundaries and gives them
        // priority in both current and future subtitle snapshot alignment.
        let concurrentCutAnalysisActive = shouldRunConcurrentCutAnalysis
            && startVideoClipAnalysisDetection(
                intent: .automaticConcurrent,
                restartActiveScan: true,
                precisionStepOverride: authorization.effectiveCutPrecisionStep,
                // The run already resolved its power route for this start, so the
                // concurrent lane must honor that same authorization instead of
                // re-reading the device and possibly disagreeing with it.
                powerRoute: authorization.route
            )
        let concurrentCutAnalysisTask = concurrentCutAnalysisActive
            ? cutBoundaryDetectionTask
            : nil
        let concurrentCutAnalysisRequestID = concurrentCutAnalysisActive
            ? cutBoundaryDetectionRequestID
            : nil
        // The start call synchronously closes any older cut batch. Capture this
        // run's switch and request only after that cleanup, before yielding the
        // main actor to the new detector callbacks.
        autoCaptionRunAlignsCutsAndGaps = autoCaptionAlignsCutsAndGapsOnStart
        autoCaptionDefersCutAlignmentUntilBothComplete = concurrentCutAnalysisActive
        autoCaptionDeferredCutAnalysisRequestID = concurrentCutAnalysisRequestID
        if cutAnalysisRequested && !concurrentCutAnalysisActive {
            autoCaptionRunAlignsCutsAndGaps = false
        }
        let effectiveCutAnalysisRoute: String
        let cutAnalysisLifecycle: String
        if !cutAnalysisRequested {
            effectiveCutAnalysisRoute = "disabled"
            cutAnalysisLifecycle = "not_requested"
        } else if concurrentCutAnalysisActive {
            effectiveCutAnalysisRoute = "automatic_concurrent"
            cutAnalysisLifecycle = "started"
        } else {
            effectiveCutAnalysisRoute = "automatic_concurrent_unavailable"
            cutAnalysisLifecycle = "failed_to_start"
        }
        logAutomation(
            "whisper_menu_cut_analysis_route",
            fields: [
                "requested_route": .string(requestedCutAnalysisRoute),
                "effective_route": .string(effectiveCutAnalysisRoute),
                "source_revision": .string(sourceRevision),
                "cut_analysis_requested": .bool(cutAnalysisRequested),
                "cut_analysis_active": .bool(concurrentCutAnalysisActive),
                "lifecycle": .string(cutAnalysisLifecycle),
                "power_route": .string("live_rechecked_at_cut_start"),
                "requested_cut_precision_step": .int(authorization.requestedCutPrecisionStep),
                "effective_cut_precision_step": .int(authorization.effectiveCutPrecisionStep)
            ]
        )

        let resourceProfile = DeviceResourceManager.currentProfile()
        let basePerformanceProfile = WhisperRecognitionPerformanceProfile.adaptiveRuntimeProgressiveProof(
            for: resourceProfile,
            modelID: modelID,
            duration: videoState.duration
        )
        let duration = Self.whisperMenuRecognitionDuration(
            videoDuration: videoState.duration,
            proofClipLimit: basePerformanceProfile.firstProofClipLimit
        )
        let livePerformanceProfile = WhisperRecognitionPerformanceProfile.adaptiveRuntimeProgressiveProof(
            for: resourceProfile,
            modelID: modelID,
            duration: duration
        ).accuracyFirstLiveDraftPublishing(modelID: modelID)
        let resourceGovernorPlaybackActive = isPlaying || playbackController.isPlaying
        let resourceGovernorEditActive = timelineDragSession != nil
        let adaptiveGovernor = AdaptiveResourceGovernor.shared
        let effectiveSignals = adaptiveGovernor.currentEffectiveSignals
        let initialGovernorState = WhisperRecognitionResourceGovernorState(
            playbackActive: resourceGovernorPlaybackActive,
            editActive: resourceGovernorEditActive,
            interactionActive: BackgroundAnalysisInteractionGate.shared.isInteractionActive,
            thermalState: effectiveSignals.thermalState,
            lowPowerModeEnabled: effectiveSignals.lowPowerModeEnabled,
            memoryPressureStage: effectiveSignals.memoryPressureStage,
            prefersMaximumPerformance: concurrentCutAnalysisActive
        )
        let resourceGovernorDecision = WhisperRecognitionResourceGovernor.governedProfile(
            baseProfile: livePerformanceProfile,
            modelID: modelID,
            state: initialGovernorState
        )
        let performanceProfile = resourceGovernorDecision.profile
        let recognitionStartedUptime = ProcessInfo.processInfo.systemUptime
        let requestedUsesLoRA = editorInterfaceSettings.autoCaptionUsesLoRA
        let requestedUsesDL = editorInterfaceSettings.autoCaptionUsesDL
        let stt2CandidateEnabled = whisperRecognitionMenuState.usesSTT2Candidate
        let stt2Status: WhisperRecognitionEnsembleLaneStatus = stt2CandidateEnabled ? .queued : .off
        let recognitionLanguage = whisperRecognitionLanguageResolution()
        let learnedPolicy = LearnedSubtitlePolicyResolution.resolve(
            requestedLanguageTag: editorInterfaceSettings.voiceInputLocaleIdentifier,
            deviceLanguageHint: recognitionLanguage.localeIdentifier,
            detectedLanguageTag: nil,
            languageIsPinned: recognitionLanguage.isPinned,
            requestedLoRA: requestedUsesLoRA,
            requestedDL: requestedUsesDL
        )
        let usesLoRA = learnedPolicy.effectiveLoRA
        let usesDL = learnedPolicy.effectiveDL
        updateWhisperRecognitionMenuState(
            phase: .recognizing,
            progressFraction: Self.whisperMenuInitialRecognitionProgress,
            detailText: "Auto Caption starting",
            ensembleIndicators: Self.whisperMenuEnsembleIndicators(stt1: .running, stt2: stt2Status, vad: .running)
        )
        statusMessage = AppUIStrings.autoCaptionStartingMessage
        let requestID = beginWhisperRecognitionRequest()
        var fields: [String: AutomationLogValue] = [
            "model_id": .string(modelID.rawValue),
            "runtime_variant": .string(
                WhisperRecognitionModelCatalog.descriptor(for: modelID)?.runtimeVariant ?? ""
            ),
            "installed_version": .string(
                whisperRecognitionMenuState.modelInstallInfosByID[modelID]?.installedVersion ?? ""
            ),
            "available_version": .string(
                whisperRecognitionMenuState.modelInstallInfosByID[modelID]?.availableVersion
                    ?? WhisperRecognitionModelCatalog.descriptor(for: modelID)?.availableVersion
                    ?? ""
            ),
            "model_cache_restored": .bool(whisperMenuModelURLsByID[modelID] != nil),
            "media_filename": .string(recognitionSource.displayName),
            "recognition_media_source": .string(recognitionSource.recognitionMediaSource),
            "subtitle_count_before_recognition": .int(subtitles.count),
            "blank_subtitle_state_before_recognition": .bool(subtitles.isEmpty),
            "video_loaded_before_recognition": .bool(isVideoLoaded),
            "selected_srt_present_before_recognition": .bool(selectedSrtURL != nil),
            "duration_sec": .double(duration),
            "clip_limit_sec": .double(performanceProfile.firstProofClipLimit),
            "duration_policy": .string("full_video"),
            "base_worker_count": .int(livePerformanceProfile.transcriptionWorkerCount),
            "worker_count": .int(performanceProfile.transcriptionWorkerCount),
            "live_accuracy_policy": .string("stable_rows_only"),
            "recognizing_rows_published": .bool(false),
            "resource_governor_policy": .string(resourceGovernorDecision.policyID),
            "resource_governor_throttled": .bool(resourceGovernorDecision.isThrottled),
            "resource_governor_playback_active": .bool(resourceGovernorPlaybackActive),
            "resource_governor_edit_active": .bool(resourceGovernorEditActive),
            "concurrent_cut_analysis_active": .bool(concurrentCutAnalysisActive),
            "cut_analysis_requested": .bool(cutAnalysisRequested),
            "cut_analysis_requested_route": .string(requestedCutAnalysisRoute),
            "cut_analysis_effective_route": .string(effectiveCutAnalysisRoute),
            "cut_analysis_source_revision": .string(sourceRevision),
            "cut_analysis_lifecycle": .string(cutAnalysisLifecycle),
            "power_route": .string(authorization.route.rawValue),
            "requested_cut_precision_step": .int(authorization.requestedCutPrecisionStep),
            "effective_cut_precision_step": .int(authorization.effectiveCutPrecisionStep),
            "combined_analysis_priority": .string("cut_exact_then_subtitle_packaging"),
            "combined_analysis_performance_mode": .string(
                concurrentCutAnalysisActive ? "foreground_concurrent_max" : "recognition_only"
            ),
            "recognition_background_task_priority": .string(
                Self.whisperRecognitionBackgroundTaskPriorityLabel(
                    modelID: modelID,
                    playbackActive: resourceGovernorPlaybackActive,
                    editActive: resourceGovernorEditActive
                )
            ),
            "live_draft_window_sec": .double(performanceProfile.firstStableWindowDuration),
            "draft_publish_batching_enabled": .bool(performanceProfile.batchesDraftSubtitlePublishes),
            "progress_fraction": .double(Self.whisperMenuInitialRecognitionProgress),
            "progress_visible": .bool(true),
            "cut_gap_alignment_enabled": .bool(autoCaptionRunAlignsCutsAndGaps),
            "auto_caption_uses_lora": .bool(usesLoRA),
            "auto_caption_uses_dl": .bool(usesDL),
            "auto_caption_lora_requested": .bool(requestedUsesLoRA),
            "auto_caption_lora_effective": .bool(usesLoRA),
            "auto_caption_lora_status": .string(learnedPolicy.loraStatus),
            "auto_caption_lora_profile_id": .string(learnedPolicy.loraProfileID ?? ""),
            "auto_caption_dl_requested": .bool(requestedUsesDL),
            "auto_caption_dl_effective": .bool(learnedPolicy.effectiveDL),
            "auto_caption_dl_status": .string(learnedPolicy.dlStatus),
            "auto_caption_dl_profile_id": .string(learnedPolicy.dlProfileID ?? ""),
            "auto_caption_policy_requested_language": .string(learnedPolicy.requestedLanguageTag),
            "auto_caption_policy_language_hint": .string(learnedPolicy.hintLanguageTag),
            "auto_caption_policy_detected_language": .string(learnedPolicy.detectedLanguageTag ?? ""),
            "auto_caption_policy_effective_language": .string(learnedPolicy.effectiveLanguageTag),
            "auto_caption_policy_language_source": .string(learnedPolicy.languageResolutionSource),
            "auto_caption_policy_resolved_language": .string(learnedPolicy.resolvedLanguage),
            "auto_caption_word_vad_refinement": .bool(true),
            "auto_caption_policy_version": .string(LanguageSubtitlePolicyLibrary.policyVersion),
            "auto_caption_policy_sha256": .string(LanguageSubtitlePolicyLibrary.bundleSHA256),
            "recognition_language_setting": .string(
                editorInterfaceSettings.voiceInputLocaleIdentifier ?? "automatic"
            ),
            "recognition_device_primary_language": .string(
                Locale.preferredLanguages.first ?? ""
            ),
            "recognition_resolved_locale": .string(recognitionLanguage.localeIdentifier),
            "recognition_language_source": .string(
                recognitionLanguage.isPinned ? "explicit_setting" : "automatic_audio_detection"
            ),
            "status": .string("started")
        ]
        let vadPreflightStatus = startWhisperRecognitionWaveformVADPreflightIfNeeded(
            recognitionSource: recognitionSource,
            duration: duration
        )
        fields["vad_preflight_status"] = .string(vadPreflightStatus)
        fields.merge(whisperMenuModelAvailabilityFields(modelID), uniquingKeysWith: { _, new in new })
        fields.merge(Self.whisperMenuEnsembleFields(stt1: .running, stt2: stt2Status, vad: .running), uniquingKeysWith: { _, new in new })
        fields.merge(
            Self.whisperMenuRecognitionRuntimeFields(
                stt2CandidateEnabled: stt2CandidateEnabled,
                resourceProfile: resourceProfile,
                vadRuntimeStatus: "pending"
            ),
            uniquingKeysWith: { _, new in new }
        )
        fields.merge(
            Self.whisperMenuRecognitionComputeFields(workerCount: performanceProfile.transcriptionWorkerCount),
            uniquingKeysWith: { _, new in new }
        )
        fields["analysis_run_id"] = .string(requestID.uuidString)
        logAutomation("whisper_menu_recognition_started", fields: fields)
        pendingWhisperProgressiveSnapshot = nil
        latestWhisperProgressiveSnapshot = nil
        whisperProgressiveRecognizingSegmentIDs.removeAll()
        whisperProgressivePlaceholderSegmentIDs.removeAll()
        whisperProgressiveRecognitionDuration = duration
        whisperProgressiveRecognitionStartUptime = recognitionStartedUptime
        whisperProgressivePlaceholderInstalledUptime = nil
        whisperProgressiveLatestRuntimeMetricFields = [:]
        whisperProgressiveLatestVADMetricFields = [:]
        pendingSpeechAutoCaptionReplacement = nil
        installWhisperProgressivePlaceholderTimeline(
            duration: duration,
            reason: "recognition_started",
            startedUptime: recognitionStartedUptime
        )

        whisperUserRecognitionTask = Task(priority: .userInitiated) { @MainActor [weak self] in
            await self?.performWhisperMenuRecognition(
                recognitionSource: recognitionSource,
                modelID: modelID,
                duration: duration,
                performanceProfile: performanceProfile,
                // Automatic is detection-pending here. Pass the user's
                // requests to the runtime; it evaluates them only after audio
                // language detection. The start log remains fail-closed.
                usesLoRA: recognitionLanguage.isPinned ? usesLoRA : requestedUsesLoRA,
                usesDL: recognitionLanguage.isPinned ? usesDL : requestedUsesDL,
                learnedPolicy: learnedPolicy,
                fallbackDepth: 0,
                requestID: requestID,
                concurrentCutAnalysisTask: concurrentCutAnalysisTask,
                concurrentCutAnalysisRequestID: concurrentCutAnalysisRequestID,
                mediaSourceRevision: mediaSourceRevision
            )
        }
    }

    @discardableResult
    private func startWhisperRecognitionWaveformVADPreflightIfNeeded(
        recognitionSource: WhisperMenuRecognitionMediaSource,
        duration: TimeInterval
    ) -> String {
        guard !combinedAutoCaptionMenuOwnsAutoCaptionStage else {
            logAutomation(
                "whisper_menu_vad_preflight_skipped",
                fields: [
                    "vad_preflight_status": .string("combined_menu_sequence"),
                    "status": .string("skipped")
                ]
            )
            return "combined_menu_sequence"
        }
        let cachedRanges = Self.whisperRecognitionVADSpeechRanges(
            from: waveformSpeechRanges,
            duration: duration
        )
        if !cachedRanges.isEmpty {
            logAutomation(
                "whisper_menu_vad_preflight_skipped",
                fields: [
                    "vad_preflight_status": .string("cached_ranges"),
                    "range_count": .int(cachedRanges.count),
                    "status": .string("skipped")
                ]
            )
            return "cached_ranges"
        }

        if case .loading = waveformSpeechRegionLoadState,
           waveformSpeechRegionSession.loadTask != nil {
            logAutomation(
                "whisper_menu_vad_preflight_skipped",
                fields: [
                    "vad_preflight_status": .string("existing_task"),
                    "status": .string("skipped")
                ]
            )
            return "existing_task"
        }

        guard editorInterfaceSettings.waveformVADEnabled else {
            logAutomation(
                "whisper_menu_vad_preflight_skipped",
                fields: [
                    "vad_preflight_status": .string("disabled"),
                    "status": .string("skipped")
                ]
            )
            return "disabled"
        }

        let hasResolvedMedia = recognitionSource.playerAsset != nil
            || (
                recognitionSource.mediaURL.isFileURL
                && FileManager.default.fileExists(atPath: recognitionSource.mediaURL.path)
            )
        guard hasResolvedMedia else {
            logAutomation(
                "whisper_menu_vad_preflight_skipped",
                fields: [
                    "vad_preflight_status": .string("missing_media"),
                    "media_filename": .string(recognitionSource.displayName),
                    "recognition_media_source": .string(recognitionSource.recognitionMediaSource),
                    "status": .string("skipped")
                ]
            )
            return "missing_media"
        }

        startManualWaveformSpeechRegionDetection(reason: .recognitionPreflight)
        let status: String
        if case .loading = waveformSpeechRegionLoadState,
           waveformSpeechRegionSession.loadTask != nil {
            status = "started"
        } else {
            status = "unavailable"
        }
        logAutomation(
            "whisper_menu_vad_preflight_requested",
            fields: [
                "vad_preflight_status": .string(status),
                "media_filename": .string(recognitionSource.displayName),
                "recognition_media_source": .string(recognitionSource.recognitionMediaSource),
                "status": .string(status)
            ]
        )
        return status
    }

    /// 665 fail-closed media preflight, shared by the WhisperKit and the Apple
    /// SpeechAnalyzer entries. Runs BEFORE any recognizing phase, progress or
    /// placeholder row is published, so a project document (or any other
    /// non-audiovisual file) can never present itself as a run that started and
    /// then died at 12 %.
    ///
    /// D-7 additionally refuses media that the OPEN project does not declare:
    /// a project opened without its media keeps the previous session's
    /// `selectedVideoURL` (`applyOpenedFCPXMLProject` records the primary source
    /// only when the file exists), so Auto Caption would transcribe the previous
    /// project's video into the currently open project.
    ///
    /// - Returns: true when the run was rejected and must not start.
    func rejectWhisperMenuRecognitionIfMediaIsNotDecodable(
        _ recognitionSource: WhisperMenuRecognitionMediaSource,
        modelID: WhisperRecognitionModelID
    ) -> Bool {
        let openProjectMedia = currentOpenProjectRecognitionMedia()
        guard let rejection = WhisperRecognitionMediaSourcePreflight.rejection(
            mediaURL: recognitionSource.mediaURL,
            hasPlayerAsset: recognitionSource.playerAsset != nil,
            openProjectMedia: openProjectMedia
        ) else {
            return false
        }
        logAutomation(
            "whisper_menu_recognition_media_preflight_rejected",
            fields: [
                "model_id": .string(modelID.rawValue),
                "reason": .string(rejection.rawValue),
                "media_filename": .string(recognitionSource.displayName),
                "media_path_extension": .string(
                    recognitionSource.mediaURL.pathExtension.lowercased()
                ),
                "recognition_media_source": .string(
                    recognitionSource.recognitionMediaSource
                ),
                "player_asset_present": .bool(recognitionSource.playerAsset != nil),
                "open_project_declared_source_count": .int(
                    openProjectMedia.declaredSourceCount
                ),
                "open_project_has_runtime_media": .bool(
                    openProjectMedia.hasAttachedRuntimeMedia
                ),
                "status": .string("rejected")
            ]
        )
        rejectWhisperMenuAction(
            "start_recognition",
            modelID: modelID,
            reason: rejection.rawValue
        )
        return true
    }

    /// D-7: the open timeline's media identity for the preflight. Sources come
    /// from the open clips themselves (the same array `applyOpenedFCPXMLProject`
    /// installs), and "runtime media attached" comes from the runtime registry
    /// that `reconcileNLERuntimeAssets` fills — including security-scoped and
    /// bookmark-resolved sources that a plain `FileManager.fileExists` misses.
    func currentOpenProjectRecognitionMedia() -> WhisperRecognitionMediaSourcePreflight.OpenProjectMedia {
        WhisperRecognitionMediaSourcePreflight.OpenProjectMedia(
            clipSourceURLs: nleTimelineClips.map(\.sourceURL),
            hasAttachedRuntimeMedia: nleTimelineClips.contains { clip in
                nleRuntimeAssetByClipID[clip.id] != nil
            }
        )
    }

    func currentWhisperMenuRecognitionSource() -> WhisperMenuRecognitionMediaSource? {
        if !nleTimelineClips.isEmpty,
           let runtimeOverrides = loadedMediaRuntimeOverrides,
           runtimeOverrides.prefersPlayerAssetWaveformReload,
           runtimeOverrides.waveformSourceID == "nle_multisource_composition",
           let asset = player?.currentItem?.asset {
            let displayName = videoState.sourceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "\(nleTimelineClips.count) clips"
                : videoState.sourceName
            return WhisperMenuRecognitionMediaSource(
                mediaURL: URL(string: "taption-nle://multisource-composition/current")!,
                displayName: displayName,
                recognitionMediaSource: "nle_player_asset",
                sharedAudioCacheSourceKey: [
                    "nle_multisource_composition",
                    runtimeOverrides.waveformCacheKey ?? "current"
                ].joined(separator: "|"),
                playerAsset: asset
            )
        }

        if let selectedVideoURL {
            let isPotentialMedia = WhisperRecognitionMediaSourcePreflight.rejection(
                mediaURL: selectedVideoURL,
                hasPlayerAsset: false
            ) == nil
            let resolvedAsset = isPotentialMedia
                ? audioEnhancementPlaybackAsset(for: selectedVideoURL)
                : nil
            let sourceKey = audioEnhancementRecognitionCacheKey(
                for: Self.whisperSharedClipAudioSourceKey(for: selectedVideoURL)
            )
            return WhisperMenuRecognitionMediaSource(
                mediaURL: selectedVideoURL,
                displayName: selectedVideoURL.lastPathComponent,
                recognitionMediaSource: "file_url",
                sharedAudioCacheSourceKey: sourceKey,
                playerAsset: resolvedAsset
            )
        }

        if let selectedPhotoLibraryVideoIdentifier,
           let asset = player?.currentItem?.asset {
            let displayName = videoState.sourceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "Photos video"
                : videoState.sourceName
            return WhisperMenuRecognitionMediaSource(
                mediaURL: URL(string: "taption-photos://selected-video/current")!,
                displayName: displayName,
                recognitionMediaSource: "photo_library_player_asset",
                sharedAudioCacheSourceKey: [
                    "photo_library",
                    selectedPhotoLibraryVideoIdentifier
                ].joined(separator: "|"),
                playerAsset: asset
            )
        }

        return nil
    }

    func stopWhisperRecognition() {
        // The user's stop applies to background source recognition too; the
        // persisted partial coverage lets a later trigger resume seamlessly.
        cancelSourceSubtitleRecognition()
        let stt2Status: WhisperRecognitionEnsembleLaneStatus = whisperRecognitionMenuState.usesSTT2Candidate ? .queued : .off
        let stoppedRequestID = whisperRecognitionRequestID
        invalidateWhisperRecognitionRequest()
        if let stoppedRequestID,
           whisperModelDownloadProgressRequestID == stoppedRequestID {
            whisperModelDownloadProgressTask?.cancel()
            whisperModelDownloadProgressTask = nil
            whisperModelDownloadProgressRequestID = nil
        }
        finishAutoCaptionContinuedAnalysis(success: false)
        let removedTemporaryRows = cleanupWhisperProgressiveTemporaryRows(reason: "stop")
        clearActiveAnalysisResumeCheckpoint(reason: "explicit_whisper_stop")
        pendingSpeechAutoCaptionReplacement = nil
        guard let task = whisperUserRecognitionTask else {
            updateWhisperRecognitionMenuState(
                phase: .cancelled,
                progressFraction: 0,
                detailText: "Auto Caption is not running",
                ensembleIndicators: Self.whisperMenuEnsembleIndicators(stt1: .off, stt2: stt2Status, vad: .on)
            )
            logAutomation(
                "whisper_menu_recognition_stop_ignored",
                fields: [
                    "reason": .string("not_running"),
                    "removed_temporary_row_count": .int(removedTemporaryRows),
                    "stt2_candidate_enabled": .bool(whisperRecognitionMenuState.usesSTT2Candidate)
                ]
            )
            return
        }
        task.cancel()
        whisperUserRecognitionTask = nil
        updateWhisperRecognitionMenuState(
            phase: .cancelled,
            progressFraction: 0,
            detailText: "Auto Caption stopped",
            ensembleIndicators: Self.whisperMenuEnsembleIndicators(stt1: .off, stt2: stt2Status, vad: .on)
        )
        statusMessage = AppUIStrings.autoCaptionStoppedMessage
        logAutomation(
            "whisper_menu_recognition_stopped",
            fields: [
                "model_id": .string(whisperRecognitionMenuState.selectedModelID.rawValue),
                "removed_temporary_row_count": .int(removedTemporaryRows),
                "stt2_candidate_enabled": .bool(whisperRecognitionMenuState.usesSTT2Candidate),
                "stt2_runtime_status": .string("not_run"),
                "vad_runtime_status": .string("not_run"),
                "status": .string("cancelled")
            ]
        )
    }

    private func performWhisperMenuRecognition(
        recognitionSource: WhisperMenuRecognitionMediaSource,
        modelID: WhisperRecognitionModelID,
        duration: TimeInterval,
        performanceProfile: WhisperRecognitionPerformanceProfile,
        usesLoRA: Bool,
        usesDL: Bool,
        learnedPolicy: LearnedSubtitlePolicyResolution,
        fallbackDepth: Int,
        requestID: UUID,
        concurrentCutAnalysisTask: Task<Void, Never>?,
        concurrentCutAnalysisRequestID: UUID?,
        mediaSourceRevision: UUID
    ) async {
        let mediaURL = recognitionSource.mediaURL
        guard isCurrentWhisperRecognitionRequest(requestID) else { return }
        defer { finishWhisperRecognitionRequest(requestID) }
        reportAutoCaptionStarted(requestID: requestID)
        let stt2CandidateEnabled = whisperRecognitionMenuState.usesSTT2Candidate
        let stt2Status: WhisperRecognitionEnsembleLaneStatus = stt2CandidateEnabled ? .queued : .off
        var recognitionModelURL: URL?
        do {
            let record = try await ensureWhisperMenuModelDownloaded(
                modelID,
                requestID: requestID
            )
            try checkWhisperRecognitionRequest(requestID)
            guard let modelURL = record.localURL ?? whisperMenuModelURLsByID[modelID] else {
                throw WhisperKitRecognitionRuntimeError.unsupportedModel
            }
            recognitionModelURL = modelURL
            whisperMenuModelURLsByID[modelID] = modelURL
            if stt2CandidateEnabled {
                let stt2ModelID = whisperRecognitionMenuState.stt2ModelID
                    ?? WhisperRecognitionSTT2Candidate.fixed.runtimeModelID
                let stt2ModelURL = installedWhisperMenuModelURL(for: stt2ModelID)
                let cacheClearTarget = Self.whisperSTT2PreparationCacheClearTarget(
                    primaryModelURL: modelURL,
                    secondaryModelURL: stt2ModelURL
                )
                let cacheClearReason: String
                if let cacheClearTarget {
                    await whisperSTT2CandidatePrewarmRuntime.clearCachedModel(at: cacheClearTarget)
                    cacheClearReason = "secondary_artifact_cleared"
                } else if stt2ModelURL == nil {
                    cacheClearReason = "secondary_artifact_unavailable"
                } else {
                    cacheClearReason = "same_artifact_as_primary"
                }
                logAutomation("whisper_menu_stt2_preparation_cache_scoped", fields: [
                    "primary_model_id": .string(modelID.rawValue),
                    "stt2_model_id": .string(stt2ModelID.rawValue),
                    "stt2_cache_clear_reason": .string(cacheClearReason),
                    "stt2_cache_clear_target": .string(cacheClearTarget?.lastPathComponent ?? ""),
                    "status": .string("ok")
                ])
                guard isCurrentWhisperRecognitionRequest(requestID) else { return }
            }
            var installed = whisperRecognitionMenuState.installedModelIDs
            installed.insert(modelID)
            let recognitionStartProgress = Self.whisperMenuRecognitionProgressAfterModelPreparation(
                previousPhase: whisperRecognitionMenuState.phase,
                currentProgress: whisperRecognitionMenuState.progressFraction
            )
            updateWhisperRecognitionMenuState(
                installedModelIDs: installed,
                phase: .recognizing,
                progressFraction: recognitionStartProgress,
                detailText: "Auto Caption running",
                ensembleIndicators: Self.whisperMenuEnsembleIndicators(stt1: .running, stt2: stt2Status, vad: .running)
            )
            updateAutoCaptionContinuedAnalysis(
                .autoCaption,
                progress: WhisperMenuContinuedPreparationStage.modelResolved.autoCaptionProgress
            )

            let preparationProgressTask = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 700_000_000)
                    guard !Task.isCancelled, let self,
                          self.isCurrentWhisperRecognitionRequest(requestID),
                          self.whisperRecognitionMenuState.phase == .recognizing else {
                        return
                    }
                    let current = self.whisperRecognitionMenuState.progressFraction
                    let next = Self.nextWhisperMenuPreparationDisplayProgress(current: current)
                    guard next > current else { return }
                    self.updateWhisperRecognitionMenuState(
                        phase: .recognizing,
                        progressFraction: next,
                        detailText: self.whisperRecognitionMenuState.detailText
                    )
                    self.reportAutoCaptionProgress(
                        requestID: requestID,
                        fraction: next,
                        stageTemplate: AppUIStrings.autoCaptionStatusProgressTemplate
                    )
                }
            }
            defer { preparationProgressTask.cancel() }

#if DEBUG
            if let rawHold = ProcessInfo.processInfo.environment[
                "TAPTION_XCUI_WHISPER_PREPARATION_HOLD_SECONDS"
            ], let holdSeconds = Double(rawHold), holdSeconds > 0 {
                let boundedHoldSeconds = min(holdSeconds, 10)
                logAutomation(
                    "whisper_menu_preparation_visual_proof_hold",
                    fields: [
                        "hold_sec": .double(boundedHoldSeconds),
                        "status": .string("started")
                    ]
                )
                try await Task.sleep(
                    nanoseconds: UInt64(boundedHoldSeconds * 1_000_000_000)
                )
                try checkWhisperRecognitionRequest(requestID)
            }
#endif

            let scratchURL = TaptionTemporaryWorkspace
                .voiceDirectory(fileManager: .default)
                .appendingPathComponent("WhisperMenuRecognition", isDirectory: true)
            let backgroundPlaybackActive = isPlaying || playbackController.isPlaying
            let backgroundEditActive = timelineDragSession != nil
            let backgroundTaskPriority = Self.whisperRecognitionBackgroundTaskPriority(
                modelID: modelID,
                playbackActive: backgroundPlaybackActive,
                editActive: backgroundEditActive
            )
            let backgroundTaskPriorityLabel = Self.whisperRecognitionBackgroundTaskPriorityLabel(
                modelID: modelID,
                playbackActive: backgroundPlaybackActive,
                editActive: backgroundEditActive
            )
            let sharedClipAudioCacheKey = Self.whisperSharedClipAudioCacheKey(
                sourceKey: recognitionSource.sharedAudioCacheSourceKey,
                duration: duration
            )
            logAutomation(
                "whisper_menu_recognition_background_lane_started",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "shared_clip_audio_cache_task_priority": .string(backgroundTaskPriorityLabel),
                    "shared_clip_audio_cache_key_length": .int(sharedClipAudioCacheKey.count),
                    "shared_clip_audio_cache_ttl_sec": .double(Self.whisperSharedClipAudioCacheTTL),
                    "resource_governor_playback_active": .bool(backgroundPlaybackActive),
                    "resource_governor_edit_active": .bool(backgroundEditActive),
                    "status": .string("started")
                ]
            )
            var inputFields = NLESourceSubtitleMediaDiagnostics.fields(for: mediaURL)
            inputFields.merge([
                "recognition_request_id": .string(requestID.uuidString),
                "recognition_media_source": .string(recognitionSource.recognitionMediaSource),
                "input_asset_provided": .bool(recognitionSource.playerAsset != nil),
                "security_scope_retained_at_dispatch": .bool(nleSecurityScopedSourceURLByKey.values.contains {
                    $0.standardizedFileURL == mediaURL.standardizedFileURL
                }),
                "shared_audio_cache_key_digest": .string(AISSProjectSourceSubtitleAssetStore.digest(sharedClipAudioCacheKey)),
                "requested_duration_sec": .double(duration),
                "status": .string("dispatched")
            ]) { _, new in new }
            logAutomation("whisper_menu_recognition_media_input", fields: inputFields)
            let reportRuntimeActivity = await whisperRecognitionRuntime.capturedActivityReporter()
            let preparationActivity = WhisperRecognitionPreparationActivity(receive: reportRuntimeActivity)
            defer { preparationActivity.finish() }
            try checkWhisperRecognitionRequest(requestID)
            let sharedClipAudioTask = Task.detached(priority: backgroundTaskPriority) {
                defer { preparationActivity.finishAudio() }
                return try await Self.whisperSharedClipAudioCacheStore.acquire(
                    key: sharedClipAudioCacheKey,
                    validate: Self.whisperRecognitionSharedClipAudioCacheIsReusable
                ) {
                    return try await Self.prepareWhisperRecognitionSharedClipAudioCache(
                        mediaURL: mediaURL,
                        sourceAsset: recognitionSource.playerAsset,
                        duration: duration,
                        scratchDirectory: scratchURL,
                        progress: { preparationActivity.reportAudio($0) }
                    )
                }
            }
            defer { sharedClipAudioTask.cancel() }
            // Until the runner takes the lease below, an early throw (model
            // prepare failure, cancelled request) must still release an
            // already-acquired lease or the extracted cache leaks for the
            // process lifetime.
            var sharedClipAudioLeaseOwnedByRunner = false
            defer {
                if !sharedClipAudioLeaseOwnedByRunner {
                    Task.detached(priority: backgroundTaskPriority) {
                        guard let lease = try? await sharedClipAudioTask.value else { return }
                        _ = await Self.whisperSharedClipAudioCacheStore.release(
                            lease,
                            ttl: Self.whisperSharedClipAudioCacheTTL
                        )
                    }
                }
            }
            let vadTask = Task { @MainActor [weak self] in
                defer { preparationActivity.finishVAD() }
                guard let sharedClipAudioLease = try? await sharedClipAudioTask.value else {
                    return WhisperRecognitionVADWindowPlan(
                        runtimeStatus: "unavailable",
                        source: "shared_clip_audio_cache_failed",
                        vadWindowPolicy: .productionDefault,
                        speechRanges: [],
                        rawRangeCount: 0,
                        rangeCount: 0,
                        coverage: 0,
                        duration: duration,
                        elapsed: 0,
                        detectorLabel: "",
                        detectorSource: "",
                        usesSharedClipAudioCache: false,
                        sharedClipAudioCacheElapsed: 0
                    )
                }
                guard let self,
                      self.isCurrentWhisperRecognitionRequest(requestID) else {
                    return WhisperRecognitionVADWindowPlan(
                        runtimeStatus: "unavailable",
                        source: "stale_recognition_request",
                        vadWindowPolicy: .productionDefault,
                        speechRanges: [],
                        rawRangeCount: 0,
                        rangeCount: 0,
                        coverage: 0,
                        duration: duration,
                        elapsed: 0,
                        detectorLabel: "",
                        detectorSource: "",
                        usesSharedClipAudioCache: false,
                        sharedClipAudioCacheElapsed: 0
                    )
                }
                return await self.prepareWhisperRecognitionVADWindowPlan(
                    mediaURL: mediaURL,
                    duration: duration,
                    sharedClipAudioCache: sharedClipAudioLease.cache,
                    requestID: requestID
                )
            }
            defer { vadTask.cancel() }
            // A cold model load can take minutes. Name it on the status line
            // so the wait does not read as a stalled run (STT3PC1206).
            let detailBeforeModelPreparation = whisperRecognitionMenuState.detailText
            updateWhisperRecognitionMenuState(
                phase: whisperRecognitionMenuState.phase,
                progressFraction: whisperRecognitionMenuState.progressFraction,
                detailText: BatchCaptionQueueStrings.activityLoadingModel
            )
            reportAutoCaptionModelLoading(requestID: requestID)
            let whisperKitPrepare = try await prepareWhisperMenuModelForRecognition(
                modelID: modelID,
                modelURL: modelURL,
                requestID: requestID,
                activityReporter: { preparationActivity.reportModel($0) }
            )
            preparationActivity.finishModel()
            if whisperRecognitionMenuState.detailText == BatchCaptionQueueStrings.activityLoadingModel {
                updateWhisperRecognitionMenuState(
                    phase: whisperRecognitionMenuState.phase,
                    progressFraction: whisperRecognitionMenuState.progressFraction,
                    detailText: detailBeforeModelPreparation
                )
            }
            try checkWhisperRecognitionRequest(requestID)
            let sharedClipAudioLease = try await sharedClipAudioTask.value
            sharedClipAudioLeaseOwnedByRunner = true
            try checkWhisperRecognitionRequest(requestID)
            updateAutoCaptionContinuedAnalysis(
                .autoCaption,
                progress: WhisperMenuContinuedPreparationStage.audioPrepared.autoCaptionProgress
            )
            defer {
                Task { @MainActor [weak self] in
                    let release = await Self.whisperSharedClipAudioCacheStore.release(
                        sharedClipAudioLease,
                        ttl: Self.whisperSharedClipAudioCacheTTL
                    )
                    guard let self,
                          self.isCurrentWhisperRecognitionRequest(requestID) else { return }
                    self.logAutomation(
                        "whisper_shared_clip_audio_cache_released",
                        fields: [
                            "key_length": .int(release.key.count),
                            "reference_count_after_release": .int(release.referenceCountAfterRelease),
                            "scheduled_for_removal": .bool(release.scheduledForRemoval),
                            "ttl_sec": .double(release.ttl),
                            "status": .string("ok")
                        ]
                    )
                }
            }
            let sharedClipAudioCache = sharedClipAudioLease.cache
            if let audioMetrics = sharedClipAudioCache.audioResult.preparationMetrics {
                logAutomation("whisper_audio_preparation_completed", fields: [
                    "recognition_request_id": .string(requestID.uuidString),
                    "duration_sec": .double(duration),
                    "cache_hit": .bool(sharedClipAudioLease.cacheHit),
                    "cache_build_elapsed_sec": .double(sharedClipAudioCache.elapsed),
                    "extraction_sec": .double(audioMetrics.extractionSeconds),
                    "measurement_sec": .double(audioMetrics.measurementSeconds),
                    "processing_sec": .double(audioMetrics.processingSeconds),
                    "reused_decoded_measurements": .bool(audioMetrics.reusedDecodedMeasurements),
                    "status": .string("completed")
                ])
            }
            let vadPlan = await vadTask.value
            try checkWhisperRecognitionRequest(requestID)
            finishAutoCaptionContinuedAnalysisComponent(
                .vad,
                success: vadPlan.runtimeStatus == "complete"
                    || vadPlan.runtimeStatus == "empty"
            )
            try checkWhisperRecognitionRequest(requestID)
            preparationActivity.finish()
            preparationProgressTask.cancel()
            if autoCaptionRunAlignsCutsAndGaps || subtitleAutoSnapToCutEnabled {
                await awaitConcurrentCutAnalysisForFinalAutoCaptionPublication(
                    task: concurrentCutAnalysisTask,
                    cutRequestID: concurrentCutAnalysisRequestID,
                    recognitionRequestID: requestID,
                    sourceRevision: mediaSourceRevision
                )
                try checkWhisperRecognitionRequest(requestID)
            }
            let cutBoundaryTimes = autoCaptionCutBoundaryTimes(duration: duration)
            updateAutoCaptionContinuedAnalysis(
                .autoCaption,
                progress: WhisperMenuContinuedPreparationStage.sttStarted.autoCaptionProgress
            )
            // Consume STT1 in a nested async scope. Returning from this helper
            // releases the stream task and its local WhisperKit reference before
            // the separate Turbo lane samples memory pressure.
            let stt1Result = try await consumeWhisperMenuSTT1ProgressiveStream(
                mediaURL: mediaURL,
                modelURL: modelURL,
                scratchURL: scratchURL,
                duration: duration,
                performanceProfile: performanceProfile,
                modelID: modelID,
                sharedClipAudioCache: sharedClipAudioCache,
                vadPlan: vadPlan,
                usesLoRA: usesLoRA,
                usesDL: usesDL,
                learnedPolicy: learnedPolicy,
                stt2Pending: stt2CandidateEnabled,
                // Keep the final STT1 packet private until the detected speech
                // language has resolved the Automatic learned-policy gates.
                // Interim windows remain visible; the final packet is published
                // once below with the effective policy and cut evidence.
                defersFinalPublication: true,
                cutBoundaryTimes: cutBoundaryTimes,
                requestID: requestID
            )
            let snapshotCount = stt1Result.snapshotCount
            let lastAudioPreprocessingMetrics = stt1Result.lastAudioPreprocessingMetrics
            let lastPacket = stt1Result.lastPacket
            let requestedLanguage = editorInterfaceSettings.voiceInputLocaleIdentifier
            let detectedLanguage = lastPacket?.detectedLocaleIdentifier
                ?? WhisperRecognitionLanguageResolver.detectSpeechLanguage(
                    in: lastPacket?.snapshot.rows.map(\.text).joined(separator: " ") ?? ""
                )
            let effectiveLearnedPolicy = LearnedSubtitlePolicyResolution.resolve(
                requestedLanguageTag: requestedLanguage,
                deviceLanguageHint: whisperRecognitionResolvedLocaleIdentifier(),
                detectedLanguageTag: detectedLanguage,
                languageIsPinned: requestedLanguage?.isEmpty == false,
                requestedLoRA: learnedPolicy.requestedLoRA,
                requestedDL: learnedPolicy.requestedDL
            )
            let effectiveUsesLoRA = effectiveLearnedPolicy.effectiveLoRA
            let effectiveUsesDL = effectiveLearnedPolicy.effectiveDL
            let preparedEmptyGaps = try await prepareWhisperEmptyGapsForFullComparison(
                primaryPacket: lastPacket, primaryModelID: modelID, primaryModelURL: modelURL,
                sourceAudioURL: sharedClipAudioCache.audioResult.audioURL, duration: duration,
                scratchDirectory: scratchURL, performanceProfile: performanceProfile,
                learnedPolicy: effectiveLearnedPolicy, cutBoundaryTimes: cutBoundaryTimes,
                requestID: requestID
            )
            let retainedSecondaryURL = preparedEmptyGaps.flatMap {
                installedWhisperMenuModelURL(for: $0.secondaryModelID)
            }
            let initialSTT2Postpass = try await performWhisperMenuSTT2Postpass(
                primaryModelID: modelID,
                primaryModelURL: modelURL,
                duration: duration,
                performanceProfile: performanceProfile,
                scratchDirectory: scratchURL,
                sharedClipAudioCache: sharedClipAudioCache,
                vadPlan: vadPlan,
                stt1FinalPacket: lastPacket,
                usesLoRA: effectiveUsesLoRA,
                usesDL: effectiveUsesDL,
                learnedPolicy: effectiveLearnedPolicy,
                cutBoundaryTimes: cutBoundaryTimes,
                requestID: requestID,
                retainSecondaryForEmptyGaps: preparedEmptyGaps?.needsSecondaryModel == true
                    ? preparedEmptyGaps?.secondaryModelID : nil
            )
            let stt2Postpass: WhisperMenuSTT2PostpassResult
            do {
                stt2Postpass = try await recoverWhisperEmptySubtitleGaps(
                    after: initialSTT2Postpass, prepared: preparedEmptyGaps, primaryPacket: lastPacket,
                    primaryModelID: modelID, primaryModelURL: modelURL,
                    sourceAudioURL: sharedClipAudioCache.audioResult.audioURL,
                    duration: duration, scratchDirectory: scratchURL,
                    performanceProfile: performanceProfile, learnedPolicy: effectiveLearnedPolicy,
                    cutBoundaryTimes: cutBoundaryTimes, requestID: requestID
                )
            } catch {
                if isCurrentWhisperRecognitionRequest(requestID), let retainedSecondaryURL {
                    await whisperSTT2CandidatePrewarmRuntime.clearCachedModel(at: retainedSecondaryURL)
                }
                throw error
            }
            if isCurrentWhisperRecognitionRequest(requestID), let retainedSecondaryURL {
                await whisperSTT2CandidatePrewarmRuntime.clearCachedModel(at: retainedSecondaryURL)
                try checkWhisperRecognitionRequest(requestID)
                logAutomation("whisper_empty_gap_secondary_cache_released", fields: [
                    "request_id": .string(requestID.uuidString),
                    "stt2_model_id": .string(preparedEmptyGaps?.secondaryModelID.rawValue ?? ""),
                    "reason": .string("postprocessing_finished")
                ])
            }
            var rawSnapshotFields: [String: AutomationLogValue] = [
                "stt_raw_snapshot_status": .string("not_saved")
            ]
            if let stt1Rows = lastPacket?.snapshot.rows,
               let projectURL = loadedAISSProjectURL {
                do {
                    try checkWhisperRecognitionRequest(requestID)
                    let stt2Rows = stt2Postpass.rawSTT2Rows ?? []
                    let projectDirectory = projectURL.deletingLastPathComponent()
                    _ = try await Task.detached(priority: .utility) {
                        try WhisperRecognitionRawSnapshotWriter.write(
                            stt1Rows: stt1Rows,
                            stt2Rows: stt2Rows,
                            mediaURL: mediaURL,
                            mediaDisplayName: recognitionSource.displayName,
                            projectDirectory: projectDirectory
                        )
                    }.value
                    try checkWhisperRecognitionRequest(requestID)
                    rawSnapshotFields = [
                        "stt_raw_snapshot_status": .string("saved"),
                        "stt_raw_snapshot_stt1_row_count": .int(stt1Rows.count),
                        "stt_raw_snapshot_stt2_row_count": .int(
                            stt2Postpass.rawSTT2Rows?.count ?? 0
                        )
                    ]
                } catch {
                    if !isCurrentWhisperRecognitionRequest(requestID) {
                        throw CancellationError()
                    }
                    rawSnapshotFields = [
                        "stt_raw_snapshot_status": .string("failed"),
                        "stt_raw_snapshot_error_type": .string(
                            String(reflecting: type(of: error))
                        )
                    ]
                }
            }
            await awaitConcurrentCutAnalysisForFinalAutoCaptionPublication(
                task: concurrentCutAnalysisTask,
                cutRequestID: concurrentCutAnalysisRequestID,
                recognitionRequestID: requestID,
                sourceRevision: mediaSourceRevision
            )
            try checkWhisperRecognitionRequest(requestID)
            if let finalPacket = stt2Postpass.finalPacket ?? lastPacket {
                try checkWhisperRecognitionRequest(requestID)
                let finalCutBoundaryTimes = autoCaptionCutBoundaryTimes(duration: duration)
                let dedup = SubtitleDocumentDeduplicationPolicy.deduplicated(
                    finalPacket.snapshot.rows,
                    wordTimings: finalPacket.snapshot.wordTimings,
                    cutBoundaryTimes: finalCutBoundaryTimes
                )
                logAutomation("subtitle_dedup_audit", fields: dedup.metrics.automationFields)
                let driftReport = STTSyncDriftAudit.audit(
                    rows: dedup.rows,
                    vadSpeechRanges: vadPlan.speechRanges
                )
                logAutomation("stt_sync_drift_audit", fields: driftReport.automationFields)
                let effectivePacket = Self.whisperPacket(
                    finalPacket,
                    replacingRows: dedup.rows,
                    resolvedLocaleIdentifier: effectiveLearnedPolicy.effectiveLanguageTag,
                    detectedLocaleIdentifier: effectiveLearnedPolicy.detectedLanguageTag,
                    dlTimingProfile: effectiveLearnedPolicy.dlTimingProfile,
                    overridesDLTimingProfile: true,
                    speechAnalysisProvenances: SpeechAnalysisProvenance.normalized(
                        finalPacket.speechAnalysisProvenances + [
                            SpeechAnalysisKnownArtifacts.learnedSubtitlePolicy(
                                effectiveLearnedPolicy,
                                usesWordVADRefinement: true
                            )
                        ]
                    )
                )
                await applyWhisperProgressiveSnapshotPreparingOffMain(
                    effectivePacket,
                    bypassPlaybackCoalescing: true,
                    recognitionRequestID: requestID
                )
                try checkWhisperRecognitionRequest(requestID)
            }
            let correctionLanguage = WordCorrectionLearningPolicy.languageKey(effectiveLearnedPolicy.effectiveLanguageTag)
            await captureWordCorrectionRecognitionBaseline(generationID: requestID, language: correctionLanguage)
            try checkWhisperRecognitionRequest(requestID)
            if autoApplyWordCorrectionsAfterRecognition {
                _ = await applyWordCorrectionsAsync(language: correctionLanguage)
                try checkWhisperRecognitionRequest(requestID)
            }
            // The final progressive packet already ran DL -> cut magnet ->
            // publish. Consume the run-scoped arm without mutating timing again.
            let cutBoundaryMagnetWasArmed = consumeAutoCaptionCutBoundaryMagnetArm()
            signalCombinedAutoCaptionMenuCanonicalTerminal(requestID: requestID)
            await Task.yield()
            let timelinePrewarmFields = prewarmWhisperPostRecognitionPlaybackTimelineCache(
                modelID: modelID,
                snapshotCount: snapshotCount
            )
            let checksumRefresh = await whisperMenuModelInstallChecksumForRefresh(
                modelID: modelID,
                modelURL: modelURL
            )
            try checkWhisperRecognitionRequest(requestID)
            let finalInstallChecksum = refreshWhisperMenuModelInstallInfoAfterPrepare(
                modelID: modelID,
                modelURL: modelURL,
                checksum: checksumRefresh.checksum
            )
            var fields: [String: AutomationLogValue] = [
                "analysis_run_id": .string(requestID.uuidString),
                "model_id": .string(modelID.rawValue),
                "snapshot_count": .int(snapshotCount),
                "subtitle_count": .int(subtitles.count),
                "live_draft_window_sec": .double(performanceProfile.firstStableWindowDuration),
                "draft_publish_batching_enabled": .bool(performanceProfile.batchesDraftSubtitlePublishes),
                "whisperkit_prepare_elapsed_sec": .double(whisperKitPrepare.elapsed),
                "whisperkit_cache_hit": .bool(whisperKitPrepare.cacheHit),
                "model_prepare_includes_whisperkit_load": .bool(true),
                "checksum": .string(finalInstallChecksum),
                "model_install_checksum_source": .string(checksumRefresh.source),
                "cut_boundary_magnet_armed": .bool(cutBoundaryMagnetWasArmed),
                "cut_gap_alignment_applied_after_publish": .bool(false),
                "auto_caption_uses_lora": .bool(effectiveUsesLoRA),
                "auto_caption_uses_dl": .bool(effectiveUsesDL),
                "auto_caption_lora_requested": .bool(effectiveLearnedPolicy.requestedLoRA),
                "auto_caption_lora_effective": .bool(effectiveLearnedPolicy.effectiveLoRA),
                "auto_caption_lora_status": .string(effectiveLearnedPolicy.loraStatus),
                "auto_caption_lora_profile_id": .string(effectiveLearnedPolicy.loraProfileID ?? ""),
                "auto_caption_dl_requested": .bool(effectiveLearnedPolicy.requestedDL),
                "auto_caption_dl_effective": .bool(effectiveLearnedPolicy.effectiveDL),
                "auto_caption_dl_status": .string(effectiveLearnedPolicy.dlStatus),
                "auto_caption_dl_profile_id": .string(effectiveLearnedPolicy.dlProfileID ?? ""),
                "auto_caption_policy_requested_language": .string(effectiveLearnedPolicy.requestedLanguageTag),
                "auto_caption_policy_language_hint": .string(effectiveLearnedPolicy.hintLanguageTag),
                "auto_caption_policy_detected_language": .string(effectiveLearnedPolicy.detectedLanguageTag ?? ""),
                "auto_caption_policy_effective_language": .string(effectiveLearnedPolicy.effectiveLanguageTag),
                "auto_caption_policy_language_source": .string(effectiveLearnedPolicy.languageResolutionSource),
                "auto_caption_policy_resolved_language": .string(effectiveLearnedPolicy.resolvedLanguage),
                "auto_caption_policy_version": .string(LanguageSubtitlePolicyLibrary.policyVersion),
                "auto_caption_policy_sha256": .string(LanguageSubtitlePolicyLibrary.bundleSHA256),
                "auto_caption_word_vad_refinement": .bool(true),
                "combined_run_speaker_started": .bool(false),
                "status": .string("ok")
            ]
            fields.merge(timelinePrewarmFields, uniquingKeysWith: { _, new in new })
            fields.merge(whisperKitPrepare.costFields, uniquingKeysWith: { _, new in new })
            fields.merge(
                Self.whisperMenuEnsembleFields(
                    stt1: .complete,
                    stt2: stt2Postpass.laneStatus,
                    vad: Self.whisperRecognitionVADLaneStatus(vadPlan.runtimeStatus)
                ),
                uniquingKeysWith: { _, new in new }
            )
            fields.merge(
                Self.whisperMenuRecognitionRuntimeFields(
                    stt2CandidateEnabled: stt2CandidateEnabled,
                    resourceProfile: DeviceResourceManager.currentProfile(),
                    vadRuntimeStatus: vadPlan.runtimeStatus
                ),
                uniquingKeysWith: { _, new in new }
            )
            // The runtime summary supplies defaults for an unexecuted STT2
            // lane. Apply the real postpass result last so completed/blocked
            // diagnostics cannot be overwritten by those defaults.
            fields.merge(stt2Postpass.fields, uniquingKeysWith: { _, new in new })
            fields.merge(rawSnapshotFields, uniquingKeysWith: { _, new in new })
            fields.merge(Self.whisperRecognitionVADFields(vadPlan), uniquingKeysWith: { _, new in new })
            fields.merge(
                Self.whisperMenuRecognitionComputeFields(workerCount: performanceProfile.transcriptionWorkerCount),
                uniquingKeysWith: { _, new in new }
            )
            fields["shared_clip_audio_cache_task_priority"] = .string(backgroundTaskPriorityLabel)
            fields["shared_clip_audio_cache_key_length"] = .int(sharedClipAudioCacheKey.count)
            fields["shared_clip_audio_cache_hit"] = .bool(sharedClipAudioLease.cacheHit)
            fields["shared_clip_audio_cache_ref_count_after_acquire"] = .int(sharedClipAudioLease.referenceCountAfterAcquire)
            fields["shared_clip_audio_cache_ttl_sec"] = .double(Self.whisperSharedClipAudioCacheTTL)
            if let lastPacket {
                fields["runtime_job_id"] = .string(lastPacket.jobID.uuidString)
                fields["window_strategy"] = .string(lastPacket.windowStrategyID.rawValue)
                fields["planned_window_count"] = .int(lastPacket.plannedWindowCount)
                fields["effective_window_sec"] = .double(lastPacket.effectiveWindowDuration)
            }
            if let lastAudioPreprocessingMetrics {
                fields.merge(
                    Self.whisperAudioPreprocessingFields(lastAudioPreprocessingMetrics),
                    uniquingKeysWith: { _, new in new }
                )
            }
            let completionMemoryPressureStage = PlaybackResourceSampler.memoryOnlySample().pressureStage
            fields.merge(
                await releaseWhisperRecognitionRuntimeCacheIfNeeded(
                    modelURL: modelURL,
                    memoryPressureStage: completionMemoryPressureStage,
                    trigger: "recognition_completed"
                ),
                uniquingKeysWith: { _, new in new }
            )
            try checkWhisperRecognitionRequest(requestID)
            fields.merge(
                Self.whisperProgressiveCompletionRuntimeFields(
                    lastPacket?.runtimeMetrics,
                    latestRuntimeMetricFields: whisperProgressiveLatestRuntimeMetricFields
                ),
                uniquingKeysWith: { _, new in new }
            )
            finishAutoCaptionContinuedAnalysisComponent(.autoCaption, success: true)
            finishAutoCaptionContinuedAnalysisComponent(
                .vad,
                success: vadPlan.runtimeStatus == "complete"
                    || vadPlan.runtimeStatus == "empty"
            )
            autoCaptionContinuedAnalysisLease = nil
            if !combinedAutoCaptionMenuOwnsAutoCaptionStage {
                clearActiveAnalysisResumeCheckpoint(reason: "whisper_recognition_completed")
            }
            updateWhisperRecognitionMenuState(
                phase: .installed,
                progressFraction: 1,
                detailText: "Auto Caption complete",
                ensembleIndicators: Self.whisperMenuEnsembleIndicators(
                    stt1: .complete,
                    stt2: stt2Postpass.laneStatus,
                    vad: Self.whisperRecognitionVADLaneStatus(vadPlan.runtimeStatus)
                )
            )
            statusMessage = AppUIStrings.autoCaptionComplete(rowCount: subtitles.count)
            refreshSubtitleLintForCurrentDocument(includeSemanticReview: true)
            logAutomation("whisper_menu_recognition_completed", fields: fields)
            // Source-subtitle structure (gated no-ops on legacy projects):
            // promote the completed pass into the raw source domain under the
            // file-priority merge, then keep transcribing whatever source
            // media the pass did not cover through the idle-time scheduler
            // (visible ranges first, remainder while the app is idle).
            promoteAutoCaptionResultToSourceSubtitleDomainIfPossible(
                reason: "auto_caption_completed"
            )
            startSourceSubtitleRecognitionIfPossible(reason: "auto_caption_remainder")
        } catch is CancellationError {
            guard isCurrentWhisperRecognitionRequest(requestID) else { return }
            let cancelInstallChecksum = await refreshWhisperMenuModelInstallInfoAfterPrepareIfAvailable(
                modelID: modelID,
                requestID: requestID
            )
            guard isCurrentWhisperRecognitionRequest(requestID) else { return }
            cleanupWhisperMenuPartialDownload(modelID: modelID, reason: "recognition_cancelled")
            let removedTemporaryRows = cleanupWhisperProgressiveTemporaryRows(reason: "cancelled")
            var fields: [String: AutomationLogValue] = [
                "analysis_run_id": .string(requestID.uuidString),
                "model_id": .string(modelID.rawValue),
                "checksum": .string(cancelInstallChecksum.checksum),
                "model_install_checksum_source": .string(cancelInstallChecksum.source),
                "removed_temporary_row_count": .int(removedTemporaryRows),
                "status": .string("cancelled")
            ]
            fields.merge(Self.whisperMenuEnsembleFields(stt1: .off, stt2: stt2Status, vad: .on), uniquingKeysWith: { _, new in new })
            fields.merge(
                Self.whisperMenuRecognitionRuntimeFields(
                    stt2CandidateEnabled: stt2CandidateEnabled,
                    resourceProfile: DeviceResourceManager.currentProfile(),
                    vadRuntimeStatus: "cancelled"
                ),
                uniquingKeysWith: { _, new in new }
            )
            fields.merge(
                Self.whisperMenuRecognitionComputeFields(workerCount: performanceProfile.transcriptionWorkerCount),
                uniquingKeysWith: { _, new in new }
            )
            let cancellationMemoryPressureStage = PlaybackResourceSampler.memoryOnlySample().pressureStage
            fields.merge(
                await releaseWhisperRecognitionRuntimeCacheIfNeeded(
                    modelURL: recognitionModelURL,
                    memoryPressureStage: cancellationMemoryPressureStage,
                    trigger: "recognition_cancelled"
                ),
                uniquingKeysWith: { _, new in new }
            )
            guard isCurrentWhisperRecognitionRequest(requestID) else { return }
            finishAutoCaptionContinuedAnalysis(success: false)
            updateWhisperRecognitionMenuState(
                phase: .cancelled,
                progressFraction: whisperRecognitionMenuState.progressFraction,
                detailText: "Auto Caption stopped",
                ensembleIndicators: Self.whisperMenuEnsembleIndicators(stt1: .off, stt2: stt2Status, vad: .failed)
            )
            logAutomation(
                "whisper_menu_recognition_cancelled",
                fields: fields
            )
        } catch {
            guard isCurrentWhisperRecognitionRequest(requestID) else { return }
            if let fallbackModelID = fallbackWhisperRecognitionModelID(
                after: error,
                failedModelID: modelID,
                fallbackDepth: fallbackDepth
            ) {
                let failedInstallChecksum = await refreshWhisperMenuModelInstallInfoAfterPrepareIfAvailable(
                    modelID: modelID,
                    requestID: requestID
                )
                guard isCurrentWhisperRecognitionRequest(requestID) else { return }
                let removedTemporaryRows = cleanupWhisperProgressiveTemporaryRows(reason: "model_runtime_fallback")
                pendingWhisperProgressiveSnapshot = nil
                latestWhisperProgressiveSnapshot = nil
                whisperProgressiveRecognizingSegmentIDs.removeAll()
                whisperProgressivePlaceholderSegmentIDs.removeAll()
                whisperProgressiveRecognitionDuration = duration
                let fallbackStartedUptime = ProcessInfo.processInfo.systemUptime
                whisperProgressiveRecognitionStartUptime = fallbackStartedUptime
                whisperProgressivePlaceholderInstalledUptime = nil
                whisperProgressiveLatestRuntimeMetricFields = [:]
                whisperProgressiveLatestVADMetricFields = [:]
                pendingSpeechAutoCaptionReplacement = nil
                let fallbackProfile = fallbackWhisperRecognitionPerformanceProfile(
                    modelID: fallbackModelID,
                    duration: duration
                )
                updateWhisperRecognitionMenuState(
                    selectedModelID: fallbackModelID,
                    phase: .recognizing,
                    progressFraction: Self.whisperMenuInitialRecognitionProgress,
                    detailText: "Auto Caption retrying with \(whisperMenuModelDisplayName(fallbackModelID))",
                    ensembleIndicators: Self.whisperMenuEnsembleIndicators(stt1: .running, stt2: stt2Status, vad: .on)
                )
                statusMessage = AppUIStrings.autoCaptionRetrying(
                model: whisperMenuModelDisplayName(fallbackModelID)
            )
                installWhisperProgressivePlaceholderTimeline(
                    duration: duration,
                    reason: "recognition_model_runtime_fallback",
                    startedUptime: fallbackStartedUptime
                )
                var fields: [String: AutomationLogValue] = [
                    "failed_model_id": .string(modelID.rawValue),
                    "fallback_model_id": .string(fallbackModelID.rawValue),
                    "checksum": .string(failedInstallChecksum.checksum),
                    "model_install_checksum_source": .string(failedInstallChecksum.source),
                    "error": .string(String(describing: error)),
                    "removed_temporary_row_count": .int(removedTemporaryRows),
                    "recognition_media_source": .string(recognitionSource.recognitionMediaSource),
                    "media_filename": .string(recognitionSource.displayName),
                    "fallback_depth": .int(fallbackDepth + 1),
                    "status": .string("retrying")
                ]
                fields.merge(Self.whisperMenuEnsembleFields(stt1: .running, stt2: stt2Status, vad: .on), uniquingKeysWith: { _, new in new })
                fields.merge(
                    Self.whisperMenuRecognitionComputeFields(workerCount: fallbackProfile.transcriptionWorkerCount),
                    uniquingKeysWith: { _, new in new }
                )
                let fallbackMemoryPressureStage = PlaybackResourceSampler.memoryOnlySample().pressureStage
                fields.merge(
                    await releaseWhisperRecognitionRuntimeCacheIfNeeded(
                        modelURL: recognitionModelURL,
                        memoryPressureStage: fallbackMemoryPressureStage,
                        trigger: "recognition_model_runtime_fallback"
                    ),
                    uniquingKeysWith: { _, new in new }
                )
                guard isCurrentWhisperRecognitionRequest(requestID) else { return }
                logAutomation("whisper_menu_recognition_model_runtime_fallback", fields: fields)
                await performWhisperMenuRecognition(
                    recognitionSource: recognitionSource,
                    modelID: fallbackModelID,
                    duration: duration,
                    performanceProfile: fallbackProfile,
                    usesLoRA: usesLoRA,
                    usesDL: usesDL,
                    learnedPolicy: learnedPolicy,
                    fallbackDepth: fallbackDepth + 1,
                    requestID: requestID,
                    concurrentCutAnalysisTask: concurrentCutAnalysisTask,
                    concurrentCutAnalysisRequestID: concurrentCutAnalysisRequestID,
                    mediaSourceRevision: mediaSourceRevision
                )
                return
            }
            let failureInstallChecksum = await refreshWhisperMenuModelInstallInfoAfterPrepareIfAvailable(
                modelID: modelID,
                requestID: requestID
            )
            guard isCurrentWhisperRecognitionRequest(requestID) else { return }
            let removedTemporaryRows = cleanupWhisperProgressiveTemporaryRows(reason: "failed")
            let preservedPublishedRowCount = subtitles.filter {
                $0.source == Self.whisperProgressiveRecognitionSourceLabel && !$0.isGap
            }.count
            var fields: [String: AutomationLogValue] = [
                "analysis_run_id": .string(requestID.uuidString),
                "model_id": .string(modelID.rawValue),
                "checksum": .string(failureInstallChecksum.checksum),
                "model_install_checksum_source": .string(failureInstallChecksum.source),
                "error": .string(String(describing: error)),
                "removed_temporary_row_count": .int(removedTemporaryRows),
                "preserved_published_row_count": .int(preservedPublishedRowCount),
                "partial_result_preserved": .bool(preservedPublishedRowCount > 0),
                "status": .string("failed")
            ]
            if let extractionError = error as? WhisperRecognitionAudioExtractionError,
               case .exportFailed(let failure) = extractionError {
                fields["audio_extraction_failure_stage"] = .string(failure.stage.rawValue)
                fields["audio_extraction_route"] = .string(failure.route.rawValue)
                fields["audio_extraction_source_start_sec"] = .double(failure.sourceStartTime)
                fields["audio_extraction_attempt_count"] = .int(failure.attemptCount)
                fields["audio_extraction_retryable"] = .bool(failure.isRetryable)
                fields["audio_extraction_retry_exhausted"] = .bool(
                    failure.isRetryable && failure.attemptCount > 1
                )
                if let duration = failure.requestedDuration {
                    fields["audio_extraction_requested_duration_sec"] = .double(duration)
                }
                if let status = failure.readerStatusRawValue {
                    fields["audio_extraction_reader_status"] = .int(status)
                }
                if let status = failure.writerStatusRawValue {
                    fields["audio_extraction_writer_status"] = .int(status)
                }
                if let domain = failure.errorDomain {
                    fields["audio_extraction_error_domain"] = .string(domain)
                }
                if let code = failure.errorCode {
                    fields["audio_extraction_error_code"] = .int(code)
                }
                if let domain = failure.underlyingErrorDomain {
                    fields["audio_extraction_underlying_error_domain"] = .string(domain)
                }
                if let code = failure.underlyingErrorCode {
                    fields["audio_extraction_underlying_error_code"] = .int(code)
                }
            }
            fields.merge(Self.whisperMenuEnsembleFields(stt1: .failed, stt2: stt2Status, vad: .on), uniquingKeysWith: { _, new in new })
            fields.merge(
                Self.whisperMenuRecognitionRuntimeFields(
                    stt2CandidateEnabled: stt2CandidateEnabled,
                    resourceProfile: DeviceResourceManager.currentProfile(),
                    vadRuntimeStatus: "failed"
                ),
                uniquingKeysWith: { _, new in new }
            )
            fields.merge(
                Self.whisperMenuRecognitionComputeFields(workerCount: performanceProfile.transcriptionWorkerCount),
                uniquingKeysWith: { _, new in new }
            )
            let failureMemoryPressureStage = PlaybackResourceSampler.memoryOnlySample().pressureStage
            fields.merge(
                await releaseWhisperRecognitionRuntimeCacheIfNeeded(
                    modelURL: recognitionModelURL,
                    memoryPressureStage: failureMemoryPressureStage,
                    trigger: "recognition_failed"
                ),
                uniquingKeysWith: { _, new in new }
            )
            guard isCurrentWhisperRecognitionRequest(requestID) else { return }
            finishAutoCaptionContinuedAnalysis(success: false)
            updateWhisperRecognitionMenuState(
                phase: .failed,
                progressFraction: whisperRecognitionMenuState.progressFraction,
                detailText: "Auto Caption failed",
                ensembleIndicators: Self.whisperMenuEnsembleIndicators(stt1: .failed, stt2: stt2Status, vad: .failed)
            )
            statusMessage = AppUIStrings.autoCaptionFailedMessage
            logAutomation("whisper_menu_recognition_failed", fields: fields)
        }
    }

    /// An explicit project language pins Whisper. Automatic retains the iPad's
    /// primary language only as a display/provenance hint; the runtime detects
    /// the language spoken in the prepared audio before decoding.
    func autoCaptionCutBoundaryTimes(duration: TimeInterval) -> [TimeInterval] {
        guard autoCaptionRunAlignsCutsAndGaps || subtitleAutoSnapToCutEnabled,
              duration.isFinite, duration > 0 else {
            return []
        }
        let fps = FrameClockSync.normalizeFPS(
            nleTimelinePrimaryFPS > 0 ? nleTimelinePrimaryFPS : videoState.normalizedFPS
        )
        guard fps > 0 else { return [] }
        return exactSubtitleAlignmentCutFrames()
            .sorted()
            .map { FrameClockSync.time(for: $0, fps: fps) }
            .filter { $0 > 0.15 && $0 < duration - 0.15 }
    }

    func whisperRecognitionLanguageResolution() -> WhisperRecognitionLanguagePinResolution {
        let deviceLocaleIdentifier = WhisperRecognitionLanguagePinPolicy.deviceLocaleIdentifier(
            preferredLanguageIdentifiers: Locale.preferredLanguages,
            currentLocaleIdentifier: Locale.current.identifier
        )
        return WhisperRecognitionLanguagePinPolicy.resolve(
            projectLocaleIdentifier: editorInterfaceSettings.voiceInputLocaleIdentifier,
            systemLocaleIdentifier: deviceLocaleIdentifier
        )
    }

    func whisperRecognitionResolvedLocaleIdentifier() -> String {
        whisperRecognitionLanguageResolution().localeIdentifier
    }

    private func consumeWhisperMenuSTT1ProgressiveStream(
        mediaURL: URL,
        modelURL: URL,
        scratchURL: URL,
        duration: TimeInterval,
        performanceProfile: WhisperRecognitionPerformanceProfile,
        modelID: WhisperRecognitionModelID,
        sharedClipAudioCache: WhisperRecognitionSharedClipAudioCache,
        vadPlan: WhisperRecognitionVADWindowPlan,
        usesLoRA: Bool,
        usesDL: Bool,
        learnedPolicy: LearnedSubtitlePolicyResolution,
        stt2Pending: Bool,
        defersFinalPublication: Bool,
        cutBoundaryTimes: [TimeInterval] = [],
        requestID: UUID
    ) async throws -> WhisperMenuSTT1ProgressiveResult {
        try checkWhisperRecognitionRequest(requestID)
        let languageResolution = whisperRecognitionLanguageResolution()
        let resumeStartTime = analysisResumeCoordinator.consumeSubtitleResumeStartTime()
        let preservedPrefixSubtitles: [SubtitleSegment]
        let preservedProtectedIDs: Set<UUID>
        let preservedDraftRows: [WhisperRecognitionDraftRow]
        if let resumeStartTime, resumeStartTime > 0 {
            preservedPrefixSubtitles = subtitles.filter {
                !$0.isGap && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            preservedProtectedIDs = Set(whisperProgressiveProtectedRanges.keys)
            preservedDraftRows = preservedPrefixSubtitles.compactMap { seg in
                let isProtected = preservedProtectedIDs.contains(seg.id)
                guard isProtected || seg.start < resumeStartTime - 0.000_1 else { return nil }
                return WhisperRecognitionDraftRow(
                    id: seg.id,
                    start: seg.start,
                    end: seg.end,
                    text: seg.text,
                    speakerID: seg.speaker,
                    confidence: nil,
                    state: isProtected ? .userEdited : .stableDraft,
                    sourceWindowID: nil
                )
            }
        } else {
            preservedPrefixSubtitles = []
            preservedProtectedIDs = []
            preservedDraftRows = []
        }
        let stream = await whisperRecognitionRuntime.transcribeSmallModelMediaProgressively(
            mediaURL: mediaURL,
            modelFolder: modelURL,
            scratchDirectory: scratchURL,
            duration: duration,
            windowDuration: performanceProfile.firstStableWindowDuration,
            localeIdentifier: languageResolution.localeIdentifier,
            decoderLanguageCode: languageResolution.decoderLanguageCode,
            vocabularyPrompt: whisperRecognitionVocabularyPrompt(),
            modelID: modelID,
            sourceLabel: Self.whisperProgressiveRecognitionSourceLabel,
            performanceProfile: performanceProfile,
            // `windowDuration` above is the *publish* cadence. It used to be the
            // decode window too, which is what starved long-form recognition of
            // context; the strategy now decides how many publish windows share
            // one decoder invocation. `AISS_WHISPER_AGGREGATED_DECODE=0` returns
            // to one decode per publish window.
            windowStrategy: .productionStrategy,
            vadSpeechRanges: vadPlan.speechRanges,
            vadAnalysisStatus: vadPlan.runtimeStatus,
            vadAnalysisProvenance: vadPlan.provenance,
            vadWindowPolicy: vadPlan.vadWindowPolicy,
            vadElapsed: vadPlan.elapsed,
            cachedClipAudioResult: sharedClipAudioCache.audioResult,
            cachedClipAudioElapsed: sharedClipAudioCache.elapsed,
            usesLanguagePackagingPolicy: usesLoRA,
            usesLearnedDLTiming: usesDL,
            usesWordVADRefinement: true,
            subtitlePolicyProvenance: languageResolution.isPinned
                ? SpeechAnalysisKnownArtifacts.learnedSubtitlePolicy(
                    learnedPolicy,
                    usesWordVADRefinement: true
                )
                : nil,
            // A-1: no 30fps substitution — an unknown rate skips quantization.
            timelineFramesPerSecond: nleTimelinePrimaryFPS > 0 ? nleTimelinePrimaryFPS : nil,
            resumeStartTime: resumeStartTime,
            cutBoundaryTimes: cutBoundaryTimes,
            maximumDecodeWindowDuration: 60,
            resourceGovernorStateProvider: { [weak self] in
                self?.whisperRecognitionResourceGovernorState() ?? .idle
            }
        )
        var snapshotCount = 0
        var lastAudioPreprocessingMetrics: WhisperRecognitionAudioProcessingMetrics?
        var lastPacket: WhisperRecognitionProgressiveSnapshotPacket?
        for try await rawPacket in stream {
            try checkWhisperRecognitionRequest(requestID)
            snapshotCount += 1
            let packet: WhisperRecognitionProgressiveSnapshotPacket
            if let resumeStartTime, resumeStartTime > 0, !preservedDraftRows.isEmpty {
                let protectedDrafts = preservedDraftRows.filter { $0.state == .userEdited }
                var splicedRows = preservedDraftRows
                for candidate in rawPacket.snapshot.rows {
                    guard candidate.end > resumeStartTime else { continue }
                    let collidesWithProtected = protectedDrafts.contains {
                        min($0.end, candidate.end) > max($0.start, candidate.start)
                    }
                    guard !collidesWithProtected else { continue }
                    let collidesWithPrefix = preservedDraftRows.contains {
                        $0.state != .userEdited
                            && $0.start < resumeStartTime
                            && min($0.end, candidate.end) > max($0.start, candidate.start)
                    }
                    if collidesWithPrefix && candidate.start < resumeStartTime {
                        continue
                    }
                    splicedRows.append(candidate)
                }
                splicedRows.sort { lhs, rhs in
                    if lhs.start != rhs.start { return lhs.start < rhs.start }
                    if lhs.end != rhs.end { return lhs.end < rhs.end }
                    return lhs.id.uuidString < rhs.id.uuidString
                }
                packet = Self.whisperPacket(
                    rawPacket,
                    replacingRows: splicedRows,
                    isFinal: rawPacket.isFinal
                )
            } else {
                packet = rawPacket
            }
            lastPacket = packet
            lastAudioPreprocessingMetrics = packet.audioPreprocessingMetrics
            let publishedPacket = packet.isFinal
                ? Self.whisperPacket(
                    packet,
                    replacingRows: packet.snapshot.rows,
                    isFinal: false
                )
                : packet
            await applyWhisperProgressiveSnapshotPreparingOffMain(
                publishedPacket,
                recognitionRequestID: requestID
            )
            if snapshotCount.isMultiple(of: 5) {
                persistPeriodicAnalysisCheckpoint()
            }
            try checkWhisperRecognitionRequest(requestID)
            let displayProgress = Self.whisperMenuRecognitionDisplayProgress(
                reported: packet.progress.fraction,
                current: whisperRecognitionMenuState.progressFraction,
                stt2Pending: stt2Pending
            )
            updateWhisperRecognitionMenuState(
                phase: .recognizing,
                progressFraction: displayProgress,
                detailText: Self.whisperProgressiveStatusMessage(
                    progress: packet.progress,
                    subtitleCount: subtitles.count,
                    displayProgress: displayProgress
                )
            )
            updateAutoCaptionContinuedAnalysis(
                .autoCaption,
                progress: displayProgress
            )
            reportAutoCaptionProgress(
                requestID: requestID,
                fraction: displayProgress,
                stageTemplate: AppUIStrings.autoCaptionStatusProgressTemplate
            )
        }
        // R2 — silence-hallucination filter. Keep this as a diagnostic on the
        // STT1 baseline: VAD can miss real speech (for example when the audio
        // track is unavailable), and deleting those rows before STT2 makes a
        // later pass unable to recover the utterance. STT1 rows are therefore
        // canonical until an explicit valid STT2 replacement/addition exists.
        if let finalPacket = lastPacket {
            let filtered = WhisperRecognitionHallucinationFilterPolicy.filter(
                rows: finalPacket.snapshot.rows,
                vadSpeechRanges: vadPlan.speechRanges
            )
            // Record candidates only. No probe amendment is made because
            // nothing was removed from the STT1 baseline. Emit the zero case
            // too so a device log can distinguish "no candidate" from an
            // older build that never measured this stage.
            logAutomation(
                "whisper_r2_hallucination_filter",
                fields: [
                    "candidate_row_count": .int(filtered.droppedRows.count),
                    "dropped_row_count": .int(0),
                    "kept_row_count": .int(finalPacket.snapshot.rows.count),
                    "preserved_stt1_row_count": .int(finalPacket.snapshot.rows.count),
                    "publication": .string("stt1_baseline_preserved"),
                    "vad_speech_range_count": .int(vadPlan.speechRanges.count)
                ]
            )
            STTWindowAccuracyProbe.shared.finish(jobID: finalPacket.jobID)
        }
        if !defersFinalPublication, let finalPacket = lastPacket {
            await applyWhisperProgressiveSnapshotPreparingOffMain(
                finalPacket,
                bypassPlaybackCoalescing: true,
                recognitionRequestID: requestID
            )
            try checkWhisperRecognitionRequest(requestID)
        }
        return WhisperMenuSTT1ProgressiveResult(
            snapshotCount: snapshotCount,
            lastAudioPreprocessingMetrics: lastAudioPreprocessingMetrics,
            lastPacket: lastPacket
        )
    }

    /// Rebuilds a progressive snapshot packet with a replacement row set,
    /// preserving all other packet/snapshot metadata. Used to expose a final
    /// decoder packet as an interim progressive publication.
    nonisolated static func resolvedWhisperDLTimingProfile(
        original: SubtitleDLTimingProfile?,
        override: SubtitleDLTimingProfile?,
        appliesOverride: Bool
    ) -> SubtitleDLTimingProfile? {
        appliesOverride ? override : original
    }

    nonisolated static func whisperPacket(
        _ packet: WhisperRecognitionProgressiveSnapshotPacket,
        replacingRows rows: [WhisperRecognitionDraftRow],
        isFinal: Bool? = nil,
        resolvedLocaleIdentifier: String? = nil,
        detectedLocaleIdentifier: String? = nil,
        dlTimingProfile: SubtitleDLTimingProfile? = nil,
        overridesDLTimingProfile: Bool = false,
        speechAnalysisProvenances: [SpeechAnalysisProvenance]? = nil,
        wordTimings: [SubtitleWordTiming]? = nil,
        dirtyRanges: [WhisperRecognitionDirtyRange]? = nil
    ) -> WhisperRecognitionProgressiveSnapshotPacket {
        WhisperRecognitionProgressiveSnapshotPacket(
            jobID: packet.jobID,
            windowID: packet.windowID,
            windowRange: packet.windowRange,
            snapshot: WhisperRecognitionDraftTimelineSnapshot(
                rows: rows,
                dirtyRanges: dirtyRanges ?? packet.snapshot.dirtyRanges,
                generatedThrough: packet.snapshot.generatedThrough,
                wordTimings: wordTimings ?? packet.snapshot.wordTimings
            ),
            progress: packet.progress,
            sequence: packet.sequence,
            isFinal: isFinal ?? packet.isFinal,
            windowStrategyID: packet.windowStrategyID,
            vadWindowPolicy: packet.vadWindowPolicy,
            plannedWindowCount: packet.plannedWindowCount,
            effectiveWindowDuration: packet.effectiveWindowDuration,
            resolvedLocaleIdentifier: resolvedLocaleIdentifier
                ?? packet.resolvedLocaleIdentifier,
            detectedLocaleIdentifier: detectedLocaleIdentifier
                ?? packet.detectedLocaleIdentifier,
            dlTimingProfile: resolvedWhisperDLTimingProfile(
                original: packet.dlTimingProfile,
                override: dlTimingProfile,
                appliesOverride: overridesDLTimingProfile
            ),
            vadSpeechRanges: packet.vadSpeechRanges,
            vadAnalysisStatus: packet.vadAnalysisStatus,
            boundaryDLDecisions: packet.boundaryDLDecisions,
            speechAnalysisProvenances: speechAnalysisProvenances
                ?? packet.speechAnalysisProvenances,
            audioPreprocessingMetrics: packet.audioPreprocessingMetrics,
            runtimeMetrics: packet.runtimeMetrics
        )
    }

    private func performWhisperMenuSTT2Postpass(
        primaryModelID: WhisperRecognitionModelID,
        primaryModelURL: URL,
        duration: TimeInterval,
        performanceProfile: WhisperRecognitionPerformanceProfile,
        scratchDirectory: URL,
        sharedClipAudioCache: WhisperRecognitionSharedClipAudioCache,
        vadPlan: WhisperRecognitionVADWindowPlan,
        stt1FinalPacket: WhisperRecognitionProgressiveSnapshotPacket?,
        usesLoRA: Bool,
        usesDL: Bool,
        learnedPolicy: LearnedSubtitlePolicyResolution,
        cutBoundaryTimes: [TimeInterval] = [],
        requestID: UUID,
        retainSecondaryForEmptyGaps: WhisperRecognitionModelID? = nil
    ) async throws -> WhisperMenuSTT2PostpassResult {
        try checkWhisperRecognitionRequest(requestID)
        let profile = DeviceResourceManager.currentProfile()
        let battery = Self.whisperMenuBatterySnapshot()
        let candidate = WhisperRecognitionSTT2Candidate.fixed
        // Owner 2026-07-29: the STT2 lane runs whichever catalog model the user
        // picked second. No new model or runtime is introduced — the fallback
        // stays the previously fixed Turbo candidate.
        let stt2ModelID = whisperRecognitionMenuState.stt2ModelID ?? candidate.runtimeModelID
        let stt2Descriptor = WhisperRecognitionModelCatalog.descriptor(for: stt2ModelID)
        let isAppleSpeechSTT2 = stt2ModelID == .appleSpeechTranscriber
        let stt2ModelURL = isAppleSpeechSTT2
            ? nil
            : installedWhisperMenuModelURL(for: stt2ModelID)
        let stt2RuntimeReady = isAppleSpeechSTT2
            ? whisperMenuModelIsReadyForRecognition(stt2ModelID)
            : stt2ModelURL != nil
        let shouldReleasePrimaryBeforeSTT2Gate =
            WhisperRecognitionSTT2LaneHandoffPolicy.shouldReleasePrimaryCacheBeforeResourceGate(
                stt2Enabled: whisperRecognitionMenuState.usesSTT2Candidate,
                primaryModelID: primaryModelID,
                candidateModelID: stt2ModelID,
                candidateInstalled: stt2RuntimeReady
            )
        if shouldReleasePrimaryBeforeSTT2Gate {
            // STT1 and Turbo must never be resident together on mobile. Sample
            // the STT2 resource gate only after the STT1 Core ML cache is gone;
            // otherwise a transient warning caused by the still-resident STT1
            // model blocks the very lane handoff that would release it.
            await whisperRecognitionRuntime.clearCachedModel(at: primaryModelURL)
            try checkWhisperRecognitionRequest(requestID)
        }
        let initialMemoryPressure = PlaybackResourceSampler.memoryOnlySample().pressureStage
        var memoryPressure = initialMemoryPressure
        var recoveryPolls = 0
        while recoveryPolls < WhisperRecognitionSTT2LaneHandoffPolicy.recoveryPollCount,
              WhisperRecognitionSTT2LaneHandoffPolicy.requiresBoundedRecoveryPoll(
                didReleasePrimaryLane: shouldReleasePrimaryBeforeSTT2Gate,
                memoryPressureStage: memoryPressure
              ) {
            try await Task.sleep(
                nanoseconds: WhisperRecognitionSTT2LaneHandoffPolicy.recoveryPollNanoseconds
            )
            try checkWhisperRecognitionRequest(requestID)
            recoveryPolls += 1
            memoryPressure = PlaybackResourceSampler.memoryOnlySample().pressureStage
        }
        let decision = WhisperRecognitionSTT2ExecutionPolicy.decision(
            stt2Enabled: whisperRecognitionMenuState.usesSTT2Candidate,
            fullComparisonRequested: whisperRecognitionMenuState.usesFullSTT2Comparison,
            internalBuild: showsWhisperSTT2CandidateControls,
            profile: profile,
            memoryPressureStage: memoryPressure
        )
        var fields: [String: AutomationLogValue] = [
            "stt2_mode": .string(decision.mode.rawValue),
            "stt2_gate_reason": .string(decision.reason),
            "stt2_model_id": .string(stt2ModelID.rawValue),
            "stt2_runtime_variant": .string(
                stt2Descriptor?.runtimeVariant ?? candidate.runtimeVariant
            ),
            "stt2_system_managed_runtime": .bool(isAppleSpeechSTT2),
            "stt2_slot_source": .string(
                whisperRecognitionMenuState.stt2ModelID == nil
                    ? "fixed_candidate_fallback"
                    : "user_selection_order"
            ),
            "stt2_full_comparison_requested": .bool(whisperRecognitionMenuState.usesFullSTT2Comparison),
            "auto_caption_uses_lora": .bool(usesLoRA),
            "auto_caption_uses_dl": .bool(usesDL),
            "auto_caption_lora_requested": .bool(learnedPolicy.requestedLoRA),
            "auto_caption_lora_effective": .bool(learnedPolicy.effectiveLoRA),
            "auto_caption_dl_requested": .bool(learnedPolicy.requestedDL),
            "auto_caption_dl_effective": .bool(learnedPolicy.effectiveDL),
            "stt2_mobile_track_presentation": .string("final_assembled_only"),
            "stt2_stt1_visible_before_postpass": .bool(true),
            "stt2_stt1_runtime_cache_released_before_gate": .bool(
                shouldReleasePrimaryBeforeSTT2Gate
            ),
            "stt2_memory_pressure_stage_before_recovery": .string(initialMemoryPressure),
            "stt2_memory_recovery_poll_count": .int(recoveryPolls),
            "memory_pressure_stage": .string(memoryPressure),
            "battery_state": .string(battery.state),
            "battery_level": .double(battery.level ?? -1)
        ]
        func applySTT2AssemblyDiagnostics(
            _ diagnostics: WhisperRecognitionSelectiveSTT2AssemblyDiagnostics
        ) {
            fields["stt2_stt1_input_row_count"] = .int(diagnostics.stt1InputRowCount)
            fields["stt2_stt1_retained_row_count"] = .int(diagnostics.stt1RetainedRowCount)
            fields["stt2_stt1_dropped_row_count"] = .int(diagnostics.stt1DroppedRowCount)
            fields["stt2_candidate_row_count"] = .int(diagnostics.stt2CandidateRowCount)
            fields["stt2_valid_candidate_row_count"] = .int(diagnostics.stt2ValidCandidateRowCount)
            fields["stt2_rejected_candidate_row_count"] = .int(diagnostics.stt2RejectedCandidateRowCount)
            fields["stt2_final_row_count"] = .int(diagnostics.finalRowCount)
            fields["stt2_stt1_input_coverage_sec"] = .double(diagnostics.stt1InputCoverageSeconds)
            fields["stt2_stt1_retained_coverage_sec"] = .double(diagnostics.stt1RetainedCoverageSeconds)
            fields["stt2_final_coverage_sec"] = .double(diagnostics.finalCoverageSeconds)
            fields["stt2_added_coverage_sec"] = .double(diagnostics.stt2AddedCoverageSeconds)
        }
        if let stt1FinalPacket {
            applySTT2AssemblyDiagnostics(
                WhisperRecognitionSelectiveSTT2AssemblyPolicy.baselineDiagnostics(
                    stt1Rows: stt1FinalPacket.snapshot.rows
                )
            )
        }
        guard decision.isAllowed else {
            fields["stt2_runtime_status"] = .string("blocked")
            let laneStatus: WhisperRecognitionEnsembleLaneStatus = decision.reason == "user_disabled"
                ? .off
                : .blocked
            logAutomation("whisper_menu_stt2_postpass_skipped", fields: fields)
            return WhisperMenuSTT2PostpassResult(
                laneStatus: laneStatus,
                fields: fields
            )
        }
        guard let stt1FinalPacket else {
            fields["stt2_runtime_status"] = .string("missing_stt1_final")
            logAutomation("whisper_menu_stt2_postpass_skipped", fields: fields)
            return WhisperMenuSTT2PostpassResult(
                laneStatus: .failed,
                fields: fields
            )
        }
        guard stt2ModelID != primaryModelID else {
            fields["stt2_runtime_status"] = .string("same_model_as_stt1")
            logAutomation("whisper_menu_stt2_postpass_skipped", fields: fields)
            return WhisperMenuSTT2PostpassResult(
                laneStatus: .blocked,
                fields: fields
            )
        }
        // Owner 2026-07-30: Apple Speech is now a first-class STT2 runtime.
        // Keep the capability gate before the runtime split so unsupported
        // system-managed combinations are reported precisely, while the
        // installed-folder requirement below remains Whisper-only.
        if let unavailability = SpeechRecognitionEngineLaneCapability.stt2Unavailability(
            stt1ModelID: primaryModelID,
            stt2ModelID: stt2ModelID
        ) {
            fields["stt2_runtime_status"] = .string(unavailability.rawValue)
            logAutomation("whisper_menu_stt2_postpass_skipped", fields: fields)
            return WhisperMenuSTT2PostpassResult(
                laneStatus: .blocked,
                fields: fields
            )
        }
        if !isAppleSpeechSTT2, stt2ModelURL == nil {
            fields["stt2_runtime_status"] = .string("model_not_installed")
            logAutomation("whisper_menu_stt2_postpass_skipped", fields: fields)
            return WhisperMenuSTT2PostpassResult(
                laneStatus: .blocked,
                fields: fields
            )
        }
        fields["stt2_stt1_runtime_cache_released"] = .bool(
            shouldReleasePrimaryBeforeSTT2Gate
        )

        updateWhisperRecognitionMenuState(
            phase: .recognizing,
            progressFraction: max(whisperRecognitionMenuState.progressFraction, 0.96),
            detailText: decision.mode == .fullComparison
                ? "Full STT2 comparison running"
                : "Selected STT2 refinement running",
            ensembleIndicators: Self.whisperMenuEnsembleIndicators(
                stt1: .complete,
                stt2: .running,
                vad: Self.whisperRecognitionVADLaneStatus(vadPlan.runtimeStatus)
            )
        )
        reportAutoCaptionProgress(
            requestID: requestID,
            fraction: max(whisperRecognitionMenuState.progressFraction, 0.96),
            stageTemplate: AppUIStrings.autoCaptionStatusProgressTemplate
        )
        logAutomation("whisper_menu_stt2_postpass_started", fields: fields)

        do {
            let stt2Rows: [WhisperRecognitionDraftRow]
            let recheckPlan: WhisperRecognitionSTT2RecheckPlan
            let elapsed: TimeInterval
            let stt2Provenances: [SpeechAnalysisProvenance]
            let stt2WordTimings: [SubtitleWordTiming]
            if isAppleSpeechSTT2 {
                if decision.mode == .fullComparison {
                    recheckPlan = WhisperRecognitionSTT2RecheckPlan(
                        ranges: [],
                        rawRangeCount: 0,
                        totalAudioDuration: duration
                    )
                } else {
                    recheckPlan = WhisperRecognitionSelectiveSTT2Planner.plan(
                        stt1Rows: stt1FinalPacket.snapshot.rows,
                        vadRanges: vadPlan.speechRanges,
                        mediaDuration: duration,
                        cutBoundaryTimes: cutBoundaryTimes
                    )
                    fields["stt2_raw_range_count"] = .int(recheckPlan.rawRangeCount)
                    fields["stt2_range_count"] = .int(recheckPlan.ranges.count)
                    fields["stt2_range_audio_sec"] = .double(recheckPlan.totalAudioDuration)
                    guard !recheckPlan.ranges.isEmpty else {
                        fields["stt2_runtime_status"] = .string("no_ranges")
                        logAutomation("whisper_menu_stt2_postpass_completed", fields: fields)
                        return WhisperMenuSTT2PostpassResult(
                            laneStatus: .complete,
                            fields: fields
                        )
                    }
                }
                let output = try await performAppleSpeechTranscriberSTT2Postpass(
                    sourceAudioURL: sharedClipAudioCache.audioResult.audioURL,
                    scratchDirectory: scratchDirectory,
                    duration: duration,
                    recheckPlan: recheckPlan,
                    mode: decision.mode,
                    usesLoRA: usesLoRA,
                    usesDL: usesDL
                )
                try checkWhisperRecognitionRequest(requestID)
                stt2Rows = output.rows
                stt2WordTimings = output.wordTimings
                elapsed = output.elapsed
                stt2Provenances = [
                    SpeechAnalysisKnownArtifacts.appleSpeechWordBoundaries(
                        languageTag: whisperRecognitionResolvedLocaleIdentifier(),
                        sourceFPS: nleTimelinePrimaryFPS > 0 ? nleTimelinePrimaryFPS : nil
                    )
                ]
                fields["stt2_prepared_range_count"] = .int(output.preparedRangeCount)
                fields["stt2_transcription_chunk_count"] = .int(output.transcriptionChunkCount)
                fields["stt2_produced_chunk_count"] = .int(output.producedChunkCount)
                fields["stt2_analyzed_duration_sec"] = .double(output.analyzedDurationSeconds)
                fields["stt2_resolved_locales"] = .string(
                    output.resolvedLocaleIdentifiers.joined(separator: ",")
                )
                fields["stt2_apple_assets_installed_during_run"] = .bool(
                    output.installedAssetsDuringRecognition
                )
                fields["stt2_execution_scope"] = .string(
                    decision.mode == .fullComparison
                        ? "whole_file_system_managed"
                        : "bounded_selective_ranges_system_managed"
                )
            } else if decision.mode == .fullComparison {
                guard let stt2ModelURL else {
                    fields["stt2_runtime_status"] = .string("model_not_installed")
                    return WhisperMenuSTT2PostpassResult(laneStatus: .blocked, fields: fields)
                }
                recheckPlan = WhisperRecognitionSTT2RecheckPlan(
                    ranges: [],
                    rawRangeCount: 0,
                    totalAudioDuration: duration
                )
                let started = ProcessInfo.processInfo.systemUptime
                // Keep model preparation inside total STT2 latency while making
                // cold preparation distinguishable from actual decoder work.
                logAutomation("whisper_menu_stt2_model_prepare_started", fields: [
                    "request_id": .string(requestID.uuidString),
                    "stt2_model_id": .string(stt2ModelID.rawValue)
                ])
                let preparation = try await whisperSTT2CandidatePrewarmRuntime.prepareSmallModel(from: stt2ModelURL)
                try checkWhisperRecognitionRequest(requestID)
                fields["stt2_model_prepare_elapsed_sec"] = .double(preparation.elapsed)
                fields["stt2_model_prepare_cache_hit"] = .bool(preparation.cacheHit)
                fields["stt2_model_prepare_joined_in_flight"] = .bool(preparation.joinedInFlight)
                logAutomation("whisper_menu_stt2_model_prepare_completed", fields: [
                    "request_id": .string(requestID.uuidString),
                    "stt2_model_id": .string(stt2ModelID.rawValue),
                    "elapsed_sec": .double(preparation.elapsed), "cache_hit": .bool(preparation.cacheHit),
                    "joined_in_flight": .bool(preparation.joinedInFlight)
                ])
                let stream = await whisperSTT2CandidatePrewarmRuntime.transcribeSmallModelMediaProgressively(
                    mediaURL: sharedClipAudioCache.audioResult.audioURL,
                    modelFolder: stt2ModelURL,
                    scratchDirectory: scratchDirectory,
                    duration: duration,
                    windowDuration: performanceProfile.firstStableWindowDuration,
                    localeIdentifier: learnedPolicy.effectiveLanguageTag,
                    decoderLanguageCode: learnedPolicy.effectiveLanguageTag
                        .split(separator: "-")
                        .first
                        .map(String.init),
                    modelID: stt2ModelID,
                    sourceLabel: "STT2 \(stt2Descriptor?.displayName ?? stt2ModelID.rawValue) Full Comparison",
                    performanceProfile: performanceProfile,
                    // STT2's full comparison pass must decode on the same terms
                    // as STT1, or the comparison measures windowing rather than
                    // the models.
                    windowStrategy: .productionStrategy,
                    vadSpeechRanges: vadPlan.speechRanges,
                    vadWindowPolicy: vadPlan.vadWindowPolicy,
                    vadElapsed: vadPlan.elapsed,
                    cachedClipAudioResult: sharedClipAudioCache.audioResult,
                    cachedClipAudioElapsed: sharedClipAudioCache.elapsed,
                    usesLanguagePackagingPolicy: usesLoRA,
                    usesLearnedDLTiming: usesDL,
                    usesWordVADRefinement: true,
                    subtitlePolicyProvenance: SpeechAnalysisKnownArtifacts.learnedSubtitlePolicy(
                        learnedPolicy,
                        usesWordVADRefinement: true
                    ),
                    timelineFramesPerSecond: nleTimelinePrimaryFPS > 0
                        ? nleTimelinePrimaryFPS
                        : nil,
                    cutBoundaryTimes: cutBoundaryTimes,
                    maximumDecodeWindowDuration: 60,
                    resourceGovernorStateProvider: { [weak self] in
                        self?.whisperRecognitionResourceGovernorState() ?? .idle
                    }
                )
                var lastSTT2Packet: WhisperRecognitionProgressiveSnapshotPacket?
                for try await packet in stream {
                    try checkWhisperRecognitionRequest(requestID)
                    lastSTT2Packet = packet
                }
                stt2Rows = lastSTT2Packet?.snapshot.rows ?? []
                stt2WordTimings = lastSTT2Packet?.snapshot.wordTimings ?? []
                stt2Provenances = lastSTT2Packet?.speechAnalysisProvenances ?? []
                elapsed = max(0, ProcessInfo.processInfo.systemUptime - started)
            } else {
                guard let stt2ModelURL else {
                    fields["stt2_runtime_status"] = .string("model_not_installed")
                    return WhisperMenuSTT2PostpassResult(laneStatus: .blocked, fields: fields)
                }
                recheckPlan = WhisperRecognitionSelectiveSTT2Planner.plan(
                    stt1Rows: stt1FinalPacket.snapshot.rows,
                    vadRanges: vadPlan.speechRanges,
                    mediaDuration: duration,
                    cutBoundaryTimes: cutBoundaryTimes
                )
                fields["stt2_raw_range_count"] = .int(recheckPlan.rawRangeCount)
                fields["stt2_range_count"] = .int(recheckPlan.ranges.count)
                fields["stt2_range_audio_sec"] = .double(recheckPlan.totalAudioDuration)
                guard !recheckPlan.ranges.isEmpty else {
                    await whisperSTT2CandidatePrewarmRuntime.clearCachedModel(at: stt2ModelURL)
                    try checkWhisperRecognitionRequest(requestID)
                    fields["stt2_runtime_status"] = .string("no_ranges")
                    logAutomation("whisper_menu_stt2_postpass_completed", fields: fields)
                    return WhisperMenuSTT2PostpassResult(
                        laneStatus: .complete,
                        fields: fields
                    )
                }
                let output = try await whisperSTT2CandidatePrewarmRuntime.transcribeSelectiveSTT2Ranges(
                    sourceAudioURL: sharedClipAudioCache.audioResult.audioURL,
                    modelFolder: stt2ModelURL,
                    scratchDirectory: scratchDirectory,
                    ranges: recheckPlan.ranges,
                    localeIdentifier: learnedPolicy.effectiveLanguageTag,
                    performanceProfile: performanceProfile,
                    modelID: stt2ModelID,
                    timelineFramesPerSecond: nleTimelinePrimaryFPS > 0
                        ? nleTimelinePrimaryFPS
                        : nil,
                    usesLanguagePackagingPolicy: usesLoRA,
                    usesLearnedDLTiming: usesDL,
                    usesWordVADRefinement: true,
                    subtitlePolicyProvenance: SpeechAnalysisKnownArtifacts.learnedSubtitlePolicy(
                        learnedPolicy,
                        usesWordVADRefinement: true
                    )
                )
                try checkWhisperRecognitionRequest(requestID)
                stt2Rows = output.rows
                stt2WordTimings = output.wordTimings
                stt2Provenances = output.speechAnalysisProvenances
                elapsed = output.elapsed
                fields["stt2_prepared_range_count"] = .int(output.preparedRangeCount)
            }

            try checkWhisperRecognitionRequest(requestID)
            let assembly = WhisperRecognitionSelectiveSTT2AssemblyPolicy.assemble(
                stt1Rows: stt1FinalPacket.snapshot.rows,
                stt2Rows: stt2Rows,
                recheckPlan: recheckPlan,
                mode: decision.mode
            )
            let assembledWordTimings = WhisperRecognitionSelectiveSTT2AssemblyPolicy
                .assembledWordTimings(
                    stt1WordTimings: stt1FinalPacket.snapshot.wordTimings,
                    stt2WordTimings: stt2WordTimings,
                    finalRows: assembly.finalRows,
                    stt2SelectedRowIDs: assembly.stt2SelectedRowIDs
                )
            var assembledFinalPacket: WhisperRecognitionProgressiveSnapshotPacket?
            if decision.mode == .selective,
               assembly.replacedRowCount > 0 || assembly.insertedRowCount > 0 {
                assembledFinalPacket = WhisperRecognitionProgressiveSnapshotPacket(
                    jobID: stt1FinalPacket.jobID,
                    windowID: stt1FinalPacket.windowID,
                    windowRange: stt1FinalPacket.windowRange,
                    snapshot: WhisperRecognitionDraftTimelineSnapshot(
                        rows: assembly.finalRows,
                        dirtyRanges: recheckPlan.ranges.map {
                            WhisperRecognitionDirtyRange(start: $0.start, end: $0.end)
                        },
                        generatedThrough: stt1FinalPacket.snapshot.generatedThrough,
                        wordTimings: assembledWordTimings
                    ),
                    progress: stt1FinalPacket.progress,
                    sequence: stt1FinalPacket.sequence,
                    isFinal: true,
                    windowStrategyID: stt1FinalPacket.windowStrategyID,
                    vadWindowPolicy: stt1FinalPacket.vadWindowPolicy,
                    plannedWindowCount: stt1FinalPacket.plannedWindowCount,
                    effectiveWindowDuration: stt1FinalPacket.effectiveWindowDuration,
                    resolvedLocaleIdentifier: learnedPolicy.effectiveLanguageTag,
                    detectedLocaleIdentifier: learnedPolicy.detectedLanguageTag,
                    dlTimingProfile: usesDL
                        ? SubtitleDLTimingProfile.forLanguageTag(
                            learnedPolicy.effectiveLanguageTag
                        )
                        : nil,
                    vadSpeechRanges: stt1FinalPacket.vadSpeechRanges,
                    vadAnalysisStatus: stt1FinalPacket.vadAnalysisStatus,
                    boundaryDLDecisions: stt1FinalPacket.boundaryDLDecisions,
                    speechAnalysisProvenances: SpeechAnalysisProvenance.normalized(
                        stt1FinalPacket.speechAnalysisProvenances + stt2Provenances
                    ),
                    audioPreprocessingMetrics: stt1FinalPacket.audioPreprocessingMetrics,
                    runtimeMetrics: stt1FinalPacket.runtimeMetrics
                )
            }
            fields["stt2_runtime_status"] = .string("completed")
            fields["stt2_latency_sec"] = .double(elapsed)
            fields["stt2_candidate_row_count"] = .int(assembly.candidateRowCount)
            fields["stt2_replaced_row_count"] = .int(assembly.replacedRowCount)
            fields["stt2_inserted_row_count"] = .int(assembly.insertedRowCount)
            applySTT2AssemblyDiagnostics(assembly.diagnostics)
            fields["stt2_final_publish_count"] = .int(
                assembly.replacedRowCount > 0 || assembly.insertedRowCount > 0 ? 1 : 0
            )
            let retainForVerification = decision.mode == .fullComparison
                && retainSecondaryForEmptyGaps == stt2ModelID && stt2ModelURL != nil
            if let stt2ModelURL, !retainForVerification {
                await whisperSTT2CandidatePrewarmRuntime.clearCachedModel(at: stt2ModelURL)
                try checkWhisperRecognitionRequest(requestID)
            }
            fields["stt2_runtime_cache_released"] = .bool(stt2ModelURL != nil && !retainForVerification)
            fields["stt2_runtime_cache_retained_for_empty_gaps"] = .bool(retainForVerification)
            logAutomation("whisper_menu_stt2_postpass_completed", fields: fields)
            return WhisperMenuSTT2PostpassResult(
                laneStatus: .complete,
                fields: fields,
                finalPacket: assembledFinalPacket,
                rawSTT2Rows: stt2Rows
            )
        } catch is CancellationError {
            if isCurrentWhisperRecognitionRequest(requestID), let stt2ModelURL {
                await whisperSTT2CandidatePrewarmRuntime.clearCachedModel(at: stt2ModelURL)
            }
            throw CancellationError()
        } catch {
            guard isCurrentWhisperRecognitionRequest(requestID) else {
                throw CancellationError()
            }
            if let stt2ModelURL {
                await whisperSTT2CandidatePrewarmRuntime.clearCachedModel(at: stt2ModelURL)
                try checkWhisperRecognitionRequest(requestID)
            }
            fields["stt2_runtime_status"] = .string("failed")
            fields["stt2_runtime_cache_released"] = .bool(stt2ModelURL != nil)
            fields["stt2_error"] = .string(String(describing: error))
            logAutomation("whisper_menu_stt2_postpass_failed", fields: fields)
            return WhisperMenuSTT2PostpassResult(
                laneStatus: .failed,
                fields: fields
            )
        }
    }

    func performAppleSpeechTranscriberSTT2Postpass(
        sourceAudioURL: URL,
        scratchDirectory: URL,
        duration: TimeInterval,
        recheckPlan: WhisperRecognitionSTT2RecheckPlan,
        mode: WhisperRecognitionSTT2ExecutionMode,
        usesLoRA: Bool,
        usesDL: Bool
    ) async throws -> AppleSpeechTranscriberSTT2PostpassOutput {
        guard await SpeechPermissionService.requestSpeechRecognitionPermission() else {
            throw AppleSpeechTranscriberRecognitionError.permissionDenied
        }
        try Task.checkCancellation()

        let started = ProcessInfo.processInfo.systemUptime
        let localeIdentifier = whisperRecognitionResolvedLocaleIdentifier()
        let probeJobID = UUID()
        defer { STTWindowAccuracyProbe.shared.finish(jobID: probeJobID) }
        let extractor = WhisperRecognitionMediaAudioExtractor()
        var temporaryAudioURLs: [URL] = []
        defer {
            for url in temporaryAudioURLs where FileManager.default.fileExists(atPath: url.path) {
                try? FileManager.default.removeItem(at: url)
            }
        }

        let requestedRanges: [WhisperRecognitionSTT2RecheckRange]
        if mode == .fullComparison {
            requestedRanges = [
                WhisperRecognitionSTT2RecheckRange(
                    start: 0,
                    end: duration,
                    reasons: [],
                    sourceRowIDs: [],
                    primaryConfidence: nil
                )
            ]
        } else {
            requestedRanges = recheckPlan.ranges
        }

        var collectedChunks: [AppleSpeechTranscriptionChunk] = []
        var resolvedLocales = Set<String>()
        var producedChunkCount = 0
        var analyzedDurationSeconds: TimeInterval = 0
        var installedAssetsDuringRecognition = false

        for range in requestedRanges {
            try Task.checkCancellation()
            let sourceForRecognition: URL
            let timeOffset: TimeInterval
            if mode == .fullComparison, range.start <= 0, range.end >= duration {
                sourceForRecognition = sourceAudioURL
                timeOffset = 0
            } else {
                let extraction = try await extractor.extractAudio(
                    request: WhisperRecognitionAudioExtractionRequest(
                        sourceMediaURL: sourceAudioURL,
                        outputDirectory: scratchDirectory
                            .appendingPathComponent("AppleSpeechSTT2", isDirectory: true),
                        maximumDuration: range.duration,
                        startTime: range.start,
                        preprocessingMode: .filterOff
                    )
                )
                temporaryAudioURLs.append(contentsOf: extraction.temporaryAudioURLs)
                sourceForRecognition = extraction.audioURL
                timeOffset = range.start
            }
            let output = try await appleSpeechTranscriberRecognitionRuntime.transcribe(
                audioURL: sourceForRecognition,
                requestedLocaleIdentifier: localeIdentifier,
                jobID: probeJobID,
                mediaDurationSeconds: range.duration
            )
            try Task.checkCancellation()
            resolvedLocales.insert(output.resolvedLocaleIdentifier)
            producedChunkCount += output.producedChunkCount
            analyzedDurationSeconds += output.analyzedDurationSeconds
            installedAssetsDuringRecognition =
                installedAssetsDuringRecognition || output.installedAssetsDuringRecognition
            collectedChunks.append(contentsOf: output.chunks.map { chunk in
                AppleSpeechTranscriptionChunk(
                    startTime: timeOffset + chunk.startTime,
                    endTime: timeOffset + chunk.endTime,
                    text: chunk.text,
                    isFinal: chunk.isFinal,
                    confidence: chunk.confidence,
                    speaker: chunk.speaker,
                    backend: chunk.backend,
                    localeIdentifier: chunk.localeIdentifier
                )
            })
        }

        let rows = SpeechAutoCaptionSegmentMapper.stt2DraftRows(
            from: collectedChunks,
            minimumDuration: max(0.1, 1 / max(1, videoState.normalizedFPS)),
            speechRanges: mode == .fullComparison ? [] : recheckPlan.ranges.map {
                RecognitionTimeRange(start: $0.start, end: $0.end)
            },
            framesPerSecond: nleTimelinePrimaryFPS > 0 ? nleTimelinePrimaryFPS : nil,
            jobID: probeJobID,
            usesLanguagePackagingPolicy: usesLoRA,
            usesLearnedDLTiming: usesDL,
            usesWordVADRefinement: true
        )
        return AppleSpeechTranscriberSTT2PostpassOutput(
            rows: rows,
            wordTimings: [],
            elapsed: max(0, ProcessInfo.processInfo.systemUptime - started),
            preparedRangeCount: requestedRanges.count,
            transcriptionChunkCount: collectedChunks.count,
            producedChunkCount: producedChunkCount,
            analyzedDurationSeconds: analyzedDurationSeconds,
            resolvedLocaleIdentifiers: resolvedLocales.sorted(),
            installedAssetsDuringRecognition: installedAssetsDuringRecognition
        )
    }

    nonisolated static func prepareWhisperRecognitionSharedClipAudioCache(
        mediaURL: URL,
        sourceAsset: AVAsset? = nil,
        duration: TimeInterval,
        scratchDirectory: URL,
        preprocessingMode: WhisperAudioPreprocessingMode = .denoisePlusClearVoice,
        progress: (@Sendable (WhisperRecognitionAudioPreparationProgress) -> Void)? = nil
    ) async throws -> WhisperRecognitionSharedClipAudioCache {
        let startedAt = ProcessInfo.processInfo.systemUptime
        let extractor = WhisperRecognitionMediaAudioExtractor()
        let maximumDuration = duration > 0 ? duration : nil
        let result: WhisperRecognitionAudioExtractionResult
        if let sourceAsset {
            result = try await extractor.extractAudio(
                request: WhisperRecognitionAudioAssetExtractionRequest(
                    sourceAsset: sourceAsset,
                    sourceMediaURL: mediaURL,
                    outputDirectory: scratchDirectory,
                    maximumDuration: maximumDuration,
                    startTime: 0,
                    preprocessingMode: preprocessingMode
                ),
                progress: progress
            )
        } else {
            result = try await extractor.extractAudio(
                request: WhisperRecognitionAudioExtractionRequest(
                    sourceMediaURL: mediaURL,
                    outputDirectory: scratchDirectory,
                    maximumDuration: maximumDuration,
                    startTime: 0,
                    preprocessingMode: preprocessingMode
                ),
                progress: progress
            )
        }
        return WhisperRecognitionSharedClipAudioCache(
            audioResult: result,
            elapsed: ProcessInfo.processInfo.systemUptime - startedAt
        )
    }

    /// A cancelled run may leave an in-memory cache entry after its temporary
    /// audio has been purged or become unreadable. Probe CAF via the PCM reader
    /// used by VAD/recognition; retain the asset check for other formats.
    nonisolated static func whisperRecognitionSharedClipAudioCacheIsReusable(
        _ cache: WhisperRecognitionSharedClipAudioCache
    ) async -> Bool {
        let audioURL = cache.audioResult.audioURL
        guard FileManager.default.fileExists(atPath: audioURL.path),
              let values = try? audioURL.resourceValues(forKeys: [.fileSizeKey]),
              (values.fileSize ?? 0) > 0 else {
            return false
        }
        if audioURL.pathExtension.lowercased() == "caf" {
            // The VAD and recognition owners both read this PCM through
            // AVAudioFile. AVURLAsset can reject the duration of an otherwise
            // valid extracted CAF and needlessly force another extraction.
            guard let file = try? AVAudioFile(
                forReading: audioURL, commonFormat: .pcmFormatInt16, interleaved: true
            ), file.length > 0, file.processingFormat.sampleRate > 0,
                  let probe = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 1),
                  (try? file.read(into: probe, frameCount: 1)) != nil else {
                return false
            }
            return probe.frameLength == 1
        }
        do {
            let asset = AVURLAsset(url: audioURL)
            let tracks = try await asset.loadTracks(withMediaType: .audio)
            guard !tracks.isEmpty else { return false }
            let duration = try await asset.load(.duration)
            return duration.isValid && duration.isNumeric && duration.seconds > 0
        } catch {
            return false
        }
    }

    nonisolated static func removeWhisperRecognitionTemporaryAudio(
        _ result: WhisperRecognitionAudioExtractionResult,
        fileManager: FileManager = .default
    ) {
        for url in result.temporaryAudioURLs where fileManager.fileExists(atPath: url.path) {
            try? fileManager.removeItem(at: url)
        }
    }
}
