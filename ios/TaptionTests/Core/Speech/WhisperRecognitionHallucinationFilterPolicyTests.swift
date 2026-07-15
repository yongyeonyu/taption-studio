import Foundation
import Testing
@testable import Taption

struct WhisperRecognitionHallucinationFilterPolicyTests {
    private func row(
        _ start: TimeInterval,
        _ end: TimeInterval,
        text: String = "hi",
        state: WhisperRecognitionDraftState = .finalized
    ) -> WhisperRecognitionDraftRow {
        WhisperRecognitionDraftRow(
            id: UUID(),
            start: start,
            end: end,
            text: text,
            state: state,
            sourceWindowID: nil
        )
    }

    private func range(_ start: TimeInterval, _ end: TimeInterval) -> RecognitionTimeRange {
        RecognitionTimeRange(start: start, end: end)
    }

    @Test func dropsRowEntirelyInSilence() {
        let rows = [row(0, 2), row(30, 32)]
        let result = WhisperRecognitionHallucinationFilterPolicy.filter(
            rows: rows,
            vadSpeechRanges: [range(0, 5)]
        )
        #expect(result.keptRows.map(\.start) == [0])
        #expect(result.droppedRows.map(\.start) == [30])
        #expect(result.didDropAny)
    }

    @Test func keepsRowOverlappingSpeech() {
        let result = WhisperRecognitionHallucinationFilterPolicy.filter(
            rows: [row(4, 7)],
            vadSpeechRanges: [range(0, 5)]
        )
        #expect(result.keptRows.count == 1)
        #expect(!result.didDropAny)
    }

    @Test func failsOpenWithNoVADRanges() {
        let rows = [row(0, 2), row(100, 102)]
        let result = WhisperRecognitionHallucinationFilterPolicy.filter(
            rows: rows,
            vadSpeechRanges: []
        )
        #expect(result.keptRows.count == 2)
        #expect(!result.didDropAny)
    }

    @Test func neverDropsUserEditedRows() {
        let rows = [row(30, 32, state: .userEdited)]
        let result = WhisperRecognitionHallucinationFilterPolicy.filter(
            rows: rows,
            vadSpeechRanges: [range(0, 5)]
        )
        #expect(result.keptRows.count == 1)
        #expect(!result.didDropAny)
    }

    @Test func toleranceRescuesRowNearSpeechEdge() {
        // Row sits just after the detected speech end (5.0) — within tolerance.
        let result = WhisperRecognitionHallucinationFilterPolicy.filter(
            rows: [row(5.1, 5.3)],
            vadSpeechRanges: [range(0, 5)],
            boundaryTolerance: 0.25
        )
        #expect(result.keptRows.count == 1)

        // With zero tolerance the same row is a hallucination.
        let strict = WhisperRecognitionHallucinationFilterPolicy.filter(
            rows: [row(5.1, 5.3)],
            vadSpeechRanges: [range(0, 5)],
            boundaryTolerance: 0
        )
        #expect(strict.droppedRows.count == 1)
    }

    @Test func handlesMultipleUnsortedRangesAndRows() {
        let rows = [row(50, 52), row(8, 9), row(0, 1)]
        let result = WhisperRecognitionHallucinationFilterPolicy.filter(
            rows: rows,
            vadSpeechRanges: [range(7, 10), range(0, 3)]
        )
        // 0–1 and 8–9 overlap speech; 50–52 is silence.
        #expect(Set(result.keptRows.map(\.start)) == [0, 8])
        #expect(result.droppedRows.map(\.start) == [50])
    }

    @Test func preservesOrderOfKeptRows() {
        let rows = [row(0, 1), row(20, 21), row(2, 3)]
        let result = WhisperRecognitionHallucinationFilterPolicy.filter(
            rows: rows,
            vadSpeechRanges: [range(0, 5)]
        )
        #expect(result.keptRows.map(\.start) == [0, 2])
    }
}
