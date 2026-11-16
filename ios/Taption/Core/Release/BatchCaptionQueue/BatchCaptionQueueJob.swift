import Foundation
import CryptoKit
import TaptionCoreEngine
import TaptionFileSupportKit

nonisolated struct BatchCaptionQueueAccessReference: Codable, Equatable, Sendable {
    let url: URL
    let bookmark: Data?

    init(url: URL) {
        self.url = url
        bookmark = try? url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    func resolve() throws -> URL {
        try resolveRefreshing().url
    }

    /// A stale bookmark still names its target. Use the resolved URL and hand
    /// back a re-created reference for the owner to persist; `resolving` is a
    /// test seam.
    func resolveRefreshing(
        resolving: (Data, inout Bool) throws -> URL = { data, stale in
            try URL(resolvingBookmarkData: data, options: .withoutUI, relativeTo: nil, bookmarkDataIsStale: &stale)
        }
    ) throws -> (url: URL, refreshed: BatchCaptionQueueAccessReference?) {
        guard let bookmark else { return (url, nil) }
        var stale = false
        let resolved = try resolving(bookmark, &stale)
        guard stale else { return (resolved, nil) }
        let accessed = resolved.startAccessingSecurityScopedResource()
        defer { if accessed { resolved.stopAccessingSecurityScopedResource() } }
        let renewed = BatchCaptionQueueAccessReference(url: resolved)
        return (resolved, renewed.bookmark == nil ? nil : renewed)
    }
}

nonisolated enum BatchCaptionQueueSource: Codable, Equatable, Sendable {
    case file(BatchCaptionQueueAccessReference)
    case photos(String)

    var identity: String {
        switch self {
        case .file(let reference):
            return "file:\(reference.url.standardizedFileURL.resolvingSymlinksInPath().path)"
        case .photos(let identifier): return "photos:\(identifier)"
        }
    }
}

/// Persisted source metadata must not change merely because Darwin resolves
/// the same /var path through its /private/var alias after a restore/install.
nonisolated enum BatchCaptionQueueSourceFingerprint {
    static func canonical(_ fingerprint: String) -> String {
        let alias = "file:/private/var/"
        guard fingerprint.hasPrefix(alias) else { return fingerprint }
        return "file:/var/" + fingerprint.dropFirst(alias.count)
    }

    static func matches(_ previous: String, _ current: String) -> Bool {
        canonical(previous) == canonical(current)
    }
}

nonisolated struct BatchCaptionQueueSettings: Codable, Equatable, Sendable {
    let project: TaptionProjectUserSettingsAsset
    let audioPipeline: AudioEnhancementPipelineSettings
    let applyAudioFilter: Bool
    let translation: SubtitleTranslationProjectState
    let recognitionModelIDs: [WhisperRecognitionModelID]?
    let usesFullSTT2Comparison: Bool?
    let translationLocalModelID: String?
    let wordCorrectionNote: WordCorrectionNote?
    let autoApplyWordCorrections: Bool?

    init(project: TaptionProjectUserSettingsAsset, audioPipeline: AudioEnhancementPipelineSettings,
         applyAudioFilter: Bool, translation: SubtitleTranslationProjectState,
         recognitionModelIDs: [WhisperRecognitionModelID]? = nil,
         usesFullSTT2Comparison: Bool? = nil, translationLocalModelID: String? = nil,
         wordCorrectionNote: WordCorrectionNote? = nil, autoApplyWordCorrections: Bool? = nil) {
        self.project = project
        self.audioPipeline = audioPipeline
        self.applyAudioFilter = applyAudioFilter
        var preferences = translation
        preferences.sourceLanguage = nil
        preferences.tracks = []
        preferences.activeTrackID = nil
        self.translation = preferences
        self.recognitionModelIDs = recognitionModelIDs
        self.usesFullSTT2Comparison = usesFullSTT2Comparison
        self.translationLocalModelID = translationLocalModelID
        self.wordCorrectionNote = wordCorrectionNote
        self.autoApplyWordCorrections = autoApplyWordCorrections
    }

    var stages: [AutoCaptionMenuRunStage] {
        AutoCaptionMenuRunStage.plan(for: project.editorInterfaceSettings, translationEnabled: translation.isEnabled)
    }

    func fingerprint() throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return SHA256.hash(data: try encoder.encode(self))
            .map { String(format: "%02x", $0) }.joined()
    }
}

typealias BatchCaptionQueuePhase = TaptionCaptionQueuePhase
typealias BatchCaptionQueueItemPhase = TaptionCaptionQueueItemPhase

extension BatchCaptionQueueItemPhase {
    nonisolated var title: String {
        switch self {
        case .ready: return BatchCaptionQueueStrings.ready
        case .preparing: return BatchCaptionQueueStrings.preparing
        case .analyzing: return BatchCaptionQueueStrings.analyzing
        case .snapshotting: return BatchCaptionQueueStrings.snapshotting
        case .exporting: return BatchCaptionQueueStrings.exporting
        case .saving: return BatchCaptionQueueStrings.saving
        case .completed: return BatchCaptionQueueStrings.completed
        case .failed: return BatchCaptionQueueStrings.failed
        case .paused: return BatchCaptionQueueStrings.paused
        case .noSpeech: return BatchCaptionQueueStrings.noSpeech
        }
    }
}

nonisolated struct BatchCaptionQueueMediaInfo: Codable, Equatable, Sendable {
    var duration: Double = 0
    var fps: Double = 0
    var width: Int = 0
    var height: Int = 0
}

typealias BatchCaptionQueueFileProof = TaptionFileProof

nonisolated struct BatchCaptionQueueItem: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    var source: BatchCaptionQueueSource
    let displayName: String
    var media = BatchCaptionQueueMediaInfo()
    var sourceFingerprint: String?
    // Optional fields preserve schema-1 recovery. A new configuration retains
    // the prior native result and derivatives in their original directory.
    var settingsFingerprint: String?
    var artifactRevisionID: UUID?
    var replaceableSRTProof: BatchCaptionQueueFileProof?
    var replaceableMovieProof: BatchCaptionQueueFileProof?
    var phase = BatchCaptionQueueItemPhase.ready
    var completedStages: [AutoCaptionMenuRunStage] = []
    var hasProjectSnapshot = false
    var projectProofs: [String: BatchCaptionQueueFileProof]?
    var subtitleCount: Int?
    var noSpeechReason: BatchCaptionQueueProcessingPolicy.NoSpeechReason?
    var outputNames: BatchCaptionQueueOutputNames?
    var srtProof: BatchCaptionQueueFileProof?
    var movieProof: BatchCaptionQueueFileProof?
    var srtDelivered = false
    // Optional receipt keeps old queue records readable and distinguishes a
    // retained SRT from delivery to the current default destination.
    var srtDeliveryURL: URL?
    var movieDelivered = false
    var photosAssetIdentifier: String?
    var photosDeliveryAttempted = false
    var error: String?
    // Optional structured diagnostics keep older schema-1 items readable.
    var failureDetail: BatchCaptionQueueFailureDetail?
    // Optional ledger fields preserve schema-1 compatibility and the retry
    // budget across interruption/recreation of the queue owner.
    var automaticRetryCount: Int?
    var automaticRetryFailure: BatchCaptionQueueFailureDetail?
    var processingSeconds: Double = 0
    // An explicit edited native input is separate from immutable analysis results.
    var reanalysisProject: BatchCaptionQueueAccessReference?
    var reanalysisInputRelativePath: String?
    var reanalysisInputProofs: [String: BatchCaptionQueueFileProof]?
    var editGeneration: Int?
    /// Explicit user edits, independent of automatic recognition/reanalysis.
    var hasUserEdits: Bool?
    var lastUserEditAt: Date?
    var analysisGeneration: Int?
    var originalSource: BatchCaptionQueueAccessReference?
    var originalMedia: BatchCaptionQueueMediaInfo?

    init(id: UUID = UUID(), source: BatchCaptionQueueSource, displayName: String,
         media: BatchCaptionQueueMediaInfo = .init()) {
        self.id = id
        self.source = source
        self.displayName = displayName
        self.media = media
        self.hasUserEdits = false
    }

    var stem: String { URL(fileURLWithPath: displayName).deletingPathExtension().lastPathComponent }
    var isNoSpeech: Bool {
        subtitleCount == 0 && (completedStages.contains(.autoCaption) || noSpeechReason != nil)
    }
    var canOpen: Bool { hasProjectSnapshot && phase.isSuccessful }
    var hasIndividualProject: Bool { hasUserEdits ?? ((editGeneration ?? 0) > 0) }
}

nonisolated struct BatchCaptionQueueJob: Codable, Equatable, Sendable {
    static let schemaVersion = 1
    let schema: Int
    let id: UUID
    var items: [BatchCaptionQueueItem]
    // Removed cards retain their checkpoint, output reservation and timing sample.
    // Optional for decoding existing schema-1 queues without migration.
    var archivedItems: [BatchCaptionQueueItem]?
    var phase: BatchCaptionQueuePhase
    var settings: BatchCaptionQueueSettings?
    var folderAccesses: [BatchCaptionQueueAccessReference]
    var photosOutputFolder: BatchCaptionQueueAccessReference?
    var elapsedSeconds: Double
    var resumeOnForeground: Bool
    // Optional keeps existing schema-1 queues readable without migration.
    var collectionFolder: BatchCaptionQueueAccessReference?
    var collectionActiveItemID: UUID?

    init(id: UUID = UUID()) {
        schema = Self.schemaVersion
        self.id = id
        items = []
        archivedItems = nil
        phase = .draft
        settings = nil
        folderAccesses = []
        photosOutputFolder = nil
        elapsedSeconds = 0
        resumeOnForeground = false
    }

    var allItems: [BatchCaptionQueueItem] { items + (archivedItems ?? []) }
    var successfulCount: Int { allItems.filter { $0.phase.isSuccessful }.count }
    var failedCount: Int { items.filter { $0.phase == .failed }.count }
    var remainingCount: Int { items.filter { !$0.phase.isSuccessful && $0.phase != .failed }.count }
}

nonisolated enum BatchCaptionQueueError: Error, LocalizedError, Equatable, Sendable {
    case noItems, autoCaptionDisabled, outputFolderRequired, accessExpired, missingSource, sourceChanged
    case invalidSnapshot, interrupted, ambiguousDelivery, outputCollision, stageFailed(String)

    var errorDescription: String? {
        switch self {
        case .noItems: return BatchCaptionQueueStrings.noItems
        case .autoCaptionDisabled: return BatchCaptionQueueStrings.requiresAutoCaption
        case .outputFolderRequired: return BatchCaptionQueueStrings.requiresFolder
        case .accessExpired: return BatchCaptionQueueStrings.accessExpired
        case .missingSource: return BatchCaptionQueueStrings.missingSource
        case .sourceChanged: return BatchCaptionQueueStrings.sourceChanged
        case .ambiguousDelivery: return BatchCaptionQueueStrings.ambiguousDelivery
        case .invalidSnapshot, .outputCollision: return BatchCaptionQueueStrings.unavailable
        case .interrupted: return BatchCaptionQueueStrings.paused
        case .stageFailed(let detail): return detail
        }
    }
}
