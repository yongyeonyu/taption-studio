import Foundation
import Testing
@testable import TaptionSpeechPolicy

struct ContextCorrectionProposalTests {
    private let cueID = UUID()

    private func request(_ text: String, revision: Int = 7) -> ContextCorrectionRequest {
        ContextCorrectionRequest(
            requestID: "req-1",
            sourceRevision: revision,
            language: "ko",
            glossary: [],
            cues: [ContextCorrectionCue(id: cueID, text: text)]
        )
    }

    private func response(_ findings: [ContextCorrectionFinding], revision: Int = 7) -> ContextCorrectionResponse {
        ContextCorrectionResponse(schemaVersion: 1, requestID: "req-1", sourceRevision: revision, findings: findings)
    }

    @Test func prefilterSendsOnlyUnknownLatinLowConfidenceOrUnchecked() {
        let latin = ContextCorrectionCue(id: UUID(), text: "오늘 파이널컷 대신 Vrew 써요")
        let glossaryOnly = ContextCorrectionCue(id: UUID(), text: "FINALiER 업데이트")
        let plain = ContextCorrectionCue(id: UUID(), text: "오늘 날씨가 좋네요")
        let lowConfidence = ContextCorrectionCue(id: UUID(), text: "다빈치 리졸브로 넘겨요")
        let checked = ContextCorrectionCue(id: UUID(), text: "Premiere 대신")
        let selection = ContextCorrectionPrefilter.select(
            cues: [latin, glossaryOnly, plain, lowConfidence, checked],
            lowConfidenceCueIDs: [lowConfidence.id],
            glossary: ["FINALiER"],
            checkedFingerprints: [AIAssistCacheKey.cueFingerprint(checked.text)],
            maxCharacters: 1_000
        )
        #expect(selection.cues.map(\.id) == [latin.id, lowConfidence.id])
        #expect(selection.skippedUnsuspicious == 2)
        #expect(selection.skippedAlreadyChecked == 1)
    }

    @Test func prefilterDefersCuesBeyondTheSizeLimit() {
        let cues = (0..<3).map { ContextCorrectionCue(id: UUID(), text: "cue \($0) 0123456789") }
        let selection = ContextCorrectionPrefilter.select(cues: cues, maxCharacters: 30)
        #expect(selection.cues.count == 1)
        #expect(selection.deferred == 2)
    }

    @Test func validFindingBecomesAnUnderlineWithAtMostThreeCandidates() {
        let text = "오늘은 파이널 컷 대신 피날리어를 써요"
        let start = (text as NSString).range(of: "피날리어").location
        let result = ContextCorrectionProposalValidator.validate(
            response([ContextCorrectionFinding(
                cueID: cueID, utf16Start: start, utf16Length: 4, original: "피날리어",
                candidates: ["파이널리어", " FINALiER ", "피날리어", "FINALiER", "파이널라이어", "4번째"]
            )]),
            for: request(text),
            currentRevision: 7
        )
        guard case .accepted(let suggestions, let rejected) = result else {
            Issue.record("expected accepted, got \(result)")
            return
        }
        #expect(rejected.isEmpty)
        #expect(suggestions.first?.utf16Start == start)
        // Trimmed, original and duplicates dropped, capped at three.
        #expect(suggestions.first?.candidates == ["파이널리어", "FINALiER", "파이널라이어"])
    }

    @Test func wrongOffsetIsRelocatedWhenUniqueAndRejectedWhenAmbiguous() {
        let unique = ContextCorrectionProposalValidator.validate(
            response([ContextCorrectionFinding(cueID: cueID, utf16Start: 0, utf16Length: 3, original: "유투브", candidates: ["유튜브"])]),
            for: request("제 유투브 채널"),
            currentRevision: 7
        )
        #expect(unique == .accepted([ContextCorrectionSuggestion(
            cueID: cueID, utf16Start: 2, utf16Length: 3, original: "유투브", candidates: ["유튜브"], reason: nil
        )], rejected: [:]))

        let ambiguous = ContextCorrectionProposalValidator.validate(
            response([ContextCorrectionFinding(cueID: cueID, utf16Start: 0, utf16Length: 3, original: "유투브", candidates: ["유튜브"])]),
            for: request("제 유투브 말고 유투브"),
            currentRevision: 7
        )
        #expect(ambiguous == .accepted([], rejected: [.rangeMismatch: 1]))
    }

    @Test func staleRevisionDiscardsTheWholeResponse() {
        let finding = ContextCorrectionFinding(cueID: cueID, utf16Start: 2, utf16Length: 3, original: "유투브", candidates: ["유튜브"])
        // The user edited subtitles after the request: revision 7 -> 8.
        #expect(ContextCorrectionProposalValidator.validate(response([finding]), for: request("제 유투브 채널"), currentRevision: 8)
            == .discarded(reason: "stale_revision"))
    }

    @Test func unknownCueEmptyCandidatesAndOverlapsAreRejected() {
        let text = "애플 펜슬 프로로 편집"
        let result = ContextCorrectionProposalValidator.validate(
            response([
                ContextCorrectionFinding(cueID: UUID(), utf16Start: 0, utf16Length: 2, original: "애플", candidates: ["Apple"]),
                ContextCorrectionFinding(cueID: cueID, utf16Start: 0, utf16Length: 2, original: "애플", candidates: ["애플", "  "]),
                ContextCorrectionFinding(cueID: cueID, utf16Start: 0, utf16Length: 5, original: "애플 펜슬", candidates: ["Apple Pencil"]),
                ContextCorrectionFinding(cueID: cueID, utf16Start: 3, utf16Length: 2, original: "펜슬", candidates: ["Pencil"])
            ]),
            for: request(text),
            currentRevision: 7
        )
        guard case .accepted(let suggestions, let rejected) = result else {
            Issue.record("expected accepted")
            return
        }
        #expect(suggestions.map(\.original) == ["애플 펜슬"])
        #expect(rejected == [.unknownCue: 1, .noCandidates: 1, .overlapping: 1])
    }

    @Test func rangeInsideAComposedCharacterIsRejected() {
        // "👍🏽" is one character of four UTF-16 units; "요👍" ends inside it.
        let text = "좋아요👍🏽"
        let result = ContextCorrectionProposalValidator.validate(
            response([ContextCorrectionFinding(cueID: cueID, utf16Start: 2, utf16Length: 3, original: "요👍", candidates: ["x"])]),
            for: request(text),
            currentRevision: 7
        )
        #expect(result == .accepted([], rejected: [.rangeMismatch: 1]))
    }

    @Test func requestRoundTripsThroughJSON() throws {
        let original = request("FINALiER 자막")
        let decoded = try JSONDecoder().decode(ContextCorrectionRequest.self, from: JSONEncoder().encode(original))
        #expect(decoded == original)
        #expect(decoded.schemaVersion == 1)
    }

    @Test func popoverMergeKeepsSourcePriorityAndLimit() {
        let merged = ContextCorrectionCandidateMerger.merge(
            [["FINALiER"], ["파이널리어", "FINALiER"], [], ["피날리어", "파이널라이어"]],
            original: "피날리어"
        )
        #expect(merged == ["FINALiER", "파이널리어", "파이널라이어"])
    }
}
