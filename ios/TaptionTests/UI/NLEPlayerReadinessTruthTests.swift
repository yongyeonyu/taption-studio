import XCTest
import AVFoundation
@testable import Taption

/// C6: `is_player_ready` must reflect the current item reaching
/// `.readyToPlay`, not mere player/item existence. In the owner project-open
/// log the composition player existed ~21 s before its item reached ready.
@MainActor
final class NLEPlayerReadinessTruthTests: XCTestCase {

    func testReadinessTruthOnlyWhenReadyToPlay() {
        XCTAssertTrue(ContentViewModel.nlePlayerIsReady(.readyToPlay))
        XCTAssertFalse(ContentViewModel.nlePlayerIsReady(.unknown))
        XCTAssertFalse(ContentViewModel.nlePlayerIsReady(.failed))
        XCTAssertFalse(ContentViewModel.nlePlayerIsReady(nil))
    }

    func testItemStatusStringStillMapsAllStates() {
        XCTAssertEqual(ContentViewModel.nlePlayerItemStatus(.readyToPlay), "ready_to_play")
        XCTAssertEqual(ContentViewModel.nlePlayerItemStatus(.failed), "failed")
        XCTAssertEqual(ContentViewModel.nlePlayerItemStatus(.unknown), "unknown")
        XCTAssertEqual(ContentViewModel.nlePlayerItemStatus(nil), "none")
    }

    // C7: the readiness milestone is the real terminal `currentItem.status`,
    // recorded whenever it actually arrives — not a premature 1-second poll.

    func testReadinessRecordsReadyAfter21PointSevenSeconds() {
        // The owner project-open log reached ready ~21.7 s after the player
        // existed; a 1-second window wrongly logged "timeout". Within the bounded
        // 45 s window this is a terminal `ready` at 21.7 s.
        let resolution = ContentViewModel.resolveNLEPlayerReadiness(
            transitions: [(0, .unknown), (21.7, .readyToPlay)],
            timeoutSeconds: ContentViewModel.nlePlayerReadinessObservationTimeoutSeconds
        )
        XCTAssertEqual(resolution.outcome, .ready)
        XCTAssertEqual(resolution.elapsedSeconds, 21.7, accuracy: 0.0001)
    }

    func testReadinessDoesNotTimeOutBeforeBoundedWindow() {
        // A still-`.unknown` status never ends observation early; only the real
        // bounded timeout does.
        let resolution = ContentViewModel.resolveNLEPlayerReadiness(
            transitions: [(0, .unknown)],
            timeoutSeconds: 45
        )
        XCTAssertEqual(resolution.outcome, .timedOut)
        XCTAssertEqual(resolution.elapsedSeconds, 45, accuracy: 0.0001)
    }

    func testReadinessRecordsFailedTerminal() {
        let resolution = ContentViewModel.resolveNLEPlayerReadiness(
            transitions: [(0, .unknown), (3.2, .failed)],
            timeoutSeconds: 45
        )
        XCTAssertEqual(resolution.outcome, .failed)
        XCTAssertEqual(resolution.elapsedSeconds, 3.2, accuracy: 0.0001)
    }

    func testReadinessCancelPreemptsBeforeReady() {
        // A project switch / supersede at 5 s preempts a ready that would arrive
        // at 21.7 s.
        let resolution = ContentViewModel.resolveNLEPlayerReadiness(
            transitions: [(0, .unknown), (21.7, .readyToPlay)],
            timeoutSeconds: 45,
            cancelledAtSeconds: 5
        )
        XCTAssertEqual(resolution.outcome, .cancelled)
        XCTAssertEqual(resolution.elapsedSeconds, 5, accuracy: 0.0001)
    }

    func testReadinessTerminalAfterTimeoutIsTimeout() {
        // A ready arriving after the bounded window is a timeout, not a false
        // late "ready".
        let resolution = ContentViewModel.resolveNLEPlayerReadiness(
            transitions: [(0, .unknown), (50, .readyToPlay)],
            timeoutSeconds: 45
        )
        XCTAssertEqual(resolution.outcome, .timedOut)
        XCTAssertEqual(resolution.elapsedSeconds, 45, accuracy: 0.0001)
    }

    // MARK: - C4 injectable async seam under the production KVO bridge

    /// A sleep that never resolves within the test (the terminal/stream branch
    /// is expected to win first); it stays cancellation-aware so `cancelAll`
    /// tears it down.
    private let neverFiringSleep: @Sendable (Double) async -> Void = { _ in
        try? await Task.sleep(nanoseconds: 3_600 * 1_000_000_000)
    }
    /// A sleep that returns immediately, simulating the bounded window elapsing.
    private let immediateTimeoutSleep: @Sendable (Double) async -> Void = { _ in }

    func testAsyncSeamReturnsReadyWhenItemReachesReadyToPlay() async {
        // The owner project-open case: the item stays `.unknown` for a long time,
        // then reaches `.readyToPlay` (~21.7 s). The seam returns `.readyToPlay`
        // regardless of elapsed time; the timeout never wins.
        let (stream, continuation) = AsyncStream.makeStream(of: AVPlayerItem.Status.self)
        continuation.yield(.unknown)
        continuation.yield(.readyToPlay)
        let terminal = await ContentViewModel.awaitTerminalItemStatus(
            statuses: stream, timeoutSeconds: 45, sleep: neverFiringSleep
        )
        XCTAssertEqual(terminal, .readyToPlay)
        continuation.finish()
    }

    func testAsyncSeamReturnsFailedTerminal() async {
        let (stream, continuation) = AsyncStream.makeStream(of: AVPlayerItem.Status.self)
        continuation.yield(.unknown)
        continuation.yield(.failed)
        let terminal = await ContentViewModel.awaitTerminalItemStatus(
            statuses: stream, timeoutSeconds: 45, sleep: neverFiringSleep
        )
        XCTAssertEqual(terminal, .failed)
        continuation.finish()
    }

    func testAsyncSeamReturnsNilOnBoundedTimeout() async {
        // Status stays `.unknown` and never reaches a terminal; the bounded
        // window elapses (injected immediate sleep) and the seam returns nil ->
        // logged as `timeout`, never a false late ready.
        let (stream, continuation) = AsyncStream.makeStream(of: AVPlayerItem.Status.self)
        continuation.yield(.unknown)
        let terminal = await ContentViewModel.awaitTerminalItemStatus(
            statuses: stream, timeoutSeconds: 45, sleep: immediateTimeoutSleep
        )
        XCTAssertNil(terminal)
        continuation.finish()
    }

    func testAsyncSeamReturnsNilWhenItemReplacedBeforeTerminal() async {
        // Item replacement / invalidation finishes the KVO stream with no
        // terminal; the seam returns nil rather than hanging on the old item.
        let (stream, continuation) = AsyncStream.makeStream(of: AVPlayerItem.Status.self)
        continuation.yield(.unknown)
        continuation.finish()
        let terminal = await ContentViewModel.awaitTerminalItemStatus(
            statuses: stream, timeoutSeconds: 45, sleep: neverFiringSleep
        )
        XCTAssertNil(terminal)
    }

    func testAsyncSeamCancelsCleanlyWithoutHanging() async {
        // A cancelled observation task must tear down both the stream consumer
        // and the timeout sleep and return promptly (cancel cleanup), not leak.
        let (stream, continuation) = AsyncStream.makeStream(of: AVPlayerItem.Status.self)
        continuation.yield(.unknown) // never a terminal
        let task = Task {
            await ContentViewModel.awaitTerminalItemStatus(
                statuses: stream, timeoutSeconds: 45, sleep: self.neverFiringSleep
            )
        }
        task.cancel()
        let terminal = await task.value
        XCTAssertNil(terminal, "cancelled observation returns nil after cleanup")
        continuation.finish()
    }

    // MARK: - P1-4 terminal-aware lifecycle teardown

    /// Installs an in-flight composition build with a live readiness observation,
    /// then drives a teardown seam. Asserts the terminal-aware path recorded exactly
    /// one composition terminal, cancelled + nilled the readiness observation and
    /// composition task, and cleared the in-flight request. Before P1-4 the clear
    /// path nil-ed the composition task directly (no terminal) and left the 45 s
    /// readiness observation running past teardown.
    @MainActor
    private func assertTerminalAwareTeardown(
        _ teardown: (ContentViewModel) -> Void
    ) async {
        var compositionTerminals = 0
        let model = ContentViewModel(previewMode: false, automationLogger: { event, _ in
            if event == "nle_multisource_composition_superseded" { compositionTerminals += 1 }
        })
        model.nleMultisourceCompositionGeneration = 7
        model.nleMultisourceCompositionInFlightRequest = ContentViewModel.NLEMultisourceCompositionInFlightRequest(
            generation: 7, cacheKey: "composition-key", reason: "build",
            targetFrame: 0, preservesExistingSpeechRanges: false,
            preservesExistingWaveform: false, startsPlaybackWhenReady: false,
            preservingSelectionForEditingOnPlaybackStart: false, projectOpenTraceContext: nil
        )
        // Bounded stand-ins for the in-flight build + its 45 s readiness observer.
        let compositionTask = Task<Void, Never> { try? await Task.sleep(nanoseconds: 5_000_000_000) }
        let readinessTask = Task<Void, Never> { try? await Task.sleep(nanoseconds: 5_000_000_000) }
        model.nleMultisourceCompositionTask = compositionTask
        model.nleMultisourceReadinessObservationTask = readinessTask

        teardown(model)

        XCTAssertEqual(compositionTerminals, 1, "exactly one composition terminal recorded via the terminal-aware path")
        XCTAssertTrue(readinessTask.isCancelled, "the 45 s readiness observation must not outlive teardown")
        XCTAssertTrue(compositionTask.isCancelled, "the composition build task was cancelled")
        XCTAssertNil(model.nleMultisourceReadinessObservationTask, "readiness observation handle nilled")
        XCTAssertNil(model.nleMultisourceCompositionTask, "composition task handle nilled")
        XCTAssertNil(model.nleMultisourceCompositionInFlightRequest, "in-flight composition request cleared")
        await compositionTask.value
        await readinessTask.value
    }

    func testClearNLETimelineRecordsOneCompositionTerminalAndCancelsReadiness() async {
        await assertTerminalAwareTeardown { $0.clearNLETimeline() }
    }

    func testCloseCurrentVideoFunnelsThroughTerminalAwareTeardown() async {
        await assertTerminalAwareTeardown { $0.closeCurrentVideo() }
    }

    func testExitEditorSessionFunnelsThroughTerminalAwareTeardown() async {
        await assertTerminalAwareTeardown { $0.exitEditorSession() }
    }

    /// The deinit path must also cancel the readiness observation directly (it
    /// cannot call the `@MainActor` helpers). Proven by capturing the observation
    /// handle, releasing the model, and observing the handle was cancelled.
    @MainActor
    func testDeinitCancelsReadinessObservation() async {
        let readinessTask = Task<Void, Never> { try? await Task.sleep(nanoseconds: 5_000_000_000) }
        do {
            let model = ContentViewModel(previewMode: false)
            model.nleMultisourceReadinessObservationTask = readinessTask
        }
        // The model is released here; deinit must have cancelled the observation.
        XCTAssertTrue(readinessTask.isCancelled, "deinit cancels the readiness observation task")
        await readinessTask.value
    }
}
