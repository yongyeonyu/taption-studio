import Foundation
import TaptionCoreEngine
import TaptionFileSupportKit

nonisolated struct BatchCaptionQueueSubtitleRegenerationInput: Sendable {
    let jobID: UUID
    let original: BatchCaptionQueueItem
    let project: URL
    let proofs: [String: BatchCaptionQueueFileProof]
    var collectionFolder: BatchCaptionQueueAccessReference? = nil
}

extension BatchCaptionQueueItem {
    /// Unknown legacy counts and edited children also need the choice.
    nonisolated var offersExistingCaptions: Bool {
        canOpen && ((subtitleCount ?? 1) > 0 || hasIndividualProject)
    }
}

extension BatchCaptionQueueJob {
    nonisolated func regeneratingSubtitles(from inputs: [BatchCaptionQueueSubtitleRegenerationInput]) throws -> Self {
        var result = self
        var seen = Set<UUID>()
        for input in inputs {
            guard input.jobID == id, seen.insert(input.original.id).inserted,
                  let index = items.firstIndex(where: { $0.id == input.original.id }),
                  items[index] == input.original, input.original.canOpen, !input.proofs.isEmpty,
                  (input.original.analysisGeneration ?? 0) < Int.max,
                  (input.original.editGeneration ?? 0) < Int.max else { throw BatchCaptionQueueError.invalidSnapshot }
            let relative: String?
            if let inputFolder = input.collectionFolder {
                guard result.collectionFolder == nil || result.collectionFolder == inputFolder else {
                    throw BatchCaptionQueueError.invalidSnapshot
                }
                result.collectionFolder = inputFolder
            }
            if let collectionFolder = result.collectionFolder {
                let path = try BatchCaptionQueueStore.relativeProjectPath(file: input.project,
                    directory: collectionFolder.resolve())
                guard path.hasPrefix("children/\(input.original.id.uuidString)/inputs/"),
                      path.hasSuffix("/project.finalier") else { throw BatchCaptionQueueError.invalidSnapshot }
                relative = path
            } else { relative = nil }
            var item = input.original
            if item.srtDelivered { item.replaceableSRTProof = item.srtProof }
            if item.movieDelivered { item.replaceableMovieProof = item.movieProof }
            BatchCaptionQueueProjectProofs.invalidateStageResults(in: &item)
            item.reanalysisProject = .init(url: input.project)
            item.reanalysisInputRelativePath = relative
            item.reanalysisInputProofs = input.proofs
            item.analysisGeneration = (item.analysisGeneration ?? 0) + 1
            item.editGeneration = (item.editGeneration ?? 0) + 1
            item.artifactRevisionID = UUID()
            item.photosAssetIdentifier = nil
            item.photosDeliveryAttempted = false
            item.phase = .ready
            item.error = nil
            item.failureDetail = nil
            item.automaticRetryCount = nil
            item.automaticRetryFailure = nil
            result.items[index] = item
        }
        return result
    }
}

extension BatchCaptionQueueSettings {
    /// An explicit Generate New choice enables recognition for this run only.
    nonisolated var enablingCaptionGeneration: Self {
        let updated = TaptionProjectUserSettingsAsset(subtitleStyle: project.subtitleStyle,
            editorInterfaceSettings: project.editorInterfaceSettings.updatingAutoCaptionEnabled(true),
            videoCanvasDisplaySettings: project.videoCanvasDisplaySettings,
            clipAnalysisPrecisionStep: project.clipAnalysisPrecisionStep,
            autoCutBoundaryDuringVADEnabled: project.autoCutBoundaryDuringVADEnabled,
            subtitleAutoSnapToCutEnabled: project.subtitleAutoSnapToCutEnabled)
        return .init(project: updated, audioPipeline: audioPipeline, applyAudioFilter: applyAudioFilter,
            translation: translation, recognitionModelIDs: recognitionModelIDs,
            usesFullSTT2Comparison: usesFullSTT2Comparison, translationLocalModelID: translationLocalModelID,
            wordCorrectionNote: wordCorrectionNote, autoApplyWordCorrections: autoApplyWordCorrections)
    }
}
