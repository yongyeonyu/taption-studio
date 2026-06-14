import CoreMedia
import Foundation
import VideoToolbox

enum VideoPlaybackCodecRegistration {
    static func registerSupplementalDecodersForPlayback() {
        // AV1 sources are transcoded to HEVC before editor playback now.
    }

    static func registerSupplementalAV1DecoderIfAvailable() {
        // Intentionally disabled: AV1 no longer enters a direct playback path.
    }

    static func isAV1CodecLabel(_ codec: String?) -> Bool {
        guard let codec else { return false }
        let lowered = codec.lowercased()
        return lowered.contains("av1") || lowered.contains("av01")
    }

    static func supportsHardwareAV1Decode() -> Bool {
        VTIsHardwareDecodeSupported(kCMVideoCodecType_AV1)
    }
}
