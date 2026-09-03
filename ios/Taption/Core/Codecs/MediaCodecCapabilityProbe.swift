import CoreMedia
import Foundation
import VideoToolbox

#if canImport(TaptionAOMCodecs)
import TaptionAOMCodecs
#endif
#if canImport(TaptionWebMCodecs)
import TaptionWebMCodecs
#endif

/// Capability facts for the AV1 WebM output route.
///
/// Encoder and muxer availability are independent facts. A public
/// VideoToolbox session is preferred; the separately admitted libaom package
/// is the software fallback when its package product is linked into the app.
nonisolated struct MediaCodecAV1OutputCapability: Equatable, Sendable {
    let supportsPublicHardwareEncoder: Bool
    let supportsPermissiveWebMMuxer: Bool
    let reason: String
    let supportsApprovedLibaomEncoder: Bool

    var isUsable: Bool {
        (supportsPublicHardwareEncoder || supportsApprovedLibaomEncoder)
            && supportsPermissiveWebMMuxer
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

    /// Probe each separately admitted AV1 WebM route component. A successful
    /// public session does not imply software fallback availability, and
    /// package presence does not imply a public hardware encoder.
    static func currentAV1OutputCapability(
        av1HardwareEncodeProbe: @Sendable () -> Bool = {
            supportsPublicHardwareAV1Encoder()
        },
        approvedLibaomEncoderProbe: @Sendable () -> Bool = {
            supportsApprovedLibaomEncoder()
        },
        permissiveWebMMuxerProbe: @Sendable () -> Bool = {
            supportsPermissiveWebMMuxer()
        }
    ) -> MediaCodecAV1OutputCapability {
        let supportsEncoder = av1HardwareEncodeProbe()
        let supportsLibaom = approvedLibaomEncoderProbe()
        let supportsMuxer = permissiveWebMMuxerProbe()
        return MediaCodecAV1OutputCapability(
            supportsPublicHardwareEncoder: supportsEncoder,
            supportsPermissiveWebMMuxer: supportsMuxer,
            reason: Self.av1OutputReason(
                supportsPublicEncoder: supportsEncoder,
                supportsLibaomEncoder: supportsLibaom,
                supportsMuxer: supportsMuxer
            ),
            supportsApprovedLibaomEncoder: supportsLibaom
        )
    }

    static func currentAV1OutputAvailability(
        av1HardwareEncodeProbe: @Sendable () -> Bool = {
            supportsPublicHardwareAV1Encoder()
        },
        approvedLibaomEncoderProbe: @Sendable () -> Bool = {
            supportsApprovedLibaomEncoder()
        },
        permissiveWebMMuxerProbe: @Sendable () -> Bool = {
            supportsPermissiveWebMMuxer()
        }
    ) -> MediaCodecAV1OutputAvailability {
        let capability = currentAV1OutputCapability(
            av1HardwareEncodeProbe: av1HardwareEncodeProbe,
            approvedLibaomEncoderProbe: approvedLibaomEncoderProbe,
            permissiveWebMMuxerProbe: permissiveWebMMuxerProbe
        )
        let libaomProfiles: Set<MediaCodecAV1OutputProfile> =
            capability.supportsApprovedLibaomEncoder
            ? Set(MediaCodecAV1OutputProfile.allCases)
            : []
        // The public probe above only establishes session creation. Until
        // profile properties and encoded sample readback are probed, leave
        // the public profile set empty and let the approved fallback decide.
        return MediaCodecAV1OutputAvailability(
            publicVideoToolboxProfiles: [],
            approvedLibaomProfiles: libaomProfiles,
            supportsApprovedWebMMuxer: capability.supportsPermissiveWebMMuxer
        )
    }

    private static func av1OutputReason(
        supportsPublicEncoder: Bool,
        supportsLibaomEncoder: Bool,
        supportsMuxer: Bool
    ) -> String {
        guard supportsMuxer else {
            return "No approved AV1 WebM muxer is linked; AV1 output remains fail-closed."
        }
        guard supportsPublicEncoder || supportsLibaomEncoder else {
            return "No approved AV1 encoder is available; AV1 output remains fail-closed."
        }
        if supportsPublicEncoder {
            return "Public AV1 encoder and approved AV1 WebM muxer are available."
        }
        return "Approved libaom AV1 encoder and AV1 WebM muxer are available."
    }

    private static func supportsApprovedLibaomEncoder() -> Bool {
        #if canImport(TaptionAOMCodecs)
        return !String(cString: taption_aom_version()).isEmpty
        #else
        return false
        #endif
    }

    private static func supportsPermissiveWebMMuxer() -> Bool {
        #if canImport(TaptionWebMCodecs)
        return true
        #else
        return false
        #endif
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
