import Testing
@testable import iPadSubtitleEditor

struct SRTParserTests {
    @Test func parsesKoreanMultilineSRT() async throws {
        let text = """
        1
        00:00:13,480 --> 00:00:15,200
        안녕하세요
        대표님

        2
        00:00:16,000 --> 00:00:17,500
        Taption
        """

        let segments = SRTParser.parse(text)

        #expect(segments.count == 2)
        #expect(segments[0].index == 1)
        #expect(segments[0].start == 13.48)
        #expect(segments[0].text == "안녕하세요\n대표님")
        #expect(segments[1].text == "Taption")
    }

    @Test func restoresInlineTwoSpeakerDashBreaks() async throws {
        let text = """
        1
        00:00:13,480 --> 00:00:15,200
        - 안녕하세요 - 반갑습니다
        """

        let segments = SRTParser.parse(text)

        #expect(segments.count == 1)
        #expect(segments[0].text == "- 안녕하세요\n- 반갑습니다")
    }

    @Test func parsesTimestampLineWithoutStrictIndexLine() async throws {
        let text = """
        NOTE
        00:00:01,000  -->  00:00:02,250
        Desktop-compatible parser path

        8
        00:00:03.500 --> 00:00:04.750
        Dot milliseconds are accepted
        """

        let segments = SRTParser.parse(text)

        #expect(segments.count == 2)
        #expect(segments[0].index == 1)
        #expect(segments[0].start == 1.0)
        #expect(segments[0].end == 2.25)
        #expect(segments[1].index == 8)
        #expect(segments[1].start == 3.5)
        #expect(segments[1].end == 4.75)
    }

    @Test func stripsDesktopControlTokensAndUnicodeLineSeparators() async throws {
        let text = """
        1
        00:00:01,000 --> 00:00:02,000
        Hello   <|0.00|> world\u{2028}Second    line
        """

        let segments = SRTParser.parse(text)

        #expect(segments.count == 1)
        #expect(segments[0].text == "Hello world\nSecond line")
    }

    @Test func parsesMixedLanguageCuesWithBlankLinesAndFallbackIndices() async throws {
        let text = """
        1
        00:00:01,500 --> 00:00:03,000
        안녕하세요
        대표님

        NOTE
        00:00:03.250 --> 00:00:04,000
        English line
        second line

        not-a-number
        00:00:05,000 --> 00:00:06,250
        빈 줄

        4
        00:00:07.000 --> 00:00:08.500
        Final cue
        """

        let segments = SRTParser.parse(text)

        #expect(segments.count == 4)
        #expect(segments[0].index == 1)
        #expect(segments[0].text == "안녕하세요\n대표님")
        #expect(segments[1].index == 2)
        #expect(segments[1].start == 3.25)
        #expect(segments[1].end == 4.0)
        #expect(segments[1].text == "English line\nsecond line")
        #expect(segments[2].index == 3)
        #expect(segments[2].start == 5.0)
        #expect(segments[2].end == 6.25)
        #expect(segments[2].text == "빈 줄")
        #expect(segments[3].index == 4)
        #expect(segments[3].start == 7.0)
        #expect(segments[3].end == 8.5)
        #expect(segments[3].text == "Final cue")
    }

    @Test func parsesLocalMacBookFixtureWhenAvailable() async throws {
        guard let fixturePath = localFixtureValue(named: "LOCAL_TEST_SRT") else {
            return
        }

        let content = try String(contentsOfFile: fixturePath, encoding: .utf8)
        let segments = SRTParser.parse(content)

        #expect(segments.count == 367)
        #expect(segments.first?.start == 13.48)
        #expect(segments.last?.end == 1107.623)
    }

    @Test func plainTextSeedParserCreatesTwoSecondSegmentsAndSkipsBlankLines() {
        let text = """
        Line one

           Line two
        
        Line three
        """

        let segments = PlainTextSubtitleSeedParser.parse(text)

        #expect(segments.count == 3)
        #expect(segments.map(\.index) == [1, 2, 3])
        #expect(segments.map(\.text) == ["Line one", "Line two", "Line three"])
        #expect(abs(segments[0].start - 0.0) < 0.0001)
        #expect(abs(segments[0].end - 2.0) < 0.0001)
        #expect(abs(segments[1].start - 2.0) < 0.0001)
        #expect(abs(segments[1].end - 4.0) < 0.0001)
        #expect(abs(segments[2].start - 4.0) < 0.0001)
        #expect(abs(segments[2].end - 6.0) < 0.0001)
    }

    @Test func plainTextSeedParserClampsInvalidDurationToMinimumSpan() throws {
        let segments = PlainTextSubtitleSeedParser.parse("Single line", segmentDuration: -1)
        let first = try #require(segments.first)

        #expect(segments.count == 1)
        #expect(abs((first.end - first.start) - 0.1) < 0.0001)
    }

    private func localFixtureValue(named key: String) -> String? {
        let configURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Config/local_test_fixtures.env")
        guard let text = try? String(contentsOf: configURL, encoding: .utf8) else {
            return nil
        }

        for line in text.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.hasPrefix("\(key)=") else { continue }
            return trimmed
                .dropFirst(key.count + 1)
                .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
        }
        return nil
    }
}
