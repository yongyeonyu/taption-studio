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

    /// The deinit path must cancel the readiness observation. Under the current
    /// SE-0371 `isolated deinit` contract the deinit adopts the model's `@MainActor`
    /// isolation and runs on the main actor for every last-release executor, so it
    /// funnels through the same `@MainActor` terminal-aware teardown helper that
    /// cancels the observation — no bare off-main `.cancel()` fallback. Proven by
    /// capturing the observation handle, releasing the model, and observing the
    /// handle was cancelled.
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

    /// Thread-safe teardown-effect counters. The isolated deinit always runs its
    /// teardown (and therefore the automation logger) on the main actor, but the
    /// LAST strong release may originate off the main actor; the counters are read on
    /// the main actor only after the teardown has settled.
    private final class TeardownCounters: @unchecked Sendable {
        private let lock = NSLock()
        private var composition = 0
        private var sourceReuse = 0
        private var extraction = 0
        func record(_ event: String) {
            lock.lock(); defer { lock.unlock() }
            switch event {
            case "nle_multisource_composition_superseded": composition += 1
            case "nle_multisource_waveform_source_reuse_superseded": sourceReuse += 1
            case "nle_multisource_waveform_source_extraction_released": extraction += 1
            default: break
            }
        }
        var snapshot: (composition: Int, sourceReuse: Int, extraction: Int) {
            lock.lock(); defer { lock.unlock() }
            return (composition, sourceReuse, extraction)
        }
    }

    /// Holds the *sole* strong reference to an armed model so a test can drop it on a
    /// chosen executor (main or off-main) and drive the isolated deinit.
    private final class ModelBox: @unchecked Sendable {
        var model: ContentViewModel?
    }

    /// The captured task handles an armed model owns, so a test can assert each was
    /// cancelled by teardown.
    private struct ArmedDeinitTasks {
        let composition: Task<Void, Never>
        let readiness: Task<Void, Never>
        let sourceReuse: Task<Void, Never>
        let retained: Task<WaveformAsyncLoadResult, Never>
    }

    /// Builds and arms a model with an in-flight composition build, an armed
    /// source-reuse (terminal latch + timing state), a retained source extraction and
    /// a live 45 s readiness observation, then hands its **sole** strong reference to a
    /// `ModelBox`. On return the only owner of the model is `box.model` (this builder's
    /// local reference has gone out of scope), so the caller controls exactly where the
    /// last release — and thus the deinit — happens.
    @MainActor
    private func armModelBoxForDeinit(counters: TeardownCounters) -> (ModelBox, ArmedDeinitTasks) {
        let compositionTask = Task<Void, Never> { try? await Task.sleep(nanoseconds: 5_000_000_000) }
        let readinessTask = Task<Void, Never> { try? await Task.sleep(nanoseconds: 5_000_000_000) }
        let sourceReuseTask = Task<Void, Never> { try? await Task.sleep(nanoseconds: 5_000_000_000) }
        let retainedTask = Task<WaveformAsyncLoadResult, Never> {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            return WaveformAsyncLoadResult(
                requestID: UUID(),
                waveform: WaveformPeakResult(waveform: [0.5], duration: 1, pointsPerSecond: 60),
                cache: .empty, elapsedMilliseconds: 0, isCancelled: true,
                cacheHit: false, cacheSource: "x"
            )
        }
        let model = ContentViewModel(previewMode: false, automationLogger: { event, _ in
            counters.record(event)
        })
        // In-flight composition build (generation 7).
        model.nleMultisourceCompositionGeneration = 7
        model.nleMultisourceCompositionInFlightRequest = ContentViewModel.NLEMultisourceCompositionInFlightRequest(
            generation: 7, cacheKey: "composition-key", reason: "build",
            targetFrame: 0, preservesExistingSpeechRanges: false,
            preservesExistingWaveform: false, startsPlaybackWhenReady: false,
            preservingSelectionForEditingOnPlaybackStart: false, projectOpenTraceContext: nil
        )
        model.nleMultisourceCompositionTask = compositionTask
        model.nleMultisourceReadinessObservationTask = readinessTask
        // Armed source-reuse (generation 9) with its terminal latch + timing state.
        model.nleSourceReuseGeneration = 9
        model.nleSourceReuseActiveGeneration = 9
        model.nleSourceReuseTerminalLatches[9] = NLEReuseTerminalLatch()
        model.nleSourceReuseTimingStates[9] = NLEReuseTimingState(
            startedUptime: ProcessInfo.processInfo.systemUptime
        )
        model.nleSourceReuseTask = sourceReuseTask
        // Retained source extraction (generation 3) with a captured decode.
        model.nleRetainedSourceExtractionTask = retainedTask
        model.nleRetainedSourceExtractionCacheKey = "source-key"
        model.nleRetainedSourceExtractionGeneration = 3

        let box = ModelBox()
        box.model = model
        return (box, ArmedDeinitTasks(
            composition: compositionTask, readiness: readinessTask,
            sourceReuse: sourceReuseTask, retained: retainedTask
        ))
        // `model` (this builder's local) is released here → `box.model` is the sole owner.
    }

    private func assertTeardownEffects(
        _ counters: TeardownCounters, _ tasks: ArmedDeinitTasks,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let snapshot = counters.snapshot
        XCTAssertEqual(snapshot.composition, 1, "exactly one composition terminal at deinit", file: file, line: line)
        XCTAssertEqual(snapshot.sourceReuse, 1, "exactly one source-reuse terminal at deinit", file: file, line: line)
        XCTAssertEqual(snapshot.extraction, 1, "retained extraction released exactly once at deinit", file: file, line: line)
        XCTAssertTrue(tasks.composition.isCancelled, "composition build task cancelled", file: file, line: line)
        XCTAssertTrue(tasks.readiness.isCancelled, "45 s readiness observation cancelled", file: file, line: line)
        XCTAssertTrue(tasks.sourceReuse.isCancelled, "source-reuse task cancelled", file: file, line: line)
        XCTAssertTrue(tasks.retained.isCancelled, "retained source extraction cancelled (captured decode/asset released)", file: file, line: line)
    }

    /// P2 (main-actor last release): dropping the sole reference **on the main actor**
    /// runs the isolated deinit synchronously and inline. Via the same supersede path
    /// clear/close/exit use it records EXACTLY one composition terminal, EXACTLY one
    /// source-reuse terminal, releases the retained extraction exactly once, cancels
    /// the readiness observation and cancels every captured task handle (so no captured
    /// 30-minute decode / AVAsset ref / 45 s observer survives teardown).
    @MainActor
    func testDeinitIsTerminalAwareForCompositionReuseRetainedAndReadiness() async {
        let counters = TeardownCounters()
        let (box, tasks) = armModelBoxForDeinit(counters: counters)
        // Last release on the main actor: an isolated deinit whose isolation matches
        // the releasing executor runs synchronously, so the effects are visible on the
        // next line with no polling.
        box.model = nil
        assertTeardownEffects(counters, tasks)

        await tasks.composition.value
        await tasks.readiness.value
        await tasks.sourceReuse.value
        _ = await tasks.retained.value
    }

    /// P2 (off-main last release): even when the FINAL strong reference is dropped on a
    /// detached / off-main executor — the case the old `Thread.isMainThread` deinit
    /// silently degraded to bare `.cancel()`s with no terminal / no retained-extraction
    /// release — the isolated deinit hops the shared terminal-aware teardown onto the
    /// main actor and runs it EXACTLY once: one composition terminal, one source-reuse
    /// terminal, one retained-extraction release, every handle cancelled. A late
    /// finalizer must not add a duplicate terminal.
    @MainActor
    func testDeinitIsTerminalAwareWhenLastReleaseHappensOffMain() async {
        let counters = TeardownCounters()
        let (box, tasks) = armModelBoxForDeinit(counters: counters)
        // Drop the sole reference OFF the main actor. The @MainActor-isolated deinit
        // cannot run on this background executor, so the runtime enqueues its teardown
        // as a job on the main actor.
        await Task.detached { box.model = nil }.value
        // Drain the main actor until the enqueued isolated-deinit teardown has run
        // (bounded so a regression fails instead of hanging), then a further drain to
        // prove no late finalizer double-terminals.
        var waited = 0
        while counters.snapshot.composition == 0, waited < 400 {
            await Task.yield()
            try? await Task.sleep(nanoseconds: 5_000_000)
            waited += 1
        }
        for _ in 0..<20 { await Task.yield() }

        assertTeardownEffects(counters, tasks)
        XCTAssertNil(box.model, "the off-main release deallocated the model")

        await tasks.composition.value
        await tasks.readiness.value
        await tasks.sourceReuse.value
        _ = await tasks.retained.value
    }
}
