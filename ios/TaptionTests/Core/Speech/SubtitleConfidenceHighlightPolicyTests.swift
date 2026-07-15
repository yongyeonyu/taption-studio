import Foundation
import Testing
@testable import Taption

struct SubtitleConfidenceHighlightPolicyTests {
    private func row(
        _ id: UUID = UUID(),
        confidence: Double?
    ) -> WhisperRecognitionDraftRow {
        WhisperRecognitionDraftRow(
            id: id,
            start: 0,
            end: 1,
            text: "row",
            confidence: confidence,
            state: .stableDraft,
            sourceWindowID: nil
        )
    }

    @Test func lowConfidenceBelowThresholdHighlights() {
        #expect(SubtitleConfidenceHighlightPolicy.isLowConfidence(0.4))
        #expect(SubtitleConfidenceHighlightPolicy.isLowConfidence(SubtitleConfidenceHighlightPolicy.lowConfidenceThreshold))
    }

    @Test func highConfidenceDoesNotHighlight() {
        #expect(!SubtitleConfidenceHighlightPolicy.isLowConfidence(0.9))
    }

    @Test func nilConfidenceNeverHighlights() {
        // Manual, imported, or user-edited rows carry no confidence.
        #expect(!SubtitleConfidenceHighlightPolicy.isLowConfidence(nil))
    }

    @Test func collectsOnlyLowConfidenceRowIDs() {
        let lowID = UUID()
        let highID = UUID()
        let nilID = UUID()
        let ids = SubtitleConfidenceHighlightPolicy.lowConfidenceRowIDs([
            row(lowID, confidence: 0.3),
            row(highID, confidence: 0.95),
            row(nilID, confidence: nil),
        ])
        #expect(ids == [lowID])
    }

    @Test func updatingAddsLowAndRemovesRecoveredIDs() {
        let a = UUID()
        let b = UUID()
        // a starts low.
        var ids = SubtitleConfidenceHighlightPolicy.updating([], withRows: [row(a, confidence: 0.3)])
        #expect(ids == [a])
        // A later snapshot re-recognizes a at high confidence and adds b (low).
        ids = SubtitleConfidenceHighlightPolicy.updating(
            ids,
            withRows: [row(a, confidence: 0.9), row(b, confidence: 0.2)]
        )
        #expect(ids == [b])
    }

    @Test func updatingLeavesUnrelatedIDsUntouched() {
        let present = UUID()
        let absent = UUID()
        let ids = SubtitleConfidenceHighlightPolicy.updating(
            [absent],
            withRows: [row(present, confidence: 0.3)]
        )
        // `absent` is not in this snapshot, so it survives.
        #expect(ids == [absent, present])
    }
}
