import CoreMedia
import Testing
@testable import Taption

struct VideoPlaybackCodecRegistrationTests {
    @Test func detectsAV1CodecLabels() {
        #expect(VideoPlaybackCodecRegistration.isAV1CodecLabel("AV1"))
        #expect(VideoPlaybackCodecRegistration.isAV1CodecLabel("av01"))
        #expect(VideoPlaybackCodecRegistration.isAV1CodecLabel("Main 10 av01"))
        #expect(!VideoPlaybackCodecRegistration.isAV1CodecLabel("HEVC / H.265"))
        #expect(!VideoPlaybackCodecRegistration.isAV1CodecLabel(nil))
    }

    @Test func supplementalDecoderRegistrationIsSafeToCallRepeatedly() {
        VideoPlaybackCodecRegistration.registerSupplementalDecodersForPlayback()
        VideoPlaybackCodecRegistration.registerSupplementalAV1DecoderIfAvailable()
    }
}
