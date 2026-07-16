import Testing
@testable import Taption

struct PlaybackBoundaryNavigationPolicyTests {
    private let subtitles = [
        SubtitleSegment(index: 1, start: 1, end: 2, text: "First"),
        SubtitleSegment(index: 2, start: 3, end: 4, text: "Second")
    ]

    @Test func BoundariesCombineSubtitleStartsEndsClipsAndTimelineEdges() {
        let boundaries = PlaybackBoundaryNavigationPolicy.sortedBoundaryFrames(
            subtitles: subtitles,
            clipBoundaryFrames: [0, 75, 75, 150],
            fps: 30,
            totalFrames: 150
        )

        #expect(boundaries == [0, 30, 60, 75, 90, 120, 150])
    }

    @Test func PreviousAndNextChooseNearestSortedBoundaryAroundPlayhead() {
        let previous = target(.backward, currentFrame: 80)
        let next = target(.forward, currentFrame: 80)

        #expect(previous == 75)
        #expect(next == 90)
    }

    @Test func NavigationIsStrictWhenPlayheadAlreadySitsOnBoundary() {
        #expect(target(.backward, currentFrame: 75) == 60)
        #expect(target(.forward, currentFrame: 75) == 90)
    }

    @Test func NavigationFallsBackToTimelineEndpoints() {
        #expect(target(.backward, currentFrame: 0) == 0)
        #expect(target(.forward, currentFrame: 150) == 150)
    }

    // P7: user marker frames join the same snap-candidate set as subtitle and
    // clip edges, so `<<` / `>>` transport lands on a bookmarked instant.
    @Test func MarkerFramesJoinTheSortedBoundarySet() {
        let boundaries = PlaybackBoundaryNavigationPolicy.sortedBoundaryFrames(
            subtitles: subtitles,
            clipBoundaryFrames: [75],
            markerFrames: [45, 110],
            fps: 30,
            totalFrames: 150
        )

        #expect(boundaries == [0, 30, 45, 60, 75, 90, 110, 120, 150])
    }

    @Test func NavigationSnapsToNearestMarkerFrame() {
        let previous = PlaybackBoundaryNavigationPolicy.targetFrame(
            direction: .backward,
            currentFrame: 50,
            subtitles: subtitles,
            clipBoundaryFrames: [75],
            markerFrames: [45],
            fps: 30,
            totalFrames: 150
        )
        let next = PlaybackBoundaryNavigationPolicy.targetFrame(
            direction: .forward,
            currentFrame: 100,
            subtitles: subtitles,
            clipBoundaryFrames: [75],
            markerFrames: [110],
            fps: 30,
            totalFrames: 150
        )

        #expect(previous == 45)
        #expect(next == 110)
    }

    @Test func OmittedMarkerFramesLeaveBoundarySetUnchanged() {
        let withoutMarkers = PlaybackBoundaryNavigationPolicy.sortedBoundaryFrames(
            subtitles: subtitles,
            clipBoundaryFrames: [0, 75, 75, 150],
            fps: 30,
            totalFrames: 150
        )

        #expect(withoutMarkers == [0, 30, 60, 75, 90, 120, 150])
    }

    private func target(
        _ direction: PlaybackBoundaryNavigationDirection,
        currentFrame: Int
    ) -> Int {
        PlaybackBoundaryNavigationPolicy.targetFrame(
            direction: direction,
            currentFrame: currentFrame,
            subtitles: subtitles,
            clipBoundaryFrames: [75],
            fps: 30,
            totalFrames: 150
        )
    }
}
