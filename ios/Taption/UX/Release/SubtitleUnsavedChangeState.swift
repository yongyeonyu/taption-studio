import Foundation

struct SubtitleUnsavedChangeSet: Equatable, Sendable {
    let timingChangedIDs: Set<UUID>
    let timingHighlightedIDs: Set<UUID>
    let textChangedIDs: Set<UUID>
    let metadataChangedIDs: Set<UUID>

    static let empty = SubtitleUnsavedChangeSet(
        timingChangedIDs: [],
        timingHighlightedIDs: [],
        textChangedIDs: [],
        metadataChangedIDs: []
    )

    var isEmpty: Bool {
        timingChangedIDs.isEmpty && textChangedIDs.isEmpty && metadataChangedIDs.isEmpty
    }

    var changedSegmentCount: Int {
        timingChangedIDs
            .union(textChangedIDs)
            .union(metadataChangedIDs)
            .count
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

    func hasMetadataChange(for segmentID: UUID) -> Bool {
        metadataChangedIDs.contains(segmentID)
    }
}

struct SubtitleSavedChangeBaseline: Equatable, Sendable {
    private let snapshotsByID: [UUID: SubtitleSavedChangeSnapshot]

    init(_ subtitles: [SubtitleSegment]) {
        var snapshots: [UUID: SubtitleSavedChangeSnapshot] = [:]
        snapshots.reserveCapacity(subtitles.count)
        for segment in subtitles where !segment.isGap {
            snapshots[segment.id] = SubtitleSavedChangeSnapshot(
                start: segment.start,
                end: segment.end,
                text: segment.text,
                speaker: segment.speaker,
                speakerLineAssignments: segment.speakerLineAssignments,
                speakerAvatarLinePerformances:
                    segment.speakerAvatarLinePerformances
            )
        }
        snapshotsByID = snapshots
    }

    func changes(
        in subtitles: [SubtitleSegment],
        timingTolerance: TimeInterval = 0.0005
    ) -> SubtitleUnsavedChangeSet {
        var timingChangedIDs = Set<UUID>()
        var timingHighlightedIDs = Set<UUID>()
        var textChangedIDs = Set<UUID>()
        var metadataChangedIDs = Set<UUID>()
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

            if segment.speaker != baseline.speaker ||
                segment.speakerLineAssignments != baseline.speakerLineAssignments ||
                segment.speakerAvatarLinePerformances
                    != baseline.speakerAvatarLinePerformances {
                metadataChangedIDs.insert(segment.id)
            }
        }

        return SubtitleUnsavedChangeSet(
            timingChangedIDs: timingChangedIDs,
            timingHighlightedIDs: timingHighlightedIDs,
            textChangedIDs: textChangedIDs,
            metadataChangedIDs: metadataChangedIDs
        )
    }

    /// Updates only the rows touched by a bounded interactive edit.
    ///
    /// Split/merge/delete/overwrite commits already identify their changed
    /// span for undo and timeline-cache splicing. Re-scanning every subtitle
    /// plus unrelated cut/marker/NLE dirty axes on the release frame made a
    /// 1,000-cue commit miss the 120 Hz budget. Keep every untouched highlight
    /// from the previous snapshot and reevaluate only the affected UUIDs.
    func changes(
        in subtitles: [SubtitleSegment],
        updating previous: SubtitleUnsavedChangeSet,
        changedSegmentIDs: Set<UUID>,
        indexByID: [UUID: Int]? = nil,
        timingTolerance: TimeInterval = 0.0005
    ) -> SubtitleUnsavedChangeSet {
        guard !changedSegmentIDs.isEmpty else { return previous }
        var timingChangedIDs = previous.timingChangedIDs
        var timingHighlightedIDs = previous.timingHighlightedIDs
        var textChangedIDs = previous.textChangedIDs
        var metadataChangedIDs = previous.metadataChangedIDs
        timingChangedIDs.subtract(changedSegmentIDs)
        timingHighlightedIDs.subtract(changedSegmentIDs)
        textChangedIDs.subtract(changedSegmentIDs)
        metadataChangedIDs.subtract(changedSegmentIDs)

        let tolerance = max(0, timingTolerance)
        let changedSegments: [SubtitleSegment]
        if let indexByID {
            // IMPORTANT!! The direct timing path already owns this exact
            // revision's ID index. Resolve its one/two changed rows directly
            // instead of filtering the complete subtitle document.
            changedSegments = changedSegmentIDs.compactMap { segmentID in
                guard let offset = indexByID[segmentID],
                      subtitles.indices.contains(offset) else {
                    return nil
                }
                return subtitles[offset]
            }
        } else {
            changedSegments = subtitles.filter {
                changedSegmentIDs.contains($0.id)
            }
        }
        for segment in changedSegments where !segment.isGap {
            guard let baseline = snapshotsByID[segment.id] else {
                timingChangedIDs.insert(segment.id)
                timingHighlightedIDs.insert(segment.id)
                textChangedIDs.insert(segment.id)
                continue
            }
            if abs(segment.start - baseline.start) > tolerance
                || abs(segment.end - baseline.end) > tolerance {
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
            if segment.speaker != baseline.speaker
                || segment.speakerLineAssignments != baseline.speakerLineAssignments
                || segment.speakerAvatarLinePerformances
                    != baseline.speakerAvatarLinePerformances {
                metadataChangedIDs.insert(segment.id)
            }
        }

        return SubtitleUnsavedChangeSet(
            timingChangedIDs: timingChangedIDs,
            timingHighlightedIDs: timingHighlightedIDs,
            textChangedIDs: textChangedIDs,
            metadataChangedIDs: metadataChangedIDs
        )
    }

    /// Applies one exact structural splice without materializing a UUID set,
    /// index dictionary, filtered subtitle array or compact-map result. The
    /// commit owner already knows both ranges; walking those one-to-three rows
    /// directly keeps dirty-state publication inside the input callback while
    /// removing several small tail-latency allocations.
    func changes(
        from before: [SubtitleSegment],
        to after: [SubtitleSegment],
        updating previous: SubtitleUnsavedChangeSet,
        beforeRange: Range<Int>,
        afterRange: Range<Int>,
        timingTolerance: TimeInterval = 0.0005
    ) -> SubtitleUnsavedChangeSet {
        guard beforeRange.lowerBound == afterRange.lowerBound,
              beforeRange.lowerBound >= 0,
              beforeRange.upperBound <= before.count,
              afterRange.upperBound <= after.count else {
            return changes(in: after, timingTolerance: timingTolerance)
        }
        let boundedBeforeRange = beforeRange.clamped(to: before.indices)
        let boundedAfterRange = afterRange.clamped(to: after.indices)
        var timingChangedIDs = previous.timingChangedIDs
        var timingHighlightedIDs = previous.timingHighlightedIDs
        var textChangedIDs = previous.textChangedIDs
        var metadataChangedIDs = previous.metadataChangedIDs

        for segment in before[boundedBeforeRange] {
            timingChangedIDs.remove(segment.id)
            timingHighlightedIDs.remove(segment.id)
            textChangedIDs.remove(segment.id)
            metadataChangedIDs.remove(segment.id)
        }
        for segment in after[boundedAfterRange] {
            timingChangedIDs.remove(segment.id)
            timingHighlightedIDs.remove(segment.id)
            textChangedIDs.remove(segment.id)
            metadataChangedIDs.remove(segment.id)
        }

        let tolerance = max(0, timingTolerance)
        for segment in after[boundedAfterRange] where !segment.isGap {
            guard let baseline = snapshotsByID[segment.id] else {
                timingChangedIDs.insert(segment.id)
                timingHighlightedIDs.insert(segment.id)
                textChangedIDs.insert(segment.id)
                continue
            }
            if abs(segment.start - baseline.start) > tolerance
                || abs(segment.end - baseline.end) > tolerance {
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
            if segment.speaker != baseline.speaker
                || segment.speakerLineAssignments != baseline.speakerLineAssignments
                || segment.speakerAvatarLinePerformances
                    != baseline.speakerAvatarLinePerformances {
                metadataChangedIDs.insert(segment.id)
            }
        }

        return SubtitleUnsavedChangeSet(
            timingChangedIDs: timingChangedIDs,
            timingHighlightedIDs: timingHighlightedIDs,
            textChangedIDs: textChangedIDs,
            metadataChangedIDs: metadataChangedIDs
        )
    }

    /// Equivalent bounded dirty-state update when the structural owner already
    /// retains the inserted rows and has released its full post-edit buffer.
    func changes(
        from before: [SubtitleSegment],
        updating previous: SubtitleUnsavedChangeSet,
        beforeRange: Range<Int>,
        inserted: [SubtitleSegment],
        timingTolerance: TimeInterval = 0.0005
    ) -> SubtitleUnsavedChangeSet {
        guard beforeRange.lowerBound >= 0,
              beforeRange.upperBound <= before.count else {
            return previous
        }
        let boundedBeforeRange = beforeRange.clamped(to: before.indices)
        var timingChangedIDs = previous.timingChangedIDs
        var timingHighlightedIDs = previous.timingHighlightedIDs
        var textChangedIDs = previous.textChangedIDs
        var metadataChangedIDs = previous.metadataChangedIDs

        for segment in before[boundedBeforeRange] {
            timingChangedIDs.remove(segment.id)
            timingHighlightedIDs.remove(segment.id)
            textChangedIDs.remove(segment.id)
            metadataChangedIDs.remove(segment.id)
        }
        for segment in inserted {
            timingChangedIDs.remove(segment.id)
            timingHighlightedIDs.remove(segment.id)
            textChangedIDs.remove(segment.id)
            metadataChangedIDs.remove(segment.id)
        }

        let tolerance = max(0, timingTolerance)
        for segment in inserted where !segment.isGap {
            guard let baseline = snapshotsByID[segment.id] else {
                timingChangedIDs.insert(segment.id)
                timingHighlightedIDs.insert(segment.id)
                textChangedIDs.insert(segment.id)
                continue
            }
            if abs(segment.start - baseline.start) > tolerance
                || abs(segment.end - baseline.end) > tolerance {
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
            if segment.speaker != baseline.speaker
                || segment.speakerLineAssignments != baseline.speakerLineAssignments
                || segment.speakerAvatarLinePerformances
                    != baseline.speakerAvatarLinePerformances {
                metadataChangedIDs.insert(segment.id)
            }
        }

        return SubtitleUnsavedChangeSet(
            timingChangedIDs: timingChangedIDs,
            timingHighlightedIDs: timingHighlightedIDs,
            textChangedIDs: textChangedIDs,
            metadataChangedIDs: metadataChangedIDs
        )
    }
}

private struct SubtitleSavedChangeSnapshot: Equatable, Sendable {
    let start: TimeInterval
    let end: TimeInterval
    let text: String
    let speaker: String?
    let speakerLineAssignments: [String?]?
    let speakerAvatarLinePerformances: [SpeakerAvatarCuePerformance?]?
}
