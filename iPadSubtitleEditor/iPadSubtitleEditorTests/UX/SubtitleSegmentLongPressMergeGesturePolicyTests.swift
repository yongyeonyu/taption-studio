import Testing
@testable import iPadSubtitleEditor

struct SubtitleSegmentLongPressMergeGesturePolicyTests {
    @Test func longPressActivationUsesHalfSecondHold() {
        #expect(SubtitleSegmentLongPressMergeGesturePolicy.activationDuration == 0.5)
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
