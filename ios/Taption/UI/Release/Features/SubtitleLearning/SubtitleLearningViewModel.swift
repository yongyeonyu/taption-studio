import CryptoKit
import Foundation
import TaptionSubtitleLearningKit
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
    @Published private(set) var jobState: SubtitleLearningJobState = .initial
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
        let hasRequiredPair: Bool
        switch selection.source {
        case .currentProject:
            hasRequiredPair = true
        case .files:
            hasRequiredPair = selection.mediaURL != nil && selection.pairedSubtitleURL != nil
        case .photosAlbum:
            hasRequiredPair = selection.photoAssetIdentifier != nil
                && selection.pairedSubtitleURL != nil
        }
        guard hasRequiredPair else {
            setMessage(AppUIStrings.settingsSubtitleLearningMoreSamplesMessage)
            return
        }
        let targetSegments = captions.filter { !$0.isGap && !$0.isBlankSubtitle }
        let hasPairedSourceTiming = selection.pairedSubtitleURL != nil
        let sourceSegments = pairedSubtitleSegments(from: selection.pairedSubtitleURL)
            ?? targetSegments
        let reviewedOffsets = targetSegments.indices.filter {
            !Self.isWeakGroundTruth(targetSegments[$0]) && sourceSegments.indices.contains($0)
        }
        guard !reviewedOffsets.isEmpty,
              let language = CustomSubtitlePolicyLanguageKey.normalized(
                  SubtitleLearningRuntime.languageKey(for: languageTag)
              ) else {
            setMessage(AppUIStrings.settingsSubtitleLearningMoreSamplesMessage)
            return
        }

        let fps = FrameClockSync.normalizeFPS(sourceFPS)
        let sourceID = sourceIdentity(for: selection)
        let newExamples = reviewedOffsets.map { offset in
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
                sourceID: sourceID,
                rawText: source.text,
                targetText: target.text,
                startFrame: startFrame,
                endFrame: endFrame,
                originalStartFrame: hasPairedSourceTiming
                    ? FrameClockSync.frame(for: max(0, source.start), fps: fps, mode: .nearest)
                    : nil,
                originalEndFrame: hasPairedSourceTiming
                    ? max(
                        FrameClockSync.frame(
                            for: max(0, source.start),
                            fps: fps,
                            mode: .nearest
                        ) + 1,
                        FrameClockSync.frame(
                            for: max(source.start, source.end),
                            fps: fps,
                            mode: .nearest
                        )
                    )
                    : nil
            )
        }
        let retainedExamples: [SubtitleLearningDatasetExample]
        if let datasetManifest,
           datasetManifest.language == language,
           datasetManifest.mediaFPS.map({ abs($0 - fps) < 0.000_001 }) ?? true {
            retainedExamples = datasetManifest.examples.filter { $0.sourceID != sourceID }
        } else {
            retainedExamples = []
        }
        let orderedExamples = (retainedExamples + newExamples).sorted {
            if $0.sourceID != $1.sourceID { return $0.sourceID < $1.sourceID }
            if $0.startFrame != $1.startFrame { return $0.startFrame < $1.startFrame }
            if $0.endFrame != $1.endFrame { return $0.endFrame < $1.endFrame }
            return $0.id.uuidString < $1.id.uuidString
        }
        let splitExamples = SubtitleLearningDatasetManifest.sourceDisjointExamples(orderedExamples)
        let manifest = SubtitleLearningDatasetManifest(
            datasetID: datasetManifest?.language == language
                ? datasetManifest?.datasetID ?? UUID()
                : UUID(),
            language: language,
            sourceRevision: max(0, sourceRevision),
            examples: splitExamples,
            sourceKind: Self.sourceKind(for: selection.source),
            mediaFPS: fps,
            rejectedExampleCount: targetSegments.count - reviewedOffsets.count
        )
        guard (try? manifest.validate()) != nil else {
            setMessage(AppUIStrings.settingsSubtitleLearningValidationFailedMessage)
            return
        }
        datasetManifest = manifest
        setMessage(AppUIStrings.settingsSubtitleLearningCompleteActiveTemplate,
                   replacements: ["{percent}": "100"])
    }

    var canStartStylePolicyTraining: Bool {
        guard let datasetManifest,
              (try? datasetManifest.validate()) != nil else {
            return false
        }
        return datasetManifest.examples.contains { $0.split == .train }
            && datasetManifest.examples.filter { $0.split == .train }.count
                >= SubtitleLearningFeatureState.minimumTrainingExamples
            && !jobState.phase.isActive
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
            return acceptImportedArtifact(try Self.validatedArtifactEnvelope(from: data))
        } catch {
            setMessage(AppUIStrings.settingsSubtitleLearningValidationFailedMessage)
            return false
        }
    }

    @discardableResult
    func importArtifact(from url: URL) async -> Bool {
        do {
            let envelope = try await Task.detached(priority: .utility) {
                let didStartAccessing = url.startAccessingSecurityScopedResource()
                defer {
                    if didStartAccessing { url.stopAccessingSecurityScopedResource() }
                }
                let data = try Data(contentsOf: url, options: .mappedIfSafe)
                return try Self.validatedArtifactEnvelope(from: data)
            }.value
            return acceptImportedArtifact(envelope)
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
              (try? pendingArtifact.validate(requireReleaseTrust: true)) != nil else {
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
              let pendingArtifact else {
            return false
        }
        do {
            try artifactStore.activate(pendingArtifact, requireReleaseTrust: true)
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
            jobState = .initial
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
    func fitStylePolicy(
        language: String,
        from targetSegments: [SubtitleSegment],
        expectedSourceRevision: Int,
        datasetManifest: SubtitleLearningDatasetManifest? = nil
    ) {
        guard let key = CustomSubtitlePolicyLanguageKey.normalized(language),
              !trainingLanguages.contains(key),
              !jobState.phase.isActive else {
            return
        }
        let acceptedManifest = datasetManifest ?? self.datasetManifest
        guard let acceptedManifest,
              (try? acceptedManifest.validate()) != nil,
              acceptedManifest.language == key,
              acceptedManifest.sourceRevision == expectedSourceRevision else {
            setMessage(AppUIStrings.settingsSubtitleLearningMoreSamplesMessage)
            return
        }
        let trainingCount = acceptedManifest.examples.filter { $0.split == .train }.count
        guard trainingCount >= SubtitleLearningFeatureState.minimumTrainingExamples else {
            setMessage(AppUIStrings.settingsSubtitleLearningMoreSamplesMessage)
            return
        }
        let jobID = UUID()
        jobState = SubtitleLearningJobReducer.reduce(
            jobState,
            .start(
                jobID: jobID,
                datasetID: acceptedManifest.datasetID,
                modelIdentifier: "style-policy-statistical-fit",
                totalCount: trainingCount
            )
        )
        jobState = SubtitleLearningJobReducer.reduce(jobState, .phase(.training))
        trainingLanguages.insert(key)
        setMessage(AppUIStrings.settingsSubtitleLearningTrainingMessage)
        let timedTexts = targetSegments.learningTimedTexts
        Task { @MainActor [weak self] in
            let bundle = await Task.detached(priority: .utility) {
                CustomPolicyTrainer.fitStylePolicy(
                    from: timedTexts,
                    language: key
                )
            }.value
            guard let self else { return }
            self.trainingLanguages.remove(key)
            guard self.jobState.jobID == jobID else { return }
            self.jobState = SubtitleLearningJobReducer.reduce(self.jobState, .phase(.validating))
            guard self.observedSourceRevision == expectedSourceRevision else {
                self.jobState = SubtitleLearningJobReducer.reduce(
                    self.jobState,
                    .fail(code: "stale_source_revision")
                )
                self.setMessage(AppUIStrings.settingsSubtitleLearningCaptionsChangedMessage)
                return
            }
            if let bundle {
                do {
                    try self.customStore.store(bundle)
                } catch {
                    self.setMessage(AppUIStrings.settingsSubtitleLearningSaveFailedMessage)
                    self.jobState = SubtitleLearningJobReducer.reduce(
                        self.jobState,
                        .fail(code: "artifact_save_failed")
                    )
                    self.refresh()
                    return
                }
                if bundle.validated {
                    self.jobState = SubtitleLearningJobReducer.reduce(self.jobState, .complete)
                    self.setMessage(
                        AppUIStrings.settingsSubtitleLearningCompleteActiveTemplate,
                        replacements: ["{percent}": String(Int(bundle.coverage * 100))]
                    )
                } else {
                    self.jobState = SubtitleLearningJobReducer.reduce(
                        self.jobState,
                        .fail(code: "held_out_validation_failed")
                    )
                    self.setMessage(AppUIStrings.settingsSubtitleLearningValidationFailedMessage)
                }
            } else {
                self.jobState = SubtitleLearningJobReducer.reduce(
                    self.jobState,
                    .fail(code: "insufficient_training_samples")
                )
                self.setMessage(AppUIStrings.settingsSubtitleLearningMoreSamplesMessage)
            }
            self.refresh()
        }
    }

    @available(*, deprecated, renamed: "fitStylePolicy")
    func trainLora(
        language: String,
        from targetSegments: [SubtitleSegment],
        expectedSourceRevision: Int
    ) {
        fitStylePolicy(
            language: language,
            from: targetSegments,
            expectedSourceRevision: expectedSourceRevision
        )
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

    private var pendingArtifact: SubtitleLearningArtifactImportEnvelope?

    private func acceptImportedArtifact(
        _ envelope: SubtitleLearningArtifactImportEnvelope
    ) -> Bool {
        pendingArtifact = envelope
        pendingArtifactIdentifier = envelope.descriptor.artifactID.uuidString
        return true
    }

    private nonisolated static func validatedArtifactEnvelope(
        from data: Data
    ) throws -> SubtitleLearningArtifactImportEnvelope {
        let envelope = try SubtitleLearningArtifactImportEnvelope.decode(data: data)
        _ = try envelope.validate(requireReleaseTrust: true)
        return envelope
    }

    private func sourceIdentity(for selection: SubtitleLearningDatasetSelection) -> String {
        if let photoAssetIdentifier = selection.photoAssetIdentifier {
            return "photos:" + Self.digest(of: Data(photoAssetIdentifier.utf8))
        }
        if let mediaURL = selection.mediaURL {
            return "file:" + Self.digest(of: Data(mediaURL.standardizedFileURL.path.utf8))
        }
        if let pairedSubtitleURL = selection.pairedSubtitleURL {
            return "file:" + Self.digest(of: Data(pairedSubtitleURL.standardizedFileURL.path.utf8))
        }
        return "current-project"
    }

    private static func sourceKind(
        for source: SubtitleLearningDatasetSource
    ) -> SubtitleLearningDatasetSourceKind {
        switch source {
        case .currentProject: return .currentProject
        case .files: return .files
        case .photosAlbum: return .photosAlbum
        }
    }

    private static func isWeakGroundTruth(_ segment: SubtitleSegment) -> Bool {
        let source = segment.source?.lowercased() ?? ""
        return source.contains("whisper")
            || source.contains("recognition")
            || source.contains("auto_caption")
            || source.contains("generated")
    }

    private static func digest(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

extension SubtitleLearningViewModel {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \SubtitleLearningViewModel.statuses,
            \SubtitleLearningViewModel._statuses,
            \SubtitleLearningViewModel.correctionRuleCount,
            \SubtitleLearningViewModel._correctionRuleCount,
            \SubtitleLearningViewModel.trainingLanguages,
            \SubtitleLearningViewModel._trainingLanguages,
            \SubtitleLearningViewModel.datasetManifest,
            \SubtitleLearningViewModel._datasetManifest,
            \SubtitleLearningViewModel.artifactEvaluation,
            \SubtitleLearningViewModel._artifactEvaluation,
            \SubtitleLearningViewModel.pendingArtifactIdentifier,
            \SubtitleLearningViewModel._pendingArtifactIdentifier,
            \SubtitleLearningViewModel.jobState,
            \SubtitleLearningViewModel._jobState,
            \SubtitleLearningViewModel.lastMessage,
            \SubtitleLearningViewModel._lastMessage,
            \SubtitleLearningViewModel.lastMessageReplacements,
            \SubtitleLearningViewModel._lastMessageReplacements
        ]
    }
}
