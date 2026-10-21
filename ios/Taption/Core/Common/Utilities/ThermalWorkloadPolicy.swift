import Foundation

/// Where a workload stands on the heat ladder (THM018).
///
/// Owner rule (2026-10-18): a thermal warning is not a reason to slow down.
/// Work keeps its full speed through `.fair` and `.serious`; only the truly
/// dangerous level, `.critical`, lowers performance — and even then the work
/// keeps running. Pausing is a last resort for degraded work that has not
/// cooled the device, and cancelling is reserved for operations that cannot
/// pause. Every thermal consumer in the app reads this ladder; none keeps a
/// private warning-level rule.
nonisolated enum ThermalWorkloadRung: Int, Comparable, Sendable {
    /// `.nominal`, `.fair`: nothing changes.
    case fullSpeed
    /// `.serious`: nothing changes for the work; a surface may show a notice.
    case fullSpeedWithNotice
    /// `.critical`: the workload's degradation knobs apply, the work continues.
    case degraded

    nonisolated static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// Every long-running owner that reacts to heat, so the ladder can be pinned
/// per workload and the degradation knob named for each one.
nonisolated enum ThermalWorkload: String, CaseIterable, Sendable {
    /// Queue item processing (recognition + cut analysis through the governor).
    case queueWorker
    /// WhisperKit recognition, passive prewarm, STT2/ensemble admission.
    case whisperRecognition
    /// Sealed cut-boundary analysis windows.
    case cutAnalysis
    /// Subtitle-only and burned video export render loops.
    case burnedExport
    /// Collection (smart-cut) video output runs.
    case collectionCutExport
    /// Editor presentation quality (render scale, waveform LOD, device tier).
    case editorPresentation
}

/// The knobs that `.degraded` turns for one workload. `nil` fields mean the
/// workload has no such knob; a workload with every field `nil` keeps full
/// speed even at `.critical` and relies on the last-resort escalation alone.
nonisolated struct ThermalWorkloadDegradation: Equatable, Sendable {
    /// Collapse the governor's analysis burst to one background worker.
    var collapsesToSingleBackgroundWorker = false
    /// Sleep inserted at every analysis checkpoint (0 = none).
    var checkpointDelayNanoseconds: UInt64 = 0
    /// Inter-frame delay the export render loops spend on a 50% duty cycle.
    var exportInterFrameDelaySeconds: Double = 0
    /// Lower the transient device/editor performance tier one step.
    var lowersPerformanceTier = false
    /// New heavy optional work (ensemble, STT2, prewarm, local LLM) waits.
    var refusesNewOptionalWork = false

    var isNoop: Bool { self == ThermalWorkloadDegradation() }
}

nonisolated enum ThermalWorkloadPolicy {
    // MARK: Ladder

    static func rung(for thermalState: ProcessInfo.ThermalState) -> ThermalWorkloadRung {
        switch thermalState {
        case .nominal, .fair:
            return .fullSpeed
        case .serious:
            return .fullSpeedWithNotice
        case .critical:
            return .degraded
        @unknown default:
            // A state Apple adds above `.critical` is at least as hot.
            return .degraded
        }
    }

    /// True only at `.critical`: the single level at which any throughput,
    /// quality or admission knob may move for heat.
    static func isDegraded(_ thermalState: ProcessInfo.ThermalState) -> Bool {
        rung(for: thermalState) == .degraded
    }

    /// A surface may tell the user the device is hot. It must not claim the
    /// work is slower unless `isDegraded` is also true.
    static func showsNotice(_ thermalState: ProcessInfo.ThermalState) -> Bool {
        rung(for: thermalState) >= .fullSpeedWithNotice
    }

    /// Admission gate for optional heavy work (STT2, ensemble, prewarm, local
    /// LLM translation, maximum-performance cut analysis). Low power, memory
    /// and battery gates stay with their owners; only the heat axis lives here.
    static func admitsNewOptionalWork(_ thermalState: ProcessInfo.ThermalState) -> Bool {
        !isDegraded(thermalState)
    }

    // MARK: Degradation knobs

    /// Checkpoint sleep for non-real-time analysis at `.critical`. Below that
    /// the checkpoint only yields to interaction and cancellation.
    static let criticalCheckpointDelayNanoseconds: UInt64 = 250_000_000
    /// Export loops spend this delay once per `2 × delay` of wall time at
    /// `.critical` (the existing 50% duty cycle, moved up from `.serious`).
    static let criticalExportInterFrameDelaySeconds: Double = 0.05

    static func degradation(
        for workload: ThermalWorkload,
        thermalState: ProcessInfo.ThermalState
    ) -> ThermalWorkloadDegradation {
        guard isDegraded(thermalState) else { return ThermalWorkloadDegradation() }
        var degradation = ThermalWorkloadDegradation()
        switch workload {
        case .queueWorker:
            degradation.collapsesToSingleBackgroundWorker = true
            degradation.checkpointDelayNanoseconds = criticalCheckpointDelayNanoseconds
            degradation.refusesNewOptionalWork = true
        case .whisperRecognition:
            degradation.collapsesToSingleBackgroundWorker = true
            degradation.checkpointDelayNanoseconds = criticalCheckpointDelayNanoseconds
            degradation.refusesNewOptionalWork = true
        case .cutAnalysis:
            degradation.collapsesToSingleBackgroundWorker = true
            degradation.checkpointDelayNanoseconds = criticalCheckpointDelayNanoseconds
            degradation.refusesNewOptionalWork = true
        case .burnedExport:
            degradation.exportInterFrameDelaySeconds = criticalExportInterFrameDelaySeconds
        case .collectionCutExport:
            // The smart-cut output path has no inner pacing knob yet; it keeps
            // running and relies on the cancel escalation below.
            break
        case .editorPresentation:
            degradation.lowersPerformanceTier = true
        }
        return degradation
    }

    static func checkpointDelayNanoseconds(for thermalState: ProcessInfo.ThermalState) -> UInt64 {
        degradation(for: .cutAnalysis, thermalState: thermalState).checkpointDelayNanoseconds
    }

    // MARK: Last resort

    /// Degraded work that has stayed at `.critical` this long has not cooled
    /// the device; owners that can pause do so (and resume on their own once
    /// the state drops below `.critical`).
    static let criticalPauseEscalationSeconds: TimeInterval = 90
    /// Owners that cannot pause (collection output runs) cancel safely after
    /// this much continuous `.critical`; their results and journals survive.
    static let criticalCancelEscalationSeconds: TimeInterval = 300

    static func shouldPause(
        thermalState: ProcessInfo.ThermalState,
        criticalElapsedSeconds: TimeInterval
    ) -> Bool {
        isDegraded(thermalState)
            && criticalElapsedSeconds.isFinite
            && criticalElapsedSeconds >= criticalPauseEscalationSeconds
    }

    static func shouldCancel(
        thermalState: ProcessInfo.ThermalState,
        criticalElapsedSeconds: TimeInterval
    ) -> Bool {
        isDegraded(thermalState)
            && criticalElapsedSeconds.isFinite
            && criticalElapsedSeconds >= criticalCancelEscalationSeconds
    }

    /// Paused work resumes as soon as the device leaves `.critical`.
    static func canResumeFromPause(_ thermalState: ProcessInfo.ThermalState) -> Bool {
        !isDegraded(thermalState)
    }
}

/// Last-resort cancel for an operation that cannot pause (collection output
/// runs). `.critical` alone does nothing; the owner is cancelled only when the
/// device has stayed critical for `ThermalWorkloadPolicy.criticalCancelEscalationSeconds`.
@MainActor
final class ThermalCancelEscalation {
    var onCancel: (@MainActor () -> Void)?
    var escalationSeconds: TimeInterval = ThermalWorkloadPolicy.criticalCancelEscalationSeconds
    private let now: () -> TimeInterval
    private var escalationTask: Task<Void, Never>?
    private(set) var criticalSince: TimeInterval?

    init(now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.now = now
    }

    func handle(_ thermalState: ProcessInfo.ThermalState) {
        guard ThermalWorkloadPolicy.isDegraded(thermalState) else {
            escalationTask?.cancel()
            escalationTask = nil
            criticalSince = nil
            return
        }
        guard criticalSince == nil else { return }
        criticalSince = now()
        let delay = escalationSeconds
        escalationTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(max(0, delay) * 1_000_000_000))
            guard !Task.isCancelled, let self else { return }
            self.escalateIfStillCritical(ProcessInfo.processInfo.thermalState)
        }
    }

    /// Re-arm from the current state when work starts: a run that begins while
    /// the device is already `.critical` receives no state-change notification.
    func armForNewRun(_ thermalState: ProcessInfo.ThermalState) {
        escalationTask?.cancel()
        escalationTask = nil
        criticalSince = nil
        handle(thermalState)
    }

    /// Separated so tests can drive the escalation without waiting.
    func escalateIfStillCritical(_ thermalState: ProcessInfo.ThermalState) {
        escalationTask = nil
        guard let since = criticalSince else { return }
        guard ThermalWorkloadPolicy.isDegraded(thermalState),
              now() - since >= escalationSeconds else { return }
        onCancel?()
    }
}
