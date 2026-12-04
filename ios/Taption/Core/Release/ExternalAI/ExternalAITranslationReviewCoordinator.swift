import Combine
import Foundation

/// Run state machine for translation review (`FEAT-028` Phase 3). Same shape
/// as `ExternalAIPolishCoordinator`: it never edits a track; accepted changes
/// go to `apply` once. It stops when the reviewed track changes or goes stale.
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

    @Published private(set) var state: State = .idle
    private let dependencies: Dependencies
    private var pending: ExternalAITranslationReviewSnapshot?
    private var running: ExternalAITranslationReviewSnapshot?
    private var runTask: Task<Void, Never>?

    init(dependencies: Dependencies) {
        self.dependencies = dependencies
    }

    /// Shows what would be sent. Nothing leaves the device here.
    func prepare() {
        guard runTask == nil else { return }
        guard dependencies.isConsentGranted() else {
            state = .consentRequired
            return
        }
        guard let snapshot = dependencies.snapshot(), !snapshot.cues.isEmpty else {
            state = .idle
            return
        }
        pending = snapshot
        state = .confirming(cues: snapshot.cues.count, characters: snapshot.characterCount)
    }

    func confirmSend() {
        guard case .confirming = state, let snapshot = pending else { return }
        pending = nil
        guard dependencies.isConsentGranted() else {
            state = .consentRequired
            return
        }
        guard dependencies.isCurrent(snapshot) else {
            state = .stale
            return
        }
        let chunks = ExternalAITranslationReviewChunkPlanner.chunks(for: snapshot)
        running = snapshot
        state = .running(completed: 0, total: chunks.count)
        runTask = Task { [weak self] in
            await self?.run(chunks, snapshot: snapshot)
        }
    }

    func cancel() {
        pending = nil
        if let runTask {
            runTask.cancel()
        } else {
            state = .idle
        }
    }

    func waitForRun() async {
        await runTask?.value
    }

    func accept(_ ids: Set<UUID>) {
        guard case .proposalReady(let proposal) = state, let snapshot = running else { return }
        guard dependencies.isCurrent(snapshot) else {
            state = .stale
            return
        }
        let accepted = proposal.changes.filter { ids.contains($0.id) }
        guard !accepted.isEmpty else {
            state = .idle
            return
        }
        let applied = dependencies.apply(accepted)
        running = nil
        state = applied > 0 ? .applied(count: applied) : .stale
    }

    private func run(
        _ chunks: [ExternalAITranslationReviewChunk],
        snapshot: ExternalAITranslationReviewSnapshot
    ) async {
        var proposal = Proposal(
            sourceRevision: snapshot.sourceRevision, changes: [], completedChunks: 0,
            totalChunks: chunks.count, stoppedBy: nil
        )
        for chunk in chunks {
            if Task.isCancelled { proposal.stoppedBy = .cancelled; break }
            // Consent withdrawn or track changed mid-run: send nothing further.
            guard dependencies.isConsentGranted() else { proposal.stoppedBy = .cancelled; break }
            guard dependencies.isCurrent(snapshot) else {
                finish(.stale)
                return
            }
            switch await dependencies.reviewer.reviewTranslation(chunk) {
            case .success(let lines):
                guard let changes = ExternalAITranslationReviewValidator.changes(
                    from: lines, for: chunk
                ) else {
                    proposal.stoppedBy = .unexpectedResponse
                    break
                }
                proposal.changes += changes
                proposal.completedChunks += 1
                state = .running(completed: proposal.completedChunks, total: chunks.count)
            case .failure(let failure):
                proposal.stoppedBy = failure
            }
            if proposal.stoppedBy != nil { break }
        }
        guard dependencies.isCurrent(snapshot) else {
            finish(.stale)
            return
        }
        if proposal.completedChunks > 0 {
            finish(.proposalReady(proposal))
        } else if proposal.stoppedBy == .cancelled {
            finish(.cancelled)
        } else {
            finish(.failed(proposal.stoppedBy ?? .unexpectedResponse))
        }
    }

    private func finish(_ final: State) {
        runTask = nil
        if case .proposalReady = final {} else { running = nil }
        state = final
    }
}
