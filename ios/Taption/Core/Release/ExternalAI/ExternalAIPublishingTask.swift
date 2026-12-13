import Foundation

/// Publishing metadata (`FEAT-028` Phase 4): one bundle of YouTube chapters,
/// title, description and thumbnail copy from the transcript. Chapters can
/// only start at an existing subtitle row, so their time always comes from
/// the document; accepted chapters become timeline chapter markers (one
/// Undo), and accepted text goes to the clipboard. Nothing here edits the
/// document.
nonisolated struct ExternalAIPublishingCue: Equatable, Sendable {
    let start: TimeInterval
    let text: String
}

nonisolated struct ExternalAIPublishingSnapshot: Equatable, Sendable {
    let sourceRevision: Int
    let language: String?
    let duration: TimeInterval
    /// Rows in timeline order (gaps and blanks removed).
    let cues: [ExternalAIPublishingCue]
}

/// The whole transcript in one request. Long projects send every `stride`th
/// row (each cut to `lineLimit` characters) so the request stays bounded;
/// `cueIndices` maps request positions back to rows.
nonisolated struct ExternalAIPublishingChunk: Equatable, Sendable {
    let language: String?
    let duration: TimeInterval
    let cues: [ExternalAIPublishingCue]
    let cueIndices: [Int]
}

nonisolated struct ExternalAIPublishingAnswer: Codable, Equatable, Sendable {
    struct Chapter: Codable, Equatable, Sendable {
        /// Position in the request's `lines`.
        let n: Int
        let title: String
    }

    let title: String
    let description: String
    let thumbnail: String
    let chapters: [Chapter]
}

nonisolated struct ExternalAIPublishingChange: Equatable, Identifiable, Sendable {
    nonisolated enum Kind: Equatable, Sendable {
        /// A chapter starting at the row's start time.
        case chapter(start: TimeInterval)
        case title
        case description
        case thumbnail
    }

    let id: UUID
    let kind: Kind
    let text: String
}

nonisolated enum ExternalAIPublishingTask: ExternalAIProposalTask {
    static let maximumCharacters = 40_000
    static let lineLimit = 120
    static let maximumTitleLength = 100
    static let maximumDescriptionLength = 4_000
    static let maximumThumbnailLength = 60
    static let maximumChapterTitleLength = 80
    /// YouTube needs at least 10 seconds per chapter.
    static let minimumChapterSpacing: TimeInterval = 10
    static let maximumChapters = 50

    static func revision(of snapshot: ExternalAIPublishingSnapshot) -> Int { snapshot.sourceRevision }

    static func sendSummary(of snapshot: ExternalAIPublishingSnapshot) -> ExternalAISendSummary {
        let chunk = chunks(for: snapshot).first
        return ExternalAISendSummary(
            items: chunk?.cues.count ?? 0,
            characters: chunk?.cues.reduce(0) { $0 + $1.text.count } ?? 0
        )
    }

    static func chunks(for snapshot: ExternalAIPublishingSnapshot) -> [ExternalAIPublishingChunk] {
        guard !snapshot.cues.isEmpty else { return [] }
        let clipped = snapshot.cues.map {
            ExternalAIPublishingCue(start: $0.start, text: String($0.text.prefix(lineLimit)))
        }
        let total = clipped.reduce(0) { $0 + $1.text.count }
        var stride = max(1, Int((Double(total) / Double(maximumCharacters)).rounded(.up)))
        var indices = Array(Swift.stride(from: 0, to: clipped.count, by: stride))
        // Rounding can leave the sample just over the bound; widen until it fits.
        while stride < clipped.count,
              indices.reduce(0, { $0 + clipped[$1].text.count }) > maximumCharacters {
            stride += 1
            indices = Array(Swift.stride(from: 0, to: clipped.count, by: stride))
        }
        return [ExternalAIPublishingChunk(
            language: snapshot.language,
            duration: snapshot.duration,
            cues: indices.map { clipped[$0] },
            cueIndices: indices
        )]
    }

    /// Nil when a chapter points outside the lines. Text over its limit or
    /// empty is dropped; chapters must move forward in time, at least
    /// `minimumChapterSpacing` apart, and the first one starts the video.
    static func changes(
        from answer: ExternalAIPublishingAnswer,
        for chunk: ExternalAIPublishingChunk
    ) -> [ExternalAIPublishingChange]? {
        guard answer.chapters.allSatisfy({ chunk.cues.indices.contains($0.n) }) else { return nil }
        var changes: [ExternalAIPublishingChange] = []
        func add(_ kind: ExternalAIPublishingChange.Kind, _ text: String, limit: Int, singleLine: Bool) {
            let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty, value.count <= limit,
                  !value.unicodeScalars.contains(where: { $0.value < 32 && !(!singleLine && $0 == "\n") }) else { return }
            changes.append(ExternalAIPublishingChange(id: UUID(), kind: kind, text: value))
        }
        add(.title, answer.title, limit: maximumTitleLength, singleLine: true)
        add(.description, answer.description, limit: maximumDescriptionLength, singleLine: false)
        add(.thumbnail, answer.thumbnail, limit: maximumThumbnailLength, singleLine: true)

        var lastStart: TimeInterval?
        for chapter in answer.chapters.sorted(by: { $0.n < $1.n }).prefix(maximumChapters) {
            let start = lastStart == nil ? 0 : chunk.cues[chapter.n].start
            if let lastStart, start - lastStart < minimumChapterSpacing { continue }
            let before = changes.count
            add(.chapter(start: start), chapter.title, limit: maximumChapterTitleLength, singleLine: true)
            if changes.count > before { lastStart = start }
        }
        return changes
    }
}

nonisolated protocol ExternalAIPublishingProposing: Sendable {
    func proposePublishing(_ chunk: ExternalAIPublishingChunk) async
        -> Result<ExternalAIPublishingAnswer, ExternalAITransportFailure>
}
