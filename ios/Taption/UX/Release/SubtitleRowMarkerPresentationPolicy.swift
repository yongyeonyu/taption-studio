import Foundation

/// Owner P2: decides which user markers a subtitle editor row surfaces.
///
/// A marker belongs to a row when its frame sits inside the segment's half-open
/// `[startFrame, endFrame)` range. Adjacent subtitles share the same boundary
/// frame (`left.endFrame == right.startFrame`), so including both endpoints
/// would surface one timeline marker in two editor rows. The start-inclusive,
/// end-exclusive rule assigns that boundary marker to the row that starts
/// there, matching the ruler's one-marker source of truth.
/// Multiple markers collapse onto a single flag carrying a count badge; a tap
/// opens the memo of the earliest marker in the row (owner 07-17 — replaced
/// the original P3 playhead jump).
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
        return allMarkerFrames.filter {
            range.lowerBound <= $0 && $0 < range.upperBound
        }.sorted()
    }

    /// The marker a flag tap targets: the earliest marker in the row. The tap
    /// opened this marker's memo since 07-17 (owner: jump removed); earlier it
    /// was the jump destination — either way the earliest marker is the row's
    /// primary one.
    nonisolated static func primaryMarkerFrame(forMarkerFrames markerFrames: [Int]) -> Int? {
        markerFrames.min()
    }

    /// Badge count shown beside the flag only when a row holds more than one
    /// marker (a single marker needs no "1").
    nonisolated static func badgeCount(forMarkerFrames markerFrames: [Int]) -> Int? {
        markerFrames.count > 1 ? markerFrames.count : nil
    }
}
