import Foundation

/// Emphasis proposals (`FEAT-028` Phase 4, design `EMPHDS1213` stage 3). The
/// external AI reads the caption text and suggests a few words per caption to
/// emphasise. Only row text is sent. Accepting writes spans through the
/// emphasis owner in one Undo; caption text, timing and speakers never change.
nonisolated struct ExternalAIEmphasisCue: Equatable, Sendable {
    let id: UUID
    let text: String

    /// The caption's lines, as the emphasis anchors count them.
    var lines: [String] { text.components(separatedBy: "\n") }
}

nonisolated struct ExternalAIEmphasisSnapshot: Equatable, Sendable {
    let sourceRevision: Int
    let language: String?
    let cues: [ExternalAIEmphasisCue]
}

nonisolated struct ExternalAIEmphasisChunk: Equatable, Sendable {
    let language: String?
    let cues: [ExternalAIEmphasisCue]
}

/// The answer: `n` is the caption's position in its chunk, `line` the line
/// inside that caption.
nonisolated struct ExternalAIEmphasisAnswer: Codable, Equatable, Sendable {
    struct Item: Codable, Equatable, Sendable {
        let n: Int
        let line: Int
        let phrase: String
        let style: String
    }

    let spans: [Item]
}

/// One caption's accepted-or-not group of spans.
nonisolated struct ExternalAIEmphasisChange: Equatable, Identifiable, Sendable {
    let id: UUID
    let text: String
    let spans: [SubtitleEmphasisSpan]
}

nonisolated enum ExternalAIEmphasisTask: ExternalAIProposalTask {
    static let maximumCues = 80
    static let maximumCharacters = 4_000
    /// Design rule: at most two emphasised places per line.
    static let maximumSpansPerLine = 2
    /// AI colour emphasis uses the first emphasis colour; the user can change
    /// it later.
    static let proposedColorHex = SubtitleEmphasisSpan.palette[0]

    static func revision(of snapshot: ExternalAIEmphasisSnapshot) -> Int {
        snapshot.sourceRevision
    }

    static func sendSummary(of snapshot: ExternalAIEmphasisSnapshot) -> ExternalAISendSummary {
        ExternalAISendSummary(
            items: snapshot.cues.count,
            characters: snapshot.cues.reduce(0) { $0 + $1.text.count }
        )
    }

    static func chunks(for snapshot: ExternalAIEmphasisSnapshot) -> [ExternalAIEmphasisChunk] {
        ExternalAIChunkRanges.ranges(
            count: snapshot.cues.count,
            maximumItems: maximumCues,
            maximumCharacters: maximumCharacters,
            characters: { snapshot.cues[$0].text.count }
        ).map { ExternalAIEmphasisChunk(language: snapshot.language, cues: Array(snapshot.cues[$0])) }
    }

    /// Nil when an item points outside the chunk: the answer did not follow
    /// the contract. An item whose words are not on that line, that would
    /// emphasise the whole line, crosses another span or is past the per-line
    /// limit is dropped on its own.
    static func changes(
        from answer: ExternalAIEmphasisAnswer,
        for chunk: ExternalAIEmphasisChunk
    ) -> [ExternalAIEmphasisChange]? {
        guard answer.spans.allSatisfy({ chunk.cues.indices.contains($0.n) }) else { return nil }
        var layer = SubtitleEmphasis.empty
        for item in answer.spans {
            let cue = chunk.cues[item.n]
            let lines = cue.lines
            guard lines.indices.contains(item.line),
                  let style = SubtitleEmphasisStyle(rawValue: item.style) else { continue }
            let phrase = item.phrase.trimmingCharacters(in: .whitespacesAndNewlines)
            let lineText = lines[item.line].trimmingCharacters(in: .whitespacesAndNewlines)
            guard phrase != lineText,
                  let span = SubtitleEmphasisSpan(
                      line: item.line, phrase: phrase, occurrence: 0, style: style,
                      colorHex: style == .color ? proposedColorHex : nil
                  ),
                  let range = span.range(inLine: lines[item.line]) else { continue }
            let onLine = layer.spans(for: cue.id).filter { $0.line == item.line }
            let places = Set(onLine.compactMap { $0.range(inLine: lines[item.line]) })
            guard places.contains(range) || places.count < maximumSpansPerLine else { continue }
            layer = layer.adding(span, to: cue.id, text: cue.text)
        }
        return chunk.cues.compactMap { cue in
            let spans = layer.spans(for: cue.id)
            return spans.isEmpty ? nil : ExternalAIEmphasisChange(id: cue.id, text: cue.text, spans: spans)
        }
    }
}

nonisolated protocol ExternalAIEmphasisProposing: Sendable {
    func proposeEmphasis(_ chunk: ExternalAIEmphasisChunk) async
        -> Result<ExternalAIEmphasisAnswer, ExternalAITransportFailure>
}
