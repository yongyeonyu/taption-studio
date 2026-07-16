import Foundation

/// Maps diarization speaker turns onto subtitle segments (J2/J3 core).
///
/// Pure, device-free logic: for each subtitle segment it picks the diarized
/// speaker with the greatest temporal overlap and assigns that segment's speaker
/// slot. Engine-local speaker indices are mapped to Taption's assignable slots
/// ("00"/"01"/"02") in order of first appearance, capped at the number of
/// assignable slots; speakers beyond the cap stay unassigned rather than wrapping.
enum SpeakerDiarizationAssignmentMapper {
    /// The Taption slot IDs a diarized speaker can map to, in order.
    nonisolated static var assignableSlotIDs: [String] {
        SpeakerPresentation.directAssignmentSlots.map(\.id)
    }

    /// Returns `segments` with each non-gap segment's speaker set to the dominant
    /// diarized speaker over its time range. Segments with no overlapping turn, and
    /// gap segments, are returned with their speaker cleared. Order is preserved.
    nonisolated static func assignSpeakers(
        to segments: [SubtitleSegment],
        turns: [DiarizedSpeakerTurn]
    ) -> [SubtitleSegment] {
        let slotIDs = assignableSlotIDs
        let indexToSlot = slotMapping(forTurns: turns, slotIDs: slotIDs)

        return segments.map { segment in
            guard !segment.isGap else { return segment.updatingSpeaker(nil) }
            guard let dominantIndex = dominantSpeakerIndex(
                forSegmentStart: segment.start,
                end: segment.end,
                turns: turns
            ), let slotID = indexToSlot[dominantIndex] else {
                return segment.updatingSpeaker(nil)
            }
            return segment.updatingSpeaker(slotID)
        }
    }

    /// The diarized speaker index with the greatest overlap of `[start, end]`, or
    /// `nil` if no turn overlaps. Ties break toward the lower speaker index for
    /// determinism.
    nonisolated static func dominantSpeakerIndex(
        forSegmentStart start: TimeInterval,
        end: TimeInterval,
        turns: [DiarizedSpeakerTurn]
    ) -> Int? {
        var overlapByIndex: [Int: TimeInterval] = [:]
        for turn in turns {
            let overlap = overlapSeconds(
                aStart: start, aEnd: end,
                bStart: turn.startSeconds, bEnd: turn.endSeconds
            )
            guard overlap > 0 else { continue }
            overlapByIndex[turn.speakerIndex, default: 0] += overlap
        }
        return overlapByIndex
            .max { lhs, rhs in
                lhs.value != rhs.value ? lhs.value < rhs.value : lhs.key > rhs.key
            }?
            .key
    }

    /// Maps engine speaker indices to slot IDs, ordered by first appearance in the
    /// turn timeline, capped at `slotIDs.count`.
    nonisolated static func slotMapping(
        forTurns turns: [DiarizedSpeakerTurn],
        slotIDs: [String]
    ) -> [Int: String] {
        var mapping: [Int: String] = [:]
        for turn in turns.sorted(by: { $0.startSeconds < $1.startSeconds }) {
            guard mapping[turn.speakerIndex] == nil else { continue }
            guard mapping.count < slotIDs.count else { continue }
            mapping[turn.speakerIndex] = slotIDs[mapping.count]
        }
        return mapping
    }

    nonisolated static func overlapSeconds(
        aStart: TimeInterval, aEnd: TimeInterval,
        bStart: TimeInterval, bEnd: TimeInterval
    ) -> TimeInterval {
        max(0, min(aEnd, bEnd) - max(aStart, bStart))
    }
}
