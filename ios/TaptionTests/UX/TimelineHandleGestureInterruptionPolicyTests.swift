import Testing
@testable import Taption

struct TimelineHandleGestureInterruptionPolicyTests {
    @Test func cancellationWithDragStateIsAnInterruption() {
        #expect(TimelineHandleGestureInterruptionPolicy.isInterruption(
            wasLive: true, isLive: false, holdsDragState: true))
    }

    @Test func normalLiftAfterOnEndedClearedStateIsNotAnInterruption() {
        #expect(!TimelineHandleGestureInterruptionPolicy.isInterruption(
            wasLive: true, isLive: false, holdsDragState: false))
    }

    @Test func gestureStartOrIdleNeverRecovers() {
        #expect(!TimelineHandleGestureInterruptionPolicy.isInterruption(
            wasLive: false, isLive: true, holdsDragState: true))
        #expect(!TimelineHandleGestureInterruptionPolicy.isInterruption(
            wasLive: false, isLive: false, holdsDragState: true))
    }

    @Test func playheadRecoveryFinishesScrubAtLastPresentedFrameOnly() {
        #expect(TimelineHandleGestureInterruptionPolicy.playheadHandleRecovery(
            intent: .playheadDrag, lastScrubFrame: 1_798) == .finishScrub(frame: 1_798))
        #expect(TimelineHandleGestureInterruptionPolicy.playheadHandleRecovery(
            intent: .playheadDrag, lastScrubFrame: nil) == .finishScrub(frame: nil))
    }

    @Test func cancelledSliceNeverCommitsAndPendingDoesNothing() {
        #expect(TimelineHandleGestureInterruptionPolicy.playheadHandleRecovery(
            intent: .slice, lastScrubFrame: 5) == .discardSlice)
        #expect(TimelineHandleGestureInterruptionPolicy.playheadHandleRecovery(
            intent: .pending, lastScrubFrame: 5) == .none)
    }
}
