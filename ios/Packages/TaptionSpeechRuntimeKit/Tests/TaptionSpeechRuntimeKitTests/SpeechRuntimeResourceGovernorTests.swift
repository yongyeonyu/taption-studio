import Testing
@testable import TaptionSpeechRuntimeKit

@Suite("Speech runtime resource governor")
struct SpeechRuntimeResourceGovernorTests {
    private let profile = SpeechRuntimePerformanceProfile(
        deviceTier: .high,
        transcriptionWorkerCount: 4,
        stagePublishMinimumInterval: 0.25,
        firstProofClipLimit: 60,
        firstStableWindowDuration: 2,
        keepsPlaybackLaneIndependent: true,
        batchesDraftSubtitlePublishes: true
    )

    @Test("Idle state preserves the base profile")
    func idle() {
        let decision = SpeechRuntimeResourceGovernor.decision(
            baseProfile: profile,
            state: state()
        )
        #expect(decision.policyID == "standard")
        #expect(decision.profile == profile)
        #expect(!decision.isThrottled)
    }

    @Test("Interactive work has priority over other throttle reasons")
    func interactivePriority() {
        let decision = SpeechRuntimeResourceGovernor.decision(
            baseProfile: profile,
            state: state(playbackActive: true, thermalState: .critical, memoryPressureStage: .critical)
        )
        #expect(decision.policyID == "interactive_throttle")
        #expect(decision.profile.transcriptionWorkerCount == 1)
        #expect(!decision.profile.batchesDraftSubtitlePublishes)
    }

    @Test("Thermal, low-power and memory states fail closed")
    func constrainedStates() {
        #expect(decision(thermalState: .critical).policyID == "thermal_throttle")
        // THM018 ladder: `.fair` and `.serious` keep the full profile.
        #expect(decision(thermalState: .fair).policyID == "standard")
        #expect(decision(thermalState: .serious).policyID == "standard")
        #expect(decision(lowPowerModeEnabled: true).policyID == "low_power_throttle")
        #expect(decision(memoryPressureStage: .warning).policyID == "memory_pressure_throttle")
    }

    private func decision(
        thermalState: SpeechRuntimeThermalState = .nominal,
        lowPowerModeEnabled: Bool = false,
        memoryPressureStage: SpeechRuntimeMemoryPressureStage = .normal
    ) -> SpeechRuntimeResourceDecision {
        SpeechRuntimeResourceGovernor.decision(
            baseProfile: profile,
            state: state(
                thermalState: thermalState,
                lowPowerModeEnabled: lowPowerModeEnabled,
                memoryPressureStage: memoryPressureStage
            )
        )
    }

    private func state(
        playbackActive: Bool = false,
        thermalState: SpeechRuntimeThermalState = .nominal,
        lowPowerModeEnabled: Bool = false,
        memoryPressureStage: SpeechRuntimeMemoryPressureStage = .normal
    ) -> SpeechRuntimeResourceState {
        SpeechRuntimeResourceState(
            playbackActive: playbackActive,
            editActive: false,
            interactionActive: false,
            thermalState: thermalState,
            lowPowerModeEnabled: lowPowerModeEnabled,
            memoryPressureStage: memoryPressureStage,
            prefersMaximumPerformance: false
        )
    }
}
