import Testing
@testable import Taption

struct SubtitleRowMarkerPresentationPolicyTests {
    // fps 30: a 1s..2s segment spans frames [30, 60] inclusive.
    private let segment = SubtitleSegment(index: 1, start: 1, end: 2, text: "Hello")
    private let fps = 30.0

    @Test func MarkersInsideTheInclusiveRangeBelongToTheRow() {
        let frames = SubtitleRowMarkerPresentationPolicy.markerFrames(
            inSegment: segment,
            allMarkerFrames: [30, 45, 60],
            fps: fps
        )

        #expect(frames == [30, 45, 60])
    }

    @Test func MarkersOutsideTheRangeAreExcluded() {
        let frames = SubtitleRowMarkerPresentationPolicy.markerFrames(
            inSegment: segment,
            allMarkerFrames: [29, 45, 61, 200],
            fps: fps
        )

        #expect(frames == [45])
    }

    @Test func ReturnedFramesAreSortedAscending() {
        let frames = SubtitleRowMarkerPresentationPolicy.markerFrames(
            inSegment: segment,
            allMarkerFrames: [55, 31, 45],
            fps: fps
        )

        #expect(frames == [31, 45, 55])
    }

    @Test func GapSegmentsNeverSurfaceMarkers() {
        let gap = SubtitleSegment(index: 2, start: 1, end: 2, text: "", isGap: true)
        let frames = SubtitleRowMarkerPresentationPolicy.markerFrames(
            inSegment: gap,
            allMarkerFrames: [30, 45, 60],
            fps: fps
        )

        #expect(frames.isEmpty)
    }

    @Test func EmptyMarkerSetShortCircuitsToNoWork() {
        let frames = SubtitleRowMarkerPresentationPolicy.markerFrames(
            inSegment: segment,
            allMarkerFrames: [],
            fps: fps
        )

        #expect(frames.isEmpty)
    }

    @Test func JumpFrameIsTheEarliestMarker() {
        #expect(SubtitleRowMarkerPresentationPolicy.jumpFrame(forMarkerFrames: [60, 30, 45]) == 30)
        #expect(SubtitleRowMarkerPresentationPolicy.jumpFrame(forMarkerFrames: []) == nil)
    }

    @Test func BadgeCountOnlyShowsForMultipleMarkers() {
        #expect(SubtitleRowMarkerPresentationPolicy.badgeCount(forMarkerFrames: []) == nil)
        #expect(SubtitleRowMarkerPresentationPolicy.badgeCount(forMarkerFrames: [30]) == nil)
        #expect(SubtitleRowMarkerPresentationPolicy.badgeCount(forMarkerFrames: [30, 45]) == 2)
        #expect(SubtitleRowMarkerPresentationPolicy.badgeCount(forMarkerFrames: [30, 45, 60]) == 3)
    }
}
