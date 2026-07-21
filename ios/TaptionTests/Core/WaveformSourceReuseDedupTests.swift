import XCTest
import AVFoundation
import CoreGraphics
@testable import Taption

/// C3 + cache-eviction bound: the shared peak memoizer extracts a given source
/// exactly once across repeated loads, and its in-memory store stays bounded.
final class WaveformSourceReuseDedupTests: XCTestCase {

    private actor CallCounter {
        private(set) var count = 0
        func bump() { count += 1 }
    }

    /// Async gate that lets a test hold an extraction "in flight" until it has
    /// arranged a second (concurrent / joining) waiter, then release it.
    private actor Gate {
        private var isOpen = false
        private var waiters: [CheckedContinuation<Void, Never>] = []
        func open() {
            isOpen = true
            let pending = waiters
            waiters.removeAll()
            pending.forEach { $0.resume() }
        }
        func wait() async {
            if isOpen { return }
            await withCheckedContinuation { waiters.append($0) }
        }
    }

    private func makeTempFile(_ tag: String) -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("wf_reuse_\(tag)_\(UUID().uuidString).bin")
        try? Data([0x01, 0x02, 0x03, 0x04]).write(to: url)
        return url
    }

    private func request(_ url: URL) -> WaveformAsyncLoadRequest {
        WaveformAsyncLoadRequest(
            requestID: UUID(),
            url: url,
            sourceID: url.lastPathComponent,
            fps: 60
        )
    }

    func testSameSourceExtractionRunsOnceAcrossTwoLoads() async {
        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting()
        let url = makeTempFile("same")
        defer { try? FileManager.default.removeItem(at: url) }

        let counter = CallCounter()
        let extractor: @Sendable (URL) async -> WaveformPeakResult = { _ in
            await counter.bump()
            return WaveformPeakResult(waveform: [0.1, 0.2, 0.3, 0.4], duration: 1)
        }

        _ = await WaveformAsyncLoader.load(request: request(url), extractor: extractor).value
        _ = await WaveformAsyncLoader.load(request: request(url), extractor: extractor).value

        let calls = await counter.count
        XCTAssertEqual(calls, 1, "Second load of the same source must reuse the cached peaks (A→B extraction count 1).")
        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting()
    }

    func testConcurrentInFlightSameSourceExtractsOnce() async {
        // C2: two concurrent loads of the same source share ONE extraction — the
        // second joins the in-flight decode rather than starting a second one.
        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting()
        let url = makeTempFile("concurrent")
        defer { try? FileManager.default.removeItem(at: url) }

        let counter = CallCounter()
        let gate = Gate()
        let extractor: @Sendable (URL) async -> WaveformPeakResult = { _ in
            await counter.bump()
            await gate.wait()
            return WaveformPeakResult(waveform: [0.5, 0.5, 0.5, 0.5], duration: 1)
        }

        let taskA = WaveformAsyncLoader.load(request: request(url), extractor: extractor)
        let taskB = WaveformAsyncLoader.load(request: request(url), extractor: extractor)
        // Give both loads time to register as waiters on the shared extraction
        // while it is blocked, then release it.
        try? await Task.sleep(nanoseconds: 80_000_000)
        await gate.open()
        _ = await taskA.value
        _ = await taskB.value

        let calls = await counter.count
        XCTAssertEqual(calls, 1, "Concurrent same-source loads must share one extraction (C2).")
        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting()
    }

    func testResidentOrInFlightJoinsInFlightExtractionWithoutSecondDecode() async {
        // C2: while a raw source extraction is still in flight, the composition
        // source-reuse readiness check joins it and returns its peaks — it must
        // NOT trigger a second (composition) decode.
        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting()
        let url = makeTempFile("join")
        defer { try? FileManager.default.removeItem(at: url) }

        let counter = CallCounter()
        let gate = Gate()
        let extractor: @Sendable (URL) async -> WaveformPeakResult = { _ in
            await counter.bump()
            await gate.wait()
            return WaveformPeakResult(waveform: [0.6, 0.6, 0.6, 0.6], duration: 1)
        }

        let loadTask = WaveformAsyncLoader.load(request: request(url), extractor: extractor)
        // Wait until the extraction has actually started (in flight).
        while await counter.count == 0 { await Task.yield() }

        let base = try! XCTUnwrap(WaveformAsyncLoader.fileCacheKeyBaseForTesting(url))
        async let joinedResult = WaveformAsyncLoader.residentOrInFlightSourcePeaks(forCacheKey: base)
        // Let the join register as a waiter before releasing the extraction.
        try? await Task.sleep(nanoseconds: 40_000_000)
        await gate.open()

        let joined = await joinedResult
        _ = await loadTask.value

        let calls = await counter.count
        XCTAssertEqual(calls, 1, "Joining an in-flight extraction must not start a second decode (C2).")
        XCTAssertNotNil(joined.peaks)
        XCTAssertTrue(joined.wasInFlight, "Peaks came from a joined in-flight extraction.")
        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting()
    }

    // MARK: - F1/F2 real ContentViewModel production-order orchestration

    /// A gated source-extraction `Task<WaveformAsyncLoadResult, Never>` that bumps
    /// `counter` when it starts, blocks on `gate`, and returns either a real
    /// waveform or a cancelled result — modelling the in-flight `waveformLoadTask`
    /// the placeholder transfers. Extraction count == how many of these ran.
    @MainActor
    private func gatedSourceExtraction(
        counter: CallCounter,
        gate: Gate,
        peaks: WaveformPeakResult
    ) -> Task<WaveformAsyncLoadResult, Never> {
        Task { @MainActor in
            await counter.bump()
            await gate.wait()
            if Task.isCancelled {
                return WaveformAsyncLoadResult(
                    requestID: UUID(),
                    waveform: WaveformPeakResult(waveform: [], duration: 0),
                    cache: .empty,
                    elapsedMilliseconds: 0,
                    isCancelled: true,
                    cacheHit: false,
                    cacheSource: "cancelled"
                )
            }
            return WaveformAsyncLoadResult(
                requestID: UUID(),
                waveform: peaks,
                cache: .empty,
                elapsedMilliseconds: 0,
                isCancelled: false,
                cacheHit: false,
                cacheSource: "extracted"
            )
        }
    }

    @MainActor
    private func singleInstanceFullSpanClip(frames: Int, fps: Double) -> AISSProjectMappedClip {
        AISSProjectMappedClip(
            id: "clip_0", order: 0, kind: .video, sourceURL: nil, displayName: "clip_0",
            timelineStartFrame: 0, timelineEndFrame: frames,
            timelineStart: 0, timelineEnd: Double(frames) / fps,
            sourceFrameCount: frames, sourceDuration: Double(frames) / fps,
            sourceStartFrame: 0, sourceEndFrame: frames,
            sourceMediaFrameCount: frames, sourceMediaDuration: Double(frames) / fps,
            fps: fps, sourceSize: CGSize(width: 100, height: 100),
            sourceInstanceID: "shared_instance"
        )
    }

    /// Production order F1: source extraction starts → the NLE placeholder
    /// *transfers* its ownership (does NOT cancel it) → the placeholder's
    /// `cancelWaveformLoad` runs → the retained extraction still survives to
    /// completion. Proves the placeholder cancel no longer kills the source decode
    /// and extraction count stays 1.
    @MainActor
    func testPlaceholderTransfersSourceOwnershipSoCancelDoesNotKillExtraction() async {
        let model = ContentViewModel(previewMode: false)
        model.nleSourceReuseEnabledOverride = true
        let key = "photo-library:test-\(UUID().uuidString)"
        model.nlePrimarySourceWaveformCacheKey = key

        let counter = CallCounter()
        let gate = Gate()
        let peaks = WaveformPeakResult(
            waveform: Array(repeating: Float(0.5), count: 600), duration: 10, pointsPerSecond: 60
        )
        let sourceTask = gatedSourceExtraction(counter: counter, gate: gate, peaks: peaks)
        model.waveformLoadTask = sourceTask
        while await counter.count == 0 { await Task.yield() }

        // Placeholder step 1: transfer ownership out of the presentation slot.
        model.transferPrimarySourceExtractionOwnershipForReuseIfNeeded(reason: "placeholder")
        XCTAssertNil(model.waveformLoadTask, "source task detached from the presentation slot")
        XCTAssertNotNil(model.nleRetainedSourceExtractionTask, "source extraction retained, not cancelled")
        XCTAssertEqual(model.nleRetainedSourceExtractionCacheKey, key)

        // Placeholder step 2: reset presentation (the cancel that used to kill it).
        model.cancelWaveformLoad(resetState: false)
        XCTAssertNotNil(
            model.nleRetainedSourceExtractionTask,
            "placeholder cancel must NOT cancel the transferred source extraction"
        )

        await gate.open()
        let result = await model.nleRetainedSourceExtractionTask!.value
        XCTAssertFalse(result.isCancelled, "the retained source extraction survived to completion")
        XCTAssertFalse(result.waveform.waveform.isEmpty)
        let calls = await counter.count
        XCTAssertEqual(calls, 1, "exactly one source extraction; the placeholder never re-ran or killed it")
    }

    /// Full production order F1/F2: source start → transfer/placeholder → delayed
    /// composition completion → reuse awaits the retained source extraction and
    /// publishes synthesized composition peaks. Extraction count 1, composition
    /// decode count 0 (no fallback decode), retained released with one terminal.
    @MainActor
    func testProductionOrderReuseSynthesizesFromRetainedSourceExtractionOnceDecodeZero() async {
        var releasedTerminals = 0
        var compositionDecodeSchedules = 0
        let model = ContentViewModel(
            previewMode: false,
            automationLogger: { event, _ in
                if event == "nle_multisource_waveform_source_extraction_released" {
                    releasedTerminals += 1
                }
                if event == "waveform_load_started" {
                    // A fallback composition decode would emit this; the reuse
                    // publish path does not.
                    compositionDecodeSchedules += 1
                }
            }
        )
        model.nleSourceReuseEnabledOverride = true
        let key = "photo-library:test-\(UUID().uuidString)"
        model.nlePrimarySourceWaveformCacheKey = key
        model.nleTimelineClips = [singleInstanceFullSpanClip(frames: 600, fps: 60)]
        model.nleTimelinePrimaryFPS = 60

        let counter = CallCounter()
        let gate = Gate()
        let peaks = WaveformPeakResult(
            waveform: (0..<600).map { $0 < 300 ? Float(0.25) : Float(0.75) },
            duration: 10, pointsPerSecond: 60
        )
        let sourceTask = gatedSourceExtraction(counter: counter, gate: gate, peaks: peaks)
        model.waveformLoadTask = sourceTask
        while await counter.count == 0 { await Task.yield() }

        // Placeholder transfers the source extraction (production order).
        model.transferPrimarySourceExtractionOwnershipForReuseIfNeeded(reason: "placeholder")

        // Delayed composition completion arms the reuse against the same request.
        let asset = AVURLAsset(url: makeTempFile("reuse_asset"))
        let armed = model.attemptNLECompositionWaveformSourceReuse(
            reason: "composition_ready",
            sourceID: "nle_multisource_composition",
            compositionCacheKey: "composition-key",
            asset: asset,
            waveformRequestID: model.waveformRequestID
        )
        XCTAssertTrue(armed, "reuse owns the waveform request")

        // Release the retained source; reuse awaits it, synthesizes, publishes.
        await gate.open()
        await model.nleSourceReuseTask?.value

        let calls = await counter.count
        XCTAssertEqual(calls, 1, "extraction count 1 — the source decoded once")
        XCTAssertEqual(compositionDecodeSchedules, 0, "composition decode count 0 — reuse synthesized instead")
        XCTAssertFalse(model.waveformPeaks.isEmpty, "synthesized composition peaks were published")
        XCTAssertNil(model.nleRetainedSourceExtractionTask, "retained extraction released after consume")
        XCTAssertEqual(releasedTerminals, 1, "exactly one retained-extraction terminal")
    }

    /// A→B project switch *during* the transfer: the retained source extraction is
    /// cancelled/released immediately with exactly one terminal, its captured work
    /// is dropped, and a second release is idempotent (no double terminal).
    @MainActor
    func testProjectSwitchDuringTransferReleasesRetainedExtractionExactlyOneTerminal() async {
        var releasedTerminals = 0
        let model = ContentViewModel(
            previewMode: false,
            automationLogger: { event, _ in
                if event == "nle_multisource_waveform_source_extraction_released" {
                    releasedTerminals += 1
                }
            }
        )
        model.nleSourceReuseEnabledOverride = true
        let key = "photo-library:test-\(UUID().uuidString)"
        model.nlePrimarySourceWaveformCacheKey = key

        let counter = CallCounter()
        let gate = Gate()
        let peaks = WaveformPeakResult(
            waveform: Array(repeating: Float(0.5), count: 600), duration: 10, pointsPerSecond: 60
        )
        let sourceTask = gatedSourceExtraction(counter: counter, gate: gate, peaks: peaks)
        model.waveformLoadTask = sourceTask
        while await counter.count == 0 { await Task.yield() }
        model.transferPrimarySourceExtractionOwnershipForReuseIfNeeded(reason: "placeholder")
        let retainedGeneration = model.nleRetainedSourceExtractionGeneration

        // A→B project switch cancels + releases the retained extraction now.
        model.cancelInFlightNLESourceReuse()
        XCTAssertNil(model.nleRetainedSourceExtractionTask, "project switch released the retained extraction")
        XCTAssertNil(model.nleRetainedSourceExtractionCacheKey, "captured source ref dropped")
        XCTAssertTrue(
            model.nleRetainedSourceExtractionTerminalGenerations.contains(retainedGeneration),
            "the generation terminal was claimed"
        )
        XCTAssertEqual(releasedTerminals, 1, "exactly one terminal on switch")

        // Idempotent: a redundant release does not emit a second terminal.
        model.releaseRetainedNLESourceExtraction(status: "redundant")
        XCTAssertEqual(releasedTerminals, 1, "no double terminal for the same generation")

        await gate.open()
        let result = await sourceTask.value
        XCTAssertTrue(result.isCancelled, "the switched-away source extraction was cancelled, not left running")
    }

    /// Failure / no-audio: the reuse resolves to a miss, so it releases the
    /// retained extraction and (in production) falls back to a decode — proving
    /// cleanup on the empty-source path.
    @MainActor
    func testReuseNoAudioSourceReleasesRetainedExtractionAndFallsBack() async {
        var releasedTerminals = 0
        var compositionDecodeSchedules = 0
        let model = ContentViewModel(
            previewMode: false,
            automationLogger: { event, _ in
                if event == "nle_multisource_waveform_source_extraction_released" { releasedTerminals += 1 }
                if event == "waveform_load_started" { compositionDecodeSchedules += 1 }
            }
        )
        model.nleSourceReuseEnabledOverride = true
        let key = "photo-library:test-\(UUID().uuidString)"
        model.nlePrimarySourceWaveformCacheKey = key
        model.nleTimelineClips = [singleInstanceFullSpanClip(frames: 600, fps: 60)]
        model.nleTimelinePrimaryFPS = 60

        let counter = CallCounter()
        let gate = Gate()
        // No-audio source result: empty waveform.
        let peaks = WaveformPeakResult(waveform: [], duration: 0)
        let sourceTask = gatedSourceExtraction(counter: counter, gate: gate, peaks: peaks)
        model.waveformLoadTask = sourceTask
        while await counter.count == 0 { await Task.yield() }
        model.transferPrimarySourceExtractionOwnershipForReuseIfNeeded(reason: "placeholder")

        let asset = AVURLAsset(url: makeTempFile("noaudio_asset"))
        _ = model.attemptNLECompositionWaveformSourceReuse(
            reason: "composition_ready",
            sourceID: "nle_multisource_composition",
            compositionCacheKey: "composition-key",
            asset: asset,
            waveformRequestID: model.waveformRequestID
        )
        await gate.open()
        await model.nleSourceReuseTask?.value

        XCTAssertNil(model.nleRetainedSourceExtractionTask, "retained extraction released on the no-audio miss")
        XCTAssertEqual(releasedTerminals, 1, "exactly one terminal on the failure/no-audio path")
        XCTAssertGreaterThanOrEqual(compositionDecodeSchedules, 1, "fell back to a real decode on the miss")
    }

    func testEmptyOrNoAudioSourceResultReportsMissForDecodeFallback() async {
        // An empty / no-audio source result must resolve to a miss (nil peaks) so
        // the reuse task falls back to a full composition decode and cleans up —
        // it must not publish an empty waveform.
        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting()
        let url = makeTempFile("empty")
        defer { try? FileManager.default.removeItem(at: url) }

        let gate = Gate()
        let extractor: @Sendable (URL) async -> WaveformPeakResult = { _ in
            await gate.wait()
            return WaveformPeakResult(waveform: [], duration: 0) // no audio
        }
        let sourceLoad = WaveformAsyncLoader.load(request: request(url), extractor: extractor)
        try? await Task.sleep(nanoseconds: 30_000_000)
        let base = try! XCTUnwrap(WaveformAsyncLoader.fileCacheKeyBaseForTesting(url))
        async let joined = WaveformAsyncLoader.residentOrInFlightSourcePeaks(forCacheKey: base)
        try? await Task.sleep(nanoseconds: 20_000_000)
        await gate.open()
        let joinedResult = await joined
        _ = await sourceLoad.value

        XCTAssertNil(joinedResult.peaks, "empty source result must report a miss so the caller decodes")
        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting()
    }

    func testReusePublishStalenessSeamAcrossSwitchSupersedeAndCancel() {
        // The owned reuse task's publish gate (C1). Fresh generation publishes;
        // an A→B project switch, a newer reuse, a moved waveform request, or a
        // cancel all mark it stale so it emits its single `superseded` terminal
        // instead of publishing.
        let rid = UUID()
        let otherRID = UUID()
        // Fresh: nothing moved -> not stale.
        XCTAssertFalse(ContentViewModel.nleSourceReusePublishIsStale(
            cancelled: false,
            capturedReuseGeneration: 3, currentReuseGeneration: 3,
            capturedRequestID: rid, currentRequestID: rid,
            capturedProjectSwitchGeneration: 5, currentProjectSwitchGeneration: 5
        ))
        // Join during an A→B project switch -> stale.
        XCTAssertTrue(ContentViewModel.nleSourceReusePublishIsStale(
            cancelled: false,
            capturedReuseGeneration: 3, currentReuseGeneration: 3,
            capturedRequestID: rid, currentRequestID: rid,
            capturedProjectSwitchGeneration: 5, currentProjectSwitchGeneration: 6
        ))
        // Superseded by a newer reuse -> stale.
        XCTAssertTrue(ContentViewModel.nleSourceReusePublishIsStale(
            cancelled: false,
            capturedReuseGeneration: 3, currentReuseGeneration: 4,
            capturedRequestID: rid, currentRequestID: rid,
            capturedProjectSwitchGeneration: 5, currentProjectSwitchGeneration: 5
        ))
        // Waveform request moved on -> stale.
        XCTAssertTrue(ContentViewModel.nleSourceReusePublishIsStale(
            cancelled: false,
            capturedReuseGeneration: 3, currentReuseGeneration: 3,
            capturedRequestID: rid, currentRequestID: otherRID,
            capturedProjectSwitchGeneration: 5, currentProjectSwitchGeneration: 5
        ))
        // Cancelled -> stale.
        XCTAssertTrue(ContentViewModel.nleSourceReusePublishIsStale(
            cancelled: true,
            capturedReuseGeneration: 3, currentReuseGeneration: 3,
            capturedRequestID: rid, currentRequestID: rid,
            capturedProjectSwitchGeneration: 5, currentProjectSwitchGeneration: 5
        ))
    }

    func testMemoizerStoredKeysStayBounded() async {
        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting()
        let maxEntries = WaveformAsyncLoader.memoizerMaxEntriesForTesting
        let total = maxEntries + 4
        var urls: [URL] = []
        for index in 0..<total {
            let url = makeTempFile("bound_\(index)")
            urls.append(url)
            let extractor: @Sendable (URL) async -> WaveformPeakResult = { _ in
                WaveformPeakResult(waveform: [0.1, 0.2, 0.3, 0.4], duration: 1)
            }
            _ = await WaveformAsyncLoader.load(request: request(url), extractor: extractor).value
        }

        let stored = await WaveformAsyncLoader.memoizedStoredKeyCountForTesting()
        XCTAssertLessThanOrEqual(stored, maxEntries, "Memoizer memory store must be LRU-bounded.")

        urls.forEach { try? FileManager.default.removeItem(at: $0) }
        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting()
    }
}
