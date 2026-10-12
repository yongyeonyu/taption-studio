import Foundation

/// Converts a completed VAD speech result into half-open timeline-frame ranges.
/// The media endpoints are treated exactly like interior gaps. A speech-free
/// result is deliberately not an instruction to delete the whole project.
nonisolated enum SilenceCutFramePolicy {
    static let minimumSilenceSeconds = 0.5
    static let speechGuardSeconds = 0.2

    static func removableRanges(
        speechRanges: [WaveformSpeechRange],
        totalFrames: Int,
        fps: Double
    ) -> [Range<Int>] {
        guard totalFrames > 1, fps.isFinite, fps > 0, !speechRanges.isEmpty else {
            return []
        }
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let guardFrames = max(0, FrameClockSync.frame(
            for: speechGuardSeconds, fps: normalizedFPS, mode: .ceil
        ))
        let minimumFrames = max(1, FrameClockSync.frame(
            for: minimumSilenceSeconds, fps: normalizedFPS, mode: .ceil
        ))
        let speech = speechRanges.compactMap { range -> Range<Int>? in
            guard range.start.isFinite, range.end.isFinite, range.end > range.start else {
                return nil
            }
            let start = max(0, FrameClockSync.frame(
                for: range.start, fps: normalizedFPS, mode: .floor
            ))
            let end = min(totalFrames, FrameClockSync.frame(
                for: range.end, fps: normalizedFPS, mode: .ceil
            ))
            return start < end ? start..<end : nil
        }.sorted { lhs, rhs in lhs.lowerBound < rhs.lowerBound }
        guard !speech.isEmpty else { return [] }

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
