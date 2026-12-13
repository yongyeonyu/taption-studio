import Foundation

/// Connects transcript Q&A (`FEAT-028` Phase 4) to the open document. Results
/// are navigation only: a row moves the playhead to its subtitle and the
/// result list stays open; nothing in the document changes.
@MainActor
final class ExternalAITranscriptQuestionSession {
    struct Document {
        var captions: [SubtitleSegment] = []
        var revision = 0
        var language: String?
        var projectID: UUID?
        var question = ""
        var navigation = ProposedChapterMarkerBridge.unavailable
    }

    typealias Coordinator = ExternalAIProposalCoordinator<ExternalAITranscriptQuestionTask>

    var document = Document()
    let consent: any ExternalAIConsentStoring
    private let answerer: any ExternalAITranscriptQuestionAnswering

    private(set) lazy var coordinator = Coordinator(dependencies: .init(
        snapshot: { [weak self] in self?.snapshot },
        currentRevision: { [weak self] in self?.document.revision },
        isConsentGranted: { [weak self] in
            guard let self, let projectID = document.projectID else { return false }
            return consent.isConsentGranted(projectID: projectID)
        },
        request: { [answerer] chunk in await answerer.answerTranscriptQuestion(chunk) },
        // Accepting is jumping to the earliest chosen line.
        apply: { [weak self] matches in
            guard let self, let first = matches.min(by: { $0.start < $1.start }) else { return 0 }
            return jump(to: first) ? 1 : 0
        }
    ))

    init(
        consent: any ExternalAIConsentStoring = ExternalAIUserDefaultsConsentStore(),
        answerer: any ExternalAITranscriptQuestionAnswering = ExternalAIClaudeTransport(
            credentials: ExternalAIKeychainCredentialStore(),
            http: ExternalAIEphemeralHTTPClient(timeout: ExternalAIPolishSession.requestTimeout)
        )
    ) {
        self.consent = consent
        self.answerer = answerer
    }

    var snapshot: ExternalAITranscriptQuestionSnapshot? {
        let rows = document.captions
            .filter { !$0.isGap && !$0.isBlankSubtitle }
            .sorted { $0.start < $1.start }
            .map { ExternalAITranscriptRow(id: $0.id, start: $0.start, text: $0.text) }
        let question = document.question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rows.isEmpty, !question.isEmpty else { return nil }
        return ExternalAITranscriptQuestionSnapshot(
            sourceRevision: document.revision, language: document.language, question: question, rows: rows
        )
    }

    /// Moves the playhead to the match's subtitle; false when that row is gone.
    @discardableResult
    func jump(to match: ExternalAITranscriptMatch) -> Bool {
        document.navigation.jumpToSubtitle(match.rowID)
    }
}
