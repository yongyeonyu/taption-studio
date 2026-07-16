import Foundation
import Testing
@testable import Taption

struct SpeakerDiarizationAssignmentMapperTests {
    private func segment(_ index: Int, _ start: Double, _ end: Double, gap: Bool = false) -> SubtitleSegment {
        SubtitleSegment(index: index, start: start, end: end, text: "line \(index)", isGap: gap)
    }

    @Test func dominantSpeakerPerSegmentIsAssignedByOverlap() {
        let segments = [segment(1, 0, 2), segment(2, 2, 4)]
        let turns = [
            DiarizedSpeakerTurn(speakerIndex: 0, startSeconds: 0, endSeconds: 2),
            DiarizedSpeakerTurn(speakerIndex: 1, startSeconds: 2, endSeconds: 4)
        ]
        let out = SpeakerDiarizationAssignmentMapper.assignSpeakers(to: segments, turns: turns)
        #expect(out[0].speaker == "00")
        #expect(out[1].speaker == "01")
    }

    @Test func gapSegmentsAndNonOverlappingSegmentsAreCleared() {
        let segments = [segment(1, 10, 12), segment(2, 0, 2, gap: true)]
        let turns = [DiarizedSpeakerTurn(speakerIndex: 0, startSeconds: 0, endSeconds: 2)]
        let out = SpeakerDiarizationAssignmentMapper.assignSpeakers(to: segments, turns: turns)
        #expect(out[0].speaker == nil) // no overlap
        #expect(out[1].speaker == nil) // gap
    }

    @Test func distinctSpeakersBeyondAssignableSlotsStayUnassigned() {
        // Four distinct diarized speakers; only three slots exist.
        let segments = [segment(1, 0, 1), segment(2, 1, 2), segment(3, 2, 3), segment(4, 3, 4)]
        let turns = [
            DiarizedSpeakerTurn(speakerIndex: 0, startSeconds: 0, endSeconds: 1),
            DiarizedSpeakerTurn(speakerIndex: 1, startSeconds: 1, endSeconds: 2),
            DiarizedSpeakerTurn(speakerIndex: 2, startSeconds: 2, endSeconds: 3),
            DiarizedSpeakerTurn(speakerIndex: 3, startSeconds: 3, endSeconds: 4)
        ]
        let out = SpeakerDiarizationAssignmentMapper.assignSpeakers(to: segments, turns: turns)
        #expect(out[0].speaker == "00")
        #expect(out[1].speaker == "01")
        #expect(out[2].speaker == "02")
        #expect(out[3].speaker == nil) // 4th speaker exceeds the 3 assignable slots
    }

    @Test func slotMappingFollowsFirstAppearanceOrderNotIndexOrder() {
        // Speaker 5 speaks first, then speaker 2 → 5 maps to slot 0, 2 maps to slot 1.
        let turns = [
            DiarizedSpeakerTurn(speakerIndex: 5, startSeconds: 0, endSeconds: 1),
            DiarizedSpeakerTurn(speakerIndex: 2, startSeconds: 1, endSeconds: 2)
        ]
        let mapping = SpeakerDiarizationAssignmentMapper.slotMapping(
            forTurns: turns,
            slotIDs: SpeakerDiarizationAssignmentMapper.assignableSlotIDs
        )
        #expect(mapping[5] == "00")
        #expect(mapping[2] == "01")
    }

    @Test func overlapTieBreaksTowardLowerSpeakerIndex() {
        // Segment [0,2] overlaps speaker 0 (0-1) and speaker 1 (1-2) equally.
        let turns = [
            DiarizedSpeakerTurn(speakerIndex: 0, startSeconds: 0, endSeconds: 1),
            DiarizedSpeakerTurn(speakerIndex: 1, startSeconds: 1, endSeconds: 2)
        ]
        let dominant = SpeakerDiarizationAssignmentMapper.dominantSpeakerIndex(
            forSegmentStart: 0, end: 2, turns: turns
        )
        #expect(dominant == 0)
    }

    @Test func emptyTurnsClearAllSegments() {
        let segments = [segment(1, 0, 2, gap: false)]
        let out = SpeakerDiarizationAssignmentMapper.assignSpeakers(to: segments, turns: [])
        #expect(out[0].speaker == nil)
    }
}
