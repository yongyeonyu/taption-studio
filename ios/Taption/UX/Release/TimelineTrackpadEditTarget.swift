import Foundation

enum TimelineTrackpadEditTarget {
    static func segmentID(
        in subtitles: [SubtitleSegment],
        selectedSubtitleID: UUID?,
        activeSubtitleID: UUID?,
        currentFrame: Int,
        fps: Double,
        preferredFrame: Int? = nil
    ) -> UUID? {
        if let preferredFrame {
            let preferredTime = FrameClockSync.time(for: preferredFrame, fps: fps)
            if let touchedSubtitle = subtitles.first(where: { segment in
                !segment.isGap && preferredTime >= segment.start && preferredTime < segment.end
            }) {
                return touchedSubtitle.id
            }
        }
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
