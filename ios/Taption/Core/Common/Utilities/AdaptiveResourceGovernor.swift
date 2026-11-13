import Foundation
import os
#if os(iOS)
import UIKit
#endif

// MARK: - Signals

/// Snapshot of the live device signals the adaptive budget is decided from.
nonisolated struct AdaptiveResourceSignals: Equatable, Sendable {
    var activeProcessorCount: Int
    /// Hardware/device baseline. Thermal, power and memory constraints are
    /// applied independently so presentation quality can recover when the
    /// transient signal clears.
    var performanceTier: DevicePerformanceTier = .high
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
    /// Available bytes captured with `memoryPressureStage`. Keeping the value in
    /// the signal snapshot makes byte-budget changes deterministic and lets the
    /// pure policy be tested without reading process-global memory state.
    var sampledAvailableMemoryBytes: Int = 0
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

/// Editor-only presentation budget. It never changes subtitle/project/export
/// truth and deliberately has no frame-rate field: refresh stays at the device
/// maximum while detail and decorative work step down.
nonisolated struct AdaptiveEditorPresentationQuality: Equatable, Sendable {
    let effectiveTier: DevicePerformanceTier
    let renderScale: Double
    let timelineLODCoalescingMultiplier: Double
    let decorativeOverlayEffectsEnabled: Bool
    let shadowOpacityMultiplier: Double
    let preferredWaveformResolution: EditorInterfaceSettings.WaveformResolution
    let preservesMaximumRefreshRate: Bool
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
    /// Concrete live cap derived from sampled available bytes. Cache consumers
    /// read this value directly instead of independently sampling memory and
    /// accidentally applying the fraction to different snapshots.
    let cacheBudgetBytes: Int
    let cacheSheddingLevel: AdaptiveCacheSheddingLevel
    let editorPresentationQuality: AdaptiveEditorPresentationQuality
}

nonisolated enum BackgroundMediaWorkKind: String, Sendable {
    case subtitleOnlyExport = "subtitle_only_export"
    case burnedSubtitleExport = "burned_subtitle_export"
}

/// Shared, lock-backed gate for non-real-time analysis work. Interactive UI
/// owners update it through the existing drag/scrub lifecycle; cut and VAD
/// workers periodically yield without publishing or mutating document state.
nonisolated final class BackgroundAnalysisInteractionGate: @unchecked Sendable {
    static let shared = BackgroundAnalysisInteractionGate { isActive in
        AdaptiveResourceGovernor.shared.noteInteractionCritical(
            isActive,
            source: "background_analysis_interaction_gate"
        )
    }

    private struct InteractionSource: Hashable {
        let interaction: PerfSignpost.Interaction
        let source: String
    }

    private let activeInteractions = OSAllocatedUnfairLock(
        initialState: Set<InteractionSource>()
    )
    private let activityDidChange: @Sendable (Bool) -> Void

    init(activityDidChange: @escaping @Sendable (Bool) -> Void = { _ in }) {
        self.activityDidChange = activityDidChange
    }

    var isInteractionActive: Bool {
        activeInteractions.withLock { !$0.isEmpty }
    }

    var currentActiveKinds: Set<RealtimeInteractionKind> {
        activeInteractions.withLock { Set($0.map(\.interaction)) }
    }

    func setActive(
        _ active: Bool,
        for interaction: PerfSignpost.Interaction,
        source: String
    ) {
        // Playback narrows the governor to at most two analysis workers through
        // `setPlaybackActive`; it must not engage the hard touch gate, which is
        // reserved for direct/coalesced gestures that require every existing
        // worker to yield at its next checkpoint.
        guard interaction != .playback else { return }
        let key = InteractionSource(
            interaction: interaction,
            source: source.isEmpty ? "default" : source
        )
        let aggregateTransition = activeInteractions.withLock { interactions -> Bool? in
            let wasActive = !interactions.isEmpty
            if active {
                interactions.insert(key)
            } else {
                interactions.remove(key)
            }
            let isActive = !interactions.isEmpty
            return wasActive == isActive ? nil : isActive
        }
        if let aggregateTransition {
            activityDidChange(aggregateTransition)
        }
    }

    /// Async media loops use this form so no executor thread remains blocked.
    func waitUntilInteractionEnds() async {
        while isInteractionActive, !Task.isCancelled {
            await Task.yield()
            try? await Task.sleep(
                nanoseconds: BackgroundAnalysisCheckpointPolicy.pollNanoseconds
            )
        }
    }

    /// Waits for a continuous idle window, not merely one idle observation.
    /// Project-open work can otherwise pass `waitUntilInteractionEnds()` just
    /// before UIKit delivers the owner's first touch and start a cold decode in
    /// the middle of that same gesture.
    func waitUntilInteractionHasBeenIdle(forNanoseconds requiredIdleNanoseconds: UInt64) async {
        let requiredIdleNanoseconds = max(1, requiredIdleNanoseconds)
        var idleStartedAt: UInt64?
        while !Task.isCancelled {
            if isInteractionActive {
                idleStartedAt = nil
            } else {
                let now = DispatchTime.now().uptimeNanoseconds
                if let idleStartedAt {
                    if now >= idleStartedAt,
                       now - idleStartedAt >= requiredIdleNanoseconds {
                        return
                    }
                } else {
                    idleStartedAt = now
                }
            }
            await Task.yield()
            try? await Task.sleep(
                nanoseconds: BackgroundAnalysisCheckpointPolicy.pollNanoseconds
            )
        }
    }

    /// Legacy AVAssetReader loops are synchronous background workers. Sleeping
    /// here relinquishes their CPU slice until the gesture ends instead of
    /// spinning or competing with the 120 Hz render path.
    func pauseBackgroundThreadUntilInteractionEnds() {
        while isInteractionActive, !Task.isCancelled {
            Thread.sleep(
                forTimeInterval: BackgroundAnalysisCheckpointPolicy.pollSeconds
            )
        }
    }
}

/// One checkpoint contract shared by long-running media and speech pipelines.
/// Work owners call this before starting a new decode/kernel unit; the unit's
/// canonical output remains untouched while direct input owns the CPU lane.
nonisolated enum BackgroundAnalysisCheckpointPolicy {
    /// Fits inside the 4.167 ms synchronous-work budget while avoiding a spin.
    static let pollNanoseconds: UInt64 = 4_000_000
    static let pollSeconds: TimeInterval = 0.004
    /// Poll interval for callers that wait for a gate (prewarm) to reopen.
    static let gateRetryNanoseconds: UInt64 = 100_000_000
    /// Thermal pacing applies only to non-real-time checkpointed work and only
    /// on the `ThermalWorkloadPolicy` degraded rung (`.critical`). The effective
    /// signal is used below so the governor's ten-second recovery hysteresis
    /// also governs the return to full analysis speed after a critical episode.
    static let criticalThermalDelayNanoseconds: UInt64 =
        ThermalWorkloadPolicy.criticalCheckpointDelayNanoseconds

    static func thermalDelayNanoseconds(
        for thermalState: ProcessInfo.ThermalState
    ) -> UInt64 {
        ThermalWorkloadPolicy.checkpointDelayNanoseconds(for: thermalState)
    }

    static func checkpoint(
        thermalState: ProcessInfo.ThermalState? = nil
    ) async throws {
        try Task.checkCancellation()
        await BackgroundAnalysisInteractionGate.shared.waitUntilInteractionEnds()
        try Task.checkCancellation()
        let thermalState = thermalState
            ?? AdaptiveResourceGovernor.shared.currentEffectiveSignals.thermalState
        let thermalDelay = thermalDelayNanoseconds(for: thermalState)
        if thermalDelay > 0 {
            try await Task.sleep(nanoseconds: thermalDelay)
        }
        await Task.yield()
        try Task.checkCancellation()
    }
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
    static func budget(
        for signals: AdaptiveResourceSignals,
        sampledAvailableMemoryBytes: Int? = nil
    ) -> AdaptiveResourceBudget {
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
        // Heat follows the THM018 ladder: `.fair` and `.serious` leave the
        // burst untouched; only `.critical` collapses it.
        let isStressed = (!signals.isAppActive && !signals.isContinuedProcessingActive)
            || signals.lowPowerModeEnabled
            || ThermalWorkloadPolicy.degradation(for: .queueWorker, thermalState: signals.thermalState)
                .collapsesToSingleBackgroundWorker
            || stage == "critical"
        if isStressed {
            workers = 1
            priority = .background
        } else {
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
            cacheBudgetBytes: cacheBudgetBytes(
                sampledAvailableMemoryBytes
                    ?? signals.sampledAvailableMemoryBytes,
                fraction: cacheFraction
            ),
            cacheSheddingLevel: shedding,
            editorPresentationQuality: editorPresentationQuality(for: signals)
        )
    }

    static func cacheBudgetBytes(
        _ sampledAvailableMemoryBytes: Int,
        fraction: Double
    ) -> Int {
        guard sampledAvailableMemoryBytes > 0,
              fraction.isFinite,
              fraction > 0 else {
            return 0
        }
        return Int(
            (Double(sampledAvailableMemoryBytes) * min(1, fraction))
                .rounded(.down)
        )
    }

    static func editorPresentationQuality(
        for signals: AdaptiveResourceSignals
    ) -> AdaptiveEditorPresentationQuality {
        let stage = normalizedMemoryStage(signals.memoryPressureStage)
        var tier = signals.performanceTier
        // Heat lowers presentation only on the degraded rung (`.critical`).
        if signals.lowPowerModeEnabled
            || ThermalWorkloadPolicy.degradation(for: .editorPresentation, thermalState: signals.thermalState)
                .lowersPerformanceTier
            || stage == "critical" {
            tier = .low
        } else if stage == "warning" {
            tier = downgradedTier(tier)
        }

        switch tier {
        case .high:
            return AdaptiveEditorPresentationQuality(
                effectiveTier: .high,
                renderScale: 1,
                timelineLODCoalescingMultiplier: 1,
                decorativeOverlayEffectsEnabled: true,
                shadowOpacityMultiplier: 1,
                preferredWaveformResolution: .high,
                preservesMaximumRefreshRate: true
            )
        case .medium:
            return AdaptiveEditorPresentationQuality(
                effectiveTier: .medium,
                renderScale: 0.85,
                timelineLODCoalescingMultiplier: 1.5,
                decorativeOverlayEffectsEnabled: false,
                shadowOpacityMultiplier: 0.45,
                preferredWaveformResolution: .standard,
                preservesMaximumRefreshRate: true
            )
        case .low:
            return AdaptiveEditorPresentationQuality(
                effectiveTier: .low,
                renderScale: 0.70,
                timelineLODCoalescingMultiplier: 2,
                decorativeOverlayEffectsEnabled: false,
                shadowOpacityMultiplier: 0,
                preferredWaveformResolution: .low,
                preservesMaximumRefreshRate: true
            )
        }
    }

    private static func downgradedTier(_ tier: DevicePerformanceTier) -> DevicePerformanceTier {
        switch tier {
        case .high:
            return .medium
        case .medium, .low:
            return .low
        }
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

// MARK: - Pure transient recovery policy

/// Recovery severity is intentionally separate from the immutable hardware
/// tier. Escalation follows the live signal immediately; recovery requires a
/// continuous nominal window and advances one level per window.
nonisolated enum AdaptiveResourceTransientLevel: Int, Comparable, Sendable {
    case nominal = 0
    case warning = 1
    case critical = 2

    nonisolated static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    var recoveredOneStep: Self {
        switch self {
        case .critical: return .warning
        case .warning: return .nominal
        case .nominal: return .nominal
        }
    }
}

nonisolated struct AdaptiveResourceRecoveryState: Equatable, Sendable {
    var appliedLevel: AdaptiveResourceTransientLevel
    var consecutiveNominalSeconds: TimeInterval
}

nonisolated enum AdaptiveResourceRecoveryPolicy {
    static let sustainedNominalSeconds: TimeInterval = 10

    static func sampledLevel(
        for signals: AdaptiveResourceSignals
    ) -> AdaptiveResourceTransientLevel {
        let memoryStage = AdaptiveResourceBudgetPolicy.normalizedMemoryStage(
            signals.memoryPressureStage
        )
        // Heat ladder: `.critical` is the only thermal stress level that the
        // recovery hysteresis retains as a constraint; `.serious` is recorded
        // as a warning so a cooling device still steps down one level at a
        // time, and `.fair` is nominal.
        if signals.lowPowerModeEnabled
            || ThermalWorkloadPolicy.isDegraded(signals.thermalState)
            || memoryStage == "critical" {
            return .critical
        }
        if ThermalWorkloadPolicy.showsNotice(signals.thermalState) || memoryStage == "warning" {
            return .warning
        }
        return .nominal
    }

    static func sampledMemoryLevel(
        for signals: AdaptiveResourceSignals
    ) -> AdaptiveResourceTransientLevel {
        switch AdaptiveResourceBudgetPolicy.normalizedMemoryStage(
            signals.memoryPressureStage
        ) {
        case "critical": return .critical
        case "warning": return .warning
        default: return .nominal
        }
    }

    /// Pure state transition. Any higher stress level applies immediately.
    /// Lower non-nominal readings never count as recovery; only ten continuous
    /// nominal seconds advance one step, and a non-nominal sample resets them.
    static func updatedState(
        _ state: AdaptiveResourceRecoveryState,
        sampledLevel: AdaptiveResourceTransientLevel,
        elapsedSeconds: TimeInterval
    ) -> AdaptiveResourceRecoveryState {
        if sampledLevel > state.appliedLevel {
            return AdaptiveResourceRecoveryState(
                appliedLevel: sampledLevel,
                consecutiveNominalSeconds: 0
            )
        }
        guard sampledLevel == .nominal else {
            return AdaptiveResourceRecoveryState(
                appliedLevel: state.appliedLevel,
                consecutiveNominalSeconds: 0
            )
        }
        guard state.appliedLevel != .nominal else {
            return AdaptiveResourceRecoveryState(
                appliedLevel: .nominal,
                consecutiveNominalSeconds: 0
            )
        }

        let continuousSeconds = state.consecutiveNominalSeconds
            + max(0, elapsedSeconds.isFinite ? elapsedSeconds : 0)
        guard continuousSeconds >= sustainedNominalSeconds else {
            return AdaptiveResourceRecoveryState(
                appliedLevel: state.appliedLevel,
                consecutiveNominalSeconds: continuousSeconds
            )
        }
        return AdaptiveResourceRecoveryState(
            appliedLevel: state.appliedLevel.recoveredOneStep,
            consecutiveNominalSeconds: 0
        )
    }

    /// Applies a retained compute/presentation/cache constraint without
    /// rewriting the sampled hardware tier. Thermal, Low Power Mode and memory
    /// pressure all recover one level per sustained nominal window.
    static func effectiveSignals(
        sampled signals: AdaptiveResourceSignals,
        appliedLevel: AdaptiveResourceTransientLevel,
        appliedMemoryLevel: AdaptiveResourceTransientLevel = .nominal
    ) -> AdaptiveResourceSignals {
        var effective = signals
        switch appliedLevel {
        case .critical:
            // A retained critical constraint must keep the degraded rung, so
            // it is expressed as `.critical` (the only thermal state the
            // THM018 ladder degrades for) until the sustained-nominal window
            // steps it down.
            if sampledLevel(for: signals) != .critical {
                effective.thermalState = .critical
            }
        case .warning:
            if sampledLevel(for: signals) == .nominal {
                effective.thermalState = .fair
            }
        case .nominal:
            break
        }
        switch appliedMemoryLevel {
        case .critical:
            effective.memoryPressureStage = "critical"
        case .warning:
            if AdaptiveResourceBudgetPolicy.normalizedMemoryStage(
                effective.memoryPressureStage
            ) == "normal" {
                effective.memoryPressureStage = "warning"
            }
        case .nominal:
            break
        }
        return effective
    }
}

/// Cache owners must react to byte-cap movement even when the pressure-stage
/// label did not change. A lower live cap requires immediate trimming; a higher
/// cap is a material policy update but does not evict useful warm entries.
nonisolated enum AdaptiveCacheBudgetTransitionPolicy {
    static func isMaterial(
        old: AdaptiveResourceBudget,
        new: AdaptiveResourceBudget
    ) -> Bool {
        old.cacheBudgetBytes != new.cacheBudgetBytes
            || old.cacheBudgetFraction != new.cacheBudgetFraction
            || old.cacheSheddingLevel != new.cacheSheddingLevel
    }

    static func requiresTrim(
        old: AdaptiveResourceBudget,
        new: AdaptiveResourceBudget
    ) -> Bool {
        new.cacheBudgetBytes < old.cacheBudgetBytes
            || new.cacheSheddingLevel > old.cacheSheddingLevel
    }
}

/// Prevents the one-second memory sampler's harmless drift from rewriting the
/// applied cap, trimming caches and emitting a log every tick. The comparison
/// is always against the last *applied* cap, so ignored samples accumulate and
/// eventually cross the absolute/relative material threshold.
nonisolated enum AdaptiveCacheBudgetStabilityPolicy {
    static let minimumMaterialDeltaBytes = 8 * 1_024 * 1_024

    static func materialDeltaBytes(appliedCacheBudgetBytes: Int) -> Int {
        let applied = max(0, appliedCacheBudgetBytes)
        let relativeTwoPercent = (applied / 100) * 2
            + (((applied % 100) * 2) + 99) / 100
        return max(minimumMaterialDeltaBytes, relativeTwoPercent)
    }

    static func shouldApplyCacheBudget(
        previous: AdaptiveResourceBudget,
        candidate: AdaptiveResourceBudget
    ) -> Bool {
        if previous.cacheBudgetFraction != candidate.cacheBudgetFraction
            || previous.cacheSheddingLevel != candidate.cacheSheddingLevel {
            return true
        }
        let lower = min(previous.cacheBudgetBytes, candidate.cacheBudgetBytes)
        let upper = max(previous.cacheBudgetBytes, candidate.cacheBudgetBytes)
        let delta = upper - lower
        return delta >= materialDeltaBytes(
            appliedCacheBudgetBytes: previous.cacheBudgetBytes
        )
    }

    static func stabilizedBudget(
        previous: AdaptiveResourceBudget,
        candidate: AdaptiveResourceBudget
    ) -> AdaptiveResourceBudget {
        guard !shouldApplyCacheBudget(previous: previous, candidate: candidate) else {
            return candidate
        }
        return AdaptiveResourceBudget(
            analysisWorkerCount: candidate.analysisWorkerCount,
            analysisTaskPriority: candidate.analysisTaskPriority,
            cacheBudgetFraction: candidate.cacheBudgetFraction,
            cacheBudgetBytes: previous.cacheBudgetBytes,
            cacheSheddingLevel: candidate.cacheSheddingLevel,
            editorPresentationQuality: candidate.editorPresentationQuality
        )
    }
}

// MARK: - Pure interaction-critical hold policy

/// Interaction-critical ENTRY must stay immediate — background parallel width
/// has to narrow before the gesture starts its heavy work — but the EXIT is
/// what churns. Build 34, portrait session `55E074CA`: 92 aggregate toggles in
/// 43 s of touching, 20 gaps under 20 ms, minimum 2 ms, and every one of them
/// republished the budget and wrote a log line while the only field that moved
/// was `analysis_worker_count` (6↔2).
///
/// Holding the critical state for a settle window after the LAST source ends
/// collapses that churn. Replayed over the same session: 0.5 s → 20 publishes,
/// 0.75 s → 16, 0.9 s–1.5 s → 14, 2 s → 12. `exitHoldSeconds` sits at the left
/// edge of that 14-publish plateau, so a longer hold buys nothing; it also
/// covers the measured p90 inter-toggle gap (809 ms) so one continuous editing
/// burst yields exactly one enter and one exit, and it matches the governor's
/// existing one-second environment resample cadence so interaction is never
/// its fastest signal. At one tenth of
/// `AdaptiveResourceRecoveryPolicy.sustainedNominalSeconds` it cannot perturb
/// staged thermal/memory recovery.
///
/// The hold narrows only the analysis *budget*. `BackgroundAnalysisInteractionGate`
/// keeps releasing workers at their next checkpoint the instant the gesture
/// ends, so nothing user-visible waits on this window.
nonisolated enum AdaptiveInteractionCriticalHoldPolicy {
    static let exitHoldSeconds: TimeInterval = 1
    /// Absorbs uptime/timer skew when a wake lands a hair before its deadline.
    static let wakeToleranceSeconds: TimeInterval = 0.005
    /// Keeps the published `interaction_critical_suppressed_toggles` field
    /// bounded even in a pathological session.
    static let maximumSuppressedToggleCount = 9_999

    nonisolated struct State: Equatable, Sendable {
        var isCritical = false
        /// Uptime at which a pending exit becomes effective. Non-nil only while
        /// the critical state is being held after the last source ended.
        var exitDeadlineUptime: TimeInterval?
        /// Deadline of the single outstanding wake, if one is already armed.
        var pendingWakeUptime: TimeInterval?
        /// Begin/end transitions absorbed since the last published change.
        var suppressedToggleCount = 0
    }

    nonisolated enum Event: Equatable, Sendable {
        /// Aggregate interaction sources went from none to at least one.
        case interactionBegan
        /// The last aggregate interaction source ended.
        case interactionEnded
        /// A previously armed hold wake fired.
        case holdWakeFired
    }

    nonisolated struct Decision: Equatable, Sendable {
        var state: State
        /// Non-nil only when the governor must republish the budget.
        var publishesCritical: Bool?
        /// Toggles absorbed since the last published change; reported with it.
        var publishedSuppressedToggleCount = 0
        /// Non-nil when the governor must arm a wake this far in the future.
        var schedulesWakeAfterSeconds: TimeInterval?
    }

    /// Pure `(state, event, now) -> (state, actions)`. No timers, no clock and
    /// no sampling: entering an already-critical state, ending while idle and
    /// waking during an extended hold all resolve to zero actions.
    static func decide(
        state: State,
        event: Event,
        now: TimeInterval,
        holdSeconds: TimeInterval = exitHoldSeconds
    ) -> Decision {
        var next = state
        switch event {
        case .interactionBegan:
            guard state.isCritical else {
                next.isCritical = true
                next.exitDeadlineUptime = nil
                next.suppressedToggleCount = 0
                return Decision(
                    state: next,
                    publishesCritical: true,
                    publishedSuppressedToggleCount: state.suppressedToggleCount
                )
            }
            // Already critical, held or live: continue with zero work.
            next.exitDeadlineUptime = nil
            next.suppressedToggleCount = incremented(state.suppressedToggleCount)
            return Decision(state: next)

        case .interactionEnded:
            guard state.isCritical else { return Decision(state: state) }
            next.suppressedToggleCount = incremented(state.suppressedToggleCount)
            guard state.exitDeadlineUptime == nil else { return Decision(state: next) }
            let holdSeconds = max(0, holdSeconds)
            next.exitDeadlineUptime = now + holdSeconds
            // A wake that is already armed re-arms itself for the remaining
            // window when it fires, so never stack a second one.
            guard state.pendingWakeUptime == nil else { return Decision(state: next) }
            next.pendingWakeUptime = next.exitDeadlineUptime
            return Decision(state: next, schedulesWakeAfterSeconds: holdSeconds)

        case .holdWakeFired:
            next.pendingWakeUptime = nil
            guard state.isCritical,
                  let deadline = state.exitDeadlineUptime else {
                return Decision(state: next)
            }
            guard now >= deadline - wakeToleranceSeconds else {
                // A re-begin extended the hold: re-arm for what is left.
                next.pendingWakeUptime = deadline
                return Decision(
                    state: next,
                    schedulesWakeAfterSeconds: deadline - now
                )
            }
            next.isCritical = false
            next.exitDeadlineUptime = nil
            next.suppressedToggleCount = 0
            return Decision(
                state: next,
                publishesCritical: false,
                publishedSuppressedToggleCount: state.suppressedToggleCount
            )
        }
    }

    private static func incremented(_ count: Int) -> Int {
        min(maximumSuppressedToggleCount, max(0, count) + 1)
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
    static let shared = AdaptiveResourceGovernor(performanceTier: .medium)

    private struct MutableState {
        var signals: AdaptiveResourceSignals
        var budget: AdaptiveResourceBudget
        var recoveryState: AdaptiveResourceRecoveryState
        var memoryRecoveryState: AdaptiveResourceRecoveryState
        var lastRecoveryUpdateUptime: TimeInterval
        var interactionCriticalSources: Set<String> = []
        var interactionHold = AdaptiveInteractionCriticalHoldPolicy.State()
        /// Toggles absorbed by the hold before the most recent published
        /// interaction-critical change; logged with every budget event.
        var suppressedInteractionToggles = 0
        var cacheTrims: [UUID: @Sendable (AdaptiveCacheSheddingLevel) -> Void] = [:]
        var started = false
    }

    private let state: OSAllocatedUnfairLock<MutableState>
    private let signalQueue = DispatchQueue(label: "taption.adaptive_resource_governor", qos: .utility)
    private let forcedMemoryStage: String?
    private let forcedThermalState: ProcessInfo.ThermalState?
    private let interactionHoldClock: @Sendable () -> TimeInterval
    /// Injected only by tests so the settle window resolves without real time;
    /// runtime wakes go through `signalQueue`, the governor's existing
    /// scheduling lane.
    private let interactionHoldScheduler: (
        @Sendable (TimeInterval, @escaping @Sendable () -> Void) -> Void
    )?
    // Retained so the kernel sources stay alive for the app's lifetime. Written
    // exactly once by the single start() caller that wins the `started` gate.
    private var retainedSources: [any DispatchSourceProtocol] = []

    init(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        performanceTier: DevicePerformanceTier = .medium,
        interactionHoldClock: @escaping @Sendable () -> TimeInterval = {
            ProcessInfo.processInfo.systemUptime
        },
        interactionHoldScheduler: (
            @Sendable (TimeInterval, @escaping @Sendable () -> Void) -> Void
        )? = nil
    ) {
        self.interactionHoldClock = interactionHoldClock
        self.interactionHoldScheduler = interactionHoldScheduler
        forcedMemoryStage = AdaptiveResourceBudgetPolicy.forcedMemoryStage(
            fromEnvironment: environment["AISS_FORCE_RESOURCE_STAGE"]
        )
        forcedThermalState = AdaptiveResourceBudgetPolicy.forcedThermalState(
            fromEnvironment: environment["AISS_FORCE_RESOURCE_THERMAL"]
        )
        let signals = Self.sampledSignals(
            forcedMemoryStage: forcedMemoryStage,
            forcedThermalState: forcedThermalState,
            performanceTier: performanceTier,
            isInteractionCritical: false,
            isAppActive: true
        )
        let recoveryState = AdaptiveResourceRecoveryState(
            appliedLevel: AdaptiveResourceRecoveryPolicy.sampledLevel(for: signals),
            consecutiveNominalSeconds: 0
        )
        let memoryRecoveryState = AdaptiveResourceRecoveryState(
            appliedLevel: AdaptiveResourceRecoveryPolicy.sampledMemoryLevel(
                for: signals
            ),
            consecutiveNominalSeconds: 0
        )
        let effectiveSignals = AdaptiveResourceRecoveryPolicy.effectiveSignals(
            sampled: signals,
            appliedLevel: recoveryState.appliedLevel,
            appliedMemoryLevel: memoryRecoveryState.appliedLevel
        )
        state = OSAllocatedUnfairLock(
            initialState: MutableState(
                signals: signals,
                budget: AdaptiveResourceBudgetPolicy.budget(for: effectiveSignals),
                recoveryState: recoveryState,
                memoryRecoveryState: memoryRecoveryState,
                lastRecoveryUpdateUptime: ProcessInfo.processInfo.systemUptime
            )
        )
    }

    var currentBudget: AdaptiveResourceBudget {
        state.withLock { $0.budget }
    }

    /// The governor's live thermal signal — debounced by the
    /// `thermalStateDidChangeNotification` observer and honoring the
    /// `AISS_FORCE_RESOURCE_THERMAL` override. Read by the mid-export thermal
    /// throttle (`ExportThermalThrottlePolicy`) so a single thermal source drives
    /// both the resource budget and encode pacing, and so device automation can
    /// force a state to exercise the throttle without physically overheating.
    var currentThermalState: ProcessInfo.ThermalState {
        state.withLock { $0.signals.thermalState }
    }

    /// True while no interaction source is active and only the exit hold keeps
    /// the published interaction-critical signal up. A job that sizes a long
    /// unit from one sample can wait this bounded tail out instead of treating
    /// an interaction that has already ended as a live one.
    var isInteractionCriticalByExitHoldOnly: Bool {
        state.withLock {
            $0.signals.isInteractionCritical && $0.interactionCriticalSources.isEmpty
        }
    }

    /// Signals after the retained ten-second recovery policy is applied. Live
    /// adaptive jobs use this snapshot; diagnostics that need the raw sensor
    /// reading continue to use `currentThermalState`.
    var currentEffectiveSignals: AdaptiveResourceSignals {
        state.withLock { mutableState in
            AdaptiveResourceRecoveryPolicy.effectiveSignals(
                sampled: mutableState.signals,
                appliedLevel: mutableState.recoveryState.appliedLevel,
                appliedMemoryLevel: mutableState.memoryRecoveryState.appliedLevel
            )
        }
    }

    /// Installs the main-actor device snapshot before runtime observers start.
    /// Subsequent background re-samples retain this hardware baseline and only
    /// vary thermal, power, memory, activity, and interaction signals.
    func noteBaselinePerformanceTier(_ performanceTier: DevicePerformanceTier) {
        refreshSignals(reason: "performance_tier_baseline") {
            $0.performanceTier = performanceTier
        }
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
            let sample = PlaybackResourceSampler.memoryOnlySample()
            self.refreshSignals(reason: "kernel_memory_pressure") {
                $0.memoryPressureStage = stage
                $0.sampledAvailableMemoryBytes = sample.availableMemoryBytes
            }
        }
        memorySource.activate()

        // Pressure sources only fire on escalation. A lightweight one-second
        // sample observes the full ten-second nominal recovery window without
        // delaying a stage by the former twenty-second polling interval.
        let decayTimer = DispatchSource.makeTimerSource(queue: signalQueue)
        decayTimer.schedule(
            deadline: .now() + 1,
            repeating: 1,
            leeway: .milliseconds(250)
        )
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
                let sample = PlaybackResourceSampler.memoryOnlySample()
                self?.refreshSignals(reason: "application_memory_warning") { signals in
                    if AdaptiveResourceBudgetPolicy.normalizedMemoryStage(signals.memoryPressureStage) == "normal" {
                        signals.memoryPressureStage = "warning"
                    }
                    signals.sampledAvailableMemoryBytes = sample.availableMemoryBytes
                }
            }
        }
        _ = center.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.signalQueue.async {
                self?.refreshSignals(reason: "application_became_active") {
                    $0.isAppActive = true
                }
                self?.resampleEnvironmentSignals()
            }
        }
        _ = center.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.signalQueue.async {
                self?.refreshSignals(reason: "application_entered_background") {
                    $0.isAppActive = false
                }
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

    /// Source-counted interaction gate. Entry is synchronous so background
    /// parallel width narrows before the owning input lifecycle callback
    /// continues; the exit is held for
    /// `AdaptiveInteractionCriticalHoldPolicy.exitHoldSeconds` after the last
    /// source ends so a gesture burst cannot resample and republish the budget
    /// per touch. One playback source cannot clear an active touch source, and
    /// a source added while the state is already critical does no work at all.
    func noteInteractionCritical(
        _ isActive: Bool,
        source: String = "legacy"
    ) {
        let source = source.isEmpty ? "legacy" : source
        let now = interactionHoldClock()
        let decision: AdaptiveInteractionCriticalHoldPolicy.Decision? = state.withLock { mutableState in
            let wasActive = !mutableState.interactionCriticalSources.isEmpty
            if isActive {
                mutableState.interactionCriticalSources.insert(source)
            } else {
                mutableState.interactionCriticalSources.remove(source)
            }
            let isNowActive = !mutableState.interactionCriticalSources.isEmpty
            guard wasActive != isNowActive else { return nil }
            let decision = AdaptiveInteractionCriticalHoldPolicy.decide(
                state: mutableState.interactionHold,
                event: isNowActive ? .interactionBegan : .interactionEnded,
                now: now
            )
            mutableState.interactionHold = decision.state
            return decision
        }
        applyInteractionHold(decision)
    }

    /// Suppressed toggle count carried by the most recent published
    /// interaction-critical change.
    var lastPublishedSuppressedInteractionToggles: Int {
        state.withLock { $0.suppressedInteractionToggles }
    }

    private func applyInteractionHold(
        _ decision: AdaptiveInteractionCriticalHoldPolicy.Decision?
    ) {
        guard let decision else { return }
        if let seconds = decision.schedulesWakeAfterSeconds {
            scheduleInteractionHoldWake(afterSeconds: seconds)
        }
        guard let publishesCritical = decision.publishesCritical else { return }
        let suppressed = decision.publishedSuppressedToggleCount
        refreshState(reason: "interaction_critical_changed") { mutableState in
            mutableState.signals.isInteractionCritical = publishesCritical
            mutableState.suppressedInteractionToggles = suppressed
        }
    }

    private func scheduleInteractionHoldWake(afterSeconds seconds: TimeInterval) {
        let seconds = max(0, seconds)
        let fire: @Sendable () -> Void = { [weak self] in
            self?.resolveInteractionHoldWake()
        }
        if let interactionHoldScheduler {
            interactionHoldScheduler(seconds, fire)
        } else {
            signalQueue.asyncAfter(deadline: .now() + seconds, execute: fire)
        }
    }

    private func resolveInteractionHoldWake() {
        let now = interactionHoldClock()
        let decision: AdaptiveInteractionCriticalHoldPolicy.Decision = state.withLock { mutableState in
            let decision = AdaptiveInteractionCriticalHoldPolicy.decide(
                state: mutableState.interactionHold,
                event: .holdWakeFired,
                now: now
            )
            mutableState.interactionHold = decision.state
            return decision
        }
        applyInteractionHold(decision)
    }

    func noteContinuedProcessingActive(_ isActive: Bool) {
        signalQueue.async { [weak self] in
            self?.refreshSignals(reason: "continued_processing_changed") {
                $0.isContinuedProcessingActive = isActive
            }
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
        performanceTier: DevicePerformanceTier,
        isInteractionCritical: Bool,
        isAppActive: Bool
    ) -> AdaptiveResourceSignals {
        let processInfo = ProcessInfo.processInfo
        let memorySample = PlaybackResourceSampler.memoryOnlySample()
        return AdaptiveResourceSignals(
            activeProcessorCount: processInfo.activeProcessorCount,
            performanceTier: performanceTier,
            thermalState: forcedThermalState ?? processInfo.thermalState,
            lowPowerModeEnabled: processInfo.isLowPowerModeEnabled,
            memoryPressureStage: forcedMemoryStage
                ?? memorySample.pressureStage,
            isInteractionCritical: isInteractionCritical,
            isAppActive: isAppActive,
            sampledAvailableMemoryBytes: memorySample.availableMemoryBytes
        )
    }

    private func resampleEnvironmentSignals() {
        let performanceTier = state.withLock { $0.signals.performanceTier }
        let sampled = Self.sampledSignals(
            forcedMemoryStage: forcedMemoryStage,
            forcedThermalState: forcedThermalState,
            performanceTier: performanceTier,
            isInteractionCritical: false,
            isAppActive: true
        )
        refreshSignals(reason: "environment_resample") { signals in
            signals.activeProcessorCount = sampled.activeProcessorCount
            signals.performanceTier = sampled.performanceTier
            signals.thermalState = sampled.thermalState
            signals.lowPowerModeEnabled = sampled.lowPowerModeEnabled
            signals.memoryPressureStage = sampled.memoryPressureStage
            signals.sampledAvailableMemoryBytes = sampled.sampledAvailableMemoryBytes
        }
    }

    private func refreshSignals(
        reason: String,
        _ mutate: @Sendable (inout AdaptiveResourceSignals) -> Void
    ) {
        refreshState(reason: reason) { mutableState in
            mutate(&mutableState.signals)
        }
    }

    private func refreshState(
        reason: String,
        _ mutate: @Sendable (inout MutableState) -> Void
    ) {
        let transition: (old: AdaptiveResourceBudget, new: AdaptiveResourceBudget)? = state.withLock { mutableState in
            mutate(&mutableState)
            if let forcedMemoryStage {
                mutableState.signals.memoryPressureStage = forcedMemoryStage
            }
            if let forcedThermalState {
                mutableState.signals.thermalState = forcedThermalState
            }

            let now = ProcessInfo.processInfo.systemUptime
            let elapsedSeconds = max(
                0,
                now - mutableState.lastRecoveryUpdateUptime
            )
            mutableState.lastRecoveryUpdateUptime = now
            mutableState.recoveryState = AdaptiveResourceRecoveryPolicy.updatedState(
                mutableState.recoveryState,
                sampledLevel: AdaptiveResourceRecoveryPolicy.sampledLevel(
                    for: mutableState.signals
                ),
                elapsedSeconds: elapsedSeconds
            )
            mutableState.memoryRecoveryState = AdaptiveResourceRecoveryPolicy.updatedState(
                mutableState.memoryRecoveryState,
                sampledLevel: AdaptiveResourceRecoveryPolicy.sampledMemoryLevel(
                    for: mutableState.signals
                ),
                elapsedSeconds: elapsedSeconds
            )
            let effectiveSignals = AdaptiveResourceRecoveryPolicy.effectiveSignals(
                sampled: mutableState.signals,
                appliedLevel: mutableState.recoveryState.appliedLevel,
                appliedMemoryLevel: mutableState.memoryRecoveryState.appliedLevel
            )
            let candidateBudget = AdaptiveResourceBudgetPolicy.budget(
                for: effectiveSignals
            )
            let oldBudget = mutableState.budget
            let newBudget = AdaptiveCacheBudgetStabilityPolicy.stabilizedBudget(
                previous: oldBudget,
                candidate: candidateBudget
            )
            mutableState.budget = newBudget
            return oldBudget == newBudget ? nil : (oldBudget, newBudget)
        }
        guard let transition else { return }
        let cachePolicyChanged = AdaptiveCacheBudgetTransitionPolicy.isMaterial(
            old: transition.old,
            new: transition.new
        )
        if cachePolicyChanged {
            dispatchShedding(transition.new.cacheSheddingLevel)
        }
        if cachePolicyChanged {
            let oldBytes = transition.old.cacheBudgetBytes
            let newBytes = transition.new.cacheBudgetBytes
            DispatchQueue.main.async {
                NotificationCenter.default.post(
                    name: .taptionAdaptiveCacheBudgetDidChange,
                    object: nil,
                    userInfo: [
                        AdaptiveCacheBudgetNotificationKey.oldBytes: oldBytes,
                        AdaptiveCacheBudgetNotificationKey.newBytes: newBytes
                    ]
                )
            }
        }
        if transition.new.editorPresentationQuality != transition.old.editorPresentationQuality {
            DispatchQueue.main.async {
                NotificationCenter.default.post(
                    name: .taptionAdaptiveEditorPresentationQualityDidChange,
                    object: nil
                )
            }
        }
        let materialPolicyChanged =
            transition.old.analysisWorkerCount != transition.new.analysisWorkerCount
            || transition.old.analysisTaskPriority != transition.new.analysisTaskPriority
            || transition.old.cacheBudgetFraction != transition.new.cacheBudgetFraction
            || cachePolicyChanged
            || transition.old.cacheSheddingLevel != transition.new.cacheSheddingLevel
            || transition.old.editorPresentationQuality
                != transition.new.editorPresentationQuality
        if materialPolicyChanged {
            logBudget(reason: reason)
        }
    }

    private func logBudget(reason: String) {
        let snapshot = state.withLock {
            (
                signals: $0.signals,
                budget: $0.budget,
                recovery: $0.recoveryState,
                memoryRecovery: $0.memoryRecoveryState,
                interactionSourceCount: $0.interactionCriticalSources.count,
                suppressedInteractionToggles: $0.suppressedInteractionToggles
            )
        }
        // Budget transitions are infrequent. Capture the same raw memory
        // sample used by the periodic classifier so a future device package
        // can distinguish an actual kernel/application warning from a sampled
        // threshold transition without reconstructing it from nearby events.
        let resourceSample = PlaybackResourceSampler.memoryOnlySample()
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
                "cache_budget_bytes": .int(snapshot.budget.cacheBudgetBytes),
                "cache_shedding_level": .int(snapshot.budget.cacheSheddingLevel.rawValue),
                "device_performance_tier": .string(snapshot.signals.performanceTier.rawValue),
                "editor_presentation_tier": .string(
                    snapshot.budget.editorPresentationQuality.effectiveTier.rawValue
                ),
                "editor_render_scale": .double(
                    snapshot.budget.editorPresentationQuality.renderScale
                ),
                "timeline_lod_coalescing_multiplier": .double(
                    snapshot.budget.editorPresentationQuality.timelineLODCoalescingMultiplier
                ),
                "decorative_overlay_effects_enabled": .bool(
                    snapshot.budget.editorPresentationQuality.decorativeOverlayEffectsEnabled
                ),
                "shadow_opacity_multiplier": .double(
                    snapshot.budget.editorPresentationQuality.shadowOpacityMultiplier
                ),
                "waveform_resolution": .string(
                    snapshot.budget.editorPresentationQuality.preferredWaveformResolution.rawValue
                ),
                "preserves_maximum_refresh_rate": .bool(
                    snapshot.budget.editorPresentationQuality.preservesMaximumRefreshRate
                ),
                "memory_pressure_stage": .string(snapshot.signals.memoryPressureStage),
                "resource_transient_level": .int(snapshot.recovery.appliedLevel.rawValue),
                "nominal_recovery_seconds": .double(
                    snapshot.recovery.consecutiveNominalSeconds
                ),
                "memory_resource_transient_level": .int(
                    snapshot.memoryRecovery.appliedLevel.rawValue
                ),
                "memory_nominal_recovery_seconds": .double(
                    snapshot.memoryRecovery.consecutiveNominalSeconds
                ),
                "sampled_available_memory_bytes": .int(
                    snapshot.signals.sampledAvailableMemoryBytes
                ),
                "sampled_available_memory_ratio": .double(
                    resourceSample.availableMemoryRatio
                ),
                "sampled_process_resident_bytes": .int(
                    resourceSample.processRSSBytes
                ),
                "sampled_process_resident_ratio": .double(
                    resourceSample.processResidentRatio
                ),
                "sampled_memory_pressure_stage": .string(
                    resourceSample.pressureStage
                ),
                "thermal_state": .int(Int(snapshot.signals.thermalState.rawValue)),
                "low_power_mode": .bool(snapshot.signals.lowPowerModeEnabled),
                "interaction_critical": .bool(snapshot.signals.isInteractionCritical),
                "interaction_critical_source_count": .int(
                    snapshot.interactionSourceCount
                ),
                // Begin/end transitions the settle hold absorbed since the last
                // published interaction-critical change: the device log proves
                // the per-touch republish collapse without extra events.
                "interaction_critical_suppressed_toggles": .int(
                    snapshot.suppressedInteractionToggles
                ),
                "app_active": .bool(snapshot.signals.isAppActive),
                "continued_processing_active": .bool(snapshot.signals.isContinuedProcessingActive),
                "active_processor_count": .int(snapshot.signals.activeProcessorCount),
                "forced_stage": .bool(forcedMemoryStage != nil || forcedThermalState != nil)
            ]
        )
    }

}

extension Notification.Name {
    static let taptionAdaptiveEditorPresentationQualityDidChange = Notification.Name(
        "TaptionAdaptiveEditorPresentationQualityDidChange"
    )
    static let taptionAdaptiveCacheBudgetDidChange = Notification.Name(
        "TaptionAdaptiveCacheBudgetDidChange"
    )
}

nonisolated enum AdaptiveCacheBudgetNotificationKey {
    static let oldBytes = "old_cache_budget_bytes"
    static let newBytes = "new_cache_budget_bytes"
}
