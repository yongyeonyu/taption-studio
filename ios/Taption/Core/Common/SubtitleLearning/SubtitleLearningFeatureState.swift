import Foundation

/// The three learning artifacts have different owners. Only the deterministic
/// style fit is currently executable from the app; boundary/timing and a real
/// LLM adapter remain Mac-trainer/import capabilities until their runtimes are
/// admitted.
nonisolated enum SubtitleLearningTrainingCapability: String, CaseIterable, Codable, Sendable {
    case stylePolicy
    case boundaryTiming
    case llmAdapter

    var isAvailableOnIPad: Bool {
        self == .stylePolicy
    }
}

/// UI-free state for the subtitle-learning feature. It is intentionally a
/// value type so a UI or coordinator can observe and reduce it independently.
nonisolated struct SubtitleLearningFeatureState: Codable, Equatable, Sendable {
    static let initial = SubtitleLearningFeatureState()
    static let minimumTrainingExamples = 20

    let isEnabled: Bool
    let language: String?
    let datasetExampleCount: Int
    let activeArtifactID: UUID?
    let job: SubtitleLearningJobState

    init(
        isEnabled: Bool = false,
        language: String? = nil,
        datasetExampleCount: Int = 0,
        activeArtifactID: UUID? = nil,
        job: SubtitleLearningJobState = .initial
    ) {
        self.isEnabled = isEnabled
        self.language = language
        self.datasetExampleCount = max(0, datasetExampleCount)
        self.activeArtifactID = activeArtifactID
        self.job = job
    }

    var canStartTraining: Bool {
        isEnabled
            && language != nil
            && datasetExampleCount >= Self.minimumTrainingExamples
            && !job.phase.isActive
    }
}

nonisolated enum SubtitleLearningFeatureEvent: Equatable, Sendable {
    case setEnabled(Bool)
    case selectLanguage(String?)
    case setDatasetExampleCount(Int)
    case job(SubtitleLearningJobEvent)
    case activateArtifact(UUID)
    case clearActiveArtifact
    case reset
}

/// Pure reducer for feature state. It never starts work or mutates a file.
nonisolated enum SubtitleLearningFeatureReducer {
    static func reduce(
        _ state: SubtitleLearningFeatureState,
        _ event: SubtitleLearningFeatureEvent
    ) -> SubtitleLearningFeatureState {
        switch event {
        case let .setEnabled(isEnabled):
            return SubtitleLearningFeatureState(
                isEnabled: isEnabled,
                language: state.language,
                datasetExampleCount: state.datasetExampleCount,
                activeArtifactID: state.activeArtifactID,
                job: state.job
            )

        case let .selectLanguage(language):
            let normalized = language.flatMap(CustomSubtitlePolicyLanguageKey.normalized)
            return SubtitleLearningFeatureState(
                isEnabled: state.isEnabled,
                language: normalized,
                datasetExampleCount: state.datasetExampleCount,
                activeArtifactID: state.activeArtifactID,
                job: state.job
            )

        case let .setDatasetExampleCount(count):
            return SubtitleLearningFeatureState(
                isEnabled: state.isEnabled,
                language: state.language,
                datasetExampleCount: count,
                activeArtifactID: state.activeArtifactID,
                job: state.job
            )

        case let .job(jobEvent):
            return SubtitleLearningFeatureState(
                isEnabled: state.isEnabled,
                language: state.language,
                datasetExampleCount: state.datasetExampleCount,
                activeArtifactID: state.activeArtifactID,
                job: SubtitleLearningJobReducer.reduce(state.job, jobEvent)
            )

        case let .activateArtifact(artifactID):
            return SubtitleLearningFeatureState(
                isEnabled: state.isEnabled,
                language: state.language,
                datasetExampleCount: state.datasetExampleCount,
                activeArtifactID: artifactID,
                job: state.job
            )

        case .clearActiveArtifact:
            return SubtitleLearningFeatureState(
                isEnabled: state.isEnabled,
                language: state.language,
                datasetExampleCount: state.datasetExampleCount,
                activeArtifactID: nil,
                job: state.job
            )

        case .reset:
            return SubtitleLearningFeatureState(
                isEnabled: state.isEnabled,
                language: state.language
            )
        }
    }
}
