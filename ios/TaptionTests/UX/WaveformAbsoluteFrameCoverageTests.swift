import Testing
@testable import Taption
import Foundation

@Suite("Waveform timeline coverage diagnostics")
struct WaveformTimelineCoverageDiagnosticsTests {
    @Test("A full-length waveform remains exact when its final media is silent")
    func fullCoverageWithTrailingSilence() {
        let fps = 60_000.0 / 1_001.0
        let totalFrames = 103_849
        let duration = FrameTimeQuantizer.time(for: totalFrames, fps: fps)
        let peakCount = 166_324
        var peaks = Array(repeating: Float(0.25), count: peakCount)
        let trailingFrames = 180
        let trailingPeakCount = Int(
            ceil(
                FrameTimeQuantizer.time(for: trailingFrames, fps: fps)
                    * Double(peakCount)
                    / duration
            )
        )
        peaks.replaceSubrange(
            (peakCount - trailingPeakCount)..<peakCount,
            with: repeatElement(Float.zero, count: trailingPeakCount)
        )

        let result = WaveformTimelineCoverageDiagnostics.evaluate(
            peaks: peaks,
            descriptorDuration: duration,
            sourcePointsPerSecond: Double(peakCount) / duration,
            totalFrames: totalFrames,
            fps: fps,
            speechRanges: []
        )

        #expect(result.descriptorEndFrame == totalFrames)
        #expect(result.peakCoverageEndFrame == totalFrames)
        #expect(result.endpointDeltaFrames == 0)
        #expect(result.isWaveformCoverageExact)
        #expect(result.trailingSilentFrames >= trailingFrames - 1)
        #expect(result.trailingSilentFrames <= trailingFrames + 1)
    }

    @Test("VAD uses the same absolute frame endpoint and rejects overflow")
    func vadAbsoluteFrameEndpoint() {
        let fps = 30_000.0 / 1_001.0
        let totalFrames = 27_923
        let duration = FrameTimeQuantizer.time(for: totalFrames, fps: fps)
        let peaks = Array(repeating: Float(0.5), count: 44_721)
        let valid = WaveformTimelineCoverageDiagnostics.evaluate(
            peaks: peaks,
            descriptorDuration: duration,
            sourcePointsPerSecond: Double(peaks.count) / duration,
            totalFrames: totalFrames,
            fps: fps,
            speechRanges: [WaveformSpeechRange(start: 0, end: duration)]
        )
        let overflow = WaveformTimelineCoverageDiagnostics.evaluate(
            peaks: peaks,
            descriptorDuration: duration,
            sourcePointsPerSecond: Double(peaks.count) / duration,
            totalFrames: totalFrames,
            fps: fps,
            speechRanges: [
                WaveformSpeechRange(
                    start: duration - 0.1,
                    end: duration + FrameTimeQuantizer.time(for: 3, fps: fps)
                )
            ]
        )

        #expect(valid.lastSpeechEndFrame == totalFrames)
        #expect(valid.isVADWithinTimeline)
        #expect(!overflow.isVADWithinTimeline)
        #expect(overflow.vadRangeOutsideTimelineCount == 1)
    }
}

struct WaveformAbsoluteFrameCoverageTests {
    @Test func baselineCoverageEndsAtTheExactFinalVideoFrame() throws {
        let fps = 60_000.0 / 1_001.0
        let totalFrames = 27_923
        let duration = FrameTimeQuantizer.time(
            for: totalFrames,
            fps: fps
        )
        let coverage = WaveformAbsoluteFrameCoverage(
            waveformDuration: duration,
            fps: fps
        )

        #expect(coverage.totalFrames == totalFrames)
        #expect(abs(coverage.duration - duration) < 0.000_000_001)

        let layout = try #require(
            coverage.visibleLayout(
                for: (duration - 2)...(duration + 1)
            )
        )
        #expect(abs(layout.sampleEnd - duration) < 0.000_000_001)
        #expect(layout.sampleEnd == coverage.duration)
        #expect(layout.widthFraction > 0)
    }

    @Test func silentColumnsRemainVisibleThroughTheFinalFrame() {
        let scale: CGFloat = 2
        let bounds = CGRect(x: 0, y: 0, width: 100, height: 40)
        let silentColumn = DetailedWaveformLayout.symmetricColumnRect(
            x: 99,
            width: 1,
            amplitude: 0,
            in: bounds,
            displayScale: scale
        )

        #expect(abs(silentColumn.height - (1 / scale)) < 0.000_001)
        #expect(silentColumn.midY == bounds.midY)

        let audibleColumn = DetailedWaveformLayout.symmetricColumnRect(
            x: 0,
            width: 1,
            amplitude: 4,
            in: bounds,
            displayScale: scale
        )
        #expect(audibleColumn.height == 8)
        #expect(audibleColumn.midY == bounds.midY)
        #expect(bounds.midY - audibleColumn.minY == audibleColumn.maxY - bounds.midY)
    }
}
