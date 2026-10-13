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
        if let ids = settings.recognitionModelIDs {
            model.whisperMenuUserChoseModelExplicitly = true
            model.updateWhisperRecognitionMenuState(modelSelectionOrder: ids,
                usesFullSTT2Comparison: settings.usesFullSTT2Comparison,
                phase: .idle, progressFraction: 0, detailText: "")
        }
    }

}
