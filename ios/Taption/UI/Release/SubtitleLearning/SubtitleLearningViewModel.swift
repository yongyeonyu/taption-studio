import CryptoKit
import Foundation
import Combine

/// View model for the 자막학습 menu. Foundation/Combine only (no SwiftUI) so its
/// logic is testable; the SwiftUI views bind to it. Wraps the custom-policy and
/// correction-note stores.
@MainActor
final class SubtitleLearningViewModel: ObservableObject {
    @Published private(set) var statuses: [SubtitleLearningLanguageStatus] = []
    @Published private(set) var correctionRuleCount: Int = 0
    @Published private(set) var trainingLanguages: Set<String> = []
    @Published private(set) var datasetManifest: SubtitleLearningDatasetManifest?
    @Published private(set) var artifactEvaluation: SubtitleLearningArtifactEvaluation = .missing
    @Published private(set) var pendingArtifactIdentifier: String?
    @Published var lastMessage: String?
    @Published private(set) var lastMessageReplacements: [String: String] = [:]

    var artifactStatusTitle: String {
        switch artifactEvaluation {
        case .valid:
            return AppUIStrings.autoTranslationInstalledTitle
        case .missing:
            return AppUIStrings.autoTranslationDownloadRequiredTitle
        default:
            return AppUIStrings.autoTranslationUnsupportedTitle
        }
    }

    var activeArtifactIdentifier: String? {
        guard case let .valid(descriptor) = artifactEvaluation else { return nil }
        return descriptor.artifactID.uuidString
    }

    private let customStore: CustomSubtitlePolicyStore
    private let noteStore: WordCorrectionNoteStore
    private let artifactStore: SubtitleLearningArtifactStore
    /// Which built-in policies the shipped registry provides per language.
    private let builtinProvider: (String) -> (lora: Bool, dl: Bool)
    private var languages: [String]
    private var observedSourceRevision: Int?

    init(
        directory: URL,
        languages: [String],
        builtinProvider: @escaping (String) -> (lora: Bool, dl: Bool)
    ) {
        self.customStore = CustomSubtitlePolicyStore(directory: directory)
        self.noteStore = WordCorrectionNoteStore(directory: directory)
        self.artifactStore = SubtitleLearningArtifactStore(rootURL: directory)
        self.languages = languages.map { $0.lowercased() }
        self.builtinProvider = builtinProvider
        refresh()
        refreshArtifactStatus()
    }

    func refresh() {
        statuses = languages.map { language in
            let builtin = builtinProvider(language)
            return SubtitleLearningStatusBuilder.status(
                language: language,
                store: customStore,
                builtinLoraPresent: builtin.lora,
                builtinDLPresent: builtin.dl
            )
        }
        correctionRuleCount = noteStore.load().rules.count
    }

    @discardableResult
    func addLanguage(_ rawLanguage: String) -> Bool {
        let resolvedLanguage = SubtitleLearningRuntime.languageKey(for: rawLanguage)
        guard let language = CustomSubtitlePolicyLanguageKey.normalized(resolvedLanguage),
              !languages.contains(language) else {
            return false
        }
        languages.append(language)
        languages.sort()
        refresh()
        return true
    }

    func prepareDataset(
        captions: [SubtitleSegment],
        languageTag: String?,
        sourceRevision: Int,
        sourceFPS: Double = FrameClockSync.defaultFPS,
        selection: SubtitleLearningDatasetSelection
    ) {
        guard selection.source == .currentProject || selection.pairedSubtitleURL != nil else {
            setMessage(AppUIStrings.settingsSubtitleLearningMoreSamplesMessage)
            return
        }
        let targetSegments = captions.filter { !$0.isGap && !$0.isBlankSubtitle }
        let sourceSegments = pairedSubtitleSegments(from: selection.pairedSubtitleURL)
            ?? targetSegments
        let count = min(targetSegments.count, sourceSegments.count)
        guard count > 0,
              let language = CustomSubtitlePolicyLanguageKey.normalized(
                  SubtitleLearningRuntime.languageKey(for: languageTag)
              ) else {
            setMessage(AppUIStrings.settingsSubtitleLearningMoreSamplesMessage)
            return
        }

        let fps = FrameClockSync.normalizeFPS(sourceFPS)
        let examples = (0 ..< count).map { offset in
            let source = sourceSegments[offset]
            let target = targetSegments[offset]
            let startFrame = FrameClockSync.frame(
                for: max(0, target.start),
                fps: fps,
                mode: .nearest
            )
            let endFrame = max(
                startFrame + 1,
                FrameClockSync.frame(
                    for: max(target.start, target.end),
                    fps: fps,
                    mode: .nearest
                )
            )
            return SubtitleLearningDatasetExample(
                rawText: source.text,
                targetText: target.text,
                startFrame: startFrame,
                endFrame: endFrame
            )
        }
        let manifest = SubtitleLearningDatasetManifest(
            language: language,
            sourceRevision: max(0, sourceRevision),
            examples: examples
        )
        guard (try? manifest.validate()) != nil else {
            setMessage(AppUIStrings.settingsSubtitleLearningValidationFailedMessage)
            return
        }
        datasetManifest = manifest
        setMessage(AppUIStrings.settingsSubtitleLearningCompleteActiveTemplate,
                   replacements: ["{percent}": "100"])
    }

    func datasetExportData() -> Data? {
        guard let datasetManifest,
              (try? datasetManifest.validate()) != nil else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
        return try? encoder.encode(datasetManifest)
    }

    func refreshArtifactStatus() {
        guard let descriptor = artifactStore.activeArtifact else {
            artifactEvaluation = .missing
            return
        }
        artifactEvaluation = artifactStore.evaluate(descriptor.artifactID)
    }

    @discardableResult
    func importArtifact(from data: Data) -> Bool {
        do {
            let envelope = try JSONDecoder().decode(
                SubtitleLearningArtifactExportEnvelope.self,
                from: data
            )
            guard let payload = Data(base64Encoded: envelope.payloadBase64) else {
                throw SubtitleLearningArtifactStoreError.payloadMismatch
            }
            guard envelope.descriptor.isStructurallyValid,
                  Int64(payload.count) == envelope.descriptor.byteCount,
                  Self.digest(of: payload) == envelope.descriptor.sha256 else {
                throw SubtitleLearningArtifactStoreError.payloadMismatch
            }
            pendingArtifact = envelope
            pendingArtifactIdentifier = envelope.descriptor.artifactID.uuidString
            return true
        } catch {
            setMessage(AppUIStrings.settingsSubtitleLearningValidationFailedMessage)
            return false
        }
    }

    @discardableResult
    func verifyImportedArtifact() -> Bool {
        guard pendingArtifact != nil else {
            refreshArtifactStatus()
            if case .valid = artifactEvaluation { return true }
            setMessage(AppUIStrings.settingsSubtitleLearningNoCompatibleArtifactMessage)
            return false
        }
        guard let pendingArtifact,
              let payload = Data(base64Encoded: pendingArtifact.payloadBase64),
              pendingArtifact.descriptor.isStructurallyValid,
              Int64(payload.count) == pendingArtifact.descriptor.byteCount,
              Self.digest(of: payload) == pendingArtifact.descriptor.sha256 else {
            setMessage(AppUIStrings.settingsSubtitleLearningValidationFailedMessage)
            return false
        }
        setMessage(AppUIStrings.settingsSubtitleLearningCompleteActiveTemplate,
                   replacements: ["{percent}": "100"])
        return true
    }

    @discardableResult
    func activateImportedArtifact() -> Bool {
        guard verifyImportedArtifact(),
              let pendingArtifact,
              let payload = Data(base64Encoded: pendingArtifact.payloadBase64) else {
            return false
        }
        do {
            try artifactStore.activate(descriptor: pendingArtifact.descriptor, payload: payload)
            self.pendingArtifact = nil
            pendingArtifactIdentifier = nil
            refreshArtifactStatus()
            setMessage(AppUIStrings.settingsSubtitleLearningCompleteActiveTemplate,
                       replacements: ["{percent}": "100"])
            return true
        } catch {
            setMessage(AppUIStrings.settingsSubtitleLearningSaveFailedMessage)
            return false
        }
    }

    @discardableResult
    func removeActiveArtifact() -> Bool {
        guard let descriptor = artifactStore.activeArtifact else {
            refreshArtifactStatus()
            return false
        }
        do {
            try artifactStore.remove(descriptor.artifactID)
            refreshArtifactStatus()
            return true
        } catch {
            setMessage(AppUIStrings.settingsSubtitleLearningSaveFailedMessage)
            return false
        }
    }

    @discardableResult
    func resetLearningData() -> Bool {
        do {
            try artifactStore.reset()
            datasetManifest = nil
            pendingArtifact = nil
            pendingArtifactIdentifier = nil
            refresh()
            refreshArtifactStatus()
            return true
        } catch {
            setMessage(AppUIStrings.settingsSubtitleLearningSaveFailedMessage)
            return false
        }
    }

    /// Trains a custom lora for `language` from the user's edited captions and
    /// persists it; the resolver picks it up once it validates.
    func trainLora(
        language: String,
        from targetSegments: [SubtitleSegment],
        expectedSourceRevision: Int
    ) {
        guard let key = CustomSubtitlePolicyLanguageKey.normalized(language),
              !trainingLanguages.contains(key) else {
            return
        }
        trainingLanguages.insert(key)
        setMessage(AppUIStrings.settingsSubtitleLearningTrainingMessage)
        let timedTexts = targetSegments.learningTimedTexts
        Task { @MainActor [weak self] in
            let bundle = await Task.detached(priority: .utility) {
                CustomPolicyTrainer.trainLora(
                    from: timedTexts,
                    language: key
                )
            }.value
            guard let self else { return }
            self.trainingLanguages.remove(key)
            guard self.observedSourceRevision == expectedSourceRevision else {
                self.setMessage(AppUIStrings.settingsSubtitleLearningCaptionsChangedMessage)
                return
            }
            if let bundle {
                do {
                    try self.customStore.store(bundle)
                } catch {
                    self.setMessage(AppUIStrings.settingsSubtitleLearningSaveFailedMessage)
                    self.refresh()
                    return
                }
                if bundle.validated {
                    self.setMessage(
                        AppUIStrings.settingsSubtitleLearningCompleteActiveTemplate,
                        replacements: ["{percent}": String(Int(bundle.coverage * 100))]
                    )
                } else {
                    self.setMessage(AppUIStrings.settingsSubtitleLearningValidationFailedMessage)
                }
            } else {
                self.setMessage(AppUIStrings.settingsSubtitleLearningMoreSamplesMessage)
            }
            self.refresh()
        }
    }

    func isTraining(_ language: String) -> Bool {
        trainingLanguages.contains(language.lowercased())
    }

    func observeSourceRevision(_ revision: Int) {
        observedSourceRevision = revision
    }

    func setCustomEnabled(_ enabled: Bool, language: String, kind: SubtitlePolicyKind) {
        _ = try? customStore.setEnabled(enabled, language: language, kind: kind)
        refresh()
    }

    func setUseBuiltin(_ useBuiltin: Bool, language: String, kind: SubtitlePolicyKind) {
        _ = try? customStore.setUseBuiltin(useBuiltin, language: language, kind: kind)
        refresh()
    }

    private func pairedSubtitleSegments(from url: URL?) -> [SubtitleSegment]? {
        guard let url else { return nil }
        let didStartAccessing = url.startAccessingSecurityScopedResource()
        defer {
            if didStartAccessing { url.stopAccessingSecurityScopedResource() }
        }
        guard let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .utf8) else {
            return nil
        }
        let segments = SRTParser.parse(text)
        return segments.isEmpty ? PlainTextSubtitleSeedParser.parse(text) : segments
    }

    private func setMessage(
        _ source: String,
        replacements: [String: String] = [:]
    ) {
        lastMessage = source
        lastMessageReplacements = replacements
    }

    private var pendingArtifact: SubtitleLearningArtifactExportEnvelope?

    private static func digest(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

private struct SubtitleLearningArtifactExportEnvelope: Codable, Sendable {
    let descriptor: SubtitleLearningArtifactDescriptor
    let payloadBase64: String
}
