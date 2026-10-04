import Foundation
import TaptionCoreEngine

/// Maps app queue values into the engine's pure summary; no persistence changes.
nonisolated enum BatchCaptionQueueProgressEngineAdapter {
    nonisolated struct Summary {
        fileprivate var engine = PackagedBatchCaptionQueueProgressSummary()
        var successfulCount: Int { engine.successfulCount }
        var failedCount: Int { engine.failedCount }
        var remainingCount: Int { engine.remainingCount }
        var totalCount: Int { engine.totalCount }

        static func normalizedFraction(_ value: Double) -> Double {
            PackagedBatchCaptionQueueProgressSummary.normalizedFraction(value)
        }
        func overallProgress(activeFraction: Double) -> Double {
            engine.overallProgress(activeFraction: activeFraction)
        }
        func estimatedRemainingSeconds(activeFraction: Double) -> Double? {
            engine.estimatedRemainingSeconds(activeFraction: activeFraction)
        }
    }

    static func summarize(_ job: BatchCaptionQueueJob, activeItemID: UUID?) -> Summary {
        var summary = Summary()
        for item in job.items { include(item, archived: false, activeItemID: activeItemID, in: &summary) }
        for item in job.archivedItems ?? [] { include(item, archived: true, activeItemID: nil, in: &summary) }
        return summary
    }

    private static func include(
        _ item: BatchCaptionQueueItem,
        archived: Bool,
        activeItemID: UUID?,
        in summary: inout Summary
    ) {
        let outcome: PackagedBatchCaptionQueueProgressSummary.Outcome = item.phase.isSuccessful ? .succeeded : item.phase == .failed ? .failed : .pending
        summary.engine.include(outcome: outcome, archived: archived, duration: item.media.duration,
                        processingSeconds: item.processingSeconds, isActive: item.id == activeItemID)
    }
}
