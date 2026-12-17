import Foundation

enum PlaybackSubtitleSync {
    struct PlaybackBoundarySnapshot: Equatable, Sendable {
        private let frameIndex: FrameClockSegmentIndex

        init(subtitles: [SubtitleSegment], fps: Double) {
            frameIndex = FrameClockSegmentIndex(subtitles: subtitles, fps: fps)
        }

        init(frameIndex: FrameClockSegmentIndex) {
            self.frameIndex = frameIndex
        }

        func replacingText(segmentID: UUID, with text: String) -> PlaybackBoundarySnapshot? {
            guard let replacement = frameIndex.replacingText(segmentID: segmentID, with: text) else {
                return nil
            }
            return PlaybackBoundarySnapshot(frameIndex: replacement)
        }

        var isEmpty: Bool {
            frameIndex.isEmpty
        }

        var boundaryCount: Int {
            max(0, frameIndex.segmentCount - 1)
        }

        func activeSubtitleProjection(currentFrame: Int, previousOrder: Int? = nil) -> FrameClockSegmentProjection? {
            frameIndex.activeSegmentProjection(currentFrame: currentFrame, previousOrder: previousOrder)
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
