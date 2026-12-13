import Combine
import Foundation

/// Subtitle polish run (`FEAT-028` Phase 2). Since ADR `BYOA1213P3` decision 6
/// the rules (consent, per-send confirmation, stale, cancel, accept once) live
/// only in `ExternalAIProposalCoordinator`; this type keeps the Phase 2 names
/// and state shape for its views and tests. It never edits the document: an
/// accepted proposal goes to `apply` once, as one undo step.
@MainActor
final class ExternalAIPolishCoordinator: ObservableObject {
    struct Dependencies {
        var snapshot: @MainActor () -> ExternalAIPolishSnapshot?
        var currentRevision: @MainActor () -> Int?
        var isConsentGranted: @MainActor () -> Bool
        var polisher: any ExternalAITextPolishing
        /// Returns how many changes were really applied.
        var apply: @MainActor ([ExternalAIPolishChange]) -> Int
    }

    struct Proposal: Equatable {
        let sourceRevision: Int
        var changes: [ExternalAIPolishChange]
        var completedChunks: Int
        var totalChunks: Int
        /// Why the run stopped early; nil when every chunk finished.
        var stoppedBy: ExternalAITransportFailure?
    }

    enum State: Equatable {
        case idle
        case consentRequired
        case confirming(cues: Int, characters: Int)
        case running(completed: Int, total: Int)
        case proposalReady(Proposal)
        case applied(count: Int)
        case failed(ExternalAITransportFailure)
        case stale
        case cancelled
    }

    private let engine: ExternalAIProposalEngineAdapter<ExternalAIPolishTask>

    var state: State { engine.state }

    init(dependencies: Dependencies) {
        let polisher = dependencies.polisher
        engine = ExternalAIProposalEngineAdapter(dependencies: .init(
            snapshot: dependencies.snapshot,
            currentRevision: dependencies.currentRevision,
            isConsentGranted: dependencies.isConsentGranted,
            request: { await polisher.polish($0) },
            apply: dependencies.apply
        ))
        engine.forwardChanges(to: objectWillChange)
    }

    /// Shows what would be sent. Nothing leaves the device here.
    func prepare() { engine.coordinator.prepare() }
    func confirmSend() { engine.coordinator.confirmSend() }
    func cancel() { engine.coordinator.cancel() }
    func waitForRun() async { await engine.coordinator.waitForRun() }
    func accept(_ ids: Set<UUID>) { engine.coordinator.accept(ids) }
}

/// Holds an engine run for a Phase 2 coordinator and maps its state to the
/// Phase 2 shape (`confirming(cues:characters:)`, a `Proposal` of
/// `ExternalAIPolishChange`).
@MainActor
final class ExternalAIProposalEngineAdapter<Work: ExternalAIProposalTask>
where Work.Change == ExternalAIPolishChange {
    let coordinator: ExternalAIProposalCoordinator<Work>
    private var forwarding: AnyCancellable?

    init(dependencies: ExternalAIProposalCoordinator<Work>.Dependencies) {
        coordinator = ExternalAIProposalCoordinator(dependencies: dependencies)
    }

    func forwardChanges(to publisher: ObservableObjectPublisher) {
        forwarding = coordinator.objectWillChange.sink { [weak publisher] _ in publisher?.send() }
    }

    var state: ExternalAIPolishCoordinator.State {
        switch coordinator.state {
        case .idle: .idle
        case .consentRequired: .consentRequired
        case .confirming(let summary): .confirming(cues: summary.items, characters: summary.characters)
        case .running(let completed, let total): .running(completed: completed, total: total)
        case .proposalReady(let proposal):
            .proposalReady(.init(
                sourceRevision: proposal.sourceRevision, changes: proposal.changes,
                completedChunks: proposal.completedChunks, totalChunks: proposal.totalChunks,
                stoppedBy: proposal.stoppedBy
            ))
        case .applied(let count): .applied(count: count)
        case .failed(let failure): .failed(failure)
        case .stale: .stale
        case .cancelled: .cancelled
        }
    }
}
