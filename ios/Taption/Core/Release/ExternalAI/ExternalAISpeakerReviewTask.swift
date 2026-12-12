import Foundation

/// Speaker-label context review (`FEAT-028` Phase 3, `BUG-002`, ADR
/// `BYOA1213P3`). The external AI reads the dialogue and flags rows whose
/// speaker label does not fit the conversation. It can only pick another of
/// the speakers already in the project; text, timing, ids and order never
/// change, and nothing here edits the document.
///
/// Speaker names never leave the device: each distinct speaker becomes an
/// opaque label (`A`, `B`, …) for the request and is mapped back here.
nonisolated struct ExternalAISpeakerReviewCue: Equatable, Sendable {
    let id: UUID
    let text: String
    /// The stored speaker id; nil for a row without a speaker.
    let speaker: String?
}

nonisolated struct ExternalAISpeakerReviewSnapshot: Equatable, Sendable {
    let sourceRevision: Int
    let language: String?
    let cues: [ExternalAISpeakerReviewCue]
    /// Opaque label → stored speaker id, in first-appearance order.
    let speakerByLabel: [String: String]
    let labelBySpeaker: [String: String]

    /// Nil when the project has fewer than two speakers: there is nothing to
    /// choose between.
    init?(sourceRevision: Int, language: String?, cues: [ExternalAISpeakerReviewCue]) {
        var labelBySpeaker: [String: String] = [:]
        var speakerByLabel: [String: String] = [:]
        for speaker in cues.compactMap(\.speaker) where labelBySpeaker[speaker] == nil {
            let label = Self.label(at: labelBySpeaker.count)
            labelBySpeaker[speaker] = label
            speakerByLabel[label] = speaker
        }
        guard speakerByLabel.count >= 2 else { return nil }
        self.sourceRevision = sourceRevision
        self.language = language
        self.cues = cues
        self.speakerByLabel = speakerByLabel
        self.labelBySpeaker = labelBySpeaker
    }

    /// `A` … `Z`, then `S27`, `S28`, …
    static func label(at index: Int) -> String {
        guard index < 26, let scalar = UnicodeScalar(65 + index) else { return "S\(index + 1)" }
        return String(Character(scalar))
    }

    var labels: [String] { speakerByLabel.keys.sorted { $0.count != $1.count ? $0.count < $1.count : $0 < $1 } }
}

nonisolated struct ExternalAISpeakerReviewChunk: Equatable, Sendable {
    struct Line: Equatable, Sendable {
        let id: UUID
        let text: String
        /// Opaque label, or nil for a row without a speaker.
        let label: String?
    }

    let language: String?
    let labels: [String]
    let lines: [Line]
    let contextBefore: [Line]
    let contextAfter: [Line]
    let speakerByLabel: [String: String]
}

/// One flagged row of the answer: `n` is the row's position in its chunk,
/// `speaker` the label the AI thinks fits.
nonisolated struct ExternalAISpeakerReviewFlag: Codable, Equatable, Sendable {
    let n: Int
    let speaker: String
}

nonisolated struct ExternalAISpeakerReviewChange: Equatable, Identifiable, Sendable {
    let id: UUID
    let text: String
    let beforeSpeaker: String?
    let afterSpeaker: String
}

nonisolated enum ExternalAISpeakerReviewTask: ExternalAIProposalTask {
    static let maximumCues = 80
    static let maximumCharacters = 4_000
    static let contextCues = 4

    static func revision(of snapshot: ExternalAISpeakerReviewSnapshot) -> Int {
        snapshot.sourceRevision
    }

    static func sendSummary(of snapshot: ExternalAISpeakerReviewSnapshot) -> ExternalAISendSummary {
        ExternalAISendSummary(
            items: snapshot.cues.count,
            characters: snapshot.cues.reduce(0) { $0 + $1.text.count }
        )
    }

    static func chunks(for snapshot: ExternalAISpeakerReviewSnapshot) -> [ExternalAISpeakerReviewChunk] {
        let lines = snapshot.cues.map {
            ExternalAISpeakerReviewChunk.Line(
                id: $0.id, text: $0.text, label: $0.speaker.flatMap { snapshot.labelBySpeaker[$0] }
            )
        }
        let ranges = ExternalAIChunkRanges.ranges(
            count: lines.count,
            maximumItems: maximumCues,
            maximumCharacters: maximumCharacters,
            characters: { lines[$0].text.count }
        )
        return ranges.map { range in
            ExternalAISpeakerReviewChunk(
                language: snapshot.language,
                labels: snapshot.labels,
                lines: Array(lines[range]),
                contextBefore: Array(lines[max(0, range.lowerBound - contextCues)..<range.lowerBound]),
                contextAfter: Array(lines[range.upperBound..<min(lines.count, range.upperBound + contextCues)]),
                speakerByLabel: snapshot.speakerByLabel
            )
        }
    }

    /// Nil when a flag points outside the chunk or a row is flagged twice:
    /// the answer did not follow the contract. A flag that names an unknown
    /// label or the row's own speaker is dropped.
    static func changes(
        from flags: [ExternalAISpeakerReviewFlag],
        for chunk: ExternalAISpeakerReviewChunk
    ) -> [ExternalAISpeakerReviewChange]? {
        var seen = Set<Int>()
        for flag in flags {
            guard chunk.lines.indices.contains(flag.n), seen.insert(flag.n).inserted else { return nil }
        }
        return flags.sorted { $0.n < $1.n }.compactMap { flag in
            let line = chunk.lines[flag.n]
            guard flag.speaker != line.label,
                  let speaker = chunk.speakerByLabel[flag.speaker] else { return nil }
            return ExternalAISpeakerReviewChange(
                id: line.id,
                text: line.text,
                beforeSpeaker: line.label.flatMap { chunk.speakerByLabel[$0] },
                afterSpeaker: speaker
            )
        }
    }
}

nonisolated protocol ExternalAISpeakerReviewing: Sendable {
    func reviewSpeakers(_ chunk: ExternalAISpeakerReviewChunk) async
        -> Result<[ExternalAISpeakerReviewFlag], ExternalAITransportFailure>
}
