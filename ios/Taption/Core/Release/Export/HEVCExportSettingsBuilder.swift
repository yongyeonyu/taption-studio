import AVFoundation
import VideoToolbox

/// Maps the pure `HEVCEncodeParameters` into the `AVAssetWriter` video output
/// settings dictionary — the controllable HEVC path the AVAssetExportSession
/// preset lacked (AverageBitRate, profile, color). Thin (AVFoundation constant
/// wiring); the numeric policy lives in `HEVCExportBitratePolicy`.
public nonisolated enum HEVCExportSettingsBuilder {
    public static func videoOutputSettings(
        width: Int,
        height: Int,
        parameters: HEVCEncodeParameters
    ) -> [String: Any] {
        let compression: [String: Any] = [
            AVVideoAverageBitRateKey: parameters.averageBitRateBitsPerSecond,
            AVVideoExpectedSourceFrameRateKey: parameters.expectedFrameRate,
            AVVideoAllowFrameReorderingKey: parameters.allowFrameReordering,
            AVVideoProfileLevelKey: profileLevel(parameters.profile)
        ]
        // NOTE (Dex device-verify): forcing the `hvc1` sample entry (vs `hev1`)
        // for QuickTime/Apple compatibility has no documented AVVideoSettings
        // key. AVAssetWriter is understood to emit `hvc1` for HEVC by default;
        // confirm the written sample entry on device per container (MOV vs MP4)
        // and adjust if `hev1` appears. `parameters.usesHVC1` is advisory.
        _ = parameters.usesHVC1

        return [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: max(2, width),
            AVVideoHeightKey: max(2, height),
            AVVideoCompressionPropertiesKey: compression,
            AVVideoColorPropertiesKey: colorProperties(parameters.colorSpace)
        ]
    }

    static func profileLevel(_ profile: HEVCEncodeParameters.Profile) -> String {
        switch profile {
        case .main: return kVTProfileLevel_HEVC_Main_AutoLevel as String
        case .main10: return kVTProfileLevel_HEVC_Main10_AutoLevel as String
        }
    }

    static func colorProperties(_ colorSpace: HEVCEncodeParameters.ColorSpace) -> [String: Any] {
        switch colorSpace {
        case .bt709:
            return [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2
            ]
        case .bt2020PQ:
            return [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_2020,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_SMPTE_ST_2084_PQ,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_2020
            ]
        case .bt2020HLG:
            return [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_2020,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_2100_HLG,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_2020
            ]
        }
    }
}
