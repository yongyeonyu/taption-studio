import Foundation
import Testing
@testable import Taption

/// BUG-006: the combined auto-caption run task turns its weak `self` into a
/// strong one for the whole run, and `ContentViewModel.deinit` does not cancel
/// it, so a model its owner released stays alive until the run ends.
@MainActor
struct ContentViewModelReleasedModelRunTests {
    @Test func releasedModelDoesNotOutliveItsCombinedRun() async {
        var worker: ContentViewModel? = ContentViewModel(previewMode: false, batchCaptionQueueWorker: true)
        weak var observed = worker
        worker?.waveformSpeechRegionLoadState = .empty(requestID: UUID(), detectorLabel: "VAD")
        var insideStage = false
        worker?.startCombinedAutoCaptionMenuRun(
            stagesOverride: [.vad, .autoCaption, .cutAnalysis, .speakerRecognition, .translation], completedStages: [.vad], stopsAfterFailure: true,
            skipsEmptySpeechConsumers: true,
            onStageCompleted: { _ in
                insideStage = true
                try? await Task.sleep(for: .seconds(30))
            })
        for _ in 0..<500 where !insideStage { try? await Task.sleep(for: .milliseconds(10)) }
        #expect(insideStage)
        let run = worker?.combinedAutoCaptionMenuRunTask
        worker = nil
        for _ in 0..<100 where observed != nil { try? await Task.sleep(for: .milliseconds(10)) }
        let outlived = observed != nil
        run?.cancel()
        await run?.value
        // Known leak (BUG-006, proven on the simulator): flips to a failure the
        // moment the run stops retaining the model, so remove the wrapper then.
        withKnownIssue { #expect(!outlived) }
    }
}

@MainActor
struct BatchCaptionQueueAdapterReleaseTests {
    @Test func releasingTheAdapterEndsTheWorkerRunAndFreesTheModel() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("AdapterRelease-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let editor = ContentViewModel(previewMode: false)
        let queue = BatchCaptionQueueCoordinator(store: BatchCaptionQueueStore(rootURL: root.appendingPathComponent("queue")),
            usesContinuationLease: false)
        var adapter: BatchCaptionQueueProcessingAdapter? = BatchCaptionQueueProcessingAdapter(model: editor, queue: queue,
            translationRunner: { _ in .init(generationID: UUID(), sourceRevision: 0, tracks: [], failures: [:]) },
            translationProgress: { nil }, translationCancellation: {}, selectTranslationModel: { _ in })
        weak var worker = adapter?.workerModelForTesting
        worker?.waveformSpeechRegionLoadState = .empty(requestID: UUID(), detectorLabel: "VAD")
        var insideStage = false
        worker?.startCombinedAutoCaptionMenuRun(
            stagesOverride: [.vad, .autoCaption, .cutAnalysis, .speakerRecognition, .translation], completedStages: [.vad],
            stopsAfterFailure: true, skipsEmptySpeechConsumers: true,
            onStageCompleted: { _ in
                insideStage = true
                try? await Task.sleep(for: .seconds(30))
            })
        for _ in 0..<500 where !insideStage { try? await Task.sleep(for: .milliseconds(10)) }
        #expect(insideStage)
        let run = worker?.combinedAutoCaptionMenuRunTask
        adapter = nil
        for _ in 0..<200 where worker != nil { try? await Task.sleep(for: .milliseconds(10)) }
        let outlived = worker != nil
        run?.cancel()
        await run?.value
        #expect(!outlived)
    }
}
