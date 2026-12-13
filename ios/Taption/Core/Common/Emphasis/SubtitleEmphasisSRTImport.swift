import Foundation

/// EMPHDS1213 stage 6: reads `<b>`, `<i>`, `<u>` and an inner
/// `<font color>` in one of the emphasis colours from an imported SRT line as
/// emphasis. A `<font>` wrapping the whole line keeps meaning the speaker
/// (`SRTSpeakerColorCodec`), so it stays in the line for that codec. Every
/// b/i/u tag leaves the caption text, matched or not.
nonisolated enum SubtitleEmphasisSRTImport {
    struct Run: Equatable, Sendable {
        let phrase: String
        let occurrence: Int
        let style: SubtitleEmphasisStyle
        let colorHex: String?
    }

    private static let tagPattern = #"(?i)<\s*(/?)\s*(b|i|u|font)\b([^>]*)>"#
    private static let colorPattern = #"(?i)\bcolor\s*=\s*['"]?\s*([^'"\s>]+)"#
    private static let wrapperPattern = #"(?is)^\s*<font\b[^>]*>.*</font>\s*$"#

    /// The line with emphasis tags removed (the speaker wrapper kept) and the
    /// emphasis it carried, counted on the line's words.
    static func extract(_ rawLine: String) -> (line: String, runs: [Run]) {
        guard let regex = try? NSRegularExpression(pattern: tagPattern) else { return (rawLine, []) }
        let ns = rawLine as NSString
        let matches = regex.matches(in: rawLine, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return (rawLine, []) }

        // The speaker wrapper: the first tag opens a font at the line start
        // and the last tag closes a font at its end.
        let hasWrapper = rawLine.range(of: wrapperPattern, options: .regularExpression) != nil
        let fontOpens = matches.filter { ns.substring(with: $0.range(at: 1)).isEmpty
            && ns.substring(with: $0.range(at: 2)).lowercased() == "font" }
        let fontCloses = matches.filter { !ns.substring(with: $0.range(at: 1)).isEmpty
            && ns.substring(with: $0.range(at: 2)).lowercased() == "font" }
        let wrapperOpen = hasWrapper ? fontOpens.first?.range : nil
        let wrapperClose = hasWrapper ? fontCloses.last?.range : nil

        struct Open { let name: String; let start: Int; let colorHex: String? }
        var kept = ""
        var plain = ""
        var stack: [Open] = []
        var marked: [(start: Int, end: Int, style: SubtitleEmphasisStyle, colorHex: String?)] = []
        var cursor = 0
        for match in matches {
            let text = ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            kept += text
            plain += text
            cursor = match.range.location + match.range.length
            let tag = ns.substring(with: match.range)
            if match.range == wrapperOpen || match.range == wrapperClose {
                kept += tag
                continue
            }
            let name = ns.substring(with: match.range(at: 2)).lowercased()
            let isClosing = !ns.substring(with: match.range(at: 1)).isEmpty
            let offset = plain.count
            if !isClosing {
                let attributes = ns.substring(with: match.range(at: 3))
                stack.append(Open(name: name, start: offset, colorHex: name == "font" ? paletteColor(in: attributes) : nil))
                continue
            }
            guard let index = stack.lastIndex(where: { $0.name == name }) else { continue }
            let open = stack.remove(at: index)
            switch name {
            case "b": marked.append((open.start, offset, .bold, nil))
            case "i": marked.append((open.start, offset, .italic, nil))
            case "u": marked.append((open.start, offset, .underline, nil))
            default:
                if let color = open.colorHex { marked.append((open.start, offset, .color, color)) }
            }
        }
        let tail = ns.substring(from: cursor)
        kept += tail
        plain += tail

        let characters = Array(plain)
        let runs: [Run] = marked.compactMap { item in
            var lower = item.start
            var upper = item.end
            while lower < upper, characters[lower].isWhitespace { lower += 1 }
            while lower < upper, characters[upper - 1].isWhitespace { upper -= 1 }
            guard lower < upper else { return nil }
            let phrase = String(characters[lower..<upper])
            guard let occurrence = occurrence(of: phrase, at: lower, in: plain) else { return nil }
            return Run(phrase: phrase, occurrence: occurrence, style: item.style, colorHex: item.colorHex)
        }
        return (kept, runs)
    }

    /// Spans for a caption's decoded lines; nil for a run that no longer
    /// describes a span.
    static func spans(_ runs: [Run], line: Int) -> [SubtitleEmphasisSpan] {
        runs.compactMap {
            SubtitleEmphasisSpan(line: line, phrase: $0.phrase, occurrence: $0.occurrence, style: $0.style, colorHex: $0.colorHex)
        }
    }

    private static func occurrence(of phrase: String, at offset: Int, in text: String) -> Int? {
        let target = text.index(text.startIndex, offsetBy: offset)
        var searchStart = text.startIndex
        var found = 0
        while let match = text.range(of: phrase, range: searchStart..<text.endIndex), match.lowerBound <= target {
            if match.lowerBound == target { return found }
            found += 1
            searchStart = match.upperBound
        }
        return nil
    }

    private static func paletteColor(in attributes: String) -> String? {
        guard let range = attributes.range(of: colorPattern, options: .regularExpression) else { return nil }
        let token = attributes[range].split(separator: "=").last.map(String.init) ?? ""
        let hex = SRTSpeakerColorCodec.normalizedColorHex(
            token.replacingOccurrences(of: "\"", with: "").replacingOccurrences(of: "'", with: "")
        )
        return SubtitleEmphasisSpan.palette.contains(hex) ? hex : nil
    }
}
