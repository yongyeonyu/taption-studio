import AVFoundation
import AVKit
import Combine
import Foundation
import SwiftUI
import TaptionCoreEngine
import TaptionCutAnalysisKit
import FinalierProjectFormatKit
import UniformTypeIdentifiers

/// One memoized answer to both "how long is the drawn timeline" and "which
/// clips are drawn on it" (FEAT-027).
///
/// They are cached as a pair because they come from one `NLETimelineDisplay`:
/// asking for the length would otherwise rebuild the mapping and asking for the
/// clips would sort them again, and a view body asks for both on every pass.
private struct NLETimelineWorkingSetCache {
    let clipsRevision: Int
    let fps: Double
    let display: NLETimelineDisplay
    let trimClock: NLETrimClock
    let drawnClips: [AISSProjectMappedClip]
}

/// The strip's rows and hit-test index on the drawn timeline (FEAT-027). A body
/// pass reads them many times and each read would otherwise re-project and sort
/// every subtitle. The rows belong to one `timelineCache` value, whose `didSet`
/// drops this; the clips revision and the two frame rates are the rest of the key.
struct DrawnTimelineRowsCache {
    let clipsRevision: Int
    let displayFPS: Double
    let canvasFPS: Double
    let rows: [SubtitleSegment]
    var frameIndex: FrameClockSegmentIndex?
    var displayedFrameIndex: FrameClockSegmentIndex?
    var playbackBoundarySnapshot: PlaybackSubtitleSync.PlaybackBoundarySnapshot?
    var presentationSegments: [TimelineSnapshot.Segment]?
    var editorPanelSubtitles: [SubtitleSegment]?
}

/// The drawn subtitle extent is part of the timeline cache's own key, so it is
/// read on every `timelineDerivedState()` call and has its own memo.
private struct DrawnSubtitleExtentCache {
    let sourceFingerprint: Int
    let clipsRevision: Int
    let displayFPS: Double
    let canvasFPS: Double
    let extentFrames: Int
}

@MainActor
final class ContentViewModel: ObservableObject {

    static let selectedSubtitleLoopRestartEpsilon: TimeInterval = 0.02
    static let voiceInputSpeechInactivityInterval: TimeInterval = 1.0
    static let isRunningUnderXCTest = (
        NSClassFromString("XCTestCase") != nil ||
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    )

    let previewMode: Bool
    let subtitleEditHapticProvider: HapticFeedbackProviding
    let playTimePublisher = PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>()
    let committedSubtitlePresentationCoordinator =
        SubtitleTimelineCommittedPresentationCoordinator()

    @Published var player: AVPlayer?
    @Published var selectedVideoURL: URL?
    @Published var selectedPhotoLibraryVideoIdentifier: String?
    let audioEnhancementSessionOwner = AudioEnhancementSessionOwner()
    @Published var audioEnhancementProgress: Double?
    @Published var audioEnhancementComparison: AudioEnhancementComparison = .original
    @Published var selectedSrtURL: URL?
    @Published var timelineFillerState: TaptionTimelineFillerState {
        didSet {
            guard timelineFillerState != oldValue else { return }
            timelineFillerRevision = timelineFillerRevision == Int.max
                ? 1
                : timelineFillerRevision + 1
            let mediaTotalFrames = nleClipTransitions.isEmpty
                ? nleTimelineClips.map(\.timelineEndFrame).max() ?? 0
                : NLEClipTransitionEngineAdapter.projection(
                    clips: nleTimelineClips,
                    transitions: nleClipTransitions,
                    detailsByPair: nleClipTransitionDetailsByPair
                ).totalFrames
            nleTimelineTotalFramesCache = max(
                mediaTotalFrames,
                timelineFillerState.totalFrames
            )
            invalidateTimelineCache(
                defersPlaybackSnapshotDuringActivePlayback: true,
                reason: .clipTimelineChanged
            )
            invalidatePlayheadSnapCandidateCache(defersDuringActivePlayback: true)
        }
    }
    @Published var nleTimelineClips: [AISSProjectMappedClip] {
        didSet {
            guard nleTimelineClips != oldValue else { return }
            nleTimelineClipsRevision = nleTimelineClipsRevision == Int.max
                ? 1
                : nleTimelineClipsRevision + 1
            if isApplyingNLEClipReorderTransientPreview {
                nleSyncedClipIndex = nil
                nleLastPlaybackClipDiagnosticID = nil
                playbackBoundaryNavigationCache = nil
                invalidatePlayheadSnapCandidateCache(
                    defersDuringActivePlayback: true
                )
                return
            }
            var coordinator = nleClipTransitionFeatureOwner.coordinator
            if nleClipTransitions.isEmpty {
                // A hard-cut timeline has no transition projection to refresh.
                // In particular, clip-reorder previews must not fingerprint and
                // rebuild all clips on every display sample merely to cache an
                // empty transition result. Every projection consumer already
                // resolves from the current topology revision when needed.
                if coordinator.projectionSnapshot != nil
                    || coordinator.drawnProjectionSnapshot != nil {
                    coordinator.projectionSnapshot = nil
                    coordinator.drawnProjectionSnapshot = nil
                    nleClipTransitionFeatureOwner.coordinator = coordinator
                }
                let mediaTotalFrames = nleTimelineClips.reduce(into: 0) {
                    $0 = max($0, $1.timelineEndFrame)
                }
                nleTimelineTotalFramesCache = max(
                    mediaTotalFrames,
                    timelineFillerState.totalFrames
                )
            } else {
                let transitionSnapshot =
                    NLEClipTransitionProjectionSnapshotResolver.resolve(
                        clips: nleTimelineClips,
                        transitions: nleClipTransitions,
                        detailsByPair: coordinator.detailsByPair,
                        topologyRevision: nleTimelineClipsRevision,
                        transitionRevision: nleClipTransitionsRevision,
                        cached: nleClipTransitionProjectionSnapshot
                    )
                coordinator.projectionSnapshot = transitionSnapshot
                // The drawing counterpart. Same inputs, drawn clips: the strip
                // takes its block frames from this one, so it has to describe the
                // timeline that is on screen rather than the document's.
                coordinator.drawnProjectionSnapshot =
                    NLEClipTransitionProjectionSnapshotResolver.resolve(
                        clips: nleTimelineDrawnClips,
                        transitions: nleClipTransitions,
                        detailsByPair: coordinator.detailsByPair,
                        topologyRevision: nleTimelineClipsRevision,
                        transitionRevision: nleClipTransitionsRevision,
                        cached: coordinator.drawnProjectionSnapshot
                    )
                nleClipTransitionFeatureOwner.coordinator = coordinator
                let transitionProjection = transitionSnapshot.projection
                nleTimelineTotalFramesCache = max(
                    transitionProjection.totalFrames,
                    timelineFillerState.totalFrames
                )
                if transitionProjection.retainedTransitions != nleClipTransitions,
                   !isNLEClipReorderPreviewSessionActive {
                    nleClipTransitions = transitionProjection.retainedTransitions
                }
            }
            trackpadSegmentBoundaryIndexCache = nil
            nleSyncedClipIndex = nil
            nleLastPlaybackClipDiagnosticID = nil
            playbackBoundaryNavigationCache = nil
            playbackTimelineCacheSnapshot = nil
            invalidateTimelineCache(
                defersPlaybackSnapshotDuringActivePlayback: true,
                reason: .clipTimelineChanged
            )
            invalidatePlayheadSnapCandidateCache(defersDuringActivePlayback: true)
        }
    }
    /// Canonical ordered-pair transitions. Clip geometry stays non-overlapping;
    /// playback and export consume the derived overlap projection instead.
    @Published var nleClipTransitions: [NLEClipTransition] {
        didSet {
            guard nleClipTransitions != oldValue else { return }
            let acceptedPairs = Set(nleClipTransitions.map(\.pair))
            var coordinator = nleClipTransitionFeatureOwner.coordinator
            coordinator.subtitleAdjustmentByPair =
                coordinator.subtitleAdjustmentByPair.filter {
                    acceptedPairs.contains($0.key)
                }
            coordinator.detailsByPair = coordinator.detailsByPair.filter {
                acceptedPairs.contains($0.key)
            }
            coordinator.advanceRevision()
            let transitionSnapshot = NLEClipTransitionProjectionSnapshotResolver.resolve(
                clips: nleTimelineClips,
                transitions: nleClipTransitions,
                detailsByPair: coordinator.detailsByPair,
                topologyRevision: nleTimelineClipsRevision,
                transitionRevision: coordinator.revision,
                cached: coordinator.projectionSnapshot
            )
            coordinator.projectionSnapshot = transitionSnapshot
            // The drawing counterpart follows the same inputs, or the strip would
            // keep drawing the previous dissolve (or none) until the clips change.
            coordinator.drawnProjectionSnapshot = nleClipTransitions.isEmpty
                ? nil
                : NLEClipTransitionProjectionSnapshotResolver.resolve(
                    clips: nleTimelineDrawnClips,
                    transitions: nleClipTransitions,
                    detailsByPair: coordinator.detailsByPair,
                    topologyRevision: nleTimelineClipsRevision,
                    transitionRevision: coordinator.revision,
                    cached: coordinator.drawnProjectionSnapshot
                )
            nleClipTransitionFeatureOwner.coordinator = coordinator
            if nleClipTransitions.isEmpty {
                let mediaTotalFrames = nleTimelineClips.reduce(into: 0) {
                    $0 = max($0, $1.timelineEndFrame)
                }
                nleTimelineTotalFramesCache = max(
                    mediaTotalFrames,
                    timelineFillerState.totalFrames
                )
            } else {
                nleTimelineTotalFramesCache = max(
                    transitionSnapshot.projection.totalFrames,
                    timelineFillerState.totalFrames
                )
            }
            invalidateTimelineCache(
                defersPlaybackSnapshotDuringActivePlayback: true,
                reason: .clipTimelineChanged
            )
            invalidatePlayheadSnapCandidateCache(defersDuringActivePlayback: true)
        }
    }
    let nleClipTransitionFeatureOwner = NLEClipTransitionFeatureOwner()
    @Published var subtitleTimingPreviewTimelineCache: TimelineCache?
    @Published var subtitleTimingPreviewPresentation: SubtitleTimingPreviewPresentation?
    var subtitleTimingEditPreviewDraft: SubtitleTimingEditPreviewDraft?
    @Published var unsupportedTransitionImportLocations: [Int] = []
    @Published private(set) var nleRuntimeMediaRevision = 0
    @Published var selectedNLEClipID: String? {
        didSet {
            #if DEBUG
            editingLatencySelectedNLEClipPublishCount += 1
            #endif
        }
    }
    @Published var nleTimelinePrimaryFPS: Double
    @Published var videoCanvasDisplaySettings: VideoCanvasDisplaySettings
    /// JAM1125A01: lines that show the jamo typing effect. Value owner:
    /// `SubtitleTypingEffectSettings`; this property only composes it.
    @Published var subtitleTypingEffect = SubtitleTypingEffectSettings.empty
    /// EMPHDS1213: inline emphasis of caption words. Value owner:
    /// `SubtitleEmphasis`; this property only composes it.
    @Published var subtitleEmphasis = SubtitleEmphasis.empty
    /// TXTDCR1205: text stickers and decoration. State owner is
    /// `DecorCoordinator`; this model only composes it (`ContentViewModel+Decor`).
    let decor = DecorCoordinator()
    let clipLinkGuides = NLEClipLinkGuideCache()
    var clipLinks = NLEClipLinks() {
        didSet {
            clipLinkGuides.invalidate()
            if oldValue != clipLinks { objectWillChange.send() }
        }
    }
    var savedClipLinks = NLEClipLinks()
    @Published var subtitles: [SubtitleSegment] {
        didSet {
            trackpadSegmentBoundaryIndexCache = nil
            advanceSubtitleSourceRevision()
            let timelineEditScript = pendingSubtitleTimelineEditScript
                ?? Self.timelineSpliceEditScript(before: oldValue, after: subtitles)
            let timelineCacheSourceOrderHint = pendingTimelineCacheSourceOrderHint
            pendingTimelineCacheSourceOrderHint = nil
            #if DEBUG
            let profilesCommit = EditingLatencyScrubStageProbe.isEnabled
            #else
            let profilesCommit = false
            #endif
            let didSetStartedAt = profilesCommit
                ? ProcessInfo.processInfo.systemUptime
                : 0
            // D1: hold the cache being invalidated so the commit-side splice
            // can keep it warm when the edit is local (timing span, bounded
            // replacement) or content-identical. Covers every mutation site —
            // drags, editor rows, silence, merge, voice, undo/redo — with one
            // seam; installTimelineTimingSpliceAfterCommit is fail-open.
            let previousTimelineCache = timelineCache
            invalidateSubtitleCaches()
            let timelineSpliceStartedAt = profilesCommit
                ? ProcessInfo.processInfo.systemUptime
                : 0
            let preparedProjectOpenPresentation =
                pendingPreparedProjectOpenTimelinePresentation
            pendingPreparedProjectOpenTimelinePresentation = nil
            let timelineSpliceInstalled: Bool
            let presentationReplacementRange: Range<Int>?
            if let preparedProjectOpenPresentation {
                let normalizedFPS = canvasVideoState.normalizedFPS
                let signature = TimelineCacheSignature(
                    sourceFingerprint: subtitleSourceRevision,
                    fpsMilliframe: Int(
                        (FrameClockSync.normalizeFPS(normalizedFPS) * 1_000)
                            .rounded()
                    ),
                    totalFrames: max(1, canvasVideoState.totalFrames)
                )
                timelineCache = preparedProjectOpenPresentation.cache
                    .replacingSignature(signature)
                pendingTimelineCacheRebuildReason = nil
                timelineSpliceInstalled = true
                presentationReplacementRange = nil
            } else {
                let spliceResult = installTimelineTimingSpliceAfterCommit(
                    previousTimelineCache: previousTimelineCache,
                    editScript: timelineEditScript
                )
                timelineSpliceInstalled = spliceResult.installed
                presentationReplacementRange = spliceResult
                    .presentationReplacementRange
            }
            pendingSubtitleTimelineEditScript = nil
            latestSubtitleTimingSpliceOutcome = SubtitleTimingSpliceOutcome(
                revision: subtitleSourceRevision,
                installed: timelineSpliceInstalled
            )
            let timelineSpliceFinishedAt = profilesCommit
                ? ProcessInfo.processInfo.systemUptime
                : 0
            // Presentation is the first post-cache responsibility of this
            // observer. Correction learning, lint and bilingual invalidation
            // are follow-up work and must never sit between a completed input
            // mutation and its retained shipping pixels.
            // Gesture owners stage source-backed edits before assigning this
            // property, so every didSet is already canonical and publishes
            // exactly once. There is no transient document to suppress.
            let presentationPublishStartedAt = profilesCommit
                ? ProcessInfo.processInfo.systemUptime
                : 0
            publishCommittedSubtitlePresentation(
                revision: subtitleSourceRevision,
                editScript: timelineEditScript,
                timelineSpliceInstalled: timelineSpliceInstalled,
                presentationReplacementRange: presentationReplacementRange,
                preparedSnapshot: preparedProjectOpenPresentation?.snapshot,
                sourceIsSortedByStartTimeHint: timelineCacheSourceOrderHint
            )
            let presentationPublishFinishedAt = profilesCommit
                ? ProcessInfo.processInfo.systemUptime
                : 0
            scheduleSubtitleLintRefresh(
                before: oldValue,
                after: subtitles,
                editScript: timelineEditScript
            )
            invalidatePreparedBilingualTrackIfNeeded()
            if profilesCommit {
                let didSetFinishedAt = ProcessInfo.processInfo.systemUptime
                latestSubtitleTimingCommitProfile = SubtitleTimingCommitProfile(
                    revision: subtitleSourceRevision,
                    didSetMilliseconds: max(
                        0,
                        (didSetFinishedAt - didSetStartedAt) * 1_000
                    ),
                    timelineSpliceMilliseconds: max(
                        0,
                        (timelineSpliceFinishedAt - timelineSpliceStartedAt) * 1_000
                    ),
                    presentationPublishMilliseconds: max(
                        0,
                        (presentationPublishFinishedAt - presentationPublishStartedAt) * 1_000
                    ),
                    followUpMilliseconds: max(
                        0,
                        (didSetFinishedAt - presentationPublishFinishedAt) * 1_000
                    ),
                    timelineSpliceInstalled: timelineSpliceInstalled
                )
            } else {
                latestSubtitleTimingCommitProfile = nil
            }
        }
    }
    @Published var isImportPickerPresented = false
    @Published var isProjectBrowserPresented = false
    @Published var isCompanionAccessPickerPresented = false
    @Published var projectImportErrorMessage: String?
    /// Sibling head found by the last `.finalier` open; drives the one-time
    /// "Open Other Version as Copy" prompt.
    @Published var finalierConflictPrompt: FinalierConflictPrompt?
    /// Media records the last `.finalier` open could not resolve; drives the
    /// Relink / Consolidate Media sheet (`ContentViewModel+FinalierMediaRelink`).
    @Published var finalierMediaRelinkRequest: FinalierMediaRelinkRequest?
    /// Media Manager popup owner (`MEDMGR1104`); the model only bridges it in
    /// `ContentViewModel+FinalierMediaManager`.
    let finalierMediaManager = FinalierMediaManagerCoordinator()
    /// Review Package popup owner (`REVPKG1104`); the model only bridges it in
    /// `ContentViewModel+ReviewPackage`.
    let reviewPackage = ReviewPackageCoordinator()
    /// Filler/silence cleanup popup owner (`AIASST1128`); the model only
    /// bridges it in `ContentViewModel+SpeechCleanup`.
    let speechCleanup = SpeechCleanupCoordinator()
    /// Avatar Packs popup owner (`AVTPCK1104`); the model only bridges it in
    /// `ContentViewModel+AvatarPackManager`.
    let avatarPackManager = AvatarPackManagerCoordinator()
    /// Set when the ingest probe refuses a source no decoder on this device can
    /// present (WebM/Matroska, or a track AVFoundation cannot open). Without it
    /// the refusal is invisible: the phone Home screen has no status footer, so
    /// the owner would only see "nothing happened". Carries the catalog template
    /// plus its replacements, so the alert localizes like every other UI string.
    @Published var unsupportedMediaFormatPrompt: UnsupportedMediaFormatPrompt?
    @Published var photoLibraryAccessDeniedPromptContext: String?
    @Published var editorExitSaveFailurePrompt: EditorExitSaveFailurePrompt?
    let statusMessageStore: EditorStatusMessageStore
    var statusMessage: String {
        get { statusMessageStore.statusMessage }
        set { statusMessageStore.set(newValue) }
    }
    @Published var isPlaying = false
    @Published var playbackVisualIsPlaying = false
    @Published var isSelectedSubtitleLoopPlaybackActive = false
    var playbackVisualActiveSubtitleID: UUID?
    var hasPlaybackVisualActiveSubtitleState = false
    var playbackVisualActivationTask: Task<Void, Never>?
    var silentVideoState: VideoPresentationState
    var playbackSwiftUIPublishEventCount = 0
    /// D3 global-canvas overview drag: while set, the two root selection publish
    /// points (`syncSelectedNLEClipWithPlayhead` → `selectedNLEClipID`,
    /// `applyPlaybackSelectionSyncIfNeeded` → `selectedSubtitleID`) suppress
    /// publication so an intermediate overview tick stays leaf-only. The leaf
    /// playhead (`playTimePublisher`) keeps tracking every input. Set only for
    /// the duration of an intermediate `scrubTimelineNavigation` overview tick
    /// and cleared on the same synchronous call; the release tick clears it so
    /// the final selection publishes exactly once through the normal path.
    /// Waveform scrub and detailed timeline navigation never set it, so their
    /// live selection semantics are unchanged.
    var isDeferringGlobalCanvasOverviewSelectionPublication = false
    /// PR20 D3 rev428: the synchronous flag above only covers the
    /// `scrubTimelineNavigation` call stack. Asynchronous seek / periodic
    /// time-observer callbacks (`syncPlaybackState → applyPlaybackTickState →
    /// publishLivePlaybackPosition / syncPlaybackActiveSubtitleIfNeeded`) arrive
    /// *after* the synchronous `defer` cleared it and would republish the root
    /// selection 1–3 times per gesture. This gesture-persistent flag stays set
    /// for the whole active overview preview so those delayed callbacks stay
    /// deferred too. It is armed on an intermediate overview tick, cleared before
    /// the exact release (so the final selection publishes exactly once), and
    /// cleared safely whenever the scrub preview ends (cancel, playback toggle,
    /// media swap, or a non-overview transition) via
    /// `activeTimelineScrubPreviewFrame`'s `didSet`.
    var isGlobalCanvasOverviewSelectionDeferralActive = false
    /// Detailed timeline and global-canvas drags keep the root subtitle
    /// selection stable between touch updates. The exact current subtitle is
    /// delivered to the visible leaf surfaces through
    /// `PlaybackActiveSubtitleVisualTransactionBus`; release publishes the
    /// final root selection once. This avoids rebuilding the whole editor at
    /// every subtitle boundary while preserving per-input-frame visual sync.
    var isTimelineNavigationSubtitleSelectionDeferralActive = false
    var shouldDeferTimelineNavigationSubtitleSelectionPublication: Bool {
        isTimelineNavigationSubtitleSelectionDeferralActive
            && activeTimelineScrubPreviewFrame != nil
    }
    /// Unified gate for the two root selection publish points. Deferred while the
    /// synchronous overview tick runs OR while a gesture-persistent overview
    /// preview is active (guarded by a live scrub-preview frame so a stale flag
    /// can never suppress selection once the preview cleared).
    var shouldDeferGlobalCanvasOverviewSelectionPublication: Bool {
        isDeferringGlobalCanvasOverviewSelectionPublication
            || (isGlobalCanvasOverviewSelectionDeferralActive
                && activeTimelineScrubPreviewFrame != nil)
    }
    #if DEBUG
    var editingLatencyVideoStatePublishCount = 0
    var editingLatencyMidScrubVideoStatePublishCount = 0
    // PR20 D3 device harness: per-scale scrub seek instrumentation. A decision
    // is one `shouldSeek` evaluation (one input tick); a completion is a seek
    // actually dispatched to the player that tick.
    var editingLatencyScrubSeekDecisionCount = 0
    var editingLatencyScrubSeekCompletionCount = 0
    // PR20 D3 selection fan-out: per-scale root selection publish + gate-hit
    // counters. During an intermediate overview tick both selection publish
    // counts must stay 0; the suppressed count is the before/after proof the
    // gate actually elided real pending publishes (not a no-op).
    var editingLatencySelectedSubtitlePublishCount = 0
    var editingLatencySelectedNLEClipPublishCount = 0
    var editingLatencyOverviewDeferredSelectionSuppressedCount = 0
    var editingLatencyScrubStageProbe = EditingLatencyScrubStageProbe()
    #endif
    @Published var videoState: VideoPresentationState {
        didSet {
            #if DEBUG
            editingLatencyVideoStatePublishCount += 1
            if activeTimelineScrubPreviewFrame != nil {
                editingLatencyMidScrubVideoStatePublishCount += 1
            }
            #endif
            silentVideoState = videoState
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
                trackpadSegmentBoundaryIndexCache = nil
                invalidateTimelineCache(reason: .videoEnvelopeChanged)
                invalidatePlayheadSnapCandidateCache()
            }
        }
    }
    @Published var metadataRequestID = UUID()
    @Published var waveformRequestID = UUID()
    let waveformPresentationStore: WaveformPresentationStore
    /// Resolved combined waveform+VAD cache key of the most recent load request,
    /// captured so a project save can export the analysis as a project asset
    /// (`AISSProjectVADAssetStore`). Plain var — not render state.
    var waveformVADProjectAssetResolvedCacheKey: String?
    var waveformPeaks: [Float] {
        get { waveformPresentationStore.state.peaks }
        set {
            waveformPresentationStore.replace(
                peaks: newValue,
                cache: waveformCache,
                loadState: waveformLoadState
            )
        }
    }
    var waveformCache: WaveformLowResolutionCache {
        get { waveformPresentationStore.state.cache }
        set {
            waveformPresentationStore.replace(
                peaks: waveformPeaks,
                cache: newValue,
                loadState: waveformLoadState
            )
        }
    }
    var waveformLoadState: WaveformLoadState {
        get { waveformPresentationStore.state.loadState }
        set {
            waveformPresentationStore.replace(
                peaks: waveformPeaks,
                cache: waveformCache,
                loadState: newValue
            )
        }
    }
    @Published var waveformSpeechRanges: [WaveformSpeechRange] {
        didSet {
            waveformSpeechRangesRevision = waveformSpeechRangesRevision == Int.max
                ? 1
                : waveformSpeechRangesRevision + 1
            invalidatePlayheadSnapCandidateCache(defersDuringActivePlayback: true)
        }
    }
    @Published var timelineCutBoundaryCandidates: TimelineCutBoundaryCandidateStore {
        didSet {
            timelineCutBoundaryCandidatesRevision =
                timelineCutBoundaryCandidatesRevision == Int.max
                    ? 1
                    : timelineCutBoundaryCandidatesRevision + 1
            invalidatePlayheadSnapCandidateCache(defersDuringActivePlayback: true)
        }
    }
    // Owner-approved commercial-NLE UX candidate: user timeline markers.
    @Published var timelineMarkers: TimelineMarkerStore = .empty {
        didSet {
            guard timelineMarkers != oldValue else { return }
            playbackBoundaryNavigationCache = nil
        }
    }
    /// Owner (07-18 #9): playback announces marker content in the bottom
    /// status log when the playhead crosses a marker frame.
    var lastMarkerAnnouncementCheckedFrame: Int?
    // Q2 YouTube chapter export: non-nil drives the share-sheet presentation
    // (the text is also copied to the clipboard when the export is triggered).
    // Owner P2 #2: drives the chapter navigation list panel (jump-to-chapter),
    // a separate surface from the export popup above.
    @Published var isChapterNavigationListPresented: Bool = false
    @Published var waveformSpeechRegionLoadState: WaveformSpeechRegionLoadState
    @Published var waveformSpeechRegionDisplayProgress: Double
    @Published var isPlayheadSnapped: Bool = false
    @Published var selectedSubtitleID: UUID? {
        didSet {
            #if DEBUG
            editingLatencySelectedSubtitlePublishCount += 1
            #endif
            if selectedSubtitleID != oldValue {
                pendingPlaybackSelectionSyncID = nil
            }
            if isSelectedSubtitleLoopPlaybackActive, let selectedSubtitleID {
                if let segment = displayedSubtitles.first(where: { $0.id == selectedSubtitleID }) {
                    selectedSubtitleLoopSegmentID = segment.id
                    selectedSubtitleLoopTimeRange = segment.start...segment.end
                }
            }
        }
    }
    @Published var unsavedSubtitleChanges: SubtitleUnsavedChangeSet
    @Published var canUndoSubtitleEdit = false
    @Published var canRedoSubtitleEdit = false
    @Published var subtitleUndoCount = 0
    @Published var subtitleRedoCount = 0
    @Published var subtitleEditHistoryFocusTarget: SubtitleEditHistoryFocusTarget?
    /// Owner directive: closing the video or the subtitles must be undoable.
    /// Owner (round 2): **one snapshot per kind**, so closing the video and
    /// then the subtitles takes two undos to unwind. Newest-first, so undo
    /// consumes them LIFO. At most one entry per `Kind`, hence at most two;
    /// see `EditorCloseRestorePoint` for the ownership and memory contract.
    @Published var closedEditorRestorePoints: [EditorCloseRestorePoint] = [] {
        didSet {
            refreshSubtitleEditHistoryAvailability()
        }
    }
    /// Last status-log bucket published per long-running operation, so a
    /// 25-second extraction reports about ten times instead of a hundred. Plain
    /// vars — throttle bookkeeping, never render state.
    var statusLogProgressBucketByOperation: [String: Int] = [:]
    var statusLogProgressRequestIDByOperation: [String: UUID] = [:]
    var statusLogProgressLastPostedUptimeByOperation: [String: TimeInterval] = [:]
    var statusLogProgressLastStageByOperation: [String: String] = [:]
    var statusLogProgressLastDetailCountByOperation: [String: Int] = [:]
    let exportPresentationStore = EditorExportPresentationStore()
    var isSRTExportPresented: Bool {
        get { exportPresentationStore.isSRTExportPresented }
        set {
            if exportPresentationStore.isSRTExportPresented != newValue {
                exportPresentationStore.isSRTExportPresented = newValue
            }
        }
    }
    var isWebVTTExportPresented: Bool {
        get { exportPresentationStore.isWebVTTExportPresented }
        set {
            if exportPresentationStore.isWebVTTExportPresented != newValue {
                exportPresentationStore.isWebVTTExportPresented = newValue
            }
        }
    }
    /// Transcript / QC report delivery (see `ContentViewModel+TextReportExport`).
    var isTextReportExportPresented: Bool {
        get { exportPresentationStore.isTextReportExportPresented }
        set {
            if exportPresentationStore.isTextReportExportPresented != newValue {
                exportPresentationStore.isTextReportExportPresented = newValue
            }
        }
    }
    var textReportExportPayload: TextReportExportPayload?
    var isSubtitleVideoExportPickerPresented: Bool {
        get { exportPresentationStore.isSubtitleVideoExportPickerPresented }
        set {
            if exportPresentationStore.isSubtitleVideoExportPickerPresented != newValue {
                exportPresentationStore.isSubtitleVideoExportPickerPresented = newValue
            }
        }
    }
    var isFCPXMLExportPickerPresented: Bool {
        get { exportPresentationStore.isFCPXMLExportPickerPresented }
        set {
            if exportPresentationStore.isFCPXMLExportPickerPresented != newValue {
                exportPresentationStore.isFCPXMLExportPickerPresented = newValue
            }
        }
    }
    var isLumaExportPickerPresented: Bool {
        get { exportPresentationStore.isLumaExportPickerPresented }
        set {
            if exportPresentationStore.isLumaExportPickerPresented != newValue {
                exportPresentationStore.isLumaExportPickerPresented = newValue
            }
        }
    }
    var isTaptionProjectExportPickerPresented: Bool {
        get { exportPresentationStore.isTaptionProjectExportPickerPresented }
        set {
            if exportPresentationStore.isTaptionProjectExportPickerPresented != newValue {
                exportPresentationStore.isTaptionProjectExportPickerPresented = newValue
            }
        }
    }
    /// "프로젝트 내보내기" popup: native Taption + Luma + Final Cut.
    var isProjectExportPopupPresented: Bool {
        get { exportPresentationStore.isProjectExportPopupPresented }
        set {
            if exportPresentationStore.isProjectExportPopupPresented != newValue {
                exportPresentationStore.isProjectExportPopupPresented = newValue
            }
        }
    }
    /// Final Cut export options in the popup. Owner defaults: 영상 제외 = ON,
    /// target = 아이패드용.
    var fcpExportExcludeVideo: Bool {
        get { exportPresentationStore.fcpExportExcludeVideo }
        set {
            if exportPresentationStore.fcpExportExcludeVideo != newValue {
                exportPresentationStore.fcpExportExcludeVideo = newValue
            }
        }
    }
    var fcpExportTargetIsMacbook: Bool {
        get { exportPresentationStore.fcpExportTargetIsMacbook }
        set {
            if exportPresentationStore.fcpExportTargetIsMacbook != newValue {
                exportPresentationStore.fcpExportTargetIsMacbook = newValue
            }
        }
    }
    @Published var srtExportFilename: String
    @Published var webVTTExportFilename = "edited_subtitles.vtt"
    @Published var subtitleVideoExportPreparedURL: URL?
    @Published var fcpxmlExportPreparedURL: URL?
    @Published var fcpxmlExportPreparedExportURLs: [URL] = []
    @Published var taptionProjectExportPreparedURL: URL?
    @Published var lumaPreparedPrimaryURL: URL?
    @Published var lumaPreparedExportURLs: [URL] = []
    @Published var lumaTrackPrompt: LumaProjectTrackPromptState?
    @Published var isSubtitleVideoExportInProgress = false {
        didSet { WordCorrectionAppleReviewRuntime.notePriorityWork(isSubtitleVideoExportInProgress,
            owner: wordCorrectionPriorityOwnerID, kind: "export") }
    }
    @Published var subtitleVideoExportOperation: SubtitleVideoExportProgressOperation?
    @Published var subtitleVideoExportProgress = 0.0
    @Published var featureAccessSnapshot: FeatureAccessSnapshot
    @Published var internalBuildConfiguration: InternalBuildConfiguration?
    /// Paid app, no feature gating (owner 2026-07-29): the second auto-caption
    /// model slot is available to every user.
    ///
    /// This used to be `appEnvironment.supportsInternalBuildControls`, with a
    /// runtime fallback that opened it for verified TestFlight installs. That
    /// meant the 2026-07-29 auto-caption model consolidation — one pooled model
    /// list where the first pick becomes STT1 and the second becomes STT2 — was
    /// simply absent for App Store users, because every STT2 path in
    /// `ContentViewModel+WhisperMenuRecognition` sits behind this flag. It is a
    /// constant now so the slot cannot be re-gated by accident; the selection
    /// order still decides which model lands in which slot.
    nonisolated var showsWhisperSTT2CandidateControls: Bool { true }
    @Published var subtitleStyleSettings: SubtitleStyleSettings
    /// The last persisted settings while the Settings popup previews a draft.
    /// `applyEditorInterfaceSettings` diffs and saves against this baseline so
    /// a previewed draft is persisted only on Save; nil when nothing is previewed.
    var editorInterfaceSettingsPreviewBaseline: EditorInterfaceSettings?
    @Published var editorInterfaceSettings: EditorInterfaceSettings {
        didSet {
            guard !isBatchCaptionQueueWorker else { return }
            // Mirror for static tint contexts (clip strip / scissors) that
            // cannot read the SwiftUI environment.
            EditorAccentThemeRuntime.update(
                theme: editorInterfaceSettings.accentTheme,
                customPalette: editorInterfaceSettings.customTheme
            )
            // Owner 10-step items 7+8: one row per real theme / white-mode
            // change naming the pencil inks the rules resolved for it. Deduped
            // inside the writer, so the other ~40 settings that publish here
            // never reach the log.
            EditorThemeInkDiagnostics.shared.recordThemeApplied(
                theme: editorInterfaceSettings.accentTheme,
                whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
            )
        }
    }
    @Published var keyboardShortcutOverrides: [KeyboardShortcutCatalog.Override] = []
    var effectiveKeyboardShortcutOverrides: [KeyboardShortcutCatalog.Override] {
        KeyboardShortcutCatalog.activeOverrides(
            from: keyboardShortcutOverrides,
            projectChords: editorInterfaceSettings.specialButtonKeyBindings.map(\.chord)
        )
    }
    @Published var projectReferenceTracks: [AISSProjectReferenceTrackSnapshot]
    @Published var loadedAISSProjectURL: URL?
    /// Stable display name of the originally-opened media, captured once at media
    /// open and never clobbered by clip operations. `videoState.sourceName` becomes
    /// "N clips" (multiclip) or a clip index like "001" after edits, so the recent
    /// entry must use this instead (owner P1: recent showed "001" / "78-clips"
    /// instead of the video title).
    @Published var primaryMediaDisplayName: String = ""
    /// "클립 분석" precision slider (−10…+10, 0 = default). Higher catches more/subtler
    /// cuts, lower is stricter. Shared by the standalone clip-analysis run and the
    /// VAD-integrated auto-cut. Persisted so the choice survives relaunch.
    @Published var clipAnalysisPrecisionStep: Int = ClipAnalysisSettingsStore.loadPrecisionStep()
    /// Whether a VAD run also detects + splits video cut boundaries (owner: VAD 하단
    /// "자동 컷 경계" on/off). Off = VAD only does speech regions.
    @Published var autoCutBoundaryDuringVADEnabled: Bool = ClipAnalysisSettingsStore.loadAutoCutEnabled()
    @Published var silenceCutSplitEnabled: Bool = ClipAnalysisSettingsStore.loadSilenceCutSplitEnabled()
    @Published var silenceCutAutoDeleteEnabled: Bool = ClipAnalysisSettingsStore.loadSilenceCutAutoDeleteEnabled()
    @Published var silenceCutMinimumSeconds: Double = ClipAnalysisSettingsStore.loadSilenceCutMinimumSeconds()
    @Published var silenceCutSpeechGuardSeconds: Double = ClipAnalysisSettingsStore.loadSilenceCutSpeechGuardSeconds()
    /// True while the 컷 분석 tab's 「무음 컷 삭제 시작」 press is working, which
    /// includes the VAD run it may have to do first. The button stays disabled
    /// for the whole span so a second press cannot stack a second delete on
    /// top of the first one's revision guards. Written only by
    /// `ContentViewModel+SilenceCutEditing`.
    @Published var silenceCutDeleteInProgress = false
    /// 0…1 progress of an in-flight clip analysis, or nil when idle (drives the
    /// analysis progress bar, mirroring auto-subtitle recognition).
    @Published var clipAnalysisProgress: Double?
    /// Stage, decoded-frame units and ranged ETA for the visible cut-analysis
    /// status. Kept separate from the scalar coordinator progress so neither
    /// background continuation nor existing progress consumers change meaning.
    @Published var clipAnalysisProgressDetail: VideoClipAnalysisProgressDetail?
    /// 0…1 progress of the fully on-device speaker-recognition pass. `nil`
    /// means idle; the Video Analysis popup can be reopened to inspect progress.
    @Published var speakerDiarizationProgress: Double?
    /// Whether subtitle edges near a new cut boundary auto-align onto it
    /// (owner: 컷분석 "자막 자동 스냅"). Gates the generous split-time alignment.
    @Published var subtitleAutoSnapToCutEnabled: Bool = ClipAnalysisSettingsStore.loadSubtitleAutoSnapEnabled()
    /// Guards the once-per-launch disposable-artifact cleanup.
    private var hasSweptStaleArtifactsThisLaunch = false
    var automaticCacheCleanupTask: Task<Void, Never>?
    var isWhisperDownloadCacheReclaimInProgress = false
    @Published var projectEditableFinalTrackURL: URL?
    @Published var recentProjects: [RecentProjectEntry]
    @Published var voiceInputSpeechSessionState: VoiceSegmentSpeechInputSessionState?
    @Published var voiceInputLiveVADSessionState: VoiceInputLiveVADSessionState?
    @Published var voiceScriptState: VoiceScriptAuthoringState
    /// Interaction-preview state is intentionally not `@Published` through
    /// ContentViewModel. Timeline readers observe this owner directly, keeping
    /// zoom/pan ticks out of the editor root while device diagnostics exercise
    /// the exact same state path as product gestures.
    let timelineInteraction = TimelineInteractionStateStore()
    /// Persistence copies are intentionally not `@Published`: their live values
    /// already originate in `timelineInteraction`. Publishing them 200 ms after
    /// a gesture settled invalidated ContentView + EditorCanvasView and caused
    /// the next touch to absorb a 57-114 ms root rebuild. Programmatic workspace
    /// restores still synchronize into the interaction owner through didSet.
    var timelineZoomScale: Double = 1.0 {
        didSet {
            guard timelineZoomScale != oldValue else { return }
            timelineInteraction.synchronizePublishedZoomScale(
                timelineZoomScale,
                probeSource: "model_sync.persisted_zoom_scale"
            )
        }
    }
    var timelineViewportContentOffsetX: Double = 0 {
        didSet {
            guard timelineViewportContentOffsetX != oldValue else { return }
            timelineInteraction.restoreViewportContentOffsetX(
                timelineViewportContentOffsetX
            )
        }
    }
    @Published var persistedTimelineSliceEditTarget: TimelineSliceEditTarget = .subtitle
    @Published var subtitleImportRepairPrompt: SubtitleImportRepairPromptState?
    /// Project-open repair OFFER for pre-`48a97fca1` frame-143 damage. Present
    /// only; the document changes only on an explicit `[Repair]` tap.
    @Published var subtitleDamageRepairPrompt: SubtitleDamageRepairPromptState? = nil
    @Published var subtitleSpeakerSavePrompt: SubtitleSpeakerSavePromptState?
    let subtitleLintStore = EditorSubtitleLintStore()
    var subtitleLintFindings: [UUID: [SubtitleLintFinding]] {
        get { subtitleLintStore.findings }
        set { subtitleLintStore.setFindings(newValue) }
    }
    @Published var betaDeviceTestEditModeProbeRequestID: UUID? = nil
    @Published var betaDeviceTestEditModeProbeSegmentID: UUID? = nil
    @Published var betaDeviceTestEditModeProbeStatus: String = "idle"
    @Published var betaDeviceTestEditModeProbeSurface: String = ""
    @Published var betaDeviceTestEditModeProbeKeyboardHeight: Double = 0
    @Published var betaDeviceTestEditModeProbeKeyboardVisible: Bool = false
    @Published var betaDeviceTestEditModeProbeHardwareKeyboardActive: Bool = false
    @Published var betaDeviceTestEditModeProbeEditorIsEditing: Bool = false
    @Published var betaDeviceTestEditModeProbeRetentionActive: Bool = false
    @Published var betaDeviceTestEditModeProbeActiveRegistration: Bool = false
    @Published var betaDeviceTestEditModeProbeFocusedRegistration: Bool = false
    @Published var betaDeviceTestEditModeProbeTextResponder: Bool = false
    @Published var betaDeviceTestEditModeProbeRetentionResponder: Bool = false
    @Published var betaDeviceTestEditModeProbeShiftSelectionPassed: Bool = false
    @Published var betaDeviceTestEditModeProbeShiftBackwardRange: String = ""
    @Published var betaDeviceTestEditModeProbeShiftForwardRange: String = ""
    @Published var betaDeviceTestEditModeProbeShiftDocumentStartRange: String = ""
    @Published var betaDeviceTestEditModeProbeShiftDocumentEndRange: String = ""
    @Published var betaDeviceTestVideoInfoProbeRequestID: UUID? = nil
    @Published var betaDeviceTestVideoInfoProbeStatus: String = "idle"
    @Published var betaDeviceTestVideoInfoProbeSurface: String = ""
    @Published var betaDeviceTestAccessibilityStatus: String = ""
    @Published var temporaryWorkspaceUsage: TaptionTemporaryWorkspaceUsage
    private var temporaryWorkspaceUsageRefreshTask: Task<Void, Never>?
    @Published var av1TranscodingPrompt: AV1TranscodingAlertPromptState? = nil
    @Published var isAV1TranscodingInProgress = false
    @Published var av1TranscodingProgress: Double = 0.0
    /// Owner 2026-08-05: the launch selection is resolved from what is actually
    /// installed, so a Whisper model nobody downloaded can never arrive
    /// pre-selected. Nothing is known to be installed this early, which is
    /// exactly the fresh-install case: STT1 becomes the Apple engine alone (or
    /// stays empty where that engine is unavailable). The launch disk hydration
    /// adopts a downloaded model afterwards, before the user has picked.
    @Published var whisperRecognitionMenuState = WhisperRecognitionMenuState(
        modelSelectionOrder: SpeechRecognitionInstalledModelResolution.launchDefaultOrder(
            installedModelIDs: [],
            appleSpeechEnabled: AppleSpeechTranscriberModelAvailability.isEnabledOnCurrentDevice
        )
    )
    /// Auto Caption menu 컷·공백 정렬 switch (owner 2026-08-04 item 4). Persisted
    /// like the other menu preferences; a run reads it once when it starts.
    @Published var autoCaptionAlignsCutsAndGapsOnStart: Bool =
        AutoCaptionSettingsStore.loadCutGapAlignmentEnabled()
    /// Project-scoped merged-menu execution summary. The popup can close and
    /// reopen without losing which enabled stage failed or completed.
    @Published var autoCaptionMenuRunState: AutoCaptionMenuRunState = .idle
    /// Independent translated subtitle tracks. Canonical subtitle text remains
    /// in `subtitles`; selecting a track changes presentation/export only.
    @Published var subtitleTranslationState = AutoCaptionSettingsStore.loadTranslationDefaults()
    /// The cut-magnet value the currently running pass started with. Progressive
    /// finalization reads this stable value before its single publish pass;
    /// flipping the persisted switch mid-pass must not change the active run.
    var autoCaptionRunAlignsCutsAndGaps = false
    /// While Auto Caption and Cut Analysis share a run, confirmed cuts and clip
    /// splits stay visible immediately but subtitle timing waits for both final
    /// results. The Auto Caption final packet owns the single timing mutation.
    var autoCaptionDefersCutAlignmentUntilBothComplete = false
    var autoCaptionDeferredCutAnalysisRequestID: UUID?
    /// PLY921A001: when a cut-analysis batch commits a player-rebuilding split
    /// while playback is active, the AVComposition/player rebuild is deferred
    /// (recorded here) instead of tearing down the player the user is watching.
    /// Flushed when playback stops or the run ends, guaranteeing playback stays
    /// alive during 자동 자막 stages. Candidates/timeline/undo still commit live.
    struct DeferredCutAnalysisPlayerRebuild {
        let reason: String
        let focusFrame: Int?
    }
    var pendingCutAnalysisPlayerRebuild: DeferredCutAnalysisPlayerRebuild?
    var combinedAutoCaptionMenuRunTask: Task<Void, Never>? = nil
    var combinedAutoCaptionMenuRunTimingTask: Task<Void, Never>? = nil
    var combinedAutoCaptionMenuRunGenerationID: UUID?
    var combinedAutoCaptionConcurrentCutAnalysisTask: Task<Void, Never>?
    var combinedAutoCaptionConcurrentCutAnalysisRequestID: UUID?
    var combinedAutoCaptionConcurrentCutAnalysisStartedAt: TimeInterval?
    var combinedAutoCaptionConcurrentCutAnalysisPrecisionStep: Int?
    var combinedAutoCaptionConcurrentCutAnalysisFallbackPending = false
    var combinedAutoCaptionMenuRunCanonicalTerminalContinuation:
        AsyncStream<AutoCaptionMenuRunCanonicalTerminal?>.Continuation?
    var combinedAutoCaptionTranslationProgressProvider: (() -> Double?)?
    var combinedAutoCaptionTranslationCancellationHandler: (() -> Void)?
    var speakerDiarizationLastRunSucceeded: Bool?
    var speakerDiarizationLastRunFailureDetail: String?
    var speakerDiarizationLastRunEvidence: SpeakerDiarizationRunEvidence?
    var activeAV1TranscodeTask: Task<Void, Never>? = nil
    var subtitleLintRefreshTask: Task<Void, Never>? = nil
    var hasRunSubtitleLearningDeviceProbe = false
    var suppressCorrectionSuggestionRecording = false
    lazy var wordCorrectionLearning = WordCorrectionLearningCoordinator(model: self)
    var activeAV1TranscodeService: AV1HEVCTranscodingService? = nil
    var activeWebMTranscodeService: WebMHEVCTranscodingService? = nil
    var previewProxyGenerationTask: Task<Void, Never>? = nil
    var activePreviewProxyURL: URL? = nil
    var loadedMediaRuntimeOverrides: LoadedMediaRuntimeOverrides?
    var mediaOpenPreparationTask: Task<Void, Never>?
    var pendingNLETimelineMediaOpen: PendingNLETimelineMediaOpen?
    var nleRuntimeAssetByClipID: [String: AVAsset] = [:] {
        didSet {
            nleRuntimeMediaRevision = nleRuntimeMediaRevision == Int.max
                ? 1
                : nleRuntimeMediaRevision + 1
        }
    }
    var nleClipSourceKeyByID: [String: String] = [:]
    var nleSecurityScopedSourceURLByKey: [String: URL] = [:]
    var nleResolvedSourceURLByKey: [String: URL] = [:]
    var nleMultisourceCompositionGeneration = 0
    var nleMultisourceCompositionTask: Task<Void, Never>?
    var nleSeekOptimizedPreviewGenerationTask: Task<Void, Never>?
    var nleSeekOptimizedPreviewRuntimeState =
        NLESeekOptimizedPreviewRuntimeState.empty
    let nleClipTrimLivePreviewStore = NLEClipTrimLivePreviewStore()
    /// Cached full-source proxies resolved by the latest composition build.
    /// Clip trimming reuses these assets without disk lookup or AVComposition
    /// rebuild in a move callback.
    var nleSeekOptimizedPreviewAssetByClipID: [String: AVAsset] = [:]
    var nleClipTrimPreviewPlayer: AVPlayer?
    var nleClipTrimPreviewRestorationPlayer: AVPlayer?
    var nleClipTrimPreviewPendingCompositionPlayer: AVPlayer?
    var nleClipTrimPreviewSequence: UUID?
    var nleClipTrimPreviewClipID: String?
    var nleClipTrimPreviewClip: AISSProjectMappedClip?
    var nleClipTrimPreviewSourceDomain: NLEWaveformSourcePeakDomain?
    var nleClipTrimPreviewLastBoundaryFrame: Int?
    var nleClipTrimPreviewLastSourceFrame: Int?
    var nleClipTrimPreviewPendingCompositionGeneration: Int?
    var nleClipTrimPreviewSeekSerial = 0
    var directProjectOpenPlayerPreparationTask: Task<Void, Never>?
    var nleMultisourceCompositionInFlightRequest: NLEMultisourceCompositionInFlightRequest?
    var pendingNLEMultisourcePlaybackGeneration: Int?
    var pendingNLEMultisourcePlaybackPreservesSelection = false
    var pendingNLEMultisourcePlaybackAfterRuntimeReattach = false
    var pendingNLEMultisourcePlaybackAfterRuntimeReattachPreservesSelection = false
    var nlePhotoLibraryRuntimeReattachmentTask: Task<Void, Never>?
    var progressiveClipAnalysisEditSnapshot: NLETimelineEditSnapshot?
    var progressiveClipAnalysisSubtitlesBefore: [SubtitleSegment]?
    var progressiveClipAnalysisCutBoundaryCandidatesBefore: TimelineCutBoundaryCandidateStore?
    var progressiveClipAnalysisExpectedSubtitleRevision: Int?
    var progressiveClipAnalysisHasConcurrentSubtitleEdits = false
    var progressiveClipAnalysisProjection: VideoClipAnalysisTimelineProjection?
    /// Cuts the open analysis batch made, as (source instance, source frame) of
    /// the clip each cut opens, so they can be found again after the user edits.
    var progressiveClipAnalysisCutSourceKeys: [ProgressiveClipAnalysisCutSourceKey] = []
    /// True once a user edit split the open batch into its own undo steps.
    var progressiveClipAnalysisBatchWasRebased = false
    var isCommittingProgressiveClipAnalysisBatch = false
    private var progressObserver: Any?
    private var waveformProgressObserver: Any?

    nonisolated struct TimelineCacheSignature: Equatable, Sendable {
        let sourceFingerprint: Int
        let fpsMilliframe: Int
        let totalFrames: Int
    }

    nonisolated struct TimelineCache: Equatable, Sendable {
        let signature: TimelineCacheSignature
        let displayedSubtitles: [SubtitleSegment]
        let timelineTotalFrames: Int
        let timelineDurationFrameTime: TimeInterval
        let editorSubtitles: [SubtitleSegment]
        let timelineSubtitles: [SubtitleSegment]
        let timelinePresentationSegments: [TimelineSnapshot.Segment]
        let displayedSubtitleFrameIndex: FrameClockSegmentIndex
        let timelineSubtitleFrameIndex: FrameClockSegmentIndex
        let playbackBoundarySnapshot: PlaybackSubtitleSync.PlaybackBoundarySnapshot
        let overlappingSubtitleIDs: Set<UUID>

        func replacingSignature(_ signature: TimelineCacheSignature) -> TimelineCache {
            TimelineCache(
                signature: signature,
                displayedSubtitles: displayedSubtitles,
                timelineTotalFrames: timelineTotalFrames,
                timelineDurationFrameTime: timelineDurationFrameTime,
                editorSubtitles: editorSubtitles,
                timelineSubtitles: timelineSubtitles,
                timelinePresentationSegments: timelinePresentationSegments,
                displayedSubtitleFrameIndex: displayedSubtitleFrameIndex,
                timelineSubtitleFrameIndex: timelineSubtitleFrameIndex,
                playbackBoundarySnapshot: playbackBoundarySnapshot,
                overlappingSubtitleIDs: overlappingSubtitleIDs
            )
        }

        func replacingText(
            segmentID: UUID,
            text: String,
            sourceFingerprint: Int
        ) -> TimelineCache? {
            // Fail-closed: the frame indexes are ordered by (lowerBound,
            // index, sourceOrder), so a document whose canonical order is NOT
            // start-time order maps a sorted offset onto a different row. Prove
            // the offset addresses this exact segment in every array before
            // patching; otherwise decline and let the caller rebuild.
            guard let displayedIndex = displayedSubtitleFrameIndex.sortedOffset(id: segmentID),
                  displayedSubtitles.indices.contains(displayedIndex),
                  displayedSubtitles[displayedIndex].id == segmentID,
                  let displayOffset = timelineSubtitleFrameIndex.sortedOffset(id: segmentID),
                  editorSubtitles.indices.contains(displayOffset),
                  timelineSubtitles.indices.contains(displayOffset),
                  editorSubtitles[displayOffset].id == segmentID,
                  timelineSubtitles[displayOffset].id == segmentID,
                  let displayedFrameIndex = displayedSubtitleFrameIndex.replacingText(
                    segmentID: segmentID,
                    with: text
                  ),
                  let timelineFrameIndex = timelineSubtitleFrameIndex.replacingText(
                    segmentID: segmentID,
                    with: text
                  ),
                  timelinePresentationSegments.indices.contains(displayOffset),
                  timelinePresentationSegments[displayOffset].id == segmentID else {
                return nil
            }
            var displayed = displayedSubtitles
            displayed[displayedIndex] = displayed[displayedIndex].updatingText(text)
            var rows = timelineSubtitles
            rows[displayOffset] = rows[displayOffset].updatingText(text)
            var presentation = timelinePresentationSegments
            let previousPresentation = presentation[displayOffset]
            presentation[displayOffset] = TimelineSnapshot.Segment(
                id: previousPresentation.id,
                startFrame: previousPresentation.startFrame,
                endFrame: previousPresentation.endFrame,
                isGap: previousPresentation.isGap,
                text: text,
                textTone: previousPresentation.textTone,
                speakerColorHex: previousPresentation.speakerColorHex
            )
            return TimelineCache(
                signature: TimelineCacheSignature(
                    sourceFingerprint: sourceFingerprint,
                    fpsMilliframe: signature.fpsMilliframe,
                    totalFrames: signature.totalFrames
                ),
                displayedSubtitles: displayed,
                timelineTotalFrames: timelineTotalFrames,
                timelineDurationFrameTime: timelineDurationFrameTime,
                editorSubtitles: rows,
                timelineSubtitles: rows,
                timelinePresentationSegments: presentation,
                displayedSubtitleFrameIndex: displayedFrameIndex,
                timelineSubtitleFrameIndex: timelineFrameIndex,
                playbackBoundarySnapshot: PlaybackSubtitleSync.PlaybackBoundarySnapshot(
                    frameIndex: timelineFrameIndex
                ),
                overlappingSubtitleIDs: overlappingSubtitleIDs
            )
        }
    }

    struct ScriptEditableSegmentsCache: Equatable {
        let signature: Int
        let segments: [SubtitleSegment]
        let indexByID: [UUID: Int]
    }

    struct SubtitleIndexByIDCache: Equatable {
        let signature: Int
        let indexByID: [UUID: Int]
    }

    struct SubtitleBoundaryLookupContextCache {
        let signature: Int
        let fpsMilliframe: Int
        let totalFrames: Int
        let context: SubtitleBoundaryDragContext
    }

    struct PendingPlaybackSelectionOverride: Equatable {
        let segmentID: UUID
        let expectedFrameRange: ClosedRange<Int>
        let expiresUptime: TimeInterval

        func contains(frame: Int) -> Bool {
            expectedFrameRange.contains(frame)
        }
    }

    // Bound the undo/redo stacks so a long editing session can't grow the history
    // (and each autosave serialization of it) without limit. reset() preserves the
    // limit, and this is the only construction site, so the bound always applies.
    var subtitleEditHistory = SubtitleEditHistory(limit: 100) {
        didSet {
            refreshSubtitleEditHistoryAvailability()
        }
    }
    /// Captures the first value of a menu slider gesture while its preview is
    /// published continuously. The release callback converts the whole input
    /// sequence into one canvas history entry.
    var pendingVideoCanvasDisplaySettingsUndoBefore: VideoCanvasDisplaySettings?

    // MARK: - Source subtitle structure: 표시 전환 + 편집 write-back state
    // (store instance + runtime flag live beside `nleWaveformSourcePeakStore`)

    /// The projection the currently displayed `subtitles` array was derived
    /// from. This is the write-back map: a displayed segment id resolves through
    /// it to (sourceKey, sourceEntryID, source slice). Refreshed on every
    /// reprojection; nil until the structure is activated for the session.
    var latestSourceSubtitleProjection: NLESourceSubtitleProjection.Projection?
    /// `subtitleSourceRevision` at which `latestSourceSubtitleProjection` is
    /// guaranteed to match `subtitles` row-for-row. Any unpatched mutation to
    /// `subtitles` advances `subtitleSourceRevision` and automatically falls
    /// back to the full write-back verification path.
    var sourceSubtitleProjectionAuthoritativeRevision: Int?
    /// Cached `projectedSubtitle.id -> index` map for `latestSourceSubtitleProjection`.
    var sourceSubtitleProjectionIndexByID: [UUID: Int] = [:]
    /// Cached count of projected placements per `sourceEntryID` so single-row
    /// text edits only take the `O(1)` fast path when no second non-contiguous
    /// clip shares the same source entry.
    var sourceSubtitleProjectionCountBySourceEntryID: [UUID: Int] = [:]
    /// Test seam: fixture clips point at nonexistent files, so canonical media
    /// identity resolution would fail. Production always resolves through
    /// `nleWaveformSourceKeyByClipID(for:)`.
    var sourceSubtitleKeyByClipIDOverride: [String: String]?
    /// Overlay snapshot taken before an intentional clip-edit caption
    /// deformation (trim-arrow boundary sync) mutates the overlay, consumed by
    /// `registerNLETimelineEdit` so the undo entry captures the true pre-edit
    /// overlay state.
    var pendingSourceSubtitleOverlaysBeforeClipEdit: [String: NLESourceSubtitleOverlay]?
    var savedSubtitleBaseline: SubtitleSavedChangeBaseline
    var savedSubtitleStyleBaseline: SubtitleStyleSettings
    var hasUnsavedSubtitleStyleChanges = false
    var savedSubtitleTranslationState = AutoCaptionSettingsStore.loadTranslationDefaults()
    var hasUnsavedSubtitleTranslationChanges = false
    var savedNLETimelineClips: [AISSProjectMappedClip]
    var savedTimelineFillerState: TaptionTimelineFillerState
    var savedNLEClipTransitions: [NLEClipTransition]
    var savedNLEClipTransitionDetails: [NLEClipTransitionDetails]
    var savedSelectedNLEClipID: String?
    var savedNLETimelinePrimaryFPS: Double
    var hasUnsavedNLETimelineChanges = false
    var savedCutBoundaries: [AISSProjectCutBoundary]
    var hasUnsavedCutBoundaryChanges = false
    // Owner-approved commercial-NLE UX candidate: user timeline markers.
    var savedMarkers: [TaptionProjectMarkerRecord] = []
    var hasUnsavedMarkerChanges = false
    var savedVideoCanvasDisplaySettings: VideoCanvasDisplaySettings
    var hasUnsavedVideoCanvasDisplaySettingsChanges = false
    var savedSubtitleTypingEffect = SubtitleTypingEffectSettings.empty
    var hasUnsavedSubtitleTypingEffectChanges = false
    var savedSubtitleEmphasis = SubtitleEmphasis.empty
    var hasUnsavedSubtitleEmphasisChanges = false
    var savedProjectUserSettings = TaptionProjectUserSettingsAsset.default
    var hasUnsavedProjectUserSettingsChanges = false
    /// REVFIX1128 #7: an audio-enhancement result was installed into the
    /// working set and no generation holds it yet. It makes the project
    /// autosave-eligible; without it a background kill lost the result.
    var hasUnpublishedAudioEnhancementAsset = false
    var srtExportStatusBeforeRequest: String?
    var explicitProjectSaveTask: Task<Void, Never>?
    var subtitleStyleFooterExportWaitTask: Task<Void, Never>?
    var taptionProjectExportTask: Task<Void, Never>?
    var taptionProjectExportPreparedDirectoryURL: URL?
    var scriptEditableSegmentsCache: ScriptEditableSegmentsCache?
    var subtitleIndexByIDCache: SubtitleIndexByIDCache?
    var subtitleBoundaryLookupContextCache: SubtitleBoundaryLookupContextCache?
    var trackpadSegmentBoundaryIndexCache: TouchWidgetSegmentBoundaryIndex?
    var pendingSRTSaveAction: SRTSaveAction?
    var pendingSRTSavePurpose: SRTSavePurpose = .regular
    var pendingFCPXMLVideoMode: FinalCutProjectExportVideoMode?
    var pendingSRTSaveFormat: SRTSpeakerColorMode?
    var fcpxmlExportPreparedSidecarURL: URL?
    var fcpxmlExportPreparedDirectoryURL: URL?
    var lumaProjectPreparationTask: Task<Void, Never>?
    var lumaProjectPreparationID: UUID?
    var lumaPreparedDirectoryURL: URL?
    var timelineDragSession: TimelineDragSession?
    // Holds a project-restored playhead against the fresh player's pre-ready
    // observer ticks (which publish t=0 past the paused-seek suppression
    // window). Cleared on play/scrub/drag/explicit seek or once playback
    // reaches the pinned frame.
    var pendingMediaAttachPlayheadRestoreFrame: Int?
    var boundaryDragAdjustmentSummary: SubtitleBoundaryDragAdjustmentSummary?
    var lastPlaybackActiveSubtitleID: UUID?
    var lastPlaybackActiveSubtitleProjection: FrameClockSegmentProjection?
    /// Plain diagnostic counters and samples for playback sync, kept out of the
    /// model's published surface. Behavior-bearing playback state stays above.
    var playbackSyncDiagnostics = PlaybackSyncDiagnostics()
    var playbackHasDeferredTimelineCacheInvalidation = false
    var playbackHasDeferredPlayheadSnapCandidateRefresh = false
    var lastPlaybackPositionPublishFrame: Int?
    var lastLivePlaybackPositionPublishFrame: Int?
    var lastPlaybackPositionPublishTime: TimeInterval?
    var postSTTPlaybackPublishThrottleUntilUptime: TimeInterval?
    var postSTTPlaybackTimeUpdateDeferredUntilUptime: TimeInterval?
    var lastPlaybackBoundaryPositionSuppressionTime: TimeInterval?
    var lastExplicitSeekUptime: TimeInterval?
    var lastExplicitSeekFrame: Int?
    /// UI source of the exit request currently being routed (owner log
    /// 20260708: an editor session closed ~5s after a trackpad drag with no
    /// record of WHICH control fired it — this classifies mis-touch vs
    /// routing bug on the next occurrence).
    var pendingExitRequestSource: String?
    var editorSessionExitSaveTask: Task<Void, Never>?
    var playbackLastSyncWasBoundaryTransaction = false
    var pendingPlaybackSelectionSyncID: UUID?
    var playbackBoundaryTransactionIndex = 0
    #if DEBUG
    var playbackDebugAVOnlyCPUProbeTickCount = 0
    #endif
    var pendingPlaybackSelectionOverride: PendingPlaybackSelectionOverride?
    /// True while the current playback session was started from a live subtitle
    /// edit session (`togglePlayback(preservingSelectionForEditing: true)` —
    /// keyboard up, editing target retained). Playback selection sync then
    /// applies IMMEDIATELY at boundary crossings so the strip/editor highlight
    /// hands off to the next segment the moment the playhead crosses it
    /// (owner: 재생 중 하이라이트 즉시 전환), instead of holding the edit-cursor row
    /// until pause. Non-edit playback keeps the C107b selection-publish
    /// deferral contract untouched. Cleared when playback stops.
    var playbackEditingSessionSelectionFollowActive = false
    let playbackController = VideoPlaybackUXController()
    let waveformLoader: @MainActor @Sendable (WaveformAsyncLoadRequest) -> Task<WaveformAsyncLoadResult, Never>
    let waveformAssetLoader: @MainActor @Sendable (WaveformAsyncAssetLoadRequest) -> Task<WaveformAsyncLoadResult, Never>
    let waveformAssetCachedPreviewLoader: @MainActor @Sendable (WaveformAsyncAssetLoadRequest) -> Task<WaveformAsyncLoadResult?, Never>
    let speechRegionLoader: @MainActor @Sendable (WaveformSpeechRegionLoadRequest) -> Task<WaveformSpeechRegionLoadResult, Never>
    let speechRegionAssetLoader: @MainActor @Sendable (WaveformSpeechRegionAssetLoadRequest) -> Task<WaveformSpeechRegionLoadResult, Never>
    let waveformSpeechRegionCombinedAssetLoader: @MainActor @Sendable (WaveformSpeechRegionCombinedAssetLoadRequest) -> Task<WaveformSpeechRegionCombinedLoadResult, Never>
    let photoLibraryVideoProjectLoader: @MainActor @Sendable (String) async throws -> PhotoLibraryVideoPlaybackAsset
    let photoLibraryAccessOutcomeProvider: @MainActor @Sendable () -> PhotoLibraryAccessOutcome
    let validatedFrameSidecarOpenResolver:
        @Sendable (URL) -> ValidatedFrameSidecarOpenResolution
    let playbackResourceSampler: @MainActor @Sendable () -> PlaybackResourceSample
    let transcriptStore: TranscriptSnapshotStore
    let recentProjectStore: RecentProjectStore
    let localProjectStore: LocalAISSProjectStore
    let companionFolderAccessStore: CompanionFolderAccessStore
    let nleSourceAccessStore: NLESourceAccessStore
    let editorInterfaceSettingsStore: EditorInterfaceSettingsStore
    let editorInterfaceUserSettingsStore: EditorInterfaceUserSettingsStore
    let autoCaptionPreferenceDefaults: UserDefaults
    let subtitleStyleUserSettingsStore: SubtitleStyleUserSettingsStore
    let subtitleAutosaveBackupStore: SubtitleAutosaveBackupStore
    let subtitleAutosaveDebounceInterval: TimeInterval
    let voiceSegmentSpeechTranscriber: any VoiceSegmentSpeechTranscribing
    let voiceInputLiveVADCapturer: any VoiceInputLiveVADCapturing
    let automationLogger: @MainActor (String, [String: AutomationLogValue]) -> Void
    let appEnvironment: AppEnvironment
    let productManager: ProductManager
    var waveformLoadTask: Task<WaveformAsyncLoadResult, Never>?
    var waveformCachedPreviewTask: Task<WaveformAsyncLoadResult?, Never>?
    var waveformSpeechRegionCombinedLoadTask: Task<WaveformSpeechRegionCombinedLoadResult, Never>?
    var deferredWaveformStartTask: Task<Void, Never>?
    var waveformProgressApplicationState = WaveformProgressApplicationState()
    /// Monotonic time when the first drawable partial waveform became
    /// available for the active media request. Downstream analysis uses this
    /// to prove it starts from partial readiness rather than final extraction.
    var waveformPartialReadyUptime: TimeInterval?
    var waveformSpeechRegionSession = WaveformSpeechRegionLoadSession()
    /// Source-domain ("producer") waveform peaks plus the context needed to map
    /// a completed timeline waveform back onto them. Owning peaks per source —
    /// not per cut list — is what lets a trim re-slice instead of re-decode.
    let nleWaveformSourcePeakStore = NLEWaveformSourcePeakStore()
    /// Source-domain raw captions + revision overlay — the caption twin of the
    /// waveform producer store, keyed by the SAME canonical media identity.
    /// Populated only for source-subtitle-structure projects (see
    /// `projectSourceSubtitleStructureEnabled`); legacy projects never touch it.
    let nleSourceSubtitleStore = NLESourceSubtitleStore()
    /// True only while the current session is a source-subtitle-structure
    /// project: a newly created project session, or a reopened bundle carrying
    /// the explicit `AISSProjectSourceSubtitleStructureMarker`. Every source
    /// caption ingest/persist/restore/recognition entry point is gated on this
    /// flag, which is what keeps the legacy pipeline byte-for-byte untouched.
    var projectSourceSubtitleStructureEnabled = false
    /// The in-flight background source-caption recognition pass, if any.
    var sourceSubtitleRecognitionTask: Task<Void, Never>?
    var sourceSubtitleRecognitionRequestID: UUID?
    var waveformSpeechRegionDisplayProgressTask: Task<Void, Never>?
    var voiceScriptRecordingExportTask: Task<Void, Never>?
    var metadataLoadTask: Task<Void, Never>?
    /// Derived adapter latch: queue checkpoints own durability while a batch
    /// is executing or paused. The queue coordinator owns the actual state.
    let isBatchCaptionQueueWorker: Bool
    var batchCaptionQueueSpeakerEngine: SpeakerDiarizationEngineID?
    var batchCaptionQueueTrackpadRate: Double?
    var batchCaptionQueueOwnsDurability = false
    var batchCaptionQueueEditorSession: BatchCaptionQueueEditorSession?
    var openGroupProjectHandler: ((URL, UUID?) async -> Void)?
    var deleteGroupProjectHandler: ((URL, UUID, UUID?, ProjectOperationTrace) async throws -> Bool)?
    @Published private(set) var projectBrowserDeletionTask: Task<Void, Never>?
    var projectDeletionGeneration = UUID()
    /// REVFIX1128 #6: changes when the editor session is torn down or another
    /// project is applied, so a save suspended across that change never
    /// captures the new session's state into the old project.
    var editorSessionGeneration = UUID()
    var shouldSkipUneditedQueueProjectSave: () -> Bool = { false }
    @Published var collectionProjectBrowserEntries: [RecentProjectEntry] = []
    var cutBoundaryDetectionTask: Task<Void, Never>?
    var cutAnalysisCancellationToken: CutAnalysisCancellationToken?
    var cutBoundaryDetectionRequestID: UUID?
    var cutBoundaryDetectionLastTerminalRequestID: UUID?
    var videoCutAnalysisContinuedAnalysisLease: ContinuedAnalysisTaskLease?
    var speakerDiarizationTask: Task<Void, Never>?
    /// REL1116ALL: a cancelled run that may still be inside the engine. The
    /// next run awaits it so two analyses never overlap.
    var speakerDiarizationDrainingTask: Task<Void, Never>?
    var speakerDiarizationRequestID: UUID?
    var speakerDiarizationLastTerminalRequestID: UUID?
    var speakerDiarizationContinuedAnalysisLease: ContinuedAnalysisTaskLease?
    var cutBoundaryWaveformReadinessWaiter: (
        id: UUID,
        continuation: CheckedContinuation<Void, Never>
    )?
    var projectOpenLoadSession = ProjectOpenLoadSession()
    var projectOpenTimingTrace: ProjectOpenTimingTrace?
    var cutBoundaryDetectionLastStatus = "idle"
    var cutBoundaryDetectionLastSampleCount = 0
    var playbackPerformanceMonitor = PlaybackPerformanceMonitor()
    var timelineNavigationSeekCoalescer = TimelineScrubSeekCoalescer()
    /// Opt-in release-seek prediction (`AISS_RELEASE_SEEK_PRIMING`, default off).
    var timelineReleaseSeekPrimer = TimelineReleaseSeekPrimer()
    var timelineNavigationCoalescedPreviewCount = 0
    var timelineNavigationScrubTelemetry = TimelineScrubTelemetryAccumulator()
    var activeTimelineScrubPreviewFrame: Int? {
        didSet {
            // PR20 D3 rev428: the overview preview gesture ended (release, cancel,
            // playback toggle, or media swap all clear this). Drop the persistent
            // async selection-deferral so late callbacks after the preview publish
            // normally and no stale gate lingers.
            if activeTimelineScrubPreviewFrame == nil {
                isGlobalCanvasOverviewSelectionDeferralActive = false
                isTimelineNavigationSubtitleSelectionDeferralActive = false
                timelineNavigationScrubTelemetry.reset()
                // A cancelled gesture must not leave its velocity history
                // behind: a stale peak could authorize a prime in the next one.
                timelineReleaseSeekPrimer.reset()
            }
        }
    }
    var photoLibraryVideoLoadRequestID = UUID()
    var activeImportSecurityScopedURLs: [URL] = []
    var activeCompanionFolderAccesses: [ResolvedCompanionFolderAccess] = []
    var importAccessBridgeURLByFileKey: [String: URL] = [:]
    var importPickerMode: ImportPickerMode = .files
    var companionImportSession = CompanionImportSession()
    var didForceVideoWithSubtitlesExport = false
    var didForceSubtitleOnlyExport = false
    #if DEBUG
    var betaDeviceTestForcedExportCopyURL: URL?
    var betaDeviceTestBurnedExportRuntimeOptions: BurnedSubtitleVideoExportRuntimeOptions?
    #endif
    var didForceFCPXMLExport = false
    var didForceSeekToFirstSubtitle = false
    var didForceAV1TranscodeConfirmation = false
    var didForceNLEMulticlipFixture = false
    var didRequestForcedProjectBrowserFixture = false
    var didForceProjectBrowserFixture = false
    /// DEX-104: one-shot guard for the env-gated model-storage fixture.
    var didForceModelStorageFixture = false
    var didForceNLEClipTrimAdjust = false
    var voiceInputSpeechSessionStartUptime: TimeInterval?
    var voiceInputSpeechLastMeterUpdateUptime: TimeInterval?
    var voiceInputSpeechRequestID: UUID?
    var voiceInputSpeechOriginalSegmentID: UUID?
    var voiceInputSpeechOriginalText: String?
    var voiceInputSpeechInactivityDeadline: TimeInterval?
    var voiceInputSpeechInactivityTask: Task<Void, Never>?
    var selectedSubtitleLoopSegmentID: UUID?
    var selectedSubtitleLoopTimeRange: ClosedRange<TimeInterval>?
    var subtitleSourceRevision = 0
    var waveformSpeechRangesRevision = 0
    var nleTimelineClipsRevision = 0
    var timelineFillerRevision = 0
    var timelineCutBoundaryCandidatesRevision = 0
    var nleTimelineTotalFramesCache = 0
    /// The drawn timeline and the clips it projects, memoized together
    /// (FEAT-027). Rebuilt when the clips revision or the frame rate moves;
    /// never invalidated from a mutation site, because `nleTimelineClipsRevision`
    /// is bumped by the clips observer on every path — including the transient
    /// reorder preview that returns early — so a key mismatch is the whole rule.
    private var nleTimelineWorkingSetCache: NLETimelineWorkingSetCache?
    private var drawnSubtitleExtentCache: DrawnSubtitleExtentCache?
    var drawnTimelineRowsCache: DrawnTimelineRowsCache?
    var timelineCache: TimelineCache? {
        didSet { drawnTimelineRowsCache = nil }
    }
    var pendingPreparedProjectOpenTimelinePresentation:
        PreparedProjectOpenTimelinePresentation?
    var latestSubtitleTimingCommitProfile: SubtitleTimingCommitProfile?
    var latestSubtitleTimingSpliceOutcome: SubtitleTimingSpliceOutcome?
    /// One-shot classification supplied by bounded structural edit owners.
    /// `subtitles` remains the single side-effect seam; this hint only avoids
    /// comparing all canonical rows to rediscover an already-known splice.
    var pendingSubtitleTimelineEditScript: TimelineSpliceEditScript?
    /// One-shot proof supplied by a prepared clip-reorder plan. Consumed by
    /// the synchronous cache rebuild triggered by the matching subtitle
    /// assignment; every other mutation performs the regular order check.
    var pendingTimelineCacheSourceOrderHint: Bool?
    /// Cause stamped by the invalidation seam, consumed by the next full
    /// rebuild. Plain (never `@Published`) so the diagnostic can never invalidate
    /// the editor root.
    var pendingTimelineCacheRebuildReason: TimelineCacheFullRebuildReason?
    private(set) var timelineCacheFullRebuildTotalCount = 0
    private(set) var timelineCacheFullRebuildReasonCounts:
        [TimelineCacheFullRebuildReason: Int] = [:]
    private var lastTimelineCacheFullRebuildLogUptime: TimeInterval?
    private var timelineCacheFullRebuildLogSuppressedCount = 0
    /// Bursts (recognition streaming) must not turn one diagnostic into a log
    /// flood. Every rebuild is still counted in the histogram, which every
    /// emitted row carries, so suppressed rows lose no information.
    private static let timelineCacheFullRebuildLogMinimumInterval: TimeInterval = 0.25
#if DEBUG
    var betaDeviceTimelineFullRebuildCount = 0
    /// Whole-list drawn projections, so a test can prove the memos hold.
    var drawnTimelineProjectionCount = 0
    var betaDeviceTimelineBuildProfileRecorder: ((TimelineCacheBuildProfile) -> Void)?
    /// rev430 atomic E2 test seam: per-open counts of the canonical slow-path
    /// FCPXML parse / reconstruct / SRT parse. Reset at the top of every
    /// `loadFCPXMLProject`, incremented only at the slow-path call sites, so the
    /// validated-frame-sidecar fast path leaves all three at 0. MainActor-isolated
    /// instance state (no cross-test data race with the parse-based suites).
    var fcpxmlOpenParseInvocations = 0
    var fcpxmlOpenReconstructInvocations = 0
    var fcpxmlOpenSRTParseInvocations = 0
#endif
    var playbackTimelineCacheSnapshot: TimelineCache?
    var playheadSnapCandidateCache: PlayheadSnapCandidateCache?
    var nleSyncedClipIndex: NLEMulticlipTimelinePlanner.SyncedClipIndex?
    var nleLastPlaybackClipDiagnosticID: String?
    var playbackBoundaryNavigationCache: PlaybackBoundaryNavigationCache?
    var dismissedSubtitleImportRepairFingerprint: Int?
    /// Projects whose damage-repair offer the owner declined. Session-scoped by
    /// design: `[Later]` suppresses the prompt for that project only, and only
    /// until the app restarts.
    var declinedSubtitleDamageProjectKeys: Set<String> = []
    var needsPostMetadataImportedSubtitleNormalization = false
    var subtitleAutosaveTask: Task<Void, Never>?
    var subtitleAutosaveBackupWriteTask: Task<Void, Never>?
    var isSubtitleEditingSessionActive = false
    /// Clip reorder previews mutate the visible model before one explicit
    /// confirm/cancel transaction. Durable writers and unrelated autosave work
    /// must stay suspended until that transient session ends.
    var isNLEClipReorderPreviewSessionActive = false
    /// Clip-dependent captions are materialized once at lift/confirm. Pointer
    /// and display callbacks update only the transient clip permutation.
    var nleClipReorderPendingSubtitles: [SubtitleSegment]?
    var nleClipReorderPendingSubtitlesArePreparedInTimelineOrder = false
    var nleClipReorderPendingSubtitleSourceRevision: Int?
    var isApplyingNLEClipReorderTransientPreview = false
    var nleClipReorderPreviewDocumentSnapshot: ClipReorderDocumentSnapshot?
    var nleClipReorderDependentsAreSettled = true
    var nleClipReorderLiveFrameMapIsActive = false
    // Legacy live-row packet storage remains nil in the project-cache path.
    // It is retained only for fail-closed compatibility with an older helper.
    var nleClipReorderPreviewLayoutPlan: NLEClipReorderPreviewLayoutPlan?
    var nleClipReorderSubtitlePreviewPlan: NLESubtitleTrimSync.ClipReorderPlan?
    var nleClipReorderSpeechPreviewPlan: NLEClipReorderSpeechPreviewPlan?
    var nleClipReorderSpeechRegionRequestID: UUID?
    var nleClipEditProjectionCache: NLEClipEditProjectionCache?
    var nleClipEditProjectionCacheHydrationTask: Task<Void, Never>?
    // Owner B3: serialize the instant durable autosave so writes never overlap;
    // edits arriving mid-save coalesce into one pending re-run (see the state
    // machine for the guarantee).
    var instantAutosaveCoalescing = SerialAutosaveCoalescingState()
    /// REVFIX1128 #5: the reason of the save request that coalesced behind
    /// the in-flight save; the re-run uses it (a background request keeps its
    /// editing-mode bypass).
    var instantAutosavePendingRerunReason: String?
    /// REVFIX1128 #19: resumes callers waiting for the save chain to go idle
    /// (the background assertion ends only then).
    let instantAutosaveIdleSignal = InstantAutosaveIdleSignal()
    var subtitleVideoExportTask: Task<Void, Never>?
    var subtitleVideoExportSessionID: UUID?
    var whisperProgressiveProtectedRanges: [UUID: RecognitionTimeRange] = [:]
    var whisperProgressiveRecognizingSegmentIDs: Set<UUID> = []
    /// R5 — display-only ids of recognized rows flagged low-confidence, for the
    /// editor's grey/dotted review highlight. Updated alongside `subtitles` (which
    /// is @Published, so the editor re-reads it); never touches the subtitle model.
    var whisperLowConfidenceSegmentIDs: Set<UUID> = []
    var pendingWhisperProgressiveSnapshot: (
        packet: WhisperRecognitionProgressiveSnapshotPacket,
        sourceLabel: String
    )?
    var latestWhisperProgressiveSnapshot: (
        packet: WhisperRecognitionProgressiveSnapshotPacket,
        sourceLabel: String
    )?
    var pendingSpeechAutoCaptionReplacement: (
        segments: [SubtitleSegment],
        sourceLabel: String,
        provenances: [SpeechAnalysisProvenance]
    )?
    var whisperProgressiveProofTask: Task<Void, Never>?
    var whisperDeviceProofTask: Task<Void, Never>?
    let wordCorrectionPriorityOwnerID = UUID()
    var whisperUserRecognitionTask: Task<Void, Never>? {
        didSet { WordCorrectionAppleReviewRuntime.notePriorityWork(whisperUserRecognitionTask != nil,
            owner: wordCorrectionPriorityOwnerID, kind: "recognition") }
    }
    var whisperRecognitionRequestID: UUID?
    /// Owner 2026-11-30 20:02: the plan of the Auto Caption run in flight. It
    /// lets a failed engine announce and continue on the other engine exactly
    /// once per run, and is cleared when the run ends.
    var sttEngineRunPlan: STTEngineRunPlan?
    var sttEngineFallbackStarted = false
    var sttEngineNotice: STTEngineNotice?
    var sttEngineConsentRequest: STTEngineConsentRequest?
    var sttEngineConsentContinuation: CheckedContinuation<Bool, Never>?
    var autoCaptionContinuedAnalysisLease: ContinuedAnalysisTaskLease?
    var videoExportContinuedAnalysisLease: ContinuedAnalysisTaskLease?
    var pendingVideoExportResumeAction: (@MainActor () -> Void)?
    let analysisResumeCoordinator = AnalysisResumeCoordinator()
    var whisperModelDownloadTask: Task<Void, Never>?
    var whisperModelDownloadModelID: WhisperRecognitionModelID?
    var whisperModelDownloadRequestID: UUID?
    var whisperModelDownloadProgressTask: Task<Void, Never>?
    var whisperModelDownloadProgressRequestID: UUID?
    var whisperModelPrewarmTask: Task<WhisperKitRecognitionPreparationResult?, Never>?
    var whisperModelPrewarmModelID: WhisperRecognitionModelID?
    var whisperModelPrewarmModelPath: String?
    /// A recognition run is waiting on the passive prewarm task. The task then
    /// stops waiting for its optional-work gates: the load is no longer
    /// optional once the user asked for subtitles (STT3PC1206).
    var whisperModelPrewarmRecognitionDemand = false
    var whisperMenuLaunchHydrationTask: Task<Void, Never>?
    /// A saved global selection cannot be checked against installed models
    /// until the launch disk scan has returned, even when that scan is empty.
    var whisperMenuSavedSelectionAwaitingModelRestore = false
    /// Set once the user picks a model row themselves. Launch hydration may
    /// complete the unresolved launch default with a model it finds on disk,
    /// but it must never overwrite a pick the user already made.
    var whisperMenuUserChoseModelExplicitly = false
    var whisperMenuModelURLsByID: [WhisperRecognitionModelID: URL] = [:]
    var whisperMenuLastRecognitionPrepareProofFields: [String: AutomationLogValue] = [:]
    var whisperProgressivePlaceholderSegmentIDs: Set<UUID> = []
    var whisperProgressiveRecognitionDuration: TimeInterval?
    var whisperProgressiveRecognitionStartUptime: TimeInterval?
    var whisperProgressivePlaceholderInstalledUptime: TimeInterval?
    var whisperProgressiveLatestRuntimeMetricFields: [String: AutomationLogValue] = [:]
    var whisperProgressiveLatestVADMetricFields: [String: AutomationLogValue] = [:]
    var whisperProgressiveInteractiveEditActiveUntilUptime: TimeInterval?
    let whisperRecognitionRuntime = WhisperKitRecognitionRuntime()
    let whisperSTT2CandidatePrewarmRuntime = WhisperKitRecognitionRuntime()
    let appleSpeechTranscriberRecognitionRuntime = AppleSpeechTranscriberRecognitionRuntime()
    /// FNR1207A01: opt-in cloud recognition. State and rules live in
    /// `CartesiaInkRunGate`; the view model only shows the prompt.
    let cartesiaInkRunGate = CartesiaInkRunGate()
    /// CTR1208A03: optional on-device Cohere engine. Choice, readiness and
    /// the armed run live in `CohereTranscribeRunGate`.
    let cohereTranscribeRunGate = CohereTranscribeRunGate()
    /// STTUNI1213: the run token of a tab-only Auto Caption start whose STT1
    /// pick is a Cohere or cloud model. The engine gates bind an armed run to
    /// it the way they bind to the combined run's generation; it is cleared
    /// as that start reads it.
    var tabOnlySTTEngineRunGenerationID: UUID?
    @Published var cartesiaInkSendPrompt: CartesiaInkSendPrompt?

    init(
        previewMode: Bool = false,
        batchCaptionQueueWorker: Bool = false,
        subtitleStyleSettings: SubtitleStyleSettings = .desktopDefault,
        editorInterfaceSettings: EditorInterfaceSettings? = nil,
        waveformLoader: @escaping @MainActor @Sendable (WaveformAsyncLoadRequest) -> Task<WaveformAsyncLoadResult, Never> = WaveformAsyncLoader.load,
        waveformAssetLoader: @escaping @MainActor @Sendable (WaveformAsyncAssetLoadRequest) -> Task<WaveformAsyncLoadResult, Never> = WaveformAsyncLoader.load,
        waveformAssetCachedPreviewLoader: @escaping @MainActor @Sendable (WaveformAsyncAssetLoadRequest) -> Task<WaveformAsyncLoadResult?, Never> = WaveformAsyncLoader.cachedPreview,
        speechRegionLoader: @escaping @MainActor @Sendable (WaveformSpeechRegionLoadRequest) -> Task<WaveformSpeechRegionLoadResult, Never> = WaveformSpeechRegionAsyncLoader.load,
        speechRegionAssetLoader: @escaping @MainActor @Sendable (WaveformSpeechRegionAssetLoadRequest) -> Task<WaveformSpeechRegionLoadResult, Never> = WaveformSpeechRegionAsyncLoader.load,
        waveformSpeechRegionCombinedAssetLoader: @escaping @MainActor @Sendable (WaveformSpeechRegionCombinedAssetLoadRequest) -> Task<WaveformSpeechRegionCombinedLoadResult, Never> = WaveformSpeechRegionCombinedAsyncLoader.load,
        photoLibraryVideoProjectLoader: @escaping @MainActor @Sendable (String) async throws -> PhotoLibraryVideoPlaybackAsset = { identifier in
            try await PhotoLibraryVideoPlaybackPipeline.load(localIdentifier: identifier)
        },
        photoLibraryAccessOutcomeProvider: @escaping @MainActor @Sendable () -> PhotoLibraryAccessOutcome = ContentViewModel.currentPhotoLibraryAccessOutcome,
        validatedFrameSidecarOpenResolver: @escaping @Sendable (URL) -> ValidatedFrameSidecarOpenResolution = {
            ContentViewModel.resolveFinalierOpenPlan(url: $0)
        },
        playbackResourceSampler: @escaping @MainActor @Sendable () -> PlaybackResourceSample = PlaybackResourceSampler.sample,
        appEnvironment: AppEnvironment = .current,
        productManager: ProductManager? = nil,
        transcriptStore: TranscriptSnapshotStore? = nil,
        recentProjectStore: RecentProjectStore? = nil,
        localProjectStore: LocalAISSProjectStore? = nil,
        companionFolderAccessStore: CompanionFolderAccessStore? = nil,
        nleSourceAccessStore: NLESourceAccessStore? = nil,
        editorInterfaceSettingsStore: EditorInterfaceSettingsStore? = nil,
        editorInterfaceUserSettingsStore: EditorInterfaceUserSettingsStore? = nil,
        autoCaptionPreferenceDefaults: UserDefaults = .standard,
        subtitleStyleUserSettingsStore: SubtitleStyleUserSettingsStore? = nil,
        subtitleAutosaveBackupStore: SubtitleAutosaveBackupStore = SubtitleAutosaveBackupStore(),
        subtitleAutosaveDebounceInterval: TimeInterval = 0.5,
        voiceSegmentSpeechTranscriber: (any VoiceSegmentSpeechTranscribing)? = nil,
        voiceInputLiveVADCapturer: (any VoiceInputLiveVADCapturing)? = nil,
        automationLogger: @escaping @MainActor (String, [String: AutomationLogValue]) -> Void = { event, fields in
            AutomationLogger.shared.log(event, fields: fields)
        },
        subtitleEditHapticProvider: HapticFeedbackProviding? = nil
    ) {
        self.isBatchCaptionQueueWorker = batchCaptionQueueWorker
        let savedRecognitionSelection = batchCaptionQueueWorker
            ? nil
            : AutoCaptionSettingsStore.loadRecognitionSelectionDefaults(
                defaults: autoCaptionPreferenceDefaults
            )
        if let savedRecognitionSelection {
            self.whisperRecognitionMenuState = WhisperRecognitionMenuState(
                modelSelectionOrder: savedRecognitionSelection.modelSelectionOrder,
                usesFullSTT2Comparison: savedRecognitionSelection.usesFullSTT2Comparison
            )
            self.whisperMenuUserChoseModelExplicitly = true
            self.whisperMenuSavedSelectionAwaitingModelRestore = true
        }
        let resolvedTranscriptStore = transcriptStore ?? TranscriptSnapshotStore()
        let resolvedRecentProjectStore = recentProjectStore ?? RecentProjectStore()
        let resolvedLocalProjectStore = localProjectStore ?? LocalAISSProjectStore()
        let resolvedCompanionFolderAccessStore = companionFolderAccessStore ?? CompanionFolderAccessStore()
        let resolvedNLESourceAccessStore = nleSourceAccessStore ?? NLESourceAccessStore()
        let resolvedEditorInterfaceSettingsStore = editorInterfaceSettingsStore ?? EditorInterfaceSettingsStore()
        let resolvedEditorInterfaceUserSettingsStore = editorInterfaceUserSettingsStore ?? EditorInterfaceUserSettingsStore()
        let resolvedSubtitleStyleUserSettingsStore = subtitleStyleUserSettingsStore ?? SubtitleStyleUserSettingsStore()
        let initialSubtitleStyleSettings = Self.initialSubtitleStyleSettings(
            defaultSettings: subtitleStyleSettings,
            using: resolvedSubtitleStyleUserSettingsStore,
            shouldLoadFromStore: subtitleStyleUserSettingsStore != nil
                || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil
        )
        // HARD RELEASE CONTRACT: admin mode (the in-memory override flipped by a
        // hidden quadrant-tap gesture) was removed wholesale — owner 2026-07-29.
        // There is nothing left to reset here: the internal/dev surface is keyed
        // off the compile-time build channel alone, so an App Store build cannot
        // reach it by any runtime path.
        let resolvedProductManager = productManager ?? ProductManager(appEnvironment: appEnvironment)
        let resolvedSubtitleEditHapticProvider = subtitleEditHapticProvider ?? DefaultHapticFeedbackProvider()
        self.previewMode = previewMode
        self.subtitleEditHapticProvider = resolvedSubtitleEditHapticProvider
        self.subtitles = previewMode ? SubtitleSegment.examples : []
        self.unsavedSubtitleChanges = .empty
        self.savedSubtitleBaseline = SubtitleSavedChangeBaseline(previewMode ? SubtitleSegment.examples : [])
        self.statusMessageStore = EditorStatusMessageStore(
            initialMessage: previewMode ? AppUIStrings.previewStatusMessage : AppUIStrings.defaultStatusMessage
        )
        self.videoState = previewMode ? .preview : .empty
        self.silentVideoState = previewMode ? .preview : .empty
        self.nleTimelineClips = []
        self.timelineFillerState = .empty
        self.nleClipTransitions = []
        self.subtitleTimingPreviewTimelineCache = nil
        self.subtitleTimingPreviewPresentation = nil
        self.subtitleTimingEditPreviewDraft = nil
        self.selectedNLEClipID = nil
        self.nleTimelinePrimaryFPS = FrameClockSync.defaultFPS
        self.videoCanvasDisplaySettings = TaptionFactoryDefaults.current.videoCanvasDisplay
        self.savedNLETimelineClips = []
        self.savedTimelineFillerState = .empty
        self.savedNLEClipTransitions = []
        self.savedNLEClipTransitionDetails = []
        self.savedSelectedNLEClipID = nil
        self.savedNLETimelinePrimaryFPS = FrameClockSync.defaultFPS
        self.savedCutBoundaries = []
        self.savedVideoCanvasDisplaySettings = TaptionFactoryDefaults.current.videoCanvasDisplay
        self.srtExportFilename = SRTExport.defaultFilename(for: nil)
        self.featureAccessSnapshot = resolvedProductManager.featureAccessSnapshot
        self.internalBuildConfiguration = resolvedProductManager.internalBuildConfiguration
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
        if !batchCaptionQueueWorker {
            automationLogger("editor_settings_startup_loaded", [
                "xctest_configuration_present": .bool(
                    ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil),
                "user_defaults_enabled": .bool(shouldLoadEditorInterfaceUserSettings),
                "saved_user_settings_present": .bool(resolvedEditorInterfaceUserSettingsStore.hasSavedSettings),
                "forced_snapshot": .bool(Self.forcedEditorInterfaceSettingsFromEnvironment() != nil),
                "auto_caption_enabled": .bool(initialEditorInterfaceSettings.autoCaptionEnabled),
                "vad_enabled": .bool(initialEditorInterfaceSettings.waveformVADEnabled),
                "vad_preset": .int(initialEditorInterfaceSettings.waveformVADPresetLevel),
                "cut_analysis_enabled": .bool(initialEditorInterfaceSettings.clipAnalysisEnabled)
            ])
        }
        self.keyboardShortcutOverrides = shouldLoadEditorInterfaceUserSettings
            ? resolvedEditorInterfaceUserSettingsStore.loadKeyboardShortcutOverrides()
            : []
        if !batchCaptionQueueWorker {
            EditorAccentThemeRuntime.update(
                theme: initialEditorInterfaceSettings.accentTheme,
                customPalette: initialEditorInterfaceSettings.customTheme
            )
            // `didSet` does not run for the initializer's own assignment, so the
            // launch theme would otherwise never be reported.
            EditorThemeInkDiagnostics.shared.recordThemeApplied(
                theme: initialEditorInterfaceSettings.accentTheme,
                whiteModeEnabled: initialEditorInterfaceSettings.whiteModeEnabled
            )
        }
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
        let initialWaveformLoadState: WaveformLoadState = previewMode
            ? .loaded(
                requestID: Self.previewWaveformRequestID,
                peakCount: Self.previewWaveformPeaks.count,
                cacheLevelCount: initialWaveformCache.levels.count
            )
            : .idle
        self.waveformPresentationStore = WaveformPresentationStore(
            state: WaveformPresentationState(
                peaks: previewMode ? Self.previewWaveformPeaks : [],
                cache: initialWaveformCache,
                loadState: initialWaveformLoadState
            )
        )
        self.waveformSpeechRanges = []
        self.timelineCutBoundaryCandidates = .empty
        self.waveformSpeechRegionLoadState = .idle
        self.waveformSpeechRegionDisplayProgress = 0
        self.isPlayheadSnapped = false
        self.projectReferenceTracks = []
        self.loadedAISSProjectURL = nil
        self.projectEditableFinalTrackURL = nil
        self.voiceInputSpeechSessionState = nil
        self.voiceInputLiveVADSessionState = nil
        self.voiceScriptState = VoiceScriptAuthoringState()
        self.subtitleImportRepairPrompt = nil
        self.subtitleSpeakerSavePrompt = nil
        self.temporaryWorkspaceUsage = .empty
        let forcedRecentProjects = Self.forcedRecentProjectsFromEnvironment()
        // Launch shows Home at once: only rows that open now are published.
        self.recentProjects = forcedRecentProjects.isEmpty
            ? resolvedRecentProjectStore.pruneUnavailableEntries().kept
            : forcedRecentProjects
        self.collectionProjectBrowserEntries = resolvedRecentProjectStore.collectionProjects()
        self.waveformLoader = waveformLoader
        self.waveformAssetLoader = waveformAssetLoader
        self.waveformAssetCachedPreviewLoader = waveformAssetCachedPreviewLoader
        self.speechRegionLoader = speechRegionLoader
        self.speechRegionAssetLoader = speechRegionAssetLoader
        self.waveformSpeechRegionCombinedAssetLoader = waveformSpeechRegionCombinedAssetLoader
        self.photoLibraryVideoProjectLoader = photoLibraryVideoProjectLoader
        self.photoLibraryAccessOutcomeProvider = photoLibraryAccessOutcomeProvider
        self.validatedFrameSidecarOpenResolver = validatedFrameSidecarOpenResolver
        self.playbackResourceSampler = playbackResourceSampler
        self.transcriptStore = resolvedTranscriptStore
        self.recentProjectStore = resolvedRecentProjectStore
        self.localProjectStore = resolvedLocalProjectStore
        self.companionFolderAccessStore = resolvedCompanionFolderAccessStore
        self.nleSourceAccessStore = resolvedNLESourceAccessStore
        self.editorInterfaceSettingsStore = resolvedEditorInterfaceSettingsStore
        self.editorInterfaceUserSettingsStore = resolvedEditorInterfaceUserSettingsStore
        self.autoCaptionPreferenceDefaults = autoCaptionPreferenceDefaults
        self.subtitleStyleUserSettingsStore = resolvedSubtitleStyleUserSettingsStore
        self.subtitleAutosaveBackupStore = subtitleAutosaveBackupStore
        let subtitleAutosaveDebounceOverride = ProcessInfo.processInfo.environment["AISS_FORCE_SUBTITLE_AUTOSAVE_DEBOUNCE_INTERVAL"]
            .flatMap(TimeInterval.init)
        self.subtitleAutosaveDebounceInterval = max(
            0,
            subtitleAutosaveDebounceOverride ?? subtitleAutosaveDebounceInterval
        )
        self.voiceSegmentSpeechTranscriber = voiceSegmentSpeechTranscriber ?? VoiceSegmentSpeechTranscriberFactory.makeFromEnvironment()
        self.voiceInputLiveVADCapturer = voiceInputLiveVADCapturer ?? VoiceInputLiveVADCapturerFactory.makeFromEnvironment()
        self.automationLogger = automationLogger
        self.appEnvironment = appEnvironment
        self.productManager = resolvedProductManager
        if autoCaptionPreferenceDefaults !== UserDefaults.standard {
            // The stored-property initialisers above read `.standard`; a model
            // built on an isolated suite must see only that suite, so nothing a
            // concurrent test writes to `.standard` can leak into this run.
            reloadAutoCaptionPreferences(from: autoCaptionPreferenceDefaults)
        }

        self.progressObserver = NotificationCenter.default.addObserver(
            forName: Notification.Name("WaveformSpeechRegionLoadProgress"),
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self = self else { return }
            guard let userInfo = notification.userInfo,
                  let requestID = userInfo["requestID"] as? UUID,
                  let progress = userInfo["progress"] as? Double else { return }
            Task { @MainActor in
                self.updateSpeechRegionLoadProgress(requestID: requestID, progress: progress)
            }
        }
        self.waveformProgressObserver = NotificationCenter.default.addObserver(
            forName: WaveformAsyncLoadProgressNotification.name,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self = self else { return }
            // Owner: waveform extraction is the "first few dozen seconds of
            // nothing" the user complained about (measured 24.7s). The decode
            // already posts throttled fractions for the waveform panel
            // placeholder; this forwards them to the bottom status log so the
            // wait is explained rather than silent. Cheap and bucketed — see
            // `reportWaveformExtractionProgress`.
            if let userInfo = notification.userInfo,
               userInfo[WaveformAsyncLoadProgressNotification.kindKey] as? String
                == WaveformAsyncLoadProgressNotification.progressFractionKind,
               let fractionRequestID = userInfo[
                WaveformAsyncLoadProgressNotification.requestIDKey
               ] as? UUID,
               let fraction = userInfo[
                WaveformAsyncLoadProgressNotification.fractionKey
               ] as? Double {
                Task { @MainActor in
                    self.reportWaveformExtractionProgress(
                        requestID: fractionRequestID,
                        fraction: fraction
                    )
                }
                return
            }
            guard let userInfo = notification.userInfo,
                  let requestID = userInfo[WaveformAsyncLoadProgressNotification.requestIDKey] as? UUID,
                  let waveform = userInfo[WaveformAsyncLoadProgressNotification.waveformKey] as? WaveformPeakResult,
                  let elapsedMilliseconds = userInfo[
                    WaveformAsyncLoadProgressNotification.elapsedMillisecondsKey
                  ] as? Int else { return }
            let preparedCache = userInfo[
                WaveformAsyncLoadProgressNotification.cacheKey
            ] as? WaveformLowResolutionCache
            Task { @MainActor in
                if userInfo[WaveformAsyncLoadProgressNotification.kindKey] as? String
                    == WaveformAsyncLoadProgressNotification.cachedPreviewKind,
                   let preparedCache {
                    self.applyCachedWaveformPreview(
                        requestID: requestID,
                        waveform: waveform,
                        cache: preparedCache,
                        elapsedMilliseconds: elapsedMilliseconds
                    )
                } else {
                    self.applyWaveformLoadProgress(
                        requestID: requestID,
                        waveform: waveform,
                        preparedCache: preparedCache,
                        elapsedMilliseconds: elapsedMilliseconds
                    )
                }
            }
        }

        invalidateTimelineCache(reason: .cold)
    }

    deinit {
        WordCorrectionAppleReviewRuntime.clearPriorityWork(owner: wordCorrectionPriorityOwnerID)
        mediaOpenPreparationTask?.cancel()
        waveformLoadTask?.cancel()
        waveformCachedPreviewTask?.cancel()
        waveformSpeechRegionCombinedLoadTask?.cancel()
        deferredWaveformStartTask?.cancel()
        metadataLoadTask?.cancel()
        cutBoundaryDetectionTask?.cancel()
        speakerDiarizationTask?.cancel()
        projectOpenLoadSession.task?.cancel()
        subtitleAutosaveTask?.cancel()
        editorSessionExitSaveTask?.cancel()
        subtitleVideoExportTask?.cancel()
        automaticCacheCleanupTask?.cancel()
        whisperUserRecognitionTask?.cancel()
        whisperModelDownloadTask?.cancel()
        whisperModelDownloadProgressTask?.cancel()
        whisperModelPrewarmTask?.cancel()
        whisperProgressiveProofTask?.cancel()
        whisperDeviceProofTask?.cancel()
        let transcodeService = activeAV1TranscodeService
        let webMTranscodeService = activeWebMTranscodeService
        activeAV1TranscodeTask?.cancel()
        previewProxyGenerationTask?.cancel()
        activeAV1TranscodeTask = nil
        activeAV1TranscodeService = nil
        activeWebMTranscodeService = nil
        Task { @MainActor [transcodeService, webMTranscodeService] in
            transcodeService?.cancel()
            webMTranscodeService?.cancel()
            if let outputURL = transcodeService?.activeOutputURL {
                try? FileManager.default.removeItem(at: outputURL)
            }
            if let outputURL = webMTranscodeService?.activeOutputURL {
                try? FileManager.default.removeItem(at: outputURL)
            }
        }
        voiceScriptRecordingExportTask?.cancel()
        voiceInputSpeechInactivityTask?.cancel()
        waveformSpeechRegionSession.loadTask?.cancel()
        waveformSpeechRegionSession.deferredStartTask?.cancel()
        waveformSpeechRegionDisplayProgressTask?.cancel()
        directProjectOpenPlayerPreparationTask?.cancel()
        nleMultisourceCompositionTask?.cancel()
        nleSeekOptimizedPreviewGenerationTask?.cancel()
        nleMultisourceCompositionInFlightRequest = nil
        pendingNLEMultisourcePlaybackGeneration = nil
        pendingNLEMultisourcePlaybackPreservesSelection = false
        pendingNLEMultisourcePlaybackAfterRuntimeReattach = false
        pendingNLEMultisourcePlaybackAfterRuntimeReattachPreservesSelection = false
        nlePhotoLibraryRuntimeReattachmentTask?.cancel()
        nleSecurityScopedSourceURLByKey.values.forEach { $0.stopAccessingSecurityScopedResource() }
        if let progressObserver = progressObserver {
            NotificationCenter.default.removeObserver(progressObserver)
        }
        if let waveformProgressObserver = waveformProgressObserver {
            NotificationCenter.default.removeObserver(waveformProgressObserver)
        }
    }

    private func invalidateTimelineCache(
        defersPlaybackSnapshotDuringActivePlayback: Bool = false,
        reason: TimelineCacheFullRebuildReason
    ) {
        if defersPlaybackSnapshotDuringActivePlayback,
           shouldDeferPlaybackTimelineCacheInvalidation {
            playbackHasDeferredTimelineCacheInvalidation = true
            playbackSyncDiagnostics.deferredTimelineCacheInvalidationCount += 1
            return
        }
        noteTimelineCacheRebuildReason(reason)
        timelineCache = nil
        invalidatePlaybackTimelineSyncState()
    }

    /// Stamps the cause the next full rebuild will report. The first stamp after
    /// a rebuild wins, so a generic follow-up invalidation in the same turn
    /// cannot relabel a seam that already named itself. The subtitles-commit
    /// installer runs AFTER the provisional stamp and knows the exact decline
    /// shape, so it passes `overridesPending: true`.
    func noteTimelineCacheRebuildReason(
        _ reason: TimelineCacheFullRebuildReason,
        overridesPending: Bool = false
    ) {
        guard overridesPending || pendingTimelineCacheRebuildReason == nil else { return }
        pendingTimelineCacheRebuildReason = reason
    }

    /// The splice kept the cache warm, so this commit owes no rebuild.
    func clearPendingTimelineCacheRebuildReason() {
        pendingTimelineCacheRebuildReason = nil
    }

    func invalidateTimelineCachesForProgressiveSubtitlePublish() {
        // The commit-side splice may already have named this turn; a streaming
        // publish nils the cache unconditionally, so it owns the rebuild.
        pendingTimelineCacheRebuildReason = .recognitionStreamingPublish
        timelineCache = nil
        invalidatePlaybackTimelineSyncState()
        invalidatePlayheadSnapCandidateCache(defersDuringActivePlayback: false)
    }

    func invalidateTimelineCachesForClipTransitionDetailsChange() {
        invalidateTimelineCache(
            defersPlaybackSnapshotDuringActivePlayback: true,
            reason: .clipTimelineChanged
        )
        invalidatePlayheadSnapCandidateCache(defersDuringActivePlayback: true)
    }

    private var shouldDeferPlaybackTimelineCacheInvalidation: Bool {
        isPlaying
            && playbackController.isPlaying
            && playbackTimelineCacheSnapshot != nil
            && activeTimelineScrubPreviewFrame == nil
            && timelineDragSession == nil
            && pendingPlaybackSelectionOverride == nil
            && !isSelectedSubtitleLoopPlaybackActive
    }

    private func invalidatePlaybackTimelineSyncState() {
        playbackHasDeferredTimelineCacheInvalidation = false
        playbackTimelineCacheSnapshot = nil
        lastPlaybackActiveSubtitleProjection = nil
        pendingPlaybackSelectionSyncID = nil
        playbackSyncDiagnostics.activeSubtitleProjectionReuseCount = 0
        resetPlaybackActiveSubtitleSyncDiagnostics()
        resetPlaybackBoundarySnapshotDiagnostics()
        resetPlaybackVisualActiveSubtitleState()
    }

    @discardableResult
    func flushDeferredPlaybackTimelineCacheInvalidationIfNeeded(reason: String) -> Bool {
        guard playbackHasDeferredTimelineCacheInvalidation else { return false }
        noteTimelineCacheRebuildReason(.playbackDeferredInvalidationFlush)
        timelineCache = nil
        playbackTimelineCacheSnapshot = nil
        playbackHasDeferredTimelineCacheInvalidation = false
        lastPlaybackActiveSubtitleProjection = nil
        pendingPlaybackSelectionSyncID = nil
        logAutomation(
            "playback_deferred_timeline_cache_invalidation_flushed",
            fields: [
                "reason": .string(reason),
                "current_frame": .int(silentVideoState.currentFrame),
                "c129_deferred_cache_rebuild_count": .int(max(0, playbackSyncDiagnostics.deferredTimelineCacheInvalidationCount)),
                "status": .string("ok")
            ]
        )
        return true
    }

    private var shouldDeferPlayheadSnapCandidateRefresh: Bool {
        isPlaying
            && playbackController.isPlaying
            && activeTimelineScrubPreviewFrame == nil
            && timelineDragSession == nil
            && pendingPlaybackSelectionOverride == nil
            && !isSelectedSubtitleLoopPlaybackActive
    }

    private func invalidatePlayheadSnapCandidateCache(defersDuringActivePlayback: Bool = false) {
        if defersDuringActivePlayback,
           shouldDeferPlayheadSnapCandidateRefresh {
            playbackHasDeferredPlayheadSnapCandidateRefresh = true
            playbackSyncDiagnostics.deferredPlayheadSnapCandidateRefreshCount += 1
            return
        }
        playheadSnapCandidateCache = nil
        playbackHasDeferredPlayheadSnapCandidateRefresh = false
    }

    @discardableResult
    func flushDeferredPlayheadSnapCandidateRefreshIfNeeded(reason: String) -> Bool {
        guard playbackHasDeferredPlayheadSnapCandidateRefresh else { return false }
        playheadSnapCandidateCache = nil
        playbackHasDeferredPlayheadSnapCandidateRefresh = false
        logAutomation(
            "playback_deferred_snap_candidate_refresh_flushed",
            fields: [
                "reason": .string(reason),
                "current_frame": .int(silentVideoState.currentFrame),
                "c129_playback_snap_candidate_refresh_deferred_count": .int(
                    max(0, playbackSyncDiagnostics.deferredPlayheadSnapCandidateRefreshCount)
                ),
                "status": .string("ok")
            ]
        )
        return true
    }

    func resetPlaybackDeferralDiagnostics() {
        playbackSyncDiagnostics.deferredTimelineCacheInvalidationCount = 0
        playbackHasDeferredTimelineCacheInvalidation = false
        playbackSyncDiagnostics.deferredPlayheadSnapCandidateRefreshCount = 0
        playbackHasDeferredPlayheadSnapCandidateRefresh = false
    }

    private func invalidateSubtitleCaches() {
        // Provisional stamp: `installTimelineTimingSpliceAfterCommit` runs next
        // and either clears it (cache kept warm) or overrides it with the exact
        // declined-splice shape.
        invalidateTimelineCache(
            defersPlaybackSnapshotDuringActivePlayback: true,
            reason: .subtitleEditWithoutWarmCache
        )
        invalidatePlayheadSnapCandidateCache(defersDuringActivePlayback: true)
        scriptEditableSegmentsCache = nil
        subtitleIndexByIDCache = nil
        subtitleBoundaryLookupContextCache = nil
    }

    private func advanceSubtitleSourceRevision() {
        subtitleSourceRevision = subtitleSourceRevision == Int.max ? 1 : subtitleSourceRevision + 1
        playbackBoundaryNavigationCache = nil
    }

    /// `@Published` emits before `subtitles` is assigned, while the timeline
    /// splice and editor-row derived caches are installed from this property's
    /// `didSet`. The retained Core Animation subtitle surface therefore receives
    /// the post-cache packet directly; the already-emitted Published transaction
    /// reconciles SwiftUI afterward without a duplicate root invalidation.
    ///
    /// Resolve the post-cache timeline rows and hand them directly to every
    /// mounted retained surface before returning. SwiftUI then reconciles the
    /// same revision as a follow-up instead of being the primary publisher.
    private func publishCommittedSubtitlePresentation(
        revision: Int,
        editScript: TimelineSpliceEditScript,
        timelineSpliceInstalled: Bool,
        presentationReplacementRange: Range<Int>?,
        preparedSnapshot: TimelineSnapshot?,
        sourceIsSortedByStartTimeHint: Bool?
    ) {
        guard subtitleSourceRevision == revision else { return }
        let cache = timelineDerivedState(
            sourceIsSortedByStartTimeHint: sourceIsSortedByStartTimeHint
        )
        let normalizedFPS = canvasVideoState.normalizedFPS
        let mutationID = "subtitle-r\(revision)"
        let snapshot: TimelineSnapshot
        if let preparedSnapshot {
            snapshot = TimelineSnapshot(
                documentVersion: UInt64(max(1, revision)),
                totalFrames: preparedSnapshot.totalFrames,
                fps: preparedSnapshot.fps,
                segments: preparedSnapshot.segments,
                clips: preparedSnapshot.clips
            )
        } else {
            snapshot = TimelineSnapshot(
                documentVersion: UInt64(max(1, revision)),
                totalFrames: cache.timelineTotalFrames,
                fps: normalizedFPS,
                segments: cache.timelinePresentationSegments,
                clips: []
            )
        }
        let drawnSnapshot: TimelineSnapshot?
        let drawnPresentationRevision: Int?
        if preparedSnapshot == nil && nleTimelineDisplay.isCompressed {
            let drawnRevision = drawnTimelineSubtitlePresentationRevision(
                baseRevision: revision,
                hasTimingPreview: false
            )
            drawnPresentationRevision = drawnRevision
            drawnSnapshot = TimelineSnapshot(
                documentVersion: UInt64(bitPattern: Int64(drawnRevision)),
                totalFrames: cache.timelineTotalFrames,
                fps: normalizedFPS,
                segments: timelinePresentationSegmentsOnDrawnTimeline,
                clips: []
            )
        } else {
            drawnSnapshot = nil
            drawnPresentationRevision = nil
        }
        let packet = SubtitleTimelineCommittedPresentationPacket(
            revision: revision,
            mutationID: mutationID,
            mutationKind: editScript.committedPresentationMutationKind,
            presentationReplacementRange: presentationReplacementRange,
            selectedSegmentID: selectedSubtitleID,
            createdUptime: ProcessInfo.processInfo.systemUptime,
            snapshot: snapshot,
            drawnSnapshot: drawnSnapshot,
            drawnPresentationRevision: drawnPresentationRevision
        )
        let publishSummary = committedSubtitlePresentationCoordinator.publish(packet)
        let timelineCacheRevision = cache.signature.sourceFingerprint
        let snapshotDocumentVersion = snapshot.documentVersion
        let timelineSegmentCount = snapshot.segments.count
        let timelineTotalFrames = snapshot.totalFrames
        let selectedSegmentID = selectedSubtitleID
        // AutomationLogger performs encoding and disk I/O on its utility
        // queue. Enqueue in publication order and avoid accumulating MainActor
        // tasks that can wake on a subsequent input frame. The retained-surface
        // coordinator owns detailed consumer timing; this event carries the
        // cross-owner revision and synchronous-visibility contract.
        // Clip reorder can publish a complete transient document once per
        // display refresh. Keep its canonical retained-surface publication
        // synchronous, but emit diagnostics once at drag settle instead of
        // allocating and enqueueing a 120 Hz stream of equivalent log rows.
        if !isNLEClipReorderPreviewSessionActive {
            logAutomation(
                "subtitle_committed_presentation_published",
                fields: [
                    "mutation_id": .string(mutationID),
                    "mutation_kind": .string(packet.mutationKind),
                    "subtitles_revision": .int(revision),
                    "timeline_cache_revision": .int(timelineCacheRevision),
                    "snapshot_document_version": .string(String(snapshotDocumentVersion)),
                    "timeline_segment_count": .int(timelineSegmentCount),
                    "timeline_total_frames": .int(timelineTotalFrames),
                    "selected_segment_id": .string(
                        selectedSegmentID?.uuidString ?? ""
                    ),
                    "timeline_splice_installed": .bool(timelineSpliceInstalled),
                    "mounted_consumer_count": .int(publishSummary.consumerCount),
                    "applied_consumer_count": .int(publishSummary.appliedConsumerCount),
                    "all_mounted_consumers_applied": .bool(
                        publishSummary.allMountedConsumersApplied
                    ),
                    "publication_phase": .string("before_subtitles_did_set_return"),
                    "status": .string(
                        publishSummary.allMountedConsumersApplied
                            ? "presented_synchronously"
                            : "consumer_rejected"
                    )
                ]
            )
        }
    }

    func publishCurrentCommittedSubtitlePresentationForDrawnTimelineChange() {
        publishCommittedSubtitlePresentation(
            revision: subtitleSourceRevision,
            editScript: .unsupported,
            timelineSpliceInstalled: false,
            presentationReplacementRange: nil,
            preparedSnapshot: nil,
            sourceIsSortedByStartTimeHint: nil
        )
    }

    func scriptEditableSegmentIndex(for segmentID: UUID) -> Int? {
        _ = scriptEditableSegments
        return scriptEditableSegmentsCache?.indexByID[segmentID]
    }

    nonisolated static func timelineSourceFingerprint(
        for subtitles: [SubtitleSegment]
    ) -> Int {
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

    /// The last frame a subtitle reaches once the drawn timeline has closed its
    /// holes, or `nil` while nothing is deleted.
    ///
    /// The strip is as long as the picture, and a row inside a hidden clip is not
    /// drawn at all — so the stored extent is the wrong number for it: a subtitle
    /// under a hidden tail clip used to stretch the strip past the footage and
    /// leave trailing empty space. `nil` rather than the stored value when nothing
    /// is deleted keeps every project that never used a delete on exactly the
    /// arithmetic it had.
    func drawnTimelineSubtitlePresentationRevision(
        baseRevision: Int,
        hasTimingPreview: Bool
    ) -> Int {
        guard !hasTimingPreview, nleTimelineDisplay.isCompressed else {
            return baseRevision
        }
        return baseRevision &* 1_000_003 &+ nleTimelineClipsRevision &+ 1
    }

    private func drawnSubtitleExtentFrames(
        for source: [SubtitleSegment],
        sourceFingerprint: Int
    ) -> Int? {
        let display = nleTimelineDisplay
        guard display.isCompressed else { return nil }
        let fps = canvasVideoState.normalizedFPS
        let displayFPS = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        if let cached = drawnSubtitleExtentCache,
           cached.sourceFingerprint == sourceFingerprint,
           cached.clipsRevision == nleTimelineClipsRevision,
           cached.displayFPS == displayFPS,
           cached.canvasFPS == fps {
            return cached.extentFrames
        }
#if DEBUG
        drawnTimelineProjectionCount += 1
#endif
        // An empty result is 0, not nil. nil means "nothing is deleted, use the
        // stored extent"; a projection that removed every row is the opposite
        // case, and falling back there would put the hidden rows' length back.
        let extentFrames = FrameClockSync.maxUpperFrame(
            for: display.projectedSubtitles(source),
            fps: fps
        )
        drawnSubtitleExtentCache = DrawnSubtitleExtentCache(
            sourceFingerprint: sourceFingerprint,
            clipsRevision: nleTimelineClipsRevision,
            displayFPS: displayFPS,
            canvasFPS: fps,
            extentFrames: extentFrames
        )
        return extentFrames
    }

    var quantizationCorrectionFPS: Double? {
        // 삭제 금지: imported subtitle quantization correction must wait until a real
        // timeline fps is known. Falling back to the empty-state 30fps trims tightly
        // spaced captions too early and visibly cuts imported subtitle boundaries.
        guard videoState.totalFrames > 0 else { return nil }
        return videoState.normalizedFPS
    }

    func timelineDerivedState(
        sourceIsSortedByStartTimeHint: Bool? = nil
    ) -> TimelineCache {
        let sourceSubtitles = timelineSourceSubtitles()
        let usesPreviewExamples = subtitles.isEmpty && previewMode
        let normalizedFPS = canvasVideoState.normalizedFPS
        let fpsSignature = Int((FrameClockSync.normalizeFPS(normalizedFPS) * 1_000).rounded())
        let expectedTotalFrames = max(1, canvasVideoState.totalFrames)
        let sourceFingerprint = usesPreviewExamples
            ? Self.timelineSourceFingerprint(for: sourceSubtitles)
            : subtitleSourceRevision
        let drawnSubtitleExtentFrames = drawnSubtitleExtentFrames(
            for: sourceSubtitles,
            sourceFingerprint: sourceFingerprint
        )
        let signature = TimelineCacheSignature(
            sourceFingerprint: sourceFingerprint,
            fpsMilliframe: fpsSignature,
            // Folded into the key rather than added as a fourth field: the drawn
            // extent moves only when the clips move, and a stale key here would
            // leave the strip at the old length after a delete or a restore.
            totalFrames: max(expectedTotalFrames, drawnSubtitleExtentFrames ?? 0)
        )

        if let cached = timelineCache,
           cached.signature == signature {
            return cached
        }

#if DEBUG
        betaDeviceTimelineFullRebuildCount += 1
        let profileRecorder = betaDeviceTimelineBuildProfileRecorder
#else
        let profileRecorder: ((TimelineCacheBuildProfile) -> Void)? = nil
#endif
        // Consume the cause stamped by whichever seam invalidated the cache. A
        // live-but-stale cache means no seam claimed it (fps/document signature
        // moved underneath), which is its own reason.
        let rebuildReason = pendingTimelineCacheRebuildReason
            ?? (timelineCache == nil ? .cold : .signatureMismatch)
        pendingTimelineCacheRebuildReason = nil
        let rebuildStartedAt = ProcessInfo.processInfo.systemUptime
        // A full rebuild is O(subtitle count). It must never land inside a
        // playback tick; when it does, this is the scope that names it in
        // `main_thread_busy_attribution` instead of leaving the pass
        // `unattributed`. Free while the stall probe is disarmed.
        let cache = MainActorStallProbe.measure("timeline_cache_full_rebuild") {
            Self.buildTimelineCache(
                sourceSubtitles: sourceSubtitles,
                signature: signature,
                normalizedFPS: normalizedFPS,
                rawCanvasTotalFrames: canvasVideoState.totalFrames,
                storedVideoTotalFrames: storedVideoEnvelopeTotalFrames,
                quantizationCorrectionFPS: quantizationCorrectionFPS,
                sourceIsSortedByStartTimeHint: sourceIsSortedByStartTimeHint,
                drawnSubtitleExtentFrames: drawnSubtitleExtentFrames,
                profileRecorder: profileRecorder
            )
        }

        timelineCache = cache
        recordTimelineCacheFullRebuild(
            reason: rebuildReason,
            subtitleCount: sourceSubtitles.count,
            rowCount: cache.timelineSubtitles.count,
            elapsedMilliseconds: max(
                0,
                (ProcessInfo.processInfo.systemUptime - rebuildStartedAt) * 1_000
            )
        )
        return cache
    }

    /// `reason=count` pairs in a stable order, so one row carries the whole
    /// trigger distribution of the session (the same shape the editor viewport
    /// index already ships).
    func timelineCacheFullRebuildReasonHistogram() -> String {
        timelineCacheFullRebuildReasonCounts
            .map { "\($0.key.rawValue)=\($0.value)" }
            .sorted()
            .joined(separator: ";")
    }

    private func recordTimelineCacheFullRebuild(
        reason: TimelineCacheFullRebuildReason,
        subtitleCount: Int,
        rowCount: Int,
        elapsedMilliseconds: Double
    ) {
        timelineCacheFullRebuildTotalCount += 1
        timelineCacheFullRebuildReasonCounts[reason, default: 0] += 1
        let now = ProcessInfo.processInfo.systemUptime
        if let lastLoggedAt = lastTimelineCacheFullRebuildLogUptime,
           now - lastLoggedAt < Self.timelineCacheFullRebuildLogMinimumInterval {
            timelineCacheFullRebuildLogSuppressedCount += 1
            return
        }
        let suppressedSinceLastRow = timelineCacheFullRebuildLogSuppressedCount
        lastTimelineCacheFullRebuildLogUptime = now
        timelineCacheFullRebuildLogSuppressedCount = 0
        logAutomation(
            "timeline_cache_full_rebuild",
            fields: [
                "rebuild_reason": .string(reason.rawValue),
                "rebuild_reason_histogram": .string(timelineCacheFullRebuildReasonHistogram()),
                "full_rebuild_total": .int(timelineCacheFullRebuildTotalCount),
                "suppressed_rows_since_last": .int(suppressedSinceLastRow),
                "subtitle_count": .int(subtitleCount),
                "row_count": .int(rowCount),
                "subtitles_revision": .int(subtitleSourceRevision),
                "rebuild_elapsed_ms": .double(elapsedMilliseconds),
                "is_playing": .bool(isPlaying),
                // A rebuild inside a live gesture or playback is the defect this
                // field exists to catch; the 240 Hz budget forbids both.
                "is_interaction_active": .bool(
                    BackgroundAnalysisInteractionGate.shared.isInteractionActive
                ),
                "is_timeline_drag_active": .bool(timelineDragSession != nil),
                "status": .string("ok")
            ]
        )
    }

    /// Full timeline-cache rebuild as a pure function of its inputs. Extracted
    /// from `timelineDerivedState()` unchanged so the timing-splice equivalence
    /// tests can compare a spliced cache against a fresh rebuild without a view
    /// model.
    nonisolated static func buildTimelineCache(
        sourceSubtitles: [SubtitleSegment],
        signature: TimelineCacheSignature,
        normalizedFPS: Double,
        rawCanvasTotalFrames: Int,
        storedVideoTotalFrames: Int? = nil,
        quantizationCorrectionFPS: Double?,
        sourceIsSortedByStartTimeHint: Bool? = nil,
        drawnSubtitleExtentFrames: Int? = nil,
        profileRecorder: ((TimelineCacheBuildProfile) -> Void)? = nil
    ) -> TimelineCache {
        var profiler = TimelineCacheBuildProfiler(enabled: profileRecorder != nil)
        let expectedTotalFrames = max(1, rawCanvasTotalFrames)
        // One exact rational rate is shared by every dense seconds->frame
        // projection below. Resolving it per edge made a 1,000-caption cold
        // cache perform 2,000 identical canonical-rate searches on the main
        // actor before the first interaction-ready frame.
        let frameRate = FrameTimeQuantizer.rate(for: normalizedFPS)
        // One shared order check per cold rebuild; every downstream stage skips
        // its own O(n) re-verification. Correction only trims segment ends, so
        // `correctedSubtitles` preserves the source order and the same hint
        // stays valid for rows/overlap detection below.
        let sourceIsSortedByStartTime: Bool
        if let sourceIsSortedByStartTimeHint {
            sourceIsSortedByStartTime = sourceIsSortedByStartTimeHint
        } else {
            sourceIsSortedByStartTime = profiler.measure(\.sourceOrderCheckMilliseconds) {
                SubtitleTimelineRows.areSortedByStartTime(sourceSubtitles)
            }
        }
        let correctedSubtitles = profiler.measure(\.quantizationCorrectionMilliseconds) {
            quantizationCorrectionFPS.map {
                SubtitleTimelineRows.correctingQuantizationOverlaps(
                    for: sourceSubtitles,
                    fps: $0,
                    assumeSortedByStartTime: sourceIsSortedByStartTime
                )
            } ?? sourceSubtitles
        }
        // Extent projection and the displayed-row frame index intentionally
        // share one traversal. The timeline-extent profile bucket therefore
        // owns both costs; the legacy displayed-frame-index bucket below only
        // records the handoff of the already-built immutable index.
        let (
            displayedFrameRanges,
            timelineTotalFrames,
            timelineDurationFrameTime,
            displayedFrameIndex
        ) = profiler.measure(\.timelineExtentMilliseconds) {
            var frameRanges: [ClosedRange<Int>] = []
            frameRanges.reserveCapacity(correctedSubtitles.count)
            var frameIndexBuilder = FrameClockSegmentIndex.Builder(
                capacity: correctedSubtitles.count
            )
            var maximumSubtitleFrame = 0
            for subtitle in correctedSubtitles {
                let range = FrameClockSync.segmentFrameRange(
                    for: subtitle,
                    rate: frameRate
                )
                frameRanges.append(range)
                frameIndexBuilder.append(
                    segment: subtitle,
                    frameRange: range
                )
                maximumSubtitleFrame = max(
                    maximumSubtitleFrame,
                    range.upperBound
                )
            }
            let totalFrames = max(
                expectedTotalFrames,
                // The drawn extent replaces the stored one rather than flooring it:
                // a row that a delete took away must not lengthen the strip, and
                // one that survives the delete is already inside it.
                drawnSubtitleExtentFrames ?? maximumSubtitleFrame
            )
            return (
                frameRanges,
                totalFrames,
                FrameTimeQuantizer.time(for: totalFrames, rate: frameRate),
                frameIndexBuilder.build(subtitles: correctedSubtitles)
            )
        }
        let projectedRows: SubtitleTimelineRows.ProjectedRows = profiler.measure(\.timelineRowsMilliseconds) {
            if correctedSubtitles.isEmpty && rawCanvasTotalFrames == 0 {
                // 삭제 금지: the empty editor launch state must stay visually empty.
                // Do not synthesize a fake 00:00-00:00.xx silence row before any media/subtitle is loaded.
                return SubtitleTimelineRows.ProjectedRows(
                    rows: [],
                    frameRanges: [],
                    presentationSegments: [],
                    frameIndex: FrameClockSegmentIndex(
                        subtitles: [],
                        frameRanges: []
                    )
                )
            }
            return SubtitleTimelineRows.projectedRows(
                for: correctedSubtitles,
                precomputedFrameRanges: displayedFrameRanges,
                duration: timelineDurationFrameTime,
                fps: normalizedFPS,
                includeLeading: true,
                includeTrailing: true,
                assumeSortedByStartTime: sourceIsSortedByStartTime,
                precomputedFrameRate: frameRate
            )
        }
        let rows = projectedRows.rows
        var overlappingIDs = profiler.measure(\.overlapDetectionMilliseconds) {
            SubtitleTimelineRows.overlappingSegmentIDs(
                for: correctedSubtitles,
                fps: normalizedFPS,
                alreadyCorrectedForQuantization: true,
                assumeSortedByStartTime: sourceIsSortedByStartTime
            )
        }
        let resolvedStoredVideoTotalFrames = storedVideoTotalFrames ?? rawCanvasTotalFrames
        let videoEndTime = FrameTimeQuantizer.time(
            for: max(0, resolvedStoredVideoTotalFrames),
            rate: frameRate
        )
        overlappingIDs.formUnion(
            correctedSubtitles.compactMap { segment in
                segment.start < 0
                    || (resolvedStoredVideoTotalFrames > 0
                        && segment.end > videoEndTime + 0.000_000_1)
                    ? segment.id
                    : nil
            }
        )

        // SOLGAP1127: a loaded video with no captions keeps its whole-timeline
        // gap on the timeline too. Dropping it here left the lane empty and made
        // the editor's "+" a no-op (`convertSilenceSegmentToSubtitle` looks the
        // gap up in these rows). With no media and no captions `rows` is
        // already empty (early return above), so the home screen stays empty.
        let timelineSubtitles = rows
        let displayedSubtitleFrameIndex = profiler.measure(\.displayedFrameIndexMilliseconds) {
            displayedFrameIndex
        }
        // SOLGAP1127: the sole whole-timeline gap is a lane/editor row only.
        // Playback selection and boundaries keep the empty index they had with
        // no captions, so a playback tick never selects or crosses that gap.
        let timelineSubtitleFrameIndex = profiler.measure(\.timelineFrameIndexMilliseconds) {
            correctedSubtitles.isEmpty
                ? FrameClockSegmentIndex(subtitles: [], frameRanges: [])
                : projectedRows.frameIndex
        }
        let cache = profiler.measure(\.cacheAssemblyMilliseconds) {
            TimelineCache(
                signature: signature,
                displayedSubtitles: correctedSubtitles,
                timelineTotalFrames: timelineTotalFrames,
                timelineDurationFrameTime: timelineDurationFrameTime,
                editorSubtitles: rows,
                timelineSubtitles: timelineSubtitles,
                timelinePresentationSegments: timelineSubtitles.isEmpty
                    ? []
                    : projectedRows.presentationSegments,
                displayedSubtitleFrameIndex: displayedSubtitleFrameIndex,
                timelineSubtitleFrameIndex: timelineSubtitleFrameIndex,
                playbackBoundarySnapshot: PlaybackSubtitleSync.PlaybackBoundarySnapshot(
                    frameIndex: timelineSubtitleFrameIndex
                ),
                overlappingSubtitleIDs: overlappingIDs
            )
        }
        if let profile = profiler.finished() {
            profileRecorder?(profile)
        }
        return cache
    }

    var displayedSubtitles: [SubtitleSegment] {
        return timelineDerivedState().displayedSubtitles
    }

    var timelineTotalFrames: Int {
        return timelineDerivedState().timelineTotalFrames
    }

    /// The furthest frame any *stored* thing reaches — the picture as the document
    /// holds it, plus the subtitles at their stored times.
    ///
    /// The strip is drawn now (`timelineTotalFrames` closes the holes, and a row
    /// inside a hidden clip no longer lengthens it), but the time-edit popup works
    /// on stored rows: it opens from the subtitle editor panel, which lists stored
    /// times, and commits stored frames. Bounding that input with a drawn total
    /// would reject a row that sits after a delete. Nothing deleted → the two are
    /// the same number.
    var storedTimelineTotalFrames: Int {
        let fps = canvasVideoState.normalizedFPS
        let storedSubtitleTail = subtitles.map {
            SubtitleTimeEditing.signedFrame(for: $0.end, fps: fps)
        }.max() ?? 0
        let storedClipTotal = nleTimelineClips.reduce(into: 0) {
            $0 = max($0, $1.timelineEndFrame)
        }
        return max(1, videoState.totalFrames, storedClipTotal, storedSubtitleTail)
    }

    /// The video's end frame in the same coordinate space as stored `subtitles`.
    /// When hidden clips compress the drawn timeline, `canvasVideoState.totalFrames`
    /// is the drawn length while `subtitles` remain stored, so out-of-video checks
    /// must compare stored subtitles against the stored video length (`nleTimelineTotalFrames`).
    var storedVideoEnvelopeTotalFrames: Int {
        nleTimelineDisplay.isCompressed
            ? max(canvasVideoState.totalFrames, nleTimelineTotalFrames)
            : canvasVideoState.totalFrames
    }

    var timelineDurationFrameTime: TimeInterval {
        return timelineDerivedState().timelineDurationFrameTime
    }

    var editorSubtitles: [SubtitleSegment] {
        return timelineDerivedState().editorSubtitles
    }

    var editorPanelSubtitles: [SubtitleSegment] {
        return editorPanelSubtitles(using: timelineDerivedState())
    }

    private var cachedEditorPanelSignature: TimelineCacheSignature?
    private var cachedEditorPanelSubtitles: [SubtitleSegment] = []

    func editorPanelSubtitles(using cache: TimelineCache) -> [SubtitleSegment] {
        if nleTimelineDisplay.isCompressed {
            if let preview = subtitleTimingPreviewPresentation {
                let previewRows = preview.projectedSubtitles
                    ?? nleTimelineDisplay.projectedSubtitles(cache.editorSubtitles)
                return prioritizeErrorSegmentsForPanelDisplay(
                    previewRows,
                    overlappingSubtitleIDs: cache.overlappingSubtitleIDs
                )
            }
            if cache.signature == timelineDerivedState().signature {
                let drawnRows = timelineSubtitlesOnDrawnTimeline
                if let cached = drawnTimelineRowsCache?.editorPanelSubtitles {
                    return cached
                }
                let ordered = prioritizeErrorSegmentsForPanelDisplay(
                    drawnRows,
                    overlappingSubtitleIDs: cache.overlappingSubtitleIDs
                )
                drawnTimelineRowsCache?.editorPanelSubtitles = ordered
                return ordered
            }
            return prioritizeErrorSegmentsForPanelDisplay(
                nleTimelineDisplay.projectedSubtitles(cache.editorSubtitles),
                overlappingSubtitleIDs: cache.overlappingSubtitleIDs
            )
        }
        // This is evaluated eagerly inside ContentView.body, so without a memo the
        // full prioritizing sort (O(n log n) + an array copy over all editor rows)
        // re-ran on every unrelated @Published mutation. Memoize on the cache
        // signature — the same canonical key timelineDerivedState() trusts — so
        // equal-signature caches (the common case during scrub/playback) are O(1).
        if let signature = cachedEditorPanelSignature, signature == cache.signature {
            return cachedEditorPanelSubtitles
        }
        let ordered = prioritizeErrorSegmentsForPanelDisplay(
            cache.editorSubtitles,
            overlappingSubtitleIDs: cache.overlappingSubtitleIDs
        )
        cachedEditorPanelSignature = cache.signature
        cachedEditorPanelSubtitles = ordered
        return ordered
    }

    var timelineSubtitles: [SubtitleSegment] {
        return timelineDerivedState().timelineSubtitles
    }

    var displayedSubtitleFrameIndex: FrameClockSegmentIndex {
        return timelineDerivedState().displayedSubtitleFrameIndex
    }

    var timelineSubtitleFrameIndex: FrameClockSegmentIndex {
        return timelineDerivedState().timelineSubtitleFrameIndex
    }

    var overlappingSubtitleIDs: Set<UUID> {
        return timelineDerivedState().overlappingSubtitleIDs
    }

    var editableTimelineTotalFrames: Int {
        max(timelineTotalFrames, videoState.totalFrames, nleTimelineTotalFrames)
    }

    var nleTimelineTotalFrames: Int {
        nleTimelineTotalFramesCache
    }

    /// The drawn timeline: the project's own timeline with deleted footage closed
    /// up over the holes (FEAT-027).
    ///
    /// Two timelines now exist and they must not be confused. `nleTimelineClips`
    /// is the stored one — what the edit engine, the document and undo see, with
    /// a hidden clip still occupying its frames. This is the drawn one — what a
    /// viewer sees, where a hidden clip takes no width and everything after it
    /// moves left. They describe the same film and, until a delete starts
    /// preserving the clip, the same value.
    var nleTrimClock: NLETrimClock { nleTimelineWorkingSet.trimClock }

    var nleTimelineDisplay: NLETimelineDisplay {
        nleTimelineWorkingSet.display
    }

    /// The clips as they are drawn: hidden clips dropped and every later clip
    /// closed up over the hole before it.
    ///
    /// This is a display value. Handing it to the edit engine would show the
    /// engine a timeline with no holes and close the user's deletes for good.
    var nleTimelineDrawnClips: [AISSProjectMappedClip] {
        nleTimelineWorkingSet.drawnClips
    }

    /// The length the editor draws, in frames. Equals
    /// `nleTimelineTotalFrames` while nothing is deleted.
    var nleTimelineDrawnTotalFrames: Int {
        nleTimelineWorkingSet.display.displayFrameCount
    }

    /// Where the hidden clips went, as drawn positions the strip can point at.
    ///
    /// A hidden clip is not in `nleTimelineDrawnClips`, so the strip has nothing
    /// to draw for it and nothing to tap. These markers are the only handle the
    /// editor keeps on one: each is the join a hide collapsed to, carrying the
    /// clips hidden there. Empty while nothing is deleted.
    var nleTimelineHiddenMarkers: [NLETimelineHiddenMarker] {
        nleTimelineWorkingSet.display.hiddenMarkers(in: nleTimelineClips)
    }

    /// The clips the *presented* waveform describes — the drawn ones.
    ///
    /// The waveform lives in the composition's timeline domain. It is either
    /// decoded from the composition asset, or assembled from resident source
    /// peaks by laying each clip out at its timeline position, or decomposed back
    /// into source domains from one of those. All three describe the same film
    /// the composition plays, and since FEAT-027 the composition is built from
    /// the drawn clips. So every one of them has to lay out the drawn clips:
    ///
    /// - the derived assembly (`applyDerivedNLEWaveformFromSourcePeaksIfPossible`)
    /// - the coverage recovery that feeds it (`attemptNLEFullSourceWaveformRecovery`)
    /// - the save-time rebuild when the surface is empty
    ///   (`recoveredProjectBundleWaveformForSaveWhenSurfaceEmpty`)
    /// - the fingerprint that names the peaks (`currentProjectWaveformFingerprint`),
    ///   because a reopen looks up the composition's drawn key
    /// - the whole-source promotion check, which asks whether the presented
    ///   waveform spans a source end to end
    ///
    /// Using the stored clips in any of them puts the hidden clip's audio back on
    /// a timeline that no longer has room for it, and files the result under a
    /// key no reopen asks for.
    ///
    /// Two places deliberately keep the stored clips and are not listed above:
    /// source-domain hydration from the project bundle, because a tombstone's
    /// source peaks are needed the moment it is restored, and the promotion
    /// diagnostics, which describe the project rather than the drawing.
    var nleWaveformTimelineClips: [AISSProjectMappedClip] {
        nleTimelineDrawnClips
    }

    /// The speech marks as they are drawn.
    ///
    /// The waveform is the composition's and the composition is drawn, so a mark
    /// kept at stored time sits under footage that is no longer there the moment
    /// a clip is hidden. Ranges a delete pulls together are merged, because two
    /// touching marks would otherwise draw a seam that no audio has.
    ///
    /// `waveformSpeechRanges` stays stored, and has to: the cut engine, VAD, the
    /// speaker-avatar pass and every clip remap address the document's own
    /// timeline. This is for the places that paint, plus the strip's magnet
    /// snapping — which wants these drawn ranges precisely because the frame it
    /// is snapping is already a drawn frame.
    var waveformSpeechRangesOnDrawnTimeline: [WaveformSpeechRange] {
        nleTimelineDisplay.projectedSpeechRanges(waveformSpeechRanges)
    }

    private var nleTimelineWorkingSet: NLETimelineWorkingSetCache {
        let fps = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        if let cached = nleTimelineWorkingSetCache,
           cached.clipsRevision == nleTimelineClipsRevision,
           cached.fps == fps {
            return cached
        }
        let display = NLETimelineDisplay(clips: nleTimelineClips, fps: fps)
        let workingSet = NLETimelineWorkingSetCache(
            clipsRevision: nleTimelineClipsRevision,
            fps: fps,
            display: display,
            trimClock: display.trimClock(in: nleTimelineClips),
            drawnClips: display.projectedClips(nleTimelineClips)
        )
        nleTimelineWorkingSetCache = workingSet
        return workingSet
    }

    var canvasVideoState: VideoPresentationState {
        previewMode && selectedVideoURL == nil && selectedPhotoLibraryVideoIdentifier == nil ? .preview : videoState
    }

    var isVideoLoaded: Bool {
        return selectedVideoURL != nil
            || selectedPhotoLibraryVideoIdentifier != nil
            || player != nil
            || playbackController.player != nil
            || (
                !nleTimelineClips.isEmpty
                    && max(videoState.totalFrames, nleTimelineTotalFrames) > 0
            )
    }

    var isHomeScreen: Bool {
        !previewMode
            && selectedVideoURL == nil
            && selectedPhotoLibraryVideoIdentifier == nil
            && selectedSrtURL == nil
            && loadedAISSProjectURL == nil
            && projectEditableFinalTrackURL == nil
            && nleTimelineClips.isEmpty
            && player == nil
            && subtitles.isEmpty
            && projectReferenceTracks.isEmpty
            && waveformPeaks.isEmpty
            && waveformLoadState == .idle
            && videoState == .empty
    }

    var activeSubtitleText: String {
        let cache = timelineDerivedState()
        return activeSubtitleText(using: cache, activeSubtitleID: activeSubtitleID(using: cache))
    }

    func activeSubtitleText(using cache: TimelineCache, activeSubtitleID: UUID?) -> String {
        let index = nleTimelineDisplay.isCompressed
            ? displayedSubtitleFrameIndexOnDrawnTimeline
            : cache.displayedSubtitleFrameIndex
        return PlaybackSubtitleSync.activeSubtitleText(
            in: index,
            activeSubtitleID: activeSubtitleID
        )
    }

    var activeSubtitleID: UUID? {
        return activeSubtitleID(using: timelineDerivedState())
    }

    /// Owner (2026-07-29): a silence row highlights exactly like a caption row.
    ///
    /// IMPORTANT!! `displayedSubtitleFrameIndex` is built over the RAW captions
    /// only, so it reports `nil` for interior silences and clamps past-the-end
    /// frames to the last caption. Checking the gap-inclusive index first for
    /// a paused selection or an active gap row prevents a trailing silence
    /// segment from being hijacked by the preceding caption while leaving
    /// non-gap caption lookup unchanged.
    func activeSubtitleID(using cache: TimelineCache) -> UUID? {
        if isPlaying && hasPlaybackVisualActiveSubtitleState {
            return playbackVisualActiveSubtitleID
        }
        let currentFrame = activeTimelineScrubPreviewFrame ?? videoState.currentFrame
        let primaryIndex = nleTimelineDisplay.isCompressed
            ? displayedSubtitleFrameIndexOnDrawnTimeline
            : cache.displayedSubtitleFrameIndex
        let fallbackIndex = nleTimelineDisplay.isCompressed
            ? timelineSubtitleFrameIndexOnDrawnTimeline
            : cache.timelineSubtitleFrameIndex
        if !isPlaying,
           let selectedSubtitleID,
           fallbackIndex.contains(id: selectedSubtitleID) {
            return selectedSubtitleID
        }
        if let gapProjection = PlaybackSubtitleSync.activeSubtitleProjection(
            in: fallbackIndex,
            currentFrame: currentFrame
        ), gapProjection.segment.isGap {
            return gapProjection.id
        }
        if let resolvedID = PlaybackSubtitleSync.resolvedActiveSubtitleID(
            in: primaryIndex,
            currentFrame: currentFrame,
            selectedSubtitleID: selectedSubtitleID,
            isPlaying: isPlaying
        ) {
            return resolvedID
        }
        return PlaybackSubtitleSync.activeSubtitleID(
            in: fallbackIndex,
            currentFrame: currentFrame
        )
    }

    /// The silence the user currently sees highlighted, resolved through the
    /// one shared `SilenceGapPlayheadPolicy` so the `I` alignment can never act
    /// on a different row than the highlight shows.
    func silenceGapAtPlayhead(
        using cache: TimelineCache,
        playheadFrame: Int
    ) -> SilenceGapPlayheadPolicy.Resolution? {
        SilenceGapPlayheadPolicy.resolve(
            projectedRows: cache.timelineSubtitles,
            activeProjection: PlaybackSubtitleSync.activeSubtitleProjection(
                in: cache.timelineSubtitleFrameIndex,
                currentFrame: playheadFrame
            )
        )
    }

    func activeSubtitleSegment(using cache: TimelineCache, activeSubtitleID: UUID?) -> SubtitleSegment? {
        let index = nleTimelineDisplay.isCompressed
            ? displayedSubtitleFrameIndexOnDrawnTimeline
            : cache.displayedSubtitleFrameIndex
        guard let activeID = activeSubtitleID,
              let segment = index.segment(id: activeID),
              !segment.isGap else {
            return nil
        }
        return segment
    }

    var voiceScriptRecordingFormat: VoiceSegmentSpeechRecordingFormat {
        switch editorInterfaceSettings.recordingFormat {
        case .m4a:
            return .m4a
        case .wav:
            return .wav
        }
    }

    var voiceScriptRecordingQuality: VoiceSegmentSpeechRecordingQuality {
        switch editorInterfaceSettings.recordingQuality {
        case .low:
            return .low
        case .standard:
            return .standard
        case .high:
            return .high
        }
    }

    var effectiveVoiceInputLocaleIdentifier: String? {
        editorInterfaceSettings.voiceInputLocaleIdentifier
    }

    var openFileTypes: [UTType] {
        var result: [UTType] = [.movie, .plainText]
        if let webMType = UTType(filenameExtension: "webm") {
            result.append(webMType)
        }
        if let matroskaType = UTType(filenameExtension: "mkv") {
            result.append(matroskaType)
        }
        if let srtType = UTType(filenameExtension: "srt") {
            result.append(srtType)
        }
        // WebVTT subtitles (import-only here; the same format is exported).
        result.append(WebVTTExportDocument.contentType)
        if let webVTTType = UTType(filenameExtension: "vtt") {
            result.append(webVTTType)
        }
        // Third-party Final Cut Pro FCPXML is imported into a NEW project.
        if let fcpxmlType = UTType(filenameExtension: "fcpxml") {
            result.append(fcpxmlType)
        }
        result.append(TaptionFinalierDocumentType.projectPackage)
        return Array(Set(result)).sorted { $0.identifier < $1.identifier }
    }

    var projectFileTypes: [UTType] {
        [.folder, TaptionFinalierDocumentType.projectPackage]
    }

    var companionAccessFileTypes: [UTType] {
        [.folder]
    }

    var srtExportDocument: SRTExportDocument {
        SRTExportDocument(
            content: exportPresentationStore.pendingSRTOutput?.content
                ?? srtExportContent(for: effectiveSRTSaveFormat, appliesTypingEffect: true, appliesEmphasis: true),
            preferredFilename: srtExportFilename
        )
    }

    var webVTTExportDocument: WebVTTExportDocument {
        let corrected = correctedSubtitlesForCurrentFPS()
        return WebVTTExportDocument(
            content: WebVTTFormatter.format(subtitlesApplyingPreparedBilingualTrack(corrected)),
            preferredFilename: webVTTExportFilename
        )
    }

    var activeSRTSaveURL: URL? {
        projectEditableFinalTrackURL ?? selectedSrtURL
    }

    var subtitleEditorFilename: String {
        if let subtitleURL = activeSRTSaveURL {
            return subtitleURL.lastPathComponent
        }
        if let projectURL = loadedAISSProjectURL {
            return projectURL.deletingPathExtension()
                .appendingPathExtension("srt")
                .lastPathComponent
        }
        if let exactLoadedMediaSRTFilename {
            return exactLoadedMediaSRTFilename
        }
        return AppUIStrings.subtitleEditorUntitledFilename
    }

    var exportedSubtitlesForPersistence: [SubtitleSegment] {
        correctedStoredSubtitlesForCurrentFPS()
            .filter { !$0.isGap }
    }

    var subtitleMetadataSidecarSnapshot: SubtitleMetadataSidecar? {
        makeSRTOutput(for: effectiveSRTSaveFormat).metadata
    }

    var hasUnsavedPersistenceMetadataChanges: Bool {
        !unsavedSubtitleChanges.isEmpty
            || hasUnsavedSubtitleStyleChanges
            || hasUnsavedSubtitleTranslationChanges
            || hasUnsavedNLETimelineChanges
            || hasUnsavedCutBoundaryChanges
            || hasUnsavedMarkerChanges
            || hasUnsavedVideoCanvasDisplaySettingsChanges
            || hasUnsavedSubtitleTypingEffectChanges
            || hasUnsavedSubtitleEmphasisChanges
            || decor.hasUnsavedChanges
            || hasUnsavedProjectUserSettingsChanges
    }

    /// Recognition preferences alone do not turn a group preview into a new
    /// individual. Existing individuals still save their complete settings.
    var hasUnsavedQueueIndividualContentChanges: Bool {
        !unsavedSubtitleChanges.isEmpty
            || hasUnsavedSubtitleStyleChanges
            || hasUnsavedSubtitleTranslationChanges
            || nleTimelineClips != savedNLETimelineClips
            || timelineFillerState != savedTimelineFillerState
            || clipLinks != savedClipLinks
            || nleClipTransitions != savedNLEClipTransitions
            || nleClipTransitionDetails != savedNLEClipTransitionDetails
            || FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS) != savedNLETimelinePrimaryFPS
            || hasUnsavedCutBoundaryChanges
            || hasUnsavedMarkerChanges
            || hasUnsavedVideoCanvasDisplaySettingsChanges
            || hasUnsavedSubtitleTypingEffectChanges
            || hasUnsavedSubtitleEmphasisChanges
            || decor.hasUnsavedChanges
    }

    var subtitleVideoExportLoadedVideoWidth: Int? {
        let width = Int(videoState.resolution.width.rounded())
        return width > 0 ? width : nil
    }

    var subtitleVideoExportLoadedVideoHeight: Int? {
        let height = Int(videoState.resolution.height.rounded())
        return height > 0 ? height : nil
    }

    var subtitleVideoExportSourceDisplayName: String? {
        if let selectedVideoURL {
            return selectedVideoURL.lastPathComponent
        }
        let sourceName = videoState.sourceName.trimmingCharacters(in: .whitespacesAndNewlines)
        return sourceName.isEmpty ? nil : sourceName
    }

    var burnedSubtitleVideoExportSource: BurnedSubtitleVideoExportSource? {
        if let override = loadedMediaRuntimeOverrides?.exportSource {
            return override
        }
        guard timelineFillerState.isEmpty else {
            return nil
        }
        // A transition timeline is never byte-identical to the loaded source,
        // even when every clip is a pure split of that source. Wait for the
        // shared composition/export override instead of silently exporting a
        // hard-cut direct file.
        guard nleClipTransitions.isEmpty else {
            return nil
        }
        // rev430: a pure same-source split keeps a single direct-loaded-source
        // identity timeline — no composition override is built, yet it emits
        // byte-identical media, so burned export can still use the ORIGINAL loaded
        // source. A genuine multi-clip timeline (trim/reorder/gap/overlap/multi-source)
        // has no single direct source and must build the composition first.
        if nleTimelineClips.count > 1, !nleTimelineOutputMatchesSingleLoadedSource {
            return nil
        }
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

    var fallbackFinalCutProjectExportVideo: FinalCutProjectExportVideo? {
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
            displayName: subtitleVideoExportSourceDisplayName ?? "FINALiER Video",
            duration: duration,
            fps: fps,
            width: resolvedWidth,
            height: resolvedHeight,
            sourceTimecode: videoState.sourceTimecode
        )
    }

    var projectBrowserEntries: [RecentProjectEntry] {
        var seenNames = Set<String>()
        let individualProjects = localProjectStore.projectFiles().compactMap { project -> RecentProjectEntry? in
            let standardizedURL = project.url.standardizedFileURL
            let filenameKey = standardizedURL.lastPathComponent.lowercased()
            guard seenNames.insert(filenameKey).inserted else { return nil }
            let autosaveContext = SubtitleAutosaveBackupStore.projectContext(for: standardizedURL)
            let temporarySaveAt = (try? subtitleAutosaveBackupStore.backupMetadata(for: autosaveContext))?.savedAt
            let sourceKind: RecentProjectSourceKind = .finalierProject
            // Best-effort linked-video path for the browser card thumbnail.
            // Cached by project path + mtime so this stays off disk on repeat
            // body evaluations; nil (missing/Photos-backed media) falls back to
            // the document icon.
            let mediaDescriptor = ProjectBrowserVideoPathResolver.resolveMediaDescriptor(
                forProjectAt: standardizedURL.path,
                modifiedAt: project.modifiedAt
            )
            return RecentProjectEntry(
                id: standardizedURL.path,
                displayName: standardizedURL.deletingPathExtension().lastPathComponent,
                path: standardizedURL.path,
                bookmarkData: nil,
                lastOpenedAt: project.modifiedAt,
                sourceKind: sourceKind,
                autosaveContext: autosaveContext,
                lastTemporarySaveAt: temporarySaveAt,
                videoPath: mediaDescriptor.videoPath,
                thumbnailFrame: mediaDescriptor.posterFrame,
                photoLibraryVideoIdentifier: mediaDescriptor.photoLibraryIdentifier,
                memo: localProjectStore.projectBrowserMemo(for: standardizedURL)
            )
        }
        let managedPaths = Set(individualProjects.map(\.path))
        return collectionProjectBrowserEntries.filter { !managedPaths.contains($0.path) } + individualProjects
    }

    func presentFilePicker() {
        clearCompanionFolderImportState(resetImportPickerMode: true)
        isImportPickerPresented = true
    }

    func presentProjectBrowser() {
        refreshManagedProjectEntries()
        clearCompanionFolderImportState()
        isImportPickerPresented = false
        isProjectBrowserPresented = true
    }

    func dismissProjectBrowser() {
        isProjectBrowserPresented = false
    }

    func presentProjectFilePicker() {
        clearCompanionFolderImportState()
        isProjectBrowserPresented = false
        projectImportErrorMessage = nil
        importPickerMode = .project
        isImportPickerPresented = true
    }

    func refreshManagedProjectEntries() {
        pruneUnavailableRecentProjects(reason: "project_browser_presented")
        collectionProjectBrowserEntries = recentProjectStore.collectionProjects()
    }

    func registerCollectionProjects(_ entries: [RecentProjectEntry]) {
        recentProjectStore.registerCollectionProjects(entries)
        if let group = entries.first(where: \.isGroupProject) {
            recentProjects = recentProjectStore.recordProject(url: URL(fileURLWithPath: group.path),
                sourceKind: .collectionProject, displayName: group.displayName,
                projectIdentity: group.id, bookmarkData: group.bookmarkData)
        }
        collectionProjectBrowserEntries = recentProjectStore.collectionProjects()
    }

    func deleteProjectBrowserEntry(_ entry: RecentProjectEntry) {
        deleteProjectBrowserEntries([entry])
    }

    func deleteProjectBrowserEntry(_ entry: RecentProjectEntry, trace: ProjectOperationTrace) {
        deleteProjectBrowserEntries([entry], trace: trace)
    }

    func deleteProjectBrowserEntries(_ entries: [RecentProjectEntry], trace: ProjectOperationTrace? = nil) {
        let trace = trace ?? ProjectOperationTrace("project_delete")
        guard projectBrowserDeletionTask == nil else {
            trace.log("delete_admission", "rejected", fields: ["reason": .string("delete_in_progress")])
            return
        }
        let admitted = ProjectBrowserSelectionPolicy.deletionEntries(entries)
        guard !admitted.isEmpty else {
            trace.log("delete_admission", "rejected", fields: ["reason": .string("empty_selection")])
            return
        }
        trace.log("delete_admission", "accepted", fields: ["requested_count": .int(admitted.count)])
        projectBrowserDeletionTask = Task { @MainActor in
            defer { projectBrowserDeletionTask = nil }
            var deleted = 0
            for entry in admitted {
                if await deleteProjectBrowserEntrySerially(entry, trace: trace) { deleted += 1 }
            }
            trace.log("completed", deleted == admitted.count ? "ok" : "partial", fields: [
                "deleted_count": .int(deleted), "failed_count": .int(admitted.count - deleted)
            ])
            // Preserve individual-delete status wording and existing receipts.
            if admitted.count > 1 {
                statusMessage = AppUIStrings.projectsDeletedMessage(
                    deleted: deleted, failed: admitted.count - deleted
                )
            }
            if deleted > 0 { reclaimUnreferencedGeneratedDocuments(reason: "project_delete") }
            logAutomation("project_browser_batch_delete_completed", fields: [
                "requested_count": .int(admitted.count), "deleted_count": .int(deleted),
                "failed_count": .int(admitted.count - deleted),
                "status": .string(deleted == admitted.count ? "ok" : "partial")
            ])
        }
    }

    private func deleteProjectBrowserEntrySerially(_ entry: RecentProjectEntry, trace: ProjectOperationTrace) async -> Bool {
        let identityFields: [String: AutomationLogValue] = [
            "entry_id": .string(entry.id), "collection_identity": .string(entry.collectionIdentity ?? ""),
            "child_id": .string(entry.collectionChildID?.uuidString ?? "")
        ]
        trace.log("resolve_project", fields: identityFields)
        let accessEntry = entry.isCollectionEntry && !entry.isGroupProject
            ? recentProjectStore.collectionProjects().first { $0.isGroupProject && $0.collectionIdentity == entry.collectionIdentity } ?? entry
            : entry
        let access = recentProjectStore.resolvedAccess(for: accessEntry)
        let bookmarkedProjectURL = entry.isCollectionEntry && access.url.lastPathComponent != "collection.json"
            ? access.url.appendingPathComponent("collection.json") : access.url.standardizedFileURL
        let browserProjectURL = entry.isCollectionEntry
            ? BatchCaptionQueueStore.currentAppDocumentsURL(for: bookmarkedProjectURL)
            : bookmarkedProjectURL
        let projectURL: URL
        if entry.isCollectionEntry, let identity = entry.collectionIdentity?.split(separator: ":").last,
           let jobID = UUID(uuidString: String(identity)) {
            projectURL = BatchCaptionQueueStore.collectionDeletionManifest(for: browserProjectURL, expectedID: jobID)
        } else {
            projectURL = browserProjectURL
        }
        defer { access.stopAccessingIfNeeded() }
        guard !rejectMutationOfLockedBackgroundExportProject(at: projectURL) else {
            trace.log("delete_admission", "rejected", fields: identityFields.merging(
                ["reason": .string("background_export_locked")]) { _, value in value })
            return false
        }
        let deletionRoot: URL
        if entry.isGroupProject {
            deletionRoot = projectURL.deletingLastPathComponent()
        } else if let childID = entry.collectionChildID {
            deletionRoot = projectURL.deletingLastPathComponent().appendingPathComponent("children").appendingPathComponent(childID.uuidString)
        } else {
            deletionRoot = recentProjectStore.resolvedURL(for: entry)
        }
        let canonicalRoot = deletionRoot.resolvingSymlinksInPath().standardizedFileURL.path
        if let active = BackgroundBurnedExportCoordinator.shared.activeProjectIdentifier,
           active.hasPrefix("project:") {
            let path = URL(fileURLWithPath: String(active.dropFirst("project:".count))).resolvingSymlinksInPath().standardizedFileURL.path
            if path == canonicalRoot || (entry.isCollectionEntry && path.hasPrefix(canonicalRoot + "/")) {
                statusMessage = AppUIStrings.backgroundBurnedExportProjectLockedMessage
                trace.log("delete_admission", "rejected", fields: identityFields.merging(
                    ["reason": .string("background_export_root_locked")]) { _, value in value })
                return false
            }
        }
        let matchingRecentIDs = recentProjectStore.matchingManagedProjectEntryIDs(for: entry)
        let matchingRecentEntries = (recentProjectStore.load() + recentProjectStore.collectionProjects()).filter {
            matchingRecentIDs.contains($0.id)
        }
        let posterImagePath = HomeProjectPosterStore.readPoster(
            forProjectAt: projectURL.path
        )?.imagePath
        let deletionFields: [String: AutomationLogValue] = [
            "entry_id": .string(entry.isCollectionEntry ? entry.id : ""),
            "collection_identity": .string(entry.collectionIdentity ?? ""),
            "child_id": .string(entry.collectionChildID?.uuidString ?? ""),
            "source_kind": .string(entry.sourceKind.rawValue),
            "used_bookmark": .bool(access.usedBookmark),
            "bookmark_stale": .bool(access.bookmarkWasStale),
            "security_scope_started": .bool(access.didAccessSecurityScope),
            "resolved_checkpoint_bookmark": .bool(projectURL != browserProjectURL),
            "project_exists_before": .bool(FileManager.default.fileExists(atPath: projectURL.path)),
            "matching_recent_count_before": .int(matchingRecentEntries.count)
        ]
        trace.log("resolve_project", "ok", fields: deletionFields)
        logAutomation("project_browser_project_delete_requested", fields: deletionFields)
        do {
            let loadedPath = loadedAISSProjectURL?.resolvingSymlinksInPath().standardizedFileURL.path
            let sessionIdentity = batchCaptionQueueEditorSession?.projectIdentity
            let ownsCollectionSession = entry.collectionIdentity.map { identity in
                entry.isGroupProject ? (sessionIdentity?.hasPrefix(identity + ":child:") == true)
                    : sessionIdentity == identity + ":child:" + (entry.collectionChildID?.uuidString ?? "")
            } ?? false
            if ownsCollectionSession || loadedPath == canonicalRoot
                || (entry.isCollectionEntry && loadedPath?.hasPrefix(canonicalRoot + "/") == true) {
                projectDeletionGeneration = UUID()
                subtitleAutosaveTask?.cancel()
                subtitleAutosaveTask = nil
                batchCaptionQueueEditorSession = nil
                loadedAISSProjectURL = nil
                exitEditorSession()
            }
            let removed: Bool
            if entry.isCollectionEntry {
                guard let identity = entry.collectionIdentity?.split(separator: ":").last,
                      let jobID = UUID(uuidString: String(identity)), let deleteGroupProjectHandler else {
                    throw BatchCaptionQueueError.invalidSnapshot
                }
                removed = try await deleteGroupProjectHandler(projectURL, jobID, entry.collectionChildID, trace)
            } else {
                removed = try localProjectStore.deleteProject(at: projectURL)
            }
            let projectIsMissing = !entry.isCollectionEntry
                && (try? localProjectStore.isProjectMissing(at: projectURL)) == true
            if removed || projectIsMissing {
                if !entry.isCollectionEntry {
                    // A later project reusing this path must not inherit the copy.
                    removeAutosaveBackup(
                        for: SubtitleAutosaveBackupStore.projectContext(for: projectURL),
                        reason: "project_deleted"
                    )
                }
                purgeDeletedProjectFromHome(entry: entry, matchingRecentIDs: matchingRecentIDs,
                    matchingRecentEntries: matchingRecentEntries, posterImagePath: posterImagePath)
            }
            statusMessage = removed || projectIsMissing
                ? AppUIStrings.projectDeletedMessage(projectURL.lastPathComponent)
                : AppUIStrings.projectBrowserDeleteFailedMessage
            logAutomation("project_browser_project_deleted", fields: deletionFields.merging([
                "filename": .string(projectURL.lastPathComponent),
                "removed": .bool(removed), "recent_purged": .bool(removed || projectIsMissing),
                "project_exists_after": .bool(FileManager.default.fileExists(atPath: projectURL.path)),
                "matching_browser_count_after": .int(projectBrowserEntries.filter { matchingRecentIDs.contains($0.id) }.count),
                "status": .string(removed ? "ok" : projectIsMissing ? "missing" : "rejected")
            ], uniquingKeysWith: { _, new in new }))
            trace.log("catalog_delete", removed || projectIsMissing ? "ok" : "rejected", fields: identityFields.merging([
                "removed": .bool(removed), "recent_purged": .bool(removed || projectIsMissing)
            ]) { _, value in value })
            return removed || projectIsMissing
        } catch {
            trace.log("delete_project", "failed", fields: identityFields, error: error)
            // An unavailable external folder is not proof that its group
            // was deleted. Keep its catalog entry so deletion can be retried.
            let projectIsMissing = !entry.isCollectionEntry
                && (try? localProjectStore.isProjectMissing(at: projectURL)) == true
            if projectIsMissing {
                purgeDeletedProjectFromHome(entry: entry, matchingRecentIDs: matchingRecentIDs,
                    matchingRecentEntries: matchingRecentEntries, posterImagePath: posterImagePath)
            }
            statusMessage = AppUIStrings.projectBrowserDeleteFailedMessage
            let failure = error as NSError
            let underlying = failure.userInfo[NSUnderlyingErrorKey] as? NSError
            logAutomation("project_browser_project_delete_failed", fields: deletionFields.merging([
                "filename": .string(projectURL.lastPathComponent),
                "recent_purged": .bool(projectIsMissing), "status": .string("error"),
                "reason": .string(error.localizedDescription),
                "error_domain": .string(failure.domain), "error_code": .int(failure.code),
                "underlying_error_domain": .string(underlying?.domain ?? ""),
                "underlying_error_code": .int(underlying?.code ?? 0),
                "project_exists_after": .bool(FileManager.default.fileExists(atPath: projectURL.path)),
                "matching_browser_count_after": .int(projectBrowserEntries.filter { matchingRecentIDs.contains($0.id) }.count)
            ], uniquingKeysWith: { _, new in new }))
            return false
        }
    }

    private func purgeDeletedProjectFromHome(
        entry: RecentProjectEntry,
        matchingRecentIDs: Set<String>,
        matchingRecentEntries: [RecentProjectEntry],
        posterImagePath: String?
    ) {
        for recentEntry in matchingRecentEntries {
            HomeRecentProjectMetadataResolver.invalidateCachedMetadata(for: recentEntry)
        }
        HomeRecentProjectMetadataResolver.invalidateCachedMetadata(for: entry)
        if let posterImagePath {
            ProjectThumbnailProvider.shared.invalidatePosterImage(at: posterImagePath)
        }
        recentProjects = recentProjectStore.removeDeletedProject(entry, matchingIDs: matchingRecentIDs)
        collectionProjectBrowserEntries = recentProjectStore.collectionProjects()
    }

    /// Owner V1: renames a managed project on disk and drops the now-stale
    /// recents entry. The project browser list recomputes from disk, so posting
    /// a status change is enough to refresh it.
    func renameProjectBrowserEntry(_ entry: RecentProjectEntry, to newName: String) {
        let projectURL = URL(fileURLWithPath: entry.path).standardizedFileURL
        guard !rejectMutationOfLockedBackgroundExportProject(at: projectURL) else { return }
        let trimmedName = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return }
        do {
            guard let newURL = try localProjectStore.renameProject(at: projectURL, to: trimmedName) else {
                statusMessage = AppUIStrings.projectBrowserRenameFailedMessage
                return
            }
            followRenamedLoadedProject(from: projectURL, to: newURL)
            if newURL != projectURL {
                // The recovery copy is keyed by the old path; drop it there.
                removeAutosaveBackup(
                    for: SubtitleAutosaveBackupStore.projectContext(for: projectURL),
                    reason: "project_renamed"
                )
            }
            recentProjects = recentProjectStore.removeProjects(path: entry.path)
            let resolvedName = newURL.deletingPathExtension().lastPathComponent
            statusMessage = AppUIStrings.projectRenamedMessage(resolvedName)
            logAutomation(
                "project_browser_project_renamed",
                fields: [
                    "filename": .string(newURL.lastPathComponent),
                    "status": .string("ok")
                ]
            )
        } catch {
            statusMessage = AppUIStrings.projectBrowserRenameFailedMessage
            logAutomation(
                "project_browser_project_rename_failed",
                fields: [
                    "filename": .string(projectURL.lastPathComponent),
                    "status": .string("error"),
                    "reason": .string(error.localizedDescription)
                ]
            )
        }
    }

    func editProjectBrowserEntry(_ entry: RecentProjectEntry, title: String, memo: String) {
        let projectURL = URL(fileURLWithPath: entry.path).standardizedFileURL
        guard !rejectMutationOfLockedBackgroundExportProject(at: projectURL) else { return }
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return }
        do {
            guard let newURL = try localProjectStore.editProject(
                at: projectURL,
                title: trimmedTitle,
                memo: memo
            ) else {
                statusMessage = AppUIStrings.projectBrowserRenameFailedMessage
                return
            }
            followRenamedLoadedProject(from: projectURL, to: newURL)
            if newURL != projectURL {
                // The recovery copy is keyed by the old path; drop it there.
                removeAutosaveBackup(
                    for: SubtitleAutosaveBackupStore.projectContext(for: projectURL),
                    reason: "project_renamed"
                )
            }
            recentProjects = recentProjectStore.removeProjects(path: entry.path)
            statusMessage = AppUIStrings.projectRenamedMessage(
                newURL.deletingPathExtension().lastPathComponent
            )
        } catch {
            statusMessage = AppUIStrings.projectBrowserRenameFailedMessage
            logAutomation(
                "project_browser_project_edit_failed",
                fields: [
                    "filename": .string(projectURL.lastPathComponent),
                    "status": .string("error"),
                    "reason": .string(error.localizedDescription)
                ]
            )
        }
    }

    /// Identity is `projectID`, so renaming the OPEN project must move the
    /// loaded package URL with it; otherwise the next autosave would mint a
    /// second package (new identity) under the old name.
    private func followRenamedLoadedProject(from oldURL: URL, to newURL: URL) {
        guard let loaded = loadedAISSProjectURL,
              FinalierProjectPaths.canonicalPackageURL(loaded) == FinalierProjectPaths.canonicalPackageURL(oldURL),
              FinalierProjectPaths.canonicalPackageURL(newURL) != FinalierProjectPaths.canonicalPackageURL(oldURL)
        else { return }
        loadedAISSProjectURL = FinalierProjectPaths.canonicalPackageURL(newURL)
    }

    /// Owner V1: duplicates a managed project (bundle + assets) under a new
    /// `<name> copy` name. The browser list recomputes from disk.
    func duplicateProjectBrowserEntry(_ entry: RecentProjectEntry) {
        let projectURL = URL(fileURLWithPath: entry.path).standardizedFileURL
        do {
            guard let newURL = try localProjectStore.duplicateProject(at: projectURL) else {
                statusMessage = AppUIStrings.projectBrowserDuplicateFailedMessage
                return
            }
            let newName = newURL.deletingPathExtension().lastPathComponent
            statusMessage = AppUIStrings.projectDuplicatedMessage(newName)
            logAutomation(
                "project_browser_project_duplicated",
                fields: [
                    "filename": .string(newURL.lastPathComponent),
                    "status": .string("ok")
                ]
            )
        } catch {
            statusMessage = AppUIStrings.projectBrowserDuplicateFailedMessage
            logAutomation(
                "project_browser_project_duplicate_failed",
                fields: [
                    "filename": .string(projectURL.lastPathComponent),
                    "status": .string("error"),
                    "reason": .string(error.localizedDescription)
                ]
            )
        }
    }

    func onAppear() {
        logAutomation("screen_viewed", fields: ["screen": .string("editor")])
        reacquireSelectedFileSecurityScopes()
        reacquireCompanionFolderSecurityScopes()
        let environment = appEnvironment.environment
        preloadLocalFixturesIfNeeded()
        applyForcedModelStorageFixtureIfNeeded(environment: environment)
        // Whisper model hydration (full-directory SHA-256 of every installed
        // model, GB-scale) is moved off the main actor and chained with the
        // editor-ready prewarm below, so launch no longer stalls the first edit
        // gestures. See hydrateWhisperMenuInstalledModelsFromDiskInBackground.
        runWhisperDeviceProofIfRequested(environment: environment)
        runWhisperProgressiveProofIfRequested(environment: environment)
        // KPD-151: a pending plan-request file (Documents/TaptionTests/inbox)
        // overlays the process environment so the beta device test runner can
        // be re-triggered without a Mac. File values win over env values; the
        // editor-ready prewarm sees the same effective environment so a
        // file-triggered run suppresses prewarm exactly like an env-triggered
        // one.
        #if TAPTION_TESTS_APP
        let effectiveLaunchEnvironment = betaDeviceTestEnvironmentApplyingPlanRequestFile(
            processEnvironment: environment
        )
        runBetaDeviceTestIfRequested(environment: effectiveLaunchEnvironment)
        // DEX-171: stage a Help-screenshot scenario (TAPTION_HELP_SHOT=<imageName>).
        // The dedicated test app owns the runner and its launch environment.
        runHelpScreenshotScenarioIfRequested(environment: effectiveLaunchEnvironment)
        #else
        let effectiveLaunchEnvironment = environment
        #endif
        hydrateWhisperMenuInstalledModelsFromDiskInBackground(
            reason: "editor_appear",
            thenPrewarmWith: effectiveLaunchEnvironment
        )
        sweepStaleTemporaryArtifactsOnceAtLaunch(
            environment: effectiveLaunchEnvironment
        )
    }

    /// Reclaims disposable output/cache data during the logo launch window. An
    /// explicitly requested device/test-console run owns its fixtures and skips
    /// this pass; the next normal launch performs it instead.
    private func sweepStaleTemporaryArtifactsOnceAtLaunch(
        environment: [String: String]
    ) {
        guard !hasSweptStaleArtifactsThisLaunch else { return }
        hasSweptStaleArtifactsThisLaunch = true
        guard Self.automaticCacheCleanupAllowed(environment: environment) else { return }
        scheduleAutomaticCacheCleanup(reason: "launch")
    }

    nonisolated static func automaticCacheCleanupAllowed(
        environment: [String: String]
    ) -> Bool {
        let betaRequested = environment["TAPTION_BETA_DEVICE_TEST"] == "1"
            || environment["TAPTION_DEVICE_TEST"] == "1"
        let consoleRequested = !(environment["TAPTION_TEST_CONSOLE_AUTORUN"] ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .isEmpty
        return !betaRequested && !consoleRequested
    }

    func scheduleAutomaticCacheCleanup(reason: String) {
        // A headless queue worker shares the foreground editor's media cache.
        // Its per-item teardown is not a Home transition and must not remove
        // previews that an export or the foreground player is about to read.
        guard !isBatchCaptionQueueWorker, automaticCacheCleanupTask == nil else { return }
        let preservedEncodedMediaURL = selectedVideoURL
        let preservedPreviewProxyURL = activePreviewProxyURL
        let hasActiveExportOrBackgroundTask =
            BackgroundBurnedExportCoordinator.shared.hasActiveJob
            || ContinuedAnalysisTaskCoordinator.shared.isActive
            || isSubtitleVideoExportInProgress
            || videoExportContinuedAnalysisLease != nil
        let downloadCacheCleanupAllowed = ContentViewModel.isModelDownloadCacheReclaimSafe(
            downloadTaskActive: whisperModelDownloadTask != nil,
            phaseDownloading: whisperRecognitionMenuState.phase == .downloading
        )
        // Main-actor lease: a model download cannot begin after this point until
        // the detached reclaim finishes. This closes the check/delete race where
        // a new download could otherwise start after the safety sample.
        isWhisperDownloadCacheReclaimInProgress = downloadCacheCleanupAllowed

        automaticCacheCleanupTask = Task { [weak self] in
            let result = await Task.detached(priority: .background) {
                let temporary = hasActiveExportOrBackgroundTask
                    ? .empty
                    : ((try? TaptionTemporaryWorkspace.clearRecreatableArtifacts()) ?? .empty)
                let managed = (try? TaptionManagedCacheWorkspace.clearRecreatableMediaCaches(
                    preservingEncodedMediaURL: preservedEncodedMediaURL,
                    preservingPreviewProxyURL: preservedPreviewProxyURL
                )) ?? .empty
                let staleTestRuns = TaptionManagedCacheWorkspace.sweepStaleBetaDeviceTestRuns()
                let modelDownloadStaging = downloadCacheCleanupAllowed
                    ? TaptionManagedCacheWorkspace.clearModelDownloadStaging()
                    : TaptionTemporaryWorkspaceUsage.empty
                return (temporary, managed, staleTestRuns, modelDownloadStaging)
            }.value
            guard let self else { return }
            self.automaticCacheCleanupTask = nil
            self.isWhisperDownloadCacheReclaimInProgress = false
            self.logAutomation(
                "automatic_cache_cleanup_completed",
                fields: [
                    "reason": .string(reason),
                    "removed_temporary_file_count": .int(result.0.fileCount),
                    "removed_temporary_byte_count": .int(Int(result.0.byteCount)),
                    "removed_media_cache_file_count": .int(result.1.fileCount),
                    "removed_media_cache_byte_count": .int(Int(result.1.byteCount)),
                    "removed_stale_test_file_count": .int(result.2.fileCount),
                    "removed_stale_test_byte_count": .int(Int(result.2.byteCount)),
                    "removed_model_download_cache_byte_count": .int(
                        Int(result.3.allocatedByteCount)
                    ),
                    "removed_model_download_cache_logical_byte_count": .int(
                        Int(result.3.byteCount)
                    ),
                    "removed_model_download_cache_file_count": .int(result.3.fileCount),
                    "downloaded_models_preserved": .bool(true),
                    "projects_preserved": .bool(true),
                    "status": .string("ok")
                ]
            )
            self.refreshTemporaryWorkspaceUsage()
        }
    }

    /// Every Whisper download path passes through this gate before touching the
    /// shared `.cache` directory. Direct menu actions are rejected while the
    /// lease is held; automatic recognition waits for the bounded reclaim to
    /// finish and then proceeds normally.
    func waitForWhisperDownloadCacheReclaimBeforeDownload() async throws {
        if isWhisperDownloadCacheReclaimInProgress,
           let cleanupTask = automaticCacheCleanupTask {
            await cleanupTask.value
        }
        try Task.checkCancellation()
    }

    func applySpeechAutoCaptionSegments(
        _ segments: [SubtitleSegment],
        sourceLabel: String,
        provenances: [SpeechAnalysisProvenance] = []
    ) {
        if let dragSession = timelineDragSession {
            let replacedPending = pendingSpeechAutoCaptionReplacement != nil
            pendingSpeechAutoCaptionReplacement = (
                segments: segments,
                sourceLabel: sourceLabel,
                provenances: provenances
            )
            statusMessage = AppUIStrings.autoCaptionWaitingForEditMessage
            logAutomation(
                "speech_auto_caption_deferred_for_drag",
                fields: [
                    "source": .string(sourceLabel),
                    "segment_count": .int(segments.count),
                    "active_drag_session": .string(Self.speechAutoCaptionDragSessionName(dragSession)),
                    "replaced_pending_replacement": .bool(replacedPending),
                    "subtitle_count": .int(subtitles.count),
                    "status": .string("deferred")
                ]
            )
            return
        }
        applySpeechAutoCaptionSegmentsImmediately(
            segments,
            sourceLabel: sourceLabel,
            provenances: provenances
        )
    }

    private func applySpeechAutoCaptionSegmentsImmediately(
        _ segments: [SubtitleSegment],
        sourceLabel: String,
        provenances: [SpeechAnalysisProvenance] = [],
        preservingSegmentIDs: Set<UUID> = []
    ) {
        flushAutosaveBackupIfNeeded(reason: SubtitleAutosaveTrigger.importReplace.rawValue)
        let normalizedSegments = Self.normalizedSpeechAutoCaptionSegments(
            segments,
            sourceLabel: sourceLabel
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

        let selectedBefore = selectedSubtitleID
        let protectedSegments = subtitles.filter {
            preservingSegmentIDs.contains($0.id) && !$0.isGap
        }
        let protectedRanges = protectedSegments.map {
            RecognitionTimeRange(start: $0.start, end: $0.end)
        }
        let replacementSegments = protectedRanges.isEmpty
            ? normalizedSegments
            : normalizedSegments.filter { segment in
                !protectedRanges.contains { Self.speechAutoCaptionRangesOverlap(segment, $0) }
            }
        let mergedSegments = SubtitleTimelineRows.renumber(
            (replacementSegments + protectedSegments).sorted { lhs, rhs in
                if lhs.start != rhs.start { return lhs.start < rhs.start }
                if lhs.end != rhs.end { return lhs.end < rhs.end }
                return lhs.id.uuidString < rhs.id.uuidString
            }
        )

        clearSelectedSrtURL()
        subtitles = preanalyzingSpeakerAvatarPerformances(
            in: speakerPreviewSegmentsIfNeeded(
                trimmedSegmentsForAutomationIfNeeded(mergedSegments)
            )
        )
        applyFrameQuantizationOverlapCorrectionIfNeeded(context: "speech_auto_caption")
        projectReferenceTracks = []
        loadedAISSProjectURL = nil
        projectEditableFinalTrackURL = nil
        if let selectedBefore,
           subtitles.contains(where: { $0.id == selectedBefore }) {
            selectedSubtitleID = selectedBefore
        } else {
            selectedSubtitleID = nil
        }
        lastPlaybackActiveSubtitleID = nil
        pendingPlaybackSelectionSyncID = nil
        if preservingSegmentIDs.isEmpty {
            resetSubtitleEditHistory()
            resetSubtitleSaveBaseline()
        } else {
            refreshSubtitleUnsavedChanges()
        }
        transcriptStore.registerProvenances(provenances)
        statusMessage = AppUIStrings.autoCaptionImportedMessage(subtitles.count)
        logAutomation(
            "speech_auto_caption_applied",
            fields: [
                "source": .string(sourceLabel),
                "segment_count": .int(subtitles.count),
                "first_start": .double(subtitles.first?.start ?? 0),
                "last_end": .double(subtitles.last?.end ?? 0),
                "protected_row_count": .int(protectedSegments.count),
                "status": .string("ok")
            ]
        )
    }

    func flushPendingSpeechAutoCaptionSegmentsAfterDrag(
        reason: String,
        preservingSegmentIDs: Set<UUID> = []
    ) {
        guard timelineDragSession == nil,
              let pending = pendingSpeechAutoCaptionReplacement
        else {
            return
        }
        pendingSpeechAutoCaptionReplacement = nil
        logAutomation(
            "speech_auto_caption_deferred_applied",
            fields: [
                "source": .string(pending.sourceLabel),
                "segment_count": .int(pending.segments.count),
                "reason": .string(reason),
                "protected_row_count": .int(preservingSegmentIDs.count),
                "subtitle_count_before_apply": .int(subtitles.count),
                "status": .string("applied")
            ]
        )
        applySpeechAutoCaptionSegmentsImmediately(
            pending.segments,
            sourceLabel: pending.sourceLabel,
            provenances: pending.provenances,
            preservingSegmentIDs: preservingSegmentIDs
        )
    }

    static func changedSubtitleIDs(
        before: [SubtitleSegment],
        after: [SubtitleSegment]
    ) -> Set<UUID> {
        let beforeByID = Dictionary(uniqueKeysWithValues: before.map { ($0.id, $0) })
        return Set(after.compactMap { segment in
            beforeByID[segment.id] == segment ? nil : segment.id
        })
    }

    private static func normalizedSpeechAutoCaptionSegments(
        _ segments: [SubtitleSegment],
        sourceLabel: String
    ) -> [SubtitleSegment] {
        SubtitleTimelineRows.renumber(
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
                        speakerAvatarLinePerformances: segment.speakerAvatarLinePerformances,
                        isGap: false,
                        source: segment.source ?? sourceLabel
                    )
                }
        )
    }

    private static func speechAutoCaptionRangesOverlap(
        _ segment: SubtitleSegment,
        _ range: RecognitionTimeRange
    ) -> Bool {
        segment.end > range.start && segment.start < range.end
    }

    private static func speechAutoCaptionDragSessionName(_ session: TimelineDragSession) -> String {
        switch session {
        case .boundary:
            return "boundary"
        case .segmentMove:
            return "segment_move"
        case .selectionMove:
            return "selection_move"
        }
    }

    private var modelDownloadCacheReclaimIsSafe: Bool {
        Self.isModelDownloadCacheReclaimSafe(
            downloadTaskActive: whisperModelDownloadTask != nil,
            phaseDownloading: whisperRecognitionMenuState.phase == .downloading
        )
    }

    private var e5rtCacheReclaimIsSafe: Bool {
        modelDownloadCacheReclaimIsSafe
            && whisperUserRecognitionTask == nil
            && whisperDeviceProofTask == nil
            && whisperProgressiveProofTask == nil
            && whisperModelPrewarmTask == nil
            && whisperMenuLaunchHydrationTask == nil
    }

    private var generatedDocumentWorkActive: Bool {
        cutBoundaryDetectionTask != nil || whisperUserRecognitionTask != nil
            || sourceSubtitleRecognitionTask != nil || combinedAutoCaptionMenuRunTask != nil
            || waveformLoadTask != nil || waveformSpeechRegionCombinedLoadTask != nil
            || speakerDiarizationTask != nil || subtitleVideoExportTask != nil
            || audioEnhancementSessionOwner.task != nil || activeAV1TranscodeTask != nil
            || explicitProjectSaveTask != nil || editorSessionExitSaveTask != nil
            || taptionProjectExportTask != nil || mediaOpenPreparationTask != nil
            || subtitleAutosaveBackupWriteTask != nil
            || whisperDeviceProofTask != nil || whisperProgressiveProofTask != nil
            || BackgroundBurnedExportCoordinator.shared.activeProjectIdentifier != nil
            || BackgroundBurnedExportCoordinator.shared.isPreparingSnapshot
    }

    private func generatedDocumentContext(ignoreProjectDeletion: Bool = false) -> (
        preserved: [URL], projects: [URL], active: Bool, accesses: [ResolvedRecentProjectAccess]
    ) {
        let entries = recentProjectStore.load() + recentProjectStore.collectionProjects()
        let accesses = entries.map { recentProjectStore.resolvedAccess(for: $0) }
        // A media-session SRT is not a collection manifest. Only native/group
        // entries belong in the project read set; media URLs still pin files.
        let nativeProjects = zip(entries, accesses).compactMap { entry, access -> URL? in
            guard entry.sourceKind == .finalierProject || entry.isCollectionEntry else { return nil }
            return entry.isCollectionEntry && access.url.lastPathComponent != "collection.json"
                ? access.url.appendingPathComponent("collection.json") : access.url
        }
        let preserved = [selectedVideoURL, loadedAISSProjectURL,
            audioEnhancementSessionOwner.sourceMediaURL,
            audioEnhancementSessionOwner.photoLibrarySourceAudioURL].compactMap { $0 }
            + nleTimelineClips.compactMap(\.sourceURL)
            + entries.compactMap(\.videoPath).map { URL(fileURLWithPath: $0) }
            + accesses.map(\.url)
        return (preserved, nativeProjects + [loadedAISSProjectURL].compactMap { $0 },
            generatedDocumentWorkActive || (!ignoreProjectDeletion && projectBrowserDeletionTask != nil), accesses)
    }

    @discardableResult
    private func reclaimUnreferencedGeneratedDocuments(reason: String) -> TaptionGeneratedDocumentStore.CleanupResult {
        let context = generatedDocumentContext(ignoreProjectDeletion: reason == "project_delete")
        defer { context.accesses.forEach { $0.stopAccessingIfNeeded() } }
        do {
            let result = try TaptionGeneratedDocumentStore().clear(preserving: context.preserved,
                projectURLs: context.projects, workActive: context.active)
            let removed = result.removed
            logAutomation("generated_document_cleanup_completed", fields: [
                "reason": .string(reason), "removed_file_count": .int(removed.fileCount),
                "removed_byte_count": .int(Int(removed.byteCount)),
                "removed_allocated_byte_count": .int(Int(removed.allocatedByteCount)),
                "active_work_deferred": .bool(context.active), "failed_file_count": .int(result.failedFileCount),
                "status": .string(result.failedFileCount == 0 ? "ok" : "partial")
            ])
            return result
        } catch {
            logAutomation("generated_document_cleanup_deferred", fields: [
                "reason": .string(reason), "error_domain": .string((error as NSError).domain),
                "error_code": .int((error as NSError).code), "status": .string("reference_or_ownership_unknown")
            ])
            return .init(removed: .empty, failedFileCount: 1)
        }
    }

    func refreshTemporaryWorkspaceUsage() {
        // The usage scan walks every temp/cache file (~128 ms on iPad with a
        // test workspace). Settings presents at once with the last value and
        // the fresh total replaces it when the off-main scan finishes.
        let includesE5RT = e5rtCacheReclaimIsSafe
        let includesModelDownloadStaging = modelDownloadCacheReclaimIsSafe
        let documentContext = generatedDocumentContext()
        temporaryWorkspaceUsageRefreshTask?.cancel()
        temporaryWorkspaceUsageRefreshTask = Task { @MainActor [weak self] in
            defer { documentContext.accesses.forEach { $0.stopAccessingIfNeeded() } }
            let scanned = await Task.detached(priority: .userInitiated) {
                (
                    TaptionTemporaryWorkspace.usage(),
                    TaptionManagedCacheWorkspace.usage(
                        includesE5RTInReclaimableByteCount: includesE5RT,
                        includesModelDownloadStagingInReclaimableByteCount:
                        includesModelDownloadStaging
                    ).adding((try? TaptionGeneratedDocumentStore().usage(
                        preserving: documentContext.preserved, projectURLs: documentContext.projects,
                        workActive: documentContext.active)) ?? .empty)
                )
            }.value
            guard let self, !Task.isCancelled else { return }
            self.temporaryWorkspaceUsageRefreshTask = nil
            self.applyTemporaryWorkspaceUsage(scanned.0.adding(scanned.1))
        }
    }

    private func applyTemporaryWorkspaceUsage(_ usage: TaptionTemporaryWorkspaceUsage) {
        temporaryWorkspaceUsage = usage
        logAutomation(
            "temporary_workspace_usage_refreshed",
            fields: [
                "logical_byte_count": .int(Int(temporaryWorkspaceUsage.byteCount)),
                "byte_count": .int(Int(temporaryWorkspaceUsage.byteCount)),
                "allocated_byte_count": .int(Int(temporaryWorkspaceUsage.allocatedByteCount)),
                "reclaimable_byte_count": .int(Int(temporaryWorkspaceUsage.reclaimableByteCount)),
                "file_count": .int(temporaryWorkspaceUsage.fileCount),
                "e5rt_purge_deferred": .bool(temporaryWorkspaceUsage.e5rtPurgeDeferred),
                "status": .string("ok")
            ]
        )
    }

    /// Re-reads the Auto Caption menu preferences from `defaults`. Called once
    /// from `init` when an isolated `UserDefaults` suite was injected.
    private func reloadAutoCaptionPreferences(from defaults: UserDefaults) {
        clipAnalysisPrecisionStep = ClipAnalysisSettingsStore.loadPrecisionStep(defaults: defaults)
        autoCutBoundaryDuringVADEnabled = ClipAnalysisSettingsStore.loadAutoCutEnabled(defaults: defaults)
        silenceCutSplitEnabled = ClipAnalysisSettingsStore.loadSilenceCutSplitEnabled(defaults: defaults)
        silenceCutAutoDeleteEnabled = ClipAnalysisSettingsStore.loadSilenceCutAutoDeleteEnabled(defaults: defaults)
        silenceCutMinimumSeconds = ClipAnalysisSettingsStore.loadSilenceCutMinimumSeconds(defaults: defaults)
        silenceCutSpeechGuardSeconds = ClipAnalysisSettingsStore.loadSilenceCutSpeechGuardSeconds(defaults: defaults)
        subtitleAutoSnapToCutEnabled = ClipAnalysisSettingsStore.loadSubtitleAutoSnapEnabled(defaults: defaults)
        autoCaptionAlignsCutsAndGapsOnStart = AutoCaptionSettingsStore.loadCutGapAlignmentEnabled(defaults: defaults)
        subtitleTranslationState = AutoCaptionSettingsStore.loadTranslationDefaults(defaults: defaults)
        savedSubtitleTranslationState = subtitleTranslationState
    }

    /// `temporaryWorkspaceBaseDirectoryURL` scopes the temporary-workspace clear
    /// (and its usage readback) to a private root; tests pass a per-test
    /// directory so the shared workspace, its automation log and queue export
    /// staging stay untouched. Production passes nil (the real workspace).
    func clearTemporaryWorkspace(
        additionalWorkActive: @MainActor () -> Bool = { false },
        temporaryWorkspaceBaseDirectoryURL: URL? = nil
    ) async {
        guard !additionalWorkActive(), !generatedDocumentWorkActive, projectBrowserDeletionTask == nil else {
            statusMessage = AppUIStrings.temporaryStorageActiveWorkMessage
            return
        }
        if temporaryWorkspaceBaseDirectoryURL == nil {
            AutomationLogger.shared.resetSilently()
            InteractionDiagnosticsLogger.shared.discardBufferedRecords()
        }
        previewProxyGenerationTask?.cancel()
        previewProxyGenerationTask = nil
        nleSeekOptimizedPreviewGenerationTask?.cancel()
        nleSeekOptimizedPreviewGenerationTask = nil
        let cancelledPrewarmTask = requestCancelWhisperMenuModelPrewarm(
            reason: "temporary_workspace_clear"
        )
        if let cancelledPrewarmTask {
            statusMessage = AppUIStrings.temporaryStorageStoppingModelPreparation
            _ = await cancelledPrewarmTask.value
        }
        // Recheck after the cancellation await; a new analysis/export could
        // have been admitted while model preparation was winding down.
        guard !additionalWorkActive(), !generatedDocumentWorkActive, projectBrowserDeletionTask == nil else {
            statusMessage = AppUIStrings.temporaryStorageActiveWorkMessage
            return
        }
        temporaryWorkspaceUsageRefreshTask?.cancel()
        temporaryWorkspaceUsageRefreshTask = nil
        let generatedDocumentCleanup = reclaimUnreferencedGeneratedDocuments(reason: "clear_cache")
        let removedGeneratedDocuments = generatedDocumentCleanup.removed
        var clearErrorCount = generatedDocumentCleanup.failedFileCount
        let removedUsage: TaptionTemporaryWorkspaceUsage
        do {
            removedUsage = try TaptionTemporaryWorkspace.clear(
                baseDirectoryURL: temporaryWorkspaceBaseDirectoryURL
            )
        } catch {
            clearErrorCount += 1
            removedUsage = .empty
        }
        // KPD-220: also reclaim redundant Whisper model download staging
        // (`.cache/huggingface/download`), which the temp-workspace clear did
        // NOT cover and which can hold GBs after model installs.
        // DEX-204: fail closed while a model download is in flight — the staging
        // tree being reclaimed IS the active download's working set, so deleting
        // it mid-download would corrupt/fail the install. Defer instead.
        let modelDownloadInFlight = !ContentViewModel.isModelDownloadCacheReclaimSafe(
            downloadTaskActive: whisperModelDownloadTask != nil,
            phaseDownloading: whisperRecognitionMenuState.phase == .downloading
        )
        let removedModelDownloadStaging = modelDownloadInFlight
            ? TaptionTemporaryWorkspaceUsage.empty
            : TaptionManagedCacheWorkspace.clearModelDownloadStaging()
        var e5rtReclaimSafe = e5rtCacheReclaimIsSafe
        if e5rtReclaimSafe {
            await whisperRecognitionRuntime.clearCachedModel(at: nil)
            await whisperSTT2CandidatePrewarmRuntime.clearCachedModel(at: nil)
            e5rtReclaimSafe = e5rtCacheReclaimIsSafe
        }
        let removedManagedCacheUsage: TaptionTemporaryWorkspaceUsage
        do {
            removedManagedCacheUsage = try TaptionManagedCacheWorkspace.clear(
                includesE5RT: e5rtReclaimSafe,
                preservingEncodedMediaURL: selectedVideoURL,
                preservingPreviewProxyURL: activePreviewProxyURL
            )
        } catch {
            clearErrorCount += 1
            removedManagedCacheUsage = .empty
        }
        let e5rtCacheURL = TaptionManagedCacheWorkspace.e5rtCacheDirectory()
        if FileManager.default.fileExists(atPath: e5rtCacheURL.path) {
            do {
                try TaptionManagedCacheWorkspace.requestDeferredE5RTPurge()
            } catch {
                clearErrorCount += 1
            }
        }
        if modelDownloadInFlight {
            logAutomation(
                "whisper_download_cache_reclaim_deferred",
                fields: [
                    "reason": .string("model_download_in_flight"),
                    "status": .string("skipped")
                ]
            )
        }
        let documentContext = generatedDocumentContext()
        defer { documentContext.accesses.forEach { $0.stopAccessingIfNeeded() } }
        temporaryWorkspaceUsage = TaptionTemporaryWorkspace.usage(
            baseDirectoryURL: temporaryWorkspaceBaseDirectoryURL
        )
            .adding(TaptionManagedCacheWorkspace.usage(
                includesE5RTInReclaimableByteCount: e5rtReclaimSafe,
                includesModelDownloadStagingInReclaimableByteCount:
                    !modelDownloadInFlight
            )).adding((try? TaptionGeneratedDocumentStore().usage(
                preserving: documentContext.preserved, projectURLs: documentContext.projects,
                workActive: documentContext.active)) ?? .empty)
        let totalReclaimedBytes = removedUsage.allocatedByteCount
            + removedManagedCacheUsage.allocatedByteCount
            + removedModelDownloadStaging.allocatedByteCount
            + removedGeneratedDocuments.allocatedByteCount
        let reclaimedFileCount = removedUsage.fileCount
            + removedManagedCacheUsage.fileCount
            + removedModelDownloadStaging.fileCount
            + removedGeneratedDocuments.fileCount
        let reclaimedBytesText = ByteCountFormatter.string(
            fromByteCount: totalReclaimedBytes,
            countStyle: .file
        )
        let clearedReclaimableFiles = temporaryWorkspaceUsage.reclaimableByteCount == 0
            && !temporaryWorkspaceUsage.e5rtPurgeDeferred && clearErrorCount == 0
        if clearedReclaimableFiles {
            statusMessage = AppUIStrings.temporaryStorageClearedMessage(
                bytes: reclaimedBytesText,
                fileCount: reclaimedFileCount
            )
        } else {
            statusMessage = AppUIStrings.temporaryStoragePartiallyClearedMessage(
                bytes: reclaimedBytesText,
                fileCount: reclaimedFileCount,
                remainingBytes: ByteCountFormatter.string(
                    fromByteCount: temporaryWorkspaceUsage.reclaimableByteCount,
                    countStyle: .file
                )
            )
        }
        logAutomation(
            "temporary_workspace_cleared",
            fields: [
                "removed_logical_byte_count": .int(Int(removedUsage.byteCount)),
                "removed_byte_count": .int(Int(removedUsage.byteCount)),
                "removed_allocated_byte_count": .int(Int(removedUsage.allocatedByteCount)),
                "removed_file_count": .int(removedUsage.fileCount),
                "removed_generated_document_file_count": .int(removedGeneratedDocuments.fileCount),
                "removed_generated_document_byte_count": .int(Int(removedGeneratedDocuments.byteCount)),
                "removed_managed_cache_logical_byte_count": .int(Int(removedManagedCacheUsage.byteCount)),
                "removed_managed_cache_byte_count": .int(Int(removedManagedCacheUsage.byteCount)),
                "removed_managed_cache_allocated_byte_count": .int(Int(removedManagedCacheUsage.allocatedByteCount)),
                "removed_managed_cache_file_count": .int(removedManagedCacheUsage.fileCount),
                "e5rt_cache_reclaim_safe": .bool(e5rtReclaimSafe),
                "e5rt_purge_deferred": .bool(temporaryWorkspaceUsage.e5rtPurgeDeferred),
                "prewarm_cancelled_for_clear": .bool(cancelledPrewarmTask != nil),
                "clear_error_count": .int(clearErrorCount),
                "remaining_logical_byte_count": .int(Int(temporaryWorkspaceUsage.byteCount)),
                "remaining_byte_count": .int(Int(temporaryWorkspaceUsage.byteCount)),
                "remaining_allocated_byte_count": .int(Int(temporaryWorkspaceUsage.allocatedByteCount)),
                "remaining_reclaimable_byte_count": .int(Int(temporaryWorkspaceUsage.reclaimableByteCount)),
                "remaining_file_count": .int(temporaryWorkspaceUsage.fileCount),
                "active_encoded_media_cache_preserved": .bool(
                    selectedVideoURL.map { url in
                        let cacheRoot = TaptionManagedCacheWorkspace.encodedMediaCacheDirectory()
                            .standardizedFileURL.path
                        return url.standardizedFileURL.path.hasPrefix(cacheRoot + "/")
                    } ?? false
                ),
                "active_preview_proxy_cache_preserved": .bool(activePreviewProxyURL != nil),
                "reclaimed_model_cache_byte_count": .int(
                    Int(removedModelDownloadStaging.allocatedByteCount)
                ),
                "removed_model_download_staging_logical_byte_count": .int(
                    Int(removedModelDownloadStaging.byteCount)
                ),
                "removed_model_download_staging_allocated_byte_count": .int(
                    Int(removedModelDownloadStaging.allocatedByteCount)
                ),
                "removed_model_download_staging_file_count": .int(
                    removedModelDownloadStaging.fileCount
                ),
                "recent_project_count": .int(recentProjects.count),
                "recent_projects_preserved": .bool(true),
                "status": .string(
                    clearedReclaimableFiles
                        ? "ok"
                        : "partial"
                )
            ]
        )
    }

    func prepareDiagnosticsLogPackage() throws -> URL {
        let packageURL = try TaptionDiagnosticsLogPackageBuilder.makePackage()
        refreshTemporaryWorkspaceUsage()
        statusMessage = AppUIStrings.diagnosticsLogPackagePreparedMessage
        return packageURL
    }

    func exportDiagnosticsLogPackageToICloud() async throws -> TaptionDiagnosticsLogICloudExporter.ExportResult {
        let packageURL = try TaptionDiagnosticsLogPackageBuilder.makePackage()
        let (result, initialUploadStatus): (
            TaptionDiagnosticsLogICloudExporter.ExportResult,
            TaptionDiagnosticsLogICloudExporter.UploadStatus
        )
        do {
            (result, initialUploadStatus) = try await Task.detached(priority: .utility) {
                let exported = try TaptionDiagnosticsLogICloudExporter.export(
                    packageURL: packageURL
                )
                return (
                    exported,
                    TaptionDiagnosticsLogICloudExporter.uploadStatus(
                        at: exported.destinationURL
                    )
                )
            }.value
        } catch TaptionDiagnosticsLogICloudExporter.ExportError.iCloudUnavailable {
            // The package exists on disk; only delivery is impossible. Hand the
            // local file back so the caller can offer the share sheet instead
            // of dead-ending on an error alert.
            AutomationLogger.shared.log(
                "diagnostics_log_icloud_unavailable",
                fields: [
                    "filename": .string(packageURL.lastPathComponent),
                    "status": .string("fallback_to_local_share")
                ]
            )
            throw TaptionDiagnosticsLogDeliveryError.iCloudUnavailable(
                localPackageURL: packageURL
            )
        }
        refreshTemporaryWorkspaceUsage()
        // Template + substitution: a pre-filled sentence matches no catalog
        // source, so the status log localizes the template, then fills it.
        EditorStatusEventCenter.post(
            AppUIStrings.diagnosticsLogICloudExportedTemplate,
            replacements: ["{filename}": result.destinationURL.lastPathComponent]
        )
        AutomationLogger.shared.log(
            "diagnostics_log_icloud_export_queued",
            fields: [
                "filename": .string(result.destinationURL.lastPathComponent),
                "folder": .string(TaptionDiagnosticsLogICloudExporter.folderName),
                "container": .string(TaptionDiagnosticsLogICloudExporter.containerIdentifier),
                "upload_state": .string(initialUploadStatus.state.rawValue),
                "is_ubiquitous_item": .bool(initialUploadStatus.isUbiquitousItem),
                "is_uploading": .bool(initialUploadStatus.isUploading),
                "is_uploaded": .bool(initialUploadStatus.isUploaded),
                "status": .string("queued")
            ]
        )
        Self.monitorDiagnosticsLogICloudUpload(at: result.destinationURL)
        return result
    }

    private nonisolated static func monitorDiagnosticsLogICloudUpload(
        at destinationURL: URL
    ) {
        Task.detached(priority: .utility) {
            let startedAt = ProcessInfo.processInfo.systemUptime
            var lastUploadStatus: TaptionDiagnosticsLogICloudExporter.UploadStatus?
            // Owner batch 2026-08-04 #7 (device 962536F5 predecessor session,
            // 01:26 KST): all three exports became ubiquitous with no error
            // but stayed "queued" past the old 10 s window, so the app
            // reported a timeout while iCloud finished the upload later —
            // the files did arrive on the paired Mac. The daemon schedules
            // lazily under editor I/O load; follow it long enough to record
            // the real terminal state instead of declaring failure at 10 s.
            for delaySeconds in [1, 2, 7, 20, 30, 60] {
                try? await Task.sleep(
                    nanoseconds: UInt64(delaySeconds) * 1_000_000_000
                )
                let uploadStatus = TaptionDiagnosticsLogICloudExporter
                    .uploadStatus(at: destinationURL)
                lastUploadStatus = uploadStatus
                let elapsedSeconds = Int(
                    (ProcessInfo.processInfo.systemUptime - startedAt).rounded()
                )
                AutomationLogger.shared.log(
                    "diagnostics_log_icloud_upload_status",
                    fields: [
                        "filename": .string(destinationURL.lastPathComponent),
                        "elapsed_seconds": .int(elapsedSeconds),
                        "upload_state": .string(uploadStatus.state.rawValue),
                        "is_ubiquitous_item": .bool(uploadStatus.isUbiquitousItem),
                        "is_uploading": .bool(uploadStatus.isUploading),
                        "is_uploaded": .bool(uploadStatus.isUploaded),
                        "upload_error": .string(
                            uploadStatus.errorDescription ?? ""
                        )
                    ]
                )
                if uploadStatus.state == .uploaded
                    || uploadStatus.state == .failed {
                    break
                }
            }
            if let lastUploadStatus,
               lastUploadStatus.state != .uploaded,
               lastUploadStatus.state != .failed {
                AutomationLogger.shared.log(
                    "diagnostics_log_icloud_upload_pending_after_timeout",
                    fields: [
                        "filename": .string(destinationURL.lastPathComponent),
                        "elapsed_seconds": .int(
                            Int(
                                (ProcessInfo.processInfo.systemUptime - startedAt)
                                    .rounded()
                            )
                        ),
                        "upload_state": .string(lastUploadStatus.state.rawValue),
                        "status": .string("pending")
                    ]
                )
            }
        }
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

    func openVideoInfo() {
        var fields: [String: AutomationLogValue] = [
            "filename": .string(videoState.sourceName),
            "duration": .double(videoState.durationFrameTime),
            "fps": .double(videoState.normalizedFPS),
            "total_frames": .int(videoState.totalFrames),
            "resolution": .string(videoState.sourceInfoText)
        ]
        let sourceReferences = videoState.usedVideoSourceReferences(for: nleTimelineClips)
        if !sourceReferences.isEmpty {
            fields["source_count"] = .int(sourceReferences.count)
            fields["metadata_status"] = .string("pending")
            fields["status"] = .string("pending")
        } else if videoState.hasUnreadSourceDetails {
            fields["source_count"] = .int(0)
            fields["metadata_status"] = .string("unavailable")
            fields["reason"] = .string("no_source_reference")
            fields["status"] = .string("unavailable")
        } else {
            fields.merge(
                [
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
                    "metadata_status": .string("resolved"),
                    "status": .string("ok")
                ],
                uniquingKeysWith: { _, new in new }
            )
            let snapshot = videoState.videoInfoDiagnosticSnapshot(for: nleTimelineClips)
            fields["displayed_row_count"] = .int(snapshot.displayedRows.count)
            fields["displayed_rows"] = .string(snapshot.encodedDisplayedRows)
        }
        logAutomation(
            "video_info_opened",
            fields: fields
        )
    }

    func resolveBetaDeviceTestEditModeProbe(
        requestID: UUID,
        success: Bool,
        surface: String,
        evidence: BetaDeviceTestEditModeProbeEvidence
    ) {
        guard betaDeviceTestEditModeProbeRequestID == requestID else { return }
        betaDeviceTestEditModeProbeStatus = success ? "ok" : "failed"
        betaDeviceTestEditModeProbeSurface = surface
        betaDeviceTestEditModeProbeKeyboardHeight = evidence.keyboardHeight
        betaDeviceTestEditModeProbeKeyboardVisible = evidence.softwareKeyboardVisible
        betaDeviceTestEditModeProbeHardwareKeyboardActive = evidence.hardwareKeyboardActive
        betaDeviceTestEditModeProbeEditorIsEditing = evidence.editorIsEditing
        betaDeviceTestEditModeProbeRetentionActive = evidence.retentionActive
        betaDeviceTestEditModeProbeActiveRegistration = evidence.hasActiveTextInputRegistration
        betaDeviceTestEditModeProbeFocusedRegistration = evidence.hasFocusedTextInputRegistration
        betaDeviceTestEditModeProbeTextResponder = evidence.activeTextViewIsFirstResponder
        betaDeviceTestEditModeProbeRetentionResponder =
            evidence.retentionResponderIsFirstResponder
        betaDeviceTestEditModeProbeShiftSelectionPassed =
            evidence.shiftArrowSelectionPassed
        betaDeviceTestEditModeProbeShiftBackwardRange =
            evidence.shiftBackwardRange
        betaDeviceTestEditModeProbeShiftForwardRange =
            evidence.shiftForwardRange
        betaDeviceTestEditModeProbeShiftDocumentStartRange =
            evidence.shiftDocumentStartRange
        betaDeviceTestEditModeProbeShiftDocumentEndRange =
            evidence.shiftDocumentEndRange
        logAutomation(
            "beta_device_test_edit_mode_probe_resolved",
            fields: [
                "request_id": .string(requestID.uuidString),
                "segment_id": .string(betaDeviceTestEditModeProbeSegmentID?.uuidString ?? ""),
                "surface": .string(surface),
                "status": .string(success ? "ok" : "failed"),
                "keyboard_height": .double(evidence.keyboardHeight),
                "software_keyboard_visible": .bool(evidence.softwareKeyboardVisible),
                "hardware_keyboard_active": .bool(evidence.hardwareKeyboardActive),
                "editor_is_editing": .bool(evidence.editorIsEditing),
                "keyboard_retention_active": .bool(evidence.retentionActive),
                "has_active_text_input_registration": .bool(
                    evidence.hasActiveTextInputRegistration
                ),
                "has_focused_text_input_registration": .bool(
                    evidence.hasFocusedTextInputRegistration
                ),
                "active_text_view_is_first_responder": .bool(
                    evidence.activeTextViewIsFirstResponder
                ),
                "retention_responder_is_first_responder": .bool(
                    evidence.retentionResponderIsFirstResponder
                ),
                "shift_arrow_selection_passed": .bool(
                    evidence.shiftArrowSelectionPassed
                ),
                "shift_backward_range": .string(evidence.shiftBackwardRange),
                "shift_forward_range": .string(evidence.shiftForwardRange),
                "shift_document_start_range": .string(
                    evidence.shiftDocumentStartRange
                ),
                "shift_document_end_range": .string(
                    evidence.shiftDocumentEndRange
                )
            ]
        )
    }

    func resolveBetaDeviceTestVideoInfoProbe(
        requestID: UUID,
        success: Bool,
        surface: String
    ) {
        guard betaDeviceTestVideoInfoProbeRequestID == requestID else { return }
        betaDeviceTestVideoInfoProbeStatus = success ? "ok" : "failed"
        betaDeviceTestVideoInfoProbeSurface = surface
        logAutomation(
            "beta_device_test_video_info_probe_resolved",
            fields: [
                "request_id": .string(requestID.uuidString),
                "surface": .string(surface),
                "status": .string(success ? "ok" : "failed")
            ]
        )
    }

}

extension ContentViewModel {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \ContentViewModel.player,
            \ContentViewModel._player,
            \ContentViewModel.selectedVideoURL,
            \ContentViewModel._selectedVideoURL,
            \ContentViewModel.selectedPhotoLibraryVideoIdentifier,
            \ContentViewModel._selectedPhotoLibraryVideoIdentifier,
            \ContentViewModel.audioEnhancementProgress,
            \ContentViewModel._audioEnhancementProgress,
            \ContentViewModel.audioEnhancementComparison,
            \ContentViewModel._audioEnhancementComparison,
            \ContentViewModel.selectedSrtURL,
            \ContentViewModel._selectedSrtURL,
            \ContentViewModel.timelineFillerState,
            \ContentViewModel._timelineFillerState,
            \ContentViewModel.nleTimelineClips,
            \ContentViewModel._nleTimelineClips,
            \ContentViewModel.nleClipTransitions,
            \ContentViewModel._nleClipTransitions,
            \ContentViewModel.subtitleTimingPreviewTimelineCache,
            \ContentViewModel._subtitleTimingPreviewTimelineCache,
            \ContentViewModel.subtitleTimingPreviewPresentation,
            \ContentViewModel._subtitleTimingPreviewPresentation,
            \ContentViewModel.unsupportedTransitionImportLocations,
            \ContentViewModel._unsupportedTransitionImportLocations,
            \ContentViewModel.nleRuntimeMediaRevision,
            \ContentViewModel._nleRuntimeMediaRevision,
            \ContentViewModel.selectedNLEClipID,
            \ContentViewModel._selectedNLEClipID,
            \ContentViewModel.nleTimelinePrimaryFPS,
            \ContentViewModel._nleTimelinePrimaryFPS,
            \ContentViewModel.videoCanvasDisplaySettings,
            \ContentViewModel._videoCanvasDisplaySettings,
            \ContentViewModel.subtitles,
            \ContentViewModel._subtitles,
            \ContentViewModel.isImportPickerPresented,
            \ContentViewModel._isImportPickerPresented,
            \ContentViewModel.isProjectBrowserPresented,
            \ContentViewModel._isProjectBrowserPresented,
            \ContentViewModel.isCompanionAccessPickerPresented,
            \ContentViewModel._isCompanionAccessPickerPresented,
            \ContentViewModel.projectImportErrorMessage,
            \ContentViewModel._projectImportErrorMessage,
            \ContentViewModel.finalierConflictPrompt,
            \ContentViewModel._finalierConflictPrompt,
            \ContentViewModel.finalierMediaRelinkRequest,
            \ContentViewModel._finalierMediaRelinkRequest,
            \ContentViewModel.unsupportedMediaFormatPrompt,
            \ContentViewModel._unsupportedMediaFormatPrompt,
            \ContentViewModel.photoLibraryAccessDeniedPromptContext,
            \ContentViewModel._photoLibraryAccessDeniedPromptContext,
            \ContentViewModel.editorExitSaveFailurePrompt,
            \ContentViewModel._editorExitSaveFailurePrompt,
            \ContentViewModel.isPlaying,
            \ContentViewModel._isPlaying,
            \ContentViewModel.playbackVisualIsPlaying,
            \ContentViewModel._playbackVisualIsPlaying,
            \ContentViewModel.isSelectedSubtitleLoopPlaybackActive,
            \ContentViewModel._isSelectedSubtitleLoopPlaybackActive,
            \ContentViewModel.videoState,
            \ContentViewModel._videoState,
            \ContentViewModel.metadataRequestID,
            \ContentViewModel._metadataRequestID,
            \ContentViewModel.waveformRequestID,
            \ContentViewModel._waveformRequestID,
            \ContentViewModel.waveformSpeechRanges,
            \ContentViewModel._waveformSpeechRanges,
            \ContentViewModel.timelineCutBoundaryCandidates,
            \ContentViewModel._timelineCutBoundaryCandidates,
            \ContentViewModel.timelineMarkers,
            \ContentViewModel._timelineMarkers,
            \ContentViewModel.isChapterNavigationListPresented,
            \ContentViewModel._isChapterNavigationListPresented,
            \ContentViewModel.waveformSpeechRegionLoadState,
            \ContentViewModel._waveformSpeechRegionLoadState,
            \ContentViewModel.waveformSpeechRegionDisplayProgress,
            \ContentViewModel._waveformSpeechRegionDisplayProgress,
            \ContentViewModel.isPlayheadSnapped,
            \ContentViewModel._isPlayheadSnapped,
            \ContentViewModel.selectedSubtitleID,
            \ContentViewModel._selectedSubtitleID,
            \ContentViewModel.unsavedSubtitleChanges,
            \ContentViewModel._unsavedSubtitleChanges,
            \ContentViewModel.canUndoSubtitleEdit,
            \ContentViewModel._canUndoSubtitleEdit,
            \ContentViewModel.canRedoSubtitleEdit,
            \ContentViewModel._canRedoSubtitleEdit,
            \ContentViewModel.subtitleUndoCount,
            \ContentViewModel._subtitleUndoCount,
            \ContentViewModel.subtitleRedoCount,
            \ContentViewModel._subtitleRedoCount,
            \ContentViewModel.subtitleEditHistoryFocusTarget,
            \ContentViewModel._subtitleEditHistoryFocusTarget,
            \ContentViewModel.closedEditorRestorePoints,
            \ContentViewModel._closedEditorRestorePoints,
            \ContentViewModel.srtExportFilename,
            \ContentViewModel._srtExportFilename,
            \ContentViewModel.webVTTExportFilename,
            \ContentViewModel._webVTTExportFilename,
            \ContentViewModel.subtitleVideoExportPreparedURL,
            \ContentViewModel._subtitleVideoExportPreparedURL,
            \ContentViewModel.fcpxmlExportPreparedURL,
            \ContentViewModel._fcpxmlExportPreparedURL,
            \ContentViewModel.fcpxmlExportPreparedExportURLs,
            \ContentViewModel._fcpxmlExportPreparedExportURLs,
            \ContentViewModel.taptionProjectExportPreparedURL,
            \ContentViewModel._taptionProjectExportPreparedURL,
            \ContentViewModel.lumaPreparedPrimaryURL,
            \ContentViewModel._lumaPreparedPrimaryURL,
            \ContentViewModel.lumaPreparedExportURLs,
            \ContentViewModel._lumaPreparedExportURLs,
            \ContentViewModel.lumaTrackPrompt,
            \ContentViewModel._lumaTrackPrompt,
            \ContentViewModel.isSubtitleVideoExportInProgress,
            \ContentViewModel._isSubtitleVideoExportInProgress,
            \ContentViewModel.subtitleVideoExportOperation,
            \ContentViewModel._subtitleVideoExportOperation,
            \ContentViewModel.subtitleVideoExportProgress,
            \ContentViewModel._subtitleVideoExportProgress,
            \ContentViewModel.featureAccessSnapshot,
            \ContentViewModel._featureAccessSnapshot,
            \ContentViewModel.internalBuildConfiguration,
            \ContentViewModel._internalBuildConfiguration,
            \ContentViewModel.subtitleStyleSettings,
            \ContentViewModel._subtitleStyleSettings,
            \ContentViewModel.editorInterfaceSettings,
            \ContentViewModel._editorInterfaceSettings,
            \ContentViewModel.keyboardShortcutOverrides,
            \ContentViewModel._keyboardShortcutOverrides,
            \ContentViewModel.projectReferenceTracks,
            \ContentViewModel._projectReferenceTracks,
            \ContentViewModel.loadedAISSProjectURL,
            \ContentViewModel._loadedAISSProjectURL,
            \ContentViewModel.primaryMediaDisplayName,
            \ContentViewModel._primaryMediaDisplayName,
            \ContentViewModel.clipAnalysisPrecisionStep,
            \ContentViewModel._clipAnalysisPrecisionStep,
            \ContentViewModel.autoCutBoundaryDuringVADEnabled,
            \ContentViewModel._autoCutBoundaryDuringVADEnabled,
            \ContentViewModel.silenceCutSplitEnabled,
            \ContentViewModel._silenceCutSplitEnabled,
            \ContentViewModel.silenceCutAutoDeleteEnabled,
            \ContentViewModel._silenceCutAutoDeleteEnabled,
            \ContentViewModel.silenceCutMinimumSeconds,
            \ContentViewModel._silenceCutMinimumSeconds,
            \ContentViewModel.silenceCutSpeechGuardSeconds,
            \ContentViewModel._silenceCutSpeechGuardSeconds,
            \ContentViewModel.silenceCutDeleteInProgress,
            \ContentViewModel._silenceCutDeleteInProgress,
            \ContentViewModel.clipAnalysisProgress,
            \ContentViewModel._clipAnalysisProgress,
            \ContentViewModel.clipAnalysisProgressDetail,
            \ContentViewModel._clipAnalysisProgressDetail,
            \ContentViewModel.speakerDiarizationProgress,
            \ContentViewModel._speakerDiarizationProgress,
            \ContentViewModel.subtitleAutoSnapToCutEnabled,
            \ContentViewModel._subtitleAutoSnapToCutEnabled,
            \ContentViewModel.projectEditableFinalTrackURL,
            \ContentViewModel._projectEditableFinalTrackURL,
            \ContentViewModel.recentProjects,
            \ContentViewModel._recentProjects,
            \ContentViewModel.voiceInputSpeechSessionState,
            \ContentViewModel._voiceInputSpeechSessionState,
            \ContentViewModel.voiceInputLiveVADSessionState,
            \ContentViewModel._voiceInputLiveVADSessionState,
            \ContentViewModel.voiceScriptState,
            \ContentViewModel._voiceScriptState,
            \ContentViewModel.persistedTimelineSliceEditTarget,
            \ContentViewModel._persistedTimelineSliceEditTarget,
            \ContentViewModel.subtitleImportRepairPrompt,
            \ContentViewModel._subtitleImportRepairPrompt,
            \ContentViewModel.subtitleDamageRepairPrompt,
            \ContentViewModel._subtitleDamageRepairPrompt,
            \ContentViewModel.subtitleSpeakerSavePrompt,
            \ContentViewModel._subtitleSpeakerSavePrompt,
            \ContentViewModel.betaDeviceTestEditModeProbeRequestID,
            \ContentViewModel._betaDeviceTestEditModeProbeRequestID,
            \ContentViewModel.betaDeviceTestEditModeProbeSegmentID,
            \ContentViewModel._betaDeviceTestEditModeProbeSegmentID,
            \ContentViewModel.betaDeviceTestEditModeProbeStatus,
            \ContentViewModel._betaDeviceTestEditModeProbeStatus,
            \ContentViewModel.betaDeviceTestEditModeProbeSurface,
            \ContentViewModel._betaDeviceTestEditModeProbeSurface,
            \ContentViewModel.betaDeviceTestEditModeProbeKeyboardHeight,
            \ContentViewModel._betaDeviceTestEditModeProbeKeyboardHeight,
            \ContentViewModel.betaDeviceTestEditModeProbeKeyboardVisible,
            \ContentViewModel._betaDeviceTestEditModeProbeKeyboardVisible,
            \ContentViewModel.betaDeviceTestEditModeProbeHardwareKeyboardActive,
            \ContentViewModel._betaDeviceTestEditModeProbeHardwareKeyboardActive,
            \ContentViewModel.betaDeviceTestEditModeProbeEditorIsEditing,
            \ContentViewModel._betaDeviceTestEditModeProbeEditorIsEditing,
            \ContentViewModel.betaDeviceTestEditModeProbeRetentionActive,
            \ContentViewModel._betaDeviceTestEditModeProbeRetentionActive,
            \ContentViewModel.betaDeviceTestEditModeProbeActiveRegistration,
            \ContentViewModel._betaDeviceTestEditModeProbeActiveRegistration,
            \ContentViewModel.betaDeviceTestEditModeProbeFocusedRegistration,
            \ContentViewModel._betaDeviceTestEditModeProbeFocusedRegistration,
            \ContentViewModel.betaDeviceTestEditModeProbeTextResponder,
            \ContentViewModel._betaDeviceTestEditModeProbeTextResponder,
            \ContentViewModel.betaDeviceTestEditModeProbeRetentionResponder,
            \ContentViewModel._betaDeviceTestEditModeProbeRetentionResponder,
            \ContentViewModel.betaDeviceTestEditModeProbeShiftSelectionPassed,
            \ContentViewModel._betaDeviceTestEditModeProbeShiftSelectionPassed,
            \ContentViewModel.betaDeviceTestEditModeProbeShiftBackwardRange,
            \ContentViewModel._betaDeviceTestEditModeProbeShiftBackwardRange,
            \ContentViewModel.betaDeviceTestEditModeProbeShiftForwardRange,
            \ContentViewModel._betaDeviceTestEditModeProbeShiftForwardRange,
            \ContentViewModel.betaDeviceTestEditModeProbeShiftDocumentStartRange,
            \ContentViewModel._betaDeviceTestEditModeProbeShiftDocumentStartRange,
            \ContentViewModel.betaDeviceTestEditModeProbeShiftDocumentEndRange,
            \ContentViewModel._betaDeviceTestEditModeProbeShiftDocumentEndRange,
            \ContentViewModel.betaDeviceTestVideoInfoProbeRequestID,
            \ContentViewModel._betaDeviceTestVideoInfoProbeRequestID,
            \ContentViewModel.betaDeviceTestVideoInfoProbeStatus,
            \ContentViewModel._betaDeviceTestVideoInfoProbeStatus,
            \ContentViewModel.betaDeviceTestVideoInfoProbeSurface,
            \ContentViewModel._betaDeviceTestVideoInfoProbeSurface,
            \ContentViewModel.betaDeviceTestAccessibilityStatus,
            \ContentViewModel._betaDeviceTestAccessibilityStatus,
            \ContentViewModel.temporaryWorkspaceUsage,
            \ContentViewModel._temporaryWorkspaceUsage,
            \ContentViewModel.av1TranscodingPrompt,
            \ContentViewModel._av1TranscodingPrompt,
            \ContentViewModel.isAV1TranscodingInProgress,
            \ContentViewModel._isAV1TranscodingInProgress,
            \ContentViewModel.av1TranscodingProgress,
            \ContentViewModel._av1TranscodingProgress,
            \ContentViewModel.whisperRecognitionMenuState,
            \ContentViewModel._whisperRecognitionMenuState,
            \ContentViewModel.autoCaptionAlignsCutsAndGapsOnStart,
            \ContentViewModel._autoCaptionAlignsCutsAndGapsOnStart,
            \ContentViewModel.autoCaptionMenuRunState,
            \ContentViewModel._autoCaptionMenuRunState,
            \ContentViewModel.subtitleTranslationState,
            \ContentViewModel._subtitleTranslationState,
            \ContentViewModel.projectBrowserDeletionTask,
            \ContentViewModel._projectBrowserDeletionTask,
            \ContentViewModel.collectionProjectBrowserEntries,
            \ContentViewModel._collectionProjectBrowserEntries
        ]
    }
}
