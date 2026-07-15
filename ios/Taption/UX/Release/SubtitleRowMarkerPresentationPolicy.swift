import Foundation

/// Owner P2: decides which user markers a subtitle editor row surfaces.
///
/// A marker belongs to a row when its frame sits inside the segment's inclusive
/// `[startFrame, endFrame]` range (the same `FrameClockSync.segmentFrameRange`
/// used everywhere else, so the flag stays consistent with the timeline pin).
/// Multiple markers collapse onto a single flag carrying a count badge; a tap
/// jumps the playhead to the earliest marker in the row (P3).
nonisolated enum SubtitleRowMarkerPresentationPolicy {
    /// Marker frames that fall within `segment`, sorted ascending. Gap rows and
    /// the empty-marker case short-circuit to no work.
    nonisolated static func markerFrames(
        inSegment segment: SubtitleSegment,
        allMarkerFrames: [Int],
        fps: Double
    ) -> [Int] {
        guard !segment.isGap, !allMarkerFrames.isEmpty else { return [] }
        let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
        return allMarkerFrames.filter { range.contains($0) }.sorted()
    }

    /// The frame a flag tap jumps to: the earliest marker in the row.
    nonisolated static func jumpFrame(forMarkerFrames markerFrames: [Int]) -> Int? {
        markerFrames.min()
    }

    /// Badge count shown beside the flag only when a row holds more than one
    /// marker (a single marker needs no "1").
    nonisolated static func badgeCount(forMarkerFrames markerFrames: [Int]) -> Int? {
        markerFrames.count > 1 ? markerFrames.count : nil
    }
}
