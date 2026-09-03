import Foundation
import Testing
@testable import Taption

@Suite("Subtitle translation external AI interchange")
struct SubtitleTranslationExternalAIInterchangeTests {
    @Test func exportContainsOnlyStableCueDataAndDeterministicInstruction() throws {
        let request = makeRequest()
        let first = try SubtitleTranslationExternalAIInterchange.exportRequest(for: request)
        let second = try SubtitleTranslationExternalAIInterchange.exportRequest(for: request)
        #expect(first == second)
        let envelope = try JSONDecoder().decode(
            SubtitleTranslationExternalAIRequestEnvelope.self,
            from: first
        )
        #expect(envelope.schema == SubtitleTranslationExternalAIRequestEnvelope.schema)
        #expect(envelope.cues.map(\.cueID) == request.sourceSegments.map(\.id))
        #expect(envelope.cues.map(\.sourceText) == request.sourceSegments.map(\.text))
        #expect(envelope.instruction.contains("Return exactly one JSON object"))
        #expect(!envelope.instruction.contains("start"))
    }

    @Test func validResultBuildsProposalAndPreservesSourceSnapshot() throws {
        let request = makeRequest()
        let result = try SubtitleTranslationExternalAIResultEnvelope(
            request: request,
            cues: request.sourceSegments.map {
                .init(cueID: $0.id, sourceText: $0.text, translatedText: "번역 \($0.index)")
            }
        )
        let data = try JSONEncoder().encode(result)
        let proposal = try SubtitleTranslationExternalAIInterchange.importProposal(data, for: request)
        try SubtitleTranslationProposalValidator.validate(request: request, proposal: proposal)
        #expect(proposal.cues.map(\.cueID) == request.sourceSegments.map(\.id))
        #expect(proposal.sourceSegments == request.sourceSegments)
    }

    @Test func staleMetadataSourceEchoAndUnknownFieldsAreRejected() throws {
        let request = makeRequest()
        let valid = try SubtitleTranslationExternalAIResultEnvelope(
            request: request,
            cues: request.sourceSegments.map {
                .init(cueID: $0.id, sourceText: $0.text, translatedText: "번역")
            }
        )
        var metadata = try JSONSerialization.jsonObject(
            with: JSONEncoder().encode(valid)
        ) as! [String: Any]
        metadata["sourceRevision"] = request.sourceRevision + 1
        let stale = try JSONSerialization.data(withJSONObject: metadata)
        #expect(throws: SubtitleTranslationExternalAIInterchangeError.requestMetadataMismatch) {
            try SubtitleTranslationExternalAIInterchange.importProposal(stale, for: request)
        }

        var sourceTampered = try JSONSerialization.jsonObject(
            with: JSONEncoder().encode(valid)
        ) as! [String: Any]
        var cues = sourceTampered["cues"] as! [[String: Any]]
        cues[0]["sourceText"] = "tampered"
        sourceTampered["cues"] = cues
        let tampered = try JSONSerialization.data(withJSONObject: sourceTampered)
        #expect(throws: SubtitleTranslationExternalAIInterchangeError.sourceTextMismatch) {
            try SubtitleTranslationExternalAIInterchange.importProposal(tampered, for: request)
        }

        sourceTampered["unexpected"] = true
        let unknown = try JSONSerialization.data(withJSONObject: sourceTampered)
        #expect(throws: SubtitleTranslationExternalAIInterchangeError.unknownField("unexpected")) {
            try SubtitleTranslationExternalAIInterchange.importProposal(unknown, for: request)
        }
    }

    @Test func missingDuplicateReorderedOrBlankCuesAreRejected() throws {
        let request = makeRequest()
        let make = { (cues: [SubtitleTranslationExternalAIResultCue]) throws -> Data in
            try JSONEncoder().encode(SubtitleTranslationExternalAIResultEnvelope(request: request, cues: cues))
        }
        let valid = request.sourceSegments.map {
            SubtitleTranslationExternalAIResultCue(cueID: $0.id, sourceText: $0.text, translatedText: "번역")
        }
        #expect(throws: SubtitleTranslationExternalAIInterchangeError.cueOrderMismatch) {
            try SubtitleTranslationExternalAIInterchange.importProposal(try make([valid[0]]), for: request)
        }
        #expect(throws: SubtitleTranslationExternalAIInterchangeError.duplicateCueID) {
            try SubtitleTranslationExternalAIInterchange.importProposal(try make([valid[0], valid[0]]), for: request)
        }
        #expect(throws: SubtitleTranslationExternalAIInterchangeError.cueOrderMismatch) {
            try SubtitleTranslationExternalAIInterchange.importProposal(try make(Array(valid.reversed())), for: request)
        }
        let blank = [valid[0], .init(cueID: valid[1].cueID, sourceText: valid[1].sourceText, translatedText: " ")]
        #expect(throws: SubtitleTranslationExternalAIInterchangeError.emptyTranslatedText) {
            try SubtitleTranslationExternalAIInterchange.importProposal(try make(blank), for: request)
        }
    }

    private func makeRequest() -> SubtitleTranslationRequest {
        SubtitleTranslationRequest(
            requestID: "request-1",
            generationID: "generation-1",
            sourceRevision: 7,
            sourceLanguage: .init(languageTag: "en-US", origin: .recognitionMetadata),
            targetLanguageTag: "ko-KR",
            providerID: .openAI,
            outputStyle: .translatedOnly,
            sourceSegments: [
                SubtitleSegment(
                    id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
                    index: 1,
                    start: 1.25,
                    end: 2.5,
                    text: "Hello",
                    source: "fixture"
                ),
                SubtitleSegment(
                    id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!,
                    index: 2,
                    start: 3,
                    end: 4.75,
                    text: "Taption",
                    source: "fixture"
                )
            ]
        )
    }
}
