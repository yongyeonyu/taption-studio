import Foundation

/// Pure lifecycle state for a subtitle-learning job. The coordinator owns
/// execution and cancellation; this value owns no task, model, or persistence.
public nonisolated enum SubtitleLearningJobPhase: String, Codable, Equatable, Sendable {
    case idle
    case preparing
    case training
    case validating
    case completed
    case failed
    case cancelled

    public var isActive: Bool {
        switch self {
        case .preparing, .training, .validating:
            true
        case .idle, .completed, .failed, .cancelled:
            false
        }
    }
}

public nonisolated struct SubtitleLearningJobState: Codable, Equatable, Sendable {
    public static let initial = SubtitleLearningJobState()

    public let jobID: UUID?
    public let datasetID: UUID?
    public let modelIdentifier: String?
    public let phase: SubtitleLearningJobPhase
    public let processedCount: Int
    public let totalCount: Int
    public let failureCode: String?

    public init(
        jobID: UUID? = nil,
        datasetID: UUID? = nil,
        modelIdentifier: String? = nil,
        phase: SubtitleLearningJobPhase = .idle,
        processedCount: Int = 0,
        totalCount: Int = 0,
        failureCode: String? = nil
    ) {
        self.jobID = jobID
        self.datasetID = datasetID
        self.modelIdentifier = modelIdentifier
        self.phase = phase
        self.processedCount = max(0, processedCount)
        self.totalCount = max(0, totalCount)
        self.failureCode = failureCode
    }

    public var progress: Double {
        guard totalCount > 0 else { return 0 }
        return min(1, Double(processedCount) / Double(totalCount))
    }
}

public nonisolated enum SubtitleLearningJobEvent: Equatable, Sendable {
    case start(
        jobID: UUID,
        datasetID: UUID,
        modelIdentifier: String,
        totalCount: Int
    )
    case phase(SubtitleLearningJobPhase)
    case progress(processedCount: Int)
    case complete
    case fail(code: String)
    case cancel
    case reset
}

/// Deterministic reducer used by any coordinator, background worker, or test.
public nonisolated enum SubtitleLearningJobReducer {
    public static func reduce(
        _ state: SubtitleLearningJobState,
        _ event: SubtitleLearningJobEvent
    ) -> SubtitleLearningJobState {
        switch event {
        case let .start(jobID, datasetID, modelIdentifier, totalCount):
            return SubtitleLearningJobState(
                jobID: jobID,
                datasetID: datasetID,
                modelIdentifier: modelIdentifier,
                phase: .preparing,
                totalCount: max(0, totalCount)
            )

        case let .phase(nextPhase):
            guard state.phase.isActive else { return state }
            guard isAllowedTransition(from: state.phase, to: nextPhase) else {
                return state
            }
            return SubtitleLearningJobState(
                jobID: state.jobID,
                datasetID: state.datasetID,
                modelIdentifier: state.modelIdentifier,
                phase: nextPhase,
                processedCount: state.processedCount,
                totalCount: state.totalCount
            )

        case let .progress(processedCount):
            guard state.phase.isActive else { return state }
            return SubtitleLearningJobState(
                jobID: state.jobID,
                datasetID: state.datasetID,
                modelIdentifier: state.modelIdentifier,
                phase: state.phase,
                processedCount: min(max(0, processedCount), state.totalCount),
                totalCount: state.totalCount
            )

        case .complete:
            guard state.phase.isActive else { return state }
            return SubtitleLearningJobState(
                jobID: state.jobID,
                datasetID: state.datasetID,
                modelIdentifier: state.modelIdentifier,
                phase: .completed,
                processedCount: state.totalCount,
                totalCount: state.totalCount
            )

        case let .fail(code):
            guard state.phase.isActive else { return state }
            return SubtitleLearningJobState(
                jobID: state.jobID,
                datasetID: state.datasetID,
                modelIdentifier: state.modelIdentifier,
                phase: .failed,
                processedCount: state.processedCount,
                totalCount: state.totalCount,
                failureCode: code.isEmpty ? "unknown" : code
            )

        case .cancel:
            guard state.phase.isActive else { return state }
            return SubtitleLearningJobState(
                jobID: state.jobID,
                datasetID: state.datasetID,
                modelIdentifier: state.modelIdentifier,
                phase: .cancelled,
                processedCount: state.processedCount,
                totalCount: state.totalCount
            )

        case .reset:
            return .initial
        }
    }

    private static func isAllowedTransition(
        from current: SubtitleLearningJobPhase,
        to next: SubtitleLearningJobPhase
    ) -> Bool {
        switch (current, next) {
        case (.preparing, .training), (.training, .validating):
            true
        default:
            false
        }
    }
}
