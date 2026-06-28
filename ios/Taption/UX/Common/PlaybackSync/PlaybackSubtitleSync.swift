import Foundation

enum PlaybackSubtitleSync {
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
