import Foundation

enum SubtitleTimelineNavigationFocus {
    static func focusedSubtitleID(
        in subtitles: [SubtitleSegment],
        frame: Int,
        fps: Double
    ) -> UUID? {
        let rows = subtitles
            .filter { !$0.isGap }
            .sorted {
                if $0.start == $1.start { return $0.index < $1.index }
                return $0.start < $1.start
            }
        guard !rows.isEmpty else { return nil }

        let targetFrame = max(0, frame)
        var nearestID = rows[0].id
        var nearestDistance = Int.max

        for row in rows {
            let range = FrameClockSync.segmentFrameRange(for: row, fps: fps)
            if targetFrame >= range.lowerBound && targetFrame < range.upperBound {
                return row.id
            }

            let distance: Int
            if targetFrame < range.lowerBound {
                distance = range.lowerBound - targetFrame
            } else {
                distance = targetFrame - max(range.lowerBound, range.upperBound - 1)
            }

            if distance < nearestDistance {
                nearestDistance = distance
                nearestID = row.id
            }
        }

        return nearestID
    }
}
