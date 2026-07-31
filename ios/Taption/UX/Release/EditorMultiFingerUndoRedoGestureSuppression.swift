import Foundation
import QuartzCore

enum EditorMultiFingerUndoRedoGestureSuppression {
    static let pinchUndoSuppressionDuration: TimeInterval = 0.45

    private static var pinchUndoSuppressedUntil: CFTimeInterval = 0

    static func suppressUndoForCurrentPinchSession(
        currentTime: CFTimeInterval = CACurrentMediaTime(),
        duration: TimeInterval = pinchUndoSuppressionDuration
    ) {
        suppressMultiFingerHistoryTap(currentTime: currentTime, duration: duration)
    }

    /// The touch widget owns its two-finger sequence from first contact: slice,
    /// pinch, or the owner's double-tap timing shortcut. Suppress the window-
    /// level history recognizer while that sequence is being classified so
    /// the first tap of a double tap cannot undo the document.
    static func suppressUndoForTrackpadMultiTouchSession(
        currentTime: CFTimeInterval = CACurrentMediaTime(),
        duration: TimeInterval = pinchUndoSuppressionDuration
    ) {
        suppressMultiFingerHistoryTap(currentTime: currentTime, duration: duration)
    }

    private static func suppressMultiFingerHistoryTap(
        currentTime: CFTimeInterval,
        duration: TimeInterval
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
