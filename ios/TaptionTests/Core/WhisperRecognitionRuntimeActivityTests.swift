import Foundation
import Testing
import TaptionSpeechRuntimeKit
@testable import Taption

struct WhisperRecognitionRuntimeActivityTests {
    @Test func modelPreparationPublishesEntryBeforeModelFailure() async {
        let runtime = WhisperKitRecognitionRuntime()
        let events = Events()
        let id = UUID()
        await runtime.observeActivity(.init(id: id, receive: events.append))
        do {
            _ = try await runtime.prepareSmallModel(from: FileManager.default.temporaryDirectory
                .appendingPathComponent("QLG-missing-model-\(UUID().uuidString)", isDirectory: true))
            Issue.record("A nonexistent model must not prepare successfully.")
        } catch {
            #expect(events.captured == [.init(operation: .loadingModel)])
        }
        await runtime.removeActivityObservation(id: id)
    }

    @Test func audioCompletionRevealsPendingModelAndThenVAD() {
        let events = Events()
        let state = WhisperRecognitionPreparationActivity(receive: { events.append($0) })
        state.reportAudio(.init(stage: .extracting, fraction: 0.4))
        state.reportModel(.init(operation: .loadingModel))
        #expect(events.captured.last == .init(operation: .convertingAudio, fraction: 0.4))
        state.finishAudio()
        #expect(events.captured.last?.operation == .loadingModel)
        state.finishModel()
        #expect(events.captured.last?.operation == .detectingSpeech)
        state.finishVAD()
        state.finish()
        let completed = events.captured
        state.reportAudio(.init(stage: .processing, fraction: 0.2))
        #expect(events.captured == completed)
    }

    @Test func modelCompletionKeepsMeasuredAudioProgressAndRejectsLateAudio() {
        let events = Events()
        let state = WhisperRecognitionPreparationActivity(receive: { events.append($0) })
        state.reportAudio(.init(stage: .processing, fraction: 0.65))
        state.finishModel()
        #expect(events.captured.last == .init(operation: .processingAudio, fraction: 0.65))
        state.finishAudio()
        state.reportAudio(.init(stage: .extracting, fraction: 0.1))
        #expect(events.captured.last?.operation == .detectingSpeech)
        #expect(events.captured.last?.fraction == nil)
        state.finishVAD()
    }

    private final class Events: @unchecked Sendable {
        private let lock = NSLock()
        private var values: [WhisperRecognitionRuntimeActivity] = []
        func append(_ value: WhisperRecognitionRuntimeActivity) { lock.withLock { values.append(value) } }
        var captured: [WhisperRecognitionRuntimeActivity] { lock.withLock { values } }
    }

    @Test func capturedStreamObserverCannotBeRedirectedToTheNextAttempt() async throws {
        let runtime = WhisperKitRecognitionRuntime()
        let first = Events(), next = Events()
        let oldID = UUID(), newID = UUID()
        await runtime.observeActivity(.init(id: oldID, receive: first.append))
        let oldReport = try #require(await runtime.capturedActivityReporter())
        await runtime.observeActivity(.init(id: newID, receive: next.append))
        await runtime.removeActivityObservation(id: oldID)
        let nextReport = try #require(await runtime.capturedActivityReporter())
        let oldRange = WhisperRecognitionRuntimeActivity(operation: .recognizing, range: .init(start: 0, end: 30))
        let nextRange = WhisperRecognitionRuntimeActivity(operation: .preparingAudio, range: .init(start: 90, end: 120))
        oldReport(oldRange)
        nextReport(nextRange)
        #expect(first.captured == [oldRange])
        #expect(next.captured == [nextRange])
        await runtime.removeActivityObservation(id: newID)
        #expect(await runtime.capturedActivityReporter() == nil)
    }

    @Test func runtimeWithoutAnObserverDoesNotPublishActivity() async {
        let runtime = WhisperKitRecognitionRuntime()
        #expect(await runtime.capturedActivityReporter() == nil)
    }
}
