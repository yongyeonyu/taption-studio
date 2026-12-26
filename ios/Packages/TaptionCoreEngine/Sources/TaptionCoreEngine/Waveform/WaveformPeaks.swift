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
        if !resolvedDuration.isFinite || resolvedDuration <= 0 {
            resolvedDuration = Double(samples.count) / Double(sampleRate)
        }

        // No output column can contain more than one distinct sample when
        // the requested grid is denser than the input. Clamp before converting
        // to Int, including when the duration product overflows to infinity.
        let requestedPoints = resolvedDuration * Double(pointsPerSecond)
        let totalPoints = requestedPoints >= Double(samples.count)
            ? samples.count
            : max(1, Int(requestedPoints))
        let chunkSize = samples.count / totalPoints
        let remainder = samples.count % totalPoints

        var peaks: [Float] = []
        peaks.reserveCapacity(totalPoints)
        var cursor = 0
        var remainderCarry = 0
        for _ in 0..<totalPoints {
            // Distribute the remaining samples across the grid without
            // overflowing an index or discarding the tail of the recording.
            var count = chunkSize
            if remainderCarry >= totalPoints - remainder {
                remainderCarry -= totalPoints - remainder
                count += 1
            } else {
                remainderCarry += remainder
            }
            let end = cursor + count
            var peak: Float = 0
            while cursor < end {
                peak = max(peak, abs(samples[cursor]))
                cursor += 1
            }
            peaks.append(peak)
        }

        if let maxPeak = peaks.max(), maxPeak > 0.000001 {
            for index in peaks.indices {
                peaks[index] /= maxPeak
            }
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
