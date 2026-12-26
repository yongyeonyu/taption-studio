import Foundation
import TaptionBottomMenuKit
import Testing
@testable import Taption

/// Owner menu merge: 자동 자막 and 영상 분석 became ONE menu named 자동 자막.
///
/// 1. Tabs are `자동 자막 | VAD | 컷 분석 | 화자 인식 | 자동 번역`, Auto Caption in front;
///    Noise Filter is contained in VAD.
/// 2. 시작 / 정지 are pinned at the bottom and live on every tab.
/// 3. 시작 runs every enabled function as one combined run.
/// 4. Each tab still starts only its own function.
/// 5. VAD, 화자 인식 and 화자 학습 left 설정 › 음성 for the tabs that run them.
/// 6. Exactly one bottom-menu entry point remains, named 자동 자막.
///
/// The structure lives in view bodies, so the policy assertions are paired with
/// source assertions: a correct policy that the body ignores still ships the
/// wrong menu.
@MainActor
struct AutoCaptionMergedMenuTests {
    @Test func completedConcurrentCutUsesTerminalIdentityAfterProgressIsCleared() {
        let model = ContentViewModel(previewMode: false)
        let generation = UUID()
        let cutRequest = UUID()
        model.combinedAutoCaptionMenuRunGenerationID = generation
        model.combinedAutoCaptionConcurrentCutAnalysisRequestID = cutRequest
        model.cutBoundaryDetectionLastTerminalRequestID = cutRequest
        model.cutBoundaryDetectionLastStatus = "clip_analysis_ok"
        model.clipAnalysisProgress = nil
        model.autoCaptionMenuRunState = AutoCaptionMenuRunState(
            plannedStages: [.autoCaption, .cutAnalysis], activeStage: .autoCaption,
            timing: .started(generationID: generation,
                plannedStages: [.autoCaption, .cutAnalysis], uptime: 0)
        )
        AutoCaptionMenuRunTimingPolicy.recordStageStart(
            in: &model.autoCaptionMenuRunState.timing,
            generationID: generation, stage: .autoCaption, uptime: 0
        )
        model.whisperRecognitionMenuState.progressFraction = 0.1
        model.refreshCombinedAutoCaptionMenuRunTiming(generationID: generation, uptime: 0)
        model.whisperRecognitionMenuState.progressFraction = 0.3
        model.refreshCombinedAutoCaptionMenuRunTiming(generationID: generation, uptime: 2)
        #expect(model.autoCaptionMenuRunState.timing.estimatedRemainingSeconds != nil)
        #expect((model.autoCaptionMenuRunState.timing.estimatedRemainingSeconds ?? 0) > 0)
        model.cutBoundaryDetectionLastTerminalRequestID = UUID()
        model.whisperRecognitionMenuState.progressFraction = 0.5
        model.refreshCombinedAutoCaptionMenuRunTiming(generationID: generation, uptime: 4)
        #expect(model.autoCaptionMenuRunState.timing.estimatedRemainingSeconds == nil)
    }

    @Test func overallProgressStaysDeterminateDuringConcurrentCutAndShowsForTabOnlyRecognition() {
        let activeAutoCaption = AutoCaptionMenuRunState(
            plannedStages: [.autoCaption, .cutAnalysis],
            completedStages: [],
            activeStage: .autoCaption
        )
        #expect(
            WaveformVADRunPopupView.overallProgressDisplay(
                runState: activeAutoCaption,
                activeStageProgress: 0.44,
                isAnalyzing: true,
                isRecognitionRunning: true,
                recognitionProgress: 0.44,
                isVADLoading: false,
                vadProgress: nil,
                speakerProgress: nil,
                isTranslationRunning: false,
                translationProgress: 0
            ) == .determinate(activeAutoCaption.overallProgress(activeStageProgress: 0.44))
        )

        let activeCutOnly = AutoCaptionMenuRunState(
            plannedStages: [.cutAnalysis],
            completedStages: [],
            activeStage: .cutAnalysis
        )
        #expect(
            WaveformVADRunPopupView.overallProgressDisplay(
                runState: activeCutOnly,
                activeStageProgress: 0.2,
                isAnalyzing: true,
                isRecognitionRunning: false,
                recognitionProgress: 0,
                isVADLoading: false,
                vadProgress: nil,
                speakerProgress: nil,
                isTranslationRunning: false,
                translationProgress: 0
            ) == .indeterminateCut
        )

        #expect(
            WaveformVADRunPopupView.overallProgressDisplay(
                runState: .idle,
                activeStageProgress: nil,
                isAnalyzing: false,
                isRecognitionRunning: true,
                recognitionProgress: 0.57,
                isVADLoading: false,
                vadProgress: nil,
                speakerProgress: nil,
                isTranslationRunning: false,
                translationProgress: 0
            ) == .determinate(0.57)
        )

        #expect(
            WaveformVADRunPopupView.overallProgressDisplay(
                runState: .idle,
                activeStageProgress: nil,
                isAnalyzing: false,
                isRecognitionRunning: false,
                recognitionProgress: 0,
                isVADLoading: false,
                vadProgress: nil,
                speakerProgress: nil,
                isTranslationRunning: false,
                translationProgress: 0
            ) == .hidden
        )
    }

    private static let menuPath = "Taption/UI/Release/WaveformVADRunPopupView.swift"
    private static let canvasPopupsPath = "Taption/UI/Release/EditorCanvasView+Popups.swift"

    // MARK: - 1. Tab structure

    @Test func autoCaptionIsTheFirstTabAheadOfTheAdoptedVideoAnalysisTabs() {
        #expect(
            WaveformVADRunPopupView.Tab.allCases
                == [.autoCaption, .vad, .cut, .speaker, .translation]
        )
        // The adopted tabs keep their identifiers, so existing automation and
        // the beta-device tab request still resolve.
        #expect(WaveformVADRunPopupView.Tab.autoCaption.rawValue == "auto_caption")
        #expect(WaveformVADRunPopupView.Tab.vad.rawValue == "vad")
        #expect(WaveformVADRunPopupView.Tab.cut.rawValue == "cut")
        #expect(WaveformVADRunPopupView.Tab.speaker.rawValue == "speaker")
        #expect(WaveformVADRunPopupView.Tab.translation.rawValue == "translation")
    }

    @Test func vadContainsNoiseFilterWithoutASeparateTab() throws {
        let menu = try sourceFile(Self.menuPath)
        let vad = try sourceSlice(
            menu,
            from: "private var vadTab: some View {",
            to: "private var audioEnhancementTab: some View {"
        )

        #expect(vad.contains("audioEnhancementTab"))
        #expect(!menu.contains("case noiseFilter"))
        #expect(!menu.contains("case .noiseFilter"))
    }

    @Test func noiseFilterUsesOrderedIndependentEngineCards() throws {
        let view = try sourceFile("Taption/UI/Release/Features/AudioEnhancement/AudioEnhancementView.swift")
        let webRTC = try #require(view.range(of: "engineCard(.webRTCAudioProcessing, controls: \\.webRTC)"))
        let clearVoice = try #require(view.range(of: "engineCard(.taptionClearVoice, controls: \\.clearVoice)"))
        #expect(webRTC.lowerBound < clearVoice.lowerBound)
        #expect(view.contains("noiseReductionSteps.count"))
        #expect(view.contains("noiseEngine: engine.runtimeID"))
        #expect(view.contains("range: 1...10")) // Speech enhancement keeps its full range.
        #expect(view.contains("coordinator.state.pipeline.isWebRTCNoiseReductionEnabled"))
        #expect(view.contains("level: \\.noiseReductionLevel"))
        #expect(view.contains("level: \\.speechEnhancementLevel"))
        #expect(view.contains("audioEnhancementApplyFilterTitle"))
        #expect(view.contains("source: \"Apply voice filter\""))
        #expect(view.contains("toggle.audio_enhancement.apply_filter"))
        #expect(!view.contains("picker.audio_enhancement.comparison"))
        #expect(!view.contains("audioEnhancementComparisonTitle"))
        #expect(!view.contains("private var actionBar"))
        #expect(!view.contains("button.audio_enhancement.run"))
        #expect(!view.contains("button.audio_enhancement.apply"))
        #expect(!view.contains("button.audio_enhancement.bypass"))
        #expect(!view.contains("presetControl"))
        #expect(!view.contains("enginePicker"))
    }

    @Test func menuRendersOneTabBarAndNamesItselfAutoCaption() throws {
        let menu = try sourceFile(Self.menuPath)
        #expect(menu.contains("\"button.video_analysis.tab.\\($0.rawValue)\""))
        #expect(menu.contains("case .autoCaption:"))
        #expect(menu.contains("autoCaptionTab"))
        #expect(menu.contains("case .translation:"))
        #expect(menu.contains("translationTab"))
        // Header names the merged menu, not the retired one.
        #expect(menu.contains("uiText(key: \"menu.stt\", source: AppUIStrings.sttMenuTitle)"))
        #expect(!menu.contains("AppUIStrings.videoAnalysisMenuTitle"))
        #expect(!menu.contains("AppUIStrings.autoCaptionMenuPopupSubtitle"))
    }

    // MARK: - 2/3. Pinned run bar and the combined run

    @Test func startAndStopArePinnedOutsideTheTabSwitch() throws {
        let menu = try sourceFile(Self.menuPath)
        let body = try sourceSlice(menu, from: "var body: some View", to: "private var header")

        // The tab switch renders inside the scroll area; the run bar is a
        // sibling of it, so neither control depends on the selected tab.
        let switchIndex = try #require(body.range(of: "switch selectedTab {")?.lowerBound)
        let runBarIndex = try #require(body.range(of: "runControlBar")?.lowerBound)
        #expect(switchIndex < runBarIndex)
        #expect(!body.contains("case .vad:\n                                runControlBar"))

        let runBar = try sourceSlice(
            menu,
            from: "private var runControlBar: some View {",
            to: "private var configuredRunStages"
        )
        #expect(runBar.contains("button.auto_caption_menu.start"))
        #expect(runBar.contains("button.auto_caption_menu.stop"))
        #expect(runBar.contains("button.auto_caption_menu.save"))
        #expect(runBar.contains("if onSaveUserDefault("))
        #expect(runBar.contains("onStartCombinedRun("))
        #expect(runBar.contains("onApply("))
        #expect(runBar.contains("onStopRun()"))
        #expect(runBar.contains("isEnabled: canStartCombinedRun"))
        #expect(runBar.contains("isEnabled: isAnyRunActive"))
        // One progress surface for the combined run.
        #expect(menu.contains("progress.auto_caption_menu.run"))
    }

    @Test func pinnedRunBarShowsPrivacySafeDetailedStageProgressAndCutETA() throws {
        let menu = try sourceFile(Self.menuPath)

        #expect(menu.contains("group.auto_caption_menu.detail_log"))
        #expect(menu.contains("ForEach(detailedLogStages"))
        #expect(menu.contains("whisperRecognitionMenuState.detailText"))
        #expect(menu.contains("whisperRecognitionMenuState.isRecognitionRunning"))
        #expect(menu.contains("clipAnalysisProgressDetail"))
        let cutProgress = try sourceSlice(
            menu,
            from: "private func cutAnalysisProgressText(",
            to: "private func cutAnalysisStageTitle("
        )
        #expect(cutProgress.contains("detail.currentElapsedSeconds()"))
        #expect(cutProgress.contains("AppUIStrings.autoCaptionElapsedTimeTemplate"))
        #expect(menu.contains("if shouldShowDetailedRunLog"))
        #expect(menu.contains("text.clip_analysis.estimated_remaining"))
        // Detailed progress is status metadata only; no generated subtitle row
        // text is threaded into the pinned log.
        let detail = try sourceSlice(
            menu,
            from: "private var detailedRunLog: some View {",
            to: "private func stageTitle("
        )
        #expect(!detail.contains("activeSubtitleText"))
        #expect(!detail.contains("timelineSubtitles"))
    }

    @Test func cutProgressAdvancesElapsedTimeWhileWaitingForAnEstimate() {
        let progress = VideoClipAnalysisProgressEstimator.initial(precisionStep: 0, totalFrames: 90)
        #expect(!progress.hasEstimatedRemainingRange)
        #expect(progress.currentElapsedSeconds(uptime: progress.observedUptime - 1) == 0)
        #expect(progress.currentElapsedSeconds(uptime: progress.observedUptime + 3) == 3)
    }

    @Test func combinedRunTimingUsesMonotonicUptimeAndLocalizedCompactCopy() throws {
        let menu = try sourceFile(Self.menuPath)
        let run = try sourceFile(
            "Taption/UI/Release/ContentViewModel+AutoCaptionMenuRun.swift"
        )

        #expect(menu.contains("TimelineView(.periodic(from: .now, by: 1))"))
        #expect(menu.contains("ProcessInfo.processInfo.systemUptime"))
        #expect(menu.contains("text.auto_caption_menu.run_timing"))
        #expect(menu.contains("autoCaptionElapsedTimeTemplate"))
        #expect(menu.contains("autoCaptionEstimatedTimeRemainingTemplate"))
        #expect(menu.contains("autoCaptionCalculatingEstimatedTimeTitle"))
        #expect(menu.contains("autoCaptionRunTimingAccessibilityTemplate"))
        #expect(run.contains("combinedAutoCaptionMenuRunGenerationID == generationID"))
        #expect(run.contains("refreshCombinedAutoCaptionMenuRunTiming("))
        #expect(run.contains("clipAnalysisProgressDetail?.estimatedRemainingUpperSeconds"))
        #expect(run.contains("auto_caption_menu_stage_started"))
        #expect(run.contains("run_elapsed_ms"))
        #expect(!run.contains("Date().timeIntervalSince"))
    }

    @Test func combinedRunUsesTheOwnerOrderAndContinuesAfterAStageFailure() throws {
        let run = try sourceFile("Taption/UI/Release/ContentViewModel+AutoCaptionMenuRun.swift")
        #expect(run.contains("func startCombinedAutoCaptionMenuRun("))
        var allEnabled = EditorInterfaceSettings()
        allEnabled.speakerRecognitionEnabled = true
        #expect(
            AutoCaptionMenuRunStage.plan(for: allEnabled)
                == [.vad, .autoCaption, .cutAnalysis, .speakerRecognition]
        )
        #expect(
            AutoCaptionMenuRunStage.plan(for: allEnabled, translationEnabled: true)
                == [.vad, .autoCaption, .cutAnalysis, .speakerRecognition, .translation]
        )

        var selected = allEnabled
        selected.autoCaptionEnabled = false
        selected.clipAnalysisEnabled = false
        #expect(AutoCaptionMenuRunStage.plan(for: selected) == [.vad, .speakerRecognition])

        // Every stage delegates to the existing engine entry point. The loop
        // records a failure instead of returning, so later enabled stages run.
        #expect(run.contains("for stage in pendingStages"))
        #expect(run.contains("startManualWaveformSpeechRegionDetection("))
        // STTENG1212: the Settings engine choice routes the recognition stage.
        #expect(run.contains("startSelectedSTTEngineRecognition("))
        #expect(run.contains("powerAuthorization: powerAuthorization,"))
        #expect(run.contains("startVideoClipAnalysisDetection("))
        #expect(run.contains("startSpeakerDiarization()"))
        #expect(run.contains("case .translation:"))
        #expect(run.contains("await translationRunner(translationRequest)"))
        #expect(run.contains("installSubtitleTranslationRunResult(result)"))
        #expect(run.contains("autoCaptionMenuRunState.failures.append("))
        #expect(run.contains("\"remaining_stages_continue\": .bool("))

        // 정지 cancels every lane the run can start.
        #expect(run.contains("stopWhisperRecognition()"))
        #expect(run.contains("cancelBackgroundCutBoundaryDetection(reason: \"auto_caption_menu_stop\")"))
        #expect(run.contains("cancelSpeakerDiarization(reason: \"auto_caption_menu_stop\")"))
        #expect(run.contains("stopCombinedAutoCaptionMenuRunSpeechRegionWork()"))
        #expect(run.contains("combinedAutoCaptionTranslationCancellationHandler?()"))
        // Review fix: the stop owns only the VAD lane. `cancelWaveformLoad`
        // would also kill the open project's waveform peaks load, which this run
        // never started, and would leave the lane on `.loading` when the stop
        // lands before a load task exists. Code only — the comment that explains
        // why the call is gone must not falsify the assertion.
        #expect(!Self.strippingComments(run).contains("cancelWaveformLoad("))
        #expect(run.contains("waveformSpeechRegionSession.cancel(resetRequestID: true)"))
        #expect(run.contains("waveformSpeechRegionLoadState = .cancelled(requestID: requestID)"))
        // The coordinator owns sequencing only; no new detector was introduced.
        #expect(!run.contains("Detector"))
    }

    @Test func combinedRunAwaitsGenerationQualifiedStageTasksInsteadOfPolling() throws {
        let run = try sourceFile("Taption/UI/Release/ContentViewModel+AutoCaptionMenuRun.swift")

        #expect(run.contains("await deferredTask.value"))
        #expect(run.contains("await terminalTask.value"))
        #expect(run.contains("await recognitionTask.value"))
        #expect(run.contains("await cutTask.value"))
        #expect(run.contains("await speakerTask.value"))
        #expect(run.contains("auto_caption_menu_stage_handoff_ready"))
        #expect(run.contains("completion_source"))
        #expect(!run.contains("waitForCombinedAutoCaptionMenuStageTick"))
        #expect(!run.contains("80_000_000"))
    }

    @Test func combinedRunOverlapsCutAnalysisAndRetriesOnceAtEightyPercent() throws {
        #expect(
            !AutoCaptionMenuCutAnalysisOverlapPolicy.shouldStartDeferredCutAnalysis(
                isPending: true,
                autoCaptionProgress: 0.799
            )
        )
        #expect(
            AutoCaptionMenuCutAnalysisOverlapPolicy.shouldStartDeferredCutAnalysis(
                isPending: true,
                autoCaptionProgress: 0.8
            )
        )
        #expect(
            !AutoCaptionMenuCutAnalysisOverlapPolicy.shouldStartDeferredCutAnalysis(
                isPending: false,
                autoCaptionProgress: 1
            )
        )

        let run = try sourceFile("Taption/UI/Release/ContentViewModel+AutoCaptionMenuRun.swift")
        #expect(run.contains("intent: .automaticConcurrent"))
        #expect(run.contains("trigger: \"auto_caption_started\""))
        #expect(run.contains("trigger: \"auto_caption_80_percent\""))
        #expect(run.contains("completionSource: \"concurrent_cut_task_terminal\""))
        #expect(run.contains("combinedAutoCaptionConcurrentCutAnalysisTask"))
        #expect(run.contains("cancelBackgroundCutBoundaryDetection(reason: \"auto_caption_menu_stop\")"))

        for recognitionPath in [
            "Taption/UI/Release/ContentViewModel+WhisperRecognitionExecution.swift",
            "Taption/UI/Release/ContentViewModel+AppleSpeechTranscriberRecognition.swift",
        ] {
            let recognition = try sourceFile(recognitionPath)
            #expect(recognition.contains("let shouldRunConcurrentCutAnalysis = cutAnalysisRequested"))
            #expect(!recognition.contains("combined_explicit_stage_deferred"))
            #expect(!recognition.contains("deferred_to_combined_stage"))
        }
    }

    @Test func combinedRunRejectsLateGenerationAndPublishesCanonicalTerminalBeforeMaintenance() throws {
        let run = try sourceFile("Taption/UI/Release/ContentViewModel+AutoCaptionMenuRun.swift")
        #expect(run.contains("let generationID = UUID()"))
        #expect(run.contains("combinedAutoCaptionMenuRunGenerationID == generationID"))
        #expect(run.contains("canonical_subtitle_publish"))
        #expect(run.contains("invalidateCombinedAutoCaptionMenuRunGeneration()"))
        #expect(run.contains("terminalRequestID == request.requestID"))
        #expect(run.contains("cutBoundaryDetectionLastTerminalRequestID == request.requestID"))
        #expect(run.contains("speakerDiarizationLastTerminalRequestID == request.requestID"))
        #expect(run.contains("processing_ms"))
        #expect(run.contains("coordinator_handoff_ms"))
        let canonicalWait = try #require(
            run.range(of: "let canonicalTerminal = await canonicalTerminalTask.value")?.lowerBound
        )
        let recognitionTerminal = try #require(
            run.range(of: "await recognitionTask.value", range: canonicalWait..<run.endIndex)?.lowerBound
        )
        let finalPhase = try #require(
            run.range(of: "whisperRecognitionMenuState.phase == .installed", range: recognitionTerminal..<run.endIndex)?.lowerBound
        )
        #expect(canonicalWait < recognitionTerminal)
        #expect(recognitionTerminal < finalPhase)
        #expect(run.contains("self.statusMessage = AppUIStrings.autoCaptionComplete("))

        let recognition = try sourceFile(
            "Taption/UI/Release/ContentViewModel+WhisperRecognitionExecution.swift"
        )
        let canonicalSignal = try #require(
            recognition.range(of: "signalCombinedAutoCaptionMenuCanonicalTerminal(requestID: requestID)")?.lowerBound
        )
        let maintenance = try #require(
            recognition.range(of: "prewarmWhisperPostRecognitionPlaybackTimelineCache")?.lowerBound
        )
        #expect(canonicalSignal < maintenance)
        #expect(recognition.contains("await Task.yield()"))
    }

    @Test func cutDiagnosticsRoutesRecoveryAndPublishesTimingStages() throws {
        let analysis = try sourceFile(
            "Taption/UI/Release/ContentViewModel+ManualMediaAnalysis.swift"
        )
        #expect(analysis.contains("recovery_full_no_gradual_runtime_v1_3"))
        #expect(analysis.contains("includes_gradual_transitions"))
        #expect(analysis.contains(".bool(false)"))
        #expect(analysis.contains("clip_analysis_analyzer_result_ready"))
        #expect(analysis.contains("clip_analysis_diagnostics_started"))
        #expect(analysis.contains("clip_analysis_recovery_started"))
        #expect(analysis.contains("final_commit_uptime_ms"))
        #expect(analysis.contains("clip_analysis_task_terminal"))
        #expect(countOccurrences(
            of: "completeProgressiveClipAnalysisEditBatch(",
            in: analysis
        ) == 1) // Every intent now shares the sealed owner and commits once.
    }

    @Test func recognitionStartsWithoutPowerPromptAndCutAnalysisOwnsThePowerGate() throws {
        let menu = try sourceFile(Self.menuPath)
        let panel = try EditorSourceContractReader.sharedEditorBottomMenuSources()
        let run = try sourceFile("Taption/UI/Release/ContentViewModel+AutoCaptionMenuRun.swift")
        let cut = try sourceFile("Taption/UI/Release/ContentViewModel+ManualMediaAnalysis.swift")

        #expect(menu.contains("requestAuthorizedCombinedRunStart()"))
        #expect(!menu.contains("pendingCombinedPowerAuthorization"))
        #expect(menu.contains("onStartCombinedRun("))
        #expect(panel.contains("requestAuthorizedRecognitionStart()"))
        #expect(panel.contains("onStartRecognition(authorization)"))
        #expect(!panel.contains("guidance = .batteryAuthorization(authorization)"))
        #expect(run.contains("precisionStepOverride: powerAuthorization?.effectiveCutPrecisionStep"))
        #expect(cut.contains("precisionStepOverride ?? requestedPrecisionStep"))
        #expect(cut.contains("if powerAuthorization.warnsBatteryModeForCutAnalysis && !isBatchCaptionQueueWorker"))
        #expect(cut.contains("AppUIStrings.cutAnalysisContinuingOnBatteryMessage"))
        #expect(cut.contains("\"clip_analysis_battery_notice\""))
        #expect(
            cut.range(of: "if powerAuthorization.warnsBatteryModeForCutAnalysis && !isBatchCaptionQueueWorker")!.lowerBound
                < cut.range(of: "cancelBackgroundCutBoundaryDetection(reason: \"clip_analysis_started\")")!.lowerBound
        )
        #expect(!cut.contains("clipAnalysisPrecisionStep = precisionStep"))
    }

    /// An unavailable Auto Caption stage is reported by the coordinator; it
    /// does not suppress VAD, Cut Analysis or Speaker Recognition.
    @Test func individualAutoCaptionStartKeepsItsModelGuard() {
        let undownloaded = WhisperRecognitionMenuState(selectedModelID: .smallMultilingual)
        #expect(
            STTRecognitionPopupInteractionPolicy.startTap(state: undownloaded)
                != .startRecognition
        )
        #expect(
            STTRecognitionPopupInteractionPolicy.startTap(
                state: WhisperRecognitionMenuState(modelSelectionOrder: [])
            ) == .promptModelSelection
        )
        let ready = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual]
        )
        #expect(
            STTRecognitionPopupInteractionPolicy.startTap(state: ready) == .startRecognition
        )
        #expect(
            AutoCaptionMenuRunStage.plan(
                for: EditorInterfaceSettings().updatingSpeakerRecognitionEnabled(true)
            )
                == [.vad, .autoCaption, .cutAnalysis, .speakerRecognition]
        )
    }

    @Test func overallProgressCountsFailuresAsSettledStages() {
        let state = AutoCaptionMenuRunState(
            plannedStages: [.vad, .autoCaption, .cutAnalysis, .speakerRecognition],
            completedStages: [.vad],
            failures: [
                AutoCaptionMenuRunFailure(
                    stage: .autoCaption,
                    reason: .unavailable,
                    detail: "Model unavailable"
                )
            ],
            activeStage: .cutAnalysis
        )

        #expect(state.isRunning)
        #expect(state.hasResults)
        #expect(abs(state.overallProgress(activeStageProgress: 0.5) - 0.625) < 0.0001)
    }

    @Test func eachFeatureHasAHeaderGateAndEachTabHasItsOwnProgressBar() throws {
        let menu = try sourceFile(Self.menuPath)
        let panel = try EditorSourceContractReader.sharedEditorBottomMenuSources()
        let segmented = try sourceFile("Taption/UI/Common/SharedEditorPopupViews.swift")

        #expect(panel.contains("toggle.auto_caption_menu.auto_caption"))
        #expect(panel.contains("toggle.stt_popup.use_lora"))
        #expect(panel.contains("toggle.stt_popup.use_dl"))
        #expect(menu.contains("toggle.auto_caption_menu.vad"))
        #expect(menu.contains("toggle.auto_caption_menu.cut_analysis"))
        #expect(menu.contains("toggle.auto_caption_menu.speaker_recognition"))
        #expect(countOccurrences(of: ".disabled(!", in: menu) >= 3)
        #expect(panel.contains(".disabled(!isFeatureEnabled)"))
        #expect(menu.contains("progress: { tabProgress(for: $0) }"))
        #expect(menu.contains("progressTint: .blue"))
        #expect(segmented.contains("if let fraction = progress(item)"))
        #expect(segmented.contains(".frame(height: 3)"))
    }

    @Test func vadNoLongerOwnsAutomaticCutBoundarySettingsOrRuntime() throws {
        let menu = Self.strippingComments(try sourceFile(Self.menuPath))
        let runtime = Self.strippingComments(
            try sourceFile("Taption/UI/Release/ContentViewModel+ManualMediaAnalysis.swift")
        )

        #expect(!menu.contains("autoCutBoundary"))
        #expect(!menu.contains("Auto Cut Boundary"))
        #expect(!runtime.contains("startManualVADCutBoundaryDetectionIfPossible"))
        #expect(!runtime.contains("manual_vad_provisional_detection"))
    }

    @Test func autoCaptionRemovesAvailableModelTextAndSpeakerUsesTheSameModelRows() throws {
        let panel = try EditorSourceContractReader.sharedEditorBottomMenuSources()
        let menu = try sourceFile(Self.menuPath)

        #expect(panel.contains("descriptor.id == .appleSpeechTranscriber"))
        #expect(panel.contains("currentStatus == .available"))
        #expect(panel.contains("return nil"))
        #expect(!panel.contains("statusPanel"))
        #expect(menu.contains("STTManagedModelRow("))
    }

    @Test func projectOpenRestoresAutoCaptionProjectSettings() throws {
        let projectApply = try sourceFile(
            "Taption/UI/Release/ContentViewModel+FCPXMLProjectApply.swift"
        )
        let mediaOpen = try sourceFile(
            "Taption/UI/Release/ContentViewModel+LoadedMediaSession.swift"
        )

        #expect(projectApply.contains("projectUserSettings?.editorInterfaceSettings.normalized"))
        #expect(projectApply.contains("editorInterfaceSettings = resolvedEditorInterfaceSettings"))
        #expect(mediaOpen.contains("editorInterfaceUserSettingsStore.load(defaultSettings: .factoryDefault)"))
        #expect(mediaOpen.contains("applyingAutoCaptionFeatureGates(from: savedDefaults)"))
        let canvas = try sourceFile(Self.canvasPopupsPath)
        #expect(canvas.contains("editorInterfaceSettings.autoCaptionUsesLoRA"))
        #expect(canvas.contains("updatingAutoCaptionUsesLoRA(enabled)"))
        #expect(canvas.contains("editorInterfaceSettings.autoCaptionUsesDL"))
        #expect(canvas.contains("updatingAutoCaptionUsesDL(enabled)"))
    }

    @Test func combinedRunCannotCrossAProjectOrEditorSessionBoundary() throws {
        let run = try sourceFile(
            "Taption/UI/Release/ContentViewModel+AutoCaptionMenuRun.swift"
        )
        #expect(run.contains("stopCombinedAutoCaptionMenuRun(reason: reason)"))
        #expect(run.contains("self.combinedAutoCaptionMenuRunGenerationID == generationID else { return }"))

        let projectOpen = try sourceFile(
            "Taption/UI/Release/ContentViewModel+FCPXMLProjectApply.swift"
        )
        let applyStart = try sourceSlice(
            projectOpen,
            from: "func applyOpenedFCPXMLProject(",
            to: "let applyStartedUptime"
        )
        #expect(applyStart.contains(
            "clearCombinedAutoCaptionMenuRunSummary(reason: \"project_open\")"
        ))

        let mediaOpen = try sourceFile(
            "Taption/UI/Release/ContentViewModel+LoadedMediaSession.swift"
        )
        #expect(mediaOpen.contains(
            "clearCombinedAutoCaptionMenuRunSummary(reason: \"media_open\")"
        ))

        let playback = try sourceFile("Taption/UI/Release/ContentViewModel+Playback.swift")
        #expect(playback.contains(
            "clearCombinedAutoCaptionMenuRunSummary(reason: \"exit_editor_session\")"
        ))
        #expect(countOccurrences(
            of: "clearCombinedAutoCaptionMenuRunSummary(reason: source)",
            in: playback
        ) == 2)

        let analysis = try sourceFile(
            "Taption/UI/Release/ContentViewModel+ManualMediaAnalysis.swift"
        )
        #expect(analysis.contains(
            "clearCombinedAutoCaptionMenuRunSummary(reason: \"continued_processing_expired\")"
        ))
    }

    // MARK: - 4. Individual per-tab starts

    @Test func everyTabKeepsItsOwnStart() throws {
        let menu = try sourceFile(Self.menuPath)
        #expect(menu.contains("button.waveform_vad_run.start"))
        #expect(menu.contains("button.waveform_vad_run.clip_analysis"))
        #expect(menu.contains("button.video_analysis.speaker_recognition"))

        let panel = try EditorSourceContractReader.sharedEditorBottomMenuSources()
        #expect(panel.contains("button.stt_popup.start"))
        #expect(panel.contains("AppUIStrings.autoCaptionStartButtonTitle"))

        // Each individual start still calls exactly its own model entry point.
        let canvas = try sourceFile(Self.canvasPopupsPath)
        #expect(canvas.contains("onStartWhisperRecognition(authorization)"))
        #expect(canvas.contains("onStartWaveformVADDetection()"))
        #expect(canvas.contains("onStartVideoClipAnalysis()"))
        #expect(canvas.contains("onStartSpeakerDiarization()"))
        #expect(canvas.contains("onStartCombinedAutoCaptionRun(authorization)"))
        #expect(canvas.contains("onStopRun: onStopCombinedAutoCaptionRun"))
    }

    @Test func backgroundStartsDismissTheModalBeforeForegroundEditingContinues() throws {
        let canvas = try sourceFile(Self.canvasPopupsPath)
        let content = try sourceFile("Taption/ContentView.swift")
        let combined = try sourceSlice(
            canvas,
            from: "onStartCombinedRun: { settings, authorization in",
            to: "onStopRun: onStopCombinedAutoCaptionRun"
        )
        let translation = try sourceSlice(
            canvas,
            from: "onStartTranslation: {",
            to: "onCancelTranslation: onCancelSubtitleTranslation"
        )

        #expect(combined.contains("onStartCombinedAutoCaptionRun(authorization)"))
        #expect(combined.contains("dismissAutoCaptionMenu()"))
        #expect(translation.contains("onStartSubtitleTranslation()"))
        #expect(translation.contains("dismissAutoCaptionMenu()"))
        let sourceRevisionObserver = try sourceSlice(
            content,
            from: ".onChange(of: model.subtitleSourceRevision)",
            to: ".onChange(of: model.nleRuntimeMediaRevision)"
        )
        #expect(!sourceRevisionObserver.contains(
            "subtitleTranslationCoordinator.cancel(reason: .staleSource)"
        ))
    }

    @Test func progressiveAutoCaptionRebasesAfterForegroundSubtitleRevisionChanges() throws {
        let source = try sourceFile(
            "Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift"
        )
        #expect(source.contains("let sourceRevisionAtPrepare = subtitleSourceRevision"))
        #expect(source.contains("sourceRevisionAtPrepare != subtitleSourceRevision"))
        #expect(source.contains("whisper_progressive_snapshot_prepare_retried"))
        #expect(source.contains("\"status\": .string(\"rebasing\")"))
    }

    // MARK: - 5. Settings relocation

    @Test func vadAndSpeakerSettingsLeftSettingsForTheirTabs() throws {
        let settingsCategories = try sourceFile(
            "Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+Release.swift"
        )
        let speechCategory = try sourceSlice(
            settingsCategories,
            from: "var speechCategoryContent: some View {",
            to: "var systemCategoryContent: some View {"
        )
        #expect(!speechCategory.contains("vadSettingsSection"))
        #expect(!speechCategory.contains("speakerRecognitionToggle"))
        #expect(!speechCategory.contains("speakerLearningToggle"))

        // The controls moved with their identifiers intact, so a persisted
        // value keeps the same meaning and automation still finds it.
        let menu = try sourceFile(Self.menuPath)
        #expect(menu.contains("toggle.auto_caption_menu.speaker_recognition"))
        #expect(menu.contains("speakerLimitSettingRow"))
        #expect(menu.contains("value.speaker_recognition.limit"))
        #expect(menu.contains("onSetSpeakerRecognitionMaximumSpeakerCount"))
        #expect(menu.contains("toggle.settings.speaker_learning_enabled"))
        #expect(!menu.contains("button.settings.speaker_learning.reset"))
        #expect(menu.contains("AppUIStrings.speakerRecognitionSectionTitle"))
        #expect(menu.contains("AppUIStrings.settingsSpeakerLearningTitle"))
        // VAD sensitivity stays in the VAD card; WebRTC noise reduction has one
        // owner in the lower Noise Filter card.
        #expect(menu.contains("button.waveform_vad_run.preset.increase"))
        #expect(!menu.contains("toggle.waveform_vad_run.noise_suppression"))
        #expect(menu.contains("audioEnhancementTab"))

        // The persisted stores and keys are untouched by the relocation.
        #expect(EditorInterfaceSettings().speakerRecognitionEnabled
            == EditorInterfaceSettings.defaultSpeakerRecognitionEnabled)
        #expect(EditorInterfaceSettings().waveformVADPresetLevel
            == EditorInterfaceSettings.defaultWaveformVADPresetLevel)
    }

    @Test func analysisSettingCardsAreBorderlessWhileInnerControlsKeepTheirBorders() throws {
        let menu = try sourceFile(Self.menuPath)
        let preset = try sourceSlice(
            menu,
            from: "private var presetRow: some View {",
            to: "private var vadFooter: some View {"
        )
        let precision = try sourceSlice(
            menu,
            from: "private var precisionRow: some View {",
            to: "private func cutAnalysisProgressText("
        )
        let speakerLimit = try sourceSlice(
            menu,
            from: "private var speakerLimitSettingRow: some View {",
            to: "private var speakerEngineSection: some View {"
        )
        let speakerLearning = try sourceSlice(
            menu,
            from: "private var speakerLearningSettingRow: some View {",
            to: "// MARK: - Shared controls"
        )
        let toggle = try sourceSlice(
            menu,
            from: "private func settingToggleRow(",
            to: "private func stepButton("
        )
        let stepButton = try sourceSlice(
            menu,
            from: "private func stepButton(",
            to: "private func footerButton("
        )
        let detailLog = try sourceSlice(
            menu,
            from: "private var detailedRunLog: some View {",
            to: "private func detailedStageStatusText("
        )

        // Informational cards and value badges stay borderless.
        #expect(!preset.contains(".stroke("))
        #expect(!precision.contains(".stroke("))
        #expect(!speakerLimit.contains(".stroke("))
        #expect(!speakerLearning.contains(".stroke("))
        #expect(!toggle.contains(".stroke("))
        for row in [preset, precision, speakerLimit, speakerLearning, toggle] {
            #expect(row.contains("editorInterfaceSettings.palette.panelBackgroundAlt"))
            #expect(row.contains("TaptionDesignMetrics.cardCornerRadius"))
        }

        // Shared +/- controls retain their meaningful button boundary. The
        // detailed run log is informational and therefore remains borderless.
        #expect(stepButton.contains(".stroke("))
        #expect(!detailLog.contains(".stroke("))
        #expect(preset.contains("button.waveform_vad_run.preset.decrease"))
        #expect(precision.contains("button.clip_analysis.precision.increase"))
        #expect(speakerLimit.contains("button.speaker_recognition.limit.increase"))
        #expect(speakerLearning.contains("toggle.settings.speaker_learning_enabled"))
    }

    // MARK: - 6. One entry point

    @Test func onlyOneBottomMenuEntryOpensTheMergedMenu() throws {
        #expect(!BottomMenuItemID.allCases.map(\.rawValue).contains("vad"))
        #expect(!PhoneTabBarActionID.allCases.map(\.rawValue).contains("video_analysis"))

        let mainMenu = try sourceFile("Taption/UI/Release/EditorCanvasView+MainMenuWidgets.swift")
        #expect(!mainMenu.contains("onVADMenu"))
        #expect(mainMenu.contains("autoCaptionMenuInitialTab = .autoCaption"))

        let canvas = try sourceFile(Self.canvasPopupsPath)
        // Exactly one presentation of the merged menu.
        #expect(countOccurrences(of: "WaveformVADRunPopupView(", in: canvas) == 1)
        #expect(!canvas.contains("isWaveformVADPopupPresented"))
    }

    // MARK: - Owner build-36 addition: no "Subtitle Timing" heading

    @Test func subtitleTimingHeadingIsDeletedFromTheAutoCaptionTab() throws {
        // Code only: a comment that names the deleted label must not satisfy —
        // or falsify — an assertion about what the panel renders.
        let panel = try EditorSourceContractReader.sharedEditorBottomMenuSources()
            .split(separator: "\n", omittingEmptySubsequences: false)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
        #expect(!panel.contains("sttSubtitleTimingSectionTitle"))
        #expect(!panel.contains("Subtitle Timing"))
        // The switch it used to head is still there, unchanged.
        #expect(panel.contains("toggle.stt_popup.align_cuts_and_gaps"))
        // The row directly follows the STT2 controls, and the removed model
        // heading/status window leave no empty container behind.
        let content = try sourceSlice(
            panel,
            from: "private var popupContent: some View {",
            to: "private var header: some View {"
        )
        let stt2Index = try #require(content.range(of: "stt2Controls")?.lowerBound)
        let timingIndex = try #require(content.range(of: "subtitleTimingControls")?.lowerBound)
        #expect(stt2Index < timingIndex)
        #expect(!content.contains("statusPanel"))
        #expect(!content.contains("Recognition Model"))
        #expect(!content.contains("sectionTitle("))
    }

    @Test func autoCaptionUserSettingsDoNotReportSuccessAfterPrimaryStoreFailure() throws {
        let blockedBaseURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        let suite = "SET014A468.failed-save.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        try Data("not a directory".utf8).write(to: blockedBaseURL)
        defer {
            try? FileManager.default.removeItem(at: blockedBaseURL)
            defaults.removePersistentDomain(forName: suite)
        }
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            editorInterfaceSettingsStore: EditorInterfaceSettingsStore(defaults: defaults),
            editorInterfaceUserSettingsStore: EditorInterfaceUserSettingsStore(
                baseDirectoryURL: blockedBaseURL
            ),
            autoCaptionPreferenceDefaults: defaults,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.updateWhisperRecognitionMenuState(
            modelSelectionOrder: [.smallMultilingual, .largeV3TurboSTT2],
            usesFullSTT2Comparison: true,
            phase: .idle,
            progressFraction: 0,
            detailText: ""
        )

        let saved = model.saveAutoCaptionMenuUserSettings(
            model.editorInterfaceSettings,
            precisionStep: 4,
            subtitleAutoSnapEnabled: true
        )

        #expect(saved == false)
        #expect(recorder.events.contains { event, fields in
            event == "auto_caption_menu_user_default_saved"
                && fields["status"] == .string("error")
                && fields["reason"] == .string("editor_settings_save_failed")
        })
        #expect(!recorder.events.contains { event, fields in
            event == "auto_caption_menu_user_default_saved"
                && fields["status"] == .string("ok")
        })
        #expect(AutoCaptionSettingsStore.loadRecognitionSelectionDefaults(
            defaults: defaults
        ) == nil)
    }

    @Test func autoCaptionSaveRestoresDefaultsAndReportsChangedAndUnchangedSettings() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let suite = "SET014A468.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let keys = UserDefaults.standard.dictionaryRepresentation().filter {
            $0.key.hasPrefix("taption.clipAnalysis.") || $0.key.hasPrefix("taption.autoCaption.")
        }
        defer {
            try? FileManager.default.removeItem(at: directory)
            defaults.removePersistentDomain(forName: suite)
            for key in UserDefaults.standard.dictionaryRepresentation().keys
            where key.hasPrefix("taption.clipAnalysis.") || key.hasPrefix("taption.autoCaption.") {
                UserDefaults.standard.removeObject(forKey: key)
            }
            keys.forEach { UserDefaults.standard.set($0.value, forKey: $0.key) }
        }
        let userStore = EditorInterfaceUserSettingsStore(baseDirectoryURL: directory)
        var old = EditorInterfaceSettings.factoryDefault
        old.waveformVADEnabled = false
        old.waveformVADPresetLevel = 3
        old.clipAnalysisEnabled = false
        try userStore.save(old)
        let recorder = AutomationEventRecorder()
        let settingsStore = EditorInterfaceSettingsStore(defaults: defaults)
        let model = ContentViewModel(previewMode: false, editorInterfaceSettingsStore: settingsStore,
            editorInterfaceUserSettingsStore: userStore,
            autoCaptionPreferenceDefaults: defaults,
            automationLogger: { recorder.append($0, fields: $1) })
        #expect(model.whisperRecognitionMenuState.modelSelectionOrder
            == SpeechRecognitionInstalledModelResolution.launchDefaultOrder(
                installedModelIDs: [],
                appleSpeechEnabled: AppleSpeechTranscriberModelAvailability.isEnabledOnCurrentDevice
            ))
        #expect(!model.whisperRecognitionMenuState.usesFullSTT2Comparison)
        var selected = old
        selected.waveformVADEnabled = true
        selected.waveformVADPresetLevel = 6
        selected.clipAnalysisEnabled = true
        selected.autoCaptionEnabled = false
        model.silenceCutSplitEnabled = true
        model.silenceCutAutoDeleteEnabled = false
        model.silenceCutMinimumSeconds = 0.4
        model.silenceCutSpeechGuardSeconds = 0.2
        model.subtitleTranslationState.isEnabled = true
        model.subtitleTranslationState.outputStyle = .translationAndOriginal
        model.subtitleTranslationState.targetLanguageTags = ["ja"]
        model.updateWhisperRecognitionMenuState(
            modelSelectionOrder: [.smallMultilingual, .largeV3TurboSTT2],
            usesFullSTT2Comparison: true,
            phase: .idle,
            progressFraction: 0,
            detailText: ""
        )
        let before = AutoCaptionMenuSettingsSnapshot(entries: [
            .init("vad", AppUIStrings.vadSectionTitle, false),
            .init("preset", AppUIStrings.settingsWaveformVADPresetTitle, "3")
        ])
        let after = AutoCaptionMenuSettingsSnapshot(entries: [
            .init("vad", AppUIStrings.vadSectionTitle, true),
            .init("preset", AppUIStrings.settingsWaveformVADPresetTitle, "6")
        ])
        let report = after.report(since: before, localization: .english)
        #expect(report.changes.count == 2)
        #expect(model.saveAutoCaptionMenuUserSettings(selected, precisionStep: 6,
            subtitleAutoSnapEnabled: false, report: report))
        let relaunched = ContentViewModel(previewMode: false, editorInterfaceSettingsStore: settingsStore,
            editorInterfaceUserSettingsStore: userStore,
            autoCaptionPreferenceDefaults: defaults)
        #expect(relaunched.whisperRecognitionMenuState.modelSelectionOrder
            == [.smallMultilingual, .largeV3TurboSTT2])
        #expect(relaunched.whisperRecognitionMenuState.usesFullSTT2Comparison)
        #expect(relaunched.editorInterfaceSettings.waveformVADEnabled)
        #expect(relaunched.editorInterfaceSettings.waveformVADPresetLevel == 6)
        #expect(relaunched.editorInterfaceSettings.clipAnalysisEnabled)
        #expect(!relaunched.editorInterfaceSettings.autoCaptionEnabled)
        #expect(relaunched.clipAnalysisPrecisionStep == 6)
        #expect(!relaunched.subtitleAutoSnapToCutEnabled)
        #expect(relaunched.silenceCutSplitEnabled)
        #expect(relaunched.silenceCutMinimumSeconds == 0.4)
        #expect(relaunched.silenceCutSpeechGuardSeconds == 0.2)
        #expect(relaunched.subtitleTranslationState.isEnabled)
        #expect(relaunched.subtitleTranslationState.targetLanguageTags == ["ja"])
        #expect(relaunched.subtitleTranslationState.tracks.isEmpty)
        defer { relaunched.exitEditorSession() }
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Reports/Fixtures/no_audio_fallback_8s.mp4")
        #expect(FileManager.default.fileExists(atPath: fixture.path))
        relaunched.loadVideo(from: fixture)
        for _ in 0..<300 {
            if relaunched.isVideoLoaded && relaunched.videoState.totalFrames > 0 { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(relaunched.isVideoLoaded && relaunched.videoState.totalFrames > 0)
        #expect(relaunched.whisperRecognitionMenuState.modelSelectionOrder
            == [.smallMultilingual, .largeV3TurboSTT2])
        #expect(relaunched.whisperRecognitionMenuState.usesFullSTT2Comparison)
        #expect(!relaunched.editorInterfaceSettings.autoCaptionEnabled)
        #expect(relaunched.editorInterfaceSettings.waveformVADEnabled)
        #expect(relaunched.editorInterfaceSettings.waveformVADPresetLevel == 6)
        #expect(relaunched.editorInterfaceSettings.clipAnalysisEnabled)
        #expect(relaunched.subtitleTranslationState.isEnabled)
        #expect(relaunched.subtitleTranslationState.targetLanguageTags == ["ja"])
        let restoredModels: ContentViewModel.WhisperMenuRestoredModels = {
            var models = ContentViewModel.WhisperMenuRestoredModels()
            models.installedModelIDs = [.smallMultilingual, .largeV3TurboSTT2]
            models.checksumVerifiedModelIDs = models.installedModelIDs
            return models
        }()
        relaunched.hydrateWhisperMenuInstalledModelsFromDiskInBackground(
            reason: "auto_caption_settings_restore_test",
            thenPrewarmWith: [:]
        ) {
            restoredModels
        }
        for _ in 0..<100 {
            if relaunched.whisperMenuLaunchHydrationTask == nil { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(relaunched.whisperMenuLaunchHydrationTask == nil)
        #expect(relaunched.whisperRecognitionMenuState.modelSelectionOrder
            == [.smallMultilingual, .largeV3TurboSTT2])
        #expect(relaunched.whisperRecognitionMenuState.usesFullSTT2Comparison)
        #expect(recorder.events.contains { $0.0 == "auto_caption_menu_setting_changed"
            && $0.1["setting"] == .string("preset") && $0.1["before"] == .string("3")
            && $0.1["after"] == .string("6") })
        let unchanged = after.report(since: after, localization: AppUILocalization(language: .korean))
        #expect(unchanged.changes.isEmpty)
        #expect(unchanged.message == "변경 사항이 없습니다.")
        #expect(model.saveAutoCaptionMenuUserSettings(selected, precisionStep: 6,
            subtitleAutoSnapEnabled: false, report: unchanged))
        #expect(model.statusMessage == "변경 사항이 없습니다.")
        #expect(recorder.events.last?.1["changed_count"] == .int(0))
        relaunched.selectWhisperRecognitionModel(.largeV3TurboSTT2)
        #expect(relaunched.whisperRecognitionMenuState.stt2ModelID == nil)
        #expect(!relaunched.whisperRecognitionMenuState.usesFullSTT2Comparison)
        #expect(relaunched.saveAutoCaptionMenuUserSettings(selected, precisionStep: 6,
            subtitleAutoSnapEnabled: false))
        let singleModelRelaunch = ContentViewModel(
            previewMode: false,
            editorInterfaceSettingsStore: settingsStore,
            editorInterfaceUserSettingsStore: userStore,
            autoCaptionPreferenceDefaults: defaults
        )
        #expect(singleModelRelaunch.whisperRecognitionMenuState.modelSelectionOrder
            == [.smallMultilingual])
        #expect(!singleModelRelaunch.whisperRecognitionMenuState.usesFullSTT2Comparison)
        defer { singleModelRelaunch.exitEditorSession() }
    }

    @Test func autoCaptionTranslationDefaultsExcludeProjectResultIdentityAndReset() throws {
        let suite = "SET014A468.translation.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var state = SubtitleTranslationProjectState.initial
        state.isEnabled = true
        state.outputStyle = .translationAndOriginal
        state.targetLanguageTags = ["ja", "en"]
        state.activeTrackID = UUID()
        AutoCaptionSettingsStore.saveTranslationDefaults(state, defaults: defaults)
        let loaded = AutoCaptionSettingsStore.loadTranslationDefaults(defaults: defaults)
        #expect(loaded.isEnabled)
        #expect(loaded.targetLanguageTags == ["ja"])
        #expect(loaded.activeTrackID == nil)
        #expect(loaded.sourceLanguage == nil)
        #expect(loaded.tracks.isEmpty)
        AutoCaptionSettingsStore.resetTranslationDefaults(defaults: defaults)
        #expect(AutoCaptionSettingsStore.loadTranslationDefaults(defaults: defaults) == .initial)
    }

    @Test func autoCaptionTranslationProviderRestoresOnlyAfterExplicitSave() throws {
        let suite = "SET014A468.provider.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let provider = AITranslationProviderCoordinator(preferences: defaults)
        provider.selectProvider(.chatGPTManual)
        #expect(AITranslationProviderCoordinator(preferences: defaults).presentation.selectedProvider == .apple)
        provider.saveSelection()
        let restored = AITranslationProviderCoordinator(preferences: defaults)
        #expect(restored.presentation.selectedProvider == .chatGPTManual)
        #expect(restored.presentation.externalExchange.requestID == nil)
        #expect(restored.presentation.externalExchange.phase == .idle)
        AutoCaptionSettingsStore.resetTranslationDefaults(defaults: defaults)
        #expect(AITranslationProviderCoordinator(preferences: defaults).presentation.selectedProvider == .apple)
    }

    @Test func modelDownloadCannotStartDuringAutomaticCacheReclaimLease() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.isWhisperDownloadCacheReclaimInProgress = true

        model.downloadWhisperRecognitionModel(.smallMultilingual)

        #expect(model.whisperModelDownloadTask == nil)
        #expect(recorder.events.contains { event, fields in
            event == "whisper_menu_action_ignored"
                && fields["reason"] == .string("download_cache_cleanup")
        })
    }

    @Test func automaticRecognitionDownloadWaitsForAutomaticCacheReclaimLease() async throws {
        let fileManager = FileManager.default
        let releaseGate = fileManager.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        defer { try? fileManager.removeItem(at: releaseGate) }
        let model = ContentViewModel(previewMode: false)
        model.isWhisperDownloadCacheReclaimInProgress = true
        model.automaticCacheCleanupTask = Task {
            while !fileManager.fileExists(atPath: releaseGate.path) {
                await Task.yield()
            }
        }
        let completion = DownloadWaitCompletionProbe()
        let downloadGateTask = Task {
            try await model.waitForWhisperDownloadCacheReclaimBeforeDownload()
            await completion.markCompleted()
        }

        for _ in 0..<20 { await Task.yield() }
        #expect(await completion.completed == false)
        try Data().write(to: releaseGate)
        try await downloadGateTask.value
        #expect(await completion.completed)

        let source = try sourceFile(
            "Taption/UI/Release/ContentViewModel+WhisperMenuRecognition.swift"
        )
        let download = try sourceSlice(
            source,
            from: "private func downloadWhisperMenuModel(",
            to: "private func markWhisperMenuModelInstalled("
        )
        #expect(download.contains("try await waitForWhisperDownloadCacheReclaimBeforeDownload()"))
    }

    // MARK: - Helpers

    /// Drops whole-line `//` comments so a comment that names a removed call
    /// cannot satisfy — or falsify — an assertion about what the code does.
    static func strippingComments(_ source: String) -> String {
        source
            .split(separator: "\n", omittingEmptySubsequences: false)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    private func countOccurrences(of needle: String, in haystack: String) -> Int {
        guard !needle.isEmpty else { return 0 }
        var count = 0
        var searchRange = haystack.startIndex..<haystack.endIndex
        while let found = haystack.range(of: needle, range: searchRange) {
            count += 1
            searchRange = found.upperBound..<haystack.endIndex
        }
        return count
    }

    private func sourceFile(_ relativePath: String) throws -> String {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let iosRoot = testFileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }

    private func sourceSlice(
        _ source: String,
        from startToken: String,
        to endToken: String
    ) throws -> String {
        let start = try #require(source.range(of: startToken)?.lowerBound)
        let end = try #require(source[start...].range(of: endToken)?.lowerBound)
        return String(source[start..<end])
    }
}

struct AutoCaptionMenuRunTimingPolicyTests {
    @Test func parallelCaptionAndCutUseCriticalPathAndNeverExpireToZero() {
        let generation = UUID()
        var state = AutoCaptionMenuRunTimingState.started(
            generationID: generation, plannedStages: [.autoCaption, .cutAnalysis], uptime: 0
        )
        AutoCaptionMenuRunTimingPolicy.recordStageStart(
            in: &state, generationID: generation, stage: .autoCaption, uptime: 0
        )
        for (time, progress) in [(0.0, 0.1), (2.0, 0.3)] {
            AutoCaptionMenuRunTimingPolicy.recordProgress(
                in: &state, generationID: generation, stage: .autoCaption,
                progress: progress, cutAnalysisRemainingUpperSeconds: 20,
                concurrentCutAnalysisStarted: true, uptime: time
            )
        }
        #expect(state.estimatedRemainingSeconds == 20) // max(STT 7, cut 20), not 27
        #expect(state.projectedRemainingSeconds(at: 23) == nil)
        AutoCaptionMenuRunTimingPolicy.recordRunTerminal(
            in: &state, generationID: generation, uptime: 24
        )
        #expect(state.projectedRemainingSeconds(at: 25) == 0)
    }

    @Test func estimateWaitsForStableFiniteProgressAndRejectsStaleGenerations() {
        let generationID = UUID()
        let staleGenerationID = UUID()
        var state = AutoCaptionMenuRunTimingState.started(
            generationID: generationID,
            plannedStages: [.vad, .autoCaption],
            uptime: 100
        )
        AutoCaptionMenuRunTimingPolicy.recordStageStart(
            in: &state,
            generationID: generationID,
            stage: .vad,
            uptime: 100
        )

        AutoCaptionMenuRunTimingPolicy.recordProgress(
            in: &state,
            generationID: generationID,
            stage: .vad,
            progress: 0,
            cutAnalysisRemainingUpperSeconds: nil,
            uptime: 100
        )
        AutoCaptionMenuRunTimingPolicy.recordProgress(
            in: &state,
            generationID: generationID,
            stage: .vad,
            progress: .nan,
            cutAnalysisRemainingUpperSeconds: nil,
            uptime: 101
        )
        AutoCaptionMenuRunTimingPolicy.recordProgress(
            in: &state,
            generationID: generationID,
            stage: .vad,
            progress: 0.01,
            cutAnalysisRemainingUpperSeconds: nil,
            uptime: 103
        )
        #expect(state.estimatedRemainingSeconds == nil)

        AutoCaptionMenuRunTimingPolicy.recordProgress(
            in: &state,
            generationID: generationID,
            stage: .vad,
            progress: 0.25,
            cutAnalysisRemainingUpperSeconds: nil,
            uptime: 104
        )
        let stableEstimate = state.estimatedRemainingSeconds
        #expect(stableEstimate == nil) // Future STT has no measured rate yet.
        AutoCaptionMenuRunTimingPolicy.recordProgress(
            in: &state,
            generationID: staleGenerationID,
            stage: .vad,
            progress: 0.9,
            cutAnalysisRemainingUpperSeconds: nil,
            uptime: 105
        )
        #expect(state.estimatedRemainingSeconds == stableEstimate)
        #expect(state.progressSamples.last?.progress == 0.25)
    }

    @Test func stageTransitionRetainsTerminalSamplesAndClearsTheOldEstimate() {
        let generationID = UUID()
        var state = AutoCaptionMenuRunTimingState.started(
            generationID: generationID,
            plannedStages: [.vad, .autoCaption],
            uptime: 10
        )
        AutoCaptionMenuRunTimingPolicy.recordStageStart(
            in: &state,
            generationID: generationID,
            stage: .vad,
            uptime: 10
        )
        AutoCaptionMenuRunTimingPolicy.recordProgress(
            in: &state,
            generationID: generationID,
            stage: .vad,
            progress: 0.1,
            cutAnalysisRemainingUpperSeconds: nil,
            uptime: 10
        )
        AutoCaptionMenuRunTimingPolicy.recordProgress(
            in: &state,
            generationID: generationID,
            stage: .vad,
            progress: 0.4,
            cutAnalysisRemainingUpperSeconds: nil,
            uptime: 13
        )
        #expect(state.estimatedRemainingSeconds == nil)

        AutoCaptionMenuRunTimingPolicy.recordStageTerminal(
            in: &state,
            generationID: generationID,
            stage: .vad,
            uptime: 14
        )
        AutoCaptionMenuRunTimingPolicy.recordStageStart(
            in: &state,
            generationID: generationID,
            stage: .autoCaption,
            uptime: 14
        )

        #expect(state.stageTimings.count == 2)
        #expect(state.stageTimings.first?.terminalAt == 14)
        #expect(state.activeStage == .autoCaption)
        #expect(state.estimatedRemainingSeconds == nil)
        #expect(state.progressSamples.map(\.stage) == [.vad, .vad])
    }

    @Test func unknownFutureStageDoesNotBorrowTheCutDuration() {
        let generationID = UUID()
        var state = AutoCaptionMenuRunTimingState.started(
            generationID: generationID,
            plannedStages: [.cutAnalysis, .speakerRecognition],
            uptime: 0
        )
        AutoCaptionMenuRunTimingPolicy.recordStageStart(
            in: &state,
            generationID: generationID,
            stage: .cutAnalysis,
            uptime: 0
        )
        AutoCaptionMenuRunTimingPolicy.recordProgress(
            in: &state,
            generationID: generationID,
            stage: .cutAnalysis,
            progress: 0,
            cutAnalysisRemainingUpperSeconds: 20,
            uptime: 5
        )

        #expect(state.estimatedRemainingSeconds == nil)
        #expect(state.estimateUpdatedAt == nil)
    }

    @Test func laterRateSamplesAreSmoothedAndProjectedBetweenTicks() throws {
        let generationID = UUID()
        var state = AutoCaptionMenuRunTimingState.started(
            generationID: generationID,
            plannedStages: [.vad],
            uptime: 0
        )
        AutoCaptionMenuRunTimingPolicy.recordStageStart(
            in: &state,
            generationID: generationID,
            stage: .vad,
            uptime: 0
        )
        AutoCaptionMenuRunTimingPolicy.recordProgress(
            in: &state,
            generationID: generationID,
            stage: .vad,
            progress: 0.1,
            cutAnalysisRemainingUpperSeconds: nil,
            uptime: 0
        )
        AutoCaptionMenuRunTimingPolicy.recordProgress(
            in: &state,
            generationID: generationID,
            stage: .vad,
            progress: 0.3,
            cutAnalysisRemainingUpperSeconds: nil,
            uptime: 2
        )
        #expect(state.estimatedRemainingSeconds == 7)
        #expect(state.projectedRemainingSeconds(at: 3) == 6)

        AutoCaptionMenuRunTimingPolicy.recordProgress(
            in: &state,
            generationID: generationID,
            stage: .vad,
            progress: 0.7,
            cutAnalysisRemainingUpperSeconds: nil,
            uptime: 4
        )
        let smoothed = try #require(state.estimatedRemainingSeconds)
        #expect(smoothed > 2)
        #expect(smoothed < 5)
    }

    @Test func completionFreezesElapsedAndFormatsBothDurationRanges() {
        let generationID = UUID()
        var state = AutoCaptionMenuRunTimingState.started(
            generationID: generationID,
            plannedStages: [.vad],
            uptime: 100
        )
        AutoCaptionMenuRunTimingPolicy.recordRunTerminal(
            in: &state,
            generationID: generationID,
            uptime: 3_765
        )

        #expect(state.elapsedSeconds(at: 9_999) == 3_665)
        #expect(state.projectedRemainingSeconds(at: 9_999) == 0)
        #expect(AutoCaptionMenuRunTimingPolicy.formattedElapsedTime(59.9) == "00:59")
        #expect(AutoCaptionMenuRunTimingPolicy.formattedRemainingTime(59.1) == "01:00")
        #expect(AutoCaptionMenuRunTimingPolicy.formattedElapsedTime(3_665) == "1:01:05")
        #expect(AutoCaptionMenuRunTimingPolicy.formattedRemainingTime(.infinity) == "00:00")
        #expect(
            AutoCaptionMenuRunTimingPolicy.formattedElapsedTime(.greatestFiniteMagnitude)
                != "00:00"
        )
    }
}

private actor DownloadWaitCompletionProbe {
    private(set) var completed = false

    func markCompleted() {
        completed = true
    }
}
