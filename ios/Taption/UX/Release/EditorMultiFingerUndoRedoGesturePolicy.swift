import Foundation
import QuartzCore

nonisolated enum EditorMultiFingerUndoRedoGestureAction: Equatable, Sendable {
    case undo
    case redo
}

enum EditorMultiFingerUndoRedoGesturePolicy {
    nonisolated static func action(forTapTouchCount touchCount: Int) -> EditorMultiFingerUndoRedoGestureAction? {
        switch touchCount {
        case 2:
            return .undo
        case 3:
            return .redo
        default:
            return nil
        }
    }

    static func shouldHandleTap(
        forTapTouchCount touchCount: Int,
        currentTime: CFTimeInterval = CACurrentMediaTime()
    ) -> Bool {
        guard action(forTapTouchCount: touchCount) != nil else {
            return false
        }
        return !EditorMultiFingerUndoRedoGestureSuppression.shouldSuppressTap(
            touchCount: touchCount,
            currentTime: currentTime
        )
    }
}
