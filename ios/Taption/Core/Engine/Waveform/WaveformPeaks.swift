import Foundation
import TaptionCoreEngine

/// App-domain result kept source-compatible while the waveform kernel moves
/// behind the local engine package boundary.
nonisolated struct WaveformPeakResult: Equatable, Sendable {
    let waveform: [Float]
    let duration: TimeInterval
}

/// Compatibility bridge while callers migrate in the documented order.
/// The executable peak algorithms live in the UI-free local package.
enum WaveformPeaks {
    nonisolated static let sampleRate = TaptionCoreEngine.WaveformPeaks.sampleRate
    nonisolated static let pointsPerSecond = TaptionCoreEngine.WaveformPeaks.pointsPerSecond
    nonisolated static let maxDisplayPoints = TaptionCoreEngine.WaveformPeaks.maxDisplayPoints

    nonisolated static func downsample(
        _ samples: [Float],
        sampleRate: Int = Self.sampleRate,
        pointsPerSecond: Int = Self.pointsPerSecond,
        duration: TimeInterval? = nil
    ) -> WaveformPeakResult {
        let result = TaptionCoreEngine.WaveformPeaks.downsample(
            samples,
            sampleRate: sampleRate,
            pointsPerSecond: pointsPerSecond,
            duration: duration
        )
        return WaveformPeakResult(waveform: result.waveform, duration: result.duration)
    }

    nonisolated static func normalize(_ peaks: [Float]) -> [Float] {
        TaptionCoreEngine.WaveformPeaks.normalize(peaks)
    }

    nonisolated static func displayDownsample(
        _ peaks: [Float],
        maxPoints: Int = Self.maxDisplayPoints
    ) -> [Float] {
        TaptionCoreEngine.WaveformPeaks.displayDownsample(peaks, maxPoints: maxPoints)
    }
}
