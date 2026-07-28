import Foundation

/// Owner A1: below the ultra-low-zoom threshold (where individual subtitle
/// boxes stop materializing), the timeline shows an FCP-style density strip —
/// thin shaded bars over the frame regions that contain subtitles. This policy
/// merges the real subtitle frame ranges into those bar runs: adjacent ranges
/// whose gap is within `mergeGapFrames` (a few device pixels) collapse into one
/// bar so the strip reads as a handful of density regions, not a thousand
/// hairlines.
nonisolated enum SubtitleDensityStripPolicy {
    nonisolated static func mergedFrameRanges(
        subtitles: [SubtitleSegment],
        fps: Double,
        mergeGapFrames: Int
    ) -> [ClosedRange<Int>] {
        let ranges = subtitles
            .filter { !$0.isGap }
            .map { FrameClockSync.segmentFrameRange(for: $0, fps: fps) }
            .sorted { $0.lowerBound < $1.lowerBound }
        guard let first = ranges.first else { return [] }

        let gap = max(0, mergeGapFrames)
        var merged: [ClosedRange<Int>] = []
        var lower = first.lowerBound
        var upper = first.upperBound
        for range in ranges.dropFirst() {
            if range.lowerBound - upper <= gap {
                upper = max(upper, range.upperBound)
            } else {
                merged.append(lower...upper)
                lower = range.lowerBound
                upper = range.upperBound
            }
        }
        merged.append(lower...upper)
        return merged
    }

    /// Frames spanning roughly `pixelSpan` device points at the current content
    /// width — used as the merge gap so bars coalesce by visual proximity.
    nonisolated static func mergeGapFrames(
        contentWidth: CGFloat,
        totalFrames: Int,
        pixelSpan: CGFloat
    ) -> Int {
        guard contentWidth > 0, totalFrames > 0 else { return 0 }
        let pixelsPerFrame = TimelineFrameXTransform(
            contentWidth: contentWidth,
            totalFrames: totalFrames
        ).pointsPerFrame
        guard pixelsPerFrame > 0 else { return 0 }
        return Int((pixelSpan / pixelsPerFrame).rounded(.up))
    }
}
