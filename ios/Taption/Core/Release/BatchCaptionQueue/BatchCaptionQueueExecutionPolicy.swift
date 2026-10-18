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

/// What the foreground editor currently presents on behalf of the queue.
/// `.processingPreview` is the worker's live document; `.item` is a user-opened
/// queue card (completed edit copy or raw ready source); `.none` is an
/// unrelated or empty editor that the queue must not lock.
nonisolated enum BatchCaptionQueueForegroundPresentation: Equatable, Sendable {
    case none
    case item(UUID)
    case processingPreview(UUID)
}

/// One owner for the editor lock decision (QUE018). A completely generated
/// item is fully editable while the queue runs; the item being generated and
/// the worker's live preview are completely locked; a not-yet-started item is
/// editable only with a valid native project.
nonisolated enum BatchCaptionQueueEditLockPolicy {
    static func isEditable(_ item: BatchCaptionQueueItem, isActiveItem: Bool) -> Bool {
        if isActiveItem && item.phase.isInFlight { return false }
        if item.phase.isSuccessful { return true }
        return item.hasProjectSnapshot || item.hasIndividualProject
    }

    /// `isOutputProcessing` keeps the existing explicit-output contract: while a
    /// queue video/SRT output run reads its input snapshots, the editor waits.
    static func isLocked(presentation: BatchCaptionQueueForegroundPresentation,
                         items: [BatchCaptionQueueItem], activeItemID: UUID?,
                         isPanelDismissed: Bool, isForegroundOpening: Bool,
                         isOutputProcessing: Bool = false) -> Bool {
        guard !isPanelDismissed else { return false }
        if isForegroundOpening || isOutputProcessing { return true }
        switch presentation {
        case .none: return false
        case .processingPreview: return true
        case .item(let id):
            guard let item = items.first(where: { $0.id == id }) else { return false }
            return !isEditable(item, isActiveItem: id == activeItemID)
        }
    }
}

nonisolated enum BatchCaptionQueueSystemPauseReason: String, Sendable {
    case memoryPressure, thermalCritical, backgroundContinuationExpired, backgroundWithoutGPU, stageBlocked
}

/// System pauses protect the device; the queue must come back on its own once
/// the pressure that caused them has cleared (bounded, cooled-down attempts).
nonisolated enum BatchCaptionQueueSystemPausePolicy {
    static let automaticResumeLimit = 3
    static let resumeCooldownSeconds: Double = 8
    static let resumeCheckLimit = 12

    struct Conditions: Equatable, Sendable {
        var cacheSheddingLevel: Int = 0
        var memoryPressureStage: String = "normal"
        var thermalStateRawValue: Int = 0
        var isBackgrounded = false
    }

    static func permitsAutomaticResume(_ reason: BatchCaptionQueueSystemPauseReason, attempts: Int) -> Bool {
        guard attempts < automaticResumeLimit else { return false }
        switch reason {
        case .memoryPressure, .thermalCritical: return true
        case .backgroundContinuationExpired, .backgroundWithoutGPU, .stageBlocked: return false
        }
    }

    static func canResume(_ reason: BatchCaptionQueueSystemPauseReason, conditions: Conditions) -> Bool {
        guard !conditions.isBackgrounded else { return false }
        switch reason {
        case .memoryPressure:
            return conditions.cacheSheddingLevel == 0 && conditions.memoryPressureStage == "normal"
        case .thermalCritical:
            return conditions.thermalStateRawValue < ProcessInfo.ThermalState.critical.rawValue
        case .backgroundContinuationExpired, .backgroundWithoutGPU, .stageBlocked:
            return false
        }
    }
}
