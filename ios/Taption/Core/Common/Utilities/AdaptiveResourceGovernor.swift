import Foundation
import os
#if os(iOS)
import UIKit
#endif

// MARK: - Signals

/// Snapshot of the live device signals the adaptive budget is decided from.
nonisolated struct AdaptiveResourceSignals: Equatable, Sendable {
    var activeProcessorCount: Int
    var thermalState: ProcessInfo.ThermalState
    var lowPowerModeEnabled: Bool
    /// "normal" / "warning" / "critical" — `PlaybackResourceSample.pressureStage`
    /// vocabulary, escalated immediately by the kernel memory-pressure source.
    var memoryPressureStage: String
    /// True while the user is actively interacting (playback running / scrub in
    /// flight): background work must stay off the interaction cores.
    var isInteractionCritical: Bool
    var isAppActive: Bool
    /// True only while a user-started Auto Caption / VAD / cut-analysis job
    /// owns an iOS continued-processing assertion. Backgrounding must not by
    /// itself collapse that job to one worker or purge its live caches.
    var isContinuedProcessingActive: Bool = false
}

/// How aggressively registered caches must shed right now.
nonisolated enum AdaptiveCacheSheddingLevel: Int, Comparable, Sendable {
    case none = 0
    case trimHalf = 1
    case purgeAll = 2

    nonisolated static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

// MARK: - Budget

/// The live resource budget background pipelines and caches read.
nonisolated struct AdaptiveResourceBudget: Equatable, Sendable {
    /// Parallel width for background analysis pipelines (cut detection,
    /// waveform extraction, model prep): burst to (cores − 2) when the device
    /// is idle and cool, collapse to 1 under interaction/thermal/memory stress
    /// (owner item 11: 필요할 때 최대, 필요 없을 때 최소).
    let analysisWorkerCount: Int
    let analysisTaskPriority: TaskPriority
    /// Fraction of the *currently available* memory that in-memory caches may
    /// hold (owner item 10); consumers multiply by a live available-bytes
    /// reading, so the byte budget shrinks as the device fills up.
    let cacheBudgetFraction: Double
    let cacheSheddingLevel: AdaptiveCacheSheddingLevel
}

nonisolated enum BackgroundMediaWorkKind: String, Sendable {
    case subtitleOnlyExport = "subtitle_only_export"
    case burnedSubtitleExport = "burned_subtitle_export"
}

nonisolated struct BackgroundMediaExecutionPlan: Sendable {
    let workKind: BackgroundMediaWorkKind
    let priority: TaskPriority
    let priorityLabel: String
}

/// Maps the live governor budget to explicit non-real-time export QoS. The AV1
/// software fallback is intentionally excluded because it captures a real-time
/// VLC frame stream and failed its frame contract when its top-level task was
/// lowered during connected-device validation.
nonisolated enum BackgroundMediaExecutionPolicy {
    static func plan(
        for workKind: BackgroundMediaWorkKind,
        budget: AdaptiveResourceBudget
    ) -> BackgroundMediaExecutionPlan {
        return BackgroundMediaExecutionPlan(
            workKind: workKind,
            priority: budget.analysisTaskPriority,
            priorityLabel: priorityLabel(budget.analysisTaskPriority)
        )
    }

    static func priorityLabel(_ priority: TaskPriority) -> String {
        switch priority {
        case .background:
            return "background"
        case .utility:
            return "utility"
        case .userInitiated:
            return "userInitiated"
        case .high:
            return "high"
        default:
            return "raw_\(priority.rawValue)"
        }
    }
}

// MARK: - Pure decision policy

/// Pure signals → budget mapping. Kept side-effect free so every stage
/// combination is unit-testable (and forcible in device automation through the
/// governor's `AISS_FORCE_RESOURCE_STAGE` / `AISS_FORCE_RESOURCE_THERMAL`
/// overrides).
nonisolated enum AdaptiveResourceBudgetPolicy {
    static func budget(for signals: AdaptiveResourceSignals) -> AdaptiveResourceBudget {
        let stage = normalizedMemoryStage(signals.memoryPressureStage)
        let shedding: AdaptiveCacheSheddingLevel
        let cacheFraction: Double
        switch stage {
        case "critical":
            shedding = .purgeAll
            cacheFraction = 0.02
        case "warning":
            shedding = .trimHalf
            cacheFraction = 0.10
        default:
            shedding = .none
            cacheFraction = 0.25
        }

        let burstWidth = max(2, signals.activeProcessorCount - 2)
        var workers = burstWidth
        var priority: TaskPriority = .utility
        let isStressed = (!signals.isAppActive && !signals.isContinuedProcessingActive)
            || signals.lowPowerModeEnabled
            || signals.thermalState == .serious
            || signals.thermalState == .critical
            || stage == "critical"
        if isStressed {
            workers = 1
            priority = .background
        } else {
            if signals.thermalState == .fair {
                workers = max(1, burstWidth / 2)
            }
            if stage == "warning" {
                workers = min(workers, max(1, burstWidth / 2))
            }
            if signals.isInteractionCritical {
                // Leave the cores to touch/render: analysis keeps at most a
                // quarter of them while the user is actively interacting.
                workers = min(workers, max(1, signals.activeProcessorCount / 4))
            }
        }

        return AdaptiveResourceBudget(
            analysisWorkerCount: workers,
            analysisTaskPriority: priority,
            cacheBudgetFraction: cacheFraction,
            cacheSheddingLevel: shedding
        )
    }

    static func normalizedMemoryStage(_ raw: String) -> String {
        switch raw.lowercased() {
        case "critical":
            return "critical"
        case "warning", "urgent":
            return "warning"
        default:
            return "normal"
        }
    }

    /// Parses the automation override `AISS_FORCE_RESOURCE_STAGE` so the device
    /// runner can force every memory stage without real pressure.
    static func forcedMemoryStage(fromEnvironment value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
        switch value.lowercased() {
        case "normal", "warning", "critical":
            return value.lowercased()
        default:
            return nil
        }
    }

    /// Parses the automation override `AISS_FORCE_RESOURCE_THERMAL`.
    static func forcedThermalState(fromEnvironment value: String?) -> ProcessInfo.ThermalState? {
        guard let value, !value.isEmpty else { return nil }
        switch value.lowercased() {
        case "nominal":
            return .nominal
        case "fair":
            return .fair
        case "serious":
            return .serious
        case "critical":
            return .critical
        default:
            return nil
        }
    }
}

// MARK: - Runtime governor

/// App-wide REAL-TIME resource governor (owner mandate 2026-07-11, items
/// 10/11). Subscribes to the kernel memory-pressure source, thermal, low-power
/// and foreground transitions plus an interaction signal from playback, and
/// republishes an `AdaptiveResourceBudget` on every change: cores burst to
/// maximum for background pipelines when the device is idle and cool and
/// collapse to minimum under stress; caches grow while memory is free and shed
/// (trim-half → purge-all) as pressure rises. A slow decay timer re-samples so
/// the budget also RECOVERS when pressure clears — adaptation is two-way.
nonisolated final class AdaptiveResourceGovernor: @unchecked Sendable {
    static let shared = AdaptiveResourceGovernor()

    private struct MutableState {
        var signals: AdaptiveResourceSignals
        var budget: AdaptiveResourceBudget
        var cacheTrims: [UUID: @Sendable (AdaptiveCacheSheddingLevel) -> Void] = [:]
        var started = false
    }

    private let state: OSAllocatedUnfairLock<MutableState>
    private let signalQueue = DispatchQueue(label: "taption.adaptive_resource_governor", qos: .utility)
    private let forcedMemoryStage: String?
    private let forcedThermalState: ProcessInfo.ThermalState?
    // Retained so the kernel sources stay alive for the app's lifetime. Written
    // exactly once by the single start() caller that wins the `started` gate.
    private var retainedSources: [any DispatchSourceProtocol] = []

    init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        forcedMemoryStage = AdaptiveResourceBudgetPolicy.forcedMemoryStage(
            fromEnvironment: environment["AISS_FORCE_RESOURCE_STAGE"]
        )
        forcedThermalState = AdaptiveResourceBudgetPolicy.forcedThermalState(
            fromEnvironment: environment["AISS_FORCE_RESOURCE_THERMAL"]
        )
        let signals = Self.sampledSignals(
            forcedMemoryStage: forcedMemoryStage,
            forcedThermalState: forcedThermalState,
            isInteractionCritical: false,
            isAppActive: true
        )
        state = OSAllocatedUnfairLock(
            initialState: MutableState(
                signals: signals,
                budget: AdaptiveResourceBudgetPolicy.budget(for: signals)
            )
        )
    }

    var currentBudget: AdaptiveResourceBudget {
        state.withLock { $0.budget }
    }

    /// Idempotent. Call once at app launch; safe to call again.
    func start() {
        let alreadyStarted = state.withLock { mutableState -> Bool in
            let started = mutableState.started
            mutableState.started = true
            return started
        }
        guard !alreadyStarted else { return }

        let memorySource = DispatchSource.makeMemoryPressureSource(
            eventMask: [.warning, .critical],
            queue: signalQueue
        )
        memorySource.setEventHandler { [weak self] in
            guard let self else { return }
            let stage = memorySource.data.contains(.critical) ? "critical" : "warning"
            self.refreshSignals { $0.memoryPressureStage = stage }
        }
        memorySource.activate()

        // Slow decay/recovery re-sample: pressure sources only fire on
        // escalation, so a timer re-reads the real stage to recover budgets
        // (and to follow thermal recovery) once stress clears.
        let decayTimer = DispatchSource.makeTimerSource(queue: signalQueue)
        decayTimer.schedule(deadline: .now() + 20, repeating: 20, leeway: .seconds(5))
        decayTimer.setEventHandler { [weak self] in
            self?.resampleEnvironmentSignals()
        }
        decayTimer.activate()
        retainedSources.append(contentsOf: [memorySource, decayTimer] as [any DispatchSourceProtocol])

        let center = NotificationCenter.default
        _ = center.addObserver(
            forName: ProcessInfo.thermalStateDidChangeNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.signalQueue.async { self?.resampleEnvironmentSignals() }
        }
        _ = center.addObserver(
            forName: .NSProcessInfoPowerStateDidChange,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.signalQueue.async { self?.resampleEnvironmentSignals() }
        }
        #if os(iOS)
        _ = center.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.signalQueue.async {
                self?.refreshSignals { signals in
                    if AdaptiveResourceBudgetPolicy.normalizedMemoryStage(signals.memoryPressureStage) == "normal" {
                        signals.memoryPressureStage = "warning"
                    }
                }
            }
        }
        _ = center.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.signalQueue.async {
                self?.refreshSignals { $0.isAppActive = true }
                self?.resampleEnvironmentSignals()
            }
        }
        _ = center.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.signalQueue.async {
                self?.refreshSignals { $0.isAppActive = false }
                let continuedProcessingActive = self?.state.withLock {
                    $0.signals.isContinuedProcessingActive
                } ?? false
                // Idle backgrounded editors are jetsam candidates. A user-
                // started continued analysis keeps its working set unless the
                // real memory/thermal signals request shedding.
                if !continuedProcessingActive {
                    self?.dispatchShedding(.purgeAll)
                }
            }
        }
        #endif

        logBudget(reason: "start")
    }

    /// Playback/scrub interaction gate — narrows the analysis core budget while
    /// the user is actively interacting.
    func noteInteractionCritical(_ isActive: Bool) {
        signalQueue.async { [weak self] in
            self?.refreshSignals { $0.isInteractionCritical = isActive }
        }
    }

    func noteContinuedProcessingActive(_ isActive: Bool) {
        signalQueue.async { [weak self] in
            self?.refreshSignals { $0.isContinuedProcessingActive = isActive }
        }
    }

    // MARK: Cache shedding registry

    /// Registers a cache trim hook. The closure is delivered on the main queue
    /// with the level to apply (`purgeAll` also fires when the app backgrounds).
    @discardableResult
    func register(
        cacheTrimLabel label: String,
        _ trim: @escaping @Sendable (AdaptiveCacheSheddingLevel) -> Void
    ) -> UUID {
        let token = UUID()
        state.withLock { $0.cacheTrims[token] = trim }
        return token
    }

    func unregister(cacheTrimToken token: UUID) {
        state.withLock { _ = $0.cacheTrims.removeValue(forKey: token) }
    }

    /// Synchronously invokes every registered trim with `level` — internal so
    /// tests can drive shedding deterministically; runtime callers go through
    /// `dispatchShedding`, which hops to the main queue first.
    func notifySheddingSynchronously(_ level: AdaptiveCacheSheddingLevel) {
        let trims = state.withLock { Array($0.cacheTrims.values) }
        for trim in trims {
            trim(level)
        }
    }

    private func dispatchShedding(_ level: AdaptiveCacheSheddingLevel) {
        DispatchQueue.main.async { [weak self] in
            self?.notifySheddingSynchronously(level)
        }
    }

    // MARK: Signal refresh

    private static func sampledSignals(
        forcedMemoryStage: String?,
        forcedThermalState: ProcessInfo.ThermalState?,
        isInteractionCritical: Bool,
        isAppActive: Bool
    ) -> AdaptiveResourceSignals {
        let processInfo = ProcessInfo.processInfo
        return AdaptiveResourceSignals(
            activeProcessorCount: processInfo.activeProcessorCount,
            thermalState: forcedThermalState ?? processInfo.thermalState,
            lowPowerModeEnabled: processInfo.isLowPowerModeEnabled,
            memoryPressureStage: forcedMemoryStage
                ?? PlaybackResourceSampler.memoryOnlySample().pressureStage,
            isInteractionCritical: isInteractionCritical,
            isAppActive: isAppActive
        )
    }

    private func resampleEnvironmentSignals() {
        let sampled = Self.sampledSignals(
            forcedMemoryStage: forcedMemoryStage,
            forcedThermalState: forcedThermalState,
            isInteractionCritical: false,
            isAppActive: true
        )
        refreshSignals { signals in
            signals.activeProcessorCount = sampled.activeProcessorCount
            signals.thermalState = sampled.thermalState
            signals.lowPowerModeEnabled = sampled.lowPowerModeEnabled
            signals.memoryPressureStage = sampled.memoryPressureStage
        }
    }

    private func refreshSignals(_ mutate: @Sendable (inout AdaptiveResourceSignals) -> Void) {
        let transition: (old: AdaptiveResourceBudget, new: AdaptiveResourceBudget)? = state.withLock { mutableState in
            var signals = mutableState.signals
            mutate(&signals)
            if let forcedMemoryStage {
                signals.memoryPressureStage = forcedMemoryStage
            }
            if let forcedThermalState {
                signals.thermalState = forcedThermalState
            }
            guard signals != mutableState.signals else { return nil }
            let newBudget = AdaptiveResourceBudgetPolicy.budget(for: signals)
            let oldBudget = mutableState.budget
            mutableState.signals = signals
            mutableState.budget = newBudget
            return oldBudget == newBudget ? nil : (oldBudget, newBudget)
        }
        guard let transition else { return }
        if transition.new.cacheSheddingLevel > transition.old.cacheSheddingLevel {
            dispatchShedding(transition.new.cacheSheddingLevel)
        }
        logBudget(reason: "signal_change")
    }

    private func logBudget(reason: String) {
        let snapshot = state.withLock { (signals: $0.signals, budget: $0.budget) }
        AutomationLogger.shared.log(
            "adaptive_resource_budget_changed",
            fields: [
                "reason": .string(reason),
                "analysis_worker_count": .int(snapshot.budget.analysisWorkerCount),
                "analysis_task_priority": .string(
                    BackgroundMediaExecutionPolicy.priorityLabel(
                        snapshot.budget.analysisTaskPriority
                    )
                ),
                "cache_budget_fraction": .double(snapshot.budget.cacheBudgetFraction),
                "cache_shedding_level": .int(snapshot.budget.cacheSheddingLevel.rawValue),
                "memory_pressure_stage": .string(snapshot.signals.memoryPressureStage),
                "thermal_state": .int(Int(snapshot.signals.thermalState.rawValue)),
                "low_power_mode": .bool(snapshot.signals.lowPowerModeEnabled),
                "interaction_critical": .bool(snapshot.signals.isInteractionCritical),
                "app_active": .bool(snapshot.signals.isAppActive),
                "continued_processing_active": .bool(snapshot.signals.isContinuedProcessingActive),
                "active_processor_count": .int(snapshot.signals.activeProcessorCount),
                "forced_stage": .bool(forcedMemoryStage != nil || forcedThermalState != nil)
            ]
        )
    }

}
