/// A single-pass, presentation-only summary. Does not own a queue or media time.
public struct PackagedBatchCaptionQueueProgressSummary: Equatable, Sendable {
    public enum Outcome: Sendable { case pending, succeeded, failed }

    public private(set) var totalCount = 0
    public private(set) var successfulCount = 0
    public private(set) var failedCount = 0
    public private(set) var remainingCount = 0
    public private(set) var terminalCount = 0
    private var sampleDuration = 0.0
    private var sampleSeconds = 0.0
    private var pendingDuration = 0.0
    private var hasUnknownPendingDuration = false
    private var hasActivePendingItem = false
    private var activeDuration = 0.0

    public init() {}

    public mutating func include(
        outcome: Outcome,
        archived: Bool = false,
        duration: Double,
        processingSeconds: Double,
        isActive: Bool = false
    ) {
        totalCount += 1
        switch outcome {
        case .succeeded:
            successfulCount += 1
            terminalCount += 1
            if duration.isFinite, duration > 0,
               processingSeconds.isFinite, processingSeconds > 0 {
                sampleDuration += duration
                sampleSeconds += processingSeconds
            }
        case .failed:
            terminalCount += 1
            if !archived { failedCount += 1 }
        case .pending:
            guard !archived else { return }
            remainingCount += 1
            if duration.isFinite, duration > 0 {
                pendingDuration += duration
                if isActive { activeDuration = duration }
            } else {
                hasUnknownPendingDuration = true
            }
            if isActive { hasActivePendingItem = true }
        }
    }

    public static func normalizedFraction(_ fraction: Double) -> Double {
        fraction.isNaN ? 0 : min(1, max(0, fraction))
    }

    public func overallProgress(activeFraction: Double) -> Double {
        let partial = hasActivePendingItem ? Self.normalizedFraction(activeFraction) : 0
        return min(1, (Double(terminalCount) + partial) / Double(max(1, totalCount)))
    }

    public func estimatedRemainingSeconds(activeFraction: Double) -> Double? {
        guard !hasUnknownPendingDuration, pendingDuration.isFinite,
              sampleDuration.isFinite, sampleDuration > 0,
              sampleSeconds.isFinite, sampleSeconds > 0 else { return nil }
        let remainingDuration = max(0, pendingDuration - activeDuration * Self.normalizedFraction(activeFraction))
        let estimate = remainingDuration * (sampleSeconds / sampleDuration)
        return estimate.isFinite ? estimate : nil
    }
}
