import Foundation
import TaptionVideoOutputKit

/// Duty-cycled thermal pacing shared by the overlay and burned export loops.
///
/// The policy delay is a *sleep budget per evaluation window*, not a per-frame
/// penalty: it is spent at most once per `delay * 2` of wall time (sleep for the
/// delay, work for the delay), which holds a 50% duty cycle without turning a
/// 60 fps source into 15 fps of progress. A `.pause` decision is the caller's to
/// wait out so it keeps its own cancellation teardown and activity reporting.
nonisolated struct ExportThermalPacer {
    private var pendingDelay: TimeInterval = 0
    private var nextEvaluationAt: TimeInterval
    /// THM018: when the device entered a degraded state; the policy pauses only
    /// after the loop has stayed critical for its escalation window.
    private var criticalSince: TimeInterval?

    init(startingAt now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        nextEvaluationAt = now
    }

    /// Evaluates the policy when a window is due and returns the decision, or
    /// `nil` between windows. `.proceed` and `.slow` update the pacer's state;
    /// on `.pause` the caller waits and then calls `resumedFromPause`.
    mutating func evaluateIfDue(
        at now: TimeInterval,
        thermalState: () -> ProcessInfo.ThermalState = {
            AdaptiveResourceGovernor.shared.currentThermalState
        },
        lowPowerModeEnabled: () -> Bool = { ProcessInfo.processInfo.isLowPowerModeEnabled }
    ) -> ExportThermalThrottleDecision? {
        guard now >= nextEvaluationAt else { return nil }
        let state = thermalState()
        if ThermalWorkloadPolicy.isDegraded(state) {
            if criticalSince == nil { criticalSince = now }
        } else {
            criticalSince = nil
        }
        let decision = ExportThermalThrottlePolicy.decision(
            thermalState: state,
            lowPowerModeEnabled: lowPowerModeEnabled(),
            criticalElapsedSeconds: criticalSince.map { now - $0 } ?? 0
        )
        switch decision {
        case .proceed:
            pendingDelay = 0
            nextEvaluationAt = now + SubtitleVideoExportRenderer.thermalReevaluationInterval(for: decision)
        case .slow(let interFrameDelaySec):
            pendingDelay = interFrameDelaySec
            nextEvaluationAt = now + SubtitleVideoExportRenderer.thermalReevaluationInterval(for: decision)
        case .pause:
            pendingDelay = 0
        }
        return decision
    }

    /// Restarts the window after the caller waited out a `.pause`.
    mutating func resumedFromPause(
        at now: TimeInterval,
        after decision: ExportThermalThrottleDecision
    ) {
        criticalSince = nil
        nextEvaluationAt = now + SubtitleVideoExportRenderer.thermalReevaluationInterval(for: decision)
    }

    /// The sleep owed for the current window, spent at most once.
    mutating func takePendingDelay() -> TimeInterval {
        defer { pendingDelay = 0 }
        return pendingDelay
    }
}
