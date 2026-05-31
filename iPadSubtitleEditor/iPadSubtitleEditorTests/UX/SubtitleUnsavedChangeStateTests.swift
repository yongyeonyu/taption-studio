import Testing
@testable import iPadSubtitleEditor

struct SubtitleUnsavedChangeStateTests {
    @Test func textAndTimingChangesAreTrackedSeparatelyFromSavedBaseline() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        let baseline = SubtitleSavedChangeBaseline([first, second])

        let changed = baseline.changes(in: [
            first.updatingTiming(start: 0.1, end: 1.1),
            second.updatingText("Second edited")
        ])

        #expect(changed.hasTimingChange(for: first.id))
        #expect(!changed.hasTimingHighlight(for: first.id))
        #expect(!changed.hasTextChange(for: first.id))
        #expect(!changed.hasTimingChange(for: second.id))
        #expect(!changed.hasTimingHighlight(for: second.id))
        #expect(changed.hasTextChange(for: second.id))
        #expect(changed.changedSegmentCount == 2)
    }

    @Test func newRowsAreMarkedAsTextAndTimingChanges() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let added = SubtitleSegment(index: 2, start: 2, end: 3, text: "Added")
        let baseline = SubtitleSavedChangeBaseline([first])

        let changed = baseline.changes(in: [first, added])

        #expect(changed.hasTimingChange(for: added.id))
        #expect(changed.hasTimingHighlight(for: added.id))
        #expect(changed.hasTextChange(for: added.id))
    }

    @Test func durationChangeCreatesTimingHighlight() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let baseline = SubtitleSavedChangeBaseline([first])

        let changed = baseline.changes(in: [
            first.updatingTiming(start: 0, end: 1.2)
        ])

        #expect(changed.hasTimingChange(for: first.id))
        #expect(changed.hasTimingHighlight(for: first.id))
    }

    @Test func positionOnlyReflowDoesNotCreateTimingHighlight() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        let third = SubtitleSegment(index: 3, start: 4, end: 5, text: "Third")
        let baseline = SubtitleSavedChangeBaseline([first, second, third])

        let changed = baseline.changes(in: [
            first,
            second.updatingTiming(start: 1, end: 2),
            third.updatingTiming(start: 3, end: 4)
        ])

        #expect(changed.hasTimingChange(for: second.id))
        #expect(changed.hasTimingChange(for: third.id))
        #expect(!changed.hasTimingHighlight(for: second.id))
        #expect(!changed.hasTimingHighlight(for: third.id))
    }

    @Test func attachedTrimHighlightsOnlySegmentsWhoseLengthsChanged() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 1, end: 2, text: "Second")
        let third = SubtitleSegment(index: 3, start: 3, end: 4, text: "Third")
        let baseline = SubtitleSavedChangeBaseline([first, second, third])

        let changed = baseline.changes(in: [
            first.updatingTiming(start: 0, end: 1.5),
            second.updatingTiming(start: 1.5, end: 2.0),
            third
        ])

        #expect(changed.hasTimingHighlight(for: first.id))
        #expect(changed.hasTimingHighlight(for: second.id))
        #expect(!changed.hasTimingHighlight(for: third.id))
    }

    @Test func speakerOnlyChangesDoNotCreateTextOrTimingMarkers() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First", speaker: "00")
        let baseline = SubtitleSavedChangeBaseline([first])

        let changed = baseline.changes(in: [first.updatingSpeaker("01")])

        #expect(!changed.hasTimingChange(for: first.id))
        #expect(!changed.hasTimingHighlight(for: first.id))
        #expect(!changed.hasTextChange(for: first.id))
        #expect(changed.hasMetadataChange(for: first.id))
        #expect(!changed.isEmpty)
    }

    @Test func tinyTimingNoiseInsideToleranceDoesNotCreateMarker() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let baseline = SubtitleSavedChangeBaseline([first])

        let changed = baseline.changes(in: [
            first.updatingTiming(start: 0.0002, end: 1.0002)
        ])

        #expect(changed.isEmpty)
        #expect(!changed.hasTimingHighlight(for: first.id))
    }
}
