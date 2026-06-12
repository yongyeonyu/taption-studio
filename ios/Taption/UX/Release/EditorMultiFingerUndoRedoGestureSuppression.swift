import Foundation
import QuartzCore

enum EditorMultiFingerUndoRedoGestureSuppression {
    static let pinchUndoSuppressionDuration: TimeInterval = 0.45

    private static var pinchUndoSuppressedUntil: CFTimeInterval = 0

    static func suppressUndoForCurrentPinchSession(
        currentTime: CFTimeInterval = CACurrentMediaTime(),
        duration: TimeInterval = pinchUndoSuppressionDuration
    ) {
        pinchUndoSuppressedUntil = max(
            pinchUndoSuppressedUntil,
            currentTime + max(0, duration)
        )
    }

    static func shouldSuppressTap(
        touchCount: Int,
        currentTime: CFTimeInterval = CACurrentMediaTime()
    ) -> Bool {
        guard touchCount == 2 || touchCount == 3 else { return false }
        return currentTime < pinchUndoSuppressedUntil
    }

    static func resetForTesting() {
        pinchUndoSuppressedUntil = 0
    }
}
