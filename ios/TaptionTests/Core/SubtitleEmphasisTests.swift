import Foundation
import Testing
@testable import Taption

/// EMPHDS1213: emphasis anchors to words, never to offsets, and writes SRT
/// tags inside the speaker colour.
struct SubtitleEmphasisTests {
    private func span(_ phrase: String, line: Int = 0, occurrence: Int = 0,
                      _ style: SubtitleEmphasisStyle = .bold, color: String? = nil) -> SubtitleEmphasisSpan {
        SubtitleEmphasisSpan(line: line, phrase: phrase, occurrence: occurrence, style: style, colorHex: color)!
    }

    @Test func spanRejectsValuesItCannotWrite() {
        #expect(SubtitleEmphasisSpan(line: 0, phrase: "", style: .bold) == nil)
        #expect(SubtitleEmphasisSpan(line: 0, phrase: " 앞공백", style: .bold) == nil)
        #expect(SubtitleEmphasisSpan(line: 0, phrase: "a\nb", style: .bold) == nil)
        #expect(SubtitleEmphasisSpan(line: 0, phrase: "a", style: .color, colorHex: "#579DFF") == nil) // a speaker colour
        #expect(SubtitleEmphasisSpan(line: 0, phrase: "a", style: .bold, colorHex: "#FFD60A") == nil)
        #expect(SubtitleEmphasisSpan(line: 0, phrase: "a", style: .color, colorHex: "#ffd60a")?.colorHex == "#FFD60A")
        let speakerColours = Set(SpeakerPresentation.slots.map { $0.colorHex.uppercased() })
        #expect(speakerColours.isDisjoint(with: SubtitleEmphasisSpan.palette))
    }

    @Test func anchorFollowsWordsAndPruneDropsSpansWhoseWordsAreGone() {
        let id = UUID()
        let text = "정말 좋아요 정말로\n둘째 줄"
        let emphasis = SubtitleEmphasis.empty
            .adding(span("정말", occurrence: 1), to: id, text: text)
            .adding(span("줄", line: 1, .underline), to: id, text: text)
        #expect(emphasis.spans(for: id).count == 2)
        let second = emphasis.spans(for: id).first { $0.phrase == "정말" }!
        #expect(String(text[second.range(in: text)!]) == "정말")
        #expect(text.distance(from: text.startIndex, to: second.range(in: text)!.lowerBound) == 7)

        // An edit earlier in the line keeps the anchor on the same words.
        let edited = SubtitleSegment(id: id, index: 1, start: 0, end: 1, text: "아 정말 좋아요 정말로\n둘째 줄")
        #expect(emphasis.pruned(to: [edited]) == emphasis)
        // Removing the words drops only that span.
        let removed = SubtitleSegment(id: id, index: 1, start: 0, end: 1, text: "정말 좋아요\n둘째 줄")
        #expect(emphasis.pruned(to: [removed]).spans(for: id).map(\.phrase) == ["줄"])
        // A deleted caption drops all of its spans.
        #expect(emphasis.pruned(to: []).isEmpty)
    }

    @Test func partialOverlapIsRefusedAndSameWordsCombineStyles() {
        let id = UUID()
        let text = "아주 중요한 말"
        let base = SubtitleEmphasis.empty.adding(span("중요한"), to: id, text: text)
        #expect(base.adding(span("요한 말", .italic), to: id, text: text) == base)
        let combined = base.adding(span("중요한", .italic), to: id, text: text)
        #expect(combined.spans(for: id).count == 2)
        #expect(base.adding(span("없는 말"), to: id, text: text) == base)
        let recoloured = combined
            .adding(span("중요한", .color, color: "#FFD60A"), to: id, text: text)
            .adding(span("중요한", .color, color: "#FF453A"), to: id, text: text)
        #expect(recoloured.spans(for: id).filter { $0.style == .color }.map(\.colorHex) == ["#FF453A"])
    }

    @Test func encodingIsStableAndABadSpanDoesNotLoseTheRest() throws {
        let a = UUID(), b = UUID()
        let one = SubtitleEmphasis(spansByLineID: [a: [span("x")], b: [span("y", .italic), span("z")]])
        let two = SubtitleEmphasis(spansByLineID: [b: [span("z"), span("y", .italic)], a: [span("x")]])
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        #expect(try encoder.encode(one) == encoder.encode(two))
        #expect(try JSONDecoder().decode(SubtitleEmphasis.self, from: encoder.encode(one)) == one)
        let json = """
        {"schema":1,"captions":[{"id":"\(a.uuidString)","spans":[
          {"line":0,"phrase":"ok","style":"bold"},
          {"line":0,"phrase":"bad","style":"color","color":"#579DFF"},
          {"line":0,"phrase":"","style":"bold"}]}]}
        """
        let decoded = try JSONDecoder().decode(SubtitleEmphasis.self, from: Data(json.utf8))
        #expect(decoded.spans(for: a).map(\.phrase) == ["ok"])
    }

    @Test func srtTagsGoInsideTheSpeakerColour() {
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "정말 중요한 말\n다음 줄", speaker: "00")
        let spans = [span("중요한"), span("중요한", .underline), span("중요한", .color, color: "#FFD60A"),
                     span("다음", line: 1, .italic)]
        let plain = SRTSpeakerColorCodec.formattedLines(for: segment, mode: .plain, emphasis: spans)
        #expect(plain == [##"정말 <font color="#FFD60A"><b><u>중요한</u></b></font> 말"##, "<i>다음</i> 줄"])
        let coloured = SRTSpeakerColorCodec.formattedLines(for: segment, mode: .speakerColorTags, emphasis: spans)
        #expect(coloured[0] == ##"<font color="#579DFF">정말 <font color="#FFD60A"><b><u>중요한</u></b></font> 말</font>"##)
        // Import still reads the outer colour as the speaker.
        let decoded = SRTSpeakerColorCodec.decodeLines(
            coloured, speakerColorMap: ["#579DFF": "00"], allowsSpeakerColorMapping: true
        )
        #expect(decoded.first?.speakerID == "00")
        // No emphasis, no change.
        #expect(SRTSpeakerColorCodec.formattedLines(for: segment, mode: .plain) == ["정말 중요한 말", "다음 줄"])
    }
}
