import AVFoundation
import Combine
import SwiftUI

/// Connects sound descriptions (`FEAT-028` Phase 3, ADR `BYOA1213P3`) to the
/// open document. Step 1 runs on the device: `SoundEventDetector` listens to
/// the project audio. Step 2 is the shared proposal engine: only the detected
/// kinds and their rows' text are sent, and accepted cues go to the subtitle
/// owner through the bulk text edit (one Undo step).
@MainActor
final class ExternalAISoundDescriptionSession {
    struct Document {
        var captions: [SubtitleSegment] = []
        var revision = 0
        var language: String?
        var projectID: UUID?
        var bulkEdit = SubtitleBulkTextEditBridge.unavailable
        var audio = SoundEventAudioSourceBridge.unavailable
    }

    typealias Coordinator = ExternalAIProposalCoordinator<ExternalAISoundDescriptionTask>
    typealias Detect = @Sendable (AVAsset) async throws -> [SoundEvent]

    /// On-device detection state; nothing here leaves the device.
    @MainActor
    final class Detection: ObservableObject {
        enum State: Equatable {
            case idle
            case detecting
            /// Events found for the document at `revision`.
            case found(events: [SoundEvent], revision: Int)
            case failed
        }

        @Published fileprivate(set) var state: State = .idle
        fileprivate var task: Task<Void, Never>?
    }

    var document = Document()
    let consent: any ExternalAIConsentStoring
    let detection = Detection()
    private let describer: any ExternalAISoundDescribing
    private let detect: Detect

    private(set) lazy var coordinator = Coordinator(dependencies: .init(
        snapshot: { [weak self] in self?.snapshot },
        currentRevision: { [weak self] in self?.document.revision },
        isConsentGranted: { [weak self] in
            guard let self, let projectID = document.projectID else { return false }
            return consent.isConsentGranted(projectID: projectID)
        },
        request: { [describer] chunk in await describer.describeSounds(chunk) },
        apply: { [weak self] changes in self?.apply(changes) ?? 0 }
    ))

    init(
        consent: any ExternalAIConsentStoring = ExternalAIUserDefaultsConsentStore(),
        describer: any ExternalAISoundDescribing = ExternalAIClaudeTransport(
            credentials: ExternalAIKeychainCredentialStore(),
            http: ExternalAIEphemeralHTTPClient(timeout: ExternalAIPolishSession.requestTimeout)
        ),
        detect: @escaping Detect = { try await SoundEventDetector.detect(in: $0) }
    ) {
        self.consent = consent
        self.describer = describer
        self.detect = detect
    }

    /// Listens to the project audio on the device. Nothing is sent.
    func findSounds() {
        guard detection.task == nil, let asset = document.audio.asset() else { return }
        let revision = document.revision
        detection.state = .detecting
        let detect = detect
        detection.task = Task { [weak self] in
            let result: [SoundEvent]?
            do {
                result = try await Task.detached(priority: .utility) { try await detect(asset) }.value
            } catch {
                result = nil
            }
            guard let self else { return }
            detection.task = nil
            if Task.isCancelled {
                detection.state = .idle
            } else if let result {
                detection.state = .found(events: result, revision: revision)
            } else {
                detection.state = .failed
            }
        }
    }

    func waitForDetection() async {
        await detection.task?.value
    }

    func cancelDetection() {
        detection.task?.cancel()
    }

    /// Found events for the current revision, attached to rows; nil before
    /// detection or after any edit since (find again).
    var snapshot: ExternalAISoundDescriptionSnapshot? {
        guard case .found(let events, let revision) = detection.state, revision == document.revision else {
            return nil
        }
        return ExternalAISoundDescriptionSnapshot(
            sourceRevision: document.revision,
            language: document.language,
            events: events,
            rows: document.captions
                .filter { !$0.isGap && !$0.isBlankSubtitle }
                .map { ExternalAISoundDescriptionRow(id: $0.id, start: $0.start, end: $0.end, text: $0.text) }
        )
    }

    private func apply(_ changes: [ExternalAISoundDescriptionChange]) -> Int {
        document.bulkEdit.apply(
            changes.map { SubtitleBulkTextEdit(id: $0.id, beforeText: $0.before, afterText: $0.after) },
            kind: .externalAISoundDescription
        ).appliedCount
    }
}

/// The project audio for on-device sound detection, injected by the document
/// host so the AI panel never holds the view model.
struct SoundEventAudioSourceBridge {
    let asset: @MainActor () -> AVAsset?

    static let unavailable = SoundEventAudioSourceBridge { nil }

    init(asset: @escaping @MainActor () -> AVAsset?) {
        self.asset = asset
    }

    @MainActor
    init(model: ContentViewModel) {
        self.init { [weak model] in model?.currentWhisperMenuRecognitionSource()?.playerAsset }
    }
}

private struct SoundEventAudioSourceBridgeKey: EnvironmentKey {
    static let defaultValue = SoundEventAudioSourceBridge.unavailable
}

extension EnvironmentValues {
    var soundEventAudioSource: SoundEventAudioSourceBridge {
        get { self[SoundEventAudioSourceBridgeKey.self] }
        set { self[SoundEventAudioSourceBridgeKey.self] = newValue }
    }
}
