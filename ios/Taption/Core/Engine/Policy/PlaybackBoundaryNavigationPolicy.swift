import Foundation

enum PlaybackBoundaryNavigationDirection: Sendable {
    case backward
    case forward
}

/// Selection-independent `<<` / `>>` navigation. The playhead is the cursor;
/// real subtitle edges, video clip edges, detected cuts, user marker frames and timeline
/// endpoints form one sorted and deduplicated boundary sequence. Markers join
/// the same snap candidate set as subtitle/clip edges (owner P7), so a
/// bookmarked instant is reachable with the standard transport controls.
enum PlaybackBoundaryNavigationPolicy {
    struct BoundaryIndex: Equatable, Sendable {
        let sortedFrames: [Int]

        init(
            subtitles: [SubtitleSegment],
            clipBoundaryFrames: [Int],
            cutBoundaryFrames: [Int] = [],
            markerFrames: [Int] = [],
            fps: Double,
            totalFrames: Int
        ) {
            sortedFrames = PlaybackBoundaryNavigationPolicy.sortedBoundaryFrames(
                subtitles: subtitles,
                clipBoundaryFrames: clipBoundaryFrames,
                cutBoundaryFrames: cutBoundaryFrames,
                markerFrames: markerFrames,
                fps: fps,
                totalFrames: totalFrames
            )
        }

        func targetFrame(
            direction: PlaybackBoundaryNavigationDirection,
            currentFrame: Int,
            totalFrames: Int
        ) -> Int {
            let resolvedCurrentFrame = FrameClockSync.clampedFrame(
                currentFrame,
                totalFrames: totalFrames
            )
            let upperBound = firstIndexGreaterThan(resolvedCurrentFrame)
            switch direction {
            case .backward:
                let previousIndex = upperBound - (sortedFrames.indices.contains(upperBound - 1)
                    && sortedFrames[upperBound - 1] == resolvedCurrentFrame ? 2 : 1)
                return sortedFrames.indices.contains(previousIndex) ? sortedFrames[previousIndex] : 0
            case .forward:
                return sortedFrames.indices.contains(upperBound)
                    ? sortedFrames[upperBound]
                    : max(0, totalFrames)
            }
        }

        private func firstIndexGreaterThan(_ frame: Int) -> Int {
            var low = 0
            var high = sortedFrames.count
            while low < high {
                let middle = low + (high - low) / 2
                if sortedFrames[middle] <= frame {
                    low = middle + 1
                } else {
                    high = middle
                }
            }
            return low
        }
    }

    static func sortedBoundaryFrames(
        subtitles: [SubtitleSegment],
        clipBoundaryFrames: [Int],
        cutBoundaryFrames: [Int] = [],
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
                ([0, resolvedTotalFrames] + subtitleFrames + clipBoundaryFrames + cutBoundaryFrames + markerFrames)
                    .map { FrameClockSync.clampedFrame($0, totalFrames: resolvedTotalFrames) }
            )
        ).sorted()
    }

    static func targetFrame(
        direction: PlaybackBoundaryNavigationDirection,
        currentFrame: Int,
        subtitles: [SubtitleSegment],
        clipBoundaryFrames: [Int],
        cutBoundaryFrames: [Int] = [],
        markerFrames: [Int] = [],
        fps: Double,
        totalFrames: Int
    ) -> Int {
        BoundaryIndex(
            subtitles: subtitles,
            clipBoundaryFrames: clipBoundaryFrames,
            cutBoundaryFrames: cutBoundaryFrames,
            markerFrames: markerFrames,
            fps: fps,
            totalFrames: totalFrames
        ).targetFrame(
            direction: direction,
            currentFrame: currentFrame,
            totalFrames: totalFrames
        )
    }
}

struct EditingSubtitleTransportNavigationTarget: Sendable {
    let segmentID: UUID?
    let frame: Int
}

/// Editing keeps the same ordered boundary stops as the main transport.
/// The destination may lie inside the current subtitle or in silence; focus
/// follows the subtitle at that exact frame without changing the stop itself.
enum EditingSubtitleTransportNavigationPolicy {
    static func target(
        direction: PlaybackBoundaryNavigationDirection,
        currentFrame: Int,
        subtitles: [SubtitleSegment],
        clipBoundaryFrames: [Int] = [],
        cutBoundaryFrames: [Int] = [],
        markerFrames: [Int] = [],
        fps: Double,
        totalFrames: Int
    ) -> EditingSubtitleTransportNavigationTarget? {
        let frame = PlaybackBoundaryNavigationPolicy.targetFrame(
            direction: direction,
            currentFrame: currentFrame,
            subtitles: subtitles,
            clipBoundaryFrames: clipBoundaryFrames,
            cutBoundaryFrames: cutBoundaryFrames,
            markerFrames: markerFrames,
            fps: fps,
            totalFrames: totalFrames
        )
        guard frame != currentFrame else { return nil }
        return EditingSubtitleTransportNavigationTarget(
            segmentID: PlaybackStopCaretRestorePolicy.restoreTargetID(
                subtitles: subtitles,
                committedFrame: frame,
                totalFrames: totalFrames,
                fps: fps
            ),
            frame: frame
        )
    }
}
