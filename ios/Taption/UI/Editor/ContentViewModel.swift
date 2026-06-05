import AVFoundation
import AVKit
import Combine
import Foundation
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class ContentViewModel: ObservableObject {
    private actor SubtitleVideoExportProgressRelay {
        private let update: @MainActor @Sendable (Double) -> Void

        init(update: @escaping @MainActor @Sendable (Double) -> Void) {
            self.update = update
        }

        func report(_ value: Double) async {
            await update(max(0, min(value, 1)))
        }
    }

    private static let selectedSubtitleLoopRestartEpsilon: TimeInterval = 0.02

    private enum SRTSaveAction: String {
        case save
        case saveAs
    }

    private enum SRTSavePurpose {
        case regular
        case finalCutProjectSidecar
    }

    private enum ImportPickerMode {
        case files
        case companionFolder
        case lumaProject
    }

    private enum SubtitleAutosaveTrigger: String {
        case debounce
        case background
        case exitSession = "exit_session"
        case explicitSave = "explicit_save"
        case importReplace = "import_replace"
    }

    private enum WaveformSpeechRegionReloadReason {
        case mediaOpen
        case settingsChange
    }

    private struct PendingCompanionFolderImport: Equatable {
        let subtitleURL: URL
        let bridgeURL: URL
    }

    private struct CompanionImportSession {
        private(set) var pendingImport: PendingCompanionFolderImport?
        private(set) var pickerRequestID = UUID()

        var companionAccessInitialDirectoryURL: URL? {
            pendingImport?.bridgeURL.deletingLastPathComponent().standardizedFileURL
        }

        mutating func requestFolderAccess(for pendingImport: PendingCompanionFolderImport) {
            self.pendingImport = pendingImport
        }

        mutating func beginPickerRequest(_ requestID: UUID) {
            pickerRequestID = requestID
        }

        mutating func invalidatePickerRequest() {
            pickerRequestID = UUID()
        }

        mutating func clear() {
            pendingImport = nil
            invalidatePickerRequest()
        }
    }

    private struct WaveformSpeechRegionLoadSession {
        private(set) var requestID = UUID()
        private(set) var loadTask: Task<WaveformSpeechRegionLoadResult, Never>?
        private(set) var deferredStartTask: Task<Void, Never>?

        mutating func beginRequest() -> UUID {
            cancel(resetRequestID: false)
            let nextRequestID = UUID()
            requestID = nextRequestID
            return nextRequestID
        }

        func matches(_ candidate: UUID) -> Bool {
            requestID == candidate
        }

        mutating func replaceLoadTask(_ task: Task<WaveformSpeechRegionLoadResult, Never>) {
            loadTask = task
        }

        mutating func replaceDeferredStartTask(_ task: Task<Void, Never>?) {
            deferredStartTask?.cancel()
            deferredStartTask = task
        }

        mutating func clearDeferredStartTaskReference() {
            deferredStartTask = nil
        }

        mutating func finishRequest(_ completedRequestID: UUID) -> Bool {
            guard requestID == completedRequestID else { return false }
            loadTask = nil
            return true
        }

        mutating func cancel(resetRequestID: Bool) {
            deferredStartTask?.cancel()
            deferredStartTask = nil
            loadTask?.cancel()
            loadTask = nil
            if resetRequestID {
                requestID = UUID()
            }
        }
    }

    private struct MediaLoadSessionContext {
        let metadataRequestID: UUID
        let waveformRequestID: UUID
        let speechRegionRequestID: UUID?
    }

    private struct PendingSubtitleVideoExportAdGate {
        let request: AdMobAdapterRequest
        let styleSettings: SubtitleStyleSettings
        let widthMode: SubtitleVideoExportWidthMode
        let customWidth: Int?
    }

    let previewMode: Bool

    @Published var player: AVPlayer?
    @Published var selectedVideoURL: URL?
    @Published private(set) var selectedPhotoLibraryVideoIdentifier: String?
    @Published var selectedSrtURL: URL?
    @Published var subtitles: [SubtitleSegment] {
        didSet {
            invalidateSubtitleCaches()
        }
    }
    @Published var isImportPickerPresented = false
    @Published var isCompanionAccessPickerPresented = false
    @Published var statusMessage: String
    @Published var isPlaying = false
    @Published private(set) var isSelectedSubtitleLoopPlaybackActive = false
    @Published var videoState: VideoPresentationState {
        didSet {
            let oldSignature = TimelineCacheSignature(
                sourceFingerprint: 0,
                fpsMilliframe: Int((FrameClockSync.normalizeFPS(oldValue.normalizedFPS) * 1000).rounded()),
                totalFrames: oldValue.totalFrames
            )
            let newSignature = TimelineCacheSignature(
                sourceFingerprint: 0,
                fpsMilliframe: Int((FrameClockSync.normalizeFPS(videoState.normalizedFPS) * 1000).rounded()),
                totalFrames: videoState.totalFrames
            )
            if oldSignature != newSignature {
                invalidateTimelineCache()
            }
        }
    }
    @Published var metadataRequestID = UUID()
    @Published var waveformRequestID = UUID()
    @Published var waveformPeaks: [Float]
    @Published var waveformCache: WaveformLowResolutionCache
    @Published private(set) var waveformLoadState: WaveformLoadState
    @Published private(set) var waveformSpeechRanges: [WaveformSpeechRange]
    @Published private(set) var waveformSpeechRegionLoadState: WaveformSpeechRegionLoadState
    @Published var selectedSubtitleID: UUID?
    @Published private(set) var unsavedSubtitleChanges: SubtitleUnsavedChangeSet
    @Published private(set) var canUndoSubtitleEdit = false
    @Published private(set) var canRedoSubtitleEdit = false
    @Published private(set) var subtitleEditHistoryFocusTarget: SubtitleEditHistoryFocusTarget?
    @Published var isSRTExportPresented = false
    @Published var isSubtitleVideoExportPickerPresented = false
    @Published var isFCPXMLExportPickerPresented = false
    @Published var isLumaExportPickerPresented = false
    @Published private(set) var srtExportFilename: String
    @Published private(set) var subtitleVideoExportPreparedURL: URL?
    @Published private(set) var fcpxmlExportPreparedURL: URL?
    @Published private(set) var fcpxmlExportPreparedExportURLs: [URL] = []
    @Published private(set) var lumaPreparedPrimaryURL: URL?
    @Published private(set) var lumaPreparedExportURLs: [URL] = []
    @Published private(set) var lumaTrackPrompt: LumaProjectTrackPromptState?
    @Published private(set) var isSubtitleVideoExportInProgress = false
    @Published private(set) var subtitleVideoExportOperation: SubtitleVideoExportProgressOperation?
    @Published private(set) var subtitleVideoExportProgress = 0.0
    @Published private(set) var srtExportAdGatePresentation: ExportAdGatePresentation?
    @Published private(set) var subtitleVideoExportAdGatePresentation: ExportAdGatePresentation?
    @Published private(set) var monetizationState: MonetizationState
    @Published private(set) var featureAccessSnapshot: FeatureAccessSnapshot
    @Published private(set) var internalBuildConfiguration: InternalBuildConfiguration?
    @Published private(set) var requestedPremiumFeaturePrompt: PremiumFeature?
    @Published private(set) var premiumProductPresentation: RemoveAdsProductPresentation
    @Published private(set) var isLaunchInterstitialBlocking = false
    @Published private(set) var isPremiumPurchaseInProgress = false
    @Published private(set) var isPremiumRestoreInProgress = false
    @Published private(set) var subtitleStyleSettings: SubtitleStyleSettings
    @Published private(set) var editorInterfaceSettings: EditorInterfaceSettings
    @Published private(set) var projectReferenceTracks: [AISSProjectReferenceTrackSnapshot]
    @Published private(set) var loadedAISSProjectURL: URL?
    @Published private(set) var projectEditableFinalTrackURL: URL?
    @Published private(set) var recentProjects: [RecentProjectEntry]
    @Published private(set) var voiceInputSpeechSessionState: VoiceSegmentSpeechInputSessionState?
    @Published private(set) var voiceInputLiveVADSessionState: VoiceInputLiveVADSessionState?
    @Published private(set) var voiceScriptState: VoiceScriptAuthoringState
    @Published private(set) var subtitleAutosaveRecoveryPrompt: SubtitleAutosaveRecoveryPromptState?
    @Published private(set) var subtitleImportRepairPrompt: SubtitleImportRepairPromptState?
    @Published private(set) var subtitleSpeakerSavePrompt: SubtitleSpeakerSavePromptState?
    @Published private(set) var temporaryWorkspaceUsage: TaptionTemporaryWorkspaceUsage

    private struct TimelineCacheSignature: Equatable {
        let sourceFingerprint: Int
        let fpsMilliframe: Int
        let totalFrames: Int
    }

    private struct TimelineCache: Equatable {
        let signature: TimelineCacheSignature
        let displayedSubtitles: [SubtitleSegment]
        let displayedSubtitleIndexByID: [UUID: Int]
        let timelineTotalFrames: Int
        let timelineDurationFrameTime: TimeInterval
        let editorSubtitles: [SubtitleSegment]
        let timelineSubtitles: [SubtitleSegment]
        let overlappingSubtitleIDs: Set<UUID>
    }

    private struct ScriptEditableSegmentsCache: Equatable {
        let signature: Int
        let segments: [SubtitleSegment]
        let indexByID: [UUID: Int]
    }

    private struct SubtitleIndexByIDCache: Equatable {
        let signature: Int
        let indexByID: [UUID: Int]
    }

    private var subtitleEditHistory = SubtitleEditHistory()
    private var savedSubtitleBaseline: SubtitleSavedChangeBaseline
    private var savedSubtitleStyleBaseline: SubtitleStyleSettings
    private var hasUnsavedSubtitleStyleChanges = false
    private var srtExportStatusBeforeRequest: String?
    private var scriptEditableSegmentsCache: ScriptEditableSegmentsCache?
    private var subtitleIndexByIDCache: SubtitleIndexByIDCache?
    private var pendingSRTSaveAction: SRTSaveAction?
    private var pendingSRTSavePurpose: SRTSavePurpose = .regular
    private var pendingFCPXMLVideoMode: FinalCutProjectExportVideoMode?
    private var pendingSRTSaveFormat: SRTSpeakerColorMode?
    private var pendingSRTExportAdRequest: AdMobAdapterRequest?
    private var pendingSubtitleVideoExportAdGate: PendingSubtitleVideoExportAdGate?
    private var fcpxmlExportPreparedSidecarURL: URL?
    private var fcpxmlExportPreparedDirectoryURL: URL?
    private var lumaPreparedDirectoryURL: URL?
    private var subtitleBoundaryDragSession: SubtitleBoundaryDragSession?
    private var subtitleSegmentMoveSession: SubtitleSegmentMoveSession?
    private var subtitleSelectionMoveSession: SubtitleSelectionMoveSession?
    private var lastPlaybackActiveSubtitleID: UUID?
    private let playbackController = VideoPlaybackUXController()
    private let waveformLoader: @MainActor @Sendable (WaveformAsyncLoadRequest) -> Task<WaveformAsyncLoadResult, Never>
    private let speechRegionLoader: @MainActor @Sendable (WaveformSpeechRegionLoadRequest) -> Task<WaveformSpeechRegionLoadResult, Never>
    private let speechRegionAssetLoader: @MainActor @Sendable (WaveformSpeechRegionAssetLoadRequest) -> Task<WaveformSpeechRegionLoadResult, Never>
    private let playbackResourceSampler: @MainActor @Sendable () -> PlaybackResourceSample
    private let removeAdsProductLoader: @Sendable () -> Task<RemoveAdsStoreKitProductLoadResult, Never>
    private let removeAdsEntitlementPurchaser: @Sendable () -> Task<RemoveAdsStoreKitResult, Never>
    private let removeAdsEntitlementRestorer: @Sendable () -> Task<RemoveAdsStoreKitResult, Never>
    private let removeAdsPurchaseRestorer: @Sendable () -> Task<RemoveAdsStoreKitResult, Never>
    private let removeAdsTransactionUpdates: @Sendable () -> AsyncStream<RemoveAdsStoreKitResult>
    private let adMobAdServing: any AdMobAdServing
    private let launchInterstitialPresentationOverride: Bool?
    private let recentProjectStore: RecentProjectStore
    private let companionFolderAccessStore: CompanionFolderAccessStore
    private let editorInterfaceSettingsStore: EditorInterfaceSettingsStore
    private let editorInterfaceUserSettingsStore: EditorInterfaceUserSettingsStore
    private let subtitleStyleUserSettingsStore: SubtitleStyleUserSettingsStore
    private let subtitleAutosaveBackupStore: SubtitleAutosaveBackupStore
    private let subtitleAutosaveDebounceInterval: TimeInterval
    private let subtitleAutosaveRecoveryEnabled: Bool
    private let voiceSegmentSpeechTranscriber: any VoiceSegmentSpeechTranscribing
    private let voiceInputLiveVADCapturer: any VoiceInputLiveVADCapturing
    private let automationLogger: @MainActor (String, [String: AutomationLogValue]) -> Void
    private let appEnvironment: AppEnvironment
    private let productManager: ProductManager
    private let monetizationManager: MonetizationManager
    private var baseMonetizationState: MonetizationState
    private var waveformLoadTask: Task<WaveformAsyncLoadResult, Never>?
    private var deferredWaveformStartTask: Task<Void, Never>?
    private var waveformSpeechRegionSession = WaveformSpeechRegionLoadSession()
    private var metadataLoadTask: Task<Void, Never>?
    private var launchInterstitialTask: Task<Void, Never>?
    private var playbackPerformanceMonitor = PlaybackPerformanceMonitor()
    private var waveformSeekCoalescer = TimelineScrubSeekCoalescer()
    private var timelineNavigationSeekCoalescer = TimelineScrubSeekCoalescer()
    private var activeTimelineScrubPreviewFrame: Int?
    private var photoLibraryVideoLoadRequestID = UUID()
    private var removeAdsEntitlementRestoreTask: Task<Void, Never>?
    private var removeAdsTransactionUpdatesTask: Task<Void, Never>?
    private var premiumProductLoadTask: Task<Void, Never>?
    private var activeImportSecurityScopedURLs: [URL] = []
    private var activeCompanionFolderAccesses: [ResolvedCompanionFolderAccess] = []
    private var importAccessBridgeURLByFileKey: [String: URL] = [:]
    private var importPickerMode: ImportPickerMode = .files
    private var companionImportSession = CompanionImportSession()
    private var didRequestRemoveAdsEntitlementRestore = false
    private var didStartRemoveAdsTransactionUpdates = false
    private var didRequestLaunchInterstitial = false
    private var didResolveLaunchInterstitialOrdering = false
    private var didLoadPremiumProduct = false
    private var didForceSRTExportAdGate = false
    private var didForceSRTExportAdAction = false
    private var didForceVideoWithSubtitlesExport = false
    private var didForceFCPXMLExport = false
    private var didForceSeekToFirstSubtitle = false
    private var voiceInputSpeechSessionStartUptime: TimeInterval?
    private var voiceInputSpeechLastMeterUpdateUptime: TimeInterval?
    private var selectedSubtitleLoopSegmentID: UUID?
    private var selectedSubtitleLoopTimeRange: ClosedRange<TimeInterval>?
    private var timelineCache: TimelineCache?
    private var dismissedSubtitleImportRepairFingerprint: Int?
    private var needsPostMetadataImportedSubtitleNormalization = false
    private var subtitleAutosaveTask: Task<Void, Never>?
    private var subtitleVideoExportTask: Task<Void, Never>?
    private var didCheckSubtitleAutosaveRecovery = false
    private var pendingSubtitleAutosaveRecoverySnapshot: SubtitleAutosaveBackupSnapshot?
    private var subtitleAutosaveRecoveryContextOverride: SubtitleAutosaveBackupContext?
    private var subtitleAutosaveRecoverySourceDisplayNameOverride: String?

    init(
        previewMode: Bool = false,
        monetizationState: MonetizationState = .free,
        subtitleStyleSettings: SubtitleStyleSettings = .desktopDefault,
        editorInterfaceSettings: EditorInterfaceSettings? = nil,
        waveformLoader: @escaping @MainActor @Sendable (WaveformAsyncLoadRequest) -> Task<WaveformAsyncLoadResult, Never> = WaveformAsyncLoader.load,
        speechRegionLoader: @escaping @MainActor @Sendable (WaveformSpeechRegionLoadRequest) -> Task<WaveformSpeechRegionLoadResult, Never> = WaveformSpeechRegionAsyncLoader.load,
        speechRegionAssetLoader: @escaping @MainActor @Sendable (WaveformSpeechRegionAssetLoadRequest) -> Task<WaveformSpeechRegionLoadResult, Never> = WaveformSpeechRegionAsyncLoader.load,
        playbackResourceSampler: @escaping @MainActor @Sendable () -> PlaybackResourceSample = PlaybackResourceSampler.sample,
        appEnvironment: AppEnvironment = .current,
        productManager: ProductManager? = nil,
        monetizationManager: MonetizationManager? = nil,
        removeAdsProductLoader: @escaping @Sendable () -> Task<RemoveAdsStoreKitProductLoadResult, Never> = {
            Task {
                await PaymentManager.loadProduct()
            }
        },
        removeAdsEntitlementPurchaser: @escaping @Sendable () -> Task<RemoveAdsStoreKitResult, Never> = {
            Task {
                await PaymentManager.purchase()
            }
        },
        removeAdsEntitlementRestorer: @escaping @Sendable () -> Task<RemoveAdsStoreKitResult, Never> = {
            Task {
                await PaymentManager.restoreCurrentEntitlement()
            }
        },
        removeAdsPurchaseRestorer: @escaping @Sendable () -> Task<RemoveAdsStoreKitResult, Never> = {
            Task {
                await PaymentManager.restorePurchase()
            }
        },
        removeAdsTransactionUpdates: @escaping @Sendable () -> AsyncStream<RemoveAdsStoreKitResult> = {
            PaymentManager.transactionUpdates()
        },
        adMobAdServing: any AdMobAdServing = ContentViewModel.defaultAdMobAdServing(),
        launchInterstitialPresentationOverride: Bool? = nil,
        recentProjectStore: RecentProjectStore? = nil,
        companionFolderAccessStore: CompanionFolderAccessStore? = nil,
        editorInterfaceSettingsStore: EditorInterfaceSettingsStore? = nil,
        editorInterfaceUserSettingsStore: EditorInterfaceUserSettingsStore? = nil,
        subtitleStyleUserSettingsStore: SubtitleStyleUserSettingsStore? = nil,
        subtitleAutosaveBackupStore: SubtitleAutosaveBackupStore = SubtitleAutosaveBackupStore(),
        subtitleAutosaveDebounceInterval: TimeInterval = 30,
        subtitleAutosaveRecoveryEnabled: Bool? = nil,
        voiceSegmentSpeechTranscriber: (any VoiceSegmentSpeechTranscribing)? = nil,
        voiceInputLiveVADCapturer: (any VoiceInputLiveVADCapturing)? = nil,
        automationLogger: @escaping @MainActor (String, [String: AutomationLogValue]) -> Void = { event, fields in
            AutomationLogger.shared.log(event, fields: fields)
        }
    ) {
        let resolvedRecentProjectStore = recentProjectStore ?? RecentProjectStore()
        let resolvedCompanionFolderAccessStore = companionFolderAccessStore ?? CompanionFolderAccessStore()
        let resolvedEditorInterfaceSettingsStore = editorInterfaceSettingsStore ?? EditorInterfaceSettingsStore()
        let resolvedEditorInterfaceUserSettingsStore = editorInterfaceUserSettingsStore ?? EditorInterfaceUserSettingsStore()
        let resolvedSubtitleStyleUserSettingsStore = subtitleStyleUserSettingsStore ?? SubtitleStyleUserSettingsStore()
        _ = CustomFontLibraryCatalog.registeredSnapshot(forceReload: true)
        let initialSubtitleStyleSettings = Self.initialSubtitleStyleSettings(
            defaultSettings: subtitleStyleSettings,
            using: resolvedSubtitleStyleUserSettingsStore,
            shouldLoadFromStore: subtitleStyleUserSettingsStore != nil
                || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil
        )
        let resolvedProductManager = productManager ?? ProductManager(appEnvironment: appEnvironment)
        let resolvedMonetizationManager = monetizationManager ?? MonetizationManager(appEnvironment: appEnvironment)
        let resolvedMonetizationState = resolvedMonetizationManager.resolvedState(from: monetizationState)
        self.previewMode = previewMode
        self.subtitles = previewMode ? SubtitleSegment.examples : []
        self.unsavedSubtitleChanges = .empty
        self.savedSubtitleBaseline = SubtitleSavedChangeBaseline(previewMode ? SubtitleSegment.examples : [])
        self.statusMessage = previewMode ? AppUIStrings.previewStatusMessage : AppUIStrings.defaultStatusMessage
        self.videoState = previewMode ? .preview : .empty
        self.waveformPeaks = previewMode ? Self.previewWaveformPeaks : []
        self.srtExportFilename = SRTExport.defaultFilename(for: nil)
        self.baseMonetizationState = monetizationState
        self.monetizationState = resolvedMonetizationState
        self.featureAccessSnapshot = FeatureAccessResolver.snapshot(
            productManager: resolvedProductManager,
            monetizationState: resolvedMonetizationState
        )
        self.internalBuildConfiguration = appEnvironment.isInternalBuild
            ? InternalBuildConfiguration(
                productSurfaceMode: resolvedProductManager.surfaceMode,
                accessMode: resolvedMonetizationManager.accessMode
            )
            : nil
        self.premiumProductPresentation = .unavailable
        self.subtitleStyleSettings = initialSubtitleStyleSettings
        self.savedSubtitleStyleBaseline = initialSubtitleStyleSettings
        let storedEditorInterfaceSettings = editorInterfaceSettings
            ?? Self.initialEditorInterfaceSettings(using: resolvedEditorInterfaceSettingsStore)
        let shouldLoadEditorInterfaceUserSettings = editorInterfaceUserSettingsStore != nil
            || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil
        let initialEditorInterfaceSettings = Self.initialEditorInterfaceUserSettings(
            defaultSettings: storedEditorInterfaceSettings,
            using: resolvedEditorInterfaceUserSettingsStore,
            shouldLoadFromStore: shouldLoadEditorInterfaceUserSettings
        )
        self.editorInterfaceSettings = initialEditorInterfaceSettings
        if initialEditorInterfaceSettings != storedEditorInterfaceSettings {
            resolvedEditorInterfaceSettingsStore.save(initialEditorInterfaceSettings)
        }
        let initialWaveformCache = previewMode
            ? WaveformLowResolutionCache.build(
                peaks: Self.previewWaveformPeaks,
                duration: VideoPresentationState.preview.duration,
                fps: VideoPresentationState.preview.fps,
                sourceID: VideoPresentationState.preview.sourceName
            )
            : .empty
        self.waveformCache = initialWaveformCache
        self.waveformLoadState = previewMode
            ? .loaded(
                requestID: Self.previewWaveformRequestID,
                peakCount: Self.previewWaveformPeaks.count,
                cacheLevelCount: initialWaveformCache.levels.count
            )
            : .idle
        self.waveformSpeechRanges = []
        self.waveformSpeechRegionLoadState = .idle
        self.projectReferenceTracks = []
        self.loadedAISSProjectURL = nil
        self.projectEditableFinalTrackURL = nil
        self.voiceInputSpeechSessionState = nil
        self.voiceInputLiveVADSessionState = nil
        self.voiceScriptState = VoiceScriptAuthoringState()
        self.subtitleAutosaveRecoveryPrompt = nil
        self.subtitleImportRepairPrompt = nil
        self.subtitleSpeakerSavePrompt = nil
        self.temporaryWorkspaceUsage = TaptionTemporaryWorkspace.usage()
        let forcedRecentProjects = Self.forcedRecentProjectsFromEnvironment()
        self.recentProjects = forcedRecentProjects.isEmpty ? resolvedRecentProjectStore.load() : forcedRecentProjects
        self.waveformLoader = waveformLoader
        self.speechRegionLoader = speechRegionLoader
        self.speechRegionAssetLoader = speechRegionAssetLoader
        self.playbackResourceSampler = playbackResourceSampler
        self.removeAdsProductLoader = removeAdsProductLoader
        self.removeAdsEntitlementPurchaser = removeAdsEntitlementPurchaser
        self.removeAdsEntitlementRestorer = removeAdsEntitlementRestorer
        self.removeAdsPurchaseRestorer = removeAdsPurchaseRestorer
        self.removeAdsTransactionUpdates = removeAdsTransactionUpdates
        self.adMobAdServing = adMobAdServing
        self.launchInterstitialPresentationOverride = launchInterstitialPresentationOverride
        self.recentProjectStore = resolvedRecentProjectStore
        self.companionFolderAccessStore = resolvedCompanionFolderAccessStore
        self.editorInterfaceSettingsStore = resolvedEditorInterfaceSettingsStore
        self.editorInterfaceUserSettingsStore = resolvedEditorInterfaceUserSettingsStore
        self.subtitleStyleUserSettingsStore = resolvedSubtitleStyleUserSettingsStore
        self.subtitleAutosaveBackupStore = subtitleAutosaveBackupStore
        self.subtitleAutosaveDebounceInterval = max(0, subtitleAutosaveDebounceInterval)
        self.subtitleAutosaveRecoveryEnabled = subtitleAutosaveRecoveryEnabled
            ?? (ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil)
        self.voiceSegmentSpeechTranscriber = voiceSegmentSpeechTranscriber ?? VoiceSegmentSpeechTranscriberFactory.makeFromEnvironment()
        self.voiceInputLiveVADCapturer = voiceInputLiveVADCapturer ?? VoiceInputLiveVADCapturerFactory.makeFromEnvironment()
        self.automationLogger = automationLogger
        self.appEnvironment = appEnvironment
        self.productManager = resolvedProductManager
        self.monetizationManager = resolvedMonetizationManager

        invalidateTimelineCache()
    }

    deinit {
        subtitleAutosaveTask?.cancel()
        premiumProductLoadTask?.cancel()
        waveformSpeechRegionSession.loadTask?.cancel()
        waveformSpeechRegionSession.deferredStartTask?.cancel()
    }

    private func invalidateTimelineCache() {
        timelineCache = nil
    }

    private func invalidateSubtitleCaches() {
        invalidateTimelineCache()
        scriptEditableSegmentsCache = nil
        subtitleIndexByIDCache = nil
    }

    private static func scriptEditableSegmentsSignature(for subtitles: [SubtitleSegment]) -> Int {
        let editableSubtitles = subtitles.filter { !$0.isGap }
        return timelineSourceFingerprint(for: editableSubtitles)
    }

    private func subtitleIndexByIDCache(for subtitles: [SubtitleSegment]) -> SubtitleIndexByIDCache {
        let signature = Self.timelineSourceFingerprint(for: subtitles)
        if let cache = subtitleIndexByIDCache,
           cache.signature == signature {
            return cache
        }

        var indexByID: [UUID: Int] = [:]
        indexByID.reserveCapacity(subtitles.count)
        for (index, segment) in subtitles.enumerated() {
            indexByID[segment.id] = index
        }
        let cache = SubtitleIndexByIDCache(signature: signature, indexByID: indexByID)
        subtitleIndexByIDCache = cache
        return cache
    }

    private func subtitleIndex(for segmentID: UUID) -> Int? {
        return subtitleIndexByIDCache(for: subtitles).indexByID[segmentID]
    }

    private func subtitle(for segmentID: UUID) -> SubtitleSegment? {
        guard let index = subtitleIndex(for: segmentID) else { return nil }
        return subtitles[index]
    }

    private func editableSubtitle(for segmentID: UUID) -> SubtitleSegment? {
        guard let segment = subtitle(for: segmentID) else { return nil }
        return segment.isGap ? nil : segment
    }

    private func hasEditableSubtitleID(_ segmentID: UUID) -> Bool {
        guard let segment = subtitle(for: segmentID) else { return false }
        return !segment.isGap
    }

    private func hasAnyEditableSegmentID(in segmentIDs: Set<UUID>) -> Bool {
        for segmentID in segmentIDs where hasEditableSubtitleID(segmentID) {
            return true
        }
        return false
    }

    private func prioritizeErrorSegmentsForPanelDisplay(
        _ segments: [SubtitleSegment],
        overlappingSubtitleIDs: Set<UUID>
    ) -> [SubtitleSegment] {
        segments.sorted { lhs, rhs in
            if lhs.start != rhs.start {
                return lhs.start < rhs.start
            }
            if lhs.end != rhs.end {
                return lhs.end < rhs.end
            }
            let lhsHasError = !lhs.isGap && overlappingSubtitleIDs.contains(lhs.id)
            let rhsHasError = !rhs.isGap && overlappingSubtitleIDs.contains(rhs.id)
            if lhsHasError != rhsHasError {
                return lhsHasError && !rhsHasError
            }
            if lhs.index != rhs.index {
                return lhs.index < rhs.index
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    private func displayedSubtitle(for segmentID: UUID) -> SubtitleSegment? {
        let cached = timelineDerivedState()
        guard let index = cached.displayedSubtitleIndexByID[segmentID] else { return nil }
        return cached.displayedSubtitles[index]
    }

    private func scriptEditableSegmentIndex(for segmentID: UUID) -> Int? {
        _ = scriptEditableSegments
        return scriptEditableSegmentsCache?.indexByID[segmentID]
    }

    private static func timelineSourceFingerprint(for subtitles: [SubtitleSegment]) -> Int {
        var hasher = Hasher()
        hasher.combine(subtitles.count)
        for subtitle in subtitles {
            hasher.combine(subtitle.id)
            hasher.combine(subtitle.index)
            hasher.combine(subtitle.start.bitPattern)
            hasher.combine(subtitle.end.bitPattern)
            hasher.combine(subtitle.isGap)
        }
        return hasher.finalize()
    }

    private func timelineSourceSubtitles() -> [SubtitleSegment] {
        subtitles.isEmpty && previewMode ? SubtitleSegment.examples : subtitles
    }

    private var quantizationCorrectionFPS: Double? {
        // 삭제 금지: imported subtitle quantization correction must wait until a real
        // timeline fps is known. Falling back to the empty-state 30fps trims tightly
        // spaced captions too early and visibly cuts imported subtitle boundaries.
        guard videoState.totalFrames > 0 else { return nil }
        return videoState.normalizedFPS
    }

    private func timelineDerivedState() -> TimelineCache {
        let sourceSubtitles = timelineSourceSubtitles()
        let normalizedFPS = canvasVideoState.normalizedFPS
        let fpsSignature = Int((FrameClockSync.normalizeFPS(normalizedFPS) * 1_000).rounded())
        let expectedTotalFrames = max(1, canvasVideoState.totalFrames)
        let signature = TimelineCacheSignature(
            sourceFingerprint: Self.timelineSourceFingerprint(for: sourceSubtitles),
            fpsMilliframe: fpsSignature,
            totalFrames: expectedTotalFrames
        )

        if let cached = timelineCache,
           cached.signature == signature {
            return cached
        }

        let correctedSubtitles = quantizationCorrectionFPS.map {
            SubtitleTimelineRows.correctingQuantizationOverlaps(
                for: sourceSubtitles,
                fps: $0
            )
        } ?? sourceSubtitles
        var displayedSubtitleIndexByID: [UUID: Int] = [:]
        displayedSubtitleIndexByID.reserveCapacity(correctedSubtitles.count)
        for (index, segment) in correctedSubtitles.enumerated() {
            displayedSubtitleIndexByID[segment.id] = index
        }
        let timelineTotalFrames = max(expectedTotalFrames, FrameClockSync.maxUpperFrame(for: correctedSubtitles, fps: normalizedFPS))
        let timelineDurationFrameTime = FrameClockSync.time(for: timelineTotalFrames, fps: normalizedFPS)
        let rows: [SubtitleSegment]
        if correctedSubtitles.isEmpty && canvasVideoState.totalFrames == 0 {
            // 삭제 금지: the empty editor launch state must stay visually empty.
            // Do not synthesize a fake 00:00-00:00.xx silence row before any media/subtitle is loaded.
            rows = []
        } else {
            rows = SubtitleTimelineRows.rows(
                for: correctedSubtitles,
                duration: timelineDurationFrameTime,
                fps: normalizedFPS,
                includeLeading: true,
                includeTrailing: true
            )
        }
        let overlappingIDs = SubtitleTimelineRows.overlappingSegmentIDs(
            for: correctedSubtitles,
            fps: normalizedFPS
        )

        let cache = TimelineCache(
            signature: signature,
            displayedSubtitles: correctedSubtitles,
            displayedSubtitleIndexByID: displayedSubtitleIndexByID,
            timelineTotalFrames: timelineTotalFrames,
            timelineDurationFrameTime: timelineDurationFrameTime,
            editorSubtitles: rows,
            timelineSubtitles: correctedSubtitles.isEmpty ? [] : rows,
            overlappingSubtitleIDs: overlappingIDs
        )

        timelineCache = cache
        return cache
    }

    var displayedSubtitles: [SubtitleSegment] {
        return timelineDerivedState().displayedSubtitles
    }

    var timelineTotalFrames: Int {
        return timelineDerivedState().timelineTotalFrames
    }

    var timelineDurationFrameTime: TimeInterval {
        return timelineDerivedState().timelineDurationFrameTime
    }

    var editorSubtitles: [SubtitleSegment] {
        return timelineDerivedState().editorSubtitles
    }

    var editorPanelSubtitles: [SubtitleSegment] {
        return prioritizeErrorSegmentsForPanelDisplay(
            timelineDerivedState().editorSubtitles,
            overlappingSubtitleIDs: overlappingSubtitleIDs
        )
    }

    var timelineSubtitles: [SubtitleSegment] {
        return timelineDerivedState().timelineSubtitles
    }

    var overlappingSubtitleIDs: Set<UUID> {
        return timelineDerivedState().overlappingSubtitleIDs
    }

    private var editableTimelineTotalFrames: Int {
        max(timelineTotalFrames, videoState.totalFrames)
    }

    var canvasVideoState: VideoPresentationState {
        previewMode && selectedVideoURL == nil && selectedPhotoLibraryVideoIdentifier == nil ? .preview : videoState
    }

    var isVideoLoaded: Bool {
        selectedVideoURL != nil || selectedPhotoLibraryVideoIdentifier != nil
    }

    var isHomeScreen: Bool {
        !previewMode
            && selectedVideoURL == nil
            && selectedPhotoLibraryVideoIdentifier == nil
            && selectedSrtURL == nil
            && loadedAISSProjectURL == nil
            && projectEditableFinalTrackURL == nil
            && player == nil
            && subtitles.isEmpty
            && projectReferenceTracks.isEmpty
            && waveformPeaks.isEmpty
            && waveformLoadState == .idle
            && videoState == .empty
    }

    var activeSubtitleText: String {
        PlaybackSubtitleSync.activeSubtitleText(
            in: displayedSubtitles,
            activeSubtitleID: activeSubtitleID
        )
    }

    var activeSubtitleID: UUID? {
        PlaybackSubtitleSync.resolvedActiveSubtitleID(
            in: displayedSubtitles,
            currentFrame: videoState.currentFrame,
            fps: videoState.fps,
            selectedSubtitleID: selectedSubtitleID,
            isPlaying: isPlaying
        )
    }

    private var voiceScriptRecordingFormat: VoiceSegmentSpeechRecordingFormat {
        switch editorInterfaceSettings.recordingFormat {
        case .m4a:
            return .m4a
        case .wav:
            return .wav
        }
    }

    private var voiceScriptRecordingQuality: VoiceSegmentSpeechRecordingQuality {
        switch editorInterfaceSettings.recordingQuality {
        case .low:
            return .low
        case .standard:
            return .standard
        case .high:
            return .high
        }
    }

    private var effectiveVoiceInputLocaleIdentifier: String? {
        editorInterfaceSettings.voiceInputLocaleIdentifier
    }

    var openFileTypes: [UTType] {
        var result: [UTType] = [.movie, .plainText]
        if let srtType = UTType(filenameExtension: "srt") {
            result.append(srtType)
        }
        if let projectType = UTType(filenameExtension: "aissproj") {
            result.append(projectType)
        }
        return Array(Set(result))
    }

    private var companionAccessFileTypes: [UTType] {
        [.folder]
    }

    var srtExportDocument: SRTExportDocument {
        SRTExportDocument(content: srtExportContent(for: effectiveSRTSaveFormat))
    }

    private var activeSRTSaveURL: URL? {
        projectEditableFinalTrackURL ?? selectedSrtURL
    }

    private var exportedSubtitlesForPersistence: [SubtitleSegment] {
        correctedSubtitlesForCurrentFPS()
            .filter { !$0.isGap }
    }

    private var subtitleMetadataSidecarSnapshot: SubtitleMetadataSidecar? {
        SubtitleMetadataSidecar.snapshot(
            for: exportedSubtitlesForPersistence,
            styleSettings: subtitleStyleSettings
        )
    }

    private var hasUnsavedPersistenceMetadataChanges: Bool {
        !unsavedSubtitleChanges.isEmpty || hasUnsavedSubtitleStyleChanges
    }

    private var subtitleVideoExportLoadedVideoWidth: Int? {
        let width = Int(videoState.resolution.width.rounded())
        return width > 0 ? width : nil
    }

    private var subtitleVideoExportSourceDisplayName: String? {
        if let selectedVideoURL {
            return selectedVideoURL.lastPathComponent
        }
        let sourceName = videoState.sourceName.trimmingCharacters(in: .whitespacesAndNewlines)
        return sourceName.isEmpty ? nil : sourceName
    }

    private var burnedSubtitleVideoExportSource: BurnedSubtitleVideoExportSource? {
        if let selectedVideoURL {
            return .fileURL(selectedVideoURL)
        }
        if let selectedPhotoLibraryVideoIdentifier {
            let displayName = subtitleVideoExportSourceDisplayName ?? "Photos Video"
            return .photoLibrary(
                localIdentifier: selectedPhotoLibraryVideoIdentifier,
                displayName: displayName
            )
        }
        return nil
    }

    private var fallbackFinalCutProjectExportVideo: FinalCutProjectExportVideo? {
        guard isVideoLoaded else {
            return nil
        }
        let width = Int(videoState.resolution.width.rounded())
        let height = Int(videoState.resolution.height.rounded())
        let duration = videoState.durationFrameTime
        let fps = videoState.totalFrames > 0 ? videoState.normalizedFPS : 30
        let resolvedWidth = width > 0 ? width : 1920
        let resolvedHeight = height > 0 ? height : 1080

        if let selectedVideoURL {
            return FinalCutProjectExportVideo(
                fileURL: selectedVideoURL,
                displayName: subtitleVideoExportSourceDisplayName,
                duration: duration,
                fps: fps,
                width: resolvedWidth,
                height: resolvedHeight,
                sourceTimecode: videoState.sourceTimecode
            )
        }

        return FinalCutProjectExportVideo(
            displayName: subtitleVideoExportSourceDisplayName ?? "taption Video",
            duration: duration,
            fps: fps,
            width: resolvedWidth,
            height: resolvedHeight,
            sourceTimecode: videoState.sourceTimecode
        )
    }

    private func resolveFinalCutProjectExportVideo() async -> FinalCutProjectExportVideo? {
        guard let fallbackVideo = fallbackFinalCutProjectExportVideo else {
            return nil
        }
        guard let selectedVideoURL = fallbackVideo.fileURL else {
            return fallbackVideo
        }

        return await FinalCutProjectExport.resolvedVideo(
            fileURL: selectedVideoURL,
            displayName: subtitleVideoExportSourceDisplayName,
            fallbackDuration: fallbackVideo.duration,
            fallbackFPS: fallbackVideo.fps,
            fallbackWidth: fallbackVideo.width,
            fallbackHeight: fallbackVideo.height,
            fallbackSourceTimecode: fallbackVideo.sourceTimecode
        )
    }

    private var subtitleVideoExportBaseName: String {
        let candidates: [String] = [
            selectedVideoURL?.deletingPathExtension().lastPathComponent ?? "",
            videoState.sourceName.isEmpty
                ? ""
                : URL(fileURLWithPath: videoState.sourceName).deletingPathExtension().lastPathComponent,
            selectedSrtURL?.deletingPathExtension().lastPathComponent ?? "",
            projectEditableFinalTrackURL?.deletingPathExtension().lastPathComponent ?? "",
            loadedAISSProjectURL?.deletingPathExtension().lastPathComponent ?? "",
            "subtitle_video"
        ]
        for candidate in candidates {
            let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return trimmed
            }
        }
        return "subtitle_video"
    }

    private var activeSRTSaveFilename: String {
        let filename = activeSRTSaveURL?.lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return filename.isEmpty ? AppUIStrings.exportAdGateCurrentFileFallback : filename
    }

    private var effectiveSRTSaveFormat: SRTSpeakerColorMode {
        pendingSRTSaveFormat ?? configuredSRTSaveFormat
    }

    private var configuredSRTSaveFormat: SRTSpeakerColorMode {
        switch editorInterfaceSettings.subtitleSaveFormat {
        case .plain:
            return .plain
        case .speakerColorTags:
            return .speakerColorTags
        }
    }

    private var hasSpeakerAssignedSubtitles: Bool {
        correctedSubtitlesForCurrentFPS().contains { segment in
            if SpeakerPresentation.normalizedID(segment.speaker) != nil {
                return true
            }
            return segment.speakerLineAssignments?.contains(where: {
                SpeakerPresentation.normalizedID($0) != nil
            }) == true
        }
    }

    private var canUseSpeakerColorTaggedSRT: Bool {
        monetizationState.removesAds
    }

    private func srtExportContent(for saveFormat: SRTSpeakerColorMode) -> String {
        SRTExport.contents(
            for: correctedSubtitlesForCurrentFPS(),
            speakerColorMode: saveFormat,
            styleSettings: subtitleStyleSettings.normalized
        )
    }

    private var voiceScriptSaveBaseName: String {
        let candidates: [String] = [
            selectedVideoURL?.deletingPathExtension().lastPathComponent ?? "",
            selectedSrtURL?.deletingPathExtension().lastPathComponent ?? "",
            projectEditableFinalTrackURL?.deletingPathExtension().lastPathComponent ?? "",
            "voice"
        ]
        for candidate in candidates {
            let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return trimmed
            }
        }
        return "voice"
    }

    private var subtitleAutosaveDisplayStem: String {
        let candidates: [String] = [
            loadedAISSProjectURL?.deletingPathExtension().lastPathComponent ?? "",
            projectEditableFinalTrackURL?.deletingPathExtension().lastPathComponent ?? "",
            selectedSrtURL?.deletingPathExtension().lastPathComponent ?? "",
            selectedVideoURL?.deletingPathExtension().lastPathComponent ?? "",
            videoState.sourceName.isEmpty ? "" : URL(fileURLWithPath: videoState.sourceName).deletingPathExtension().lastPathComponent,
            "untitled"
        ]
        for candidate in candidates {
            let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return trimmed
            }
        }
        return "untitled"
    }

    private var subtitleAutosaveSourceDisplayName: String {
        if let override = subtitleAutosaveRecoverySourceDisplayNameOverride {
            return override
        }
        if let projectURL = loadedAISSProjectURL {
            return projectURL.lastPathComponent
        }
        if let srtURL = activeSRTSaveURL {
            return srtURL.lastPathComponent
        }
        if let videoURL = selectedVideoURL {
            return videoURL.lastPathComponent
        }
        if !videoState.sourceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return videoState.sourceName
        }
        return "Untitled subtitles"
    }

    private var subtitleAutosaveContext: SubtitleAutosaveBackupContext {
        if let override = subtitleAutosaveRecoveryContextOverride {
            return override
        }
        let photoLibraryIdentity = selectedPhotoLibraryVideoIdentifier.map { "photo_library:\($0)" }
        let rawIdentity = loadedAISSProjectURL?.standardizedFileURL.path
            ?? projectEditableFinalTrackURL?.standardizedFileURL.path
            ?? selectedSrtURL?.standardizedFileURL.path
            ?? selectedVideoURL?.standardizedFileURL.path
            ?? photoLibraryIdentity
            ?? "untitled"
        return SubtitleAutosaveBackupContext(
            displayStem: subtitleAutosaveDisplayStem,
            rawIdentity: rawIdentity
        )
    }

    var purchaseStateLabel: String {
        switch monetizationState.plan {
        case .free:
            return AppUIStrings.purchaseStateFreeTitle
        case .removeAds:
            return AppUIStrings.purchaseStateRemoveAdsTitle
        }
    }

    var srtExportAdDecision: MonetizationAdDecision {
        MonetizationPolicy.decision(for: .srtExport, state: monetizationState)
    }

    var homeBannerAdPresentation: HomeBannerAdPresentation {
        HomeBannerAdPresentation.presentation(for: monetizationState)
    }

    var importPickerAllowedContentTypes: [UTType] {
        switch importPickerMode {
        case .files:
            return openFileTypes
        case .companionFolder:
            return companionAccessFileTypes
        case .lumaProject:
            return LumaProjectExport.supportedImportTypes
        }
    }

    var importPickerAllowsMultipleSelection: Bool {
        importPickerMode == .files
    }

    var isCompanionFolderPickerPresented: Bool {
        isCompanionAccessPickerPresented
    }

    var companionAccessInitialDirectoryURL: URL? {
        companionImportSession.companionAccessInitialDirectoryURL
    }

    func presentFilePicker() {
        clearCompanionFolderImportState(resetImportPickerMode: true)
        isImportPickerPresented = true
    }

    func onAppear() {
        logAutomation("screen_viewed", fields: ["screen": .string("editor")])
        reacquireSelectedFileSecurityScopes()
        reacquireCompanionFolderSecurityScopes()
        loadPremiumProductIfNeeded()
        refreshFeatureAccessSnapshot()
        let environment = ProcessInfo.processInfo.environment
        if let debugOverride = MonetizationState.debugPremiumOverride(
            from: environment
        ) {
            updateMonetizationState(debugOverride)
            scheduleLaunchInterstitialIfNeeded(environment: environment, context: "launch")
        } else if Self.shouldAutoRestoreRemoveAdsEntitlementOnLaunch(environment: environment) {
            startRemoveAdsTransactionUpdatesIfNeeded()
            restoreRemoveAdsEntitlementIfNeeded()
        } else {
            scheduleLaunchInterstitialIfNeeded(environment: environment, context: "launch")
        }
        preloadLocalFixturesIfNeeded()
        requestForcedSRTExportAdGateIfNeeded()
        checkSubtitleAutosaveRecoveryAfterLaunchInterstitialIfReady()
    }

    func dismissSubtitleAutosaveRecoveryPrompt() {
        guard let snapshot = pendingSubtitleAutosaveRecoverySnapshot else {
            subtitleAutosaveRecoveryPrompt = nil
            return
        }

        subtitleAutosaveRecoveryPrompt = nil
        pendingSubtitleAutosaveRecoverySnapshot = nil
        logAutomation(
            "subtitle_autosave_recovery_dismissed",
            fields: [
                "source_display_name": .string(snapshot.metadata.sourceDisplayName),
                "saved_at": .string(Self.autosaveRecoveryTimestamp(snapshot.metadata.savedAt)),
                "status": .string("deferred")
            ]
        )
    }

    func restoreSubtitleAutosaveRecovery() {
        guard let snapshot = pendingSubtitleAutosaveRecoverySnapshot else { return }

        subtitleAutosaveRecoveryPrompt = nil
        pendingSubtitleAutosaveRecoverySnapshot = nil

        let restoredEditableSource = restoreAutosaveLinkedSourceIfPossible(from: snapshot.metadata)
        let restoredSegments = normalizedImportedSubtitles(
            SRTParser.parse(snapshot.srtContent),
            fps: currentImportedSubtitleNormalizationFPS
        )
        let restoredMetadata = snapshot.metadata.subtitleMetadata
        let appliedRecovery = applyLoadedSubtitleMetadataSidecar(
            restoredMetadata,
            to: restoredSegments,
            sourceURL: activeSRTSaveURL,
            context: "autosave_recovery"
        )

        if !restoredEditableSource {
            savedSubtitleBaseline = SubtitleSavedChangeBaseline([])
        }

        subtitles = appliedRecovery.subtitles
        subtitleStyleSettings = appliedRecovery.styleSettings
        subtitleAutosaveRecoveryContextOverride = snapshot.context
        subtitleAutosaveRecoverySourceDisplayNameOverride = snapshot.metadata.sourceDisplayName
        dismissedSubtitleImportRepairFingerprint = nil
        subtitleImportRepairPrompt = nil
        needsPostMetadataImportedSubtitleNormalization = videoState.totalFrames == 0
        applyFrameQuantizationOverlapCorrectionIfNeeded(context: "autosave_recovery")
        autoRepairImportedSubtitleErrorsIfNeeded(context: "autosave_recovery")
        selectedSubtitleID = nil
        lastPlaybackActiveSubtitleID = nil
        selectedSubtitleLoopSegmentID = nil
        selectedSubtitleLoopTimeRange = nil
        isSelectedSubtitleLoopPlaybackActive = false
        voiceScriptState = VoiceScriptAuthoringState()
        voiceInputSpeechSessionStartUptime = nil
        voiceInputSpeechLastMeterUpdateUptime = nil
        resetSubtitleEditHistory()
        refreshSubtitleUnsavedChanges()
        statusMessage = AppUIStrings.subtitleAutosaveRecoveryAppliedMessage
        logAutomation(
            "subtitle_autosave_recovery_restored",
            fields: [
                "source_display_name": .string(snapshot.metadata.sourceDisplayName),
                "saved_at": .string(Self.autosaveRecoveryTimestamp(snapshot.metadata.savedAt)),
                "subtitle_count": .int(snapshot.metadata.subtitleCount),
                "changed_segment_count": .int(snapshot.metadata.changedSegmentCount),
                "restored_editable_source": .bool(restoredEditableSource),
                "restored_video_context": .bool(selectedVideoURL != nil),
                "status": .string("ok")
            ]
        )
    }

    private func checkSubtitleAutosaveRecoveryIfNeeded() {
        guard !didCheckSubtitleAutosaveRecovery,
              subtitleAutosaveRecoveryEnabled,
              !previewMode else {
            return
        }
        didCheckSubtitleAutosaveRecovery = true

        guard isHomeScreen,
              subtitles.isEmpty,
              selectedVideoURL == nil,
              selectedSrtURL == nil,
              loadedAISSProjectURL == nil,
              projectEditableFinalTrackURL == nil else {
            return
        }

        do {
            guard let snapshot = try subtitleAutosaveBackupStore.latestBackup() else {
                return
            }
            pendingSubtitleAutosaveRecoverySnapshot = snapshot
            subtitleAutosaveRecoveryPrompt = SubtitleAutosaveRecoveryPromptState(
                sourceDisplayName: snapshot.metadata.sourceDisplayName,
                savedAtDisplayText: Self.autosaveRecoveryTimestamp(snapshot.metadata.savedAt),
                subtitleCount: snapshot.metadata.subtitleCount,
                changedSegmentCount: snapshot.metadata.changedSegmentCount
            )
            logAutomation(
                "subtitle_autosave_recovery_prompted",
                fields: [
                    "source_display_name": .string(snapshot.metadata.sourceDisplayName),
                    "saved_at": .string(Self.autosaveRecoveryTimestamp(snapshot.metadata.savedAt)),
                    "subtitle_count": .int(snapshot.metadata.subtitleCount),
                    "changed_segment_count": .int(snapshot.metadata.changedSegmentCount),
                    "status": .string("ok")
                ]
            )
        } catch {
            logAutomation(
                "subtitle_autosave_recovery_lookup_failed",
                fields: [
                    "status": .string("error"),
                    "reason": .string(error.localizedDescription)
                ]
            )
        }
    }

    private func restoreAutosaveLinkedSourceIfPossible(
        from metadata: SubtitleAutosaveBackupMetadata
    ) -> Bool {
        var restoredEditableSource = false

        if let projectPath = metadata.projectPath {
            restoredEditableSource = restoreAutosaveProjectIfPossible(projectPath)
        }

        if !restoredEditableSource,
           let subtitlePath = metadata.subtitlePath {
            let subtitleURL = URL(fileURLWithPath: subtitlePath)
            if FileManager.default.fileExists(atPath: subtitleURL.path) {
                restoredEditableSource = loadSrt(
                    from: subtitleURL,
                    allowCompanionFolderFallback: false
                )
            }
        }

        if selectedVideoURL == nil,
           let videoPath = metadata.videoPath {
            let videoURL = URL(fileURLWithPath: videoPath)
            if FileManager.default.fileExists(atPath: videoURL.path) {
                loadVideo(from: videoURL)
            }
        }

        return restoredEditableSource
    }

    private func restoreAutosaveProjectIfPossible(_ projectPath: String) -> Bool {
        let normalizedProjectPath = Self.securityScopeKey(forPath: projectPath)

        if let entry = recentProjects.first(where: {
            Self.securityScopeKey(forPath: $0.path) == normalizedProjectPath
        }) {
            openRecentProject(entry)
            if Self.securityScopeKey(for: loadedAISSProjectURL ?? URL(fileURLWithPath: "/")) == normalizedProjectPath {
                return true
            }
        }

        let projectURL = URL(fileURLWithPath: projectPath)
        guard FileManager.default.fileExists(atPath: projectURL.path) else {
            return false
        }

        loadAISSProject(from: projectURL)
        return Self.securityScopeKey(for: loadedAISSProjectURL ?? URL(fileURLWithPath: "/")) == normalizedProjectPath
    }

    private func clearSubtitleAutosaveRecoveryOverride() {
        subtitleAutosaveRecoveryContextOverride = nil
        subtitleAutosaveRecoverySourceDisplayNameOverride = nil
    }

    private static func autosaveRecoveryTimestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.string(from: date)
    }

    func handleImportPickerResult(_ result: Result<[URL], Error>) {
        let activeMode = importPickerMode
        isImportPickerPresented = false
        switch activeMode {
        case .files:
            handleImportResult(result)
        case .companionFolder:
            handleCompanionFolderImportResult(result)
        case .lumaProject:
            handleLumaProjectPickerResult(result)
        }
    }

    func handleImportResult(_ result: Result<[URL], Error>) {
        importPickerMode = .files
        isCompanionAccessPickerPresented = false
        companionImportSession.invalidatePickerRequest()
        switch result {
        case .success(let urls):
            companionImportSession.clear()
            isImportPickerPresented = false
            replaceActiveImportSecurityScopes(with: urls)
            persistGrantedCompanionFolders(for: urls)
            reacquireCompanionFolderSecurityScopes()
            let resolution = PairedFileResolver.expandedImportResolution(
                for: urls,
                startsSecurityScopedAccess: true,
                allowsFileCoordination: false
            )
            importAccessBridgeURLByFileKey = resolution.accessBridgeURLByFileKey
            let expandedURLs = resolution.urls
            addActiveImportSecurityScopes(for: expandedURLs)
            persistGrantedCompanionFolders(for: expandedURLs)
            logAutomation(
                "file_open_completed",
                fields: [
                    "selected_count": .int(urls.count),
                    "resolved_count": .int(expandedURLs.count),
                    "security_scope_count": .int(activeImportSecurityScopedURLs.count),
                    "selected_files": .string(Self.fileListDescription(urls)),
                    "resolved_files": .string(Self.fileListDescription(expandedURLs)),
                    "security_scope_files": .string(Self.fileListDescription(activeImportSecurityScopedURLs))
                ]
            )
            handleImportedFiles(expandedURLs)
        case .failure(let error):
            clearCompanionFolderImportState()
            statusMessage = AppUIStrings.fileOpenFailed(error.localizedDescription)
            logAutomation(
                "file_open_failed",
                fields: [
                    "status": .string("error"),
                    "reason": .string(error.localizedDescription)
                ]
            )
        }
    }

    func handleCompanionFolderImportResult(_ result: Result<[URL], Error>) {
        isImportPickerPresented = false
        isCompanionAccessPickerPresented = false
        companionImportSession.invalidatePickerRequest()
        guard let pendingImport = companionImportSession.pendingImport else { return }

        switch result {
        case .success(let urls):
            guard let accessURL = urls.first else {
                companionImportSession.clear()
                statusMessage = AppUIStrings.matchingSubtitleFolderAccessCancelledMessage
                logAutomation(
                    "companion_folder_access_cancelled",
                    fields: [
                        "subtitle_filename": .string(AutomationLogger.pathTail(pendingImport.subtitleURL)),
                        "status": .string("cancelled")
                    ]
                )
                return
            }

            addActiveImportSecurityScopes(for: [accessURL])
            persistGrantedCompanionFolders(for: [accessURL])
            reacquireCompanionFolderSecurityScopes()

            let preferredFolderPath = Self.directoryURL(from: accessURL)?.standardizedFileURL.path ??
                accessURL.deletingLastPathComponent().standardizedFileURL.path
            let directSubtitleURL = matchingPendingSubtitleAccessURL(
                accessURL,
                pendingImport: pendingImport
            )
            let resolvedSubtitleURL = directSubtitleURL ?? companionFolderCandidateURL(
                for: pendingImport.subtitleURL,
                preferredFolderPath: preferredFolderPath
            )

            guard let resolvedSubtitleURL else {
                companionImportSession.clear()
                statusMessage = AppUIStrings.matchingSubtitleNotFoundInFolderMessage(
                    pendingImport.subtitleURL.lastPathComponent
                )
                logAutomation(
                    "companion_folder_access_not_found",
                    fields: [
                        "subtitle_filename": .string(AutomationLogger.pathTail(pendingImport.subtitleURL)),
                        "folder_name": .string(AutomationLogger.pathTail(accessURL)),
                        "status": .string("missing")
                    ]
                )
                return
            }

            importAccessBridgeURLByFileKey[PairedFileResolver.normalizedFileKey(for: resolvedSubtitleURL)] = pendingImport.bridgeURL
            companionImportSession.clear()
            logAutomation(
                "companion_folder_access_granted",
                fields: [
                    "subtitle_filename": .string(AutomationLogger.pathTail(resolvedSubtitleURL)),
                    "bridge_filename": .string(AutomationLogger.pathTail(pendingImport.bridgeURL)),
                    "folder_name": .string(AutomationLogger.pathTail(accessURL)),
                    "access_kind": .string(directSubtitleURL == nil ? "folder" : "subtitle"),
                    "status": .string("ok")
                ]
            )
            if loadSrt(from: resolvedSubtitleURL, allowCompanionFolderFallback: false),
               let selectedVideoURL,
               baseName(for: selectedVideoURL) == baseName(for: resolvedSubtitleURL) {
                statusMessage = AppUIStrings.pairedFilesMessage(1)
            }
        case .failure(let error):
            companionImportSession.clear()
            let nsError = error as NSError
            if nsError.domain == NSCocoaErrorDomain,
               nsError.code == CocoaError.userCancelled.rawValue {
                statusMessage = AppUIStrings.matchingSubtitleFolderAccessCancelledMessage
                logAutomation(
                    "companion_folder_access_cancelled",
                    fields: [
                        "subtitle_filename": .string(AutomationLogger.pathTail(pendingImport.subtitleURL)),
                        "status": .string("cancelled")
                    ]
                )
                return
            }

            statusMessage = AppUIStrings.matchingSubtitleFolderAccessFailed(error.localizedDescription)
            logAutomation(
                "companion_folder_access_failed",
                fields: [
                    "subtitle_filename": .string(AutomationLogger.pathTail(pendingImport.subtitleURL)),
                    "status": .string("error"),
                    "reason": .string(error.localizedDescription)
                ]
            )
        }
    }

    func handlePhotoLibraryVideoSelection(localIdentifier: String?) async {
        let requestID = UUID()
        photoLibraryVideoLoadRequestID = requestID
        statusMessage = AppUIStrings.photoVideoOpeningMessage
        logAutomation(
            "photo_video_open_requested",
            fields: [
                "source": .string("photo_library"),
                "has_identifier": .bool(localIdentifier?.isEmpty == false),
                "status": .string("requested")
            ]
        )

        do {
            let video = try await PhotoLibraryVideoPlaybackPipeline.load(localIdentifier: localIdentifier)
            guard photoLibraryVideoLoadRequestID == requestID else { return }
            loadPhotoLibraryVideo(video)
        } catch {
            guard photoLibraryVideoLoadRequestID == requestID else { return }
            handlePhotoLibraryVideoOpenFailure(error)
        }
    }

    func preparePhotoLibraryVideoImport() async -> Bool {
        do {
            try await PhotoLibraryVideoPlaybackPipeline.ensureReadAccess()
            return true
        } catch {
            handlePhotoLibraryVideoOpenFailure(error)
            return false
        }
    }

    func handlePhotoLibraryVideoOpenFailure(_ error: Error) {
        statusMessage = AppUIStrings.photoVideoOpenFailed(error.localizedDescription)
        logAutomation(
            "photo_video_open_failed",
            fields: [
                "source": .string("photo_library"),
                "status": .string("error"),
                "reason": .string(error.localizedDescription)
            ]
        )
    }

    func handleImportedFiles(_ urls: [URL]) {
        let importBatch = importedFileBatch(from: urls)
        applyImportedProjects(importBatch.projectURLs)

        guard !shouldIgnoreImportedFileBatch(importBatch, selectedCount: urls.count) else {
            return
        }

        let batchSummary = applyImportedFileBatch(
            importBatch,
            pendingCompanionSubtitleFilename: companionImportSession.pendingImport?.subtitleURL.lastPathComponent
        )
        reportImportedFileBatchResult(batchSummary)
    }

    private func applyImportedProjects(_ projectURLs: [URL]) {
        guard !projectURLs.isEmpty else { return }
        projectURLs.forEach { loadAISSProject(from: $0) }
    }

    private func shouldIgnoreImportedFileBatch(
        _ importBatch: ImportedFileBatch,
        selectedCount: Int
    ) -> Bool {
        guard importBatch.isUnsupportedImport || importBatch.isProjectOnlyImport else {
            return false
        }
        guard !importBatch.isProjectOnlyImport else {
            return true
        }

        statusMessage = AppUIStrings.unsupportedFilesMessage
        logAutomation(
            "file_open_ignored",
            fields: [
                "status": .string("unsupported"),
                "selected_count": .int(selectedCount)
            ]
        )
        return true
    }

    private struct ImportedVideoSubtitlePair {
        let videoURL: URL
        let subtitleURL: URL
    }

    private struct ImportedFileBatch {
        let projectURLs: [URL]
        let videos: [URL]
        let srts: [URL]
        let textDocuments: [URL]
        let pairedVideoSubtitles: [ImportedVideoSubtitlePair]
        let standaloneVideos: [URL]
        let standaloneSubtitles: [URL]

        var videoCount: Int { videos.count }
        var srtCount: Int { srts.count }
        var textCount: Int { textDocuments.count }
        var projectCount: Int { projectURLs.count }
        var pairCount: Int { pairedVideoSubtitles.count }
        var hasMediaOrTextImports: Bool {
            !videos.isEmpty || !srts.isEmpty || !textDocuments.isEmpty
        }
        var isProjectOnlyImport: Bool {
            projectCount > 0 && !hasMediaOrTextImports
        }
        var isUnsupportedImport: Bool {
            projectCount == 0 && !hasMediaOrTextImports
        }
    }

    private func importedFileBatch(from urls: [URL]) -> ImportedFileBatch {
        let projectURLs = urls.filter(PairedFileResolver.isAISSProjectFile)
        let remainingURLs = urls.filter { !PairedFileResolver.isAISSProjectFile($0) }
        let videos = remainingURLs.filter(PairedFileResolver.isVideoFile)
        let srts = remainingURLs.filter(PairedFileResolver.isSRTFile)
        let textDocuments = remainingURLs.filter(PairedFileResolver.isPlainTextFile)

        let videoGroups = Dictionary(grouping: videos, by: PairedFileResolver.companionGroupKey)
        let srtGroups = Dictionary(grouping: srts, by: PairedFileResolver.companionGroupKey)
        let pairedNames = Set(videoGroups.keys).intersection(srtGroups.keys)
        let pairedVideoSubtitles: [ImportedVideoSubtitlePair] = pairedNames.sorted().compactMap { name in
            guard let videoURL = videoGroups[name]?.last,
                  let subtitleURL = srtGroups[name]?.last else {
                return nil
            }
            return ImportedVideoSubtitlePair(videoURL: videoURL, subtitleURL: subtitleURL)
        }

        return ImportedFileBatch(
            projectURLs: projectURLs,
            videos: videos,
            srts: srts,
            textDocuments: textDocuments,
            pairedVideoSubtitles: pairedVideoSubtitles,
            standaloneVideos: videos.filter {
                !pairedNames.contains(PairedFileResolver.companionGroupKey(for: $0))
            },
            standaloneSubtitles: srts.filter {
                !pairedNames.contains(PairedFileResolver.companionGroupKey(for: $0))
            }
        )
    }

    private func applyImportedFileBatch(
        _ importBatch: ImportedFileBatch,
        pendingCompanionSubtitleFilename: String?
    ) -> ImportedFileBatchSummary {
        let loadedPairCount = importBatch.pairedVideoSubtitles.reduce(into: 0) { count, pair in
            if loadPairedVideoAndSubtitle(videoURL: pair.videoURL, subtitleURL: pair.subtitleURL) {
                count += 1
            }
        }
        importBatch.standaloneVideos.forEach { loadVideo(from: $0) }
        importBatch.standaloneSubtitles.forEach { loadSrt(from: $0) }
        importBatch.textDocuments.forEach { loadTextDocument(from: $0) }

        return ImportedFileBatchSummary(
            importBatch: importBatch,
            loadedPairCount: loadedPairCount,
            pendingCompanionSubtitleFilename: pendingCompanionSubtitleFilename
        )
    }

    @discardableResult
    private func loadPairedVideoAndSubtitle(videoURL: URL, subtitleURL: URL) -> Bool {
        let didLoadSubtitle = loadSrt(from: subtitleURL)
        loadVideo(from: videoURL)
        logAutomation(
            "paired_video_subtitle_loaded",
            fields: [
                "video": .string(AutomationLogger.pathTail(videoURL)),
                "subtitle": .string(AutomationLogger.pathTail(subtitleURL)),
                "status": .string(didLoadSubtitle ? "ok" : "subtitle_failed")
            ]
        )
        return didLoadSubtitle
    }

    private struct ImportedFileBatchSummary {
        let videoCount: Int
        let srtCount: Int
        let textCount: Int
        let projectCount: Int
        let pairCount: Int
        let statusMessage: String
        var automationFields: [String: AutomationLogValue] {
            [
                "video_count": .int(videoCount),
                "srt_count": .int(srtCount),
                "text_count": .int(textCount),
                "project_count": .int(projectCount),
                "pair_count": .int(pairCount)
            ]
        }

        init(
            importBatch: ImportedFileBatch,
            loadedPairCount: Int,
            pendingCompanionSubtitleFilename: String?
        ) {
            videoCount = importBatch.videoCount
            srtCount = importBatch.srtCount
            textCount = importBatch.textCount
            projectCount = importBatch.projectCount
            pairCount = loadedPairCount

            if let pendingCompanionSubtitleFilename {
                statusMessage = AppUIStrings.matchingSubtitleFolderAccessMessage(
                    pendingCompanionSubtitleFilename
                )
            } else if pairCount > 0 {
                statusMessage = AppUIStrings.pairedFilesMessage(pairCount)
            } else if videoCount > 0 && srtCount > 0 && textCount > 0 {
                statusMessage = AppUIStrings.loadedVideoSrtAndTextMessage(
                    videoCount: videoCount,
                    srtCount: srtCount,
                    textCount: textCount
                )
            } else if videoCount > 0 && textCount > 0 {
                statusMessage = AppUIStrings.loadedVideoAndTextMessage(
                    videoCount: videoCount,
                    textCount: textCount
                )
            } else if srtCount > 0 && textCount > 0 {
                statusMessage = AppUIStrings.loadedSrtAndTextMessage(
                    srtCount: srtCount,
                    textCount: textCount
                )
            } else if videoCount > 0 && srtCount > 0 {
                statusMessage = AppUIStrings.loadedVideoAndSrtMessage(
                    videoCount: videoCount,
                    srtCount: srtCount
                )
            } else if videoCount > 0 {
                statusMessage = AppUIStrings.loadedVideoMessage(videoCount)
            } else if textCount > 0 {
                statusMessage = AppUIStrings.loadedTextMessage(textCount)
            } else {
                statusMessage = AppUIStrings.loadedSrtMessage(srtCount)
            }
        }
    }

    private func reportImportedFileBatchResult(_ batchSummary: ImportedFileBatchSummary) {
        statusMessage = batchSummary.statusMessage

        logAutomation(
            "import_batch_loaded",
            fields: batchSummary.automationFields
        )
    }

    func loadAISSProject(from url: URL) {
        flushAutosaveBackupIfNeeded(reason: SubtitleAutosaveTrigger.importReplace.rawValue)
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }

        do {
            let result = try AISSProjectEditableTrackLoader.loadEditableFinalTrack(from: url)
            let mapped = result.mappedFields
            let finalSubtitles = normalizedImportedSubtitles(
                result.subtitles,
                fps: currentImportedSubtitleNormalizationFPS
            )
            let loadedSidecar = loadSubtitleMetadataSidecarIfPresent(
                alongside: result.trackURL,
                context: "project_load"
            )
            let appliedProjectMetadata = applyLoadedSubtitleMetadataSidecar(
                loadedSidecar,
                to: finalSubtitles,
                sourceURL: result.trackURL,
                context: "project_load"
            )

            if let mediaURL = mapped.mediaAsset?.url,
               FileManager.default.fileExists(atPath: mediaURL.path) {
                loadVideo(from: mediaURL)
            } else {
                applyProjectTimelineMetadata(mapped)
            }

            replaceSelectedSrtURL(with: result.trackURL)
            subtitles = appliedProjectMetadata.subtitles
            subtitleStyleSettings = appliedProjectMetadata.styleSettings
            dismissedSubtitleImportRepairFingerprint = nil
            subtitleImportRepairPrompt = nil
            needsPostMetadataImportedSubtitleNormalization = videoState.totalFrames == 0
            applyFrameQuantizationOverlapCorrectionIfNeeded(context: "project_load")
            autoRepairImportedSubtitleErrorsIfNeeded(context: "project_load")
            projectReferenceTracks = result.referenceTracks
            loadedAISSProjectURL = url
            projectEditableFinalTrackURL = result.trackURL
            reacquireSelectedFileSecurityScopes()
            clearSubtitleAutosaveRecoveryOverride()
            recentProjects = recentProjectStore.recordProject(url: url)
            selectedSubtitleID = nil
            lastPlaybackActiveSubtitleID = nil
            resetSubtitleEditHistory()
            resetSubtitleSaveBaseline()
            let displayTitle = mapped.title.isEmpty ? url.deletingPathExtension().lastPathComponent : mapped.title
            statusMessage = AppUIStrings.projectLoadedMessage(displayTitle, subtitleCount: subtitles.count)
            logAutomation(
                "project_loaded",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "title": .string(mapped.title),
                    "final_srt": .string(AutomationLogger.pathTail(result.trackURL)),
                    "segment_count": .int(subtitles.count),
                    "reference_track_count": .int(mapped.referenceTextTracks.count),
                    "readable_reference_track_count": .int(result.referenceTracks.filter { $0.isReadable }.count),
                    "reference_segment_count": .int(result.referenceTracks.reduce(0) { $0 + $1.preservedSegmentCount }),
                    "total_frames": .int(mapped.totalFrames),
                    "last_playhead_frame": .int(mapped.lastPlayheadFrame),
                    "status": .string("ok")
                ]
            )
            logAutomation(
                "recent_project_recorded",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "recent_count": .int(recentProjects.count),
                    "status": .string("ok")
                ]
            )
        } catch {
            statusMessage = AppUIStrings.projectLoadFailed(error.localizedDescription)
            logAutomation(
                "project_load_failed",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "status": .string("error"),
                    "reason": .string(error.localizedDescription)
                ]
            )
        }
    }

    func openRecentProject(_ entry: RecentProjectEntry) {
        let access = recentProjectStore.resolvedAccess(for: entry)
        defer {
            access.stopAccessingIfNeeded()
        }

        guard FileManager.default.fileExists(atPath: access.url.path) else {
            recentProjects = recentProjectStore.removeProject(id: entry.id)
            statusMessage = AppUIStrings.recentProjectUnavailableMessage
            logAutomation(
                "recent_project_unavailable",
                fields: [
                    "filename": .string(entry.displayName),
                    "recent_count": .int(recentProjects.count),
                    "status": .string("missing")
                ]
            )
            return
        }

        logAutomation(
            "recent_project_opened",
            fields: [
                "filename": .string(entry.displayName),
                "status": .string("requested")
            ]
        )
        loadAISSProject(from: access.url)
    }

    func loadVideo(from url: URL) {
        let asset = Self.previewAsset(for: url)
        let sourceName = url.lastPathComponent
        openLoadedMedia(
            using: LoadedMediaOpenContext(
                sourceName: sourceName,
                asset: asset,
                replaceSelection: { [weak self] in
                    self?.replaceSelectedVideoURL(with: url)
                },
                playerLogContext: LoadedMediaPlayerLogContext(
                    event: "video_loaded",
                    filename: AutomationLogger.pathTail(url),
                    playbackSource: "file_direct"
                ),
                statusMessage: AppUIStrings.videoLoadedMessage(sourceName),
                startWaveform: { [weak self] requestID in
                    self?.scheduleWaveformLoad(from: url, requestID: requestID)
                },
                startSpeechRegions: { [weak self] requestID in
                    self?.scheduleWaveformSpeechRegionLoad(from: url, requestID: requestID)
                }
            )
        )
    }

    func loadPhotoLibraryVideo(_ video: PhotoLibraryVideoPlaybackAsset) {
        openLoadedMedia(
            using: LoadedMediaOpenContext(
                sourceName: video.displayName,
                asset: video.asset,
                replaceSelection: { [weak self] in
                    self?.replaceSelectedPhotoLibraryVideo(with: video.localIdentifier)
                },
                playerLogContext: LoadedMediaPlayerLogContext(
                    event: "photo_video_loaded",
                    filename: video.displayName,
                    playbackSource: "photos_direct",
                    source: "photo_library"
                ),
                statusMessage: AppUIStrings.photoVideoLoadedMessage(video.displayName),
                startWaveform: { [weak self] requestID in
                    self?.scheduleWaveformLoad(
                        from: video.asset,
                        sourceID: video.displayName,
                        cacheKey: "photo-library:\(video.localIdentifier)",
                        requestID: requestID
                    )
                },
                startSpeechRegions: { [weak self] requestID in
                    self?.scheduleWaveformSpeechRegionLoad(
                        from: video.asset,
                        sourceID: video.displayName,
                        cacheKey: "photo-library:\(video.localIdentifier)",
                        requestID: requestID
                    )
                }
            )
        )
    }

    @discardableResult
    func loadSrt(from url: URL, allowCompanionFolderFallback: Bool = true) -> Bool {
        flushAutosaveBackupIfNeeded(reason: SubtitleAutosaveTrigger.importReplace.rawValue)
        do {
            let content = try textFileContent(from: url)
            replaceSelectedSrtURL(with: url)
            let parsedSubtitles = SRTParser.parse(
                content,
                speakerColorMap: subtitleStyleSettings.normalized.srtColorMapByHex,
                allowsSpeakerColorMapping: canUseSpeakerColorTaggedSRT
            )
            let loadedSidecar = loadSubtitleMetadataSidecarIfPresent(
                alongside: url,
                context: "srt_load"
            )
            let appliedImport = applyLoadedSubtitleMetadataSidecar(
                loadedSidecar,
                to: parsedSubtitles,
                sourceURL: url,
                context: "srt_load"
            )
            subtitleStyleSettings = appliedImport.styleSettings
            replaceImportedSubtitles(
                appliedImport.subtitles,
                quantizationContext: "srt_load"
            )
            createPreloadedVoiceInputPlaceholderIfNeeded()
            statusMessage = AppUIStrings.srtLoadedMessage(url.lastPathComponent, subtitleCount: subtitles.count)
            logAutomation(
                "srt_loaded",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "segment_count": .int(subtitles.count),
                    "first_start": .double(subtitles.first?.start ?? 0),
                    "last_end": .double(subtitles.last?.end ?? 0),
                    "status": .string("ok")
                ]
            )
            return true
        } catch {
            if allowCompanionFolderFallback,
               prepareCompanionFolderFallbackIfNeeded(for: url, error: error) {
                return false
            }
            statusMessage = AppUIStrings.srtLoadFailed(error.localizedDescription)
            logAutomation(
                "srt_load_failed",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "status": .string("error"),
                    "reason": .string(error.localizedDescription)
                ]
            )
            return false
        }
    }

    func loadTextDocument(from url: URL) {
        flushAutosaveBackupIfNeeded(reason: SubtitleAutosaveTrigger.importReplace.rawValue)
        clearSelectedSrtURL()
        do {
            let content = try textFileContent(from: url)
            replaceImportedSubtitles(
                PlainTextSubtitleSeedParser.parse(content),
                quantizationContext: "text_seed_load"
            )
            statusMessage = AppUIStrings.textSeedLoadedMessage(url.lastPathComponent, subtitleCount: subtitles.count)
            logAutomation(
                "text_seed_loaded",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "segment_count": .int(subtitles.count),
                    "default_duration_sec": .double(PlainTextSubtitleSeedParser.defaultSegmentDuration),
                    "status": .string("ok")
                ]
            )
        } catch {
            statusMessage = AppUIStrings.textSeedLoadFailed(error.localizedDescription)
            logAutomation(
                "text_seed_load_failed",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "status": .string("error"),
                    "reason": .string(error.localizedDescription)
                ]
            )
        }
    }

    private func loadSubtitleMetadataSidecarIfPresent(
        alongside srtURL: URL,
        context: String
    ) -> SubtitleMetadataSidecar? {
        do {
            let sidecar = try SubtitleMetadataSidecar.loadIfPresent(alongside: srtURL)
            guard let sidecar else {
                return nil
            }
            logAutomation(
                "subtitle_metadata_sidecar_loaded",
                fields: [
                    "context": .string(context),
                    "filename": .string(AutomationLogger.pathTail(srtURL)),
                    "sidecar_filename": .string(SubtitleMetadataSidecar.sidecarURL(forSRTURL: srtURL).lastPathComponent),
                    "segment_count": .int(sidecar.segments.count),
                    "status": .string("ok")
                ]
            )
            return sidecar
        } catch {
            logAutomation(
                "subtitle_metadata_sidecar_load_failed",
                fields: [
                    "context": .string(context),
                    "filename": .string(AutomationLogger.pathTail(srtURL)),
                    "sidecar_filename": .string(SubtitleMetadataSidecar.sidecarURL(forSRTURL: srtURL).lastPathComponent),
                    "status": .string("error"),
                    "reason": .string(error.localizedDescription)
                ]
            )
            return nil
        }
    }

    private func applyLoadedSubtitleMetadataSidecar(
        _ sidecar: SubtitleMetadataSidecar?,
        to subtitles: [SubtitleSegment],
        sourceURL: URL?,
        context: String
    ) -> SubtitleMetadataApplicationResult {
        guard let sidecar else {
            return SubtitleMetadataApplicationResult(
                subtitles: subtitles,
                styleSettings: subtitleStyleSettings.normalized,
                didApplySegmentMetadata: false
            )
        }

        let application = sidecar.applying(to: subtitles)
        logAutomation(
            "subtitle_metadata_sidecar_applied",
            fields: [
                "context": .string(context),
                "filename": .string(sourceURL.map(AutomationLogger.pathTail) ?? ""),
                "segment_count": .int(application.subtitles.count),
                "did_apply_segment_metadata": .bool(application.didApplySegmentMetadata),
                "status": .string(application.didApplySegmentMetadata ? "ok" : "style_only")
            ]
        )
        return application
    }

    private func syncSubtitleMetadataSidecarIfPossible(to srtURL: URL, mode: String) {
        let snapshot = subtitleMetadataSidecarSnapshot
        let didAccess = srtURL.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                srtURL.stopAccessingSecurityScopedResource()
            }
        }

        do {
            let sidecarURL = try SubtitleMetadataSidecar.sync(
                snapshot: snapshot,
                alongside: srtURL
            )
            logAutomation(
                "subtitle_metadata_sidecar_synced",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(srtURL)),
                    "sidecar_filename": .string(
                        (sidecarURL ?? SubtitleMetadataSidecar.sidecarURL(forSRTURL: srtURL)).lastPathComponent
                    ),
                    "save_mode": .string(mode),
                    "has_metadata": .bool(snapshot != nil),
                    "status": .string(snapshot == nil ? "removed" : "ok")
                ]
            )
        } catch {
            logAutomation(
                "subtitle_metadata_sidecar_sync_failed",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(srtURL)),
                    "sidecar_filename": .string(SubtitleMetadataSidecar.sidecarURL(forSRTURL: srtURL).lastPathComponent),
                    "save_mode": .string(mode),
                    "has_metadata": .bool(snapshot != nil),
                    "status": .string("error"),
                    "reason": .string(error.localizedDescription)
                ]
            )
        }
    }

    func confirmSubtitleImportRepair() {
        let repaired = repairedImportedSubtitleErrors(
            in: subtitles,
            fps: currentImportedSubtitleNormalizationFPS
        )
        subtitleImportRepairPrompt = nil
        dismissedSubtitleImportRepairFingerprint = nil
        guard repaired != subtitles else { return }
        subtitles = repaired
        applyFrameQuantizationOverlapCorrectionIfNeeded(context: "subtitle_import_repair")
        resetSubtitleEditHistory()
        resetSubtitleSaveBaseline()
        statusMessage = AppUIStrings.subtitleImportRepairAppliedMessage
        refreshSubtitleImportRepairPromptIfNeeded()
    }

    func cancelSubtitleImportRepairPrompt() {
        dismissedSubtitleImportRepairFingerprint = Self.timelineSourceFingerprint(for: subtitles)
        subtitleImportRepairPrompt = nil
    }

    func dismissSubtitleImportRepairInfo() {
        dismissedSubtitleImportRepairFingerprint = Self.timelineSourceFingerprint(for: subtitles)
        subtitleImportRepairPrompt = nil
    }

    func applySpeechAutoCaptionSegments(_ segments: [SubtitleSegment], sourceLabel: String) {
        flushAutosaveBackupIfNeeded(reason: SubtitleAutosaveTrigger.importReplace.rawValue)
        let normalizedSegments = SubtitleTimelineRows.renumber(
            segments
                .filter { !$0.isGap }
                .sorted { lhs, rhs in
                    if lhs.start != rhs.start { return lhs.start < rhs.start }
                    if lhs.end != rhs.end { return lhs.end < rhs.end }
                    return lhs.index < rhs.index
                }
                .map { segment in
                    SubtitleSegment(
                        id: segment.id,
                        index: segment.index,
                        start: max(0, segment.start),
                        end: max(max(0, segment.start) + 0.1, segment.end),
                        text: segment.text,
                        speaker: segment.speaker,
                        speakerLineAssignments: segment.speakerLineAssignments,
                        isGap: false,
                        source: segment.source ?? sourceLabel
                    )
                }
        )

        guard !normalizedSegments.isEmpty else {
            statusMessage = AppUIStrings.autoCaptionImportFailedMessage
            logAutomation(
                "speech_auto_caption_applied",
                fields: [
                    "source": .string(sourceLabel),
                    "segment_count": .int(0),
                    "status": .string("ignored_empty")
                ]
            )
            return
        }

        clearSelectedSrtURL()
        subtitles = speakerPreviewSegmentsIfNeeded(
            trimmedSegmentsForAutomationIfNeeded(normalizedSegments)
        )
        applyFrameQuantizationOverlapCorrectionIfNeeded(context: "speech_auto_caption")
        projectReferenceTracks = []
        loadedAISSProjectURL = nil
        projectEditableFinalTrackURL = nil
        selectedSubtitleID = nil
        lastPlaybackActiveSubtitleID = nil
        resetSubtitleEditHistory()
        resetSubtitleSaveBaseline()
        statusMessage = AppUIStrings.autoCaptionImportedMessage(subtitles.count)
        logAutomation(
            "speech_auto_caption_applied",
            fields: [
                "source": .string(sourceLabel),
                "segment_count": .int(subtitles.count),
                "first_start": .double(subtitles.first?.start ?? 0),
                "last_end": .double(subtitles.last?.end ?? 0),
                "status": .string("ok")
            ]
        )
    }

    func updateSubtitleText(for segmentID: UUID, to newText: String) {
        guard let index = subtitleIndex(for: segmentID),
              let current = subtitle(for: segmentID),
              !current.isGap else { return }
        guard current.text != newText else { return }

        let before = subtitles
        subtitles[index] = current.updatingText(newText)
        selectedSubtitleID = segmentID
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.subtitleTextEditedMessage
        logAutomation(
            "subtitle_text_edited",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "index": .int(current.index),
                "text_length": .int(newText.count),
                "status": .string("ok")
            ]
        )
    }

    func updateSubtitleTiming(for segmentID: UUID, startText: String, endText: String) {
        guard let index = subtitleIndex(for: segmentID),
              let current = subtitle(for: segmentID),
              !current.isGap else { return }
        guard let newStart = SubtitleTimeEditing.parse(startText),
              let newEnd = SubtitleTimeEditing.parse(endText) else {
            statusMessage = AppUIStrings.subtitleTimingUpdateFailedMessage
            logAutomation(
                "subtitle_timing_update_failed",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "status": .string("invalid_input")
                ]
            )
            return
        }

        let currentSubtitle = subtitles[index]
        let updated = currentSubtitle.updatingTiming(start: newStart, end: newEnd)
        guard updated != currentSubtitle else { return }

        let before = subtitles
        subtitles[index] = updated
        selectedSubtitleID = segmentID
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.subtitleTimingEditedMessage
        logAutomation(
            "subtitle_timing_edited",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "index": .int(currentSubtitle.index),
                "start_sec": .double(updated.start),
                "end_sec": .double(updated.end),
                "status": .string("ok")
            ]
        )
    }

    @discardableResult
    func applySubtitleDurationWithRipple(for segmentID: UUID, newDuration: TimeInterval) -> Bool {
        guard let index = subtitleIndex(for: segmentID),
              let current = subtitle(for: segmentID),
              !current.isGap else { return false }
        let minimumDuration = max(0.1, 1.0 / max(canvasVideoState.normalizedFPS, 1))
        let resolvedDuration = max(
            minimumDuration,
            newDuration.isFinite ? newDuration : minimumDuration
        )
        let currentDuration = max(minimumDuration, current.end - current.start)
        let delta = resolvedDuration - currentDuration
        guard abs(delta) > 0.0001 else { return false }

        let before = subtitles
        let updatedCurrent = current.updatingTiming(
            start: current.start,
            end: current.start + resolvedDuration
        )
        var updated = subtitles
        updated[index] = updatedCurrent

        applyRippleShift(
            toFollowingSegments: &updated,
            startingAfterIndex: index,
            delta: delta
        )

        subtitles = SubtitleTimelineRows.renumber(updated)
        selectedSubtitleID = segmentID
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.subtitleTimingEditedMessage
        logAutomation(
            "subtitle_duration_ripple_applied",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "index": .int(current.index),
                "delta_sec": .double(delta),
                "new_duration_sec": .double(resolvedDuration),
                "status": .string("ok")
            ]
        )
        return true
    }

    func createTemporaryVoiceInputSegment(startFrame: Int, endFrame: Int) -> Bool {
        let fps = canvasVideoState.normalizedFPS
        let totalFrames = max(
            videoState.totalFrames,
            maxEndFrame(for: displayedSubtitles, fps: fps)
        )
        let lowerBound = FrameClockSync.clampedFrame(min(startFrame, endFrame), totalFrames: totalFrames)
        let upperBound = FrameClockSync.clampedFrame(max(startFrame, endFrame), totalFrames: totalFrames)
        let minimumFrameSpan = max(1, FrameClockSync.frame(for: 0.1, fps: fps, mode: .ceil))

        guard upperBound - lowerBound >= minimumFrameSpan else {
            statusMessage = AppUIStrings.voiceSegmentUnavailableMessage
            logAutomation(
                "voice_input_segment_creation_failed",
                fields: [
                    "start_frame": .int(lowerBound),
                    "end_frame": .int(upperBound),
                    "reason": .string("minimum_span"),
                    "status": .string("invalid_range")
                ]
            )
            return false
        }

        let proposedStart = FrameClockSync.time(for: lowerBound, fps: fps)
        let proposedEnd = FrameClockSync.time(for: upperBound, fps: fps)
        let overlapsExistingSubtitle = subtitles.contains { segment in
            !segment.isGap && proposedStart < segment.end && proposedEnd > segment.start
        }
        guard !overlapsExistingSubtitle else {
            statusMessage = AppUIStrings.voiceSegmentUnavailableMessage
            logAutomation(
                "voice_input_segment_creation_failed",
                fields: [
                    "start_frame": .int(lowerBound),
                    "end_frame": .int(upperBound),
                    "reason": .string("overlap"),
                    "status": .string("rejected")
                ]
            )
            return false
        }

        let before = subtitles
        let newSegment = SubtitleSegment(
            index: subtitles.count + 1,
            start: proposedStart,
            end: proposedEnd,
            text: AppUIStrings.voiceInputPendingText,
            source: VoiceInputPlaceholderPolicy.placeholderSource
        )
        subtitles.append(newSegment)
        subtitles = SubtitleTimelineRows.renumber(subtitles)
        selectedSubtitleID = newSegment.id
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.voiceSegmentCreatedMessage
        logAutomation(
            "voice_input_segment_created",
            fields: [
                "segment_id": .string(newSegment.id.uuidString),
                "start_frame": .int(lowerBound),
                "end_frame": .int(upperBound),
                "text_length": .int(newSegment.text.count),
                "status": .string("ok")
            ]
        )
        return true
    }

    private func maxEndFrame(for subtitles: [SubtitleSegment], fps: Double) -> Int {
        var maxEnd = 0
        for subtitle in subtitles {
            let endFrame = FrameClockSync.frame(for: subtitle.end, fps: fps, mode: .nearest)
            if endFrame > maxEnd {
                maxEnd = endFrame
            }
        }
        return maxEnd
    }

    @discardableResult
    func applyVoiceInputVADTranscriptions(
        _ transcriptions: [VoiceInputVADTranscription],
        fallbackSourceLabel: String? = nil
    ) -> Int {
        let mappedSegments = VoiceInputVADSegmentMapper.subtitleSegments(
            from: transcriptions,
            fallbackSourceLabel: fallbackSourceLabel
        )
        let requestedCount = transcriptions.count
        let mappedCount = mappedSegments.count

        guard !mappedSegments.isEmpty else {
            statusMessage = AppUIStrings.voiceInputVADSegmentsUnavailableMessage
            logAutomation(
                "voice_input_vad_segments_failed",
                fields: [
                    "requested_segment_count": .int(requestedCount),
                    "mapped_segment_count": .int(mappedCount),
                    "rejected_overlap_count": .int(0),
                    "reason": .string("no_final_transcripts"),
                    "status": .string("empty")
                ]
            )
            return 0
        }

        let existingSegments = subtitles.filter { !$0.isGap }
        var acceptedSegments: [SubtitleSegment] = []
        acceptedSegments.reserveCapacity(mappedSegments.count)
        var rejectedOverlapCount = 0

        for candidate in mappedSegments {
            let overlapsExisting = existingSegments.contains { existing in
                candidate.start < existing.end && candidate.end > existing.start
            }
            let overlapsAccepted = acceptedSegments.contains { accepted in
                candidate.start < accepted.end && candidate.end > accepted.start
            }
            if overlapsExisting || overlapsAccepted {
                rejectedOverlapCount += 1
                continue
            }
            acceptedSegments.append(candidate)
        }

        guard !acceptedSegments.isEmpty else {
            statusMessage = AppUIStrings.voiceInputVADSegmentsUnavailableMessage
            logAutomation(
                "voice_input_vad_segments_failed",
                fields: [
                    "requested_segment_count": .int(requestedCount),
                    "mapped_segment_count": .int(mappedCount),
                    "rejected_overlap_count": .int(rejectedOverlapCount),
                    "reason": .string("overlap"),
                    "status": .string("rejected")
                ]
            )
            return 0
        }

        let before = subtitles
        subtitles = SubtitleTimelineRows.renumber(subtitles + acceptedSegments)
        selectedSubtitleID = acceptedSegments.last?.id
        voiceInputSpeechSessionState = nil
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.voiceInputVADSegmentsAppliedMessage(acceptedSegments.count)

        var fields: [String: AutomationLogValue] = [
            "requested_segment_count": .int(requestedCount),
            "mapped_segment_count": .int(mappedCount),
            "inserted_segment_count": .int(acceptedSegments.count),
            "rejected_overlap_count": .int(rejectedOverlapCount),
            "first_start": .double(acceptedSegments.first?.start ?? 0),
            "last_end": .double(acceptedSegments.last?.end ?? 0),
            "status": .string(rejectedOverlapCount > 0 ? "partial" : "ok")
        ]
        if let source = acceptedSegments.compactMap(\.source).first {
            fields["source"] = .string(source)
        }
        logAutomation("voice_input_vad_segments_applied", fields: fields)
        return acceptedSegments.count
    }

    func startVoiceScriptAuthoring(preferredSegmentID: UUID? = nil) {
        if voiceInputLiveVADSessionState != nil {
            cancelVoiceInputLiveVADSession()
        }
        let candidates = scriptEditableSegments
        guard !candidates.isEmpty else {
            statusMessage = AppUIStrings.voiceScriptAuthoringUnavailableMessage
            return
        }
        let preferred = preferredSegmentID ?? selectedSubtitleID ?? voiceScriptState.selectedSegmentID
        let selectedID = preferred.flatMap { preferredID in
            scriptEditableSegmentIndex(for: preferredID).map { candidates[$0].id }
        } ?? candidates[0].id
        selectedSubtitleID = selectedID
        voiceScriptState.isActive = true
        voiceScriptState.selectedSegmentID = selectedID
        voiceScriptState.endRecording()
        statusMessage = AppUIStrings.voiceScriptAuthoringReadyMessage
        logAutomation(
            "voice_script_authoring_started",
            fields: [
                "selected_segment_id": .string(selectedID.uuidString),
                "segment_count": .int(candidates.count),
                "status": .string("ok")
            ]
        )
    }

    func stopVoiceScriptAuthoring() {
        guard voiceScriptState.isActive
                || voiceInputSpeechSessionState != nil
                || voiceInputLiveVADSessionState != nil
                || voiceScriptState.recordingSegmentID != nil else {
            return
        }
        if voiceInputSpeechSessionState != nil {
            cancelVoiceInputSpeechSession()
        }
        if voiceInputLiveVADSessionState != nil {
            cancelVoiceInputLiveVADSession()
        }
        voiceScriptState.isActive = false
        voiceScriptState.selectedSegmentID = nil
        voiceScriptState.endRecording()
        voiceInputSpeechSessionStartUptime = nil
        voiceInputSpeechLastMeterUpdateUptime = nil
        statusMessage = AppUIStrings.voiceScriptAuthoringStoppedMessage
        logAutomation("voice_script_authoring_stopped", fields: ["status": .string("ok")])
    }

    func selectAdjacentVoiceScriptSegment(direction: Int) {
        let candidates = scriptEditableSegments
        guard !candidates.isEmpty else { return }
        let activeSpeechSession = voiceInputSpeechSessionState
        let anchorID = activeSpeechSession?.segmentID ?? voiceScriptState.selectedSegmentID ?? selectedSubtitleID
        let anchorIndex = anchorID.flatMap { id in
            scriptEditableSegmentIndex(for: id)
        } ?? 0
        let targetIndex = max(0, min(candidates.count - 1, anchorIndex + (direction >= 0 ? 1 : -1)))
        let targetID = candidates[targetIndex].id
        commitActiveVoiceInputSpeechSessionForSegmentNavigation()
        selectedSubtitleID = targetID
        voiceScriptState.selectedSegmentID = targetID

        presentVoiceInputSpeechSession(for: targetID)
        if voiceSegmentSpeechTranscriber is LiveVoiceSegmentSpeechTranscriber {
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 150_000_000) // 150ms
                guard self.voiceScriptState.isActive, self.voiceScriptState.selectedSegmentID == targetID else { return }
                self.startVoiceInputSpeechSession()
            }
        } else {
            startVoiceInputSpeechSession()
        }

        logAutomation(
            "voice_script_authoring_selection_changed",
            fields: [
                "direction": .int(direction >= 0 ? 1 : -1),
                "selected_segment_id": .string(targetID.uuidString),
                "selected_index": .int(candidates[targetIndex].index),
                "status": .string("ok")
            ]
        )
    }

    func selectAdjacentSubtitleSegment(direction: Int) {
        let candidates = editorSubtitles.filter { !$0.isGap }
        guard !candidates.isEmpty else { return }
        let activeID = selectedSubtitleID
        let activeIndex = activeID.flatMap { id in
            candidates.firstIndex(where: { $0.id == id })
        }
        let targetIndex: Int
        if let activeIndex {
            targetIndex = max(0, min(candidates.count - 1, activeIndex + (direction >= 0 ? 1 : -1)))
        } else {
            targetIndex = direction >= 0 ? 0 : candidates.count - 1
        }
        let targetSegment = candidates[targetIndex]
        selectSubtitleAndSyncPlayback(targetSegment.id)
    }

    private func commitActiveVoiceInputSpeechSessionForSegmentNavigation() {
        guard let session = voiceInputSpeechSessionState else { return }

        let transcript = session.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        let startedUptime = voiceInputSpeechSessionStartUptime
        let sourceLabel = session.sourceLabel ?? SpeechAutoCaptionSegmentMapper.sourceLabel(
            for: .sfSpeechRecognizerOnDevice,
            localeIdentifier: effectiveVoiceInputLocaleIdentifier
        )

        voiceInputSpeechSessionState = nil
        voiceSegmentSpeechTranscriber.cancel()

        guard !transcript.isEmpty else {
            voiceInputSpeechSessionStartUptime = nil
            voiceInputSpeechLastMeterUpdateUptime = nil
            voiceScriptState.endRecording()
            return
        }

        voiceInputSpeechSessionStartUptime = startedUptime
        applyVoiceInputTranscript(
            transcript,
            to: session.segmentID,
            sourceLabel: sourceLabel,
            segmentIndex: session.segmentIndex
        )
    }

    func toggleVoiceScriptRecording() {
        guard voiceScriptState.isActive else { return }
        guard let segmentID = voiceScriptState.selectedSegmentID ?? selectedSubtitleID else { return }
        if let session = voiceInputSpeechSessionState,
           session.segmentID == segmentID,
           session.phase == .listening {
            stopVoiceInputSpeechSession()
            return
        }
        presentVoiceInputSpeechSession(for: segmentID)
        startVoiceInputSpeechSession()
    }

    func toggleVoiceScriptRecordingFromSpecialArea() {
        if !voiceScriptState.isActive {
            startVoiceScriptAuthoring()
        }
        toggleVoiceScriptRecording()
    }

    func restartVoiceScriptRecording() {
        guard voiceScriptState.isActive else { return }
        guard let segmentID = voiceScriptState.selectedSegmentID ?? selectedSubtitleID else { return }
        voiceScriptState.archiveAndClearCurrentRecording(for: segmentID)
        if let session = voiceInputSpeechSessionState,
           session.segmentID == segmentID {
            cancelVoiceInputSpeechSession()
        }
        presentVoiceInputSpeechSession(for: segmentID)
        startVoiceInputSpeechSession()
        logAutomation(
            "voice_script_authoring_recording_restarted",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "status": .string("ok")
            ]
        )
    }

    func restartVoiceScriptRecordingFromSpecialArea() {
        if !voiceScriptState.isActive {
            startVoiceScriptAuthoring()
        }
        restartVoiceScriptRecording()
    }

    func presentVoiceInputLiveVADSession() {
        guard isVideoLoaded, videoState.totalFrames > 0 else {
            voiceInputLiveVADSessionState = nil
            statusMessage = AppUIStrings.voiceInputLiveVADUnavailableMessage
            return
        }

        voiceInputSpeechSessionState = nil
        voiceInputLiveVADSessionState = VoiceInputLiveVADSessionState(
            detectorLabel: AppUIStrings.voiceInputLiveVADDetectorDefaultLabel,
            detectedSegmentCount: 0,
            durationText: Self.voiceInputLiveVADDurationText(for: 0),
            phase: .ready,
            sourceLabel: nil,
            failure: nil
        )
    }

    func startVoiceInputLiveVADSession() {
        guard var session = voiceInputLiveVADSessionState else { return }
        guard session.phase == .ready || session.phase == .failed else { return }

        session.phase = .requestingPermissions
        session.failure = nil
        session.detectedSegmentCount = 0
        session.durationText = Self.voiceInputLiveVADDurationText(for: 0)
        voiceInputLiveVADSessionState = session
        logAutomation(
            "voice_input_live_vad_started",
            fields: [
                "detector": .string(session.detectorLabel),
                "status": .string("started")
            ]
        )

        voiceInputLiveVADCapturer.start(
            localeIdentifier: effectiveVoiceInputLocaleIdentifier,
            microphoneGainDecibels: editorInterfaceSettings.voiceInputMicrophoneGainDecibels
        ) { [weak self] event in
            self?.handleVoiceInputLiveVADEvent(event)
        }
    }

    func stopVoiceInputLiveVADSession() {
        guard var session = voiceInputLiveVADSessionState else { return }
        guard session.phase == .listening else { return }

        session.phase = .transcribing
        voiceInputLiveVADSessionState = session
        voiceInputLiveVADCapturer.stop()
        logAutomation(
            "voice_input_live_vad_stopped",
            fields: [
                "detector": .string(session.detectorLabel),
                "detected_segment_count": .int(session.detectedSegmentCount),
                "status": .string("stopping")
            ]
        )
    }

    func cancelVoiceInputLiveVADSession() {
        guard let session = voiceInputLiveVADSessionState else { return }
        let shouldNotifyCancellation = session.phase != .ready && session.phase != .failed
        voiceInputLiveVADCapturer.cancel()
        voiceInputLiveVADSessionState = nil
        if shouldNotifyCancellation {
            statusMessage = AppUIStrings.voiceInputLiveVADCancelledMessage
        }
    }

    func presentVoiceInputSpeechSession(for segmentID: UUID) {
        guard let segment = editableSubtitle(for: segmentID) else {
            voiceInputSpeechSessionState = nil
            statusMessage = AppUIStrings.voiceInputSpeechUnavailableMessage
            logAutomation(
                "voice_input_transcription_failed",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "reason": .string("placeholder_missing"),
                    "status": .string("rejected")
                ]
            )
            return
        }

        selectedSubtitleID = segment.id
        // 삭제 금지: speech input belongs to voice-script authoring mode.
        // Any path that presents a speech session should keep script mode active.
        voiceScriptState.isActive = true
        voiceScriptState.selectedSegmentID = segment.id
        voiceScriptState.endRecording()
        voiceInputSpeechSessionState = makeVoiceInputSpeechSessionState(for: segment)
    }

    func startVoiceInputSpeechSession() {
        guard var session = voiceInputSpeechSessionState else { return }
        guard session.phase == .ready || session.phase == .failed || session.phase == .review else { return }

        session.phase = .requestingPermissions
        session.failure = nil
        session.transcript = ""
        let startedUptime = ProcessInfo.processInfo.systemUptime
        session.recordingStartedUptime = startedUptime
        session.microphoneWaveformLevels = []
        voiceInputSpeechSessionState = session
        voiceInputSpeechSessionStartUptime = startedUptime
        voiceInputSpeechLastMeterUpdateUptime = nil
        if voiceScriptState.isActive {
            voiceScriptState.beginRecording(segmentID: session.segmentID)
        }
        logAutomation(
            "voice_input_transcription_started",
            fields: [
                "segment_id": .string(session.segmentID.uuidString),
                "index": .int(session.segmentIndex),
                "status": .string("started")
            ]
        )

        voiceSegmentSpeechTranscriber.start(
            localeIdentifier: effectiveVoiceInputLocaleIdentifier,
            recordingFormat: voiceScriptRecordingFormat,
            recordingQuality: voiceScriptRecordingQuality,
            microphoneGainDecibels: editorInterfaceSettings.voiceInputMicrophoneGainDecibels
        ) { [weak self] event in
            self?.handleVoiceInputSpeechEvent(event)
        }
    }

    func stopVoiceInputSpeechSession() {
        guard var session = voiceInputSpeechSessionState else { return }
        guard session.phase == .listening else { return }

        let hasTranscript = !session.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        // 삭제 금지: if the user presses Stop after speech was already recognized,
        // the session must surface OK immediately instead of getting stuck in finalizing.
        session.phase = hasTranscript ? .review : .finalizing
        voiceInputSpeechSessionState = session
        voiceSegmentSpeechTranscriber.stop()
        logAutomation(
            "voice_input_transcription_stopped",
            fields: [
                "segment_id": .string(session.segmentID.uuidString),
                "index": .int(session.segmentIndex),
                "status": .string("stopping")
            ]
        )
    }

    func cancelVoiceInputSpeechSession() {
        guard let session = voiceInputSpeechSessionState else { return }
        let shouldReportCancellation = session.phase != .ready
        voiceSegmentSpeechTranscriber.cancel()
        voiceInputSpeechSessionState = nil
        voiceInputSpeechSessionStartUptime = nil
        voiceInputSpeechLastMeterUpdateUptime = nil
        voiceScriptState.endRecording()
        if shouldReportCancellation {
            statusMessage = AppUIStrings.voiceInputSpeechCancelledMessage
        }
    }

    func confirmVoiceInputSpeechSession() {
        guard let session = voiceInputSpeechSessionState else { return }
        guard session.phase == .review else { return }
        let sourceLabel = session.sourceLabel ?? SpeechAutoCaptionSegmentMapper.sourceLabel(
            for: .sfSpeechRecognizerOnDevice,
            localeIdentifier: effectiveVoiceInputLocaleIdentifier
        )
        applyVoiceInputTranscript(
            session.transcript,
            to: session.segmentID,
            sourceLabel: sourceLabel,
            segmentIndex: session.segmentIndex
        )
    }

    func addSubtitleRow() {
        let before = subtitles
        let nextIndex = subtitles.count + 1
        let start = (subtitles.last?.end ?? 0) + (subtitles.isEmpty ? 0 : 0.1)
        let end = max(start + 1.0, start + 0.1)
        let newSegment = SubtitleSegment(
            index: nextIndex,
            start: start,
            end: end,
            text: AppUIStrings.newSubtitleText,
            source: SubtitleSegment.manualAddRowSource
        )
        subtitles.append(newSegment)
        selectedSubtitleID = newSegment.id
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.subtitleRowAddedMessage
        logAutomation(
            "subtitle_row_added",
            fields: [
                "index": .int(newSegment.index),
                "start_sec": .double(newSegment.start),
                "end_sec": .double(newSegment.end),
                "text_length": .int(newSegment.text.count),
                "status": .string("ok")
            ]
        )
    }

    func deleteSubtitleRow(for segmentID: UUID) {
        guard let index = subtitles.firstIndex(where: { $0.id == segmentID }) else { return }

        let before = subtitles
        let deletedIndex = subtitles[index].index
        subtitles.remove(at: index)
        subtitles = subtitles.enumerated().map { offset, segment in
            SubtitleSegment(
                id: segment.id,
                index: offset + 1,
                start: segment.start,
                end: segment.end,
                text: segment.text,
                speaker: segment.speaker,
                speakerLineAssignments: segment.speakerLineAssignments,
                isGap: segment.isGap,
                source: segment.source
            )
        }
        if selectedSubtitleID == segmentID {
            selectedSubtitleID = nil
        }
        if voiceScriptState.selectedSegmentID == segmentID {
            voiceScriptState.selectedSegmentID = nil
        }
        voiceScriptState.clearRecording(for: segmentID)
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.subtitleRowDeletedMessage
        logAutomation(
            "subtitle_row_deleted",
            fields: [
                "index": .int(deletedIndex),
                "remaining_count": .int(subtitles.count),
                "status": .string("ok")
            ]
        )
    }

    func selectSubtitle(_ segmentID: UUID) {
        guard hasEditableSubtitleID(segmentID) else { return }
        selectedSubtitleID = segmentID
        if voiceScriptState.isActive {
            voiceScriptState.selectedSegmentID = segmentID
        }
        logAutomation(
            "subtitle_row_selected",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "status": .string("ok")
            ]
        )
    }

    func selectSubtitleAndSyncPlayback(_ segmentID: UUID, preferredFrame: Int? = nil) {
        guard let segment = editableSubtitle(for: segmentID) else { return }
        let fps = videoState.normalizedFPS
        let segmentRange = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
        let upperPlayableFrame = max(segmentRange.lowerBound, segmentRange.upperBound - 1)
        let targetFrame = preferredFrame.map {
            min(max($0, segmentRange.lowerBound), upperPlayableFrame)
        } ?? segmentRange.lowerBound

        selectedSubtitleID = segmentID
        if voiceScriptState.isActive {
            voiceScriptState.selectedSegmentID = segmentID
        }
        seek(toFrame: targetFrame, exact: true, clearsSelection: false)
        selectedSubtitleID = segmentID
        if voiceScriptState.isActive {
            voiceScriptState.selectedSegmentID = segmentID
        }
        logAutomation(
            "subtitle_selection_playhead_synced",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "index": .int(segment.index),
                "target_frame": .int(targetFrame),
                "status": .string("ok")
            ]
        )
    }

    func assignNextSpeaker(to segmentID: UUID, lineIndex: Int? = nil, lineCount: Int? = nil) {
        guard let index = subtitleIndex(for: segmentID),
              let current = editableSubtitle(for: segmentID) else { return }
        let updated: SubtitleSegment
        let assignedSpeaker: String?

        if let lineIndex, let lineCount {
            let currentAssignments = current.resolvedSpeakerLineAssignments(lineCount: lineCount)
            let currentLineSpeaker = currentAssignments.indices.contains(lineIndex)
                ? currentAssignments[lineIndex]
                : nil
            let nextSpeaker = SpeakerPresentation.nextLineSpeakerID(after: currentLineSpeaker)
            assignedSpeaker = nextSpeaker
            updated = current.updatingSpeakerLineAssignment(
                nextSpeaker,
                at: lineIndex,
                visibleLineCount: lineCount
            )
        } else {
            let nextSpeaker = SpeakerPresentation.nextSpeakerID(after: current.speaker)
            assignedSpeaker = nextSpeaker
            updated = current.updatingSpeaker(nextSpeaker)
        }
        guard updated != current else { return }

        let before = subtitles
        subtitles[index] = updated
        selectedSubtitleID = segmentID
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.subtitleSpeakerAssignedMessage
        logAutomation(
            "subtitle_speaker_assigned",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "index": .int(current.index),
                "speaker": .string(assignedSpeaker ?? "none"),
                "line_index": .int(lineIndex ?? -1),
                "status": .string("ok")
            ]
        )
    }

    func splitSilenceSegment(_ silence: SubtitleSegment) {
        guard silence.isGap else { return }
        let fps = videoState.normalizedFPS
        let startFrame = FrameClockSync.frame(for: silence.start, fps: fps, mode: .nearest)
        let endFrame = FrameClockSync.frame(for: silence.end, fps: fps, mode: .nearest)
        guard endFrame - startFrame >= 2 else { return }

        let splitFrame: Int
        if videoState.currentFrame > startFrame, videoState.currentFrame < endFrame {
            splitFrame = videoState.currentFrame
        } else {
            splitFrame = startFrame + max(1, (endFrame - startFrame) / 2)
        }

        let before = subtitles
        let left = SubtitleTimelineRows.silenceSegment(
            startFrame: startFrame,
            endFrame: splitFrame,
            fps: fps,
            index: silence.index
        )
        let right = SubtitleTimelineRows.silenceSegment(
            startFrame: splitFrame,
            endFrame: endFrame,
            fps: fps,
            index: silence.index + 1
        )

        if let existingIndex = subtitles.firstIndex(where: { $0.id == silence.id }) {
            subtitles.remove(at: existingIndex)
        }
        subtitles.append(contentsOf: [left, right])
        subtitles = SubtitleTimelineRows.renumber(subtitles)
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.silenceSegmentSplitMessage
        logAutomation(
            "silence_segment_split",
            fields: [
                "start_frame": .int(startFrame),
                "split_frame": .int(splitFrame),
                "end_frame": .int(endFrame),
                "status": .string("ok")
            ]
        )
    }

    func deleteSilenceSegment(_ silence: SubtitleSegment) {
        guard silence.isGap else { return }

        let before = subtitles
        let realSubtitles = subtitles.filter { !$0.isGap }.sorted(by: { $0.start < $1.start })
        let preceding = realSubtitles.last(where: { $0.start < silence.start })
        let succeeding = realSubtitles.first(where: { $0.start > silence.start })

        let fps = canvasVideoState.normalizedFPS
        let startFrame = FrameClockSync.frame(for: silence.start, fps: fps, mode: .nearest)
        let endFrame = max(startFrame + 1, FrameClockSync.frame(for: silence.end, fps: fps, mode: .nearest))
        let durationFrames = endFrame - startFrame

        let silenceMidFrame = (startFrame + endFrame) / 2
        let midTime = FrameClockSync.time(for: silenceMidFrame, fps: fps)

        let updated = subtitles.compactMap { segment -> SubtitleSegment? in
            if segment.isGap {
                if let preceding {
                    if segment.start >= preceding.start {
                        if let succeeding {
                            if segment.end <= succeeding.end {
                                return nil
                            }
                        } else {
                            return nil
                        }
                    }
                } else if let succeeding {
                    if segment.end <= succeeding.end {
                        return nil
                    }
                } else {
                    return nil
                }
                return segment
            }

            if let preceding, segment.id == preceding.id {
                if succeeding != nil {
                    return segment.updatingTiming(start: segment.start, end: midTime)
                } else {
                    return segment.updatingTiming(start: segment.start, end: silence.end)
                }
            }

            if let succeeding, segment.id == succeeding.id {
                if preceding != nil {
                    return segment.updatingTiming(start: midTime, end: segment.end)
                } else {
                    return segment.updatingTiming(start: silence.start, end: segment.end)
                }
            }

            return segment
        }

        subtitles = SubtitleTimelineRows.renumber(updated)
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.silenceSegmentDeletedMessage
        logAutomation(
            "silence_segment_deleted",
            fields: [
                "start_frame": .int(startFrame),
                "end_frame": .int(endFrame),
                "duration_frames": .int(durationFrames),
                "remaining_count": .int(subtitles.count),
                "status": .string("ok")
            ]
        )
    }

    func splitSubtitleSegment(
        segmentID: UUID,
        splitFrame requestedSplitFrame: Int,
        leftText rawLeftText: String,
        rightText rawRightText: String
    ) {
        guard let index = subtitles.firstIndex(where: { $0.id == segmentID && !$0.isGap }) else {
            statusMessage = AppUIStrings.subtitleSplitUnavailableMessage
            return
        }

        let fps = canvasVideoState.normalizedFPS
        let current = subtitles[index]
        let startFrame = FrameClockSync.frame(for: current.start, fps: fps, mode: .nearest)
        let endFrame = max(startFrame + 1, FrameClockSync.frame(for: current.end, fps: fps, mode: .nearest))
        let minimumFrames = max(1, FrameClockSync.frame(for: 0.1, fps: fps, mode: .ceil))
        guard endFrame - startFrame >= minimumFrames * 2 else {
            statusMessage = AppUIStrings.subtitleSplitUnavailableMessage
            return
        }

        let splitFrame = max(startFrame + minimumFrames, min(endFrame - minimumFrames, requestedSplitFrame))
        let leftText = splitTextWithoutLeadingDash(rawLeftText)
        var rightText = splitTextWithoutLeadingDash(rawRightText)
        guard !leftText.isEmpty else {
            statusMessage = AppUIStrings.subtitleSplitUnavailableMessage
            return
        }
        if rightText.isEmpty {
            rightText = AppUIStrings.newSubtitleText
        }

        let before = subtitles
        let left = SubtitleSegment(
            id: current.id,
            index: current.index,
            start: FrameClockSync.time(for: startFrame, fps: fps),
            end: FrameClockSync.time(for: splitFrame, fps: fps),
            text: leftText,
            speaker: current.speaker,
            speakerLineAssignments: current.speakerLineAssignments,
            isGap: false,
            source: current.source
        )
        let right = SubtitleSegment(
            index: current.index + 1,
            start: FrameClockSync.time(for: splitFrame, fps: fps),
            end: FrameClockSync.time(for: endFrame, fps: fps),
            text: rightText,
            speaker: current.speaker,
            speakerLineAssignments: current.speakerLineAssignments,
            isGap: false,
            source: current.source
        )

        subtitles[index] = left
        subtitles.insert(right, at: index + 1)
        subtitles = SubtitleTimelineRows.renumber(subtitles)
        selectedSubtitleID = right.id
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.subtitleSplitMessage
        logAutomation(
            "subtitle_segment_split",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "start_frame": .int(startFrame),
                "split_frame": .int(splitFrame),
                "end_frame": .int(endFrame),
                "left_text_length": .int(leftText.count),
                "right_text_length": .int(rightText.count),
                "status": .string("ok")
            ]
        )
    }

    func addSubtitleFromSilenceSegment(_ silence: SubtitleSegment) {
        guard silence.isGap else { return }
        let before = subtitles
        let newSegment = SubtitleSegment(
            index: silence.index,
            start: silence.start,
            end: silence.end,
            text: AppUIStrings.newSubtitleText
        )

        if let existingIndex = subtitles.firstIndex(where: { $0.id == silence.id }) {
            subtitles[existingIndex] = newSegment
        } else {
            subtitles.append(newSegment)
        }
        subtitles = SubtitleTimelineRows.renumber(subtitles)
        selectedSubtitleID = newSegment.id
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.silenceSegmentAddedMessage
        logAutomation(
            "silence_segment_added_as_subtitle",
            fields: [
                "start_sec": .double(silence.start),
                "end_sec": .double(silence.end),
                "status": .string("ok")
            ]
        )
    }

    func beginSubtitleBoundaryDrag(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior = .pairedBoundary
    ) {
        subtitleSegmentMoveSession = nil
        subtitleSelectionMoveSession = nil
        selectedSubtitleID = segmentID
        let dragContext = SubtitleBoundaryAdjustment.dragContext(
            from: subtitles,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames
        )
        subtitleBoundaryDragSession = SubtitleBoundaryDragSession(
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            originalSubtitles: subtitles,
            dragContext: dragContext
        )
        logAutomation(
            "subtitle_boundary_drag_started",
            fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "edge": .string(edge.rawValue),
                    "behavior": .string(behavior.rawValue),
                    "display_fps": .int(PlaybackRefreshClock.supportedDisplayFPS()),
                    "status": .string("ok")
                ]
            )
    }

    func beginSubtitleSegmentMove(segmentID: UUID) {
        guard subtitles.contains(where: { $0.id == segmentID && !$0.isGap }) else { return }
        subtitleBoundaryDragSession = nil
        subtitleSelectionMoveSession = nil
        selectedSubtitleID = segmentID
        let moveContext = SubtitleBoundaryAdjustment.dragContext(
            from: subtitles,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames
        )
        subtitleSegmentMoveSession = SubtitleSegmentMoveSession(
            segmentID: segmentID,
            originalSubtitles: subtitles,
            moveContext: moveContext
        )
        logAutomation(
            "subtitle_segment_move_started",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "display_fps": .int(PlaybackRefreshClock.supportedDisplayFPS()),
                "status": .string("ok")
            ]
        )
    }

    func updateSubtitleSegmentMove(segmentID: UUID, targetStartFrame: Int) {
        let source = subtitleSegmentMoveSource(segmentID: segmentID)
        let rows = movedSubtitleRows(
            from: source,
            segmentID: segmentID,
            targetStartFrame: targetStartFrame
        )
        guard rows != subtitles else { return }
        subtitles = rows
        selectedSubtitleID = segmentID
    }

    func finishSubtitleSegmentMove(segmentID: UUID, targetStartFrame: Int) {
        let before = subtitleSegmentMoveSource(segmentID: segmentID)
        let rows = movedSubtitleRows(
            from: before,
            segmentID: segmentID,
            targetStartFrame: targetStartFrame
        )
        subtitleSegmentMoveSession = nil
        subtitleSelectionMoveSession = nil
        selectedSubtitleID = segmentID
        guard rows != before else {
            subtitles = before
            return
        }
        subtitles = rows
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.subtitleSegmentMovedMessage
        logAutomation(
            "subtitle_segment_moved",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "target_start_frame": .int(targetStartFrame),
                "status": .string("ok")
            ]
        )
    }

    func beginSubtitleSelectionMove(_ selection: SubtitleSegmentSelectionActionState) {
        let selectedIDs = Set(selection.selectedSegmentIDs)
        guard !selectedIDs.isEmpty,
              subtitles.contains(where: { selectedIDs.contains($0.id) && !$0.isGap }) else {
            return
        }
        subtitleBoundaryDragSession = nil
        subtitleSegmentMoveSession = nil
        selectedSubtitleID = selection.anchorSegmentID
        let moveContext = SubtitleBoundaryAdjustment.dragContext(
            from: subtitles,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames
        )
        subtitleSelectionMoveSession = SubtitleSelectionMoveSession(
            selection: selection,
            originalSubtitles: subtitles,
            moveContext: moveContext
        )
        logAutomation(
            "subtitle_selection_move_started",
            fields: [
                "anchor_segment_id": .string(selection.anchorSegmentID.uuidString),
                "selection_count": .int(selection.selectionCount),
                "display_fps": .int(PlaybackRefreshClock.supportedDisplayFPS()),
                "status": .string("ok")
            ]
        )
    }

    func updateSubtitleSelectionMove(_ selection: SubtitleSegmentSelectionActionState, targetStartFrame: Int) {
        let source = subtitleSelectionMoveSource(selection)
        let rows = movedSubtitleSelectionRows(
            from: source,
            selection: selection,
            targetStartFrame: targetStartFrame
        )
        guard rows != subtitles else { return }
        subtitles = rows
        selectedSubtitleID = selection.anchorSegmentID
    }

    func finishSubtitleSelectionMove(_ selection: SubtitleSegmentSelectionActionState, targetStartFrame: Int) {
        let before = subtitleSelectionMoveSource(selection)
        let rows = movedSubtitleSelectionRows(
            from: before,
            selection: selection,
            targetStartFrame: targetStartFrame
        )
        subtitleSelectionMoveSession = nil
        selectedSubtitleID = selection.anchorSegmentID
        guard rows != before else {
            subtitles = before
            return
        }
        subtitles = rows
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.subtitleSegmentMovedMessage
        logAutomation(
            "subtitle_selection_moved",
            fields: [
                "anchor_segment_id": .string(selection.anchorSegmentID.uuidString),
                "selection_count": .int(selection.selectionCount),
                "target_start_frame": .int(targetStartFrame),
                "status": .string("ok")
            ]
        )
    }

    func updateSubtitleBoundaryDrag(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior = .pairedBoundary,
        targetFrame: Int
    ) {
        let source = subtitleBoundaryDragSource(segmentID: segmentID, edge: edge, behavior: behavior)
        let rows = adjustedSubtitleRows(
            from: source,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            targetFrame: targetFrame
        )
        guard rows != subtitles else { return }
        subtitles = rows
        selectedSubtitleID = segmentID
    }

    func finishSubtitleBoundaryDrag(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior = .pairedBoundary,
        targetFrame: Int
    ) {
        let before = subtitleBoundaryDragSource(segmentID: segmentID, edge: edge, behavior: behavior)
        let rows = adjustedSubtitleRows(
            from: before,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            targetFrame: targetFrame
        )
        subtitleBoundaryDragSession = nil
        selectedSubtitleID = segmentID
        guard rows != before else {
            subtitles = before
            return
        }
        subtitles = rows
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.segmentBoundaryAdjustedMessage
        logAutomation(
            "subtitle_boundary_adjusted",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "edge": .string(edge.rawValue),
                "behavior": .string(behavior.rawValue),
                "target_frame": .int(targetFrame),
                "status": .string("ok")
            ]
        )
    }

    func cancelSubtitleBoundaryDrag() {
        subtitleBoundaryDragSession = nil
        subtitleSelectionMoveSession = nil
        logAutomation("subtitle_boundary_drag_cancelled", fields: ["status": .string("ok")])
    }

    func mergeSubtitleSegments(leftSegmentID: UUID, rightSegmentID: UUID) {
        mergeSubtitleSegments(
            leftSegmentID: leftSegmentID,
            rightSegmentID: rightSegmentID,
            proposal: nil
        )
    }

    func mergeSubtitleSegments(_ proposal: SubtitleSegmentMergeProposal) {
        let ordered = orderedRealSubtitleSegments(withIDs: proposal.selectedSegmentIDs)
        guard ordered.count >= 2 else { return }

        let before = subtitles
        let primary = ordered.first(where: { $0.id == proposal.keepSegmentID }) ?? ordered[0]
        let secondary = ordered.first(where: { $0.id != primary.id })
        let mergedText = normalizedMergeText(ordered.map { $0.text })
        let removedSegmentIDs = ordered
            .map { $0.id }
            .filter { $0 != primary.id }

        if !proposal.previewSubtitles.isEmpty,
           let keepIndex = proposal.previewSubtitles.firstIndex(where: { $0.id == proposal.keepSegmentID && !$0.isGap }) {
            var previewRows = proposal.previewSubtitles
            let keep = previewRows[keepIndex]
            let originalStart = ordered.map(\.start).min() ?? keep.start
            let originalEnd = ordered.map(\.end).max() ?? keep.end
            previewRows[keepIndex] = SubtitleSegment(
                id: keep.id,
                index: keep.index,
                start: originalStart,
                end: originalEnd,
                text: mergedText.isEmpty ? keep.text : mergedText,
                speaker: keep.speaker ?? secondary?.speaker,
                speakerLineAssignments: keep.speakerLineAssignments ?? secondary?.speakerLineAssignments,
                isGap: false,
                source: keep.source ?? secondary?.source
            )
            syncVoiceScriptRecordingState(
                replacing: primary.id,
                removing: removedSegmentIDs
            )
            subtitles = SubtitleTimelineRows.renumber(previewRows)
        } else {
            mergeSubtitleSegments(
                leftSegmentID: proposal.mergeSegmentIDs.left,
                rightSegmentID: proposal.mergeSegmentIDs.right,
                proposal: proposal
            )
            return
        }

        selectedSubtitleID = proposal.keepSegmentID
        if voiceScriptState.isActive {
            voiceScriptState.selectedSegmentID = proposal.keepSegmentID
        }
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.subtitleSegmentsMergedMessage
        var fields: [String: AutomationLogValue] = [
            "left_segment_id": .string(proposal.mergeSegmentIDs.left.uuidString),
            "right_segment_id": .string(proposal.mergeSegmentIDs.right.uuidString),
            "merged_segment_id": .string(proposal.keepSegmentID.uuidString),
            "selection_count": .int(proposal.selectionCount),
            "status": .string("ok")
        ]
        fields["target"] = .string(proposal.target.rawValue)
        fields["dragged_segment_id"] = .string(proposal.draggedSegmentID.uuidString)
        fields["covered_segment_id"] = .string(proposal.deleteSegmentID.uuidString)
        fields["covered_segment_count"] = .int(proposal.coveredSegmentIDs.count)
        fields["proposed_start_frame"] = .int(proposal.proposedStartFrame)
        fields["proposed_end_frame"] = .int(proposal.proposedEndFrame)
        fields["presentation"] = .string(proposal.presentation.rawValue)
        logAutomation(
            "subtitle_segments_merged",
            fields: fields
        )
    }

    private func mergeSubtitleSegments(
        leftSegmentID: UUID,
        rightSegmentID: UUID,
        proposal: SubtitleSegmentMergeProposal?
    ) {
        let ordered = subtitles
            .filter { !$0.isGap && ($0.id == leftSegmentID || $0.id == rightSegmentID) }
            .sorted { lhs, rhs in
                if lhs.start == rhs.start { return lhs.index < rhs.index }
                return lhs.start < rhs.start
            }
        guard ordered.count == 2 else { return }

        let before = subtitles
        let left = ordered[0]
        let right = ordered[1]
        let primary = proposal
            .flatMap { proposal in ordered.first(where: { $0.id == proposal.keepSegmentID }) }
            ?? left
        let secondary = ordered.first(where: { $0.id != primary.id }) ?? right
        let removedSegmentIDs = [left.id, right.id].filter { $0 != primary.id }
        let mergedStart = min(left.start, right.start)
        let mergedEnd = max(left.end, right.end)
        let mergedText = normalizedMergeText([left.text, right.text])
        let merged = SubtitleSegment(
            id: primary.id,
            index: primary.index,
            start: min(mergedStart, mergedEnd),
            end: max(mergedStart, mergedEnd),
            text: mergedText.isEmpty ? primary.text : mergedText,
            speaker: primary.speaker ?? secondary.speaker,
            speakerLineAssignments: primary.speakerLineAssignments ?? secondary.speakerLineAssignments,
            isGap: false,
            source: primary.source ?? secondary.source
        )

        syncVoiceScriptRecordingState(
            replacing: primary.id,
            removing: removedSegmentIDs
        )
        subtitles = subtitles.filter { $0.id != left.id && $0.id != right.id }
        subtitles.append(merged)
        subtitles = SubtitleTimelineRows.renumber(subtitles)
        selectedSubtitleID = merged.id
        if voiceScriptState.isActive {
            voiceScriptState.selectedSegmentID = merged.id
        }
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.subtitleSegmentsMergedMessage
        var fields: [String: AutomationLogValue] = [
            "left_segment_id": .string(leftSegmentID.uuidString),
            "right_segment_id": .string(rightSegmentID.uuidString),
            "merged_segment_id": .string(merged.id.uuidString),
            "status": .string("ok")
        ]
        if let proposal {
            fields["target"] = .string(proposal.target.rawValue)
            fields["dragged_segment_id"] = .string(proposal.draggedSegmentID.uuidString)
            fields["covered_segment_id"] = .string(proposal.deleteSegmentID.uuidString)
            fields["proposed_start_frame"] = .int(proposal.proposedStartFrame)
            fields["proposed_end_frame"] = .int(proposal.proposedEndFrame)
            fields["presentation"] = .string(proposal.presentation.rawValue)
        }
        logAutomation(
            "subtitle_segments_merged",
            fields: fields
        )
    }

    func deleteCoveredSubtitleSegment(_ proposal: SubtitleSegmentMergeProposal) {
        guard proposal.allowsOverwrite else { return }
        let before = subtitles
        let removedSegmentIDs: [UUID]
        if !proposal.previewSubtitles.isEmpty,
           proposal.previewSubtitles.contains(where: { $0.id == proposal.keepSegmentID && !$0.isGap }) {
            subtitles = SubtitleTimelineRows.renumber(proposal.previewSubtitles)
            removedSegmentIDs = proposal.coveredSegmentIDs.filter { $0 != proposal.keepSegmentID }
        } else {
            guard let keepIndex = subtitles.firstIndex(where: { $0.id == proposal.keepSegmentID && !$0.isGap }),
                  subtitles.contains(where: { $0.id == proposal.deleteSegmentID && !$0.isGap }) else {
                return
            }

            let fps = videoState.normalizedFPS
            let keep = subtitles[keepIndex]
            let retained = SubtitleSegment(
                id: keep.id,
                index: keep.index,
                start: FrameClockSync.time(for: proposal.proposedStartFrame, fps: fps),
                end: FrameClockSync.time(for: proposal.proposedEndFrame, fps: fps),
                text: keep.text,
                speaker: keep.speaker,
                speakerLineAssignments: keep.speakerLineAssignments,
                isGap: false,
                source: keep.source
            )
            subtitles = subtitles.filter { $0.id != proposal.deleteSegmentID && $0.id != keep.id }
            subtitles.append(retained)
            subtitles = SubtitleTimelineRows.renumber(subtitles)
            removedSegmentIDs = [proposal.deleteSegmentID]
        }

        syncVoiceScriptRecordingState(
            replacing: proposal.keepSegmentID,
            removing: removedSegmentIDs
        )
        selectedSubtitleID = proposal.keepSegmentID
        if voiceScriptState.isActive {
            voiceScriptState.selectedSegmentID = proposal.keepSegmentID
        }
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.subtitleSegmentOverwriteAppliedMessage
        logAutomation(
            "subtitle_segment_overwrite_applied",
            fields: [
                "keep_segment_id": .string(proposal.keepSegmentID.uuidString),
                "deleted_segment_id": .string(proposal.deleteSegmentID.uuidString),
                "deleted_segment_count": .int(proposal.coveredSegmentIDs.count),
                "selection_count": .int(proposal.selectionCount),
                "target": .string(proposal.target.rawValue),
                "presentation": .string(proposal.presentation.rawValue),
                "status": .string("ok")
            ]
        )
    }

    func deleteSubtitleMergeProposal(_ proposal: SubtitleSegmentMergeProposal) {
        guard proposal.allowsDelete else { return }
        let targetID = proposal.deleteSegmentID
        guard targetID != proposal.keepSegmentID else { return }
        guard subtitles.contains(where: { $0.id == targetID && !$0.isGap }) else { return }

        let before = subtitles
        subtitles.removeAll { $0.id == targetID }
        subtitles = SubtitleTimelineRows.renumber(subtitles)
        if let selectedSubtitleID, selectedSubtitleID == targetID {
            self.selectedSubtitleID = nil
        }
        syncVoiceScriptRecordingState(
            replacing: nil,
            removing: [targetID]
        )
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.subtitleSelectionDeletedMessage
        logAutomation(
            "subtitle_merge_proposal_deleted",
            fields: [
                "deleted_segment_id": .string(targetID.uuidString),
                "selection_count": .int(proposal.selectionCount),
                "target": .string(proposal.target.rawValue),
                "presentation": .string(proposal.presentation.rawValue),
                "status": .string("ok")
            ]
        )
    }

    func mergeSubtitleSelection(_ selection: SubtitleSegmentSelectionActionState) {
        let ordered = orderedRealSubtitleSelection(for: selection)
        guard ordered.count >= 2 else { return }

        let before = subtitles
        let anchor = ordered.first(where: { $0.id == selection.anchorSegmentID }) ?? ordered[0]
        let fallback = ordered.first(where: { $0.id != anchor.id })
        let removedSegmentIDs = ordered
            .map { $0.id }
            .filter { $0 != anchor.id }
        let fps = videoState.normalizedFPS
        let mergedText = normalizedMergeText(ordered.map(\.text))
        let merged = SubtitleSegment(
            id: anchor.id,
            index: anchor.index,
            start: FrameClockSync.time(for: selection.startFrame, fps: fps),
            end: FrameClockSync.time(for: selection.endFrame, fps: fps),
            text: mergedText.isEmpty ? anchor.text : mergedText,
            speaker: anchor.speaker ?? fallback?.speaker,
            speakerLineAssignments: anchor.speakerLineAssignments ?? fallback?.speakerLineAssignments,
            isGap: false,
            source: anchor.source ?? fallback?.source
        )

        let selectedIDs = Set(selection.selectedSegmentIDs)
        subtitles = subtitles.filter { !selectedIDs.contains($0.id) }
        subtitles.append(merged)
        subtitles = SubtitleTimelineRows.renumber(subtitles)

        syncVoiceScriptRecordingState(
            replacing: anchor.id,
            removing: removedSegmentIDs
        )
        selectedSubtitleID = merged.id
        if voiceScriptState.isActive {
            voiceScriptState.selectedSegmentID = merged.id
        }
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.subtitleSegmentsMergedMessage
        logAutomation(
            "subtitle_segments_merged",
            fields: [
                "merged_segment_id": .string(merged.id.uuidString),
                "anchor_segment_id": .string(selection.anchorSegmentID.uuidString),
                "selection_count": .int(selection.selectionCount),
                "target_segment_id": .string(selection.targetSegmentID?.uuidString ?? ""),
                "presentation": .string("segmentLongPressSelection"),
                "status": .string("ok")
            ]
        )
    }

    func overwriteSubtitleSelection(_ selection: SubtitleSegmentSelectionActionState) {
        let ordered = orderedRealSubtitleSelection(for: selection)
        guard ordered.count >= 2 else { return }
        guard let anchor = ordered.first(where: { $0.id == selection.anchorSegmentID }) ?? ordered.first else {
            return
        }

        let before = subtitles
        let fps = videoState.normalizedFPS
        let removedSegmentIDs = ordered
            .map { $0.id }
            .filter { $0 != anchor.id }
        let retained = SubtitleSegment(
            id: anchor.id,
            index: anchor.index,
            start: FrameClockSync.time(for: selection.startFrame, fps: fps),
            end: FrameClockSync.time(for: selection.endFrame, fps: fps),
            text: anchor.text,
            speaker: anchor.speaker,
            speakerLineAssignments: anchor.speakerLineAssignments,
            isGap: false,
            source: anchor.source
        )

        let selectedIDs = Set(selection.selectedSegmentIDs)
        subtitles = subtitles.filter { !selectedIDs.contains($0.id) }
        subtitles.append(retained)
        subtitles = SubtitleTimelineRows.renumber(subtitles)

        syncVoiceScriptRecordingState(
            replacing: anchor.id,
            removing: removedSegmentIDs
        )
        selectedSubtitleID = retained.id
        if voiceScriptState.isActive {
            voiceScriptState.selectedSegmentID = retained.id
        }
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.subtitleSegmentOverwriteAppliedMessage
        logAutomation(
            "subtitle_segment_overwrite_applied",
            fields: [
                "keep_segment_id": .string(selection.anchorSegmentID.uuidString),
                "deleted_segment_count": .int(max(0, selection.selectionCount - 1)),
                "selection_count": .int(selection.selectionCount),
                "presentation": .string("segmentLongPressSelection"),
                "status": .string("ok")
            ]
        )
    }

    func deleteSubtitleSelection(_ selection: SubtitleSegmentSelectionActionState) {
        let selectedIDs = Set(selection.selectedSegmentIDs)
        guard !selectedIDs.isEmpty else { return }
        let realSelectionCount = subtitles.filter { selectedIDs.contains($0.id) && !$0.isGap }.count
        guard realSelectionCount > 0 else { return }

        let before = subtitles
        subtitles.removeAll { selectedIDs.contains($0.id) }
        subtitles = SubtitleTimelineRows.renumber(subtitles)
        syncVoiceScriptRecordingState(
            replacing: nil,
            removing: Array(selectedIDs)
        )
        if let selectedSubtitleID, selectedIDs.contains(selectedSubtitleID) {
            self.selectedSubtitleID = nil
        }
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.subtitleSelectionDeletedMessage
        logAutomation(
            "subtitle_selection_deleted",
            fields: [
                "selection_count": .int(realSelectionCount),
                "status": .string("ok")
            ]
        )
    }

    func adjustSubtitleBoundary(segmentID: UUID, edge: SubtitleBoundaryEdge, targetFrame: Int) {
        let before = subtitles
        let rows = adjustedSubtitleRows(from: before, segmentID: segmentID, edge: edge, targetFrame: targetFrame)
        guard rows != before else { return }
        subtitles = rows
        selectedSubtitleID = segmentID
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.segmentBoundaryAdjustedMessage
        logAutomation(
            "subtitle_boundary_adjusted",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "edge": .string(edge.rawValue),
                "target_frame": .int(targetFrame),
                "status": .string("ok")
            ]
        )
    }

    private func subtitleBoundaryDragSource(segmentID: UUID, edge: SubtitleBoundaryEdge) -> [SubtitleSegment] {
        subtitleBoundaryDragSource(segmentID: segmentID, edge: edge, behavior: .pairedBoundary)
    }

    private func subtitleBoundaryDragSource(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior
    ) -> [SubtitleSegment] {
        if let session = subtitleBoundaryDragSession,
           session.segmentID == segmentID,
           session.edge == edge,
           session.behavior == behavior {
            return session.originalSubtitles
        }
        let source = subtitles
        let dragContext = SubtitleBoundaryAdjustment.dragContext(
            from: source,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames
        )
        subtitleBoundaryDragSession = SubtitleBoundaryDragSession(
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            originalSubtitles: source,
            dragContext: dragContext
        )
        return source
    }

    private func adjustedSubtitleRows(
        from source: [SubtitleSegment],
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior = .pairedBoundary,
        targetFrame: Int
    ) -> [SubtitleSegment] {
        SubtitleBoundaryAdjustment.adjustedRows(
            from: source,
            segmentID: segmentID,
            edge: edge,
            targetFrame: targetFrame,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames,
            behavior: behavior,
            context: subtitleBoundaryDragSession?.dragContext
        )
    }

    private func subtitleSegmentMoveSource(segmentID: UUID) -> [SubtitleSegment] {
        if let session = subtitleSegmentMoveSession,
           session.segmentID == segmentID {
            return session.originalSubtitles
        }
        let source = subtitles
        let moveContext = SubtitleBoundaryAdjustment.dragContext(
            from: source,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames
        )
        subtitleSegmentMoveSession = SubtitleSegmentMoveSession(
            segmentID: segmentID,
            originalSubtitles: source,
            moveContext: moveContext
        )
        return source
    }

    private func subtitleSelectionMoveSource(_ selection: SubtitleSegmentSelectionActionState) -> [SubtitleSegment] {
        if let session = subtitleSelectionMoveSession,
           session.selection.selectedSegmentIDs == selection.selectedSegmentIDs,
           session.selection.anchorSegmentID == selection.anchorSegmentID {
            return session.originalSubtitles
        }
        let source = subtitles
        let moveContext = SubtitleBoundaryAdjustment.dragContext(
            from: source,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames
        )
        subtitleSelectionMoveSession = SubtitleSelectionMoveSession(
            selection: selection,
            originalSubtitles: source,
            moveContext: moveContext
        )
        return source
    }

    private func movedSubtitleRows(
        from source: [SubtitleSegment],
        segmentID: UUID,
        targetStartFrame: Int
    ) -> [SubtitleSegment] {
        SubtitleBoundaryAdjustment.movedRows(
            from: source,
            segmentID: segmentID,
            targetStartFrame: targetStartFrame,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames,
            context: subtitleSegmentMoveSession?.moveContext
        )
    }

    private func movedSubtitleSelectionRows(
        from source: [SubtitleSegment],
        selection: SubtitleSegmentSelectionActionState,
        targetStartFrame: Int
    ) -> [SubtitleSegment] {
        SubtitleBoundaryAdjustment.movedSelectionRows(
            from: source,
            selection: selection,
            targetStartFrame: targetStartFrame,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames,
            context: subtitleSelectionMoveSession?.moveContext
        )
    }

    func undoSubtitleEdit() {
        guard let previousSubtitles = subtitleEditHistory.undo(current: subtitles) else {
            canUndoSubtitleEdit = false
            canRedoSubtitleEdit = subtitleEditHistory.canRedo
            subtitleEditHistoryFocusTarget = nil
            statusMessage = AppUIStrings.subtitleUndoUnavailableMessage
            logAutomation("subtitle_edit_undo_unavailable", fields: ["status": .string("empty")])
            return
        }

        let focusTarget = SubtitleEditHistoryFocusResolver.resolve(
            before: subtitles,
            after: previousSubtitles,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames,
            preferredSelectedSubtitleID: selectedSubtitleID
        )
        subtitles = previousSubtitles
        selectedSubtitleID = focusTarget?.selectedSubtitleID
        canUndoSubtitleEdit = subtitleEditHistory.canUndo
        canRedoSubtitleEdit = subtitleEditHistory.canRedo
        subtitleEditHistoryFocusTarget = focusTarget
        refreshSubtitleUnsavedChanges()
        statusMessage = AppUIStrings.subtitleUndoAppliedMessage
        logAutomation(
            "subtitle_edit_undone",
            fields: [
                "segment_count": .int(subtitles.count),
                "remaining_undo_count": .int(subtitleEditHistory.undoSnapshots.count),
                "remaining_redo_count": .int(subtitleEditHistory.redoSnapshots.count),
                "status": .string("ok")
            ]
        )
    }

    func redoSubtitleEdit() {
        guard let nextSubtitles = subtitleEditHistory.redo(current: subtitles) else {
            canUndoSubtitleEdit = subtitleEditHistory.canUndo
            canRedoSubtitleEdit = false
            subtitleEditHistoryFocusTarget = nil
            statusMessage = AppUIStrings.subtitleRedoUnavailableMessage
            logAutomation("subtitle_edit_redo_unavailable", fields: ["status": .string("empty")])
            return
        }

        let focusTarget = SubtitleEditHistoryFocusResolver.resolve(
            before: subtitles,
            after: nextSubtitles,
            fps: videoState.normalizedFPS,
            totalFrames: editableTimelineTotalFrames,
            preferredSelectedSubtitleID: selectedSubtitleID
        )
        subtitles = nextSubtitles
        selectedSubtitleID = focusTarget?.selectedSubtitleID
        canUndoSubtitleEdit = subtitleEditHistory.canUndo
        canRedoSubtitleEdit = subtitleEditHistory.canRedo
        subtitleEditHistoryFocusTarget = focusTarget
        refreshSubtitleUnsavedChanges()
        statusMessage = AppUIStrings.subtitleRedoAppliedMessage
        logAutomation(
            "subtitle_edit_redone",
            fields: [
                "segment_count": .int(subtitles.count),
                "remaining_undo_count": .int(subtitleEditHistory.undoSnapshots.count),
                "remaining_redo_count": .int(subtitleEditHistory.redoSnapshots.count),
                "status": .string("ok")
            ]
        )
    }

    func requestSRTExport() {
        pendingSRTSavePurpose = .regular
        let adDecision = srtExportAdDecision
        let adRequest = AdMobAdUnitCatalog.request(for: adDecision, context: "srt_export")
        let currentFilename = activeSRTSaveFilename
        let saveAsFilename = SRTExport.nextSaveAsFilename(for: activeSRTSaveURL)
        let voiceScriptExportItems = voiceScriptState.recordingExportItems(
            for: subtitles,
            baseName: voiceScriptSaveBaseName
        )
        srtExportStatusBeforeRequest = statusMessage
        pendingSRTSaveAction = nil
        pendingSRTSaveFormat = nil
        subtitleSpeakerSavePrompt = nil
        logAutomation(
            "srt_export_requested",
            fields: [
                "subtitle_count": .int(subtitles.count),
                "ad_placement": .string(adDecision.placement.rawValue),
                "purchase_state": .string(adDecision.purchaseState),
                "ad_required": .bool(adDecision.shouldShowAd),
                "ad_format": .string(adDecision.format.rawValue),
                "required_watch_seconds": .int(adDecision.requiredWatchSeconds ?? 0),
                "voice_script_recording_count": .int(voiceScriptExportItems.count),
                "status": .string("ready")
            ]
        )
        if !voiceScriptExportItems.isEmpty {
            logAutomation(
                "voice_script_export_plan_ready",
                fields: [
                    "recording_count": .int(voiceScriptExportItems.count),
                    "base_name": .string(voiceScriptSaveBaseName),
                    "first_output_filename": .string(voiceScriptExportItems.first?.outputFileName ?? ""),
                    "last_output_filename": .string(voiceScriptExportItems.last?.outputFileName ?? ""),
                    "status": .string("ok")
                ]
            )
        }

        pendingSRTExportAdRequest = adRequest
        guard adRequest.shouldShowAd else {
            routeConfirmedSRTSave(.save)
            return
        }

        srtExportAdGatePresentation = ExportAdGatePresentation.presentation(
            for: adRequest,
            changedSubtitleCount: unsavedSubtitleChanges.changedSegmentCount,
            textChangeCount: unsavedSubtitleChanges.textChangedIDs.count,
            timingChangeCount: unsavedSubtitleChanges.timingChangedIDs.count,
            currentFilename: currentFilename,
            saveAsFilename: saveAsFilename
        )
        statusMessage = AppUIStrings.srtExportAdGateReadyMessage

        preloadAdIfNeeded(adRequest)
    }

    func requestFCPXMLExport(videoMode: FinalCutProjectExportVideoMode = .ipad) {
        pendingFCPXMLVideoMode = videoMode
        guard featureAccessSnapshot.finalCutProjectExport.isVisible else {
            statusMessage = AppUIStrings.fcpxmlExportUnavailableMessage
            logAutomation(
                "fcpxml_export_requested",
                fields: [
                    "status": .string("blocked"),
                    "video_mode": .string(videoMode.rawValue),
                    "reason": .string("hidden_in_current_surface")
                ]
            )
            return
        }

        guard PremiumFeatureAccessPolicy.isUnlocked(.finalCutProjectExport, state: monetizationState) else {
            statusMessage = AppUIStrings.fcpxmlExportPremiumRequiredMessage
            requestPremiumFeaturePrompt(.finalCutProjectExport)
            logAutomation(
                "fcpxml_export_requested",
                fields: [
                    "status": .string("premium_required"),
                    "video_mode": .string(videoMode.rawValue),
                    "purchase_state": .string(monetizationState.purchaseStateForLogging)
                ]
            )
            return
        }

        if isSubtitleVideoExportInProgress {
            statusMessage = inProgressStatusMessage(for: subtitleVideoExportOperation)
            logAutomation(
                "fcpxml_export_requested",
                fields: [
                    "status": .string("ignored"),
                    "video_mode": .string(videoMode.rawValue),
                    "reason": .string("already_running"),
                    "active_operation": .string(exportProgressOperationName(subtitleVideoExportOperation))
                ]
            )
            return
        }

        if videoMode.includesVideoReference, selectedVideoURL == nil, selectedPhotoLibraryVideoIdentifier != nil {
            statusMessage = AppUIStrings.fcpxmlExportPhotosUnsupportedMessage
            logAutomation(
                "fcpxml_export_requested",
                fields: [
                    "status": .string("validation_failed"),
                    "video_mode": .string(videoMode.rawValue),
                    "reason": .string("photos_media_reference")
                ]
            )
            return
        }

        guard let video = fallbackFinalCutProjectExportVideo else {
            statusMessage = AppUIStrings.fcpxmlExportNoVideoMessage
            logAutomation(
                "fcpxml_export_requested",
                fields: [
                    "status": .string("validation_failed"),
                    "video_mode": .string(videoMode.rawValue),
                    "reason": .string("missing_files_video")
                ]
            )
            return
        }

        if videoMode.includesVideoReference, video.fileURL == nil {
            statusMessage = AppUIStrings.fcpxmlExportNoVideoMessage
            logAutomation(
                "fcpxml_export_requested",
                fields: [
                    "status": .string("validation_failed"),
                    "video_mode": .string(videoMode.rawValue),
                    "reason": .string("missing_files_video_reference")
                ]
            )
            return
        }

        let exportSubtitles = correctedSubtitlesForCurrentFPS()
        guard exportSubtitles.contains(where: { !$0.isGap && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            statusMessage = AppUIStrings.fcpxmlExportNoSubtitleMessage
            logAutomation(
                "fcpxml_export_requested",
                fields: [
                    "status": .string("validation_failed"),
                    "video_mode": .string(videoMode.rawValue),
                    "reason": .string("no_subtitles")
                ]
            )
            return
        }

        clearPreparedFCPXMLExport(removeFile: true)
        pendingSRTSavePurpose = .regular
        pendingSRTSaveAction = nil
        pendingSRTSaveFormat = .plain
        pendingSRTExportAdRequest = nil
        srtExportAdGatePresentation = nil
        subtitleSpeakerSavePrompt = nil
        isSRTExportPresented = false
        statusMessage = AppUIStrings.fcpxmlExportPreparingMessage

        do {
            let exportDirectoryURL = try FinalCutProjectExport.makeTemporaryExportDirectory()
            fcpxmlExportPreparedDirectoryURL = exportDirectoryURL
            let srtURL = try writeTemporaryFCPXMLSidecar(
                subtitles: exportSubtitles,
                video: video,
                directoryURL: exportDirectoryURL
            )
            fcpxmlExportPreparedSidecarURL = srtURL
            logAutomation(
                "fcpxml_sidecar_auto_saved",
                fields: [
                    "status": .string("ok"),
                    "video_mode": .string(videoMode.rawValue),
                    "subtitle_count": .int(exportSubtitles.filter { !$0.isGap }.count),
                    "srt_filename": .string(AutomationLogger.pathTail(srtURL))
                ]
            )
            prepareFCPXMLExport(
                afterSavingSRTTo: srtURL,
                videoMode: videoMode,
                exportDirectoryURL: exportDirectoryURL,
                subtitles: exportSubtitles
            )
        } catch {
            pendingSRTSaveFormat = nil
            clearPreparedFCPXMLExport(removeFile: true)
            statusMessage = AppUIStrings.fcpxmlExportFailed(error.localizedDescription)
            logAutomation(
                "fcpxml_export_failed",
                fields: [
                    "status": .string("error"),
                    "video_mode": .string(videoMode.rawValue),
                    "reason": .string(error.localizedDescription)
                ]
            )
        }
    }

    func requestLumaExport(action: LumaProjectAction) {
        guard featureAccessSnapshot.lumaTools.isVisible else {
            statusMessage = AppUIStrings.lumaProjectUnavailableMessage
            logAutomation(
                "luma_export_requested",
                fields: [
                    "status": .string("blocked"),
                    "action": .string(action.rawValue),
                    "reason": .string("hidden_in_current_surface")
                ]
            )
            return
        }

        guard PremiumFeatureAccessPolicy.isUnlocked(.lumaTools, state: monetizationState) else {
            statusMessage = AppUIStrings.lumaProjectPremiumRequiredMessage
            requestPremiumFeaturePrompt(.lumaTools)
            logAutomation(
                "luma_export_requested",
                fields: [
                    "status": .string("premium_required"),
                    "action": .string(action.rawValue),
                    "purchase_state": .string(monetizationState.purchaseStateForLogging)
                ]
            )
            return
        }

        guard !isSubtitleVideoExportInProgress else {
            statusMessage = inProgressStatusMessage(for: subtitleVideoExportOperation)
            return
        }

        let exportSubtitles = correctedSubtitlesForCurrentFPS()
        guard exportSubtitles.contains(where: { !$0.isGap && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            statusMessage = AppUIStrings.lumaProjectNoSubtitleMessage
            logAutomation(
                "luma_export_requested",
                fields: [
                    "status": .string("validation_failed"),
                    "action": .string(action.rawValue),
                    "reason": .string("no_subtitles")
                ]
            )
            return
        }

        clearPreparedLumaExport(removeFiles: true)
        switch action {
        case .addToProject:
            importPickerMode = .lumaProject
            isImportPickerPresented = true
            statusMessage = AppUIStrings.lumaProjectPreparingMessage
        case .newProject:
            prepareLumaNewProjectExport(subtitles: exportSubtitles)
        }
    }

    func handleLumaProjectPickerResult(_ result: Result<[URL], Error>) {
        importPickerMode = .files
        switch result {
        case .success(let urls):
            guard let selectedURL = urls.first else {
                statusMessage = AppUIStrings.lumaProjectUnsupportedMessage
                return
            }
            do {
                let workingDirectoryURL = try LumaProjectExport.makeTemporaryExportDirectory()
                let workingProjectURL = try LumaProjectExport.duplicateSelectedProject(
                    from: selectedURL,
                    into: workingDirectoryURL
                )
                let summary = try LumaProjectExport.inspectProject(at: workingProjectURL)
                lumaPreparedDirectoryURL = workingDirectoryURL
                let prompt = makeLumaTrackPrompt(
                    summary: summary,
                    workingProjectURL: workingProjectURL,
                    workingDirectoryURL: workingDirectoryURL
                )
                if prompt.options.count == 1, let onlyOption = prompt.options.first, !onlyOption.createsNewTrack {
                    try applyLumaTrackPrompt(prompt, option: onlyOption)
                } else {
                    lumaTrackPrompt = prompt
                    statusMessage = AppUIStrings.lumaProjectPreparingMessage
                }
                logAutomation(
                    "luma_project_inspected",
                    fields: [
                        "status": .string("ok"),
                        "project_title": .string(summary.projectTitle),
                        "empty_overlay_count": .int(summary.emptyOverlayTrackOffsets.count),
                        "occupied_overlay_count": .int(summary.occupiedOverlayTrackOffsets.count)
                    ]
                )
            } catch {
                clearPreparedLumaExport(removeFiles: true)
                statusMessage = (error as? LocalizedError)?.errorDescription ?? AppUIStrings.lumaProjectFailed(error.localizedDescription)
                logAutomation(
                    "luma_project_inspected",
                    fields: [
                        "status": .string("error"),
                        "reason": .string(error.localizedDescription)
                    ]
                )
            }
        case .failure(let error):
            clearPreparedLumaExport(removeFiles: true)
            let nsError = error as NSError
            if nsError.domain == NSCocoaErrorDomain, nsError.code == CocoaError.userCancelled.rawValue {
                statusMessage = AppUIStrings.lumaProjectExportCancelledMessage
            } else {
                statusMessage = AppUIStrings.lumaProjectFailed(error.localizedDescription)
            }
        }
    }

    func cancelLumaTrackPrompt() {
        lumaTrackPrompt = nil
        clearPreparedLumaExport(removeFiles: true)
        statusMessage = AppUIStrings.lumaProjectExportCancelledMessage
    }

    func confirmLumaTrackPrompt(optionID: String) {
        guard let prompt = lumaTrackPrompt,
              let option = prompt.options.first(where: { $0.id == optionID }) else {
            return
        }
        lumaTrackPrompt = nil
        do {
            try applyLumaTrackPrompt(prompt, option: option)
        } catch {
            clearPreparedLumaExport(removeFiles: true)
            statusMessage = (error as? LocalizedError)?.errorDescription ?? AppUIStrings.lumaProjectFailed(error.localizedDescription)
            logAutomation(
                "luma_project_injected",
                fields: [
                    "status": .string("error"),
                    "reason": .string(error.localizedDescription)
                ]
            )
        }
    }

    private func applyLumaTrackPrompt(
        _ prompt: LumaProjectTrackPromptState,
        option: LumaProjectTrackOption
    ) throws {
        let exportSubtitles = correctedSubtitlesForCurrentFPS()
        try LumaProjectExport.injectSubtitles(
            into: prompt.workingProjectURL,
            targetTrackOffset: option.targetTrackOffset,
            createNewTrackIfNeeded: option.createsNewTrack,
            subtitles: exportSubtitles,
            styleSettings: subtitleStyleSettings
        )
        completePreparedLumaExport(
            primaryURL: prompt.workingProjectURL,
            exportURLs: [prompt.workingProjectURL]
        )
        statusMessage = AppUIStrings.lumaProjectInjectedMessage
        logAutomation(
            "luma_project_injected",
            fields: [
                "status": .string("ok"),
                "project_title": .string(prompt.projectTitle),
                "target_track_offset": .int(option.targetTrackOffset ?? -1),
                "created_track": .bool(option.createsNewTrack),
                "cue_count": .int(prompt.cueCount)
            ]
        )
    }

    func handleLumaExportPickerCompletion(_ result: Result<[URL], Error>) {
        let preparedURL = lumaPreparedPrimaryURL
        isLumaExportPickerPresented = false
        switch result {
        case .success(let urls):
            statusMessage = AppUIStrings.lumaProjectExportCompletedMessage
            logAutomation(
                "luma_export_completed",
                fields: [
                    "status": .string("ok"),
                    "output_filenames": .string(urls.map { AutomationLogger.pathTail($0) }.joined(separator: ","))
                ]
            )
        case .failure(let error):
            let nsError = error as NSError
            if nsError.domain == NSCocoaErrorDomain, nsError.code == CocoaError.userCancelled.rawValue {
                statusMessage = AppUIStrings.lumaProjectExportCancelledMessage
                logAutomation("luma_export_completed", fields: ["status": .string("cancelled")])
            } else {
                statusMessage = AppUIStrings.lumaProjectFailed(error.localizedDescription)
                logAutomation(
                    "luma_export_completed",
                    fields: [
                        "status": .string("error"),
                        "reason": .string(error.localizedDescription)
                    ]
                )
            }
        }

        if preparedURL == lumaPreparedPrimaryURL {
            clearPreparedLumaExport(removeFiles: true)
        }
    }

    func continueSRTExportAfterAdGate() {
        continueSRTExport(afterChoosing: .save)
    }

    func continueSRTSaveAsAfterAdGate() {
        continueSRTExport(afterChoosing: .saveAs)
    }

    private func continueSRTExport(afterChoosing action: SRTSaveAction) {
        pendingSRTSaveAction = action
        guard let adRequest = pendingSRTExportAdRequest else {
            routeConfirmedSRTSave(action)
            return
        }
        showSRTExportAdRequest(adRequest)
    }

    func cancelSRTExportAdGate() {
        pendingSRTSaveAction = nil
        pendingSRTSaveFormat = nil
        pendingSRTExportAdRequest = nil
        srtExportAdGatePresentation = nil
        subtitleSpeakerSavePrompt = nil
        if let previousStatus = srtExportStatusBeforeRequest {
            statusMessage = previousStatus
        } else {
            statusMessage = AppUIStrings.srtExportAdGateCancelledMessage
        }
        srtExportStatusBeforeRequest = nil
        logAutomation(
            "srt_export_ad_gate_cancelled",
            fields: [
                "placement": .string(MonetizationAdPlacement.srtExport.rawValue),
                "status": .string("cancelled")
            ]
        )
    }

    func continueSubtitleVideoExportAfterAdGate() {
        guard let pending = pendingSubtitleVideoExportAdGate else {
            subtitleVideoExportAdGatePresentation = nil
            return
        }

        showSubtitleVideoExportAdRequest(pending.request)
    }

    func cancelSubtitleVideoExportAdGate() {
        pendingSubtitleVideoExportAdGate = nil
        subtitleVideoExportAdGatePresentation = nil
        statusMessage = AppUIStrings.subtitleVideoExportCancelledMessage
        logAutomation(
            "subtitle_video_export_ad_gate_cancelled",
            fields: [
                "placement": .string(MonetizationAdPlacement.subtitleVideoExport.rawValue),
                "status": .string("cancelled")
            ]
        )
    }

    private func handleSubtitleVideoExportAdGateResult(
        _ result: AdMobAdapterResult,
        request: AdMobAdapterRequest
    ) {
        logAdAdapterResult(result, request: request)
        guard let pending = pendingSubtitleVideoExportAdGate else {
            subtitleVideoExportAdGatePresentation = nil
            return
        }
        if let sampleRequest = internalSampleFallbackRequestIfNeeded(after: result, request: request) {
            pendingSubtitleVideoExportAdGate = PendingSubtitleVideoExportAdGate(
                request: sampleRequest,
                styleSettings: pending.styleSettings,
                widthMode: pending.widthMode,
                customWidth: pending.customWidth
            )
            if let presentation = subtitleVideoExportAdGatePresentation {
                subtitleVideoExportAdGatePresentation = ExportAdGatePresentation(
                    placement: presentation.placement,
                    purchaseState: presentation.purchaseState,
                    format: presentation.format,
                    requiredWatchSeconds: presentation.requiredWatchSeconds,
                    adUnitID: sampleRequest.adUnit?.adUnitID ?? "",
                    changedSubtitleCount: presentation.changedSubtitleCount,
                    textChangeCount: presentation.textChangeCount,
                    timingChangeCount: presentation.timingChangeCount,
                    currentFilename: presentation.currentFilename,
                    saveAsFilename: presentation.saveAsFilename
                )
            }
            showSubtitleVideoExportAdRequest(sampleRequest)
            return
        }
        let shouldContinueWithoutAd = shouldContinueExportAfterUnavailableAd(result, request: request)
        guard result.adAllowedToContinue || shouldContinueWithoutAd else {
            statusMessage = AppUIStrings.subtitleVideoExportAdGateUnavailableMessage
            pendingSubtitleVideoExportAdGate = nil
            subtitleVideoExportAdGatePresentation = nil
            return
        }

        pendingSubtitleVideoExportAdGate = nil
        subtitleVideoExportAdGatePresentation = nil
        if result.adAllowedToContinue {
            statusMessage = AppUIStrings.subtitleVideoExportAdGateCompletedMessage
        }
        requestSubtitleVideoExport(
            styleSettings: pending.styleSettings,
            widthMode: pending.widthMode,
            customWidth: pending.customWidth,
            bypassesAdGate: true
        )
    }

    private func handleSRTExportAdGateResult(
        _ result: AdMobAdapterResult,
        request: AdMobAdapterRequest
    ) {
        logAdAdapterResult(result, request: request)
        if let sampleRequest = internalSampleFallbackRequestIfNeeded(after: result, request: request) {
            pendingSRTExportAdRequest = sampleRequest
            if let presentation = srtExportAdGatePresentation {
                srtExportAdGatePresentation = ExportAdGatePresentation(
                    placement: presentation.placement,
                    purchaseState: presentation.purchaseState,
                    format: presentation.format,
                    requiredWatchSeconds: presentation.requiredWatchSeconds,
                    adUnitID: sampleRequest.adUnit?.adUnitID ?? "",
                    changedSubtitleCount: presentation.changedSubtitleCount,
                    textChangeCount: presentation.textChangeCount,
                    timingChangeCount: presentation.timingChangeCount,
                    currentFilename: presentation.currentFilename,
                    saveAsFilename: presentation.saveAsFilename
                )
            }
            showSRTExportAdRequest(sampleRequest)
            return
        }
        let shouldContinueWithoutAd = shouldContinueExportAfterUnavailableAd(result, request: request)
        guard result.adAllowedToContinue || shouldContinueWithoutAd else {
            statusMessage = AppUIStrings.srtExportAdGateUnavailableMessage
            pendingSRTSaveAction = nil
            pendingSRTSaveFormat = nil
            pendingSRTExportAdRequest = nil
            srtExportAdGatePresentation = nil
            srtExportStatusBeforeRequest = nil
            subtitleSpeakerSavePrompt = nil
            return
        }

        if result.adAllowedToContinue {
            statusMessage = AppUIStrings.srtExportAdGateCompletedMessage
        }
        pendingSRTExportAdRequest = nil
        srtExportAdGatePresentation = nil
        routeConfirmedSRTSave(pendingSRTSaveAction ?? .save)
    }

    private func showSRTExportAdRequest(_ request: AdMobAdapterRequest) {
        if request.adUnit?.provider == .placeholder {
            let result = PlaceholderAdMobAdapter.immediateShowResult(for: request)
            handleSRTExportAdGateResult(result, request: request)
            return
        }

        let adMobAdServing = adMobAdServing
        Task { [weak self] in
            let result = await adMobAdServing.showAd(request)
            self?.handleSRTExportAdGateResult(result, request: request)
        }
    }

    private func showSubtitleVideoExportAdRequest(_ request: AdMobAdapterRequest) {
        if request.adUnit?.provider == .placeholder {
            let result = PlaceholderAdMobAdapter.immediateShowResult(for: request)
            handleSubtitleVideoExportAdGateResult(result, request: request)
            return
        }

        let adMobAdServing = adMobAdServing
        Task { [weak self] in
            let result = await adMobAdServing.showAd(request)
            self?.handleSubtitleVideoExportAdGateResult(result, request: request)
        }
    }

    private func internalSampleFallbackRequestIfNeeded(
        after result: AdMobAdapterResult,
        request: AdMobAdapterRequest
    ) -> AdMobAdapterRequest? {
        guard appEnvironment.isInternalBuild,
              (result.status == .unavailable || result.status == .failed),
              request.shouldShowAd,
              let adUnit = request.adUnit,
              adUnit.provider == .admob,
              !adUnit.isTestUnit else {
            return nil
        }

        let sampleAdUnitID: String
        switch request.format {
        case .shortInterstitial:
            sampleAdUnitID = AdMobRuntimeConfiguration.sampleInterstitialAdUnitID
        case .rewardedThirtySeconds:
            sampleAdUnitID = AdMobRuntimeConfiguration.sampleRewardedExportAdUnitID
        case .none, .banner:
            return nil
        }

        let sampleUnit = AdMobAdapterAdUnit(
            placement: request.placement,
            format: request.format,
            adUnitID: sampleAdUnitID,
            provider: .admob,
            isTestUnit: true
        )
        let sampleRequest = AdMobAdapterRequest(
            decision: MonetizationAdDecision(
                placement: request.placement,
                purchaseState: request.purchaseState,
                shouldShowAd: request.shouldShowAd,
                format: request.format,
                requiredWatchSeconds: request.requiredWatchSeconds,
                reason: "internal_sample_fallback"
            ),
            adUnit: sampleUnit,
            context: request.context
        )
        logAutomation(
            "export_ad_gate_internal_sample_fallback_requested",
            fields: [
                "placement": .string(request.placement.rawValue),
                "purchase_state": .string(request.purchaseState),
                "ad_format": .string(request.format.rawValue),
                "live_ad_unit_id": .string(adUnit.adUnitID),
                "sample_ad_unit_id": .string(sampleAdUnitID),
                "status": .string(result.status.rawValue),
                "context": .string(request.context)
            ]
        )
        return sampleRequest
    }

    private func shouldContinueExportAfterUnavailableAd(
        _ result: AdMobAdapterResult,
        request: AdMobAdapterRequest
    ) -> Bool {
        guard result.status == .unavailable || result.status == .failed else {
            return false
        }

        logAutomation(
            "export_ad_gate_fallback_used",
            fields: [
                "placement": .string(request.placement.rawValue),
                "purchase_state": .string(request.purchaseState),
                "ad_format": .string(request.format.rawValue),
                "provider": .string(result.provider.rawValue),
                "status": .string(result.status.rawValue),
                "context": .string(request.context)
            ]
        )
        return true
    }

    private func routeConfirmedSRTSave(_ action: SRTSaveAction) {
        pendingSRTSaveAction = action
        if shouldPromptForSpeakerTaggedSRTSave {
            subtitleSpeakerSavePrompt = SubtitleSpeakerSavePromptState(
                suggestedMode: configuredSRTSaveFormat,
                targetFilename: action == .save
                    ? activeSRTSaveFilename
                    : SRTExport.nextSaveAsFilename(for: activeSRTSaveURL)
            )
            return
        }

        performConfirmedSRTSave(
            action,
            saveFormat: canUseSpeakerColorTaggedSRT ? configuredSRTSaveFormat : .plain
        )
    }

    private var shouldPromptForSpeakerTaggedSRTSave: Bool {
        canUseSpeakerColorTaggedSRT && hasSpeakerAssignedSubtitles
    }

    func confirmSpeakerTaggedSRTSave(useSpeakerColors: Bool) {
        guard let action = pendingSRTSaveAction else { return }
        let selectedFormat: SRTSpeakerColorMode = useSpeakerColors ? .speakerColorTags : .plain
        subtitleSpeakerSavePrompt = nil
        performConfirmedSRTSave(action, saveFormat: selectedFormat)
    }

    func cancelSpeakerTaggedSRTSavePrompt() {
        subtitleSpeakerSavePrompt = nil
        pendingSRTSaveAction = nil
        pendingSRTSaveFormat = nil
        if let previousStatus = srtExportStatusBeforeRequest {
            statusMessage = previousStatus
        } else {
            statusMessage = AppUIStrings.srtExportAdGateCancelledMessage
        }
    }

    private func performConfirmedSRTSave(
        _ action: SRTSaveAction,
        saveFormat: SRTSpeakerColorMode
    ) {
        pendingSRTSaveFormat = saveFormat
        switch action {
        case .save:
            if saveLoadedAISSProjectFinalTrackIfNeeded() {
                return
            }
            if saveSelectedSRTIfNeeded() {
                return
            }
            presentSRTExporter(
                defaultFilename: SRTExport.defaultFilename(for: activeSRTSaveURL),
                action: action
            )
        case .saveAs:
            presentSRTExporter(
                defaultFilename: SRTExport.nextSaveAsFilename(for: activeSRTSaveURL),
                action: action
            )
        }
    }

    private func presentSRTExporter(defaultFilename: String, action: SRTSaveAction) {
        pendingSRTSaveAction = action
        srtExportFilename = defaultFilename
        statusMessage = AppUIStrings.srtExportRequestedMessage
        isSRTExportPresented = true
    }

    @discardableResult
    func saveLoadedAISSProjectFinalTrackIfNeeded() -> Bool {
        guard loadedAISSProjectURL != nil || projectEditableFinalTrackURL != nil else {
            return false
        }

        let trackURL = projectEditableFinalTrackURL ?? selectedSrtURL
        let didAccess = trackURL?.startAccessingSecurityScopedResource() ?? false
        defer {
            if didAccess {
                trackURL?.stopAccessingSecurityScopedResource()
            }
        }

        do {
            let result = try AISSProjectFinalTrackSaver.saveFinalTrack(
                subtitles: subtitles,
                to: trackURL,
                speakerColorMode: effectiveSRTSaveFormat,
                styleSettings: subtitleStyleSettings.normalized,
                preserving: projectReferenceTracks
            )
            syncSubtitleMetadataSidecarIfPossible(
                to: result.trackURL,
                mode: "project_final_track"
            )
            isSRTExportPresented = false
            srtExportStatusBeforeRequest = nil
            pendingSRTSaveAction = nil
            pendingSRTSaveFormat = nil
            subtitleSpeakerSavePrompt = nil
            removeAutosaveBackupIfPossible(reason: .explicitSave)
            clearSubtitleAutosaveRecoveryOverride()
            resetSubtitleSaveBaseline()
            statusMessage = AppUIStrings.projectFinalTrackSavedMessage(result.trackURL.lastPathComponent)
            let saveAction = SRTSaveAction.save
            logAutomation(
                "aiss_project_final_srt_saved",
                fields: [
                    "project_filename": .string(loadedAISSProjectURL.map(AutomationLogger.pathTail) ?? ""),
                    "filename": .string(AutomationLogger.pathTail(result.trackURL)),
                    "subtitle_count": .int(result.subtitleCount),
                    "reference_track_count": .int(result.referenceTrackCount),
                    "save_action": .string(saveAction.rawValue),
                    "status": .string("ok")
                ]
            )
            exportVoiceScriptRecordingsIfNeeded(
                afterSavingSRTTo: result.trackURL,
                saveAction: saveAction,
                saveMode: "project_final_track"
            )
        } catch {
            isSRTExportPresented = false
            srtExportStatusBeforeRequest = nil
            pendingSRTSaveAction = nil
            pendingSRTSaveFormat = nil
            subtitleSpeakerSavePrompt = nil
            statusMessage = AppUIStrings.projectFinalTrackSaveFailed(error.localizedDescription)
            logAutomation(
                "aiss_project_final_srt_save_failed",
                fields: [
                    "project_filename": .string(loadedAISSProjectURL.map(AutomationLogger.pathTail) ?? ""),
                    "filename": .string(trackURL.map(AutomationLogger.pathTail) ?? ""),
                    "subtitle_count": .int(subtitles.count),
                    "reference_track_count": .int(projectReferenceTracks.count),
                    "save_action": .string(SRTSaveAction.save.rawValue),
                    "status": .string("error"),
                    "reason": .string(error.localizedDescription)
                ]
            )
        }
        return true
    }

    @discardableResult
    private func saveSelectedSRTIfNeeded() -> Bool {
        guard loadedAISSProjectURL == nil,
              projectEditableFinalTrackURL == nil,
              let selectedSrtURL else {
            return false
        }

        let didAccess = selectedSrtURL.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                selectedSrtURL.stopAccessingSecurityScopedResource()
            }
        }

        do {
            try srtExportContent(for: effectiveSRTSaveFormat).write(to: selectedSrtURL, atomically: true, encoding: .utf8)
            syncSubtitleMetadataSidecarIfPossible(
                to: selectedSrtURL,
                mode: "direct"
            )
            isSRTExportPresented = false
            completeSRTSaveSuccess(to: selectedSrtURL, mode: "direct")
        } catch {
            isSRTExportPresented = false
            completeSRTSaveFailure(error, mode: "direct")
        }
        return true
    }

    private func completeSRTSaveSuccess(to url: URL, mode: String) {
        let saveAction = pendingSRTSaveAction ?? .save
        statusMessage = AppUIStrings.srtExportCompletedMessage(url.lastPathComponent)
        srtExportStatusBeforeRequest = nil
        pendingSRTSaveAction = nil
        pendingSRTSaveFormat = nil
        subtitleSpeakerSavePrompt = nil
        removeAutosaveBackupIfPossible(reason: .explicitSave)
        clearSubtitleAutosaveRecoveryOverride()
        resetSubtitleSaveBaseline()
        logAutomation(
            "srt_export_completed",
            fields: [
                "filename": .string(AutomationLogger.pathTail(url)),
                "subtitle_count": .int(subtitles.count),
                "save_action": .string(saveAction.rawValue),
                "save_mode": .string(mode),
                "status": .string("ok")
            ]
        )
        exportVoiceScriptRecordingsIfNeeded(
            afterSavingSRTTo: url,
            saveAction: saveAction,
            saveMode: mode
        )
    }

    private func exportVoiceScriptRecordingsIfNeeded(
        afterSavingSRTTo srtURL: URL,
        saveAction: SRTSaveAction,
        saveMode: String
    ) {
        let plannedItems = voiceScriptState.recordingExportItems(
            for: subtitles,
            baseName: voiceScriptSaveBaseName
        )
        guard !plannedItems.isEmpty else { return }

        let parentDirectoryURL = srtURL.deletingLastPathComponent()
        let state = voiceScriptState
        let currentSubtitles = subtitles
        let baseName = voiceScriptSaveBaseName
        let recordedPlannedCount = plannedItems.count
        let saveActionValue = saveAction.rawValue
        let saveModeValue = saveMode
        let shouldLog = !previewMode
        let logger = automationLogger

        Task.detached(priority: .utility) {
            do {
                let result = try await state.exportRecordings(
                    for: currentSubtitles,
                    baseName: baseName,
                    to: parentDirectoryURL
                )
                await MainActor.run {
                    if shouldLog {
                        logger(
                            "voice_script_recordings_exported",
                            [
                                "save_action": .string(saveActionValue),
                                "save_mode": .string(saveModeValue),
                                "recording_count": .int(result.files.count),
                                "skipped_missing_file_count": .int(result.skippedMissingFileCount),
                                "output_directory": .string(AutomationLogger.pathTail(result.outputDirectoryURL)),
                                "first_output_filename": .string(result.files.first?.outputURL.lastPathComponent ?? ""),
                                "last_output_filename": .string(result.files.last?.outputURL.lastPathComponent ?? ""),
                                "mixdown_output_filename": .string(result.mixdownOutputURL?.lastPathComponent ?? ""),
                                "mixdown_exported": .bool(result.mixdownOutputURL != nil),
                                "status": .string("ok")
                            ]
                        )
                    }
                }
            } catch VoiceScriptRecordingExportError.noRecordings {
                await MainActor.run {
                    if shouldLog {
                        logger(
                            "voice_script_recordings_export_skipped",
                            [
                                "save_action": .string(saveActionValue),
                                "save_mode": .string(saveModeValue),
                                "reason": .string("no_recordings"),
                                "status": .string("skipped")
                            ]
                        )
                    }
                }
            } catch VoiceScriptRecordingExportError.emptyExport {
                await MainActor.run {
                    if shouldLog {
                        logger(
                            "voice_script_recordings_export_skipped",
                            [
                                "save_action": .string(saveActionValue),
                                "save_mode": .string(saveModeValue),
                                "planned_count": .int(recordedPlannedCount),
                                "reason": .string("all_missing_temp_files"),
                                "status": .string("skipped")
                            ]
                        )
                    }
                }
            } catch {
                await MainActor.run {
                    if shouldLog {
                        logger(
                            "voice_script_recordings_export_failed",
                            [
                                "save_action": .string(saveActionValue),
                                "save_mode": .string(saveModeValue),
                                "planned_count": .int(recordedPlannedCount),
                                "reason": .string(error.localizedDescription),
                                "status": .string("error")
                            ]
                        )
                    }
                }
            }
        }
    }

    private func completeSRTSaveFailure(_ error: Error, mode: String) {
        let saveAction = pendingSRTSaveAction?.rawValue ?? SRTSaveAction.save.rawValue
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain, nsError.code == CocoaError.userCancelled.rawValue {
            if let previousStatus = srtExportStatusBeforeRequest {
                statusMessage = previousStatus
            }
            srtExportStatusBeforeRequest = nil
            pendingSRTSaveAction = nil
            pendingSRTSaveFormat = nil
            subtitleSpeakerSavePrompt = nil
            logAutomation(
                "srt_export_cancelled",
                fields: [
                    "subtitle_count": .int(subtitles.count),
                    "save_action": .string(saveAction),
                    "save_mode": .string(mode),
                    "status": .string("cancelled")
                ]
            )
            return
        }

        srtExportStatusBeforeRequest = nil
        pendingSRTSaveAction = nil
        pendingSRTSaveFormat = nil
        subtitleSpeakerSavePrompt = nil
        statusMessage = AppUIStrings.srtExportFailed(error.localizedDescription)
        logAutomation(
            "srt_export_failed",
            fields: [
                "subtitle_count": .int(subtitles.count),
                "save_action": .string(saveAction),
                "save_mode": .string(mode),
                "status": .string("error"),
                "reason": .string(error.localizedDescription)
            ]
        )
    }

    private func logAdAdapterResult(_ result: AdMobAdapterResult, request: AdMobAdapterRequest) {
        logAutomation(
            "ad_adapter_result",
            fields: [
                "provider": .string(result.provider.rawValue),
                "placement": .string(result.placement.rawValue),
                "ad_format": .string(result.format.rawValue),
                "ad_unit_id": .string(result.adUnitID),
                "status": .string(result.status.rawValue),
                "required_watch_seconds": .int(result.requiredWatchSeconds ?? 0),
                "purchase_state": .string(request.purchaseState),
                "context": .string(request.context)
            ]
        )
    }

    private func preloadAdIfNeeded(_ request: AdMobAdapterRequest) {
        guard request.shouldShowAd,
              request.adUnit?.provider == .admob,
              ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else {
            return
        }

        let adMobAdServing = adMobAdServing
        Task { [weak self] in
            let result = await adMobAdServing.prepareAd(request)
            guard let self else { return }
            self.logAdAdapterResult(result, request: request)
        }
    }

    func updateMonetizationState(_ newState: MonetizationState) {
        baseMonetizationState = newState
        let resolvedState = monetizationManager.resolvedState(from: newState)
        refreshFeatureAccessSnapshot()
        guard monetizationState != resolvedState else { return }
        monetizationState = resolvedState
        refreshFeatureAccessSnapshot()
        let adDecision = srtExportAdDecision
        logAutomation(
            "purchase_state_changed",
            fields: [
                "entitlement": .string(MonetizationEntitlement.removeAds.rawValue),
                "state": .string(resolvedState.removeAdsStatus.rawValue),
                "source": .string(resolvedState.source.rawValue),
                "purchase_state": .string(resolvedState.purchaseStateForLogging),
                "ads_removed": .bool(resolvedState.removesAds),
                "srt_export_ad_required": .bool(adDecision.shouldShowAd),
                "srt_export_ad_format": .string(adDecision.format.rawValue),
                "status": .string("ok")
            ]
        )
    }

    var surfaceMode: ProductSurfaceMode {
        productManager.surfaceMode
    }

    func updateInternalProductSurfaceMode(_ mode: ProductSurfaceMode) {
        guard appEnvironment.isInternalBuild else { return }
        productManager.updateSurfaceMode(mode)
        applyInternalBuildConfigurationChange(status: "product_surface_updated")
    }

    func updateInternalAccessMode(_ mode: InternalAccessMode) {
        guard appEnvironment.isInternalBuild else { return }
        monetizationManager.updateAccessMode(mode)
        applyInternalBuildConfigurationChange(status: "access_mode_updated")
    }

    func resetInternalBuildConfiguration() {
        guard appEnvironment.isInternalBuild else { return }
        productManager.resetToChannelDefaults()
        monetizationManager.resetToChannelDefaults()
        applyInternalBuildConfigurationChange(status: "reset")
    }

    func applyRemoveAdsStoreKitResult(
        _ result: RemoveAdsStoreKitResult,
        context: String = "manual",
        updatesStatusMessage: Bool = true
    ) {
        isPremiumPurchaseInProgress = false
        isPremiumRestoreInProgress = false
        if updatesStatusMessage || shouldShowPassiveRemoveAdsStatus(for: result) {
            statusMessage = removeAdsStatusMessage(for: result)
        }
        if monetizationState != result.monetizationState {
            updateMonetizationState(result.monetizationState)
        }
        if result.monetizationState.removesAds {
            requestedPremiumFeaturePrompt = nil
        }

        let adDecision = srtExportAdDecision
        logAutomation(
            "remove_ads_storekit_result",
            fields: [
                "product_id": .string(result.productID),
                "status": .string(result.status.rawValue),
                "context": .string(context),
                "message": .string(result.message),
                "entitlement": .string(MonetizationEntitlement.removeAds.rawValue),
                "entitlement_state": .string(result.monetizationState.removeAdsStatus.rawValue),
                "source": .string(result.monetizationState.source.rawValue),
                "purchase_state": .string(result.monetizationState.purchaseStateForLogging),
                "ads_removed": .bool(result.monetizationState.removesAds),
                "srt_export_ad_required": .bool(adDecision.shouldShowAd),
                "srt_export_ad_format": .string(adDecision.format.rawValue)
            ]
        )

        if context == "launch" {
            scheduleLaunchInterstitialIfNeeded(
                environment: ProcessInfo.processInfo.environment,
                context: context
            )
            checkSubtitleAutosaveRecoveryAfterLaunchInterstitialIfReady()
        }
    }

    private func loadPremiumProductIfNeeded() {
        guard !previewMode, !didLoadPremiumProduct else { return }
        didLoadPremiumProduct = true
        let loadTask = removeAdsProductLoader()
        premiumProductLoadTask = Task { [weak self] in
            let result = await loadTask.value
            await MainActor.run {
                self?.applyPremiumProductLoadResult(result)
            }
        }
    }

    private func applyPremiumProductLoadResult(_ result: RemoveAdsStoreKitProductLoadResult) {
        if result.status == .productLoaded || premiumProductPresentation == .unavailable {
            premiumProductPresentation = result.product
        }

        logAutomation(
            "remove_ads_product_loaded",
            fields: [
                "product_id": .string(result.product.productID),
                "status": .string(result.status.rawValue),
                "display_name": .string(result.product.displayName),
                "display_price": .string(result.product.displayPrice),
                "message": .string(result.message)
            ]
        )
    }

    private func startRemoveAdsTransactionUpdatesIfNeeded() {
        guard !previewMode, !didStartRemoveAdsTransactionUpdates else { return }
        didStartRemoveAdsTransactionUpdates = true
        logAutomation(
            "remove_ads_transaction_updates_started",
            fields: [
                "product_id": .string(RemoveAdsStoreKitProduct.productID),
                "entitlement": .string(MonetizationEntitlement.removeAds.rawValue),
                "status": .string("listening")
            ]
        )

        let updates = removeAdsTransactionUpdates
        removeAdsTransactionUpdatesTask = Task { [weak self] in
            for await result in updates() {
                self?.applyRemoveAdsStoreKitResult(
                    result,
                    context: "transaction_update",
                    updatesStatusMessage: false
                )
            }
        }
    }

    private func restoreRemoveAdsEntitlementIfNeeded() {
        guard !previewMode, !didRequestRemoveAdsEntitlementRestore else { return }
        didRequestRemoveAdsEntitlementRestore = true
        logAutomation(
            "remove_ads_entitlement_restore_started",
            fields: [
                "product_id": .string(RemoveAdsStoreKitProduct.productID),
                "entitlement": .string(MonetizationEntitlement.removeAds.rawValue),
                "context": .string("launch"),
                "status": .string("started")
            ]
        )

        let restoreTask = removeAdsEntitlementRestorer()
        removeAdsEntitlementRestoreTask = Task { [weak self] in
            let result = await restoreTask.value
            self?.applyRemoveAdsStoreKitResult(
                result,
                context: "launch",
                updatesStatusMessage: false
            )
        }
    }

    private func scheduleLaunchInterstitialIfNeeded(
        environment: [String: String],
        context: String
    ) {
        _ = environment
        resolveLaunchInterstitialOrdering()
        logAutomation(
            "launch_interstitial_skipped",
            fields: [
                "placement": .string(MonetizationAdPlacement.appLaunchInterstitial.rawValue),
                "context": .string(context),
                "status": .string("disabled")
            ]
        )
    }

    private func resolveLaunchInterstitialOrdering() {
        isLaunchInterstitialBlocking = false
        didResolveLaunchInterstitialOrdering = true
    }

    private func checkSubtitleAutosaveRecoveryAfterLaunchInterstitialIfReady() {
        guard didResolveLaunchInterstitialOrdering,
              !isLaunchInterstitialBlocking else {
            return
        }
        checkSubtitleAutosaveRecoveryIfNeeded()
    }

    private nonisolated static func shouldAutoRestoreRemoveAdsEntitlementOnLaunch(
        environment: [String: String]
    ) -> Bool {
#if DEBUG
        if let rawValue = environment["AISS_DEBUG_AUTO_RESTORE_PREMIUM_ON_LAUNCH"]?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased() {
            switch rawValue {
            case "1", "true", "yes", "on":
                return true
            case "0", "false", "no", "off":
                return false
            default:
                break
            }
        }

        return environment["XCTestConfigurationFilePath"] != nil
#else
        return true
#endif
    }

    private nonisolated static func shouldAutomaticallyPresentLaunchInterstitial(
        environment: [String: String],
        override: Bool? = nil
    ) -> Bool {
        if let override {
            return override
        }
#if DEBUG
        return environment["XCTestConfigurationFilePath"] == nil
#else
        return true
#endif
    }

    func purchaseRemoveAdsEntitlement() {
        guard !isPremiumPurchaseInProgress else { return }
        loadPremiumProductIfNeeded()
        isPremiumPurchaseInProgress = true
        statusMessage = "Starting purchase..."
        Task {
            let purchaseTask = removeAdsEntitlementPurchaser()
            let result = await purchaseTask.value
            await MainActor.run {
                self.applyRemoveAdsStoreKitResult(result, context: "manual_purchase")
            }
        }
    }

    func restoreRemoveAdsEntitlement() {
        guard !isPremiumRestoreInProgress else { return }
        isPremiumRestoreInProgress = true
        statusMessage = "Restoring purchase..."
        Task {
            let restoreTask = removeAdsPurchaseRestorer()
            let result = await restoreTask.value
            await MainActor.run {
                self.applyRemoveAdsStoreKitResult(result, context: "manual_restore")
            }
        }
    }

    func dismissRequestedPremiumFeaturePrompt() {
        requestedPremiumFeaturePrompt = nil
    }

    private func requestPremiumFeaturePrompt(_ feature: PremiumFeature) {
        requestedPremiumFeaturePrompt = feature
        loadPremiumProductIfNeeded()
    }

    private func shouldShowPassiveRemoveAdsStatus(for result: RemoveAdsStoreKitResult) -> Bool {
        switch result.status {
        case .purchased, .restored, .revoked:
            return true
        case .productLoaded, .productUnavailable, .notPurchased, .pending, .userCancelled, .unverified, .failed:
            return false
        }
    }

    private func removeAdsStatusMessage(for result: RemoveAdsStoreKitResult) -> String {
        switch result.status {
        case .purchased, .restored:
            return AppUIStrings.removeAdsPurchaseActiveMessage
        case .pending:
            return AppUIStrings.removeAdsPurchasePendingMessage
        case .userCancelled:
            return AppUIStrings.removeAdsPurchaseCancelledMessage
        case .notPurchased:
            return AppUIStrings.removeAdsPurchaseNotFoundMessage
        case .revoked:
            return AppUIStrings.removeAdsPurchaseRevokedMessage
        case .productLoaded:
            return AppUIStrings.purchaseStateRemoveAdsTitle
        case .productUnavailable:
            return AppUIStrings.removeAdsProductUnavailableMessage
        case .unverified, .failed:
            return AppUIStrings.removeAdsPurchaseFailedMessage
        }
    }

    private func refreshFeatureAccessSnapshot() {
        let resolvedState = monetizationManager.resolvedState(from: baseMonetizationState)
        featureAccessSnapshot = FeatureAccessResolver.snapshot(
            productManager: productManager,
            monetizationState: resolvedState
        )
        internalBuildConfiguration = appEnvironment.isInternalBuild
            ? InternalBuildConfiguration(
                productSurfaceMode: productManager.surfaceMode,
                accessMode: monetizationManager.accessMode
            )
            : nil
    }

    private func applyInternalBuildConfigurationChange(status: String) {
        let resolvedState = monetizationManager.resolvedState(from: baseMonetizationState)
        let effectiveStateChanged = monetizationState != resolvedState
        monetizationState = resolvedState
        refreshFeatureAccessSnapshot()
        if !featureAccessSnapshot.voiceTools.isVisible {
            voiceInputSpeechSessionState = nil
            voiceInputLiveVADSessionState = nil
            voiceScriptState = VoiceScriptAuthoringState()
        }
        statusMessage = AppUIStrings.internalSettingsAppliedMessage
        logAutomation(
            "internal_build_configuration_updated",
            fields: [
                "app_channel": .string(appEnvironment.channel.rawValue),
                "product_surface": .string(productManager.surfaceMode.rawValue),
                "access_mode": .string(monetizationManager.accessMode.rawValue),
                "purchase_state": .string(monetizationState.purchaseStateForLogging),
                "effective_state_changed": .bool(effectiveStateChanged),
                "status": .string(status)
            ]
        )
    }

    func openHelp(topicID: String = "quick-start") {
        statusMessage = AppUIStrings.helpOpenedMessage
        logAutomation(
            "help_opened",
            fields: [
                "screen": .string("help"),
                "topic": .string(topicID),
                "topic_count": .int(HelpContent.topics.count),
                "status": .string("ok")
            ]
        )
    }

    func applySubtitleStyleSettings(_ settings: SubtitleStyleSettings) {
        let normalized = settings.normalized
        subtitleStyleSettings = normalized
        refreshSubtitleUnsavedChanges()
        statusMessage = AppUIStrings.subtitleStyleAppliedMessage
        logAutomation(
            "subtitle_style_updated",
            fields: [
                "font_family": .string(normalized.fontFamily),
                "font_size": .int(normalized.fontSize),
                "alignment": .string(normalized.alignment.rawValue),
                "line_spacing": .int(normalized.lineSpacing),
                "vertical_offset": .int(normalized.verticalOffset),
                "bold": .bool(normalized.isBold),
                "text_color": .string(normalized.textColorHex),
                "border_color": .string(normalized.borderColorHex),
                "border_width": .int(normalized.borderWidth),
                "shadow_enabled": .bool(normalized.isShadowEnabled),
                "background_enabled": .bool(normalized.isBackgroundEnabled),
                "background_color": .string(normalized.backgroundColorHex),
                "background_opacity": .int(normalized.backgroundOpacityPercent),
                "background_radius": .int(normalized.backgroundCornerRadius),
                "background_margin": .int(normalized.backgroundMargin),
                "background_width": .int(normalized.backgroundWidth),
                "background_width_mode": .string(normalized.backgroundWidthMode.rawValue),
                "background_fit_preset": .int(normalized.backgroundFitPreset.rawValue),
                "speaker_s1_avatar_crop_mode": .string(normalized.speakerS1AvatarCropMode.rawValue),
                "speaker_s2_avatar_crop_mode": .string(normalized.speakerS2AvatarCropMode.rawValue),
                "speaker_s3_avatar_crop_mode": .string(normalized.speakerS3AvatarCropMode.rawValue),
                "status": .string("ok")
            ]
        )
    }

    func savedSubtitleStyleUserSettings() -> SubtitleStyleSettings {
        subtitleStyleUserSettingsStore.load(defaultSettings: .desktopDefault)
    }

    func saveSubtitleStyleUserSettings(_ settings: SubtitleStyleSettings) {
        let normalized = settings.normalized
        do {
            try subtitleStyleUserSettingsStore.save(normalized)
            subtitleStyleSettings = normalized
            refreshSubtitleUnsavedChanges()
            statusMessage = AppUIStrings.subtitleStyleSavedMessage
            logAutomation(
                "subtitle_style_user_settings_saved",
                fields: [
                    "text_color": .string(normalized.textColorHex),
                    "border_color": .string(normalized.borderColorHex),
                    "shadow_color": .string(normalized.shadowColorHex),
                    "background_color": .string(normalized.backgroundColorHex),
                    "speaker_s1_color": .string(normalized.speakerS1ColorHex),
                    "speaker_s2_color": .string(normalized.speakerS2ColorHex),
                    "speaker_s3_color": .string(normalized.speakerS3ColorHex),
                    "status": .string("ok")
                ]
            )
        } catch {
            statusMessage = AppUIStrings.subtitleStyleSaveFailed(error.localizedDescription)
            logAutomation(
                "subtitle_style_user_settings_save_failed",
                fields: [
                    "reason": .string(error.localizedDescription),
                    "status": .string("error")
                ]
            )
        }
    }

    func applyEditorInterfaceSettings(_ settings: EditorInterfaceSettings) {
        let normalized = settings.normalized
        guard editorInterfaceSettings != normalized else { return }
        let previousVADEnabled = editorInterfaceSettings.waveformVADEnabled
        let previousVADSettings = editorInterfaceSettings.effectiveWaveformVADSettings
        editorInterfaceSettings = normalized
        editorInterfaceSettingsStore.save(normalized)
        if previousVADEnabled != normalized.waveformVADEnabled
            || (
                normalized.waveformVADEnabled
                && previousVADSettings != normalized.effectiveWaveformVADSettings
            ) {
            reloadWaveformSpeechRegionsForCurrentMedia(reason: .settingsChange)
        }
        statusMessage = AppUIStrings.settingsAppliedMessage
        logAutomation(
            "editor_settings_updated",
            fields: [
                "invert_trackpad_direction": .bool(normalized.invertsTrackpadDirection),
                "trackpad_horizontal_sensitivity_step": .double(normalized.trackpadHorizontalSensitivityStep),
                "trackpad_horizontal_sensitivity_multiplier": .double(
                    Double(normalized.trackpadHorizontalSensitivityMultiplier)
                ),
                "trackpad_tool_column_side": .string(normalized.trackpadToolColumnSide.rawValue),
                "playback_widget_position": .string(normalized.playbackWidgetPosition.rawValue),
                "text_size_step": .int(normalized.textSizeStep),
                "text_scale_factor": .double(Double(normalized.textScaleFactor)),
                "recording_quality": .string(normalized.recordingQuality.rawValue),
                "recording_format": .string(normalized.recordingFormat.rawValue),
                "voice_input_microphone_gain_db": .double(normalized.voiceInputMicrophoneGainDecibels),
                "video_export_format": .string(normalized.videoExportFormat.rawValue),
                "subtitle_save_format": .string(normalized.subtitleSaveFormat.rawValue),
                "waveform_floor_percent": .int(normalized.waveformFloorPercent),
                "waveform_height_percent": .int(normalized.waveformHeightPercent),
                "waveform_resolution": .string(normalized.waveformResolution.rawValue),
                "waveform_vad_enabled": .bool(normalized.waveformVADEnabled),
                "waveform_vad_selection_mode": .string(normalized.waveformVADSelectionMode.rawValue),
                "waveform_vad_preset_level": .int(normalized.waveformVADPresetLevel),
                "diamond_handle_position": .string(normalized.diamondHandlePosition.rawValue),
                "silence_removal_threshold_sec": .double(normalized.silenceRemovalThreshold),
                "voice_input_locale_identifier": .string(
                    normalized.voiceInputLocaleIdentifier ?? AppUIStrings.settingsVoiceInputLanguageAutomaticTitle
                ),
                "status": .string("ok")
            ]
        )
    }

    private func reloadWaveformSpeechRegionsForCurrentMedia() {
        reloadWaveformSpeechRegionsForCurrentMedia(reason: .settingsChange)
    }

    private func reloadWaveformSpeechRegionsForCurrentMedia(reason: WaveformSpeechRegionReloadReason) {
        waveformSpeechRanges = []
        if !editorInterfaceSettings.waveformVADEnabled {
            waveformSpeechRegionSession.cancel(resetRequestID: true)
            waveformSpeechRegionLoadState = .idle
            return
        }

        if let selectedVideoURL {
            let requestID = waveformSpeechRegionSession.beginRequest()
            waveformSpeechRegionLoadState = .loading(requestID: requestID)
            scheduleWaveformSpeechRegionLoad(
                from: selectedVideoURL,
                requestID: requestID,
                reason: reason
            )
            return
        }

        guard let asset = player?.currentItem?.asset else {
            waveformSpeechRegionSession.cancel(resetRequestID: true)
            return
        }

        let requestID = waveformSpeechRegionSession.beginRequest()
        waveformSpeechRegionLoadState = .loading(requestID: requestID)
        let sourceID = selectedPhotoLibraryVideoIdentifier ?? videoState.sourceName
        scheduleWaveformSpeechRegionLoad(
            from: asset,
            sourceID: sourceID,
            cacheKey: selectedPhotoLibraryVideoIdentifier,
            requestID: requestID,
            reason: reason
        )
    }

    func loadEditorInterfaceUserSettingsFromSavedDefault() {
        let previousVADEnabled = editorInterfaceSettings.waveformVADEnabled
        let previousVADSettings = editorInterfaceSettings.effectiveWaveformVADSettings
        let normalized = editorInterfaceUserSettingsStore
            .load(defaultSettings: editorInterfaceSettings)
            .normalized
        editorInterfaceSettings = normalized
        editorInterfaceSettingsStore.save(normalized)
        if previousVADEnabled != normalized.waveformVADEnabled
            || (
                normalized.waveformVADEnabled
                && previousVADSettings != normalized.effectiveWaveformVADSettings
            ) {
            reloadWaveformSpeechRegionsForCurrentMedia(reason: .settingsChange)
        }
        statusMessage = AppUIStrings.settingsDefaultLoadedMessage
        logAutomation(
            "editor_settings_user_default_loaded",
            fields: editorInterfaceSettingsAutomationFields(for: normalized, status: "ok")
        )
    }

    func refreshEditorInterfaceUserSettingsForSettingsEntry() {
        guard let saved = editorInterfaceUserSettingsStore.loadSavedSettings(),
              saved != editorInterfaceSettings else {
            return
        }
        let previousVADEnabled = editorInterfaceSettings.waveformVADEnabled
        let previousVADSettings = editorInterfaceSettings.effectiveWaveformVADSettings
        let normalized = saved.normalized
        editorInterfaceSettings = normalized
        editorInterfaceSettingsStore.save(normalized)
        if previousVADEnabled != normalized.waveformVADEnabled
            || (
                normalized.waveformVADEnabled
                && previousVADSettings != normalized.effectiveWaveformVADSettings
            ) {
            reloadWaveformSpeechRegionsForCurrentMedia(reason: .settingsChange)
        }
        logAutomation(
            "editor_settings_user_default_applied_on_entry",
            fields: editorInterfaceSettingsAutomationFields(for: normalized, status: "ok")
        )
    }

    func saveEditorInterfaceUserSettings(_ settings: EditorInterfaceSettings) {
        let normalized = settings.normalized
        do {
            try editorInterfaceUserSettingsStore.save(normalized)
            editorInterfaceSettings = normalized
            editorInterfaceSettingsStore.save(normalized)
            statusMessage = AppUIStrings.settingsSavedMessage
            logAutomation(
                "editor_settings_user_default_saved",
                fields: editorInterfaceSettingsAutomationFields(for: normalized, status: "ok")
            )
        } catch {
            statusMessage = AppUIStrings.settingsSaveFailed(error.localizedDescription)
            logAutomation(
                "editor_settings_user_default_save_failed",
                fields: [
                    "reason": .string(error.localizedDescription),
                    "status": .string("error")
                ]
            )
        }
    }

    private func editorInterfaceSettingsAutomationFields(
        for settings: EditorInterfaceSettings,
        status: String
    ) -> [String: AutomationLogValue] {
        let normalized = settings.normalized
        return [
            "invert_trackpad_direction": .bool(normalized.invertsTrackpadDirection),
            "trackpad_horizontal_sensitivity_step": .double(normalized.trackpadHorizontalSensitivityStep),
            "trackpad_horizontal_sensitivity_multiplier": .double(
                Double(normalized.trackpadHorizontalSensitivityMultiplier)
            ),
            "trackpad_tool_column_side": .string(normalized.trackpadToolColumnSide.rawValue),
            "playback_widget_position": .string(normalized.playbackWidgetPosition.rawValue),
            "text_size_step": .int(normalized.textSizeStep),
            "text_scale_factor": .double(Double(normalized.textScaleFactor)),
            "recording_quality": .string(normalized.recordingQuality.rawValue),
            "recording_format": .string(normalized.recordingFormat.rawValue),
            "voice_input_microphone_gain_db": .double(normalized.voiceInputMicrophoneGainDecibels),
            "video_export_format": .string(normalized.videoExportFormat.rawValue),
            "subtitle_save_format": .string(normalized.subtitleSaveFormat.rawValue),
            "waveform_floor_percent": .int(normalized.waveformFloorPercent),
            "waveform_height_percent": .int(normalized.waveformHeightPercent),
            "waveform_resolution": .string(normalized.waveformResolution.rawValue),
            "waveform_vad_enabled": .bool(normalized.waveformVADEnabled),
            "waveform_vad_selection_mode": .string(normalized.waveformVADSelectionMode.rawValue),
            "waveform_vad_preset_level": .int(normalized.waveformVADPresetLevel),
            "diamond_handle_position": .string(normalized.diamondHandlePosition.rawValue),
            "silence_removal_threshold_sec": .double(normalized.silenceRemovalThreshold),
            "voice_input_locale_identifier": .string(
                normalized.voiceInputLocaleIdentifier ?? AppUIStrings.settingsVoiceInputLanguageAutomaticTitle
            ),
            "status": .string(status)
        ]
    }

    func refreshTemporaryWorkspaceUsage() {
        temporaryWorkspaceUsage = TaptionTemporaryWorkspace.usage()
        logAutomation(
            "temporary_workspace_usage_refreshed",
            fields: [
                "byte_count": .int(Int(temporaryWorkspaceUsage.byteCount)),
                "file_count": .int(temporaryWorkspaceUsage.fileCount),
                "status": .string("ok")
            ]
        )
    }

    func clearTemporaryWorkspace() {
        let removedUsage = (try? TaptionTemporaryWorkspace.clear()) ?? .empty
        temporaryWorkspaceUsage = TaptionTemporaryWorkspace.usage()
        statusMessage = AppUIStrings.temporaryStorageClearedMessage(
            bytes: ByteCountFormatter.string(
                fromByteCount: removedUsage.byteCount,
                countStyle: .file
            ),
            fileCount: removedUsage.fileCount
        )
        logAutomation(
            "temporary_workspace_cleared",
            fields: [
                "removed_byte_count": .int(Int(removedUsage.byteCount)),
                "removed_file_count": .int(removedUsage.fileCount),
                "status": .string("ok")
            ]
        )
    }

    func handleExitRequest() {
        handleExitRequest(appExitRequester: SystemAppExitRequester())
    }

    func handleExitRequest(appExitRequester: AppExitRequesting) {
        if isHomeScreen {
            logAutomation("home_exit_requested", fields: ["status": .string("requested")])
            appExitRequester.requestAppExit()
            return
        }

        exitEditorSession()
    }

    func flushAutosaveBackupIfNeeded(reason: String = SubtitleAutosaveTrigger.background.rawValue) {
        subtitleAutosaveTask?.cancel()
        subtitleAutosaveTask = nil
        guard let trigger = SubtitleAutosaveTrigger(rawValue: reason) else {
            performAutosaveBackup(reason: reason)
            return
        }
        performAutosaveBackup(trigger: trigger)
    }

    func prepareForBackgroundEnergySaving() {
        flushAutosaveBackupIfNeeded()
        pausePlaybackForEnergySavingIfNeeded(reason: "background")
    }

    private func pausePlaybackForEnergySavingIfNeeded(reason: String) {
        guard isPlaying else { return }
        playbackController.pause()
        setPlaybackActive(playbackController.isPlaying)
        logAutomation(
            "video_playback_paused_for_energy_saving",
            fields: [
                "reason": .string(reason),
                "display_fps": .int(PlaybackRefreshClock.supportedDisplayFPS())
            ]
        )
    }

    private static func initialEditorInterfaceSettings(
        using store: EditorInterfaceSettingsStore
    ) -> EditorInterfaceSettings {
        if let forced = forcedEditorInterfaceSettingsFromEnvironment() {
            return forced
        }
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            return EditorInterfaceSettings()
        }
        return store.loadOrCreate(defaultSettings: .deviceLanguageDefault())
    }

    private static func initialEditorInterfaceUserSettings(
        defaultSettings: EditorInterfaceSettings,
        using store: EditorInterfaceUserSettingsStore,
        shouldLoadFromStore: Bool
    ) -> EditorInterfaceSettings {
        guard shouldLoadFromStore else {
            return defaultSettings.normalized
        }
        return store.load(defaultSettings: defaultSettings)
    }

    private static func initialSubtitleStyleSettings(
        defaultSettings: SubtitleStyleSettings,
        using store: SubtitleStyleUserSettingsStore,
        shouldLoadFromStore: Bool
    ) -> SubtitleStyleSettings {
        guard shouldLoadFromStore else {
            return defaultSettings.normalized
        }
        return store.load(defaultSettings: defaultSettings)
    }

    private nonisolated static func defaultAdMobAdServing() -> any AdMobAdServing {
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            return PlaceholderAdMobAdapter()
        }
        return DefaultAdMobAdapter()
    }

    private static func forcedEditorInterfaceSettingsFromEnvironment() -> EditorInterfaceSettings? {
        guard let json = ProcessInfo.processInfo.environment["AISS_FORCE_EDITOR_INTERFACE_SETTINGS_JSON"],
              let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(EditorInterfaceSettings.self, from: data) else {
            return nil
        }
        return decoded.normalized
    }

    func exitEditorSession() {
        flushAutosaveBackupIfNeeded(reason: SubtitleAutosaveTrigger.exitSession.rawValue)
        clearSubtitleAutosaveRecoveryOverride()
        subtitleVideoExportTask?.cancel()
        subtitleVideoExportTask = nil
        metadataLoadTask?.cancel()
        metadataLoadTask = nil
        clearPreparedSubtitleVideoExport(removeFile: true)
        cancelWaveformLoad(resetState: true)
        playbackController.clear()
        clearActiveImportSecurityScopes()
        clearActiveCompanionFolderSecurityScopes()
        importAccessBridgeURLByFileKey = [:]
        selectedVideoURL?.stopAccessingSecurityScopedResource()
        selectedSrtURL?.stopAccessingSecurityScopedResource()
        selectedVideoURL = nil
        selectedPhotoLibraryVideoIdentifier = nil
        selectedSrtURL = nil
        player = nil
        subtitles = []
        projectReferenceTracks = []
        loadedAISSProjectURL = nil
        projectEditableFinalTrackURL = nil
        selectedSubtitleID = nil
        waveformPeaks = []
        waveformSpeechRanges = []
        waveformCache = .empty
        videoState = .empty
        lastPlaybackActiveSubtitleID = nil
        metadataRequestID = UUID()
        waveformRequestID = UUID()
        isImportPickerPresented = false
        clearCompanionFolderImportState(resetImportPickerMode: true)
        isSRTExportPresented = false
        isSubtitleVideoExportPickerPresented = false
        srtExportFilename = SRTExport.defaultFilename(for: nil)
        srtExportAdGatePresentation = nil
        subtitleSpeakerSavePrompt = nil
        pendingSRTSaveAction = nil
        pendingSRTSaveFormat = nil
        pendingSRTExportAdRequest = nil
        srtExportStatusBeforeRequest = nil
        subtitleBoundaryDragSession = nil
        subtitleSegmentMoveSession = nil
        subtitleSelectionMoveSession = nil
        setPlaybackActive(false)
        resetSubtitleEditHistory()
        resetSubtitleSaveBaseline()
        voiceInputSpeechSessionStartUptime = nil
        voiceInputSpeechLastMeterUpdateUptime = nil
        voiceScriptState = VoiceScriptAuthoringState()
        selectedSubtitleLoopSegmentID = nil
        selectedSubtitleLoopTimeRange = nil
        isSelectedSubtitleLoopPlaybackActive = false
        statusMessage = AppUIStrings.editorExitedMessage
        logAutomation("editor_session_exited", fields: ["status": .string("ok")])
    }

    func handleSRTExportCompletion(_ result: Result<URL, Error>) {
        if pendingSRTSavePurpose == .finalCutProjectSidecar {
            handleFCPXMLSidecarSRTCompletion(result)
            return
        }

        switch result {
        case .success(let url):
            syncSubtitleMetadataSidecarIfPossible(
                to: url,
                mode: "file_exporter"
            )
            completeSRTSaveSuccess(to: url, mode: "file_exporter")
        case .failure(let error):
            completeSRTSaveFailure(error, mode: "file_exporter")
        }
    }

    private func handleFCPXMLSidecarSRTCompletion(_ result: Result<URL, Error>) {
        pendingSRTSavePurpose = .regular
        switch result {
        case .success(let url):
            syncSubtitleMetadataSidecarIfPossible(
                to: url,
                mode: "fcpxml_sidecar"
            )
            completeSRTSaveSuccess(to: url, mode: "fcpxml_sidecar")
            prepareFCPXMLExport(
                afterSavingSRTTo: url,
                videoMode: pendingFCPXMLVideoMode ?? .ipad,
                exportDirectoryURL: fcpxmlExportPreparedDirectoryURL
            )
        case .failure(let error):
            pendingSRTSaveAction = nil
            pendingSRTSaveFormat = nil
            subtitleSpeakerSavePrompt = nil
            completeSRTSaveFailure(error, mode: "fcpxml_sidecar")
        }
    }

    private func writeTemporaryFCPXMLSidecar(
        subtitles: [SubtitleSegment],
        video: FinalCutProjectExportVideo,
        directoryURL: URL? = nil,
        fileManager: FileManager = .default
    ) throws -> URL {
        let filename = FinalCutProjectExport.defaultSidecarFilename(
            videoURL: video.fileURL,
            srtURL: activeSRTSaveURL
        )
        let outputDirectoryURL = directoryURL ?? fileManager.temporaryDirectory
        let outputURL = outputDirectoryURL.appendingPathComponent(filename)
        do {
            try fileManager.createDirectory(
                at: outputDirectoryURL,
                withIntermediateDirectories: true
            )
            if fileManager.fileExists(atPath: outputURL.path) {
                try fileManager.removeItem(at: outputURL)
            }
            let content = SRTExport.contents(
                for: subtitles,
                speakerColorMode: .plain,
                styleSettings: subtitleStyleSettings.normalized
            )
            try content.write(to: outputURL, atomically: true, encoding: .utf8)
            return outputURL
        } catch {
            throw FinalCutProjectExportError.writeFailed(error.localizedDescription)
        }
    }

    private func resolvedFCPXMLExportSubtitles(
        _ sourceSubtitles: [SubtitleSegment]? = nil,
        fps: Double
    ) -> [SubtitleSegment] {
        let baseSubtitles = sourceSubtitles ?? subtitles
        let corrected = SubtitleTimelineRows.correctingQuantizationOverlaps(
            for: baseSubtitles,
            fps: fps
        )
        return absorbingShortImportedSilenceGaps(in: corrected, fps: fps)
    }

    private func prepareFCPXMLExport(
        afterSavingSRTTo srtURL: URL,
        videoMode: FinalCutProjectExportVideoMode,
        exportDirectoryURL: URL? = nil,
        subtitles: [SubtitleSegment]? = nil
    ) {
        statusMessage = AppUIStrings.fcpxmlExportPreparingMessage
        Task { [weak self] in
            guard let self else { return }
            let resolvedVideo = await self.resolveFinalCutProjectExportVideo()
            await MainActor.run {
                guard let resolvedVideo else {
                    self.statusMessage = AppUIStrings.fcpxmlExportNoVideoMessage
                    self.clearPreparedFCPXMLExport(removeFile: true)
                    self.logAutomation(
                        "fcpxml_export_failed",
                        fields: [
                            "status": .string("validation_failed"),
                            "video_mode": .string(videoMode.rawValue),
                            "reason": .string("missing_files_video")
                        ]
                    )
                    return
                }

                do {
                    let resolvedExportSubtitles = self.resolvedFCPXMLExportSubtitles(
                        subtitles,
                        fps: resolvedVideo.fps
                    )
                    let content = SRTExport.contents(
                        for: resolvedExportSubtitles,
                        speakerColorMode: .plain,
                        styleSettings: self.subtitleStyleSettings.normalized
                    )
                    try content.write(to: srtURL, atomically: true, encoding: .utf8)

                    let directoryURL: URL
                    if let exportDirectoryURL {
                        directoryURL = exportDirectoryURL
                    } else {
                        directoryURL = try FinalCutProjectExport.makeTemporaryExportDirectory()
                        self.fcpxmlExportPreparedDirectoryURL = directoryURL
                    }

                    if videoMode == .macbook {
                        let outputURL = try FinalCutProjectExport.writeTemporaryXML(
                            video: resolvedVideo,
                            subtitles: resolvedExportSubtitles,
                            srtSidecarURL: srtURL,
                            outputDirectoryURL: directoryURL,
                            videoMode: videoMode,
                            mediaReferenceMode: .absolute,
                            styleSettings: self.subtitleStyleSettings
                        )
                        self.completePreparedFCPXMLExport(
                            outputURL: outputURL,
                            srtURL: srtURL,
                            packagedVideoURL: nil,
                            videoMode: videoMode,
                            video: resolvedVideo
                        )
                        return
                    }

                    guard videoMode.includesVideoReference else {
                        let outputURL = try FinalCutProjectExport.writeTemporaryXML(
                            video: resolvedVideo,
                            subtitles: resolvedExportSubtitles,
                            srtSidecarURL: srtURL,
                            outputDirectoryURL: directoryURL,
                            videoMode: videoMode,
                            mediaReferenceMode: .absolute,
                            styleSettings: self.subtitleStyleSettings
                        )
                        self.completePreparedFCPXMLExport(
                            outputURL: outputURL,
                            srtURL: srtURL,
                            packagedVideoURL: nil,
                            videoMode: videoMode,
                            video: resolvedVideo
                        )
                        return
                    }

                    guard let sourceVideoURL = resolvedVideo.fileURL else {
                        self.statusMessage = AppUIStrings.fcpxmlExportNoVideoMessage
                        self.clearPreparedFCPXMLExport(removeFile: true)
                        self.logAutomation(
                            "fcpxml_export_failed",
                            fields: [
                                "status": .string("validation_failed"),
                                "video_mode": .string(videoMode.rawValue),
                                "reason": .string("missing_files_video_reference")
                            ]
                        )
                        return
                    }

                    let didAccess = sourceVideoURL.startAccessingSecurityScopedResource()
                    guard FileManager.default.fileExists(atPath: sourceVideoURL.path) else {
                        self.statusMessage = AppUIStrings.fcpxmlExportNoVideoMessage
                        self.clearPreparedFCPXMLExport(removeFile: true)
                        self.logAutomation(
                            "fcpxml_export_failed",
                            fields: [
                                "status": .string("validation_failed"),
                                "video_mode": .string(videoMode.rawValue),
                                "reason": .string("missing_video_file"),
                                "video_filename": .string(AutomationLogger.pathTail(sourceVideoURL))
                            ]
                        )
                        if didAccess {
                            sourceVideoURL.stopAccessingSecurityScopedResource()
                        }
                        return
                    }

                    self.isSubtitleVideoExportInProgress = true
                    self.subtitleVideoExportOperation = .fcpxmlIncludeVideo
                    self.subtitleVideoExportProgress = 0

                    let capturedStyleSettings = self.subtitleStyleSettings
                    self.subtitleVideoExportTask = Task { [weak self] in
                        defer {
                            if didAccess {
                                sourceVideoURL.stopAccessingSecurityScopedResource()
                            }
                        }

                        do {
                            let progressRelay = SubtitleVideoExportProgressRelay { [weak self] progress in
                                self?.subtitleVideoExportProgress = progress
                            }
                            let packagedExport = try await Task.detached(priority: .userInitiated) {
                                let packagedVideoURL = try await FinalCutProjectExport.copyVideoForRelativeExport(
                                    from: sourceVideoURL,
                                    to: directoryURL,
                                    reportProgress: { progress in
                                        await progressRelay.report(progress * 0.94)
                                    }
                                )
                                await progressRelay.report(0.97)
                                let exportVideo = FinalCutProjectExportVideo(
                                    fileURL: packagedVideoURL,
                                    displayName: resolvedVideo.displayName,
                                    duration: resolvedVideo.duration,
                                    fps: resolvedVideo.fps,
                                    width: resolvedVideo.width,
                                    height: resolvedVideo.height,
                                    sourceTimecode: resolvedVideo.sourceTimecode
                                )
                                let outputURL = try FinalCutProjectExport.writeTemporaryXML(
                                    video: exportVideo,
                                    subtitles: resolvedExportSubtitles,
                                    srtSidecarURL: srtURL,
                                    outputDirectoryURL: directoryURL,
                                    videoMode: videoMode,
                                    mediaReferenceMode: .relativeToFCPXML,
                                    styleSettings: capturedStyleSettings
                                )
                                await progressRelay.report(1)
                                return (outputURL, packagedVideoURL)
                            }.value

                            await MainActor.run {
                                guard let self else { return }
                                self.subtitleVideoExportTask = nil
                                self.isSubtitleVideoExportInProgress = false
                                self.subtitleVideoExportOperation = nil
                                self.subtitleVideoExportProgress = 0
                                self.completePreparedFCPXMLExport(
                                    outputURL: packagedExport.0,
                                    srtURL: srtURL,
                                    packagedVideoURL: packagedExport.1,
                                    videoMode: videoMode,
                                    video: resolvedVideo
                                )
                            }
                        } catch {
                            await MainActor.run {
                                guard let self else { return }
                                self.failPreparedFCPXMLExport(videoMode: videoMode, error: error)
                            }
                        }
                    }
                } catch {
                    self.failPreparedFCPXMLExport(videoMode: videoMode, error: error)
                }
            }
        }
    }

    func handleFCPXMLExportPickerCompletion(_ result: Result<[URL], Error>) {
        let preparedURL = fcpxmlExportPreparedURL
        isFCPXMLExportPickerPresented = false

        switch result {
        case .success(let urls):
            let primaryURL = urls.first { $0.pathExtension.lowercased() == FinalCutProjectExport.fileExtension }
                ?? urls.first
                ?? preparedURL
            statusMessage = AppUIStrings.fcpxmlExportCompletedMessage(primaryURL?.lastPathComponent ?? "FCPXML")
            logAutomation(
                "fcpxml_export_completed",
                fields: [
                    "status": .string("ok"),
                    "output_filename": .string(primaryURL.map(AutomationLogger.pathTail) ?? "unknown"),
                    "output_filenames": .string(urls.map { AutomationLogger.pathTail($0) }.joined(separator: ","))
                ]
            )
        case .failure(let error):
            let nsError = error as NSError
            if nsError.domain == NSCocoaErrorDomain, nsError.code == CocoaError.userCancelled.rawValue {
                statusMessage = AppUIStrings.fcpxmlExportCancelledMessage
                logAutomation(
                    "fcpxml_export_completed",
                    fields: [
                        "status": .string("cancelled")
                    ]
                )
            } else {
                statusMessage = AppUIStrings.fcpxmlExportFailed(error.localizedDescription)
                logAutomation(
                    "fcpxml_export_completed",
                    fields: [
                        "status": .string("error"),
                        "reason": .string(error.localizedDescription)
                    ]
                )
            }
        }

        if let preparedURL, preparedURL == fcpxmlExportPreparedURL {
            clearPreparedFCPXMLExport(removeFile: true)
        }
    }

    private func prepareLumaNewProjectExport(subtitles: [SubtitleSegment]) {
        guard let video = fallbackFinalCutProjectExportVideo else {
            statusMessage = AppUIStrings.lumaProjectNoVideoMessage
            return
        }
        guard let sourceVideoURL = video.fileURL else {
            statusMessage = selectedPhotoLibraryVideoIdentifier == nil
                ? AppUIStrings.lumaProjectNoVideoMessage
                : AppUIStrings.lumaProjectPhotosUnsupportedMessage
            return
        }

        let didAccess = sourceVideoURL.startAccessingSecurityScopedResource()
        statusMessage = AppUIStrings.lumaProjectPreparingMessage
        Task { [weak self] in
            defer {
                if didAccess {
                    sourceVideoURL.stopAccessingSecurityScopedResource()
                }
            }
            guard let self else { return }
            do {
                let directoryURL = try LumaProjectExport.makeTemporaryExportDirectory()
                let exportURLs = try LumaProjectExport.createNewProjectPackage(
                    video: video,
                    subtitles: subtitles,
                    styleSettings: self.subtitleStyleSettings,
                    outputDirectoryURL: directoryURL
                )
                await MainActor.run {
                    self.lumaPreparedDirectoryURL = directoryURL
                    self.completePreparedLumaExport(
                        primaryURL: exportURLs.first,
                        exportURLs: exportURLs
                    )
                    self.statusMessage = AppUIStrings.lumaProjectReadyMessage
                    self.logAutomation(
                        "luma_project_prepared",
                        fields: [
                            "status": .string("ok"),
                            "action": .string(LumaProjectAction.newProject.rawValue),
                            "export_file_count": .int(exportURLs.count),
                            "output_filenames": .string(exportURLs.map { AutomationLogger.pathTail($0) }.joined(separator: ","))
                        ]
                    )
                }
            } catch {
                await MainActor.run {
                    self.clearPreparedLumaExport(removeFiles: true)
                    self.statusMessage = (error as? LocalizedError)?.errorDescription ?? AppUIStrings.lumaProjectFailed(error.localizedDescription)
                    self.logAutomation(
                        "luma_project_prepared",
                        fields: [
                            "status": .string("error"),
                            "action": .string(LumaProjectAction.newProject.rawValue),
                            "reason": .string(error.localizedDescription)
                        ]
                    )
                }
            }
        }
    }

    private func makeLumaTrackPrompt(
        summary: LumaProjectInspectionSummary,
        workingProjectURL: URL,
        workingDirectoryURL: URL
    ) -> LumaProjectTrackPromptState {
        let cueCount = correctedSubtitlesForCurrentFPS().filter { !$0.isGap && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
        if summary.emptyOverlayTrackOffsets.isEmpty {
            return LumaProjectTrackPromptState(
                projectTitle: summary.projectTitle,
                workingProjectURL: workingProjectURL,
                workingDirectoryURL: workingDirectoryURL,
                fileKind: summary.fileKind,
                cueCount: cueCount,
                options: [
                    LumaProjectTrackOption(
                        id: "create_track",
                        title: AppUIStrings.lumaProjectCreateRowOptionTitle,
                        detail: AppUIStrings.lumaProjectCreateRowOptionDetail,
                        targetTrackOffset: nil,
                        createsNewTrack: true
                    )
                ],
                suggestedOptionID: "create_track"
            )
        }

        let options = summary.emptyOverlayTrackOffsets.map { offset in
            LumaProjectTrackOption(
                id: "track_\(offset)",
                title: AppUIStrings.lumaProjectRowOptionTitle(offset),
                detail: AppUIStrings.lumaProjectRowOptionDetail(cueCount),
                targetTrackOffset: offset,
                createsNewTrack: false
            )
        }
        return LumaProjectTrackPromptState(
            projectTitle: summary.projectTitle,
            workingProjectURL: workingProjectURL,
            workingDirectoryURL: workingDirectoryURL,
            fileKind: summary.fileKind,
            cueCount: cueCount,
            options: options,
            suggestedOptionID: options.count == 1 ? options[0].id : nil
        )
    }

    private func completePreparedLumaExport(
        primaryURL: URL?,
        exportURLs: [URL]
    ) {
        lumaPreparedPrimaryURL = primaryURL
        lumaPreparedExportURLs = exportURLs
        isLumaExportPickerPresented = true
    }

    private func clearPreparedLumaExport(removeFiles: Bool) {
        lumaTrackPrompt = nil
        if removeFiles {
            if let lumaPreparedDirectoryURL {
                try? FileManager.default.removeItem(at: lumaPreparedDirectoryURL)
            }
            if let lumaPreparedPrimaryURL,
               lumaPreparedDirectoryURL == nil || !lumaPreparedPrimaryURL.path.hasPrefix(lumaPreparedDirectoryURL!.path) {
                try? FileManager.default.removeItem(at: lumaPreparedPrimaryURL)
            }
        }
        lumaPreparedPrimaryURL = nil
        lumaPreparedExportURLs = []
        lumaPreparedDirectoryURL = nil
        isLumaExportPickerPresented = false
    }

    func cancelActiveSubtitleVideoExport() {
        guard isSubtitleVideoExportInProgress else { return }
        subtitleVideoExportTask?.cancel()
        subtitleVideoExportTask = nil
        isSubtitleVideoExportInProgress = false
        clearPreparedSubtitleVideoExport(removeFile: true)
        statusMessage = AppUIStrings.subtitleVideoExportCancelledMessage
    }

    func requestSubtitleVideoExport(
        styleSettings: SubtitleStyleSettings,
        widthMode: SubtitleVideoExportWidthMode,
        customWidth: Int?,
        bypassesAdGate: Bool = false
    ) {
        if isSubtitleVideoExportInProgress {
            statusMessage = inProgressStatusMessage(for: subtitleVideoExportOperation)
            logAutomation(
                "subtitle_video_export_requested",
                fields: [
                    "status": .string("ignored"),
                    "reason": .string("already_running")
                ]
            )
            return
        }
        if subtitleVideoExportAdGatePresentation != nil, !bypassesAdGate {
            statusMessage = AppUIStrings.subtitleVideoExportAdGateReadyMessage
            logAutomation(
                "subtitle_video_export_requested",
                fields: [
                    "status": .string("ignored"),
                    "reason": .string("ad_gate_already_ready")
                ]
            )
            return
        }

        let exportSubtitles = correctedSubtitlesForCurrentFPS()
        let normalizedSettings = styleSettings.normalized
        let normalizedFPS = FrameClockSync.normalizeFPS(videoState.totalFrames > 0 ? videoState.normalizedFPS : 30)
        let outputFormat = editorInterfaceSettings.videoExportFormat
        let plan: SubtitleVideoExportPlan
        do {
            plan = try SubtitleVideoExportRenderer.makePlan(
                subtitles: exportSubtitles,
                settings: normalizedSettings,
                outputFormat: outputFormat,
                widthMode: widthMode,
                customWidth: customWidth,
                loadedVideoWidth: subtitleVideoExportLoadedVideoWidth,
                sourceDisplayName: subtitleVideoExportSourceDisplayName,
                fallbackBaseName: subtitleVideoExportBaseName,
                fps: normalizedFPS
            )
        } catch {
            statusMessage = error.localizedDescription.isEmpty
                ? AppUIStrings.subtitleVideoExportUnavailableMessage
                : error.localizedDescription
            logAutomation(
                "subtitle_video_export_requested",
                fields: [
                    "status": .string("validation_failed"),
                    "output_format": .string(outputFormat.rawValue),
                    "width_mode": .string(widthMode.rawValue),
                    "custom_width": .int(customWidth ?? 0),
                    "reason": .string(error.localizedDescription)
                ]
            )
            return
        }

        if !bypassesAdGate {
            let adRequest = ExportMonetizationPolicy.request(for: .subtitleVideo, state: monetizationState)
            logAutomation(
                "subtitle_video_export_requested",
                fields: [
                    "status": .string(adRequest.shouldShowAd ? "ad_gate_ready" : "started"),
                    "output_format": .string(plan.outputFormat.rawValue),
                    "width_mode": .string(widthMode.rawValue),
                    "custom_width": .int(customWidth ?? 0),
                    "render_width": .int(plan.renderWidth),
                    "render_height": .int(plan.renderHeight),
                    "total_frames": .int(plan.totalFrames),
                    "output_filename": .string(plan.outputFilename),
                    "ad_placement": .string(adRequest.placement.rawValue),
                    "purchase_state": .string(adRequest.purchaseState),
                    "ad_required": .bool(adRequest.shouldShowAd),
                    "ad_format": .string(adRequest.format.rawValue),
                    "required_watch_seconds": .int(adRequest.requiredWatchSeconds ?? 0)
                ]
            )
            if adRequest.shouldShowAd {
                pendingSubtitleVideoExportAdGate = PendingSubtitleVideoExportAdGate(
                    request: adRequest,
                    styleSettings: normalizedSettings,
                    widthMode: widthMode,
                    customWidth: customWidth
                )
                subtitleVideoExportAdGatePresentation = ExportAdGatePresentation.presentation(
                    for: adRequest,
                    changedSubtitleCount: unsavedSubtitleChanges.changedSegmentCount,
                    textChangeCount: unsavedSubtitleChanges.textChangedIDs.count,
                    timingChangeCount: unsavedSubtitleChanges.timingChangedIDs.count,
                    currentFilename: AppUIStrings.subtitleVideoExportTitle,
                    saveAsFilename: plan.outputFilename
                )
                statusMessage = AppUIStrings.subtitleVideoExportAdGateReadyMessage
                preloadAdIfNeeded(adRequest)
                return
            }
        }

        clearPreparedSubtitleVideoExport(removeFile: true)
        isSubtitleVideoExportPickerPresented = false
        isSubtitleVideoExportInProgress = true
        subtitleVideoExportOperation = .subtitleOnly
        subtitleVideoExportProgress = 0
        statusMessage = AppUIStrings.subtitleVideoExportPreparingMessage
        logAutomation(
            "subtitle_video_export_requested",
            fields: [
                "status": .string("started"),
                "output_format": .string(plan.outputFormat.rawValue),
                "width_mode": .string(widthMode.rawValue),
                "custom_width": .int(customWidth ?? 0),
                "render_width": .int(plan.renderWidth),
                "render_height": .int(plan.renderHeight),
                "total_frames": .int(plan.totalFrames),
                "output_filename": .string(plan.outputFilename)
            ]
        )

        subtitleVideoExportTask = Task { [weak self] in
            do {
                let progressRelay = SubtitleVideoExportProgressRelay { [weak self] progress in
                    self?.subtitleVideoExportProgress = progress
                }
                let outputURL = try await Task.detached(priority: .userInitiated) {
                    try await SubtitleVideoExportRenderer.renderSync(
                        plan: plan,
                        subtitles: exportSubtitles,
                        settings: normalizedSettings,
                        reportProgress: { progress in
                            await progressRelay.report(progress)
                        }
                    )
                }.value

                await MainActor.run {
                    guard let self else { return }
                    self.subtitleVideoExportTask = nil
                    self.subtitleVideoExportProgress = 1
                    self.copyForcedPreparedExportIfNeeded(sourceURL: outputURL, operation: .subtitleOnly)
                    self.logAutomation(
                        "subtitle_video_export_rendered",
                        fields: [
                            "status": .string("ok"),
                            "output_format": .string(plan.outputFormat.rawValue),
                            "output_filename": .string(plan.outputFilename),
                            "render_width": .int(plan.renderWidth),
                            "render_height": .int(plan.renderHeight),
                            "total_frames": .int(plan.totalFrames)
                        ]
                    )
                    self.finalizeRenderedVideoExport(
                        outputURL: outputURL,
                        operation: .subtitleOnly,
                        completedFilename: plan.outputFilename
                    )
                }
            } catch let error as SubtitleVideoExportRenderError {
                await MainActor.run {
                    guard let self else { return }
                    self.subtitleVideoExportTask = nil
                    self.isSubtitleVideoExportInProgress = false
                    self.subtitleVideoExportProgress = 0
                    self.clearPreparedSubtitleVideoExport(removeFile: true)
                    switch error {
                    case .cancelled:
                        self.statusMessage = AppUIStrings.subtitleVideoExportCancelledMessage
                    default:
                        self.statusMessage = AppUIStrings.subtitleVideoExportFailed(
                            error.localizedDescription
                        )
                    }
                    self.logAutomation(
                        "subtitle_video_export_failed",
                        fields: [
                            "status": .string(error == .cancelled ? "cancelled" : "error"),
                            "output_format": .string(plan.outputFormat.rawValue),
                            "output_filename": .string(plan.outputFilename),
                            "reason": .string(error.localizedDescription)
                        ]
                    )
                }
            } catch {
                await MainActor.run {
                    guard let self else { return }
                    self.subtitleVideoExportTask = nil
                    self.isSubtitleVideoExportInProgress = false
                    self.subtitleVideoExportProgress = 0
                    self.clearPreparedSubtitleVideoExport(removeFile: true)
                    self.statusMessage = AppUIStrings.subtitleVideoExportFailed(error.localizedDescription)
                    self.logAutomation(
                        "subtitle_video_export_failed",
                        fields: [
                            "status": .string("error"),
                            "output_format": .string(plan.outputFormat.rawValue),
                            "output_filename": .string(plan.outputFilename),
                            "reason": .string(error.localizedDescription)
                        ]
                    )
                }
            }
        }
    }

    func requestVideoWithSubtitlesExport(styleSettings: SubtitleStyleSettings) {
        guard featureAccessSnapshot.videoWithSubtitlesExport.isVisible else {
            statusMessage = AppUIStrings.videoWithSubtitlesExportUnavailableMessage
            logAutomation(
                "video_with_subtitles_export_requested",
                fields: [
                    "status": .string("blocked"),
                    "reason": .string("hidden_in_current_surface")
                ]
            )
            return
        }

        if isSubtitleVideoExportInProgress {
            statusMessage = inProgressStatusMessage(for: subtitleVideoExportOperation)
            logAutomation(
                "video_with_subtitles_export_requested",
                fields: [
                    "status": .string("ignored"),
                    "reason": .string("already_running")
                ]
            )
            return
        }

        guard let exportSource = burnedSubtitleVideoExportSource else {
            statusMessage = AppUIStrings.videoWithSubtitlesExportNoVideoMessage
            logAutomation(
                "video_with_subtitles_export_requested",
                fields: [
                    "status": .string("validation_failed"),
                    "reason": .string("missing_video_source")
                ]
            )
            return
        }

        let exportSubtitles = correctedSubtitlesForCurrentFPS()
        guard exportSubtitles.contains(where: { !$0.isGap && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            statusMessage = AppUIStrings.subtitleVideoExportNoSubtitleMessage
            logAutomation(
                "video_with_subtitles_export_requested",
                fields: [
                    "status": .string("validation_failed"),
                    "reason": .string("no_subtitles")
                ]
            )
            return
        }

        let normalizedSettings = styleSettings.normalized
        let normalizedFPS = FrameClockSync.normalizeFPS(videoState.totalFrames > 0 ? videoState.normalizedFPS : 30)
        let outputFormat = editorInterfaceSettings.videoExportFormat
        let fallbackBaseName = subtitleVideoExportBaseName

        clearPreparedSubtitleVideoExport(removeFile: true)
        isSubtitleVideoExportPickerPresented = false
        isSubtitleVideoExportInProgress = true
        subtitleVideoExportOperation = .videoWithSubtitles
        subtitleVideoExportProgress = 0
        statusMessage = AppUIStrings.videoWithSubtitlesExportPreparingMessage
        logAutomation(
            "video_with_subtitles_export_requested",
            fields: [
                "status": .string("started"),
                "output_format": .string(outputFormat.rawValue),
                "source_name": .string(exportSource.displayName)
            ]
        )

        subtitleVideoExportTask = Task { [weak self] in
            do {
                let progressRelay = SubtitleVideoExportProgressRelay { [weak self] progress in
                    self?.subtitleVideoExportProgress = progress
                }
                let exportResult = try await Task.detached(priority: .userInitiated) {
                    try await BurnedSubtitleVideoExportRenderer.prepareAndRender(
                        source: exportSource,
                        subtitles: exportSubtitles,
                        settings: normalizedSettings,
                        outputFormat: outputFormat,
                        fallbackBaseName: fallbackBaseName,
                        fps: normalizedFPS,
                        reportProgress: { progress in
                            await progressRelay.report(progress)
                        }
                    )
                }.value

                await MainActor.run {
                    guard let self else { return }
                    self.subtitleVideoExportTask = nil
                    self.subtitleVideoExportProgress = 1
                    self.copyForcedPreparedExportIfNeeded(sourceURL: exportResult.0, operation: .videoWithSubtitles)
                    self.logAutomation(
                        "video_with_subtitles_export_rendered",
                        fields: [
                            "status": .string("ok"),
                            "output_format": .string(exportResult.1.outputFormat.rawValue),
                            "output_filename": .string(exportResult.1.outputFilename),
                            "render_width": .int(exportResult.1.renderWidth),
                            "render_height": .int(exportResult.1.renderHeight),
                            "source_codec": .string(exportResult.1.sourceCodec ?? "unknown"),
                            "source_bitrate": .int(exportResult.1.sourceBitrate ?? 0),
                            "source_color_primaries": .string(exportResult.1.sourceColorPrimaries ?? "unknown"),
                            "source_transfer_function": .string(exportResult.1.sourceTransferFunction ?? "unknown"),
                            "device_tier": .string(exportResult.1.deviceTier),
                            "allows_multi_pass": .bool(exportResult.1.allowsMultiPass),
                            "preset_candidates": .string(exportResult.1.presetCandidates.joined(separator: "|"))
                        ]
                    )
                    self.finalizeRenderedVideoExport(
                        outputURL: exportResult.0,
                        operation: .videoWithSubtitles,
                        completedFilename: exportResult.1.outputFilename
                    )
                }
            } catch let error as BurnedSubtitleVideoExportValidationError {
                await MainActor.run {
                    guard let self else { return }
                    self.subtitleVideoExportTask = nil
                    self.isSubtitleVideoExportInProgress = false
                    self.subtitleVideoExportProgress = 0
                    self.clearPreparedSubtitleVideoExport(removeFile: true)
                    self.statusMessage = error.localizedDescription
                    self.logAutomation(
                        "video_with_subtitles_export_failed",
                        fields: [
                            "status": .string("validation_failed"),
                            "reason": .string(error.localizedDescription)
                        ]
                    )
                }
            } catch let error as BurnedSubtitleVideoExportRenderError {
                await MainActor.run {
                    guard let self else { return }
                    self.subtitleVideoExportTask = nil
                    self.isSubtitleVideoExportInProgress = false
                    self.subtitleVideoExportProgress = 0
                    self.clearPreparedSubtitleVideoExport(removeFile: true)
                    switch error {
                    case .cancelled:
                        self.statusMessage = AppUIStrings.subtitleVideoExportCancelledMessage
                    default:
                        self.statusMessage = AppUIStrings.videoWithSubtitlesExportFailed(
                            error.localizedDescription
                        )
                    }
                    self.logAutomation(
                        "video_with_subtitles_export_failed",
                        fields: [
                            "status": .string(error == .cancelled ? "cancelled" : "error"),
                            "reason": .string(error.localizedDescription)
                        ]
                    )
                }
            } catch {
                await MainActor.run {
                    guard let self else { return }
                    self.subtitleVideoExportTask = nil
                    self.isSubtitleVideoExportInProgress = false
                    self.subtitleVideoExportProgress = 0
                    self.clearPreparedSubtitleVideoExport(removeFile: true)
                    self.statusMessage = AppUIStrings.videoWithSubtitlesExportFailed(error.localizedDescription)
                    self.logAutomation(
                        "video_with_subtitles_export_failed",
                        fields: [
                            "status": .string("error"),
                            "reason": .string(error.localizedDescription)
                        ]
                    )
                }
            }
        }
    }

    func handleSubtitleVideoExportPickerCompletion(_ result: Result<URL, Error>) {
        let tempURL = subtitleVideoExportPreparedURL
        let operation = subtitleVideoExportOperation
        subtitleVideoExportTask = nil
        isSubtitleVideoExportInProgress = false
        isSubtitleVideoExportPickerPresented = false
        subtitleVideoExportProgress = 0

        switch result {
        case .success(let url):
            statusMessage = operation == .videoWithSubtitles
                ? AppUIStrings.videoWithSubtitlesExportCompletedMessage(url.lastPathComponent)
                : AppUIStrings.subtitleVideoExportCompletedMessage(url.lastPathComponent)
            logAutomation(
                operation == .videoWithSubtitles
                    ? "video_with_subtitles_export_completed"
                    : "subtitle_video_export_completed",
                fields: [
                    "status": .string("ok"),
                    "output_filename": .string(AutomationLogger.pathTail(url))
                ]
            )
        case .failure(let error):
            let nsError = error as NSError
            if nsError.domain == NSCocoaErrorDomain, nsError.code == CocoaError.userCancelled.rawValue {
                statusMessage = AppUIStrings.subtitleVideoExportCancelledMessage
                logAutomation(
                    operation == .videoWithSubtitles
                        ? "video_with_subtitles_export_completed"
                        : "subtitle_video_export_completed",
                    fields: [
                        "status": .string("cancelled")
                    ]
                )
            } else {
                statusMessage = operation == .videoWithSubtitles
                    ? AppUIStrings.videoWithSubtitlesExportFailed(error.localizedDescription)
                    : AppUIStrings.subtitleVideoExportFailed(error.localizedDescription)
                logAutomation(
                    operation == .videoWithSubtitles
                        ? "video_with_subtitles_export_completed"
                        : "subtitle_video_export_completed",
                    fields: [
                        "status": .string("error"),
                        "reason": .string(error.localizedDescription)
                    ]
                )
            }
        }

        subtitleVideoExportPreparedURL = nil
        subtitleVideoExportOperation = nil
        if let tempURL {
            try? FileManager.default.removeItem(at: tempURL)
        }
    }

    private func clearPreparedSubtitleVideoExport(removeFile: Bool) {
        if removeFile, let subtitleVideoExportPreparedURL {
            try? FileManager.default.removeItem(at: subtitleVideoExportPreparedURL)
        }
        pendingSubtitleVideoExportAdGate = nil
        subtitleVideoExportAdGatePresentation = nil
        subtitleVideoExportPreparedURL = nil
        subtitleVideoExportOperation = nil
        subtitleVideoExportProgress = 0
    }

    private func clearPreparedFCPXMLExport(removeFile: Bool) {
        if removeFile {
            if let fcpxmlExportPreparedDirectoryURL {
                try? FileManager.default.removeItem(at: fcpxmlExportPreparedDirectoryURL)
            }
            if let fcpxmlExportPreparedURL {
                if fcpxmlExportPreparedDirectoryURL == nil
                    || !fcpxmlExportPreparedURL.path.hasPrefix(fcpxmlExportPreparedDirectoryURL!.path) {
                    try? FileManager.default.removeItem(at: fcpxmlExportPreparedURL)
                }
            }
            if let fcpxmlExportPreparedSidecarURL {
                if fcpxmlExportPreparedDirectoryURL == nil
                    || !fcpxmlExportPreparedSidecarURL.path.hasPrefix(fcpxmlExportPreparedDirectoryURL!.path) {
                    try? FileManager.default.removeItem(at: fcpxmlExportPreparedSidecarURL)
                }
            }
        }
        fcpxmlExportPreparedURL = nil
        fcpxmlExportPreparedSidecarURL = nil
        fcpxmlExportPreparedDirectoryURL = nil
        fcpxmlExportPreparedExportURLs = []
    }

    private func completePreparedFCPXMLExport(
        outputURL: URL,
        srtURL: URL,
        packagedVideoURL: URL?,
        videoMode: FinalCutProjectExportVideoMode,
        video: FinalCutProjectExportVideo
    ) {
        fcpxmlExportPreparedURL = outputURL
        fcpxmlExportPreparedExportURLs = [
            outputURL,
            srtURL,
            packagedVideoURL
        ].compactMap { $0 }
        isFCPXMLExportPickerPresented = true
        statusMessage = AppUIStrings.fcpxmlExportReadyMessage(outputURL.lastPathComponent)
        logAutomation(
            "fcpxml_export_prepared",
            fields: [
                "status": .string("ok"),
                "video_mode": .string(videoMode.rawValue),
                "includes_video_reference": .bool(videoMode.includesVideoReference),
                "export_file_count": .int(fcpxmlExportPreparedExportURLs.count),
                "media_reference_mode": .string(videoMode.includesVideoReference ? "relative_to_fcpxml" : "none"),
                "output_filename": .string(outputURL.lastPathComponent),
                "video_filename": .string(packagedVideoURL.map(AutomationLogger.pathTail) ?? video.fileURL.map(AutomationLogger.pathTail) ?? video.displayName),
                "srt_filename": .string(AutomationLogger.pathTail(srtURL)),
                "fps": .double(video.fps)
            ]
        )
    }

    private func failPreparedFCPXMLExport(
        videoMode: FinalCutProjectExportVideoMode,
        error: Error
    ) {
        subtitleVideoExportTask = nil
        isSubtitleVideoExportInProgress = false
        subtitleVideoExportOperation = nil
        subtitleVideoExportProgress = 0
        clearPreparedFCPXMLExport(removeFile: true)
        if error is CancellationError {
            statusMessage = AppUIStrings.fcpxmlExportCancelledMessage
            logAutomation(
                "fcpxml_export_failed",
                fields: [
                    "status": .string("cancelled"),
                    "video_mode": .string(videoMode.rawValue)
                ]
            )
            return
        }

        statusMessage = error.localizedDescription.isEmpty
            ? AppUIStrings.fcpxmlExportFailed("Unknown error")
            : AppUIStrings.fcpxmlExportFailed(error.localizedDescription)
        logAutomation(
            "fcpxml_export_failed",
            fields: [
                "status": .string("error"),
                "video_mode": .string(videoMode.rawValue),
                "reason": .string(error.localizedDescription)
            ]
        )
    }

    private func inProgressStatusMessage(for operation: SubtitleVideoExportProgressOperation?) -> String {
        switch operation {
        case .videoWithSubtitles:
            return AppUIStrings.videoWithSubtitlesExportInProgressMessage
        case .fcpxmlIncludeVideo:
            return AppUIStrings.fcpxmlExportInProgressMessage
        case .subtitleOnly, .none:
            return AppUIStrings.subtitleVideoExportInProgressMessage
        }
    }

    private func finalizeRenderedVideoExport(
        outputURL: URL,
        operation: SubtitleVideoExportProgressOperation,
        completedFilename: String
    ) {
        Task { [weak self] in
            guard let self else { return }
            do {
                _ = try await PhotoLibraryVideoSavePipeline.saveVideo(at: outputURL)
                await MainActor.run {
                    self.subtitleVideoExportTask = nil
                    self.isSubtitleVideoExportInProgress = false
                    self.isSubtitleVideoExportPickerPresented = false
                    self.subtitleVideoExportPreparedURL = nil
                    self.subtitleVideoExportOperation = nil
                    self.subtitleVideoExportProgress = 0
                    self.statusMessage = operation == .videoWithSubtitles
                        ? AppUIStrings.videoWithSubtitlesExportSavedToPhotosMessage(completedFilename)
                        : AppUIStrings.subtitleVideoExportSavedToPhotosMessage(completedFilename)
                    self.logAutomation(
                        operation == .videoWithSubtitles
                            ? "video_with_subtitles_export_saved_to_photos"
                            : "subtitle_video_export_saved_to_photos",
                        fields: [
                            "status": .string("ok"),
                            "output_filename": .string(completedFilename)
                        ]
                    )
                    try? FileManager.default.removeItem(at: outputURL)
                }
            } catch {
                await MainActor.run {
                    self.subtitleVideoExportTask = nil
                    self.isSubtitleVideoExportInProgress = false
                    self.subtitleVideoExportPreparedURL = outputURL
                    self.subtitleVideoExportOperation = operation
                    self.isSubtitleVideoExportPickerPresented = true
                    self.statusMessage = operation == .videoWithSubtitles
                        ? AppUIStrings.videoWithSubtitlesExportReadyMessage(completedFilename)
                        : AppUIStrings.subtitleVideoExportReadyMessage(completedFilename)
                    self.logAutomation(
                        operation == .videoWithSubtitles
                            ? "video_with_subtitles_export_saved_to_photos"
                            : "subtitle_video_export_saved_to_photos",
                        fields: [
                            "status": .string("fallback_to_files"),
                            "output_filename": .string(completedFilename),
                            "reason": .string(error.localizedDescription)
                        ]
                    )
                }
            }
        }
    }

    func togglePlayback() {
        guard player != nil else { return }
        if isPlaying {
            playbackController.pause()
        } else {
            selectedSubtitleID = nil
            playbackController.play()
        }
        setPlaybackActive(playbackController.isPlaying)
        logAutomation("video_playback_toggled", fields: ["is_playing": .bool(isPlaying)])
    }

    func toggleSelectedSubtitleLoopPlayback() {
        guard player != nil else { return }
        guard let segment = selectedSubtitleLoopTargetSegment else {
            statusMessage = AppUIStrings.timelineTrackpadSegmentLoopUnavailableMessage
            logAutomation(
                "selected_subtitle_loop_toggled",
                fields: [
                    "status": .string("unavailable"),
                    "reason": .string("no_selected_subtitle")
                ]
            )
            return
        }

        if isSelectedSubtitleLoopPlaybackActive,
           selectedSubtitleLoopSegmentID == segment.id {
            clearSelectedSubtitleLoopPlayback(pausePlayback: true, logReason: "manual_stop")
            return
        }

        selectedSubtitleID = segment.id
        selectedSubtitleLoopSegmentID = segment.id
        selectedSubtitleLoopTimeRange = segment.start...segment.end
        isSelectedSubtitleLoopPlaybackActive = true
        seek(
            toFrame: FrameClockSync.frame(for: segment.start, fps: videoState.fps),
            exact: true,
            clearsSelection: false
        )
        playbackController.play()
        setPlaybackActive(playbackController.isPlaying)
        statusMessage = AppUIStrings.timelineTrackpadSegmentLoopStartedMessage
        logAutomation(
            "selected_subtitle_loop_toggled",
            fields: [
                "status": .string("started"),
                "segment_id": .string(segment.id.uuidString),
                "index": .int(segment.index),
                "start_sec": .double(segment.start),
                "end_sec": .double(segment.end)
            ]
        )
    }

    func pausePlaybackForTimelineInteraction() {
        guard isPlaying else { return }
        playbackController.pause()
        setPlaybackActive(playbackController.isPlaying)
        logAutomation(
            "video_playback_paused_for_timeline_interaction",
            fields: ["display_fps": .int(PlaybackRefreshClock.supportedDisplayFPS())]
        )
    }

    func seekZero() {
        seek(to: 0, exact: true)
        logAutomation("video_seek_zero", fields: ["target_sec": .double(0)])
    }

    func scrubWaveform(toFrame frame: Int, finished: Bool, timelineIsExpanded: Bool = false) {
        guard editableTimelineTotalFrames > 0 else { return }
        let targetFrame = FrameClockSync.clampedFrame(frame, totalFrames: editableTimelineTotalFrames)
        guard targetFrame != videoState.currentFrame || finished else { return }
        activeTimelineScrubPreviewFrame = finished ? nil : targetFrame
        selectedSubtitleID = nil
        previewTimelinePosition(toFrame: targetFrame)
        let now = ProcessInfo.processInfo.systemUptime
        let interval = timelineIsExpanded
            ? TimelineScrubSeekPerformancePolicy.minimumPreviewInterval(
                videoDuration: videoState.durationFrameTime,
                isTimelineExpanded: timelineIsExpanded
            )
            : 0
        guard waveformSeekCoalescer.shouldSeek(
            frame: targetFrame,
            finished: finished,
            now: now,
            minimumPreviewInterval: interval
        ) else {
            return
        }
        seek(toFrame: targetFrame, exact: finished)
        if finished {
            logAutomation(
                "timeline_waveform_scrubbed",
                fields: ["target_frame": .int(targetFrame)]
            )
        }
    }

    func focusTimelineNavigation(atFrame frame: Int) {
        guard editableTimelineTotalFrames > 0 else { return }
        let targetFrame = FrameClockSync.clampedFrame(frame, totalFrames: editableTimelineTotalFrames)
        guard let focusedSubtitleID = SubtitleTimelineNavigationFocus.focusedSubtitleID(
            in: subtitles,
            frame: targetFrame,
            fps: videoState.normalizedFPS
        ) else {
            selectedSubtitleID = nil
            return
        }

        guard let focusedSubtitle = subtitles.first(where: { $0.id == focusedSubtitleID && !$0.isGap }) else {
            selectedSubtitleID = focusedSubtitleID
            return
        }

        let segmentStartFrame = FrameClockSync.segmentFrameRange(
            for: focusedSubtitle,
            fps: videoState.normalizedFPS
        ).lowerBound

        if selectedSubtitleID != focusedSubtitleID || videoState.currentFrame != segmentStartFrame {
            selectSubtitleAndSyncPlayback(focusedSubtitleID)
            return
        }

        selectedSubtitleID = focusedSubtitleID
    }

    // 삭제 금지: 터치위젯 자막 스크롤에서는 선택 상태만 갱신하고 재생 프레임은 유지해
    // 플레이해드를 가운데 기준으로 고정한다.
    func focusTimelineNavigationWithSelectionOnly(atFrame frame: Int) {
        guard editableTimelineTotalFrames > 0 else { return }
        let targetFrame = FrameClockSync.clampedFrame(frame, totalFrames: editableTimelineTotalFrames)
        guard let focusedSubtitleID = SubtitleTimelineNavigationFocus.focusedSubtitleID(
            in: subtitles,
            frame: targetFrame,
            fps: videoState.normalizedFPS
        ) else {
            selectedSubtitleID = nil
            if voiceScriptState.isActive {
                voiceScriptState.selectedSegmentID = nil
            }
            return
        }

        selectedSubtitleID = focusedSubtitleID
        if voiceScriptState.isActive {
            voiceScriptState.selectedSegmentID = focusedSubtitleID
        }
    }

    func scrubTimelineNavigation(
        toFrame frame: Int,
        finished: Bool,
        timelineIsExpanded: Bool = false,
        avoidEdgeSubtitleSelection: Bool = false
    ) {
        guard editableTimelineTotalFrames > 0 else { return }
        let targetFrame = FrameClockSync.clampedFrame(frame, totalFrames: editableTimelineTotalFrames)
        activeTimelineScrubPreviewFrame = finished ? nil : targetFrame
        previewTimelinePosition(toFrame: targetFrame)

        let now = ProcessInfo.processInfo.systemUptime
        let interval = TimelineScrubSeekPerformancePolicy.minimumPreviewInterval(
            videoDuration: videoState.durationFrameTime,
            isTimelineExpanded: timelineIsExpanded
        )
        let shouldSeek = timelineNavigationSeekCoalescer.shouldSeek(
            frame: targetFrame,
            finished: finished,
            now: now,
            minimumPreviewInterval: interval
        )
        if shouldSeek {
            seek(toFrame: targetFrame, exact: finished, clearsSelection: false)
        }
        syncTimelineNavigationSelection(
            targetFrame: targetFrame,
            allowEdgeFallback: !avoidEdgeSubtitleSelection
        )
        if finished {
            logAutomation(
                "timeline_navigation_scrubbed",
                fields: ["target_frame": .int(targetFrame)]
            )
        }
    }

    func preloadLocalFixturesIfNeeded() {
        let env = ProcessInfo.processInfo.environment
        guard env["AISS_PRELOAD_LOCAL_FIXTURE"] == "1" else { return }

        var preloadURLs: [URL] = []
        if selectedVideoURL == nil, let path = env["AISS_PRELOAD_VIDEO_PATH"], !path.isEmpty {
            preloadURLs.append(URL(fileURLWithPath: path))
        }
        if selectedSrtURL == nil, let path = env["AISS_PRELOAD_SRT_PATH"], !path.isEmpty {
            preloadURLs.append(URL(fileURLWithPath: path))
        }
        guard !preloadURLs.isEmpty else { return }

        let expandedURLs = PairedFileResolver.expandedImportURLs(for: preloadURLs)
        logAutomation(
            "fixture_preload_resolved",
            fields: [
                "selected_count": .int(preloadURLs.count),
                "resolved_count": .int(expandedURLs.count)
            ]
        )
        handleImportedFiles(expandedURLs)
        applyForcedGlobalCanvasOverlapIfNeeded()
        applyForcedUnsavedChangeMarkersForSnapshotIfNeeded()
        createPreloadedVoiceInputPlaceholderIfNeeded()
        requestForcedSeekToFirstSubtitleIfNeeded()
        requestForcedVideoWithSubtitlesExportIfNeeded()
        requestForcedFCPXMLExportIfNeeded()
    }

    private func requestForcedSeekToFirstSubtitleIfNeeded(attempt: Int = 0) {
        let env = ProcessInfo.processInfo.environment
        guard env["AISS_FORCE_SEEK_TO_FIRST_SUBTITLE"] == "1",
              !didForceSeekToFirstSubtitle else {
            return
        }

        guard let firstSubtitle = correctedSubtitlesForCurrentFPS().first(where: { !$0.isGap }) else {
            guard attempt < 20 else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                self?.requestForcedSeekToFirstSubtitleIfNeeded(attempt: attempt + 1)
            }
            return
        }

        didForceSeekToFirstSubtitle = true
        let frame = FrameClockSync.frame(for: firstSubtitle.start, fps: videoState.normalizedFPS, mode: .floor)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self else { return }
            self.selectedSubtitleID = firstSubtitle.id
            self.seek(toFrame: frame, exact: true, clearsSelection: false)
            self.logAutomation(
                "first_subtitle_seek_forced",
                fields: [
                    "status": .string("ok"),
                    "target_frame": .int(frame)
                ]
            )
        }
    }

    private func requestForcedSRTExportAdGateIfNeeded() {
        guard ProcessInfo.processInfo.environment["AISS_FORCE_SRT_EXPORT_AD_GATE"] == "1",
              !didForceSRTExportAdGate else {
            return
        }
        didForceSRTExportAdGate = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            self.requestSRTExport()
            self.requestForcedSRTExportAdActionIfNeeded()
        }
    }

    private func requestForcedSRTExportAdActionIfNeeded(attempt: Int = 0) {
        let env = ProcessInfo.processInfo.environment
        guard let action = env["AISS_FORCE_SRT_EXPORT_AD_ACTION"]?.lowercased(),
              !didForceSRTExportAdAction else {
            return
        }

        guard srtExportAdGatePresentation != nil else {
            guard attempt < 20 else {
                logAutomation(
                    "srt_export_ad_gate_forced_action",
                    fields: [
                        "status": .string("timeout"),
                        "attempt": .int(attempt),
                        "action": .string(action)
                    ]
                )
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                self?.requestForcedSRTExportAdActionIfNeeded(attempt: attempt + 1)
            }
            return
        }

        didForceSRTExportAdAction = true
        logAutomation(
            "srt_export_ad_gate_forced_action",
            fields: [
                "status": .string("triggered"),
                "attempt": .int(attempt),
                "action": .string(action)
            ]
        )
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            switch action {
            case "save":
                self.continueSRTExportAfterAdGate()
            case "save_as", "saveas":
                self.continueSRTSaveAsAfterAdGate()
            case "cancel":
                self.cancelSRTExportAdGate()
            default:
                self.didForceSRTExportAdAction = false
                self.logAutomation(
                    "srt_export_ad_gate_forced_action",
                    fields: [
                        "status": .string("unsupported"),
                        "attempt": .int(attempt),
                        "action": .string(action)
                    ]
                )
            }
        }
    }

    private func requestForcedVideoWithSubtitlesExportIfNeeded(attempt: Int = 0) {
        let env = ProcessInfo.processInfo.environment
        guard env["AISS_FORCE_VIDEO_WITH_SUBTITLES_EXPORT"] == "1",
              !didForceVideoWithSubtitlesExport else {
            return
        }

        let canExport = burnedSubtitleVideoExportSource != nil &&
            correctedSubtitlesForCurrentFPS().contains(where: { !$0.isGap && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        guard canExport else {
            guard attempt < 20 else {
                logAutomation(
                    "video_with_subtitles_export_forced",
                    fields: [
                        "status": .string("timeout"),
                        "attempt": .int(attempt)
                    ]
                )
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.requestForcedVideoWithSubtitlesExportIfNeeded(attempt: attempt + 1)
            }
            return
        }

        didForceVideoWithSubtitlesExport = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self else { return }
            self.requestVideoWithSubtitlesExport(styleSettings: self.subtitleStyleSettings)
        }
    }

    private func requestForcedFCPXMLExportIfNeeded(attempt: Int = 0) {
        let env = ProcessInfo.processInfo.environment
        guard let rawMode = env["AISS_FORCE_FCPXML_EXPORT"]?.lowercased(),
              !rawMode.isEmpty,
              !didForceFCPXMLExport else {
            return
        }

        let videoMode: FinalCutProjectExportVideoMode
        switch rawMode {
        case "1", "include_video", "includevideo", "video":
            videoMode = .ipad
        case "exclude_video", "excludevideo", "subtitle_only", "subtitles_only":
            videoMode = .excludeVideo
        default:
            logAutomation(
                "fcpxml_export_forced",
                fields: [
                    "status": .string("unsupported"),
                    "mode": .string(rawMode)
                ]
            )
            return
        }

        let hasExportableVideo = selectedVideoURL != nil || selectedPhotoLibraryVideoIdentifier != nil
        let hasExportableSubtitle = correctedSubtitlesForCurrentFPS().contains {
            !$0.isGap && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        guard hasExportableVideo, hasExportableSubtitle else {
            guard attempt < 20 else {
                logAutomation(
                    "fcpxml_export_forced",
                    fields: [
                        "status": .string("timeout"),
                        "attempt": .int(attempt),
                        "mode": .string(rawMode)
                    ]
                )
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.requestForcedFCPXMLExportIfNeeded(attempt: attempt + 1)
            }
            return
        }

        didForceFCPXMLExport = true
        logAutomation(
            "fcpxml_export_forced",
            fields: [
                "status": .string("triggered"),
                "attempt": .int(attempt),
                "mode": .string(videoMode.rawValue)
            ]
        )
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.requestFCPXMLExport(videoMode: videoMode)
        }
    }

    private func copyForcedPreparedExportIfNeeded(sourceURL: URL, operation: SubtitleVideoExportProgressOperation) {
        guard let rawPath = ProcessInfo.processInfo.environment["AISS_FORCE_EXPORT_COPY_PATH"],
              !rawPath.isEmpty else {
            return
        }

        let destinationURL = URL(fileURLWithPath: rawPath)
        do {
            let parentURL = destinationURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: parentURL, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try FileManager.default.removeItem(at: destinationURL)
            }
            try FileManager.default.copyItem(at: sourceURL, to: destinationURL)
            logAutomation(
                "forced_export_copied",
                fields: [
                    "status": .string("ok"),
                    "operation": .string(exportProgressOperationName(operation)),
                    "filename": .string(destinationURL.lastPathComponent)
                ]
            )
        } catch {
            logAutomation(
                "forced_export_copied",
                fields: [
                    "status": .string("error"),
                    "operation": .string(exportProgressOperationName(operation)),
                    "filename": .string(destinationURL.lastPathComponent),
                    "reason": .string(error.localizedDescription)
                ]
            )
        }
    }

    private func exportProgressOperationName(_ operation: SubtitleVideoExportProgressOperation?) -> String {
        switch operation {
        case .subtitleOnly:
            return "subtitle_only"
        case .videoWithSubtitles:
            return "video_with_subtitles"
        case .fcpxmlIncludeVideo:
            return "fcpxml_include_video"
        case .none:
            return "unknown"
        }
    }

    func tearDownPlaybackObservers() {
        playbackController.tearDownObservers()
        playbackController.syncPlaybackActive(false)
        setPlaybackActive(false)
    }

    func stepFrame(_ direction: Int) {
        seek(toFrame: videoState.currentFrame + direction, exact: true)
        logAutomation("video_frame_step", fields: ["direction": .int(direction)])
    }

    func jumpToFrame(_ frame: Int) {
        let targetFrame = FrameClockSync.clampedFrame(frame, totalFrames: editableTimelineTotalFrames)
        seek(toFrame: targetFrame, exact: true)
        statusMessage = AppUIStrings.videoFrameJumpedMessage(targetFrame)
        logAutomation("video_frame_jump", fields: ["target_frame": .int(targetFrame)])
    }

    func previewFrameJump(to frame: Int) {
        guard editableTimelineTotalFrames > 0 else { return }
        let targetFrame = FrameClockSync.clampedFrame(frame, totalFrames: editableTimelineTotalFrames)
        guard targetFrame != videoState.currentFrame else { return }
        seek(toFrame: targetFrame, exact: false, clearsSelection: false)
        logAutomation("video_frame_jump_previewed", fields: ["target_frame": .int(targetFrame)])
    }

    func rollbackPreviewedFrameJump(to frame: Int) {
        guard editableTimelineTotalFrames > 0 else { return }
        let restoreFrame = FrameClockSync.clampedFrame(frame, totalFrames: editableTimelineTotalFrames)
        guard restoreFrame != videoState.currentFrame else { return }
        seek(toFrame: restoreFrame, exact: true, clearsSelection: false)
        logAutomation("video_frame_jump_cancelled", fields: ["restored_frame": .int(restoreFrame)])
    }

    func openVideoInfo() {
        logAutomation(
            "video_info_opened",
            fields: [
                "filename": .string(videoState.sourceName),
                "duration": .double(videoState.durationFrameTime),
                "fps": .double(videoState.normalizedFPS),
                "total_frames": .int(videoState.totalFrames),
                "resolution": .string(videoState.sourceInfoText),
                "recorded": .string(videoState.details.recordedDate ?? AppUIStrings.videoInfoUnavailableValue),
                "created": .string(videoState.details.createdDate ?? AppUIStrings.videoInfoUnavailableValue),
                "imported": .string(videoState.details.importedDate ?? AppUIStrings.videoInfoUnavailableValue),
                "modified": .string(videoState.details.modifiedDate ?? AppUIStrings.videoInfoUnavailableValue),
                "file_size_bytes": .int(Int(videoState.details.fileSizeBytes ?? 0)),
                "camera": .string(videoState.details.cameraSummary ?? AppUIStrings.videoInfoUnavailableValue),
                "location": .string(videoState.details.locationSummary ?? AppUIStrings.videoInfoUnavailableValue),
                "container": .string(videoState.details.container ?? AppUIStrings.videoInfoUnavailableValue),
                "codec": .string(videoState.details.codec ?? AppUIStrings.videoInfoUnknownValue),
                "bitrate_bps": .int(videoState.details.bitrate ?? 0),
                "audio": .string(videoState.details.audioSummary ?? AppUIStrings.videoInfoUnavailableValue),
                "audio_format": .string(videoState.details.audioFormat ?? AppUIStrings.videoInfoUnavailableValue),
                "audio_sample_rate_hz": .double(videoState.details.audioSampleRate ?? 0),
                "audio_bit_depth": .int(videoState.details.audioBitDepth ?? 0),
                "audio_channels": .int(videoState.details.audioChannels ?? 0),
                "audio_bitrate_bps": .int(videoState.details.audioBitrate ?? 0),
                "pixel_format": .string(videoState.details.pixelFormat ?? AppUIStrings.videoInfoUnavailableValue),
                "chroma": .string(videoState.details.chromaSubsampling ?? AppUIStrings.videoInfoUnavailableValue),
                "color_primaries": .string(videoState.details.colorPrimaries ?? AppUIStrings.videoInfoUnavailableValue),
                "transfer": .string(videoState.details.transferFunction ?? AppUIStrings.videoInfoUnavailableValue),
                "ycbcr_matrix": .string(videoState.details.yCbCrMatrix ?? AppUIStrings.videoInfoUnavailableValue),
                "hdr": .string(videoState.details.hdrSummary ?? AppUIStrings.videoInfoUnavailableValue),
                "status": .string("ok")
            ]
        )
    }

    func jumpToPreviousBoundary() {
        let fps = videoState.normalizedFPS
        let boundaries = subtitles.map { FrameClockSync.frame(for: $0.start, fps: fps) }.sorted()
        let frameThreshold = max(videoState.currentFrame - max(1, Int((fps * 0.15).rounded())), 0)
        let targetFrame = boundaries.last(where: { $0 < frameThreshold }) ?? 0
        seek(toFrame: targetFrame)
        logAutomation("video_jump_previous_boundary", fields: ["target_frame": .int(targetFrame)])
    }

    func jumpToNextBoundary() {
        let fps = videoState.normalizedFPS
        let boundaries = subtitles.map { FrameClockSync.frame(for: $0.start, fps: fps) }.sorted()
        let frameThreshold = videoState.currentFrame + max(1, Int((fps * 0.15).rounded()))
        let fallback = FrameClockSync.clampedFrame(
            videoState.currentFrame + Int((fps * 5).rounded()),
            totalFrames: editableTimelineTotalFrames
        )
        let targetFrame = boundaries.first(where: { $0 > frameThreshold }) ?? fallback
        seek(toFrame: targetFrame)
        logAutomation("video_jump_next_boundary", fields: ["target_frame": .int(targetFrame)])
    }

    private func replaceSelectedVideoURL(with url: URL) {
        selectedVideoURL?.stopAccessingSecurityScopedResource()
        selectedPhotoLibraryVideoIdentifier = nil
        _ = url.startAccessingSecurityScopedResource()
        selectedVideoURL = url
    }

    private func replaceSelectedPhotoLibraryVideo(with localIdentifier: String) {
        selectedVideoURL?.stopAccessingSecurityScopedResource()
        selectedVideoURL = nil
        selectedPhotoLibraryVideoIdentifier = localIdentifier
    }

    private func clearSelectedSrtURL() {
        selectedSrtURL?.stopAccessingSecurityScopedResource()
        selectedSrtURL = nil
    }

    private func replaceSelectedSrtURL(with url: URL) {
        clearSelectedSrtURL()
        _ = url.startAccessingSecurityScopedResource()
        selectedSrtURL = url
    }

    private func replaceActiveImportSecurityScopes(with urls: [URL]) {
        clearActiveImportSecurityScopes()
        addActiveImportSecurityScopes(for: urls)
    }

    private func addActiveImportSecurityScopes(for urls: [URL]) {
        var activeKeys = Set(activeImportSecurityScopedURLs.map(Self.securityScopeKey))
        for url in PairedFileResolver.securityScopeCandidates(for: urls) {
            guard activeKeys.insert(Self.securityScopeKey(for: url)).inserted else { continue }
            guard url.startAccessingSecurityScopedResource() else { continue }
            activeImportSecurityScopedURLs.append(url)
        }
    }

    private func clearActiveImportSecurityScopes() {
        activeImportSecurityScopedURLs.forEach { $0.stopAccessingSecurityScopedResource() }
        activeImportSecurityScopedURLs = []
    }

    private static func securityScopeKey(for url: URL) -> String {
        url.standardizedFileURL.path
            .precomposedStringWithCanonicalMapping
            .lowercased()
    }

    private static func securityScopeKey(forPath path: String) -> String {
        URL(fileURLWithPath: path).standardizedFileURL.path
            .precomposedStringWithCanonicalMapping
            .lowercased()
    }

    private static func fileListDescription(_ urls: [URL]) -> String {
        urls.map(\.lastPathComponent).joined(separator: ",")
    }

    private static func directoryURL(from url: URL) -> URL? {
        let standardizedURL = url.standardizedFileURL
        if standardizedURL.hasDirectoryPath {
            return standardizedURL
        }
        if (try? standardizedURL.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
            return URL(fileURLWithPath: standardizedURL.path, isDirectory: true).standardizedFileURL
        }
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: standardizedURL.path, isDirectory: &isDirectory),
           isDirectory.boolValue {
            return URL(fileURLWithPath: standardizedURL.path, isDirectory: true).standardizedFileURL
        }
        return nil
    }

    private func accessBridgeURL(for url: URL) -> URL? {
        let fileKey = PairedFileResolver.normalizedFileKey(for: url)
        if let bridgeURL = importAccessBridgeURLByFileKey[fileKey] {
            return bridgeURL
        }

        let fallbackBridgeURL = (activeImportSecurityScopedURLs + [selectedVideoURL, selectedSrtURL].compactMap { $0 })
            .first { candidateURL in
                PairedFileResolver.normalizedFileKey(for: candidateURL) != fileKey &&
                PairedFileResolver.isVideoFile(candidateURL) &&
                baseName(for: candidateURL) == baseName(for: url)
            }
        if let fallbackBridgeURL {
            importAccessBridgeURLByFileKey[fileKey] = fallbackBridgeURL
        }
        return fallbackBridgeURL
    }

    private func companionFolderCandidateURL(
        for subtitleURL: URL,
        preferredFolderPath: String? = nil
    ) -> URL? {
        let normalizedPreferredFolderPath = preferredFolderPath.map(Self.securityScopeKey(forPath:))
        var folderURLs = activeCompanionFolderAccesses.map(\.url) +
            activeImportSecurityScopedURLs.compactMap(Self.directoryURL(from:))
        if let normalizedPreferredFolderPath,
           let preferredIndex = folderURLs.firstIndex(where: {
               Self.securityScopeKey(for: $0) == normalizedPreferredFolderPath
           }) {
            let preferredFolderURL = folderURLs.remove(at: preferredIndex)
            folderURLs.insert(preferredFolderURL, at: 0)
        }

        let subtitleFilenameKey = Self.bridgedFilenameKey(for: subtitleURL)
        var visitedFolderKeys = Set<String>()
        for folderURL in folderURLs {
            let folderKey = Self.securityScopeKey(for: folderURL)
            guard visitedFolderKeys.insert(folderKey).inserted else { continue }

            let directCandidateURL = folderURL.appendingPathComponent(
                subtitleURL.lastPathComponent,
                isDirectory: false
            )
            if FileManager.default.fileExists(atPath: directCandidateURL.path) {
                return directCandidateURL
            }

            let directoryCandidates = (try? FileManager.default.contentsOfDirectory(
                at: folderURL,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )) ?? []
            if let matchedCandidateURL = directoryCandidates.first(where: {
                Self.bridgedFilenameKey(for: $0) == subtitleFilenameKey
            }) {
                return matchedCandidateURL
            }
        }

        return nil
    }

    private func isPermissionDeniedError(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain,
           nsError.code == CocoaError.fileReadNoPermission.rawValue {
            return true
        }

        let normalizedDescription = nsError.localizedDescription
            .precomposedStringWithCanonicalMapping
            .lowercased()
        return normalizedDescription.contains("don't have permission") ||
            normalizedDescription.contains("do not have permission") ||
            normalizedDescription.contains("permission")
    }

    private func prepareCompanionFolderFallbackIfNeeded(for url: URL, error: Error) -> Bool {
        guard isPermissionDeniedError(error),
              PairedFileResolver.isSRTFile(url),
              let bridgeURL = accessBridgeURL(for: url),
              PairedFileResolver.isVideoFile(bridgeURL) else {
            return false
        }

        companionImportSession.requestFolderAccess(for: PendingCompanionFolderImport(
            subtitleURL: url,
            bridgeURL: bridgeURL
        ))
        statusMessage = AppUIStrings.matchingSubtitleFolderAccessMessage(url.lastPathComponent)
        logAutomation(
            "companion_folder_access_requested",
            fields: [
                "subtitle_filename": .string(AutomationLogger.pathTail(url)),
                "bridge_filename": .string(AutomationLogger.pathTail(bridgeURL)),
                "reason": .string("permission_denied"),
                "status": .string("requested")
            ]
        )
        presentCompanionAccessPicker()
        return true
    }

    func presentCompanionAccessPicker() {
        let requestID = UUID()
        companionImportSession.beginPickerRequest(requestID)
        importPickerMode = .companionFolder
        isImportPickerPresented = false
        isCompanionAccessPickerPresented = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self, requestID] in
            Task { @MainActor in
                guard let self,
                      self.companionImportSession.pickerRequestID == requestID,
                      self.companionImportSession.pendingImport != nil,
                      self.importPickerMode == .companionFolder else {
                    return
                }
                self.isCompanionAccessPickerPresented = true
                self.logAutomation(
                    "companion_access_picker_presented",
                    fields: [
                        "initial_directory": .string(
                            self.companionAccessInitialDirectoryURL.map(AutomationLogger.pathTail) ?? ""
                        ),
                        "status": .string("presented")
                    ]
                )
            }
        }
    }

    private func matchingPendingSubtitleAccessURL(
        _ accessURL: URL,
        pendingImport: PendingCompanionFolderImport
    ) -> URL? {
        guard PairedFileResolver.isSRTFile(accessURL) else { return nil }
        let selectedSubtitleKey = Self.bridgedFilenameKey(for: accessURL)
        let pendingSubtitleKey = Self.bridgedFilenameKey(for: pendingImport.subtitleURL)
        guard selectedSubtitleKey == pendingSubtitleKey ||
              baseName(for: accessURL) == baseName(for: pendingImport.subtitleURL) ||
              baseName(for: accessURL) == baseName(for: pendingImport.bridgeURL) else {
            return nil
        }
        return accessURL
    }

    private func clearCompanionFolderImportState(resetImportPickerMode: Bool = false) {
        companionImportSession.clear()
        isCompanionAccessPickerPresented = false
        if resetImportPickerMode {
            importPickerMode = .files
        }
    }

    private func reacquireSelectedFileSecurityScopes() {
        let selectedURLs = [
            selectedVideoURL,
            selectedSrtURL,
            loadedAISSProjectURL,
            projectEditableFinalTrackURL
        ].compactMap { $0 }
        guard !selectedURLs.isEmpty else { return }
        replaceActiveImportSecurityScopes(with: selectedURLs)
    }

    private func persistGrantedCompanionFolders(for urls: [URL]) {
        let directoryURLs = (urls + activeImportSecurityScopedURLs)
            .map { Self.directoryURL(from: $0) ?? $0.deletingLastPathComponent().standardizedFileURL }
        guard !directoryURLs.isEmpty else { return }

        var recordedKeys = Set<String>()
        directoryURLs.forEach { url in
            let key = Self.securityScopeKey(for: url)
            guard recordedKeys.insert(key).inserted else { return }
            _ = companionFolderAccessStore.recordFolder(url: url)
        }
    }

    private func reacquireCompanionFolderSecurityScopes() {
        clearActiveCompanionFolderSecurityScopes()
        activeCompanionFolderAccesses = companionFolderAccessStore.resolvedAccesses()
    }

    private func clearActiveCompanionFolderSecurityScopes() {
        activeCompanionFolderAccesses.forEach { $0.stopAccessingIfNeeded() }
        activeCompanionFolderAccesses = []
    }

    private func correctedSubtitlesForCurrentFPS() -> [SubtitleSegment] {
        guard let quantizationCorrectionFPS else {
            return subtitles
        }
        return SubtitleTimelineRows.correctingQuantizationOverlaps(
            for: subtitles,
            fps: quantizationCorrectionFPS
        )
    }

    private func applyFrameQuantizationOverlapCorrectionIfNeeded(context: String) {
        // CORE UX FEATURE: do not trim imported subtitle edges until the real
        // timeline fps exists. The empty-state fallback fps must never cut
        // tightly spaced captions during SRT-only loads.
        // 삭제 금지: this guard prevents 1-2 frame subtitle boundaries from
        // being shortened before video metadata resolves the actual fps.
        guard quantizationCorrectionFPS != nil else { return }
        let corrected = correctedSubtitlesForCurrentFPS()
        let correctedCount = zip(subtitles, corrected).filter { $0 != $1 }.count
        guard correctedCount > 0 else { return }
        subtitles = corrected
        logAutomation(
            "subtitle_quantization_overlap_corrected",
            fields: [
                "context": .string(context),
                "corrected_count": .int(correctedCount),
                "fps": .double(canvasVideoState.normalizedFPS),
                "status": .string("ok")
            ]
        )
    }

    private var currentImportedSubtitleNormalizationFPS: Double {
        FrameClockSync.normalizeFPS(videoState.totalFrames > 0 ? videoState.normalizedFPS : 30)
    }

    private struct ImportedSubtitleFrameSegment {
        let segment: SubtitleSegment
        let startFrame: Int
        var endFrame: Int
    }

    private func importedSubtitleFrameSegments(
        from segments: [SubtitleSegment],
        fps: Double
    ) -> [ImportedSubtitleFrameSegment] {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        return segments
            .filter { !$0.isGap }
            .sorted { lhs, rhs in
                if lhs.start != rhs.start { return lhs.start < rhs.start }
                if lhs.end != rhs.end { return lhs.end < rhs.end }
                return lhs.index < rhs.index
            }
            .map { segment in
                let startFrame = FrameClockSync.frame(for: segment.start, fps: normalizedFPS, mode: .nearest)
                let endFrame = max(
                    startFrame + 1,
                    FrameClockSync.frame(for: segment.end, fps: normalizedFPS, mode: .nearest)
                )
                return ImportedSubtitleFrameSegment(
                    segment: segment,
                    startFrame: startFrame,
                    endFrame: endFrame
                )
            }
    }

    private func subtitleSegments(
        from frameSegments: [ImportedSubtitleFrameSegment],
        fps: Double
    ) -> [SubtitleSegment] {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        return frameSegments.map { item in
            SubtitleSegment(
                id: item.segment.id,
                index: item.segment.index,
                start: FrameClockSync.time(for: item.startFrame, fps: normalizedFPS),
                end: FrameClockSync.time(for: item.endFrame, fps: normalizedFPS),
                text: item.segment.text,
                speaker: item.segment.speaker,
                speakerLineAssignments: item.segment.speakerLineAssignments,
                isGap: item.segment.isGap,
                source: item.segment.source
            )
        }
    }

    private func quantizeSubtitleSegments(_ segments: [SubtitleSegment], fps: Double) -> [SubtitleSegment] {
        subtitleSegments(
            from: importedSubtitleFrameSegments(from: segments, fps: fps),
            fps: fps
        )
    }

    private func normalizedImportedSubtitles(
        _ importedSegments: [SubtitleSegment],
        fps: Double
    ) -> [SubtitleSegment] {
        let prepared = speakerPreviewSegmentsIfNeeded(
            trimmedSegmentsForAutomationIfNeeded(importedSegments)
        )
        if videoState.totalFrames > 0 {
            // CORE UX: Run quantization overlap correction on the RAW (unquantized)
            // segments BEFORE quantizing them, so that sub-frame quantization overlaps
            // are correctly resolved, while keeping frame-aligned overlaps intact.
            let correctedRaw = SubtitleTimelineRows.correctingQuantizationOverlaps(
                for: prepared,
                fps: fps
            )
            return absorbingShortImportedSilenceGaps(in: correctedRaw, fps: fps)
        } else {
            return absorbingShortImportedSilenceGaps(in: prepared, fps: fps)
        }
    }

    private func absorbingShortImportedSilenceGaps(
        in segments: [SubtitleSegment],
        fps: Double
    ) -> [SubtitleSegment] {
        guard !segments.isEmpty else { return segments }

        let normalizedFPS = FrameClockSync.normalizeFPS(fps)

        if videoState.totalFrames == 0 {
            // Keep raw unquantized times when no video is loaded, avoiding early quantization to 30fps fallback
            let sorted = segments
                .filter { !$0.isGap }
                .sorted { lhs, rhs in
                    if lhs.start != rhs.start { return lhs.start < rhs.start }
                    if lhs.end != rhs.end { return lhs.end < rhs.end }
                    return lhs.index < rhs.index
                }
            guard sorted.count > 1 else { return sorted }
            var normalized = sorted
            var shortGapCount = 0
            for index in 0..<(normalized.count - 1) {
                let current = normalized[index]
                let next = normalized[index + 1]
                let currentEndFrame = FrameClockSync.frame(for: current.end, fps: normalizedFPS, mode: .nearest)
                let nextStartFrame = FrameClockSync.frame(for: next.start, fps: normalizedFPS, mode: .nearest)
                let gapFrames = nextStartFrame - currentEndFrame

                // 삭제 금지: imported 1/2/3-frame silence gaps are treated as accidental.
                // On initial load they must collapse into the previous subtitle segment.
                guard gapFrames > 0, gapFrames <= 3 else { continue }
                shortGapCount += 1
                normalized[index] = SubtitleSegment(
                    id: current.id,
                    index: current.index,
                    start: current.start,
                    end: next.start,
                    text: current.text,
                    speaker: current.speaker,
                    speakerLineAssignments: current.speakerLineAssignments,
                    isGap: current.isGap,
                    source: current.source
                )
            }
            if shortGapCount > 0 {
                logAutomation(
                    "subtitle_import_short_silence_absorbed",
                    fields: [
                        "gap_count": .int(shortGapCount),
                        "threshold_frames": .int(3),
                        "fps": .double(normalizedFPS),
                        "status": .string("ok")
                    ]
                )
            }
            return SubtitleTimelineRows.renumber(normalized)
        } else {
            // Standard frame-aligned quantization and gap absorption when video is loaded
            var normalized = importedSubtitleFrameSegments(from: segments, fps: normalizedFPS)
            guard normalized.count > 1 else {
                return SubtitleTimelineRows.renumber(
                    subtitleSegments(from: normalized, fps: normalizedFPS)
                )
            }

            var shortGapCount = 0

            for index in 0..<(normalized.count - 1) {
                let nextStartFrame = normalized[index + 1].startFrame
                let gapFrames = nextStartFrame - normalized[index].endFrame

                // 삭제 금지: imported 1/2/3-frame silence gaps are treated as accidental.
                // On initial load they must collapse into the previous subtitle segment.
                guard gapFrames > 0, gapFrames <= 3 else { continue }

                shortGapCount += 1
                normalized[index].endFrame = nextStartFrame
            }

            if shortGapCount > 0 {
                logAutomation(
                    "subtitle_import_short_silence_absorbed",
                    fields: [
                        "gap_count": .int(shortGapCount),
                        "threshold_frames": .int(3),
                        "fps": .double(normalizedFPS),
                        "status": .string("ok")
                    ]
                )
            }

            return SubtitleTimelineRows.renumber(
                subtitleSegments(from: normalized, fps: normalizedFPS)
            )
        }
    }

    private func repairedImportedSubtitleErrors(
        in segments: [SubtitleSegment],
        fps: Double
    ) -> [SubtitleSegment] {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let minimumDuration = 1.0 / normalizedFPS
        let sameStartTolerance = minimumDuration * 0.5
        func sortForRepair(_ items: [SubtitleSegment]) -> [SubtitleSegment] {
            items.sorted { lhs, rhs in
                if lhs.start != rhs.start { return lhs.start < rhs.start }
                if lhs.end != rhs.end { return lhs.end < rhs.end }
                if lhs.index != rhs.index { return lhs.index < rhs.index }
                return lhs.id.uuidString < rhs.id.uuidString
            }
        }
        var repaired = sortForRepair(segments.filter { !$0.isGap })

        guard repaired.count > 1 else { return SubtitleTimelineRows.renumber(repaired) }

        var didChange = true
        var remainingPasses = repaired.count * repaired.count
        while didChange && remainingPasses > 0 {
            didChange = false
            remainingPasses -= 1
            repaired = sortForRepair(repaired)

            for index in 0..<(repaired.count - 1) {
                let current = repaired[index]
                let next = repaired[index + 1]
                guard current.end > next.start else { continue }

                if abs(current.start - next.start) <= sameStartTolerance {
                    let shiftedStart = current.end
                    let shiftedEnd = max(next.end, shiftedStart + minimumDuration)
                    if shiftedStart != next.start || shiftedEnd != next.end {
                        repaired[index + 1] = SubtitleSegment(
                            id: next.id,
                            index: next.index,
                            start: shiftedStart,
                            end: shiftedEnd,
                            text: next.text,
                            speaker: next.speaker,
                            speakerLineAssignments: next.speakerLineAssignments,
                            isGap: next.isGap,
                            source: next.source
                        )
                        didChange = true
                        repaired = sortForRepair(repaired)
                        break
                    }
                    continue
                }

                let candidateEnd = next.start
                let repairedEnd = max(current.start + minimumDuration, candidateEnd)
                if repairedEnd != current.end {
                    repaired[index] = SubtitleSegment(
                        id: current.id,
                        index: current.index,
                        start: current.start,
                        end: repairedEnd,
                        text: current.text,
                        speaker: current.speaker,
                        speakerLineAssignments: current.speakerLineAssignments,
                        isGap: current.isGap,
                        source: current.source
                    )
                    didChange = true
                    repaired = sortForRepair(repaired)
                    break
                }
            }
        }

        return SubtitleTimelineRows.renumber(sortForRepair(repaired))
    }

    @discardableResult
    private func autoRepairImportedSubtitleErrorsIfNeeded(context: String) -> Bool {
        let fingerprint = Self.timelineSourceFingerprint(for: subtitles)
        let overlapCount = SubtitleTimelineRows.overlappingSegmentIDs(
            for: subtitles,
            fps: quantizationCorrectionFPS
        ).count

        guard overlapCount > 0 else {
            subtitleImportRepairPrompt = nil
            dismissedSubtitleImportRepairFingerprint = nil
            return false
        }

        guard dismissedSubtitleImportRepairFingerprint != fingerprint else {
            return false
        }

        let repaired = repairedImportedSubtitleErrors(
            in: subtitles,
            fps: currentImportedSubtitleNormalizationFPS
        )
        guard repaired != subtitles else {
            refreshSubtitleImportRepairPromptIfNeeded()
            return false
        }

        let overlapCountAfterRepair = SubtitleTimelineRows.overlappingSegmentIDs(
            for: repaired,
            fps: quantizationCorrectionFPS
        ).count
        let originalByID = Dictionary(uniqueKeysWithValues: subtitles.filter { !$0.isGap }.map { ($0.id, $0) })
        let preservesEditableMetadata = repaired.allSatisfy { segment in
            guard let original = originalByID[segment.id] else { return false }
            return segment.text == original.text
                && segment.speaker == original.speaker
                && segment.speakerLineAssignments == original.speakerLineAssignments
                && segment.source == original.source
        }
        let hasValidTiming = repaired.allSatisfy {
            $0.start.isFinite && $0.end.isFinite && $0.end > $0.start
        }
        guard overlapCountAfterRepair == 0,
              repaired.count == originalByID.count,
              preservesEditableMetadata,
              hasValidTiming else {
            subtitleImportRepairPrompt = nil
            logAutomation(
                "subtitle_import_errors_auto_fix_skipped",
                fields: [
                    "context": .string(context),
                    "overlap_count_before": .int(overlapCount),
                    "overlap_count_after": .int(overlapCountAfterRepair),
                    "segment_count": .int(subtitles.filter { !$0.isGap }.count),
                    "repaired_segment_count": .int(repaired.count),
                    "fps": .double(currentImportedSubtitleNormalizationFPS),
                    "status": .string("unsafe")
                ]
            )
            return false
        }
        subtitles = repaired
        timelineCache = nil
        statusMessage = AppUIStrings.subtitleImportRepairAppliedMessage
        subtitleImportRepairPrompt = SubtitleImportRepairPromptState(
            overlappingSegmentCount: overlapCount
        )
        dismissedSubtitleImportRepairFingerprint = nil
        logAutomation(
            "subtitle_import_errors_auto_fixed",
            fields: [
                "context": .string(context),
                "overlap_count_before": .int(overlapCount),
                "overlap_count_after": .int(overlapCountAfterRepair),
                "segment_count": .int(repaired.count),
                "fps": .double(currentImportedSubtitleNormalizationFPS),
                "status": .string("ok")
            ]
        )
        return true
    }

    private func refreshSubtitleImportRepairPromptIfNeeded() {
        let fingerprint = Self.timelineSourceFingerprint(for: subtitles)
        let overlapCount = SubtitleTimelineRows.overlappingSegmentIDs(
            for: subtitles,
            fps: quantizationCorrectionFPS
        ).count

        guard overlapCount > 0 else {
            subtitleImportRepairPrompt = nil
            dismissedSubtitleImportRepairFingerprint = nil
            return
        }

        guard dismissedSubtitleImportRepairFingerprint != fingerprint else {
            return
        }

        subtitleImportRepairPrompt = SubtitleImportRepairPromptState(
            overlappingSegmentCount: overlapCount
        )
    }

    private func applyVideoMetadata(_ metadata: VideoFileMetadata, sourceName: String) {
        let fps = FrameClockSync.normalizeFPS(metadata.fps)
        let totalFrames = FrameClockSync.frameCount(duration: metadata.duration, fps: fps)
        videoState = VideoPresentationState(
            currentTime: 0,
            duration: FrameClockSync.time(for: totalFrames, fps: fps),
            currentFrame: 0,
            totalFrames: totalFrames,
            fps: fps,
            resolution: metadata.resolution,
            sourceName: sourceName,
            details: metadata.details,
            sourceTimecode: metadata.sourceTimecode
        )
        if needsPostMetadataImportedSubtitleNormalization {
            let quantized = quantizeSubtitleSegments(subtitles, fps: fps)
            subtitles = absorbingShortImportedSilenceGaps(in: quantized, fps: fps)
            needsPostMetadataImportedSubtitleNormalization = false
        }
        if !waveformCache.isEmpty {
            waveformCache = waveformCache.updatingDescriptor(
                duration: videoState.durationFrameTime,
                fps: videoState.fps,
                sourceID: sourceName
            )
        }
        applyFrameQuantizationOverlapCorrectionIfNeeded(context: "video_metadata")
        autoRepairImportedSubtitleErrorsIfNeeded(context: "video_metadata")
        createPreloadedVoiceInputPlaceholderIfNeeded()
    }

    private func applyProjectTimelineMetadata(_ mappedFields: AISSProjectMappedFields) {
        let fps = FrameClockSync.normalizeFPS(mappedFields.primaryFPS)
        let totalFrames = max(0, mappedFields.totalFrames)
        videoState = VideoPresentationState(
            currentTime: FrameClockSync.time(for: mappedFields.lastPlayheadFrame, fps: fps),
            duration: mappedFields.totalDuration,
            currentFrame: mappedFields.lastPlayheadFrame,
            totalFrames: totalFrames,
            fps: fps,
            resolution: mappedFields.mediaAsset?.sourceSize ?? .zero,
            sourceName: mappedFields.mediaAsset?.displayName ?? mappedFields.title
        )
        if !waveformCache.isEmpty {
            waveformCache = waveformCache.updatingDescriptor(
                duration: videoState.durationFrameTime,
                fps: videoState.fps,
                sourceID: videoState.sourceName
            )
        }
        createPreloadedVoiceInputPlaceholderIfNeeded()
    }

    private func startWaveformLoad(from url: URL, requestID: UUID) {
        deferredWaveformStartTask?.cancel()
        let request = WaveformAsyncLoadRequest(
            requestID: requestID,
            url: url,
            sourceID: url.lastPathComponent,
            durationHint: videoState.duration > 0 ? videoState.duration : nil,
            fps: videoState.fps
        )
        logAutomation(
            "waveform_load_started",
            fields: [
                "filename": .string(AutomationLogger.pathTail(url)),
                "status": .string("loading"),
                "async": .bool(true)
            ]
        )
        let task = waveformLoader(request)
        waveformLoadTask = task
        Task { [weak self] in
            let result = await task.value
            await MainActor.run { [weak self] in
                self?.applyWaveformLoadResult(result, filename: AutomationLogger.pathTail(url))
            }
        }
    }

    private func startWaveformLoad(
        from asset: AVAsset,
        sourceID: String,
        cacheKey: String? = nil,
        requestID: UUID
    ) {
        deferredWaveformStartTask?.cancel()
        let request = WaveformAsyncAssetLoadRequest(
            requestID: requestID,
            asset: asset,
            sourceID: sourceID,
            cacheKey: cacheKey,
            durationHint: videoState.duration > 0 ? videoState.duration : nil,
            fps: videoState.fps
        )
        logAutomation(
            "waveform_load_started",
            fields: [
                "filename": .string(sourceID),
                "source": .string("photo_library"),
                "status": .string("loading"),
                "async": .bool(true)
            ]
        )
        let task = WaveformAsyncLoader.load(request: request)
        waveformLoadTask = task
        Task { [weak self] in
            let result = await task.value
            await MainActor.run { [weak self] in
                self?.applyWaveformLoadResult(result, filename: sourceID)
            }
        }
    }

    private func applyWaveformLoadResult(_ result: WaveformAsyncLoadResult, filename: String) {
        guard waveformRequestID == result.requestID else {
            return
        }
        waveformLoadTask = nil
        if result.isCancelled {
            waveformLoadState = .cancelled(requestID: result.requestID)
            logAutomation(
                "waveform_load_cancelled",
                fields: [
                    "filename": .string(filename),
                    "elapsed_ms": .int(result.elapsedMilliseconds),
                    "status": .string("cancelled")
                ]
            )
            return
        }

        waveformPeaks = result.waveform.waveform
        waveformCache = result.cache.updatingDescriptor(
            duration: videoState.durationFrameTime > 0 ? videoState.durationFrameTime : result.cache.descriptor.duration,
            fps: videoState.fps,
            sourceID: result.cache.descriptor.sourceID
        )
        waveformLoadState = waveformPeaks.isEmpty
            ? .empty(requestID: result.requestID)
            : .loaded(
                requestID: result.requestID,
                peakCount: waveformPeaks.count,
                cacheLevelCount: waveformCache.levels.count
            )
        logAutomation(
            "waveform_loaded",
            fields: [
                "filename": .string(filename),
                "peak_count": .int(waveformPeaks.count),
                "source_peak_count": .int(result.waveform.waveform.count),
                "cache_level_count": .int(waveformCache.levels.count),
                "duration": .double(waveformCache.descriptor.duration),
                "elapsed_ms": .int(result.elapsedMilliseconds),
                "async": .bool(true),
                "state": .string(waveformLoadState.accessibilityValue),
                "status": .string(result.waveform.waveform.isEmpty ? "empty" : "ok")
            ]
        )
        if waveformLoadState.usesFallbackTimeline {
            logAutomation(
                "waveform_fallback_enabled",
                fields: [
                    "filename": .string(filename),
                    "duration": .double(waveformCache.descriptor.duration),
                    "total_frames": .int(videoState.totalFrames),
                    "fps": .double(videoState.fps),
                    "status": .string("active")
                ]
            )
        }
    }

    private func startWaveformSpeechRegionLoad(from url: URL, requestID: UUID) {
        waveformSpeechRegionSession.clearDeferredStartTaskReference()
        let request = WaveformSpeechRegionLoadRequest(
            requestID: requestID,
            url: url,
            sourceID: url.lastPathComponent,
            durationHint: videoState.duration > 0 ? videoState.duration : nil,
            sensitivitySettings: editorInterfaceSettings.effectiveWaveformVADSettings
        )
        logAutomation(
            "waveform_speech_region_load_started",
            fields: [
                "filename": .string(AutomationLogger.pathTail(url)),
                "status": .string("loading"),
                "async": .bool(true)
            ]
        )
        handleWaveformSpeechRegionLoadTask(
            speechRegionLoader(request),
            filename: AutomationLogger.pathTail(url)
        )
    }

    private func startWaveformSpeechRegionLoad(
        from asset: AVAsset,
        sourceID: String,
        cacheKey: String? = nil,
        requestID: UUID
    ) {
        waveformSpeechRegionSession.clearDeferredStartTaskReference()
        let request = WaveformSpeechRegionAssetLoadRequest(
            requestID: requestID,
            asset: asset,
            sourceID: sourceID,
            cacheKey: cacheKey,
            durationHint: videoState.duration > 0 ? videoState.duration : nil,
            sensitivitySettings: editorInterfaceSettings.effectiveWaveformVADSettings
        )
        logAutomation(
            "waveform_speech_region_load_started",
            fields: [
                "filename": .string(sourceID),
                "source": .string("photo_library"),
                "status": .string("loading"),
                "async": .bool(true)
            ]
        )
        handleWaveformSpeechRegionLoadTask(
            speechRegionAssetLoader(request),
            filename: sourceID
        )
    }

    private func handleWaveformSpeechRegionLoadTask(
        _ task: Task<WaveformSpeechRegionLoadResult, Never>,
        filename: String
    ) {
        waveformSpeechRegionSession.replaceLoadTask(task)
        Task { [weak self] in
            let result = await task.value
            await MainActor.run { [weak self] in
                self?.applyWaveformSpeechRegionLoadResult(result, filename: filename)
            }
        }
    }

    private func applyWaveformSpeechRegionLoadResult(_ result: WaveformSpeechRegionLoadResult, filename: String) {
        guard waveformSpeechRegionSession.finishRequest(result.requestID) else {
            return
        }
        if result.isCancelled {
            waveformSpeechRegionLoadState = .cancelled(requestID: result.requestID)
            logAutomation(
                "waveform_speech_region_load_cancelled",
                fields: [
                    "filename": .string(filename),
                    "elapsed_ms": .int(result.elapsedMilliseconds),
                    "status": .string("cancelled")
                ]
            )
            return
        }

        waveformSpeechRanges = result.extraction.speechRanges
        waveformSpeechRegionLoadState = waveformSpeechRanges.isEmpty
            ? .empty(requestID: result.requestID, detectorLabel: result.extraction.detectorLabel)
            : .loaded(
                requestID: result.requestID,
                rangeCount: waveformSpeechRanges.count,
                detectorLabel: result.extraction.detectorLabel
            )
        logAutomation(
            "waveform_speech_region_loaded",
            fields: [
                "filename": .string(filename),
                "range_count": .int(waveformSpeechRanges.count),
                "duration": .double(result.extraction.duration),
                "elapsed_ms": .int(result.elapsedMilliseconds),
                "detector_label": .string(result.extraction.detectorLabel),
                "detector_source": .string(result.extraction.detectorSource),
                "state": .string(waveformSpeechRegionLoadState.accessibilityValue),
                "status": .string(waveformSpeechRanges.isEmpty ? "empty" : "ok")
            ]
        )
    }

    private func cancelWaveformLoad(resetState: Bool) {
        deferredWaveformStartTask?.cancel()
        deferredWaveformStartTask = nil
        waveformLoadTask?.cancel()
        waveformLoadTask = nil
        waveformSpeechRegionSession.cancel(resetRequestID: resetState)
        if resetState {
            waveformLoadState = .idle
            waveformSpeechRegionLoadState = .idle
        }
    }

    private func beginMediaLoadSession() -> MediaLoadSessionContext {
        let metadataRequestID = UUID()
        self.metadataRequestID = metadataRequestID
        metadataLoadTask?.cancel()
        cancelWaveformLoad(resetState: false)

        let waveformRequestID = UUID()
        self.waveformRequestID = waveformRequestID
        let speechRegionRequestID: UUID? = editorInterfaceSettings.waveformVADEnabled
            ? waveformSpeechRegionSession.beginRequest()
            : nil

        waveformPeaks = []
        waveformCache = .empty
        waveformLoadState = .loading(requestID: waveformRequestID)
        waveformSpeechRanges = []
        waveformSpeechRegionLoadState = speechRegionRequestID.map { .loading(requestID: $0) } ?? .idle

        return MediaLoadSessionContext(
            metadataRequestID: metadataRequestID,
            waveformRequestID: waveformRequestID,
            speechRegionRequestID: speechRegionRequestID
        )
    }

    private struct LoadedMediaPlayerLogContext {
        let event: String
        let filename: String
        let playbackSource: String
        let source: String?

        init(
            event: String,
            filename: String,
            playbackSource: String,
            source: String? = nil
        ) {
            self.event = event
            self.filename = filename
            self.playbackSource = playbackSource
            self.source = source
        }
    }

    private struct LoadedMediaOpenContext {
        let sourceName: String
        let asset: AVAsset
        let replaceSelection: () -> Void
        let playerLogContext: LoadedMediaPlayerLogContext
        let statusMessage: String
        let startWaveform: (UUID) -> Void
        let startSpeechRegions: (UUID) -> Void
    }

    private func openLoadedMedia(using context: LoadedMediaOpenContext) {
        playbackController.clear()
        player = nil
        context.replaceSelection()
        setPlaybackActive(false)
        videoState = VideoPresentationState.empty
        videoState.sourceName = context.sourceName

        let loadSession = beginMediaLoadSession()

        prepareLoadedMediaPlayerIfNeeded(
            for: context.asset,
            requestID: loadSession.metadataRequestID,
            event: context.playerLogContext.event,
            filename: context.playerLogContext.filename,
            playbackSource: context.playerLogContext.playbackSource,
            source: context.playerLogContext.source
        )

        finalizeLoadedMediaOpen(
            statusMessage: context.statusMessage,
            asset: context.asset,
            metadataRequestID: loadSession.metadataRequestID,
            sourceName: context.sourceName,
            startWaveform: {
                context.startWaveform(loadSession.waveformRequestID)
            },
            startSpeechRegions: {
                if let speechRegionRequestID = loadSession.speechRegionRequestID {
                    context.startSpeechRegions(speechRegionRequestID)
                }
            }
        )
    }

    private func prepareLoadedMediaPlayer(for asset: AVAsset) {
        player = playbackController.preparePlayer(
            for: asset,
            disablePlayer: ProcessInfo.processInfo.environment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] == "1",
            onTimeUpdate: { [weak self] currentTime, playing in
                Task { @MainActor in
                    guard let self else { return }
                    self.syncPlaybackState(currentTime: currentTime)
                    self.setPlaybackActive(playing)
                }
            },
            onPlaybackEnded: { [weak self] in
                Task { @MainActor in
                    guard let self else { return }
                    self.setPlaybackActive(false)
                    self.syncPlaybackState(currentTime: self.videoState.duration)
                }
            }
        )
    }

    private func logLoadedMedia(
        event: String,
        filename: String,
        playbackSource: String,
        source: String? = nil
    ) {
        var fields: [String: AutomationLogValue] = [
            "filename": .string(filename),
            "is_player_ready": .bool(player != nil),
            "playback_source": .string(playbackSource),
            "status": .string("ok")
        ]
        if let source {
            fields["source"] = .string(source)
        }
        logAutomation(event, fields: fields)
    }

    private func prepareLoadedMediaPlayerIfNeeded(
        for asset: AVAsset,
        requestID: UUID,
        event: String,
        filename: String,
        playbackSource: String,
        source: String? = nil
    ) {
        let apply: @MainActor () -> Void = { [weak self] in
            guard let self else { return }
            self.prepareLoadedMediaPlayer(for: asset)
            self.logLoadedMedia(
                event: event,
                filename: filename,
                playbackSource: playbackSource,
                source: source
            )
        }

        guard metadataRequestID == requestID else { return }
        apply()
    }

    private func finalizeLoadedMediaOpen(
        statusMessage: String,
        asset: AVAsset,
        metadataRequestID: UUID,
        sourceName: String,
        startWaveform: () -> Void,
        startSpeechRegions: () -> Void
    ) {
        self.statusMessage = statusMessage
        startMetadataLoad(
            from: asset,
            requestID: metadataRequestID,
            sourceName: sourceName
        )
        startWaveform()
        startSpeechRegions()
    }

    private func startMetadataLoad(from asset: AVAsset, requestID: UUID, sourceName: String) {
        metadataLoadTask?.cancel()
        metadataLoadTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: VideoPreviewPerformancePolicy.deferredMetadataLoadDelayNanoseconds)
            guard !Task.isCancelled else { return }
            let metadata = await VideoFileMetadata.load(from: asset)
            await MainActor.run {
                guard let self, self.metadataRequestID == requestID else { return }
                self.applyVideoMetadata(metadata, sourceName: sourceName)
            }
        }
    }

    private func scheduleWaveformLoad(
        from asset: AVAsset,
        sourceID: String,
        cacheKey: String? = nil,
        requestID: UUID
    ) {
        scheduleDeferredWaveformStart(requestID: requestID) { [weak self] in
            self?.startWaveformLoad(
                from: asset,
                sourceID: sourceID,
                cacheKey: cacheKey,
                requestID: requestID
            )
        }
    }

    private func scheduleWaveformSpeechRegionLoad(
        from asset: AVAsset,
        sourceID: String,
        cacheKey: String? = nil,
        requestID: UUID,
        reason: WaveformSpeechRegionReloadReason = .mediaOpen
    ) {
        scheduleDeferredWaveformSpeechRegionStart(requestID: requestID, reason: reason) { [weak self] in
            self?.startWaveformSpeechRegionLoad(
                from: asset,
                sourceID: sourceID,
                cacheKey: cacheKey,
                requestID: requestID
            )
        }
    }

    private func scheduleWaveformLoad(from url: URL, requestID: UUID) {
        scheduleDeferredWaveformStart(requestID: requestID) { [weak self] in
            self?.startWaveformLoad(from: url, requestID: requestID)
        }
    }

    private func scheduleDeferredWaveformStart(
        requestID: UUID,
        operation: @escaping @MainActor () -> Void
    ) {
        deferredWaveformStartTask?.cancel()
        let delay = VideoPreviewPerformancePolicy.deferredWaveformLoadDelayNanoseconds
        if delay == 0 {
            operation()
            return
        }
        deferredWaveformStartTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: delay)
            await MainActor.run {
                guard let self, self.waveformRequestID == requestID else { return }
                operation()
            }
        }
    }

    private func scheduleWaveformSpeechRegionLoad(
        from url: URL,
        requestID: UUID,
        reason: WaveformSpeechRegionReloadReason = .mediaOpen
    ) {
        scheduleDeferredWaveformSpeechRegionStart(requestID: requestID, reason: reason) { [weak self] in
            self?.startWaveformSpeechRegionLoad(from: url, requestID: requestID)
        }
    }

    private func scheduleDeferredWaveformSpeechRegionStart(
        requestID: UUID,
        reason: WaveformSpeechRegionReloadReason,
        operation: @escaping @MainActor () -> Void
    ) {
        waveformSpeechRegionSession.replaceDeferredStartTask(nil)
        let delay: UInt64
        switch reason {
        case .mediaOpen:
            delay = VideoPreviewPerformancePolicy.deferredWaveformSpeechRegionLoadDelayNanoseconds
        case .settingsChange:
            delay = 80_000_000
        }
        if delay == 0 {
            operation()
            return
        }
        waveformSpeechRegionSession.replaceDeferredStartTask(Task { [weak self] in
            try? await Task.sleep(nanoseconds: delay)
            await MainActor.run {
                guard let self, self.waveformSpeechRegionSession.matches(requestID) else { return }
                operation()
            }
        })
    }

    private static func previewAsset(for url: URL) -> AVURLAsset {
        AVURLAsset(
            url: url,
            options: [AVURLAssetPreferPreciseDurationAndTimingKey: false]
        )
    }

    private func syncPlaybackState(currentTime: TimeInterval) {
        if let previewFrame = activeTimelineScrubPreviewFrame {
            let previewState = TimelinePlayerSync.synchronizedTimelineState(
                from: videoState,
                targetFrame: previewFrame
            )
            let activeSubtitleChanged = syncPlaybackActiveSubtitleIfNeeded(currentFrame: previewState.currentFrame)
            samplePlaybackPerformanceIfNeeded(for: previewState)
            guard previewState.currentFrame != videoState.currentFrame
                || previewState.totalFrames != videoState.totalFrames
                || previewState.currentTime != videoState.currentTime
                || activeSubtitleChanged else {
                return
            }
            videoState = previewState
            return
        }

        if let adjustedLoopTime = applySelectedSubtitleLoopIfNeeded(currentTime: currentTime) {
            let loopState = TimelinePlayerSync.synchronizedState(
                from: videoState,
                currentTime: adjustedLoopTime
            )
            let activeSubtitleChanged = syncPlaybackActiveSubtitleIfNeeded(currentFrame: loopState.currentFrame)
            samplePlaybackPerformanceIfNeeded(for: loopState)
            guard loopState.currentFrame != videoState.currentFrame
                || loopState.totalFrames != videoState.totalFrames
                || loopState.currentTime != videoState.currentTime
                || activeSubtitleChanged else {
                return
            }
            videoState = loopState
            return
        }

        let nextState = TimelinePlayerSync.synchronizedState(
            from: videoState,
            currentTime: currentTime,
            preservingScrubPreviewFrame: activeTimelineScrubPreviewFrame
        )
        let activeSubtitleChanged = syncPlaybackActiveSubtitleIfNeeded(currentFrame: nextState.currentFrame)
        samplePlaybackPerformanceIfNeeded(for: nextState)
        guard nextState.currentFrame != videoState.currentFrame
            || nextState.totalFrames != videoState.totalFrames
            || nextState.currentTime != videoState.currentTime
            || activeSubtitleChanged else {
            return
        }
        videoState = nextState
    }

    @discardableResult
    private func syncPlaybackActiveSubtitleIfNeeded(currentFrame: Int) -> Bool {
        let nextID = PlaybackSubtitleSync.activeSubtitleID(
            in: displayedSubtitles,
            currentFrame: currentFrame,
            fps: videoState.fps
        )
        guard nextID != lastPlaybackActiveSubtitleID else {
            return false
        }
        lastPlaybackActiveSubtitleID = nextID
        var fields: [String: AutomationLogValue] = [
            "current_frame": .int(currentFrame),
            "status": .string(nextID == nil ? "none" : "ok")
        ]
        if let nextID,
           let segment = displayedSubtitles.first(where: { $0.id == nextID }) {
            fields["segment_id"] = .string(nextID.uuidString)
            fields["index"] = .int(segment.index)
            fields["start_frame"] = .int(FrameClockSync.frame(for: segment.start, fps: videoState.fps, mode: .floor))
            fields["end_frame"] = .int(FrameClockSync.frame(for: segment.end, fps: videoState.fps, mode: .ceil))
        }
        logAutomation("playback_active_subtitle_synced", fields: fields)
        return true
    }

    private func seek(to time: TimeInterval, exact: Bool = false) {
        let targetFrame = FrameClockSync.frame(for: time, fps: videoState.fps)
        seek(toFrame: targetFrame, exact: exact)
    }

    private func seek(toFrame frame: Int, exact: Bool = false, clearsSelection: Bool = true) {
        if clearsSelection {
            selectedSubtitleID = nil
        }
        let targetState = TimelinePlayerSync.synchronizedTimelineState(
            from: videoState,
            targetFrame: frame
        )
        let cmTime = FrameClockSync.cmTime(for: targetState.currentFrame, fps: targetState.fps)
        let tolerance = PlaybackSeekPolicy.tolerance(exact: exact, fps: videoState.fps)
        playbackController.seek(to: cmTime, tolerance: tolerance, cancelsPendingSeeks: true)
        setPlaybackActive(playbackController.isPlaying)
        _ = syncPlaybackActiveSubtitleIfNeeded(currentFrame: targetState.currentFrame)
        videoState = targetState
    }

    private func syncTimelineNavigationSelection(targetFrame: Int, allowEdgeFallback: Bool = true) {
        selectedSubtitleID = SubtitleTimelineNavigationFocus.focusedSubtitleID(
            in: subtitles,
            frame: targetFrame,
            fps: videoState.normalizedFPS,
            allowEdgeFallback: allowEdgeFallback
        )
    }

    private func previewTimelinePosition(toFrame frame: Int) {
        let targetState = TimelinePlayerSync.synchronizedTimelineState(
            from: videoState,
            targetFrame: frame
        )
        _ = syncPlaybackActiveSubtitleIfNeeded(currentFrame: targetState.currentFrame)
        guard targetState != videoState else { return }
        videoState = targetState
    }

    private func setPlaybackActive(_ playing: Bool) {
        playbackController.syncPlaybackActive(playing)
        guard isPlaying != playing else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let context = playbackPerformanceContext(for: videoState)
        let resource = playbackResourceSampler()
        let event = playing
            ? playbackPerformanceMonitor.start(now: now, context: context, resource: resource)
            : playbackPerformanceMonitor.stop(now: now, context: context, resource: resource)
        isPlaying = playing
        logPlaybackPerformanceEvent(event)
    }

    private var selectedSubtitleLoopTargetSegment: SubtitleSegment? {
        guard let segmentID = selectedSubtitleID ?? voiceScriptState.selectedSegmentID else {
            return nil
        }
        return displayedSubtitles.first(where: { $0.id == segmentID && !$0.isGap })
    }

    @discardableResult
    private func applySelectedSubtitleLoopIfNeeded(currentTime: TimeInterval) -> TimeInterval? {
        guard isSelectedSubtitleLoopPlaybackActive else { return nil }

        guard let segmentID = selectedSubtitleLoopSegmentID,
              let loopRange = selectedSubtitleLoopTimeRange,
              displayedSubtitles.contains(where: { $0.id == segmentID && !$0.isGap }) else {
            clearSelectedSubtitleLoopPlayback(pausePlayback: false, logReason: "segment_missing")
            return nil
        }

        guard isPlaying else { return nil }
        guard currentTime >= loopRange.upperBound - Self.selectedSubtitleLoopRestartEpsilon else {
            return nil
        }

        let loopStart = loopRange.lowerBound
        let cmTime = CMTime(seconds: loopStart, preferredTimescale: 600)
        let tolerance = PlaybackSeekPolicy.tolerance(exact: true, fps: videoState.fps)
        playbackController.seekForLoop(to: cmTime, tolerance: tolerance, cancelsPendingSeeks: true)
        logAutomation(
            "selected_subtitle_loop_restarted",
            fields: [
                "status": .string("ok"),
                "segment_id": .string(segmentID.uuidString),
                "loop_start_sec": .double(loopStart),
                "loop_end_sec": .double(loopRange.upperBound)
            ]
        )
        return loopStart
    }

    private func clearSelectedSubtitleLoopPlayback(
        pausePlayback: Bool,
        logReason: String?
    ) {
        guard isSelectedSubtitleLoopPlaybackActive else { return }
        selectedSubtitleLoopSegmentID = nil
        selectedSubtitleLoopTimeRange = nil
        isSelectedSubtitleLoopPlaybackActive = false

        if pausePlayback {
            playbackController.pause()
            setPlaybackActive(playbackController.isPlaying)
        }

        statusMessage = AppUIStrings.timelineTrackpadSegmentLoopStoppedMessage
        var fields: [String: AutomationLogValue] = [
            "status": .string("stopped")
        ]
        if let logReason {
            fields["reason"] = .string(logReason)
        }
        logAutomation("selected_subtitle_loop_toggled", fields: fields)
    }

    private func samplePlaybackPerformanceIfNeeded(for state: VideoPresentationState) {
        guard isPlaying else { return }
        let event = playbackPerformanceMonitor.sampleIfNeeded(
            now: ProcessInfo.processInfo.systemUptime,
            context: playbackPerformanceContext(for: state),
            resource: playbackResourceSampler()
        )
        logPlaybackPerformanceEvent(event)
    }

    private func logPlaybackPerformanceEvent(_ event: PlaybackPerformanceEvent?) {
        guard let event else { return }
        logAutomation("playback_performance_sample", fields: event.fields)
    }

    private func playbackPerformanceContext(for state: VideoPresentationState) -> PlaybackPerformanceContext {
        PlaybackPerformanceContext(
            currentFrame: state.currentFrame,
            totalFrames: state.totalFrames,
            fps: state.normalizedFPS,
            displayFPS: PlaybackRefreshClock.supportedDisplayFPS()
        )
    }

    private func trimmedSegmentsForAutomationIfNeeded(_ segments: [SubtitleSegment]) -> [SubtitleSegment] {
        guard let rawLimit = ProcessInfo.processInfo.environment["AISS_MAX_PRELOAD_SEGMENTS"],
              let limit = Int(rawLimit),
              limit > 0 else {
            return segments
        }
        return Array(segments.prefix(limit))
    }

    private func speakerPreviewSegmentsIfNeeded(_ segments: [SubtitleSegment]) -> [SubtitleSegment] {
        guard ProcessInfo.processInfo.environment["AISS_FORCE_SPEAKER_PREVIEW"] == "1",
              !segments.isEmpty else {
            return segments
        }
        let slots = SpeakerPresentation.slots
        return segments.enumerated().map { offset, segment in
            guard !segment.isGap else { return segment }
            return segment.updatingSpeaker(slots[offset % slots.count].id)
        }
    }

    private func handleVoiceInputLiveVADEvent(_ event: VoiceInputLiveVADEvent) {
        guard var session = voiceInputLiveVADSessionState else { return }

        switch event {
        case let .listening(detectorLabel, sourceLabel):
            session.phase = .listening
            session.detectorLabel = detectorLabel
            session.sourceLabel = sourceLabel
            session.failure = nil
            voiceInputLiveVADSessionState = session
        case let .progress(detectedSegmentCount, elapsedTime):
            session.detectedSegmentCount = detectedSegmentCount
            session.durationText = Self.voiceInputLiveVADDurationText(for: elapsedTime)
            voiceInputLiveVADSessionState = session
        case let .completed(transcriptions, detectorLabel, sourceLabel):
            let insertedCount = applyVoiceInputVADTranscriptions(
                transcriptions,
                fallbackSourceLabel: sourceLabel
            )
            voiceInputLiveVADSessionState = nil
            logAutomation(
                "voice_input_live_vad_applied",
                fields: [
                    "detector": .string(detectorLabel),
                    "source": .string(sourceLabel),
                    "detected_segment_count": .int(transcriptions.count),
                    "inserted_segment_count": .int(insertedCount),
                    "status": .string(insertedCount > 0 ? "ok" : "empty")
                ]
            )
        case let .failed(failure):
            session.phase = .failed
            session.failure = failure
            voiceInputLiveVADSessionState = session
            statusMessage = AppUIStrings.voiceInputLiveVADFailureMessage(failure)
            logAutomation(
                "voice_input_live_vad_failed",
                fields: [
                    "detector": .string(session.detectorLabel),
                    "detected_segment_count": .int(session.detectedSegmentCount),
                    "reason": .string(failure.automationReason),
                    "status": .string("error")
                ]
            )
        case .cancelled:
            voiceInputLiveVADSessionState = nil
            statusMessage = AppUIStrings.voiceInputLiveVADCancelledMessage
            logAutomation(
                "voice_input_live_vad_cancelled",
                fields: [
                    "detector": .string(session.detectorLabel),
                    "detected_segment_count": .int(session.detectedSegmentCount),
                    "status": .string("cancelled")
                ]
            )
        }
    }

    private func handleVoiceInputSpeechEvent(_ event: VoiceSegmentSpeechInputEvent) {
        guard var session = voiceInputSpeechSessionState else { return }

        switch event {
        case let .listening(sourceLabel):
            session.phase = .listening
            session.sourceLabel = sourceLabel
            session.failure = nil
            voiceInputSpeechSessionState = session
        case let .transcript(transcript):
            session.transcript = transcript
            session.sourceLabel = session.sourceLabel ?? SpeechAutoCaptionSegmentMapper.sourceLabel(
                for: .sfSpeechRecognizerOnDevice,
                localeIdentifier: effectiveVoiceInputLocaleIdentifier
            )
            if session.phase == .finalizing,
               !transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                session.phase = .review
            }
            voiceInputSpeechSessionState = session
        case let .microphoneLevel(level):
            let now = ProcessInfo.processInfo.systemUptime
            if let lastUpdate = voiceInputSpeechLastMeterUpdateUptime,
               now - lastUpdate < VoiceInputMicrophoneWaveformPolicy.minimumUIUpdateInterval {
                return
            }
            voiceInputSpeechLastMeterUpdateUptime = now
            session.microphoneWaveformLevels = VoiceInputMicrophoneWaveformPolicy.appending(
                level: level,
                to: session.microphoneWaveformLevels
            )
            if session.recordingStartedUptime == nil {
                session.recordingStartedUptime = voiceInputSpeechSessionStartUptime ?? now
            }
            voiceInputSpeechSessionState = session
        case let .finalTranscript(transcript, sourceLabel):
            session.phase = .review
            session.transcript = transcript
            session.sourceLabel = sourceLabel
            session.failure = nil
            session.recordingStartedUptime = nil
            voiceInputSpeechSessionState = session
            voiceInputSpeechLastMeterUpdateUptime = nil
            voiceScriptState.endRecording()
        case let .failed(failure):
            let normalizedTranscript = session.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
            if !normalizedTranscript.isEmpty,
               session.phase != .ready,
               session.phase != .requestingPermissions {
                session.phase = .review
                session.failure = nil
                session.recordingStartedUptime = nil
                voiceInputSpeechSessionState = session
                voiceInputSpeechSessionStartUptime = nil
                voiceInputSpeechLastMeterUpdateUptime = nil
                voiceScriptState.endRecording()
                logAutomation(
                    "voice_input_transcription_failure_ignored_after_transcript",
                    fields: [
                        "segment_id": .string(session.segmentID.uuidString),
                        "index": .int(session.segmentIndex),
                        "reason": .string(failure.automationReason),
                        "transcript_length": .int(normalizedTranscript.count),
                        "status": .string("ignored")
                    ]
                )
                return
            }
            session.phase = .failed
            session.failure = failure
            session.recordingStartedUptime = nil
            session.microphoneWaveformLevels = []
            voiceInputSpeechSessionState = session
            voiceInputSpeechSessionStartUptime = nil
            voiceInputSpeechLastMeterUpdateUptime = nil
            voiceScriptState.endRecording()
            statusMessage = AppUIStrings.voiceInputSpeechFailureMessage(failure)
            logAutomation(
                "voice_input_transcription_failed",
                fields: [
                    "segment_id": .string(session.segmentID.uuidString),
                    "index": .int(session.segmentIndex),
                    "reason": .string(failure.automationReason),
                    "status": .string("error")
                ]
            )
        case .cancelled:
            voiceInputSpeechSessionStartUptime = nil
            voiceInputSpeechLastMeterUpdateUptime = nil
            voiceScriptState.endRecording()
            statusMessage = AppUIStrings.voiceInputSpeechCancelledMessage
            logAutomation(
                "voice_input_transcription_cancelled",
                fields: [
                    "segment_id": .string(session.segmentID.uuidString),
                    "index": .int(session.segmentIndex),
                    "status": .string("cancelled")
                ]
            )
        }
    }

    private func applyVoiceInputTranscript(
        _ transcript: String,
        to segmentID: UUID,
        sourceLabel: String,
        segmentIndex: Int
    ) {
        let normalizedTranscript = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedTranscript.isEmpty else {
            handleVoiceInputSpeechEvent(.failed(.noSpeechDetected))
            return
        }
        guard let index = subtitles.firstIndex(where: { $0.id == segmentID }) else {
            voiceInputSpeechSessionState = nil
            voiceInputSpeechSessionStartUptime = nil
            voiceInputSpeechLastMeterUpdateUptime = nil
            voiceScriptState.endRecording()
            statusMessage = AppUIStrings.voiceInputSpeechUnavailableMessage
            logAutomation(
                "voice_input_transcription_failed",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "index": .int(segmentIndex),
                    "reason": .string("segment_missing"),
                    "status": .string("missing")
                ]
            )
            return
        }

        let startedUptime = voiceInputSpeechSessionStartUptime
        voiceInputSpeechSessionStartUptime = nil
        voiceInputSpeechLastMeterUpdateUptime = nil
        let minimumDuration = max(0.1, 1.0 / max(canvasVideoState.normalizedFPS, 1))
        let measuredDuration: TimeInterval? = startedUptime.map { start in
            let elapsed = ProcessInfo.processInfo.systemUptime - start
            guard elapsed.isFinite else { return minimumDuration }
            return max(minimumDuration, elapsed)
        }

        let current = subtitles[index]
        let currentDuration = max(minimumDuration, current.end - current.start)

        let before = subtitles
        /*
         Script-authoring-only timing ripple kept here for later restoration.
         For direct voice input, do not change subtitle segment timing.
        let shouldApplyRippleDuration = measuredDuration.map { $0 > currentDuration + 0.0001 } ?? false
        let updatedTranscriptSegment = SubtitleSegment(
            id: current.id,
            index: current.index,
            start: current.start,
            end: current.start + (measuredDuration ?? currentDuration),
            text: normalizedTranscript,
            speaker: current.speaker,
            isGap: current.isGap,
            source: nil
        )
        if shouldApplyRippleDuration, let measuredDuration {
            let delta = measuredDuration - currentDuration
            var updated = subtitles
            updated[index] = updatedTranscriptSegment
            applyRippleShift(
                toFollowingSegments: &updated,
                startingAfterIndex: index,
                delta: delta
            )
            subtitles = SubtitleTimelineRows.renumber(updated)
        } else {
            subtitles[index] = SubtitleSegment(
                id: current.id,
                index: current.index,
                start: current.start,
                end: current.end,
                text: normalizedTranscript,
                speaker: current.speaker,
                isGap: current.isGap,
                source: nil
            )
        }
        */
        subtitles[index] = SubtitleSegment(
            id: current.id,
            index: current.index,
            start: current.start,
            end: current.end,
            text: normalizedTranscript,
            speaker: current.speaker,
            speakerLineAssignments: current.speakerLineAssignments,
            isGap: current.isGap,
            source: VoiceInputPlaceholderPolicy.recognizedTranscriptSource
        )
        let recordedDuration = measuredDuration ?? currentDuration
        let temporaryRecordingFileURL = voiceSegmentSpeechTranscriber.consumeLatestRecordingFileURL()
        let recordingArtifact = VoiceScriptRecordingArtifact(
            temporaryFileURL: temporaryRecordingFileURL,
            transcript: normalizedTranscript,
            recordedDuration: recordedDuration,
            formatRawValue: editorInterfaceSettings.recordingFormat.rawValue,
            recordedAt: Date()
        )

        selectedSubtitleID = segmentID
        voiceScriptState.markRecordingCompleted(
            segmentID: segmentID,
            artifact: recordingArtifact
        )
        registerSubtitleEdit(before: before)
        voiceInputSpeechSessionState = nil
        statusMessage = AppUIStrings.voiceInputSpeechAppliedMessage
        logAutomation(
            "voice_input_transcription_applied",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "index": .int(segmentIndex),
                "text_length": .int(normalizedTranscript.count),
                "source": .string(sourceLabel),
                "recorded_duration_sec": .double(recordedDuration),
                "recording_format": .string(editorInterfaceSettings.recordingFormat.rawValue),
                "has_temp_recording_file": .bool(temporaryRecordingFileURL != nil),
                "ripple_shift_applied": .bool(false),
                "status": .string("ok")
            ]
        )
    }

    private func applyRippleShift(
        toFollowingSegments segments: inout [SubtitleSegment],
        startingAfterIndex anchorIndex: Int,
        delta: TimeInterval
    ) {
        guard abs(delta) > 0.0001 else { return }
        guard anchorIndex >= 0, anchorIndex < segments.count else { return }
        guard anchorIndex + 1 < segments.count else { return }

        for offset in (anchorIndex + 1)..<segments.count {
            let candidate = segments[offset]
            segments[offset] = candidate.updatingTiming(
                start: candidate.start + delta,
                end: candidate.end + delta
            )
        }
    }

    private func makeVoiceInputSpeechSessionState(for segment: SubtitleSegment) -> VoiceSegmentSpeechInputSessionState {
        let fps = canvasVideoState.normalizedFPS
        let startFrame = FrameClockSync.frame(for: segment.start, fps: fps, mode: .nearest)
        let endFrame = FrameClockSync.frame(for: segment.end, fps: fps, mode: .ceil)
        let startText = VoiceInputBoundaryDraftState.positionText(
            frame: startFrame,
            totalFrames: editableTimelineTotalFrames,
            fps: fps
        )
        let endText = VoiceInputBoundaryDraftState.positionText(
            frame: endFrame,
            totalFrames: editableTimelineTotalFrames,
            fps: fps
        )
        let durationDraft = VoiceInputBoundaryDraftState(
            currentFrame: endFrame,
            totalFrames: editableTimelineTotalFrames,
            fps: fps,
            startFrame: startFrame
        )

        return VoiceSegmentSpeechInputSessionState(
            segmentID: segment.id,
            segmentIndex: segment.index,
            segmentRangeText: "\(startText) -> \(endText)",
            durationText: durationDraft.durationText,
            placeholderText: segment.text,
            currentSubtitleText: segment.text,
            transcript: "",
            phase: .ready,
            sourceLabel: nil,
            failure: nil,
            recordingStartedUptime: nil,
            microphoneWaveformLevels: []
        )
    }

    private var scriptEditableSegments: [SubtitleSegment] {
        let signature = Self.scriptEditableSegmentsSignature(for: subtitles)
        if let cache = scriptEditableSegmentsCache,
           cache.signature == signature {
            return cache.segments
        }

        let segments = subtitles
            .filter { !$0.isGap }
            .sorted { lhs, rhs in
                if lhs.start != rhs.start { return lhs.start < rhs.start }
                if lhs.end != rhs.end { return lhs.end < rhs.end }
                return lhs.index < rhs.index
            }

        var indexByID: [UUID: Int] = [:]
        indexByID.reserveCapacity(segments.count)
        for (index, segment) in segments.enumerated() {
            indexByID[segment.id] = index
        }
        scriptEditableSegmentsCache = ScriptEditableSegmentsCache(
            signature: signature,
            segments: segments,
            indexByID: indexByID
        )
        return segments
    }

    private static func voiceInputLiveVADDurationText(for elapsedTime: TimeInterval) -> String {
        let clamped = max(0, elapsedTime.isFinite ? elapsedTime : 0)
        let roundedSeconds = Int(clamped.rounded(.down))
        let minutes = roundedSeconds / 60
        let seconds = roundedSeconds % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    private func createPreloadedVoiceInputPlaceholderIfNeeded() {
        let env = ProcessInfo.processInfo.environment
        guard env["AISS_PRELOAD_VOICE_INPUT_PLACEHOLDER"] == "1",
              !subtitles.contains(where: { VoiceInputPlaceholderPolicy.isPendingPlaceholder($0) }),
              isVideoLoaded else {
            return
        }
        let fps = canvasVideoState.normalizedFPS
        if let gap = editorSubtitles.first(where: { $0.isGap && ($0.end - $0.start) >= 0.1 }) {
            let startFrame = FrameClockSync.frame(for: gap.start, fps: fps, mode: .nearest)
            let endFrame = FrameClockSync.frame(for: gap.end, fps: fps, mode: .nearest)
            _ = createTemporaryVoiceInputSegment(startFrame: startFrame, endFrame: endFrame)
            return
        }

        guard let lastSubtitle = subtitles.last(where: { !$0.isGap }),
              videoState.totalFrames > 0 else {
            return
        }
        let minimumFrameSpan = max(1, FrameClockSync.frame(for: 0.6, fps: fps, mode: .nearest))
        let startFrame = min(
            videoState.totalFrames,
            FrameClockSync.frame(for: lastSubtitle.end, fps: fps, mode: .nearest) + 1
        )
        let endFrame = min(videoState.totalFrames, startFrame + minimumFrameSpan)
        guard endFrame - startFrame >= max(1, FrameClockSync.frame(for: 0.1, fps: fps, mode: .nearest)) else {
            return
        }
        _ = createTemporaryVoiceInputSegment(startFrame: startFrame, endFrame: endFrame)
    }

    private func registerSubtitleEdit(before: [SubtitleSegment]) {
        subtitleEditHistory.registerChange(before: before, after: subtitles)
        canUndoSubtitleEdit = subtitleEditHistory.canUndo
        canRedoSubtitleEdit = subtitleEditHistory.canRedo
        subtitleEditHistoryFocusTarget = nil
        refreshSubtitleUnsavedChanges()
    }

    private func resetSubtitleSaveBaseline() {
        savedSubtitleBaseline = SubtitleSavedChangeBaseline(subtitles)
        savedSubtitleStyleBaseline = subtitleStyleSettings.normalized
        refreshSubtitleUnsavedChanges()
    }

    private func refreshSubtitleUnsavedChanges() {
        unsavedSubtitleChanges = savedSubtitleBaseline.changes(in: subtitles)
        hasUnsavedSubtitleStyleChanges = subtitleStyleSettings.normalized != savedSubtitleStyleBaseline
        scheduleAutosaveBackupIfNeeded()
    }

    private func scheduleAutosaveBackupIfNeeded() {
        subtitleAutosaveTask?.cancel()
        subtitleAutosaveTask = nil

        guard !previewMode,
              hasUnsavedPersistenceMetadataChanges else {
            return
        }

        let debounceInterval = subtitleAutosaveDebounceInterval
        subtitleAutosaveTask = Task { [weak self] in
            guard let self else { return }
            if debounceInterval > 0 {
                let nanoseconds = UInt64((debounceInterval * 1_000_000_000).rounded())
                do {
                    try await Task.sleep(nanoseconds: nanoseconds)
                } catch {
                    return
                }
            }
            guard !Task.isCancelled else { return }
            self.performAutosaveBackup(trigger: .debounce)
        }
    }

    private func performAutosaveBackup(trigger: SubtitleAutosaveTrigger) {
        performAutosaveBackup(reason: trigger.rawValue)
    }

    private func performAutosaveBackup(reason: String) {
        guard !previewMode,
              hasUnsavedPersistenceMetadataChanges else {
            return
        }

        let context = subtitleAutosaveContext
        let metadata = SubtitleAutosaveBackupMetadata(
            savedAt: Date(),
            trigger: reason,
            sourceDisplayName: subtitleAutosaveSourceDisplayName,
            subtitleCount: subtitles.filter { !$0.isGap }.count,
            changedSegmentCount: unsavedSubtitleChanges.changedSegmentCount,
            projectPath: loadedAISSProjectURL?.standardizedFileURL.path,
            subtitlePath: activeSRTSaveURL?.standardizedFileURL.path,
            videoPath: selectedVideoURL?.standardizedFileURL.path,
            photoLibraryVideoIdentifier: selectedPhotoLibraryVideoIdentifier,
            subtitleMetadata: subtitleMetadataSidecarSnapshot
        )

        do {
            let fileSet = try subtitleAutosaveBackupStore.writeBackup(
                for: context,
                metadata: metadata,
                srtContent: srtExportDocument.content
            )
            logAutomation(
                "subtitle_autosave_backup_saved",
                fields: [
                    "reason": .string(reason),
                    "source_display_name": .string(metadata.sourceDisplayName),
                    "subtitle_count": .int(metadata.subtitleCount),
                    "changed_segment_count": .int(metadata.changedSegmentCount),
                    "backup_filename": .string(fileSet.srtURL.lastPathComponent),
                    "metadata_filename": .string(fileSet.metadataURL.lastPathComponent),
                    "status": .string("ok")
                ]
            )
        } catch {
            logAutomation(
                "subtitle_autosave_backup_failed",
                fields: [
                    "reason": .string(reason),
                    "source_display_name": .string(metadata.sourceDisplayName),
                    "subtitle_count": .int(metadata.subtitleCount),
                    "changed_segment_count": .int(metadata.changedSegmentCount),
                    "status": .string("error"),
                    "failure": .string(error.localizedDescription)
                ]
            )
        }
    }

    private func removeAutosaveBackupIfPossible(reason: SubtitleAutosaveTrigger) {
        subtitleAutosaveTask?.cancel()
        subtitleAutosaveTask = nil

        do {
            let removed = try subtitleAutosaveBackupStore.removeBackup(for: subtitleAutosaveContext)
            guard removed else { return }
            logAutomation(
                "subtitle_autosave_backup_removed",
                fields: [
                    "reason": .string(reason.rawValue),
                    "source_display_name": .string(subtitleAutosaveSourceDisplayName),
                    "status": .string("ok")
                ]
            )
        } catch {
            logAutomation(
                "subtitle_autosave_backup_remove_failed",
                fields: [
                    "reason": .string(reason.rawValue),
                    "source_display_name": .string(subtitleAutosaveSourceDisplayName),
                    "status": .string("error"),
                    "failure": .string(error.localizedDescription)
                ]
            )
        }
    }

    private func applyForcedUnsavedChangeMarkersForSnapshotIfNeeded() {
        guard ProcessInfo.processInfo.environment["AISS_FORCE_UNSAVED_CHANGE_MARKERS"] == "1",
              let firstIndex = subtitles.firstIndex(where: { !$0.isGap }) else {
            return
        }

        let before = subtitles
        let first = subtitles[firstIndex]
        subtitles[firstIndex] = first.updatingTiming(
            start: first.start + 0.08,
            end: first.end + 0.08
        )

        if let durationIndex = subtitles.indices.first(where: { $0 != firstIndex && !subtitles[$0].isGap }) {
            let second = subtitles[durationIndex]
            subtitles[durationIndex] = second.updatingTiming(
                start: second.start,
                end: second.end + 0.18
            )

            if let textIndex = subtitles.indices.first(where: { $0 != firstIndex && $0 != durationIndex && !subtitles[$0].isGap }) {
                let third = subtitles[textIndex]
                subtitles[textIndex] = third.updatingText(third.text + " edited")
            } else {
                subtitles[durationIndex] = subtitles[durationIndex].updatingText(subtitles[durationIndex].text + " edited")
            }
        } else {
            subtitles[firstIndex] = subtitles[firstIndex].updatingText(subtitles[firstIndex].text + " edited")
        }

        selectedSubtitleID = subtitles[firstIndex].id
        registerSubtitleEdit(before: before)
    }

    private func applyForcedGlobalCanvasOverlapIfNeeded() {
        guard ProcessInfo.processInfo.environment["AISS_FORCE_GLOBAL_CANVAS_OVERLAP"] == "1" else {
            return
        }

        let realIndices = subtitles.indices.filter { !subtitles[$0].isGap }
        guard realIndices.count >= 2 else { return }

        subtitles[realIndices[0]] = subtitles[realIndices[0]].updatingTiming(start: 23.0, end: 25.0)
        subtitles[realIndices[1]] = subtitles[realIndices[1]].updatingTiming(start: 23.0, end: 34.0)
        if realIndices.count >= 3 {
            subtitles[realIndices[2]] = subtitles[realIndices[2]].updatingTiming(start: 25.0, end: 27.0)
        }
        if realIndices.count >= 4 {
            subtitles[realIndices[3]] = subtitles[realIndices[3]].updatingTiming(start: 27.0, end: 29.0)
        }
    }

    private func splitTextWithoutLeadingDash(_ text: String) -> String {
        let lines = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { line -> String in
                var value = String(line).trimmingCharacters(in: .whitespacesAndNewlines)
                if value.hasPrefix("-") {
                    value = String(value.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
                }
                return value
            }
            .filter { !$0.isEmpty }
        return lines.joined(separator: "\n")
    }

    private func orderedRealSubtitleSegments(withIDs segmentIDs: [UUID]) -> [SubtitleSegment] {
        let selectedIDs = Set(segmentIDs)
        return subtitles
            .filter { selectedIDs.contains($0.id) && !$0.isGap }
            .sorted { lhs, rhs in
                if lhs.start == rhs.start { return lhs.index < rhs.index }
                return lhs.start < rhs.start
            }
    }

    private func orderedRealSubtitleSelection(for selection: SubtitleSegmentSelectionActionState) -> [SubtitleSegment] {
        orderedRealSubtitleSegments(withIDs: selection.selectedSegmentIDs)
    }

    private func syncVoiceScriptRecordingState(
        replacing replacementSegmentID: UUID?,
        removing removedSegmentIDs: [UUID]
    ) {
        let uniqueRemovedSegmentIDs = Array(Set(removedSegmentIDs))
        if let replacementSegmentID {
            let sourceIDs = uniqueRemovedSegmentIDs.filter { $0 != replacementSegmentID }
            voiceScriptState.moveAnyRecording(
                from: sourceIDs,
                to: replacementSegmentID
            )
        }

        voiceScriptState.removeRecordings(for: uniqueRemovedSegmentIDs)

        if let selectedSegmentID = voiceScriptState.selectedSegmentID,
           uniqueRemovedSegmentIDs.contains(selectedSegmentID) {
            voiceScriptState.selectedSegmentID = replacementSegmentID
        }
    }

    private func normalizedMergeText(_ texts: [String]) -> String {
        texts
            .map { $0.replacingOccurrences(of: "\u{2028}", with: "\n") }
            .flatMap { $0.split(whereSeparator: { $0.isWhitespace }) }
            .map(String.init)
            .joined(separator: " ")
    }

    private func replaceImportedSubtitles(
        _ importedSegments: [SubtitleSegment],
        quantizationContext: String
    ) {
        clearSubtitleAutosaveRecoveryOverride()
        let prepared = speakerPreviewSegmentsIfNeeded(
            trimmedSegmentsForAutomationIfNeeded(importedSegments)
        )
        let normalizationFPS = currentImportedSubtitleNormalizationFPS
        let correctedRaw = videoState.totalFrames > 0
            ? SubtitleTimelineRows.correctingQuantizationOverlaps(
                for: prepared,
                fps: normalizationFPS
            )
            : prepared
        let rawCorrectedCount = zip(prepared, correctedRaw).filter { $0 != $1 }.count
        let quantizedCorrectedCount: Int
        if videoState.totalFrames > 0 {
            let uncorrectedQuantized = quantizeSubtitleSegments(prepared, fps: normalizationFPS)
            let correctedQuantized = quantizeSubtitleSegments(correctedRaw, fps: normalizationFPS)
            quantizedCorrectedCount = zip(uncorrectedQuantized, correctedQuantized).filter { $0 != $1 }.count
        } else {
            quantizedCorrectedCount = 0
        }
        let overlapCorrectedCount = max(rawCorrectedCount, quantizedCorrectedCount)

        subtitles = normalizedImportedSubtitles(
            importedSegments,
            fps: normalizationFPS
        )
        dismissedSubtitleImportRepairFingerprint = nil
        subtitleImportRepairPrompt = nil
        needsPostMetadataImportedSubtitleNormalization = videoState.totalFrames == 0

        if overlapCorrectedCount > 0 {
            logAutomation(
                "subtitle_quantization_overlap_corrected",
                fields: [
                    "context": .string(quantizationContext),
                    "corrected_count": .int(overlapCorrectedCount),
                    "fps": .double(canvasVideoState.normalizedFPS),
                    "status": .string("ok")
                ]
            )
        } else {
            applyFrameQuantizationOverlapCorrectionIfNeeded(context: quantizationContext)
        }
        autoRepairImportedSubtitleErrorsIfNeeded(context: quantizationContext)
        projectReferenceTracks = []
        loadedAISSProjectURL = nil
        projectEditableFinalTrackURL = nil
        selectedSubtitleID = nil
        lastPlaybackActiveSubtitleID = nil
        selectedSubtitleLoopSegmentID = nil
        selectedSubtitleLoopTimeRange = nil
        isSelectedSubtitleLoopPlaybackActive = false
        voiceScriptState = VoiceScriptAuthoringState()
        voiceInputSpeechSessionStartUptime = nil
        voiceInputSpeechLastMeterUpdateUptime = nil
        resetSubtitleEditHistory()
        resetSubtitleSaveBaseline()
    }

    private func textFileContent(from url: URL) throws -> String {
        var usedEncoding = String.Encoding.utf8
        if let resolved = try? String(contentsOf: url, usedEncoding: &usedEncoding) {
            return resolved
        }

        let rawData = try textFileData(from: url)

        let utf16Encodings: [String.Encoding] = [
            .utf16,
            .utf16LittleEndian,
            .utf16BigEndian,
            .unicode
        ]
        if isLikelyUTF16TextData(rawData) {
            for encoding in utf16Encodings {
                if let resolved = String(data: rawData, encoding: encoding) {
                    return resolved
                }
            }
        }

        let fallbacks: [String.Encoding] = [
            .utf8,
            .ascii,
            .isoLatin1,
            .windowsCP1252
        ]
        for encoding in fallbacks {
            if let resolved = String(data: rawData, encoding: encoding) {
                return resolved
            }
        }

        if !isLikelyUTF16TextData(rawData) {
            for encoding in utf16Encodings {
                if let resolved = String(data: rawData, encoding: encoding) {
                    return resolved
                }
            }
        }

        throw CocoaError(.fileReadUnknownStringEncoding)
    }

    private func textFileData(from url: URL) throws -> Data {
        do {
            return try Data(contentsOf: url)
        } catch let directReadError {
            var coordinatedData: Data?
            var coordinatedReadError: Error?
            var coordinationError: NSError?
            NSFileCoordinator(filePresenter: nil).coordinate(
                readingItemAt: url,
                options: [],
                error: &coordinationError
            ) { coordinatedURL in
                do {
                    coordinatedData = try Data(contentsOf: coordinatedURL)
                } catch {
                    coordinatedReadError = error
                }
            }

            if let coordinatedData {
                return coordinatedData
            }
            var bridgedReadError: Error?
            do {
                if let bridgeData = try bridgedTextFileData(from: url) {
                    logAutomation(
                        "text_file_read_bridged",
                        fields: [
                            "filename": .string(AutomationLogger.pathTail(url)),
                            "bridge_filename": .string(AutomationLogger.pathTail(accessBridgeURL(for: url) ?? url)),
                            "status": .string("ok")
                        ]
                    )
                    return bridgeData
                }
            } catch {
                bridgedReadError = error
            }
            var companionFolderReadError: Error?
            do {
                if let companionFolderData = try companionFolderTextFileData(from: url) {
                    logAutomation(
                        "text_file_read_companion_folder",
                        fields: [
                            "filename": .string(AutomationLogger.pathTail(url)),
                            "bridge_filename": .string(AutomationLogger.pathTail(accessBridgeURL(for: url) ?? url)),
                            "status": .string("ok")
                        ]
                    )
                    return companionFolderData
                }
            } catch {
                companionFolderReadError = error
            }
            if accessBridgeURL(for: url) == nil {
                logAutomation(
                    "text_file_read_bridge_unavailable",
                    fields: [
                        "filename": .string(AutomationLogger.pathTail(url)),
                        "status": .string("missing")
                    ]
                )
            }
            if let bridgedReadError {
                logAutomation(
                    "text_file_read_bridge_failed",
                    fields: [
                        "filename": .string(AutomationLogger.pathTail(url)),
                        "bridge_filename": .string(AutomationLogger.pathTail(accessBridgeURL(for: url) ?? url)),
                        "status": .string("error"),
                        "reason": .string(bridgedReadError.localizedDescription)
                    ]
                )
                throw bridgedReadError
            }
            if let companionFolderReadError {
                logAutomation(
                    "text_file_read_companion_folder_failed",
                    fields: [
                        "filename": .string(AutomationLogger.pathTail(url)),
                        "status": .string("error"),
                        "reason": .string(companionFolderReadError.localizedDescription)
                    ]
                )
                throw companionFolderReadError
            }

            if let coordinatedReadError {
                throw coordinatedReadError
            }
            if let coordinationError {
                throw coordinationError
            }
            throw directReadError
        }
    }

    private func bridgedTextFileData(from url: URL) throws -> Data? {
        guard let bridgeURL = accessBridgeURL(for: url) else {
            return nil
        }
        guard PairedFileResolver.normalizedFileKey(for: bridgeURL) != PairedFileResolver.normalizedFileKey(for: url) else {
            return nil
        }

        var bridgedData: Data?
        var bridgedReadError: Error?
        var coordinationError: NSError?
        var resolvedCandidateURL: URL?
        var resolvedCandidateSource = "fallback_path"
        var resolvedDirectoryCandidateCount = 0
        NSFileCoordinator(filePresenter: nil).coordinate(
            readingItemAt: bridgeURL,
            options: [],
            error: &coordinationError
        ) { coordinatedBridgeURL in
            let coordinatedParentURL = coordinatedBridgeURL.deletingLastPathComponent()
            let directoryCandidates = (try? FileManager.default.contentsOfDirectory(
                at: coordinatedParentURL,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )) ?? []
            resolvedDirectoryCandidateCount = directoryCandidates.count
            let matchedCandidateURL = directoryCandidates.first(where: {
                Self.bridgedFilenameKey(for: $0) == Self.bridgedFilenameKey(for: url)
            })
            let candidateURL = matchedCandidateURL
                ?? coordinatedParentURL.appendingPathComponent(url.lastPathComponent, isDirectory: false)
            resolvedCandidateURL = candidateURL
            resolvedCandidateSource = matchedCandidateURL == nil ? "fallback_path" : "directory_listing"
            do {
                if let coordinatedCandidateData = try coordinatedData(at: candidateURL) {
                    bridgedData = coordinatedCandidateData
                } else {
                    bridgedData = try Data(contentsOf: candidateURL)
                }
            } catch {
                bridgedReadError = error
            }
        }

        if let resolvedCandidateURL {
            logAutomation(
                "text_file_bridge_candidate_resolved",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "bridge_filename": .string(AutomationLogger.pathTail(bridgeURL)),
                    "candidate_filename": .string(AutomationLogger.pathTail(resolvedCandidateURL)),
                    "candidate_source": .string(resolvedCandidateSource),
                    "directory_candidate_count": .int(resolvedDirectoryCandidateCount)
                ]
            )
        }
        if let bridgedData {
            return bridgedData
        }
        if let bridgedReadError {
            throw bridgedReadError
        }
        if let coordinationError {
            throw coordinationError
        }
        return nil
    }

    private func companionFolderTextFileData(from url: URL) throws -> Data? {
        let preferredFolderPath = accessBridgeURL(for: url)?
            .deletingLastPathComponent()
            .standardizedFileURL
            .path
        guard let candidateURL = companionFolderCandidateURL(
            for: url,
            preferredFolderPath: preferredFolderPath
        ) else {
            return nil
        }

        if let coordinatedCandidateData = try coordinatedData(at: candidateURL) {
            return coordinatedCandidateData
        }
        return try Data(contentsOf: candidateURL)
    }

    private func coordinatedData(at url: URL) throws -> Data? {
        var coordinatedData: Data?
        var coordinatedReadError: Error?
        var coordinationError: NSError?
        NSFileCoordinator(filePresenter: nil).coordinate(
            readingItemAt: url,
            options: [],
            error: &coordinationError
        ) { coordinatedURL in
            do {
                coordinatedData = try Data(contentsOf: coordinatedURL)
            } catch {
                coordinatedReadError = error
            }
        }

        if let coordinatedData {
            return coordinatedData
        }
        if let coordinatedReadError {
            throw coordinatedReadError
        }
        if let coordinationError {
            throw coordinationError
        }
        return nil
    }

    private static func bridgedFilenameKey(for url: URL) -> String {
        (url.lastPathComponent.removingPercentEncoding ?? url.lastPathComponent)
            .precomposedStringWithCanonicalMapping
            .lowercased()
    }

    private func isLikelyUTF16TextData(_ data: Data) -> Bool {
        if data.count < 4 {
            return false
        }

        let bytes = Array(data)
        if bytes[0] == 0xFF && bytes[1] == 0xFE {
            return true
        }
        if bytes[0] == 0xFE && bytes[1] == 0xFF {
            return true
        }

        let zeroByteCount = bytes.filter { $0 == 0 }.count
        guard zeroByteCount > bytes.count / 3 else {
            return false
        }

        let halfLength = bytes.count / 2
        let evenZeroCount = stride(from: 0, to: bytes.count, by: 2).filter { bytes[$0] == 0 }.count
        let oddZeroCount = stride(from: 1, to: bytes.count, by: 2).filter { bytes[$0] == 0 }.count
        let zeroDominance = max(evenZeroCount, oddZeroCount)
        if zeroDominance < halfLength / 2 {
            return false
        }

        return true
    }

    private func resetSubtitleEditHistory() {
        subtitleEditHistory.reset()
        canUndoSubtitleEdit = false
        canRedoSubtitleEdit = false
        subtitleEditHistoryFocusTarget = nil
    }

    private func baseName(for url: URL) -> String {
        PairedFileResolver.companionGroupKey(for: url)
    }

    private func logAutomation(_ event: String, fields: [String: AutomationLogValue] = [:]) {
        guard !previewMode else { return }
        automationLogger(event, fields)
    }

    private static var previewWaveformPeaks: [Float] {
        WaveformPeaks.normalize([0.18, 0.72, 0.28, 0.58, 0.34, 0.82, 0.25, 0.66, 0.31, 0.92, 0.42])
    }

    private static func forcedRecentProjectsFromEnvironment() -> [RecentProjectEntry] {
        let env = ProcessInfo.processInfo.environment
        guard env["AISS_FORCE_RECENT_PROJECTS"] == "1" else { return [] }
        let primaryPath = env["AISS_FORCE_RECENT_PROJECT_PATH"] ?? "/Documents/Desktop Sample.aissproj"
        let secondaryPath = "/Documents/Tutorial Edit.aissproj"
        return [
            RecentProjectEntry(
                id: primaryPath,
                displayName: URL(fileURLWithPath: primaryPath).deletingPathExtension().lastPathComponent,
                path: primaryPath,
                bookmarkData: nil,
                lastOpenedAt: Date(timeIntervalSince1970: 2)
            ),
            RecentProjectEntry(
                id: secondaryPath,
                displayName: "Tutorial Edit",
                path: secondaryPath,
                bookmarkData: nil,
                lastOpenedAt: Date(timeIntervalSince1970: 1)
            )
        ]
    }

    private static let previewWaveformRequestID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
}
