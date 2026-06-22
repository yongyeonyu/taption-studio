import Testing
@testable import Taption

struct TimelineTextEditingPlaybackSyncPolicyTests {
    @Test func editEntryKeepsCurrentPlayheadFrameInsideHighlightedSegment() {
        let segment = SubtitleSegment(index: 1, start: 4, end: 5, text: "Focused")

        let preferredFrame = TimelineTextEditingPlaybackSyncPolicy.preferredFrameForEditingEntry(
            segment: segment,
            currentFrame: 135,
            fps: 30
        )

        #expect(preferredFrame == 135)
    }

    @Test func editEntryFallsBackToSegmentStartWhenPlayheadIsOutsideSegment() {
        let segment = SubtitleSegment(index: 1, start: 4, end: 5, text: "Focused")

        let preferredFrame = TimelineTextEditingPlaybackSyncPolicy.preferredFrameForEditingEntry(
            segment: segment,
            currentFrame: 90,
            fps: 30
        )

        #expect(preferredFrame == nil)
    }
}
