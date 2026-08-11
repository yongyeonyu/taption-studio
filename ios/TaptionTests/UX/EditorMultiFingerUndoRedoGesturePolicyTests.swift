import Testing
@testable import Taption

struct EditorMultiFingerUndoRedoGesturePolicyTests {
    @Test func twoFingerTapMapsToUndoAndThreeFingerTapMapsToRedo() {
        #expect(TimelineTrackpadGesturePolicy.historyAction(forTapTouchCount: 2) == .undo)
        #expect(TimelineTrackpadGesturePolicy.historyAction(forTapTouchCount: 3) == .redo)
    }

    @Test func otherTouchCountsDoNotTriggerEditHistory() {
        #expect(TimelineTrackpadGesturePolicy.historyAction(forTapTouchCount: 1) == nil)
        #expect(TimelineTrackpadGesturePolicy.historyAction(forTapTouchCount: 4) == nil)
    }

    @Test func touchpadSingleAndDoubleTapConflictResolvesWithoutLosingUndo() {
        #expect(
            TimelineTrackpadGesturePolicy.multiFingerTapResolution(
                touchCount: 2,
                isSecondNearbyTwoFingerTap: false
            ) == .scheduleUndo
        )
        #expect(
            TimelineTrackpadGesturePolicy.multiFingerTapResolution(
                touchCount: 2,
                isSecondNearbyTwoFingerTap: true
            ) == .alignNearestSubtitleBoundary
        )
        #expect(
            TimelineTrackpadGesturePolicy.multiFingerTapResolution(
                touchCount: 2,
                isSecondNearbyTwoFingerTap: true,
                allowsBoundaryAlignment: false
            ) == .scheduleUndo
        )
        #expect(
            TimelineTrackpadGesturePolicy.multiFingerTapResolution(
                touchCount: 3,
                isSecondNearbyTwoFingerTap: false
            ) == .redo
        )
    }

    @Test @MainActor func pinchSuppressionBlocksBothTwoFingerUndoAndThreeFingerRedoDuringTheGuardWindow() {
        TimelineTrackpadGestureSuppression.resetForTesting()
        defer { TimelineTrackpadGestureSuppression.resetForTesting() }

        TimelineTrackpadGestureSuppression.suppressHistoryForCurrentPinchSession(
            currentTime: 10,
            duration: 0.45
        )

        #expect(
            !TimelineTrackpadGesturePolicy.shouldHandleWindowHistoryTap(
                forTapTouchCount: 2,
                currentTime: 10.10
            )
        )
        #expect(
            !TimelineTrackpadGesturePolicy.shouldHandleWindowHistoryTap(
                forTapTouchCount: 3,
                currentTime: 10.10
            )
        )
        #expect(
            TimelineTrackpadGesturePolicy.shouldHandleWindowHistoryTap(
                forTapTouchCount: 2,
                currentTime: 10.50
            )
        )
        #expect(
            TimelineTrackpadGesturePolicy.shouldHandleWindowHistoryTap(
                forTapTouchCount: 3,
                currentTime: 10.50
            )
        )
    }

    @Test @MainActor func trackpadTwoFingerClassificationSuppressesTheFirstTapUndo() {
        TimelineTrackpadGestureSuppression.resetForTesting()
        defer { TimelineTrackpadGestureSuppression.resetForTesting() }

        TimelineTrackpadGestureSuppression.suppressHistoryForTrackpadMultiTouchSession(
            currentTime: 20,
            duration: 0.45
        )

        #expect(!TimelineTrackpadGesturePolicy.shouldHandleWindowHistoryTap(
            forTapTouchCount: 2,
            currentTime: 20.1
        ))
        #expect(TimelineTrackpadGesturePolicy.shouldHandleWindowHistoryTap(
            forTapTouchCount: 2,
            currentTime: 20.5
        ))
    }

    @Test func mockHapticFeedbackProviderRecordsTriggersCorrectly() {
        let provider = MockHapticFeedbackProvider()
        #expect(provider.lightFeedbackCount == 0)
        #expect(provider.mediumFeedbackCount == 0)

        provider.triggerLightFeedback()
        provider.triggerMediumFeedback()

        #expect(provider.lightFeedbackCount == 1)
        #expect(provider.mediumFeedbackCount == 1)
    }
}
