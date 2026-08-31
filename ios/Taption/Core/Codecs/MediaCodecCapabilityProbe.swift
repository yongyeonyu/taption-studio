import CoreMedia
import Foundation
import VideoToolbox

/// Capability facts for the not-yet-admitted AV1 output route.
///
/// A public VideoToolbox encoder session is only one half of a user-visible
/// file route. The current WebM bridge is decode-only and no permissive AV1
/// muxer is registered, so this probe must remain unavailable even when a
/// device happens to create an AV1 compression session.
nonisolated struct MediaCodecAV1OutputCapability: Equatable, Sendable {
    let supportsPublicHardwareEncoder: Bool
    let supportsPermissiveWebMMuxer: Bool
    let reason: String

    var isUsable: Bool {
        supportsPublicHardwareEncoder && supportsPermissiveWebMMuxer
    }
}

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

    /// Probe the public encoder-session API for AV1 without assuming that a
    /// codec constant also implies encoder or container support. A successful
    /// session is reported as encoder capability only; muxing remains
    /// fail-closed until the separately reviewed AV1 WebM writer is admitted.
    static func currentAV1OutputCapability(
        av1HardwareEncodeProbe: @Sendable () -> Bool = {
            supportsPublicHardwareAV1Encoder()
        }
    ) -> MediaCodecAV1OutputCapability {
        let supportsEncoder = av1HardwareEncodeProbe()
        return MediaCodecAV1OutputCapability(
            supportsPublicHardwareEncoder: supportsEncoder,
            supportsPermissiveWebMMuxer: false,
            reason: supportsEncoder
                ? "Public AV1 encoder session is available, but no approved AV1 WebM muxer is registered."
                : "Public AV1 encoder session is unavailable; AV1 output remains fail-closed."
        )
    }

    /// Runtime-only public API probe. This does not enumerate private symbols,
    /// use a filename/codec allowlist, or publish a partial output route.
    static func supportsPublicHardwareAV1Encoder(
        compressionSessionProbe: @Sendable () -> Bool = {
            createPublicHardwareAV1CompressionSession()
        }
    ) -> Bool {
        compressionSessionProbe()
    }

    private static func createPublicHardwareAV1CompressionSession() -> Bool {
        guard #available(iOS 17.0, *) else {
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
            codecType: kCMVideoCodecType_AV1,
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
