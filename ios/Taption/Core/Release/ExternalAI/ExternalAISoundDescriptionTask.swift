import Foundation

/// Bracketed sound descriptions (`FEAT-028` Phase 3, ADR `BYOA1213P3`
/// decision 5). The device finds when a sound happens (`SoundEventDetector`);
/// each event is attached to the subtitle row it overlaps, and the external AI
/// only words the cue in the subtitle language. The accepted change prefixes
/// that row's text with `[cue] `: timing, ids, speakers and row order never
/// change, and a cue never comes from text alone.
nonisolated struct ExternalAISoundDescriptionRow: Equatable, Sendable {
    let id: UUID
    let start: TimeInterval
    let end: TimeInterval
    let text: String
}

nonisolated struct ExternalAISoundDescriptionItem: Equatable, Sendable {
    let rowID: UUID
    let kind: SoundEventKind
    let text: String
}

nonisolated struct ExternalAISoundDescriptionSnapshot: Equatable, Sendable {
    let sourceRevision: Int
    let language: String?
    let items: [ExternalAISoundDescriptionItem]

    /// Rows that already start with a bracket, gaps and blank rows are left
    /// alone. An event goes to the row it overlaps most, or else to a row whose
    /// edge is within `attachDistance`; a row takes at most one event (the
    /// first). Events with no row nearby are not offered.
    static let attachDistance: TimeInterval = 0.5

    init(
        sourceRevision: Int,
        language: String?,
        events: [SoundEvent],
        rows: [ExternalAISoundDescriptionRow]
    ) {
        let candidates = rows.filter {
            let trimmed = $0.text.trimmingCharacters(in: .whitespacesAndNewlines)
            return !trimmed.isEmpty && !trimmed.hasPrefix("[")
        }
        var used = Set<UUID>()
        var items: [ExternalAISoundDescriptionItem] = []
        for event in events.sorted(by: { $0.start < $1.start }) {
            guard let row = Self.row(for: event, in: candidates), used.insert(row.id).inserted else { continue }
            items.append(ExternalAISoundDescriptionItem(rowID: row.id, kind: event.kind, text: row.text))
        }
        self.sourceRevision = sourceRevision
        self.language = language
        self.items = items
    }

    private static func row(
        for event: SoundEvent,
        in rows: [ExternalAISoundDescriptionRow]
    ) -> ExternalAISoundDescriptionRow? {
        func overlap(_ row: ExternalAISoundDescriptionRow) -> TimeInterval {
            min(row.end, event.end) - max(row.start, event.start)
        }
        if let best = rows.max(by: { overlap($0) < overlap($1) }), overlap(best) > 0 {
            return best
        }
        func distance(_ row: ExternalAISoundDescriptionRow) -> TimeInterval {
            row.end <= event.start ? event.start - row.end : row.start - event.end
        }
        guard let nearest = rows.min(by: { distance($0) < distance($1) }),
              distance(nearest) <= attachDistance else { return nil }
        return nearest
    }
}

nonisolated struct ExternalAISoundDescriptionChunk: Equatable, Sendable {
    let language: String?
    let items: [ExternalAISoundDescriptionItem]
}

/// One answer entry: `n` is the item's position in its chunk, `cue` the words
/// for the sound, without brackets.
nonisolated struct ExternalAISoundDescriptionCue: Codable, Equatable, Sendable {
    let n: Int
    let cue: String
}

nonisolated struct ExternalAISoundDescriptionChange: Equatable, Identifiable, Sendable {
    let id: UUID
    let kind: SoundEventKind
    let before: String
    let after: String
}

nonisolated enum ExternalAISoundDescriptionTask: ExternalAIProposalTask {
    static let maximumItems = 60
    static let maximumCueLength = 24

    static func revision(of snapshot: ExternalAISoundDescriptionSnapshot) -> Int {
        snapshot.sourceRevision
    }

    static func sendSummary(of snapshot: ExternalAISoundDescriptionSnapshot) -> ExternalAISendSummary {
        ExternalAISendSummary(
            items: snapshot.items.count,
            characters: snapshot.items.reduce(0) { $0 + $1.text.count }
        )
    }

    static func chunks(for snapshot: ExternalAISoundDescriptionSnapshot) -> [ExternalAISoundDescriptionChunk] {
        ExternalAIChunkRanges.ranges(
            count: snapshot.items.count,
            maximumItems: maximumItems,
            maximumCharacters: 6_000,
            characters: { snapshot.items[$0].text.count }
        ).map { ExternalAISoundDescriptionChunk(language: snapshot.language, items: Array(snapshot.items[$0])) }
    }

    /// Nil when a cue points outside the chunk or an item is answered twice.
    /// A cue that is empty, too long, spans lines or carries brackets is
    /// dropped; an item without a cue is simply not changed.
    static func changes(
        from cues: [ExternalAISoundDescriptionCue],
        for chunk: ExternalAISoundDescriptionChunk
    ) -> [ExternalAISoundDescriptionChange]? {
        var seen = Set<Int>()
        for cue in cues {
            guard chunk.items.indices.contains(cue.n), seen.insert(cue.n).inserted else { return nil }
        }
        return cues.sorted { $0.n < $1.n }.compactMap { cue in
            let words = cue.cue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !words.isEmpty, words.count <= maximumCueLength,
                  !words.contains(where: { $0.isNewline || "[]()".contains($0) }) else { return nil }
            let item = chunk.items[cue.n]
            return ExternalAISoundDescriptionChange(
                id: item.rowID, kind: item.kind, before: item.text, after: "[\(words)] " + item.text
            )
        }
    }
}

nonisolated protocol ExternalAISoundDescribing: Sendable {
    func describeSounds(_ chunk: ExternalAISoundDescriptionChunk) async
        -> Result<[ExternalAISoundDescriptionCue], ExternalAITransportFailure>
}
