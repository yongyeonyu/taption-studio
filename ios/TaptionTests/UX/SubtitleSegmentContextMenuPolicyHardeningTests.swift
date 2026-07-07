import Foundation
import Testing
@testable import Taption

// Coverage hardening for SubtitleSegmentContextMenuPolicy.splitFrame.
// New file — does not touch the existing SubtitleSegmentContextMenuPolicyTests.
@Suite struct SubtitleSegmentContextMenuPolicyHardeningTests {

    @Test func reversedInputsNormalizeAndSplitAtInteriorPlayhead() {
        // start > end must be normalized (min/max) before the interior test.
        #expect(SubtitleSegmentContextMenuPolicy.splitFrame(startFrame: 200, endFrame: 100, playheadFrame: 140) == 140)
    }

    @Test func reversedInputsPlayheadOutsideFallsBackToMidpoint() {
        #expect(SubtitleSegmentContextMenuPolicy.splitFrame(startFrame: 200, endFrame: 100, playheadFrame: 400) == 150)
    }

    @Test func oddWidthMidpointFloorsTowardStart() {
        // (100 + 201) / 2 == 150 (integer division truncates 150.5).
        #expect(SubtitleSegmentContextMenuPolicy.splitFrame(startFrame: 100, endFrame: 201, playheadFrame: 5) == 150)
    }

    @Test func firstStrictlyInteriorFrameSplitsAtPlayhead() {
        #expect(SubtitleSegmentContextMenuPolicy.splitFrame(startFrame: 100, endFrame: 200, playheadFrame: 101) == 101)
    }

    @Test func lastStrictlyInteriorFrameSplitsAtPlayhead() {
        #expect(SubtitleSegmentContextMenuPolicy.splitFrame(startFrame: 100, endFrame: 200, playheadFrame: 199) == 199)
    }

    @Test func spanOfOneExpandsEndSoMidpointIsInterior() {
        // resolvedEnd = max(start+2, end) = 102; playhead 100 is not interior => midpoint (100+102)/2.
        #expect(SubtitleSegmentContextMenuPolicy.splitFrame(startFrame: 100, endFrame: 101, playheadFrame: 100) == 101)
    }

    @Test func degenerateSpanSyntheticEndParticipatesInInteriorCheck() {
        // start == end == 100 => resolvedEnd clamped to 102; playhead 101 is strictly inside.
        #expect(SubtitleSegmentContextMenuPolicy.splitFrame(startFrame: 100, endFrame: 100, playheadFrame: 101) == 101)
    }

    @Test func negativeFramesHaveNoUnsignedAssumptions() {
        #expect(SubtitleSegmentContextMenuPolicy.splitFrame(startFrame: -200, endFrame: -100, playheadFrame: -150) == -150)
        #expect(SubtitleSegmentContextMenuPolicy.splitFrame(startFrame: -200, endFrame: -100, playheadFrame: 0) == -150)
    }
}
