import Testing
@testable import TaptionSubtitlePolicy

@Suite struct SubtitleLearningPolicyLibraryTests {
    @Test func versionedSnapshotIsValidAndKeepsExactCutFirst() {
        #expect(SubtitleLearningPolicyLibrary.libraryVersion == "1.0.0")
        #expect(SubtitleLearningPolicyLibrary.isValid)
        #expect(SubtitleLearningPolicyLibrary.highestTimingPriority == "cut_exact")
        #expect(SubtitleLearningPolicyLibrary.timingPriorityOrder == [
            "cut_exact",
            "source_stt_start",
            "source_stt_end",
            "line_break_and_split",
            "gap_bridge"
        ])
        #expect(SubtitleLearningPolicyLibrary.forbidsGapBridgeAcrossExactCut)
        #expect(SubtitleLearningPolicyLibrary.helpVersionLabel == "LoRA Policy v1.0.0")
        #expect(!SubtitleLearningPolicyLibrary.learningBatchReady)
        #expect(!SubtitleLearningPolicyLibrary.isReleaseEligible)
    }
}
