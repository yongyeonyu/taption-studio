import CoreMedia
import Foundation
import VideoToolbox

enum VideoPlaybackCodecRegistration {
    static func registerSupplementalDecodersForPlayback() {
        registerSupplementalAV1DecoderIfAvailable()
    }

    static func registerSupplementalAV1DecoderIfAvailable() {
        // AV1 direct playback must keep the original asset. On devices without
        // AV1 hardware decode, iOS 26.2+ can expose supplemental software/media
        // decoders only after this explicit opt-in.
        if #available(iOS 26.2, *) {
            VTRegisterSupplementalVideoDecoderIfAvailable(kCMVideoCodecType_AV1)
        }
    }

    static func isAV1CodecLabel(_ codec: String?) -> Bool {
        return false
    }

    static func supportsHardwareAV1Decode() -> Bool {
        VTIsHardwareDecodeSupported(kCMVideoCodecType_AV1)
    }
}
