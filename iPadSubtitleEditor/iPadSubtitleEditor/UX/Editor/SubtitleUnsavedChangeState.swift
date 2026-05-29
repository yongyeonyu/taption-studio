import Foundation

struct SubtitleUnsavedChangeSet: Equatable, Sendable {
    let timingChangedIDs: Set<UUID>
    let timingHighlightedIDs: Set<UUID>
    let textChangedIDs: Set<UUID>

    static let empty = SubtitleUnsavedChangeSet(
        timingChangedIDs: [],
        timingHighlightedIDs: [],
        textChangedIDs: []
    )

    var isEmpty: Bool {
        timingChangedIDs.isEmpty && textChangedIDs.isEmpty
    }

    var changedSegmentCount: Int {
        timingChangedIDs.union(textChangedIDs).count
    }

    func hasTimingChange(for segmentID: UUID) -> Bool {
        timingChangedIDs.contains(segmentID)
    }

    func hasTimingHighlight(for segmentID: UUID) -> Bool {
        timingHighlightedIDs.contains(segmentID)
    }

    func hasTextChange(for segmentID: UUID) -> Bool {
        textChangedIDs.contains(segmentID)
    }
}

struct SubtitleSavedChangeBaseline: Equatable, Sendable {
    private let snapshotsByID: [UUID: SubtitleSavedChangeSnapshot]

    init(_ subtitles: [SubtitleSegment]) {
        snapshotsByID = Dictionary(
            uniqueKeysWithValues: subtitles
                .filter { !$0.isGap }
                .map { segment in
                    (
                        segment.id,
                        SubtitleSavedChangeSnapshot(
                            start: segment.start,
                            end: segment.end,
                            text: segment.text
                        )
                    )
                }
        )
    }

    func changes(
        in subtitles: [SubtitleSegment],
        timingTolerance: TimeInterval = 0.0005
    ) -> SubtitleUnsavedChangeSet {
        var timingChangedIDs = Set<UUID>()
        var timingHighlightedIDs = Set<UUID>()
        var textChangedIDs = Set<UUID>()
        let tolerance = max(0, timingTolerance)

        for segment in subtitles where !segment.isGap {
            guard let baseline = snapshotsByID[segment.id] else {
                timingChangedIDs.insert(segment.id)
                timingHighlightedIDs.insert(segment.id)
                textChangedIDs.insert(segment.id)
                continue
            }

            if abs(segment.start - baseline.start) > tolerance ||
                abs(segment.end - baseline.end) > tolerance {
                timingChangedIDs.insert(segment.id)
            }

            let baselineDuration = baseline.end - baseline.start
            let currentDuration = segment.end - segment.start
            if abs(currentDuration - baselineDuration) > tolerance {
                timingHighlightedIDs.insert(segment.id)
            }

            if segment.text != baseline.text {
                textChangedIDs.insert(segment.id)
            }
        }

        return SubtitleUnsavedChangeSet(
            timingChangedIDs: timingChangedIDs,
            timingHighlightedIDs: timingHighlightedIDs,
            textChangedIDs: textChangedIDs
        )
    }
}

private struct SubtitleSavedChangeSnapshot: Equatable, Sendable {
    let start: TimeInterval
    let end: TimeInterval
    let text: String
}
