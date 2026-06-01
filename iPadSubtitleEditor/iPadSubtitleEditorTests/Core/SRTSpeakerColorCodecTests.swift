import Foundation
import Testing
@testable import iPadSubtitleEditor

struct SRTSpeakerColorCodecTests {
    @Test func parserStripsFontTagsAndMapsSpeakerColorsWhenEnabled() {
        let parsed = SRTParser.parse(
            """
            1
            00:00:00,000 --> 00:00:01,000
            <font color="#579DFF">Hello</font>
            <font color="#75C76B">World</font>

            """,
            speakerColorMap: SpeakerPresentation.srtColorMapByHex,
            allowsSpeakerColorMapping: true
        )

        #expect(parsed.count == 1)
        #expect(parsed.first?.text == "Hello\nWorld")
        #expect(parsed.first?.resolvedSpeakerLineAssignments(lineCount: 2) == ["00", "01"])
    }

    @Test func parserIgnoresSpeakerColorMappingWhenDisabled() {
        let parsed = SRTParser.parse(
            """
            1
            00:00:00,000 --> 00:00:01,000
            <font color="#579DFF">Hello</font>

            """,
            speakerColorMap: SpeakerPresentation.srtColorMapByHex,
            allowsSpeakerColorMapping: false
        )

        #expect(parsed.count == 1)
        #expect(parsed.first?.text == "Hello")
        #expect(parsed.first?.speakerLineAssignments == nil)
    }

    @Test func formatterWrapsAssignedLinesWithSpeakerColorTags() {
        let segment = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1,
            text: "Hello\nWorld",
            speakerLineAssignments: ["00", "01"]
        )

        let formatted = SRTExport.contents(
            for: [segment],
            speakerColorMode: .speakerColorTags
        )

        #expect(formatted.contains("<font color=\"#579DFF\">Hello</font>"))
        #expect(formatted.contains("<font color=\"#75C76B\">World</font>"))
    }
}
