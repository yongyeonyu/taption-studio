import Foundation
import TaptionSpeechPolicy

nonisolated enum AutoCaptionMenuRunStage: String, CaseIterable, Codable, Hashable, Sendable {
    case vad
    case autoCaption = "auto_caption"
    case cutAnalysis = "cut_analysis"
    case speakerRecognition = "speaker_recognition"
    case translation

    static func plan(
        for settings: EditorInterfaceSettings,
        translationEnabled: Bool = false
    ) -> [Self] {
        var stages: [Self] = []
        if settings.waveformVADEnabled { stages.append(.vad) }
        if settings.autoCaptionEnabled { stages.append(.autoCaption) }
        if settings.clipAnalysisEnabled { stages.append(.cutAnalysis) }
        if settings.speakerRecognitionEnabled { stages.append(.speakerRecognition) }
        if translationEnabled { stages.append(.translation) }
        return stages
    }
}

nonisolated enum AutoCaptionMenuRunFailureReason: String, Codable, Sendable {
    case unavailable
    case externalPowerRequired = "external_power_required"
    case failed
    case cancelled
}

nonisolated enum AutoCaptionMenuCutAnalysisOverlapPolicy {
    static let deferredStartProgress = 0.8

    static func shouldStartDeferredCutAnalysis(
        isPending: Bool,
        autoCaptionProgress: Double?
    ) -> Bool {
        guard isPending,
              let autoCaptionProgress,
              autoCaptionProgress.isFinite else { return false }
        return autoCaptionProgress >= deferredStartProgress
    }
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

nonisolated struct AutoCaptionMenuRunStageTiming: Equatable, Sendable {
    let stage: AutoCaptionMenuRunStage
    let startedAt: TimeInterval
    var terminalAt: TimeInterval?
}

nonisolated struct AutoCaptionMenuRunProgressTimingSample: Equatable, Sendable {
    let stage: AutoCaptionMenuRunStage
    let uptime: TimeInterval
    let progress: Double
}

nonisolated struct AutoCaptionMenuRunTimingState: Equatable, Sendable {
    var generationID: UUID?
    var plannedStages: [AutoCaptionMenuRunStage]
    var runStartedAt: TimeInterval?
    var runTerminalAt: TimeInterval?
    var activeStage: AutoCaptionMenuRunStage?
    var stageTimings: [AutoCaptionMenuRunStageTiming]
    var progressSamples: [AutoCaptionMenuRunProgressTimingSample]
    var estimatedRemainingSeconds: TimeInterval?
    var estimateUpdatedAt: TimeInterval?

    static let idle = AutoCaptionMenuRunTimingState(
        generationID: nil,
        plannedStages: [],
        runStartedAt: nil,
        runTerminalAt: nil,
        activeStage: nil,
        stageTimings: [],
        progressSamples: [],
        estimatedRemainingSeconds: nil,
        estimateUpdatedAt: nil
    )

    static func started(
        generationID: UUID,
        plannedStages: [AutoCaptionMenuRunStage],
        uptime: TimeInterval
    ) -> Self {
        AutoCaptionMenuRunTimingState(
            generationID: generationID,
            plannedStages: plannedStages,
            runStartedAt: uptime,
            runTerminalAt: nil,
            activeStage: nil,
            stageTimings: [],
            progressSamples: [],
            estimatedRemainingSeconds: nil,
            estimateUpdatedAt: nil
        )
    }

    func elapsedSeconds(at uptime: TimeInterval) -> TimeInterval? {
        guard let runStartedAt,
              runStartedAt.isFinite,
              uptime.isFinite else { return nil }
        let effectiveUptime = runTerminalAt.map { min(uptime, $0) } ?? uptime
        return max(0, effectiveUptime - runStartedAt)
    }

    func projectedRemainingSeconds(at uptime: TimeInterval) -> TimeInterval? {
        guard let estimatedRemainingSeconds,
              let estimateUpdatedAt,
              estimatedRemainingSeconds.isFinite,
              estimateUpdatedAt.isFinite,
              uptime.isFinite else { return nil }
        if runTerminalAt != nil { return 0 }
        let remaining = estimatedRemainingSeconds - max(0, uptime - estimateUpdatedAt)
        // An exhausted estimate is not completion. Unknown/overdue work uses
        // the existing localized calculating state until a fresh rate arrives.
        return remaining > 0 ? remaining : nil
    }
}

nonisolated enum AutoCaptionMenuRunTimingPolicy {
    static let minimumRateSampleSpan: TimeInterval = 2
    static let minimumProgressDelta = 0.02
    static let maximumProgressSamplesPerStage = 12
    static let estimateSmoothingFactor = 0.35

    static func recordStageStart(
        in state: inout AutoCaptionMenuRunTimingState,
        generationID: UUID,
        stage: AutoCaptionMenuRunStage,
        uptime: TimeInterval
    ) {
        guard state.generationID == generationID,
              uptime.isFinite else { return }
        let normalizedUptime = max(
            max(state.runStartedAt ?? uptime, state.stageTimings.last?.terminalAt ?? uptime),
            uptime
        )
        state.activeStage = stage
        state.stageTimings.append(
            AutoCaptionMenuRunStageTiming(
                stage: stage,
                startedAt: normalizedUptime,
                terminalAt: nil
            )
        )
        state.estimatedRemainingSeconds = nil
        state.estimateUpdatedAt = nil
    }

    static func recordProgress(
        in state: inout AutoCaptionMenuRunTimingState,
        generationID: UUID,
        stage: AutoCaptionMenuRunStage,
        progress: Double?,
        cutAnalysisRemainingUpperSeconds: TimeInterval?,
        concurrentCutAnalysisStarted: Bool = false,
        concurrentCutAnalysisCompleted: Bool = false,
        uptime: TimeInterval
    ) {
        guard state.generationID == generationID,
              state.activeStage == stage,
              uptime.isFinite else { return }

        let normalizedProgress = progress.flatMap { value -> Double? in
            guard value.isFinite, value >= 0, value < 1 else { return nil }
            return min(1, max(0, value))
        }
        let previousStageSample = state.progressSamples.last { $0.stage == stage }
        var appendedProgressSample = false
        if let normalizedProgress,
           uptime >= (state.stageTimings.last(where: {
               $0.stage == stage && $0.terminalAt == nil
           })?.startedAt ?? uptime),
           previousStageSample == nil
                || (uptime > (previousStageSample?.uptime ?? uptime)
                    && normalizedProgress > (previousStageSample?.progress ?? 0) + 0.000_1) {
            state.progressSamples.append(
                AutoCaptionMenuRunProgressTimingSample(
                    stage: stage,
                    uptime: uptime,
                    progress: normalizedProgress
                )
            )
            appendedProgressSample = true
            trimProgressSamples(for: stage, in: &state)
        }

        let cutRemaining = cutAnalysisRemainingUpperSeconds.flatMap { value -> TimeInterval? in
            guard value.isFinite,
                  value > 0 else { return nil }
            return value
        }
        guard appendedProgressSample || cutRemaining != nil else { return }

        let activeRemaining: TimeInterval
        if stage == .cutAnalysis, let cutRemaining {
            activeRemaining = cutRemaining
        } else {
            let samples = state.progressSamples.filter { $0.stage == stage }
            guard let latest = samples.last,
                  latest.progress > 0,
                  let baseline = samples.first(where: {
                      latest.uptime - $0.uptime >= minimumRateSampleSpan
                          && latest.progress - $0.progress >= minimumProgressDelta
                  }) else { return }
            let sampleSpan = latest.uptime - baseline.uptime
            let progressDelta = latest.progress - baseline.progress
            let rate = progressDelta / sampleSpan
            guard rate.isFinite, rate > 0 else { return }
            activeRemaining = (1 - latest.progress) / rate
        }
        guard activeRemaining.isFinite, activeRemaining >= 0,
              state.stageTimings.contains(where: {
                  $0.stage == stage && $0.terminalAt == nil
              }) else { return }

        let unfinishedLaterStages = state.plannedStages.drop {
            $0 != stage
        }.dropFirst().filter { later in
            !state.stageTimings.contains { $0.stage == later && $0.terminalAt != nil }
        }
        var rawEstimate = activeRemaining
        for later in unfinishedLaterStages {
            // Only this pair actually overlaps. VAD/translation/speaker work
            // must not inherit a duration guessed from an unrelated algorithm.
            guard stage == .autoCaption, later == .cutAnalysis else {
                state.estimatedRemainingSeconds = nil
                state.estimateUpdatedAt = nil
                return
            }
            if concurrentCutAnalysisCompleted { continue }
            guard concurrentCutAnalysisStarted, let cutRemaining else {
                state.estimatedRemainingSeconds = nil
                state.estimateUpdatedAt = nil
                return
            }
            rawEstimate = max(rawEstimate, cutRemaining)
        }
        guard rawEstimate.isFinite, rawEstimate > 0 else { return }

        let smoothedEstimate: TimeInterval
        if let projectedPrevious = state.projectedRemainingSeconds(at: uptime) {
            smoothedEstimate = projectedPrevious * (1 - estimateSmoothingFactor)
                + rawEstimate * estimateSmoothingFactor
        } else {
            smoothedEstimate = rawEstimate
        }
        state.estimatedRemainingSeconds = max(0, smoothedEstimate)
        state.estimateUpdatedAt = uptime
    }

    static func recordStageTerminal(
        in state: inout AutoCaptionMenuRunTimingState,
        generationID: UUID,
        stage: AutoCaptionMenuRunStage,
        uptime: TimeInterval
    ) {
        guard state.generationID == generationID,
              uptime.isFinite else { return }
        if let index = state.stageTimings.lastIndex(where: {
            $0.stage == stage && $0.terminalAt == nil
        }) {
            state.stageTimings[index].terminalAt = max(
                state.stageTimings[index].startedAt,
                uptime
            )
        }
        if state.activeStage == stage {
            state.activeStage = nil
        }
    }

    static func recordRunTerminal(
        in state: inout AutoCaptionMenuRunTimingState,
        generationID: UUID,
        uptime: TimeInterval
    ) {
        guard state.generationID == generationID,
              uptime.isFinite else { return }
        state.activeStage = nil
        state.runTerminalAt = max(state.runStartedAt ?? uptime, uptime)
        state.estimatedRemainingSeconds = 0
        state.estimateUpdatedAt = uptime
    }

    static func formattedElapsedTime(_ seconds: TimeInterval) -> String {
        formattedTime(seconds, roundingRule: .down)
    }

    static func formattedRemainingTime(_ seconds: TimeInterval) -> String {
        formattedTime(seconds, roundingRule: .up)
    }

    private static func formattedTime(
        _ seconds: TimeInterval,
        roundingRule: FloatingPointRoundingRule
    ) -> String {
        let finiteSeconds = seconds.isFinite ? max(0, seconds) : 0
        let boundedSeconds = min(finiteSeconds, TimeInterval(Int.max / 2))
        let totalSeconds = Int(boundedSeconds.rounded(roundingRule))
        let hours = totalSeconds / 3_600
        let minutes = (totalSeconds % 3_600) / 60
        let remainder = totalSeconds % 60
        if hours > 0 {
            return "\(hours):" + String(format: "%02d:%02d", minutes, remainder)
        }
        return String(format: "%02d:%02d", minutes, remainder)
    }

    private static func trimProgressSamples(
        for stage: AutoCaptionMenuRunStage,
        in state: inout AutoCaptionMenuRunTimingState
    ) {
        while state.progressSamples.lazy.filter({ $0.stage == stage }).count
            > maximumProgressSamplesPerStage,
              let firstIndex = state.progressSamples.firstIndex(where: {
                  $0.stage == stage
              }) {
            state.progressSamples.remove(at: firstIndex)
        }
    }
}

nonisolated struct AutoCaptionMenuRunState: Equatable, Sendable {
    var plannedStages: [AutoCaptionMenuRunStage] = []
    var completedStages: [AutoCaptionMenuRunStage] = []
    var failures: [AutoCaptionMenuRunFailure] = []
    var activeStage: AutoCaptionMenuRunStage?
    var timing: AutoCaptionMenuRunTimingState = .idle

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
    func applyAutoCaptionMenuSettings() {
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
                "vad_noise_suppression": .bool(waveformVADWebRTCNoiseSuppressionEnabled),
                "cut_analysis_enabled": .bool(settings.clipAnalysisEnabled),
                "cut_precision_step": .int(clipAnalysisPrecisionStep),
                "subtitle_auto_snap": .bool(subtitleAutoSnapToCutEnabled),
                "speaker_recognition": .bool(settings.speakerRecognitionEnabled),
                "speaker_learning": .bool(isSpeakerLearningEnabled),
                "speaker_engine": .string(selectedSpeakerDiarizationEngine.rawValue),
                "status": .string("applied")
            ]
        )
    }

    /// Runs enabled functions in the owner-defined order. A failed stage is
    /// recorded and the next enabled stage still starts.
    func startCombinedAutoCaptionMenuRun(
        powerAuthorization: AutoCaptionPowerRunAuthorization? = nil,
        stagesOverride: [AutoCaptionMenuRunStage]? = nil,
        translationRunner: (@MainActor (SubtitleTranslationRunRequest) async -> SubtitleTranslationRunResult)? = nil,
        translationProgress: (() -> Double?)? = nil,
        translationCancellation: (() -> Void)? = nil,
        completedStages: Set<AutoCaptionMenuRunStage> = [],
        stopsAfterFailure: Bool = false,
        skipsEmptySpeechConsumers: Bool = false,
        queueHasNoAudioTrack: Bool = false,
        queueHasVerifiedEmptyVADCheckpoint: Bool = false,
        preservesEditedCuts: Bool = false,
        onStageWillStart: (@MainActor (AutoCaptionMenuRunStage) throws -> Void)? = nil,
        onStageCompleted: (@MainActor (AutoCaptionMenuRunStage) async throws -> Void)? = nil
    ) {
        guard combinedAutoCaptionMenuRunTask == nil,
              !autoCaptionMenuRunState.isRunning else { return }
        if silenceCutSplitEnabled && !editorInterfaceSettings.waveformVADEnabled {
            applyEditorInterfaceSettings(
                editorInterfaceSettings.updatingWaveformVADEnabled(true)
            )
        }
        let stages = stagesOverride ?? AutoCaptionMenuRunStage.plan(
            for: editorInterfaceSettings,
            translationEnabled: subtitleTranslationState.isEnabled
        )
        guard !stages.isEmpty else {
            combinedAutoCaptionMenuRunTimingTask?.cancel()
            combinedAutoCaptionMenuRunTimingTask = nil
            autoCaptionMenuRunState = .idle
            return
        }
        let generationID = UUID()
        let pendingStages = stages.filter { !completedStages.contains($0) }
        let runStartedAt = ProcessInfo.processInfo.systemUptime
        resetCombinedAutoCaptionConcurrentCutAnalysisState()
        combinedAutoCaptionMenuRunGenerationID = generationID
        combinedAutoCaptionTranslationProgressProvider = translationProgress
        combinedAutoCaptionTranslationCancellationHandler = translationCancellation
        let resolvedPowerAuthorization = stages.contains(.autoCaption)
            || stages.contains(.cutAnalysis)
            ? (powerAuthorization ?? AutoCaptionPowerRunPolicy.authorization(
                route: AutoCaptionPowerDeviceSnapshot.currentRoute(),
                requestedCutPrecisionStep: clipAnalysisPrecisionStep
            ))
            : nil

        autoCaptionMenuRunState = AutoCaptionMenuRunState(
            plannedStages: stages,
            completedStages: stages.filter { completedStages.contains($0) },
            activeStage: pendingStages.first,
            timing: .started(
                generationID: generationID,
                plannedStages: stages,
                uptime: runStartedAt
            )
        )
        startCombinedAutoCaptionMenuRunTimingUpdates(generationID: generationID)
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
            for stage in pendingStages {
                guard !Task.isCancelled,
                      self.combinedAutoCaptionMenuRunGenerationID == generationID else { break }
                let noSpeechReason = skipsEmptySpeechConsumers
                    ? BatchCaptionQueueProcessingPolicy.noSpeechReason(
                        hasNoAudioTrack: queueHasNoAudioTrack,
                        completedStages: Set(self.autoCaptionMenuRunState.completedStages),
                        vadState: self.waveformSpeechRegionLoadState,
                        hasVerifiedEmptyVADCheckpoint: queueHasVerifiedEmptyVADCheckpoint)
                    : nil
                let hasNoCaptions = skipsEmptySpeechConsumers
                    && self.autoCaptionMenuRunState.completedStages.contains(.autoCaption)
                    && !self.subtitles.contains { !$0.isGap && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                let skipsStage = noSpeechReason != nil || (hasNoCaptions
                    && (stage == .speakerRecognition || stage == .translation))
                do { if !skipsStage { try onStageWillStart?(stage) } }
                catch {
                    guard !Task.isCancelled,
                          self.combinedAutoCaptionMenuRunGenerationID == generationID else { return }
                    self.autoCaptionMenuRunState.failures.append(.init(stage: stage, reason: .failed, detail: error.localizedDescription))
                    break
                }
                self.autoCaptionMenuRunState.activeStage = stage
                // Confirmed empty audio/VAD has no downstream consumers. Empty
                // recognition alone only skips speaker/translation; failed or
                // unstarted analysis never establishes absence of speech.
                let outcome: CombinedStageOutcome
                if skipsStage {
                    self.logAutomation("caption_queue_stage_skipped", fields: [
                        "stage": .string(stage.rawValue),
                        "reason": .string(noSpeechReason?.rawValue ?? "empty_recognition"),
                        "status": .string("not_run")])
                    outcome = .completed(CombinedStageTerminal(
                        requestID: UUID(), terminalUptime: ProcessInfo.processInfo.systemUptime,
                        processingMilliseconds: 0, coordinatorHandoffMilliseconds: 0
                    ))
                } else {
                    outcome = await self.runCombinedAutoCaptionMenuStage(
                    stage,
                    powerAuthorization: resolvedPowerAuthorization,
                    generationID: generationID,
                    translationRunner: translationRunner,
                    preservesEditedCuts: preservesEditedCuts
                    )
                }
                guard !Task.isCancelled,
                      self.combinedAutoCaptionMenuRunGenerationID == generationID else { return }
                let stageTerminalUptime: TimeInterval
                switch outcome {
                case .completed(let terminal):
                    stageTerminalUptime = terminal.terminalUptime
                    if !self.autoCaptionMenuRunState.completedStages.contains(stage) {
                        self.autoCaptionMenuRunState.completedStages.append(stage)
                    }
                    self.persistPeriodicAnalysisCheckpoint()
                    self.logAutomation(
                        "auto_caption_menu_stage_completed",
                        fields: [
                            "stage": .string(stage.rawValue),
                            "run_generation": .string(generationID.uuidString),
                            "request_id": .string(terminal.requestID.uuidString),
                            "processing_ms": .int(terminal.processingMilliseconds),
                            "coordinator_handoff_ms": .int(terminal.coordinatorHandoffMilliseconds),
                            "run_elapsed_ms": .int(max(
                                0,
                                Int(((stageTerminalUptime - runStartedAt) * 1_000).rounded())
                            )),
                            "status": .string("ok")
                        ]
                    )
                case .failed(let reason, let detail):
                    stageTerminalUptime = ProcessInfo.processInfo.systemUptime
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
                            "remaining_stages_continue": .bool(
                                !(stopsAfterFailure || (stage == .vad && self.silenceCutSplitEnabled))
                            ),
                            "status": .string("failed")
                        ]
                    )
                }
                AutoCaptionMenuRunTimingPolicy.recordStageTerminal(
                    in: &self.autoCaptionMenuRunState.timing,
                    generationID: generationID,
                    stage: stage,
                    uptime: stageTerminalUptime
                )
                if case .completed = outcome, let onStageCompleted {
                    do {
                        try await onStageCompleted(stage)
                    } catch {
                        guard !Task.isCancelled,
                              self.combinedAutoCaptionMenuRunGenerationID == generationID else { return }
                        self.autoCaptionMenuRunState.failures.append(.init(
                            stage: stage, reason: .failed, detail: error.localizedDescription
                        ))
                        break
                    }
                }
                if (stopsAfterFailure || (stage == .vad && self.silenceCutSplitEnabled)),
                   !self.autoCaptionMenuRunState.failures.isEmpty { break }
            }
            // `stopCombinedAutoCaptionMenuRun` publishes the terminal state
            // synchronously. A cancelled coordinator must not wake later and
            // overwrite a freshly started run or log a false completion.
            guard !Task.isCancelled,
                  self.combinedAutoCaptionMenuRunGenerationID == generationID else { return }
            let runTerminalUptime = ProcessInfo.processInfo.systemUptime
            AutoCaptionMenuRunTimingPolicy.recordRunTerminal(
                in: &self.autoCaptionMenuRunState.timing,
                generationID: generationID,
                uptime: runTerminalUptime
            )
            self.autoCaptionMenuRunState.activeStage = nil
            self.combinedAutoCaptionMenuRunTask = nil
            self.combinedAutoCaptionMenuRunTimingTask?.cancel()
            self.combinedAutoCaptionMenuRunTimingTask = nil
            self.combinedAutoCaptionMenuRunGenerationID = nil
            self.resetCombinedAutoCaptionConcurrentCutAnalysisState()
            // PLY921A001: the run ended — apply any cut-analysis player rebuild
            // deferred to keep playback alive during the run (resumes playback
            // if the user is still playing).
            self.flushPendingCutAnalysisPlayerRebuild(reason: "auto_caption_run_completed")
            self.combinedAutoCaptionTranslationProgressProvider = nil
            self.combinedAutoCaptionTranslationCancellationHandler = nil
            if self.autoCaptionMenuRunState.failures.isEmpty {
                self.clearActiveAnalysisResumeCheckpoint(reason: "combined_run_completed")
            }
            if self.autoCaptionMenuRunState.failures.isEmpty,
               self.autoCaptionMenuRunState.completedStages.contains(.autoCaption) {
                self.statusMessage = AppUIStrings.autoCaptionComplete(
                    rowCount: self.subtitles.count
                )
                // CTR1208A03: sections the Cohere engine stopped early in.
                if let notice = self.cohereTranscribeRunGate.takeCompletionNotice() {
                    self.statusMessage = notice
                }
            }
            let captionRunFailed = !self.autoCaptionMenuRunState.failures.isEmpty
            let captionRunMilliseconds = max(0, Int(((runTerminalUptime - runStartedAt) * 1_000).rounded()))
            FinalierAnalytics.feature("caption", "auto_run", result: captionRunFailed ? .fail : .ok, [
                "value_bucket": FinalierAnalytics.countBucket(self.subtitles.count)
            ])
            FinalierAnalytics.perf(
                "auto_caption",
                ms: captionRunMilliseconds,
                result: captionRunFailed ? .fail : .ok
            )
            self.logAutomation(
                "auto_caption_menu_combined_run_completed",
                fields: [
                    "completed_stage_count": .int(self.autoCaptionMenuRunState.completedStages.count),
                    "failed_stage_count": .int(self.autoCaptionMenuRunState.failures.count),
                    "run_elapsed_ms": .int(max(
                        0,
                        Int(((runTerminalUptime - runStartedAt) * 1_000).rounded())
                    )),
                    "status": .string(self.autoCaptionMenuRunState.failures.isEmpty ? "ok" : "completed_with_failures")
                ]
            )
        }
    }

    /// Stops the active stage and prevents cancellation callbacks from advancing
    /// the sequence. Stages already completed remain visible in the summary.
    func stopCombinedAutoCaptionMenuRun(reason: String = "menu_stop") {
        let activeStage = autoCaptionMenuRunState.activeStage
        // Summary invalidation also calls this method. Only the explicit menu
        // stop owns a standalone cut run; changing settings must not cancel it.
        let hadStandaloneCutAnalysis = reason == "menu_stop"
            && activeStage == nil && clipAnalysisProgress != nil
        let hadRun = combinedAutoCaptionMenuRunTask != nil || activeStage != nil
            || hadStandaloneCutAnalysis
        let hadConcurrentCutAnalysis = combinedAutoCaptionConcurrentCutAnalysisTask != nil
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
        case .translation:
            combinedAutoCaptionTranslationCancellationHandler?()
        case nil:
            break
        }
        if hadConcurrentCutAnalysis || hadStandaloneCutAnalysis, activeStage != .cutAnalysis {
            cancelBackgroundCutBoundaryDetection(reason: "auto_caption_menu_stop")
        }
        resetCombinedAutoCaptionConcurrentCutAnalysisState()
        autoCaptionMenuRunState = .idle
        if reason == "menu_stop" {
            clearActiveAnalysisResumeCheckpoint(reason: "explicit_user_stop")
        }
        // PLY921A001: the run was stopped — apply any deferred cut-analysis
        // player rebuild (resumes playback if still playing).
        flushPendingCutAnalysisPlayerRebuild(reason: "auto_caption_run_stopped")
        combinedAutoCaptionTranslationProgressProvider = nil
        combinedAutoCaptionTranslationCancellationHandler = nil
        guard hadRun else { return }
        logAutomation(
            "auto_caption_menu_combined_run_stopped",
            fields: [
                "active_stage": .string(activeStage?.rawValue ?? ""),
                "standalone_cut_analysis": .bool(hadStandaloneCutAnalysis),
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
        let terminalUptime: TimeInterval
        let processingMilliseconds: Int
        let coordinatorHandoffMilliseconds: Int
    }

    private func runCombinedAutoCaptionMenuStage(
        _ stage: AutoCaptionMenuRunStage,
        powerAuthorization: AutoCaptionPowerRunAuthorization?,
        generationID: UUID,
        translationRunner: (@MainActor (SubtitleTranslationRunRequest) async -> SubtitleTranslationRunResult)?,
        preservesEditedCuts: Bool
    ) async -> CombinedStageOutcome {
        let stageStartedAt = ProcessInfo.processInfo.systemUptime
        AutoCaptionMenuRunTimingPolicy.recordStageStart(
            in: &autoCaptionMenuRunState.timing,
            generationID: generationID,
            stage: stage,
            uptime: stageStartedAt
        )
        logAutomation(
            "auto_caption_menu_stage_started",
            fields: [
                "stage": .string(stage.rawValue),
                "run_generation": .string(generationID.uuidString),
                "run_elapsed_ms": .int(max(
                    0,
                    Int((autoCaptionMenuRunState.timing.elapsedSeconds(
                        at: stageStartedAt
                    ) ?? 0) * 1_000)
                )),
                "status": .string("started")
            ]
        )
        switch stage {
        case .vad:
            guard await prepareAudioEnhancementForVAD(),
                  !Task.isCancelled,
                  combinedAutoCaptionMenuRunGenerationID == generationID else {
                return .failed(Task.isCancelled ? .cancelled : .failed, statusMessage)
            }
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
                startedAt: stageStartedAt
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
            if silenceCutSplitEnabled,
               case .loaded = waveformSpeechRegionLoadState {
                guard await applySilenceCutEditsAfterVAD() else {
                    return .failed(.failed, AppUIStrings.silenceCutApplyFailedMessage)
                }
            }
            return .completed(
                logCombinedAutoCaptionMenuStageHandoff(
                    request,
                    terminalUptime: terminalUptime,
                    completionSource: "load_task_terminal"
                )
            )

        case .autoCaption:
            // CTR1208A03: a run armed for the Cohere engine does not need the
            // default engine's model. Without this, a user who downloaded
            // only Cohere could not start Auto Caption at all.
            let usesCohere = cohereTranscribeRunGate.hasArmedRun(
                forGeneration: sttEngineGateGenerationID
            )
            // STTENG1130 (owner 2026-11-30 20:02): the Settings engine choice
            // decides the route. Deepgram needs no local model, so the model
            // gate applies only when the on-device engine runs first.
            let enginePlan = currentSTTEngineRunPlan()
            if enginePlan.primary == .whisper, !usesCohere {
                guard STTRecognitionPopupInteractionPolicy.startTap(
                    state: whisperRecognitionMenuState
                ) == .startRecognition else {
                    return .failed(.unavailable, whisperRecognitionMenuState.detailText)
                }
            }
            let canonicalTerminalTask = prepareCombinedAutoCaptionMenuCanonicalTerminalWaiter()
            let engineOutcome = startSelectedSTTEngineRecognition(
                powerAuthorization: powerAuthorization,
                origin: .combinedRun
            )
            guard case .started(let engineTask) = engineOutcome else {
                cancelCombinedAutoCaptionMenuCanonicalTerminalWaiter()
                if case .rejected(let message) = engineOutcome {
                    return .failed(.unavailable, message)
                }
                return .failed(.unavailable, whisperRecognitionMenuState.detailText)
            }
            guard whisperRecognitionMenuState.isRecognitionRunning
                    || whisperUserRecognitionTask != nil else {
                cancelCombinedAutoCaptionMenuCanonicalTerminalWaiter()
                return .failed(.unavailable, whisperRecognitionMenuState.detailText)
            }
            guard let requestID = whisperRecognitionRequestID,
                  let recognitionTask = engineTask ?? whisperUserRecognitionTask else {
                cancelCombinedAutoCaptionMenuCanonicalTerminalWaiter()
                return .failed(.failed, whisperRecognitionMenuState.detailText)
            }
            let request = CombinedStageRequest(
                generationID: generationID,
                stage: stage,
                requestID: requestID,
                startedAt: stageStartedAt
            )
            if autoCaptionMenuRunState.plannedStages.contains(.cutAnalysis),
               !autoCaptionMenuRunState.completedStages.contains(.cutAnalysis),
               !silenceCutSplitEnabled {
                captureCombinedAutoCaptionConcurrentCutAnalysis(
                    generationID: generationID,
                    precisionStep: powerAuthorization?.effectiveCutPrecisionStep,
                    trigger: "auto_caption_started"
                )
            }
            let canonicalTerminal = await canonicalTerminalTask.value
            await recognitionTask.value
            guard !Task.isCancelled else {
                return .failed(.cancelled, nil)
            }
            guard combinedAutoCaptionMenuRunGenerationID == request.generationID else {
                return .failed(.cancelled, nil)
            }
            guard let canonicalTerminal else {
                return .failed(
                    whisperRecognitionMenuState.phase == .cancelled ? .cancelled : .failed,
                    whisperRecognitionMenuState.detailText
                )
            }
            // An automatic engine fallback publishes under its own request id,
            // so the terminal is matched to this run generation (checked above)
            // rather than to the id the first engine was started with.
            guard whisperRecognitionMenuState.phase == .installed else {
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
            if let concurrentTask = combinedAutoCaptionConcurrentCutAnalysisTask,
               let requestID = combinedAutoCaptionConcurrentCutAnalysisRequestID,
               let startedAt = combinedAutoCaptionConcurrentCutAnalysisStartedAt {
                let request = CombinedStageRequest(
                    generationID: generationID,
                    stage: stage,
                    requestID: requestID,
                    startedAt: startedAt
                )
                await concurrentTask.value
                defer { resetCombinedAutoCaptionConcurrentCutAnalysisState() }
                guard !Task.isCancelled else {
                    return .failed(.cancelled, nil)
                }
                guard combinedAutoCaptionMenuRunGenerationID == generationID else {
                    return .failed(.cancelled, nil)
                }
                guard cutBoundaryDetectionLastTerminalRequestID == request.requestID else {
                    return .failed(
                        cutBoundaryDetectionLastStatus.contains("cancel")
                            ? .cancelled
                            : .failed,
                        cutBoundaryDetectionLastStatus
                    )
                }
                if cutBoundaryDetectionLastStatus.hasPrefix("clip_analysis_ok")
                    || cutBoundaryDetectionLastStatus.hasPrefix("clip_analysis_empty") {
                    return .completed(
                        logCombinedAutoCaptionMenuStageHandoff(
                            request,
                            terminalUptime: ProcessInfo.processInfo.systemUptime,
                            completionSource: "concurrent_cut_task_terminal"
                        )
                    )
                }
                return .failed(.failed, cutBoundaryDetectionLastStatus)
            }
            guard startVideoClipAnalysisDetection(
                intent: preservesEditedCuts ? .editedQueueReanalysis
                    : silenceCutSplitEnabled ? .combinedAfterSilence : .combinedExplicitStage,
                restartActiveScan: true,
                precisionStepOverride: powerAuthorization?.effectiveCutPrecisionStep,
                powerRoute: nil
            ) else {
                let authorization = powerAuthorization ?? AutoCaptionPowerRunPolicy.authorization(
                    route: AutoCaptionPowerDeviceSnapshot.currentRoute(),
                    requestedCutPrecisionStep: clipAnalysisPrecisionStep
                )
                if !authorization.allowsCutAnalysis && !isBatchCaptionQueueWorker {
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
                startedAt: stageStartedAt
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
                startedAt: stageStartedAt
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
        case .translation:
            guard let translationRunner,
                  let translationRequest = subtitleTranslationRunRequest() else {
                return .failed(.unavailable, nil)
            }
            let request = CombinedStageRequest(
                generationID: generationID,
                stage: stage,
                requestID: UUID(),
                startedAt: stageStartedAt
            )
            let result = await translationRunner(translationRequest)
            guard !Task.isCancelled,
                  combinedAutoCaptionMenuRunGenerationID == generationID else {
                return .failed(.cancelled, nil)
            }
            guard result.sourceRevision == subtitleSourceRevision else {
                return .failed(.failed, nil)
            }
            let installed = installSubtitleTranslationRunResult(result)
            guard installed else {
                return .failed(
                    result.failures.values.contains(.cancelled)
                        ? .cancelled
                        : .failed,
                    nil
                )
            }
            guard result.failures.isEmpty else {
                return .failed(.failed, nil)
            }
            return .completed(
                logCombinedAutoCaptionMenuStageHandoff(
                    request,
                    terminalUptime: ProcessInfo.processInfo.systemUptime,
                    completionSource: "translation_track_publish"
                )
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
            terminalUptime: terminalUptime,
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
        combinedAutoCaptionMenuRunTimingTask?.cancel()
        combinedAutoCaptionMenuRunTimingTask = nil
        autoCaptionMenuRunState.timing = .idle
        cancelCombinedAutoCaptionMenuCanonicalTerminalWaiter()
    }

    /// A completed summary belongs to the feature-gate plan that produced it.
    /// Clear it as soon as that plan changes so a new project's or a new run's
    /// enabled functions never inherit stale progress or failure text.
    func clearCombinedAutoCaptionMenuRunSummary(reason: String = "summary_cleared") {
        stopCombinedAutoCaptionMenuRun(reason: reason)
        autoCaptionMenuRunState = .idle
    }

    func refreshCombinedAutoCaptionMenuRunTiming(
        generationID: UUID,
        uptime: TimeInterval = ProcessInfo.processInfo.systemUptime
    ) {
        guard combinedAutoCaptionMenuRunGenerationID == generationID,
              let activeStage = autoCaptionMenuRunState.activeStage else { return }
        let progress: Double?
        switch activeStage {
        case .vad:
            if case .loading(_, let value) = waveformSpeechRegionLoadState {
                progress = value
            } else {
                progress = nil
            }
        case .autoCaption:
            progress = whisperRecognitionMenuState.progressFraction
        case .cutAnalysis:
            progress = clipAnalysisProgress
        case .speakerRecognition:
            progress = speakerDiarizationProgress
        case .translation:
            progress = combinedAutoCaptionTranslationProgressProvider?()
        }
        if activeStage == .autoCaption,
           AutoCaptionMenuCutAnalysisOverlapPolicy.shouldStartDeferredCutAnalysis(
               isPending: combinedAutoCaptionConcurrentCutAnalysisFallbackPending,
               autoCaptionProgress: progress
           ) {
            startDeferredCombinedAutoCaptionCutAnalysis(
                generationID: generationID,
                precisionStep: combinedAutoCaptionConcurrentCutAnalysisPrecisionStep
            )
        }
        AutoCaptionMenuRunTimingPolicy.recordProgress(
            in: &autoCaptionMenuRunState.timing,
            generationID: generationID,
            stage: activeStage,
            progress: progress,
            cutAnalysisRemainingUpperSeconds: clipAnalysisProgressDetail?.estimatedRemainingUpperSeconds,
            concurrentCutAnalysisStarted: combinedAutoCaptionConcurrentCutAnalysisTask != nil,
            concurrentCutAnalysisCompleted: combinedAutoCaptionConcurrentCutAnalysisRequestID != nil
                && combinedAutoCaptionConcurrentCutAnalysisRequestID == cutBoundaryDetectionLastTerminalRequestID
                && (cutBoundaryDetectionLastStatus.hasPrefix("clip_analysis_ok")
                    || cutBoundaryDetectionLastStatus.hasPrefix("clip_analysis_empty")),
            uptime: uptime
        )
    }

    private func startCombinedAutoCaptionMenuRunTimingUpdates(generationID: UUID) {
        combinedAutoCaptionMenuRunTimingTask?.cancel()
        combinedAutoCaptionMenuRunTimingTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard !Task.isCancelled,
                      let self,
                      self.combinedAutoCaptionMenuRunGenerationID == generationID else {
                    return
                }
                self.refreshCombinedAutoCaptionMenuRunTiming(
                    generationID: generationID
                )
            }
        }
    }

    private func captureCombinedAutoCaptionConcurrentCutAnalysis(
        generationID: UUID,
        precisionStep: Int?,
        trigger: String
    ) {
        guard combinedAutoCaptionMenuRunGenerationID == generationID,
              combinedAutoCaptionConcurrentCutAnalysisTask == nil else { return }
        combinedAutoCaptionConcurrentCutAnalysisPrecisionStep = precisionStep
        let startedAt = ProcessInfo.processInfo.systemUptime
        guard let requestID = cutBoundaryDetectionRequestID,
              let task = cutBoundaryDetectionTask else {
            combinedAutoCaptionConcurrentCutAnalysisFallbackPending = true
            logAutomation(
                "auto_caption_menu_cut_analysis_overlap_start",
                fields: [
                    "run_generation": .string(generationID.uuidString),
                    "trigger": .string(trigger),
                    "fallback_pending": .bool(
                        combinedAutoCaptionConcurrentCutAnalysisFallbackPending
                    ),
                    "status": .string("not_started")
                ]
            )
            return
        }
        combinedAutoCaptionConcurrentCutAnalysisTask = task
        combinedAutoCaptionConcurrentCutAnalysisRequestID = requestID
        combinedAutoCaptionConcurrentCutAnalysisStartedAt = startedAt
        combinedAutoCaptionConcurrentCutAnalysisFallbackPending = false
        logAutomation(
            "auto_caption_menu_cut_analysis_overlap_start",
            fields: [
                "run_generation": .string(generationID.uuidString),
                "request_id": .string(requestID.uuidString),
                "trigger": .string(trigger),
                "fallback_pending": .bool(false),
                "status": .string("started")
            ]
        )
    }

    private func startDeferredCombinedAutoCaptionCutAnalysis(
        generationID: UUID,
        precisionStep: Int?
    ) {
        guard combinedAutoCaptionMenuRunGenerationID == generationID,
              combinedAutoCaptionConcurrentCutAnalysisTask == nil,
              combinedAutoCaptionConcurrentCutAnalysisFallbackPending else { return }
        combinedAutoCaptionConcurrentCutAnalysisFallbackPending = false
        let didStart = startVideoClipAnalysisDetection(
            intent: .automaticConcurrent,
            restartActiveScan: true,
            precisionStepOverride: precisionStep,
            powerRoute: nil
        )
        guard didStart else {
            logAutomation(
                "auto_caption_menu_cut_analysis_overlap_start",
                fields: [
                    "run_generation": .string(generationID.uuidString),
                    "trigger": .string("auto_caption_80_percent"),
                    "fallback_pending": .bool(false),
                    "status": .string("not_started")
                ]
            )
            return
        }
        captureCombinedAutoCaptionConcurrentCutAnalysis(
            generationID: generationID,
            precisionStep: precisionStep,
            trigger: "auto_caption_80_percent"
        )
        combinedAutoCaptionConcurrentCutAnalysisFallbackPending = false
    }

    private func resetCombinedAutoCaptionConcurrentCutAnalysisState() {
        combinedAutoCaptionConcurrentCutAnalysisTask = nil
        combinedAutoCaptionConcurrentCutAnalysisRequestID = nil
        combinedAutoCaptionConcurrentCutAnalysisStartedAt = nil
        combinedAutoCaptionConcurrentCutAnalysisPrecisionStep = nil
        combinedAutoCaptionConcurrentCutAnalysisFallbackPending = false
    }

    @discardableResult
    private func stopCombinedAutoCaptionMenuRunSpeechRegionWork() -> Bool {
        if audioEnhancementSessionOwner.task != nil { stopAudioEnhancement() }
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
