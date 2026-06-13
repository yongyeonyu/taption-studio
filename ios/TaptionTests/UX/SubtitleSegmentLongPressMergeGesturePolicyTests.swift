import Testing
@testable import Taption

struct SubtitleSegmentLongPressMergeGesturePolicyTests {
    @Test func longPressEntryArmsWholeSegmentMoveForSubtitleBodyHold() {
        #expect(SubtitleSegmentLongPressMergeGesturePolicy.isEnabled)
    }

    @Test func longPressActivationUsesPointFourSecondHold() {
        #expect(SubtitleSegmentLongPressMergeGesturePolicy.activationDuration == 0.4)
        #expect(SubtitleSegmentLongPressMergeGesturePolicy.maximumTouchTravel == 18)
    }

    @Test func horizontalDragPastThresholdTargetsPreviousOrNext() {
        #expect(SubtitleSegmentLongPressMergeGesturePolicy.target(for: -24) == .previous)
        #expect(SubtitleSegmentLongPressMergeGesturePolicy.target(for: -48) == .previous)
        #expect(SubtitleSegmentLongPressMergeGesturePolicy.target(for: 24) == .next)
        #expect(SubtitleSegmentLongPressMergeGesturePolicy.target(for: 48) == .next)
    }

    @Test func smallHorizontalDragKeepsLongPressAsPreviewOnly() {
        #expect(SubtitleSegmentLongPressMergeGesturePolicy.target(for: -23.9) == nil)
        #expect(SubtitleSegmentLongPressMergeGesturePolicy.target(for: 0) == nil)
        #expect(SubtitleSegmentLongPressMergeGesturePolicy.target(for: 23.9) == nil)
    }
}
