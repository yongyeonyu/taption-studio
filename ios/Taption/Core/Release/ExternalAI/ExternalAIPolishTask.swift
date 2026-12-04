import Foundation

/// Subtitle polish task (`FEAT-028` Phase 2). Text only: cue IDs, order, timing
/// and speakers never change, and nothing here edits the document.
nonisolated struct ExternalAIPolishCue: Equatable, Sendable {
    let id: UUID
    let text: String
    /// Speaker lines are aligned by line number, so those cues keep theirs.
    let keepsLineCount: Bool

    init(id: UUID, text: String, keepsLineCount: Bool = false) {
        self.id = id
        self.text = text
        self.keepsLineCount = keepsLineCount
    }
}

nonisolated struct ExternalAIPolishSnapshot: Equatable, Sendable {
    let sourceRevision: Int
    let language: String?
    let cues: [ExternalAIPolishCue]

    var characterCount: Int { cues.reduce(0) { $0 + $1.text.count } }
}

nonisolated struct ExternalAIPolishChunk: Equatable, Sendable {
    let language: String?
    let cues: [ExternalAIPolishCue]
    let contextBefore: [String]
    let contextAfter: [String]
}

nonisolated enum ExternalAIChunkPlanner {
    static let maximumCues = 60
    static let maximumCharacters = 4_000
    static let contextCues = 3

    /// Every non-empty cue appears in exactly one chunk, in order.
    static func chunks(for snapshot: ExternalAIPolishSnapshot) -> [ExternalAIPolishChunk] {
        let cues = snapshot.cues.filter {
            !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        var ranges: [Range<Int>] = []
        var start = 0
        var characters = 0
        for (index, cue) in cues.enumerated() {
            let isFull = index - start >= maximumCues
                || characters + cue.text.count > maximumCharacters
            if index > start, isFull {
                ranges.append(start..<index)
                start = index
                characters = 0
            }
            characters += cue.text.count
        }
        if start < cues.count { ranges.append(start..<cues.count) }
        return ranges.map { range in
            ExternalAIPolishChunk(
                language: snapshot.language,
                cues: Array(cues[range]),
                contextBefore: cues[max(0, range.lowerBound - contextCues)..<range.lowerBound].map(\.text),
                contextAfter: cues[range.upperBound..<min(cues.count, range.upperBound + contextCues)].map(\.text)
            )
        }
    }
}

/// One line of the provider's answer. `n` is the cue's position in its chunk.
nonisolated struct ExternalAIPolishLine: Codable, Equatable, Sendable {
    let n: Int
    let text: String
}

nonisolated struct ExternalAIPolishChange: Equatable, Identifiable, Sendable {
    let id: UUID
    let before: String
    let after: String
}

nonisolated enum ExternalAIPolishValidator {
    /// Nil when the answer does not cover exactly the chunk's cues in order.
    /// A single unusable line only leaves that cue unchanged.
    static func changes(
        from lines: [ExternalAIPolishLine],
        for chunk: ExternalAIPolishChunk
    ) -> [ExternalAIPolishChange]? {
        guard lines.map(\.n) == Array(chunk.cues.indices) else { return nil }
        return zip(chunk.cues, lines).compactMap { cue, line in
            let text = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
            let limit = cue.text.count * 3 + 20
            guard !text.isEmpty, text.count <= limit, text != cue.text,
                  !text.contains("-->"),
                  !text.unicodeScalars.contains(where: { $0.value < 32 && $0 != "\n" }) else {
                return nil
            }
            if cue.keepsLineCount, lineCount(text) != lineCount(cue.text) { return nil }
            return ExternalAIPolishChange(id: cue.id, before: cue.text, after: text)
        }
    }

    private static func lineCount(_ text: String) -> Int {
        text.components(separatedBy: "\n").count
    }
}

nonisolated protocol ExternalAITextPolishing: Sendable {
    func polish(_ chunk: ExternalAIPolishChunk) async
        -> Result<[ExternalAIPolishLine], ExternalAITransportFailure>
}

extension ExternalAITransportFailure: Error {}
