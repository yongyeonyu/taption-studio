import Testing
@testable import iPadSubtitleEditor

struct SubtitleSegmentTests {
    @Test func storesCoreFieldsAndLegacyDetailAlias() {
        let id = UUID(uuidString: "11111111-2222-3333-4444-555555555555") ?? UUID()
        let segment = SubtitleSegment(
            id: id,
            index: 7,
            start: 12.5,
            end: 15.25,
            text: "Sample subtitle",
            speaker: "Narrator",
            isGap: true,
            source: "Imported from roughcut"
        )

        #expect(segment.id == id)
        #expect(segment.index == 7)
        #expect(segment.start == 12.5)
        #expect(segment.end == 15.25)
        #expect(segment.text == "Sample subtitle")
        #expect(segment.speaker == "Narrator")
        #expect(segment.speakerLineAssignments == nil)
        #expect(segment.isGap)
        #expect(segment.source == "Imported from roughcut")
        #expect(segment.detail == "Imported from roughcut")
    }

    @Test func detailInitializerKeepsSourceAvailable() {
        let segment = SubtitleSegment(
            index: 2,
            start: 1.0,
            end: 2.0,
            text: "Legacy detail init",
            detail: "Legacy source",
            speaker: nil,
            isGap: false
        )

        #expect(segment.source == "Legacy source")
        #expect(segment.detail == "Legacy source")
    }

    @Test func legacySpeakerResolvesAcrossVisibleLines() {
        let segment = SubtitleSegment(
            index: 3,
            start: 1.0,
            end: 2.0,
            text: "First\nSecond",
            speaker: "00"
        )

        #expect(segment.resolvedSpeakerLineAssignments(lineCount: 2) == ["00", "00"])
    }

    @Test func lineSpeakerAssignmentsTrimTrailingNoneAndKeepPrimarySpeaker() {
        let segment = SubtitleSegment(
            index: 4,
            start: 1.0,
            end: 2.0,
            text: "First\nSecond",
            speaker: "00",
            speakerLineAssignments: ["00", nil]
        )

        #expect(segment.speaker == "00")
        #expect(segment.speakerLineAssignments == ["00"])
        #expect(segment.resolvedSpeakerLineAssignments(lineCount: 2) == ["00", nil])

        let updated = segment.updatingSpeakerLineAssignment("01", at: 1, visibleLineCount: 2)
        #expect(updated.speaker == "00")
        #expect(updated.speakerLineAssignments == ["00", "01"])
    }
}
