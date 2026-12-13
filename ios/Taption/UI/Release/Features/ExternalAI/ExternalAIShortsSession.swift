import Foundation

/// Connects Shorts span finding (`FEAT-028` Phase 4) to the open document.
/// Accepted spans become start/end memo markers in one Undo.
@MainActor
final class ExternalAIShortsSession {
    struct Document {
        var captions: [SubtitleSegment] = []
        var revision = 0
        var language: String?
        var projectID: UUID?
        var markers = ProposedChapterMarkerBridge.unavailable
    }

    typealias Coordinator = ExternalAIProposalCoordinator<ExternalAIShortsTask>

    var document = Document()
    let consent: any ExternalAIConsentStoring
    private let proposer: any ExternalAIShortsProposing

    private(set) lazy var coordinator = Coordinator(dependencies: .init(
        snapshot: { [weak self] in self?.snapshot },
        currentRevision: { [weak self] in self?.document.revision },
        isConsentGranted: { [weak self] in
            guard let self, let projectID = document.projectID else { return false }
            return consent.isConsentGranted(projectID: projectID)
        },
        request: { [proposer] chunk in await proposer.proposeShorts(chunk) },
        apply: { [weak self] changes in self?.apply(changes) ?? 0 }
    ))

    init(
        consent: any ExternalAIConsentStoring = ExternalAIUserDefaultsConsentStore(),
        proposer: any ExternalAIShortsProposing = ExternalAIClaudeTransport(
            credentials: ExternalAIKeychainCredentialStore(),
            http: ExternalAIEphemeralHTTPClient(timeout: ExternalAIPolishSession.requestTimeout)
        )
    ) {
        self.consent = consent
        self.proposer = proposer
    }

    var snapshot: ExternalAIShortsSnapshot? {
        let cues = document.captions
            .filter { !$0.isGap && !$0.isBlankSubtitle }
            .sorted { $0.start < $1.start }
            .map { ExternalAIShortsCue(start: $0.start, end: $0.end, text: $0.text) }
        guard !cues.isEmpty else { return nil }
        return ExternalAIShortsSnapshot(sourceRevision: document.revision, language: document.language, cues: cues)
    }

    /// Returns the number of spans that got both markers' worth of change.
    private func apply(_ changes: [ExternalAIShortsChange]) -> Int {
        let ordered = changes.sorted { $0.start < $1.start }
        let memos = ordered.enumerated().flatMap { index, change in
            ExternalAIShortsTask.markers(for: change, number: index + 1)
        }
        let applied = document.markers.applyMemos(memos)
        return applied > 0 ? ordered.count : 0
    }
}
