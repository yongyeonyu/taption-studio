import Foundation
import Testing
@testable import Taption

struct WebVTTParserTests {
    @Test func roundTripOfWebVTTFormatterOutputKeepsCuesTextAndSpeakers() throws {
        let source = [
            SubtitleSegment(
                index: 1, start: 1.234, end: 2.5,
                text: "A & <B>\nPlain > text",
                speakerLineAssignments: ["00", nil]
            ),
            SubtitleSegment(index: 2, start: 3.0, end: 4.25, text: "둘째 줄\n다음 줄", speakerLineAssignments: ["01", "02"]),
            SubtitleSegment(index: 3, start: 3_700.5, end: 3_701, text: "Over an hour")
        ]

        let parsed = try WebVTTParser.parse(WebVTTFormatter.format(source)).segments

        #expect(parsed.map(\.text) == source.map(\.text))
        #expect(parsed.map(\.start) == source.map(\.start))
        #expect(parsed.map(\.end) == source.map(\.end))
        #expect(parsed.map(\.speakerLineAssignments) == source.map(\.speakerLineAssignments))
        #expect(parsed.map(\.index) == [1, 2, 3])
    }

    @Test func acceptsMinutesOnlyAndHoursTimestampsAndIgnoresCueSettings() throws {
        let document = try WebVTTParser.parse("""
        WEBVTT

        01:02.500 --> 01:04.000 align:start position:10%
        short form

        intro
        00:01:05.250 --> 00:01:06.000
        long form
        """)

        #expect(document.segments.map(\.start) == [62.5, 65.25])
        #expect(document.segments.map(\.end) == [64, 66])
        #expect(document.segments.map(\.text) == ["short form", "long form"])
        #expect(WebVTTParser.timestamp("00:00:01,500") == 1.5)
        #expect(WebVTTParser.timestamp("100:00:00.000") == 360_000)
        #expect(WebVTTParser.timestamp("00:60.000") == nil)
        #expect(WebVTTParser.timestamp("0:01.000") == nil)
        #expect(WebVTTParser.timestamp("00:xx.000") == nil)
    }

    @Test func ignoresNoteStyleAndRegionBlocksAndStripsMarkup() throws {
        let document = try WebVTTParser.parse("""
        WEBVTT - title
        Kind: captions

        NOTE this is a comment
        --> not a cue

        STYLE
        ::cue { color: red }

        REGION
        id:fred width:40%

        1
        00:00.000 --> 00:01.000
        <c.yellow><i>Hello</i></c> <b>there</b> <00:00.500>friend &amp; &lt;co&gt;&nbsp;x
        """)

        #expect(document.segments.map(\.text) == ["Hello there friend & <co> x"])
    }

    @Test func voiceTagsMapToSpeakerSlotsByNameThenFirstAppearance() throws {
        let document = try WebVTTParser.parse("""
        WEBVTT

        00:00.000 --> 00:01.000
        <v Speaker 2>Hi</v>
        <v.loud Alice>Hello</v>

        00:01.000 --> 00:02.000
        <v Bob>One
        two</v>
        plain

        00:02.000 --> 00:03.000
        <v Alice>Back</v>
        """)

        let slots = SpeakerPresentation.slots.map(\.id)
        #expect(document.segments[0].speakerLineAssignments == [slots[1], slots[0]])
        #expect(document.segments[1].text == "One\ntwo\nplain")
        #expect(document.segments[1].speakerLineAssignments == [slots[2], slots[2]])
        #expect(document.segments[2].speakerLineAssignments == [slots[0]])
        #expect(document.unassignedSpeakerNameCount == 0)
    }

    @Test func speakerNamesBeyondFourSlotsKeepTextWithoutSpeaker() throws {
        let document = try WebVTTParser.parse("""
        WEBVTT

        00:00.000 --> 00:01.000
        <v A>1</v>
        <v B>2</v>
        <v C>3</v>
        <v D>4</v>
        <v E>5</v>
        """)

        #expect(document.segments[0].text == "1\n2\n3\n4\n5")
        // Trailing unassigned lines are not stored; the fifth line has no speaker.
        #expect(document.segments[0].speakerLineAssignments == SpeakerPresentation.slots.map { Optional($0.id) })
        #expect(document.unassignedSpeakerNameCount == 1)
    }

    @Test func malformedCueRejectsTheWholeDocument() {
        func parse(_ text: String) -> WebVTTParser.ParseError? {
            do {
                _ = try WebVTTParser.parse(text)
                return nil
            } catch let error as WebVTTParser.ParseError {
                return error
            } catch {
                return nil
            }
        }

        #expect(parse("00:00.000 --> 00:01.000\nHi") == .missingSignature)
        #expect(parse("WEBVTTX\n\n00:00.000 --> 00:01.000\nHi") == .missingSignature)
        #expect(parse("WEBVTT\n\n00:00.000 --> 00:01.000\nFine\n\n00:02.000 --> 00:xx.000\nBad")
            == .malformedCue(line: 6))
        #expect(parse("WEBVTT\n\n00:02.000 --> 00:01.000\nBackwards") == .malformedCue(line: 3))
        #expect(parse("WEBVTT\n\n00:01.000 --> 00:01.000\nZero length") == .malformedCue(line: 3))
        #expect(parse("WEBVTT\n\n00:00:01.000 -> 00:00:02.000\nTypo arrow") == .malformedCue(line: 3))
        #expect(parse("WEBVTT\n\nNOTE only a note\n") == .noCues)
        #expect(parse("WEBVTT\n\n00:00.000 --> 00:01.000\n<c></c>\n") == .noCues)
    }

    @Test func byteOrderMarkAndCRLFAndClassicMacLineEndingsParse() throws {
        let crlf = "\u{feff}WEBVTT\r\n\r\n00:00.000 --> 00:01.000\r\n첫 줄\r\n둘째 줄\r\n\r\n00:01.000 --> 00:02.000\r\n끝\r\n"
        let cr = "WEBVTT\r\r00:00.000 --> 00:01.000\rA\r"

        #expect(try WebVTTParser.parse(crlf).segments.map(\.text) == ["첫 줄\n둘째 줄", "끝"])
        #expect(try WebVTTParser.parse(cr).segments.map(\.text) == ["A"])
    }

    @Test func importedCuesQuantiseLikeSRTCuesBecauseTheyShareTheSegmentValues() throws {
        let vtt = try WebVTTParser.parse("WEBVTT\n\n00:00:01.001 --> 00:00:02.002\nSame")
        let srt = SRTParser.parse("1\n00:00:01,001 --> 00:00:02,002\nSame")

        for (imported, reference) in zip(vtt.segments, srt) {
            #expect(abs(imported.start - reference.start) < 1e-9)
            #expect(abs(imported.end - reference.end) < 1e-9)
        }
        #expect(vtt.segments.count == srt.count)
        #expect(vtt.segments.map(\.text) == srt.map(\.text))
        #expect(vtt.segments.allSatisfy { SRTDocumentPreview.isValidCue(start: $0.start, end: $0.end) })
    }

    @Test func sharedSRTDecoderAndSizeLimitApplyToVTTBytes() throws {
        let text = "WEBVTT\n\n00:00.000 --> 00:01.000\n한글\n"
        let utf16 = try #require(("\u{feff}" + text).data(using: .utf16LittleEndian))
        let decoded = try #require(SRTTextDecoder.decode(utf16))

        #expect(try WebVTTParser.parse(decoded).segments.map(\.text) == ["한글"])
        #expect(SRTDocumentPreview.maximumByteCount == 16 * 1024 * 1024)
        #expect(SRTDocumentPreview.isWebVTT(URL(fileURLWithPath: "/tmp/a.VTT")))
        #expect(!SRTDocumentPreview.supports(URL(fileURLWithPath: "/tmp/a.vtt")))
    }
}
