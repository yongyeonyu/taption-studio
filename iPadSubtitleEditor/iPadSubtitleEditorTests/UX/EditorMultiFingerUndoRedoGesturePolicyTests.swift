import Testing
@testable import iPadSubtitleEditor

struct EditorMultiFingerUndoRedoGesturePolicyTests {
    @Test func twoFingerTapMapsToUndoAndThreeFingerTapMapsToRedo() {
        #expect(EditorMultiFingerUndoRedoGesturePolicy.action(forTapTouchCount: 2) == .undo)
        #expect(EditorMultiFingerUndoRedoGesturePolicy.action(forTapTouchCount: 3) == .redo)
    }

    @Test func otherTouchCountsDoNotTriggerEditHistory() {
        #expect(EditorMultiFingerUndoRedoGesturePolicy.action(forTapTouchCount: 1) == nil)
        #expect(EditorMultiFingerUndoRedoGesturePolicy.action(forTapTouchCount: 4) == nil)
    }

    @Test func pinchSuppressionBlocksOnlyTwoFingerUndoDuringTheGuardWindow() {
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
            EditorMultiFingerUndoRedoGesturePolicy.shouldHandleTap(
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
    }
}
