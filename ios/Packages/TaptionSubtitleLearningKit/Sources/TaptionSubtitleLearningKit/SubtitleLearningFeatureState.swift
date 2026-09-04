import Foundation

/// The three learning artifacts have different owners. Only the deterministic
/// style fit is currently executable from the app; boundary/timing and a real
/// LLM adapter remain Mac-trainer/import capabilities until their runtimes are
/// admitted.
public nonisolated enum SubtitleLearningTrainingCapability: String, CaseIterable, Codable, Sendable {
    case stylePolicy
    case boundaryTiming
    case llmAdapter

    public var isAvailableOnIPad: Bool {
        self == .stylePolicy
    }
}

/// UI-free state for the subtitle-learning feature. It is intentionally a
/// value type so a UI or coordinator can observe and reduce it independently.
public nonisolated struct SubtitleLearningFeatureState: Codable, Equatable, Sendable {
    public static let initial = SubtitleLearningFeatureState()
    public static let minimumTrainingExamples = 20

    public let isEnabled: Bool
    public let language: String?
    public let datasetExampleCount: Int
    public let activeArtifactID: UUID?
    public let job: SubtitleLearningJobState

    public init(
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

    public var canStartTraining: Bool {
        isEnabled
            && language != nil
            && datasetExampleCount >= Self.minimumTrainingExamples
            && !job.phase.isActive
    }
}

public nonisolated enum SubtitleLearningFeatureEvent: Equatable, Sendable {
    case setEnabled(Bool)
    case selectLanguage(String?)
    case setDatasetExampleCount(Int)
    case job(SubtitleLearningJobEvent)
    case activateArtifact(UUID)
    case clearActiveArtifact
    case reset
}

/// Pure reducer for feature state. It never starts work or mutates a file.
public nonisolated enum SubtitleLearningFeatureReducer {
    public static func reduce(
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
