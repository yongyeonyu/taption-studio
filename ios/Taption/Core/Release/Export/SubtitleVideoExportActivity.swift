import Foundation

nonisolated struct SubtitleVideoExportActivity: Equatable, Sendable {
    enum Stage: String, Sendable { case preparingEncoder, rasterizing, encoding, cooling, finalizing }
    let stage: Stage
    var completedFrames = 0
    var totalFrames = 0
}

/// Static subtitle pixels can change only at cue boundaries. Configured avatar
/// animation keeps the original per-frame evaluation inside a visible cue.
/// No encoded timestamps, duration, overlap ordering or frame rate are changed.
nonisolated struct SubtitleVideoExportEvaluationSchedule {
    let boundaries: [Int]
    let totalFrames: Int
    let animates: Bool

    init(boundaries: [Int], totalFrames: Int, animates: Bool) {
        self.totalFrames = max(0, totalFrames)
        self.boundaries = Array(Set(boundaries.filter { $0 > 0 && $0 < totalFrames } + [max(0, totalFrames)])).sorted()
        self.animates = animates
    }

    func nextFrame(after frame: Int, hasVisibleCue: Bool) -> Int {
        if animates && hasVisibleCue { return min(totalFrames, frame + 1) }
        var low = 0
        var high = boundaries.count
        while low < high {
            let middle = (low + high) / 2
            if boundaries[middle] <= frame { low = middle + 1 } else { high = middle }
        }
        return low < boundaries.count ? boundaries[low] : totalFrames
    }
}
