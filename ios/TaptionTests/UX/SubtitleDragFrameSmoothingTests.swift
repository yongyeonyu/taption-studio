import Testing
@testable import Taption

struct SubtitleDragFrameSmoothingTests {
    @Test func suppressesSingleFrameReverseJitterDuringDrag() {
        var smoother = SubtitleDragFrameSmoother(jitterFrames: 1, reverseConfirmations: 2)

        #expect(smoother.filteredFrame(100) == 100)
        #expect(smoother.filteredFrame(101) == 101)
        #expect(smoother.filteredFrame(100) == 101)
    }

    @Test func acceptsDeliberateSmallReverseAfterConfirmation() {
        var smoother = SubtitleDragFrameSmoother(jitterFrames: 1, reverseConfirmations: 2)

        _ = smoother.filteredFrame(100)
        _ = smoother.filteredFrame(101)

        #expect(smoother.filteredFrame(100) == 101)
        #expect(smoother.filteredFrame(100) == 100)
    }

    @Test func acceptsLargerReverseImmediatelyForIntentionalDrag() {
        var smoother = SubtitleDragFrameSmoother(jitterFrames: 1, reverseConfirmations: 2)

        _ = smoother.filteredFrame(100)
        _ = smoother.filteredFrame(104)

        #expect(smoother.filteredFrame(101) == 101)
    }

    @Test func resetUsesAnchorFrameForSegmentBodyMoves() {
        var smoother = SubtitleDragFrameSmoother(jitterFrames: 1, reverseConfirmations: 2)
        smoother.reset(anchorFrame: 240)

        #expect(smoother.filteredFrame(241) == 241)
        #expect(smoother.filteredFrame(240) == 241)
    }

    @Test func anchorSuppressesFirstBoundaryReverseJitter() {
        var smoother = SubtitleDragFrameSmoother(jitterFrames: 1, reverseConfirmations: 2)
        smoother.reset(anchorFrame: 120)

        #expect(smoother.filteredFrame(119) == 119)
        #expect(smoother.filteredFrame(120) == 119)
        #expect(smoother.filteredFrame(120) == 120)
    }

    @Test func immediateResponseProfileAcceptsSingleFrameDirectionReversals() {
        var smoother = SubtitleDragFrameSmoother.immediateResponse()
        smoother.reset(anchorFrame: 400)

        #expect(smoother.filteredFrame(401) == 401)
        #expect(smoother.filteredFrame(400) == 400)
    }

    @Test func wholeSegmentMoveProfileFiltersTinyStepsAndReverseJitter() {
        var smoother = SubtitleDragFrameSmoother.wholeSegmentMove()
        smoother.reset(anchorFrame: 100)

        #expect(smoother.filteredFrame(101) == 100)
        #expect(smoother.filteredFrame(102) == 102)
        #expect(smoother.filteredFrame(101) == 102)
        #expect(smoother.filteredFrame(100) == 102)
        #expect(smoother.filteredFrame(100) == 102)
        #expect(smoother.filteredFrame(100) == 100)
    }
}
