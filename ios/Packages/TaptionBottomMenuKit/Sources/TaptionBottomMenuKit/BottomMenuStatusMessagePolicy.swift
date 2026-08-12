import Foundation

public enum BottomMenuStatusSeverity: String, Equatable, Sendable {
    case progress
    case info
    case failure
}

/// Copy-neutral classification and coalescing for bottom-menu status messages.
public enum BottomMenuStatusMessagePolicy {
    public static let visibleDuration: TimeInterval = 8
    public static let failureVisibleDuration: TimeInterval = 16
    public static let rapidDuplicateInterval: TimeInterval = 0.75

    private static let failureMarkers = [
        "failed", "failure", "error", "unavailable", "denied",
        "cannot", "can't", "couldn't", "not supported", "unsupported",
        "no audio", "missing"
    ]

    public static func shouldEnqueue(
        _ statusMessage: String,
        suppressedMessages: Set<String> = []
    ) -> Bool {
        let trimmed = statusMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && !suppressedMessages.contains(trimmed)
    }

    public static func severity(
        for statusMessage: String
    ) -> BottomMenuStatusSeverity {
        let lowered = statusMessage.lowercased()
        if failureMarkers.contains(where: { lowered.contains($0) }) {
            return .failure
        }
        return statusMessage.contains("%") ? .progress : .info
    }

    public static func visibleDuration(
        for severity: BottomMenuStatusSeverity
    ) -> TimeInterval {
        severity == .failure ? failureVisibleDuration : visibleDuration
    }

    public static func coalescingKey(
        for statusMessage: String,
        replacements: [String: String] = [:]
    ) -> String? {
        guard severity(for: statusMessage) == .progress else { return nil }
        guard replacements.isEmpty else { return statusMessage }
        var key = ""
        var previousWasNumber = false
        for character in statusMessage {
            if character.isNumber {
                if !previousWasNumber { key.append("#") }
                previousWasNumber = true
            } else {
                key.append(character)
                previousWasNumber = false
            }
        }
        return key
    }
}

/// iPhone status-toast timing layered on the shared message classifier.
public enum PhoneStatusToastPolicy {
    public static let progressVisibleDuration: TimeInterval = 1.6
    public static let infoVisibleDuration: TimeInterval = 2.6
    public static let failureVisibleDuration: TimeInterval = 6

    public static func shouldPresent(
        _ message: String,
        suppressedMessages: Set<String> = []
    ) -> Bool {
        BottomMenuStatusMessagePolicy.shouldEnqueue(
            message,
            suppressedMessages: suppressedMessages
        )
    }

    public static func visibleDuration(for message: String) -> TimeInterval {
        switch BottomMenuStatusMessagePolicy.severity(for: message) {
        case .progress:
            progressVisibleDuration
        case .info:
            infoVisibleDuration
        case .failure:
            failureVisibleDuration
        }
    }
}
