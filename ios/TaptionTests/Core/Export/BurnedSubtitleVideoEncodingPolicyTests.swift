import AVFoundation
import Testing
@testable import Taption

struct BurnedSubtitleVideoEncodingPolicyTests {
    @Test func hevcHdrSourcePrefersHevcHardwarePresets() {
        let sourceProfile = BurnedSubtitleVideoSourceProfile(
            codec: "HEVC / H.265",
            bitrate: 24_000_000,
            colorPrimaries: "BT.2020",
            transferFunction: "PQ",
            hdrSummary: "HDR",
            resolutionWidth: 3840,
            resolutionHeight: 2160,
            fps: 59.94
        )
        let deviceProfile = BurnedSubtitleVideoEncodingPolicy.makeDeviceProfile(
            processorCount: 8,
            physicalMemoryBytes: 8_000_000_000,
            lowPowerModeEnabled: false,
            thermalStateRawValue: 0
        )

        let policy = BurnedSubtitleVideoEncodingPolicy.sessionPolicy(
            sourceProfile: sourceProfile,
            deviceProfile: deviceProfile,
            outputFormat: .mov,
            renderWidth: 3840,
            renderHeight: 2160
        )

        #expect(policy.presetCandidates.contains(AVAssetExportPresetHEVCHighestQuality))
        #expect(policy.allowsMultiPass)
    }

    @Test func safeDeviceProfileDisablesMultiPass() {
        let sourceProfile = BurnedSubtitleVideoSourceProfile(
            codec: "H.264",
            bitrate: 8_000_000,
            colorPrimaries: "BT.709",
            transferFunction: "BT.709",
            hdrSummary: nil,
            resolutionWidth: 1920,
            resolutionHeight: 1080,
            fps: 29.97
        )
        let deviceProfile = BurnedSubtitleVideoEncodingPolicy.makeDeviceProfile(
            processorCount: 4,
            physicalMemoryBytes: 2_000_000_000,
            lowPowerModeEnabled: true,
            thermalStateRawValue: 2
        )

        let policy = BurnedSubtitleVideoEncodingPolicy.sessionPolicy(
            sourceProfile: sourceProfile,
            deviceProfile: deviceProfile,
            outputFormat: .mp4,
            renderWidth: 1920,
            renderHeight: 1080
        )

        #expect(deviceProfile.tierLabel == "safe")
        #expect(policy.allowsMultiPass == false)
        #expect(policy.progressPollNanoseconds >= 140_000_000)
    }

    @Test func av1SourceUsesHevcOnlyExportPolicyWithoutExportCompatibilityProxy() {
        let sourceProfile = BurnedSubtitleVideoSourceProfile(
            codec: "AV1",
            bitrate: 12_000_000,
            colorPrimaries: "BT.709",
            transferFunction: "BT.709",
            hdrSummary: nil,
            resolutionWidth: 1920,
            resolutionHeight: 1080,
            fps: 30
        )
        let deviceProfile = BurnedSubtitleVideoEncodingPolicy.makeDeviceProfile(
            processorCount: 8,
            physicalMemoryBytes: 8_000_000_000,
            lowPowerModeEnabled: false,
            thermalStateRawValue: 0
        )

        let policy = BurnedSubtitleVideoEncodingPolicy.sessionPolicy(
            sourceProfile: sourceProfile,
            deviceProfile: deviceProfile,
            outputFormat: .mp4,
            renderWidth: 1920,
            renderHeight: 1080,
            requireHEVCOutput: true
        )

        #expect(sourceProfile.isAV1)
        #expect(!sourceProfile.requiresCompatibilityProxy)
        #expect(sourceProfile.prefersHEVCPipeline)
        #expect(
            policy.presetCandidates
                == BurnedSubtitleVideoEncodingPolicy.hevcPresetCandidates(
                    renderWidth: 1920,
                    renderHeight: 1080
                )
        )
    }
}
