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

    /// Whether VideoToolbox can decode `codec` on THIS device right now.
    ///
    /// AV1 is hardware-only on Apple platforms (no VideoToolbox software AV1
    /// decoder), so this single answer decides whether an `av01` source can be
    /// edited directly or has to take the dav1d compatibility route. VP8/VP9
    /// stay `false`: their only in-app route is the libvpx software decoder,
    /// and AVFoundation cannot demux their usual WebM container regardless.
    static func supportsHardwareDecode(
        for codec: MediaCodecVideoCodec,
        probe: @Sendable (CMVideoCodecType) -> Bool = { VTIsHardwareDecodeSupported($0) }
    ) -> Bool {
        switch codec {
        case .av1:
            return probe(kCMVideoCodecType_AV1)
        case .hevc:
            return probe(kCMVideoCodecType_HEVC)
        case .h264:
            return probe(kCMVideoCodecType_H264)
        case .vp8, .vp9, .unknown:
            return false
        }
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
