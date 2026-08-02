import Foundation
import os
import QuartzCore

nonisolated struct RealtimeInteractionBudgetSnapshot: Equatable, Sendable {
    let sampleCount: Int
    let p95Milliseconds: Double
    let maximumMilliseconds: Double
    let overBudgetCount: Int
    let stallCount: Int
}

/// Fixed-capacity, allocation-free recording on the input path. Sorting is
/// deferred until a test or diagnostics owner explicitly asks for a snapshot.
nonisolated struct RealtimeInteractionBudgetSampleRing: Sendable {
    private var samples: [Double]
    private var writeIndex = 0
    private(set) var sampleCount = 0
    private let budgetMilliseconds: Double
    private let stallMilliseconds: Double

    init(
        capacity: Int = 4_096,
        budgetMilliseconds: Double = InteractionFrameBudgetPolicy.budgetMilliseconds(),
        stallMilliseconds: Double = InteractionFrameBudgetPolicy.stallMilliseconds
    ) {
        samples = Array(repeating: 0, count: max(1, capacity))
        self.budgetMilliseconds = budgetMilliseconds
        self.stallMilliseconds = stallMilliseconds
    }

    mutating func record(_ milliseconds: Double) {
        guard milliseconds.isFinite, milliseconds >= 0 else { return }
        samples[writeIndex] = milliseconds
        writeIndex = (writeIndex + 1) % samples.count
        sampleCount = min(samples.count, sampleCount + 1)
    }

    func snapshot() -> RealtimeInteractionBudgetSnapshot {
        let activeSamples = samples.prefix(sampleCount)
        let sorted = activeSamples.sorted()
        let p95Index = sorted.isEmpty
            ? 0
            : min(sorted.count - 1, max(0, Int(ceil(Double(sorted.count) * 0.95)) - 1))
        return RealtimeInteractionBudgetSnapshot(
            sampleCount: sampleCount,
            p95Milliseconds: sorted.isEmpty ? 0 : sorted[p95Index],
            maximumMilliseconds: sorted.last ?? 0,
            overBudgetCount: activeSamples.reduce(into: 0) { count, sample in
                if sample > budgetMilliseconds { count += 1 }
            },
            stallCount: activeSamples.reduce(into: 0) { count, sample in
                if sample > stallMilliseconds { count += 1 }
            }
        )
    }
}

/// Stable identity for one app input. The sequence is monotonic within its
/// interaction kind, so diagnostics can compare two taps without sharing an ID
/// namespace with playback or keyboard work.
nonisolated struct RealtimeInteractionTransactionID: Equatable, Hashable, Sendable {
    let kind: RealtimeInteractionKind
    let sequence: UInt64
}

/// Sources that can attest a target surface was actually observed. A bare
/// CADisplayLink callback is intentionally absent: cadence without a matching
/// surface generation is not presentation evidence.
nonisolated enum RealtimeDisplayObservationSource: Equatable, Sendable {
    case metalPresentedTime
    case calayerPresentationGeneration
    case physicalCapture
}

/// Opaque value carried from the input callback through the exact visible
/// surface it changed. It contains only scalar identity/timing and the signpost
/// state; no logging payload is built on the input path.
nonisolated struct RealtimeInteractionTransactionToken {
    let id: RealtimeInteractionTransactionID
    fileprivate let storageSequence: UInt64
    fileprivate let inputStartedUptime: TimeInterval
    fileprivate let signpost: PerfSignpost.RealtimeInteractionInterval
}

nonisolated struct RealtimeInteractionTransactionSnapshot: Equatable, Sendable {
    let kind: RealtimeInteractionKind
    let inputCount: Int
    let synchronousStateCommittedCount: Int
    let retainedSurfaceAppliedCount: Int
    let displayObservedCount: Int
    let generationMatchedCount: Int
    let generationMismatchCount: Int
    let synchronousWork: RealtimeInteractionBudgetSnapshot
    let visiblePresentation: RealtimeInteractionBudgetSnapshot

    var passesBudgetContract: Bool {
        RealtimeInteractionTransactionAcceptancePolicy.passes(
            inputCount: inputCount,
            synchronousStateCommittedCount: synchronousStateCommittedCount,
            retainedSurfaceAppliedCount: retainedSurfaceAppliedCount,
            displayObservedCount: displayObservedCount,
            generationMismatchCount: generationMismatchCount,
            synchronousWork: synchronousWork,
            visiblePresentation: visiblePresentation
        )
    }
}

nonisolated enum RealtimeInteractionTransactionAcceptancePolicy {
    static func passes(
        inputCount: Int,
        synchronousStateCommittedCount: Int,
        retainedSurfaceAppliedCount: Int,
        displayObservedCount: Int,
        generationMismatchCount: Int,
        synchronousWork: RealtimeInteractionBudgetSnapshot,
        visiblePresentation: RealtimeInteractionBudgetSnapshot
    ) -> Bool {
        inputCount > 0
            && synchronousStateCommittedCount == inputCount
            && retainedSurfaceAppliedCount == inputCount
            && displayObservedCount == inputCount
            && generationMismatchCount == 0
            && synchronousWork.sampleCount == inputCount
            && synchronousWork.p95Milliseconds
                <= InteractionFrameBudgetPolicy.budgetMilliseconds()
            && synchronousWork.maximumMilliseconds
                <= InteractionFrameBudgetPolicy.stallMilliseconds
            && visiblePresentation.sampleCount == inputCount
            && visiblePresentation.p95Milliseconds
                <= InteractionFrameBudgetPolicy.visiblePresentationMilliseconds
            && visiblePresentation.maximumMilliseconds
                <= InteractionFrameBudgetPolicy.stallMilliseconds
            && synchronousWork.stallCount == 0
            && visiblePresentation.stallCount == 0
    }
}

/// Fixed-storage input-to-display ledger. A token's private storage sequence
/// resolves its slot in O(1); no dictionary, UUID, string or log object is
/// created while an input advances through the four stages.
nonisolated struct RealtimeInteractionTransactionRing: Sendable {
    private struct Record: Sendable {
        let id: RealtimeInteractionTransactionID
        let storageSequence: UInt64
        let inputStartedUptime: TimeInterval
        var synchronousStateCommittedUptime: TimeInterval? = nil
        var synchronousStateGeneration: UInt64? = nil
        var retainedSurfaceAppliedUptime: TimeInterval? = nil
        var retainedSurfaceGeneration: UInt64? = nil
        var displayObservedUptime: TimeInterval? = nil
        var displayGeneration: UInt64? = nil
        var displayObservationSource: RealtimeDisplayObservationSource? = nil
    }

    private var records: [Record?]
    private var nextStorageSequence: UInt64 = 0
    private var nextSequenceByKind = Array(
        repeating: UInt64(0),
        count: RealtimeInteractionKind.allCases.count
    )
    private(set) var recordCount = 0

    init(capacity: Int = 4_096) {
        records = Array(repeating: nil, count: max(1, capacity))
    }

    mutating func begin(
        kind: RealtimeInteractionKind,
        at uptime: TimeInterval,
        signpost: PerfSignpost.RealtimeInteractionInterval
    ) -> RealtimeInteractionTransactionToken {
        let kindIndex = kind.fixedIndex
        nextSequenceByKind[kindIndex] &+= 1
        nextStorageSequence &+= 1
        let id = RealtimeInteractionTransactionID(
            kind: kind,
            sequence: nextSequenceByKind[kindIndex]
        )
        let token = RealtimeInteractionTransactionToken(
            id: id,
            storageSequence: nextStorageSequence,
            inputStartedUptime: uptime,
            signpost: signpost
        )
        records[slot(for: nextStorageSequence)] = Record(
            id: id,
            storageSequence: nextStorageSequence,
            inputStartedUptime: uptime
        )
        recordCount = min(records.count, recordCount + 1)
        return token
    }

    mutating func commitSynchronousState(
        token: RealtimeInteractionTransactionToken,
        generation: UInt64,
        at uptime: TimeInterval
    ) -> Bool {
        mutate(token: token) { record in
            guard uptime.isFinite,
                  uptime >= record.inputStartedUptime,
                  record.synchronousStateCommittedUptime == nil else {
                return false
            }
            record.synchronousStateCommittedUptime = uptime
            record.synchronousStateGeneration = generation
            return true
        }
    }

    mutating func applyRetainedSurface(
        token: RealtimeInteractionTransactionToken,
        generation: UInt64,
        at uptime: TimeInterval
    ) -> Bool {
        mutate(token: token) { record in
            guard let synchronousStateCommittedUptime =
                    record.synchronousStateCommittedUptime,
                  uptime.isFinite,
                  uptime >= synchronousStateCommittedUptime,
                  record.retainedSurfaceAppliedUptime == nil else {
                return false
            }
            record.retainedSurfaceAppliedUptime = uptime
            record.retainedSurfaceGeneration = generation
            return true
        }
    }

    mutating func observeDisplay(
        token: RealtimeInteractionTransactionToken,
        generation: UInt64,
        source: RealtimeDisplayObservationSource,
        at uptime: TimeInterval
    ) -> Bool {
        mutate(token: token) { record in
            guard let retainedSurfaceAppliedUptime =
                    record.retainedSurfaceAppliedUptime,
                  uptime.isFinite,
                  uptime >= retainedSurfaceAppliedUptime,
                  record.displayObservedUptime == nil else {
                return false
            }
            record.displayObservedUptime = uptime
            record.displayGeneration = generation
            record.displayObservationSource = source
            return true
        }
    }

    func snapshot(kind: RealtimeInteractionKind) -> RealtimeInteractionTransactionSnapshot {
        var inputCount = 0
        var synchronousStateCommittedCount = 0
        var retainedSurfaceAppliedCount = 0
        var displayObservedCount = 0
        var generationMatchedCount = 0
        var generationMismatchCount = 0
        var synchronousSamples: [Double] = []
        var visibleSamples: [Double] = []
        synchronousSamples.reserveCapacity(recordCount)
        visibleSamples.reserveCapacity(recordCount)

        for record in records.prefix(recordCount).compactMap({ $0 })
            where record.id.kind == kind {
            inputCount += 1
            if let committed = record.synchronousStateCommittedUptime {
                synchronousStateCommittedCount += 1
                synchronousSamples.append(
                    max(0, committed - record.inputStartedUptime) * 1_000
                )
            }
            if record.retainedSurfaceAppliedUptime != nil {
                retainedSurfaceAppliedCount += 1
            }
            if let displayed = record.displayObservedUptime {
                displayObservedCount += 1
                visibleSamples.append(
                    max(0, displayed - record.inputStartedUptime) * 1_000
                )
            }
            if let synchronousGeneration = record.synchronousStateGeneration,
               let retainedGeneration = record.retainedSurfaceGeneration,
               let displayGeneration = record.displayGeneration {
                if synchronousGeneration == retainedGeneration,
                   retainedGeneration == displayGeneration {
                    generationMatchedCount += 1
                } else {
                    generationMismatchCount += 1
                }
            }
        }

        return RealtimeInteractionTransactionSnapshot(
            kind: kind,
            inputCount: inputCount,
            synchronousStateCommittedCount: synchronousStateCommittedCount,
            retainedSurfaceAppliedCount: retainedSurfaceAppliedCount,
            displayObservedCount: displayObservedCount,
            generationMatchedCount: generationMatchedCount,
            generationMismatchCount: generationMismatchCount,
            synchronousWork: Self.budgetSnapshot(
                samples: synchronousSamples,
                budgetMilliseconds: InteractionFrameBudgetPolicy.budgetMilliseconds()
            ),
            visiblePresentation: Self.budgetSnapshot(
                samples: visibleSamples,
                budgetMilliseconds:
                    InteractionFrameBudgetPolicy.visiblePresentationMilliseconds
            )
        )
    }

    private func slot(for storageSequence: UInt64) -> Int {
        Int((storageSequence &- 1) % UInt64(records.count))
    }

    private mutating func mutate(
        token: RealtimeInteractionTransactionToken,
        _ body: (inout Record) -> Bool
    ) -> Bool {
        let index = slot(for: token.storageSequence)
        guard var record = records[index],
              record.storageSequence == token.storageSequence,
              record.id == token.id else {
            return false
        }
        let result = body(&record)
        records[index] = record
        return result
    }

    private static func budgetSnapshot(
        samples: [Double],
        budgetMilliseconds: Double
    ) -> RealtimeInteractionBudgetSnapshot {
        var ring = RealtimeInteractionBudgetSampleRing(
            capacity: max(1, samples.count),
            budgetMilliseconds: budgetMilliseconds,
            stallMilliseconds: InteractionFrameBudgetPolicy.stallMilliseconds
        )
        for sample in samples { ring.record(sample) }
        return ring.snapshot()
    }
}

/// App-wide main-run-loop workload fallback. It catches an over-budget main
/// pass even when a feature owner has not mounted a typed transaction, but it
/// does not infer which input caused that pass. `beginInput` and its generation
/// stages below provide the input-correlated contract. Both paths perform clock,
/// scalar/fixed-ring and signpost work only; log payloads drain after the pass.
@MainActor
final class AppWideRealtimeBudgetMonitor {
    static let shared = AppWideRealtimeBudgetMonitor()

    private static let signposter = OSSignposter(
        subsystem: PerfSignpost.subsystem,
        category: "app_wide_realtime_budget"
    )

    private var observer: CFRunLoopObserver?
    private var passStartedUptime: CFTimeInterval = 0
    private var passSignpostState: OSSignpostIntervalState?
    private var isPassOpen = false
    private var samples: RealtimeInteractionBudgetSampleRing
    private var transactions: RealtimeInteractionTransactionRing

    init(
        sampleCapacity: Int = 4_096,
        transactionCapacity: Int = 4_096
    ) {
        samples = RealtimeInteractionBudgetSampleRing(capacity: sampleCapacity)
        transactions = RealtimeInteractionTransactionRing(
            capacity: transactionCapacity
        )
    }

    func start() {
        guard observer == nil else { return }
        let activities = CFRunLoopActivity.beforeSources.rawValue
            | CFRunLoopActivity.beforeWaiting.rawValue
            | CFRunLoopActivity.afterWaiting.rawValue
            | CFRunLoopActivity.exit.rawValue
        let created = CFRunLoopObserverCreateWithHandler(
            kCFAllocatorDefault,
            activities,
            true,
            CFIndex(Int32.max - 1)
        ) { _, activity in
            Self.handleRunLoopActivity(activity)
        }
        guard let created else { return }
        observer = created
        CFRunLoopAddObserver(CFRunLoopGetMain(), created, CFRunLoopMode.commonModes)
    }

    func snapshot() -> RealtimeInteractionBudgetSnapshot {
        samples.snapshot()
    }

    @discardableResult
    func beginInput(
        _ kind: RealtimeInteractionKind,
        at uptime: TimeInterval = CACurrentMediaTime()
    ) -> RealtimeInteractionTransactionToken {
        transactions.begin(
            kind: kind,
            at: uptime,
            signpost: PerfSignpost.beginRealtimeInteraction(kind)
        )
    }

    @discardableResult
    func commitSynchronousState(
        _ token: RealtimeInteractionTransactionToken,
        generation: UInt64,
        at uptime: TimeInterval = CACurrentMediaTime()
    ) -> Bool {
        let committed = transactions.commitSynchronousState(
            token: token,
            generation: generation,
            at: uptime
        )
        if committed {
            PerfSignpost.endRealtimeInteraction(token.signpost)
        }
        return committed
    }

    @discardableResult
    func applyRetainedSurface(
        _ token: RealtimeInteractionTransactionToken,
        generation: UInt64,
        at uptime: TimeInterval = CACurrentMediaTime()
    ) -> Bool {
        transactions.applyRetainedSurface(
            token: token,
            generation: generation,
            at: uptime
        )
    }

    @discardableResult
    func observeDisplay(
        _ token: RealtimeInteractionTransactionToken,
        generation: UInt64,
        source: RealtimeDisplayObservationSource,
        at uptime: TimeInterval
    ) -> Bool {
        transactions.observeDisplay(
            token: token,
            generation: generation,
            source: source,
            at: uptime
        )
    }

    func transactionSnapshot(
        for kind: RealtimeInteractionKind
    ) -> RealtimeInteractionTransactionSnapshot {
        transactions.snapshot(kind: kind)
    }

    #if DEBUG
    func recordPassForTesting(milliseconds: Double) {
        samples.record(milliseconds)
    }
    #endif

    private func beginPass(at uptime: CFTimeInterval) {
        guard !isPassOpen else { return }
        passStartedUptime = uptime
        passSignpostState = Self.signposter.beginInterval("app_ui_run_loop_pass")
        isPassOpen = true
    }

    private func endPass(at uptime: CFTimeInterval) {
        guard isPassOpen else { return }
        if let passSignpostState {
            Self.signposter.endInterval("app_ui_run_loop_pass", passSignpostState)
        }
        samples.record(max(0, uptime - passStartedUptime) * 1_000)
        passSignpostState = nil
        isPassOpen = false
        PerformanceInteractionIntervalRecorder.shared
            .drainPendingDiagnosticsOutsideInputCallback()
    }

    private nonisolated static func handleRunLoopActivity(
        _ activity: CFRunLoopActivity
    ) {
        MainActor.assumeIsolated {
            let monitor = AppWideRealtimeBudgetMonitor.shared
            let now = CACurrentMediaTime()
            if activity == .afterWaiting || activity == .beforeSources {
                monitor.beginPass(at: now)
            } else {
                monitor.endPass(at: now)
            }
        }
    }
}
