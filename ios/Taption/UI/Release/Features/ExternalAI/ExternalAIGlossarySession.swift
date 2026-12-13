import Foundation

/// Connects glossary proposals (`FEAT-028` Phase 3, ADR `BYOA1213P3`) to the
/// open document and the correction note. The view refreshes the document
/// values; accepted terms go to the correction note editor, which admits them
/// like a user-picked glossary file. Subtitles are not edited.
@MainActor
final class ExternalAIGlossarySession {
    struct Document {
        var captions: [SubtitleSegment] = []
        var revision = 0
        var language: String?
        var projectID: UUID?
        var knownWords: Set<String> = []
        /// Adds reviewed glossary lines to the note; returns how many were added.
        var addGlossary: (@MainActor (Data) -> Int)?
    }

    typealias Coordinator = ExternalAIProposalCoordinator<ExternalAIGlossaryTask>

    var document = Document()
    let consent: any ExternalAIConsentStoring
    private let proposer: any ExternalAIGlossaryProposing

    private(set) lazy var coordinator = Coordinator(dependencies: .init(
        snapshot: { [weak self] in self?.snapshot },
        currentRevision: { [weak self] in self?.document.revision },
        isConsentGranted: { [weak self] in
            guard let self, let projectID = document.projectID else { return false }
            return consent.isConsentGranted(projectID: projectID)
        },
        request: { [proposer] chunk in await proposer.proposeGlossary(chunk) },
        apply: { [weak self] changes in self?.apply(changes) ?? 0 }
    ))

    init(
        consent: any ExternalAIConsentStoring = ExternalAIUserDefaultsConsentStore(),
        proposer: any ExternalAIGlossaryProposing = ExternalAIClaudeTransport(
            credentials: ExternalAIKeychainCredentialStore(),
            http: ExternalAIEphemeralHTTPClient(timeout: ExternalAIPolishSession.requestTimeout)
        )
    ) {
        self.consent = consent
        self.proposer = proposer
    }

    /// Gap and blank rows are not sent; nil when nothing is left.
    var snapshot: ExternalAIGlossarySnapshot? {
        let lines = document.captions
            .filter { !$0.isGap && !$0.isBlankSubtitle }
            .map(\.text)
        guard !lines.isEmpty else { return nil }
        return ExternalAIGlossarySnapshot(
            sourceRevision: document.revision,
            language: document.language,
            lines: lines,
            knownWords: document.knownWords
        )
    }

    /// The proposal without repeats across chunks (same word, same target),
    /// in first-seen order.
    static func uniqueChanges(_ changes: [ExternalAIGlossaryChange]) -> [ExternalAIGlossaryChange] {
        var seen = Set<String>()
        return changes.filter { seen.insert($0.from.lowercased() + "\u{1}" + $0.to).inserted }
    }

    private func apply(_ changes: [ExternalAIGlossaryChange]) -> Int {
        guard let addGlossary = document.addGlossary else { return 0 }
        return addGlossary(ExternalAIGlossaryTask.glossaryData(for: Self.uniqueChanges(changes)))
    }
}
