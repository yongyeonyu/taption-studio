import XCTest
@testable import Taption

@MainActor
final class WaveformSpeechRegionAsyncLoaderTests: XCTestCase {
    override func setUp() async throws {
        try await super.setUp()
        await WaveformSpeechRegionAsyncLoader.resetSpeechRegionCachesForTesting()
    }

    override func tearDown() async throws {
        await WaveformSpeechRegionAsyncLoader.resetSpeechRegionCachesForTesting()
        try await super.tearDown()
    }

    func testDetachedLoaderReturnsSpeechExtractionFromInjectedExtractor() async {
        let expectedRange = WaveformSpeechRange(start: 0.5, end: 1.25)
        let request = WaveformSpeechRegionLoadRequest(
            requestID: UUID(),
            url: URL(fileURLWithPath: "/tmp/speech.mov"),
            sourceID: "speech.mov",
            durationHint: 6
        )

        let task = WaveformSpeechRegionAsyncLoader.load(request: request) { _ in
            try? await Task.sleep(nanoseconds: 5_000_000)
            return AudioSpeechRegionExtractionResult(
                speechRanges: [expectedRange],
                duration: 6,
                detectorLabel: "WebRTC VAD",
                detectorSource: "libfvad"
            )
        }
        let result = await task.value

        XCTAssertFalse(result.isCancelled)
        XCTAssertEqual(result.requestID, request.requestID)
        XCTAssertEqual(result.extraction.speechRanges, [expectedRange])
        XCTAssertEqual(result.extraction.duration, 6, accuracy: 0.0001)
        XCTAssertEqual(result.extraction.detectorLabel, "WebRTC VAD")
    }

    func testStandaloneSpeechRegionTasksDeclareUtilityPriority() throws {
        let source = try sourceText("Taption/Core/Release/Media/WaveformSpeechRegionAsyncLoader.swift")

        XCTAssertTrue(source.contains("private static let extractionPriority: TaskPriority = .utility"))
        XCTAssertTrue(source.contains("Task(priority: Self.extractionPriority)"))
        XCTAssertTrue(source.contains("Task(priority: extractionPriority)"))
        XCTAssertFalse(source.contains("Task(priority: .userInitiated)"))
    }

    func testCancelledLoaderReturnsCancelledEmptySpeechExtraction() async {
        let ignoredRange = WaveformSpeechRange(start: 0, end: 1)
        let startedAt = ProcessInfo.processInfo.systemUptime
        let request = WaveformSpeechRegionLoadRequest(
            requestID: UUID(),
            url: URL(fileURLWithPath: "/tmp/cancel-speech.mov"),
            sourceID: "cancel-speech.mov",
            durationHint: 10
        )

        let task = WaveformSpeechRegionAsyncLoader.load(request: request) { _ in
            try? await Task.sleep(nanoseconds: 50_000_000)
            return AudioSpeechRegionExtractionResult(
                speechRanges: [ignoredRange],
                duration: 10,
                detectorLabel: "WebRTC VAD",
                detectorSource: "libfvad"
            )
        }
        task.cancel()
        let result = await task.value
        let cancellationLatency = max(
            0,
            ProcessInfo.processInfo.systemUptime - startedAt
        )

        XCTAssertTrue(result.isCancelled)
        XCTAssertEqual(result.requestID, request.requestID)
        XCTAssertTrue(result.extraction.speechRanges.isEmpty)
        XCTAssertEqual(result.extraction.duration, 10, accuracy: 0.0001)
        XCTAssertLessThan(cancellationLatency, 0.25)
        print(
            "BENCHMARK vad_cancellation_synthetic latency_ms="
                + "\(cancellationLatency * 1_000) active_result_ranges=0"
        )
    }

    func testDetachedLoaderReusesMemoizedSpeechRegionsForSameFile() async throws {
        let expectedRange = WaveformSpeechRange(start: 0.2, end: 0.9)
        let ignoredRange = WaveformSpeechRange(start: 1.0, end: 1.5)
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("mp4")
        try Data("speech-region-cache".utf8).write(to: tempURL)
        defer {
            try? FileManager.default.removeItem(at: tempURL)
        }

        let counter = SpeechRegionInvocationCounter()
        let firstRequest = WaveformSpeechRegionLoadRequest(
            requestID: UUID(),
            url: tempURL,
            sourceID: tempURL.lastPathComponent,
            durationHint: 4
        )
        let secondRequest = WaveformSpeechRegionLoadRequest(
            requestID: UUID(),
            url: tempURL,
            sourceID: tempURL.lastPathComponent,
            durationHint: 4
        )

        let first = await WaveformSpeechRegionAsyncLoader.load(request: firstRequest) { _ in
            await counter.increment()
            return AudioSpeechRegionExtractionResult(
                speechRanges: [expectedRange],
                duration: 4,
                detectorLabel: "WebRTC VAD",
                detectorSource: "libfvad"
            )
        }.value
        let second = await WaveformSpeechRegionAsyncLoader.load(request: secondRequest) { _ in
            await counter.increment()
            return AudioSpeechRegionExtractionResult(
                speechRanges: [ignoredRange],
                duration: 4,
                detectorLabel: "WebRTC VAD",
                detectorSource: "libfvad"
            )
        }.value

        let invocationCount = await counter.currentValue()
        XCTAssertEqual(invocationCount, 1)
        XCTAssertEqual(first.extraction.speechRanges, [expectedRange])
        XCTAssertFalse(first.cacheHit)
        XCTAssertEqual(first.cacheSource, "extracted")
        XCTAssertEqual(second.extraction.speechRanges, [expectedRange])
        XCTAssertEqual(second.extraction.detectorSource, "libfvad")
        XCTAssertTrue(second.cacheHit)
        XCTAssertEqual(second.cacheSource, "memory")
    }

    func testDetachedLoaderReusesPersistedSpeechRegionsAfterMemoryCacheReset() async throws {
        let expectedRange = WaveformSpeechRange(start: 0.2, end: 0.9)
        let expectedProvenance = AudioSpeechRegionExtractor.provenance(
            sensitivitySettings: .default,
            noiseSuppressionEnabled: false,
            fusionStrategy: .adaptiveHysteresisZCRV1,
            sourceFPS: 60_000.0 / 1_001.0
        )
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("mp4")
        try Data("speech-region-disk-cache".utf8).write(to: tempURL)
        defer {
            try? FileManager.default.removeItem(at: tempURL)
        }

        let counter = SpeechRegionInvocationCounter()
        let firstRequest = WaveformSpeechRegionLoadRequest(
            requestID: UUID(),
            url: tempURL,
            sourceID: tempURL.lastPathComponent,
            durationHint: 4,
            fps: 60_000.0 / 1_001.0,
            fusionStrategy: .adaptiveHysteresisZCRV1
        )
        let secondRequest = WaveformSpeechRegionLoadRequest(
            requestID: UUID(),
            url: tempURL,
            sourceID: tempURL.lastPathComponent,
            durationHint: 4,
            fps: 60_000.0 / 1_001.0,
            fusionStrategy: .adaptiveHysteresisZCRV1
        )

        let first = await WaveformSpeechRegionAsyncLoader.load(request: firstRequest) { _ in
            await counter.increment()
            return AudioSpeechRegionExtractionResult(
                speechRanges: [expectedRange],
                duration: 4,
                detectorLabel: "WebRTC VAD",
                detectorSource: "libfvad",
                provenance: expectedProvenance
            )
        }.value
        await WaveformSpeechRegionAsyncLoader.resetSpeechRegionCachesForTesting(includeDisk: false)
        let second = await WaveformSpeechRegionAsyncLoader.load(request: secondRequest) { _ in
            await counter.increment()
            return AudioSpeechRegionExtractionResult(
                speechRanges: [WaveformSpeechRange(start: 8, end: 9)],
                duration: 4,
                detectorLabel: "WebRTC VAD",
                detectorSource: "libfvad",
                provenance: expectedProvenance
            )
        }.value

        let invocationCount = await counter.currentValue()
        XCTAssertEqual(invocationCount, 1)
        XCTAssertEqual(first.extraction.speechRanges, [expectedRange])
        XCTAssertFalse(first.cacheHit)
        XCTAssertEqual(first.cacheSource, "extracted")
        XCTAssertEqual(second.extraction.speechRanges, [expectedRange])
        XCTAssertEqual(second.extraction.provenance, expectedProvenance)
        XCTAssertTrue(second.cacheHit)
        XCTAssertEqual(second.cacheSource, "disk")
    }

    func testDetachedLoaderDoesNotPersistEmptySpeechRegions() async throws {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("mp4")
        try Data("speech-region-empty-disk-cache".utf8).write(to: tempURL)
        defer {
            try? FileManager.default.removeItem(at: tempURL)
        }

        let counter = SpeechRegionInvocationCounter()
        let request = WaveformSpeechRegionLoadRequest(
            requestID: UUID(),
            url: tempURL,
            sourceID: tempURL.lastPathComponent,
            durationHint: 4
        )

        let first = await WaveformSpeechRegionAsyncLoader.load(request: request) { _ in
            await counter.increment()
            return AudioSpeechRegionExtractionResult(
                speechRanges: [],
                duration: 4,
                detectorLabel: "WebRTC VAD",
                detectorSource: "libfvad"
            )
        }.value
        let second = await WaveformSpeechRegionAsyncLoader.load(request: request) { _ in
            await counter.increment()
            return AudioSpeechRegionExtractionResult(
                speechRanges: [],
                duration: 4,
                detectorLabel: "WebRTC VAD",
                detectorSource: "libfvad"
            )
        }.value
        await WaveformSpeechRegionAsyncLoader.resetSpeechRegionCachesForTesting(includeDisk: false)
        let third = await WaveformSpeechRegionAsyncLoader.load(request: request) { _ in
            await counter.increment()
            return AudioSpeechRegionExtractionResult(
                speechRanges: [WaveformSpeechRange(start: 0.4, end: 0.9)],
                duration: 4,
                detectorLabel: "WebRTC VAD",
                detectorSource: "libfvad"
            )
        }.value

        let invocationCount = await counter.currentValue()
        XCTAssertEqual(invocationCount, 3)
        XCTAssertTrue(first.extraction.speechRanges.isEmpty)
        XCTAssertTrue(second.extraction.speechRanges.isEmpty)
        XCTAssertFalse(first.cacheHit)
        XCTAssertFalse(second.cacheHit)
        XCTAssertEqual(second.cacheSource, "extracted")
        XCTAssertFalse(third.cacheHit)
        XCTAssertEqual(third.cacheSource, "extracted")
        XCTAssertEqual(third.extraction.speechRanges, [WaveformSpeechRange(start: 0.4, end: 0.9)])
    }

    func testDetachedLoaderDeduplicatesConcurrentInFlightSpeechExtractionForSameFile() async throws {
        let expectedRange = WaveformSpeechRange(start: 0.3, end: 1.1)
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("mp4")
        try Data("speech-region-inflight".utf8).write(to: tempURL)
        defer {
            try? FileManager.default.removeItem(at: tempURL)
        }

        let counter = SpeechRegionInvocationCounter()
        let pause = SpeechRegionAsyncPause()
        let firstRequest = WaveformSpeechRegionLoadRequest(
            requestID: UUID(),
            url: tempURL,
            sourceID: tempURL.lastPathComponent,
            durationHint: 5
        )
        let secondRequest = WaveformSpeechRegionLoadRequest(
            requestID: UUID(),
            url: tempURL,
            sourceID: tempURL.lastPathComponent,
            durationHint: 5
        )

        let firstTask = WaveformSpeechRegionAsyncLoader.load(request: firstRequest) { _ in
            await counter.increment()
            await pause.wait()
            return AudioSpeechRegionExtractionResult(
                speechRanges: [expectedRange],
                duration: 5,
                detectorLabel: "WebRTC VAD",
                detectorSource: "libfvad"
            )
        }
        while true {
            let startedCount = await counter.currentValue()
            let waiterCount = await pause.waiterCount()
            if startedCount >= 1, waiterCount >= 1 {
                break
            }
            await Task.yield()
        }

        let secondTask = WaveformSpeechRegionAsyncLoader.load(request: secondRequest) { _ in
            await counter.increment()
            await pause.wait()
            return AudioSpeechRegionExtractionResult(
                speechRanges: [WaveformSpeechRange(start: 9, end: 10)],
                duration: 5,
                detectorLabel: "WebRTC VAD",
                detectorSource: "libfvad"
            )
        }

        var joinedWaiterCount = 0
        for _ in 0..<1_000 {
            joinedWaiterCount = await WaveformSpeechRegionAsyncLoader
                .inFlightWaiterCountForTesting(request: secondRequest)
            if joinedWaiterCount >= 2 {
                break
            }
            await Task.yield()
        }
        await pause.resume()

        let firstResult = await firstTask.value
        let secondResult = await secondTask.value

        let invocationCount = await counter.currentValue()
        XCTAssertEqual(joinedWaiterCount, 2)
        XCTAssertEqual(invocationCount, 1)
        XCTAssertEqual(firstResult.extraction.speechRanges, [expectedRange])
        XCTAssertEqual(secondResult.extraction.speechRanges, [expectedRange])
    }

    func testDetachedLoaderInvalidatesPersistedSpeechRegionsForSensitivityChanges() async throws {
        let firstRange = WaveformSpeechRange(start: 0.2, end: 0.9)
        let secondRange = WaveformSpeechRange(start: 1.0, end: 1.4)
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("mp4")
        try Data("speech-region-sensitivity-cache".utf8).write(to: tempURL)
        defer {
            try? FileManager.default.removeItem(at: tempURL)
        }

        let counter = SpeechRegionInvocationCounter()
        let firstRequest = WaveformSpeechRegionLoadRequest(
            requestID: UUID(),
            url: tempURL,
            sourceID: tempURL.lastPathComponent,
            durationHint: 4,
            sensitivitySettings: .preset(level: 4)
        )
        let secondRequest = WaveformSpeechRegionLoadRequest(
            requestID: UUID(),
            url: tempURL,
            sourceID: tempURL.lastPathComponent,
            durationHint: 4,
            sensitivitySettings: .preset(level: 18)
        )

        let first = await WaveformSpeechRegionAsyncLoader.load(request: firstRequest) { _ in
            await counter.increment()
            return AudioSpeechRegionExtractionResult(
                speechRanges: [firstRange],
                duration: 4,
                detectorLabel: "WebRTC VAD",
                detectorSource: "libfvad"
            )
        }.value
        await WaveformSpeechRegionAsyncLoader.resetSpeechRegionCachesForTesting(includeDisk: false)
        let second = await WaveformSpeechRegionAsyncLoader.load(request: secondRequest) { _ in
            await counter.increment()
            return AudioSpeechRegionExtractionResult(
                speechRanges: [secondRange],
                duration: 4,
                detectorLabel: "WebRTC VAD",
                detectorSource: "libfvad"
            )
        }.value

        let invocationCount = await counter.currentValue()
        XCTAssertEqual(invocationCount, 2)
        XCTAssertEqual(first.extraction.speechRanges, [firstRange])
        XCTAssertFalse(first.cacheHit)
        XCTAssertEqual(second.extraction.speechRanges, [secondRange])
        XCTAssertFalse(second.cacheHit)
        XCTAssertEqual(second.cacheSource, "extracted")
    }

    func testDetachedLoaderInvalidatesFrameNormalizedSpeechRegionsForSourceFPSChanges() async throws {
        let firstRange = WaveformSpeechRange(start: 0.20, end: 0.92)
        let secondRange = WaveformSpeechRange(start: 0.20, end: 0.90)
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("mp4")
        try Data("speech-region-source-fps-cache".utf8).write(to: tempURL)
        defer {
            try? FileManager.default.removeItem(at: tempURL)
        }

        let counter = SpeechRegionInvocationCounter()
        let firstRequest = WaveformSpeechRegionLoadRequest(
            requestID: UUID(),
            url: tempURL,
            sourceID: tempURL.lastPathComponent,
            durationHint: 4,
            fps: 24
        )
        let secondRequest = WaveformSpeechRegionLoadRequest(
            requestID: UUID(),
            url: tempURL,
            sourceID: tempURL.lastPathComponent,
            durationHint: 4,
            fps: 60
        )

        let first = await WaveformSpeechRegionAsyncLoader.load(request: firstRequest) { _ in
            await counter.increment()
            return AudioSpeechRegionExtractionResult(
                speechRanges: [firstRange],
                duration: 4,
                detectorLabel: "WebRTC VAD",
                detectorSource: "libfvad"
            )
        }.value
        await WaveformSpeechRegionAsyncLoader.resetSpeechRegionCachesForTesting(includeDisk: false)
        let second = await WaveformSpeechRegionAsyncLoader.load(request: secondRequest) { _ in
            await counter.increment()
            return AudioSpeechRegionExtractionResult(
                speechRanges: [secondRange],
                duration: 4,
                detectorLabel: "WebRTC VAD",
                detectorSource: "libfvad"
            )
        }.value

        let invocationCount = await counter.currentValue()
        XCTAssertEqual(invocationCount, 2)
        XCTAssertEqual(first.extraction.speechRanges, [firstRange])
        XCTAssertEqual(second.extraction.speechRanges, [secondRange])
        XCTAssertFalse(second.cacheHit)
        XCTAssertEqual(second.cacheSource, "extracted")
    }

    func testCancelledSharedInflightSpeechExtractionDoesNotPopulateCache() async throws {
        let cancelledRange = WaveformSpeechRange(start: 9, end: 10)
        let retryRange = WaveformSpeechRange(start: 0.4, end: 0.9)
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("mp4")
        try Data("speech-cancelled-inflight".utf8).write(to: tempURL)
        defer {
            try? FileManager.default.removeItem(at: tempURL)
        }

        let counter = SpeechRegionInvocationCounter()
        let request = WaveformSpeechRegionLoadRequest(
            requestID: UUID(),
            url: tempURL,
            sourceID: tempURL.lastPathComponent,
            durationHint: 5
        )

        let cancelledTask = WaveformSpeechRegionAsyncLoader.load(request: request) { _ in
            await counter.increment()
            try? await Task.sleep(nanoseconds: 50_000_000)
            return AudioSpeechRegionExtractionResult(
                speechRanges: [cancelledRange],
                duration: 5,
                detectorLabel: "WebRTC VAD",
                detectorSource: "libfvad"
            )
        }
        while await counter.currentValue() < 1 {
            await Task.yield()
        }

        cancelledTask.cancel()
        let cancelled = await cancelledTask.value
        XCTAssertTrue(cancelled.isCancelled)

        let retry = await WaveformSpeechRegionAsyncLoader.load(request: request) { _ in
            await counter.increment()
            return AudioSpeechRegionExtractionResult(
                speechRanges: [retryRange],
                duration: 5,
                detectorLabel: "WebRTC VAD",
                detectorSource: "libfvad"
            )
        }.value

        XCTAssertFalse(retry.isCancelled)
        let invocationCount = await counter.currentValue()
        XCTAssertEqual(invocationCount, 2)
        XCTAssertEqual(retry.extraction.speechRanges, [retryRange])
    }

    func testMemoizerKeepsRecentlyReusedEntryHotAcrossEviction() async throws {
        let tempDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: tempDirectory, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: tempDirectory)
        }

        let counter = SpeechRegionInvocationCounter()
        var urls: [URL] = []
        for index in 0..<9 {
            let url = tempDirectory.appendingPathComponent("speech-\(index)").appendingPathExtension("mp4")
            try Data("speech-\(index)".utf8).write(to: url)
            urls.append(url)
        }

        for index in 0..<8 {
            let seededRange = WaveformSpeechRange(start: Double(index), end: Double(index) + 0.5)
            let request = WaveformSpeechRegionLoadRequest(
                requestID: UUID(),
                url: urls[index],
                sourceID: urls[index].lastPathComponent,
                durationHint: 12
            )
            _ = await WaveformSpeechRegionAsyncLoader.load(request: request) { _ in
                await counter.increment()
                return AudioSpeechRegionExtractionResult(
                    speechRanges: [seededRange],
                    duration: 12,
                    detectorLabel: "WebRTC VAD",
                    detectorSource: "libfvad"
                )
            }.value
        }

        let hotMissRange = WaveformSpeechRange(start: 99, end: 100)
        let hotExpectedRange = WaveformSpeechRange(start: 0, end: 0.5)
        let firstHotRequest = WaveformSpeechRegionLoadRequest(
            requestID: UUID(),
            url: urls[0],
            sourceID: urls[0].lastPathComponent,
            durationHint: 12
        )
        let hotReload = await WaveformSpeechRegionAsyncLoader.load(request: firstHotRequest) { _ in
            await counter.increment()
            return AudioSpeechRegionExtractionResult(
                speechRanges: [hotMissRange],
                duration: 12,
                detectorLabel: "WebRTC VAD",
                detectorSource: "libfvad"
            )
        }.value

        let initialInvocationCount = await counter.currentValue()
        XCTAssertEqual(initialInvocationCount, 8)
        XCTAssertEqual(hotReload.extraction.speechRanges, [hotExpectedRange])

        let ninthRange = WaveformSpeechRange(start: 8, end: 8.5)
        let ninthRequest = WaveformSpeechRegionLoadRequest(
            requestID: UUID(),
            url: urls[8],
            sourceID: urls[8].lastPathComponent,
            durationHint: 12
        )
        _ = await WaveformSpeechRegionAsyncLoader.load(request: ninthRequest) { _ in
            await counter.increment()
            return AudioSpeechRegionExtractionResult(
                speechRanges: [ninthRange],
                duration: 12,
                detectorLabel: "WebRTC VAD",
                detectorSource: "libfvad"
            )
        }.value

        let firstAfterEvictionMissRange = WaveformSpeechRange(start: 100, end: 101)
        let firstAfterEviction = await WaveformSpeechRegionAsyncLoader.load(request: firstHotRequest) { _ in
            await counter.increment()
            return AudioSpeechRegionExtractionResult(
                speechRanges: [firstAfterEvictionMissRange],
                duration: 12,
                detectorLabel: "WebRTC VAD",
                detectorSource: "libfvad"
            )
        }.value
        let postHotEvictionInvocationCount = await counter.currentValue()
        XCTAssertEqual(postHotEvictionInvocationCount, 9)
        XCTAssertEqual(firstAfterEviction.extraction.speechRanges, [hotExpectedRange])

        let secondReloadRange = WaveformSpeechRange(start: 200, end: 201)
        let secondRequest = WaveformSpeechRegionLoadRequest(
            requestID: UUID(),
            url: urls[1],
            sourceID: urls[1].lastPathComponent,
            durationHint: 12
        )
        let secondAfterEviction = await WaveformSpeechRegionAsyncLoader.load(request: secondRequest) { _ in
            await counter.increment()
            return AudioSpeechRegionExtractionResult(
                speechRanges: [secondReloadRange],
                duration: 12,
                detectorLabel: "WebRTC VAD",
                detectorSource: "libfvad"
            )
        }.value

        let finalInvocationCount = await counter.currentValue()
        XCTAssertEqual(finalInvocationCount, 9)
        XCTAssertEqual(secondAfterEviction.extraction.speechRanges, [WaveformSpeechRange(start: 1, end: 1.5)])
        XCTAssertTrue(secondAfterEviction.cacheHit)
        XCTAssertEqual(secondAfterEviction.cacheSource, "disk")
    }
}

private actor SpeechRegionInvocationCounter {
    private var value = 0

    func increment() {
        value += 1
    }

    func currentValue() -> Int {
        value
    }
}

private actor SpeechRegionAsyncPause {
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

private func sourceText(_ path: String) throws -> String {
    let iosRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
    return try String(
        contentsOf: iosRoot.appendingPathComponent(path),
        encoding: .utf8
    )
}
