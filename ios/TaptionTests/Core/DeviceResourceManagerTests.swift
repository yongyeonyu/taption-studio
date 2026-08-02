import Testing
import UIKit
@testable import Taption

struct DeviceResourceManagerTests {
    @Test func lowTierProfilePrefersSmallerPreviewAndWaveformSettings() {
        let profile = DeviceResourceManager.currentProfile(
            processInfo: StubProcessInfo(
                physicalMemory: 3_000_000_000,
                processorCount: 6,
                activeProcessorCount: 3,
                lowPowerModeEnabled: false,
                thermalState: .nominal
            ),
            device: StubDevice(idiom: .phone, systemVersion: "18.0")
        )

        #expect(profile.performanceTier == .low)
        #expect(profile.preferredPreviewMaximumResolution == CGSize(width: 960, height: 540))
        #expect(profile.preferredWaveformResolution == .low)
        #expect(profile.preferredForwardBufferDuration == 0.45)
        #expect(profile.deferredMetadataLoadDelayNanoseconds == 120_000_000)
        #expect(profile.deferredWaveformLoadDelayNanoseconds == 180_000_000)
        #expect(profile.waveformExtractionPointsPerSecond == 48)
        #expect(profile.waveformExtractionFrameStride == 4)
    }

    @Test func lowMemoryPhoneRecognitionAVPlayerPeakGuardCapsPlaybackAndSTTWork() {
        let profile = DeviceResourceManager.currentProfile(
            processInfo: StubProcessInfo(
                physicalMemory: 3_000_000_000,
                processorCount: 6,
                activeProcessorCount: 3,
                lowPowerModeEnabled: true,
                thermalState: .serious
            ),
            device: StubDevice(idiom: .phone, systemVersion: "18.0")
        )
        let recognitionProfile = WhisperRecognitionPerformanceProfile.firstProof(for: profile)

        #expect(profile.idiom == .phone)
        #expect(profile.performanceTier == .low)
        #expect(profile.preferredPreviewMaximumResolution == CGSize(width: 960, height: 540))
        #expect(profile.preferredForwardBufferDuration <= 0.45)
        #expect(profile.deferredMetadataLoadDelayNanoseconds >= 120_000_000)
        #expect(profile.deferredWaveformLoadDelayNanoseconds >= 180_000_000)
        #expect(recognitionProfile.transcriptionWorkerCount == 1)
        #expect(recognitionProfile.stagePublishMinimumInterval >= 0.5)
        #expect(recognitionProfile.firstStableWindowDuration >= 8)
        #expect(recognitionProfile.keepsPlaybackLaneIndependent)
        #expect(recognitionProfile.batchesDraftSubtitlePublishes)
    }

    @Test func highTierPadProfilePrefersLargerPreviewAndHighWaveformSettings() {
        let profile = DeviceResourceManager.currentProfile(
            processInfo: StubProcessInfo(
                physicalMemory: 12_000_000_000,
                processorCount: 10,
                activeProcessorCount: 8,
                lowPowerModeEnabled: false,
                thermalState: .nominal
            ),
            device: StubDevice(idiom: .pad, systemVersion: "18.0")
        )

        #expect(profile.performanceTier == .high)
        #expect(profile.hardwarePerformanceTier == .high)
        #expect(profile.preferredPreviewMaximumResolution == .zero)
        #expect(profile.preferredWaveformResolution == .high)
        #expect(profile.preferredForwardBufferDuration == 0.45)
        #expect(profile.deferredMetadataLoadDelayNanoseconds == 0)
        #expect(profile.deferredWaveformLoadDelayNanoseconds == 0)
        #expect(profile.waveformExtractionPointsPerSecond == 96)
        #expect(profile.waveformExtractionFrameStride == 2)
    }

    @Test func transientLaunchStressDoesNotEraseHighTierHardwareBaseline() {
        let profile = DeviceResourceManager.currentProfile(
            processInfo: StubProcessInfo(
                physicalMemory: 12_000_000_000,
                processorCount: 10,
                activeProcessorCount: 8,
                lowPowerModeEnabled: true,
                thermalState: .serious
            ),
            device: StubDevice(idiom: .pad, systemVersion: "18.0")
        )

        #expect(profile.performanceTier == .medium)
        #expect(profile.hardwarePerformanceTier == .high)
        #expect(profile.preferredPreviewMaximumResolution == CGSize(width: 1280, height: 720))
    }

    @Test func videoPreviewPolicyStartsWaveformImmediatelyAndKeepsVADTierDelay() {
        let lowProfile = DeviceResourceManager.currentProfile(
            processInfo: StubProcessInfo(
                physicalMemory: 3_000_000_000,
                processorCount: 6,
                activeProcessorCount: 3,
                lowPowerModeEnabled: false,
                thermalState: .nominal
            ),
            device: StubDevice(idiom: .phone, systemVersion: "18.0")
        )
        let highProfile = DeviceResourceManager.currentProfile(
            processInfo: StubProcessInfo(
                physicalMemory: 12_000_000_000,
                processorCount: 10,
                activeProcessorCount: 8,
                lowPowerModeEnabled: false,
                thermalState: .nominal
            ),
            device: StubDevice(idiom: .pad, systemVersion: "18.0")
        )

        #expect(VideoPreviewPerformancePolicy.deferredMetadataLoadDelayNanoseconds(for: lowProfile) == 120_000_000)
        #expect(VideoPreviewPerformancePolicy.deferredWaveformLoadDelayNanoseconds(for: lowProfile) == 0)
        #expect(VideoPreviewPerformancePolicy.deferredWaveformSpeechRegionLoadDelayNanoseconds(for: lowProfile) == 1_800_000_000)
        #expect(VideoPreviewPerformancePolicy.deferredMetadataLoadDelayNanoseconds(for: highProfile) == 0)
        #expect(VideoPreviewPerformancePolicy.deferredWaveformLoadDelayNanoseconds(for: highProfile) == 0)
        #expect(VideoPreviewPerformancePolicy.deferredWaveformSpeechRegionLoadDelayNanoseconds(for: highProfile) == 1_200_000_000)
    }

    @Test func projectOpenWaveformWaitsForPlayerButFailsOpenAfterBoundedTimeout() {
        #expect(
            ProjectOpenWaveformGatePolicy.postPlayerReadySettleNanoseconds
                >= 1_500_000_000
        )
        #expect(
            ProjectOpenWaveformGatePolicy.interactionIdleSettleNanoseconds
                >= 750_000_000
        )
        #expect(ProjectOpenWaveformGatePolicy.releaseReason(
            status: .waitingForPlayer,
            elapsedNanoseconds: ProjectOpenWaveformGatePolicy.maximumWaitNanoseconds - 1
        ) == nil)
        #expect(ProjectOpenWaveformGatePolicy.releaseReason(
            status: .playerReady,
            elapsedNanoseconds: 0
        ) == "player_ready")
        #expect(ProjectOpenWaveformGatePolicy.releaseReason(
            status: .playerFailed,
            elapsedNanoseconds: 0
        ) == "player_failed")
        #expect(ProjectOpenWaveformGatePolicy.releaseReason(
            status: .playerUnavailable,
            elapsedNanoseconds: 0
        ) == "player_unavailable")
        #expect(ProjectOpenWaveformGatePolicy.releaseReason(
            status: .waitingForPlayer,
            elapsedNanoseconds: ProjectOpenWaveformGatePolicy.maximumWaitNanoseconds
        ) == "player_ready_timeout")
    }

    @Test func allCurrentFeatureFlagsStaySupportedOnCurrentDeploymentTarget() {
        let profile = DeviceResourceManager.currentProfile(
            processInfo: StubProcessInfo(
                physicalMemory: 3_000_000_000,
                processorCount: 4,
                activeProcessorCount: 4,
                lowPowerModeEnabled: true,
                thermalState: .serious
            ),
            device: StubDevice(idiom: .pad, systemVersion: "18.0")
        )

        for feature in TaptionCompatibilityFeature.allCases {
            let compatibility = DeviceResourceManager.compatibility(for: feature, profile: profile)
            #expect(compatibility.isSupported == true)
        }
    }
}

private struct StubProcessInfo: DeviceResourceProcessInfo {
    let physicalMemory: UInt64
    let processorCount: Int
    let activeProcessorCount: Int
    let lowPowerModeEnabled: Bool
    let thermalState: ProcessInfo.ThermalState
}

private struct StubDevice: DeviceResourceDevice {
    let idiom: UIUserInterfaceIdiom
    let systemVersion: String
}
