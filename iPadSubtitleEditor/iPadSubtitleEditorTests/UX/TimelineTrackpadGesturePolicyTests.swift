import CoreGraphics
import Testing
@testable import iPadSubtitleEditor

struct TimelineTrackpadGesturePolicyTests {
    @Test func singleFingerHoldArmsPlayheadDragAfterDelay() {
        let decision = TimelineTrackpadGesturePolicy.singleFingerDecision(
            startPoint: CGPoint(x: 120, y: 40),
            currentPoint: CGPoint(x: 123, y: 42),
            elapsedTime: 0.20
        )

        #expect(decision == .playheadDrag)
    }

    @Test func singleFingerLargeTranslationStartsPanInsteadOfArmingPlayhead() {
        let decision = TimelineTrackpadGesturePolicy.singleFingerDecision(
            startPoint: CGPoint(x: 120, y: 40),
            currentPoint: CGPoint(x: 137, y: 44),
            elapsedTime: 0.08
        )

        #expect(decision == .pan)
    }

    @Test func singleFingerLargeTranslationAfterHoldRecognizedAsPan() {
        let decision = TimelineTrackpadGesturePolicy.singleFingerDecision(
            startPoint: CGPoint(x: 120, y: 40),
            currentPoint: CGPoint(x: 137, y: 44),
            elapsedTime: 0.45
        )

        #expect(decision == .pan)
    }

    @Test func singleFingerHighVelocityImmediatelyPromotesToPan() {
        let decision = TimelineTrackpadGesturePolicy.singleFingerDecision(
            startPoint: CGPoint(x: 120, y: 40),
            currentPoint: CGPoint(x: 150, y: 40), // distance = 30 >= 24
            elapsedTime: 0.50
        )

        #expect(decision == .pan)
    }

    @Test func singleFingerSmallMotionWaitsForClearPanOrHoldIntent() {
        let decision = TimelineTrackpadGesturePolicy.singleFingerDecision(
            startPoint: CGPoint(x: 120, y: 40),
            currentPoint: CGPoint(x: 125, y: 43),
            elapsedTime: 0.08
        )

        #expect(decision == .pending)
    }

    @Test func twoFingerDistanceChangeKeepsPinchZoomMode() {
        let decision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 40),
            currentCentroid: CGPoint(x: 123, y: 41),
            startDistance: 96,
            currentDistance: 132
        )

        #expect(decision == .pinch)
    }

    @Test func smallTwoFingerMotionWaitsForClearPinchIntent() {
        let decision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 40),
            currentCentroid: CGPoint(x: 124, y: 42),
            startDistance: 96,
            currentDistance: 98
        )

        #expect(decision == .pending)
    }

    @Test func pinchStillWinsWhenCentroidAlsoMoves() {
        let decision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 40),
            currentCentroid: CGPoint(x: 126, y: 42),
            startDistance: 96,
            currentDistance: 138
        )

        #expect(decision == .pinch)
    }

    @Test func twoFingerDownwardDragStartsSliceInsteadOfPinch() {
        let decision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 40),
            currentCentroid: CGPoint(x: 123, y: 58),
            startDistance: 96,
            currentDistance: 101
        )

        #expect(decision == .slice)
    }

    @Test func strongScaleChangeStillKeepsPinchIntent() {
        let decision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 40),
            currentCentroid: CGPoint(x: 123, y: 58),
            startDistance: 96,
            currentDistance: 126
        )

        #expect(decision == .pinch)
    }

    @Test func singleFingerSmallMotionStillWaitsBelowTheNewPanThreshold() {
        let decision = TimelineTrackpadGesturePolicy.singleFingerDecision(
            startPoint: CGPoint(x: 120, y: 40),
            currentPoint: CGPoint(x: 125.5, y: 42),
            elapsedTime: 0.08
        )

        #expect(decision == .pending)
    }

    @Test func pendingToPanPromotionKeepsOverflowBeyondDeadZone() {
        let translation = TimelineTrackpadGesturePolicy.panTranslationWhenPromotingFromPending(
            pendingTranslationX: 18
        )

        #expect(translation == 12)
    }

    @Test func pendingToPanPromotionPreservesDirectionForReverseDrags() {
        let translation = TimelineTrackpadGesturePolicy.panTranslationWhenPromotingFromPending(
            pendingTranslationX: -14
        )

        #expect(translation == -8)
    }

    @Test func editingDismissConsumesTrackpadTouchWhenEitherEditorIsFocused() {
        #expect(
            TimelineTrackpadGesturePolicy.shouldConsumeTouchForEditingDismiss(
                isSubtitleEditorTextFocused: true,
                isTimelineSubtitleTextFocused: false,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: nil
            )
        )
        #expect(
            TimelineTrackpadGesturePolicy.shouldConsumeTouchForEditingDismiss(
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: true,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: nil
            )
        )
    }

    @Test func editingDismissAlsoConsumesWhenFocusIDsRemainDuringKeyboardTearDown() {
        #expect(
            TimelineTrackpadGesturePolicy.shouldConsumeTouchForEditingDismiss(
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: false,
                editingSubtitleEditorID: UUID(),
                editingTimelineSubtitleID: nil
            )
        )
        #expect(
            TimelineTrackpadGesturePolicy.shouldConsumeTouchForEditingDismiss(
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: false,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: UUID()
            )
        )
        #expect(
            !TimelineTrackpadGesturePolicy.shouldConsumeTouchForEditingDismiss(
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: false,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: nil
            )
        )
    }

    @Test func videoWidgetDismissConsumesSubtitleEditorEditingState() {
        #expect(
            TimelineTrackpadGesturePolicy.shouldConsumeVideoWidgetTouchForSubtitleEditorDismiss(
                isSubtitleEditorTextFocused: true,
                editingSubtitleEditorID: nil
            )
        )
        #expect(
            TimelineTrackpadGesturePolicy.shouldConsumeVideoWidgetTouchForSubtitleEditorDismiss(
                isSubtitleEditorTextFocused: false,
                editingSubtitleEditorID: UUID()
            )
        )
        #expect(
            !TimelineTrackpadGesturePolicy.shouldConsumeVideoWidgetTouchForSubtitleEditorDismiss(
                isSubtitleEditorTextFocused: false,
                editingSubtitleEditorID: nil
            )
        )
    }

    @Test func doubleTapIsSuppressedForAShortWindowAfterMultiTouch() {
        #expect(
            !TimelineTrackpadGesturePolicy.allowsDoubleTap(
                currentTime: 10.1,
                lastMultiTouchInteractionTime: 10.0
            )
        )
        #expect(
            TimelineTrackpadGesturePolicy.allowsDoubleTap(
                currentTime: 10.5,
                lastMultiTouchInteractionTime: 10.0
            )
        )
    }
}
