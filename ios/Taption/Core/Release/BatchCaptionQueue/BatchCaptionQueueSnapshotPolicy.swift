import Foundation
import TaptionCoreEngine

/// Shared persistence invariants and cold-process recovery, without file I/O.
nonisolated enum BatchCaptionQueueSnapshotPolicy {
    static func isValid(_ job: BatchCaptionQueueJob, expectedID: UUID? = nil) -> Bool {
        job.schema == BatchCaptionQueueJob.schemaVersion
            && (expectedID == nil || job.id == expectedID)
            && Set(job.allItems.map(\.id)).count == job.allItems.count
            && (job.archivedItems ?? []).allSatisfy { $0.phase.isSuccessful }
    }

    static func validate(_ job: BatchCaptionQueueJob, expectedID: UUID? = nil) throws {
        guard isValid(job, expectedID: expectedID) else {
            throw BatchCaptionQueueError.invalidSnapshot
        }
    }

    static func recovered(_ job: BatchCaptionQueueJob, panelDismissed: Bool = false) -> BatchCaptionQueueJob {
        var result = job
        result.phase = TaptionCaptionQueuePolicy.recovered(result.phase, panelDismissed: panelDismissed)
        // Foreground auto-resume belongs only to the same live process.
        result.resumeOnForeground = false
        for index in result.items.indices where result.items[index].phase.isInFlight {
            result.items[index].phase = TaptionCaptionQueuePolicy.recovered(result.items[index].phase)
        }
        return result
    }
}
