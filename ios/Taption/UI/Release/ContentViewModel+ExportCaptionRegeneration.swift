import Foundation

extension ContentViewModel {
    /// Uses the existing canonical run and final publication before output.
    /// This explicit request enables captioning only for this invocation.
    func regenerateCaptionsForVideoOutput(
        translationRunner: @escaping @MainActor (SubtitleTranslationRunRequest) async -> SubtitleTranslationRunResult,
        translationProgress: @escaping () -> Double?,
        translationCancellation: @escaping () -> Void
    ) async throws {
        guard isVideoLoaded, !isHomeScreen, combinedAutoCaptionMenuRunTask == nil,
              !autoCaptionMenuRunState.isRunning, !isSubtitleVideoExportInProgress else {
            throw BatchCaptionQueueError.stageFailed(BatchCaptionQueueStrings.unavailable)
        }
        let settings = editorInterfaceSettings.updatingAutoCaptionEnabled(true)
        let stages = AutoCaptionMenuRunStage.plan(for: settings,
            translationEnabled: subtitleTranslationState.isEnabled).filter { $0 != .cutAnalysis }
        startCombinedAutoCaptionMenuRun(stagesOverride: stages,
            translationRunner: translationRunner, translationProgress: translationProgress,
            translationCancellation: translationCancellation,
            stopsAfterFailure: true, preservesEditedCuts: true)
        guard let task = combinedAutoCaptionMenuRunTask,
              let generation = combinedAutoCaptionMenuRunGenerationID else {
            throw BatchCaptionQueueError.stageFailed(BatchCaptionQueueStrings.unavailable)
        }
        await withTaskCancellationHandler(operation: { await task.value }, onCancel: { [weak self] in
            Task { @MainActor in
                guard let self, self.combinedAutoCaptionMenuRunGenerationID == generation else { return }
                self.stopCombinedAutoCaptionMenuRun(reason: "caption_output_cancelled")
            }
        })
        try Task.checkCancellation()
        guard autoCaptionMenuRunState.timing.generationID == generation else { throw CancellationError() }
        if let failure = autoCaptionMenuRunState.failures.first {
            throw BatchCaptionQueueStageFailure(stage: failure.stage, reason: failure.reason.rawValue,
                detail: failure.detail ?? BatchCaptionQueueStrings.unavailable)
        }
        guard Set(stages).isSubset(of: Set(autoCaptionMenuRunState.completedStages)),
              !autoCaptionMenuRunState.isRunning else { throw CancellationError() }
    }
}
