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

    @Test func ReusedBoundaryIndexMatchesOneShotNavigationAcrossFrames() {
        let index = PlaybackBoundaryNavigationPolicy.BoundaryIndex(
            subtitles: subtitles,
            clipBoundaryFrames: [75],
            markerFrames: [45, 110],
            fps: 30,
            totalFrames: 150
        )

        for frame in [-20, 0, 44, 45, 46, 75, 109, 110, 111, 150, 200] {
            for direction in [
                PlaybackBoundaryNavigationDirection.backward,
                PlaybackBoundaryNavigationDirection.forward
            ] {
                let cached = index.targetFrame(
                    direction: direction,
                    currentFrame: frame,
                    totalFrames: 150
                )
                let oneShot = PlaybackBoundaryNavigationPolicy.targetFrame(
                    direction: direction,
                    currentFrame: frame,
                    subtitles: subtitles,
                    clipBoundaryFrames: [75],
                    markerFrames: [45, 110],
                    fps: 30,
                    totalFrames: 150
                )
                #expect(cached == oneShot)
            }
        }
    }

    @Test func EditModeTransportMovesToAdjacentSubtitlesInsteadOfCurrentSubtitleEdges() {
        let first = SubtitleSegment(index: 1, start: 1, end: 2, text: "First")
        let current = SubtitleSegment(index: 2, start: 3, end: 8, text: "Current")
        let next = SubtitleSegment(index: 3, start: 10, end: 11, text: "Next")
        let rows = [first, current, next]

        let previousTarget = EditingSubtitleTransportNavigationPolicy.target(
            direction: .backward,
            currentSubtitleID: current.id,
            currentFrame: 150,
            subtitles: rows,
            fps: 30,
            totalFrames: 600
        )
        let nextTarget = EditingSubtitleTransportNavigationPolicy.target(
            direction: .forward,
            currentSubtitleID: current.id,
            currentFrame: 150,
            subtitles: rows,
            fps: 30,
            totalFrames: 600
        )

        #expect(previousTarget?.segmentID == first.id)
        #expect(previousTarget?.frame == 30)
        #expect(nextTarget?.segmentID == next.id)
        #expect(nextTarget?.frame == 300)
        #expect(nextTarget?.frame != 240) // current subtitle end
    }

    @Test func EditModeTransportSkipsGapRowsAndStopsAtSubtitleListEdges() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let gap = SubtitleSegment(index: 2, start: 1, end: 2, text: "", isGap: true)
        let next = SubtitleSegment(index: 3, start: 2, end: 3, text: "Next")
        let rows = [first, gap, next]

        let forwardTarget = EditingSubtitleTransportNavigationPolicy.target(
            direction: .forward,
            currentSubtitleID: first.id,
            currentFrame: 15,
            subtitles: rows,
            fps: 30,
            totalFrames: 90
        )
        #expect(forwardTarget?.segmentID == next.id)
        #expect(forwardTarget?.frame == 60)
        #expect(
            EditingSubtitleTransportNavigationPolicy.target(
                direction: .backward,
                currentSubtitleID: first.id,
                currentFrame: 15,
                subtitles: rows,
                fps: 30,
                totalFrames: 90
            ) == nil
        )
        #expect(
            EditingSubtitleTransportNavigationPolicy.target(
                direction: .forward,
                currentSubtitleID: next.id,
                currentFrame: 75,
                subtitles: rows,
                fps: 30,
                totalFrames: 90
            ) == nil
        )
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
