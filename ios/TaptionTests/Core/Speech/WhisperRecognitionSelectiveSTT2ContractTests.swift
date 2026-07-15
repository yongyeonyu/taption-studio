import Foundation
import Testing
@testable import Taption

/// R3 two-pass contract guards. The selective-STT2 planner + assembly already
/// implement "re-pass only the low-confidence (low-avgLogprob) segments and keep
/// STT1 unless the large model is demonstrably better". These lock the parts of
/// that contract not covered elsewhere: high-confidence rows are left alone,
/// user edits are never overwritten, and a marginally-better candidate does not
/// replace STT1.
struct WhisperRecognitionSelectiveSTT2ContractTests {
    private func row(
        id: UUID = UUID(),
        start: TimeInterval,
        end: TimeInterval,
        text: String,
        confidence: Double?,
        state: WhisperRecognitionDraftState = .stableDraft
    ) -> WhisperRecognitionDraftRow {
        WhisperRecognitionDraftRow(
            id: id,
            start: start,
            end: end,
            text: text,
            confidence: confidence,
            state: state,
            sourceWindowID: UUID()
        )
    }

    @Test func highConfidenceRowsAreNotRecheckedForLowConfidence() {
        // A confident row that fully covers the only speech range gives the
        // planner nothing to re-pass.
        let plan = WhisperRecognitionSelectiveSTT2Planner.plan(
            stt1Rows: [row(start: 0, end: 2, text: "clear", confidence: 0.95)],
            vadRanges: [RecognitionTimeRange(start: 0, end: 2)],
            mediaDuration: 2
        )
        #expect(!plan.ranges.contains { $0.reasons.contains(.lowConfidence) })
    }

    @Test func userEditedRowsAreNeverReplaced() {
        let editedID = UUID()
        let edited = row(
            id: editedID,
            start: 1,
            end: 3,
            text: "mine",
            confidence: 0.30,
            state: .userEdited
        )
        let better = row(start: 1, end: 3, text: "override", confidence: 0.95)
        let plan = WhisperRecognitionSTT2RecheckPlan(
            ranges: [
                WhisperRecognitionSTT2RecheckRange(
                    start: 0.5,
                    end: 3.5,
                    reasons: [.lowConfidence],
                    sourceRowIDs: [editedID],
                    primaryConfidence: 0.30
                )
            ],
            rawRangeCount: 1,
            totalAudioDuration: 3
        )
        let assembly = WhisperRecognitionSelectiveSTT2AssemblyPolicy.assemble(
            stt1Rows: [edited],
            stt2Rows: [better],
            recheckPlan: plan,
            mode: .selective
        )
        #expect(assembly.replacedRowCount == 0)
        #expect(assembly.finalRows.first { $0.id == editedID }?.text == "mine")
    }

    @Test func marginallyBetterCandidateDoesNotReplaceSTT1() {
        // Improvement 0.01 is below minimumReplacementImprovement (0.02).
        let primaryID = UUID()
        let primary = row(id: primaryID, start: 1, end: 3, text: "primary", confidence: 0.60)
        let barely = row(start: 1, end: 3, text: "barely", confidence: 0.61)
        let plan = WhisperRecognitionSTT2RecheckPlan(
            ranges: [
                WhisperRecognitionSTT2RecheckRange(
                    start: 0.5,
                    end: 3.5,
                    reasons: [.lowConfidence],
                    sourceRowIDs: [primaryID],
                    primaryConfidence: 0.60
                )
            ],
            rawRangeCount: 1,
            totalAudioDuration: 3
        )
        let assembly = WhisperRecognitionSelectiveSTT2AssemblyPolicy.assemble(
            stt1Rows: [primary],
            stt2Rows: [barely],
            recheckPlan: plan,
            mode: .selective
        )
        #expect(assembly.replacedRowCount == 0)
        #expect(assembly.finalRows.first { $0.id == primaryID }?.text == "primary")
    }
}
