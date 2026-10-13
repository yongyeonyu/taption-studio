import Foundation

/// Converts a completed VAD speech result into half-open timeline-frame ranges.
/// The media endpoints are treated exactly like interior gaps. A speech-free
/// result is deliberately not an instruction to delete the whole project.
nonisolated enum SilenceCutFramePolicy {
    static let defaultMinimumSilenceSeconds = 0.5
    static let defaultSpeechGuardSeconds = 0.2

    static func normalizedMinimumSilenceSeconds(_ value: Double) -> Double {
        normalizedTenths(value, minimum: 0.1, maximum: 3.0,
                         fallback: defaultMinimumSilenceSeconds)
    }

    static func normalizedSpeechGuardSeconds(_ value: Double) -> Double {
        normalizedTenths(value, minimum: 0.1, maximum: 1.0,
                         fallback: defaultSpeechGuardSeconds)
    }

    private static func normalizedTenths(
        _ value: Double, minimum: Double, maximum: Double, fallback: Double
    ) -> Double {
        guard value.isFinite else { return fallback }
        return (min(maximum, max(minimum, value)) * 10).rounded() / 10
    }

    static func removableRanges(
        speechRanges: [WaveformSpeechRange],
        totalFrames: Int,
        fps: Double,
        minimumSilenceSeconds: Double = defaultMinimumSilenceSeconds,
        speechGuardSeconds: Double = defaultSpeechGuardSeconds
    ) -> [Range<Int>] {
        guard totalFrames > 1, fps.isFinite, fps > 0, !speechRanges.isEmpty else {
            return []
        }
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let guardFrames = max(0, FrameClockSync.frame(
            for: normalizedSpeechGuardSeconds(speechGuardSeconds),
            fps: normalizedFPS, mode: .ceil
        ))
        let minimumFrames = max(1, FrameClockSync.frame(
            for: normalizedMinimumSilenceSeconds(minimumSilenceSeconds),
            fps: normalizedFPS, mode: .ceil
        ))
        let duration = Double(totalFrames) / normalizedFPS
        // A partial VAD result is not proof that its unreported intervals are
        // silent. Fail closed before deriving any destructive complement.
        guard speechRanges.allSatisfy({
            $0.start.isFinite && $0.end.isFinite && $0.start >= 0
                && $0.start < duration && $0.end > $0.start
                && $0.end <= duration + 1 / normalizedFPS
        }) else { return [] }
        let speech = speechRanges.compactMap { range -> Range<Int>? in
            let start = max(0, FrameClockSync.frame(
                for: range.start, fps: normalizedFPS, mode: .floor
            ))
            let end = min(totalFrames, FrameClockSync.frame(
                for: range.end, fps: normalizedFPS, mode: .ceil
            ))
            return start < end ? start..<end : nil
        }.sorted { lhs, rhs in lhs.lowerBound < rhs.lowerBound }
        guard speech.count == speechRanges.count else { return [] }

        var merged: [Range<Int>] = []
        for range in speech {
            if let previous = merged.last, range.lowerBound <= previous.upperBound {
                merged[merged.count - 1] = previous.lowerBound..<max(
                    previous.upperBound, range.upperBound
                )
            } else {
                merged.append(range)
            }
        }
        var silent: [Range<Int>] = []
        var cursor = 0
        for (index, spoken) in merged.enumerated() {
            if spoken.lowerBound - cursor >= minimumFrames {
                let start = cursor + (index == 0 ? 0 : guardFrames)
                let end = spoken.lowerBound - guardFrames
                if start < end { silent.append(start..<end) }
            }
            cursor = spoken.upperBound
        }
        if totalFrames - cursor >= minimumFrames {
            let start = cursor + guardFrames
            if start < totalFrames { silent.append(start..<totalFrames) }
        }
        return silent
    }

    static func boundaryFrames(for ranges: [Range<Int>], totalFrames: Int) -> [Int] {
        Array(Set(ranges.flatMap { [$0.lowerBound, $0.upperBound] }
            .filter { $0 > 0 && $0 < totalFrames })).sorted()
    }
}
