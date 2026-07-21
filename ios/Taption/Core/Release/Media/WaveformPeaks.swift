import Foundation

nonisolated struct WaveformPeakResult: Equatable, Sendable {
    let waveform: [Float]
    let duration: TimeInterval
    /// Extractor-selected output density (points per second) actually used to
    /// build `waveform`, when known. Carried explicitly so a downstream consumer
    /// (the NLE composition source-reuse synthesizer) never has to reverse-infer
    /// it from `round(peakCount / duration)` — that inference is wrong for short /
    /// ceil-rounded media (e.g. one 60 fps frame at 96 pps → 2 peaks → an inferred
    /// 120 pps). `nil` for legacy cache entries and callers that do not track
    /// density; consumers fall back to the inference only then.
    let pointsPerSecond: Int?

    init(waveform: [Float], duration: TimeInterval, pointsPerSecond: Int? = nil) {
        self.waveform = waveform
        self.duration = duration
        self.pointsPerSecond = pointsPerSecond
    }
}

enum WaveformPeaks {
    nonisolated static let sampleRate = 2_000
    nonisolated static let pointsPerSecond = 100
    nonisolated static let maxDisplayPoints = 96_000

    nonisolated static func downsample(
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

        return WaveformPeakResult(
            waveform: peaks,
            duration: resolvedDuration,
            pointsPerSecond: pointsPerSecond
        )
    }

    nonisolated static func normalize(_ peaks: [Float]) -> [Float] {
        guard let maxPeak = peaks.max(), maxPeak > 0.000001 else {
            return peaks
        }
        return peaks.map { max(0, min(1, $0 / maxPeak)) }
    }

    nonisolated static func displayDownsample(_ peaks: [Float], maxPoints: Int = Self.maxDisplayPoints) -> [Float] {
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
