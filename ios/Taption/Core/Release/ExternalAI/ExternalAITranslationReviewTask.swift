import Foundation

/// Translation review task (`FEAT-028` Phase 3, `FEAT-015`). The external AI
/// reviews a finished translation track against its source subtitles and may
/// only rewrite translated text. Cue IDs, order, timing, speakers and the
/// source subtitles never change, and nothing here edits a track.
nonisolated struct ExternalAITranslationReviewCue: Equatable, Sendable {
    let id: UUID
    let source: String
    let translation: String
}

nonisolated struct ExternalAITranslationReviewSnapshot: Equatable, Sendable {
    let trackID: UUID
    let sourceRevision: Int
    let sourceLanguage: String
    let targetLanguage: String
    let cues: [ExternalAITranslationReviewCue]

    var characterCount: Int {
        cues.reduce(0) { $0 + $1.source.count + $1.translation.count }
    }

    /// Nil unless the track is complete and current: a stale or partial track
    /// is retranslated first, never reviewed.
    init?(track: SubtitleTranslationTrack) {
        guard track.isComplete, !track.isStale else { return nil }
        trackID = track.id
        sourceRevision = track.sourceRevision
        sourceLanguage = track.sourceLanguage.languageTag
        targetLanguage = track.targetLanguageTag
        cues = track.cues.map {
            ExternalAITranslationReviewCue(
                id: $0.id, source: $0.sourceSegment.text, translation: $0.translatedText
            )
        }
    }
}

nonisolated struct ExternalAITranslationReviewChunk: Equatable, Sendable {
    let sourceLanguage: String
    let targetLanguage: String
    let cues: [ExternalAITranslationReviewCue]
    let contextBefore: [String]
    let contextAfter: [String]
}

nonisolated enum ExternalAITranslationReviewChunkPlanner {
    /// Same request size as polish; each cue carries two texts.
    static let maximumCues = ExternalAIChunkPlanner.maximumCues
    static let maximumCharacters = ExternalAIChunkPlanner.maximumCharacters
    static let contextCues = ExternalAIChunkPlanner.contextCues

    /// Every cue appears in exactly one chunk, in order. Context is source text.
    static func chunks(
        for snapshot: ExternalAITranslationReviewSnapshot
    ) -> [ExternalAITranslationReviewChunk] {
        let cues = snapshot.cues
        let ranges = ExternalAIChunkRanges.ranges(
            count: cues.count,
            maximumItems: maximumCues,
            maximumCharacters: maximumCharacters,
            characters: { cues[$0].source.count + cues[$0].translation.count }
        )
        return ranges.map { range in
            ExternalAITranslationReviewChunk(
                sourceLanguage: snapshot.sourceLanguage,
                targetLanguage: snapshot.targetLanguage,
                cues: Array(cues[range]),
                contextBefore: cues[max(0, range.lowerBound - contextCues)..<range.lowerBound].map(\.source),
                contextAfter: cues[range.upperBound..<min(cues.count, range.upperBound + contextCues)].map(\.source)
            )
        }
    }
}

nonisolated enum ExternalAITranslationReviewValidator {
    /// Nil when the answer does not cover exactly the chunk's cues in order.
    /// A single unusable line only leaves that translation unchanged.
    /// `before` and `after` of each change are translated text.
    static func changes(
        from lines: [ExternalAIPolishLine],
        for chunk: ExternalAITranslationReviewChunk
    ) -> [ExternalAIPolishChange]? {
        guard lines.map(\.n) == Array(chunk.cues.indices) else { return nil }
        return zip(chunk.cues, lines).compactMap { cue, line in
            let text = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
            let limit = max(cue.translation.count, cue.source.count) * 3 + 20
            guard !text.isEmpty, text.count <= limit, text != cue.translation,
                  !text.contains("-->"),
                  !text.unicodeScalars.contains(where: { $0.value < 32 && $0 != "\n" }) else {
                return nil
            }
            return ExternalAIPolishChange(id: cue.id, before: cue.translation, after: text)
        }
    }
}

/// Translation review on the shared proposal engine (ADR `BYOA1213P3`
/// decision 6). "Still current" is the track check, not the document revision.
nonisolated enum ExternalAITranslationReviewTask: ExternalAIProposalTask {
    static func revision(of snapshot: ExternalAITranslationReviewSnapshot) -> Int { snapshot.sourceRevision }

    static func sendSummary(of snapshot: ExternalAITranslationReviewSnapshot) -> ExternalAISendSummary {
        ExternalAISendSummary(items: snapshot.cues.count, characters: snapshot.characterCount)
    }

    static func chunks(for snapshot: ExternalAITranslationReviewSnapshot) -> [ExternalAITranslationReviewChunk] {
        ExternalAITranslationReviewChunkPlanner.chunks(for: snapshot)
    }

    static func changes(
        from lines: [ExternalAIPolishLine],
        for chunk: ExternalAITranslationReviewChunk
    ) -> [ExternalAIPolishChange]? {
        ExternalAITranslationReviewValidator.changes(from: lines, for: chunk)
    }
}

nonisolated protocol ExternalAITranslationReviewing: Sendable {
    func reviewTranslation(_ chunk: ExternalAITranslationReviewChunk) async
        -> Result<[ExternalAIPolishLine], ExternalAITransportFailure>
}

extension SubtitleTranslationTrack {
    /// The same track with accepted review changes. Nil, and nothing applied,
    /// when any change names an unknown cue or a translation that changed since
    /// the review started. Source segments, ID, revision and provenance stay.
    nonisolated func applyingReviewedTranslations(
        _ changes: [ExternalAIPolishChange]
    ) -> SubtitleTranslationTrack? {
        guard !changes.isEmpty, !isStale else { return nil }
        var replacements: [UUID: ExternalAIPolishChange] = [:]
        for change in changes {
            guard replacements.updateValue(change, forKey: change.id) == nil else { return nil }
        }
        let currentByID = Dictionary(
            cues.map { ($0.id, $0.translatedText) }, uniquingKeysWith: { first, _ in first }
        )
        for change in changes {
            guard currentByID[change.id] == change.before else { return nil }
        }
        return SubtitleTranslationTrack(
            id: id,
            sourceTrackID: sourceTrackID,
            sourceRevision: sourceRevision,
            sourceLanguage: sourceLanguage,
            targetLanguageTag: targetLanguageTag,
            providerID: providerID,
            outputStyle: outputStyle,
            createdAt: createdAt,
            isStale: isStale,
            cues: cues.map { cue in
                guard let change = replacements[cue.id] else { return cue }
                return SubtitleTranslationCue(
                    sourceSegment: cue.sourceSegment,
                    translatedText: change.after,
                    requestSucceeded: cue.requestSucceeded,
                    failureDetail: cue.failureDetail
                )
            }
        )
    }
}
