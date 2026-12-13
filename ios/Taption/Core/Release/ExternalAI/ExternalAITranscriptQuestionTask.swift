import Foundation

/// Transcript Q&A (`FEAT-028` Phase 4): the user asks a question about the
/// video; the AI points at the subtitle rows that answer it, each with a short
/// note. Nothing is applied to the document: a result row only moves the
/// playhead to its subtitle (navigation, like subtitle search).
nonisolated struct ExternalAITranscriptRow: Equatable, Sendable {
    let id: UUID
    let start: TimeInterval
    let text: String
}

nonisolated struct ExternalAITranscriptQuestionSnapshot: Equatable, Sendable {
    let sourceRevision: Int
    let language: String?
    let question: String
    /// Rows in timeline order (gaps and blanks removed).
    let rows: [ExternalAITranscriptRow]
}

nonisolated struct ExternalAITranscriptQuestionChunk: Equatable, Sendable {
    let language: String?
    let question: String
    let rows: [ExternalAITranscriptRow]
}

nonisolated struct ExternalAITranscriptQuestionAnswer: Codable, Equatable, Sendable {
    struct Match: Codable, Equatable, Sendable {
        let n: Int
        let note: String
    }

    let matches: [Match]
}

nonisolated struct ExternalAITranscriptMatch: Equatable, Identifiable, Sendable {
    let id: UUID
    let rowID: UUID
    let start: TimeInterval
    let text: String
    let note: String
}

nonisolated enum ExternalAITranscriptQuestionTask: ExternalAIProposalTask {
    static let maximumQuestionLength = 300
    static let maximumCharacters = 30_000
    static let maximumRows = 600
    static let lineLimit = 200
    static let maximumMatchesPerChunk = 5
    static let maximumNoteLength = 160

    static func revision(of snapshot: ExternalAITranscriptQuestionSnapshot) -> Int { snapshot.sourceRevision }

    static func sendSummary(of snapshot: ExternalAITranscriptQuestionSnapshot) -> ExternalAISendSummary {
        let chunks = chunks(for: snapshot)
        return ExternalAISendSummary(
            items: chunks.reduce(0) { $0 + $1.rows.count },
            characters: chunks.reduce(0) { $0 + $1.question.count + $1.rows.reduce(0) { $0 + $1.text.count } }
        )
    }

    /// Empty when the question is blank or too long; otherwise every row once,
    /// each chunk carrying the question.
    static func chunks(for snapshot: ExternalAITranscriptQuestionSnapshot) -> [ExternalAITranscriptQuestionChunk] {
        let question = snapshot.question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, question.count <= maximumQuestionLength else { return [] }
        let rows = snapshot.rows.map {
            ExternalAITranscriptRow(id: $0.id, start: $0.start, text: String($0.text.prefix(lineLimit)))
        }
        return ExternalAIChunkRanges.ranges(
            count: rows.count, maximumItems: maximumRows, maximumCharacters: maximumCharacters,
            characters: { rows[$0].text.count }
        ).map {
            ExternalAITranscriptQuestionChunk(language: snapshot.language, question: question, rows: Array(rows[$0]))
        }
    }

    /// Nil when a match points outside the chunk. Duplicate rows are dropped,
    /// at most five per chunk, notes over the limit are cut.
    static func changes(
        from answer: ExternalAITranscriptQuestionAnswer,
        for chunk: ExternalAITranscriptQuestionChunk
    ) -> [ExternalAITranscriptMatch]? {
        guard answer.matches.allSatisfy({ chunk.rows.indices.contains($0.n) }) else { return nil }
        var seen = Set<Int>()
        var matches: [ExternalAITranscriptMatch] = []
        for match in answer.matches where seen.insert(match.n).inserted {
            guard matches.count < maximumMatchesPerChunk else { break }
            let row = chunk.rows[match.n]
            let note = match.note
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            matches.append(ExternalAITranscriptMatch(
                id: UUID(), rowID: row.id, start: row.start, text: row.text,
                note: String(note.prefix(maximumNoteLength))
            ))
        }
        return matches
    }
}

nonisolated protocol ExternalAITranscriptQuestionAnswering: Sendable {
    func answerTranscriptQuestion(_ chunk: ExternalAITranscriptQuestionChunk) async
        -> Result<ExternalAITranscriptQuestionAnswer, ExternalAITransportFailure>
}
