@preconcurrency import AVFoundation
import Foundation
import TaptionSpeechPolicy
import TaptionSpeechRuntimeKit
import TaptionSubtitlePolicy

extension ContentViewModel {
    /// Owner 2026-07-30: any model may be assigned to STT2, but this entry
    /// Apple STT1 path has no post-pass stage, so an STT2 pick behind an Apple
    /// SpeechTranscriber STT1 is reported `blocked` rather than `off`. `off`
    /// would claim the user never asked for a second lane.
    var appleSpeechSTT1LaneSTT2Status: WhisperRecognitionEnsembleLaneStatus {
        whisperRecognitionMenuState.stt2ModelID == nil ? .off : .blocked
    }

    func startAppleSpeechTranscriberRecognition(
        powerAuthorization: AutoCaptionPowerRunAuthorization? = nil,
        cloudRun: CartesiaInkArmedRun? = nil,
        cohereRun: CohereTranscribeArmedRun? = nil
    ) {
        let powerAuthorization = powerAuthorization ?? AutoCaptionPowerRunPolicy.authorization(
            route: AutoCaptionPowerDeviceSnapshot.currentRoute(),
            requestedCutPrecisionStep: clipAnalysisPrecisionStep
        )
        let modelID = WhisperRecognitionModelID.appleSpeechTranscriber
        // The cloud engine needs no Apple speech assets on the device.
        guard cloudRun != nil || cohereRun != nil || whisperMenuModelIsReadyForRecognition(modelID) else {
            rejectWhisperMenuAction(
                "start_recognition",
                modelID: modelID,
                reason: "model_gate"
            )
            return
        }
        guard let recognitionSource = currentWhisperMenuRecognitionSource() else {
            rejectWhisperMenuAction(
                "start_recognition",
                modelID: modelID,
                reason: "missing_video"
            )
            return
        }
        // 665: same fail-closed media preflight the WhisperKit entry runs. The
        // media resolution itself is already shared
        // (`currentWhisperMenuRecognitionSource()`); this only refuses to start
        // when that resolved URL is a project document rather than media.
        guard !rejectWhisperMenuRecognitionIfMediaIsNotDecodable(
            recognitionSource,
            modelID: modelID
        ) else {
            return
        }

        cancelSourceSubtitleRecognition()
        let combinedMenuOwnsSequence = combinedAutoCaptionMenuOwnsAutoCaptionStage
        let cutAnalysisRequested = editorInterfaceSettings.clipAnalysisEnabled
        let shouldRunConcurrentCutAnalysis = cutAnalysisRequested
        let requestedCutAnalysisRoute = cutAnalysisRequested
            ? "automatic_concurrent"
            : "not_requested"
        let mediaSourceRevision = metadataRequestID
        let sourceRevision = mediaSourceRevision.uuidString
        beginAutoCaptionContinuedAnalysis(
            components: combinedMenuOwnsSequence
                ? [.autoCaption]
                : [.autoCaption, .vad]
        )
        let concurrentCutAnalysisActive = shouldRunConcurrentCutAnalysis
            && startVideoClipAnalysisDetection(
                intent: .automaticConcurrent,
                restartActiveScan: true,
                precisionStepOverride: powerAuthorization.effectiveCutPrecisionStep,
                powerRoute: nil
            )
        let concurrentCutAnalysisTask = concurrentCutAnalysisActive
            ? cutBoundaryDetectionTask
            : nil
        let concurrentCutAnalysisRequestID = concurrentCutAnalysisActive
            ? cutBoundaryDetectionRequestID
            : nil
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
            "apple_speechtranscriber_cut_analysis_route",
            fields: [
                "requested_route": .string(requestedCutAnalysisRoute),
                "effective_route": .string(effectiveCutAnalysisRoute),
                "source_revision": .string(sourceRevision),
                "cut_analysis_requested": .bool(cutAnalysisRequested),
                "cut_analysis_active": .bool(concurrentCutAnalysisActive),
                "lifecycle": .string(cutAnalysisLifecycle),
                "power_route": .string("live_rechecked_at_cut_start"),
                "requested_cut_precision_step": .int(powerAuthorization.requestedCutPrecisionStep),
                "effective_cut_precision_step": .int(powerAuthorization.effectiveCutPrecisionStep)
            ]
        )

        let duration = Self.whisperMenuRecognitionDuration(
            videoDuration: videoState.duration,
            proofClipLimit: WhisperRecognitionPerformanceProfile
                .firstProof(for: DeviceResourceManager.currentProfile())
                .firstProofClipLimit
        )
        let startedUptime = ProcessInfo.processInfo.systemUptime
        let requestedUsesLoRA = editorInterfaceSettings.autoCaptionUsesLoRA
        let requestedUsesDL = editorInterfaceSettings.autoCaptionUsesDL
        let learnedPolicy = LearnedSubtitlePolicyResolution.resolve(
            languageTag: whisperRecognitionResolvedLocaleIdentifier(),
            requestedLoRA: requestedUsesLoRA,
            requestedDL: requestedUsesDL
        )
        let usesLoRA = learnedPolicy.effectiveLoRA
        let usesDL = learnedPolicy.effectiveDL
        updateWhisperRecognitionMenuState(
            phase: .recognizing,
            progressFraction: Self.whisperMenuInitialRecognitionProgress,
            detailText: "Auto Caption starting",
            ensembleIndicators: Self.whisperMenuEnsembleIndicators(
                stt1: .running,
                stt2: cloudRun?.provider == .cartesiaInk
                    && whisperRecognitionMenuState.stt1ModelID == .cartesiaInk
                    && whisperRecognitionMenuState.stt2ModelID?.usesWhisperKitModelFolder == true
                    ? .queued : appleSpeechSTT1LaneSTT2Status,
                vad: .running
            )
        )
        statusMessage = AppUIStrings.autoCaptionStartingMessage
        pendingWhisperProgressiveSnapshot = nil
        latestWhisperProgressiveSnapshot = nil
        whisperProgressiveRecognizingSegmentIDs.removeAll()
        whisperProgressivePlaceholderSegmentIDs.removeAll()
        whisperProgressiveRecognitionDuration = duration
        whisperProgressiveRecognitionStartUptime = startedUptime
        whisperProgressivePlaceholderInstalledUptime = nil
        whisperProgressiveLatestRuntimeMetricFields = [:]
        whisperProgressiveLatestVADMetricFields = [:]
        pendingSpeechAutoCaptionReplacement = nil
        installWhisperProgressivePlaceholderTimeline(
            duration: duration,
            reason: "apple_speechtranscriber_recognition_started",
            startedUptime: startedUptime
        )

        let startedModelID: String = if let cloudRun {
            cloudRun.provider == .cartesiaInk
                ? WhisperRecognitionModelID.cartesiaInk.rawValue
                : WhisperRecognitionModelID.elevenLabsScribe.rawValue
        } else {
            modelID.rawValue
        }
        let startedRuntimeVariant: String = if let cloudRun {
            "cloud_stt_\(cloudRun.provider.rawValue)"
        } else {
            "apple_speechtranscriber_ios26"
        }
        var fields: [String: AutomationLogValue] = [
            "model_id": .string(startedModelID),
            "runtime_variant": .string(startedRuntimeVariant),
            "availability": .string(
                AppleSpeechTranscriberModelAvailability.currentStatus.rawValue
            ),
            "media_filename": .string(recognitionSource.displayName),
            "recognition_media_source": .string(
                recognitionSource.recognitionMediaSource
            ),
            "duration_sec": .double(duration),
            "concurrent_cut_analysis_active": .bool(concurrentCutAnalysisActive),
            "cut_analysis_requested": .bool(cutAnalysisRequested),
            "cut_analysis_requested_route": .string(requestedCutAnalysisRoute),
            "cut_analysis_effective_route": .string(effectiveCutAnalysisRoute),
            "cut_analysis_source_revision": .string(sourceRevision),
            "cut_analysis_lifecycle": .string(cutAnalysisLifecycle),
            "progress_fraction": .double(Self.whisperMenuInitialRecognitionProgress),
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
            "auto_caption_policy_resolved_language": .string(learnedPolicy.resolvedLanguage),
            "auto_caption_word_vad_refinement": .bool(true),
            "auto_caption_policy_version": .string(LanguageSubtitlePolicyLibrary.policyVersion),
            "auto_caption_policy_sha256": .string(LanguageSubtitlePolicyLibrary.bundleSHA256),
            "status": .string("started")
        ]
        fields.merge(
            whisperMenuModelAvailabilityFields(modelID),
            uniquingKeysWith: { _, new in new }
        )
        if let cloudRun {
            fields["requested_engine"] = .string(cloudRun.provider.rawValue)
            fields["effective_engine"] = .string(cloudRun.provider.rawValue)
            fields["provider"] = .string(cloudRun.provider.rawValue)
        }
        logAutomation("apple_speechtranscriber_recognition_started", fields: fields)

        let requestID = beginWhisperRecognitionRequest()
        whisperUserRecognitionTask = Task(
            priority: .userInitiated
        ) { @MainActor [weak self] in
            await self?.performAppleSpeechTranscriberRecognition(
                recognitionSource: recognitionSource,
                duration: duration,
                usesLoRA: usesLoRA,
                usesDL: usesDL,
                learnedPolicy: learnedPolicy,
                requestID: requestID,
                concurrentCutAnalysisTask: concurrentCutAnalysisTask,
                concurrentCutAnalysisRequestID: concurrentCutAnalysisRequestID,
                mediaSourceRevision: mediaSourceRevision,
                cloudRun: cloudRun,
                cohereRun: cohereRun
            )
        }
    }

    private func performAppleSpeechTranscriberRecognition(
        recognitionSource: WhisperMenuRecognitionMediaSource,
        duration: TimeInterval,
        usesLoRA: Bool,
        usesDL: Bool,
        learnedPolicy: LearnedSubtitlePolicyResolution,
        requestID: UUID,
        concurrentCutAnalysisTask: Task<Void, Never>?,
        concurrentCutAnalysisRequestID: UUID?,
        mediaSourceRevision: UUID,
        cloudRun: CartesiaInkArmedRun? = nil,
        cohereRun: CohereTranscribeArmedRun? = nil
    ) async {
        guard isCurrentWhisperRecognitionRequest(requestID) else { return }
        defer { finishWhisperRecognitionRequest(requestID) }
        reportAutoCaptionStarted(requestID: requestID)
        let secondary = whisperRecognitionMenuState.stt2ModelID
        let hybrid = cloudRun?.provider == .cartesiaInk
            && whisperRecognitionMenuState.stt1ModelID == .cartesiaInk
            && secondary?.usesWhisperKitModelFolder == true
        var lane = appleSpeechSTT1LaneSTT2Status
        var reviewReason = whisperRecognitionMenuState.stt2LaneUnavailability?.rawValue ?? ""
        var repaired = 0
        var temporaryAudioURLs: [URL] = []
        defer {
            for url in temporaryAudioURLs {
                try? FileManager.default.removeItem(at: url)
            }
        }
        // One probe job per recognition run. The runtime emits the
        // `stt_window_accuracy_probe` records for this id so the Apple baseline
        // can be compared against Whisper before any windowing change is
        // attempted. Released on every exit so a cancelled or failed run cannot
        // leave retained window state behind.
        let probeJobID = UUID()
        defer { STTWindowAccuracyProbe.shared.finish(jobID: probeJobID) }

        do {
            if cloudRun == nil, cohereRun == nil {
                guard await SpeechPermissionService.requestSpeechRecognitionPermission() else {
                    throw AppleSpeechTranscriberRecognitionError.permissionDenied
                }
            }
            try checkWhisperRecognitionRequest(requestID)
            let vadTask = Task { @MainActor in
                await prepareWhisperRecognitionVADWindowPlan(
                    mediaURL: recognitionSource.mediaURL,
                    duration: duration,
                    requestID: requestID
                )
            }
            defer { vadTask.cancel() }
            updateWhisperRecognitionMenuState(
                phase: .recognizing,
                progressFraction: 0.12,
                detailText: "Preparing audio",
                ensembleIndicators: Self.whisperMenuEnsembleIndicators(
                    stt1: .running,
                    stt2: hybrid ? .queued : .off,
                    vad: .running
                )
            )
            updateAutoCaptionContinuedAnalysis(
                .autoCaption,
                progress: 0.12
            )
            reportAutoCaptionProgress(
                requestID: requestID,
                fraction: 0.12,
                stageTemplate: AppUIStrings.autoCaptionPreparingAudioProgressTemplate
            )

            let scratchURL = TaptionTemporaryWorkspace
                .voiceDirectory(fileManager: .default)
                .appendingPathComponent(
                    "AppleSpeechTranscriberRecognition",
                    isDirectory: true
                )
            let extractor = WhisperRecognitionMediaAudioExtractor()
            let extractionResult: WhisperRecognitionAudioExtractionResult
            if let sourceAsset = recognitionSource.playerAsset {
                extractionResult = try await extractor.extractAudio(
                    request: WhisperRecognitionAudioAssetExtractionRequest(
                        sourceAsset: sourceAsset,
                        sourceMediaURL: recognitionSource.mediaURL,
                        outputDirectory: scratchURL,
                        maximumDuration: duration,
                        preprocessingMode: .filterOff
                    )
                )
            } else {
                extractionResult = try await extractor.extractAudio(
                    request: WhisperRecognitionAudioExtractionRequest(
                        sourceMediaURL: recognitionSource.mediaURL,
                        outputDirectory: scratchURL,
                        maximumDuration: duration,
                        preprocessingMode: .filterOff
                    )
                )
            }
            temporaryAudioURLs = extractionResult.temporaryAudioURLs
            try checkWhisperRecognitionRequest(requestID)
            updateWhisperRecognitionMenuState(
                phase: .recognizing,
                progressFraction: 0.2,
                detailText: cohereRun != nil
                    ? AppUIStrings.cohereRecognizingDetail
                    : cloudRun == nil
                    ? "Apple Speech transcribing"
                    : (cloudRun?.provider ?? .cartesiaInk).copy.sendingDetail
            )
            updateAutoCaptionContinuedAnalysis(
                .autoCaption,
                progress: 0.2
            )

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
            let localeIdentifier = whisperRecognitionResolvedLocaleIdentifier()
            let output: AppleSpeechTranscriberRecognitionOutput
            var cohereDiagnostics: CohereTranscribeRunDiagnostics?
            var resolvedVADPlan: WhisperRecognitionVADWindowPlan?
            if let cohereRun {
                // CTR1208A03: Cohere gives text only, so the speech sections
                // have to be known before it decodes: they are the subtitle
                // times. Without them the run falls back to the default engine.
                let speechPlan = await vadTask.value
                resolvedVADPlan = speechPlan
                try checkWhisperRecognitionRequest(requestID)
                let requestedLanguage = editorInterfaceSettings.voiceInputLocaleIdentifier
                let cohereResult = try await cohereTranscribeRunGate.transcribe(
                    run: cohereRun,
                    extractedAudioURL: extractionResult.audioURL,
                    speechRanges: speechPlan.speechRanges,
                    speechSectionsAreKnown: speechPlan.runtimeStatus == "complete"
                        || speechPlan.runtimeStatus == "empty",
                    pinnedLocaleIdentifier: requestedLanguage?.isEmpty == false
                        ? requestedLanguage
                        : nil,
                    resolvedLocaleIdentifier: localeIdentifier,
                    mediaDurationSeconds: duration,
                    cutBoundaryTimes: cutBoundaryTimes,
                    onProgress: { [weak self] fraction in
                        Task { @MainActor [weak self] in
                            guard let self,
                                  self.isCurrentWhisperRecognitionRequest(requestID),
                                  self.whisperRecognitionMenuState.phase == .recognizing else { return }
                            let progress = 0.2 + 0.6 * min(1, max(0, fraction))
                            guard progress > self.whisperRecognitionMenuState.progressFraction else { return }
                            self.updateWhisperRecognitionMenuState(
                                phase: .recognizing,
                                progressFraction: progress,
                                detailText: AppUIStrings.cohereRecognizingDetail
                            )
                            self.updateAutoCaptionContinuedAnalysis(.autoCaption, progress: progress)
                            self.reportAutoCaptionProgress(
                                requestID: requestID,
                                fraction: progress,
                                stageTemplate: AppUIStrings.autoCaptionStatusProgressTemplate
                            )
                        }
                    }
                )
                output = cohereResult.output
                cohereDiagnostics = cohereResult.diagnostics
            } else if let cloudRun {
                // Extracted audio only, to the confirmed provider, with the
                // user's key (FNR1207A01, ELB1209A01).
                let cloudVADPlan: WhisperRecognitionVADWindowPlan
                if duration > 300 || !cutBoundaryTimes.isEmpty {
                    cloudVADPlan = await vadTask.value
                    resolvedVADPlan = cloudVADPlan
                    try checkWhisperRecognitionRequest(requestID)
                } else {
                    cloudVADPlan = WhisperRecognitionVADWindowPlan(
                        runtimeStatus: "not_run", source: "short_cloud_skip",
                        vadWindowPolicy: .productionDefault, speechRanges: [],
                        rawRangeCount: 0, rangeCount: 0, coverage: 0, duration: duration,
                        elapsed: 0, detectorLabel: "", detectorSource: "",
                        usesSharedClipAudioCache: false, sharedClipAudioCacheElapsed: 0
                    )
                }
                let wavURL = extractionResult.audioURL
                    .deletingPathExtension()
                    .appendingPathExtension(cloudRun.provider.temporaryAudioExtension)
                temporaryAudioURLs.append(wavURL)
                var lastLoggedPhase: CloudSTTProgressPhase?
                let cloudHeartbeatTask = Task { @MainActor [weak self] in
                    while !Task.isCancelled {
                        try? await Task.sleep(nanoseconds: 4_000_000_000)
                        guard !Task.isCancelled, let self,
                              self.isCurrentWhisperRecognitionRequest(requestID),
                              self.whisperRecognitionMenuState.phase == .recognizing else {
                            return
                        }
                        let current = self.whisperRecognitionMenuState.progressFraction
                        let stageTemplate: String = switch lastLoggedPhase {
                        case .preparingWAV:
                            AppUIStrings.autoCaptionPreparingAudioProgressTemplate
                        case .buildingRequest, .uploading:
                            AppUIStrings.autoCaptionUploadingProgressTemplate
                        default:
                            AppUIStrings.autoCaptionWaitingServerProgressTemplate
                        }
                        self.reportAutoCaptionProgress(
                            requestID: requestID,
                            fraction: current,
                            stageTemplate: stageTemplate
                        )
                    }
                }
                defer { cloudHeartbeatTask.cancel() }
                output = try await cartesiaInkRunGate.transcribe(
                    extractedAudioURL: extractionResult.audioURL,
                    wavURL: wavURL,
                    localeIdentifier: localeIdentifier,
                    mediaDurationSeconds: duration,
                    provider: cloudRun.provider,
                    vadSpeechRanges: cloudVADPlan.speechRanges,
                    cutBoundaryTimes: cutBoundaryTimes,
                    onProgress: { [weak self] update in
                        Task { @MainActor [weak self] in
                            guard let self,
                                  self.isCurrentWhisperRecognitionRequest(requestID),
                                  self.whisperRecognitionMenuState.phase == .recognizing else { return }
                            let mapped = 0.20 + 0.70 * min(1, max(0, update.fraction))
                            let progress = max(mapped, self.whisperRecognitionMenuState.progressFraction)
                            let detail: String
                            switch update.phase {
                            case .preparingWAV:
                                detail = "Preparing audio"
                            case .buildingRequest, .uploading:
                                detail = cloudRun.provider.copy.sendingDetail
                            case .waitingForServer, .decodingResponse:
                                detail = cloudRun.provider.copy.transcribingDetail
                            }
                            self.updateWhisperRecognitionMenuState(
                                phase: .recognizing,
                                progressFraction: progress,
                                detailText: detail
                            )
                            self.updateAutoCaptionContinuedAnalysis(.autoCaption, progress: progress)
                            let stageTemplate: String
                            switch update.phase {
                            case .preparingWAV:
                                stageTemplate = AppUIStrings.autoCaptionPreparingAudioProgressTemplate
                            case .buildingRequest, .uploading:
                                stageTemplate = AppUIStrings.autoCaptionUploadingProgressTemplate
                            case .waitingForServer, .decodingResponse:
                                stageTemplate = AppUIStrings.autoCaptionWaitingServerProgressTemplate
                            }
                            self.reportAutoCaptionProgress(
                                requestID: requestID,
                                fraction: progress,
                                stageTemplate: stageTemplate
                            )
                            if update.phase != lastLoggedPhase {
                                lastLoggedPhase = update.phase
                                self.logAutomation("cloud_stt_stage_progress", fields: [
                                    "provider": .string(cloudRun.provider.rawValue),
                                    "phase": .string(update.phase.rawValue),
                                    "progress_fraction": .double(progress),
                                    "audio_duration_sec": .double(duration),
                                    "bytes_sent": .int(Int(update.bytesSent ?? -1)),
                                    "total_bytes": .int(Int(update.totalBytes ?? -1)),
                                    "status": .string("running")
                                ])
                            }
                        }
                    }
                )
                try checkWhisperRecognitionRequest(requestID)
                let postCloudProgress = max(0.92, whisperRecognitionMenuState.progressFraction)
                updateWhisperRecognitionMenuState(
                    phase: .recognizing,
                    progressFraction: postCloudProgress,
                    detailText: cloudRun.provider.copy.transcribingDetail
                )
                updateAutoCaptionContinuedAnalysis(.autoCaption, progress: postCloudProgress)
                reportAutoCaptionProgress(
                    requestID: requestID,
                    fraction: postCloudProgress,
                    stageTemplate: AppUIStrings.autoCaptionWaitingServerProgressTemplate
                )
                logAutomation("cloud_stt_request_completed", fields: [
                    "provider": .string(cloudRun.provider.rawValue),
                    "chunk_count": .int(output.chunks.count),
                    "elapsed_sec": .double(output.elapsed),
                    "resolved_locale": .string(output.resolvedLocaleIdentifier),
                    "status": .string("ok")
                ])
            } else {
                let appleVADPlan: WhisperRecognitionVADWindowPlan
                if duration > 240 || !cutBoundaryTimes.isEmpty {
                    appleVADPlan = await vadTask.value
                    resolvedVADPlan = appleVADPlan
                    try checkWhisperRecognitionRequest(requestID)
                } else {
                    appleVADPlan = WhisperRecognitionVADWindowPlan(
                        runtimeStatus: "not_run", source: "short_apple_skip",
                        vadWindowPolicy: .productionDefault, speechRanges: [],
                        rawRangeCount: 0, rangeCount: 0, coverage: 0, duration: duration,
                        elapsed: 0, detectorLabel: "", detectorSource: "",
                        usesSharedClipAudioCache: false, sharedClipAudioCacheElapsed: 0
                    )
                }
                let appleProgressTask = Task { @MainActor [weak self] in
                    while !Task.isCancelled {
                        try? await Task.sleep(nanoseconds: 1_500_000_000)
                        guard !Task.isCancelled, let self,
                              self.isCurrentWhisperRecognitionRequest(requestID),
                              self.whisperRecognitionMenuState.phase == .recognizing else {
                            return
                        }
                        let current = self.whisperRecognitionMenuState.progressFraction
                        let next = min(0.90, max(current, 0.22) + 0.03)
                        self.updateWhisperRecognitionMenuState(
                            phase: .recognizing,
                            progressFraction: next,
                            detailText: "Apple Speech transcribing"
                        )
                        self.updateAutoCaptionContinuedAnalysis(.autoCaption, progress: next)
                        self.reportAutoCaptionProgress(
                            requestID: requestID,
                            fraction: next,
                            stageTemplate: AppUIStrings.autoCaptionStatusProgressTemplate
                        )
                    }
                }
                defer { appleProgressTask.cancel() }
                output = try await appleSpeechTranscriberRecognitionRuntime.transcribe(
                    audioURL: extractionResult.audioURL,
                    requestedLocaleIdentifier: localeIdentifier,
                    jobID: probeJobID,
                    mediaDurationSeconds: duration,
                    vadSpeechRanges: appleVADPlan.speechRanges,
                    cutBoundaryTimes: cutBoundaryTimes,
                    scratchDirectory: scratchURL
                )
            }
            try checkWhisperRecognitionRequest(requestID)

            var chunks = output.chunks
            if hybrid, let secondary {
                let gate = WhisperRecognitionSTT2ExecutionPolicy.decision(
                    stt2Enabled: true, fullComparisonRequested: false,
                    internalBuild: showsWhisperSTT2CandidateControls,
                    profile: DeviceResourceManager.currentProfile(),
                    memoryPressureStage: PlaybackResourceSampler.memoryOnlySample().pressureStage
                )
                reviewReason = gate.reason
                if gate.isAllowed, let folder = installedWhisperMenuModelURL(for: secondary) {
                    var indices = [Int]()
                    var remaining = WhisperRecognitionSelectiveSTT2Planner.maximumAudioDuration
                    for index in chunks.indices {
                        let chunk = chunks[index]
                        let length = chunk.endTime - chunk.startTime
                        guard chunk.startTime >= 0, chunk.endTime <= duration,
                              (0.3...8.0).contains(length), length <= remaining,
                              CartesiaWhisperReview.suspect(chunk.text) else { continue }
                        indices.append(index)
                        remaining -= length
                        if indices.count == WhisperRecognitionSelectiveSTT2Planner.maximumRangeCount { break }
                    }
                    let ranges = indices.map { index in
                        let chunk = chunks[index]
                        return WhisperRecognitionSTT2RecheckRange(
                            start: chunk.startTime, end: chunk.endTime, reasons: [],
                            sourceRowIDs: [], primaryConfidence: nil
                        )
                    }
                    if ranges.isEmpty {
                        reviewReason = "no_suspect_chunks"
                        lane = .off
                    } else {
                        updateWhisperRecognitionMenuState(
                            phase: .recognizing, progressFraction: whisperRecognitionMenuState.progressFraction,
                            detailText: "Whisper",
                            ensembleIndicators: Self.whisperMenuEnsembleIndicators(
                                stt1: .complete, stt2: .running, vad: .running
                            )
                        )
                        do {
                            let result = try await whisperSTT2CandidatePrewarmRuntime.transcribeSelectiveSTT2Ranges(
                                sourceAudioURL: extractionResult.audioURL, modelFolder: folder,
                                scratchDirectory: scratchURL, ranges: ranges,
                                localeIdentifier: output.resolvedLocaleIdentifier,
                                performanceProfile: .balancedFirstProof, modelID: secondary
                            )
                            try checkWhisperRecognitionRequest(requestID)
                            for index in indices {
                                let c = chunks[index]
                                let rows = result.rows.filter {
                                    $0.start >= c.startTime - 0.05 && $0.end <= c.endTime + 0.05
                                        && $0.end > c.startTime && $0.start < c.endTime
                                }
                                guard rows.count == 1, let row = rows.first,
                                      (row.confidence ?? 0) >= 0.75,
                                      CartesiaWhisperReview.accepts(c.text, row.text) else { continue }
                                chunks[index] = AppleSpeechTranscriptionChunk(
                                    startTime: c.startTime, endTime: c.endTime, text: row.text,
                                    isFinal: c.isFinal, confidence: row.confidence, speaker: c.speaker,
                                    backend: c.backend, localeIdentifier: c.localeIdentifier
                                )
                                repaired += 1
                            }
                            lane = .complete
                            reviewReason = ""
                        } catch {
                            lane = .failed
                            reviewReason = "local_review_failed"
                        }
                        await whisperSTT2CandidatePrewarmRuntime.clearCachedModel(at: folder)
                        try Task.checkCancellation()
                        try checkWhisperRecognitionRequest(requestID)
                    }
                } else if gate.isAllowed {
                    reviewReason = "model_not_installed"
                }
            }
            guard mediaSourceRevision == metadataRequestID else { throw CancellationError() }

            // Automatic uses the device language only as a decoder hint. Once
            // the engine has produced text, resolve the speech language before
            // applying either learned artifact. An explicit project language
            // remains a hard pin.
            let detectedLanguage = WhisperRecognitionLanguageResolver.detectSpeechLanguage(
                in: chunks.map(\.text).joined(separator: " ")
            )
            let requestedLanguage = editorInterfaceSettings.voiceInputLocaleIdentifier
            let effectiveLearnedPolicy = LearnedSubtitlePolicyResolution.resolve(
                requestedLanguageTag: requestedLanguage,
                deviceLanguageHint: localeIdentifier,
                detectedLanguageTag: detectedLanguage,
                languageIsPinned: requestedLanguage?.isEmpty == false,
                requestedLoRA: learnedPolicy.requestedLoRA,
                requestedDL: learnedPolicy.requestedDL
            )
            let effectiveUsesLoRA = effectiveLearnedPolicy.effectiveLoRA
            let effectiveUsesDL = effectiveLearnedPolicy.effectiveDL

            let segments = SpeechAutoCaptionSegmentMapper.refinedSubtitleSegments(
                from: chunks,
                minimumDuration: max(
                    0.1,
                    1 / max(1, videoState.normalizedFPS)
                ),
                // A-1: no 30fps substitution — an unknown rate skips quantization.
                framesPerSecond: nleTimelinePrimaryFPS > 0 ? nleTimelinePrimaryFPS : nil,
                jobID: probeJobID,
                usesLanguagePackagingPolicy: effectiveUsesLoRA,
                usesLearnedDLTiming: effectiveUsesDL,
                usesWordVADRefinement: true,
                packagesWhenTimingPolicyDisabled: true
            )
            let vadPlan: WhisperRecognitionVADWindowPlan
            if let resolvedVADPlan {
                vadPlan = resolvedVADPlan
            } else {
                vadPlan = await vadTask.value
            }
            try checkWhisperRecognitionRequest(requestID)
            finishAutoCaptionContinuedAnalysisComponent(
                .vad,
                success: vadPlan.runtimeStatus == "complete"
                    || vadPlan.runtimeStatus == "empty"
            )
            await awaitConcurrentCutAnalysisForFinalAutoCaptionPublication(
                task: concurrentCutAnalysisTask,
                cutRequestID: concurrentCutAnalysisRequestID,
                recognitionRequestID: requestID,
                sourceRevision: mediaSourceRevision
            )
            try checkWhisperRecognitionRequest(requestID)
            let basePacket = Self.appleSpeechTranscriberFinalPacket(
                segments: segments,
                duration: duration,
                resolvedLocaleIdentifier: output.resolvedLocaleIdentifier,
                audioPreprocessingMetrics: extractionResult.preprocessingMetrics,
                timelineFramesPerSecond: nleTimelinePrimaryFPS > 0
                    ? nleTimelinePrimaryFPS
                    : nil,
                usesDL: effectiveUsesDL,
                vadSpeechRanges: vadPlan.speechRanges,
                vadAnalysisStatus: vadPlan.runtimeStatus,
                vadProvenance: vadPlan.provenance,
                subtitlePolicyProvenance: SpeechAnalysisKnownArtifacts.learnedSubtitlePolicy(
                    effectiveLearnedPolicy,
                    usesWordVADRefinement: true
                ),
                wordTimings: output.wordTimings
            )
            let finalCutBoundaryTimes = autoCaptionCutBoundaryTimes(duration: duration)
            let dedup = SubtitleDocumentDeduplicationPolicy.deduplicated(
                basePacket.snapshot.rows,
                wordTimings: basePacket.snapshot.wordTimings,
                cutBoundaryTimes: finalCutBoundaryTimes
            )
            logAutomation("subtitle_dedup_audit", fields: dedup.metrics.automationFields)
            let driftReport = STTSyncDriftAudit.audit(
                rows: dedup.rows,
                vadSpeechRanges: vadPlan.speechRanges
            )
            logAutomation("stt_sync_drift_audit", fields: driftReport.automationFields)
            let packet = Self.whisperPacket(basePacket, replacingRows: dedup.rows)
            await applyWhisperProgressiveSnapshotPreparingOffMain(
                packet,
                sourceLabel: (cohereRun != nil
                    ? AppleSpeechAutoCaptionBackend.cohereTranscribe
                    : cloudRun == nil
                    ? AppleSpeechAutoCaptionBackend.speechTranscriber
                    : (cloudRun?.provider ?? .cartesiaInk).backend).sourceLabel,
                bypassPlaybackCoalescing: true,
                recognitionRequestID: requestID
            )
            try checkWhisperRecognitionRequest(requestID)

            let correctionLanguage = WordCorrectionLearningPolicy.languageKey(effectiveLearnedPolicy.effectiveLanguageTag)
            await captureWordCorrectionRecognitionBaseline(generationID: requestID, language: correctionLanguage)
            try checkWhisperRecognitionRequest(requestID)
            if autoApplyWordCorrectionsAfterRecognition {
                _ = await applyWordCorrectionsAsync(language: correctionLanguage)
                try checkWhisperRecognitionRequest(requestID)
            }
            // The common final packet path already ran DL -> cut magnet ->
            // publish. Consume the arm without a second timing mutation.
            let cutBoundaryMagnetWasArmed = consumeAutoCaptionCutBoundaryMagnetArm()
            signalCombinedAutoCaptionMenuCanonicalTerminal(requestID: requestID)
            await Task.yield()
            let timelinePrewarmFields = prewarmWhisperPostRecognitionPlaybackTimelineCache(
                modelID: .appleSpeechTranscriber,
                snapshotCount: 1
            )
            updateWhisperRecognitionMenuState(
                phase: .installed,
                progressFraction: 1,
                detailText: "Auto Caption complete",
                ensembleIndicators: Self.whisperMenuEnsembleIndicators(
                    stt1: .complete,
                    stt2: lane,
                    vad: Self.whisperRecognitionVADLaneStatus(vadPlan.runtimeStatus)
                )
            )
            statusMessage = AppUIStrings.autoCaptionComplete(rowCount: segments.count)
            refreshSubtitleLintForCurrentDocument(includeSemanticReview: true)
            var fields: [String: AutomationLogValue] = [
                "model_id": .string(
                    WhisperRecognitionModelID.appleSpeechTranscriber.rawValue
                ),
                "resolved_locale": .string(output.resolvedLocaleIdentifier),
                "asset_status_before": .string(
                    output.assetStatusBeforeRecognition
                ),
                "asset_installed_during_recognition": .bool(
                    output.installedAssetsDuringRecognition
                ),
                "recognition_elapsed_sec": .double(output.elapsed),
                "transcription_chunk_count": .int(output.chunks.count),
                "produced_chunk_count": .int(output.producedChunkCount),
                "analyzed_duration_sec": .double(output.analyzedDurationSeconds),
                "confidence_attribute_requested": .bool(
                    output.confidenceAttributeRequested
                ),
                "window_strategy": .string(
                    AppleSpeechTranscriberRecognitionRuntime.windowStrategyLabel
                ),
                "probe_job_id": .string(probeJobID.uuidString),
                "subtitle_count": .int(segments.count),
                "stt2_model_id": .string(
                    whisperRecognitionMenuState.stt2ModelID?.rawValue ?? ""
                ),
                "stt2_lane_status": .string(lane.rawValue),
                "cartesia_whisper_repaired": .int(repaired),
                "stt2_lane_unavailable_reason": .string(reviewReason),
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
            fields.merge(
                timelinePrewarmFields,
                uniquingKeysWith: { _, new in new }
            )
            fields.merge(
                Self.whisperRecognitionVADFields(vadPlan),
                uniquingKeysWith: { current, _ in current }
            )
            if let cloudRun {
                let cloudModelID = cloudRun.provider == .cartesiaInk
                    ? WhisperRecognitionModelID.cartesiaInk.rawValue
                    : WhisperRecognitionModelID.elevenLabsScribe.rawValue
                fields["model_id"] = .string(cloudModelID)
                fields["requested_engine"] = .string(cloudRun.provider.rawValue)
                fields["effective_engine"] = .string(cloudRun.provider.rawValue)
                fields["provider"] = .string(cloudRun.provider.rawValue)
            }
            if let cohereRun, let cohereDiagnostics {
                fields["requested_engine"] = .string("cohere_transcribe")
                fields["effective_engine"] = .string("cohere_transcribe")
                fields["cohere_model_id"] = .string(cohereRun.modelID.rawValue)
                fields.merge(
                    cohereDiagnostics.automationFields,
                    uniquingKeysWith: { _, new in new }
                )
                // A section the model stopped early in is said out loud, never
                // passed off as a complete result.
                // The combined run writes its own completion line afterwards,
                // so the notice is handed over rather than set here only.
                if cohereDiagnostics.tokenLimitWindowCount > 0 {
                    let notice = AppUIStrings.cohereIncompleteSections(
                        count: cohereDiagnostics.tokenLimitWindowCount
                    )
                    statusMessage = notice
                    cohereTranscribeRunGate.setCompletionNotice(notice)
                }
            }
            logAutomation(
                "apple_speechtranscriber_recognition_completed",
                fields: fields
            )
            finishAutoCaptionContinuedAnalysisComponent(
                .autoCaption,
                success: true
            )
            autoCaptionContinuedAnalysisLease = nil
            promoteAutoCaptionResultToSourceSubtitleDomainIfPossible(
                reason: "apple_speechtranscriber_auto_caption_completed"
            )
        } catch is CancellationError {
            guard isCurrentWhisperRecognitionRequest(requestID) else { return }
            finishAutoCaptionContinuedAnalysis(success: false)
            let removedTemporaryRows = cleanupWhisperProgressiveTemporaryRows(
                reason: "apple_speechtranscriber_cancelled"
            )
            updateWhisperRecognitionMenuState(
                phase: .cancelled,
                progressFraction: whisperRecognitionMenuState.progressFraction,
                detailText: "Auto Caption stopped",
                ensembleIndicators: Self.whisperMenuEnsembleIndicators(
                    stt1: .off,
                    stt2: .off,
                    vad: .failed
                )
            )
            logAutomation(
                "apple_speechtranscriber_recognition_cancelled",
                fields: [
                    "removed_temporary_row_count": .int(removedTemporaryRows),
                    "status": .string("cancelled")
                ]
            )
        } catch {
            guard isCurrentWhisperRecognitionRequest(requestID) else { return }
            finishAutoCaptionContinuedAnalysis(success: false)
            let removedTemporaryRows = cleanupWhisperProgressiveTemporaryRows(
                reason: "apple_speechtranscriber_failed"
            )
            updateWhisperRecognitionMenuState(
                phase: .failed,
                progressFraction: whisperRecognitionMenuState.progressFraction,
                detailText: "Auto Caption failed",
                ensembleIndicators: Self.whisperMenuEnsembleIndicators(
                    stt1: .failed,
                    stt2: .off,
                    vad: .failed
                )
            )
            statusMessage = error.localizedDescription
            // FNR1207A01: a cloud run that failed ends here like any failed
            // run, then the same request starts again on the on-device engine
            // with a one-line notice. A cloud failure never ends without
            // subtitles being attempted on the device.
            if let cloudRun, metadataRequestID == mediaSourceRevision,
               case let .runOnDevice(notice, reason) = CartesiaInkFallbackPolicy.decision(
                   for: error, provider: cloudRun.provider
               ) {
                logAutomation("cloud_stt_request_failed", fields: [
                    "provider": .string(cloudRun.provider.rawValue),
                    "error_token": .string(CartesiaInkRecognitionError.from(transportError: error).logToken),
                    "status": .string("failed")
                ])
                statusMessage = notice
                logAutomation("cartesia_ink_fallback_on_device", fields: [
                    "provider": .string(cloudRun.provider.rawValue),
                    "reason": .string(reason),
                    "status": .string("fallback")
                ])
                scheduleCartesiaInkOnDeviceFallback(cloudRun, notice: notice)
            }
            // CTR1208A03: a Cohere run that failed starts the same request
            // again on the default engine, with one line saying why.
            if let cohereRun,
               case let .runDefaultEngine(notice, reason) = CohereTranscribeFallbackPolicy.decision(for: error) {
                statusMessage = notice
                logAutomation("cohere_transcribe_fallback_default_engine", fields: [
                    "requested_engine": .string("cohere_transcribe"),
                    "cohere_model_id": .string(cohereRun.modelID.rawValue),
                    "reason": .string(reason),
                    "status": .string("fallback")
                ])
                scheduleCohereTranscribeDefaultEngineFallback(cohereRun, notice: notice)
            }
            logAutomation(
                "apple_speechtranscriber_recognition_failed",
                fields: [
                    "model_id": .string(
                        WhisperRecognitionModelID.appleSpeechTranscriber.rawValue
                    ),
                    "cloud_engine": .bool(cloudRun != nil),
                    "cohere_engine": .bool(cohereRun != nil),
                    "error": .string(String(describing: error)),
                    "removed_temporary_row_count": .int(removedTemporaryRows),
                    "status": .string("failed")
                ]
            )
        }
    }

    nonisolated static func appleSpeechTranscriberFinalPacket(
        segments: [SubtitleSegment],
        duration: TimeInterval,
        resolvedLocaleIdentifier: String,
        audioPreprocessingMetrics: WhisperRecognitionAudioProcessingMetrics?,
        timelineFramesPerSecond: Double? = nil,
        usesDL: Bool = true,
        vadSpeechRanges: [RecognitionTimeRange] = [],
        vadAnalysisStatus: String = "unknown",
        vadProvenance: SpeechAnalysisProvenance? = nil,
        subtitlePolicyProvenance: SpeechAnalysisProvenance? = nil,
        wordTimings: [SubtitleWordTiming] = []
    ) -> WhisperRecognitionProgressiveSnapshotPacket {
        let jobID = UUID()
        let windowID = UUID()
        let clampedDuration = max(
            1,
            max(duration, segments.map(\.end).max() ?? 0)
        )
        let rows = segments.map { segment in
            WhisperRecognitionDraftRow(
                id: segment.id,
                start: segment.start,
                end: segment.end,
                text: segment.text,
                speakerID: segment.speaker,
                confidence: nil,
                state: .stableDraft,
                sourceWindowID: windowID
            )
        }
        return WhisperRecognitionProgressiveSnapshotPacket(
            jobID: jobID,
            windowID: windowID,
            windowRange: RecognitionTimeRange(
                start: 0,
                end: clampedDuration
            ),
            snapshot: WhisperRecognitionDraftTimelineSnapshot(
                rows: rows,
                dirtyRanges: [
                    WhisperRecognitionDirtyRange(
                        start: 0,
                        end: clampedDuration
                    )
                ],
                generatedThrough: clampedDuration,
                wordTimings: wordTimings
            ),
            progress: WhisperRecognitionProgressState(
                stage: .completed,
                fraction: 1,
                isComplete: true
            ),
            sequence: 1,
            isFinal: true,
            // Apple does its own long-form segmentation and this path publishes
            // the finished transcript as one whole-file window. Labelling it
            // with the Whisper default strategy made the 2026-07-28 log claim an
            // 8s/aggregated Whisper plan for an Apple run (job B1F54FC4).
            windowStrategyID: .wholeFile,
            vadWindowPolicy: .productionDefault,
            plannedWindowCount: 1,
            effectiveWindowDuration: clampedDuration,
            resolvedLocaleIdentifier: resolvedLocaleIdentifier,
            dlTimingProfile: usesDL
                ? SubtitleDLTimingProfile.forLanguageTag(resolvedLocaleIdentifier)
                : nil,
            vadSpeechRanges: vadSpeechRanges,
            vadAnalysisStatus: vadAnalysisStatus,
            speechAnalysisProvenances: [
                SpeechAnalysisKnownArtifacts.appleSpeechWordBoundaries(
                    languageTag: resolvedLocaleIdentifier,
                    sourceFPS: timelineFramesPerSecond
                ),
                vadProvenance,
                subtitlePolicyProvenance
            ].compactMap { $0 },
            audioPreprocessingMetrics: audioPreprocessingMetrics
        )
    }
}
