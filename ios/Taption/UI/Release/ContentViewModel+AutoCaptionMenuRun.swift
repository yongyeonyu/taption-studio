import Foundation
import TaptionSpeechPolicy

nonisolated enum AutoCaptionMenuRunStage: String, CaseIterable, Codable, Hashable, Sendable {
    case vad
    case autoCaption = "auto_caption"
    case cutAnalysis = "cut_analysis"
    case speakerRecognition = "speaker_recognition"

    static func plan(for settings: EditorInterfaceSettings) -> [Self] {
        var stages: [Self] = []
        if settings.waveformVADEnabled { stages.append(.vad) }
        if settings.autoCaptionEnabled { stages.append(.autoCaption) }
        if settings.clipAnalysisEnabled { stages.append(.cutAnalysis) }
        if settings.speakerRecognitionEnabled { stages.append(.speakerRecognition) }
        return stages
    }
}

nonisolated enum AutoCaptionMenuRunFailureReason: String, Codable, Sendable {
    case unavailable
    case externalPowerRequired = "external_power_required"
    case failed
    case cancelled
}

nonisolated struct AutoCaptionMenuRunFailure: Equatable, Codable, Sendable {
    let stage: AutoCaptionMenuRunStage
    let reason: AutoCaptionMenuRunFailureReason
    let detail: String?
}

nonisolated struct AutoCaptionMenuRunCanonicalTerminal: Equatable, Sendable {
    let requestID: UUID
    let uptime: TimeInterval
}

nonisolated struct AutoCaptionMenuRunState: Equatable, Sendable {
    var plannedStages: [AutoCaptionMenuRunStage] = []
    var completedStages: [AutoCaptionMenuRunStage] = []
    var failures: [AutoCaptionMenuRunFailure] = []
    var activeStage: AutoCaptionMenuRunStage?

    static let idle = AutoCaptionMenuRunState()

    var isRunning: Bool { activeStage != nil }

    var hasResults: Bool {
        !completedStages.isEmpty || !failures.isEmpty
    }

    func overallProgress(activeStageProgress: Double?) -> Double {
        guard !plannedStages.isEmpty else { return 0 }
        let settled = completedStages.count + failures.count
        let active = activeStage == nil ? 0 : min(1, max(0, activeStageProgress ?? 0))
        return min(1, (Double(settled) + active) / Double(plannedStages.count))
    }
}

extension ContentViewModel {
    /// Applies the menu-wide draft without starting an analysis pass.
    func applyAutoCaptionMenuSettings(resetTimelineForFreshVAD: Bool) {
        resolveWhisperRecognitionSelectionForInstalledModels(reason: "settings_applied")
        let menuState = whisperRecognitionMenuState
        let settings = editorInterfaceSettings
        logAutomation(
            "auto_caption_settings_applied",
            fields: [
                "auto_caption_enabled": .bool(settings.autoCaptionEnabled),
                "auto_caption_uses_lora": .bool(settings.autoCaptionUsesLoRA),
                "auto_caption_uses_dl": .bool(settings.autoCaptionUsesDL),
                "stt1_model_id": .string(menuState.stt1ModelID?.rawValue ?? ""),
                "stt2_model_id": .string(menuState.stt2ModelID?.rawValue ?? ""),
                "stt2_cross_validation": .bool(menuState.usesFullSTT2Comparison),
                "aligns_cuts_and_gaps": .bool(autoCaptionAlignsCutsAndGapsOnStart),
                "vad_enabled": .bool(settings.waveformVADEnabled),
                "vad_preset_level": .int(settings.waveformVADPresetLevel),
                "vad_noise_suppression": .bool(settings.waveformVADNoiseSuppressionEnabled),
                "cut_analysis_enabled": .bool(settings.clipAnalysisEnabled),
                "cut_precision_step": .int(clipAnalysisPrecisionStep),
                "subtitle_auto_snap": .bool(subtitleAutoSnapToCutEnabled),
                "speaker_recognition": .bool(settings.speakerRecognitionEnabled),
                "speaker_learning": .bool(isSpeakerLearningEnabled),
                "speaker_engine": .string(selectedSpeakerDiarizationEngine.rawValue),
                "timeline_reset_for_fresh_vad": .bool(resetTimelineForFreshVAD),
                "status": .string("applied")
            ]
        )
    }

    /// Runs enabled functions in the owner-defined order. A failed stage is
    /// recorded and the next enabled stage still starts.
    func startCombinedAutoCaptionMenuRun(
        powerAuthorization: AutoCaptionPowerRunAuthorization? = nil
    ) {
        guard combinedAutoCaptionMenuRunTask == nil,
              !autoCaptionMenuRunState.isRunning else { return }
        let stages = AutoCaptionMenuRunStage.plan(for: editorInterfaceSettings)
        guard !stages.isEmpty else {
            autoCaptionMenuRunState = .idle
            return
        }
        let generationID = UUID()
        combinedAutoCaptionMenuRunGenerationID = generationID
        let resolvedPowerAuthorization = stages.contains(.autoCaption)
            || stages.contains(.cutAnalysis)
            ? (powerAuthorization ?? AutoCaptionPowerRunPolicy.authorization(
                route: AutoCaptionPowerDeviceSnapshot.currentRoute(),
                requestedCutPrecisionStep: clipAnalysisPrecisionStep
            ))
            : nil

        autoCaptionMenuRunState = AutoCaptionMenuRunState(
            plannedStages: stages,
            activeStage: stages.first
        )
        logAutomation(
            "auto_caption_menu_combined_run_started",
            fields: [
                "stage_order": .string(stages.map(\.rawValue).joined(separator: ",")),
                "stage_count": .int(stages.count),
                "power_route": .string(resolvedPowerAuthorization?.route.rawValue ?? "not_applicable"),
                "requested_cut_precision_step": .int(
                    resolvedPowerAuthorization?.requestedCutPrecisionStep ?? clipAnalysisPrecisionStep
                ),
                "effective_cut_precision_step": .int(
                    resolvedPowerAuthorization?.effectiveCutPrecisionStep ?? clipAnalysisPrecisionStep
                ),
                "run_generation": .string(generationID.uuidString),
                "status": .string("started")
            ]
        )

        combinedAutoCaptionMenuRunTask = Task { @MainActor [weak self] in
            guard let self else { return }
            for stage in stages {
                guard !Task.isCancelled,
                      self.combinedAutoCaptionMenuRunGenerationID == generationID else { break }
                self.autoCaptionMenuRunState.activeStage = stage
                let outcome = await self.runCombinedAutoCaptionMenuStage(
                    stage,
                    powerAuthorization: resolvedPowerAuthorization,
                    generationID: generationID
                )
                guard !Task.isCancelled,
                      self.combinedAutoCaptionMenuRunGenerationID == generationID else { return }
                switch outcome {
                case .completed(let terminal):
                    self.autoCaptionMenuRunState.completedStages.append(stage)
                    self.logAutomation(
                        "auto_caption_menu_stage_completed",
                        fields: [
                            "stage": .string(stage.rawValue),
                            "run_generation": .string(generationID.uuidString),
                            "request_id": .string(terminal.requestID.uuidString),
                            "processing_ms": .int(terminal.processingMilliseconds),
                            "coordinator_handoff_ms": .int(terminal.coordinatorHandoffMilliseconds),
                            "status": .string("ok")
                        ]
                    )
                case .failed(let reason, let detail):
                    self.autoCaptionMenuRunState.failures.append(
                        AutoCaptionMenuRunFailure(
                            stage: stage,
                            reason: reason,
                            detail: detail
                        )
                    )
                    self.logAutomation(
                        "auto_caption_menu_stage_failed",
                        fields: [
                            "stage": .string(stage.rawValue),
                            "reason": .string(reason.rawValue),
                            "detail": .string(detail ?? ""),
                            "remaining_stages_continue": .bool(true),
                            "status": .string("failed")
                        ]
                    )
                }
            }
            // `stopCombinedAutoCaptionMenuRun` publishes the terminal state
            // synchronously. A cancelled coordinator must not wake later and
            // overwrite a freshly started run or log a false completion.
            guard !Task.isCancelled,
                  self.combinedAutoCaptionMenuRunGenerationID == generationID else { return }
            self.autoCaptionMenuRunState.activeStage = nil
            self.combinedAutoCaptionMenuRunTask = nil
            self.combinedAutoCaptionMenuRunGenerationID = nil
            self.logAutomation(
                "auto_caption_menu_combined_run_completed",
                fields: [
                    "completed_stage_count": .int(self.autoCaptionMenuRunState.completedStages.count),
                    "failed_stage_count": .int(self.autoCaptionMenuRunState.failures.count),
                    "status": .string(self.autoCaptionMenuRunState.failures.isEmpty ? "ok" : "completed_with_failures")
                ]
            )
        }
    }

    /// Stops the active stage and prevents cancellation callbacks from advancing
    /// the sequence. Stages already completed remain visible in the summary.
    func stopCombinedAutoCaptionMenuRun(reason: String = "menu_stop") {
        let activeStage = autoCaptionMenuRunState.activeStage
        let hadRun = combinedAutoCaptionMenuRunTask != nil || activeStage != nil
        combinedAutoCaptionMenuRunTask?.cancel()
        combinedAutoCaptionMenuRunTask = nil
        invalidateCombinedAutoCaptionMenuRunGeneration()
        autoCaptionMenuRunState.activeStage = nil

        switch activeStage {
        case .vad:
            _ = stopCombinedAutoCaptionMenuRunSpeechRegionWork()
        case .autoCaption:
            stopWhisperRecognition()
        case .cutAnalysis:
            cancelBackgroundCutBoundaryDetection(reason: "auto_caption_menu_stop")
        case .speakerRecognition:
            cancelSpeakerDiarization(reason: "auto_caption_menu_stop")
        case nil:
            break
        }
        autoCaptionMenuRunState = .idle
        guard hadRun else { return }
        logAutomation(
            "auto_caption_menu_combined_run_stopped",
            fields: [
                "active_stage": .string(activeStage?.rawValue ?? ""),
                "reason": .string(reason),
                "status": .string("stopped")
            ]
        )
    }

    var combinedAutoCaptionMenuOwnsAutoCaptionStage: Bool {
        autoCaptionMenuRunState.activeStage == .autoCaption
    }

    private enum CombinedStageOutcome {
        case completed(CombinedStageTerminal)
        case failed(AutoCaptionMenuRunFailureReason, String?)
    }

    private struct CombinedStageRequest {
        let generationID: UUID
        let stage: AutoCaptionMenuRunStage
        let requestID: UUID
        let startedAt: TimeInterval
    }

    private struct CombinedStageTerminal {
        let requestID: UUID
        let processingMilliseconds: Int
        let coordinatorHandoffMilliseconds: Int
    }

    private func runCombinedAutoCaptionMenuStage(
        _ stage: AutoCaptionMenuRunStage,
        powerAuthorization: AutoCaptionPowerRunAuthorization?,
        generationID: UUID
    ) async -> CombinedStageOutcome {
        switch stage {
        case .vad:
            let startedAt = ProcessInfo.processInfo.systemUptime
            // A combined run is an explicit recognition preflight. Do not
            // inherit the settings-change debounce; it only adds latency to
            // the first stage and is not needed for this run-scoped request.
            startManualWaveformSpeechRegionDetection(reason: .recognitionPreflight)
            guard case .loading = waveformSpeechRegionLoadState else {
                return .failed(.unavailable, statusMessage)
            }
            let requestID = waveformSpeechRegionSession.requestID
            let request = CombinedStageRequest(
                generationID: generationID,
                stage: stage,
                requestID: requestID,
                startedAt: startedAt
            )
            // The deferred task owns the request handoff when a loader was
            // scheduled. Await it first, then await the loader's terminal
            // result. Both tasks are request-qualified by the existing session
            // guard, so a late result cannot advance a newer run.
            if let deferredTask = waveformSpeechRegionSession.deferredStartTask {
                await deferredTask.value
            }
            guard let terminalTask = waveformSpeechRegionSession.terminalTask else {
                return Task.isCancelled
                    ? .failed(.cancelled, nil)
                    : .failed(.failed, statusMessage)
            }
            let terminalRequestID = await terminalTask.value
            guard !Task.isCancelled else {
                return .failed(.cancelled, nil)
            }
            guard combinedAutoCaptionMenuRunGenerationID == request.generationID else {
                return .failed(.cancelled, nil)
            }
            guard terminalRequestID == request.requestID else {
                return .failed(.failed, statusMessage)
            }
            let terminalUptime = ProcessInfo.processInfo.systemUptime
            switch waveformSpeechRegionLoadState {
            case .loaded, .empty:
                break
            case .cancelled:
                return .failed(.cancelled, nil)
            case .idle, .loading:
                return .failed(.failed, statusMessage)
            }
            return .completed(
                logCombinedAutoCaptionMenuStageHandoff(
                    request,
                    terminalUptime: terminalUptime,
                    completionSource: "load_task_terminal"
                )
            )

        case .autoCaption:
            guard STTRecognitionPopupInteractionPolicy.startTap(
                state: whisperRecognitionMenuState
            ) == .startRecognition else {
                return .failed(.unavailable, whisperRecognitionMenuState.detailText)
            }
            let startedAt = ProcessInfo.processInfo.systemUptime
            let canonicalTerminalTask = prepareCombinedAutoCaptionMenuCanonicalTerminalWaiter()
            startWhisperRecognition(powerAuthorization: powerAuthorization)
            guard whisperRecognitionMenuState.isRecognitionRunning
                    || whisperUserRecognitionTask != nil else {
                cancelCombinedAutoCaptionMenuCanonicalTerminalWaiter()
                return .failed(.unavailable, whisperRecognitionMenuState.detailText)
            }
            guard let requestID = whisperRecognitionRequestID,
                  let recognitionTask = whisperUserRecognitionTask else {
                cancelCombinedAutoCaptionMenuCanonicalTerminalWaiter()
                return .failed(.failed, whisperRecognitionMenuState.detailText)
            }
            let request = CombinedStageRequest(
                generationID: generationID,
                stage: stage,
                requestID: requestID,
                startedAt: startedAt
            )
            let canonicalTerminal = await canonicalTerminalTask.value
            guard !Task.isCancelled else {
                return .failed(.cancelled, nil)
            }
            guard combinedAutoCaptionMenuRunGenerationID == request.generationID else {
                return .failed(.cancelled, nil)
            }
            guard let canonicalTerminal,
                  canonicalTerminal.requestID == request.requestID else {
                await recognitionTask.value
                return .failed(
                    whisperRecognitionMenuState.phase == .cancelled ? .cancelled : .failed,
                    whisperRecognitionMenuState.detailText
                )
            }
            return .completed(
                logCombinedAutoCaptionMenuStageHandoff(
                    request,
                    terminalUptime: canonicalTerminal.uptime,
                    completionSource: "canonical_subtitle_publish"
                )
            )

        case .cutAnalysis:
            let startedAt = ProcessInfo.processInfo.systemUptime
            guard startVideoClipAnalysisDetection(
                intent: .combinedExplicitStage,
                restartActiveScan: true,
                precisionStepOverride: powerAuthorization?.effectiveCutPrecisionStep,
                powerRoute: nil
            ) else {
                let authorization = AutoCaptionPowerRunPolicy.authorization(
                    route: AutoCaptionPowerDeviceSnapshot.currentRoute(),
                    requestedCutPrecisionStep: clipAnalysisPrecisionStep
                )
                if !authorization.allowsCutAnalysis {
                    return .failed(
                        .externalPowerRequired,
                        AppUIStrings.cutAnalysisExternalPowerRequiredMessage
                    )
                }
                return .failed(.unavailable, statusMessage)
            }
            guard let cutTask = cutBoundaryDetectionTask else {
                return .failed(.failed, statusMessage)
            }
            guard let requestID = cutBoundaryDetectionRequestID else {
                return .failed(.failed, statusMessage)
            }
            let request = CombinedStageRequest(
                generationID: generationID,
                stage: stage,
                requestID: requestID,
                startedAt: startedAt
            )
            await cutTask.value
            guard !Task.isCancelled else {
                return .failed(.cancelled, nil)
            }
            guard combinedAutoCaptionMenuRunGenerationID == request.generationID else {
                return .failed(.cancelled, nil)
            }
            guard cutBoundaryDetectionLastTerminalRequestID == request.requestID else {
                return .failed(.failed, cutBoundaryDetectionLastStatus)
            }
            if cutBoundaryDetectionLastStatus.hasPrefix("clip_analysis_ok")
                || cutBoundaryDetectionLastStatus.hasPrefix("clip_analysis_empty") {
                return .completed(
                    logCombinedAutoCaptionMenuStageHandoff(
                        request,
                        terminalUptime: ProcessInfo.processInfo.systemUptime,
                        completionSource: "cut_task_terminal"
                    )
                )
            }
            return .failed(
                .failed,
                statusMessage.isEmpty ? cutBoundaryDetectionLastStatus : statusMessage
            )

        case .speakerRecognition:
            let startedAt = ProcessInfo.processInfo.systemUptime
            speakerDiarizationLastRunSucceeded = nil
            speakerDiarizationLastRunFailureDetail = nil
            guard startSpeakerDiarization() else {
                return .failed(.unavailable, statusMessage)
            }
            guard let requestID = speakerDiarizationRequestID,
                  let speakerTask = speakerDiarizationTask else {
                return .failed(.failed, statusMessage)
            }
            let request = CombinedStageRequest(
                generationID: generationID,
                stage: stage,
                requestID: requestID,
                startedAt: startedAt
            )
            await speakerTask.value
            guard !Task.isCancelled else {
                return .failed(.cancelled, nil)
            }
            guard combinedAutoCaptionMenuRunGenerationID == request.generationID else {
                return .failed(.cancelled, nil)
            }
            guard speakerDiarizationLastTerminalRequestID == request.requestID else {
                return .failed(.failed, speakerDiarizationLastRunFailureDetail)
            }
            if speakerDiarizationLastRunSucceeded == true {
                return .completed(
                    logCombinedAutoCaptionMenuStageHandoff(
                        request,
                        terminalUptime: ProcessInfo.processInfo.systemUptime,
                        completionSource: "speaker_task_terminal"
                    )
                )
            }
            return .failed(
                speakerDiarizationLastRunFailureDetail == AppUIStrings.speakerRecognitionCancelledMessage
                    ? .cancelled
                    : .failed,
                speakerDiarizationLastRunFailureDetail
            )
        }
    }

    @discardableResult
    private func logCombinedAutoCaptionMenuStageHandoff(
        _ request: CombinedStageRequest,
        terminalUptime: TimeInterval,
        completionSource: String
    ) -> CombinedStageTerminal {
        let handoffUptime = ProcessInfo.processInfo.systemUptime
        let processingMilliseconds = max(
            0,
            Int(((terminalUptime - request.startedAt) * 1_000).rounded())
        )
        let coordinatorHandoffMilliseconds = max(
            0,
            Int(((handoffUptime - terminalUptime) * 1_000).rounded())
        )
        logAutomation(
            "auto_caption_menu_stage_handoff_ready",
            fields: [
                "stage": .string(request.stage.rawValue),
                "run_generation": .string(request.generationID.uuidString),
                "request_id": .string(request.requestID.uuidString),
                "processing_ms": .int(processingMilliseconds),
                "coordinator_handoff_ms": .int(coordinatorHandoffMilliseconds),
                "completion_source": .string(completionSource),
                "status": .string("ready")
            ]
        )
        return CombinedStageTerminal(
            requestID: request.requestID,
            processingMilliseconds: processingMilliseconds,
            coordinatorHandoffMilliseconds: coordinatorHandoffMilliseconds
        )
    }

    func prepareCombinedAutoCaptionMenuCanonicalTerminalWaiter() -> Task<AutoCaptionMenuRunCanonicalTerminal?, Never> {
        var continuation: AsyncStream<AutoCaptionMenuRunCanonicalTerminal?>.Continuation!
        let stream = AsyncStream<AutoCaptionMenuRunCanonicalTerminal?> { continuation = $0 }
        combinedAutoCaptionMenuRunCanonicalTerminalContinuation = continuation
        return Task { @MainActor in
            var iterator = stream.makeAsyncIterator()
            return await iterator.next() ?? nil
        }
    }

    func signalCombinedAutoCaptionMenuCanonicalTerminal(requestID: UUID?) {
        guard let continuation = combinedAutoCaptionMenuRunCanonicalTerminalContinuation else {
            return
        }
        if let requestID {
            continuation.yield(
                AutoCaptionMenuRunCanonicalTerminal(
                    requestID: requestID,
                    uptime: ProcessInfo.processInfo.systemUptime
                )
            )
        } else {
            continuation.yield(nil)
        }
        continuation.finish()
        combinedAutoCaptionMenuRunCanonicalTerminalContinuation = nil
    }

    func cancelCombinedAutoCaptionMenuCanonicalTerminalWaiter() {
        signalCombinedAutoCaptionMenuCanonicalTerminal(requestID: nil)
    }

    func invalidateCombinedAutoCaptionMenuRunGeneration() {
        combinedAutoCaptionMenuRunGenerationID = nil
        cancelCombinedAutoCaptionMenuCanonicalTerminalWaiter()
    }

    /// A completed summary belongs to the feature-gate plan that produced it.
    /// Clear it as soon as that plan changes so a new project's or a new run's
    /// enabled functions never inherit stale progress or failure text.
    func clearCombinedAutoCaptionMenuRunSummary(reason: String = "summary_cleared") {
        stopCombinedAutoCaptionMenuRun(reason: reason)
        autoCaptionMenuRunState = .idle
    }

    @discardableResult
    private func stopCombinedAutoCaptionMenuRunSpeechRegionWork() -> Bool {
        let hadSpeechRegionWork = waveformSpeechRegionSession.loadTask != nil
            || waveformSpeechRegionSession.deferredStartTask != nil
            || waveformSpeechRegionCombinedLoadTask != nil
            || waveformSpeechRegionSession.continuedAnalysisLease != nil
        waveformSpeechRegionSession.cancel(resetRequestID: true)
        resetWaveformSpeechRegionDisplayProgress()
        if case .loading(let requestID, _) = waveformSpeechRegionLoadState {
            waveformSpeechRegionLoadState = .cancelled(requestID: requestID)
        }
        if hadSpeechRegionWork {
            finishWaveformVADContinuedAnalysis(success: false)
        }
        return hadSpeechRegionWork
    }
}
