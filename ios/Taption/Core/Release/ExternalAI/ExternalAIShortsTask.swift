import Foundation

/// Shorts span finding (`FEAT-028` Phase 4): the AI proposes up to three
/// spans of whole subtitle rows whose opening hooks and whose ending lands,
/// each at most 60 seconds. Span times always come from the rows, never from
/// the answer. Accepted spans become start/end memo markers (one Undo); the
/// video is never cut.
nonisolated struct ExternalAIShortsCue: Equatable, Sendable {
    let start: TimeInterval
    let end: TimeInterval
    let text: String
}

nonisolated struct ExternalAIShortsSnapshot: Equatable, Sendable {
    let sourceRevision: Int
    let language: String?
    /// Rows in timeline order (gaps and blanks removed).
    let cues: [ExternalAIShortsCue]
}

nonisolated struct ExternalAIShortsChunk: Equatable, Sendable {
    let language: String?
    let cues: [ExternalAIShortsCue]
}

nonisolated struct ExternalAIShortsAnswer: Codable, Equatable, Sendable {
    struct Clip: Codable, Equatable, Sendable {
        let first: Int
        let last: Int
        let title: String
        let reason: String
    }

    let clips: [Clip]
}

nonisolated struct ExternalAIShortsChange: Equatable, Identifiable, Sendable {
    let id: UUID
    let start: TimeInterval
    let end: TimeInterval
    let title: String
    let reason: String
}

nonisolated enum ExternalAIShortsTask: ExternalAIProposalTask {
    static let maximumCharacters = 40_000
    static let lineLimit = 160
    static let maximumDuration: TimeInterval = 60
    static let minimumDuration: TimeInterval = 8
    static let maximumClips = 3
    static let maximumTitleLength = 60
    static let maximumReasonLength = 200

    static func revision(of snapshot: ExternalAIShortsSnapshot) -> Int { snapshot.sourceRevision }

    static func sendSummary(of snapshot: ExternalAIShortsSnapshot) -> ExternalAISendSummary {
        let chunk = chunks(for: snapshot).first
        return ExternalAISendSummary(
            items: chunk?.cues.count ?? 0,
            characters: chunk?.cues.reduce(0) { $0 + $1.text.count } ?? 0
        )
    }

    /// One request. Spans need neighbouring rows, so a transcript over the
    /// bound sends its first `maximumCharacters` rather than a sample.
    static func chunks(for snapshot: ExternalAIShortsSnapshot) -> [ExternalAIShortsChunk] {
        var cues: [ExternalAIShortsCue] = []
        var total = 0
        for cue in snapshot.cues {
            let text = String(cue.text.prefix(lineLimit))
            guard total + text.count <= maximumCharacters else { break }
            total += text.count
            cues.append(ExternalAIShortsCue(start: cue.start, end: cue.end, text: text))
        }
        return cues.isEmpty ? [] : [ExternalAIShortsChunk(language: snapshot.language, cues: cues)]
    }

    /// Nil when a clip points outside the lines or runs backwards. Clips
    /// outside 8–60 s, overlapping an earlier kept clip, or without a usable
    /// title are dropped; at most three are kept.
    static func changes(
        from answer: ExternalAIShortsAnswer,
        for chunk: ExternalAIShortsChunk
    ) -> [ExternalAIShortsChange]? {
        let lines = chunk.cues.indices
        guard answer.clips.allSatisfy({ lines.contains($0.first) && lines.contains($0.last) && $0.first <= $0.last })
        else { return nil }
        var kept: [ExternalAIShortsChange] = []
        for clip in answer.clips {
            guard kept.count < maximumClips else { break }
            let start = chunk.cues[clip.first].start
            let end = chunk.cues[clip.last].end
            let title = clip.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let reason = clip.reason.trimmingCharacters(in: .whitespacesAndNewlines)
            guard end - start >= minimumDuration, end - start <= maximumDuration,
                  !title.isEmpty, title.count <= maximumTitleLength, !title.contains("\n"),
                  reason.count <= maximumReasonLength,
                  !kept.contains(where: { start < $0.end && $0.start < end })
            else { continue }
            kept.append(ExternalAIShortsChange(id: UUID(), start: start, end: end, title: title, reason: reason))
        }
        return kept
    }

    /// The two memo markers one accepted span becomes.
    static func markers(for change: ExternalAIShortsChange, number: Int) -> [ProposedMemoMarker] {
        [
            ProposedMemoMarker(time: change.start, memo: "Shorts \(number) ▶ \(change.title)"),
            ProposedMemoMarker(time: change.end, memo: "Shorts \(number) ■")
        ]
    }
}

nonisolated protocol ExternalAIShortsProposing: Sendable {
    func proposeShorts(_ chunk: ExternalAIShortsChunk) async
        -> Result<ExternalAIShortsAnswer, ExternalAITransportFailure>
}
