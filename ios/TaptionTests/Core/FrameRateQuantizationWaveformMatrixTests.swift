import Foundation
import Testing
@testable import Taption

struct FrameRateQuantizationWaveformMatrixTests {
    private struct RateExpectation {
        let inputFPS: Double
        let numerator: Int
        let denominator: Int

        var canonicalFPS: Double {
            Double(numerator) / Double(denominator)
        }

        var signature: String {
            "\(numerator)/\(denominator)"
        }
    }

    private static let rates = [
        RateExpectation(inputFPS: 23.976, numerator: 24_000, denominator: 1_001),
        RateExpectation(inputFPS: 24, numerator: 24, denominator: 1),
        RateExpectation(inputFPS: 25, numerator: 25, denominator: 1),
        RateExpectation(inputFPS: 29.97, numerator: 30_000, denominator: 1_001),
        RateExpectation(inputFPS: 30, numerator: 30, denominator: 1),
        RateExpectation(inputFPS: 50, numerator: 50, denominator: 1),
        RateExpectation(inputFPS: 59.94, numerator: 60_000, denominator: 1_001),
        RateExpectation(inputFPS: 60, numerator: 60, denominator: 1)
    ]

    @Test func canonicalRatesAndLongTimelineRoundTripsStayExact() {
        let longTimelineFrame = 1_000_000

        for rate in Self.rates {
            let normalizedFPS = FrameTimeQuantizer.normalizeFPS(rate.inputFPS)
            let oneFrameDuration = FrameTimeQuantizer.time(for: 1, fps: rate.inputFPS)
            let longTimelineTime = FrameTimeQuantizer.time(
                for: longTimelineFrame,
                fps: rate.inputFPS
            )
            let longTimelineCMTime = FrameTimeQuantizer.cmTime(
                for: longTimelineFrame,
                fps: rate.inputFPS
            )

            #expect(FrameTimeQuantizer.rateSignature(fps: rate.inputFPS) == rate.signature)
            #expect(abs(normalizedFPS - rate.canonicalFPS) < 0.000_000_001)
            #expect(
                abs(
                    oneFrameDuration
                        - (Double(rate.denominator) / Double(rate.numerator))
                ) < 0.000_000_000_001
            )
            #expect(
                FrameTimeQuantizer.frame(
                    for: longTimelineTime,
                    fps: rate.inputFPS,
                    mode: .nearest
                ) == longTimelineFrame
            )
            #expect(
                FrameTimeQuantizer.frame(
                    for: longTimelineCMTime,
                    fps: rate.inputFPS,
                    mode: .nearest
                ) == longTimelineFrame
            )
        }
    }

    @Test func roundingModesResolveSubframeBoundariesAtEverySupportedRate() {
        let baseFrame = 100_000

        for rate in Self.rates {
            let exactBoundary = FrameTimeQuantizer.time(
                for: baseFrame,
                fps: rate.inputFPS
            )
            let belowHalfFrame = FrameTimeQuantizer.time(
                forFrameCount: Double(baseFrame) + 0.49,
                fps: rate.inputFPS
            )
            let exactHalfFrame = FrameTimeQuantizer.time(
                forFrameCount: Double(baseFrame) + 0.5,
                fps: rate.inputFPS
            )

            #expect(
                FrameTimeQuantizer.frame(
                    for: exactBoundary,
                    fps: rate.inputFPS,
                    mode: .floor
                ) == baseFrame
            )
            #expect(
                FrameTimeQuantizer.frame(
                    for: exactBoundary,
                    fps: rate.inputFPS,
                    mode: .ceil
                ) == baseFrame
            )
            #expect(
                FrameTimeQuantizer.frame(
                    for: belowHalfFrame,
                    fps: rate.inputFPS,
                    mode: .floor
                ) == baseFrame
            )
            #expect(
                FrameTimeQuantizer.frame(
                    for: belowHalfFrame,
                    fps: rate.inputFPS,
                    mode: .nearest
                ) == baseFrame
            )
            #expect(
                FrameTimeQuantizer.frame(
                    for: belowHalfFrame,
                    fps: rate.inputFPS,
                    mode: .ceil
                ) == baseFrame + 1
            )
            #expect(
                FrameTimeQuantizer.frame(
                    for: exactHalfFrame,
                    fps: rate.inputFPS,
                    mode: .nearest
                ) == baseFrame + 1
            )
        }
    }

    @Test func thirtyMinuteWaveformGenerationCoversTheExactFinalFrame() {
        let durationSeconds = 30.0 * 60.0
        let pointsPerSecond = 96
        let sampleRate = 48_000.0

        for rate in Self.rates {
            let totalFrames = FrameTimeQuantizer.frameCount(
                duration: durationSeconds,
                fps: rate.inputFPS
            )
            let frameAlignedDuration = FrameTimeQuantizer.time(
                for: totalFrames,
                fps: rate.inputFPS
            )
            let pointCount = AudioWaveformExtractor.waveformPointCount(
                duration: frameAlignedDuration,
                pointsPerSecond: pointsPerSecond
            )
            let expectedPointCount = max(
                1,
                Int(ceil(frameAlignedDuration * Double(pointsPerSecond)))
            )
            let finalAudioSampleIndex = max(
                0,
                Int(ceil(frameAlignedDuration * sampleRate)) - 1
            )
            let finalPeakIndex = AudioWaveformExtractor.timelinePeakIndex(
                sampleIndex: finalAudioSampleIndex,
                sampleRate: sampleRate,
                pointsPerSecond: pointsPerSecond
            )
            let coverage = WaveformAbsoluteFrameCoverage(
                waveformDuration: frameAlignedDuration,
                fps: rate.inputFPS
            )
            let authoritativeDuration = WaveformVideoDurationContract.authoritativeDuration(
                totalFrames: totalFrames,
                fps: rate.inputFPS,
                fallback: 0
            )
            let generatedCoverageEnd = Double(pointCount) / Double(pointsPerSecond)

            #expect(pointCount == expectedPointCount)
            #expect(finalPeakIndex == pointCount - 1)
            #expect(generatedCoverageEnd >= frameAlignedDuration)
            #expect(
                generatedCoverageEnd - frameAlignedDuration
                    <= (1.0 / Double(pointsPerSecond)) + 0.000_000_001
            )
            #expect(coverage.totalFrames == totalFrames)
            #expect(abs(coverage.duration - frameAlignedDuration) < 0.000_000_001)
            #expect(abs(authoritativeDuration - frameAlignedDuration) < 0.000_000_001)
        }
    }
}
