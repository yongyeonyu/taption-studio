import Foundation

nonisolated enum SubtitleTranslationOutputStyle: String, Codable, CaseIterable, Hashable, Sendable {
    case translatedOnly = "translated_only"
    case translationAndOriginal = "translation_and_original"

    var maximumTargetCount: Int {
        switch self {
        case .translatedOnly, .translationAndOriginal:
            Int.max
        }
    }
}

nonisolated enum SubtitleTranslationProviderID: String, Codable, CaseIterable, Hashable, Sendable {
    case apple
    case localLLM = "local_llm"
    case externalManual = "external_manual"
    case openAI = "openai"

    var isShippingEnabled: Bool { self != .openAI }
}

nonisolated enum SubtitleSourceLanguageOrigin: String, Codable, Hashable, Sendable {
    case recognitionMetadata = "recognition_metadata"
    case importMetadata = "import_metadata"
    case appleDetection = "apple_detection"
    case appLanguageFallback = "app_language_fallback"
}

nonisolated enum AutoCaptionTranslationError: Error, Equatable, Sendable {
    case noSourceSubtitles
    case invalidTargets
    case sourceTargetMatch
    case providerUnavailable
    case cancelled
    case incompleteResponses
    case staleSource
    case providerFailure(String)
}

nonisolated struct SubtitleSourceLanguageProvenance: Codable, Equatable, Sendable {
    let languageTag: String
    let origin: SubtitleSourceLanguageOrigin

    init(languageTag: String, origin: SubtitleSourceLanguageOrigin) {
        self.languageTag = Self.normalizedLanguageTag(languageTag)
        self.origin = origin
    }

    static func normalizedLanguageTag(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
    }
}

nonisolated struct SubtitleTranslationCue: Codable, Equatable, Identifiable, Sendable {
    let sourceSegment: SubtitleSegment
    let translatedText: String
    let requestSucceeded: Bool
    let failureDetail: String?

    var id: UUID { sourceSegment.id }
}

nonisolated struct AppleSubtitleTranslationBatchItem: Equatable, Sendable {
    let clientIdentifier: String
    let translatedText: String
}

nonisolated enum SubtitleTranslationTrackBuilder {
    static func build(
        request: SubtitleTranslationRequest,
        proposal: SubtitleTranslationProposal
    ) -> SubtitleTranslationTrack? {
        guard (try? SubtitleTranslationProposalValidator.validate(
            request: request,
            proposal: proposal
        )) != nil else { return nil }

        let translatedByID = Dictionary(
            uniqueKeysWithValues: proposal.cues.map {
                ($0.cueID, $0.translatedText)
            }
        )
        let cues = request.sourceSegments.map { segment in
            SubtitleTranslationCue(
                sourceSegment: segment,
                translatedText: translatedByID[segment.id] ?? "",
                requestSucceeded: translatedByID[segment.id] != nil,
                failureDetail: nil
            )
        }
        let track = SubtitleTranslationTrack(
            sourceRevision: request.sourceRevision,
            sourceLanguage: request.sourceLanguage,
            targetLanguageTag: request.targetLanguageTag,
            providerID: request.providerID,
            outputStyle: request.outputStyle,
            cues: cues
        )
        return track.isComplete ? track : nil
    }

    static func build(
        sourceSegments: [SubtitleSegment],
        sourceRevision: Int,
        sourceLanguage: SubtitleSourceLanguageProvenance,
        targetLanguageTag: String,
        providerID: SubtitleTranslationProviderID,
        outputStyle: SubtitleTranslationOutputStyle,
        responses: [AppleSubtitleTranslationBatchItem]
    ) -> SubtitleTranslationTrack? {
        let request = SubtitleTranslationRequest(
            sourceRevision: sourceRevision,
            sourceLanguage: sourceLanguage,
            targetLanguageTag: targetLanguageTag,
            providerID: providerID,
            outputStyle: outputStyle,
            sourceSegments: sourceSegments
        )
        var translatedByID: [UUID: String] = [:]
        for response in responses {
            guard let cueID = UUID(uuidString: response.clientIdentifier),
                  translatedByID[cueID] == nil else {
                return nil
            }
            translatedByID[cueID] = response.translatedText
        }
        let cues = request.sourceSegments.compactMap { segment -> SubtitleTranslationProposalCue? in
            guard let translatedText = translatedByID[segment.id] else {
                return nil
            }
            return SubtitleTranslationProposalCue(
                cueID: segment.id,
                translatedText: translatedText
            )
        }
        guard translatedByID.count == cues.count,
              cues.count == request.sourceSegments.count else {
            return nil
        }
        let proposal = SubtitleTranslationProposal(
            requestID: request.requestID,
            generationID: request.generationID,
            sourceRevision: request.sourceRevision,
            sourceLanguage: request.sourceLanguage,
            targetLanguageTag: request.targetLanguageTag,
            providerID: request.providerID,
            outputStyle: request.outputStyle,
            sourceSegments: request.sourceSegments,
            cues: cues
        )
        return build(request: request, proposal: proposal)
    }
}

nonisolated struct SubtitleTranslationTrack: Codable, Equatable, Identifiable, Sendable {
    static let canonicalSourceTrackID = "canonical_subtitles"

    let id: UUID
    let sourceTrackID: String
    let sourceRevision: Int
    let sourceLanguage: SubtitleSourceLanguageProvenance
    let targetLanguageTag: String
    let providerID: SubtitleTranslationProviderID
    let outputStyle: SubtitleTranslationOutputStyle
    let createdAt: Date
    var isStale: Bool
    let cues: [SubtitleTranslationCue]

    init(
        id: UUID = UUID(),
        sourceTrackID: String = Self.canonicalSourceTrackID,
        sourceRevision: Int,
        sourceLanguage: SubtitleSourceLanguageProvenance,
        targetLanguageTag: String,
        providerID: SubtitleTranslationProviderID,
        outputStyle: SubtitleTranslationOutputStyle,
        createdAt: Date = Date(),
        isStale: Bool = false,
        cues: [SubtitleTranslationCue]
    ) {
        self.id = id
        self.sourceTrackID = sourceTrackID
        self.sourceRevision = sourceRevision
        self.sourceLanguage = sourceLanguage
        self.targetLanguageTag = SubtitleSourceLanguageProvenance
            .normalizedLanguageTag(targetLanguageTag)
        self.providerID = providerID
        self.outputStyle = outputStyle
        self.createdAt = createdAt
        self.isStale = isStale
        self.cues = cues
    }

    var isComplete: Bool {
        !cues.isEmpty
            && cues.allSatisfy {
                $0.requestSucceeded
                    && !$0.translatedText.trimmingCharacters(
                        in: .whitespacesAndNewlines
                    ).isEmpty
            }
            && Set(cues.map(\.id)).count == cues.count
    }

    func validates(
        sourceSegments: [SubtitleSegment],
        sourceRevision currentRevision: Int
    ) -> Bool {
        let source = sourceSegments.filter {
            !$0.isGap
                && !$0.text.trimmingCharacters(
                    in: .whitespacesAndNewlines
                ).isEmpty
        }
        guard !isStale,
              sourceTrackID == Self.canonicalSourceTrackID,
              sourceRevision == currentRevision,
              isComplete,
              source.count == cues.count else { return false }
        return zip(source, cues).allSatisfy { segment, cue in
            segment.id == cue.sourceSegment.id
                && segment.start == cue.sourceSegment.start
                && segment.end == cue.sourceSegment.end
                && segment.index == cue.sourceSegment.index
                && segment.text == cue.sourceSegment.text
                && segment.speaker == cue.sourceSegment.speaker
                && segment.speakerLineAssignments
                    == cue.sourceSegment.speakerLineAssignments
                && segment.speakerAvatarLinePerformances
                    == cue.sourceSegment.speakerAvatarLinePerformances
                && segment.isGap == cue.sourceSegment.isGap
                && segment.source == cue.sourceSegment.source
        }
    }

    func matchesSourceSegmentsIgnoringRevision(
        _ sourceSegments: [SubtitleSegment]
    ) -> Bool {
        let source = sourceSegments.filter {
            !$0.isGap
                && !$0.text.trimmingCharacters(
                    in: .whitespacesAndNewlines
                ).isEmpty
        }
        guard sourceTrackID == Self.canonicalSourceTrackID,
              isComplete,
              source.count == cues.count else { return false }
        return zip(source, cues).allSatisfy { segment, cue in
            segment.id == cue.sourceSegment.id
                && segment.start == cue.sourceSegment.start
                && segment.end == cue.sourceSegment.end
                && segment.index == cue.sourceSegment.index
                && segment.text == cue.sourceSegment.text
                && segment.speaker == cue.sourceSegment.speaker
                && segment.speakerLineAssignments
                    == cue.sourceSegment.speakerLineAssignments
                && segment.speakerAvatarLinePerformances
                    == cue.sourceSegment.speakerAvatarLinePerformances
                && segment.isGap == cue.sourceSegment.isGap
                && segment.source == cue.sourceSegment.source
        }
    }

    func rebased(toSourceRevision revision: Int) -> SubtitleTranslationTrack {
        SubtitleTranslationTrack(
            id: id,
            sourceTrackID: sourceTrackID,
            sourceRevision: revision,
            sourceLanguage: sourceLanguage,
            targetLanguageTag: targetLanguageTag,
            providerID: providerID,
            outputStyle: outputStyle,
            createdAt: createdAt,
            isStale: false,
            cues: cues
        )
    }

    /// Rebinds a completed translation to the live subtitle rows without
    /// copying any stale timing or presentation metadata over foreground edits.
    /// Translation text remains valid only while each stable-ID source text is
    /// byte-identical to the text sent to the provider.
    func rebasedAfterConcurrentSourceEdits(
        to sourceSegments: [SubtitleSegment],
        sourceRevision revision: Int
    ) -> SubtitleTranslationTrack? {
        let source = sourceSegments.filter {
            !$0.isGap
                && !$0.text.trimmingCharacters(
                    in: .whitespacesAndNewlines
                ).isEmpty
        }
        guard sourceTrackID == Self.canonicalSourceTrackID,
              isComplete,
              source.count == cues.count else { return nil }
        let cuesByID = Dictionary(
            cues.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        guard cuesByID.count == cues.count else { return nil }
        let rebasedCues = source.compactMap { segment -> SubtitleTranslationCue? in
            guard let cue = cuesByID[segment.id],
                  cue.sourceSegment.text == segment.text else { return nil }
            return SubtitleTranslationCue(
                sourceSegment: segment,
                translatedText: cue.translatedText,
                requestSucceeded: cue.requestSucceeded,
                failureDetail: cue.failureDetail
            )
        }
        guard rebasedCues.count == source.count else { return nil }
        return SubtitleTranslationTrack(
            id: id,
            sourceTrackID: sourceTrackID,
            sourceRevision: revision,
            sourceLanguage: sourceLanguage,
            targetLanguageTag: targetLanguageTag,
            providerID: providerID,
            outputStyle: outputStyle,
            createdAt: createdAt,
            isStale: false,
            cues: rebasedCues
        )
    }

    func presentationSegments() -> [SubtitleSegment]? {
        guard isComplete else { return nil }
        return cues.map { cue in
            cue.sourceSegment.updatingText(
                Self.presentationText(
                    translatedText: cue.translatedText,
                    sourceText: cue.sourceSegment.text,
                    style: outputStyle
                ),
                source: "subtitle_translation_\(providerID.rawValue)"
            )
        }
    }

    static func presentationText(
        translatedText: String,
        sourceText: String,
        style: SubtitleTranslationOutputStyle
    ) -> String {
        let translationLine = singleLogicalLine(translatedText)
        let sourceLine = singleLogicalLine(sourceText)
        switch style {
        case .translatedOnly:
            return translatedText
        case .translationAndOriginal:
            return "\(translationLine)\n(\(sourceLine))"
        }
    }

    private static func singleLogicalLine(_ value: String) -> String {
        value.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}

nonisolated struct SubtitleTranslationProjectState: Codable, Equatable, Sendable {
    var isEnabled: Bool
    var outputStyle: SubtitleTranslationOutputStyle
    var providerID: SubtitleTranslationProviderID
    var sourceLanguage: SubtitleSourceLanguageProvenance?
    var targetLanguageTags: [String]
    var tracks: [SubtitleTranslationTrack]
    var activeTrackID: UUID?

    static let initial = SubtitleTranslationProjectState(
        isEnabled: false,
        outputStyle: .translatedOnly,
        providerID: .apple,
        sourceLanguage: nil,
        targetLanguageTags: [],
        tracks: [],
        activeTrackID: nil
    )

    var activeTrack: SubtitleTranslationTrack? {
        guard let activeTrackID else { return nil }
        return tracks.first { $0.id == activeTrackID && !$0.isStale }
    }

    @discardableResult
    mutating func addTargetLanguage(_ languageTag: String) -> Bool {
        let normalized = SubtitleSourceLanguageProvenance
            .normalizedLanguageTag(languageTag)
        guard !normalized.isEmpty,
              !targetLanguageTags.contains(where: {
                  $0.caseInsensitiveCompare(normalized) == .orderedSame
              }),
              targetLanguageTags.count < outputStyle.maximumTargetCount else {
            return false
        }
        targetLanguageTags.append(normalized)
        return true
    }

    mutating func removeTargetLanguage(_ languageTag: String) {
        targetLanguageTags.removeAll {
            $0.caseInsensitiveCompare(languageTag) == .orderedSame
        }
        if let activeTrack,
           activeTrack.targetLanguageTag.caseInsensitiveCompare(languageTag)
            == .orderedSame {
            activeTrackID = nil
        }
    }

    mutating func setOutputStyle(_ style: SubtitleTranslationOutputStyle) {
        outputStyle = style
        if targetLanguageTags.count > style.maximumTargetCount {
            targetLanguageTags = Array(
                targetLanguageTags.prefix(style.maximumTargetCount)
            )
        }
    }

    @discardableResult
    mutating func install(_ track: SubtitleTranslationTrack) -> Bool {
        guard track.isComplete,
              track.providerID == providerID,
              track.outputStyle == outputStyle,
              targetLanguageTags.contains(where: {
                  $0.caseInsensitiveCompare(track.targetLanguageTag)
                    == .orderedSame
              }) else { return false }
        tracks.removeAll {
            $0.targetLanguageTag.caseInsensitiveCompare(track.targetLanguageTag)
                == .orderedSame
                && $0.outputStyle == track.outputStyle
                && $0.providerID == track.providerID
        }
        tracks.append(track)
        if activeTrackID == nil
            || targetLanguageTags.first?.caseInsensitiveCompare(
                track.targetLanguageTag
            ) == .orderedSame {
            activeTrackID = track.id
        }
        return true
    }

    mutating func markTracksStale(exceptSourceRevision revision: Int) {
        for index in tracks.indices where tracks[index].sourceRevision != revision {
            tracks[index].isStale = true
        }
        if activeTrack?.sourceRevision != revision {
            activeTrackID = nil
        }
    }
}
