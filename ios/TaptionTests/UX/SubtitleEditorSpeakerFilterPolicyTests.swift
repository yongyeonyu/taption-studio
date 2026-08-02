import Foundation
import Testing
@testable import Taption

struct SubtitleEditorSpeakerFilterPolicyTests {
    private func segment(
        id: UUID = UUID(),
        index: Int,
        speaker: String? = nil,
        assignments: [String?]? = nil
    ) -> SubtitleSegment {
        SubtitleSegment(
            id: id,
            index: index,
            start: Double(index),
            end: Double(index + 1),
            text: "caption \(index)",
            speaker: speaker,
            speakerLineAssignments: assignments
        )
    }

    @Test func allFilterIsAPureIdentityProjection() {
        let source = [
            segment(index: 1, speaker: "00"),
            segment(index: 2, speaker: "03")
        ]

        #expect(
            SubtitleEditorSpeakerFilterPolicy.filtered(subtitles: source, speakerID: nil)
                == source
        )
    }

    @Test func selectedSpeakerMatchesPrimaryAndAnyLineAssignment() {
        let primary = segment(index: 1, speaker: "Speaker 2")
        let multiSpeaker = segment(
            index: 2,
            speaker: "00",
            assignments: ["00", "S3", nil]
        )
        let other = segment(index: 3, speaker: "01")

        let filtered = SubtitleEditorSpeakerFilterPolicy.filtered(
            subtitles: [primary, multiSpeaker, other],
            speakerID: "02"
        )

        #expect(filtered.map(\.id) == [multiSpeaker.id])
        #expect(SubtitleEditorSpeakerFilterPolicy.includes(primary, speakerID: "S2"))
        #expect(SubtitleEditorSpeakerFilterPolicy.includes(multiSpeaker, speakerID: "Speaker 3"))
    }

    @Test func filteringKeepsOriginalOrderingAndIdentityForRestoration() {
        let first = segment(index: 40, speaker: "00")
        let hidden = segment(index: 10, speaker: "01")
        let last = segment(index: 90, speaker: "00")
        let source = [first, hidden, last]

        let selected = SubtitleEditorSpeakerFilterPolicy.filtered(
            subtitles: source,
            speakerID: "S1"
        )

        #expect(selected.map(\.id) == [first.id, last.id])
        #expect(selected.map(\.index) == [40, 90])
        #expect(source.map(\.id) == [first.id, hidden.id, last.id])
        #expect(
            SubtitleEditorSpeakerFilterPolicy.filtered(subtitles: source, speakerID: nil)
                .map(\.id) == source.map(\.id)
        )
    }
}
