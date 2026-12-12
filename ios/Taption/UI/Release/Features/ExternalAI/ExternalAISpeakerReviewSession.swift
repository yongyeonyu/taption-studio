import Foundation

/// Connects speaker review (`FEAT-028` Phase 3, ADR `BYOA1213P3`) to the open
/// document. The view refreshes the document values; accepted changes go to
/// the subtitle owner through the bulk speaker edit, which is one Undo step.
@MainActor
final class ExternalAISpeakerReviewSession {
    struct Document {
        var captions: [SubtitleSegment] = []
        var revision = 0
        var language: String?
        var projectID: UUID?
        var speakerEdit = SubtitleBulkSpeakerEditBridge.unavailable
    }

    typealias Coordinator = ExternalAIProposalCoordinator<ExternalAISpeakerReviewTask>

    var document = Document()
    let consent: any ExternalAIConsentStoring
    private let reviewer: any ExternalAISpeakerReviewing

    private(set) lazy var coordinator = Coordinator(dependencies: .init(
        snapshot: { [weak self] in self?.snapshot },
        currentRevision: { [weak self] in self?.document.revision },
        isConsentGranted: { [weak self] in
            guard let self, let projectID = document.projectID else { return false }
            return consent.isConsentGranted(projectID: projectID)
        },
        request: { [reviewer] chunk in await reviewer.reviewSpeakers(chunk) },
        apply: { [weak self] changes in self?.apply(changes) ?? 0 }
    ))

    init(
        consent: any ExternalAIConsentStoring = ExternalAIUserDefaultsConsentStore(),
        reviewer: any ExternalAISpeakerReviewing = ExternalAIClaudeTransport(
            credentials: ExternalAIKeychainCredentialStore(),
            http: ExternalAIEphemeralHTTPClient(timeout: ExternalAIPolishSession.requestTimeout)
        )
    ) {
        self.consent = consent
        self.reviewer = reviewer
    }

    /// Nil with fewer than two speakers. Gap, blank and mixed-speaker rows are
    /// not sent: a row-level label cannot fix a row whose lines differ.
    var snapshot: ExternalAISpeakerReviewSnapshot? {
        ExternalAISpeakerReviewSnapshot(
            sourceRevision: document.revision,
            language: document.language,
            cues: document.captions
                .filter { !$0.isGap && !$0.isBlankSubtitle && $0.hasSingleSpeakerForAllLines }
                .map {
                    ExternalAISpeakerReviewCue(
                        id: $0.id, text: $0.text,
                        speaker: SpeakerPresentation.normalizedStoredSpeaker($0.speaker)
                    )
                }
        )
    }

    private func apply(_ changes: [ExternalAISpeakerReviewChange]) -> Int {
        document.speakerEdit.apply(
            changes.map {
                SubtitleBulkSpeakerEdit(id: $0.id, beforeSpeaker: $0.beforeSpeaker, afterSpeaker: $0.afterSpeaker)
            }
        ).appliedCount
    }
}
