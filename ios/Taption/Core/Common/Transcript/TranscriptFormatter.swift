import Foundation

/// Display-only transcript text built from the FPS-corrected subtitle
/// snapshot. It never changes cues, timing or the project schema.
///
/// Rules shared with the SRT/WebVTT exports: gap and blank cues are skipped,
/// cue order is kept, timecodes use the SRT timestamp codec byte for byte, and
/// per-line speaker assignments split a cue into one entry per speaker run.
nonisolated enum TranscriptFormatter {
    enum Style: Equatable, Sendable {
        case plainText
        case markdown
    }

    struct Options: Equatable, Sendable {
        var includesTimecodes: Bool
        var includesSpeakerNames: Bool
        /// Joins consecutive entries of the same known speaker into one
        /// paragraph (timecode of the first). Unassigned lines are never merged.
        var mergesConsecutiveSameSpeaker: Bool

        /// Clean script for editors, show notes and translators.
        static let plainTextDefault = Options(
            includesTimecodes: false,
            includesSpeakerNames: true,
            mergesConsecutiveSameSpeaker: true
        )
        /// Timestamped paragraphs per speaker turn.
        static let markdownDefault = Options(
            includesTimecodes: true,
            includesSpeakerNames: true,
            mergesConsecutiveSameSpeaker: true
        )
    }

    struct Entry: Equatable, Sendable {
        let start: TimeInterval
        let speakerID: String?
        let text: String
    }

    static func format(
        _ segments: [SubtitleSegment],
        style: Style,
        options: Options,
        title: String? = nil
    ) -> String {
        let entries = entries(from: segments, mergesConsecutiveSameSpeaker: options.mergesConsecutiveSameSpeaker)
        guard !entries.isEmpty else { return "" }

        switch style {
        case .plainText:
            return entries.map { plainLine($0, options: options) }.joined(separator: "\n") + "\n"
        case .markdown:
            var blocks: [String] = []
            if let title = title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
                blocks.append("# " + escapeMarkdown(title, atParagraphStart: false))
            }
            blocks.append(contentsOf: entries.map { markdownParagraph($0, options: options) })
            return blocks.joined(separator: "\n\n") + "\n"
        }
    }

    static func entries(
        from segments: [SubtitleSegment],
        mergesConsecutiveSameSpeaker: Bool
    ) -> [Entry] {
        var result: [Entry] = []
        for segment in segments where WebVTTFormatter.shouldFormat(segment) {
            let lines = WebVTTFormatter.normalizedLines(segment.text)
            let assignments = SpeakerPresentation.lineAssignments(
                storedAssignments: segment.speakerLineAssignments,
                fallbackSpeaker: segment.speaker,
                lineCount: lines.count
            )
            let start = max(0, segment.start.isFinite ? segment.start : 0)
            var runSpeaker: String?
            var runLines: [String] = []

            func closeRun() {
                guard !runLines.isEmpty else { return }
                let text = runLines.dropFirst().reduce(runLines[0]) { Self.joined($0, $1) }
                append(
                    Entry(start: start, speakerID: runSpeaker, text: text),
                    to: &result,
                    merging: mergesConsecutiveSameSpeaker
                )
                runLines.removeAll()
            }

            for (offset, line) in lines.enumerated() {
                let speakerID = assignments.indices.contains(offset)
                    ? SpeakerPresentation.slotIfKnown(for: assignments[offset])?.id
                    : nil
                if !runLines.isEmpty, speakerID != runSpeaker { closeRun() }
                runSpeaker = speakerID
                runLines.append(line)
            }
            closeRun()
        }
        return result
    }

    // MARK: - Rendering

    private static func plainLine(_ entry: Entry, options: Options) -> String {
        var parts: [String] = []
        if options.includesTimecodes {
            parts.append("[\(SRTFormatter.timestampString(for: entry.start))]")
        }
        if options.includesSpeakerNames, let name = speakerName(entry.speakerID) {
            parts.append("\(name):")
        }
        parts.append(entry.text)
        return parts.joined(separator: " ")
    }

    private static func markdownParagraph(_ entry: Entry, options: Options) -> String {
        var parts: [String] = []
        if options.includesTimecodes {
            parts.append("`\(SRTFormatter.timestampString(for: entry.start))`")
        }
        if options.includesSpeakerNames, let name = speakerName(entry.speakerID) {
            parts.append("**\(escapeMarkdown(name, atParagraphStart: false)):**")
        }
        let startsParagraph = parts.isEmpty
        parts.append(escapeMarkdown(entry.text, atParagraphStart: startsParagraph))
        return parts.joined(separator: " ")
    }

    private static func speakerName(_ speakerID: String?) -> String? {
        SpeakerPresentation.slotIfKnown(for: speakerID)?.name
    }

    // MARK: - Joining

    private static func append(_ entry: Entry, to entries: inout [Entry], merging: Bool) {
        if merging,
           let speakerID = entry.speakerID,
           let last = entries.last,
           last.speakerID == speakerID {
            entries[entries.count - 1] = Entry(
                start: last.start,
                speakerID: speakerID,
                text: joined(last.text, entry.text)
            )
        } else {
            entries.append(entry)
        }
    }

    /// Cue lines are broken for the screen, not for reading: join them with a
    /// space, except between two Han/kana characters where no space exists.
    private static func joined(_ left: String, _ right: String) -> String {
        guard let last = left.unicodeScalars.last, let first = right.unicodeScalars.first,
              !(isHanOrKana(last) && isHanOrKana(first)) else {
            return left + right
        }
        return left + " " + right
    }

    private static func isHanOrKana(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x3040...0x30FF, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF,
             0xFF66...0xFF9F, 0x3000...0x303F, 0xFF00...0xFF0F:
            return true
        default:
            return false
        }
    }

    // MARK: - Markdown escaping

    /// Escapes inline markup characters; at the start of a paragraph it also
    /// neutralises block markers (`#`, `-`, `+`, `1.`).
    static func escapeMarkdown(_ value: String, atParagraphStart: Bool) -> String {
        var escaped = ""
        for character in value {
            switch character {
            case "\\", "`", "*", "_", "[", "]", "<", ">", "|":
                escaped.append("\\")
                escaped.append(character)
            default:
                escaped.append(character)
            }
        }
        guard atParagraphStart else { return escaped }
        if let first = escaped.first, "#-+".contains(first) {
            return "\\" + escaped
        }
        var digitCount = 0
        for character in escaped {
            if character.isASCII, character.isNumber { digitCount += 1; continue }
            if digitCount > 0, character == "." || character == ")" {
                let index = escaped.index(escaped.startIndex, offsetBy: digitCount)
                return String(escaped[..<index]) + "\\" + String(escaped[index...])
            }
            break
        }
        return escaped
    }
}
