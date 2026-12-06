import Foundation
import SwiftUI

/// Replaces one reviewed translation track in the open document. The subtitle
/// translation owner validates and saves it; `projectURL` keys the per-project
/// external AI consent.
struct SubtitleTranslationReviewBridge {
    let isAvailable: Bool
    let projectURL: URL?
    private let replaceTrack: @MainActor (SubtitleTranslationTrack) -> Bool

    static let unavailable = SubtitleTranslationReviewBridge(
        isAvailable: false, projectURL: nil
    ) { _ in false }

    init(
        isAvailable: Bool = true,
        projectURL: URL?,
        replace: @escaping @MainActor (SubtitleTranslationTrack) -> Bool
    ) {
        self.isAvailable = isAvailable
        self.projectURL = projectURL
        self.replaceTrack = replace
    }

    @MainActor
    func replace(_ track: SubtitleTranslationTrack) -> Bool {
        isAvailable && replaceTrack(track)
    }
}

private struct SubtitleTranslationReviewBridgeKey: EnvironmentKey {
    static let defaultValue = SubtitleTranslationReviewBridge.unavailable
}

extension EnvironmentValues {
    var subtitleTranslationReview: SubtitleTranslationReviewBridge {
        get { self[SubtitleTranslationReviewBridgeKey.self] }
        set { self[SubtitleTranslationReviewBridgeKey.self] = newValue }
    }
}

/// Connects the translation review coordinator to the active translation track
/// (`FEAT-028` Phase 3). Accepted changes rewrite translated text only; the
/// source subtitles, cue IDs and timing stay as they are.
@MainActor
final class ExternalAITranslationReviewSession {
    struct Document {
        var state: SubtitleTranslationProjectState = .initial
        var projectID: UUID?
        var bridge = SubtitleTranslationReviewBridge.unavailable
    }

    var document = Document()
    let consent: any ExternalAIConsentStoring
    private let credentials: any ExternalAICredentialStoring
    private let reviewer: any ExternalAITranslationReviewing
    private var resolvedProjectURL: URL?

    private(set) lazy var coordinator = ExternalAITranslationReviewCoordinator(dependencies: .init(
        snapshot: { [weak self] in self?.snapshot },
        isCurrent: { [weak self] in self?.snapshot == $0 },
        isConsentGranted: { [weak self] in
            guard let self, let projectID = document.projectID else { return false }
            return consent.isConsentGranted(projectID: projectID)
        },
        reviewer: reviewer,
        apply: { [weak self] changes in self?.apply(changes) ?? 0 }
    ))

    init(
        consent: any ExternalAIConsentStoring = ExternalAIUserDefaultsConsentStore(),
        credentials: any ExternalAICredentialStoring = ExternalAIKeychainCredentialStore(),
        reviewer: (any ExternalAITranslationReviewing)? = nil
    ) {
        self.consent = consent
        self.credentials = credentials
        self.reviewer = reviewer ?? ExternalAIClaudeTransport(
            credentials: credentials,
            http: ExternalAIEphemeralHTTPClient(timeout: ExternalAIPolishSession.requestTimeout)
        )
    }

    /// The enabled, active, complete and current track, or nil.
    var snapshot: ExternalAITranslationReviewSnapshot? {
        guard document.state.isEnabled, let track = document.state.activeTrack else { return nil }
        return ExternalAITranslationReviewSnapshot(track: track)
    }

    var hasStoredKey: Bool {
        ((try? credentials.readKey(for: .claude)) ?? nil) != nil
    }

    /// Reads the project manifest only when the project URL changes.
    func update(state: SubtitleTranslationProjectState, bridge: SubtitleTranslationReviewBridge) {
        if bridge.projectURL != resolvedProjectURL {
            resolvedProjectURL = bridge.projectURL
            document.projectID = bridge.projectURL.map(FinalierProjectPaths.projectID(for:))
        }
        document.state = state
        document.bridge = bridge
    }

    private func apply(_ changes: [ExternalAIPolishChange]) -> Int {
        guard document.state.isEnabled,
              let track = document.state.activeTrack,
              let reviewed = track.applyingReviewedTranslations(changes),
              document.bridge.replace(reviewed) else { return 0 }
        if let index = document.state.tracks.firstIndex(where: { $0.id == reviewed.id }) {
            document.state.tracks[index] = reviewed
        }
        return changes.count
    }
}
