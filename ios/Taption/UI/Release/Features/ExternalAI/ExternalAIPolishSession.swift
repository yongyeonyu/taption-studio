import Foundation

/// Connects the polish coordinator to the open document (`FEAT-028` Phase 2).
/// The view refreshes the document values; the subtitle owner applies accepted
/// changes through the bulk text edit, which is one Undo step.
@MainActor
final class ExternalAIPolishSession {
    /// A chunk answer takes longer than the 20 s connection check allows.
    nonisolated static let requestTimeout: TimeInterval = 180

    struct Document {
        var captions: [SubtitleSegment] = []
        var revision = 0
        var language: String?
        var projectID: UUID?
        var bulkEdit = SubtitleBulkTextEditBridge.unavailable
    }

    var document = Document()
    let consent: any ExternalAIConsentStoring
    private let polisher: any ExternalAITextPolishing

    private(set) lazy var coordinator = ExternalAIPolishCoordinator(dependencies: .init(
        snapshot: { [weak self] in self?.snapshot },
        currentRevision: { [weak self] in self?.document.revision },
        isConsentGranted: { [weak self] in
            guard let self, let projectID = document.projectID else { return false }
            return consent.isConsentGranted(projectID: projectID)
        },
        polisher: polisher,
        apply: { [weak self] changes in self?.apply(changes) ?? 0 }
    ))

    init(
        consent: any ExternalAIConsentStoring = ExternalAIUserDefaultsConsentStore(),
        polisher: any ExternalAITextPolishing = ExternalAIClaudeTransport(
            credentials: ExternalAIKeychainCredentialStore(),
            http: ExternalAIEphemeralHTTPClient(timeout: ExternalAIPolishSession.requestTimeout)
        )
    ) {
        self.consent = consent
        self.polisher = polisher
    }

    var snapshot: ExternalAIPolishSnapshot {
        ExternalAIPolishSnapshot(
            sourceRevision: document.revision,
            language: document.language,
            cues: document.captions.filter { !$0.isGap && !$0.isBlankSubtitle }.map {
                ExternalAIPolishCue(
                    id: $0.id, text: $0.text,
                    keepsLineCount: ($0.speakerLineAssignments?.count ?? 0) > 1
                )
            }
        )
    }

    private func apply(_ changes: [ExternalAIPolishChange]) -> Int {
        document.bulkEdit.apply(
            changes.map { SubtitleBulkTextEdit(id: $0.id, beforeText: $0.before, afterText: $0.after) },
            kind: .externalAIPolish
        ).appliedCount
    }
}
