import CoreMedia
import Foundation
import VideoToolbox

nonisolated enum MediaCodecCapabilityProbe {
    static func currentHardwareSupport(
        av1HardwareDecodeProbe: @Sendable () -> Bool = {
            VTIsHardwareDecodeSupported(kCMVideoCodecType_AV1)
        },
        hevcHardwareEncodeProbe: @Sendable () -> Bool = {
            supportsHardwareHEVCEncode()
        },
        supportsDav1dAV1Decode: Bool = true,
        supportsLibvpxVP8Decode: Bool = true,
        supportsLibvpxVP9Decode: Bool = true
    ) -> MediaCodecHardwareSupportProfile {
        MediaCodecHardwareSupportProfile(
            supportsAV1HardwareDecode: av1HardwareDecodeProbe(),
            supportsHEVCHardwareEncode: hevcHardwareEncodeProbe(),
            supportsDav1dAV1Decode: supportsDav1dAV1Decode,
            supportsLibvpxVP8Decode: supportsLibvpxVP8Decode,
            supportsLibvpxVP9Decode: supportsLibvpxVP9Decode
        )
    }

    static func supportsHardwareHEVCEncode() -> Bool {
        guard #available(iOS 17.4, *) else {
            return false
        }

        let encoderSpecification = [
            kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder: kCFBooleanTrue as Any
        ] as CFDictionary
        var compressionSession: VTCompressionSession?
        let status = VTCompressionSessionCreate(
            allocator: kCFAllocatorDefault,
            width: 16,
            height: 16,
            codecType: kCMVideoCodecType_HEVC,
            encoderSpecification: encoderSpecification,
            imageBufferAttributes: nil,
            compressedDataAllocator: nil,
            outputCallback: nil,
            refcon: nil,
            compressionSessionOut: &compressionSession
        )

        if let compressionSession {
            VTCompressionSessionInvalidate(compressionSession)
        }
        return status == noErr
    }
}
