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

    @Test func EditModeTransportVisitsSubtitleClipAndCutEdgesInBothDirections() {
        let cue = SubtitleSegment(index: 1, start: 3, end: 8, text: "Crosses cuts")
        let next = SubtitleSegment(index: 2, start: 10, end: 11, text: "Next")
        let rows = [cue, next]
        let stops = [0, 90, 180, 195, 210, 240, 300, 330, 600]
        for pair in zip(stops, stops.dropFirst()) {
            let forward = EditingSubtitleTransportNavigationPolicy.target(
                direction: .forward, currentFrame: pair.0, subtitles: rows,
                clipBoundaryFrames: [180], cutBoundaryFrames: [180, 210, 240],
                markerFrames: [195], fps: 30, totalFrames: 600
            )
            let backward = EditingSubtitleTransportNavigationPolicy.target(
                direction: .backward, currentFrame: pair.1, subtitles: rows,
                clipBoundaryFrames: [180], cutBoundaryFrames: [180, 210, 240],
                markerFrames: [195], fps: 30, totalFrames: 600
            )
            #expect(forward?.frame == pair.1)
            #expect(backward?.frame == pair.0)
        }
        let inside = EditingSubtitleTransportNavigationPolicy.target(
            direction: .forward, currentFrame: 150, subtitles: rows,
            clipBoundaryFrames: [180], fps: 30, totalFrames: 600
        )
        #expect(inside?.frame == 180)
        #expect(inside?.segmentID == cue.id)
        let subtitleStart = EditingSubtitleTransportNavigationPolicy.target(
            direction: .backward, currentFrame: 150, subtitles: rows,
            clipBoundaryFrames: [180], fps: 30, totalFrames: 600
        )
        #expect(subtitleStart?.frame == 90)
        #expect(subtitleStart?.segmentID == cue.id)
    }

    @Test func EditModeTransportStopsAtCutsInSilenceWithoutCreatingEditingTarget() {
        let cue = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let gap = SubtitleSegment(index: 2, start: 1, end: 2, text: "", isGap: true)
        let next = SubtitleSegment(index: 3, start: 2, end: 3, text: "Next")
        let rows = [cue, gap, next]
        let gapStart = EditingSubtitleTransportNavigationPolicy.target(
            direction: .forward, currentFrame: 15, subtitles: rows,
            cutBoundaryFrames: [45], fps: 30, totalFrames: 90
        )
        #expect(gapStart?.frame == 30)
        #expect(gapStart?.segmentID == nil)
        let cut = EditingSubtitleTransportNavigationPolicy.target(
            direction: .forward, currentFrame: 30, subtitles: rows,
            cutBoundaryFrames: [45], fps: 30, totalFrames: 90
        )
        #expect(cut?.frame == 45)
        #expect(cut?.segmentID == nil)
        let nextCue = EditingSubtitleTransportNavigationPolicy.target(
            direction: .forward, currentFrame: 45, subtitles: rows,
            cutBoundaryFrames: [45], fps: 30, totalFrames: 90
        )
        #expect(nextCue?.frame == 60)
        #expect(nextCue?.segmentID == next.id)
        #expect(EditingSubtitleTransportNavigationPolicy.target(
            direction: .backward, currentFrame: 0, subtitles: rows, fps: 30, totalFrames: 90
        ) == nil)
        #expect(EditingSubtitleTransportNavigationPolicy.target(
            direction: .forward, currentFrame: 90, subtitles: rows, fps: 30, totalFrames: 90
        ) == nil)
    }

    @Test func DetectedCutsRemainNavigableWithoutAnySubtitles() {
        let target = EditingSubtitleTransportNavigationPolicy.target(
            direction: .forward, currentFrame: 0, subtitles: [],
            clipBoundaryFrames: [60], cutBoundaryFrames: [30], fps: 30, totalFrames: 90
        )
        #expect(target?.frame == 30)
        #expect(target?.segmentID == nil)
        // Negative control: removing the cut makes the next stop the clip edge.
        let withoutCut = EditingSubtitleTransportNavigationPolicy.target(
            direction: .forward, currentFrame: 0, subtitles: [],
            clipBoundaryFrames: [60], fps: 30, totalFrames: 90
        )
        #expect(withoutCut?.frame == 60)
    }

    @Test func FractionalFPSKeepsDetectedCutsOnExactOriginalFrames() {
        let fps = 60_000.0 / 1001.0
        let cue = SubtitleSegment(index: 1, start: 120 / fps, end: 240 / fps, text: "NTSC")
        let index = PlaybackBoundaryNavigationPolicy.BoundaryIndex(
            subtitles: [cue], clipBoundaryFrames: [200],
            cutBoundaryFrames: [101, 200, 230, 240], markerFrames: [100],
            fps: fps, totalFrames: 600
        )
        #expect(index.sortedFrames == [0, 100, 101, 120, 200, 230, 240, 600])
        #expect(index.targetFrame(direction: .forward, currentFrame: 100, totalFrames: 600) == 101)
        #expect(index.targetFrame(direction: .backward, currentFrame: 102, totalFrames: 600) == 101)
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
