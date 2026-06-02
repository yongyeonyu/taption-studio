import Testing
@testable import iPadSubtitleEditor

struct VideoSourceTimecodeTests {
    @Test func parsesDropFrameDJITimecodeToSourceFrame() throws {
        let timecode = try #require(VideoSourceTimecode.parse("22:41:39;02", fps: 29.97))

        #expect(timecode.startFrame == 2_448_522)
        #expect(timecode.format == .dropFrame)
    }

    @Test func parsesNonDropFrameTimecodeToSourceFrame() throws {
        let timecode = try #require(VideoSourceTimecode.parse("01:02:03:04", fps: 30))

        #expect(timecode.startFrame == 111_694)
        #expect(timecode.format == .nonDropFrame)
    }

    @Test func rejectsTimecodesOutsideFrameRange() {
        #expect(VideoSourceTimecode.parse("00:00:00:30", fps: 30) == nil)
    }
}
