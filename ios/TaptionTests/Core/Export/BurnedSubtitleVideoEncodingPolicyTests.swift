import AVFoundation
import TaptionVideoOutputKit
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
            bitDepth: 10,
            chromaSubsampling: "4:2:0",
            pixelFormat: "x420",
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
            bitDepth: 8,
            chromaSubsampling: "4:2:0",
            pixelFormat: "420v",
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
            bitDepth: 8,
            chromaSubsampling: "4:2:0",
            pixelFormat: "420v",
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

    @Test func mixedSourcesSelectHighestFidelityWithoutPromotingCanvas() {
        let profiles = [
            BurnedSubtitleVideoSourceProfile(
                codec: "H.264",
                bitrate: 8_000_000,
                colorPrimaries: "BT.709",
                transferFunction: "BT.709",
                hdrSummary: nil,
                bitDepth: 8,
                chromaSubsampling: "4:2:0",
                pixelFormat: "420v",
                resolutionWidth: 1920,
                resolutionHeight: 1080,
                fps: 30
            ),
            BurnedSubtitleVideoSourceProfile(
                codec: "HEVC / H.265",
                bitrate: 42_000_000,
                colorPrimaries: "BT.2020",
                transferFunction: "HLG",
                hdrSummary: "HDR",
                bitDepth: 10,
                chromaSubsampling: "4:2:0",
                pixelFormat: "x420",
                resolutionWidth: 3840,
                resolutionHeight: 2160,
                fps: 59.94
            )
        ]

        let quality = BurnedSubtitleVideoEncodingPolicy.outputQuality(
            sourceProfiles: profiles,
            outputFormat: .mov,
            renderWidth: 1920,
            renderHeight: 1080,
            fps: 30
        )

        #expect(quality.highestFidelitySourceIndex == 1)
        #expect(quality.codec == .hevc)
        #expect(quality.bitDepth == 10)
        #expect(quality.colorSpace == .bt2020HLG)
        #expect(quality.inspectedSourceCount == 2)
        #expect(quality.averageBitRate <= 42_000_000)
    }

    @Test func sdrH264TimelineStaysH264EightBit() {
        let source = BurnedSubtitleVideoSourceProfile(
            codec: "H.264",
            bitrate: 20_000_000,
            colorPrimaries: "BT.709",
            transferFunction: "BT.709",
            hdrSummary: nil,
            bitDepth: 8,
            chromaSubsampling: "4:2:0",
            pixelFormat: "420v",
            resolutionWidth: 1920,
            resolutionHeight: 1080,
            fps: 30
        )

        let quality = BurnedSubtitleVideoEncodingPolicy.outputQuality(
            sourceProfiles: [source],
            outputFormat: .mp4,
            renderWidth: 1920,
            renderHeight: 1080,
            fps: 30
        )

        #expect(quality.codec == .h264)
        #expect(quality.bitDepth == 8)
        #expect(quality.colorSpace == .bt709)
    }

    @Test func debugMatrixCanSelectEitherSDRHardwareCodecWithoutChangingDefault() {
        let source = BurnedSubtitleVideoSourceProfile(
            codec: "H.264",
            bitrate: 20_000_000,
            colorPrimaries: "BT.709",
            transferFunction: "BT.709",
            hdrSummary: nil,
            bitDepth: 8,
            chromaSubsampling: "4:2:0",
            pixelFormat: "420v",
            resolutionWidth: 1920,
            resolutionHeight: 1080,
            fps: 30
        )

        let derived = BurnedSubtitleVideoEncodingPolicy.outputQuality(
            sourceProfiles: [source],
            outputFormat: .mp4,
            renderWidth: 1920,
            renderHeight: 1080,
            fps: 30
        )
        let forcedHEVC = BurnedSubtitleVideoEncodingPolicy.outputQuality(
            sourceProfiles: [source],
            outputFormat: .mp4,
            renderWidth: 1920,
            renderHeight: 1080,
            fps: 30,
            outputCodecOverride: .hevc
        )

        #expect(derived.codec == .h264)
        #expect(forcedHEVC.codec == .hevc)
        #expect(forcedHEVC.bitDepth == 8)
        #expect(forcedHEVC.colorSpace == .bt709)
        #expect(BurnedSubtitleVideoExportRuntimeOptions.standard.outputCodec == nil)
        #expect(!BurnedSubtitleVideoExportRuntimeOptions.standard.reencodesAudioAsAAC)
        #expect(!BurnedSubtitleVideoExportRuntimeOptions.standard.simulatesHardwareEncoderUnavailable)
    }

    @Test func explicitSDRSummaryDoesNotPromoteH264SourceToHDR() {
        let source = BurnedSubtitleVideoSourceProfile(
            codec: "H.264",
            bitrate: 20_000_000,
            colorPrimaries: "BT.709",
            transferFunction: "BT.709",
            hdrSummary: "SDR",
            bitDepth: 8,
            chromaSubsampling: "4:2:0",
            pixelFormat: "420v",
            resolutionWidth: 1920,
            resolutionHeight: 1080,
            fps: 30
        )

        let quality = BurnedSubtitleVideoEncodingPolicy.outputQuality(
            sourceProfiles: [source],
            outputFormat: .mp4,
            renderWidth: 1920,
            renderHeight: 1080,
            fps: 30
        )

        #expect(!source.isHDR)
        #expect(!source.prefersHEVCPipeline)
        #expect(quality.codec == .h264)
        #expect(quality.bitDepth == 8)
        #expect(quality.colorSpace == .bt709)
    }

    @Test func hdrTransferMetadataWinsWhenSummaryTextIsNonDiagnostic() {
        let source = BurnedSubtitleVideoSourceProfile(
            codec: "HEVC / H.265",
            bitrate: 24_000_000,
            colorPrimaries: "BT.2020",
            transferFunction: "SMPTE ST 2084",
            hdrSummary: "10-bit",
            bitDepth: 10,
            chromaSubsampling: "4:2:0",
            pixelFormat: "x420",
            resolutionWidth: 3840,
            resolutionHeight: 2160,
            fps: 30
        )

        #expect(source.isHDR)
    }

    @Test func mixedSourceQualityUsesEnvelopeInsteadOfOnlyWinnerAttributes() {
        let highResolution = BurnedSubtitleVideoSourceProfile(
            codec: "H.264",
            bitrate: 12_000_000,
            colorPrimaries: "BT.709",
            transferFunction: "BT.709",
            hdrSummary: "SDR",
            bitDepth: 8,
            chromaSubsampling: "4:2:0",
            pixelFormat: "420v",
            resolutionWidth: 3840,
            resolutionHeight: 2160,
            fps: 30
        )
        let highBitrateHEVC = BurnedSubtitleVideoSourceProfile(
            codec: "HEVC / H.265",
            bitrate: 40_000_000,
            colorPrimaries: "BT.709",
            transferFunction: "BT.709",
            hdrSummary: "SDR",
            bitDepth: 10,
            chromaSubsampling: "4:2:0",
            pixelFormat: "x420",
            resolutionWidth: 1920,
            resolutionHeight: 1080,
            fps: 30
        )

        let quality = BurnedSubtitleVideoEncodingPolicy.outputQuality(
            sourceProfiles: [highResolution, highBitrateHEVC],
            outputFormat: .mov,
            renderWidth: 1920,
            renderHeight: 1080,
            fps: 30
        )

        #expect(quality.highestFidelitySourceIndex == 1)
        #expect(quality.codec == .hevc)
        #expect(quality.bitDepth == 10)
        #expect(quality.colorSpace == .bt709)
        #expect(quality.averageBitRate >= 40_000_000)
    }

    @Test func audioPolicyReportsPassthroughAndEditedFallbackSeparately() {
        #expect(
            BurnedSubtitleVideoExportRenderer.audioPreservationPolicy(
                sourceAudioTrackCount: 1,
                requiresAudioMix: false
            ) == "copy_source_audio_tracks"
        )
        #expect(
            BurnedSubtitleVideoExportRenderer.audioPreservationPolicy(
                sourceAudioTrackCount: 2,
                requiresAudioMix: true
            ) == "reencode_edited_audio_aac"
        )
        #expect(
            BurnedSubtitleVideoExportRenderer.audioPreservationPolicy(
                sourceAudioTrackCount: 0,
                requiresAudioMix: false
            ) == "no_audio_fallback"
        )
    }
}
