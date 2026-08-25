import Foundation
import TaptionVideoOutputKit
import Testing
@testable import Taption

struct ExportThermalThrottlePolicyTests {
    @Test func nominalProceedsAndCriticalPauses() {
        #expect(ExportThermalThrottlePolicy.decision(thermalState: .nominal, lowPowerModeEnabled: false) == .proceed)
        #expect(ExportThermalThrottlePolicy.decision(thermalState: .critical, lowPowerModeEnabled: false) == .pause)
    }

    @Test func seriousPacesTheLoop() {
        let decision = ExportThermalThrottlePolicy.decision(thermalState: .serious, lowPowerModeEnabled: false)
        #expect(decision == .slow(interFrameDelaySec: 0.05))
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
        #expect(ExportThermalThrottlePolicy.decision(thermalState: .critical, lowPowerModeEnabled: true) == .pause)
    }

    @Test func tuningOverridesDelays() {
        var tuning = ExportThermalThrottlePolicy.Tuning()
        tuning.seriousDelaySec = 0.2
        #expect(
            ExportThermalThrottlePolicy.decision(thermalState: .serious, lowPowerModeEnabled: false, tuning: tuning)
                == .slow(interFrameDelaySec: 0.2)
        )
    }

    @Test func invalidTuningFallsBackToSafePositiveDelays() {
        var tuning = ExportThermalThrottlePolicy.Tuning()
        tuning.seriousDelaySec = -.infinity
        tuning.lowPowerDelaySec = .nan
        #expect(
            ExportThermalThrottlePolicy.decision(
                thermalState: .serious,
                lowPowerModeEnabled: false,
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
