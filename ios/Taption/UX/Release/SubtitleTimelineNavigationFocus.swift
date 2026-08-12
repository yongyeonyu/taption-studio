import Foundation

enum SubtitleTimelineNavigationFocus {
    static func focusedSubtitleID(
        in frameIndex: FrameClockSegmentIndex,
        frame: Int,
        allowEdgeFallback: Bool = true
    ) -> UUID? {
        frameIndex.focusedSegmentID(
            currentFrame: frame,
            allowEdgeFallback: allowEdgeFallback
        )
    }

    static func focusedSubtitleID(
        in subtitles: [SubtitleSegment],
        frame: Int,
        fps: Double,
        allowEdgeFallback: Bool = true
    ) -> UUID? {
        let rows = subtitles.sorted {
                if $0.start == $1.start { return $0.index < $1.index }
                return $0.start < $1.start
            }
        guard !rows.isEmpty else { return nil }
        let ranges = rows.map { FrameClockSync.segmentFrameRange(for: $0, fps: fps) }

        let targetFrame = max(0, frame)
        if targetFrame < ranges[0].lowerBound {
            return allowEdgeFallback ? rows[0].id : nil
        }
        if targetFrame >= ranges[ranges.count - 1].upperBound {
            return allowEdgeFallback ? rows.last!.id : nil
        }

        var nearestID = rows[0].id
        var nearestDistance = Int.max

        for (row, range) in zip(rows, ranges) {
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
