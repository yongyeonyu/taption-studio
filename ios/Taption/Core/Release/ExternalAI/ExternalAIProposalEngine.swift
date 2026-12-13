import Combine
import Foundation

/// One external-AI task as pure values (`FEAT-028` Phase 3, ADR `BYOA1213P3`).
/// A task says what it sends and how an answer becomes changes; it never
/// sends anything and never edits the document. The run rules live once in
/// `ExternalAIProposalCoordinator`.
nonisolated protocol ExternalAIProposalTask {
    associatedtype Snapshot: Sendable
    associatedtype Chunk: Sendable
    associatedtype Answer: Sendable
    associatedtype Change: Equatable & Identifiable & Sendable where Change.ID == UUID

    /// The document revision the snapshot was taken at.
    static func revision(of snapshot: Snapshot) -> Int
    /// What the per-send confirmation shows: items and characters that leave
    /// the device.
    static func sendSummary(of snapshot: Snapshot) -> ExternalAISendSummary
    /// Every item that is sent appears in exactly one chunk, in order.
    static func chunks(for snapshot: Snapshot) -> [Chunk]
    /// Nil when the answer does not fit the chunk at all; a single unusable
    /// entry only drops that entry.
    static func changes(from answer: Answer, for chunk: Chunk) -> [Change]?
}

nonisolated struct ExternalAISendSummary: Equatable, Sendable {
    let items: Int
    let characters: Int
}

/// The one run state machine for every external-AI task. It carries the rules
/// that must never drift between tasks:
/// - nothing is sent before consent and the per-send confirmation;
/// - consent withdrawn or the document edited mid-run sends nothing further;
/// - a stale proposal is refused, never applied;
/// - accepted changes go to `apply` once, which the session turns into one
///   Undo step.
@MainActor
final class ExternalAIProposalCoordinator<Work: ExternalAIProposalTask>: ObservableObject {
    typealias Request = @Sendable (Work.Chunk) async -> Result<Work.Answer, ExternalAITransportFailure>

    struct Dependencies {
        var snapshot: @MainActor () -> Work.Snapshot?
        var currentRevision: @MainActor () -> Int?
        var isConsentGranted: @MainActor () -> Bool
        var request: Request
        /// Returns how many changes were really applied.
        var apply: @MainActor ([Work.Change]) -> Int
        /// Replaces the revision comparison when "still current" means more
        /// than the document revision (translation review: same track, same
        /// translations).
        var isCurrent: (@MainActor (Work.Snapshot) -> Bool)? = nil
    }

    struct Proposal: Equatable {
        let sourceRevision: Int
        var changes: [Work.Change]
        var completedChunks: Int
        var totalChunks: Int
        /// Why the run stopped early; nil when every chunk finished.
        var stoppedBy: ExternalAITransportFailure?
    }

    enum State: Equatable {
        case idle
        case consentRequired
        case confirming(ExternalAISendSummary)
        case running(completed: Int, total: Int)
        case proposalReady(Proposal)
        case applied(count: Int)
        case failed(ExternalAITransportFailure)
        case stale
        case cancelled
    }

    @Published private(set) var state: State = .idle
    private let dependencies: Dependencies
    private var pending: Work.Snapshot?
    /// The snapshot of the run whose proposal is shown, for the accept check.
    private var running: Work.Snapshot?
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
        guard let snapshot = dependencies.snapshot(), !Work.chunks(for: snapshot).isEmpty else {
            state = .idle
            return
        }
        pending = snapshot
        state = .confirming(Work.sendSummary(of: snapshot))
    }

    func confirmSend() {
        guard case .confirming = state, let snapshot = pending else { return }
        pending = nil
        guard dependencies.isConsentGranted() else {
            state = .consentRequired
            return
        }
        guard isCurrent(snapshot) else {
            state = .stale
            return
        }
        let chunks = Work.chunks(for: snapshot)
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
        guard isCurrent(snapshot) else {
            running = nil
            state = .stale
            return
        }
        let accepted = proposal.changes.filter { ids.contains($0.id) }
        running = nil
        guard !accepted.isEmpty else {
            state = .idle
            return
        }
        let applied = dependencies.apply(accepted)
        state = applied > 0 ? .applied(count: applied) : .stale
    }

    private func isCurrent(_ snapshot: Work.Snapshot) -> Bool {
        if let isCurrent = dependencies.isCurrent { return isCurrent(snapshot) }
        return dependencies.currentRevision() == Work.revision(of: snapshot)
    }

    private func run(_ chunks: [Work.Chunk], snapshot: Work.Snapshot) async {
        var proposal = Proposal(
            sourceRevision: Work.revision(of: snapshot), changes: [], completedChunks: 0,
            totalChunks: chunks.count, stoppedBy: nil
        )
        for chunk in chunks {
            if Task.isCancelled { proposal.stoppedBy = .cancelled; break }
            guard dependencies.isConsentGranted() else { proposal.stoppedBy = .cancelled; break }
            guard isCurrent(snapshot) else {
                finish(.stale)
                return
            }
            switch await dependencies.request(chunk) {
            case .success(let answer):
                guard let changes = Work.changes(from: answer, for: chunk) else {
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
        guard isCurrent(snapshot) else {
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

/// Splits `count` items into ranges of at most `maximumItems` items and
/// `maximumCharacters` characters (an item longer than the cap gets its own
/// range). Shared by every chunked task.
nonisolated enum ExternalAIChunkRanges {
    static func ranges(
        count: Int,
        maximumItems: Int,
        maximumCharacters: Int,
        characters: (Int) -> Int
    ) -> [Range<Int>] {
        var ranges: [Range<Int>] = []
        var start = 0
        var total = 0
        for index in 0..<count {
            let size = characters(index)
            if index > start, index - start >= maximumItems || total + size > maximumCharacters {
                ranges.append(start..<index)
                start = index
                total = 0
            }
            total += size
        }
        if start < count { ranges.append(start..<count) }
        return ranges
    }
}
