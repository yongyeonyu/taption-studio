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
    struct BoundaryIndex: Equatable, Sendable {
        let sortedFrames: [Int]

        init(
            subtitles: [SubtitleSegment],
            clipBoundaryFrames: [Int],
            markerFrames: [Int] = [],
            fps: Double,
            totalFrames: Int
        ) {
            sortedFrames = PlaybackBoundaryNavigationPolicy.sortedBoundaryFrames(
                subtitles: subtitles,
                clipBoundaryFrames: clipBoundaryFrames,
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
        BoundaryIndex(
            subtitles: subtitles,
            clipBoundaryFrames: clipBoundaryFrames,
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
    let segmentID: UUID
    let frame: Int
}

/// Edit-mode `<<` / `>>` is subtitle navigation, not unified timeline-boundary
/// navigation. Clip edges and the current subtitle's end must never consume a
/// press while a subtitle text-editing session is active.
enum EditingSubtitleTransportNavigationPolicy {
    static func target(
        direction: PlaybackBoundaryNavigationDirection,
        currentSubtitleID: UUID?,
        currentFrame: Int,
        subtitles: [SubtitleSegment],
        fps: Double,
        totalFrames: Int
    ) -> EditingSubtitleTransportNavigationTarget? {
        let orderedEntries = subtitles
            .filter { !$0.isGap }
            .map { segment in
                (
                    segment: segment,
                    range: FrameClockSync.segmentFrameRange(for: segment, fps: fps)
                )
            }
            .sorted { lhs, rhs in
                if lhs.range.lowerBound == rhs.range.lowerBound {
                    return lhs.segment.index < rhs.segment.index
                }
                return lhs.range.lowerBound < rhs.range.lowerBound
            }
        guard !orderedEntries.isEmpty else { return nil }

        let anchorIndex: Int?
        if let currentSubtitleID,
           let currentIndex = orderedEntries.firstIndex(where: {
               $0.segment.id == currentSubtitleID
           }) {
            anchorIndex = currentIndex
        } else {
            anchorIndex = orderedEntries.firstIndex(where: { entry in
                entry.range.lowerBound <= currentFrame
                    && currentFrame < entry.range.upperBound
            })
        }

        let targetIndex: Int?
        if let anchorIndex {
            switch direction {
            case .backward:
                targetIndex = orderedEntries.indices.contains(anchorIndex - 1)
                    ? anchorIndex - 1
                    : nil
            case .forward:
                targetIndex = orderedEntries.indices.contains(anchorIndex + 1)
                    ? anchorIndex + 1
                    : nil
            }
        } else {
            switch direction {
            case .backward:
                targetIndex = orderedEntries.lastIndex(where: {
                    $0.range.lowerBound < currentFrame
                })
            case .forward:
                targetIndex = orderedEntries.firstIndex(where: {
                    $0.range.lowerBound > currentFrame
                })
            }
        }

        guard let targetIndex else { return nil }
        let target = orderedEntries[targetIndex]
        return EditingSubtitleTransportNavigationTarget(
            segmentID: target.segment.id,
            frame: FrameClockSync.clampedFrame(
                target.range.lowerBound,
                totalFrames: totalFrames
            )
        )
    }
}
