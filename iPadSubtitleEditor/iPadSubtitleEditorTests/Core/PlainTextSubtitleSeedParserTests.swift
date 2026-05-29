import Testing
@testable import iPadSubtitleEditor

struct PlainTextSubtitleSeedParserTests {
    @Test func parseSkipsEmptyLinesAndUsesTwoSecondDefaultDuration() {
        let input = "\nhello\n\nworld\t\n  \n!\n"
        let segments = PlainTextSubtitleSeedParser.parse(input)

        #expect(segments.count == 3)
        #expect(segments[0].index == 1)
        #expect(segments[0].text == "hello")
        #expect(segments[0].start == 0)
        #expect(segments[0].end == 2.0)

        #expect(segments[1].index == 2)
        #expect(segments[1].text == "world")
        #expect(segments[1].start == 2.0)
        #expect(segments[1].end == 4.0)

        #expect(segments[2].index == 3)
        #expect(segments[2].text == "!")
        #expect(segments[2].start == 4.0)
        #expect(segments[2].end == 6.0)
    }

    @Test func parseKeepsSingleLineAndConsecutiveDurationWhenSegmentDurationIsCustomized() {
        let input = "first\nsecond\n"
        let segments = PlainTextSubtitleSeedParser.parse(input, segmentDuration: 1.5)

        #expect(segments.count == 2)
        #expect(segments[0].start == 0)
        #expect(segments[0].end == 1.5)
        #expect(segments[1].start == 1.5)
        #expect(segments[1].end == 3.0)
    }
}
