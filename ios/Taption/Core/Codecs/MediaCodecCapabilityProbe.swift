import CoreMedia
import Foundation
import VideoToolbox

nonisolated enum MediaCodecCapabilityProbe {
    static func currentHardwareSupport(
        av1HardwareDecodeProbe: @Sendable () -> Bool = {
            VTIsHardwareDecodeSupported(kCMVideoCodecType_AV1)
        },
        hevcHardwareEncodeProbe: @Sendable () -> Bool = {
            false
        },
        supportsSoftwareAV1Decode: Bool = true,
        supportsSoftwareHEVCEncode: Bool = true
    ) -> MediaCodecHardwareSupportProfile {
        MediaCodecHardwareSupportProfile(
            supportsAV1HardwareDecode: av1HardwareDecodeProbe(),
            supportsHEVCHardwareEncode: hevcHardwareEncodeProbe(),
            supportsSoftwareAV1Decode: supportsSoftwareAV1Decode,
            supportsSoftwareHEVCEncode: supportsSoftwareHEVCEncode
        )
    }
}
