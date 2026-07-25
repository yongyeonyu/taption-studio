import Foundation

/// Attaches diarization results to subtitles as **attributes only**.
///
/// Owner decision (2026-07-25): speaker recognition must not touch canonical
/// subtitle timing. The earlier build merged an adjacent cross-speaker pair into
/// one two-line caption, which stretched the kept row's end to the absorbed
/// row's end and deleted a row — a direct conflict with the "preserve canonical
/// subtitle timing and editable text" contract. That merge is gone.
///
/// The guarantee is now positional and total: output count, order, ids, indices,
/// start, end, text, `isGap` and `source` are byte-identical to the input. Only
/// `speaker` and `speakerLineAssignments` may change.
nonisolated enum SpeakerDiarizationSubtitleAssembler {
    static func apply(
        assignments: [SpeakerDiarizationAssignment],
        to subtitles: [SubtitleSegment]
    ) -> SpeakerDiarizationSubtitleAssemblyResult {
        let speakerByID = Dictionary(
            assignments.map { ($0.segmentID, normalizedSpeakerID($0.speakerID)) },
            uniquingKeysWith: { _, newer in newer }
        )
        var twoLineDialogueCount = 0
        // Deliberately `map` over the caller's own order: no sort, no merge, no
        // insertion. Position i in equals position i out.
        let output = subtitles.map { segment -> SubtitleSegment in
            guard !segment.isGap,
                  let speaker = speakerByID[segment.id] else {
                return segment
            }
            guard isTwoTurnDialogueCaption(segment.text) else {
                return segment.updatingSpeaker(speaker)
            }
            twoLineDialogueCount += 1
            // A caption the author already wrote as two dialogue lines keeps its
            // exact text; only the per-line attribution is added, so the two-line
            // presentation is metadata rather than a rewrite.
            return segment.updatingSpeakerLineAssignments(
                [speaker, nextSpeaker(after: speaker)]
            )
        }
        return SpeakerDiarizationSubtitleAssemblyResult(
            subtitles: output,
            twoLineDialogueCount: twoLineDialogueCount
        )
    }

    /// True when the caption is *already rendered* as two dash-prefixed dialogue
    /// lines. The single-line "- A - B" form is intentionally excluded: turning it
    /// into two lines would edit the owner's text.
    static func isTwoTurnDialogueCaption(_ text: String) -> Bool {
        visibleDialogueLines(text).count == 2 && inlineDialogueTurns(text).count == 2
    }

    static func inlineDialogueTurns(_ text: String) -> [String] {
        let compact = text
            .replacingOccurrences(of: "\n", with: " ")
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard compact.hasPrefix("-") else { return [] }
        let components = compact
            .split(separator: "-", omittingEmptySubsequences: true)
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return components.count == 2 ? components : []
    }

    private static func visibleDialogueLines(_ text: String) -> [String] {
        text.split(whereSeparator: \.isNewline)
            .map {
                String($0)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .replacingOccurrences(of: #"^[-–—]\s*"#, with: "", options: .regularExpression)
            }
            .filter { !$0.isEmpty }
    }

    private static func normalizedSpeakerID(_ raw: String) -> String {
        SpeakerPresentation.normalizedID(raw) ?? "00"
    }

    private static func nextSpeaker(after speaker: String) -> String {
        switch normalizedSpeakerID(speaker) {
        case "00": return "01"
        case "01": return "00"
        case "02": return "00"
        default: return "01"
        }
    }
}
