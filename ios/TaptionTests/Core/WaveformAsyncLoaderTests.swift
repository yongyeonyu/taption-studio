import AVFoundation
import XCTest
@testable import Taption

@MainActor
final class WaveformAsyncLoaderTests: XCTestCase {
    func testDetachedLoaderBuildsCacheWithInjectedExtractor() async {
        let request = WaveformAsyncLoadRequest(
            requestID: UUID(),
            url: URL(fileURLWithPath: "/tmp/large.mov"),
            sourceID: "large.mov",
            durationHint: 4,
            fps: 29.97
        )

        let task = WaveformAsyncLoader.load(request: request) { _ in
            try? await Task.sleep(nanoseconds: 5_000_000)
            return WaveformPeakResult(waveform: [0, 0.5, 1, 0.25], duration: 4)
        }
        let result = await task.value

        XCTAssertFalse(result.isCancelled)
        XCTAssertEqual(result.requestID, request.requestID)
        XCTAssertEqual(result.waveform.waveform, [0, 0.5, 1, 0.25])
        XCTAssertEqual(result.cache.descriptor.sourceID, "large.mov")
        XCTAssertEqual(result.cache.descriptor.duration, 4, accuracy: 0.0001)
        XCTAssertEqual(result.cache.descriptor.fps, FrameClockSync.normalizeFPS(29.97), accuracy: 0.0001)
        XCTAssertFalse(result.cache.isEmpty)
    }

    func testCancelledLoaderReturnsCancelledResultWithoutCache() async {
        let request = WaveformAsyncLoadRequest(
            requestID: UUID(),
            url: URL(fileURLWithPath: "/tmp/cancel.mov"),
            sourceID: "cancel.mov",
            durationHint: 10,
            fps: 30
        )

        let task = WaveformAsyncLoader.load(request: request) { _ in
            try? await Task.sleep(nanoseconds: 50_000_000)
            return WaveformPeakResult(waveform: [1, 1, 1], duration: 10)
        }
        task.cancel()
        let result = await task.value

        XCTAssertTrue(result.isCancelled)
        XCTAssertEqual(result.requestID, request.requestID)
        XCTAssertTrue(result.cache.isEmpty)
        XCTAssertEqual(result.waveform.waveform, [])
    }

    func testDetachedLoaderReusesMemoizedWaveformForSameFile() async throws {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("mp4")
        try Data("waveform-cache".utf8).write(to: tempURL)
        defer {
            try? FileManager.default.removeItem(at: tempURL)
        }

        let counter = InvocationCounter()
        let firstRequest = WaveformAsyncLoadRequest(
            requestID: UUID(),
            url: tempURL,
            sourceID: tempURL.lastPathComponent,
            durationHint: 4,
            fps: 30
        )
        let secondRequest = WaveformAsyncLoadRequest(
            requestID: UUID(),
            url: tempURL,
            sourceID: tempURL.lastPathComponent,
            durationHint: 4,
            fps: 30
        )

        let first = await WaveformAsyncLoader.load(request: firstRequest) { _ in
            await counter.increment()
            return WaveformPeakResult(waveform: [0.1, 0.9, 0.2], duration: 4)
        }.value
        let second = await WaveformAsyncLoader.load(request: secondRequest) { _ in
            await counter.increment()
            return WaveformPeakResult(waveform: [0.3, 0.7, 0.4], duration: 4)
        }.value

        let invocationCount = await counter.currentValue()
        XCTAssertEqual(invocationCount, 1)
        XCTAssertEqual(first.waveform.waveform, [0.1, 0.9, 0.2])
        XCTAssertFalse(first.cacheHit)
        XCTAssertEqual(first.cacheSource, "extracted")
        XCTAssertTrue(first.cacheDiagnostics.memoryCacheMiss)
        XCTAssertTrue(first.cacheDiagnostics.diskCacheMiss)
        XCTAssertGreaterThan(first.cacheDiagnostics.diskWriteBytes, 0)
        XCTAssertTrue(first.cacheDiagnostics.persistenceWriteOwner)
        XCTAssertTrue(first.cacheDiagnostics.memoryResultStored)
        XCTAssertTrue(first.cacheDiagnostics.diskResultStored)
        XCTAssertEqual(
            first.cacheDiagnostics.automationFields()[
                "completed_result_stored"
            ],
            .bool(true)
        )
        XCTAssertGreaterThanOrEqual(
            first.cacheDiagnostics.inFlightExtractionCount,
            1
        )
        XCTAssertFalse(first.cacheDiagnostics.cacheWorkMainThread)
        XCTAssertTrue(first.cacheDiagnostics.cacheWorkMeasured)
        XCTAssertEqual(second.waveform.waveform, [0.1, 0.9, 0.2])
        XCTAssertTrue(second.cacheHit)
        XCTAssertEqual(second.cacheSource, "memory")
        XCTAssertTrue(second.cacheDiagnostics.memoryCacheHit)
        XCTAssertGreaterThan(second.cacheDiagnostics.memoryResidentBytes, 0)
        XCTAssertGreaterThan(second.cacheDiagnostics.memoryEntryCount, 0)
        XCTAssertFalse(second.cacheDiagnostics.cacheWorkMainThread)
        XCTAssertTrue(second.cacheDiagnostics.cacheWorkMeasured)
        XCTAssertEqual(second.cache.descriptor.sourceID, tempURL.lastPathComponent)
        XCTAssertFalse(first.cacheDiagnostics.staleResultRejected)
        XCTAssertFalse(second.cacheDiagnostics.staleResultRejected)
    }

    func testDetachedLoaderReusesPersistedWaveformAfterMemoryCacheReset() async throws {
        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting()
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("mp4")
        try Data("waveform-disk-cache".utf8).write(to: tempURL)
        defer {
            try? FileManager.default.removeItem(at: tempURL)
        }

        let counter = InvocationCounter()
        let firstRequest = WaveformAsyncLoadRequest(
            requestID: UUID(),
            url: tempURL,
            sourceID: tempURL.lastPathComponent,
            durationHint: 4,
            fps: 30
        )
        let secondRequest = WaveformAsyncLoadRequest(
            requestID: UUID(),
            url: tempURL,
            sourceID: tempURL.lastPathComponent,
            durationHint: 4,
            fps: 30
        )

        let first = await WaveformAsyncLoader.load(request: firstRequest) { _ in
            await counter.increment()
            return WaveformPeakResult(waveform: [0.1, 0.9, 0.2], duration: 4)
        }.value
        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting(includeDisk: false)
        let second = await WaveformAsyncLoader.load(request: secondRequest) { _ in
            await counter.increment()
            return WaveformPeakResult(waveform: [0.3, 0.7, 0.4], duration: 4)
        }.value

        let invocationCount = await counter.currentValue()
        XCTAssertEqual(invocationCount, 1)
        XCTAssertEqual(first.waveform.waveform, [0.1, 0.9, 0.2])
        XCTAssertFalse(first.cacheHit)
        XCTAssertEqual(first.cacheSource, "extracted")
        XCTAssertEqual(second.waveform.waveform, [0.1, 0.9, 0.2])
        XCTAssertTrue(second.cacheHit)
        XCTAssertEqual(second.cacheSource, "disk")
        XCTAssertTrue(second.cacheDiagnostics.memoryCacheMiss)
        XCTAssertTrue(second.cacheDiagnostics.diskCacheHit)
        XCTAssertGreaterThan(second.cacheDiagnostics.diskReadBytes, 0)
        XCTAssertFalse(second.cacheDiagnostics.cacheWorkMainThread)
        XCTAssertEqual(
            second.cacheDiagnostics.automationFields()[
                "completed_result_stored"
            ],
            .bool(false)
        )

        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting()
    }

    func testDetachedLoaderSharesInflightWaveformExtractionForSameFile() async throws {
        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting()
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("mp4")
        try Data("waveform-inflight-cache".utf8).write(to: tempURL)
        defer {
            try? FileManager.default.removeItem(at: tempURL)
        }

        let counter = InvocationCounter()
        let pause = AsyncPause()
        let firstRequest = WaveformAsyncLoadRequest(
            requestID: UUID(),
            url: tempURL,
            sourceID: tempURL.lastPathComponent,
            durationHint: 4,
            fps: 30
        )
        let secondRequest = WaveformAsyncLoadRequest(
            requestID: UUID(),
            url: tempURL,
            sourceID: tempURL.lastPathComponent,
            durationHint: 4,
            fps: 30
        )

        let firstTask = WaveformAsyncLoader.load(request: firstRequest) { _ in
            await counter.increment()
            await pause.wait()
            return WaveformPeakResult(waveform: [0.2, 0.8, 0.4], duration: 4)
        }
        while true {
            let startedCount = await counter.currentValue()
            let waiterCount = await pause.waiterCount()
            if startedCount >= 1, waiterCount >= 1 {
                break
            }
            await Task.yield()
        }

        let secondTask = WaveformAsyncLoader.load(request: secondRequest) { _ in
            await counter.increment()
            await pause.wait()
            return WaveformPeakResult(waveform: [0.9, 0.1, 0.7], duration: 4)
        }

        while await WaveformAsyncPeakMemoizer.shared
            .inFlightWaiterCountForTesting() < 2 {
            await Task.yield()
        }
        await pause.resume()

        let first = await firstTask.value
        let second = await secondTask.value

        let invocationCount = await counter.currentValue()
        XCTAssertEqual(invocationCount, 1)
        XCTAssertEqual(first.waveform.waveform, second.waveform.waveform)
        XCTAssertEqual(first.cache.descriptor.sourceID, tempURL.lastPathComponent)
        XCTAssertEqual(second.cache.descriptor.sourceID, tempURL.lastPathComponent)
        XCTAssertGreaterThanOrEqual(
            max(
                first.cacheDiagnostics.inFlightExtractionCount,
                second.cacheDiagnostics.inFlightExtractionCount
            ),
            1
        )
        XCTAssertEqual(
            [first, second].filter {
                $0.cacheDiagnostics.persistenceWriteOwner
            }.count,
            1
        )
        XCTAssertEqual(
            [first, second].filter {
                $0.cacheDiagnostics.memoryResultStored
            }.count,
            1
        )
        XCTAssertEqual(
            [first, second].filter {
                $0.cacheDiagnostics.diskResultStored
            }.count,
            1
        )
        XCTAssertEqual(
            first.cacheDiagnostics.sharedExtractionID,
            second.cacheDiagnostics.sharedExtractionID
        )
        XCTAssertFalse(first.cacheDiagnostics.sharedExtractionID.isEmpty)
    }

    func testCancelledJoinedWaiterReturnsBeforeSharedExtractionCompletes() async throws {
        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting()
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("mp4")
        try Data("waveform-prompt-cancel".utf8).write(to: tempURL)
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let counter = InvocationCounter()
        let pause = AsyncPause()
        let firstRequest = WaveformAsyncLoadRequest(
            requestID: UUID(),
            url: tempURL,
            sourceID: tempURL.lastPathComponent,
            durationHint: 4,
            fps: 30
        )
        let secondRequest = WaveformAsyncLoadRequest(
            requestID: UUID(),
            url: tempURL,
            sourceID: tempURL.lastPathComponent,
            durationHint: 4,
            fps: 30
        )
        let extractor: @Sendable (URL) async -> WaveformPeakResult = { _ in
            await counter.increment()
            await pause.wait()
            return WaveformPeakResult(
                waveform: [0.2, 0.8, 0.4],
                duration: 4
            )
        }

        let firstTask = WaveformAsyncLoader.load(
            request: firstRequest,
            extractor: extractor
        )
        while await pause.waiterCount() < 1 {
            await Task.yield()
        }
        let secondTask = WaveformAsyncLoader.load(
            request: secondRequest,
            extractor: extractor
        )
        while await WaveformAsyncPeakMemoizer.shared
            .inFlightWaiterCountForTesting() < 2 {
            await Task.yield()
        }

        let firstResultBox = AsyncWaveformResultBox()
        let firstCompleted = expectation(
            description: "cancelled waiter completes promptly"
        )
        Task {
            await firstResultBox.set(await firstTask.value)
            firstCompleted.fulfill()
        }
        firstTask.cancel()
        await fulfillment(of: [firstCompleted], timeout: 1)

        let first = await firstResultBox.value()
        let invocationCountBeforeRelease = await counter.currentValue()
        let remainingWaiterCount = await WaveformAsyncPeakMemoizer.shared
            .inFlightWaiterCountForTesting()
        XCTAssertTrue(try XCTUnwrap(first).isCancelled)
        XCTAssertEqual(invocationCountBeforeRelease, 1)
        XCTAssertEqual(remainingWaiterCount, 1)

        await pause.resume()
        let second = await secondTask.value
        XCTAssertFalse(second.isCancelled)
        XCTAssertEqual(second.waveform.waveform, [0.2, 0.8, 0.4])
        XCTAssertTrue(second.cacheDiagnostics.persistenceWriteOwner)
    }

    func testPurgedExtractionReturnsStaleRejectionWithoutStorage() async throws {
        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting()
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("mp4")
        try Data("waveform-purge-stale".utf8).write(to: tempURL)
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let counter = InvocationCounter()
        let pause = AsyncPause()
        let request = WaveformAsyncLoadRequest(
            requestID: UUID(),
            url: tempURL,
            sourceID: tempURL.lastPathComponent,
            durationHint: 4,
            fps: 30
        )
        let task = WaveformAsyncLoader.load(request: request) { _ in
            await counter.increment()
            await pause.wait()
            return WaveformPeakResult(
                waveform: [0.9, 0.9, 0.9],
                duration: 4
            )
        }
        while await pause.waiterCount() < 1 {
            await Task.yield()
        }

        let staleResultBox = AsyncWaveformResultBox()
        let staleCompleted = expectation(
            description: "purge rejects a non-cooperative extraction promptly"
        )
        Task {
            await staleResultBox.set(await task.value)
            staleCompleted.fulfill()
        }
        await WaveformAsyncLoader.purgeMemoryCaches()
        await fulfillment(of: [staleCompleted], timeout: 1)
        let staleBoxValue = await staleResultBox.value()
        let stale = try XCTUnwrap(staleBoxValue)

        XCTAssertTrue(stale.isCancelled)
        XCTAssertEqual(stale.cacheSource, "stale_rejected")
        XCTAssertTrue(stale.cacheDiagnostics.staleResultRejected)
        XCTAssertFalse(stale.cacheDiagnostics.persistenceWriteOwner)
        XCTAssertFalse(stale.cacheDiagnostics.memoryResultStored)
        XCTAssertFalse(stale.cacheDiagnostics.diskResultStored)

        await pause.resume()
        let retry = await WaveformAsyncLoader.load(request: request) { _ in
            await counter.increment()
            return WaveformPeakResult(
                waveform: [0.1, 0.7, 0.3],
                duration: 4
            )
        }.value
        let invocationCount = await counter.currentValue()
        XCTAssertFalse(retry.isCancelled)
        XCTAssertEqual(retry.waveform.waveform, [0.1, 0.7, 0.3])
        XCTAssertEqual(invocationCount, 2)
    }

    func testPurgeGivesEverySharedWaiterOneStaleVerdict() async throws {
        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting()
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("mp4")
        try Data("waveform-shared-purge".utf8).write(to: tempURL)
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let pause = AsyncPause()
        let counter = InvocationCounter()
        let extractor: @Sendable (URL) async -> WaveformPeakResult = { _ in
            await counter.increment()
            await pause.wait()
            return WaveformPeakResult(waveform: [0.4, 0.8], duration: 4)
        }
        func request() -> WaveformAsyncLoadRequest {
            WaveformAsyncLoadRequest(
                requestID: UUID(),
                url: tempURL,
                sourceID: tempURL.lastPathComponent,
                durationHint: 4,
                fps: 30
            )
        }
        let firstTask = WaveformAsyncLoader.load(
            request: request(),
            extractor: extractor
        )
        while await pause.waiterCount() < 1 {
            await Task.yield()
        }
        let secondTask = WaveformAsyncLoader.load(
            request: request(),
            extractor: extractor
        )
        while await WaveformAsyncPeakMemoizer.shared
            .inFlightWaiterCountForTesting() < 2 {
            await Task.yield()
        }

        await WaveformAsyncLoader.purgeMemoryCaches()
        let first = await firstTask.value
        let second = await secondTask.value

        XCTAssertTrue(first.isCancelled)
        XCTAssertTrue(second.isCancelled)
        XCTAssertEqual(first.cacheSource, "stale_rejected")
        XCTAssertEqual(second.cacheSource, "stale_rejected")
        XCTAssertEqual(
            first.cacheDiagnostics.sharedExtractionID,
            second.cacheDiagnostics.sharedExtractionID
        )
        XCTAssertFalse(first.cacheDiagnostics.sharedExtractionID.isEmpty)
        XCTAssertFalse(first.cacheDiagnostics.persistenceWriteOwner)
        XCTAssertFalse(second.cacheDiagnostics.persistenceWriteOwner)
        let invocationCount = await counter.currentValue()
        XCTAssertEqual(invocationCount, 1)

        await pause.resume()
    }

    func testSharedProgressFollowsActiveWaitersAfterCreatorCancels() async {
        let memoizer = WaveformAsyncPeakMemoizer { 1_024 }
        let pause = AsyncPause()
        let emitter = SharedProgressEmitter()
        let firstRecorder = SynchronousProgressRecorder()
        let secondRecorder = SynchronousProgressRecorder()
        let first = await memoizer.extractionTask(
            for: "progress-fanout",
            progressHandler: { _ in firstRecorder.recordWaveform() },
            progressFractionHandler: { _ in
                firstRecorder.recordFraction()
            }
        ) { progress, fraction in
            guard let progress else {
                XCTFail("progressive extraction must receive a handler")
                return WaveformPeakResult(waveform: [], duration: 1)
            }
            await emitter.install(progress: progress, fraction: fraction)
            await pause.wait()
            return WaveformPeakResult(waveform: [0.5], duration: 1)
        }
        while !(await emitter.isReady()) {
            await Task.yield()
        }
        let second = await memoizer.extractionTask(
            for: "progress-fanout",
            progressHandler: { _ in secondRecorder.recordWaveform() },
            progressFractionHandler: { _ in
                secondRecorder.recordFraction()
            }
        ) { _, _ in
            XCTFail("joined waiter must not create another extraction")
            return WaveformPeakResult(waveform: [1], duration: 1)
        }

        await memoizer.cancelWaiter(for: first)
        await emitter.emit()
        while secondRecorder.waveformCount < 1
                || secondRecorder.fractionCount < 1 {
            await Task.yield()
        }

        XCTAssertEqual(firstRecorder.waveformCount, 0)
        XCTAssertEqual(firstRecorder.fractionCount, 0)
        XCTAssertEqual(secondRecorder.waveformCount, 1)
        XCTAssertEqual(secondRecorder.fractionCount, 1)

        await memoizer.cancelWaiter(for: second)
        await pause.resume()
    }

    func testSharedProgressStaysOrderedWhenExtractionReturnsImmediately() async {
        let memoizer = WaveformAsyncPeakMemoizer { 1_024 }
        let recorder = OrderedProgressRecorder()
        let shared = await memoizer.extractionTask(
            for: "ordered-progress-\(UUID().uuidString)",
            progressHandler: { waveform in
                recorder.recordWaveformCount(waveform.waveform.count)
            },
            progressFractionHandler: recorder.recordFraction
        ) { progress, fraction in
            guard let progress else {
                XCTFail("progressive extraction must receive a handler")
                return WaveformPeakResult(waveform: [], duration: 1)
            }
            for step in 1...9 {
                progress(
                    WaveformPeakResult(
                        waveform: [Float](repeating: 0.5, count: step),
                        duration: 1
                    )
                )
                fraction(Double(step) / 10)
            }
            return WaveformPeakResult(waveform: [0.5], duration: 1)
        }

        _ = await shared.task.value

        XCTAssertEqual(recorder.waveformCounts, Array(1...9))
        XCTAssertEqual(
            recorder.fractions,
            (1...9).map { Double($0) / 10 }
        )
        await memoizer.cancelWaiter(for: shared)
    }

    func testSharedExtractionPreservesNilHeavyProgressForParallelDecode() async {
        let memoizer = WaveformAsyncPeakMemoizer { 1_024 }
        let recorder = OptionalProgressHandlerRecorder()
        let shared = await memoizer.extractionTask(
            for: "parallel-progress-eligibility-\(UUID().uuidString)",
            progressHandler: nil,
            progressFractionHandler: { _ in }
        ) { progress, _ in
            recorder.record(progress == nil)
            return WaveformPeakResult(waveform: [0.5], duration: 1)
        }

        _ = await shared.task.value

        XCTAssertTrue(recorder.sawNilHandler)
    }

    func testRelayCancellationCannotOwnSharedPersistence() async throws {
        let memoizer = WaveformAsyncPeakMemoizer { 1_024 }
        let pause = AsyncPause()
        let key = "relay-owner-race-\(UUID().uuidString)"
        let diskURL = try XCTUnwrap(
            WaveformPeakDiskCache.files.fileURL(for: key)
        )
        defer { try? FileManager.default.removeItem(at: diskURL) }
        let first = await memoizer.extractionTask(for: key) {
            await pause.wait()
            return WaveformPeakResult(waveform: [0.2, 0.8], duration: 1)
        }
        while await pause.waiterCount() < 1 {
            await Task.yield()
        }
        let second = await memoizer.extractionTask(for: key) {
            XCTFail("joined waiter must not start another extraction")
            return WaveformPeakResult(waveform: [1], duration: 1)
        }

        // Reproduce the exact production ordering: the cancellation handler
        // removes the relay waiter before the loader can re-enter the actor to
        // remove its waiter-set entry.
        await memoizer.cancelCompletionRelayWaiterForTesting(for: first)
        await pause.resume()
        _ = await first.task.value
        let persistenceOwner = await memoizer
            .persistenceOwnerWaiterIDForTesting(for: second)
        let stored = await memoizer.result(for: key)

        XCTAssertEqual(persistenceOwner, second.waiterID)
        XCTAssertNotNil(stored)
    }

    func testPurgeEpochRejectsLateDiskPromotion() async {
        let memoizer = WaveformAsyncPeakMemoizer { 1_024 }
        let lookup = await memoizer.lookup(for: "late-disk-promotion")

        await memoizer.shedMemory(.purgeAll)
        let promotion = await memoizer.promotePersistedResultIfCurrent(
            WaveformPeakResult(waveform: [0.3, 0.7], duration: 1),
            for: "late-disk-promotion",
            expectedPurgeEpoch: lookup.purgeEpoch
        )
        let snapshot = await memoizer.cacheSnapshotForTesting()

        XCTAssertFalse(promotion.accepted)
        XCTAssertTrue(promotion.diagnostics.staleResultRejected)
        XCTAssertEqual(snapshot.entryCount, 0)
        XCTAssertEqual(snapshot.residentBytes, 0)
    }

    func testStagingSweepRemovesOnlyOrphanedProcessSessions() throws {
        WaveformPeakDiskCache.removeAll()
        let directory = try XCTUnwrap(WaveformPeakDiskCache.files.directoryURL)
        let stagingRoot = directory.appendingPathComponent(
            ".staging",
            isDirectory: true
        )
        let orphanSession = stagingRoot.appendingPathComponent(
            "orphan-session",
            isDirectory: true
        )
        try FileManager.default.createDirectory(
            at: orphanSession,
            withIntermediateDirectories: true
        )
        try Data(repeating: 0xAB, count: 32).write(
            to: orphanSession.appendingPathComponent("orphan.stage")
        )

        let first = WaveformPeakDiskCache.prepareStore(
            WaveformPeakResult(waveform: [0.2, 0.8], duration: 1),
            for: "active-stage-one",
            extractionID: UUID()
        )
        let second = WaveformPeakDiskCache.prepareStore(
            WaveformPeakResult(waveform: [0.4, 0.6], duration: 1),
            for: "active-stage-two",
            extractionID: UUID()
        )
        defer {
            WaveformPeakDiskCache.discard(first)
            WaveformPeakDiskCache.discard(second)
            WaveformPeakDiskCache.removeAll()
        }

        XCTAssertFalse(
            FileManager.default.fileExists(atPath: orphanSession.path)
        )
        let sessions = try FileManager.default.contentsOfDirectory(
            at: stagingRoot,
            includingPropertiesForKeys: nil
        )
        XCTAssertEqual(sessions.count, 1)
        let activeStages = try FileManager.default.contentsOfDirectory(
            at: try XCTUnwrap(sessions.first),
            includingPropertiesForKeys: [.isDirectoryKey]
        )
        XCTAssertEqual(activeStages.count, 2)
        XCTAssertTrue(
            try activeStages.allSatisfy {
                try $0.resourceValues(forKeys: [.isDirectoryKey])
                    .isDirectory == true
            }
        )
    }

    func testPurgeEpochRejectsLateDerivedDiskCommit() async throws {
        WaveformPeakDiskCache.removeAll()
        defer { WaveformPeakDiskCache.removeAll() }
        let memoizer = WaveformAsyncPeakMemoizer { 1_024 }
        let key = "late-derived-disk-commit"
        let epoch = memoizer.purgeEpochSnapshot()
        let preparedStore = WaveformPeakDiskCache.prepareStore(
            WaveformPeakResult(waveform: [0.2, 0.8], duration: 1),
            for: key,
            extractionID: UUID()
        )

        await memoizer.shedMemory(.purgeAll)
        let committed = await memoizer
            .commitPreparedDerivedResultIfCurrent(
                preparedStore,
                expectedPurgeEpoch: epoch
            )

        XCTAssertFalse(committed)
        XCTAssertNil(WaveformPeakDiskCache.load(for: key))
    }

    func testRepeatedJoinedCancellationLeavesOneCompletionWaiter() async throws {
        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting()
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("mp4")
        try Data("waveform-cancel-stress".utf8).write(to: tempURL)
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let pause = AsyncPause()
        let counter = InvocationCounter()
        let baseRequest = WaveformAsyncLoadRequest(
            requestID: UUID(),
            url: tempURL,
            sourceID: tempURL.lastPathComponent,
            durationHint: 4,
            fps: 30
        )
        let extractor: @Sendable (URL) async -> WaveformPeakResult = { _ in
            await counter.increment()
            await pause.wait()
            return WaveformPeakResult(waveform: [0.2, 0.8], duration: 4)
        }
        let baseTask = WaveformAsyncLoader.load(
            request: baseRequest,
            extractor: extractor
        )
        while await WaveformAsyncPeakMemoizer.shared
            .pendingCompletionWaiterCountForTesting() < 1 {
            await Task.yield()
        }

        for _ in 0..<50 {
            let joined = WaveformAsyncLoader.load(
                request: WaveformAsyncLoadRequest(
                    requestID: UUID(),
                    url: tempURL,
                    sourceID: tempURL.lastPathComponent,
                    durationHint: 4,
                    fps: 30
                ),
                extractor: extractor
            )
            while await WaveformAsyncPeakMemoizer.shared
                .inFlightWaiterCountForTesting() < 2 {
                await Task.yield()
            }
            joined.cancel()
            let joinedResult = await joined.value
            XCTAssertTrue(joinedResult.isCancelled)
        }

        let remainingWaiterCount = await WaveformAsyncPeakMemoizer.shared
            .inFlightWaiterCountForTesting()
        let remainingCompletionCount = await WaveformAsyncPeakMemoizer.shared
            .pendingCompletionWaiterCountForTesting()
        let extractionCount = await counter.currentValue()
        XCTAssertEqual(remainingWaiterCount, 1)
        XCTAssertEqual(remainingCompletionCount, 1)
        XCTAssertEqual(extractionCount, 1)

        await pause.resume()
        let baseResult = await baseTask.value
        XCTAssertFalse(baseResult.isCancelled)
    }

    func testCorruptDiskPayloadIsDecodeFailureNotIOFailure() throws {
        let key = "corrupt-disk-\(UUID().uuidString)"
        let url = try XCTUnwrap(WaveformPeakDiskCache.files.fileURL(for: key))
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data("not-a-waveform-cache".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        let lookup = WaveformPeakDiskCache.loadWithDiagnostics(for: key)

        XCTAssertNil(lookup.result)
        XCTAssertTrue(lookup.diagnostics.diskDecodeFailed)
        XCTAssertFalse(lookup.diagnostics.diskIOFailed)
        XCTAssertEqual(lookup.diagnostics.diskFailedOperationCount, 1)
    }

    func testUnreadableDiskEntryCountsOneIOFailure() throws {
        let key = "unreadable-disk-\(UUID().uuidString)"
        let url = try XCTUnwrap(WaveformPeakDiskCache.files.fileURL(for: key))
        try FileManager.default.createDirectory(
            at: url,
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: url) }

        let lookup = WaveformPeakDiskCache.loadWithDiagnostics(for: key)

        XCTAssertNil(lookup.result)
        XCTAssertTrue(lookup.diagnostics.diskIOFailed)
        XCTAssertFalse(lookup.diagnostics.diskDecodeFailed)
        XCTAssertEqual(lookup.diagnostics.diskFailedOperationCount, 1)
    }

    func testCancelledWaveformResultResumesColdCutScanWaiter() async {
        let model = ContentViewModel(previewMode: false)
        let metadataRequestID = UUID()
        let waveformRequestID = UUID()
        model.metadataRequestID = metadataRequestID
        model.waveformRequestID = waveformRequestID
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "cancelled-waveform.mp4"
        )
        model.waveformLoadState = .loading(requestID: waveformRequestID)
        let waitTask = Task { @MainActor in
            await model.waitForWaveformReadinessForCutScan(
                requestID: metadataRequestID,
                sourceName: "cancelled-waveform.mp4",
                totalFrames: 300
            )
        }
        while model.cutBoundaryWaveformReadinessWaiter == nil {
            await Task.yield()
        }

        var diagnostics = WaveformPeakCacheDiagnostics.executionSample()
        diagnostics.staleResultRejected = true
        model.applyWaveformLoadResult(
            WaveformAsyncLoadResult(
                requestID: waveformRequestID,
                waveform: WaveformPeakResult(waveform: [], duration: 10),
                cache: .empty,
                elapsedMilliseconds: 1,
                isCancelled: true,
                cacheHit: false,
                cacheSource: "stale_rejected",
                cacheDiagnostics: diagnostics
            ),
            filename: "cancelled-waveform.mp4"
        )
        await waitTask.value

        XCTAssertNil(model.cutBoundaryWaveformReadinessWaiter)
        XCTAssertEqual(
            model.waveformLoadState,
            .cancelled(requestID: waveformRequestID)
        )
        XCTAssertTrue(model.waveformPeaks.isEmpty)
        XCTAssertTrue(model.waveformCache.isEmpty)
    }

    func testCancelledSharedInflightWaveformDoesNotPopulateCache() async throws {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("mp4")
        try Data("waveform-cancelled-inflight".utf8).write(to: tempURL)
        defer {
            try? FileManager.default.removeItem(at: tempURL)
        }

        let counter = InvocationCounter()
        let request = WaveformAsyncLoadRequest(
            requestID: UUID(),
            url: tempURL,
            sourceID: tempURL.lastPathComponent,
            durationHint: 4,
            fps: 30
        )

        let cancelledTask = WaveformAsyncLoader.load(request: request) { _ in
            await counter.increment()
            try? await Task.sleep(nanoseconds: 50_000_000)
            return WaveformPeakResult(waveform: [0.9, 0.9, 0.9], duration: 4)
        }
        while await counter.currentValue() < 1 {
            await Task.yield()
        }

        cancelledTask.cancel()
        let cancelled = await cancelledTask.value
        XCTAssertTrue(cancelled.isCancelled)

        let retry = await WaveformAsyncLoader.load(request: request) { _ in
            await counter.increment()
            return WaveformPeakResult(waveform: [0.1, 0.7, 0.3], duration: 4)
        }.value

        XCTAssertFalse(retry.isCancelled)
        let invocationCount = await counter.currentValue()
        XCTAssertEqual(invocationCount, 2)
        XCTAssertEqual(retry.waveform.waveform, [0.1, 0.7, 0.3])
    }

    func testCacheDescriptorCanUpdateMetadataWithoutRebuildingLevels() {
        let cache = WaveformLowResolutionCache.build(
            peaks: [0, 0.5, 1, 0.25],
            duration: 4,
            fps: 30,
            sourceID: "before.mov"
        )

        let updated = cache.updatingDescriptor(duration: 8, fps: 60, sourceID: "after.mov")

        XCTAssertEqual(updated.descriptor.sourceID, "after.mov")
        XCTAssertEqual(updated.descriptor.duration, 8, accuracy: 0.0001)
        XCTAssertEqual(updated.descriptor.fps, 60, accuracy: 0.0001)
        XCTAssertEqual(updated.levels, cache.levels)
    }

    func testEmptyWaveformKeepsDescriptorForFallbackTimeline() {
        let request = WaveformAsyncLoadRequest(
            requestID: UUID(),
            url: URL(fileURLWithPath: "/tmp/no_audio.mp4"),
            sourceID: "no_audio.mp4",
            durationHint: 12,
            fps: 24
        )

        let result = WaveformAsyncLoader.makeResult(
            for: request,
            waveform: WaveformPeakResult(waveform: [], duration: 12),
            elapsedMilliseconds: 3
        )

        XCTAssertFalse(result.isCancelled)
        XCTAssertTrue(result.cache.isEmpty)
        XCTAssertEqual(result.cache.descriptor.sourceID, "no_audio.mp4")
        XCTAssertEqual(result.cache.descriptor.duration, 12, accuracy: 0.0001)
        XCTAssertEqual(result.cache.descriptor.fps, 24, accuracy: 0.0001)
    }

    /// PERF-001 requires one request-scoped record that can distinguish a
    /// memory hit, disk hit/miss, eviction, I/O cost and stale rejection while
    /// proving the cache work stayed off the input/main callback.
    func testPeakCacheTelemetryContractIsCarriedByLoadResult() throws {
        let sourceURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(
                "Taption/Core/Release/Media/WaveformAsyncLoader.swift"
            )
        let source = try String(contentsOf: sourceURL, encoding: .utf8)

        for requiredField in [
            "memory_resident_bytes",
            "memory_evicted_bytes",
            "memory_entry_count",
            "disk_read_bytes",
            "disk_read_elapsed_ms",
            "disk_write_bytes",
            "disk_write_elapsed_ms",
            "disk_pruned_file_count",
            "in_flight_extraction_count",
            "stale_result_rejected",
            "persistence_write_owner",
            "memory_result_stored",
            "disk_result_stored",
            "disk_decode_failed",
            "shared_extraction_id",
            "cache_work_measured",
            "cache_work_main_thread"
        ] {
            XCTAssertTrue(
                source.contains(requiredField),
                "missing request-scoped PERF-001 field: \(requiredField)"
            )
        }
        XCTAssertTrue(source.contains("let cacheDiagnostics:"))
    }

    // MARK: - rev430 atomic D: shared peak codec + canonical media identity

    /// The project-bundled peak asset must carry the FULL canonical waveform. A
    /// 30-minute source at 96 points/second is ~172,800 peaks — far above the
    /// 96,000 display cache cap — so the codec must round-trip that scale exactly.
    func testProjectWaveformCodecRoundTripsCanonicalThirtyMinutePeakCount() throws {
        let count = 172_799
        let peaks = (0..<count).map { Float($0 % 100) / 100.0 }
        let key = "canonical-media-fingerprint"
        let schema = AISSProjectWaveformPeakAssetStore.schema
        let maximum = AISSProjectWaveformPeakAssetStore.maximumPeakCount
        XCTAssertGreaterThan(maximum, WaveformPeaks.maxDisplayPoints)

        let data = try XCTUnwrap(
            WaveformPeakBinaryCodec.encode(
                WaveformPeakResult(waveform: peaks, duration: 1800),
                key: key,
                schema: schema,
                maximumPeakCount: maximum
            )
        )
        let decoded = try XCTUnwrap(
            WaveformPeakBinaryCodec.decode(
                data,
                expectedKey: key,
                schema: schema,
                maximumPeakCount: maximum
            )
        )
        XCTAssertEqual(decoded.waveform.count, count)
        XCTAssertEqual(decoded.waveform, peaks)
        XCTAssertEqual(decoded.duration, 1800, accuracy: 0.0001)
    }

    /// Fail-closed: over-bound peak counts are refused on encode, and a valid
    /// payload decodes only under the exact key + schema — a wrong key (source
    /// mismatch), wrong schema (legacy/generation drift), truncation, or foreign
    /// bytes all return nil so the caller re-extracts from the canonical media.
    func testProjectWaveformCodecFailsClosedOnBoundKeySchemaAndCorruption() throws {
        let schema = AISSProjectWaveformPeakAssetStore.schema
        let key = "identity-key"

        // Over-bound peakCount is rejected at encode time.
        XCTAssertNil(
            WaveformPeakBinaryCodec.encode(
                WaveformPeakResult(waveform: [Float](repeating: 0.5, count: 5), duration: 1),
                key: key,
                schema: schema,
                maximumPeakCount: 4
            )
        )
        // Empty peaks and non-positive duration are rejected too.
        XCTAssertNil(
            WaveformPeakBinaryCodec.encode(
                WaveformPeakResult(waveform: [], duration: 1),
                key: key, schema: schema, maximumPeakCount: 96_000
            )
        )
        XCTAssertNil(
            WaveformPeakBinaryCodec.encode(
                WaveformPeakResult(waveform: [0.5], duration: 0),
                key: key, schema: schema, maximumPeakCount: 96_000
            )
        )

        let data = try XCTUnwrap(
            WaveformPeakBinaryCodec.encode(
                WaveformPeakResult(waveform: [0.1, 0.9, 0.4], duration: 2),
                key: key, schema: schema, maximumPeakCount: 96_000
            )
        )
        // Exact key + schema decodes.
        XCTAssertNotNil(
            WaveformPeakBinaryCodec.decode(data, expectedKey: key, schema: schema, maximumPeakCount: 96_000)
        )
        // Wrong key (media changed) fails closed.
        XCTAssertNil(
            WaveformPeakBinaryCodec.decode(data, expectedKey: "other", schema: schema, maximumPeakCount: 96_000)
        )
        // Wrong schema (legacy asset) fails closed.
        XCTAssertNil(
            WaveformPeakBinaryCodec.decode(data, expectedKey: key, schema: "taption.project.waveform_peaks.v0", maximumPeakCount: 96_000)
        )
        // Truncated payload fails closed.
        XCTAssertNil(
            WaveformPeakBinaryCodec.decode(Data(data.prefix(data.count - 4)), expectedKey: key, schema: schema, maximumPeakCount: 96_000)
        )
        // Foreign (non-magic) bytes fail closed.
        XCTAssertNil(
            WaveformPeakBinaryCodec.decode(Data("NOTPEAKS-payload".utf8), expectedKey: key, schema: schema, maximumPeakCount: 96_000)
        )
    }

    /// The waveform identity is the ORIGINAL filesystem identity/change token,
    /// never a cut list. It is therefore invariant across a pure
    /// split/reorder/trim of that one source ("split → same identity") and only
    /// changes when the underlying file bytes change.
    func testCanonicalMediaCacheKeyDependsOnlyOnFileIdentityNotEdits() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("canonical-identity-\(UUID().uuidString).mov")
        try Data("original-media-bytes".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        let first = try XCTUnwrap(WaveformAsyncLoader.canonicalMediaCacheKey(for: url))
        let second = try XCTUnwrap(WaveformAsyncLoader.canonicalMediaCacheKey(for: url))
        // Stable for the same file (a split/reorder/trim does not touch the file).
        XCTAssertEqual(first, second)
        XCTAssertFalse(first.contains("cut"))
        XCTAssertFalse(first.contains("clip"))

        // A genuine media change (different bytes → different size) rekeys.
        try Data("original-media-bytes-plus-more".utf8).write(to: url)
        let afterMediaChange = try XCTUnwrap(WaveformAsyncLoader.canonicalMediaCacheKey(for: url))
        XCTAssertNotEqual(first, afterMediaChange)
    }

    func testSameSizeRewriteWithRestoredMtimeInvalidatesMemoryAndDiskPeaks() async throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("waveform-rewrite-\(UUID().uuidString).mov")
        defer { try? FileManager.default.removeItem(at: url) }
        let fixedDate = Date(timeIntervalSince1970: 1_600_000_000.125)
        try Data(repeating: 0x11, count: 4096).write(to: url)
        try FileManager.default.setAttributes([.modificationDate: fixedDate], ofItemAtPath: url.path)
        let originalKey = try XCTUnwrap(WaveformAsyncLoader.canonicalMediaCacheKey(for: url))
        let request = WaveformAsyncLoadRequest(requestID: UUID(), url: url,
            sourceID: url.lastPathComponent, durationHint: 4, fps: 30)
        let first = await WaveformAsyncLoader.load(request: request) { _ in
            WaveformPeakResult(waveform: [0.1, 0.9], duration: 4)
        }.value
        XCTAssertFalse(first.cacheHit)
        XCTAssertTrue(first.cacheDiagnostics.diskResultStored)

        for (index, dropMemory) in [false, true].enumerated() {
            let bytes = Data(repeating: UInt8(0x22 + index), count: 4096)
            let handle = try FileHandle(forWritingTo: url)
            try handle.write(contentsOf: bytes)
            try handle.close()
            try FileManager.default.setAttributes([.modificationDate: fixedDate], ofItemAtPath: url.path)
            XCTAssertEqual(try Data(contentsOf: url), bytes)
            XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date,
                           fixedDate)
            if dropMemory { await WaveformAsyncLoader.resetWaveformPeakCachesForTesting(includeDisk: false) }
            XCTAssertNotEqual(WaveformAsyncLoader.canonicalMediaCacheKey(for: url), originalKey)
            let expected: [Float] = [Float(index + 2) / 10, 0.8]
            let result = await WaveformAsyncLoader.load(request: request) { _ in
                WaveformPeakResult(waveform: expected, duration: 4)
            }.value
            XCTAssertFalse(result.cacheHit)
            XCTAssertEqual(result.waveform.waveform, expected)
            XCTAssertTrue(result.cacheDiagnostics.diskCacheMiss)
            let unchanged = await WaveformAsyncLoader.load(request: request) { _ in
                WaveformPeakResult(waveform: [1, 1], duration: 4)
            }.value
            XCTAssertTrue(unchanged.cacheHit)
            XCTAssertEqual(unchanged.waveform.waveform, expected)
        }
    }

    func testCanonicalMediaCacheKeyRejectsMissingAndNonFileSources() throws {
        XCTAssertNil(WaveformAsyncLoader.canonicalMediaCacheKey(for:
            FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        XCTAssertNil(WaveformAsyncLoader.canonicalMediaCacheKey(for:
            FileManager.default.temporaryDirectory))
        XCTAssertNil(WaveformAsyncLoader.canonicalMediaCacheKey(for:
            try XCTUnwrap(URL(string: "https://example.invalid/source.mov"))))
    }

    func testAssetLoadPostsThrottledProgressFractionNotifications() async throws {
        await WaveformAsyncLoader.resetWaveformPeakCachesForTesting()
        let audioURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("waveform-fraction-\(UUID().uuidString)")
            .appendingPathExtension("m4a")
        defer { try? FileManager.default.removeItem(at: audioURL) }
        try Self.makeToneAudio(at: audioURL, duration: 30)

        let request = WaveformAsyncAssetLoadRequest(
            requestID: UUID(),
            asset: AVURLAsset(url: audioURL),
            sourceID: "fraction.m4a",
            cacheKey: "fraction-test-\(UUID().uuidString)",
            durationHint: 30,
            fps: 30,
            publishesProgress: false
        )
        let recorder = FractionNotificationRecorder(requestID: request.requestID)
        let observer = NotificationCenter.default.addObserver(
            forName: WaveformAsyncLoadProgressNotification.name,
            object: nil,
            queue: nil
        ) { notification in
            recorder.record(notification)
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        let result = await WaveformAsyncLoader.load(request: request).value

        XCTAssertFalse(result.isCancelled)
        XCTAssertFalse(result.waveform.waveform.isEmpty)
        let fractions = recorder.fractions
        XCTAssertFalse(
            fractions.isEmpty,
            "an uncached extraction must post progress_fraction notifications even with publishesProgress == false"
        )
        XCTAssertTrue(fractions.allSatisfy { $0 > 0 && $0 < 1 })
    }

    private static func makeToneAudio(
        at url: URL,
        duration: TimeInterval,
        sampleRate: Double = 44_100
    ) throws {
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 64_000
        ]
        let file = try AVAudioFile(forWriting: url, settings: settings)
        let format = try XCTUnwrap(
            AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)
        )
        let frameCount = AVAudioFrameCount(max(1, Int(duration * sampleRate)))
        let buffer = try XCTUnwrap(
            AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount)
        )
        buffer.frameLength = frameCount
        if let channel = buffer.floatChannelData?[0] {
            for frame in 0..<Int(frameCount) {
                channel[frame] = Float(
                    sin(2 * Double.pi * 440 * Double(frame) / sampleRate) * 0.2
                )
            }
        }
        try file.write(from: buffer)
    }
}

private actor AsyncWaveformResultBox {
    private var result: WaveformAsyncLoadResult?

    func set(_ result: WaveformAsyncLoadResult) {
        self.result = result
    }

    func value() -> WaveformAsyncLoadResult? {
        result
    }
}

private actor SharedProgressEmitter {
    private var progress:
        (@Sendable (WaveformPeakResult) -> Void)?
    private var fraction: (@Sendable (Double) -> Void)?

    func install(
        progress: @escaping @Sendable (WaveformPeakResult) -> Void,
        fraction: @escaping @Sendable (Double) -> Void
    ) {
        self.progress = progress
        self.fraction = fraction
    }

    func isReady() -> Bool {
        progress != nil && fraction != nil
    }

    func emit() {
        progress?(WaveformPeakResult(waveform: [0.25], duration: 1))
        fraction?(0.5)
    }
}

private final class SynchronousProgressRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var storedWaveformCount = 0
    private var storedFractionCount = 0

    func recordWaveform() {
        lock.lock()
        storedWaveformCount += 1
        lock.unlock()
    }

    func recordFraction() {
        lock.lock()
        storedFractionCount += 1
        lock.unlock()
    }

    var waveformCount: Int {
        lock.lock()
        let value = storedWaveformCount
        lock.unlock()
        return value
    }

    var fractionCount: Int {
        lock.lock()
        let value = storedFractionCount
        lock.unlock()
        return value
    }
}

private final class OrderedProgressRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var storedWaveformCounts: [Int] = []
    private var storedFractions: [Double] = []

    func recordWaveformCount(_ count: Int) {
        lock.lock()
        storedWaveformCounts.append(count)
        lock.unlock()
    }

    func recordFraction(_ fraction: Double) {
        lock.lock()
        storedFractions.append(fraction)
        lock.unlock()
    }

    var waveformCounts: [Int] {
        lock.lock()
        let values = storedWaveformCounts
        lock.unlock()
        return values
    }

    var fractions: [Double] {
        lock.lock()
        let values = storedFractions
        lock.unlock()
        return values
    }
}

private final class OptionalProgressHandlerRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var storedSawNilHandler = false

    func record(_ sawNilHandler: Bool) {
        lock.lock()
        storedSawNilHandler = sawNilHandler
        lock.unlock()
    }

    var sawNilHandler: Bool {
        lock.lock()
        let value = storedSawNilHandler
        lock.unlock()
        return value
    }
}

private final class FractionNotificationRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private let requestID: UUID
    private var storage: [Double] = []

    init(requestID: UUID) {
        self.requestID = requestID
    }

    func record(_ notification: Notification) {
        guard let userInfo = notification.userInfo,
              userInfo[WaveformAsyncLoadProgressNotification.kindKey] as? String
                == WaveformAsyncLoadProgressNotification.progressFractionKind,
              userInfo[WaveformAsyncLoadProgressNotification.requestIDKey] as? UUID == requestID,
              let fraction = userInfo[
                WaveformAsyncLoadProgressNotification.fractionKey
              ] as? Double else {
            return
        }
        lock.lock()
        storage.append(fraction)
        lock.unlock()
    }

    var fractions: [Double] {
        lock.lock()
        let value = storage
        lock.unlock()
        return value
    }
}

private actor InvocationCounter {
    private var value = 0

    func increment() {
        value += 1
    }

    func currentValue() -> Int {
        value
    }
}

private actor AsyncPause {
    private var continuations: [CheckedContinuation<Void, Never>] = []
    private var isReleased = false

    func wait() async {
        guard !isReleased else { return }
        await withCheckedContinuation { continuation in
            continuations.append(continuation)
        }
    }

    func resume() {
        guard !isReleased else { return }
        isReleased = true
        let pending = continuations
        continuations.removeAll()
        pending.forEach { $0.resume() }
    }

    func waiterCount() -> Int {
        continuations.count
    }
}
