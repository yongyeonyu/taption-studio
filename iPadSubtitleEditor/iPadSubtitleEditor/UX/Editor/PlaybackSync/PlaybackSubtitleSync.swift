import Foundation

enum PlaybackSubtitleSync {
    static func activeSubtitleID(
        in subtitles: [SubtitleSegment],
        currentFrame: Int,
        fps: Double
    ) -> UUID? {
        return FrameClockSync.activeSegmentID(
            in: subtitles,
            currentFrame: currentFrame,
            fps: fps
        )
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
              subtitles.contains(where: { $0.id == selectedSubtitleID && !$0.isGap }) else {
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
        if let detail = active.detail, !detail.isEmpty {
            return "\(active.text)\n\(detail)"
        }
        return active.text
    }
}
