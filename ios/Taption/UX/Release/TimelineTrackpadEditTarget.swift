import Foundation

enum TimelineTrackpadEditTarget {
    static func segmentID(
        in subtitles: [SubtitleSegment],
        selectedSubtitleID: UUID?,
        activeSubtitleID: UUID?,
        currentFrame: Int,
        fps: Double
    ) -> UUID? {
        if let selectedSubtitleID,
           subtitles.contains(where: { $0.id == selectedSubtitleID }) {
            return selectedSubtitleID
        }
        if let activeSubtitleID,
           subtitles.contains(where: { $0.id == activeSubtitleID }) {
            return activeSubtitleID
        }
        let fallbackID = PlaybackSubtitleSync.activeSubtitleID(
            in: subtitles,
            currentFrame: currentFrame,
            fps: fps
        )
        if let fallbackID,
           subtitles.contains(where: { $0.id == fallbackID }) {
            return fallbackID
        }
        return nil
    }
}
