import Foundation

/// Video-free `.txt` script → provisional timed subtitle draft.
///
/// Owner intent (2026-07-09): support TXT only. Each non-empty newline becomes
/// one subtitle line; the duration is estimated from the line's character count
/// using a language-specific reading/narration speed. Generated subtitles always
/// start at `00:00:00.000`, are laid out sequentially (blank lines are ignored,
/// they do not create pauses/gaps), and are explicitly provisional timing — not
/// speech-recognition proof.
///
/// This type is pure/`nonisolated` so it can be unit-tested without a video,
/// player, or the editor pipeline. Wiring into import happens separately.
enum ScriptTextImport {
    /// `source` marker stamped on every generated segment so the rest of the app
    /// can treat the timing as a provisional draft.
    nonisolated static let subtitleSource = "script_txt_import"

    enum Language: String, Sendable, CaseIterable {
        case korean
        case english
    }

    struct TimingProfile: Equatable, Sendable {
        /// Characters consumed per second of reading/narration.
        let charactersPerSecond: Double
        let minDuration: TimeInterval
        let maxDuration: TimeInterval
    }

    /// Provisional fallback seeds when no desktop-learned profile is available
    /// (owner 2026-07-09). Tune after desktop-profile evidence.
    nonisolated static let fallbackProfiles: [Language: TimingProfile] = [
        .korean: TimingProfile(charactersPerSecond: 6.0, minDuration: 1.2, maxDuration: 6.5),
        .english: TimingProfile(charactersPerSecond: 13.0, minDuration: 1.2, maxDuration: 7.0)
    ]

    // MARK: - Lines

    /// Ordered, non-empty, whitespace-normalized lines from raw TXT.
    /// Blank / whitespace-only lines are dropped (they do not become segments or
    /// gaps). Line order is preserved.
    nonisolated static func scriptLines(from rawText: String) -> [String] {
        rawText
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{2028}", with: "\n")
            .replacingOccurrences(of: "\u{2029}", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map(collapseInlineWhitespace)
            .filter { !$0.isEmpty }
    }

    private nonisolated static func collapseInlineWhitespace(_ value: Substring) -> String {
        String(value)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: CharacterSet(charactersIn: " \t"))
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    // MARK: - Language

    /// Per-line language detection: any Hangul (syllables or Jamo) → Korean,
    /// otherwise English. Deterministic and mixed-script safe.
    nonisolated static func detectLanguage(of line: String) -> Language {
        for scalar in line.unicodeScalars {
            let value = scalar.value
            let isHangul =
                (0xAC00...0xD7A3).contains(value) || // Hangul syllables
                (0x1100...0x11FF).contains(value) || // Hangul Jamo
                (0x3130...0x318F).contains(value) || // Hangul Compatibility Jamo
                (0xA960...0xA97F).contains(value) || // Jamo Extended-A
                (0xD7B0...0xD7FF).contains(value)    // Jamo Extended-B
            if isHangul { return .korean }
        }
        return .english
    }

    // MARK: - Timing

    /// Learned profiles (desktop-observed averages) win when provided; otherwise
    /// the provisional fallback seed for the language is used.
    nonisolated static func timingProfile(
        for language: Language,
        learnedProfiles: [Language: TimingProfile]? = nil
    ) -> TimingProfile {
        if let learned = learnedProfiles?[language] {
            return learned
        }
        // fallbackProfiles covers every Language case; the `??` is a total guard.
        return fallbackProfiles[language]
            ?? TimingProfile(charactersPerSecond: 10.0, minDuration: 1.2, maxDuration: 7.0)
    }

    /// Duration for a line of `characterCount` characters under `profile`,
    /// clamped to the profile's min/max and rounded to whole milliseconds so the
    /// result is deterministic.
    nonisolated static func estimatedDuration(characterCount: Int, profile: TimingProfile) -> TimeInterval {
        let cps = profile.charactersPerSecond > 0 ? profile.charactersPerSecond : 1
        let raw = Double(max(0, characterCount)) / cps
        let clamped = min(profile.maxDuration, max(profile.minDuration, raw))
        return (clamped * 1000).rounded() / 1000
    }

    // MARK: - Learned packaging policy (L3)

    /// Suggested duration (seconds) for `text` under a learned packaging policy.
    ///
    /// Reuses the exact reading-speed model the Whisper packager applies to
    /// recognized captions — `compactCharCount(text) / maxCPS`, clamped to the
    /// policy's `[minDurationSec, hardMaxDurationSec]` band — so provisional
    /// script timing is paced the way the user's own captions are, not by a
    /// hand-tuned CPS seed. Character counting uses the policy's own compact
    /// measure (NFC, non-whitespace grapheme clusters), the same unit `maxCPS`
    /// was fitted against — not raw `String.count`. Rounded to whole
    /// milliseconds so the result is deterministic.
    nonisolated static func estimatedDuration(
        text: String,
        policy: FittedPackagingPolicy
    ) -> TimeInterval {
        let cps = policy.maxCPS > 0 ? policy.maxCPS : 0.1
        let chars = LearnedSubtitleStatisticsAggregator.compactCharCount(text)
        let raw = Double(chars) / cps
        let clamped = min(policy.hardMaxDurationSec, max(policy.minDurationSec, raw))
        return (clamped * 1000).rounded() / 1000
    }

    // MARK: - Segments

    /// Generate provisional `SubtitleSegment` rows from raw TXT. Lines are laid
    /// out back-to-back starting at `anchor` (default `0`); each segment's end is
    /// the next segment's start (no gaps).
    nonisolated static func makeSegments(
        from rawText: String,
        learnedProfiles: [Language: TimingProfile]? = nil,
        anchor: TimeInterval = 0
    ) -> [SubtitleSegment] {
        assembleSegments(from: rawText, anchor: anchor) { line, language in
            let profile = timingProfile(for: language, learnedProfiles: learnedProfiles)
            return estimatedDuration(characterCount: line.count, profile: profile)
        }
    }

    /// L3: generate provisional rows whose timing comes from a per-language
    /// learned packaging policy (`FittedPackagingPolicy`). Any language absent
    /// from `packagingPolicies` falls back to the CPS `learnedProfiles`/seed
    /// path, so callers may pass a partial map. Layout/anchor semantics are
    /// identical to the seed `makeSegments`.
    nonisolated static func makeSegments(
        from rawText: String,
        packagingPolicies: [Language: FittedPackagingPolicy],
        fallbackProfiles learnedProfiles: [Language: TimingProfile]? = nil,
        anchor: TimeInterval = 0
    ) -> [SubtitleSegment] {
        assembleSegments(from: rawText, anchor: anchor) { line, language in
            if let policy = packagingPolicies[language] {
                return estimatedDuration(text: line, policy: policy)
            }
            let profile = timingProfile(for: language, learnedProfiles: learnedProfiles)
            return estimatedDuration(characterCount: line.count, profile: profile)
        }
    }

    /// Shared assembly: one non-empty line → one back-to-back segment starting
    /// at `anchor`, with `duration` supplying each line's length. No gaps;
    /// `index` is 1-based. Keeps the two `makeSegments` entry points identical
    /// except for their timing source.
    private nonisolated static func assembleSegments(
        from rawText: String,
        anchor: TimeInterval,
        duration: (_ line: String, _ language: Language) -> TimeInterval
    ) -> [SubtitleSegment] {
        var cursor = max(0, anchor)
        var segments: [SubtitleSegment] = []
        for (offset, line) in scriptLines(from: rawText).enumerated() {
            let language = detectLanguage(of: line)
            let start = cursor
            let end = start + duration(line, language)
            segments.append(
                SubtitleSegment(
                    index: offset + 1,
                    start: start,
                    end: end,
                    text: line,
                    source: subtitleSource
                )
            )
            cursor = end
        }
        return segments
    }
}
