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

    func testFileCacheKeyIdentityEqualityAndSizeMtimeInvalidation() throws {
        // F11: the file-source identity a primary open stores in
        // `nlePrimarySourceWaveformCacheKey` is stable for an unchanged file and
        // invalidates on a size OR mtime change, so an edited/replaced media file
        // never reuses stale peaks.
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("wf_identity_\(UUID().uuidString).bin")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data([0x01, 0x02, 0x03, 0x04]).write(to: url)

        let base = try XCTUnwrap(WaveformAsyncLoader.fileCacheKeyBaseForTesting(url))
        let baseAgain = try XCTUnwrap(WaveformAsyncLoader.fileCacheKeyBaseForTesting(url))
        XCTAssertEqual(base, baseAgain, "Same file (path+size+mtime) → identical stable identity.")
        XCTAssertTrue(base.hasPrefix("file|"), "Identity base is the shared file namespace.")

        // Size change invalidates identity.
        try Data([0x01, 0x02, 0x03, 0x04, 0x05, 0x06]).write(to: url)
        let baseAfterSize = try XCTUnwrap(WaveformAsyncLoader.fileCacheKeyBaseForTesting(url))
        XCTAssertNotEqual(base, baseAfterSize, "A different file size must invalidate the identity.")

        // Mtime change (same size) invalidates identity.
        let future = Date(timeIntervalSinceNow: 120)
        try FileManager.default.setAttributes([.modificationDate: future], ofItemAtPath: url.path)
        let baseAfterMtime = try XCTUnwrap(WaveformAsyncLoader.fileCacheKeyBaseForTesting(url))
        XCTAssertNotEqual(baseAfterSize, baseAfterMtime, "A newer mtime must invalidate the identity.")

        // A non-file URL has no file identity (Photos keeps its own namespace).
        XCTAssertNil(WaveformAsyncLoader.fileCacheKeyBaseForTesting(
            URL(string: "https://example.com/a.mp4")!
        ))
    }

    func testDecodeCountersBumpOnceAtRealBoundaryAndAttributeRole() async throws {
        // F12: the process-scoped decode counters bump at the real decoder
        // boundary only — two loads of the same source share one extraction, so
        // `source` completes exactly once and `composition` never bumps. A
        // composition-role decode attributes to `composition` without touching the
        // source count. This is the raw evidence the device A/B analyzer reads.
        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting()
        WaveformDecodeCounters.shared.reset()
        let sourceURL = makeTempFile("counter_source")
        defer { try? FileManager.default.removeItem(at: sourceURL) }

        let extractor: @Sendable (URL) async -> WaveformPeakResult = { _ in
            WaveformPeakResult(waveform: [0.2, 0.3, 0.4, 0.5], duration: 1)
        }
        _ = await WaveformAsyncLoader.load(request: request(sourceURL), extractor: extractor).value
        _ = await WaveformAsyncLoader.load(request: request(sourceURL), extractor: extractor).value
        XCTAssertEqual(WaveformDecodeCounters.shared.started(.source), 1, "one real source decode")
        XCTAssertEqual(WaveformDecodeCounters.shared.completed(.source), 1, "extraction count 1")
        XCTAssertEqual(WaveformDecodeCounters.shared.completed(.composition), 0, "composition decode count 0")

        let compositionURL = makeTempFile("counter_comp")
        defer { try? FileManager.default.removeItem(at: compositionURL) }
        let compositionRequest = WaveformAsyncLoadRequest(
            requestID: UUID(),
            url: compositionURL,
            sourceID: compositionURL.lastPathComponent,
            fps: 60,
            decodeRole: .composition
        )
        _ = await WaveformAsyncLoader.load(request: compositionRequest, extractor: extractor).value
        XCTAssertEqual(WaveformDecodeCounters.shared.completed(.composition), 1, "composition decode counted")
        XCTAssertEqual(
            WaveformDecodeCounters.shared.completed(.source), 1,
            "a composition decode must not bump the source count"
        )

        WaveformDecodeCounters.shared.reset()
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
        // F1: the in-flight decode's tracked provenance is the primary raw source,
        // so ownership transfer is allowed to adopt it (mirrors what
        // startWaveformLoad(from:asset:cacheKey:) records in production).
        model.nleActiveWaveformTaskProvenance = NLEWaveformTaskProvenance(
            requestID: model.waveformRequestID, sourceID: "source",
            cacheKey: key, kind: .primarySource
        )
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
        // F1: the in-flight decode's tracked provenance is the primary raw source,
        // so ownership transfer is allowed to adopt it (mirrors what
        // startWaveformLoad(from:asset:cacheKey:) records in production).
        model.nleActiveWaveformTaskProvenance = NLEWaveformTaskProvenance(
            requestID: model.waveformRequestID, sourceID: "source",
            cacheKey: key, kind: .primarySource
        )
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
        // F1: the in-flight decode's tracked provenance is the primary raw source,
        // so ownership transfer is allowed to adopt it (mirrors what
        // startWaveformLoad(from:asset:cacheKey:) records in production).
        model.nleActiveWaveformTaskProvenance = NLEWaveformTaskProvenance(
            requestID: model.waveformRequestID, sourceID: "source",
            cacheKey: key, kind: .primarySource
        )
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
        // F1: the in-flight decode's tracked provenance is the primary raw source,
        // so ownership transfer is allowed to adopt it (mirrors what
        // startWaveformLoad(from:asset:cacheKey:) records in production).
        model.nleActiveWaveformTaskProvenance = NLEWaveformTaskProvenance(
            requestID: model.waveformRequestID, sourceID: "source",
            cacheKey: key, kind: .primarySource
        )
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

    // MARK: - F1 task provenance (composition task must not transfer as source)

    /// Regression: after a reuse miss schedules a *composition* decode into
    /// `waveformLoadTask`, a rapid next rebuild's placeholder must NOT transfer
    /// that composition task as if it were the raw source extraction — its
    /// provenance kind is `.composition`, so the guard refuses it and the safe
    /// fallback is taken. Adopting it would corrupt trim/reorder/gap mapping.
    @MainActor
    func testCompositionTaskInSlotIsNotTransferredAsRawSource() async {
        var skipped = 0
        let model = ContentViewModel(previewMode: false, automationLogger: { event, _ in
            if event == "nle_multisource_waveform_source_extraction_transfer_skipped" { skipped += 1 }
        })
        model.nleSourceReuseEnabledOverride = true
        let key = "photo-library:test-\(UUID().uuidString)"
        model.nlePrimarySourceWaveformCacheKey = key

        let counter = CallCounter()
        let gate = Gate()
        let compositionPeaks = WaveformPeakResult(
            waveform: Array(repeating: Float(0.5), count: 600), duration: 10, pointsPerSecond: 60
        )
        let compositionTask = gatedSourceExtraction(counter: counter, gate: gate, peaks: compositionPeaks)
        model.waveformLoadTask = compositionTask
        // A composition-audio fallback decode occupies the slot (NOT the primary
        // source): its provenance kind is `.composition`.
        model.nleActiveWaveformTaskProvenance = NLEWaveformTaskProvenance(
            requestID: model.waveformRequestID, sourceID: "nle_multisource_composition",
            cacheKey: "composition-key", kind: .composition
        )
        while await counter.count == 0 { await Task.yield() }

        model.transferPrimarySourceExtractionOwnershipForReuseIfNeeded(reason: "next_rebuild")
        XCTAssertNil(
            model.nleRetainedSourceExtractionTask,
            "a composition decode must never be adopted as the raw source extraction"
        )
        XCTAssertNotNil(model.waveformLoadTask, "the composition decode stays in the slot")
        XCTAssertEqual(skipped, 1, "the refused transfer was logged for A/B provability")

        await gate.open()
        _ = await compositionTask.value
    }

    // MARK: - F4 real placeholder production wiring

    /// Drives the ACTUAL `beginNLEMultisourceWaveformPlaceholder` production
    /// function (not a manual transfer): source start → real placeholder (transfers
    /// + resets presentation) → delayed composition completion arms reuse →
    /// extraction count 1, composition decode count 0, exactly one reuse publish.
    @MainActor
    func testRealPlaceholderTransfersSourceThenReuseSynthesizesDecodeZero() async {
        var releasedTerminals = 0
        var compositionDecodeSchedules = 0
        var reusePublishes = 0
        let model = ContentViewModel(previewMode: false, automationLogger: { event, _ in
            if event == "nle_multisource_waveform_source_extraction_released" { releasedTerminals += 1 }
            if event == "waveform_load_started" { compositionDecodeSchedules += 1 }
            if event == "nle_multisource_waveform_source_reused" { reusePublishes += 1 }
        })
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
        model.nleActiveWaveformTaskProvenance = NLEWaveformTaskProvenance(
            requestID: model.waveformRequestID, sourceID: "source", cacheKey: key, kind: .primarySource
        )
        while await counter.count == 0 { await Task.yield() }

        // ACTUAL production placeholder: transfers source ownership, resets slot.
        model.beginNLEMultisourceWaveformPlaceholder(reason: "nle_multisource_rebuild", clipCount: 1)
        XCTAssertNil(model.waveformLoadTask, "placeholder detached the source task from the slot")
        XCTAssertNotNil(model.nleRetainedSourceExtractionTask, "source extraction retained, not cancelled")

        let asset = AVURLAsset(url: makeTempFile("real_placeholder"))
        _ = model.attemptNLECompositionWaveformSourceReuse(
            reason: "composition_ready", sourceID: "nle_multisource_composition",
            compositionCacheKey: "composition-key", asset: asset,
            waveformRequestID: model.waveformRequestID
        )
        await gate.open()
        await model.nleSourceReuseTask?.value

        let calls = await counter.count
        XCTAssertEqual(calls, 1, "extraction count 1")
        XCTAssertEqual(compositionDecodeSchedules, 0, "composition decode count 0")
        XCTAssertEqual(reusePublishes, 1, "exactly one reuse publish/terminal")
        XCTAssertFalse(model.waveformPeaks.isEmpty, "synthesized composition peaks published")
        XCTAssertNil(model.nleRetainedSourceExtractionTask, "retained extraction released after consume")
        XCTAssertEqual(releasedTerminals, 1)
    }

    // MARK: - F3 lifecycle teardown (close/exit funnel through clearNLETimeline)

    /// `closeCurrentVideo` (and `exitEditorSession`) funnel through
    /// `clearNLETimeline`, which must cancel the owned reuse task, release the
    /// retained extraction (dropping its captured AVAsset ref) with exactly one
    /// terminal, and clear the primary-source key + provenance.
    @MainActor
    func testCloseCurrentVideoCancelsReuseAndReleasesRetainedExtraction() async {
        var releasedTerminals = 0
        let model = ContentViewModel(previewMode: false, automationLogger: { event, _ in
            if event == "nle_multisource_waveform_source_extraction_released" { releasedTerminals += 1 }
        })
        model.nleSourceReuseEnabledOverride = true
        let key = "photo-library:test-\(UUID().uuidString)"
        model.nlePrimarySourceWaveformCacheKey = key
        model.nleTimelineClips = [singleInstanceFullSpanClip(frames: 600, fps: 60)]
        model.nleTimelinePrimaryFPS = 60

        let counter = CallCounter()
        let gate = Gate()
        let peaks = WaveformPeakResult(
            waveform: Array(repeating: Float(0.5), count: 600), duration: 10, pointsPerSecond: 60
        )
        let sourceTask = gatedSourceExtraction(counter: counter, gate: gate, peaks: peaks)
        model.waveformLoadTask = sourceTask
        model.nleActiveWaveformTaskProvenance = NLEWaveformTaskProvenance(
            requestID: model.waveformRequestID, sourceID: "source", cacheKey: key, kind: .primarySource
        )
        while await counter.count == 0 { await Task.yield() }
        model.transferPrimarySourceExtractionOwnershipForReuseIfNeeded(reason: "placeholder")
        let asset = AVURLAsset(url: makeTempFile("close_asset"))
        _ = model.attemptNLECompositionWaveformSourceReuse(
            reason: "composition_ready", sourceID: "nle_multisource_composition",
            compositionCacheKey: "composition-key", asset: asset,
            waveformRequestID: model.waveformRequestID
        )
        XCTAssertNotNil(model.nleSourceReuseTask)
        XCTAssertNotNil(model.nleRetainedSourceExtractionTask)

        model.closeCurrentVideo()
        XCTAssertNil(model.nleSourceReuseTask, "reuse task cancelled on close")
        XCTAssertNil(model.nleRetainedSourceExtractionTask, "retained extraction released on close")
        XCTAssertNil(model.nlePrimarySourceWaveformCacheKey, "primary source key cleared on close")
        XCTAssertNil(model.nleActiveWaveformTaskProvenance, "task provenance cleared on close")
        XCTAssertEqual(releasedTerminals, 1, "retained extraction released exactly once on close")

        await gate.open()
        let result = await sourceTask.value
        XCTAssertTrue(result.isCancelled, "the closed-away source extraction was cancelled")
    }

    // MARK: - F2 terminal exactly-once across cancel + late completion

    /// A project switch that cancels the reuse before its gated source resolves
    /// must emit exactly ONE terminal — claimed synchronously by
    /// `cancelInFlightNLESourceReuse`; the task's late completion recognizes the
    /// already-claimed terminal and does not emit a second (nor zero).
    @MainActor
    func testCancelBeforeSourceResolvesEmitsExactlyOneTerminal() async {
        var terminals = 0
        let model = ContentViewModel(previewMode: false, automationLogger: { event, _ in
            if event == "nle_multisource_waveform_source_reuse_superseded" { terminals += 1 }
        })
        model.nleSourceReuseEnabledOverride = true
        let key = "photo-library:test-\(UUID().uuidString)"
        model.nlePrimarySourceWaveformCacheKey = key
        model.nleTimelineClips = [singleInstanceFullSpanClip(frames: 600, fps: 60)]
        model.nleTimelinePrimaryFPS = 60

        let counter = CallCounter()
        let gate = Gate()
        let peaks = WaveformPeakResult(
            waveform: Array(repeating: Float(0.5), count: 600), duration: 10, pointsPerSecond: 60
        )
        let sourceTask = gatedSourceExtraction(counter: counter, gate: gate, peaks: peaks)
        model.waveformLoadTask = sourceTask
        model.nleActiveWaveformTaskProvenance = NLEWaveformTaskProvenance(
            requestID: model.waveformRequestID, sourceID: "source", cacheKey: key, kind: .primarySource
        )
        while await counter.count == 0 { await Task.yield() }
        model.transferPrimarySourceExtractionOwnershipForReuseIfNeeded(reason: "placeholder")
        let asset = AVURLAsset(url: makeTempFile("cancel_before"))
        _ = model.attemptNLECompositionWaveformSourceReuse(
            reason: "composition_ready", sourceID: "nle_multisource_composition",
            compositionCacheKey: "composition-key", asset: asset,
            waveformRequestID: model.waveformRequestID
        )
        // Capture the handle before the switch nils it, so the late completion is
        // awaited deterministically.
        let reuseHandle = model.nleSourceReuseTask
        model.cancelInFlightNLESourceReuse()   // project switch cancels mid-await
        await gate.open()
        await reuseHandle?.value

        XCTAssertEqual(terminals, 1, "exactly one terminal across synchronous cancel + late completion")
    }

    // MARK: - P1-1 legacy no-PPS source fails closed to a composition decode

    /// A legacy source whose peaks carry NO explicit `pointsPerSecond` must never
    /// be synthesized/published for NLE source reuse (reverse-inferring a density
    /// and stretching the array is knowingly-wrong timing). The reuse rejects with
    /// the fail-closed `missingSourceDensity` reason and falls back to a real
    /// composition decode: composition decode count ≥ 1, reuse publish 0.
    @MainActor
    func testLegacyNoPPSSourcePeaksRejectReuseAndFallBackToCompositionDecode() async {
        var reusePublishes = 0
        var compositionDecodeSchedules = 0
        var fallbackRejections: [String] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "nle_multisource_waveform_source_reused" { reusePublishes += 1 }
            if event == "waveform_load_started" { compositionDecodeSchedules += 1 }
            if event == "nle_multisource_waveform_source_reuse_fallback",
               case .string(let rejection)? = fields["rejection"] {
                fallbackRejections.append(rejection)
            }
        })
        model.nleSourceReuseEnabledOverride = true
        let key = "photo-library:test-\(UUID().uuidString)"
        model.nlePrimarySourceWaveformCacheKey = key
        model.nleTimelineClips = [singleInstanceFullSpanClip(frames: 600, fps: 60)]
        model.nleTimelinePrimaryFPS = 60

        let counter = CallCounter()
        let gate = Gate()
        // LEGACY source peaks: no carried pointsPerSecond (predates the metadata).
        let legacyPeaks = WaveformPeakResult(
            waveform: (0..<600).map { $0 < 300 ? Float(0.25) : Float(0.75) }, duration: 10
        )
        XCTAssertNil(legacyPeaks.pointsPerSecond, "fixture models a legacy no-density source")
        let sourceTask = gatedSourceExtraction(counter: counter, gate: gate, peaks: legacyPeaks)
        model.waveformLoadTask = sourceTask
        model.nleActiveWaveformTaskProvenance = NLEWaveformTaskProvenance(
            requestID: model.waveformRequestID, sourceID: "source", cacheKey: key, kind: .primarySource
        )
        while await counter.count == 0 { await Task.yield() }
        model.transferPrimarySourceExtractionOwnershipForReuseIfNeeded(reason: "placeholder")

        let asset = AVURLAsset(url: makeTempFile("legacy_nopps"))
        _ = model.attemptNLECompositionWaveformSourceReuse(
            reason: "composition_ready", sourceID: "nle_multisource_composition",
            compositionCacheKey: "composition-key", asset: asset,
            waveformRequestID: model.waveformRequestID
        )
        await gate.open()
        await model.nleSourceReuseTask?.value

        XCTAssertEqual(reusePublishes, 0, "a legacy no-PPS source must never publish reuse timing")
        XCTAssertGreaterThanOrEqual(compositionDecodeSchedules, 1, "reuse fell back to a real composition decode")
        XCTAssertTrue(
            fallbackRejections.contains(NLECompositionWaveformSynthesizer.Rejection.missingSourceDensity.rawValue),
            "the fallback reason is the fail-closed missing-density rejection, got \(fallbackRejections)"
        )
        let calls = await counter.count
        XCTAssertEqual(calls, 1, "the source still decoded exactly once")
        XCTAssertNil(model.nleRetainedSourceExtractionTask, "retained extraction released on the reject/fallback path")
    }

    // MARK: - P1-3 per-attempt terminal ownership across many gated late completions

    /// More than 17 reuse generations arm against one gated source extraction, each
    /// superseding the previous, then all late-complete at once. Each generation
    /// terminalizes EXACTLY once (no late completion reclaims a pruned generation to
    /// double-terminal or wrongly release the retained extraction), only the newest
    /// publishes, and the retained extraction is released exactly once.
    @MainActor
    func testManyGatedLateCompletionsTerminalizeExactlyOnceNewestPublishesDoubleReleaseZero() async {
        var supersededTerminals = 0
        var reusePublishes = 0
        var extractionReleases = 0
        let model = ContentViewModel(previewMode: false, automationLogger: { event, _ in
            if event == "nle_multisource_waveform_source_reuse_superseded" { supersededTerminals += 1 }
            if event == "nle_multisource_waveform_source_reused" { reusePublishes += 1 }
            if event == "nle_multisource_waveform_source_extraction_released" { extractionReleases += 1 }
        })
        model.nleSourceReuseEnabledOverride = true
        let key = "photo-library:test-\(UUID().uuidString)"
        model.nlePrimarySourceWaveformCacheKey = key
        model.nleTimelineClips = [singleInstanceFullSpanClip(frames: 600, fps: 60)]
        model.nleTimelinePrimaryFPS = 60

        let counter = CallCounter()
        let gate = Gate()
        let peaks = WaveformPeakResult(
            waveform: (0..<600).map { $0 < 300 ? Float(0.25) : Float(0.75) }, duration: 10, pointsPerSecond: 60
        )
        let sourceTask = gatedSourceExtraction(counter: counter, gate: gate, peaks: peaks)
        model.waveformLoadTask = sourceTask
        model.nleActiveWaveformTaskProvenance = NLEWaveformTaskProvenance(
            requestID: model.waveformRequestID, sourceID: "source", cacheKey: key, kind: .primarySource
        )
        while await counter.count == 0 { await Task.yield() }
        model.transferPrimarySourceExtractionOwnershipForReuseIfNeeded(reason: "placeholder")

        let asset = AVURLAsset(url: makeTempFile("many_supersede"))
        let attempts = 20   // > 17 gated late completions
        var handles: [Task<Void, Never>?] = []
        for _ in 0..<attempts {
            _ = model.attemptNLECompositionWaveformSourceReuse(
                reason: "composition_ready", sourceID: "nle_multisource_composition",
                compositionCacheKey: "composition-key", asset: asset,
                waveformRequestID: model.waveformRequestID
            )
            handles.append(model.nleSourceReuseTask)
        }
        // Each arm after the first synchronously superseded the previous active gen.
        XCTAssertEqual(supersededTerminals, attempts - 1, "one synchronous supersede terminal per arm")

        await gate.open()
        for handle in handles { await handle?.value }

        // Every generation terminalized exactly once: (attempts-1) superseded + 1
        // published. The old suffix(8) prune would let a very late completion of a
        // pruned generation reclaim a fresh terminal → an extra terminal here.
        XCTAssertEqual(supersededTerminals, attempts - 1,
                       "no extra terminal from a late completion reclaiming a pruned generation")
        XCTAssertEqual(reusePublishes, 1, "only the newest generation publishes — publish double 0")
        XCTAssertEqual(extractionReleases, 1, "retained extraction released exactly once — double release 0")
        XCTAssertFalse(model.waveformPeaks.isEmpty, "the surviving newest reuse published synthesized peaks")
        XCTAssertNil(model.nleRetainedSourceExtractionTask, "retained extraction consumed and released")
        XCTAssertTrue(model.nleSourceReuseTerminalLatches.isEmpty,
                      "all per-attempt latches retired after acknowledgement")
    }

    /// Identity-checked release (P1-3): a reuse that armed while it owned retained
    /// extraction *generation 3* must NOT, when it finalizes as a late winner,
    /// release the newer global retained extraction (*generation 5*) that a later
    /// transfer installed — it only releases the exact holder it captured.
    @MainActor
    func testLateWinnerNeverReleasesNewerRetainedExtractionItDoesNotOwn() {
        var extractionReleases = 0
        let model = ContentViewModel(previewMode: false, automationLogger: { event, _ in
            if event == "nle_multisource_waveform_source_extraction_released" { extractionReleases += 1 }
        })
        // A newer retained extraction (generation 5, keyB) is the current global one.
        let newerTask = Task<WaveformAsyncLoadResult, Never> {
            WaveformAsyncLoadResult(
                requestID: UUID(),
                waveform: WaveformPeakResult(waveform: [0.5], duration: 1, pointsPerSecond: 60),
                cache: .empty, elapsedMilliseconds: 0, isCancelled: false,
                cacheHit: false, cacheSource: "x"
            )
        }
        model.nleRetainedSourceExtractionTask = newerTask
        model.nleRetainedSourceExtractionCacheKey = "keyB"
        model.nleRetainedSourceExtractionGeneration = 5

        // A reuse that armed earlier owned retained generation 3 (since superseded by
        // 5) and now finalizes as a winner. Its identity check must refuse to touch
        // the newer retained extraction.
        let latch = NLEReuseTerminalLatch()
        model.nleSourceReuseGeneration = 9
        model.nleSourceReuseActiveGeneration = 9
        model.nleSourceReuseTerminalLatches[9] = latch
        let asset = AVURLAsset(url: makeTempFile("identity"))
        model.completeNLESourceReuse(
            generation: 9, reason: "late_winner", sourceID: "s", sourceKey: "keyA",
            compositionCacheKey: nil, asset: asset,
            capturedRequestID: model.waveformRequestID,
            capturedProjectSwitchGeneration: model.projectSwitchGeneration,
            durationHint: 10, videoFPS: 60,
            outcome: .cancelled(phase: "after_synthesis"), wasInFlight: false,
            reuseElapsedMilliseconds: 1, sourceAwaitElapsedMilliseconds: 1, synthesisElapsedMilliseconds: 0,
            terminalLatch: latch, capturedRetainedExtractionGeneration: 3
        )

        XCTAssertNotNil(model.nleRetainedSourceExtractionTask,
                        "the newer retained extraction (gen 5) must survive a late completion that owned gen 3")
        XCTAssertEqual(model.nleRetainedSourceExtractionGeneration, 5, "newer retained generation untouched")
        XCTAssertEqual(model.nleRetainedSourceExtractionCacheKey, "keyB")
        XCTAssertEqual(extractionReleases, 0, "no release of a retained extraction the attempt did not own")
        newerTask.cancel()
    }

    // MARK: - P1-1 synchronous cancel/supersede timing

    /// Pure P1-1 seam: a synchronous cancel/supersede winner derives real monotonic
    /// stage timing from a reuse attempt's raw snapshot. A finished stage reports its
    /// recorded elapsed; an in-progress stage reports `now − stageStart`; an unstarted
    /// stage reports `0` with `stageStarted == false`. Every field is nonnegative and
    /// each stage is `≤ endToEnd` (ordered). Deterministic — synthetic uptimes, no
    /// real clock.
    func testSynchronousReuseTimingIsNonnegativeOrderedAndStageAware() {
        // Exact binary-fraction uptimes give clean expected values here; the separate
        // decimal-boundary tests below prove the shared rounded conversion no longer
        // truncates. Reuse started at t=100; source-await finished (150 ms recorded); synthesis
        // started at 100.25 and is still running; "now" is 100.5 → 250 ms so far.
        let started = 100.0
        let finishedAwait = ContentViewModel.nleReuseSynchronousTiming(
            snapshot: NLEReuseTimingSnapshot(
                startedUptime: started,
                sourceAwaitStartedUptime: 100.125,
                sourceAwaitElapsedMilliseconds: 150,
                synthesisStartedUptime: 100.25,
                synthesisElapsedMilliseconds: nil
            ),
            nowUptime: 100.5
        )
        XCTAssertEqual(finishedAwait.endToEndElapsedMilliseconds, 500, "end-to-end = now − start")
        XCTAssertTrue(finishedAwait.sourceAwaitStageStarted)
        XCTAssertEqual(finishedAwait.sourceAwaitElapsedMilliseconds, 150, "finished stage reports its recorded elapsed")
        XCTAssertTrue(finishedAwait.synthesisStageStarted)
        XCTAssertEqual(finishedAwait.synthesisElapsedMilliseconds, 250, "in-progress synthesis = now − synthesisStart")
        // Nonnegative + ordered invariants.
        XCTAssertGreaterThanOrEqual(finishedAwait.sourceAwaitElapsedMilliseconds, 0)
        XCTAssertGreaterThanOrEqual(finishedAwait.synthesisElapsedMilliseconds, 0)
        XCTAssertLessThanOrEqual(finishedAwait.sourceAwaitElapsedMilliseconds, finishedAwait.endToEndElapsedMilliseconds)
        XCTAssertLessThanOrEqual(finishedAwait.synthesisElapsedMilliseconds, finishedAwait.endToEndElapsedMilliseconds)

        // A supersede that lands before source-await even started: both stages 0 and
        // explicitly not started (never a phantom nonzero timing).
        let unstarted = ContentViewModel.nleReuseSynchronousTiming(
            snapshot: NLEReuseTimingSnapshot(
                startedUptime: started,
                sourceAwaitStartedUptime: nil,
                sourceAwaitElapsedMilliseconds: nil,
                synthesisStartedUptime: nil,
                synthesisElapsedMilliseconds: nil
            ),
            nowUptime: 100.125
        )
        XCTAssertEqual(unstarted.endToEndElapsedMilliseconds, 125)
        XCTAssertFalse(unstarted.sourceAwaitStageStarted)
        XCTAssertEqual(unstarted.sourceAwaitElapsedMilliseconds, 0)
        XCTAssertFalse(unstarted.synthesisStageStarted)
        XCTAssertEqual(unstarted.synthesisElapsedMilliseconds, 0)
    }

    /// P2 timing: the single monotonic delta→ms conversion rounds to **nearest** and
    /// is finite/nonnegative. The decimal boundary `100.02 − 100.0 = 0.02 s` must log
    /// as 20 ms — the exact regression the old `Int(delta * 1000)` truncation dropped
    /// to 19 (the float product is `19.999…`), which prior revisions masked by choosing
    /// binary-fraction test inputs instead of fixing the conversion.
    func testMonotonicElapsedMillisecondsRoundsToNearestAndIsFiniteNonnegative() {
        // Decimal boundary: 0.02 s → 20 ms, not a truncated 19.
        XCTAssertEqual(
            ContentViewModel.monotonicElapsedMilliseconds(from: 100.0, to: 100.02), 20,
            "0.02 s rounds to 20 ms (truncation would drop the float 19.999… to 19)"
        )
        // More non-binary decimal boundaries.
        XCTAssertEqual(ContentViewModel.monotonicElapsedMilliseconds(from: 0, to: 0.1), 100)
        XCTAssertEqual(ContentViewModel.monotonicElapsedMilliseconds(from: 10.0, to: 10.037), 37)
        XCTAssertEqual(ContentViewModel.monotonicElapsedMilliseconds(from: 200.0, to: 200.29), 290)
        // Sub-millisecond: nearest rounding, not blanket floor-to-0.
        XCTAssertEqual(ContentViewModel.monotonicElapsedMilliseconds(from: 0, to: 0.0004), 0, "0.4 ms rounds down to 0")
        XCTAssertEqual(ContentViewModel.monotonicElapsedMilliseconds(from: 0, to: 0.0006), 1, "0.6 ms rounds up to 1")
        // Negative / reversed clock clamps to 0 — never a negative ms or a trap.
        XCTAssertEqual(ContentViewModel.monotonicElapsedMilliseconds(from: 100.0, to: 99.0), 0)
        XCTAssertEqual(ContentViewModel.monotonicElapsedMilliseconds(from: 100.0, to: 100.0), 0)
        // Non-finite deltas clamp to 0 instead of trapping the `Int()` conversion.
        XCTAssertEqual(ContentViewModel.monotonicElapsedMilliseconds(from: 0, to: .infinity), 0)
        XCTAssertEqual(ContentViewModel.monotonicElapsedMilliseconds(from: 0, to: .nan), 0)
        XCTAssertEqual(ContentViewModel.monotonicElapsedMilliseconds(from: -.infinity, to: .infinity), 0)
    }

    /// P2 timing saturation: a **finite positive** delta whose millisecond product
    /// leaves `Int` range saturates to `Int.max` instead of regressing to 0. The
    /// blocking defect was `delta == Double.greatestFiniteMagnitude`: `delta * 1000`
    /// overflows `Double` to `+∞`, the old `guard milliseconds.isFinite else { 0 }`
    /// returned 0, and a huge elapsed time regressed below a smaller one — breaking the
    /// saturating-monotonic contract. Bounding the delta before the multiply fixes it.
    func testMonotonicElapsedMillisecondsSaturatesFiniteOverflowToIntMax() {
        let maxConvertibleSeconds = Double(Int.max) / 1000

        // Large finite delta still inside Int-ms range: an exact, non-saturated result.
        XCTAssertEqual(
            ContentViewModel.monotonicElapsedMilliseconds(from: 0, to: 1_000_000_000_000),
            1_000_000_000_000_000,
            "1e12 s → 1e15 ms, well below Int.max, is reported exactly (no premature saturation)"
        )

        // Just below the conversion threshold: still a finite, in-range result (not
        // saturated, not 0) — the low side of the bound is exclusive.
        let justBelow = ContentViewModel.monotonicElapsedMilliseconds(
            from: 0, to: maxConvertibleSeconds.nextDown
        )
        XCTAssertLessThan(justBelow, .max, "delta just below the threshold stays a finite Int, not saturated")
        XCTAssertGreaterThan(justBelow, 0, "delta just below the threshold is a large positive ms count")

        // At the threshold and above saturate to Int.max.
        XCTAssertEqual(
            ContentViewModel.monotonicElapsedMilliseconds(from: 0, to: maxConvertibleSeconds), .max,
            "delta == Double(Int.max)/1000 saturates to Int.max (the bound is exclusive)"
        )
        XCTAssertEqual(
            ContentViewModel.monotonicElapsedMilliseconds(from: 0, to: Double(Int.max)), .max,
            "delta == Double(Int.max) s saturates to Int.max"
        )

        // The exact blocking case: a finite positive delta whose `* 1000` overflows
        // `Double` to `+∞` must saturate to Int.max, NOT regress to 0.
        XCTAssertTrue(
            (Double.greatestFiniteMagnitude * 1000).isInfinite,
            "precondition: greatestFiniteMagnitude * 1000 overflows Double to +∞"
        )
        XCTAssertEqual(
            ContentViewModel.monotonicElapsedMilliseconds(from: 0, to: .greatestFiniteMagnitude), .max,
            "finite positive delta whose *1000 overflows to +∞ saturates to Int.max, not 0"
        )

        // Saturating monotonicity: over a strictly increasing finite-positive delta
        // sequence that crosses into the overflow region, the result never decreases
        // and the overflowed tail is pinned at Int.max.
        let increasingDeltas: [TimeInterval] = [
            0.02, 1, 1_000, 1_000_000, 1_000_000_000, 1_000_000_000_000,
            maxConvertibleSeconds.nextDown, maxConvertibleSeconds, Double(Int.max),
            .greatestFiniteMagnitude
        ]
        var previous = Int.min
        for delta in increasingDeltas {
            let result = ContentViewModel.monotonicElapsedMilliseconds(from: 0, to: delta)
            XCTAssertGreaterThanOrEqual(
                result, previous,
                "monotonic: result must not decrease as a finite positive delta grows (delta=\(delta))"
            )
            previous = result
        }
        XCTAssertEqual(previous, .max, "the overflow tail saturates at Int.max")
    }

    /// P2 timing through the synchronous-winner seam: a recorded (finished) stage, an
    /// in-progress stage and the end-to-end envelope all round to nearest, stay
    /// nonnegative and remain ordered (each stage ≤ end-to-end) for **decimal**
    /// (non-binary) uptimes the old truncation would have skewed low.
    func testSynchronousReuseTimingRoundsDecimalStagesAndStaysOrdered() {
        let timing = ContentViewModel.nleReuseSynchronousTiming(
            snapshot: NLEReuseTimingSnapshot(
                startedUptime: 100.0,
                sourceAwaitStartedUptime: 100.0,
                sourceAwaitElapsedMilliseconds: 8,   // recorded (finished) stage
                synthesisStartedUptime: 100.008,     // in-progress
                synthesisElapsedMilliseconds: nil
            ),
            nowUptime: 100.02
        )
        // 0.02 s end-to-end → 20 ms rounded (truncation would log 19).
        XCTAssertEqual(timing.endToEndElapsedMilliseconds, 20, "0.02 s → 20 ms rounded, not a truncated 19")
        XCTAssertTrue(timing.sourceAwaitStageStarted)
        XCTAssertEqual(timing.sourceAwaitElapsedMilliseconds, 8, "finished stage reports its recorded 8 ms")
        XCTAssertTrue(timing.synthesisStageStarted)
        // 100.02 − 100.008 = 0.012 s → 12 ms rounded (truncation would log 11).
        XCTAssertEqual(timing.synthesisElapsedMilliseconds, 12, "in-progress synthesis 0.012 s → 12 ms rounded, not 11")
        XCTAssertGreaterThanOrEqual(timing.sourceAwaitElapsedMilliseconds, 0)
        XCTAssertGreaterThanOrEqual(timing.synthesisElapsedMilliseconds, 0)
        XCTAssertLessThanOrEqual(timing.sourceAwaitElapsedMilliseconds, timing.endToEndElapsedMilliseconds)
        XCTAssertLessThanOrEqual(timing.synthesisElapsedMilliseconds, timing.endToEndElapsedMilliseconds)
    }

    /// Production supersede path: arming a second reuse synchronously supersedes the
    /// first active generation and emits EXACTLY one superseded terminal that now
    /// carries the first attempt's real monotonic timing (nonnegative, ordered, with
    /// explicit stage-started flags) rather than a dropped 0 — the P1-1 defect where
    /// the synchronous winner logged no `source_await_elapsed_ms` /
    /// `synthesis_elapsed_ms` / `end_to_end_elapsed_ms`.
    @MainActor
    func testSynchronousSupersedeTerminalCarriesRealAttemptTiming() async throws {
        var supersededFields: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "nle_multisource_waveform_source_reuse_superseded" { supersededFields.append(fields) }
        })
        model.nleSourceReuseEnabledOverride = true
        let key = "photo-library:timing-\(UUID().uuidString)"
        model.nlePrimarySourceWaveformCacheKey = key
        model.nleTimelineClips = [singleInstanceFullSpanClip(frames: 600, fps: 60)]
        model.nleTimelinePrimaryFPS = 60

        let counter = CallCounter()
        let gate = Gate()
        let peaks = WaveformPeakResult(
            waveform: (0..<600).map { $0 < 300 ? Float(0.25) : Float(0.75) }, duration: 10, pointsPerSecond: 60
        )
        let sourceTask = gatedSourceExtraction(counter: counter, gate: gate, peaks: peaks)
        model.waveformLoadTask = sourceTask
        model.nleActiveWaveformTaskProvenance = NLEWaveformTaskProvenance(
            requestID: model.waveformRequestID, sourceID: "source", cacheKey: key, kind: .primarySource
        )
        while await counter.count == 0 { await Task.yield() }
        model.transferPrimarySourceExtractionOwnershipForReuseIfNeeded(reason: "placeholder")

        let asset = AVURLAsset(url: makeTempFile("timing_supersede"))
        _ = model.attemptNLECompositionWaveformSourceReuse(
            reason: "composition_ready", sourceID: "nle_multisource_composition",
            compositionCacheKey: "composition-key", asset: asset,
            waveformRequestID: model.waveformRequestID
        )
        let firstHandle = model.nleSourceReuseTask
        // Let real wall-clock advance so the superseded attempt's end-to-end is a
        // genuine nonzero monotonic value, never a hardcoded 0.
        try? await Task.sleep(nanoseconds: 4_000_000)
        _ = model.attemptNLECompositionWaveformSourceReuse(
            reason: "composition_ready", sourceID: "nle_multisource_composition",
            compositionCacheKey: "composition-key", asset: asset,
            waveformRequestID: model.waveformRequestID
        )
        let secondHandle = model.nleSourceReuseTask

        XCTAssertEqual(supersededFields.count, 1, "exactly one synchronous supersede terminal for the first generation")
        let fields = try XCTUnwrap(supersededFields.first)
        func intField(_ name: String) -> Int? {
            if case .int(let value)? = fields[name] { return value }
            return nil
        }
        func boolField(_ name: String) -> Bool? {
            if case .bool(let value)? = fields[name] { return value }
            return nil
        }
        let endToEnd = try XCTUnwrap(intField("end_to_end_elapsed_ms"), "terminal carries end_to_end_elapsed_ms")
        let sourceAwait = try XCTUnwrap(intField("source_await_elapsed_ms"), "terminal carries source_await_elapsed_ms")
        let synthesis = try XCTUnwrap(intField("synthesis_elapsed_ms"), "terminal carries synthesis_elapsed_ms")
        XCTAssertNotNil(boolField("source_await_stage_started"), "terminal carries source_await_stage_started")
        XCTAssertNotNil(boolField("synthesis_stage_started"), "terminal carries synthesis_stage_started")
        XCTAssertGreaterThan(endToEnd, 0, "real monotonic end-to-end, not a dropped 0")
        XCTAssertGreaterThanOrEqual(sourceAwait, 0)
        XCTAssertGreaterThanOrEqual(synthesis, 0)
        XCTAssertLessThanOrEqual(sourceAwait, endToEnd, "source-await is bounded by end-to-end (ordered)")
        XCTAssertLessThanOrEqual(synthesis, endToEnd, "synthesis is bounded by end-to-end (ordered)")
        // A synthesis that never started must not report a phantom nonzero time.
        if boolField("synthesis_stage_started") == false {
            XCTAssertEqual(synthesis, 0, "unstarted synthesis reports 0")
        }

        await gate.open()
        await firstHandle?.value
        await secondHandle?.value
    }

    // MARK: - F8/F10 persistent disk cache (172 800 peaks, PPS header validity)

    func testDiskCachePersistsCanonical172800SourcePeaksWithExplicitPPS() throws {
        let key = "disk-172800-\(UUID().uuidString)"
        let url = try XCTUnwrap(WaveformAsyncLoader.diskCacheFileURLForTesting(forKey: key))
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertGreaterThanOrEqual(
            WaveformAsyncLoader.diskCacheMaximumPeakCountForTesting, 172_800,
            "the disk cache cap must admit a 30-min 96 pps source (F10)"
        )
        let result = WaveformPeakResult(
            waveform: [Float](repeating: 0.5, count: 172_800), duration: 1800, pointsPerSecond: 96
        )
        WaveformAsyncLoader.storeDiskPeaksForTesting(result, forKey: key)
        let loaded = WaveformAsyncLoader.loadDiskPeaksForTesting(forKey: key)
        XCTAssertEqual(loaded?.waveform.count, 172_800, "canonical long source persists across restart")
        XCTAssertEqual(loaded?.pointsPerSecond, 96, "explicit density round-trips")
        XCTAssertEqual(loaded?.duration ?? 0, 1800, accuracy: 0.001)
    }

    func testDiskCacheLegacyMissingPPSStillLoads() throws {
        let key = "disk-legacy-\(UUID().uuidString)"
        let url = try XCTUnwrap(WaveformAsyncLoader.diskCacheFileURLForTesting(forKey: key))
        defer { try? FileManager.default.removeItem(at: url) }
        // No carried density (legacy writer). duration 0.06 s, 6 peaks -> 100 pps.
        let result = WaveformPeakResult(waveform: [0.1, 0.2, 0.3, 0.4, 0.5, 0.6], duration: 0.06)
        WaveformAsyncLoader.storeDiskPeaksForTesting(result, forKey: key)
        let loaded = WaveformAsyncLoader.loadDiskPeaksForTesting(forKey: key)
        XCTAssertEqual(loaded?.waveform.count, 6, "legacy no-density file still loads")
        XCTAssertNil(loaded?.pointsPerSecond, "legacy density resolves to nil")
    }

    func testDiskCacheNewPPSRoundTrips() throws {
        let key = "disk-pps-\(UUID().uuidString)"
        let url = try XCTUnwrap(WaveformAsyncLoader.diskCacheFileURLForTesting(forKey: key))
        defer { try? FileManager.default.removeItem(at: url) }
        let count = 480
        let result = WaveformPeakResult(
            waveform: (0..<count).map { Float($0 % 5) / 5.0 }, duration: 5, pointsPerSecond: 96
        )
        WaveformAsyncLoader.storeDiskPeaksForTesting(result, forKey: key)
        let loaded = WaveformAsyncLoader.loadDiskPeaksForTesting(forKey: key)
        XCTAssertEqual(loaded?.pointsPerSecond, 96)
        XCTAssertEqual(loaded?.waveform.count, count)
    }

    func testDiskCacheIncoherentPPSHeaderIsRejected() throws {
        let key = "disk-incoherent-\(UUID().uuidString)"
        let url = try XCTUnwrap(WaveformAsyncLoader.diskCacheFileURLForTesting(forKey: key))
        defer { try? FileManager.default.removeItem(at: url) }
        // 100 peaks over 5 s claiming 96 pps (expected ~480) — density disagrees
        // with the peak count, so the loader rejects it as corrupt (F8 coherence).
        let result = WaveformPeakResult(
            waveform: Array(repeating: Float(0.5), count: 100), duration: 5, pointsPerSecond: 96
        )
        WaveformAsyncLoader.storeDiskPeaksForTesting(result, forKey: key)
        XCTAssertNil(
            WaveformAsyncLoader.loadDiskPeaksForTesting(forKey: key),
            "an incoherent density header must be rejected, not trusted"
        )
    }

    func testDiskCacheBitCorruptionIsRejected() throws {
        let key = "disk-corrupt-\(UUID().uuidString)"
        let url = try XCTUnwrap(WaveformAsyncLoader.diskCacheFileURLForTesting(forKey: key))
        defer { try? FileManager.default.removeItem(at: url) }
        let result = WaveformPeakResult(
            waveform: (0..<480).map { Float($0) / 480.0 }, duration: 5, pointsPerSecond: 96
        )
        WaveformAsyncLoader.storeDiskPeaksForTesting(result, forKey: key)
        XCTAssertNotNil(WaveformAsyncLoader.loadDiskPeaksForTesting(forKey: key), "valid file loads first")
        // Overwrite the magic/header bytes with garbage.
        try Data(repeating: 0xFF, count: 128).write(to: url)
        XCTAssertNil(
            WaveformAsyncLoader.loadDiskPeaksForTesting(forKey: key),
            "a corrupted file is rejected, never crashes or returns garbage peaks"
        )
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
