import Foundation
import Testing
@testable import Taption

struct SubtitleEditorSpeakerFilterPolicyTests {
    private func segment(
        id: UUID = UUID(),
        index: Int,
        speaker: String? = nil,
        assignments: [String?]? = nil,
        text: String? = nil
    ) -> SubtitleSegment {
        SubtitleSegment(
            id: id,
            index: index,
            start: Double(index),
            end: Double(index + 1),
            text: text ?? "caption \(index)",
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

    @Test func speakerAndTextFiltersComposeWithoutMutatingDocumentOrder() {
        let selected = segment(
            index: 11,
            speaker: "00",
            assignments: ["00", "S2"],
            text: "Target phrase"
        )
        let wrongSpeaker = segment(index: 12, speaker: "S1", text: "Target phrase")
        let wrongText = segment(index: 13, speaker: "S2", text: "Other phrase")
        let source = [selected, wrongSpeaker, wrongText]

        // Stored slot IDs are zero-based ("00"…"03") while `S1`…`S4` and
        // `Speaker 1`…`Speaker 4` are the one-based labels for the same slots, so
        // `"01"` is exactly `S2`. Selecting `S2` is what makes `wrongSpeaker`
        // (S1 with the matching text) and `wrongText` (S2 with other text) each
        // fail exactly one half of the composed filter.
        let filtered = SubtitleEditorSpeakerFilterPolicy.filtered(
            subtitles: source,
            speakerID: "01",
            query: "target"
        )

        #expect(filtered.map(\.id) == [selected.id])
        #expect(source.map(\.id) == [selected.id, wrongSpeaker.id, wrongText.id])
    }

    @Test func projectionKeyNormalizesSpeakerAliasesAndSearchWhitespace() {
        let first = SubtitleEditorSpeakerFilterPolicy.projectionKey(
            speakerID: "S1",
            query: "  TARGET  "
        )
        let second = SubtitleEditorSpeakerFilterPolicy.projectionKey(
            speakerID: "00",
            query: "target"
        )

        #expect(first == second)
        #expect(first != .all)
    }

    @Test func filterMenuCountsTheWholeProjectAndEveryMultiSpeakerAssignment() {
        let s1 = segment(index: 1, speaker: "S1", text: "needle")
        let shared = segment(
            index: 2,
            speaker: "S1",
            assignments: ["S1", "S2"],
            text: "other"
        )
        let s2 = segment(index: 3, speaker: "S2", text: "other")
        let source = [s1, shared, s2]

        #expect(SubtitleEditorSpeakerFilterPolicy.count(subtitles: source, speakerID: nil) == 3)
        #expect(SubtitleEditorSpeakerFilterPolicy.count(subtitles: source, speakerID: "S1") == 2)
        #expect(SubtitleEditorSpeakerFilterPolicy.count(subtitles: source, speakerID: "S2") == 2)
        #expect(SubtitleEditorSpeakerFilterPolicy.count(subtitles: source, speakerID: "S3") == 0)
        // Search narrows the visible projection but never the menu totals.
        #expect(
            SubtitleEditorSpeakerFilterPolicy.filtered(
                subtitles: source,
                speakerID: nil,
                query: "needle"
            ).count == 1
        )
        #expect(SubtitleEditorSpeakerFilterPolicy.count(subtitles: source, speakerID: nil) == 3)
    }
}
