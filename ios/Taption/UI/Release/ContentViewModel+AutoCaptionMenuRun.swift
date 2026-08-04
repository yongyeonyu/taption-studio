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
    /// 시작: one run across 자동 자막 + VAD + 컷 분석 + 화자 인식.
    ///
    /// The caller applies the menu's drafted settings first (the VAD tab's
    /// preset/noise-suppression/fresh-reset choices); the cut, speaker and Auto
    /// Caption settings are already persisted by their own controls, and each
    /// function reads them at its own start exactly as before.
    func startCombinedAutoCaptionMenuRun() {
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
    }

    /// 정지: stops whatever the menu started, from any tab. Identical to the
    /// cancellation the continued-processing expiration already performs, so a
    /// user stop and a system stop leave the same state behind.
    func stopCombinedAutoCaptionMenuRun() {
        autoCaptionRunStartsSpeakerRecognition = false
        if whisperUserRecognitionTask != nil {
            stopWhisperRecognition()
        }
        cancelBackgroundCutBoundaryDetection(reason: "auto_caption_menu_stop")
        cancelSpeakerDiarization(reason: "auto_caption_menu_stop")
        cancelWaveformLoad(resetState: false)
        logAutomation(
            "auto_caption_menu_combined_run_stopped",
            fields: ["status": .string("stopped")]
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
