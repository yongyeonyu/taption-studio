import Foundation

/// Connects emphasis proposals (`FEAT-028` Phase 4, `EMPHDS1213` stage 3) to
/// the open document. Accepted spans go to the emphasis owner in one Undo.
@MainActor
final class ExternalAIEmphasisSession {
    struct Document {
        var captions: [SubtitleSegment] = []
        var revision = 0
        var language: String?
        var projectID: UUID?
        var markers = ProposedChapterMarkerBridge.unavailable
    }

    typealias Coordinator = ExternalAIProposalCoordinator<ExternalAIEmphasisTask>

    var document = Document()
    let consent: any ExternalAIConsentStoring
    private let proposer: any ExternalAIEmphasisProposing

    private(set) lazy var coordinator = Coordinator(dependencies: .init(
        snapshot: { [weak self] in self?.snapshot },
        currentRevision: { [weak self] in self?.document.revision },
        isConsentGranted: { [weak self] in
            guard let self, let projectID = document.projectID else { return false }
            return consent.isConsentGranted(projectID: projectID)
        },
        request: { [proposer] chunk in await proposer.proposeEmphasis(chunk) },
        apply: { [weak self] changes in self?.apply(changes) ?? 0 }
    ))

    init(
        consent: any ExternalAIConsentStoring = ExternalAIUserDefaultsConsentStore(),
        proposer: any ExternalAIEmphasisProposing = ExternalAIClaudeTransport(
            credentials: ExternalAIKeychainCredentialStore(),
            http: ExternalAIEphemeralHTTPClient(timeout: ExternalAIPolishSession.requestTimeout)
        )
    ) {
        self.consent = consent
        self.proposer = proposer
    }

    /// Gap, blank and text-art rows are not sent: there is nothing to
    /// emphasise in them.
    var snapshot: ExternalAIEmphasisSnapshot? {
        let cues = document.captions
            .filter { !$0.isGap && !$0.isBlankSubtitle && !FeaturePhoneArtPolicy.isArt($0.text) }
            .map { ExternalAIEmphasisCue(id: $0.id, text: $0.text) }
        guard !cues.isEmpty else { return nil }
        return ExternalAIEmphasisSnapshot(sourceRevision: document.revision, language: document.language, cues: cues)
    }

    private func apply(_ changes: [ExternalAIEmphasisChange]) -> Int {
        document.markers.applyEmphasis(changes.flatMap { change in
            change.spans.map { (segmentID: change.id, span: $0) }
        })
    }
}
