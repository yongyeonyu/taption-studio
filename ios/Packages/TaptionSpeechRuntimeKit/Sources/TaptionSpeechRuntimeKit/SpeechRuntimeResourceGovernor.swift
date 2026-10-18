import Foundation

public enum SpeechRuntimePerformanceTier: String, Codable, CaseIterable, Sendable {
    case low
    case medium
    case high
}
public enum SpeechRuntimeThermalState: String, Codable, CaseIterable, Sendable {
    case nominal
    case fair
    case serious
    case critical
}

public enum SpeechRuntimeMemoryPressureStage: String, Codable, CaseIterable, Sendable {
    case normal
    case warning
    case critical
}

public struct SpeechRuntimePerformanceProfile: Equatable, Sendable {
    public let deviceTier: SpeechRuntimePerformanceTier
    public let transcriptionWorkerCount: Int
    public let stagePublishMinimumInterval: TimeInterval
    public let firstProofClipLimit: TimeInterval
    public let firstStableWindowDuration: TimeInterval
    public let keepsPlaybackLaneIndependent: Bool
    public let batchesDraftSubtitlePublishes: Bool

    public init(
        deviceTier: SpeechRuntimePerformanceTier,
        transcriptionWorkerCount: Int,
        stagePublishMinimumInterval: TimeInterval,
        firstProofClipLimit: TimeInterval,
        firstStableWindowDuration: TimeInterval,
        keepsPlaybackLaneIndependent: Bool,
        batchesDraftSubtitlePublishes: Bool
    ) {
        self.deviceTier = deviceTier
        self.transcriptionWorkerCount = transcriptionWorkerCount
        self.stagePublishMinimumInterval = stagePublishMinimumInterval
        self.firstProofClipLimit = firstProofClipLimit
        self.firstStableWindowDuration = firstStableWindowDuration
        self.keepsPlaybackLaneIndependent = keepsPlaybackLaneIndependent
        self.batchesDraftSubtitlePublishes = batchesDraftSubtitlePublishes
    }

    public func throttledForInteractiveWork() -> Self {
        Self(
            deviceTier: deviceTier,
            transcriptionWorkerCount: 1,
            stagePublishMinimumInterval: max(stagePublishMinimumInterval, 0.45),
            firstProofClipLimit: firstProofClipLimit,
            firstStableWindowDuration: firstStableWindowDuration,
            keepsPlaybackLaneIndependent: keepsPlaybackLaneIndependent,
            batchesDraftSubtitlePublishes: false
        )
    }
}

public struct SpeechRuntimeResourceState: Equatable, Sendable {
    public let playbackActive: Bool
    public let editActive: Bool
    public let interactionActive: Bool
    public let thermalState: SpeechRuntimeThermalState
    public let lowPowerModeEnabled: Bool
    public let memoryPressureStage: SpeechRuntimeMemoryPressureStage
    public let prefersMaximumPerformance: Bool

    public init(
        playbackActive: Bool,
        editActive: Bool,
        interactionActive: Bool,
        thermalState: SpeechRuntimeThermalState,
        lowPowerModeEnabled: Bool,
        memoryPressureStage: SpeechRuntimeMemoryPressureStage,
        prefersMaximumPerformance: Bool
    ) {
        self.playbackActive = playbackActive
        self.editActive = editActive
        self.interactionActive = interactionActive
        self.thermalState = thermalState
        self.lowPowerModeEnabled = lowPowerModeEnabled
        self.memoryPressureStage = memoryPressureStage
        self.prefersMaximumPerformance = prefersMaximumPerformance
    }
}

public struct SpeechRuntimeResourceDecision: Equatable, Sendable {
    public let profile: SpeechRuntimePerformanceProfile
    public let policyID: String
    public let isThrottled: Bool

    public init(profile: SpeechRuntimePerformanceProfile, policyID: String, isThrottled: Bool) {
        self.profile = profile
        self.policyID = policyID
        self.isThrottled = isThrottled
    }
}

public enum SpeechRuntimeResourceGovernor {
    public static func decision(
        baseProfile: SpeechRuntimePerformanceProfile,
        state: SpeechRuntimeResourceState
    ) -> SpeechRuntimeResourceDecision {
        let interactive = state.editActive || state.interactionActive || state.playbackActive
        // THM018 heat ladder: only `.critical` throttles recognition; `.fair`
        // and `.serious` keep the full profile.
        let thermal = state.thermalState == .critical
        let lowPower = state.lowPowerModeEnabled
        let memory = state.memoryPressureStage != .normal
        let shouldThrottle = interactive || thermal || lowPower || memory

        if state.prefersMaximumPerformance && !shouldThrottle {
            return SpeechRuntimeResourceDecision(
                profile: baseProfile,
                policyID: "foreground_concurrent_max",
                isThrottled: false
            )
        }
        guard shouldThrottle else {
            return SpeechRuntimeResourceDecision(
                profile: baseProfile,
                policyID: "standard",
                isThrottled: false
            )
        }
        return SpeechRuntimeResourceDecision(
            profile: baseProfile.throttledForInteractiveWork(),
            policyID: policyID(interactive: interactive, thermal: thermal, lowPower: lowPower, memory: memory),
            isThrottled: true
        )
    }

    private static func policyID(
        interactive: Bool,
        thermal: Bool,
        lowPower: Bool,
        memory: Bool
    ) -> String {
        if interactive { return "interactive_throttle" }
        if thermal { return "thermal_throttle" }
        if lowPower { return "low_power_throttle" }
        if memory { return "memory_pressure_throttle" }
        return "standard"
    }
}
