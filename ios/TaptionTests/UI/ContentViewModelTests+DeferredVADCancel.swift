import Foundation
import Testing
@testable import Taption

/// A deferred speech-region start that was cancelled must not run later, and the
/// VAD lane it published as `.loading` must still reach a finished state.
@MainActor
struct DeferredSpeechRegionStartCancelTests {
    @Test func cancelledDeferredStartNeverRunsAndSettlesTheLane() async {
        let starts = StartCounter()
        let model = Self.makeModel(starts)
        let requestID = Self.schedule(on: model)
        let deferred = model.waveformSpeechRegionSession.deferredStartTask
        #expect(deferred != nil)

        model.cancelWaveformLoad(resetState: false)

        // Settled before the cancel returns, so no spinner survives it.
        #expect(model.waveformSpeechRegionLoadState == .cancelled(requestID: requestID))
        await deferred?.value
        #expect(starts.count == 0)
        #expect(model.waveformSpeechRegionLoadState == .cancelled(requestID: requestID))
    }

    /// Cancelling only the session (no lane settle) must also block the start.
    @Test func cancelledSleepDoesNotFallThroughToTheStart() async {
        let starts = StartCounter()
        let model = Self.makeModel(starts)
        _ = Self.schedule(on: model)
        let deferred = model.waveformSpeechRegionSession.deferredStartTask

        model.waveformSpeechRegionSession.cancel(resetRequestID: false)

        await deferred?.value
        #expect(starts.count == 0)
    }

    /// Control: the same schedule starts exactly once when nothing cancels it.
    @Test func uncancelledDeferredStartRunsOnce() async {
        let starts = StartCounter()
        let model = Self.makeModel(starts)
        _ = Self.schedule(on: model)

        await model.waveformSpeechRegionSession.deferredStartTask?.value

        #expect(starts.count == 1)
        model.cancelWaveformLoad(resetState: true)
    }

    /// A peaks reload landing inside the debounce must not kill the manual run.
    @Test func peaksReloadCancelKeepsThePendingStart() async {
        let starts = StartCounter()
        let model = Self.makeModel(starts)
        let requestID = Self.schedule(on: model)
        let deferred = model.waveformSpeechRegionSession.deferredStartTask

        model.cancelWaveformPeaksLoad()

        #expect(model.waveformSpeechRegionLoadState == .loading(requestID: requestID, progress: 0.0))
        await deferred?.value
        #expect(starts.count == 1)
        model.cancelWaveformLoad(resetState: true)
    }

    @Test func cancelLeavesAFinishedLaneAlone() {
        let model = Self.makeModel(StartCounter())
        let finished = WaveformSpeechRegionLoadState.loaded(
            requestID: UUID(), rangeCount: 2, detectorLabel: "Reused VAD"
        )
        model.waveformSpeechRegionLoadState = finished

        model.cancelWaveformLoad(resetState: false)

        #expect(model.waveformSpeechRegionLoadState == finished)
    }

    @MainActor private final class StartCounter {
        var count = 0
    }

    private static func makeModel(_ starts: StartCounter) -> ContentViewModel {
        ContentViewModel(
            previewMode: false,
            speechRegionAssetLoader: { request in
                starts.count += 1
                let requestID = request.requestID
                return Task {
                    WaveformSpeechRegionLoadResult(
                        requestID: requestID,
                        extraction: AudioSpeechRegionExtractionResult(
                            speechRanges: [], duration: 0,
                            detectorLabel: "none", detectorSource: "none"
                        ),
                        elapsedMilliseconds: 0,
                        isCancelled: true
                    )
                }
            }
        )
    }

    private static func schedule(on model: ContentViewModel) -> UUID {
        let requestID = model.waveformSpeechRegionSession.beginRequest()
        model.scheduleWaveformSpeechRegionLoad(
            from: URL(fileURLWithPath: "/tmp/deferred_vad_cancel.mp4"),
            requestID: requestID,
            reason: .settingsChange
        )
        return requestID
    }
}
