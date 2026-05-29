import CoreGraphics
import Testing
@testable import iPadSubtitleEditor

struct SubtitleTextSliceTests {
    @Test func cursorFromSliceLocationUsesCharacterPosition() {
        let cursor = SubtitleTextSlice.cursor(
            in: "Hello world again",
            locationX: 100,
            width: 300
        )
        let parts = SubtitleTextSlice.parts(in: "Hello world again", at: cursor)

        #expect(cursor == 6)
        #expect(parts == SubtitleTextSliceParts(left: "Hello", right: "world again"))
    }

    @Test func cursorClampsInsideSubtitleText() {
        #expect(
            SubtitleTextSlice.cursor(
                in: "Clip me",
                locationX: -40,
                width: 200
            ) == 1
        )
        #expect(
            SubtitleTextSlice.cursor(
                in: "Clip me",
                locationX: 400,
                width: 200
            ) == 6
        )
    }

    @Test func partsTrimWhitespaceAroundSlicePoint() {
        let parts = SubtitleTextSlice.parts(in: "First line\nSecond line", at: 10)

        #expect(parts.left == "First line")
        #expect(parts.right == "Second line")
    }

    @Test func separatorRatioTracksFrameEstimatedCursor() {
        #expect(SubtitleTextSlice.separatorRatio(cursor: 3, textLength: 12) == 0.25)
        #expect(SubtitleTextSlice.separatorRatio(cursor: -10, textLength: 12) == 0)
        #expect(SubtitleTextSlice.separatorRatio(cursor: 20, textLength: 12) == 1)
        #expect(SubtitleTextSlice.separatorRatio(cursor: 5, textLength: 0) == 0.5)
    }
}
