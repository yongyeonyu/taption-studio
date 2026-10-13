import Foundation
import Testing
@testable import Taption

@MainActor
@Suite(.serialized)
struct BatchCaptionQueueWorkerConfigurationTests {
    @Test func frozenSilenceTimingReachesWorkerAndChangesQueueFingerprint() throws {
        let base = TaptionProjectUserSettingsAsset.default
        let project = TaptionProjectUserSettingsAsset(
            subtitleStyle: base.subtitleStyle,
            editorInterfaceSettings: base.editorInterfaceSettings,
            videoCanvasDisplaySettings: base.videoCanvasDisplaySettings,
            clipAnalysisPrecisionStep: base.clipAnalysisPrecisionStep,
            autoCutBoundaryDuringVADEnabled: base.autoCutBoundaryDuringVADEnabled,
            subtitleAutoSnapToCutEnabled: base.subtitleAutoSnapToCutEnabled,
            silenceCutSplitEnabled: true,
            silenceCutMinimumSeconds: 1.3,
            silenceCutSpeechGuardSeconds: 0.6
        )
        let frozen = BatchCaptionQueueSettings(
            project: project, audioPipeline: .init(),
            applyAudioFilter: false, translation: .initial
        )
        let previous = BatchCaptionQueueSettings(
            project: base, audioPipeline: .init(),
            applyAudioFilter: false, translation: .initial
        )
        #expect(try frozen.fingerprint() != previous.fingerprint())

        let editor = ContentViewModel(previewMode: true)
        let worker = ContentViewModel(previewMode: true)
        BatchCaptionQueueWorkerConfiguration.apply(
            frozen, to: worker, installedIn: editor,
            preservingTranslation: false, selectTranslationModel: { _ in }
        )
        #expect(worker.silenceCutSplitEnabled)
        #expect(worker.silenceCutMinimumSeconds == 1.3)
        #expect(worker.silenceCutSpeechGuardSeconds == 0.6)
    }

    @Test func correctionNoteAndPreferenceAreFrozenAndFingerprintAffecting() throws {
        let editor = ContentViewModel(previewMode: true)
        let worker = ContentViewModel(previewMode: true)
        let note = WordCorrectionNote(rules: [.init(from: "teh", to: "the")])
        let frozen = BatchCaptionQueueSettings(project: .default, audioPipeline: .init(),
            applyAudioFilter: false, translation: .initial, wordCorrectionNote: note,
            autoApplyWordCorrections: true)
        let changed = BatchCaptionQueueSettings(project: .default, audioPipeline: .init(),
            applyAudioFilter: false, translation: .initial, wordCorrectionNote: note,
            autoApplyWordCorrections: false)
        #expect(try frozen.fingerprint() != changed.fingerprint())
        let decoded = try JSONDecoder().decode(BatchCaptionQueueSettings.self, from: JSONEncoder().encode(frozen))
        #expect(try decoded.fingerprint() == frozen.fingerprint())
        BatchCaptionQueueWorkerConfiguration.apply(frozen, to: worker, installedIn: editor,
            preservingTranslation: false, selectTranslationModel: { _ in })
        #expect(worker.autoApplyWordCorrectionsAfterRecognition)
        #expect(worker.wordCorrectionLearning.frozenNote?.rules.map(\.from) == ["teh"])
        let legacy = BatchCaptionQueueSettings(project: .default, audioPipeline: .init(),
            applyAudioFilter: false, translation: .initial)
        BatchCaptionQueueWorkerConfiguration.apply(legacy, to: worker, installedIn: editor,
            preservingTranslation: false, selectTranslationModel: { _ in })
        #expect(!worker.autoApplyWordCorrectionsAfterRecognition)
        #expect(worker.wordCorrectionLearning.frozenNote?.rules.isEmpty == true)
    }
    @Test func cancellationDoesNotCancelEditorHydration() async throws {
        let editor = ContentViewModel(previewMode: true)
        let shared = Task<Void, Never> {
            do { try await Task.sleep(nanoseconds: 5_000_000_000) } catch { }
        }
        editor.whisperMenuLaunchHydrationTask = shared
        defer { shared.cancel(); editor.whisperMenuLaunchHydrationTask = nil }
        let wait = Task { try await BatchCaptionQueueWorkerConfiguration.awaitInstallationPublication(from: editor) }
        await Task.yield()
        wait.cancel()
        do { try await wait.value; Issue.record("Cancelled queue wait must stop.") }
        catch is CancellationError { }
        #expect(!shared.isCancelled)
    }

    @Test func publishedCatalogAndFrozenSelectionReplaceWorkerDefaultsOnly() async throws {
        let editor = ContentViewModel(previewMode: true)
        let worker = ContentViewModel(previewMode: true)
        let ids: [WhisperRecognitionModelID] = [.largeMultilingual]
        editor.whisperMenuModelURLsByID = [.largeMultilingual: URL(fileURLWithPath: "/verified/large")]
        editor.updateWhisperRecognitionMenuState(modelSelectionOrder: [], installedModelIDs: Set(ids),
            phase: .idle, progressFraction: 0, detailText: "")
        let before = editor.whisperRecognitionMenuState
        let settings = BatchCaptionQueueSettings(project: .default, audioPipeline: .init(),
            applyAudioFilter: false, translation: .initial, recognitionModelIDs: ids)
        BatchCaptionQueueWorkerConfiguration.apply(settings, to: worker, installedIn: editor,
            preservingTranslation: false, selectTranslationModel: { _ in })
        #expect(worker.whisperRecognitionMenuState.installedModelIDs == Set(ids))
        #expect(worker.whisperRecognitionMenuState.modelSelectionOrder == ids)
        #expect(worker.whisperMenuModelURLsByID == editor.whisperMenuModelURLsByID)
        #expect(editor.whisperRecognitionMenuState == before)
        #expect(worker.editorInterfaceSettings == settings.project.editorInterfaceSettings)
    }

    @Test func missingInstallationIsNotInventedFromFrozenSelection() {
        let editor = ContentViewModel(previewMode: true)
        let worker = ContentViewModel(previewMode: true)
        let settings = BatchCaptionQueueSettings(project: .default, audioPipeline: .init(),
            applyAudioFilter: false, translation: .initial, recognitionModelIDs: [.largeMultilingual])
        BatchCaptionQueueWorkerConfiguration.apply(settings, to: worker, installedIn: editor,
            preservingTranslation: false, selectTranslationModel: { _ in })
        #expect(worker.whisperRecognitionMenuState.installedModelIDs.isEmpty)
        #expect(worker.whisperRecognitionMenuState.modelSelectionOrder == [.largeMultilingual])
        #expect(worker.whisperMenuModelURLsByID.isEmpty)
    }
}
