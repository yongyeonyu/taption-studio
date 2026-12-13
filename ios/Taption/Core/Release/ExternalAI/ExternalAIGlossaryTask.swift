import Foundation

/// Project glossary proposals (`FEAT-028` Phase 3, ADR `BYOA1213P3` decision 4).
/// The external AI reads the subtitle text and suggests misrecognized words
/// with their correct spelling (names, brands, jargon). A proposal is a
/// correction-note rule, not an edit: accepted terms go to the existing
/// glossary owner (`WordCorrectionGlossary` admission through the note editor),
/// so one list feeds correction, translation and TTS. Subtitles never change
/// here.
nonisolated struct ExternalAIGlossarySnapshot: Equatable, Sendable {
    let sourceRevision: Int
    let language: String?
    /// Subtitle texts in timeline order. Only text is sent; ids stay here.
    let lines: [String]
    /// Lowercased sources and targets of the rules the note already has; a
    /// proposal touching one of them is dropped before the user sees it.
    let knownWords: Set<String>
}

nonisolated struct ExternalAIGlossaryChunk: Equatable, Sendable {
    let language: String?
    let lines: [String]
    let knownWords: Set<String>
}

/// One answer entry: `wrong` as it appears in the subtitles, `preferred` the
/// spelling the AI suggests.
nonisolated struct ExternalAIGlossaryTerm: Codable, Equatable, Sendable {
    let wrong: String
    let preferred: String
}

nonisolated struct ExternalAIGlossaryChange: Equatable, Identifiable, Sendable {
    let id: UUID
    let from: String
    let to: String
    /// Whole-word matches in the chunk, counted with the correction engine
    /// the accepted rule will run through.
    let occurrences: Int
    /// The first line the word appears in, for the user to judge.
    let example: String
}

nonisolated enum ExternalAIGlossaryTask: ExternalAIProposalTask {
    static let maximumLines = 120
    static let maximumCharacters = 6_000
    /// More entries than this in one chunk means the answer ignored the task.
    static let maximumTermsPerChunk = 40
    static let maximumTermLength = 40

    static func revision(of snapshot: ExternalAIGlossarySnapshot) -> Int {
        snapshot.sourceRevision
    }

    static func sendSummary(of snapshot: ExternalAIGlossarySnapshot) -> ExternalAISendSummary {
        ExternalAISendSummary(
            items: snapshot.lines.count,
            characters: snapshot.lines.reduce(0) { $0 + $1.count }
        )
    }

    static func chunks(for snapshot: ExternalAIGlossarySnapshot) -> [ExternalAIGlossaryChunk] {
        ExternalAIChunkRanges.ranges(
            count: snapshot.lines.count,
            maximumItems: maximumLines,
            maximumCharacters: maximumCharacters,
            characters: { snapshot.lines[$0].count }
        ).map {
            ExternalAIGlossaryChunk(
                language: snapshot.language,
                lines: Array(snapshot.lines[$0]),
                knownWords: snapshot.knownWords
            )
        }
    }

    /// Nil when the answer is far larger than any real glossary of the chunk.
    /// Otherwise each entry must be one word on both sides, differ, be new to
    /// the note, appear at most once, and really occur in the chunk as a whole
    /// word; anything else is dropped.
    static func changes(
        from terms: [ExternalAIGlossaryTerm],
        for chunk: ExternalAIGlossaryChunk
    ) -> [ExternalAIGlossaryChange]? {
        guard terms.count <= maximumTermsPerChunk else { return nil }
        var seen = Set<String>()
        return terms.compactMap { term in
            let from = normalized(term.wrong)
            let to = normalized(term.preferred)
            guard from.count <= maximumTermLength, to.count <= maximumTermLength,
                  WordCorrectionLearningPolicy.isSingleWord(from),
                  WordCorrectionLearningPolicy.isSingleWord(to),
                  from != to,
                  !chunk.knownWords.contains(from.lowercased()),
                  !chunk.knownWords.contains(to.lowercased()),
                  seen.insert(from.lowercased()).inserted else { return nil }
            let rule = WordCorrectionRule(from: from, to: to)
            var occurrences = 0
            var example: String?
            for line in chunk.lines {
                let count = WordCorrectionEngine.apply([rule], to: line).corrections
                    .reduce(0) { $0 + $1.occurrences }
                if count > 0, example == nil { example = line }
                occurrences += count
            }
            guard let example else { return nil }
            return ExternalAIGlossaryChange(
                id: UUID(), from: from, to: to, occurrences: occurrences, example: example
            )
        }
    }

    /// The accepted changes as a glossary file (`from,to` per line, every field
    /// quoted) so they pass the same admission as a user-picked glossary.
    static func glossaryData(for changes: [ExternalAIGlossaryChange]) -> Data {
        func quoted(_ value: String) -> String {
            "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        let text = changes.map { quoted($0.from) + "," + quoted($0.to) }.joined(separator: "\n")
        return Data((text.isEmpty ? "" : text + "\n").utf8)
    }

    private static func normalized(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
    }
}

nonisolated protocol ExternalAIGlossaryProposing: Sendable {
    func proposeGlossary(_ chunk: ExternalAIGlossaryChunk) async
        -> Result<[ExternalAIGlossaryTerm], ExternalAITransportFailure>
}
