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
    /// Keeps foreground subtitle edits authoritative while a diarization job
    /// finishes. Text-only edits do not invalidate an acoustic assignment, but
    /// timing, deletion and manual speaker edits do.
    static func assignmentsPreservingConcurrentEdits(
        _ assignments: [SpeakerDiarizationAssignment],
        sourceSubtitles: [SubtitleSegment],
        currentSubtitles: [SubtitleSegment]
    ) -> [SpeakerDiarizationAssignment] {
        let sourceByID = Dictionary(
            sourceSubtitles.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let currentByID = Dictionary(
            currentSubtitles.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        return assignments.filter { assignment in
            guard let source = sourceByID[assignment.segmentID],
                  let current = currentByID[assignment.segmentID],
                  !current.isGap,
                  current.end > current.start,
                  !current.text.trimmingCharacters(
                      in: .whitespacesAndNewlines
                  ).isEmpty else { return false }
            return current.start == source.start
                && current.end == source.end
                && current.speaker == source.speaker
                && current.speakerLineAssignments
                    == source.speakerLineAssignments
        }
    }

    static func apply(
        assignments: [SpeakerDiarizationAssignment],
        to subtitles: [SubtitleSegment]
    ) -> SpeakerDiarizationSubtitleAssemblyResult {
        let assignmentByID = Dictionary(
            assignments.map { ($0.segmentID, $0) },
            uniquingKeysWith: { _, newer in newer }
        )
        var twoLineDialogueCount = 0
        // Deliberately `map` over the caller's own order: no sort, no merge, no
        // insertion. Position i in equals position i out.
        let output = subtitles.map { segment -> SubtitleSegment in
            guard !segment.isGap,
                  let assignment = assignmentByID[segment.id] else {
                return segment
            }
            let speaker = normalizedSpeakerID(assignment.speakerID)
            let coSpeakers = assignment.coSpeakerIDs
                .map(normalizedSpeakerID)
                .filter { $0 != speaker }
            guard !coSpeakers.isEmpty else {
                // Overwrite, not merge: a plain single-speaker result must also
                // erase a multi-speaker attribution an earlier run wrote, or the
                // stale extra speaker keeps matching the editor's speaker filter
                // forever. `updatingSpeaker` alone rewrites the array in place
                // instead of dropping it.
                return segment.speakerLineAssignments == nil
                    ? segment.updatingSpeaker(speaker)
                    : SubtitleSegment(
                        id: segment.id,
                        index: segment.index,
                        start: segment.start,
                        end: segment.end,
                        text: segment.text,
                        speaker: speaker,
                        speakerLineAssignments: nil,
                        speakerAvatarLinePerformances: segment.speakerAvatarLinePerformances,
                        isGap: segment.isGap,
                        source: segment.source
                    )
            }
            if isTwoTurnDialogueCaption(segment.text) {
                twoLineDialogueCount += 1
            }
            // Measured simultaneous speakers, primary first. The caption text is
            // never touched; on a caption that is already written as two dialogue
            // lines the same array also drives per-line decoration, which is why
            // this replaced the old fabricated `nextSpeaker(after:)` partner —
            // that partner was a fixed table lookup, so a caption whose speakers
            // were S3 and S4 was filed under S4 and the *unused* S2.
            return segment.updatingSpeakerLineAssignments([speaker] + coSpeakers)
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
}
