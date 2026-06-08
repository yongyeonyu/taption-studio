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
        #expect(profile.preferredForwardBufferDuration == 0.35)
        #expect(profile.deferredMetadataLoadDelayNanoseconds == 120_000_000)
        #expect(profile.deferredWaveformLoadDelayNanoseconds == 180_000_000)
        #expect(profile.waveformExtractionPointsPerSecond == 48)
        #expect(profile.waveformExtractionFrameStride == 4)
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
        #expect(profile.preferredPreviewMaximumResolution == CGSize(width: 1920, height: 1080))
        #expect(profile.preferredWaveformResolution == .high)
        #expect(profile.preferredForwardBufferDuration == 0.0)
        #expect(profile.deferredMetadataLoadDelayNanoseconds == 0)
        #expect(profile.deferredWaveformLoadDelayNanoseconds == 0)
        #expect(profile.waveformExtractionPointsPerSecond == 120)
        #expect(profile.waveformExtractionFrameStride == 1)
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
