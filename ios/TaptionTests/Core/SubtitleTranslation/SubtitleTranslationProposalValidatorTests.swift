import Foundation
import Testing
@testable import Taption

@Suite("Subtitle translation proposal validation")
struct SubtitleTranslationProposalValidatorTests {
    @Test func validProposalBuildsOnlyFromTheFrozenSourceSnapshot() throws {
        var source = Self.makeSegments()
        let request = makeRequest(sourceSegments: source)
        let proposal = makeProposal(for: request)
        source[0] = source[0].updatingText("Changed after request")

        try SubtitleTranslationProposalValidator.validate(
            request: request,
            proposal: proposal,
            currentSourceSegments: request.sourceSegments,
            currentSourceRevision: request.sourceRevision
        )
        let track = try #require(SubtitleTranslationTrackBuilder.build(
            request: request,
            proposal: proposal
        ))
        #expect(track.cues.map { $0.sourceSegment } == request.sourceSegments)
        #expect(track.cues.map { $0.sourceSegment } != source)
        #expect(track.cues.map { $0.translatedText } == ["안녕하세요", "Taption"])
    }

    @Test func requestAndGenerationIdentityMustMatch() {
        let request = makeRequest()
        let requestMismatch = makeProposal(
            for: request,
            requestID: "other-request"
        )
        let generationMismatch = makeProposal(
            for: request,
            generationID: "other-generation"
        )

        #expect(!SubtitleTranslationProposalValidator.isValid(
            request: request,
            proposal: requestMismatch
        ))
        #expect(!SubtitleTranslationProposalValidator.isValid(
            request: request,
            proposal: generationMismatch
        ))
        #expect(SubtitleTranslationTrackBuilder.build(
            request: request,
            proposal: requestMismatch
        ) == nil)
    }

    @Test func staleRevisionOrChangedSourceSnapshotIsRejected() {
        let request = makeRequest()
        let proposal = makeProposal(for: request)
        var changedSource = request.sourceSegments
        changedSource[0] = changedSource[0].updatingText("Changed")

        #expect(!SubtitleTranslationProposalValidator.isValid(
            request: request,
            proposal: proposal,
            currentSourceSegments: request.sourceSegments,
            currentSourceRevision: request.sourceRevision + 1
        ))
        #expect(!SubtitleTranslationProposalValidator.isValid(
            request: request,
            proposal: proposal,
            currentSourceSegments: changedSource,
            currentSourceRevision: request.sourceRevision
        ))
        #expect(!SubtitleTranslationProposalValidator.isValid(
            request: request,
            proposal: makeProposal(
                for: request,
                sourceSegments: changedSource
            )
        ))
    }

    @Test func cuesRequireExactCountUniqueIDsAndCanonicalOrder() {
        let request = makeRequest()
        let valid = makeProposal(for: request)
        let reversed = makeProposal(
            for: request,
            cues: Array(valid.cues.reversed())
        )
        let duplicate = makeProposal(
            for: request,
            cues: [valid.cues[0], valid.cues[0]]
        )
        let missing = makeProposal(
            for: request,
            cues: [valid.cues[0]]
        )

        #expect(SubtitleTranslationProposalValidator.isValid(
            request: request,
            proposal: valid
        ))
        #expect(!SubtitleTranslationProposalValidator.isValid(
            request: request,
            proposal: reversed
        ))
        #expect(!SubtitleTranslationProposalValidator.isValid(
            request: request,
            proposal: duplicate
        ))
        #expect(!SubtitleTranslationProposalValidator.isValid(
            request: request,
            proposal: missing
        ))
    }

    @Test func targetStyleProviderAndTranslatedTextAreValidated() {
        let request = makeRequest()
        let valid = makeProposal(for: request)
        let targetMismatch = makeProposal(for: request, targetLanguageTag: "ja")
        let styleMismatch = makeProposal(
            for: request,
            outputStyle: .translationAndOriginal
        )
        let providerMismatch = makeProposal(
            for: request,
            providerID: .openAI
        )
        let blankText = makeProposal(
            for: request,
            cues: [
                .init(cueID: request.sourceSegments[0].id, translatedText: " "),
                valid.cues[1]
            ]
        )

        #expect(!SubtitleTranslationProposalValidator.isValid(
            request: request,
            proposal: targetMismatch
        ))
        #expect(!SubtitleTranslationProposalValidator.isValid(
            request: request,
            proposal: styleMismatch
        ))
        #expect(!SubtitleTranslationProposalValidator.isValid(
            request: request,
            proposal: providerMismatch
        ))
        #expect(!SubtitleTranslationProposalValidator.isValid(
            request: request,
            proposal: blankText
        ))
    }

    private func makeRequest(
        sourceSegments: [SubtitleSegment]? = nil,
        requestID: String = "request-1",
        generationID: String = "generation-1",
        targetLanguageTag: String = "ko-KR",
        providerID: SubtitleTranslationProviderID = .apple,
        outputStyle: SubtitleTranslationOutputStyle = .translatedOnly
    ) -> SubtitleTranslationRequest {
        SubtitleTranslationRequest(
            requestID: requestID,
            generationID: generationID,
            sourceRevision: 7,
            sourceLanguage: .init(
                languageTag: "en-US",
                origin: .recognitionMetadata
            ),
            targetLanguageTag: targetLanguageTag,
            providerID: providerID,
            outputStyle: outputStyle,
            sourceSegments: sourceSegments ?? Self.makeSegments()
        )
    }

    private func makeProposal(
        for request: SubtitleTranslationRequest,
        requestID: String? = nil,
        generationID: String? = nil,
        targetLanguageTag: String? = nil,
        providerID: SubtitleTranslationProviderID? = nil,
        outputStyle: SubtitleTranslationOutputStyle? = nil,
        sourceSegments: [SubtitleSegment]? = nil,
        cues: [SubtitleTranslationProposalCue]? = nil
    ) -> SubtitleTranslationProposal {
        SubtitleTranslationProposal(
            requestID: requestID ?? request.requestID,
            generationID: generationID ?? request.generationID,
            sourceRevision: request.sourceRevision,
            sourceLanguage: request.sourceLanguage,
            targetLanguageTag: targetLanguageTag ?? request.targetLanguageTag,
            providerID: providerID ?? request.providerID,
            outputStyle: outputStyle ?? request.outputStyle,
            sourceSegments: sourceSegments ?? request.sourceSegments,
            cues: cues ?? request.sourceSegments.map {
                SubtitleTranslationProposalCue(
                    cueID: $0.id,
                    translatedText: $0.index == 1 ? "안녕하세요" : "Taption"
                )
            }
        )
    }

    private static func makeSegments() -> [SubtitleSegment] {
        [
            SubtitleSegment(
                id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
                index: 1,
                start: 1.25,
                end: 2.5,
                text: "Hello",
                speaker: "Speaker 1",
                speakerLineAssignments: ["Speaker 1"],
                source: "fixture"
            ),
            SubtitleSegment(
                id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!,
                index: 2,
                start: 3,
                end: 4.75,
                text: "Taption",
                speaker: "Speaker 2",
                source: "fixture"
            )
        ]
    }
}
