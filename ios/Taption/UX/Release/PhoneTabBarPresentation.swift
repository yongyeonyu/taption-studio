import Foundation

/// Phase 1 toasts: on iPhone the persistent footer status log is replaced by
/// transient toasts on the EXISTING center-toast lane
/// (`EditorCanvasView.presentCenterToast`) — no second toast system. The lane
/// keeps its 1-second dwell for mode-toggle cues; status traffic borrows the
/// footer log's severity classification so failures linger and progress ticks
/// stay brief.
nonisolated enum PhoneStatusToastPresentation {
    static let progressVisibleDuration: TimeInterval = 1.6
    static let infoVisibleDuration: TimeInterval = 2.6
    static let failureVisibleDuration: TimeInterval = 6

    /// Same admission rule as the iPad footer log: idle/sample text and blank
    /// messages never earn a toast.
    static func shouldPresent(_ message: String) -> Bool {
        BottomMenuStatusPresentation.shouldEnqueue(message)
    }

    static func visibleDuration(for message: String) -> TimeInterval {
        switch BottomMenuStatusPresentation.severity(for: message) {
        case .progress:
            return progressVisibleDuration
        case .info:
            return infoVisibleDuration
        case .failure:
            return failureVisibleDuration
        }
    }
}
