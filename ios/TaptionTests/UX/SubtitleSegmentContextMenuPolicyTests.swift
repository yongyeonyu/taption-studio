import Testing
@testable import Taption

struct SubtitleSegmentContextMenuPolicyTests {
    @Test func splitsAtPlayheadWhenStrictlyInsideSegment() {
        let frame = SubtitleSegmentContextMenuPolicy.splitFrame(
            startFrame: 100,
            endFrame: 200,
            playheadFrame: 140
        )
        #expect(frame == 140)
    }

    @Test func fallsBackToMidpointWhenPlayheadBeforeSegment() {
        let frame = SubtitleSegmentContextMenuPolicy.splitFrame(
            startFrame: 100,
            endFrame: 200,
            playheadFrame: 50
        )
        #expect(frame == 150)
    }

    @Test func fallsBackToMidpointWhenPlayheadAfterSegment() {
        let frame = SubtitleSegmentContextMenuPolicy.splitFrame(
            startFrame: 100,
            endFrame: 200,
            playheadFrame: 400
        )
        #expect(frame == 150)
    }

    @Test func playheadOnStartOrEndBoundaryFallsBackToMidpoint() {
        // Boundaries are not "strictly inside", so a split there would be
        // degenerate — fall back to the midpoint instead.
        #expect(SubtitleSegmentContextMenuPolicy.splitFrame(startFrame: 100, endFrame: 200, playheadFrame: 100) == 150)
        #expect(SubtitleSegmentContextMenuPolicy.splitFrame(startFrame: 100, endFrame: 200, playheadFrame: 200) == 150)
    }

    @Test func degenerateSpanStillYieldsInteriorMidpoint() {
        // endFrame is treated as at least startFrame + 2 so the midpoint is
        // always interior, never equal to the start.
        let frame = SubtitleSegmentContextMenuPolicy.splitFrame(
            startFrame: 100,
            endFrame: 100,
            playheadFrame: 100
        )
        #expect(frame == 101)
    }
}
