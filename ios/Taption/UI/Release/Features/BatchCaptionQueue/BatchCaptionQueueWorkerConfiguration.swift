import Foundation

/// Applies one frozen queue configuration to its independent worker.
/// Installation metadata is borrowed only after editor hydration publishes it.
@MainActor
enum BatchCaptionQueueWorkerConfiguration {
    static func awaitInstallationPublication(from editor: ContentViewModel) async throws {
        // Waiting directly on another owner's Task.value ignores our cancellation.
        // Observe publication without cancelling the editor's shared verification.
        while editor.whisperMenuLaunchHydrationTask != nil {
            try Task.checkCancellation()
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        try Task.checkCancellation()
    }

    static func apply(_ settings: BatchCaptionQueueSettings, to model: ContentViewModel,
                      installedIn editorModel: ContentViewModel, preservingTranslation: Bool,
                      selectTranslationModel: (String) -> Void) {
        // Reuse verified installation metadata, never the editor's active tasks
        // or mutable selection. The headless worker has no editor onAppear.
        model.whisperMenuModelURLsByID = editorModel.whisperMenuModelURLsByID
        model.updateWhisperRecognitionMenuState(
            installedModelIDs: editorModel.whisperRecognitionMenuState.installedModelIDs,
            modelInstallInfosByID: editorModel.whisperRecognitionMenuState.modelInstallInfosByID,
            phase: .idle, progressFraction: 0, detailText: ""
        )
        let project = settings.project
        model.wordCorrectionLearning.frozenNote = settings.wordCorrectionNote ?? WordCorrectionNote()
        model.wordCorrectionLearning.frozenAutoApply = settings.autoApplyWordCorrections ?? false
        model.editorInterfaceSettings = project.editorInterfaceSettings
        model.subtitleStyleSettings = project.subtitleStyle
        model.videoCanvasDisplaySettings = project.videoCanvasDisplaySettings
        model.clipAnalysisPrecisionStep = project.clipAnalysisPrecisionStep
        model.autoCutBoundaryDuringVADEnabled = project.autoCutBoundaryDuringVADEnabled
        model.silenceCutSplitEnabled = project.silenceCutSplitEnabled
        model.silenceCutAutoDeleteEnabled = project.silenceCutAutoDeleteEnabled
        model.silenceCutMinimumSeconds = project.silenceCutMinimumSeconds
        model.silenceCutSpeechGuardSeconds = project.silenceCutSpeechGuardSeconds
        model.subtitleAutoSnapToCutEnabled = project.subtitleAutoSnapToCutEnabled
        model.autoCaptionAlignsCutsAndGapsOnStart = project.autoCaptionAlignsCutsAndGapsOnStart
        model.batchCaptionQueueTrackpadRate = project.trackpadDetailSearchRate
        model.batchCaptionQueueSpeakerEngine =
            SpeakerDiarizationEngineID.normalized(project.speakerDiarizationEngineID) ?? .fallback
        model.audioEnhancementSessionOwner.featureCoordinator.setPipeline(settings.audioPipeline)
        model.setAudioEnhancementApplyFilter(settings.applyAudioFilter)
        if !preservingTranslation { model.subtitleTranslationState = settings.translation }
        if let id = settings.translationLocalModelID { selectTranslationModel(id) }
        if settings.recognitionModelIDs != nil || settings.usesFullSTT2Comparison != nil {
            if settings.recognitionModelIDs != nil { model.whisperMenuUserChoseModelExplicitly = true }
            model.updateWhisperRecognitionMenuState(modelSelectionOrder: settings.recognitionModelIDs,
                usesFullSTT2Comparison: settings.usesFullSTT2Comparison,
                phase: .idle, progressFraction: 0, detailText: "")
        }
        let audio = model.audioEnhancementSessionOwner.featureCoordinator.state
        let actualStages = AutoCaptionMenuRunStage.plan(for: model.editorInterfaceSettings,
            translationEnabled: model.subtitleTranslationState.isEnabled)
        let matches = configurationMatches(settings, model: model)
        model.logAutomation("caption_queue_settings_applied", fields: [
            "settings_fingerprint": .string((try? settings.fingerprint()) ?? "unavailable"),
            "configuration_matches": .bool(matches),
            "requested_stage_order": .string(settings.stages.map(\.rawValue).joined(separator: ",")),
            "applied_stage_order": .string(actualStages.map(\.rawValue).joined(separator: ",")),
            "vad_preset_level": .int(model.editorInterfaceSettings.waveformVADPresetLevel),
            "vad_noise_suppression_enabled": .bool(model.editorInterfaceSettings.waveformVADNoiseSuppressionEnabled),
            "cut_analysis_enabled": .bool(model.editorInterfaceSettings.clipAnalysisEnabled),
            "clip_analysis_precision_step": .int(model.clipAnalysisPrecisionStep),
            "silence_cut_split_enabled": .bool(model.silenceCutSplitEnabled),
            "silence_cut_auto_delete_enabled": .bool(model.silenceCutAutoDeleteEnabled),
            "silence_cut_minimum_seconds": .double(model.silenceCutMinimumSeconds),
            "silence_cut_speech_guard_seconds": .double(model.silenceCutSpeechGuardSeconds),
            "apply_audio_filter": .bool(audio.isApplyRequested),
            "recognition_model_ids": .string(model.whisperRecognitionMenuState.modelSelectionOrder.map(\.rawValue).joined(separator: ",")),
            "stt2_full_comparison": .bool(model.whisperRecognitionMenuState.usesFullSTT2Comparison),
            "status": .string(matches ? "applied" : "mismatch")])
    }

    /// Check every worker-owned preference; translated tracks are run results.
    static func configurationMatches(_ settings: BatchCaptionQueueSettings, model: ContentViewModel) -> Bool {
        let project = settings.project
        let audio = model.audioEnhancementSessionOwner.featureCoordinator.state
        var translation = model.subtitleTranslationState
        translation.sourceLanguage = nil
        translation.tracks = []
        translation.activeTrackID = nil
        return model.editorInterfaceSettings == project.editorInterfaceSettings.normalized
            && model.subtitleStyleSettings == project.subtitleStyle
            && model.videoCanvasDisplaySettings == project.videoCanvasDisplaySettings
            && model.clipAnalysisPrecisionStep == project.clipAnalysisPrecisionStep
            && model.autoCutBoundaryDuringVADEnabled == project.autoCutBoundaryDuringVADEnabled
            && model.subtitleAutoSnapToCutEnabled == project.subtitleAutoSnapToCutEnabled
            && model.autoCaptionAlignsCutsAndGapsOnStart == project.autoCaptionAlignsCutsAndGapsOnStart
            && model.batchCaptionQueueTrackpadRate == project.trackpadDetailSearchRate
            && model.batchCaptionQueueSpeakerEngine == (SpeakerDiarizationEngineID.normalized(project.speakerDiarizationEngineID) ?? .fallback)
            && model.silenceCutSplitEnabled == project.silenceCutSplitEnabled
            && model.silenceCutAutoDeleteEnabled == project.silenceCutAutoDeleteEnabled
            && model.silenceCutMinimumSeconds == project.silenceCutMinimumSeconds
            && model.silenceCutSpeechGuardSeconds == project.silenceCutSpeechGuardSeconds
            && audio.pipeline == settings.audioPipeline && audio.isApplyRequested == settings.applyAudioFilter
            && translation == settings.translation
            && model.wordCorrectionLearning.frozenNote == (settings.wordCorrectionNote ?? WordCorrectionNote())
            && model.wordCorrectionLearning.frozenAutoApply == (settings.autoApplyWordCorrections ?? false)
            && (settings.recognitionModelIDs == nil
                || model.whisperRecognitionMenuState.modelSelectionOrder == settings.recognitionModelIDs)
            && (settings.usesFullSTT2Comparison == nil
                || model.whisperRecognitionMenuState.usesFullSTT2Comparison == settings.usesFullSTT2Comparison)
    }

}
