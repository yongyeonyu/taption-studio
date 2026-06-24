import CoreGraphics
import Testing
@testable import Taption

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
            currentPoint: CGPoint(x: 124, y: 42),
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

    @Test func modestTwoFingerScaleChangeNowStartsPinchSooner() {
        let decision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 40),
            currentCentroid: CGPoint(x: 122, y: 41),
            startDistance: 96,
            currentDistance: 99
        )

        #expect(decision == .pinch)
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

    @Test func twoFingerUpwardDragStartsSliceInsteadOfPinch() {
        let decision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 40),
            currentCentroid: CGPoint(x: 123, y: 22),
            startDistance: 96,
            currentDistance: 101
        )

        #expect(decision == .slice)
    }

    @Test func twoFingerVerticalDragStaysPendingWhenSliceIsDisabled() {
        let decision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 40),
            currentCentroid: CGPoint(x: 123, y: 58),
            startDistance: 96,
            currentDistance: 101,
            allowsSlice: false
        )

        #expect(decision == .pending)
    }

    @Test func twoFingerSliceCallbacksAreBlockedDuringSubtitleEditing() {
        #expect(!TimelineTrackpadGesturePolicy.shouldRouteTwoFingerSliceCallbacks(isEditingSubtitle: true))
        #expect(TimelineTrackpadGesturePolicy.shouldRouteTwoFingerSliceCallbacks(isEditingSubtitle: false))
    }

    @Test func twoFingerPinchStillWorksWhenSliceIsDisabled() {
        let decision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 40),
            currentCentroid: CGPoint(x: 123, y: 58),
            startDistance: 96,
            currentDistance: 126,
            allowsSlice: false
        )

        #expect(decision == .pinch)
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
            currentPoint: CGPoint(x: 124.25, y: 41.25),
            elapsedTime: 0.08
        )

        #expect(decision == .pending)
    }

    @Test func singleFingerPanStartsWithSmallerTravelThanBefore() {
        let decision = TimelineTrackpadGesturePolicy.singleFingerDecision(
            startPoint: CGPoint(x: 120, y: 40),
            currentPoint: CGPoint(x: 124.6, y: 41.5),
            elapsedTime: 0.08
        )

        #expect(decision == .pan)
    }

    @Test func pendingToPanPromotionKeepsOverflowBeyondDeadZone() {
        let translation = TimelineTrackpadGesturePolicy.panTranslationWhenPromotingFromPending(
            pendingTranslationX: 18
        )

        #expect(translation == 13.5)
    }

    @Test func pendingToPanPromotionPreservesDirectionForReverseDrags() {
        let translation = TimelineTrackpadGesturePolicy.panTranslationWhenPromotingFromPending(
            pendingTranslationX: -14
        )

        #expect(translation == -9.5)
    }

    @Test func twoFingerSliceVisualOffsetFollowsCentroidMotion() {
        #expect(
            TimelineTrackpadGesturePolicy.twoFingerSliceVisualOffsetY(
                startCentroid: CGPoint(x: 120, y: 40),
                currentCentroid: CGPoint(x: 90, y: 64)
            ) == 24
        )
        #expect(
            TimelineTrackpadGesturePolicy.twoFingerSliceVisualOffsetY(
                startCentroid: CGPoint(x: 120, y: 40),
                currentCentroid: CGPoint(x: 140, y: 32)
            ) == -8
        )
    }

    @Test func playheadHandleDragWaitsUntilAxisIntentIsClear() {
        #expect(
            TimelineTrackpadGesturePolicy.playheadHandleDragIntent(
                translation: CGSize(width: 4, height: 5)
            ) == .pending
        )
        #expect(
            TimelineTrackpadGesturePolicy.playheadHandleDragIntent(
                translation: CGSize(width: 10, height: 9)
            ) == .pending
        )
    }

    @Test func playheadHandleHorizontalIntentOwnsDirectPlayheadDrag() {
        let decision = TimelineTrackpadGesturePolicy.playheadHandleDragIntent(
            translation: CGSize(width: 18, height: 4)
        )

        #expect(decision == .playheadDrag)
    }

    @Test func playheadHandleSmallHorizontalIntentStartsDirectPlayheadDrag() {
        let decision = TimelineTrackpadGesturePolicy.playheadHandleDragIntent(
            translation: CGSize(width: 7, height: 1)
        )

        #expect(decision == .playheadDrag)
    }

    @Test func playheadHandleSmallVerticalMotionStillWaitsForSliceThreshold() {
        let decision = TimelineTrackpadGesturePolicy.playheadHandleDragIntent(
            translation: CGSize(width: 1, height: 7)
        )

        #expect(decision == .pending)
    }

    @Test func playheadHandleDownwardIntentOwnsSliceReveal() {
        let decision = TimelineTrackpadGesturePolicy.playheadHandleDragIntent(
            translation: CGSize(width: 4, height: 18)
        )

        #expect(decision == .slice)
    }

    @Test func playheadHandleUpwardVerticalMotionDoesStartSliceReveal() {
        let decision = TimelineTrackpadGesturePolicy.playheadHandleDragIntent(
            translation: CGSize(width: 4, height: -18)
        )

        #expect(decision == .slice)
    }

    @Test func directPlayheadHandleIgnoresTrackpadDirectionInversion() {
        #expect(
            TimelineTrackpadGesturePolicy.directPlayheadHandleViewportTranslationX(
                18,
                invertsTrackpadDirection: false
            ) == 18
        )
        #expect(
            TimelineTrackpadGesturePolicy.directPlayheadHandleViewportTranslationX(
                18,
                invertsTrackpadDirection: true
            ) == 18
        )
    }

    @Test func playheadDragFrameFilterSuppressesSingleFrameReverseJitter() {
        var filter = PlayheadDragFrameJitterFilter()
        filter.reset(anchorFrame: 100)

        #expect(filter.filteredFrame(101, finished: false) == 101)
        #expect(filter.filteredFrame(100, finished: false) == 101)
    }

    @Test func playheadDragFrameFilterAcceptsConfirmedReverseScrub() {
        var filter = PlayheadDragFrameJitterFilter()
        filter.reset(anchorFrame: 100)

        _ = filter.filteredFrame(101, finished: false)

        #expect(filter.filteredFrame(100, finished: false) == 101)
        #expect(filter.filteredFrame(100, finished: false) == 100)
    }

    @Test func playheadDragFrameFilterDoesNotDelayReleaseFrame() {
        var filter = PlayheadDragFrameJitterFilter()
        filter.reset(anchorFrame: 100)

        _ = filter.filteredFrame(101, finished: false)

        #expect(filter.filteredFrame(100, finished: true) == 100)
        #expect(filter.filteredFrame(80, finished: false) == 80)
    }

    @Test func playheadImmediateFrameFilterTracksSingleFrameReverseWithoutHolding() {
        var filter = PlayheadDragFrameJitterFilter.immediateResponse()
        filter.reset(anchorFrame: 100)

        #expect(filter.filteredFrame(101, finished: false) == 101)
        #expect(filter.filteredFrame(100, finished: false) == 100)
    }

    @Test func editingDismissNoLongerConsumesTrackpadTouchWhenEitherEditorIsFocused() {
        #expect(
            !TimelineTrackpadGesturePolicy.shouldConsumeTouchForEditingDismiss(
                isSubtitleEditorTextFocused: true,
                isTimelineSubtitleTextFocused: false,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: nil
            )
        )
        #expect(
            !TimelineTrackpadGesturePolicy.shouldConsumeTouchForEditingDismiss(
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: true,
                editingSubtitleEditorID: nil,
                editingTimelineSubtitleID: nil
            )
        )
    }

    @Test func editingDismissAlsoStaysDisabledWhenFocusIDsRemainDuringKeyboardTearDown() {
        #expect(
            !TimelineTrackpadGesturePolicy.shouldConsumeTouchForEditingDismiss(
                isSubtitleEditorTextFocused: false,
                isTimelineSubtitleTextFocused: false,
                editingSubtitleEditorID: UUID(),
                editingTimelineSubtitleID: nil
            )
        )
        #expect(
            !TimelineTrackpadGesturePolicy.shouldConsumeTouchForEditingDismiss(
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

    @Test func videoWidgetDismissNoLongerConsumesSubtitleEditorEditingState() {
        #expect(
            !TimelineTrackpadGesturePolicy.shouldConsumeVideoWidgetTouchForSubtitleEditorDismiss(
                isSubtitleEditorTextFocused: true,
                editingSubtitleEditorID: nil
            )
        )
        #expect(
            !TimelineTrackpadGesturePolicy.shouldConsumeVideoWidgetTouchForSubtitleEditorDismiss(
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

    @Test func twoFingerSwipeUpWithMinimalZoomIsSlice() {
        let decision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 100),
            currentCentroid: CGPoint(x: 121, y: 80), // translationY = -20, translationX = 1
            startDistance: 96,
            currentDistance: 98 // distanceDelta = 2, scaleDelta = 0.02
        )
        #expect(decision == .slice)
    }

    @Test func twoFingerZoomWithSlightVerticalWiggleIsPinch() {
        let decision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 100),
            currentCentroid: CGPoint(x: 132, y: 108), // translationY = 8, translationX = 12
            startDistance: 96,
            currentDistance: 126 // distanceDelta = 30, scaleDelta = 0.3125
        )
        #expect(decision == .pinch)
    }

    @Test func twoFingerDiagonalMotionWithoutDominanceIsPending() {
        let decision = TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: CGPoint(x: 120, y: 100),
            currentCentroid: CGPoint(x: 135, y: 115), // translationY = 15, translationX = 15
            startDistance: 96,
            currentDistance: 110 // distanceDelta = 14, scaleDelta = 0.1458
        )
        #expect(decision == .pending)
    }
}
