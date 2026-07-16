import Testing
@testable import Taption

struct SubtitleRippleTimingPolicyTests {
    @Test func MovesWholeSegmentPreservingLength() {
        let move = SubtitleRippleTimingPolicy.move(
            currentStartFrame: 30,
            currentEndFrame: 60,
            requestedStartFrame: 90
        )

        #expect(move == SubtitleRippleTimingPolicy.Move(
            movedStartFrame: 90,
            movedEndFrame: 120,
            deltaFrames: 60
        ))
        // Length preserved.
        #expect((move?.movedEndFrame ?? 0) - (move?.movedStartFrame ?? 0) == 60 - 30)
    }

    @Test func NegativeDeltaShiftsEarlier() {
        let move = SubtitleRippleTimingPolicy.move(
            currentStartFrame: 100,
            currentEndFrame: 130,
            requestedStartFrame: 70
        )

        #expect(move?.deltaFrames == -30)
        #expect(move?.movedStartFrame == 70)
        #expect(move?.movedEndFrame == 100)
    }

    @Test func ZeroEffectiveDeltaReturnsNil() {
        #expect(SubtitleRippleTimingPolicy.move(
            currentStartFrame: 30,
            currentEndFrame: 60,
            requestedStartFrame: 30
        ) == nil)
    }

    @Test func RequestedStartClampsToZeroAndRecomputesDelta() {
        // Requesting a negative start clamps to frame 0; the delta is the
        // clamped distance so the following-segment shift stays in lockstep.
        let move = SubtitleRippleTimingPolicy.move(
            currentStartFrame: 20,
            currentEndFrame: 50,
            requestedStartFrame: -40
        )

        #expect(move?.movedStartFrame == 0)
        #expect(move?.deltaFrames == -20)
        #expect(move?.movedEndFrame == 30)
    }

    @Test func ClampingToTheCurrentStartIsANoOp() {
        // Current start already at 0, requested negative clamps back to 0 -> nil.
        #expect(SubtitleRippleTimingPolicy.move(
            currentStartFrame: 0,
            currentEndFrame: 30,
            requestedStartFrame: -10
        ) == nil)
    }
}
