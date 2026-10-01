import Foundation
import Testing
@testable import Taption

@MainActor
@Suite(.serialized)
struct BatchCaptionQueueWorkerConfigurationTests {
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
