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
                "status": .string("started")
            ]
        )

        combinedAutoCaptionMenuRunTask = Task { @MainActor [weak self] in
            guard let self else { return }
            for stage in stages {
                guard !Task.isCancelled else { break }
                self.autoCaptionMenuRunState.activeStage = stage
                let outcome = await self.runCombinedAutoCaptionMenuStage(
                    stage,
                    powerAuthorization: resolvedPowerAuthorization
                )
                guard !Task.isCancelled else { break }
                switch outcome {
                case .completed:
                    self.autoCaptionMenuRunState.completedStages.append(stage)
                    self.logAutomation(
                        "auto_caption_menu_stage_completed",
                        fields: [
                            "stage": .string(stage.rawValue),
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
            guard !Task.isCancelled else { return }
            self.autoCaptionMenuRunState.activeStage = nil
            self.combinedAutoCaptionMenuRunTask = nil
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
        case completed
        case failed(AutoCaptionMenuRunFailureReason, String?)
    }

    private func runCombinedAutoCaptionMenuStage(
        _ stage: AutoCaptionMenuRunStage,
        powerAuthorization: AutoCaptionPowerRunAuthorization?
    ) async -> CombinedStageOutcome {
        switch stage {
        case .vad:
            startManualWaveformSpeechRegionDetection(reason: .settingsChange)
            guard case .loading = waveformSpeechRegionLoadState else {
                return .failed(.unavailable, statusMessage)
            }
            while case .loading = waveformSpeechRegionLoadState {
                guard await waitForCombinedAutoCaptionMenuStageTick() else {
                    return .failed(.cancelled, nil)
                }
            }
            switch waveformSpeechRegionLoadState {
            case .loaded, .empty:
                return .completed
            case .cancelled:
                return .failed(.cancelled, nil)
            case .idle, .loading:
                return .failed(.failed, nil)
            }

        case .autoCaption:
            guard STTRecognitionPopupInteractionPolicy.startTap(
                state: whisperRecognitionMenuState
            ) == .startRecognition else {
                return .failed(.unavailable, whisperRecognitionMenuState.detailText)
            }
            startWhisperRecognition(powerAuthorization: powerAuthorization)
            guard whisperRecognitionMenuState.isRecognitionRunning
                    || whisperUserRecognitionTask != nil else {
                return .failed(.unavailable, whisperRecognitionMenuState.detailText)
            }
            while whisperRecognitionMenuState.isRecognitionRunning
                    || whisperUserRecognitionTask != nil {
                guard await waitForCombinedAutoCaptionMenuStageTick() else {
                    return .failed(.cancelled, nil)
                }
            }
            switch whisperRecognitionMenuState.phase {
            case .installed:
                return .completed
            case .cancelled:
                return .failed(.cancelled, whisperRecognitionMenuState.detailText)
            case .failed:
                return .failed(.failed, whisperRecognitionMenuState.detailText)
            case .idle, .downloading, .recognizing, .deleting:
                return .failed(.failed, whisperRecognitionMenuState.detailText)
            }

        case .cutAnalysis:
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
            while clipAnalysisProgress != nil || cutBoundaryDetectionTask != nil {
                guard await waitForCombinedAutoCaptionMenuStageTick() else {
                    return .failed(.cancelled, nil)
                }
            }
            if cutBoundaryDetectionLastStatus.hasPrefix("clip_analysis_ok")
                || cutBoundaryDetectionLastStatus.hasPrefix("clip_analysis_empty") {
                return .completed
            }
            return .failed(
                .failed,
                statusMessage.isEmpty ? cutBoundaryDetectionLastStatus : statusMessage
            )

        case .speakerRecognition:
            speakerDiarizationLastRunSucceeded = nil
            speakerDiarizationLastRunFailureDetail = nil
            guard startSpeakerDiarization() else {
                return .failed(.unavailable, statusMessage)
            }
            while speakerDiarizationProgress != nil || speakerDiarizationTask != nil {
                guard await waitForCombinedAutoCaptionMenuStageTick() else {
                    return .failed(.cancelled, nil)
                }
            }
            if speakerDiarizationLastRunSucceeded == true {
                return .completed
            }
            return .failed(
                speakerDiarizationLastRunFailureDetail == AppUIStrings.speakerRecognitionCancelledMessage
                    ? .cancelled
                    : .failed,
                speakerDiarizationLastRunFailureDetail
            )
        }
    }

    private func waitForCombinedAutoCaptionMenuStageTick() async -> Bool {
        do {
            try await Task<Never, Never>.sleep(nanoseconds: 80_000_000)
            return !Task.isCancelled
        } catch {
            return false
        }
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

    // Kept for old recognition teardown paths. The sequential coordinator no
    // longer arms speaker recognition inside Auto Caption.
    func disarmCombinedAutoCaptionMenuRunSpeakerRecognition(reason: String) {
        guard autoCaptionRunStartsSpeakerRecognition else { return }
        autoCaptionRunStartsSpeakerRecognition = false
        logAutomation(
            "auto_caption_menu_combined_run_speaker_disarmed",
            fields: ["reason": .string(reason), "status": .string("disarmed")]
        )
    }

    @discardableResult
    func startSpeakerRecognitionIfArmedByCombinedRun() -> Bool {
        guard autoCaptionRunStartsSpeakerRecognition else { return false }
        autoCaptionRunStartsSpeakerRecognition = false
        return startSpeakerDiarization()
    }
}
