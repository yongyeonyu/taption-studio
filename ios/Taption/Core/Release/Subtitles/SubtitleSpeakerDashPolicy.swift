import Foundation

/// AISS-style dual-speaker dash formatting.
///
/// When a single subtitle cue carries two or more distinct speakers across its
/// display lines, each speaker turn is prefixed with `"- "`:
///
/// ```
/// - Speaker A dialogue
/// - Speaker B dialogue
/// ```
///
/// The policy is purely a display-layer decorator: it operates on the
/// already-split display lines and their resolved per-line speaker IDs. It never
/// mutates the stored subtitle text, so undo/persistence behavior is unchanged —
/// this mirrors how `SpeakerDecoratedTextLayout` treats prefixes/avatars.
enum SubtitleSpeakerDashPolicy {
    nonisolated static let dashPrefix = "- "

    /// The minimum number of distinct, non-nil speakers a cue must contain before
    /// any dash prefix is emitted. Single-speaker cues stay unprefixed (AISS rule).
    nonisolated static let minimumDistinctSpeakers = 2

    /// Returns, per display line, the `"- "` prefix when that line begins a new
    /// speaker turn — but only when the cue as a whole contains
    /// `minimumDistinctSpeakers` or more distinct speakers. Lines that continue an
    /// ongoing speaker turn, or that have no assigned speaker, return `nil`.
    ///
    /// A "new speaker turn" is the first line of a run of identical speaker IDs,
    /// using the same turn-boundary definition as `SpeakerDecoratedTextLayout`
    /// (a line whose speaker differs from the previous line's speaker).
    nonisolated static func dashPrefixes(forLineSpeakerIDs speakerIDs: [String?]) -> [String?] {
        guard hasMultipleSpeakers(speakerIDs) else {
            return Array(repeating: nil, count: speakerIDs.count)
        }

        var previousSpeakerID: String?
        var result: [String?] = []
        result.reserveCapacity(speakerIDs.count)
        for speakerID in speakerIDs {
            let startsNewTurn = speakerID != nil && speakerID != previousSpeakerID
            result.append(startsNewTurn ? dashPrefix : nil)
            previousSpeakerID = speakerID
        }
        return result
    }

    /// Whether the cue contains at least `minimumDistinctSpeakers` distinct,
    /// non-nil speakers — i.e. whether dash formatting applies at all.
    nonisolated static func hasMultipleSpeakers(_ speakerIDs: [String?]) -> Bool {
        var distinct = Set<String>()
        for speakerID in speakerIDs {
            guard let speakerID else { continue }
            distinct.insert(speakerID)
            if distinct.count >= minimumDistinctSpeakers {
                return true
            }
        }
        return false
    }
}
