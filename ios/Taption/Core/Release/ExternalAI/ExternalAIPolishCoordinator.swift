import Combine
import Foundation

/// Run state machine for subtitle polish (`FEAT-028` Phase 2). It never edits
/// the document: an accepted proposal goes to `apply` once, as one undo step.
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

    @Published private(set) var state: State = .idle
    private let dependencies: Dependencies
    private var pending: ExternalAIPolishSnapshot?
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
        guard let snapshot = dependencies.snapshot(),
              !ExternalAIChunkPlanner.chunks(for: snapshot).isEmpty else {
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
        guard dependencies.currentRevision() == snapshot.sourceRevision else {
            state = .stale
            return
        }
        let chunks = ExternalAIChunkPlanner.chunks(for: snapshot)
        state = .running(completed: 0, total: chunks.count)
        runTask = Task { [weak self] in
            await self?.run(chunks, sourceRevision: snapshot.sourceRevision)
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
        guard case .proposalReady(let proposal) = state else { return }
        guard dependencies.currentRevision() == proposal.sourceRevision else {
            state = .stale
            return
        }
        let accepted = proposal.changes.filter { ids.contains($0.id) }
        guard !accepted.isEmpty else {
            state = .idle
            return
        }
        let applied = dependencies.apply(accepted)
        state = applied > 0 ? .applied(count: applied) : .stale
    }

    private func run(_ chunks: [ExternalAIPolishChunk], sourceRevision: Int) async {
        var proposal = Proposal(
            sourceRevision: sourceRevision, changes: [], completedChunks: 0,
            totalChunks: chunks.count, stoppedBy: nil
        )
        for chunk in chunks {
            if Task.isCancelled { proposal.stoppedBy = .cancelled; break }
            // Consent withdrawn or text edited mid-run: send nothing further.
            guard dependencies.isConsentGranted() else { proposal.stoppedBy = .cancelled; break }
            guard dependencies.currentRevision() == sourceRevision else {
                finish(.stale)
                return
            }
            switch await dependencies.polisher.polish(chunk) {
            case .success(let lines):
                guard let changes = ExternalAIPolishValidator.changes(from: lines, for: chunk) else {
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
        guard dependencies.currentRevision() == sourceRevision else {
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
        state = final
    }
}
