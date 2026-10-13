import Foundation
import Testing
@testable import Taption

struct WebVTTFormatterTests {
    @Test func repeatedCueIdentityStillProducesSequentialExportNumbers() {
        let id = UUID()
        let text = WebVTTFormatter.format([
            SubtitleSegment(id: id, index: 8, start: 0, end: 1, text: "first"),
            SubtitleSegment(id: id, index: 8, start: 1, end: 2, text: "second")
        ])
        #expect(text.contains("\n\n1\n00:00:00.000 --> 00:00:01.000\nfirst"))
        #expect(text.contains("\n\n2\n00:00:01.000 --> 00:00:02.000\nsecond"))
    }

    @Test func explicitFrameDurationPreservesASingleFrameWithoutChangingLegacyMinimum() {
        let cue = SubtitleSegment(index: 1, start: 0, end: 1.0 / 30, text: "short", speaker: "")
        #expect(WebVTTFormatter.format([cue], minimumCueDuration: 0)
            .contains("00:00:00.000 --> 00:00:00.033"))
        #expect(WebVTTFormatter.format([cue]).contains("00:00:00.000 --> 00:00:00.100"))
    }
    @Test func emptyExportStillHasACompleteWebVTTHeader() {
        #expect(WebVTTFormatter.format([]) == "WEBVTT\n\n")
    }

    @Test func writesHeaderSequentialCuesAndMillisecondTimestamps() {
        let result = WebVTTFormatter.format([
            SubtitleSegment(index: 8, start: 1.2346, end: 2.5, text: "첫 줄\n둘째 줄"),
            SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Overlap")
        ])

        #expect(result == """
        WEBVTT

        1
        00:00:01.235 --> 00:00:02.500
        첫 줄
        둘째 줄

        2
        00:00:02.000 --> 00:00:03.000
        Overlap

        """)
    }

    @Test func escapesCueMarkupAndAddsKnownPerLineVoiceAnnotations() {
        let segment = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1,
            text: "A & <B>\nPlain > text",
            speakerLineAssignments: ["00", nil]
        )

        #expect(WebVTTFormatter.format([segment]) == """
        WEBVTT

        1
        00:00:00.000 --> 00:00:01.000
        <v Speaker 1>A &amp; &lt;B&gt;</v>
        Plain &gt; text

        """)
    }

    @Test func skipsGapAndBlankRowsAndKeepsMinimumPositiveCueDuration() {
        let result = WebVTTFormatter.format([
            SubtitleSegment(index: 1, start: 0, end: 1, text: "Silence", isGap: true),
            SubtitleSegment(index: 2, start: 0, end: 1, text: "\u{200B}"),
            SubtitleSegment(index: 3, start: 4, end: 4, text: "Visible")
        ])

        #expect(result == """
        WEBVTT

        1
        00:00:04.000 --> 00:00:04.100
        Visible

        """)
    }

    @Test func clampsNegativeTimesAndSupportsLongDurations() {
        #expect(WebVTTFormatter.format([
            SubtitleSegment(index: 1, start: -1, end: 0.25, text: "Crosses zero"),
            SubtitleSegment(index: 2, start: 90_001, end: 90_002, text: "Long")
        ]) == """
        WEBVTT

        1
        00:00:00.000 --> 00:00:00.250
        Crosses zero

        2
        25:00:01.000 --> 25:00:02.000
        Long

        """)
    }
}
