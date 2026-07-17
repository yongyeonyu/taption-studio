import Testing
@testable import Taption

struct SubtitleRowMarkerPresentationPolicyTests {
    // fps 30: FrameClockSync resolves this to 30...60, while row marker
    // ownership deliberately uses the half-open interval [30, 60).
    private let segment = SubtitleSegment(index: 1, start: 1, end: 2, text: "Hello")
    private let fps = 30.0

    @Test func MarkersInsideTheHalfOpenRangeBelongToTheRow() {
        let frames = SubtitleRowMarkerPresentationPolicy.markerFrames(
            inSegment: segment,
            allMarkerFrames: [30, 45, 60],
            fps: fps
        )

        #expect(frames == [30, 45])
    }

    @Test func SharedBoundaryMarkerBelongsOnlyToTheRowThatStartsThere() {
        let left = SubtitleSegment(index: 1, start: 1, end: 2, text: "Left")
        let right = SubtitleSegment(index: 2, start: 2, end: 3, text: "Right")

        let leftFrames = SubtitleRowMarkerPresentationPolicy.markerFrames(
            inSegment: left,
            allMarkerFrames: [60],
            fps: fps
        )
        let rightFrames = SubtitleRowMarkerPresentationPolicy.markerFrames(
            inSegment: right,
            allMarkerFrames: [60],
            fps: fps
        )

        #expect(leftFrames.isEmpty)
        #expect(rightFrames == [60])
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

    @Test func PrimaryMarkerFrameIsTheEarliestMarker() {
        #expect(SubtitleRowMarkerPresentationPolicy.primaryMarkerFrame(forMarkerFrames: [60, 30, 45]) == 30)
        #expect(SubtitleRowMarkerPresentationPolicy.primaryMarkerFrame(forMarkerFrames: []) == nil)
    }

    @Test func BadgeCountOnlyShowsForMultipleMarkers() {
        #expect(SubtitleRowMarkerPresentationPolicy.badgeCount(forMarkerFrames: []) == nil)
        #expect(SubtitleRowMarkerPresentationPolicy.badgeCount(forMarkerFrames: [30]) == nil)
        #expect(SubtitleRowMarkerPresentationPolicy.badgeCount(forMarkerFrames: [30, 45]) == 2)
        #expect(SubtitleRowMarkerPresentationPolicy.badgeCount(forMarkerFrames: [30, 45, 60]) == 3)
    }
}
