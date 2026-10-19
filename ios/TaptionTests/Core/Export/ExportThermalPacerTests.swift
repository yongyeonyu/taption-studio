import Foundation
import Testing
import TaptionVideoOutputKit
@testable import Taption

/// The pacer owns the window bookkeeping both export loops used to copy: the
/// policy delay is owed once per window and the next evaluation waits two
/// delays, so a hot device keeps a 50% duty cycle instead of a per-frame sleep.
struct ExportThermalPacerTests {
    @Test func nominalDeviceProceedsAndReevaluatesOnTheFixedInterval() {
        var pacer = ExportThermalPacer(startingAt: 100)

        let decision = pacer.evaluateIfDue(
            at: 100,
            thermalState: { .nominal },
            lowPowerModeEnabled: { false }
        )

        #expect(decision == .proceed)
        #expect(pacer.takePendingDelay() == 0)
        #expect(pacer.evaluateIfDue(
            at: 100 + SubtitleVideoExportRenderer.thermalEvaluationIntervalSeconds - 0.01,
            thermalState: { .critical },
            lowPowerModeEnabled: { false }
        ) == nil)
    }

    @Test func slowDecisionOwesItsDelayOnceAndSkipsTheNextTwoDelays() {
        var pacer = ExportThermalPacer(startingAt: 0)

        let decision = pacer.evaluateIfDue(
            at: 10,
            thermalState: { .critical },
            lowPowerModeEnabled: { false }
        )

        guard case .slow(let delay) = decision else {
            Issue.record("critical heat must pace the loop, got \(String(describing: decision))")
            return
        }
        #expect(pacer.takePendingDelay() == delay)
        #expect(pacer.takePendingDelay() == 0)
        #expect(pacer.evaluateIfDue(
            at: 10 + delay * 2 - 0.001,
            thermalState: { .critical },
            lowPowerModeEnabled: { false }
        ) == nil)
        #expect(pacer.evaluateIfDue(
            at: 10 + delay * 2,
            thermalState: { .critical },
            lowPowerModeEnabled: { false }
        ) != nil)
    }

    @Test func lowPowerModeAloneSlowsAnOtherwiseNominalDevice() {
        var pacer = ExportThermalPacer(startingAt: 0)

        let decision = pacer.evaluateIfDue(
            at: 0,
            thermalState: { .nominal },
            lowPowerModeEnabled: { true }
        )

        guard case .slow = decision else {
            Issue.record("low power mode must slow the loop, got \(String(describing: decision))")
            return
        }
        #expect(pacer.takePendingDelay() > 0)
    }

    @Test func criticalStretchPausesAndResumeStartsAFreshWindow() {
        let tuning = ExportThermalThrottlePolicy.Tuning()
        var pacer = ExportThermalPacer(startingAt: 0)
        var now: TimeInterval = 1
        var decision = pacer.evaluateIfDue(
            at: now,
            thermalState: { .critical },
            lowPowerModeEnabled: { false }
        )
        guard case .slow = decision else {
            Issue.record("first critical sample must pace, got \(String(describing: decision))")
            return
        }

        now += tuning.pauseAfterCriticalSeconds
        decision = pacer.evaluateIfDue(
            at: now,
            thermalState: { .critical },
            lowPowerModeEnabled: { false }
        )
        #expect(decision == .pause)
        #expect(pacer.takePendingDelay() == 0)

        pacer.resumedFromPause(at: now + 5, after: .pause)
        #expect(pacer.evaluateIfDue(
            at: now + 5,
            thermalState: { .critical },
            lowPowerModeEnabled: { false }
        ) == nil)
        let afterResume = pacer.evaluateIfDue(
            at: now + 5 + SubtitleVideoExportRenderer.thermalEvaluationIntervalSeconds,
            thermalState: { .critical },
            lowPowerModeEnabled: { false }
        )
        guard case .slow = afterResume else {
            Issue.record("a resumed loop restarts its critical clock, got \(String(describing: afterResume))")
            return
        }
    }

    @Test func coolingBelowCriticalClearsTheEscalationClock() {
        let tuning = ExportThermalThrottlePolicy.Tuning()
        var pacer = ExportThermalPacer(startingAt: 0)
        _ = pacer.evaluateIfDue(at: 0, thermalState: { .critical }, lowPowerModeEnabled: { false })
        _ = pacer.evaluateIfDue(at: 100, thermalState: { .nominal }, lowPowerModeEnabled: { false })

        let decision = pacer.evaluateIfDue(
            at: 100 + tuning.pauseAfterCriticalSeconds,
            thermalState: { .critical },
            lowPowerModeEnabled: { false }
        )

        guard case .slow = decision else {
            Issue.record("cooling must reset the pause clock, got \(String(describing: decision))")
            return
        }
    }
}
