import Testing
@testable import Taption

struct PlaybackSubtitleSyncTests {
    @Test func precomputedFrameRangesBuildEquivalentSegmentIndex() {
        let fps = 60_000.0 / 1_001.0
        let subtitles = [
            SubtitleSegment(index: 3, start: 4.017, end: 5.503, text: "C"),
            SubtitleSegment(index: 1, start: 0.137, end: 1.119, text: "A"),
            SubtitleSegment(index: 2, start: 2.011, end: 3.997, text: "B")
        ]
        let frameRanges = subtitles.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: fps)
        }

        #expect(
            FrameClockSegmentIndex(subtitles: subtitles, frameRanges: frameRanges)
                == FrameClockSegmentIndex(subtitles: subtitles, fps: fps)
        )
    }

    @Test func frameIndexIDLookupKeepsSortedOffsetsForUnorderedInput() {
        let late = SubtitleSegment(index: 3, start: 4, end: 5, text: "Late")
        let early = SubtitleSegment(index: 1, start: 0, end: 1, text: "Early")
        let middle = SubtitleSegment(index: 2, start: 2, end: 3, text: "Middle")
        let index = FrameClockSegmentIndex(
            subtitles: [late, early, middle],
            fps: 30
        )

        #expect(index.sortedOffset(id: early.id) == 0)
        #expect(index.sortedOffset(id: middle.id) == 1)
        #expect(index.sortedOffset(id: late.id) == 2)
        #expect(index.segment(id: middle.id) == middle)
        #expect(index.contains(id: late.id))
    }

    @Test func findsActiveSubtitleByFrameIncludingSilenceRows() {
        let gap = SubtitleSegment(index: 0, start: 0, end: 1, text: "", isGap: true)
        let first = SubtitleSegment(index: 1, start: 1, end: 2, text: "First")
        let second = SubtitleSegment(index: 2, start: 3, end: 4, text: "Second")

        #expect(PlaybackSubtitleSync.activeSubtitleID(in: [gap, first, second], currentFrame: 15, fps: 30) == gap.id)
        #expect(PlaybackSubtitleSync.activeSubtitleID(in: [gap, first, second], currentFrame: 30, fps: 30) == first.id)
        #expect(PlaybackSubtitleSync.activeSubtitleID(in: [gap, first, second], currentFrame: 60, fps: 30) == nil)
        #expect(PlaybackSubtitleSync.activeSubtitleID(in: [gap, first, second], currentFrame: 90, fps: 30) == second.id)
    }

    @Test func frameIndexFindsActiveSubtitleByFrameIncludingSilenceRows() {
        let gap = SubtitleSegment(index: 0, start: 0, end: 1, text: "", isGap: true)
        let first = SubtitleSegment(index: 1, start: 1, end: 2, text: "First")
        let second = SubtitleSegment(index: 2, start: 3, end: 4, text: "Second")
        let index = FrameClockSegmentIndex(subtitles: [gap, first, second], fps: 30)

        #expect(PlaybackSubtitleSync.activeSubtitleID(in: index, currentFrame: 15) == gap.id)
        #expect(PlaybackSubtitleSync.activeSubtitleID(in: index, currentFrame: 30) == first.id)
        #expect(PlaybackSubtitleSync.activeSubtitleID(in: index, currentFrame: 60) == nil)
        #expect(PlaybackSubtitleSync.activeSubtitleID(in: index, currentFrame: 90) == second.id)
    }

    @Test func frameIndexReturnsActiveSubtitleProjectionRange() {
        let first = SubtitleSegment(index: 1, start: 1, end: 2, text: "First")
        let second = SubtitleSegment(index: 2, start: 3, end: 4, text: "Second")
        let index = FrameClockSegmentIndex(subtitles: [first, second], fps: 30)

        let projection = PlaybackSubtitleSync.activeSubtitleProjection(in: index, currentFrame: 45)

        #expect(projection?.id == first.id)
        #expect(projection?.lowerBound == 30)
        #expect(projection?.upperBound == 60)
        #expect(projection?.contains(frame: 45) == true)
        #expect(projection?.contains(frame: 60) == false)
    }

    @Test func playbackBeforeFirstSubtitleStaysEmpty() {
        let first = SubtitleSegment(index: 1, start: 1, end: 2, text: "First")
        let second = SubtitleSegment(index: 2, start: 3, end: 4, text: "Second")
        let subtitles = [first, second]
        let index = FrameClockSegmentIndex(subtitles: subtitles, fps: 30)
        let snapshot = PlaybackSubtitleSync.PlaybackBoundarySnapshot(
            subtitles: subtitles,
            fps: 30
        )

        #expect(PlaybackSubtitleSync.activeSubtitleID(in: subtitles, currentFrame: 0, fps: 30) == nil)
        #expect(PlaybackSubtitleSync.activeSubtitleID(in: subtitles, currentFrame: 15, fps: 30) == nil)
        #expect(PlaybackSubtitleSync.activeSubtitleID(in: index, currentFrame: 0) == nil)
        #expect(PlaybackSubtitleSync.activeSubtitleID(in: index, currentFrame: 15) == nil)
        #expect(PlaybackSubtitleSync.activeSubtitleProjection(in: snapshot, currentFrame: 0) == nil)
        #expect(PlaybackSubtitleSync.activeSubtitleProjection(in: snapshot, currentFrame: 15) == nil)
        #expect(PlaybackSubtitleSync.activeSubtitleText(in: index, activeSubtitleID: nil) == "")
        #expect(PlaybackSubtitleSync.activeSubtitleID(in: index, currentFrame: 30) == first.id)
    }

    @Test func frameIndexPreservesLinearSourceOrderForOverlaps() {
        let first = SubtitleSegment(index: 2, start: 0, end: 2, text: "First")
        let second = SubtitleSegment(index: 1, start: 0.5, end: 1.5, text: "Second")
        let index = FrameClockSegmentIndex(subtitles: [first, second], fps: 30)

        #expect(FrameClockSync.activeSegmentID(in: [first, second], currentFrame: 30, fps: 30) == first.id)
        #expect(PlaybackSubtitleSync.activeSubtitleID(in: index, currentFrame: 30) == first.id)
    }

    @Test func playbackFrameWinsOverManualSelectionOnlyWhilePlaying() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        let subtitles = [first, second]
        let index = FrameClockSegmentIndex(subtitles: subtitles, fps: 30)

        #expect(
            PlaybackSubtitleSync.resolvedActiveSubtitleID(
                in: subtitles,
                currentFrame: 75,
                fps: 30,
                selectedSubtitleID: first.id,
                isPlaying: false
            ) == first.id
        )
        #expect(
            PlaybackSubtitleSync.resolvedActiveSubtitleID(
                in: subtitles,
                currentFrame: 75,
                fps: 30,
                selectedSubtitleID: first.id,
                isPlaying: true
            ) == second.id
        )
        #expect(
            PlaybackSubtitleSync.resolvedActiveSubtitleID(
                in: index,
                currentFrame: 75,
                selectedSubtitleID: first.id,
                isPlaying: false
            ) == first.id
        )
        #expect(
            PlaybackSubtitleSync.resolvedActiveSubtitleID(
                in: index,
                currentFrame: 75,
                selectedSubtitleID: first.id,
                isPlaying: true
            ) == second.id
        )
    }

    @Test func boundaryJumpSelectsRightSegmentAtSharedBoundaryFrame() {
        // Adjacent subtitles share a boundary at frame 30 (first.end == second.start).
        // Under the half-open [start, end) rule a `<<` / `>>` jump that lands on
        // frame 30 must select the RIGHT segment (second), never the left one —
        // selecting the left is the boundary double-highlight regression.
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 1, end: 2, text: "Second")
        let index = FrameClockSegmentIndex(subtitles: [first, second], fps: 30)

        #expect(PlaybackSubtitleSync.boundaryJumpSelectionID(in: index, currentFrame: 30) == second.id)
        #expect(PlaybackSubtitleSync.boundaryJumpSelectionID(in: index, currentFrame: 0) == first.id)
        #expect(PlaybackSubtitleSync.boundaryJumpSelectionID(in: index, currentFrame: 15) == first.id)
        #expect(PlaybackSubtitleSync.boundaryJumpSelectionID(in: index, currentFrame: 45) == second.id)
    }

    @Test func boundaryJumpSelectionMatchesRenderedPausedActiveSubtitle() {
        // The selection a boundary jump lands on must equal the id the editor
        // renders as active while paused, so the two highlights collapse onto a
        // single segment. `displayedSubtitleFrameIndex` carries no gap rows.
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        let index = FrameClockSegmentIndex(subtitles: [first, second], fps: 30)

        for frame in [0, 30, 60, 75, 90, 150] {
            let selectionID = PlaybackSubtitleSync.boundaryJumpSelectionID(in: index, currentFrame: frame)
            let renderedActiveID = PlaybackSubtitleSync.resolvedActiveSubtitleID(
                in: index,
                currentFrame: frame,
                selectedSubtitleID: selectionID,
                isPlaying: false
            )
            #expect(selectionID == renderedActiveID)
        }
    }

    @Test func boundaryJumpDeselectsWhenLandingInGapOrBeforeFirst() {
        // No-gap displayed index: a frame inside a silence gap (45) resolves to no
        // active subtitle, and frames before the first subtitle clear selection.
        let first = SubtitleSegment(index: 1, start: 1, end: 2, text: "First")
        let second = SubtitleSegment(index: 2, start: 3, end: 4, text: "Second")
        let index = FrameClockSegmentIndex(subtitles: [first, second], fps: 30)

        #expect(PlaybackSubtitleSync.boundaryJumpSelectionID(in: index, currentFrame: 0) == nil)
        #expect(PlaybackSubtitleSync.boundaryJumpSelectionID(in: index, currentFrame: 75) == nil)
        #expect(PlaybackSubtitleSync.boundaryJumpSelectionID(in: index, currentFrame: 45) == first.id)
    }

    @Test func boundaryJumpClearsSelectionWhenActiveRowIsGap() {
        // A gap-inclusive index must still deselect on a gap row (matching the
        // playback selection-sync convention), never select the silence segment.
        let gap = SubtitleSegment(index: 0, start: 0, end: 1, text: "", isGap: true)
        let first = SubtitleSegment(index: 1, start: 1, end: 2, text: "First")
        let index = FrameClockSegmentIndex(subtitles: [gap, first], fps: 30)

        #expect(PlaybackSubtitleSync.boundaryJumpSelectionID(in: index, currentFrame: 15) == nil)
        #expect(PlaybackSubtitleSync.boundaryJumpSelectionID(in: index, currentFrame: 30) == first.id)
    }

    @Test func activeSubtitleTextMatchesEditorDisplayText() {
        let subtitle = SubtitleSegment(index: 1, start: 0, end: 1, text: "Line", source: "detail")
        let gap = SubtitleSegment(index: 0, start: 1, end: 2, text: "", isGap: true)

        #expect(PlaybackSubtitleSync.activeSubtitleText(in: [subtitle, gap], activeSubtitleID: subtitle.id) == "Line")
        #expect(PlaybackSubtitleSync.activeSubtitleText(in: [subtitle, gap], activeSubtitleID: gap.id) == "")

        let index = FrameClockSegmentIndex(subtitles: [subtitle, gap], fps: 30)
        #expect(PlaybackSubtitleSync.activeSubtitleText(in: index, activeSubtitleID: subtitle.id) == "Line")
        #expect(PlaybackSubtitleSync.activeSubtitleText(in: index, activeSubtitleID: gap.id) == "")
    }
}
