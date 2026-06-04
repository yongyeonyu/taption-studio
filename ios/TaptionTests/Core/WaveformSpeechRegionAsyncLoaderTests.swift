import XCTest
@testable import Taption

@MainActor
final class WaveformSpeechRegionAsyncLoaderTests: XCTestCase {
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

    func testCancelledLoaderReturnsCancelledEmptySpeechExtraction() async {
        let ignoredRange = WaveformSpeechRange(start: 0, end: 1)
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

        XCTAssertTrue(result.isCancelled)
        XCTAssertEqual(result.requestID, request.requestID)
        XCTAssertTrue(result.extraction.speechRanges.isEmpty)
        XCTAssertEqual(result.extraction.duration, 10, accuracy: 0.0001)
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
        XCTAssertEqual(second.extraction.speechRanges, [expectedRange])
        XCTAssertEqual(second.extraction.detectorSource, "libfvad")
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
