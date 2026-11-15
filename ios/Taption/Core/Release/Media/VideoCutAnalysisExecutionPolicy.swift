import Foundation
import os
import TaptionCutAnalysisKit

/// A cut request can outlive the thermal state in which it started. Resolve
/// each bounded unit from the effective (including recovery hysteresis) budget.
/// Heat follows the THM018 ladder in `ThermalWorkloadPolicy`: `.fair` and
/// `.serious` keep the user-initiated lane; only `.critical` drops to background.
nonisolated enum VideoCutAnalysisExecutionPolicy {
    // A cooled device can otherwise remain inside one background 4,096-frame
    // prepare for minutes. Keep pressured units smaller so the next worker
    // observes the governor's recovery; its priority/hysteresis remain intact.
    static func contentFrames(configuredFrames: Int, priority: TaskPriority) -> Int {
        priority.rawValue < TaskPriority.userInitiated.rawValue
            ? min(configuredFrames, 2_048) : configuredFrames
    }

    static func priority(
        budget: AdaptiveResourceBudget,
        signals: AdaptiveResourceSignals
    ) -> TaskPriority {
        if budget.analysisTaskPriority == .background
            || signals.lowPowerModeEnabled
            || ThermalWorkloadPolicy.degradation(for: .cutAnalysis, thermalState: signals.thermalState)
                .collapsesToSingleBackgroundWorker
            || signals.memoryPressureStage == "critical"
            || (!signals.isAppActive && !signals.isContinuedProcessingActive) {
            return .background
        }
        // A user-started analysis may use the foreground lane only while the
        // governor leaves headroom. Memory warnings and gestures retain its
        // normal non-real-time priority; heat below `.critical` does not.
        if ThermalWorkloadPolicy.admitsNewOptionalWork(signals.thermalState),
           signals.memoryPressureStage == "normal",
           !signals.isInteractionCritical,
           budget.analysisWorkerCount > 1 {
            return .userInitiated
        }
        return budget.analysisTaskPriority
    }

    /// Longest wait for the governor's interaction exit hold
    /// (`AdaptiveInteractionCriticalHoldPolicy.exitHoldSeconds`) plus margin.
    static let interactionExitHoldWaitLimitSeconds: TimeInterval = 1.5

    /// A unit's priority is sampled once and then holds for thousands of
    /// frames. Publishing a finished unit's cuts scrolls the subtitle editor,
    /// which the governor reports as an interaction for its exit hold; sampling
    /// inside that tail ran the whole next unit at `.utility` (CUTGAP1112).
    /// Wait the tail out, bounded. A live source (touch, playback) is not
    /// waited for and keeps its normal demotion.
    static func waitForInteractionExitHold(
        limitSeconds: TimeInterval = interactionExitHoldWaitLimitSeconds,
        isExitHoldOnly: @Sendable () -> Bool = {
            AdaptiveResourceGovernor.shared.isInteractionCriticalByExitHoldOnly
        }
    ) async throws {
        let started = ProcessInfo.processInfo.systemUptime
        while isExitHoldOnly(),
              ProcessInfo.processInfo.systemUptime - started < limitSeconds {
            try await Task.sleep(
                nanoseconds: BackgroundAnalysisCheckpointPolicy.pollNanoseconds
            )
        }
    }

    /// Bounded units run side by side only on the foreground lane, which the
    /// governor grants while heat, memory and interaction leave headroom. Any
    /// pressure returns the run to one unit at a time. CUTGAP1112 on iPad Pro:
    /// four units finished the same windows 2.48x sooner with identical cuts
    /// and 190 MB more peak memory.
    static let maximumConcurrentUnits = 4

    /// Every running unit holds its own feature cache. On the 30-minute 4K
    /// source the simulator sampled 243 MB with one unit and 1,581 MB with
    /// four, so smaller devices take fewer units before the system can warn:
    /// 8 GB class and up four, 6 GB class two, below that one.
    static func concurrentUnits(
        priority: TaskPriority,
        physicalMemoryBytes: UInt64 = ProcessInfo.processInfo.physicalMemory
    ) -> Int {
        guard priority.rawValue >= TaskPriority.userInitiated.rawValue else { return 1 }
        if physicalMemoryBytes >= 7_000_000_000 { return maximumConcurrentUnits }
        return physicalMemoryBytes >= 5_000_000_000 ? 2 : 1
    }

    static var currentConcurrentUnits: Int { concurrentUnits(priority: currentPriority) }

    static var currentPriority: TaskPriority {
        let governor = AdaptiveResourceGovernor.shared
        return priority(
            budget: governor.currentBudget,
            signals: governor.currentEffectiveSignals
        )
    }
}

/// Returning through a continuation avoids donating the coordinator's old
/// priority to every new worker. Cancellation still owns and joins the worker;
/// it cannot publish a successful result after its parent has been cancelled.
nonisolated enum VideoCutAnalysisWorkExecutor {
    static func run<Value: Sendable>(
        priority: TaskPriority,
        cancellationToken: CutAnalysisCancellationToken,
        operation: @escaping @Sendable () async throws -> Value
    ) async throws -> Value {
        try Task.checkCancellation()
        guard !cancellationToken.isCancelled else { throw CutAnalysisError.cancelled }
        let state = WorkerState()
        let value: Value = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let worker = Task.detached(priority: priority) {
                    do {
                        try Task.checkCancellation()
                        guard !cancellationToken.isCancelled else {
                            throw CutAnalysisError.cancelled
                        }
                        let result = try await operation()
                        try Task.checkCancellation()
                        guard !cancellationToken.isCancelled else {
                            throw CutAnalysisError.cancelled
                        }
                        continuation.resume(returning: result)
                    } catch {
                        continuation.resume(throwing: error)
                    }
                }
                state.install(worker)
            }
        } onCancel: {
            cancellationToken.cancel()
            state.cancel()
        }
        try Task.checkCancellation()
        guard !cancellationToken.isCancelled else { throw CutAnalysisError.cancelled }
        return value
    }

    private final class WorkerState: Sendable {
        private struct Storage {
            var task: Task<Void, Never>?
            var cancelled = false
        }
        private let storage = OSAllocatedUnfairLock(initialState: Storage())

        func install(_ task: Task<Void, Never>) {
            let cancelled = storage.withLock {
                $0.task = task
                return $0.cancelled
            }
            if cancelled { task.cancel() }
        }

        func cancel() {
            let task = storage.withLock {
                $0.cancelled = true
                return $0.task
            }
            task?.cancel()
        }
    }
}
