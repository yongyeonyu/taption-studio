import AVFoundation
import TaptionVideoOutputKit
import Testing
import VideoToolbox
@testable import Taption

struct HEVCExportBitratePolicyTests {
    @Test func balanced1080p30() {
        let p = HEVCExportBitratePolicy.parameters(width: 1920, height: 1080, fps: 30, tier: .balanced, isHDR: false)
        #expect(p.averageBitRateBitsPerSecond == 4_400_000)  // 1920*1080*30*0.07 -> nearest 100k
        #expect(p.profile == .main)
        #expect(p.colorSpace == .bt709)
        #expect(p.expectedFrameRate == 30)
        #expect(p.usesHVC1)
        #expect(p.allowFrameReordering)
    }

    @Test func high4K30HDRUsesMain10AndBT2020() {
        let p = HEVCExportBitratePolicy.parameters(width: 3840, height: 2160, fps: 30, tier: .high, isHDR: true)
        #expect(p.averageBitRateBitsPerSecond == 24_900_000)
        #expect(p.profile == .main10)
        #expect(p.colorSpace == .bt2020PQ)
    }

    @Test func hlgSelectsHLGTransfer() {
        let p = HEVCExportBitratePolicy.parameters(width: 3840, height: 2160, fps: 30, tier: .high, isHDR: true, hdrIsHLG: true)
        #expect(p.colorSpace == .bt2020HLG)
    }

    @Test func bitrateClampsAndInvalidFPS() {
        #expect(HEVCExportBitratePolicy.parameters(width: 320, height: 240, fps: 24, tier: .compact, isHDR: false).averageBitRateBitsPerSecond == 2_000_000)
        #expect(HEVCExportBitratePolicy.parameters(width: 7680, height: 4320, fps: 120, tier: .high, isHDR: false).averageBitRateBitsPerSecond == 120_000_000)
        #expect(HEVCExportBitratePolicy.parameters(width: 1920, height: 1080, fps: 0, tier: .balanced, isHDR: false).expectedFrameRate == 30)
    }

    @Test func extremeDimensionsAndInvalidTuningRemainBounded() {
        var tuning = HEVCExportBitratePolicy.Tuning()
        tuning.minBitsPerSecond = 5_000_000
        tuning.maxBitsPerSecond = 1_000_000
        tuning.roundingStep = 0

        let p = HEVCExportBitratePolicy.parameters(
            width: .max,
            height: .max,
            fps: .infinity,
            tier: .high,
            isHDR: false,
            tuning: tuning
        )
        #expect(p.averageBitRateBitsPerSecond == 120_000_000)
        #expect(p.expectedFrameRate == 30)
    }
}

struct HEVCExportSettingsBuilderTests {
    @Test func settingsCarryCodecBitrateProfileAndColor() {
        let p = HEVCExportBitratePolicy.parameters(width: 1920, height: 1080, fps: 30, tier: .balanced, isHDR: false)
        let settings = HEVCExportSettingsBuilder.videoOutputSettings(width: 1920, height: 1080, parameters: p)

        #expect(settings[AVVideoCodecKey] as? AVVideoCodecType == .hevc)
        #expect(settings[AVVideoWidthKey] as? Int == 1920)

        let compression = settings[AVVideoCompressionPropertiesKey] as? [String: Any]
        #expect(compression?[AVVideoAverageBitRateKey] as? Int == 4_400_000)
        #expect(compression?[AVVideoProfileLevelKey] as? String == (kVTProfileLevel_HEVC_Main_AutoLevel as String))
        #expect(compression?[AVVideoAllowFrameReorderingKey] as? Bool == true)

        let color = settings[AVVideoColorPropertiesKey] as? [String: Any]
        #expect(color?[AVVideoColorPrimariesKey] as? String == AVVideoColorPrimaries_ITU_R_709_2)
    }

    @Test func hdrSettingsUseMain10AndBT2020PQ() {
        let p = HEVCExportBitratePolicy.parameters(width: 3840, height: 2160, fps: 30, tier: .high, isHDR: true)
        let settings = HEVCExportSettingsBuilder.videoOutputSettings(width: 3840, height: 2160, parameters: p)
        let compression = settings[AVVideoCompressionPropertiesKey] as? [String: Any]
        #expect(compression?[AVVideoProfileLevelKey] as? String == (kVTProfileLevel_HEVC_Main10_AutoLevel as String))
        let color = settings[AVVideoColorPropertiesKey] as? [String: Any]
        #expect(color?[AVVideoTransferFunctionKey] as? String == AVVideoTransferFunction_SMPTE_ST_2084_PQ)
        #expect(color?[AVVideoColorPrimariesKey] as? String == AVVideoColorPrimaries_ITU_R_2020)
    }

    @Test func settingsClampInvalidDimensions() {
        let p = HEVCExportBitratePolicy.parameters(
            width: 0,
            height: -1,
            fps: 30,
            tier: .compact,
            isHDR: false
        )
        let settings = HEVCExportSettingsBuilder.videoOutputSettings(
            width: 0,
            height: -1,
            parameters: p
        )
        #expect(settings[AVVideoWidthKey] as? Int == 2)
        #expect(settings[AVVideoHeightKey] as? Int == 2)
    }
}
