import Foundation

enum PlaybackBoundaryNavigationDirection: Sendable {
    case backward
    case forward
}

/// Selection-independent `<<` / `>>` navigation. The playhead is the cursor;
/// real subtitle edges, video clip edges, user marker frames and timeline
/// endpoints form one sorted and deduplicated boundary sequence. Markers join
/// the same snap candidate set as subtitle/clip edges (owner P7), so a
/// bookmarked instant is reachable with the standard transport controls.
enum PlaybackBoundaryNavigationPolicy {
    static func sortedBoundaryFrames(
        subtitles: [SubtitleSegment],
        clipBoundaryFrames: [Int],
        markerFrames: [Int] = [],
        fps: Double,
        totalFrames: Int
    ) -> [Int] {
        let resolvedTotalFrames = max(0, totalFrames)
        let subtitleFrames = subtitles
            .filter { !$0.isGap }
            .flatMap { segment -> [Int] in
                let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
                return [range.lowerBound, range.upperBound]
            }
        return Array(
            Set(
                ([0, resolvedTotalFrames] + subtitleFrames + clipBoundaryFrames + markerFrames)
                    .map { FrameClockSync.clampedFrame($0, totalFrames: resolvedTotalFrames) }
            )
        ).sorted()
    }

    static func targetFrame(
        direction: PlaybackBoundaryNavigationDirection,
        currentFrame: Int,
        subtitles: [SubtitleSegment],
        clipBoundaryFrames: [Int],
        markerFrames: [Int] = [],
        fps: Double,
        totalFrames: Int
    ) -> Int {
        let resolvedCurrentFrame = FrameClockSync.clampedFrame(
            currentFrame,
            totalFrames: totalFrames
        )
        let boundaries = sortedBoundaryFrames(
            subtitles: subtitles,
            clipBoundaryFrames: clipBoundaryFrames,
            markerFrames: markerFrames,
            fps: fps,
            totalFrames: totalFrames
        )
        switch direction {
        case .backward:
            return boundaries.last(where: { $0 < resolvedCurrentFrame }) ?? 0
        case .forward:
            return boundaries.first(where: { $0 > resolvedCurrentFrame })
                ?? max(0, totalFrames)
        }
    }
}
