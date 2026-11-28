import Combine
import Foundation
import TaptionSubtitleLearningKit

nonisolated struct SubtitleLearningProposalRuntimeResult: Equatable, Sendable {
    let proposals: [SubtitleLearningProposal]
    let activeArtifactCount: Int
}

protocol SubtitleLearningProposalRuntimeProtocol: Sendable {
    func makeProposals(
        captions: [SubtitleSegment],
        sourceRevision: Int,
        sourceFPS: Double,
        languageTag: String?,
        generation: UInt64,
        onProgress: (@Sendable (Double) -> Void)?
    ) async throws -> SubtitleLearningProposalRuntimeResult
}

nonisolated enum SubtitleLearningProposalPhase: Equatable, Sendable {
    case idle
    case running
    case ready
    case noArtifacts
    case noChanges
    case applied
    case cancelled
    case failed
}

@MainActor
final class SubtitleLearningProposalCoordinator: ObservableObject {
    @Published private(set) var phase: SubtitleLearningProposalPhase = .idle
    @Published private(set) var progress: Double = 0
    @Published private(set) var batch: SubtitleLearningReviewedProposalBatch?

    private let runtime: any SubtitleLearningProposalRuntimeProtocol
    private var task: Task<Void, Never>?
    private var generation: UInt64 = 0

    init(
        runtime: any SubtitleLearningProposalRuntimeProtocol =
            SubtitleLearningArtifactProposalRuntime(
                rootURL: ContentViewModel.wordCorrectionNoteDirectory()
            )
    ) {
        self.runtime = runtime
    }

    var isRunning: Bool { phase == .running }
    var proposedChangeCount: Int { batch?.proposedChangeCount ?? 0 }

    func start(
        captions: [SubtitleSegment],
        sourceRevision: Int,
        sourceFPS: Double,
        languageTag: String?
    ) {
        cancelTask(publishCancelled: false)
        generation = nextGeneration(after: generation)
        let requestedGeneration = generation
        let normalizedFPS = FrameClockSync.normalizeFPS(sourceFPS)
        phase = .running
        progress = 0
        batch = nil

        task = Task { [weak self, runtime] in
            do {
                let result = try await runtime.makeProposals(
                    captions: captions,
                    sourceRevision: sourceRevision,
                    sourceFPS: normalizedFPS,
                    languageTag: languageTag,
                    generation: requestedGeneration,
                    onProgress: { value in
                        Task { @MainActor [weak self] in
                            guard let self,
                                  self.generation == requestedGeneration,
                                  self.phase == .running else { return }
                            self.progress = min(1, max(0, value))
                        }
                    }
                )
                try Task.checkCancellation()
                guard let self,
                      self.generation == requestedGeneration,
                      self.phase == .running else { return }
                self.task = nil
                self.progress = 1
                if result.activeArtifactCount == 0 {
                    self.phase = .noArtifacts
                } else if result.proposals.isEmpty {
                    self.phase = .noChanges
                } else {
                    self.batch = SubtitleLearningReviewedProposalBatch(
                        generation: requestedGeneration,
                        sourceRevision: sourceRevision,
                        sourceFPS: normalizedFPS,
                        proposals: result.proposals
                    )
                    self.phase = .ready
                }
            } catch is CancellationError {
                guard let self, self.generation == requestedGeneration else { return }
                self.task = nil
                self.progress = 0
                self.batch = nil
                self.phase = .cancelled
            } catch {
                guard let self, self.generation == requestedGeneration else { return }
                self.task = nil
                self.progress = 0
                self.batch = nil
                self.phase = .failed
            }
        }
    }

    func cancel() {
        cancelTask(publishCancelled: phase == .running)
    }

    func clear() {
        cancelTask(publishCancelled: false)
        progress = 0
        batch = nil
        phase = .idle
    }

    func invalidateIfStale(sourceRevision: Int) {
        guard phase == .running
                || batch.map({ $0.sourceRevision != sourceRevision }) == true else {
            return
        }
        cancelTask(publishCancelled: false)
        progress = 0
        batch = nil
        phase = .idle
    }

    @discardableResult
    func apply(
        using action: (SubtitleLearningReviewedProposalBatch) -> Bool
    ) -> Bool {
        guard phase == .ready, let batch else { return false }
        guard action(batch) else {
            phase = .failed
            return false
        }
        self.batch = nil
        progress = 1
        phase = .applied
        return true
    }

    private func cancelTask(publishCancelled: Bool) {
        task?.cancel()
        task = nil
        generation = nextGeneration(after: generation)
        batch = nil
        if publishCancelled {
            progress = 0
            phase = .cancelled
        }
    }

    private func nextGeneration(after value: UInt64) -> UInt64 {
        value == UInt64.max ? 1 : value + 1
    }
}

extension SubtitleLearningProposalCoordinator {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \SubtitleLearningProposalCoordinator.phase,
            \SubtitleLearningProposalCoordinator._phase,
            \SubtitleLearningProposalCoordinator.progress,
            \SubtitleLearningProposalCoordinator._progress,
            \SubtitleLearningProposalCoordinator.batch,
            \SubtitleLearningProposalCoordinator._batch
        ]
    }
}
