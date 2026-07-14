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
        #expect(SubtitleLearningPolicyLibrary.learningBatchReady)
        #expect(SubtitleLearningPolicyLibrary.isReleaseEligible)
    }

    @Test func candidateMetadataStaysSeparatedFromActiveRuntime() {
        #expect(SubtitleLearningPolicyLibrary.libraryVersion == "1.0.0")
        #expect(SubtitleLearningPolicyLibrary.sourceSHA256 ==
            "c32ba64257a9dc46c8b46e49c7a4843084872f533aa970eb809dd4e62eb68897")
        #expect(SubtitleLearningPolicyCandidate.candidateVersion == "1.1.0")
        #expect(SubtitleLearningPolicyCandidate.isMetadataValid)
        #expect(SubtitleLearningPolicyCandidate.completedMediaCount == 8)
        #expect(SubtitleLearningPolicyCandidate.totalTargetMediaCount == 52)
        #expect(SubtitleLearningPolicyCandidate.pendingMediaCount == 44)
        #expect(SubtitleLearningPolicyCandidate.progressFraction > 0.153)
        #expect(SubtitleLearningPolicyCandidate.progressFraction < 0.155)
        #expect(SubtitleLearningPolicyCandidate.learningBatchReady == false)
        #expect(SubtitleLearningPolicyCandidate.releaseEligible == false)
        #expect(SubtitleLearningPolicyCandidate.runtimeAutoReplace == false)
        #expect(SubtitleLearningPolicyCandidate.mayReplaceActiveRuntime == false)
        #expect(SubtitleLearningPolicyCandidate.timingPriorityOrder.first == "cut_exact")
        #expect(SubtitleLearningPolicyCandidate.immutableCutAlignedEdges)
        #expect(SubtitleLearningPolicyCandidate.gapBridgeMustNotCrossCut)
    }
}
