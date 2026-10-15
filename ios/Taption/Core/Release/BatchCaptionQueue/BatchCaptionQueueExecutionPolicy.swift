import Foundation
import TaptionCoreEngine

/// Queue-owned selection, retry authority and durable execution snapshots.
/// Workers retain analysis results; they cannot reset retry or edit metadata.
nonisolated enum BatchCaptionQueueExecutionPolicy {
    static let automaticRetryLimit = TaptionCaptionQueuePolicy.automaticRetryLimit

    static func selectedIDs(in job: BatchCaptionQueueJob, retryFailed: Bool,
                            requested: Set<UUID>?) -> Set<UUID> {
        Set(job.items.filter {
            TaptionCaptionQueuePolicy.isSelected($0.phase, retryFailed: retryFailed,
                                                requested: requested?.contains($0.id) ?? true)
        }.map(\.id))
    }

    static func permitsAutomaticRetry(for item: BatchCaptionQueueItem) -> Bool {
        TaptionCaptionQueuePolicy.permitsAutomaticRetry(spent: item.automaticRetryCount)
    }

    static func merging(_ checkpoint: BatchCaptionQueueItem,
                        with current: BatchCaptionQueueItem) -> BatchCaptionQueueItem {
        guard checkpoint.id == current.id else { return checkpoint }
        var result = checkpoint
        result.automaticRetryCount = current.automaticRetryCount
        result.automaticRetryFailure = current.automaticRetryFailure
        guard checkpoint.analysisGeneration == current.analysisGeneration,
              current.hasIndividualProject else { return result }
        result.hasUserEdits = current.hasUserEdits
        result.lastUserEditAt = current.lastUserEditAt
        result.editGeneration = max(checkpoint.editGeneration ?? 0, current.editGeneration ?? 0)
        return result
    }

    static func elapsed(since start: Double?, at uptime: Double) -> Double {
        TaptionCaptionQueuePolicy.elapsed(since: start, at: uptime)
    }

    /// Copy elapsed time into persistence without rebasing the live clocks.
    /// A process termination can then recover work completed since run start.
    static func persistenceSnapshot(_ job: BatchCaptionQueueJob, runStartedAt: Double?,
                                    itemStartedAt: Double?, activeItemID: UUID?,
                                    at uptime: Double) -> BatchCaptionQueueJob {
        var snapshot = job
        snapshot.elapsedSeconds += elapsed(since: runStartedAt, at: uptime)
        if let index = snapshot.items.firstIndex(where: { $0.id == activeItemID }),
           snapshot.items[index].phase.isInFlight || snapshot.items[index].phase == .paused {
            snapshot.items[index].processingSeconds += elapsed(since: itemStartedAt, at: uptime)
        }
        return snapshot
    }
}
