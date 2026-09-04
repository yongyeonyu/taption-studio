import Foundation
import Testing
@testable import TaptionSubtitleLearningKit

struct SubtitleLearningJobStateTests {
    @Test func reducerKeepsProgressBoundedAndRequiresOrderedPhases() {
        let jobID = UUID()
        let datasetID = UUID()
        var state = SubtitleLearningJobState.initial
        state = SubtitleLearningJobReducer.reduce(
            state,
            .start(
                jobID: jobID,
                datasetID: datasetID,
                modelIdentifier: "qwen3_1.7b_4bit",
                totalCount: 10
            )
        )
        #expect(state.phase == .preparing)
        #expect(state.progress == 0)

        state = SubtitleLearningJobReducer.reduce(state, .phase(.validating))
        #expect(state.phase == .preparing)

        state = SubtitleLearningJobReducer.reduce(state, .phase(.training))
        state = SubtitleLearningJobReducer.reduce(state, .progress(processedCount: 99))
        #expect(state.processedCount == 10)
        #expect(state.progress == 1)

        state = SubtitleLearningJobReducer.reduce(state, .phase(.validating))
        state = SubtitleLearningJobReducer.reduce(state, .complete)
        #expect(state.phase == .completed)
        #expect(state.processedCount == 10)
        #expect(!state.phase.isActive)
    }

    @Test func cancellationAndResetAreTerminalAndPure() {
        let job = SubtitleLearningJobReducer.reduce(
            .initial,
            .start(
                jobID: UUID(),
                datasetID: UUID(),
                modelIdentifier: "qwen3_4b_4bit",
                totalCount: 4
            )
        )
        let cancelled = SubtitleLearningJobReducer.reduce(job, .cancel)
        #expect(cancelled.phase == .cancelled)
        #expect(SubtitleLearningJobReducer.reduce(cancelled, .progress(processedCount: 2)) == cancelled)

        let reset = SubtitleLearningJobReducer.reduce(cancelled, .reset)
        #expect(reset == .initial)
    }

    @Test func featureReducerNormalizesLanguageAndGatesTraining() {
        var state = SubtitleLearningFeatureReducer.reduce(
            .initial,
            .setEnabled(true)
        )
        state = SubtitleLearningFeatureReducer.reduce(state, .selectLanguage(" KOR "))
        state = SubtitleLearningFeatureReducer.reduce(
            state,
            .setDatasetExampleCount(SubtitleLearningFeatureState.minimumTrainingExamples)
        )
        #expect(state.language == "kor")
        #expect(state.canStartTraining)

        let reset = SubtitleLearningFeatureReducer.reduce(state, .reset)
        #expect(reset.isEnabled)
        #expect(reset.language == "kor")
        #expect(reset.datasetExampleCount == 0)
        #expect(reset.activeArtifactID == nil)
    }
}
