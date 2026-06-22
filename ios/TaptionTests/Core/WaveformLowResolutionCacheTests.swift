import XCTest
@testable import Taption

final class WaveformLowResolutionCacheTests: XCTestCase {
    func testBuildCreatesNormalizedDecimatedLevels() {
        let peaks: [Float] = [0, 1, 0.5, -0.25, 0.1, 0.9, 0.3, 0.2]

        let cache = WaveformLowResolutionCache.build(
            peaks: peaks,
            duration: 4,
            fps: 30,
            sourceID: "sample.mov",
            maxLevels: 4
        )

        XCTAssertEqual(cache.descriptor.sourceID, "sample.mov")
        XCTAssertEqual(cache.descriptor.sourcePeakCount, 8)
        XCTAssertEqual(cache.descriptor.sourcePointsPerSecond, 2, accuracy: 0.0001)
        XCTAssertEqual(cache.levels.map(\.decimation), [1, 2, 4, 8])
        XCTAssertEqual(cache.levels.map(\.peakCount), [8, 4, 2, 1])
        XCTAssertEqual(cache.levels.first?.peaks.max() ?? 0, 1, accuracy: 0.0001)
    }

    func testLevelSelectionKeepsDetailWhenZoomedInAndCoarsensWhenZoomedOut() {
        let peaks = (0..<64).map { Float(($0 % 8) + 1) / 8 }
        let cache = WaveformLowResolutionCache.build(
            peaks: peaks,
            duration: 64,
            fps: 30,
            sourceID: "zoom.mov",
            maxLevels: 8
        )

        let zoomedIn = cache.level(forVisibleDuration: 4, pixelWidth: 16)
        let zoomedOut = cache.level(forVisibleDuration: 64, pixelWidth: 4)

        XCTAssertEqual(zoomedIn?.decimation, 1)
        XCTAssertEqual(zoomedOut?.decimation, 8)
    }

    func testColumnsMatchDesktopWidthAndSpeechHeightContract() {
        let peaks: [Float] = [0.0, 0.5, 1.0, 0.25]
        let cache = WaveformLowResolutionCache.build(
            peaks: peaks,
            duration: 4,
            fps: 30,
            sourceID: "columns.mov",
            maxLevels: 1
        )

        let columns = cache.columns(
            width: 4,
            maxHeight: 14,
            speechRanges: [WaveformSpeechRange(start: 1, end: 3)]
        )

        XCTAssertEqual(columns.count, 4)
        XCTAssertEqual(columns.map(\.height), [1, 7, 14, 3])
        XCTAssertEqual(columns.map(\.isSpeech), [false, true, true, false])
    }

    func testColumnsCanRenderVisibleTimeWindow() {
        let peaks: [Float] = [0.0, 0.25, 0.5, 0.75, 1.0]
        let cache = WaveformLowResolutionCache.build(
            peaks: peaks,
            duration: 5,
            fps: 30,
            sourceID: "window.mov",
            maxLevels: 1
        )

        let columns = cache.columns(width: 3, visibleStart: 1, visibleEnd: 4, maxHeight: 14)

        XCTAssertEqual(columns.count, 3)
        XCTAssertEqual(columns.map(\.height), [3, 7, 10])
    }

    func testEmptyCacheIsStable() {
        let cache = WaveformLowResolutionCache.build(
            peaks: [],
            duration: 0,
            fps: 0,
            sourceID: "",
            maxLevels: 4
        )

        XCTAssertTrue(cache.isEmpty)
        XCTAssertNil(cache.level(forVisibleDuration: 10, pixelWidth: 320))
        XCTAssertEqual(cache.columns(width: 320), [])
    }

    func testOptimizedColumnsMatchBaselineColumns() {
        let peaks = (0..<24_000).map { index in
            Float((sin(Double(index) / 8.0) + 1.0) * 0.5)
        }
        let cache = WaveformLowResolutionCache.build(
            peaks: peaks,
            duration: 120,
            fps: 29.97,
            sourceID: "benchmark.mov",
            maxLevels: 8
        )
        let baseline = withWaveformColumnMode("baseline") {
            cache.columns(
                width: 1_366,
                visibleStart: 33.2,
                visibleEnd: 43.2,
                maxHeight: 14,
                speechRanges: [
                    WaveformSpeechRange(start: 34, end: 36.4),
                    WaveformSpeechRange(start: 39.5, end: 41.1)
                ]
            )
        }
        let optimized = withWaveformColumnMode("optimized") {
            cache.columns(
                width: 1_366,
                visibleStart: 33.2,
                visibleEnd: 43.2,
                maxHeight: 14,
                speechRanges: [
                    WaveformSpeechRange(start: 34, end: 36.4),
                    WaveformSpeechRange(start: 39.5, end: 41.1)
                ]
            )
        }

        XCTAssertEqual(optimized, baseline)
    }

    func testOptimizedColumnsMatchLegacyOptimizedColumnsWithSpeechRanges() {
        let peaks = (0..<24_000).map { index in
            Float((sin(Double(index) / 8.0) + 1.0) * 0.5)
        }
        let cache = WaveformLowResolutionCache.build(
            peaks: peaks,
            duration: 120,
            fps: 29.97,
            sourceID: "speech-benchmark.mov",
            maxLevels: 8
        )
        let speechRanges = stride(from: 0.0, to: 120.0, by: 1.35).map { start in
            WaveformSpeechRange(start: start, end: min(120, start + 0.62))
        }

        let legacyOptimized = withWaveformColumnMode("optimized_legacy") {
            cache.columns(
                width: 1_366,
                visibleStart: 17.8,
                visibleEnd: 41.3,
                maxHeight: 14,
                speechRanges: speechRanges
            )
        }
        let optimized = withWaveformColumnMode("optimized") {
            cache.columns(
                width: 1_366,
                visibleStart: 17.8,
                visibleEnd: 41.3,
                maxHeight: 14,
                speechRanges: speechRanges
            )
        }

        XCTAssertEqual(optimized, legacyOptimized)
    }

    func testDetailedWaveformColumnMemoReusesSubColumnPlaybackWindowJitter() {
        let peaks = (0..<2_400).map { index in
            Float((sin(Double(index) / 5.0) + 1.0) * 0.5)
        }
        let cache = WaveformLowResolutionCache.build(
            peaks: peaks,
            duration: 120,
            fps: 30,
            sourceID: "memo-playback.mov",
            maxLevels: 8
        )
        let memo = DetailedWaveformColumnMemo()
        let width = 100
        let visibleStart = 10.0
        let visibleEnd = 20.0
        let secondsPerColumn = (visibleEnd - visibleStart) / Double(width)
        let speechRanges = [WaveformSpeechRange(start: 12.0, end: 13.5)]

        let first = memo.columns(
            cache: cache,
            width: width,
            visibleStart: visibleStart,
            visibleEnd: visibleEnd,
            maxHeight: 14,
            speechRanges: speechRanges
        )
        let subColumnShift = secondsPerColumn * 0.45
        let reused = memo.columns(
            cache: cache,
            width: width,
            visibleStart: visibleStart + subColumnShift,
            visibleEnd: visibleEnd + subColumnShift,
            maxHeight: 14,
            speechRanges: speechRanges
        )

        XCTAssertEqual(first, reused)
        XCTAssertEqual(memo.debugComputationCount, 1)

        let nextColumnShift = secondsPerColumn * 1.2
        _ = memo.columns(
            cache: cache,
            width: width,
            visibleStart: visibleStart + nextColumnShift,
            visibleEnd: visibleEnd + nextColumnShift,
            maxHeight: 14,
            speechRanges: speechRanges
        )

        XCTAssertEqual(memo.debugComputationCount, 2)
    }

    func testWaveformColumnBenchmarkReportsBaselineAndOptimizedTiming() {
        var peaks: [Float] = []
        peaks.reserveCapacity(180_000)
        for index in 0..<180_000 {
            let sine = sin(Double(index) / 6.0)
            let cosine = cos(Double(index) / 17.0)
            peaks.append(Float((sine + cosine + 2.0) * 0.25))
        }
        let cache = WaveformLowResolutionCache.build(
            peaks: peaks,
            duration: 1_800,
            fps: 29.97,
            sourceID: "long-benchmark.mov",
            maxLevels: 8
        )
        let width = 2_048
        let iterations = 120
        let baselineMS = benchmarkMilliseconds {
            withWaveformColumnMode("baseline") {
                for offset in 0..<iterations {
                    _ = cache.columns(
                        width: width,
                        visibleStart: Double(offset) * 0.25,
                        visibleEnd: Double(offset) * 0.25 + 10,
                        maxHeight: 14
                    )
                }
            }
        }
        let optimizedMS = benchmarkMilliseconds {
            withWaveformColumnMode("optimized") {
                for offset in 0..<iterations {
                    _ = cache.columns(
                        width: width,
                        visibleStart: Double(offset) * 0.25,
                        visibleEnd: Double(offset) * 0.25 + 10,
                        maxHeight: 14
                    )
                }
            }
        }

        print("BENCHMARK waveform_columns baseline_ms=\(formatted(baselineMS)) optimized_ms=\(formatted(optimizedMS)) iterations=\(iterations) width=\(width)")
        XCTAssertGreaterThanOrEqual(baselineMS, 0)
        XCTAssertGreaterThanOrEqual(optimizedMS, 0)
    }

    func testWaveformColumnBenchmarkReportsLegacyAndOptimizedTiming() {
        var peaks: [Float] = []
        peaks.reserveCapacity(180_000)
        for index in 0..<180_000 {
            let sine = sin(Double(index) / 6.0)
            let cosine = cos(Double(index) / 17.0)
            peaks.append(Float((sine + cosine + 2.0) * 0.25))
        }
        let cache = WaveformLowResolutionCache.build(
            peaks: peaks,
            duration: 1_800,
            fps: 29.97,
            sourceID: "long-optimized-benchmark.mov",
            maxLevels: 8
        )
        let speechRanges = stride(from: 0.0, to: 1_800.0, by: 1.2).map { start in
            WaveformSpeechRange(start: start, end: min(1_800, start + 0.48))
        }
        let width = 2_048
        let iterations = 120
        let legacyMS = benchmarkMilliseconds {
            withWaveformColumnMode("optimized_legacy") {
                for offset in 0..<iterations {
                    _ = cache.columns(
                        width: width,
                        visibleStart: Double(offset) * 0.25,
                        visibleEnd: Double(offset) * 0.25 + 10,
                        maxHeight: 14,
                        speechRanges: speechRanges
                    )
                }
            }
        }
        let optimizedMS = benchmarkMilliseconds {
            withWaveformColumnMode("optimized") {
                for offset in 0..<iterations {
                    _ = cache.columns(
                        width: width,
                        visibleStart: Double(offset) * 0.25,
                        visibleEnd: Double(offset) * 0.25 + 10,
                        maxHeight: 14,
                        speechRanges: speechRanges
                    )
                }
            }
        }

        print("BENCHMARK waveform_columns_optimized legacy_ms=\(formatted(legacyMS)) optimized_ms=\(formatted(optimizedMS)) iterations=\(iterations) width=\(width) speech_ranges=\(speechRanges.count)")
        XCTAssertGreaterThanOrEqual(legacyMS, 0)
        XCTAssertGreaterThanOrEqual(optimizedMS, 0)
    }

    private func withWaveformColumnMode<T>(_ mode: String, _ body: () -> T) -> T {
        let key = "AISS_WAVEFORM_COLUMNS_MODE"
        let previous = ProcessInfo.processInfo.environment[key]
        setenv(key, mode, 1)
        defer {
            if let previous {
                setenv(key, previous, 1)
            } else {
                unsetenv(key)
            }
        }
        return body()
    }

    private func benchmarkMilliseconds(_ body: () -> Void) -> Double {
        let start = CFAbsoluteTimeGetCurrent()
        body()
        return (CFAbsoluteTimeGetCurrent() - start) * 1_000
    }

    private func formatted(_ value: Double) -> String {
        String(format: "%.3f", value)
    }
}
