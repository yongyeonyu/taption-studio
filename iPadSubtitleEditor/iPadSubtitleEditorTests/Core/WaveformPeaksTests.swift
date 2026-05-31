import XCTest
@testable import iPadSubtitleEditor

final class WaveformPeaksTests: XCTestCase {
    func testDownsampleNormalizesPeakValues() {
        var samples = Array(repeating: Float(0), count: 2_000)
        for index in 100..<110 {
            samples[index] = 0.5
        }
        for index in 1_000..<1_010 {
            samples[index] = -1.0
        }

        let result = WaveformPeaks.downsample(samples)

        XCTAssertEqual(result.waveform.count, 100)
        XCTAssertEqual(result.duration, 1.0, accuracy: 0.001)
        XCTAssertEqual(result.waveform.max() ?? 0, 1.0, accuracy: 0.0001)
    }

    func testNormalizeMatchesDesktopMaxPeakScalingWithoutPercentileBoost() {
        let peaks = Array(repeating: Float(0.1), count: 100) + [1.0]

        let normalized = WaveformPeaks.normalize(peaks)

        XCTAssertEqual(normalized.dropLast().max() ?? 0, 0.1, accuracy: 0.0001)
        XCTAssertEqual(normalized.last ?? 0, 1.0, accuracy: 0.0001)
    }

    func testNormalizeKeepsSilentWaveformStable() {
        let normalized = WaveformPeaks.normalize([0, 0, 0])

        XCTAssertEqual(normalized, [0, 0, 0])
    }

    func testDisplayDownsampleCapsLongWaveformsForDrawing() {
        let peaks = (0..<10_000).map { Float($0 % 10) / 10.0 }

        let display = WaveformPeaks.displayDownsample(peaks, maxPoints: 1_000)

        XCTAssertLessThanOrEqual(display.count, 1_000)
        XCTAssertEqual(display.max() ?? 0, 1.0, accuracy: 0.0001)
    }
}
