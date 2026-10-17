import Foundation
import Testing
@testable import Taption

struct TranscriptFormatterTests {
    private func cue(
        _ start: TimeInterval,
        _ end: TimeInterval,
        _ text: String,
        speaker: String? = nil,
        lines: [String?]? = nil,
        isGap: Bool = false
    ) -> SubtitleSegment {
        SubtitleSegment(
            index: 1, start: start, end: end, text: text,
            speaker: speaker, speakerLineAssignments: lines, isGap: isGap
        )
    }

    private let noMerge = TranscriptFormatter.Options(
        includesTimecodes: true, includesSpeakerNames: true, mergesConsecutiveSameSpeaker: false
    )

    @Test func emptyAndGapOnlyProjectsProduceAnEmptyFile() {
        #expect(TranscriptFormatter.format([], style: .plainText, options: noMerge) == "")
        #expect(TranscriptFormatter.format(
            [cue(0, 1, "Silence", isGap: true), cue(1, 2, "\u{200B}"), cue(2, 3, "  ")],
            style: .markdown, options: .markdownDefault, title: "Title"
        ) == "")
    }

    @Test func skipsGapsAndKeepsMultiLineCuesOnOneEntry() {
        let text = TranscriptFormatter.format(
            [cue(0, 1, "Silence", isGap: true), cue(1, 2, "첫 줄\n둘째 줄"), cue(2, 3, "Next")],
            style: .plainText,
            options: .init(includesTimecodes: true, includesSpeakerNames: true, mergesConsecutiveSameSpeaker: false)
        )

        #expect(text == "[00:00:01,000] 첫 줄 둘째 줄\n[00:00:02,000] Next\n")
    }

    @Test func lineSpeakerAssignmentsSplitACueAndNamesFollowTheSlots() {
        let segments = [
            cue(0, 2, "Hi\nHello\nBye", lines: ["00", "01", "01"]),
            cue(2, 3, "Ok", speaker: "01"),
            cue(3, 4, "Unknown", speaker: "zzz")
        ]

        let text = TranscriptFormatter.format(segments, style: .plainText, options: noMerge)

        #expect(text == """
        [00:00:00,000] Speaker 1: Hi
        [00:00:00,000] Speaker 2: Hello Bye
        [00:00:02,000] Speaker 2: Ok
        [00:00:03,000] Unknown

        """)
    }

    @Test func mergingJoinsConsecutiveSameSpeakerEntriesOnlyAndKeepsTheFirstTimecode() {
        let segments = [
            cue(0, 1, "One", speaker: "00"),
            cue(1, 2, "Two", speaker: "00"),
            cue(2, 3, "Three", speaker: "01"),
            cue(3, 4, "Loose a"),
            cue(4, 5, "Loose b"),
            cue(5, 6, "Four", speaker: "00")
        ]
        var options = TranscriptFormatter.Options.plainTextDefault
        options.includesTimecodes = true

        #expect(TranscriptFormatter.format(segments, style: .plainText, options: options) == """
        [00:00:00,000] Speaker 1: One Two
        [00:00:02,000] Speaker 2: Three
        [00:00:03,000] Loose a
        [00:00:04,000] Loose b
        [00:00:05,000] Speaker 1: Four

        """)
        options.includesSpeakerNames = false
        #expect(TranscriptFormatter.format(segments, style: .plainText, options: options)
            .hasPrefix("[00:00:00,000] One Two\n"))
    }

    @Test func plainTextDefaultIsACleanScriptWithoutTimecodes() {
        let text = TranscriptFormatter.format(
            [cue(0, 1, "안녕하세요", speaker: "00"), cue(1, 2, "반갑습니다", speaker: "00")],
            style: .plainText,
            options: .plainTextDefault
        )

        #expect(text == "Speaker 1: 안녕하세요 반갑습니다\n")
        #expect(TranscriptFormatter.format([cue(0, 1, "日本語"), cue(1, 2, "です")],
            style: .plainText,
            options: .init(includesTimecodes: false, includesSpeakerNames: false, mergesConsecutiveSameSpeaker: false)) == "日本語\nです\n")
        #expect(TranscriptFormatter.format([cue(0, 1, "日本\n語")], style: .plainText,
            options: .plainTextDefault) == "日本語\n")
    }

    @Test(arguments: [23.976, 29.97, 60.0])
    func timecodesEqualSRTTimestampsAtFractionalFrameRates(fps: Double) {
        let times = [0, 1, 100, 86_399, 86_400, 100_000].map { FrameClockSync.time(for: $0, fps: fps) }
        let segments = times.map { cue($0, $0 + 1, "x") }

        let lines = TranscriptFormatter.format(segments, style: .plainText, options: noMerge)
            .split(separator: "\n")

        #expect(lines.count == times.count)
        for (line, time) in zip(lines, times) {
            #expect(line.hasPrefix("[\(SRTFormatter.timestampString(for: time))] "))
        }
    }

    @Test func markdownHasTitleBoldSpeakerBacktickedTimecodeAndEscapedText() {
        let text = TranscriptFormatter.format(
            [
                cue(1.5, 2, "Use *stars* and _under_ [links] <tags>", speaker: "00"),
                cue(3, 4, "# Heading-like"),
                cue(5, 6, "1. Item")
            ],
            style: .markdown,
            options: .init(includesTimecodes: false, includesSpeakerNames: true, mergesConsecutiveSameSpeaker: false),
            title: "My_Video"
        )

        #expect(text == """
        # My\\_Video

        **Speaker 1:** Use \\*stars\\* and \\_under\\_ \\[links\\] \\<tags\\>

        \\# Heading-like

        1\\. Item

        """)
        #expect(TranscriptFormatter.format([cue(1.5, 2, "x", speaker: "01")], style: .markdown, options: .markdownDefault)
            == "`00:00:01,500` **Speaker 2:** x\n")
    }

    @Test func utf8RoundTripKeepsKoreanAndEmoji() throws {
        let text = TranscriptFormatter.format(
            [cue(0, 1, "한국어 😀 テスト", speaker: "00")],
            style: .plainText, options: .plainTextDefault
        )

        #expect(String(decoding: Data(text.utf8), as: UTF8.self) == text)
        #expect(text.contains("한국어 😀 テスト"))
    }
}
