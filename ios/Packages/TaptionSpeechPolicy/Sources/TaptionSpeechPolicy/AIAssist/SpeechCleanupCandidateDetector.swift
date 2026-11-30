import Foundation

// AIASST1128 feature 4 (on-device tier): filler, long-silence and sparse-speech
// candidates from subtitle cues and VAD speech regions. Frame-native and
// UI-free. It only proposes; the timeline owner applies an accepted cut plan
// as one undo step. Canonical subtitle text and timing are never rewritten here.

/// Half-open frame range `[start, end)`.
public struct SpeechCleanupFrameRange: Equatable, Hashable, Sendable {
    public let start: Int
    public let end: Int

    public init(start: Int, end: Int) {
        self.start = start
        self.end = max(start, end)
    }

    public var length: Int { end - start }
    public var isEmpty: Bool { end <= start }

    public func overlap(with other: SpeechCleanupFrameRange) -> Int {
        max(0, min(end, other.end) - max(start, other.start))
    }
}

public struct SpeechCleanupWord: Equatable, Sendable {
    public let text: String
    public let range: SpeechCleanupFrameRange

    public init(text: String, range: SpeechCleanupFrameRange) {
        self.text = text
        self.range = range
    }
}

public struct SpeechCleanupCue: Equatable, Sendable {
    public let id: UUID
    public let range: SpeechCleanupFrameRange
    public let text: String
    /// Word timings when the recognizer produced them; empty otherwise.
    public let words: [SpeechCleanupWord]
    /// User-locked cues are never proposed for a cut.
    public let isLocked: Bool

    public init(
        id: UUID,
        range: SpeechCleanupFrameRange,
        text: String,
        words: [SpeechCleanupWord] = [],
        isLocked: Bool = false
    ) {
        self.id = id
        self.range = range
        self.text = text
        self.words = words
        self.isLocked = isLocked
    }
}

public enum SpeechCleanupCandidateKind: String, Equatable, Hashable, Sendable, CaseIterable {
    /// A whole cue made only of fillers ("음…", "어 그니까", "um, like").
    case fillerCue = "filler_cue"
    /// One hesitation word inside a cue with word timings.
    case fillerWord = "filler_word"
    /// A gap with neither VAD speech nor caption text, padded on both sides.
    case longSilence = "long_silence"
    /// A stretch where speech covers little of the window. Marked for review,
    /// never part of the default one-tap cut.
    case sparseSpeech = "sparse_speech"

    public var isCutSuggested: Bool { self != .sparseSpeech }
}

public struct SpeechCleanupCandidate: Equatable, Hashable, Sendable, Identifiable {
    public let kind: SpeechCleanupCandidateKind
    public let range: SpeechCleanupFrameRange
    public let cueID: UUID?
    public let matchedText: String?
    public let score: Double

    public var id: String { "\(kind.rawValue):\(range.start)-\(range.end)" }
}

public struct SpeechCleanupConfiguration: Equatable, Sendable {
    public var framesPerSecond: Double
    public var longSilenceSeconds: Double
    /// Kept on each side of a silence cut so breaths and word tails survive.
    public var keepPaddingSeconds: Double
    public var sparseWindowSeconds: Double
    public var sparseSpeechRatio: Double
    public var minimumCutFrames: Int

    public init(
        framesPerSecond: Double,
        longSilenceSeconds: Double = 1.2,
        keepPaddingSeconds: Double = 0.2,
        sparseWindowSeconds: Double = 8,
        sparseSpeechRatio: Double = 0.25,
        minimumCutFrames: Int = 2
    ) {
        self.framesPerSecond = framesPerSecond
        self.longSilenceSeconds = longSilenceSeconds
        self.keepPaddingSeconds = keepPaddingSeconds
        self.sparseWindowSeconds = sparseWindowSeconds
        self.sparseSpeechRatio = sparseSpeechRatio
        self.minimumCutFrames = minimumCutFrames
    }

    func frames(_ seconds: Double) -> Int {
        guard framesPerSecond.isFinite, framesPerSecond > 0 else { return 0 }
        return Int((seconds * framesPerSecond).rounded())
    }
}

/// Filler vocabulary. Hesitations are safe to cut word by word; discourse
/// markers are content words often enough that only a cue made entirely of
/// fillers is proposed.
public struct SpeechCleanupFillerLexicon: Equatable, Sendable {
    public let hesitations: Set<String>
    public let discourseMarkers: Set<String>

    public init(hesitations: Set<String>, discourseMarkers: Set<String>) {
        self.hesitations = Set(hesitations.map(Self.normalize))
        self.discourseMarkers = Set(discourseMarkers.map(Self.normalize))
    }

    public static let standard = SpeechCleanupFillerLexicon(
        hesitations: [
            "음", "으음", "어", "으", "아", "에", "흠", "엄",
            "um", "uh", "er", "erm", "ah", "hm", "mm", "eh"
        ],
        // "그"/"저" are also demonstratives ("그 사람"), so never word-level.
        discourseMarkers: [
            "그", "저", "막", "약간", "뭐", "저기", "그니까", "그러니까", "이제", "뭐지", "그게",
            "like", "so", "well", "you know", "i mean"
        ]
    )

    /// Lowercases and collapses repeated letters, so "음음", "어어어" and
    /// "ummm" match their single form.
    public static func normalize(_ token: String) -> String {
        var out = ""
        var previous: Character?
        for character in token.lowercased() where character != previous {
            out.append(character)
            previous = character
        }
        return out
    }

    func isHesitation(_ token: String) -> Bool {
        hesitations.contains(Self.normalize(token))
    }

    func isFiller(_ token: String) -> Bool {
        let normalized = Self.normalize(token)
        return hesitations.contains(normalized) || discourseMarkers.contains(normalized)
    }

    /// True when every token of `text` is a filler (multi-word markers such as
    /// "you know" are matched greedily first).
    func isFillerOnly(_ text: String) -> Bool {
        let tokens = SpeechCleanupCandidateDetector.tokens(in: text)
        guard !tokens.isEmpty else { return false }
        var index = 0
        while index < tokens.count {
            if index + 1 < tokens.count,
               discourseMarkers.contains(Self.normalize(tokens[index] + " " + tokens[index + 1])) {
                index += 2
                continue
            }
            guard isFiller(tokens[index]) else { return false }
            index += 1
        }
        return true
    }
}

public enum SpeechCleanupCandidateDetector {
    public static func detect(
        cues: [SpeechCleanupCue],
        speechRegions: [SpeechCleanupFrameRange],
        totalFrames: Int,
        configuration: SpeechCleanupConfiguration,
        lexicon: SpeechCleanupFillerLexicon = .standard
    ) -> [SpeechCleanupCandidate] {
        guard totalFrames > 0, configuration.framesPerSecond > 0 else { return [] }
        let timeline = SpeechCleanupFrameRange(start: 0, end: totalFrames)
        var candidates: [SpeechCleanupCandidate] = []

        var fillerCueIDs: Set<UUID> = []
        for cue in cues where !cue.isLocked && !cue.range.isEmpty {
            if lexicon.isFillerOnly(cue.text) {
                fillerCueIDs.insert(cue.id)
                let allHesitation = tokens(in: cue.text).allSatisfy(lexicon.isHesitation)
                // PKGPRP1130: a cue wholly outside the timeline has nothing to cut.
                guard !clamp(cue.range, to: timeline).isEmpty else { continue }
                candidates.append(SpeechCleanupCandidate(
                    kind: .fillerCue,
                    range: clamp(cue.range, to: timeline),
                    cueID: cue.id,
                    matchedText: cue.text,
                    score: allHesitation ? 0.9 : 0.7
                ))
                continue
            }
            for word in cue.words where !word.range.isEmpty {
                let wordTokens = tokens(in: word.text)
                guard wordTokens.count == 1, lexicon.isHesitation(wordTokens[0]) else { continue }
                guard !clamp(word.range, to: timeline).isEmpty else { continue }
                candidates.append(SpeechCleanupCandidate(
                    kind: .fillerWord,
                    range: clamp(word.range, to: timeline),
                    cueID: cue.id,
                    matchedText: word.text,
                    score: 0.8
                ))
            }
        }

        // Speech = VAD regions plus every non-filler caption, so a VAD miss can
        // never propose cutting captioned words. Locked cues always protect.
        let protected = cues
            .filter { !fillerCueIDs.contains($0.id) || $0.isLocked }
            .map(\.range)
        let speech = union(speechRegions + protected).map { clamp($0, to: timeline) }.filter { !$0.isEmpty }

        let silenceFrames = configuration.frames(configuration.longSilenceSeconds)
        let padding = configuration.frames(configuration.keepPaddingSeconds)
        var silences: [SpeechCleanupFrameRange] = []
        for gap in complement(of: speech, within: timeline) where gap.length >= max(1, silenceFrames) {
            let start = gap.start == 0 ? 0 : gap.start + padding
            let end = gap.end == totalFrames ? totalFrames : gap.end - padding
            let cut = SpeechCleanupFrameRange(start: start, end: end)
            guard cut.length >= configuration.minimumCutFrames else { continue }
            silences.append(cut)
            let reference = Double(max(1, configuration.frames(3)))
            candidates.append(SpeechCleanupCandidate(
                kind: .longSilence,
                range: cut,
                cueID: nil,
                matchedText: nil,
                score: min(1, Double(gap.length) / reference)
            ))
        }

        for span in sparseSpans(speech: speech, timeline: timeline, configuration: configuration) {
            // A span already fully proposed as silence is not repeated.
            let silent = silences.reduce(0) { $0 + $1.overlap(with: span) }
            guard silent < span.length else { continue }
            let covered = speech.reduce(0) { $0 + $1.overlap(with: span) }
            candidates.append(SpeechCleanupCandidate(
                kind: .sparseSpeech,
                range: span,
                cueID: nil,
                matchedText: nil,
                score: 1 - Double(covered) / Double(max(1, span.length))
            ))
        }

        return candidates.sorted {
            ($0.range.start, $0.range.end, $0.kind.rawValue) < ($1.range.start, $1.range.end, $1.kind.rawValue)
        }
    }

    /// Candidates a Pencil scrub selects: at least `minimumOverlap` of the
    /// candidate lies inside the scrubbed range (PENCIL1128 3.3 uses 30%).
    public static func candidates(
        _ candidates: [SpeechCleanupCandidate],
        coveredBy scrub: SpeechCleanupFrameRange,
        minimumOverlap: Double = 0.3
    ) -> [SpeechCleanupCandidate] {
        candidates.filter { candidate in
            guard candidate.range.length > 0 else { return false }
            return Double(candidate.range.overlap(with: scrub)) / Double(candidate.range.length) >= minimumOverlap
        }
    }

    /// The one-tap cut plan: merged, sorted ranges of the cut-suggested
    /// candidates minus locked ranges, dropping slivers.
    public static func cutPlan(
        for candidates: [SpeechCleanupCandidate],
        excluding locked: [SpeechCleanupFrameRange] = [],
        minimumCutFrames: Int = 2
    ) -> [SpeechCleanupFrameRange] {
        let ranges = union(candidates.filter { $0.kind.isCutSuggested }.map(\.range))
        let lockedUnion = union(locked)
        return ranges
            .flatMap { subtract(lockedUnion, from: $0) }
            .filter { $0.length >= max(1, minimumCutFrames) }
    }

    // MARK: - Helpers

    static func tokens(in text: String) -> [String] {
        let separators = CharacterSet.whitespacesAndNewlines
            .union(.punctuationCharacters)
            .union(.symbols)
        return text.components(separatedBy: separators).filter { !$0.isEmpty }
    }

    static func clamp(_ range: SpeechCleanupFrameRange, to bounds: SpeechCleanupFrameRange) -> SpeechCleanupFrameRange {
        SpeechCleanupFrameRange(start: max(range.start, bounds.start), end: min(range.end, bounds.end))
    }

    static func union(_ ranges: [SpeechCleanupFrameRange]) -> [SpeechCleanupFrameRange] {
        var merged: [SpeechCleanupFrameRange] = []
        for range in ranges.filter({ !$0.isEmpty }).sorted(by: { ($0.start, $0.end) < ($1.start, $1.end) }) {
            if let last = merged.last, range.start <= last.end {
                merged[merged.count - 1] = SpeechCleanupFrameRange(start: last.start, end: max(last.end, range.end))
            } else {
                merged.append(range)
            }
        }
        return merged
    }

    static func complement(
        of sortedUnion: [SpeechCleanupFrameRange],
        within bounds: SpeechCleanupFrameRange
    ) -> [SpeechCleanupFrameRange] {
        var gaps: [SpeechCleanupFrameRange] = []
        var cursor = bounds.start
        for range in sortedUnion {
            // PKGPRP1130: a range that starts at or past the end of `bounds`
            // takes nothing away; without this stop the gap ran on to it.
            guard range.start < bounds.end else { break }
            if range.start > cursor { gaps.append(SpeechCleanupFrameRange(start: cursor, end: range.start)) }
            cursor = max(cursor, range.end)
        }
        if cursor < bounds.end { gaps.append(SpeechCleanupFrameRange(start: cursor, end: bounds.end)) }
        return gaps
    }

    static func subtract(
        _ sortedUnion: [SpeechCleanupFrameRange],
        from range: SpeechCleanupFrameRange
    ) -> [SpeechCleanupFrameRange] {
        complement(of: sortedUnion, within: range)
    }

    static func sparseSpans(
        speech: [SpeechCleanupFrameRange],
        timeline: SpeechCleanupFrameRange,
        configuration: SpeechCleanupConfiguration
    ) -> [SpeechCleanupFrameRange] {
        let window = configuration.frames(configuration.sparseWindowSeconds)
        guard window > 0, timeline.length >= window else { return [] }
        let hop = max(1, window / 2)
        var flagged: [SpeechCleanupFrameRange] = []
        var start = timeline.start
        while start + window <= timeline.end {
            let probe = SpeechCleanupFrameRange(start: start, end: start + window)
            let covered = speech.reduce(0) { $0 + $1.overlap(with: probe) }
            // A window with no speech at all is a silence, not "sparse speech".
            if covered > 0, Double(covered) / Double(window) < configuration.sparseSpeechRatio {
                flagged.append(probe)
            }
            start += hop
        }
        return union(flagged)
    }
}
