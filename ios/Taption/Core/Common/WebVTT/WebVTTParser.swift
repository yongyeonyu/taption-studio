import Foundation

/// Bounded WebVTT reader. It produces the same cue values the SRT loader
/// validates (`SubtitleSegment` with start/end seconds, newline-joined text and
/// per-line speaker slot ids) so the import path can reuse the SRT size limit,
/// encoding decoder, frame quantisation and replace-document transaction.
///
/// Strictness: the whole document is rejected when it lacks the `WEBVTT`
/// signature, when any cue timing line is malformed, or when a cue does not
/// end after it starts. Nothing is returned for a partially valid file, so the
/// caller can validate before it mutates the project.
///
/// Ignored on purpose: `NOTE`/`STYLE`/`REGION` blocks, cue identifiers, cue
/// settings (position, align, ...), class/italic/bold/underline/language/ruby
/// markup and inline timestamps. `<v Name>` voice tags map to speaker slots.
nonisolated enum WebVTTParser {
    enum ParseError: Error, Equatable, Sendable {
        case missingSignature
        case malformedCue(line: Int)
        case noCues
    }

    struct Document: Equatable, Sendable {
        let segments: [SubtitleSegment]
        /// Distinct voice names that could not receive one of the four
        /// speaker slots (the speaker is dropped; the text is kept).
        let unassignedSpeakerNameCount: Int
    }

    static func parse(_ text: String) throws -> Document {
        let normalized = text
            .replacingOccurrences(of: "\u{feff}", with: "", options: [.anchored])
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized.components(separatedBy: "\n")
        guard let signature = lines.first, hasSignature(signature) else {
            throw ParseError.missingSignature
        }

        var rawCues: [RawCue] = []
        var block: [(number: Int, text: String)] = []

        func flushBlock() throws {
            defer { block.removeAll(keepingCapacity: true) }
            guard !block.isEmpty else { return }
            if let cue = try rawCue(from: block) { rawCues.append(cue) }
        }

        // Header block: the signature line plus metadata up to the first blank line.
        var index = 1
        while index < lines.count, !isBlank(lines[index]) { index += 1 }
        while index < lines.count {
            let line = lines[index]
            if isBlank(line) {
                try flushBlock()
            } else {
                block.append((number: index + 1, text: line))
            }
            index += 1
        }
        try flushBlock()

        guard !rawCues.isEmpty else { throw ParseError.noCues }
        return build(rawCues)
    }

    // MARK: - Blocks

    private struct RawLine {
        let text: String
        let voiceName: String?
    }

    private struct RawCue {
        let start: TimeInterval
        let end: TimeInterval
        let lines: [RawLine]
    }

    private static func hasSignature(_ line: String) -> Bool {
        guard line.hasPrefix("WEBVTT") else { return false }
        let rest = line.dropFirst("WEBVTT".count)
        return rest.isEmpty || rest.first == " " || rest.first == "\t"
    }

    private static func isBlank(_ line: String) -> Bool {
        line.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private static func isKeywordBlock(_ line: String) -> Bool {
        for keyword in ["NOTE", "STYLE", "REGION"] where line.hasPrefix(keyword) {
            let rest = line.dropFirst(keyword.count)
            if rest.isEmpty || rest.first == " " || rest.first == "\t" { return true }
        }
        return false
    }

    private static func rawCue(from block: [(number: Int, text: String)]) throws -> RawCue? {
        guard let first = block.first, !isKeywordBlock(first.text) else { return nil }
        let timingOffset: Int
        if first.text.contains("-->") {
            timingOffset = 0
        } else if block.count > 1, block[1].text.contains("-->") {
            timingOffset = 1
        } else {
            throw ParseError.malformedCue(line: first.number)
        }
        let timing = block[timingOffset]
        guard let range = timingRange(from: timing.text), range.1 > range.0 else {
            throw ParseError.malformedCue(line: timing.number)
        }
        let (start, end) = range

        var voice: String?
        var decoded: [RawLine] = []
        for payload in block.dropFirst(timingOffset + 1) {
            let line = decodePayloadLine(payload.text, voice: &voice)
            if !line.text.isEmpty { decoded.append(line) }
        }
        guard !decoded.isEmpty else { return nil }
        return RawCue(start: start, end: end, lines: decoded)
    }

    // MARK: - Timing

    private static func timingRange(from line: String) -> (TimeInterval, TimeInterval)? {
        guard let arrow = line.range(of: "-->") else { return nil }
        let startText = line[..<arrow.lowerBound].trimmingCharacters(in: .whitespaces)
        // Cue settings follow the end timestamp after whitespace and are ignored.
        let afterArrow = line[arrow.upperBound...].trimmingCharacters(in: .whitespaces)
        guard let endText = afterArrow.split(
            maxSplits: 1,
            omittingEmptySubsequences: true,
            whereSeparator: { $0 == " " || $0 == "\t" }
        ).first,
              let start = timestamp(startText),
              let end = timestamp(String(endText)) else {
            return nil
        }
        return (start, end)
    }

    /// `MM:SS.mmm` or `HH:MM:SS.mmm` (hours may exceed two digits). A comma is
    /// accepted as the decimal mark because several tools write SRT-style
    /// milliseconds into VTT files.
    static func timestamp(_ value: String) -> TimeInterval? {
        let parts = value.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2 || parts.count == 3 else { return nil }
        let secondsPart = parts[parts.count - 1]
        let secondTokens = secondsPart.split(
            maxSplits: 1,
            omittingEmptySubsequences: false,
            whereSeparator: { $0 == "." || $0 == "," }
        )
        guard let secondDigits = secondTokens.first,
              secondDigits.count == 2,
              let seconds = Int(secondDigits), seconds < 60,
              secondDigits.allSatisfy(\.isASCIIDigit) else { return nil }
        var fractionDigitCount = 0
        var fractionValue = 0
        if secondTokens.count == 2 {
            let fractionDigits = secondTokens[1]
            guard (1...9).contains(fractionDigits.count),
                  fractionDigits.allSatisfy(\.isASCIIDigit),
                  let numerator = Int(fractionDigits) else { return nil }
            fractionDigitCount = fractionDigits.count
            fractionValue = numerator
        }
        let minutesPart = parts[parts.count - 2]
        guard minutesPart.count == 2,
              minutesPart.allSatisfy(\.isASCIIDigit),
              let minutes = Int(minutesPart), minutes < 60 else { return nil }
        var hours = 0
        if parts.count == 3 {
            let hoursPart = parts[0]
            guard (2...6).contains(hoursPart.count),
                  hoursPart.allSatisfy(\.isASCIIDigit),
                  let parsedHours = Int(hoursPart) else { return nil }
            hours = parsedHours
        }
        let wholeSeconds = hours * 3_600 + minutes * 60 + seconds
        if fractionDigitCount <= 3 {
            // Whole milliseconds: one correctly rounded division, so
            // `00:00:01.234` equals the literal `1.234` bit for bit.
            let milliseconds = fractionValue * Int(pow(10, Double(3 - fractionDigitCount)))
            return Double(wholeSeconds * 1_000 + milliseconds) / 1_000
        }
        return Double(wholeSeconds) + Double(fractionValue) / pow(10, Double(fractionDigitCount))
    }

    // MARK: - Payload

    private static func decodePayloadLine(_ raw: String, voice: inout String?) -> RawLine {
        var output = ""
        var lineVoice: String??
        var index = raw.startIndex
        while index < raw.endIndex {
            let character = raw[index]
            if character == "<",
               let close = raw[index...].firstIndex(of: ">"),
               let tag = tagBody(raw, open: index, close: close) {
                apply(tag: tag, to: &voice)
                index = raw.index(after: close)
                continue
            }
            output.append(character)
            if lineVoice == nil, !character.isWhitespace { lineVoice = .some(voice) }
            index = raw.index(after: index)
        }
        let text = SubtitleTextPolicy.normalizeImportedText(unescape(output))
        return RawLine(text: text, voiceName: (lineVoice ?? nil))
    }

    /// Returns the tag text only when `<` really opens a WebVTT tag (a letter,
    /// `/` or digit follows), so a stray `a < b > c` keeps its characters.
    private static func tagBody(
        _ raw: String,
        open: String.Index,
        close: String.Index
    ) -> String? {
        let bodyStart = raw.index(after: open)
        guard bodyStart < close else { return nil }
        let first = raw[bodyStart]
        guard first == "/" || first.isASCIILetter || first.isASCIIDigit else { return nil }
        return String(raw[bodyStart..<close])
    }

    private static func apply(tag: String, to voice: inout String?) {
        let trimmed = tag.trimmingCharacters(in: .whitespaces)
        if trimmed == "/v" {
            voice = nil
            return
        }
        guard trimmed.hasPrefix("v") else { return }
        let rest = trimmed.dropFirst()
        guard rest.isEmpty || rest.first == "." || rest.first == " " || rest.first == "\t" else {
            return
        }
        // `<v.loud Name>`: classes run to the first whitespace; the rest is the name.
        let afterClasses = rest.drop(while: { !($0 == " " || $0 == "\t") })
        let name = unescape(String(afterClasses)).trimmingCharacters(in: .whitespacesAndNewlines)
        voice = name.isEmpty ? nil : name
    }

    private static let entities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'",
        "nbsp": " ", "lrm": "", "rlm": ""
    ]

    /// Single-pass entity decode so `&amp;lt;` becomes `&lt;`, not `<`.
    static func unescape(_ value: String) -> String {
        guard value.contains("&") else { return value }
        var output = ""
        var index = value.startIndex
        while index < value.endIndex {
            if value[index] == "&",
               let semicolon = value[index...].firstIndex(of: ";"),
               value.distance(from: index, to: semicolon) <= 6 {
                let name = String(value[value.index(after: index)..<semicolon])
                if let replacement = entities[name] {
                    output += replacement
                    index = value.index(after: semicolon)
                    continue
                }
            }
            output.append(value[index])
            index = value.index(after: index)
        }
        return output
    }

    // MARK: - Speakers and segments

    private static func build(_ cues: [RawCue]) -> Document {
        let slotByName = speakerSlots(for: cues)
        var segments: [SubtitleSegment] = []
        segments.reserveCapacity(cues.count)
        for (offset, cue) in cues.enumerated() {
            // One raw line may split into several display lines (inline
            // speaker dashes); each keeps the voice of the line it came from.
            var texts: [String] = []
            var assignments: [String?] = []
            for line in cue.lines {
                let slotID = line.voiceName.flatMap { slotByName[nameKey($0)] }
                for piece in line.text.components(separatedBy: "\n") where !piece.isEmpty {
                    texts.append(piece)
                    assignments.append(slotID)
                }
            }
            guard !texts.isEmpty else { continue }
            segments.append(
                SubtitleSegment(
                    index: offset + 1,
                    start: cue.start,
                    end: cue.end,
                    text: texts.joined(separator: "\n"),
                    detail: nil,
                    speakerLineAssignments: assignments
                )
            )
        }
        let names = distinctVoiceNames(in: cues)
        let unassigned = names.filter { slotByName[nameKey($0)] == nil }.count
        return Document(segments: segments, unassignedSpeakerNameCount: unassigned)
    }

    private static func nameKey(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func distinctVoiceNames(in cues: [RawCue]) -> [String] {
        var seen: Set<String> = []
        var names: [String] = []
        for cue in cues {
            for line in cue.lines {
                guard let name = line.voiceName, seen.insert(nameKey(name)).inserted else { continue }
                names.append(name)
            }
        }
        return names
    }

    /// Names such as `Speaker 2` / `S2` / `spk3` claim their numbered slot (this
    /// is exactly what `WebVTTFormatter` writes, so an export re-imports onto the
    /// same slots). Any other name takes the next free slot in order of first
    /// appearance; names beyond the available slots keep their text without a
    /// speaker.
    private static func speakerSlots(for cues: [RawCue]) -> [String: String] {
        let slots = SpeakerPresentation.slots
        let names = distinctVoiceNames(in: cues)
        var result: [String: String] = [:]
        var taken: Set<String> = []
        for name in names {
            guard let number = explicitSlotNumber(in: name),
                  slots.indices.contains(number - 1) else { continue }
            let slotID = slots[number - 1].id
            guard taken.insert(slotID).inserted else { continue }
            result[nameKey(name)] = slotID
        }
        var freeSlots = slots.map(\.id).filter { !taken.contains($0) }[...]
        for name in names where result[nameKey(name)] == nil {
            guard let slotID = freeSlots.popFirst() else { break }
            result[nameKey(name)] = slotID
        }
        return result
    }

    private static func explicitSlotNumber(in name: String) -> Int? {
        let lowered = nameKey(name)
        for prefix in ["speaker", "spk", "s"] where lowered.hasPrefix(prefix) {
            let digits = lowered.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
            guard !digits.isEmpty, digits.allSatisfy(\.isASCIIDigit), digits.count <= 2 else {
                continue
            }
            return Int(digits)
        }
        return nil
    }
}

private extension Character {
    nonisolated var isASCIIDigit: Bool { ("0"..."9").contains(self) }
    nonisolated var isASCIILetter: Bool {
        ("a"..."z").contains(self) || ("A"..."Z").contains(self)
    }
}
