import Foundation
import Testing
@testable import Taption

// EMPHDS1213 stage 6: SRT import reads b/i/u and inner emphasis colours.
@MainActor
struct SubtitleEmphasisSRTImportTests {
    @Test func speakerWrapperStaysAndInnerTagsBecomeRuns() {
        let raw = ##"<font color="#4A90E2">정말 <b>좋아</b> <font color="#ffd60a">300만</font> <font color="#123456">원</font></font>"##
        let result = SubtitleEmphasisSRTImport.extract(raw)
        #expect(result.line == ##"<font color="#4A90E2">정말 좋아 300만 원</font>"##)
        #expect(result.runs == [
            .init(phrase: "좋아", occurrence: 0, style: .bold, colorHex: nil),
            .init(phrase: "300만", occurrence: 0, style: .color, colorHex: "#FFD60A")
        ])
    }

    @Test func unmatchedTagsLeaveTheTextAndRepeatedWordsKeepTheirPlace() {
        let loose = SubtitleEmphasisSRTImport.extract("<b>열린 태그 <i>끝</u>")
        #expect(loose.line == "열린 태그 끝")
        #expect(loose.runs.isEmpty)
        let repeated = SubtitleEmphasisSRTImport.extract("좋아 정말 <u> 좋아 </u>")
        #expect(repeated.line == "좋아 정말  좋아 ")
        #expect(repeated.runs == [.init(phrase: "좋아", occurrence: 1, style: .underline, colorHex: nil)])
    }

    @Test func exportedEmphasisRoundTripsThroughImport() throws {
        let source = SubtitleSegment(index: 1, start: 1, end: 2, text: "좋아 정말 좋아\n둘째 줄")
        let spans = [
            SubtitleEmphasisSpan(line: 0, phrase: "좋아", occurrence: 1, style: .bold),
            SubtitleEmphasisSpan(line: 0, phrase: "좋아", occurrence: 1, style: .color, colorHex: "#40C8E0"),
            SubtitleEmphasisSpan(line: 1, phrase: "둘째", style: .italic)
        ].compactMap { $0 }
        let lines = SRTSpeakerColorCodec.formattedLines(for: source, mode: .plain, emphasis: spans)
        let srt = "1\n00:00:01,000 --> 00:00:02,000\n" + lines.joined(separator: "\n") + "\n"
        let parsed = SRTParser.parseWithEmphasis(srt, speakerColorMap: [:], allowsSpeakerColorMapping: false)
        let segment = try #require(parsed.segments.first)
        #expect(segment.text == source.text)
        #expect(Set(parsed.emphasis.spans(for: segment.id)) == Set(spans))
        #expect(SRTParser.parse(srt).map(\.text) == [source.text])
    }

    @Test func loadingAnSRTAdoptsItsEmphasisAsSaved() throws {
        let srt = "1\n00:00:00,000 --> 00:00:01,000\n오늘 <b>정말</b> 좋다\n\n2\n00:00:01,000 --> 00:00:02,000\n그냥 줄\n"
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("emphasis-\(UUID().uuidString).srt")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data(srt.utf8).write(to: url)
        let model = ContentViewModel(previewMode: false)
        #expect(model.loadSrt(from: url))
        let texts = model.subtitles.filter { !$0.isGap }.map(\.text)
        #expect(texts == ["오늘 정말 좋다", "그냥 줄"])
        let first = try #require(model.subtitles.first { $0.text == "오늘 정말 좋다" })
        #expect(model.subtitleEmphasisSpans(for: first.id).map(\.phrase) == ["정말"])
        #expect(!model.hasUnsavedSubtitleEmphasisChanges)
    }
}
