import Foundation
import UIKit

/// Connects publishing metadata (`FEAT-028` Phase 4) to the open document.
/// Accepted chapters become timeline chapter markers (one Undo); accepted
/// title, description and thumbnail copy go to the clipboard as one text.
@MainActor
final class ExternalAIPublishingSession {
    struct Document {
        var captions: [SubtitleSegment] = []
        var revision = 0
        var language: String?
        var projectID: UUID?
        var duration: TimeInterval = 0
        var chapters = ProposedChapterMarkerBridge.unavailable
        /// Receives the accepted text; the clipboard by default.
        var copyText: @MainActor (String) -> Void = { UIPasteboard.general.string = $0 }
    }

    typealias Coordinator = ExternalAIProposalCoordinator<ExternalAIPublishingTask>

    var document = Document()
    let consent: any ExternalAIConsentStoring
    private let proposer: any ExternalAIPublishingProposing

    private(set) lazy var coordinator = Coordinator(dependencies: .init(
        snapshot: { [weak self] in self?.snapshot },
        currentRevision: { [weak self] in self?.document.revision },
        isConsentGranted: { [weak self] in
            guard let self, let projectID = document.projectID else { return false }
            return consent.isConsentGranted(projectID: projectID)
        },
        request: { [proposer] chunk in await proposer.proposePublishing(chunk) },
        apply: { [weak self] changes in self?.apply(changes) ?? 0 }
    ))

    init(
        consent: any ExternalAIConsentStoring = ExternalAIUserDefaultsConsentStore(),
        proposer: any ExternalAIPublishingProposing = ExternalAIClaudeTransport(
            credentials: ExternalAIKeychainCredentialStore(),
            http: ExternalAIEphemeralHTTPClient(timeout: ExternalAIPolishSession.requestTimeout)
        )
    ) {
        self.consent = consent
        self.proposer = proposer
    }

    var snapshot: ExternalAIPublishingSnapshot? {
        let cues = document.captions
            .filter { !$0.isGap && !$0.isBlankSubtitle }
            .sorted { $0.start < $1.start }
            .map { ExternalAIPublishingCue(start: $0.start, text: $0.text) }
        guard !cues.isEmpty else { return nil }
        return ExternalAIPublishingSnapshot(
            sourceRevision: document.revision,
            language: document.language,
            duration: max(document.duration, document.captions.map(\.end).max() ?? 0),
            cues: cues
        )
    }

    /// The accepted text items as one clipboard text, in a fixed order.
    static func clipboardText(_ changes: [ExternalAIPublishingChange]) -> String {
        let order: [ExternalAIPublishingChange.Kind] = [.title, .thumbnail, .description]
        return order.compactMap { kind in changes.first { $0.kind == kind }?.text }
            .joined(separator: "\n\n")
    }

    private func apply(_ changes: [ExternalAIPublishingChange]) -> Int {
        let chapters = changes.compactMap { change -> ProposedChapterMarker? in
            guard case .chapter(let start) = change.kind else { return nil }
            return ProposedChapterMarker(start: start, title: change.text)
        }
        let texts = changes.filter { if case .chapter = $0.kind { false } else { true } }
        var applied = chapters.isEmpty ? 0 : document.chapters.apply(chapters)
        if !texts.isEmpty {
            document.copyText(Self.clipboardText(texts))
            applied += texts.count
        }
        return applied
    }
}
