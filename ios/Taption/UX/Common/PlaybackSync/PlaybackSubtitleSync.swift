import Foundation

enum PlaybackSubtitleSync {
    struct PlaybackBoundarySnapshot: Equatable, Sendable {
        private let projectionsByLowerBound: [FrameClockSegmentProjection]
        private let prefixMaxUpperBound: [Int]
        private let firstProjection: FrameClockSegmentProjection?
        private let lastProjection: FrameClockSegmentProjection?

        init(subtitles: [SubtitleSegment], fps: Double) {
            let normalizedFPS = FrameClockSync.normalizeFPS(fps)
            var projections: [FrameClockSegmentProjection] = []
            projections.reserveCapacity(subtitles.count)

            for (sourceOrder, segment) in subtitles.enumerated() {
                let range = FrameClockSync.segmentFrameRange(for: segment, fps: normalizedFPS)
                projections.append(
                    FrameClockSegmentProjection(
                        id: segment.id,
                        sourceOrder: sourceOrder,
                        segmentIndex: segment.index,
                        lowerBound: range.lowerBound,
                        upperBound: range.upperBound,
                        segment: segment
                    )
                )
            }

            projectionsByLowerBound = projections.sorted { lhs, rhs in
                if lhs.lowerBound != rhs.lowerBound {
                    return lhs.lowerBound < rhs.lowerBound
                }
                if lhs.segmentIndex != rhs.segmentIndex {
                    return lhs.segmentIndex < rhs.segmentIndex
                }
                return lhs.sourceOrder < rhs.sourceOrder
            }

            var prefix: [Int] = []
            prefix.reserveCapacity(projectionsByLowerBound.count)
            var maxUpper = Int.min
            for projection in projectionsByLowerBound {
                maxUpper = max(maxUpper, projection.upperBound)
                prefix.append(maxUpper)
            }
            prefixMaxUpperBound = prefix

            firstProjection = projections.min { lhs, rhs in
                if lhs.lowerBound != rhs.lowerBound {
                    return lhs.lowerBound < rhs.lowerBound
                }
                if lhs.segmentIndex != rhs.segmentIndex {
                    return lhs.segmentIndex < rhs.segmentIndex
                }
                return lhs.sourceOrder < rhs.sourceOrder
            }

            lastProjection = projections.max { lhs, rhs in
                if lhs.upperBound != rhs.upperBound {
                    return lhs.upperBound < rhs.upperBound
                }
                if lhs.segmentIndex != rhs.segmentIndex {
                    return lhs.segmentIndex < rhs.segmentIndex
                }
                return lhs.sourceOrder < rhs.sourceOrder
            }
        }

        var isEmpty: Bool {
            projectionsByLowerBound.isEmpty
        }

        var boundaryCount: Int {
            max(0, projectionsByLowerBound.count - 1)
        }

        func activeSubtitleProjection(currentFrame: Int) -> FrameClockSegmentProjection? {
            guard !projectionsByLowerBound.isEmpty else {
                return nil
            }

            let normalizedCurrentFrame = max(0, currentFrame)
            if let firstProjection, normalizedCurrentFrame < firstProjection.lowerBound {
                return nil
            }
            if let lastProjection, normalizedCurrentFrame >= lastProjection.upperBound {
                return lastProjection
            }

            var index = upperBound(forLowerBound: normalizedCurrentFrame) - 1
            var best: FrameClockSegmentProjection?
            while index >= 0 {
                if prefixMaxUpperBound[index] <= normalizedCurrentFrame {
                    break
                }
                let projection = projectionsByLowerBound[index]
                if projection.contains(frame: normalizedCurrentFrame),
                   best == nil || projection.sourceOrder < best!.sourceOrder {
                    best = projection
                }
                index -= 1
            }
            return best
        }

        private func upperBound(forLowerBound frame: Int) -> Int {
            var low = 0
            var high = projectionsByLowerBound.count
            while low < high {
                let mid = (low + high) >> 1
                if projectionsByLowerBound[mid].lowerBound <= frame {
                    low = mid + 1
                } else {
                    high = mid
                }
            }
            return low
        }
    }

    static func activeSubtitleID(
        in subtitles: [SubtitleSegment],
        currentFrame: Int,
        fps: Double
    ) -> UUID? {
        FrameClockSync.activeSegmentID(
            in: subtitles,
            currentFrame: currentFrame,
            fps: fps
        )
    }

    static func activeSubtitleID(
        in index: FrameClockSegmentIndex,
        currentFrame: Int
    ) -> UUID? {
        index.activeSegmentID(currentFrame: currentFrame)
    }

    static func activeSubtitleProjection(
        in index: FrameClockSegmentIndex,
        currentFrame: Int
    ) -> FrameClockSegmentProjection? {
        index.activeSegmentProjection(currentFrame: currentFrame)
    }

    static func activeSubtitleProjection(
        in snapshot: PlaybackBoundarySnapshot,
        currentFrame: Int
    ) -> FrameClockSegmentProjection? {
        snapshot.activeSubtitleProjection(currentFrame: currentFrame)
    }

    static func resolvedActiveSubtitleID(
        in subtitles: [SubtitleSegment],
        currentFrame: Int,
        fps: Double,
        selectedSubtitleID: UUID?,
        isPlaying: Bool
    ) -> UUID? {
        let playbackID = activeSubtitleID(in: subtitles, currentFrame: currentFrame, fps: fps)
        guard !isPlaying,
              let selectedSubtitleID,
              subtitles.contains(where: { $0.id == selectedSubtitleID }) else {
            return playbackID
        }
        return selectedSubtitleID
    }

    static func resolvedActiveSubtitleID(
        in index: FrameClockSegmentIndex,
        currentFrame: Int,
        selectedSubtitleID: UUID?,
        isPlaying: Bool
    ) -> UUID? {
        let playbackID = activeSubtitleID(in: index, currentFrame: currentFrame)
        guard !isPlaying,
              let selectedSubtitleID,
              index.contains(id: selectedSubtitleID) else {
            return playbackID
        }
        return selectedSubtitleID
    }

    /// Selection target for a `<<` / `>>` transport boundary jump.
    ///
    /// Those jumps land the playhead exactly on a subtitle boundary. With
    /// half-open `[start, end)` ranges the active subtitle at that frame is the
    /// segment on the RIGHT of the boundary, so the editor selection must land
    /// on that same segment — otherwise the active-subtitle highlight (right)
    /// and a stale selected-row highlight (left) render on two adjacent
    /// segments at once (boundary double highlight). Gaps carry no editable
    /// row, so they clear the selection, matching the playback selection-sync
    /// convention.
    static func boundaryJumpSelectionID(
        in index: FrameClockSegmentIndex,
        currentFrame: Int
    ) -> UUID? {
        guard let projection = index.activeSegmentProjection(currentFrame: currentFrame),
              !projection.segment.isGap else {
            return nil
        }
        return projection.id
    }


    static func activeSubtitleText(
        in subtitles: [SubtitleSegment],
        activeSubtitleID: UUID?
    ) -> String {
        guard let activeSubtitleID,
              let active = subtitles.first(where: { $0.id == activeSubtitleID && !$0.isGap }) else {
            return ""
        }

        return SubtitleLineDisplayPolicy.activeSubtitleText(for: active)
    }

    static func activeSubtitleText(
        in index: FrameClockSegmentIndex,
        activeSubtitleID: UUID?
    ) -> String {
        guard let activeSubtitleID,
              let active = index.segment(id: activeSubtitleID),
              !active.isGap else {
            return ""
        }

        return SubtitleLineDisplayPolicy.activeSubtitleText(for: active)
    }
}
