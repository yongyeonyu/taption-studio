import Foundation

/// Request-local inspection coverage. All coordinates remain on the original
/// frame clock; skipped speech interiors are never concatenated into a movie.
nonisolated struct VideoCutAnalysisInspectionPlan: Equatable, Sendable {
    let totalFrames: Int
    let ranges: [Range<Int>]

    var inspectedFrameCount: Int { ranges.reduce(0) { $0 + $1.count } }
    var skippedFrameCount: Int { totalFrames - inspectedFrameCount }

    func contains(_ frame: Int) -> Bool {
        var low = 0
        var high = ranges.count
        while low < high {
            let mid = (low + high) / 2
            if ranges[mid].upperBound <= frame { low = mid + 1 } else { high = mid }
        }
        return low < ranges.count && ranges[low].contains(frame)
    }
}

nonisolated enum VideoCutAnalysisInspectionPolicy {
    static func plan(
        totalFrames: Int,
        fps: Double,
        precisionStep: Int,
        speechRanges: [WaveformSpeechRange],
        hasCompletedVAD: Bool
    ) -> VideoCutAnalysisInspectionPlan {
        let count = max(0, totalFrames)
        let full = VideoCutAnalysisInspectionPlan(
            totalFrames: count, ranges: count > 0 ? [0..<count] : []
        )
        guard count > 1, fps.isFinite, fps >= 1, fps <= 240,
              precisionStep <= 5, hasCompletedVAD, !speechRanges.isEmpty else { return full }
        let duration = Double(count) / fps
        guard speechRanges.allSatisfy({
            $0.start.isFinite && $0.end.isFinite && $0.start >= 0
                && $0.end > $0.start && $0.end <= duration + 1 / fps
        }) else { return full }

        // Strictly inside start+1 ... end-1: the exact one-second boundary
        // frame remains inspected. Preserve every supplied edge even when VAD
        // ranges overlap; merging speech first would erase those edge bands.
        var interiors: [Range<Int>] = []
        var protected: [Range<Int>] = []
        func frameRange(_ start: Double, _ end: Double, interior: Bool) -> Range<Int>? {
            let lower = interior ? floor(start * fps) + 1 : ceil(start * fps)
            let upper = interior ? ceil(end * fps) : floor(end * fps) + 1
            let a = Int(min(Double(count), max(0, lower)))
            let b = Int(min(Double(count), max(0, upper)))
            return a < b ? a..<b : nil
        }
        for speech in speechRanges {
            if speech.end - speech.start > 2,
               let interior = frameRange(speech.start + 1, speech.end - 1, interior: true) {
                interiors.append(interior)
            }
            for edge in [speech.start, speech.end] {
                if let band = frameRange(edge - 1, edge + 1, interior: false) {
                    protected.append(band)
                }
            }
        }
        let skipped = subtract(union(interiors), removing: union(protected))
        return VideoCutAnalysisInspectionPlan(
            totalFrames: count, ranges: subtract(full.ranges, removing: skipped)
        )
    }

    private static func union(_ ranges: [Range<Int>]) -> [Range<Int>] {
        var result: [Range<Int>] = []
        for range in ranges.sorted(by: { $0.lowerBound < $1.lowerBound }) {
            if let last = result.last, range.lowerBound <= last.upperBound {
                result[result.count - 1] = last.lowerBound..<max(last.upperBound, range.upperBound)
            } else { result.append(range) }
        }
        return result
    }

    private static func subtract(
        _ ranges: [Range<Int>], removing removals: [Range<Int>]
    ) -> [Range<Int>] {
        var result: [Range<Int>] = []
        var removalIndex = 0
        for range in ranges {
            var cursor = range.lowerBound
            while removalIndex < removals.count && removals[removalIndex].upperBound <= cursor {
                removalIndex += 1
            }
            var index = removalIndex
            while index < removals.count && removals[index].lowerBound < range.upperBound {
                let removal = removals[index]
                if cursor < removal.lowerBound { result.append(cursor..<min(range.upperBound, removal.lowerBound)) }
                cursor = max(cursor, removal.upperBound)
                if cursor >= range.upperBound { break }
                index += 1
            }
            if cursor < range.upperBound { result.append(cursor..<range.upperBound) }
        }
        return result
    }
}
