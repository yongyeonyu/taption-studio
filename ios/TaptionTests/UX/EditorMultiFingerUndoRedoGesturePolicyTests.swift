import Testing
@testable import Taption

struct EditorMultiFingerUndoRedoGesturePolicyTests {
    @Test func twoFingerTapMapsToUndoAndThreeFingerTapMapsToRedo() {
        #expect(EditorMultiFingerUndoRedoGesturePolicy.action(forTapTouchCount: 2) == .undo)
        #expect(EditorMultiFingerUndoRedoGesturePolicy.action(forTapTouchCount: 3) == .redo)
    }

    @Test func otherTouchCountsDoNotTriggerEditHistory() {
        #expect(EditorMultiFingerUndoRedoGesturePolicy.action(forTapTouchCount: 1) == nil)
        #expect(EditorMultiFingerUndoRedoGesturePolicy.action(forTapTouchCount: 4) == nil)
    }

    @Test func pinchSuppressionBlocksBothTwoFingerUndoAndThreeFingerRedoDuringTheGuardWindow() {
        EditorMultiFingerUndoRedoGestureSuppression.resetForTesting()
        defer { EditorMultiFingerUndoRedoGestureSuppression.resetForTesting() }

        EditorMultiFingerUndoRedoGestureSuppression.suppressUndoForCurrentPinchSession(
            currentTime: 10,
            duration: 0.45
        )

        #expect(
            !EditorMultiFingerUndoRedoGesturePolicy.shouldHandleTap(
                forTapTouchCount: 2,
                currentTime: 10.10
            )
        )
        #expect(
            !EditorMultiFingerUndoRedoGesturePolicy.shouldHandleTap(
                forTapTouchCount: 3,
                currentTime: 10.10
            )
        )
        #expect(
            EditorMultiFingerUndoRedoGesturePolicy.shouldHandleTap(
                forTapTouchCount: 2,
                currentTime: 10.50
            )
        )
        #expect(
            EditorMultiFingerUndoRedoGesturePolicy.shouldHandleTap(
                forTapTouchCount: 3,
                currentTime: 10.50
            )
        )
    }

    @Test func trackpadTwoFingerClassificationSuppressesTheFirstTapUndo() {
        EditorMultiFingerUndoRedoGestureSuppression.resetForTesting()
        defer { EditorMultiFingerUndoRedoGestureSuppression.resetForTesting() }

        EditorMultiFingerUndoRedoGestureSuppression.suppressUndoForTrackpadMultiTouchSession(
            currentTime: 20,
            duration: 0.45
        )

        #expect(!EditorMultiFingerUndoRedoGesturePolicy.shouldHandleTap(
            forTapTouchCount: 2,
            currentTime: 20.1
        ))
        #expect(EditorMultiFingerUndoRedoGesturePolicy.shouldHandleTap(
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
