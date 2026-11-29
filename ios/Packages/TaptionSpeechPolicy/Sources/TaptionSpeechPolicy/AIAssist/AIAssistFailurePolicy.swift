import Foundation

// AIASST1128: what to do after a relay call fails. Deterministic so the
// behaviour is testable. Principles: a retry must be cheap and likely to
// help; a refusal for quota or budget is never retried; malformed model
// output is not retried (the same prompt tends to cost the same and fail the
// same); every terminal failure falls back to the on-device route and leaves
// the subtitle track untouched.

public enum AIAssistFailure: Equatable, Sendable {
    case http(status: Int, code: String?, retryAfter: TimeInterval?)
    case timeout
    case offline
    case cancelled
    case invalidResponse
}

public enum AIAssistRecovery: Equatable, Sendable {
    case retry(after: TimeInterval)
    /// Refresh the App Attest device token, then send once more.
    case reattestThenRetry
    case fallBackToOnDevice(reason: String, coolDown: TimeInterval?)
    case stop(reason: String)
}

public enum AIAssistFailurePolicy {
    public static let maxRetries = 2

    /// `attempt` is the number of retries already made for this call.
    public static func recovery(for failure: AIAssistFailure, attempt: Int) -> AIAssistRecovery {
        let canRetry = attempt < maxRetries
        switch failure {
        case .cancelled:
            return .stop(reason: "cancelled")
        case .offline:
            return .fallBackToOnDevice(reason: "offline", coolDown: nil)
        case .invalidResponse:
            return .fallBackToOnDevice(reason: "invalid_response", coolDown: nil)
        case .timeout:
            return attempt == 0 ? .retry(after: 2) : .fallBackToOnDevice(reason: "timeout", coolDown: nil)
        case let .http(status, code, retryAfter):
            switch status {
            case 401, 403:
                if code == "trial_expired" || code == "not_entitled" {
                    return .fallBackToOnDevice(reason: code ?? "forbidden", coolDown: nil)
                }
                return attempt == 0 ? .reattestThenRetry : .stop(reason: "attestation_rejected")
            case 413:
                return .stop(reason: "input_too_large")
            case 429:
                if code == "quota_exceeded" {
                    return .fallBackToOnDevice(reason: "quota_exceeded", coolDown: secondsUntilNextDay(retryAfter))
                }
                let wait = max(1, retryAfter ?? 5)
                // Waiting longer than a short pause is a cooldown, not a retry.
                return canRetry && wait <= 10
                    ? .retry(after: wait)
                    : .fallBackToOnDevice(reason: "rate_limited", coolDown: wait)
            case 503 where code == "budget_paused":
                return .fallBackToOnDevice(reason: "budget_paused", coolDown: max(retryAfter ?? 3_600, 60))
            case 500...599:
                return canRetry
                    ? .retry(after: pow(2, Double(attempt)))
                    : .fallBackToOnDevice(reason: "server_error", coolDown: 60)
            default:
                return .stop(reason: "client_error_\(status)")
            }
        }
    }

    private static func secondsUntilNextDay(_ retryAfter: TimeInterval?) -> TimeInterval {
        max(retryAfter ?? 3_600, 60)
    }
}
