import Testing
@testable import Taption

struct SRTFormatterTests {
    @Test func formatsSequentialBlocksWithRoundedTimestamps() async throws {
        let segments = [
            SubtitleSegment(index: 9, start: 61.0014, end: 63.4996, text: "  Hello  \n\nWorld  "),
            SubtitleSegment(index: 11, start: 3600.0, end: 3600.0, text: "Second cue")
        ]

        let formatted = SRTFormatter.format(segments)

        #expect(
            formatted == """
            1
            00:01:01,001 --> 00:01:03,500
            Hello
            World

            2
            01:00:00,000 --> 01:00:00,100
            Second cue
            """
        )
    }

    @Test func roundTripsThroughParserWithPreservedTextAndTiming() async throws {
        let original = [
            SubtitleSegment(index: 3, start: 13.48, end: 15.2, text: "안녕하세요\n대표님"),
            SubtitleSegment(index: 7, start: 16.0, end: 17.5, text: "- 안녕하세요\n- 반갑습니다")
        ]

        let formatted = SRTFormatter.format(original)
        let parsed = SRTParser.parse(formatted)

        #expect(parsed.count == 2)
        #expect(parsed[0].index == 1)
        #expect(parsed[0].start == 13.48)
        #expect(parsed[0].end == 15.2)
        #expect(parsed[0].text == "안녕하세요\n대표님")
        #expect(parsed[1].index == 2)
        #expect(parsed[1].text == "- 안녕하세요\n- 반갑습니다")
    }

    @Test func skipsDesktopEmptyAndZeroWidthCueExports() async throws {
        let segments = [
            SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "\u{200B}"),
            SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "   "),
            SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "Visible\u{2028}subtitle")
        ]

        let formatted = SRTFormatter.format(segments)

        #expect(
            formatted == """
            1
            00:00:03,000 --> 00:00:04,000
            Visible
            subtitle
            """
        )
    }

    @Test func skipsSilenceGapRowsWhenExportingSRT() async throws {
        let segments = [
            SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "", isGap: true),
            SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Visible"),
            SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Silence label", isGap: true)
        ]

        let formatted = SRTFormatter.format(segments)

        #expect(
            formatted == """
            1
            00:00:01,000 --> 00:00:02,000
            Visible
            """
        )
    }

    @Test func timestampsClampInvalidValuesAndCarryAcrossBoundaries() async throws {
        #expect(SRTFormatter.timestampString(for: -0.25) == "00:00:00,000")
        #expect(SRTFormatter.timestampString(for: .infinity) == "00:00:00,000")
        #expect(SRTFormatter.timestampString(for: 59.9996) == "00:01:00,000")
        #expect(SRTFormatter.timestampString(for: 25 * 3600 + 1.0) == "25:00:01,000")
    }

    @Test func clipsNegativeStartsAndOmitsCuesEndingAtOrBeforeZero() async throws {
        let segments = [
            SubtitleSegment(index: 7, start: -2.0, end: -0.1, text: "Before zero"),
            SubtitleSegment(index: 8, start: -0.5, end: 0.25, text: "Crosses zero"),
            SubtitleSegment(index: 9, start: 1.0, end: 2.0, text: "After zero")
        ]

        #expect(
            SRTFormatter.format(segments) == """
            1
            00:00:00,000 --> 00:00:00,250
            Crosses zero

            2
            00:00:01,000 --> 00:00:02,000
            After zero
            """
        )
    }
}
