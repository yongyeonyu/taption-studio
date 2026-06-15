import Testing
@testable import Taption

struct TimelineTrackpadEditTargetTests {
    @Test func preferredFrameSubtitleWinsOverSelection() {
        let selectedID = UUID()
        let touchedID = UUID()
        let subtitles = [
            SubtitleSegment(id: selectedID, index: 1, start: 0, end: 1, text: "One"),
            SubtitleSegment(id: touchedID, index: 2, start: 1, end: 2, text: "Two")
        ]

        let resolvedID = TimelineTrackpadEditTarget.segmentID(
            in: subtitles,
            selectedSubtitleID: selectedID,
            activeSubtitleID: nil,
            currentFrame: 0,
            fps: 30,
            preferredFrame: 45
        )

        #expect(resolvedID == touchedID)
    }

    @Test func selectedSubtitleWinsWhenItIsEditable() {
        let selectedID = UUID()
        let activeID = UUID()
        let subtitles = [
            SubtitleSegment(id: selectedID, index: 1, start: 0, end: 1, text: "One"),
            SubtitleSegment(id: activeID, index: 2, start: 1, end: 2, text: "Two")
        ]

        let resolvedID = TimelineTrackpadEditTarget.segmentID(
            in: subtitles,
            selectedSubtitleID: selectedID,
            activeSubtitleID: activeID,
            currentFrame: 45,
            fps: 30
        )

        #expect(resolvedID == selectedID)
    }

    @Test func activeSubtitleBecomesFallbackWhenSelectionIsGap() {
        let selectedGapID = UUID()
        let activeID = UUID()
        let subtitles = [
            SubtitleSegment(id: selectedGapID, index: 1, start: 0, end: 1, text: "", isGap: true),
            SubtitleSegment(id: activeID, index: 2, start: 1, end: 2, text: "Two")
        ]

        let resolvedID = TimelineTrackpadEditTarget.segmentID(
            in: subtitles,
            selectedSubtitleID: selectedGapID,
            activeSubtitleID: activeID,
            currentFrame: 45,
            fps: 30
        )

        #expect(resolvedID == selectedGapID)
    }

    @Test func currentPlayheadSubtitleBecomesFallbackWhenSelectionAndActiveAreUnavailable() {
        let timelineID = UUID()
        let subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "One"),
            SubtitleSegment(id: timelineID, index: 2, start: 1, end: 2, text: "Two")
        ]

        let resolvedID = TimelineTrackpadEditTarget.segmentID(
            in: subtitles,
            selectedSubtitleID: nil,
            activeSubtitleID: nil,
            currentFrame: 45,
            fps: 30
        )

        #expect(resolvedID == timelineID)
    }

    @Test func resolverReturnsNilWhenSubtitlesIsEmpty() {
        let resolvedID = TimelineTrackpadEditTarget.segmentID(
            in: [],
            selectedSubtitleID: nil,
            activeSubtitleID: nil,
            currentFrame: 10,
            fps: 30
        )

        #expect(resolvedID == nil)
    }
}
