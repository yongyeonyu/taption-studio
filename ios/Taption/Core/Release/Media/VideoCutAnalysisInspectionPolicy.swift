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

    /// Returns a tail plan starting at `startFrame` (clamped inside `0..<totalFrames`)
    /// so a resumed cut-analysis run skips already-confirmed leading windows (`BGRESM1224`).
    func scoped(startingAtFrame startFrame: Int) -> VideoCutAnalysisInspectionPlan {
        let clamped = max(0, min(totalFrames, startFrame))
        guard clamped > 0, totalFrames > 0 else { return self }
        let tailRanges = ranges.compactMap { range -> Range<Int>? in
            guard range.upperBound > clamped else { return nil }
            let lower = max(range.lowerBound, clamped)
            return lower < range.upperBound ? lower..<range.upperBound : nil
        }
        guard !tailRanges.isEmpty else {
            return VideoCutAnalysisInspectionPlan(
                totalFrames: totalFrames,
                ranges: clamped < totalFrames ? [clamped..<totalFrames] : ranges
            )
        }
        return VideoCutAnalysisInspectionPlan(totalFrames: totalFrames, ranges: tailRanges)
    }
}

nonisolated enum VideoCutAnalysisInspectionPolicy {
    static func edgeMarginSeconds(forRawPrecision precisionStep: Int) -> Double? {
        switch ClipAnalysisSettingsStore.displayStep(forRawPrecision: precisionStep) {
        // CUT015E product ladder: the two fastest steps inspect one-second
        // VAD edge bands (step 0 also each speech midpoint); sensitive steps
        // inspect every frame.
        case ...0: return 1.0
        default: return nil
        }
    }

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
        let displayStep = ClipAnalysisSettingsStore.displayStep(
            forRawPrecision: precisionStep
        )
        guard count > 1, fps.isFinite, fps >= 1, fps <= 240,
              displayStep <= 0, hasCompletedVAD, !speechRanges.isEmpty else { return full }
        let duration = Double(count) / fps
        guard speechRanges.allSatisfy({
            $0.start.isFinite && $0.end.isFinite && $0.start >= 0
                && $0.end > $0.start && $0.end <= duration + 1 / fps
        }) else { return full }

        // The fastest step inspects only VAD edge bands. At the default (0),
        // the original speech interval is bisected and the midpoint gains its
        // own one-second edge band. Other speech interiors remain uninspected.
        // Preserve every supplied edge even when VAD ranges overlap; merging
        // speech first would erase those edge bands.
        let marginSeconds = edgeMarginSeconds(forRawPrecision: precisionStep) ?? 1.0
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
            if speech.end - speech.start > 2 * marginSeconds,
               let interior = frameRange(
                   speech.start + marginSeconds,
                   speech.end - marginSeconds,
                   interior: true
               ) {
                interiors.append(interior)
            }
            let edges = displayStep == 0
                ? [speech.start, (speech.start + speech.end) / 2, speech.end]
                : [speech.start, speech.end]
            for edge in edges {
                if let band = frameRange(
                    edge - marginSeconds, edge + marginSeconds, interior: false
                ) {
                    protected.append(band)
                }
            }
        }
        let skipped = subtract(union(interiors), removing: union(protected))
        return VideoCutAnalysisInspectionPlan(
            totalFrames: count, ranges: subtract(full.ranges, removing: skipped)
        )
    }

    /// Frames inspected on each side of a recovery seed. Seed verification
    /// reads two samples on each side; the rest is margin for the precise
    /// detector's own snap to the peak transition frame.
    static let recoverySeedRadiusFrames = 16
    /// Smallest context the window planner accepts.
    static let recoverySeedContextFrames = 64

    /// The recovery rescan exists to verify transition peaks the sealed
    /// runtime left unexplained. When that runtime did nominate cuts, inspect
    /// only the neighbourhood of each peak instead of decoding the whole
    /// source a second time (CUTGAP1112: 864 s of a 2,406 s run, no new cut).
    /// Returns nil when no seed is usable, or when the peaks are so dense that
    /// the bands and their decode context would cost at least half of a full
    /// pass (a 14-minute screen recording with 240 peaks decoded more than the
    /// full pass did); the caller keeps its full plan.
    static func recoverySeedPlan(
        totalFrames: Int, seedFrames: [Int],
        radiusFrames: Int = recoverySeedRadiusFrames,
        contextFrames: Int = recoverySeedContextFrames
    ) -> VideoCutAnalysisInspectionPlan? {
        guard totalFrames > 1, radiusFrames >= 0 else { return nil }
        let bands = seedFrames.filter { $0 > 0 && $0 < totalFrames }.map {
            max(0, $0 - radiusFrames)..<min(totalFrames, $0 + radiusFrames + 1)
        }
        guard !bands.isEmpty else { return nil }
        let plan = VideoCutAnalysisInspectionPlan(totalFrames: totalFrames, ranges: union(bands))
        let estimatedDecodedFrames = plan.inspectedFrameCount
            + 2 * max(0, contextFrames) * plan.ranges.count
        guard estimatedDecodedFrames * 2 <= totalFrames else { return nil }
        return plan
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
