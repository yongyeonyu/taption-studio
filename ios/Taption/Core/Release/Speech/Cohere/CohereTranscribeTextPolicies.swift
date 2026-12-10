import Foundation

// CTR1208A03: text-side rules of the Cohere engine. Everything here is pure,
// so the unit planner, the window seam, the repetition check and the chunk
// mapper are tested without a model.

/// One span of speech the engine decodes in one go.
nonisolated struct CohereTranscribeDecodeUnit: Equatable, Sendable {
    let range: RecognitionTimeRange

    /// Longer than one model window: decoded as overlapping windows.
    var isLong: Bool { range.duration > CohereTranscribeDecodePlanner.maximumWindowSeconds }
}

nonisolated struct CohereTranscribeDecodePlan: Equatable, Sendable {
    let units: [CohereTranscribeDecodeUnit]
    /// Speech sections too short to decode on their own.
    let droppedShortRangeCount: Int
}

/// Turns the app's speech sections into decode units (owner 2026-12-08: one
/// run per speech section; its start and end are the subtitle times).
nonisolated enum CohereTranscribeDecodePlanner {
    /// The model's window (`max_audio_clip_s`) and the upstream overlap.
    static let maximumWindowSeconds: TimeInterval = 35
    static let windowOverlapSeconds: TimeInterval = 5
    static var windowHopSeconds: TimeInterval { maximumWindowSeconds - windowOverlapSeconds }
    /// Sections closer than this are one utterance.
    static let mergeGapSeconds: TimeInterval = 0.35
    /// Merging never grows a unit past this, so a pause is used as a unit
    /// boundary whenever there is one.
    static let preferredMaximumUnitSeconds: TimeInterval = 30
    static let minimumUnitSeconds: TimeInterval = 0.15

    static func plan(
        speechRanges: [RecognitionTimeRange],
        duration: TimeInterval
    ) -> CohereTranscribeDecodePlan {
        let limit = max(0, duration)
        let cleaned = speechRanges
            .filter { $0.start.isFinite && $0.end.isFinite }
            .map { RecognitionTimeRange(start: max(0, $0.start), end: min(limit, $0.end)) }
            .filter { $0.end > $0.start }
            .sorted { $0.start < $1.start }

        var merged: [RecognitionTimeRange] = []
        for range in cleaned {
            guard let last = merged.last else {
                merged.append(range)
                continue
            }
            if range.start <= last.end {
                // Overlapping sections are one section whatever its length.
                merged[merged.count - 1] = RecognitionTimeRange(
                    start: last.start, end: max(last.end, range.end)
                )
            } else if range.start - last.end <= mergeGapSeconds,
                      range.end - last.start <= preferredMaximumUnitSeconds {
                merged[merged.count - 1] = RecognitionTimeRange(start: last.start, end: range.end)
            } else {
                merged.append(range)
            }
        }
        let kept = merged.filter { $0.duration >= minimumUnitSeconds }
        return CohereTranscribeDecodePlan(
            units: kept.map(CohereTranscribeDecodeUnit.init(range:)),
            droppedShortRangeCount: merged.count - kept.count
        )
    }

    /// 35 s windows with a 30 s hop over a long unit. A short unit is its own
    /// single window.
    static func windows(for unit: CohereTranscribeDecodeUnit) -> [RecognitionTimeRange] {
        guard unit.isLong else { return [unit.range] }
        var windows: [RecognitionTimeRange] = []
        var start = unit.range.start
        while true {
            let end = min(unit.range.end, start + maximumWindowSeconds)
            windows.append(RecognitionTimeRange(start: start, end: end))
            if end >= unit.range.end { break }
            start += windowHopSeconds
        }
        return windows
    }

    /// The time span each window's kept text stands for: seams sit in the
    /// middle of the overlap.
    static func ownedRanges(
        for windows: [RecognitionTimeRange],
        in unit: CohereTranscribeDecodeUnit
    ) -> [RecognitionTimeRange] {
        guard windows.count > 1 else { return [unit.range] }
        return windows.indices.map { index in
            let start = index == 0
                ? unit.range.start
                : windows[index].start + windowOverlapSeconds / 2
            let end = index == windows.count - 1
                ? unit.range.end
                : windows[index + 1].start + windowOverlapSeconds / 2
            return RecognitionTimeRange(start: start, end: max(start, end))
        }
    }
}

/// Shared tokenisation: words for spaced scripts, characters for scripts
/// written without spaces.
nonisolated enum CohereTranscribeTextTokens {
    static func isSpaceless(_ text: String) -> Bool {
        var letters = 0
        var spaceless = 0
        for scalar in text.unicodeScalars where scalar.properties.isAlphabetic {
            letters += 1
            switch scalar.value {
            case 0x3040 ... 0x30FF, 0x3400 ... 0x4DBF, 0x4E00 ... 0x9FFF, 0xF900 ... 0xFAFF:
                spaceless += 1
            default:
                break
            }
        }
        return letters > 0 && spaceless * 2 > letters
    }

    static func tokens(_ text: String, spaceless: Bool) -> [String] {
        if spaceless {
            return text.filter { !$0.isWhitespace }.map(String.init)
        }
        return text.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    static func joined(_ tokens: [String], spaceless: Bool) -> String {
        tokens.joined(separator: spaceless ? "" : " ")
    }

    /// Comparison key: case and punctuation do not make two words different.
    static func key(_ token: String) -> String {
        let stripped = token.lowercased().unicodeScalars.filter {
            CharacterSet.alphanumerics.contains($0)
        }
        return stripped.isEmpty ? token.lowercased() : String(String.UnicodeScalarView(stripped))
    }
}

/// Joins the texts of overlapping windows. Both windows heard the overlap, so
/// its words appear twice; the seam is the longest run they share.
nonisolated enum CohereTranscribeTextStitcher {
    struct Result: Equatable, Sendable {
        /// Text kept from each window, in order.
        let pieces: [String]
        /// Seams where no shared run was found. Nothing is dropped there, so
        /// the overlap may read twice; the count is reported.
        let unmatchedSeamCount: Int

        var text: String {
            let kept = pieces.filter { !$0.isEmpty }
            let spaceless = CohereTranscribeTextTokens.isSpaceless(kept.joined())
            return kept.joined(separator: spaceless ? "" : " ")
        }
    }

    static let wordSearchSpan = 48
    static let characterSearchSpan = 140
    static let minimumWordRun = 3
    static let minimumCharacterRun = 5

    static func stitch(_ windowTexts: [String]) -> Result {
        let texts = windowTexts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard texts.count > 1 else {
            return Result(pieces: texts, unmatchedSeamCount: 0)
        }
        let spaceless = CohereTranscribeTextTokens.isSpaceless(texts.joined())
        var tokenLists = texts.map { CohereTranscribeTextTokens.tokens($0, spaceless: spaceless) }
        var unmatched = 0
        for index in 0 ..< tokenLists.count - 1 {
            let left = tokenLists[index]
            let right = tokenLists[index + 1]
            guard !left.isEmpty, !right.isEmpty else { continue }
            guard let seam = seam(left: left, right: right, spaceless: spaceless) else {
                unmatched += 1
                continue
            }
            // The earlier window's audio stops inside the overlap, and the
            // model closes a sentence it could not hear the rest of
            // ("frame so."). The later window heard how it went on, so when
            // its copy of the last shared token does not end a sentence, that
            // copy is the one kept.
            let sentenceEndsAtSeam = right[seam.rightEnd - 1].last
                .map(CohereTranscribeChunkMapper.sentenceEnders.contains) ?? false
            let carried = sentenceEndsAtSeam ? 0 : 1
            tokenLists[index] = Array(left[..<(seam.leftEnd - carried)])
            tokenLists[index + 1] = Array(right[(seam.rightEnd - carried)...])
        }
        return Result(
            pieces: tokenLists.map { CohereTranscribeTextTokens.joined($0, spaceless: spaceless) },
            unmatchedSeamCount: unmatched
        )
    }

    /// The shared run: token offsets just past its end in `left` and in
    /// `right`.
    static func seam(
        left: [String],
        right: [String],
        spaceless: Bool
    ) -> (leftEnd: Int, rightEnd: Int)? {
        let span = spaceless ? characterSearchSpan : wordSearchSpan
        let minimumRun = spaceless ? minimumCharacterRun : minimumWordRun
        let leftOffset = max(0, left.count - span)
        let tail = left[leftOffset...].map(CohereTranscribeTextTokens.key)
        let head = right.prefix(span).map(CohereTranscribeTextTokens.key)
        guard !tail.isEmpty, !head.isEmpty else { return nil }

        var best = (length: 0, tailEnd: 0, headEnd: 0)
        var previous = [Int](repeating: 0, count: head.count + 1)
        for tailIndex in 1 ... tail.count {
            var current = [Int](repeating: 0, count: head.count + 1)
            for headIndex in 1 ... head.count where tail[tailIndex - 1] == head[headIndex - 1] {
                let length = previous[headIndex - 1] + 1
                current[headIndex] = length
                if length > best.length {
                    best = (length, tailIndex, headIndex)
                }
            }
            previous = current
        }
        guard best.length >= minimumRun else { return nil }
        return (leftOffset + best.tailEnd, best.headEnd)
    }
}

/// The 2.0 checkpoints decode greedily with no anti-loop filter, so a window
/// can fall into repeating one phrase. This finds a phrase repeated back to
/// back and keeps one copy.
nonisolated enum CohereTranscribeRepetitionGuard {
    struct Result: Equatable, Sendable {
        let text: String
        /// Repeated copies removed.
        let collapsedRepeatCount: Int
        /// Most of the text was one loop: the window should be decoded again.
        let isDegenerate: Bool
    }

    static let maximumWordPhrase = 8
    static let maximumCharacterPhrase = 12
    /// "no no no" is speech; four in a row of one word is treated as a loop.
    static let singleWordRepeatThreshold = 4
    static let phraseRepeatThreshold = 3
    static let characterPhraseRepeatThreshold = 4
    static let degenerateMinimumTokens = 12

    static func collapse(_ text: String) -> Result {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let spaceless = CohereTranscribeTextTokens.isSpaceless(trimmed)
        var tokens = CohereTranscribeTextTokens.tokens(trimmed, spaceless: spaceless)
        let originalCount = tokens.count
        guard originalCount > 1 else {
            return Result(text: trimmed, collapsedRepeatCount: 0, isDegenerate: false)
        }
        var collapsed = 0
        let lengths = spaceless
            ? Array(2 ... maximumCharacterPhrase)
            : Array(1 ... maximumWordPhrase)
        for length in lengths {
            let threshold: Int
            if spaceless {
                threshold = characterPhraseRepeatThreshold
            } else {
                threshold = length == 1 ? singleWordRepeatThreshold : phraseRepeatThreshold
            }
            let keys = tokens.map(CohereTranscribeTextTokens.key)
            var output: [String] = []
            output.reserveCapacity(tokens.count)
            var index = 0
            while index < tokens.count {
                guard index + length <= tokens.count else {
                    output.append(contentsOf: tokens[index...])
                    break
                }
                var repeats = 1
                while index + (repeats + 1) * length <= tokens.count,
                      keys[index ..< index + length]
                          .elementsEqual(keys[index + repeats * length ..< index + (repeats + 1) * length]) {
                    repeats += 1
                }
                if repeats >= threshold {
                    output.append(contentsOf: tokens[index ..< index + length])
                    collapsed += repeats - 1
                    index += repeats * length
                } else {
                    output.append(tokens[index])
                    index += 1
                }
            }
            tokens = output
        }
        guard collapsed > 0 else {
            return Result(text: trimmed, collapsedRepeatCount: 0, isDegenerate: false)
        }
        let removed = originalCount - tokens.count
        return Result(
            text: CohereTranscribeTextTokens.joined(tokens, spaceless: spaceless),
            collapsedRepeatCount: collapsed,
            isDegenerate: originalCount >= degenerateMinimumTokens && removed * 2 >= originalCount
        )
    }
}

/// One subtitle-sized piece of a decode unit, in media seconds.
nonisolated struct CohereTranscribeChunk: Equatable, Sendable {
    let startTime: TimeInterval
    let endTime: TimeInterval
    let text: String
    /// False for the unit's own edges (speech-section times). True when this
    /// edge was placed inside a unit by character share: the engine gives no
    /// time inside a unit, so that edge is an estimate and is never word
    /// evidence.
    let startIsEstimated: Bool
    let endIsEstimated: Bool
}

/// Splits a unit's text into sentences. The unit's edges are real; sentence
/// edges inside it are estimated by character share and marked so.
nonisolated enum CohereTranscribeChunkMapper {
    static let minimumSentenceSeconds: TimeInterval = 0.8
    static let sentenceEnders: Set<Character> = [".", "?", "!", "。", "？", "！", "…"]

    static func sentences(in text: String) -> [String] {
        var result: [String] = []
        var current = ""
        let characters = Array(text)
        for (index, character) in characters.enumerated() {
            current.append(character)
            guard sentenceEnders.contains(character) else { continue }
            let next = index + 1 < characters.count ? characters[index + 1] : nil
            // "3.5" and "..." stay inside one sentence.
            if let next, !next.isWhitespace, next.isASCII { continue }
            let trimmed = current.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { result.append(trimmed) }
            current = ""
        }
        let rest = current.trimmingCharacters(in: .whitespacesAndNewlines)
        if !rest.isEmpty { result.append(rest) }
        return result
    }

    static func chunks(text: String, range: RecognitionTimeRange) -> [CohereTranscribeChunk] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, range.end > range.start else { return [] }
        var parts = sentences(in: trimmed)
        guard parts.count > 1 else {
            return [CohereTranscribeChunk(
                startTime: range.start, endTime: range.end, text: trimmed,
                startIsEstimated: false, endIsEstimated: false
            )]
        }
        func weight(_ part: String) -> Double {
            Double(max(1, part.filter { !$0.isWhitespace }.count))
        }
        let spaceless = CohereTranscribeTextTokens.isSpaceless(trimmed)
        // A sentence whose share of the unit is too short to read joins its
        // neighbour instead of becoming a flash of a subtitle.
        var merged = true
        while merged, parts.count > 1 {
            merged = false
            let total = parts.reduce(0) { $0 + weight($1) }
            for index in parts.indices where range.duration * weight(parts[index]) / total < minimumSentenceSeconds {
                let target = index == 0 ? 1 : index - 1
                let low = min(index, target)
                let joined = parts[low] + (spaceless ? "" : " ") + parts[low + 1]
                parts.replaceSubrange(low ... low + 1, with: [joined])
                merged = true
                break
            }
        }
        let total = parts.reduce(0) { $0 + weight($1) }
        var chunks: [CohereTranscribeChunk] = []
        var consumed = 0.0
        for (index, part) in parts.enumerated() {
            let start = range.start + range.duration * consumed / total
            consumed += weight(part)
            let end = index == parts.count - 1
                ? range.end
                : range.start + range.duration * consumed / total
            chunks.append(CohereTranscribeChunk(
                startTime: start, endTime: end, text: part,
                startIsEstimated: index > 0, endIsEstimated: index < parts.count - 1
            ))
        }
        return chunks
    }
}
