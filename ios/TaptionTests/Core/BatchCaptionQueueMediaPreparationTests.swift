import Foundation
import Testing
@testable import Taption

@MainActor
@Suite(.serialized)
struct BatchCaptionQueueMediaPreparationTests {
    @Test func cancellingQueueDoesNotCancelForegroundMediaPreparationOrChangeEditorSettings() async throws {
        let model = ContentViewModel(previewMode: false)
        let original = model.editorInterfaceSettings
        let gate = Gate()
        var foregroundCancelled = false
        model.metadataLoadTask = Task {
            await gate.wait()
            foregroundCancelled = Task.isCancelled
        }
        try await Self.waitUntil { gate.hasWaiter }
        let adapter = Self.adapter(model)
        adapter.cancel()
        #expect(model.metadataLoadTask?.isCancelled == false)
        #expect(model.editorInterfaceSettings == original)
        gate.open()
        await model.metadataLoadTask?.value
        #expect(!foregroundCancelled)
        model.metadataLoadTask = nil
    }

    @Test func metadataCreatedCompositionAndDeferredWaveformCompleteBeforeReturning() async throws {
        let model = ContentViewModel(previewMode: false)
        let adapter = Self.adapter(model)
        let metadata = Gate()
        let composition = Gate()
        let deferredWaveform = Gate()
        let presentation = Gate()
        let requestID = UUID()
        var events: [String] = []
        var returned = false
        model.metadataLoadTask = Task {
            await metadata.wait()
            events.append("metadata")
            model.nleMultisourceCompositionTask = Task {
                await composition.wait()
                events.append("composition")
                model.deferredWaveformStartTask = Task {
                    await deferredWaveform.wait()
                    events.append("deferred_waveform")
                    model.waveformLoadState = .loading(requestID: requestID)
                    Task { @MainActor in
                        await presentation.wait()
                        model.waveformLoadState = .empty(requestID: requestID)
                        events.append("presented")
                    }
                }
            }
        }
        let waiter = Task {
            try await adapter.awaitProjectMedia()
            returned = true
        }
        defer {
            metadata.open(); composition.open(); deferredWaveform.open(); presentation.open()
            waiter.cancel()
        }
        try await Self.waitUntil { metadata.hasWaiter }
        #expect(!returned)
        metadata.open()
        try await Self.waitUntil { composition.hasWaiter }
        #expect(!returned)
        composition.open()
        try await Self.waitUntil { deferredWaveform.hasWaiter }
        #expect(!returned)
        deferredWaveform.open()
        try await Self.waitUntil { presentation.hasWaiter }
        #expect(!returned)
        presentation.open()
        try await waiter.value
        #expect(events == ["metadata", "composition", "deferred_waveform", "presented"])
        #expect(returned)
        #expect(model.waveformLoadState == .empty(requestID: requestID))
    }

    @Test func completedDecoderDoesNotReplaceTheOwnersTerminalPublication() async throws {
        let model = ContentViewModel(previewMode: false)
        let adapter = Self.adapter(model)
        let presentation = Gate()
        let requestID = UUID()
        var decoderCompleted = false
        var returned = false
        model.waveformLoadState = .loading(requestID: requestID)
        model.metadataLoadTask = Task { decoderCompleted = true }
        let publication = Task { @MainActor in
            await presentation.wait()
            model.waveformLoadState = .loaded(requestID: requestID, peakCount: 1, cacheLevelCount: 1)
        }
        let waiter = Task {
            try await adapter.awaitProjectMedia()
            returned = true
        }
        defer { presentation.open(); publication.cancel(); waiter.cancel() }
        try await Self.waitUntil { decoderCompleted && presentation.hasWaiter }
        #expect(!returned)
        presentation.open()
        try await waiter.value
        #expect(returned)
        #expect(model.waveformLoadState.isResolvedForPresentation)
    }

    @Test func cancellingPreparationWhileWaveformLoadsCannotAdvanceAnalysis() async throws {
        let model = ContentViewModel(previewMode: false)
        let adapter = Self.adapter(model)
        model.waveformLoadState = .loading(requestID: UUID())
        let entered = Gate()
        let waiter = Task {
            entered.open()
            try await adapter.awaitProjectMedia()
        }
        await entered.wait()
        waiter.cancel()
        do {
            try await waiter.value
            Issue.record("Cancelled preparation must not advance queue analysis.")
        } catch is CancellationError { }
    }

    @Test func cancelledWaveformResultCannotAdvanceAnalysis() async throws {
        let model = ContentViewModel(previewMode: false)
        let adapter = Self.adapter(model)
        model.waveformLoadState = .cancelled(requestID: UUID())
        do {
            try await adapter.awaitProjectMedia()
            Issue.record("A cancelled media result must not advance queue analysis.")
        } catch is CancellationError { }
    }

    private static func adapter(_ model: ContentViewModel) -> BatchCaptionQueueProcessingAdapter {
        let queue = BatchCaptionQueueCoordinator(usesContinuationLease: false)
        return BatchCaptionQueueProcessingAdapter(model: model, queue: queue,
            translationRunner: { _ in fatalError("Translation is outside media preparation.") },
            translationProgress: { nil }, translationCancellation: {}, selectTranslationModel: { _ in })
    }

    private static func waitUntil(_ condition: @MainActor () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(3)
        while !condition(), Date() < deadline { try await Task.sleep(nanoseconds: 1_000_000) }
        #expect(condition())
        if !condition() { throw WaitError.timeout }
    }

    private enum WaitError: Error { case timeout }

    private final class Gate {
        private var isOpen = false
        private var continuation: CheckedContinuation<Void, Never>?
        var hasWaiter: Bool { continuation != nil }
        func wait() async {
            if isOpen { return }
            await withCheckedContinuation { continuation = $0 }
        }
        func open() {
            isOpen = true
            continuation?.resume()
            continuation = nil
        }
    }
}
