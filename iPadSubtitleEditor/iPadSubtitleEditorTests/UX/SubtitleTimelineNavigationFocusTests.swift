import Testing
@testable import iPadSubtitleEditor

struct SubtitleTimelineNavigationFocusTests {
    @Test func focusUsesSubtitleContainingFrame() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")

        let focusedID = SubtitleTimelineNavigationFocus.focusedSubtitleID(
            in: [first, second],
            frame: 75,
            fps: 30
        )

        #expect(focusedID == second.id)
    }

    @Test func focusFallsBackToNearestSubtitleInSilenceGapAndAtEdges() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 4, end: 5, text: "Second")

        #expect(SubtitleTimelineNavigationFocus.focusedSubtitleID(in: [first, second], frame: 45, fps: 30) == first.id)
        #expect(SubtitleTimelineNavigationFocus.focusedSubtitleID(in: [first, second], frame: 90, fps: 30) == second.id)
        #expect(SubtitleTimelineNavigationFocus.focusedSubtitleID(in: [first, second], frame: 9_999, fps: 30) == second.id)
    }

    @Test func focusCanAvoidEdgeFallbackWhenDisabled() {
        let first = SubtitleSegment(index: 1, start: 1, end: 2, text: "First")
        let second = SubtitleSegment(index: 2, start: 4, end: 5, text: "Second")

        #expect(SubtitleTimelineNavigationFocus.focusedSubtitleID(
            in: [first, second],
            frame: 0,
            fps: 30,
            allowEdgeFallback: false
        ) == nil)
        #expect(SubtitleTimelineNavigationFocus.focusedSubtitleID(
            in: [first, second],
            frame: 45,
            fps: 30,
            allowEdgeFallback: false
        ) == first.id)
        #expect(SubtitleTimelineNavigationFocus.focusedSubtitleID(
            in: [first, second],
            frame: 150,
            fps: 30,
            allowEdgeFallback: false
        ) == nil)
    }

}
