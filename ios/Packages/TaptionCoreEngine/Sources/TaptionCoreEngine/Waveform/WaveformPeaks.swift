import Foundation

/// A UI-free waveform result. The caller owns extraction, caching and display.
@frozen public struct WaveformPeakResult: Equatable, Sendable {
    public let waveform: [Float]
    public let duration: TimeInterval

    public init(waveform: [Float], duration: TimeInterval) {
        self.waveform = waveform
        self.duration = duration
    }
}

/// Stable waveform peak reduction and normalization algorithms.
///
/// This type intentionally has no renderer, feature-store, logging or media
/// ownership dependency so waveform extraction can be reused independently of
/// the app UI.
public enum WaveformPeaks {
    public static let sampleRate = 2_000
    public static let pointsPerSecond = 100
    public static let maxDisplayPoints = 96_000

    public static func downsample(
        _ samples: [Float],
        sampleRate: Int = Self.sampleRate,
        pointsPerSecond: Int = Self.pointsPerSecond,
        duration: TimeInterval? = nil
    ) -> WaveformPeakResult {
        guard samples.count >= 2, sampleRate > 0, pointsPerSecond > 0 else {
            return WaveformPeakResult(waveform: [], duration: 0)
        }

        var resolvedDuration = duration ?? 0
        if resolvedDuration <= 0 {
            resolvedDuration = Double(samples.count) / Double(sampleRate)
        }

        let totalPoints = max(1, Int(resolvedDuration * Double(pointsPerSecond)))
        let chunkSize = max(1, samples.count / totalPoints)
        let trimmedCount = (samples.count / chunkSize) * chunkSize
        guard trimmedCount > 0 else {
            return WaveformPeakResult(waveform: [], duration: 0)
        }

        var peaks: [Float] = []
        peaks.reserveCapacity(min(totalPoints, trimmedCount / chunkSize))
        var cursor = 0
        while cursor + chunkSize <= trimmedCount, peaks.count < totalPoints {
            let end = cursor + chunkSize
            var peak: Float = 0
            while cursor < end {
                peak = max(peak, abs(samples[cursor]))
                cursor += 1
            }
            peaks.append(peak)
        }

        if let maxPeak = peaks.max(), maxPeak > 0.000001 {
            peaks = peaks.map { $0 / maxPeak }
        }

        return WaveformPeakResult(waveform: peaks, duration: resolvedDuration)
    }

    public static func normalize(_ peaks: [Float]) -> [Float] {
        guard let maxPeak = peaks.max(), maxPeak > 0.000001 else {
            return peaks
        }
        return peaks.map { max(0, min(1, $0 / maxPeak)) }
    }

    public static func displayDownsample(
        _ peaks: [Float],
        maxPoints: Int = Self.maxDisplayPoints
    ) -> [Float] {
        guard maxPoints > 0, peaks.count > maxPoints else {
            return peaks
        }

        let chunkSize = max(1, Int(ceil(Double(peaks.count) / Double(maxPoints))))
        var displayPeaks: [Float] = []
        displayPeaks.reserveCapacity(maxPoints)

        var cursor = 0
        while cursor < peaks.count {
            let end = min(cursor + chunkSize, peaks.count)
            displayPeaks.append(peaks[cursor..<end].max() ?? 0)
            cursor = end
        }

        return normalize(displayPeaks)
    }
}
