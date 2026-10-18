import Foundation
import TaptionVideoOutputKit
import Testing
@testable import Taption

struct ExportThermalThrottlePolicyTests {
    @Test func nominalFairAndSeriousProceedAtFullSpeed() {
        // THM018 (owner rule 2026-10-18): a warning does not slow the export.
        for state in [ProcessInfo.ThermalState.nominal, .fair, .serious] {
            #expect(ExportThermalThrottlePolicy.decision(thermalState: state, lowPowerModeEnabled: false) == .proceed)
        }
    }

    @Test func criticalPacesTheLoopAndKeepsRunning() {
        let decision = ExportThermalThrottlePolicy.decision(thermalState: .critical, lowPowerModeEnabled: false)
        #expect(decision == .slow(interFrameDelaySec: 0.05))
        #expect(ExportThermalThrottlePolicy.decision(
            thermalState: .critical, lowPowerModeEnabled: false, criticalElapsedSeconds: 89.9
        ) == .slow(interFrameDelaySec: 0.05))
    }

    @Test func sustainedCriticalPausesAsTheLastResort() {
        #expect(ExportThermalThrottlePolicy.decision(
            thermalState: .critical, lowPowerModeEnabled: false, criticalElapsedSeconds: 90
        ) == .pause)
        // Time spent critical never pauses a loop that has since cooled.
        #expect(ExportThermalThrottlePolicy.decision(
            thermalState: .serious, lowPowerModeEnabled: false, criticalElapsedSeconds: 600
        ) == .proceed)
        #expect(ExportThermalThrottlePolicy.decision(
            thermalState: .critical, lowPowerModeEnabled: false, criticalElapsedSeconds: .infinity
        ) == .slow(interFrameDelaySec: 0.05))
    }

    @Test func lowPowerPacesEvenWhenCool() {
        #expect(
            ExportThermalThrottlePolicy.decision(thermalState: .nominal, lowPowerModeEnabled: true)
                == .slow(interFrameDelaySec: 0.02)
        )
        #expect(
            ExportThermalThrottlePolicy.decision(thermalState: .fair, lowPowerModeEnabled: true)
                == .slow(interFrameDelaySec: 0.02)
        )
    }

    @Test func criticalWinsOverLowPower() {
        #expect(ExportThermalThrottlePolicy.decision(thermalState: .critical, lowPowerModeEnabled: true)
            == .slow(interFrameDelaySec: 0.05))
        #expect(ExportThermalThrottlePolicy.decision(
            thermalState: .critical, lowPowerModeEnabled: true, criticalElapsedSeconds: 90
        ) == .pause)
    }

    @Test func tuningOverridesDelays() {
        var tuning = ExportThermalThrottlePolicy.Tuning()
        tuning.criticalDelaySec = 0.2
        tuning.pauseAfterCriticalSeconds = 5
        #expect(
            ExportThermalThrottlePolicy.decision(thermalState: .critical, lowPowerModeEnabled: false, tuning: tuning)
                == .slow(interFrameDelaySec: 0.2)
        )
        #expect(
            ExportThermalThrottlePolicy.decision(
                thermalState: .critical, lowPowerModeEnabled: false, criticalElapsedSeconds: 5, tuning: tuning
            ) == .pause
        )
    }

    @Test func invalidTuningFallsBackToSafePositiveDelays() {
        var tuning = ExportThermalThrottlePolicy.Tuning()
        tuning.criticalDelaySec = -.infinity
        tuning.lowPowerDelaySec = .nan
        tuning.pauseAfterCriticalSeconds = -1
        #expect(
            ExportThermalThrottlePolicy.decision(
                thermalState: .critical,
                lowPowerModeEnabled: false,
                tuning: tuning
            ) == .slow(interFrameDelaySec: 0.05)
        )
        #expect(
            ExportThermalThrottlePolicy.decision(
                thermalState: .critical,
                lowPowerModeEnabled: false,
                criticalElapsedSeconds: 89,
                tuning: tuning
            ) == .slow(interFrameDelaySec: 0.05)
        )
        #expect(
            ExportThermalThrottlePolicy.decision(
                thermalState: .nominal,
                lowPowerModeEnabled: true,
                tuning: tuning
            ) == .slow(interFrameDelaySec: 0.02)
        )
    }

    @Test func resumeGateBlocksOnlyCritical() {
        #expect(!ExportThermalThrottlePolicy.canResumeFromPause(thermalState: .critical))
        #expect(ExportThermalThrottlePolicy.canResumeFromPause(thermalState: .serious))
        #expect(ExportThermalThrottlePolicy.canResumeFromPause(thermalState: .nominal))
    }

    @Test func sampleEveryGatesEvaluation() {
        #expect(ExportThermalThrottlePolicy.shouldEvaluate(frameIndex: 0, sampleEvery: 10))
        #expect(!ExportThermalThrottlePolicy.shouldEvaluate(frameIndex: 3, sampleEvery: 10))
        #expect(ExportThermalThrottlePolicy.shouldEvaluate(frameIndex: 20, sampleEvery: 10))
        // sampleEvery <= 1 always evaluates.
        #expect(ExportThermalThrottlePolicy.shouldEvaluate(frameIndex: 7, sampleEvery: 1))
    }
}
