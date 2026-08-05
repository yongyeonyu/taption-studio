import Foundation

/// The merged 자동 자막 menu's combined run (owner menu merge).
///
/// The menu's bottom 시작 applies the configured settings of all four functions
/// and runs them as ONE pass. No analysis code is introduced here: the run is
/// assembled entirely from the existing per-function execution entry points, in
/// the dependency order the current pipelines already imply.
///
/// 1. `startWhisperRecognition()` (or its Apple Speech twin, chosen by the
///    selected STT1 model) is the head of the run. It already:
///    - starts precise cut analysis concurrently
///      (`startVideoClipAnalysisDetection(prefersMaximumPerformance:)`), so cut
///      boundaries land while recognition decodes, and
///    - runs the VAD preflight
///      (`startWhisperRecognitionWaveformVADPreflightIfNeeded`) so speech
///      regions exist before windows are planned.
/// 2. The finished pass applies the cut-gap alignment switch it started with
///    (`applyAutoCaptionCutGapAlignmentIfArmedAtStart`), which consumes the VAD
///    and cut results.
/// 3. Speaker recognition runs LAST, because `startSpeakerDiarization()` refuses
///    to run without subtitles — the captions the same run just produced.
extension ContentViewModel {
    /// 적용: commit the whole menu's configuration in one action (owner
    /// 2026-08-05 "적용 버튼을 … 누르면 모든 자동자막 설정이 적용되게").
    ///
    /// The caller has already handed the VAD tab's drafted settings to
    /// `applyEditorInterfaceSettings`, which is the only PENDING state the menu
    /// holds — the 자동 자막, 컷 분석 and 화자 인식 controls write their own
    /// stores as they are touched. So this closes the action rather than
    /// duplicating it: the STT lanes are re-resolved against the models that
    /// are actually installed, and one bounded row records the configuration
    /// the whole menu now carries, live-applied settings included.
    func applyAutoCaptionMenuSettings(resetTimelineForFreshVAD: Bool) {
        resolveWhisperRecognitionSelectionForInstalledModels(reason: "settings_applied")
        let menuState = whisperRecognitionMenuState
        let settings = editorInterfaceSettings
        logAutomation(
            "auto_caption_settings_applied",
            fields: [
                "stt1_model_id": .string(menuState.stt1ModelID?.rawValue ?? ""),
                "stt2_model_id": .string(menuState.stt2ModelID?.rawValue ?? ""),
                "stt2_cross_validation": .bool(menuState.usesFullSTT2Comparison),
                "aligns_cuts_and_gaps": .bool(autoCaptionAlignsCutsAndGapsOnStart),
                "vad_enabled": .bool(settings.waveformVADEnabled),
                "vad_preset_level": .int(settings.waveformVADPresetLevel),
                "vad_noise_suppression": .bool(settings.waveformVADNoiseSuppressionEnabled),
                "auto_cut_during_vad": .bool(autoCutBoundaryDuringVADEnabled),
                "cut_precision_step": .int(clipAnalysisPrecisionStep),
                "subtitle_auto_snap": .bool(subtitleAutoSnapToCutEnabled),
                "speaker_recognition": .bool(isSpeakerRecognitionEnabled),
                "speaker_learning": .bool(isSpeakerLearningEnabled),
                "speaker_engine": .string(selectedSpeakerDiarizationEngine.rawValue),
                "timeline_reset_for_fresh_vad": .bool(resetTimelineForFreshVAD),
                "status": .string("applied")
            ]
        )
    }

    /// 시작: one run across 자동 자막 + VAD + 컷 분석 + 화자 인식.
    ///
    /// The caller applies the menu's drafted settings first (the VAD tab's
    /// preset/noise-suppression/fresh-reset choices); the cut, speaker and Auto
    /// Caption settings are already persisted by their own controls, and each
    /// function reads them at its own start exactly as before.
    func startCombinedAutoCaptionMenuRun() {
        let recognitionTaskBeforeStart = whisperUserRecognitionTask
        // Speaker recognition is armed, not started: its own gate still decides
        // whether it may run when the captions exist.
        autoCaptionRunStartsSpeakerRecognition = isSpeakerRecognitionEnabled
        logAutomation(
            "auto_caption_menu_combined_run_started",
            fields: [
                "auto_caption": .bool(true),
                "vad": .bool(editorInterfaceSettings.waveformVADEnabled),
                "cut_analysis": .bool(true),
                "speaker_recognition": .bool(autoCaptionRunStartsSpeakerRecognition),
                "status": .string("started")
            ]
        )
        startWhisperRecognition()
        // Fail-closed arm: only a head pass that THIS call started may carry the
        // flag. Every refusal returns without publishing a new recognition task
        // — a busy menu, no selected STT1, a model gate, missing media, an
        // undecodable source — and each refusal is silent about the arm. The
        // check is one place instead of one per guard, so a guard added later
        // cannot leak either.
        if whisperUserRecognitionTask == nil
            || whisperUserRecognitionTask == recognitionTaskBeforeStart {
            disarmCombinedAutoCaptionMenuRunSpeakerRecognition(
                reason: "head_pass_not_started"
            )
        }
    }

    /// 정지: stops whatever the menu started, from any tab, and leaves every
    /// surface it touched settled for the project that stays open.
    func stopCombinedAutoCaptionMenuRun() {
        disarmCombinedAutoCaptionMenuRunSpeakerRecognition(reason: "menu_stop")
        if whisperUserRecognitionTask != nil {
            stopWhisperRecognition()
        }
        cancelBackgroundCutBoundaryDetection(reason: "auto_caption_menu_stop")
        cancelSpeakerDiarization(reason: "auto_caption_menu_stop")
        let cancelledSpeechRegionWork = stopCombinedAutoCaptionMenuRunSpeechRegionWork()
        logAutomation(
            "auto_caption_menu_combined_run_stopped",
            fields: [
                "speech_region_work_cancelled": .bool(cancelledSpeechRegionWork),
                "speech_region_state": .string(
                    waveformSpeechRegionLoadState.accessibilityValue
                ),
                "waveform_peaks_load_preserved": .bool(waveformLoadTask != nil),
                "status": .string("stopped")
            ]
        )
    }

    /// Stops the VAD lane the run owns and publishes its terminal state before
    /// returning. Reports whether speech-region work was actually cancelled.
    ///
    /// `cancelWaveformLoad(resetState: false)` cannot do this job for a user
    /// 정지, which is why it is not used here:
    ///
    /// - it also cancels the open project's waveform PEAKS load, which this run
    ///   never started, blanking the waveform of a project the user keeps
    ///   editing; and
    /// - it publishes no terminal speech-region state. Only a delivered load
    ///   result turns the lane into `.cancelled`, so a stop that lands while the
    ///   start is still deferred leaves `.loading` on screen with nothing left
    ///   to finish it.
    ///
    /// Retiring the request ID is what makes the state final: a late result from
    /// the cancelled loader no longer matches, so it cannot reopen the lane.
    @discardableResult
    private func stopCombinedAutoCaptionMenuRunSpeechRegionWork() -> Bool {
        let hadSpeechRegionWork = waveformSpeechRegionSession.loadTask != nil
            || waveformSpeechRegionSession.deferredStartTask != nil
            || waveformSpeechRegionCombinedLoadTask != nil
        waveformSpeechRegionSession.cancel(resetRequestID: true)
        resetWaveformSpeechRegionDisplayProgress()
        if case .loading(let requestID, _) = waveformSpeechRegionLoadState {
            waveformSpeechRegionLoadState = .cancelled(requestID: requestID)
        }
        if hadSpeechRegionWork {
            ContinuedAnalysisTaskCoordinator.shared.finish(.vad, success: false)
        }
        return hadSpeechRegionWork
    }

    /// Clears the combined run's speaker arm on a terminal path.
    ///
    /// `ContentViewModel` is the app-root `@StateObject`, so an arm left behind
    /// outlives the project that set it: a later plain Auto Caption run would
    /// consume it and silently start speaker recognition nobody asked for.
    func disarmCombinedAutoCaptionMenuRunSpeakerRecognition(reason: String) {
        guard autoCaptionRunStartsSpeakerRecognition else { return }
        autoCaptionRunStartsSpeakerRecognition = false
        logAutomation(
            "auto_caption_menu_combined_run_speaker_disarmed",
            fields: [
                "reason": .string(reason),
                "status": .string("disarmed")
            ]
        )
    }

    /// Consumed once by a completed recognition pass. Returns whether the
    /// speaker engine actually started.
    @discardableResult
    func startSpeakerRecognitionIfArmedByCombinedRun() -> Bool {
        guard autoCaptionRunStartsSpeakerRecognition else { return false }
        autoCaptionRunStartsSpeakerRecognition = false
        let started = startSpeakerDiarization()
        logAutomation(
            "auto_caption_menu_combined_run_speaker_stage",
            fields: [
                "engine_started": .bool(started),
                "status": .string(started ? "started" : "skipped")
            ]
        )
        return started
    }
}
