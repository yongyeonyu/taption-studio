import Combine
import Foundation

nonisolated struct WaveformSpeechOverlayMergeSignature: Equatable, Sendable {
    let fpsMilliframe: Int64
    let ranges: [RangeSignature]

    nonisolated struct RangeSignature: Equatable, Sendable {
        let startMicros: Int64
        let endMicros: Int64
    }

    init(speechRanges: [WaveformSpeechRange], fps: Double) {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        fpsMilliframe = Int64(
            FrameTimeQuantizer.rateCacheKey(fps: normalizedFPS)
        )
        ranges = speechRanges.map { range in
            RangeSignature(
                startMicros: Int64((range.start * 1_000_000).rounded()),
                endMicros: Int64((range.end * 1_000_000).rounded())
            )
        }
    }
}

nonisolated enum WaveformSpeechOverlayMergePolicy {
    static func snappedMergedRanges(
        _ speechRanges: [WaveformSpeechRange],
        fps: Double
    ) -> [WaveformSpeechRange] {
        guard !speechRanges.isEmpty else { return [] }

        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let snapped = speechRanges.map { range -> WaveformSpeechRange in
            let startFrame = FrameClockSync.frame(for: range.start, fps: normalizedFPS, mode: .nearest)
            let endFrame = max(
                startFrame + 1,
                FrameClockSync.frame(for: range.end, fps: normalizedFPS, mode: .nearest)
            )
            return WaveformSpeechRange(
                start: FrameClockSync.time(for: startFrame, fps: normalizedFPS),
                end: FrameClockSync.time(for: endFrame, fps: normalizedFPS)
            )
        }

        let sorted = snapped.sorted { lhs, rhs in
            if lhs.start == rhs.start {
                return lhs.end < rhs.end
            }
            return lhs.start < rhs.start
        }
        var merged: [WaveformSpeechRange] = []
        merged.reserveCapacity(sorted.count)
        for range in sorted {
            guard var current = merged.popLast() else {
                merged.append(range)
                continue
            }
            if range.start <= current.end {
                current = WaveformSpeechRange(start: current.start, end: max(current.end, range.end))
                merged.append(current)
            } else {
                merged.append(current)
                merged.append(range)
            }
        }
        return merged
    }
}

@MainActor
final class WaveformSpeechOverlayMergeCache: ObservableObject {
    private var lastSignature: WaveformSpeechOverlayMergeSignature?
    private var lastMergedRanges: [WaveformSpeechRange] = []
    private(set) var rebuildCount = 0

    func mergedRanges(
        speechRanges: [WaveformSpeechRange],
        fps: Double
    ) -> [WaveformSpeechRange] {
        let signature = WaveformSpeechOverlayMergeSignature(speechRanges: speechRanges, fps: fps)
        if signature == lastSignature {
            return lastMergedRanges
        }
        let merged = WaveformSpeechOverlayMergePolicy.snappedMergedRanges(
            speechRanges,
            fps: fps
        )
        lastSignature = signature
        lastMergedRanges = merged
        rebuildCount += 1
        return merged
    }
}
