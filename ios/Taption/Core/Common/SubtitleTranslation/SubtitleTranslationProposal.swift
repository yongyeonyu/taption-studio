import Foundation

nonisolated struct SubtitleTranslationRequest: Codable, Equatable, Sendable {
    let requestID: String
    let generationID: String
    let sourceRevision: Int
    let sourceLanguage: SubtitleSourceLanguageProvenance
    let targetLanguageTag: String
    let providerID: SubtitleTranslationProviderID
    let outputStyle: SubtitleTranslationOutputStyle
    let sourceSegments: [SubtitleSegment]

    init(
        requestID: String = UUID().uuidString,
        generationID: String = UUID().uuidString,
        sourceRevision: Int,
        sourceLanguage: SubtitleSourceLanguageProvenance,
        targetLanguageTag: String,
        providerID: SubtitleTranslationProviderID,
        outputStyle: SubtitleTranslationOutputStyle,
        sourceSegments: [SubtitleSegment]
    ) {
        self.requestID = requestID
        self.generationID = generationID
        self.sourceRevision = sourceRevision
        self.sourceLanguage = sourceLanguage
        self.targetLanguageTag = SubtitleSourceLanguageProvenance
            .normalizedLanguageTag(targetLanguageTag)
        self.providerID = providerID
        self.outputStyle = outputStyle
        self.sourceSegments = Self.canonicalSourceSnapshot(from: sourceSegments)
    }

    static func canonicalSourceSnapshot(
        from sourceSegments: [SubtitleSegment]
    ) -> [SubtitleSegment] {
        sourceSegments.filter {
            !$0.isGap
                && !$0.text.trimmingCharacters(
                    in: .whitespacesAndNewlines
                ).isEmpty
        }
    }
}

nonisolated struct SubtitleTranslationProposalCue: Codable, Equatable, Sendable {
    let cueID: UUID
    let translatedText: String

    var id: UUID { cueID }
}

nonisolated struct SubtitleTranslationProposal: Codable, Equatable, Sendable {
    let requestID: String
    let generationID: String
    let sourceRevision: Int
    let sourceLanguage: SubtitleSourceLanguageProvenance
    let targetLanguageTag: String
    let providerID: SubtitleTranslationProviderID
    let outputStyle: SubtitleTranslationOutputStyle
    let sourceSegments: [SubtitleSegment]
    let cues: [SubtitleTranslationProposalCue]

    init(
        requestID: String,
        generationID: String,
        sourceRevision: Int,
        sourceLanguage: SubtitleSourceLanguageProvenance,
        targetLanguageTag: String,
        providerID: SubtitleTranslationProviderID,
        outputStyle: SubtitleTranslationOutputStyle,
        sourceSegments: [SubtitleSegment],
        cues: [SubtitleTranslationProposalCue]
    ) {
        self.requestID = requestID
        self.generationID = generationID
        self.sourceRevision = sourceRevision
        self.sourceLanguage = sourceLanguage
        self.targetLanguageTag = SubtitleSourceLanguageProvenance
            .normalizedLanguageTag(targetLanguageTag)
        self.providerID = providerID
        self.outputStyle = outputStyle
        self.sourceSegments = sourceSegments
        self.cues = cues
    }
}

nonisolated enum SubtitleTranslationProposalValidationError: Error, Equatable, Sendable {
    case invalidRequestID
    case invalidGenerationID
    case invalidProposalRequestID
    case invalidProposalGenerationID
    case requestIDMismatch
    case generationIDMismatch
    case sourceRevisionMismatch
    case sourceLanguageMismatch
    case sourceSnapshotMismatch
    case invalidSourceSnapshot
    case cueCountMismatch
    case duplicateCueID
    case cueOrderMismatch
    case targetLanguageMismatch
    case outputStyleMismatch
    case providerMismatch
    case emptyTranslatedText
}

nonisolated enum SubtitleTranslationProposalValidator {
    static func validate(
        request: SubtitleTranslationRequest,
        proposal: SubtitleTranslationProposal
    ) throws {
        guard hasIdentity(request.requestID) else {
            throw SubtitleTranslationProposalValidationError.invalidRequestID
        }
        guard hasIdentity(request.generationID) else {
            throw SubtitleTranslationProposalValidationError.invalidGenerationID
        }
        guard hasIdentity(proposal.requestID) else {
            throw SubtitleTranslationProposalValidationError.invalidProposalRequestID
        }
        guard hasIdentity(proposal.generationID) else {
            throw SubtitleTranslationProposalValidationError.invalidProposalGenerationID
        }
        guard request.requestID == proposal.requestID else {
            throw SubtitleTranslationProposalValidationError.requestIDMismatch
        }
        guard request.generationID == proposal.generationID else {
            throw SubtitleTranslationProposalValidationError.generationIDMismatch
        }
        guard request.sourceRevision == proposal.sourceRevision else {
            throw SubtitleTranslationProposalValidationError.sourceRevisionMismatch
        }
        guard request.sourceLanguage == proposal.sourceLanguage else {
            throw SubtitleTranslationProposalValidationError.sourceLanguageMismatch
        }
        guard request.sourceSegments == proposal.sourceSegments else {
            throw SubtitleTranslationProposalValidationError.sourceSnapshotMismatch
        }
        guard isValidSourceSnapshot(request.sourceSegments) else {
            throw SubtitleTranslationProposalValidationError.invalidSourceSnapshot
        }
        guard request.targetLanguageTag.caseInsensitiveCompare(
            proposal.targetLanguageTag
        ) == .orderedSame else {
            throw SubtitleTranslationProposalValidationError.targetLanguageMismatch
        }
        guard request.outputStyle == proposal.outputStyle else {
            throw SubtitleTranslationProposalValidationError.outputStyleMismatch
        }
        guard request.providerID == proposal.providerID else {
            throw SubtitleTranslationProposalValidationError.providerMismatch
        }

        let sourceIDs = request.sourceSegments.map(\.id)
        guard proposal.cues.count == sourceIDs.count else {
            throw SubtitleTranslationProposalValidationError.cueCountMismatch
        }
        let proposalIDs = proposal.cues.map(\.cueID)
        guard Set(proposalIDs).count == proposalIDs.count else {
            throw SubtitleTranslationProposalValidationError.duplicateCueID
        }
        guard proposalIDs == sourceIDs else {
            throw SubtitleTranslationProposalValidationError.cueOrderMismatch
        }
        guard proposal.cues.allSatisfy({
            !$0.translatedText.trimmingCharacters(
                in: .whitespacesAndNewlines
            ).isEmpty
        }) else {
            throw SubtitleTranslationProposalValidationError.emptyTranslatedText
        }
    }

    static func validate(
        request: SubtitleTranslationRequest,
        proposal: SubtitleTranslationProposal,
        currentSourceSegments: [SubtitleSegment],
        currentSourceRevision: Int
    ) throws {
        try validate(request: request, proposal: proposal)
        guard request.sourceRevision == currentSourceRevision else {
            throw SubtitleTranslationProposalValidationError.sourceRevisionMismatch
        }
        guard request.sourceSegments == SubtitleTranslationRequest
            .canonicalSourceSnapshot(from: currentSourceSegments) else {
            throw SubtitleTranslationProposalValidationError.sourceSnapshotMismatch
        }
    }

    static func isValid(
        request: SubtitleTranslationRequest,
        proposal: SubtitleTranslationProposal
    ) -> Bool {
        (try? validate(request: request, proposal: proposal)) != nil
    }

    static func isValid(
        request: SubtitleTranslationRequest,
        proposal: SubtitleTranslationProposal,
        currentSourceSegments: [SubtitleSegment],
        currentSourceRevision: Int
    ) -> Bool {
        (try? validate(
            request: request,
            proposal: proposal,
            currentSourceSegments: currentSourceSegments,
            currentSourceRevision: currentSourceRevision
        )) != nil
    }

    private static func hasIdentity(_ value: String) -> Bool {
        !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private static func isValidSourceSnapshot(
        _ sourceSegments: [SubtitleSegment]
    ) -> Bool {
        !sourceSegments.isEmpty
            && sourceSegments.allSatisfy {
                !$0.isGap
                    && !$0.text.trimmingCharacters(
                        in: .whitespacesAndNewlines
                    ).isEmpty
            }
            && Set(sourceSegments.map(\.id)).count == sourceSegments.count
    }
}
