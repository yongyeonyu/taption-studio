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

    func testExtendingTimelinePadsEveryLevelWithExplicitSilence() {
        let cache = WaveformLowResolutionCache.build(
            peaks: [0.25, 1, 0.5, 0.75],
            duration: 2,
            fps: 30,
            sourceID: "black-tail.mov",
            maxLevels: 3
        )

        let extended = cache.extendingWithSilence(toDuration: 4)

        XCTAssertEqual(extended.descriptor.duration, 4, accuracy: 0.0001)
        XCTAssertEqual(extended.descriptor.sourcePointsPerSecond, 2, accuracy: 0.0001)
        XCTAssertEqual(extended.descriptor.sourcePeakCount, 8)
        XCTAssertEqual(extended.levels.map(\.peakCount), [8, 4, 2])
        XCTAssertEqual(Array(extended.levels[0].peaks.prefix(4)), cache.levels[0].peaks)
        XCTAssertTrue(extended.levels[0].peaks.suffix(4).allSatisfy { $0 == 0 })
        XCTAssertTrue(extended.levels[1].peaks.suffix(2).allSatisfy { $0 == 0 })
        XCTAssertTrue(extended.levels[2].peaks.suffix(1).allSatisfy { $0 == 0 })
    }

    func testPreviewPaddingShiftsEveryWaveformLevelAfterLeadingSilence() {
        let cache = WaveformLowResolutionCache.build(
            peaks: [0.25, 1, 0.5, 0.75],
            duration: 2,
            fps: 30,
            sourceID: "front-and-tail.mov",
            maxLevels: 3
        )

        let padded = cache.paddingWithSilence(
            leadingDuration: 1,
            toDuration: 4
        )

        XCTAssertEqual(padded.descriptor.duration, 4, accuracy: 0.0001)
        XCTAssertEqual(padded.descriptor.sourcePointsPerSecond, 2, accuracy: 0.0001)
        XCTAssertEqual(padded.levels.map(\.peakCount), [8, 4, 2])
        XCTAssertEqual(Array(padded.levels[0].peaks[2..<6]), cache.levels[0].peaks)
        XCTAssertTrue(padded.levels[0].peaks.prefix(2).allSatisfy { $0 == 0 })
        XCTAssertTrue(padded.levels[0].peaks.suffix(2).allSatisfy { $0 == 0 })
        XCTAssertEqual(Array(padded.levels[1].peaks[1..<3]), cache.levels[1].peaks)
        XCTAssertEqual(Array(padded.levels[2].peaks[1..<2]), cache.levels[2].peaks)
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

    func testExactWidthColumnsDoNotShiftPeaksByFloatingPointAccumulation() {
        var peaks = Array(repeating: Float.zero, count: 1_001)
        peaks[8] = 1
        peaks[96] = 0.75
        let duration = FrameTimeQuantizer.time(
            for: 625,
            fps: 60_000.0 / 1_001.0
        )
        let cache = WaveformLowResolutionCache.build(
            peaks: peaks,
            duration: duration,
            fps: 60_000.0 / 1_001.0,
            sourceID: "exact-columns.mov",
            maxLevels: 1
        )

        for mode in [
            TimelineRenderPerformanceTuning.WaveformColumnMode.baseline,
            .optimizedLegacy,
            .optimized
        ] {
            let columns = cache.columns(
                width: peaks.count,
                visibleStart: 0,
                visibleEnd: duration,
                maxHeight: 14,
                mode: mode
            )
            XCTAssertEqual(columns[8].peak, 1, "mode=\(mode)")
            XCTAssertEqual(columns[96].peak, 0.75, "mode=\(mode)")
            XCTAssertEqual(columns[9].peak, 0, "mode=\(mode)")
        }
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
        let baseline = withWaveformColumnMode("baseline") { mode in
            cache.columns(
                width: 1_366,
                visibleStart: 33.2,
                visibleEnd: 43.2,
                maxHeight: 14,
                speechRanges: [
                    WaveformSpeechRange(start: 34, end: 36.4),
                    WaveformSpeechRange(start: 39.5, end: 41.1)
                ],
                mode: mode
            )
        }
        let optimized = withWaveformColumnMode("optimized") { mode in
            cache.columns(
                width: 1_366,
                visibleStart: 33.2,
                visibleEnd: 43.2,
                maxHeight: 14,
                speechRanges: [
                    WaveformSpeechRange(start: 34, end: 36.4),
                    WaveformSpeechRange(start: 39.5, end: 41.1)
                ],
                mode: mode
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

        let legacyOptimized = withWaveformColumnMode("optimized_legacy") { mode in
            cache.columns(
                width: 1_366,
                visibleStart: 17.8,
                visibleEnd: 41.3,
                maxHeight: 14,
                speechRanges: speechRanges,
                mode: mode
            )
        }
        let optimized = withWaveformColumnMode("optimized") { mode in
            cache.columns(
                width: 1_366,
                visibleStart: 17.8,
                visibleEnd: 41.3,
                maxHeight: 14,
                speechRanges: speechRanges,
                mode: mode
            )
        }

        XCTAssertEqual(optimized, legacyOptimized)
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
            withWaveformColumnMode("baseline") { mode in
                for offset in 0..<iterations {
                    _ = cache.columns(
                        width: width,
                        visibleStart: Double(offset) * 0.25,
                        visibleEnd: Double(offset) * 0.25 + 10,
                        maxHeight: 14,
                        mode: mode
                    )
                }
            }
        }
        let optimizedMS = benchmarkMilliseconds {
            withWaveformColumnMode("optimized") { mode in
                for offset in 0..<iterations {
                    _ = cache.columns(
                        width: width,
                        visibleStart: Double(offset) * 0.25,
                        visibleEnd: Double(offset) * 0.25 + 10,
                        maxHeight: 14,
                        mode: mode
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
            withWaveformColumnMode("optimized_legacy") { mode in
                for offset in 0..<iterations {
                    _ = cache.columns(
                        width: width,
                        visibleStart: Double(offset) * 0.25,
                        visibleEnd: Double(offset) * 0.25 + 10,
                        maxHeight: 14,
                        speechRanges: speechRanges,
                        mode: mode
                    )
                }
            }
        }
        let optimizedMS = benchmarkMilliseconds {
            withWaveformColumnMode("optimized") { mode in
                for offset in 0..<iterations {
                    _ = cache.columns(
                        width: width,
                        visibleStart: Double(offset) * 0.25,
                        visibleEnd: Double(offset) * 0.25 + 10,
                        maxHeight: 14,
                        speechRanges: speechRanges,
                        mode: mode
                    )
                }
            }
        }

        print("BENCHMARK waveform_columns_optimized legacy_ms=\(formatted(legacyMS)) optimized_ms=\(formatted(optimizedMS)) iterations=\(iterations) width=\(width) speech_ranges=\(speechRanges.count)")
        XCTAssertGreaterThanOrEqual(legacyMS, 0)
        XCTAssertGreaterThanOrEqual(optimizedMS, 0)
    }

    // Slice-0a: the columns-mode flag is launch-frozen (static let), so an
    // in-process setenv would silently no-op and turn these parity/benchmark
    // tests into false confidence. The mode is injected directly instead.
    private func withWaveformColumnMode<T>(
        _ mode: String,
        _ body: (TimelineRenderPerformanceTuning.WaveformColumnMode) -> T
    ) -> T {
        guard let resolved = TimelineRenderPerformanceTuning.WaveformColumnMode(rawValue: mode) else {
            fatalError("unknown waveform column mode: \(mode)")
        }
        return body(resolved)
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
