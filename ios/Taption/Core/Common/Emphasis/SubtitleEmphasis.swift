import Foundation

/// EMPHDS1213 (`SUBTITLE_EMPHASIS_DESIGN.md`): inline emphasis of caption
/// words, kept as a presentation layer apart from the caption.
///
/// Caption text, timing, ids and speakers never change. A span is anchored to
/// its words (line, phrase, which occurrence), not to character offsets: after
/// an edit it either still matches those words or is dropped, so emphasis can
/// never slide onto a different word.
nonisolated enum SubtitleEmphasisStyle: String, Codable, CaseIterable, Sendable {
    case bold
    case italic
    case underline
    case color
}

nonisolated struct SubtitleEmphasisSpan: Codable, Equatable, Hashable, Sendable {
    /// Fixed emphasis colours. None of them is a speaker colour, so an
    /// emphasised word never reads as a different speaker.
    static let palette = ["#FFD60A", "#FF453A", "#40C8E0", "#FF6FAE"]
    static let maximumPhraseLength = 80

    /// Line index inside the caption text (split by "\n").
    let line: Int
    let phrase: String
    /// Which non-overlapping occurrence of `phrase` in that line (0 = first).
    let occurrence: Int
    let style: SubtitleEmphasisStyle
    /// Only for `.color`; one of `palette`.
    let colorHex: String?

    /// Nil when the values cannot describe a span.
    init?(line: Int, phrase: String, occurrence: Int = 0, style: SubtitleEmphasisStyle, colorHex: String? = nil) {
        guard line >= 0, occurrence >= 0, !phrase.isEmpty, phrase.count <= Self.maximumPhraseLength,
              !phrase.contains("\n"), phrase.trimmingCharacters(in: .whitespaces) == phrase
        else { return nil }
        let color = colorHex?.uppercased()
        if style == .color {
            guard let color, Self.palette.contains(color) else { return nil }
        } else if colorHex != nil {
            return nil
        }
        self.line = line
        self.phrase = phrase
        self.occurrence = occurrence
        self.style = style
        self.colorHex = color
    }

    enum CodingKeys: String, CodingKey {
        case line, phrase, occurrence, style
        case colorHex = "color"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let span = SubtitleEmphasisSpan(
            line: try container.decode(Int.self, forKey: .line),
            phrase: try container.decode(String.self, forKey: .phrase),
            occurrence: try container.decodeIfPresent(Int.self, forKey: .occurrence) ?? 0,
            style: try container.decode(SubtitleEmphasisStyle.self, forKey: .style),
            colorHex: try container.decodeIfPresent(String.self, forKey: .colorHex)
        ) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "invalid emphasis span"))
        }
        self = span
    }

    /// The character range of this span in `text`, or nil when its words are
    /// no longer there.
    func range(in text: String) -> Range<String.Index>? {
        let lines = text.components(separatedBy: "\n")
        guard lines.indices.contains(line) else { return nil }
        return range(inLine: lines[line]).map { local in
            // Re-express the line-local range in `text`'s own indices.
            let lineStart = lines[..<line].reduce(0) { $0 + $1.count + 1 }
            let lower = text.index(text.startIndex, offsetBy: lineStart + lines[line].distance(from: lines[line].startIndex, to: local.lowerBound))
            let upper = text.index(lower, offsetBy: lines[line].distance(from: local.lowerBound, to: local.upperBound))
            return lower..<upper
        }
    }

    /// The range of this span's words in one line's own text.
    func range(inLine content: String) -> Range<String.Index>? {
        var searchStart = content.startIndex
        var found = 0
        while let match = content.range(of: phrase, range: searchStart..<content.endIndex) {
            if found == occurrence { return match }
            found += 1
            searchStart = match.upperBound
        }
        return nil
    }

    var sortKey: String {
        "\(line)|\(occurrence)|\(phrase)|\(style.rawValue)|\(colorHex ?? "")"
    }
}

nonisolated struct SubtitleEmphasis: Codable, Equatable, Sendable {
    static let empty = SubtitleEmphasis(spansByLineID: [:])
    static let maximumSpansPerCaption = 12

    let spansByLineID: [UUID: [SubtitleEmphasisSpan]]

    init(spansByLineID: [UUID: [SubtitleEmphasisSpan]]) {
        var normalized: [UUID: [SubtitleEmphasisSpan]] = [:]
        for (id, spans) in spansByLineID {
            let unique = Array(Set(spans)).sorted { $0.sortKey < $1.sortKey }
            if !unique.isEmpty { normalized[id] = Array(unique.prefix(Self.maximumSpansPerCaption)) }
        }
        self.spansByLineID = normalized
    }

    private struct Entry: Codable {
        let id: UUID
        let spans: [SubtitleEmphasisSpan]
    }

    enum CodingKeys: String, CodingKey {
        case schema
        case captions
    }

    static let schema = 1

    /// Sorted entries so equal values encode to equal bytes.
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(Self.schema, forKey: .schema)
        let entries = spansByLineID
            .map { Entry(id: $0.key, spans: $0.value) }
            .sorted { $0.id.uuidString < $1.id.uuidString }
        try container.encode(entries, forKey: .captions)
    }

    /// A span that does not decode is dropped, not the whole layer.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let entries = try container.decodeIfPresent([LenientEntry].self, forKey: .captions) ?? []
        var map: [UUID: [SubtitleEmphasisSpan]] = [:]
        for entry in entries { map[entry.id, default: []].append(contentsOf: entry.spans) }
        self.init(spansByLineID: map)
    }

    private struct LenientEntry: Decodable {
        let id: UUID
        let spans: [SubtitleEmphasisSpan]

        enum CodingKeys: String, CodingKey { case id, spans }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            id = try container.decode(UUID.self, forKey: .id)
            var list = try container.nestedUnkeyedContainer(forKey: .spans)
            var spans: [SubtitleEmphasisSpan] = []
            while !list.isAtEnd {
                if let span = try? list.decode(SubtitleEmphasisSpan.self) {
                    spans.append(span)
                } else {
                    _ = try? list.decode(DiscardedValue.self)
                }
            }
            self.spans = spans
        }
    }

    private struct DiscardedValue: Decodable {
        init(from decoder: Decoder) throws {}
    }

    var isEmpty: Bool { spansByLineID.isEmpty }

    func spans(for id: UUID) -> [SubtitleEmphasisSpan] {
        spansByLineID[id] ?? []
    }

    /// Adds `span` to the caption when its words are in `text` and it does
    /// not cross another span on the same words. Returns self otherwise.
    func adding(_ span: SubtitleEmphasisSpan, to id: UUID, text: String) -> SubtitleEmphasis {
        guard let range = span.range(in: text) else { return self }
        let current = spans(for: id)
        guard current.count < Self.maximumSpansPerCaption,
              !current.contains(span),
              current.allSatisfy({ Self.isCompatible($0, span, text: text, newRange: range) })
        else { return self }
        var map = spansByLineID
        // One colour per range: a new colour replaces the old one.
        map[id] = current.filter {
            !(span.style == .color && $0.style == .color && $0.line == span.line && $0.range(in: text) == range)
        } + [span]
        return SubtitleEmphasis(spansByLineID: map)
    }

    func removing(_ span: SubtitleEmphasisSpan, from id: UUID) -> SubtitleEmphasis {
        var map = spansByLineID
        map[id] = spans(for: id).filter { $0 != span }
        return SubtitleEmphasis(spansByLineID: map)
    }

    func removingAll(from id: UUID) -> SubtitleEmphasis {
        var map = spansByLineID
        map[id] = nil
        return SubtitleEmphasis(spansByLineID: map)
    }

    /// Spans on the same line either cover exactly the same words (so styles
    /// combine on one run) or do not touch; partial overlaps cannot be written
    /// as tags that every player reads.
    private static func isCompatible(
        _ existing: SubtitleEmphasisSpan,
        _ new: SubtitleEmphasisSpan,
        text: String,
        newRange: Range<String.Index>
    ) -> Bool {
        guard existing.line == new.line, let range = existing.range(in: text) else { return true }
        return range == newRange || !range.overlaps(newRange)
    }

    /// Drops captions that no longer exist and spans whose words are gone, so
    /// a saved project never carries emphasis that points nowhere.
    func pruned(to subtitles: [SubtitleSegment]) -> SubtitleEmphasis {
        guard !isEmpty else { return self }
        var map: [UUID: [SubtitleEmphasisSpan]] = [:]
        for segment in subtitles where !segment.isGap {
            let kept = spans(for: segment.id).filter { $0.range(in: segment.text) != nil }
            if !kept.isEmpty { map[segment.id] = kept }
        }
        let next = SubtitleEmphasis(spansByLineID: map)
        return next == self ? self : next
    }

    /// Split and merge create captions with new ids. A new caption that
    /// overlaps an emphasised caption in time keeps each span whose words it
    /// still contains (the first line that holds them).
    func inheriting(
        from before: some Collection<SubtitleSegment>,
        into after: some Collection<SubtitleSegment>
    ) -> SubtitleEmphasis {
        guard !isEmpty else { return self }
        let sources = before.filter { !$0.isGap && !spans(for: $0.id).isEmpty }
        guard !sources.isEmpty else { return self }
        let beforeIDs = Set(before.map(\.id))
        let afterIDs = Set(after.map(\.id))
        var next = self
        for line in after where !line.isGap {
            let isNew = !beforeIDs.contains(line.id)
            for source in sources where source.start < line.end && line.start < source.end
                && (isNew || !afterIDs.contains(source.id)) {
                for span in spans(for: source.id) {
                    let lines = line.text.components(separatedBy: "\n")
                    guard let index = lines.firstIndex(where: { $0.contains(span.phrase) }),
                          let moved = SubtitleEmphasisSpan(
                            line: index, phrase: span.phrase, occurrence: 0,
                            style: span.style, colorHex: span.colorHex
                          )
                    else { continue }
                    next = next.adding(moved, to: line.id, text: line.text)
                }
            }
        }
        return next
    }
}

/// EMPHDS1213: writes emphasis into SRT lines as `<b>`, `<i>`, `<u>` and an
/// inner `<font color>`. Spans on the same words share one run; the colour is
/// outermost, then bold, italic, underline. The caller wraps the result in the
/// speaker colour, which stays the outer `<font>` of the line.
nonisolated enum SubtitleEmphasisSRT {
    static func decorated(lines: [String], spans: [SubtitleEmphasisSpan]) -> [String] {
        guard !spans.isEmpty else { return lines }
        return lines.enumerated().map { index, line in
            decorated(line: line, spans: spans.filter { $0.line == index })
        }
    }

    static func decorated(line: String, spans: [SubtitleEmphasisSpan]) -> String {
        struct Run {
            let range: Range<String.Index>
            var styles: Set<SubtitleEmphasisStyle>
            var colorHex: String?
        }
        var runs: [Run] = []
        for span in spans {
            guard let range = span.range(inLine: line) else { continue }
            if let index = runs.firstIndex(where: { $0.range == range }) {
                runs[index].styles.insert(span.style)
                if span.style == .color { runs[index].colorHex = span.colorHex }
            } else if !runs.contains(where: { $0.range.overlaps(range) }) {
                runs.append(Run(range: range, styles: [span.style], colorHex: span.style == .color ? span.colorHex : nil))
            }
        }
        guard !runs.isEmpty else { return line }
        var result = ""
        var cursor = line.startIndex
        for run in runs.sorted(by: { $0.range.lowerBound < $1.range.lowerBound }) {
            result += line[cursor..<run.range.lowerBound]
            var opening = ""
            var closing = ""
            if let color = run.colorHex, run.styles.contains(.color) {
                opening += #"<font color="\#(color)">"#
                closing = "</font>" + closing
            }
            for (style, tag) in [(SubtitleEmphasisStyle.bold, "b"), (.italic, "i"), (.underline, "u")]
            where run.styles.contains(style) {
                opening += "<\(tag)>"
                closing = "</\(tag)>" + closing
            }
            result += opening + line[run.range] + closing
            cursor = run.range.upperBound
        }
        result += line[cursor...]
        return result
    }
}

/// EMPHDS1213: what the player overlay draws for the active caption. A
/// typing-effect line types its words out, so it carries no emphasis, the
/// same rule as the exports.
nonisolated enum SubtitleEmphasisPresentation {
    static func spans(
        _ emphasis: SubtitleEmphasis,
        for segment: SubtitleSegment?,
        typingEffect: SubtitleTypingEffectSettings
    ) -> [SubtitleEmphasisSpan] {
        guard let segment, !emphasis.isEmpty,
              !typingEffect.lineIDs.contains(segment.id) else { return [] }
        return emphasis.spans(for: segment.id)
    }
}

/// EMPHDS1213 stage 5: the span a text selection in the editor describes.
extension SubtitleEmphasisSpan {
    /// Nil when the selection is empty, only spaces or crosses a line. The
    /// selection is trimmed of spaces; `occurrence` counts the same words
    /// earlier on that line, so the span lands exactly where it was selected.
    /// A whole line may be emphasised by hand.
    static func selection(
        _ range: NSRange,
        in text: String,
        style: SubtitleEmphasisStyle,
        colorHex: String? = nil
    ) -> SubtitleEmphasisSpan? {
        guard range.length > 0, let selected = Range(range, in: text) else { return nil }
        var lower = selected.lowerBound
        var upper = selected.upperBound
        while lower < upper, text[lower].isWhitespace { lower = text.index(after: lower) }
        while lower < upper, text[text.index(before: upper)].isWhitespace { upper = text.index(before: upper) }
        guard lower < upper else { return nil }
        let phrase = String(text[lower..<upper])
        guard !phrase.contains("\n") else { return nil }
        let lineStart = text[..<lower].lastIndex(of: "\n").map { text.index(after: $0) } ?? text.startIndex
        let line = text[..<lineStart].filter { $0 == "\n" }.count
        var searchStart = lineStart
        var occurrence = 0
        while let match = text.range(of: phrase, range: searchStart..<upper) {
            if match.lowerBound == lower {
                return SubtitleEmphasisSpan(
                    line: line, phrase: phrase, occurrence: occurrence, style: style, colorHex: colorHex
                )
            }
            occurrence += 1
            searchStart = match.upperBound
        }
        // An earlier copy overlaps the selection: no occurrence index can name it.
        return nil
    }
}
