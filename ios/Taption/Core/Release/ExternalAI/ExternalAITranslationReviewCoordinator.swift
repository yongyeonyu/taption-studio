import Combine
import Foundation

/// Translation review run (`FEAT-028` Phase 3). Since ADR `BYOA1213P3`
/// decision 6 the rules live only in `ExternalAIProposalCoordinator`; this type
/// keeps its names and the polish state shape for its view and tests. It never
/// edits a track; accepted changes go to `apply` once. It stops when the
/// reviewed track changes or goes stale.
@MainActor
final class ExternalAITranslationReviewCoordinator: ObservableObject {
    struct Dependencies {
        /// The active translation track, or nil when none can be reviewed.
        var snapshot: @MainActor () -> ExternalAITranslationReviewSnapshot?
        /// Still the same reviewable track with the same translations.
        var isCurrent: @MainActor (ExternalAITranslationReviewSnapshot) -> Bool
        var isConsentGranted: @MainActor () -> Bool
        var reviewer: any ExternalAITranslationReviewing
        /// Returns how many changes were really applied.
        var apply: @MainActor ([ExternalAIPolishChange]) -> Int
    }

    typealias Proposal = ExternalAIPolishCoordinator.Proposal
    typealias State = ExternalAIPolishCoordinator.State

    private let engine: ExternalAIProposalEngineAdapter<ExternalAITranslationReviewTask>

    var state: State { engine.state }

    init(dependencies: Dependencies) {
        let reviewer = dependencies.reviewer
        engine = ExternalAIProposalEngineAdapter(dependencies: .init(
            snapshot: dependencies.snapshot,
            currentRevision: { nil },
            isConsentGranted: dependencies.isConsentGranted,
            request: { await reviewer.reviewTranslation($0) },
            apply: dependencies.apply,
            isCurrent: dependencies.isCurrent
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
