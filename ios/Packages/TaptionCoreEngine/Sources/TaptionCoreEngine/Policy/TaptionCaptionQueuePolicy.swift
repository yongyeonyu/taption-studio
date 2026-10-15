import Foundation

public nonisolated enum TaptionCaptionQueuePhase: String, Codable, Sendable {
    case draft, running, paused, stopped, completed
}

public nonisolated enum TaptionCaptionQueueItemPhase: String, Codable, Sendable {
    case ready, preparing, analyzing, snapshotting, exporting, saving, completed, failed, paused, noSpeech
    public var isSuccessful: Bool { self == .completed || self == .noSpeech }
    public var isInFlight: Bool {
        switch self {
        case .preparing, .analyzing, .snapshotting, .exporting, .saving: true
        default: false
        }
    }
}

public nonisolated enum TaptionCaptionQueuePolicy {
    public static let automaticRetryLimit = 1

    public static func recovered(_ phase: TaptionCaptionQueuePhase, panelDismissed: Bool) -> TaptionCaptionQueuePhase {
        panelDismissed ? .stopped : (phase == .running ? .paused : phase)
    }

    public static func recovered(_ phase: TaptionCaptionQueueItemPhase) -> TaptionCaptionQueueItemPhase {
        phase.isInFlight ? .paused : phase
    }

    public static func isSelected(_ phase: TaptionCaptionQueueItemPhase, retryFailed: Bool, requested: Bool) -> Bool {
        !phase.isSuccessful && (retryFailed ? phase == .failed : phase != .failed) && requested
    }

    public static func permitsAutomaticRetry(spent: Int?) -> Bool {
        max(0, spent ?? 0) < automaticRetryLimit
    }

    public static func elapsed(since start: Double?, at uptime: Double) -> Double {
        guard let start, start.isFinite, uptime.isFinite else { return 0 }
        let result = uptime - start
        return result.isFinite ? max(0, result) : 0
    }
}
