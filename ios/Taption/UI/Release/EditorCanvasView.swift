import AVKit
import GameController
import SwiftUI
import TaptionBottomMenuKit
import TaptionCoreEngine
import TaptionSpeechPolicy

nonisolated struct BetaDeviceTestEditModeProbeEvidence: Sendable {
    let keyboardHeight: Double
    let softwareKeyboardVisible: Bool
    let hardwareKeyboardActive: Bool
    let editorIsEditing: Bool
    let retentionActive: Bool
    let hasActiveTextInputRegistration: Bool
    let hasFocusedTextInputRegistration: Bool
    let activeTextViewIsFirstResponder: Bool
    let retentionResponderIsFirstResponder: Bool
    let shiftArrowSelectionPassed: Bool
    let shiftBackwardRange: String
    let shiftForwardRange: String
    let shiftDocumentStartRange: String
    let shiftDocumentEndRange: String
}
import UIKit
import Combine

nonisolated enum HomeRecentProjectHighlightReconciliation {
    static func index(
        currentIndex: Int,
        oldEntryIDs: [String],
        newEntryIDs: [String],
        visibleEntryLimit: Int = HomeRecentProjectTrackpadRoutingPolicy.visibleEntryLimit
    ) -> Int {
        let oldVisibleIDs = Array(oldEntryIDs.prefix(max(0, visibleEntryLimit)))
        let newVisibleIDs = Array(newEntryIDs.prefix(max(0, visibleEntryLimit)))
        guard !newVisibleIDs.isEmpty else { return 0 }

        let oldIndex = max(0, min(oldVisibleIDs.count - 1, currentIndex))
        if oldVisibleIDs.indices.contains(oldIndex),
           let retainedIndex = newVisibleIDs.firstIndex(of: oldVisibleIDs[oldIndex]) {
            return retainedIndex
        }
        return min(oldIndex, newVisibleIDs.count - 1)
    }
}

private struct HomeRecentProjectHighlightReconciliationModifier: ViewModifier {
    let entryIDs: [String]
    @Binding var highlightedIndex: Int

    func body(content: Content) -> some View {
        content.onChange(of: entryIDs) { oldEntryIDs, newEntryIDs in
            highlightedIndex = HomeRecentProjectHighlightReconciliation.index(
                currentIndex: highlightedIndex,
                oldEntryIDs: oldEntryIDs,
                newEntryIDs: newEntryIDs
            )
        }
    }
}

extension Notification.Name {
    /// Beta device runner hook: enter the real clip edit target mode (the same
    /// route as a physical clip tap) so device proofs can capture clip-mode-only
    /// UI like the yellow `<<`/`>>` transport tint (DEX-114 gap).
    static let betaDeviceTestClipEditTargetRequested = Notification.Name(
        "BetaDeviceTestClipEditTargetRequested"
    )
}

private struct EditorHardwareKeyboardObserverModifier: ViewModifier {
    let onConnectionCandidate: () -> Void
    let onActivity: (String) -> Void
    let onDisconnect: () -> Void

    func body(content: Content) -> some View {
        let _ = logKeyboardLifecycleFunction()
        return content
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name.GCKeyboardDidConnect)) { _ in
                // `GCKeyboardDidConnect` is an input-device notification, not
                // proof that a typing keyboard is attached. In particular,
                // iPadOS can emit it for a pointer-only accessory. Keep it as
                // diagnostics until an actual keyboard action arrives.
                onConnectionCandidate()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name.GCKeyboardDidDisconnect)) { _ in
                onDisconnect()
            }
            .onReceive(NotificationCenter.default.publisher(for: .taptionHardwareKeyboardActivity)) { notification in
                onActivity(notification.userInfo?["source"] as? String ?? "physical_key_press")
            }
    }
}

struct EditorCanvasView: View {
    let playTimePublisher: PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>
    let committedSubtitlePresentationCoordinator:
        SubtitleTimelineCommittedPresentationCoordinator
    let statusMessageStore: EditorStatusMessageStore
    var statusMessageOverride: String? = nil
    let subtitleSourceFilename: String
    let editorSubtitles: [SubtitleSegment]
    let editorPanelSubtitles: [SubtitleSegment]
    let timelineSubtitles: [SubtitleSegment]
    /// C-4: ContentViewModel's resident timeline-cache index for
    /// `timelineSubtitles`. Boundary-jump settles reuse it instead of rebuilding
    /// a whole-document `FrameClockSegmentIndex`. Defaulted so preview/test
    /// construction sites stay unchanged; `nil` falls back to the full build.
    var timelineSubtitleFrameIndex: FrameClockSegmentIndex? = nil
    /// Materialization identity for canonical or transient subtitle rows.
    let subtitleSourceRevision: Int
    /// Monotonic document revision used by synchronous committed packets.
    let canonicalSubtitleSourceRevision: Int
    /// True while the materialized rows include an uncommitted timing or
    /// Voice transcript preview for the canonical document revision above.
    let hasTransientSubtitlePresentation: Bool
    let activeSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let subtitleEditHistoryFocusTarget: SubtitleEditHistoryFocusTarget?
    let overlappingSubtitleIDs: Set<UUID>
    let subtitleLintStore: EditorSubtitleLintStore
    var lowConfidenceSubtitleIDs: Set<UUID> = []
    let onShowSubtitleWarnings: (UUID, Int, [String]) -> Void
    let unsavedSubtitleChanges: SubtitleUnsavedChangeSet
    let hasUnsavedPersistenceMetadataChanges: Bool
    let timelineTotalFrames: Int
    /// The length the time-edit popup bounds its input by, in **stored** frames.
    ///
    /// `timelineTotalFrames` is the drawn length (FEAT-027): a hidden clip takes no
    /// width, so the strip and the playhead are measured against a shorter
    /// timeline. The popup is the one surface here that speaks stored frames — it
    /// opens from the subtitle editor panel, which lists stored times — so it
    /// cannot share that value without rejecting a row that sits after a delete.
    /// Defaulted to the drawn length so preview and test construction sites stay
    /// source compatible; the two are equal while nothing is deleted.
    var subtitleTimeEditTotalFrames: Int?
    let timelineDuration: TimeInterval
    /// Model-owned document cadence used by clip presentation caches. The
    /// default keeps preview/test construction sites source compatible.
    var nleTimelineClipsRevision: Int = 0
    var keyboardShortcutOverrides: [KeyboardShortcutCatalog.Override] = []
    let isHomeScreen: Bool
    let recentProjects: [RecentProjectEntry]
    let subtitleImportRepairPrompt: SubtitleImportRepairPromptState?
    let subtitleSpeakerSavePrompt: SubtitleSpeakerSavePromptState?
    let av1TranscodingPrompt: AV1TranscodingAlertPromptState?
    let isAV1TranscodingInProgress: Bool
    let av1TranscodingProgress: Double
    let onConfirmAV1Transcoding: () -> Void
    let onCancelAV1Transcoding: () -> Void
    let onCancelAV1TranscodingActive: () -> Void
    let voiceInputSpeechSessionState: VoiceSegmentSpeechInputSessionState?
    let voiceInputLiveVADSessionState: VoiceInputLiveVADSessionState?
    let voiceScriptState: VoiceScriptAuthoringState
    let whisperRecognitionMenuState: WhisperRecognitionMenuState
    @ObservedObject var audioEnhancementCoordinator: AudioEnhancementFeatureCoordinator
    var onRunAudioEnhancement: (AudioEnhancementSettings) -> Void = { _ in }
    var onApplyAudioEnhancement: () -> Void = {}
    var onBypassAudioEnhancement: () -> Void = {}
    var onSetAudioEnhancementApplyFilter: (Bool) -> Void = { _ in }
    var onCancelAudioEnhancement: () -> Void = {}
    var audioEnhancementProgress: Double?
    let autoCaptionMenuRunState: AutoCaptionMenuRunState
    var subtitleTranslationState: SubtitleTranslationProjectState = .initial
    var subtitleTranslationPresentation: AutoCaptionTranslationPresentation = .idle
    var subtitleTranslationLanguageCandidates: [SubtitleTranslationLanguageCandidate] = []
    var subtitleTranslationSearchText: String = ""
    var subtitleTranslationSourceLanguageTag: String = Locale.current.identifier
    var subtitleTranslationProviderPresentation: SubtitleTranslationProviderPresentation = .initial
    var hasExportableSubtitleTranslationTracks: Bool = false
    var onSetSubtitleTranslationEnabled: (Bool) -> Void = { _ in }
    var onSetSubtitleTranslationOutputStyle: (SubtitleTranslationOutputStyle) -> Void = { _ in }
    var onUpdateSubtitleTranslationSearch: (String) -> Void = { _ in }
    var onRefreshSubtitleTranslationLanguages: () -> Void = {}
    var onAddSubtitleTranslationTarget: (String) -> Void = { _ in }
    var onRemoveSubtitleTranslationTarget: (String) -> Void = { _ in }
    var onSelectSubtitleTranslationTrack: (UUID?) -> Void = { _ in }
    var onStartSubtitleTranslation: () -> Bool = { false }
    var onCancelSubtitleTranslation: () -> Void = {}
    var onExportSubtitleTranslationSRT: () -> Void = {}
    var onSelectTranslationProvider: (SubtitleTranslationPresentationProvider) -> Void = { _ in }
    var onSelectTranslationLocalModel: (String) -> Void = { _ in }
    var onInstallTranslationLocalModel: () -> Void = {}
    var onCancelTranslationLocalModelDownload: () -> Void = {}
    var onDeleteTranslationLocalModel: () -> Void = {}
    /// Saved project package for the external AI opt-in (`FEAT-028`). The
    /// composition root passes it; `nil` keeps the opt-in unavailable.
    var externalAIProjectURL: URL? = nil
    var onPrepareExternalAIRequest: () -> Void = {}
    var onCopyExternalAIRequest: () -> Void = {}
    var onImportExternalAIResult: () -> Void = {}
    var onApplyExternalAIProposal: () -> Void = {}
    var onClearExternalAIExchange: () -> Void = {}
    let onSelectWhisperRecognitionModel: (WhisperRecognitionModelID) -> Void
    let onDownloadWhisperRecognitionModel: () -> Void
    let onUpdateWhisperRecognitionModel: () -> Void
    let onCancelWhisperRecognitionModelDownload: () -> Void
    let onDeleteWhisperRecognitionModel: () -> Void
    /// Per-model file actions for the unified Auto Caption model list. Defaulted
    /// so existing construction sites stay source-compatible.
    var onDownloadWhisperRecognitionModelID: ((WhisperRecognitionModelID) -> Void)?
    var onUpdateWhisperRecognitionModelID: ((WhisperRecognitionModelID) -> Void)?
    var onDeleteWhisperRecognitionModelID: ((WhisperRecognitionModelID) -> Void)?
    let onToggleWhisperRecognitionSTT2FullComparison: (Bool) -> Void
    let onPrewarmWhisperRecognitionModel: () -> Void
    /// Owner 2026-08-04 item 4: the Auto Caption 컷·공백 정렬 switch. Persisted,
    /// and consumed by the recognition start path — not a one-shot command.
    let autoCaptionAlignsCutsAndGapsOnStart: Bool
    let onSetAutoCaptionAlignsCutsAndGapsOnStart: (Bool) -> Void
    let onStartWhisperRecognition: (AutoCaptionPowerRunAuthorization) -> Void
    /// The merged menu's 시작: one run across 자동 자막 + VAD + 컷 분석 +
    /// 화자 인식, each through its existing execution entry point. Defaulted so
    /// preview and test construction sites stay unchanged.
    var onStartCombinedAutoCaptionRun: (AutoCaptionPowerRunAuthorization?) -> Void = { _ in }
    var onStartSilencePreparedAutoCaption: (AutoCaptionPowerRunAuthorization?) -> Void = { _ in }
    /// The merged menu's 정지: stops whatever that run started.
    var onStopCombinedAutoCaptionRun: () -> Void = {}
    /// The merged menu's 적용: commits the whole menu's configuration in one
    /// action and records it. Defaulted so preview and test construction sites
    /// stay unchanged.
    var onApplyAutoCaptionMenuSettings: () -> Void = {}
    /// Saves the merged menu's project-owned and environment-owned controls as
    /// the defaults used by the next project.
    var onSaveAutoCaptionMenuUserSettings: (EditorInterfaceSettings, Int, Bool, AutoCaptionMenuSaveReport) -> Bool = {
        _, _, _, _ in false
    }
    let onStartWaveformVADDetection: () -> Void
    let onStartVideoClipAnalysis: () -> Void
    let clipAnalysisPrecisionStep: Int
    let autoCutBoundaryDuringVADEnabled: Bool
    var silenceCutSplitEnabled: Bool = false
    var silenceCutAutoDeleteEnabled: Bool = false
    var silenceCutMinimumSeconds: Double = SilenceCutFramePolicy.defaultMinimumSilenceSeconds
    var silenceCutSpeechGuardSeconds: Double = SilenceCutFramePolicy.defaultSpeechGuardSeconds
    /// Non-defaulted on purpose: this canvas has exactly one construction site,
    /// and a defaulted flag would let that site omit it and ship a delete
    /// button that never disables itself.
    let silenceCutDeleteInProgress: Bool
    let subtitleAutoSnapToCutEnabled: Bool
    let clipAnalysisProgress: Double?
    let clipAnalysisProgressDetail: VideoClipAnalysisProgressDetail?
    let speakerDiarizationProgress: Double?
    let onChangeClipAnalysisPrecision: (Int) -> Void
    let onChangeAutoCutBoundaryDuringVAD: (Bool) -> Void
    var onChangeSilenceCutSplit: (Bool) -> Void = { _ in }
    var onChangeSilenceCutAutoDelete: (Bool) -> Void = { _ in }
    var onChangeSilenceCutMinimumSeconds: (Double) -> Void = { _ in }
    var onChangeSilenceCutSpeechGuardSeconds: (Double) -> Void = { _ in }
    /// Non-defaulted for the same reason as `silenceCutDeleteInProgress`: a
    /// no-op default would render a button that looks live and does nothing.
    let onStartSilenceCutDelete: () -> Void
    let onChangeSubtitleAutoSnapToCut: (Bool) -> Void
    let onResetNLETimelineForFreshVAD: () -> Void
    let onStartSpeakerDiarization: () -> Void
    /// Owner forget button for remembered speaker voices (화자학습). Defaulted so
    /// preview and test construction sites stay unchanged.
    var onResetLearnedSpeakerProfiles: () -> Void = {}
    var onSetSpeakerDiarizationEngine: (SpeakerDiarizationEngineID) -> Void = { _ in }
    let onSelectSubtitle: (UUID) -> Void
    let onSelectSubtitleWithPlayhead: (UUID, Int?) -> Void
    let onEditSubtitleText: (UUID, String) -> Void
    // Frame-native draft/apply seam. Direction choices apply only to an equal
    // start/end delta; a duration change edits only the selected row.
    let onEditSubtitleTiming: (
        UUID,
        Int,
        Int,
        Bool,
        Bool
    ) -> Void
    var onPreviewSubtitleTiming: (
        UUID,
        Int,
        Int,
        Bool,
        Bool
    ) -> Void = { _, _, _, _, _ in }
    var onCancelSubtitleTimingPreview: () -> Void = {}
    let onDeleteSubtitleRow: (UUID) -> Void
    /// JAM1125A01: turns the jamo typing effect on or off for one line.
    var onSetSubtitleTypingEffect: (UUID, Bool) -> Void = { _, _ in }
    /// JAM1125A01: the project's typing speed, shared by every line.
    var onSetSubtitleTypingEffectSpeed: (Double) -> Void = { _ in }
    let onDeleteSilenceSegment: (SubtitleSegment) -> Void
    let onSplitSilenceSegment: (SubtitleSegment) -> Void
    let onSplitSilenceSegmentAtFrame: (SubtitleSegment, Int) -> Void
    let onSplitSubtitleSegment: (UUID, Int, String, String) -> Void
    let onAddSubtitleFromSilenceSegment: (SubtitleSegment) -> Void
    /// Pencil entry on a gap needs the created row's ID back immediately
    /// (KEYBOARD_INPUT_SCENES.md) — the void variant above keeps its wide
    /// existing fan-out untouched.
    var onAddSubtitleFromSilenceSegmentReturningID: (SubtitleSegment) -> UUID? = { _ in nil }
    let onCloseSubtitlesForRegeneration: () -> Void
    let onEditingModeChanged: (Bool) -> Void
    let editorCanvasActions: EditorCanvasActions
    let canUndoSubtitleEdit: Bool
    let subtitleUndoCount: Int
    let onUndoSubtitleEdit: () -> Bool
    let canRedoSubtitleEdit: Bool
    let subtitleRedoCount: Int
    let onRedoSubtitleEdit: () -> Bool
    let player: AVPlayer?
    var subtitleTimingPreviewFillerState: TaptionTimelineFillerState? = nil
    /// Original-resolution source used only by the fullscreen player. The
    /// editor player may remain a seek-optimized proxy.
    var fullscreenOriginalPlaybackSource: BurnedSubtitleVideoExportSource? = nil
    var onRestoreFullscreenPlayback: (_ frame: Int, _ resumesPlayback: Bool) -> Void = {
        _, _ in
    }
    let videoState: VideoPresentationState
    let videoCanvasDisplaySettings: VideoCanvasDisplaySettings
    let waveformPresentationStore: WaveformPresentationStore
    let nleClipTrimLivePreviewStore: NLEClipTrimLivePreviewStore
    /// FEAT-031: cut candidate stripes kept after the cleanup popup closes.
    var speechCleanupCoordinator: SpeechCleanupCoordinator? = nil
    let waveformSpeechRegionLoadState: WaveformSpeechRegionLoadState
    let waveformSpeechRanges: [WaveformSpeechRange]
    let timelineCutBoundaryCandidates: TimelineCutBoundaryCandidateStore
    // Owner-approved commercial-NLE UX candidate: user timeline markers.
    var timelineMarkers: [TimelineMarker] = []
    var onJumpToAdjacentTimelineMarker: (_ forward: Bool) -> Void = { _ in }
    var onAddMarkerAtFrame: (_ frame: Int) -> Void = { _ in }
    var onCreateTimelineMarkerAtFrame: (_ frame: Int) -> TimelineMarker? = { _ in nil }
    var onRemoveTimelineMarker: (_ markerID: String) -> Void = { _ in }
    var onUpdateTimelineMarkerMemo: (_ markerID: String, _ memo: String, _ chapterTitle: String) -> Void = { _, _, _ in }
    var onMoveTimelineMarker: (_ markerID: String, _ destinationFrame: Int) -> TimelineMarkerMoveResult = { _, _ in .missing }
    var cutBoundaryEditingEnabled = false
    var onCutBoundaryDragEnded: (_ fromFrame: Int, _ toFrame: Int) -> Void = { _, _ in }
    var onCutBoundaryAdd: (_ frame: Int) -> Void = { _ in }
    var onCutBoundaryDelete: (_ frame: Int) -> Void = { _ in }
    let nleTimelineClips: [AISSProjectMappedClip]
    /// Where hidden clips collapsed to, in drawn frames (FEAT-027), and the tap
    /// that puts one back. Empty while nothing is hidden.
    var nleHiddenClipMarkers: [NLETimelineHiddenMarker] = []
    var onRestoreHiddenNLEClip: (String) -> Void = { _ in }
    var nleClipTransitions: [NLEClipTransition] = []
    var nleClipTransitionProjection: NLEClipTransitionProjection? = nil
    var nleClipTransitionProjectionKey: NLEClipTransitionProjectionKey? = nil
    var onWillPresentPopup: () -> Void = {}
    var onEditNLEClipTransition: (NLEClipTransitionPair) -> Void = { _ in }
    var onDeleteNLEClipTransition: (NLEClipTransitionPair) -> Void = { _ in }
    var onResizeNLEClipTransition: (NLEClipTransitionPair, Int, Bool) -> Void = { _, _, _ in }
    var onBeginNLEClipInPlaceReorder: (String) -> Bool = { _ in false }
    var onMoveNLEClipInPlaceReorder: (String, Int) -> Bool = { _, _ in false }
    var onEndNLEClipInPlaceReorder: (_ cancelled: Bool) -> Void = { _ in }
    /// Sources the 영상 정보 popup reads metadata from, paired with the runtime
    /// asset the model resolved for each of them. A closure, not a value: the
    /// card asks for it once when it appears, so a heavily split timeline never
    /// pays for the sweep on every editor render.
    var resolveVideoInfoSourceReferences: () -> [VideoInfoUsedSourceReference] = { [] }
    let selectedNLEClipID: String?
    let isPlayheadSnapped: Bool
    let subtitleStyleSettings: SubtitleStyleSettings
    let isPremiumActive: Bool
    let featureAccessSnapshot: FeatureAccessSnapshot
    let internalBuildConfiguration: InternalBuildConfiguration?
    let showsSTT2CandidateControls: Bool
    let editorInterfaceSettings: EditorInterfaceSettings
    var effectiveEditorInterfaceSettings: EditorInterfaceSettings {
        editorInterfaceSettings
    }
    let isVideoLoaded: Bool
    let isSubtitleVideoExportInProgress: Bool
    let subtitleVideoExportOperation: SubtitleVideoExportProgressOperation?
    let subtitleVideoExportProgress: Double
    let playbackClockIsPlaying: Bool
    let isPlaying: Bool
    let isSelectedSubtitleLoopPlaybackActive: Bool
    let activeSubtitleText: String
    let activeSubtitleSegment: SubtitleSegment?
    let onOpenFiles: () -> Void
    let onOpenVideo: () -> Void
    let onOpenProjectFile: () -> Void
    var onImportProjectFile: () -> Void = {}
    var onPresentProjectExport: () -> Void = {}
    let onOpenRecentProject: (RecentProjectEntry) -> Void
    let onRemoveRecentMediaSession: (RecentProjectEntry) -> Void
    let onJumpBackward: () -> Void
    let onStepBackwardFrame: () -> Void
    let onTogglePlayback: () -> Void
    let onTogglePlaybackPreservingEditing: () -> Void
    let onToggleSelectedSubtitleLoopPlayback: () -> Void
    let onStepForwardFrame: () -> Void
    let onStepFrames: (Int) -> Void
    let onJumpForward: () -> Void
    let onSeekZero: () -> Void
    let onPreviewFrameJump: (Int) -> Void
    let onCancelPreviewedFrameJump: (Int) -> Void
    let onSeekToFrame: (Int) -> Void
    var projectDisplayName: String = ""
    let onUpdateVideoCanvasDisplaySettings: (VideoCanvasDisplaySettings) -> Void
    var onPreviewVideoCanvasDisplaySettings: ((VideoCanvasDisplaySettings) -> Void)? = nil
    var onCommitCanvasAdjustment: ((VideoCanvasDisplaySettings) -> Void)? = nil
    let onApplyVideoCanvasDisplaySettingsToAllClips: (VideoCanvasDisplaySettings) -> Void
    let onSelectNLEClip: (String) -> Void
    var onSelectNLEClipForScrub: (String) -> Void = { _ in }
    let onClearNLEClipSelection: () -> Void
    let onSplitNLEClip: (String, Int) -> Bool
    let onAdjustSelectedNLEClip: (
        NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        NLEMulticlipTimelinePlanner.ClipAdjustmentDirection,
        Int
    ) -> Bool
    let onClipTrimLivePreviewEvent: (NLEClipTrimLivePreviewEvent) -> Void
    /// Owner 2026-07-25 ("컷 길이 조정 자석 스냅"): static snap targets for a
    /// clip-trim boundary drag, resolved by the model ONCE at handle touch-down
    /// so the drag magnetizes to the exact candidate set the release commit
    /// (`adjustSelectedNLEClip`) re-snaps with.
    var onResolveClipTrimSnapCandidates: () -> [SubtitleBoundarySnapCandidate] = { [] }
    let onCloseSelectedNLEClipPreviousGap: (String) -> Bool
    let onMoveNLEClip: (String, Int) -> Bool
    let onSelectedNLEClipMergeProposal: (
        NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        Int?
    ) -> NLEMulticlipTimelinePlanner.ClipMergeProposal?
    let onMergeNLEClipProposal: (NLEMulticlipTimelinePlanner.ClipMergeProposal) -> Bool
    let onDeleteNLEClipMergeProposal: (NLEMulticlipTimelinePlanner.ClipMergeProposal) -> Bool
    let onJoinNLEClipBoundaryNearPlayhead: (Int, Int, String) -> Bool
    let onOpenVideoInfo: () -> Void
    let videoPlayerClipHideTarget: VideoPlayerClipHideTarget?
    let allowsVideoPlayerClose: Bool
    let onCloseVideo: () -> Void
    let onDeleteNLEClipFromVideoPlayer: () -> Void
    let onPausePlaybackForTimelineInteraction: () -> Void
    var onEditSpeakerAvatar: (
        _ segmentID: UUID,
        _ lineIndex: Int,
        _ choice: SpeakerAvatarEditChoice,
        _ scope: SpeakerAvatarEditScope
    ) -> Void = { _, _, _, _ in }
    /// TXTDCR1205: decoration drawn over the video; nil keeps it off.
    var decorCanvas: DecorCanvasBinding? = nil
    @Environment(\.agentClipBridge) var agentToolBridge
    /// EMOCNV1209: the Emoticon Canvas row and its menus; nil keeps them off.
    var decorTab: DecorTabBinding? = nil
    let onPrepareTimelineNavigationMemorySnapshot: () -> Void
    let onTimelineInteractionAnchorFrame: () -> Int
    let onScrubTimelineNavigationToFrame: (Int, Bool, Bool, Bool, Bool, Bool) -> Void
    let onSaveSRT: () -> Void
    let onExportFCPXML: (FinalCutProjectExportVideoMode) -> Void
    let onExportLuma: () -> Void
    // Q2 YouTube chapter export (markers -> "m:ss title" -> clipboard + share).
    // Owner P2 #2: opens the chapter navigation list panel (jump to chapter).
    var isChapterNavigationListPresented: Bool = false
    var onDismissChapterNavigationList: () -> Void = {}
    var onShowYouTubeChapterList: () -> Void = {}
    var chapterNavigationEntries: () -> [ChapterNavigationEntry] = { [] }
    var chapterNavigationCurrentFrame: () -> Int = { 0 }
    var onSelectChapterNavigationEntry: (ChapterNavigationEntry) -> Void = { _ in }
    var onEditChapterNavigationEntry: (ChapterNavigationEntry) -> Void = { _ in }
    var onDeleteChapterNavigationEntry: (ChapterNavigationEntry) -> Void = { _ in }
    var onAddChapterAtPlayhead: () -> Void = {}
    var onCopyChapterNavigationList: () -> Void = {}
    let onCancelSubtitleVideoExport: () -> Void
    let onConfirmSpeakerTaggedSRTSave: (Bool) -> Void
    let onCancelSpeakerTaggedSRTSave: () -> Void
    let onConfirmSubtitleImportRepair: () -> Void
    let onCancelSubtitleImportRepair: () -> Void
    let onApplySubtitleStyle: (SubtitleStyleSettings) -> Void
    /// `STYPRS1104`: preset apply commits through the model's undoable adapter.
    var onApplySubtitleStylePreset: (SubtitleStylePreset) -> Void = { _ in }
    let onSaveAndExportSubtitleStyle: (
        SubtitleStyleFooterExportDestination,
        SubtitleStyleSettings,
        EditorInterfaceSettings.SubtitleSaveFormat
    ) -> Void
    let onLoadSubtitleStyleUserSettings: () -> SubtitleStyleSettings
    let onSaveSubtitleStyleUserSettings: (SubtitleStyleSettings) -> Void
    let onApplyEditorInterfaceSettings: (EditorInterfaceSettings) -> Void
    var onPreviewEditorInterfaceSettings: (EditorInterfaceSettings) -> Void = { _ in }
    var onCommitPreviewedEditorInterfaceSettings: (EditorInterfaceSettings) -> Void = { _ in }
    let onFactoryResetEditorSettings: () -> Void
    /// Call-time read of the model's settings — stale-snapshot immunity for
    /// write paths that must rebase on the latest value (popup save/dismiss).
    var latestEditorInterfaceSettings: (() -> EditorInterfaceSettings)? = nil
    /// Model-level scissors toggle (call-time read; see ContentViewModel).
    var onTogglePlayheadSliceAction: (() -> Void)? = nil
    let onLoadEditorInterfaceUserSettings: () -> Void
    let onSaveEditorInterfaceUserSettings: (EditorInterfaceSettings) -> Void
    let onApplyWordCorrections: (String?, WordCorrectionNote?) -> Void
    var onApplySubtitleLearningProposalBatch: (SubtitleLearningReviewedProposalBatch) -> Bool = {
        _ in false
    }
    // Phase 3 (A4 #11): trigger the English bilingual-translation prep (ABC button).
    let onPrepareEnglishTranslation: () -> Void
    let onRefreshSubtitleLint: () -> Void
    let temporaryWorkspaceUsage: TaptionTemporaryWorkspaceUsage
    let whisperModelStorageSummary: WhisperModelStorageSummary
    let onDeleteUnusedWhisperModels: () -> Void
    let onRefreshTemporaryWorkspaceUsage: () -> Void
    let onClearTemporaryWorkspace: () -> Void
    let onPrepareDiagnosticsLogPackage: () async throws -> URL
    /// Builds the same log package without any upload, for the offline
    /// 문제 신고 share sheet.
    let onPrepareBugReportLogPackage: () async throws -> URL
    /// The same sanitized text in memory, for review before consent.
    let onPrepareBugReportReviewText: () throws -> String
    let onHelp: () -> Void
    let onExit: () -> Void
    let onAdjustSubtitleBoundary: (UUID, SubtitleBoundaryEdge, Int) -> SubtitleSegmentMergeProposal?
    let onTabPressed: (String) -> SubtitleSegmentMergeProposal?
    let onTrackpadNearestSubtitleBoundaryPressed: (String) -> Bool
    let trackpadSegmentBoundaryIndex: TouchWidgetSegmentBoundaryIndex
    let timelineZoomScale: Double
    let onTimelineZoomScaleChanged: (Double) -> Void
    let timelineViewportContentOffsetX: Double
    let onTimelineViewportContentOffsetXChanged: (Double) -> Void
    let restoredTimelineSliceEditTarget: TimelineSliceEditTarget
    let onTimelineSliceEditTargetChanged: (TimelineSliceEditTarget) -> Void
    let onPlayheadSnapChanged: (Bool) -> Void
    let betaDeviceTestEditModeProbeRequestID: UUID?
    let betaDeviceTestEditModeProbeSegmentID: UUID?
    let onBetaDeviceTestEditModeProbeResolved:
        (UUID, Bool, String, BetaDeviceTestEditModeProbeEvidence) -> Void
    let betaDeviceTestVideoInfoProbeRequestID: UUID?
    let onBetaDeviceTestVideoInfoProbeResolved: (UUID, Bool, String) -> Void
    @State var keyboardHeight: CGFloat = 0
    /// Routing changes only after actual keyboard activity. `GCKeyboard` is a
    /// GameController registry and is deliberately not used here: a mouse can
    /// be registered there without providing a hardware typing keyboard.
    @State var isHardwareKeyboardConnected = false
    /// B-4: how `isHardwareKeyboardConnected` came to be true, plus the stamp
    /// that gives a notification-only presumption its clock.
    @State var hardwareKeyboardPresumptionSource: HardwareKeyboardPresumptionSource =
        .none
    @State var hardwareKeyboardPresumptionUptime: TimeInterval = 0
    var hardwareKeyboardPresumptionAge: TimeInterval {
        guard hardwareKeyboardPresumptionUptime > 0 else { return 0 }
        return max(0, ProcessInfo.processInfo.systemUptime - hardwareKeyboardPresumptionUptime)
    }
    var isHardwareKeyboardActiveForInputRouting: Bool {
        EditorCanvasDebugOverrides.resolvedHardwareKeyboardConnection(
            observedKeyboardActivity: isHardwareKeyboardConnected,
            forcesSoftwareKeyboardConnectionContract:
                EditorCanvasDebugOverrides.current.forceSoftwareKeyboardConnectionContract
        )
    }
    @StateObject var editorModeTransitionStore = EditorModeTransitionStore()
    /// PLB928R249: unobserved record of the last edit-follow target mirrored
    /// from the playback bus (no body invalidation on write).
    @State var editingFollowSelectionMirror = PlaybackEditingFollowSelectionMirror()

    var editorMode: EditorMode {
        editorModeTransitionStore.mode
    }

    var isSubtitleEditorTextFocused: Bool {
        editorMode.isSubtitleEditorTextFocused
    }
    var isTimelineSubtitleTextFocused: Bool {
        editorMode.isTimelineSubtitleTextFocused
    }
    var editingTimelineSubtitleID: UUID? {
        editorMode.editingTimelineSubtitleID
    }
    var editingSubtitleEditorID: UUID? {
        editorMode.editingSubtitleEditorID
    }
    @State var timelineSelectionFocusToken: String?
    @State var timelineSelectionFollowBehavior: TimelineSelectionFollowBehavior = .center
    @State var timelineNavigationFocusFrame: Int?
    @State var subtitleEditorScrollFollowSource: SubtitleEditorScrollFollowSource = .none
    // NLE interaction-state owner: gesture ticks publish through this
    // reference store and re-evaluate only the TimelineInteractionReader
    // fences, not the whole editor root body. ContentViewModel owns the
    // reference so physical diagnostics can drive the product path directly.
    let timelineInteraction: TimelineInteractionStateStore
    /// Full-screen app presentations (currently Help) must suspend both the
    /// SwiftUI editor and its UIWindow-installed UIKit recognizers.
    var isAppModalInputBlocked = false

    /// Non-reactive convenience accessors: value sites keep their existing
    /// spelling, reads are always fresh through the reference store, and the
    /// root body takes no SwiftUI dependency on gesture-tick churn.
    var timelineZoomState: TimelineZoomState {
        get { timelineInteraction.zoomState }
        nonmutating set { timelineInteraction.zoomState = newValue }
    }

    var timelineViewportState: TimelineViewportState {
        get { timelineInteraction.viewportState }
        nonmutating set { timelineInteraction.viewportState = newValue }
    }
    @State var pendingSubtitleSplitDraft: SubtitleSplitDraftState?
    @State var pendingSilencePlayheadAddDraft: SilencePlayheadAddDraftState?
    @State var pendingSubtitleMergeProposal: SubtitleSegmentMergeProposal?
    @State var subtitleMergeKeyboardSelection: SubtitleMergeProposalKeyboardSelection = .mergeSingle
    @State var pendingSubtitleSelectionAction: SubtitleSegmentSelectionActionState?
    @State var pendingPlayheadSliceAction: PlayheadSliceActionState?
    @State var pendingNLEClipMergeProposal: NLEMulticlipTimelinePlanner.ClipMergeProposal?
    @State var selectedNLEClipTransitionPair: NLEClipTransitionPair?
    @State var activeSubtitleSelectionMove: SubtitleSegmentSelectionActionState?
    @State var pendingVideoFrameJumpDraft: VideoFrameJumpDraftState?
    @State var pendingSubtitleTimeEditDraft: SubtitleTimeEditDraftState?
    @State var pendingTimelineMarkerMemo: TimelineMarker?
    // Owner P5': the playhead frame captured when the knob long-press opens the
    // action popup (nil = not presented).
    @State var playheadKnobActionFrame: Int?
    @State var isSubtitleStylePopupPresented = false
    @State var isEditorSettingsPopupPresented = false
    @Environment(\.finalierAISettingsRequest) private var finalierAISettingsRequest
    @State var isProjectMenuPopupPresented = false
    @State var isSubtitleStyleExportPopupPresented = false
    /// Phone Phase 1 (batch 2026-08-04 #10): 더보기 popup for the tab bar.
    @State var isPhoneMoreMenuPopupPresented = false
    /// IPHN019A1 stage 2: the iPhone pill height (and so its lift) follows the
    /// collapsed/expanded tools state.
    @ObservedObject var phoneToolsStore = PhoneEditorToolsExpansionStore.shared
    @ObservedObject var phoneSubtitleRowsStore = PhoneSubtitleRowsStore.shared
    @Environment(\.verticalSizeClass) private var phoneVerticalSizeClass

    /// iPhone portrait lets the preview run up through the status bar /
    /// Dynamic Island strip (owner 2026-10-20).
    var phoneBleedsTopSafeArea: Bool {
        // Keyboard editing uses its own layout (`.keyboardFocused`) that has no
        // bleed, so the top safe area must stay respected there.
        UIDevice.current.userInterfaceIdiom == .phone
            && phoneVerticalSizeClass == .regular
            && currentKeyboardFocusContext == .none
    }

    /// One rendered subtitle row (scales with the editor text size, unlike the
    /// static metric), so handle steps and layout rows stay one row each.
    var phoneSubtitleRowHeight: CGFloat {
        EditorTextScaleMetrics.editorSingleLineRowHeight(for: effectiveEditorInterfaceSettings)
    }

    var phoneIgnoredSafeAreaEdges: Edge.Set {
        let bleeds: Bool = phoneBleedsTopSafeArea
        let edges: Edge.Set = bleeds ? [.bottom, .top] : [.bottom]
        return edges
    }

    /// Widget frames for the current mode. Kept out of the geometry closure so
    /// the (very large) body stays within the type-checker budget.
    func layoutWidgetSpecs(
        size: CGSize,
        keyboardFocus: EditorKeyboardFocusContext,
        topReservedHeight: CGFloat,
        sourceAspectRatio: CGFloat?
    ) -> [EditorWidgetSpec] {
        EditorWidgetLayoutBuilder.specs(
            for: size,
            keyboardFocus: keyboardFocus,
            topReservedHeight: topReservedHeight,
            layoutPreference: effectiveEditorLayoutPreference,
            sourceAspectRatio: sourceAspectRatio,
            phoneExtraSubtitleRows: phoneSubtitleRowsStore.extraRows,
            phoneTopBleed: phoneTopBleed,
            phoneRowHeight: phoneSubtitleRowHeight
        )
    }

    func phoneHandleMaximumRows(for size: CGSize) -> Int {
        EditorWidgetLayoutBuilder.phoneAffordableExtraRows(
            for: size,
            topBleed: phoneTopBleed,
            rowHeight: phoneSubtitleRowHeight
        )
    }

    /// IPHNUX1107: portrait iPhone edits in the subtitle list and landscape on
    /// the timeline, the same surfaces the transport pencil uses.
    var phoneVerticalSizeClassIsRegular: Bool {
        phoneVerticalSizeClass == .regular
    }

    var phoneTopBleed: CGFloat {
        phoneBleedsTopSafeArea ? PhoneTransportPillPlacement.statusBarInset : 0
    }
    /// The merged 자동 자막 menu (Auto Caption + VAD + 컷 분석 + 화자 인식).
    @State var isWhisperRecognitionPopupPresented = false
    /// Tab the merged menu opens on. The bottom-menu entry opens Auto Caption;
    /// the screenshot/capture lane opens the VAD tab.
    @State var autoCaptionMenuInitialTab: WaveformVADRunPopupView.Tab = .autoCaption
    @State var editorSettingsInitialCategory: EditorSettingsPopupView.SettingsCategory = .control
    @State var isVoiceInputPanelPresented = false
    @State var voiceInputBoundaryStartFrame: Int?
    @State var isVideoInfoPopupPresented = false
    /// Mirrors the canvas-settings popover presentation, delivered by
    /// VideoPlayerPanelView's onCanvasControlsPresentationChanged callback,
    /// so the playhead widget overlay yields instead of covering the popover.
    @State var isVideoCanvasSettingsPopoverPresented = false
    @State var isVideoCanvasOutsideDismissArmed = false
    @State var videoCanvasSettingsInteractionFrame: CGRect?
    @State var subtitleSplitPopupInteractionFrame: CGRect?
    @State var subtitleSplitTrackpadInteractionFrame: CGRect?
    @State var touchWidgetTrackpadInteractionFrame: CGRect?
    @State var isWritingOnTrackpad = false
    @State private var playbackTransportFrames: [CGRect] = []
    @State private var handledBetaDeviceTestEditModeProbeRequestID: UUID?
    @State private var handledBetaDeviceTestVideoInfoProbeRequestID: UUID?
    @State var isPlayheadMovementVisualActive = false
    /// Owner (screenshot): which Home 최근 프로젝트 row carries the gold
    /// highlight. Starts on the most recent row — the shipped appearance — and
    /// only the touch widget's vertical drag moves it, so a project open or a
    /// hidden card leaves it back at the top.
    @State var homeRecentHighlightIndex = 0
    @State var isPlayheadSliceDragActive = false
    @State var trackpadSliceVisualOffsetY: CGFloat = 0
    @State var trackpadSliceGestureActions: [PlayheadSliceGestureAction] = []
    @State var timelineSliceEditTarget: TimelineSliceEditTarget = .subtitle
    @State var keyboardHideBeganWithActiveTextInput = false
    @State var keyboardWasVisibleDuringTextEditingSession = false
    @State var keyboardHideEventCount = 0
    @State var keyboardWillShowEventCount = 0
    @State var keyboardDidShowEventCount = 0
    // Owner (07-18): playback temporarily hands first responder from the
    // visible subtitle text view to the hidden retention field. The editing
    // session itself stays alive so playback stop can restore the caret on the
    // subtitle under the playhead without recreating the software keyboard.
    @State var playbackSuspendedEditingSurface: EditorEditingSurface?
    @State var playbackEditingSuspensionID: UUID?
    @State var playbackCaretRestoreOverrideID: UUID?
    @State var playbackCaretRestoreSurfaceOverride: EditorEditingSurface?
    @State var playbackCaretRestoreExplicitlySuppressesCaret = false
    // Owner (07-18, 355): guards the arm-for-playback-start window. The
    // suspension id is set before the retention claim, so a re-entrant callback
    // could otherwise consume the suspension via `resumePlaybackSuspendedCaret
    // IfPossible` before playback actually begins.
    @State var isSuspendingCursorForPlaybackStart = false
    // Owner (07-18, 355): when a programmatic playback-stop restore selects its
    // row, preserve the committed stop frame instead of seeking to the segment
    // start. Consumed once by `selectSubtitleFromEditor` for the matching row.
    @State var programmaticCaretRestoreSelection: ProgrammaticCaretRestoreSelection?
    @State var editorInteractionDebugSummary = ""
    @State var suppressTextEditingTransferForTimelineNavigationUntil: TimeInterval = 0
    @State var suppressTimelineInlineTextFocusDuringUserNavigation = false
    @State var activeEditorLayoutPreference: EditorWidgetLayoutPreference?
    @State var activeLandscapeEditingVideoStartX: CGFloat?
    @State var activeLandscapeEditingVideoBottomY: CGFloat?
    @State var liveSubtitleStyleSettings: SubtitleStyleSettings?
    @State var didRequestForcedSubtitleSplitPopup = false
    @State var didRequestForcedSilencePlayheadAddPopup = false
    @State var didRequestForcedSubtitleMergePopup = false
    @State var didRequestForcedNLEClipMergePopup = false
    @State var didRequestForcedSegmentLongPressMergePopup = false
    @State var didRequestForcedSegmentSelectionPopup = false
    @State var didRequestForcedSubtitleStylePopup = false
    @State var didRequestForcedEditorSettingsPopup = false
    @State var didRequestForcedVideoAnalysisPopup = false
    @State var didRequestForcedVoiceInputPanel = false
    @State var didRequestForcedVoiceInputSpeechPanel = false
    @State var didRequestForcedVoiceInputLiveVADPanel = false
    @State var didRequestForcedVideoFrameJumpPopup = false
    @State var didRequestForcedVideoInfoPopup = false
    @State var subtitleEditTextFocusTargetID: UUID?
    @State var pendingSubtitleEditTextFocusTask: Task<Void, Never>?
    // ipad-boundary-jump-rapid-keyboard-loss: logical editing-target state is
    // published synchronously; only responder acquisition is coalesced so a
    // rapid << / >> burst cannot thrash the text view.
    @State var pendingBoundaryJumpFocusTask: Task<Void, Never>?
    // Keyboard-notification collapse hold: while an editing session is alive
    // and no explicit hide is pending, a hide/collapsed-frame notification
    // must not zero `keyboardHeight` synchronously (that flip remounts the
    // whole normal/editing branch). The zero applies here only if the
    // keyboard has not returned within the settle window.
    @State var pendingKeyboardCollapseSettleTask: Task<Void, Never>?
    @State var pendingSyntheticTimelineSameSegmentBlurTask: Task<Void, Never>?
    @State var shouldInjectSyntheticTimelineSameSegmentBlur = false
    @State var didRequestForcedTimelineInlineEdit = false
    @State var didRequestForcedSubtitleEditorInlineEdit = false
    @State var diagnosticsLogPackageShareItem: DiagnosticsLogPackageShareItem?
    @State var diagnosticsLogExportSuccessMessage: String?
    @State var isDiagnosticsLogExportSuccessPresented = false
    @State var bugReportSentID: String?
    @State var diagnosticsLogExportErrorMessage: String?
    @State var isDiagnosticsLogExportErrorPresented = false
    @StateObject var textInputNavigationController = EditorTextInputNavigationController()
    @Environment(\.appUILocalization) var appUILocalization
    @Environment(\.batchCaptionQueueDocumentLocked) var isDocumentEditingBlocked
    @Environment(\.batchCaptionQueueMode) var isBatchCaptionQueueMode
    @Environment(\.batchCaptionQueueRunning) var isBatchCaptionQueueRunning
    @State var centerToastMessage: String?
    /// Placeholder substitutions applied AFTER localization — phone status
    /// toasts carry the same template/replacements contract as the iPad
    /// footer log so catalog lookups keep matching.
    @State var centerToastReplacements: [String: String] = [:]
    @State var centerToastDismissTask: Task<Void, Never>?

    var effectiveSubtitleStyleSettings: SubtitleStyleSettings {
        (liveSubtitleStyleSettings ?? subtitleStyleSettings).normalized
    }

    var activeKeyboardNavigationMode: KeyboardNavigationOverlayMode? {
        guard layoutKeyboardHeight > 80 else {
            return currentKeyboardFocusContext == .subtitleEditor ? .subtitleEditor
                : currentKeyboardFocusContext == .timeline ? .timeline : nil
        }
        switch currentKeyboardFocusContext {
        case .subtitleEditor:
            return .subtitleEditor
        case .timeline:
            return .timeline
        case .none:
            return nil
        }
    }

    var ignoresKeyboard: Bool {
        KeyboardNavigationOverlayPolicy.shouldIgnoreKeyboardSafeAreaDuringTextEditing(
            isSubtitleEditorTextFocused: isSubtitleEditorTextFocused,
            editingSubtitleEditorID: editingSubtitleEditorID,
            isTimelineSubtitleTextFocused: isTimelineSubtitleTextFocused,
            editingTimelineSubtitleID: editingTimelineSubtitleID
        )
    }

    var currentPlayheadVisualState: PlayheadVisualState {
        KeyboardConfig.shared.forcePlayheadMovementLock || isPlayheadMovementVisualActive ? .moving : .normal
    }

    var voiceInputBoundaryDraft: VoiceInputBoundaryDraftState {
        VoiceInputBoundaryDraftState(
            currentFrame: videoState.currentFrame,
            totalFrames: videoState.totalFrames,
            fps: videoState.normalizedFPS,
            startFrame: voiceInputBoundaryStartFrame
        )
    }

    var voiceInputMenuContext: VoiceInputMenuContext {
        VoiceInputMenuContextResolver.resolveContext(
            isVideoLoaded: isVideoLoaded,
            totalFrames: videoState.totalFrames,
            selectedSubtitleID: selectedSubtitleID,
            activeSubtitleID: activeSubtitleID,
            subtitles: timelineSubtitles,
            draftState: voiceInputBoundaryDraft,
            isVoiceInputPanelPresented: isVoiceInputPanelPresented,
            forceVoiceInputPanel: KeyboardConfig.shared.forceVoiceInputPanel,
            didRequestForcedVoiceInputPanel: didRequestForcedVoiceInputPanel,
            forceVoiceInputSpeechPanel: KeyboardConfig.shared.forceVoiceInputSpeechPanel,
            didRequestForcedVoiceInputSpeechPanel: didRequestForcedVoiceInputSpeechPanel,
            hasActiveSpeechSession: voiceInputSpeechSessionState != nil,
            forceVoiceInputLiveVADPanel: KeyboardConfig.shared.forceVoiceInputLiveVADPanel,
            didRequestForcedVoiceInputLiveVADPanel: didRequestForcedVoiceInputLiveVADPanel,
            hasActiveLiveVADSession: voiceInputLiveVADSessionState != nil
        )
    }

    var onPresentVoiceInputSpeechSession: (UUID) -> Void {
        editorCanvasActions.onPresentVoiceInputSpeechSession
    }

    var onPresentVoiceInputLiveVADSession: () -> Void {
        editorCanvasActions.onPresentVoiceInputLiveVADSession
    }

    var onConfirmVoiceInputSpeechSession: () -> Void {
        editorCanvasActions.onConfirmVoiceInputSpeechSession
    }

    var onCancelVoiceInputSpeechSession: () -> Void {
        editorCanvasActions.onCancelVoiceInputSpeechSession
    }

    var onCancelVoiceInputLiveVADSession: () -> Void {
        editorCanvasActions.onCancelVoiceInputLiveVADSession
    }

    var onStartVoiceScriptAuthoring: () -> Void {
        editorCanvasActions.onStartVoiceScriptAuthoring
    }

    var onStopVoiceScriptAuthoring: () -> Void {
        editorCanvasActions.onStopVoiceScriptAuthoring
    }

    var onSelectPreviousVoiceScriptSegment: () -> Void {
        editorCanvasActions.onSelectPreviousVoiceScriptSegment
    }

    var onSelectNextVoiceScriptSegment: () -> Void {
        editorCanvasActions.onSelectNextVoiceScriptSegment
    }

    var onRestartVoiceScriptRecording: () -> Void {
        editorCanvasActions.onRestartVoiceScriptRecording
    }

    var onToggleVoiceScriptRecording: () -> Void {
        editorCanvasActions.onToggleVoiceScriptRecording
    }

    var onBeginSubtitleBoundaryDrag: (UUID, SubtitleBoundaryEdge, SubtitleBoundaryDragBehavior) -> Void {
        editorCanvasActions.onBeginSubtitleBoundaryDrag
    }

    var onFinishSubtitleBoundaryDrag: (UUID, SubtitleBoundaryEdge, SubtitleBoundaryDragBehavior, Int) -> Void {
        editorCanvasActions.onFinishSubtitleBoundaryDrag
    }

    var onApplySubtitleSegmentUXCommitPlan:
        (SubtitleSegmentUXCommitPlan, SubtitleBoundaryEdge) -> Void {
        editorCanvasActions.onApplySubtitleSegmentUXCommitPlan
    }

    var onCancelSubtitleBoundaryDrag: () -> Void {
        editorCanvasActions.onCancelSubtitleBoundaryDrag
    }

    var onMergeSubtitleSegments: (SubtitleSegmentMergeProposal, SubtitleMergeStyle) -> Void {
        editorCanvasActions.onMergeSubtitleSegments
    }

    var onOverwriteSubtitleMergeProposal: (SubtitleSegmentMergeProposal) -> Void {
        editorCanvasActions.onOverwriteSubtitleMergeProposal
    }

    var onDeleteSubtitleMergeProposal: (SubtitleSegmentMergeProposal) -> Void {
        editorCanvasActions.onDeleteSubtitleMergeProposal
    }

    var onMergeSubtitleSelection: (SubtitleSegmentSelectionActionState, SubtitleMergeStyle) -> Void {
        editorCanvasActions.onMergeSubtitleSelection
    }

    var onOverwriteSubtitleSelection: (SubtitleSegmentSelectionActionState) -> Void {
        editorCanvasActions.onOverwriteSubtitleSelection
    }

    var onBeginSubtitleSelectionMove: (SubtitleSegmentSelectionActionState) -> Void {
        editorCanvasActions.onBeginSubtitleSelectionMove
    }

    var onFinishSubtitleSelectionMove: (SubtitleSegmentSelectionActionState, Int) -> Void {
        editorCanvasActions.onFinishSubtitleSelectionMove
    }

    var onDeleteSubtitleSelection: (SubtitleSegmentSelectionActionState) -> Void {
        editorCanvasActions.onDeleteSubtitleSelection
    }

    var onBeginSubtitleSegmentMove: (UUID) -> Void {
        editorCanvasActions.onBeginSubtitleSegmentMove
    }

    var onFinishSubtitleSegmentMove: (UUID, Int) -> Int? {
        editorCanvasActions.onFinishSubtitleSegmentMove
    }

    var onCancelSubtitleSegmentMove: (UUID) -> Void {
        editorCanvasActions.onCancelSubtitleSegmentMove
    }

    var voiceInputPresentationState: VoiceInputPresentationState {
        voiceInputMenuContext.presentationState
    }

    var voiceInputMenuState: VoiceInputMenuState {
        voiceInputMenuContext.menuState
    }

    var isVoiceInputPanelVisible: Bool {
        voiceInputSpeechSessionState != nil
    }

    var isVoiceInputBoundaryPanelVisible: Bool {
        voiceInputPresentationState.isBoundaryPanelVisible
    }

    var directVoiceInputTargetSegmentID: UUID? {
        voiceInputPresentationState.directTargetSegmentID
    }

    var currentKeyboardFocusContext: EditorKeyboardFocusContext {
        KeyboardNavigationOverlayPolicy.resolvedFocusContext(
            forcedMode: KeyboardConfig.shared.forcedKeyboardNavigationOverlayMode,
            activeRegisteredMode: textInputNavigationController.activeMode,
            forceKeyboardLayout: KeyboardConfig.shared.forceKeyboardLayout,
            isSubtitleEditorTextFocused: isSubtitleEditorTextFocused,
            editingSubtitleEditorID: editingSubtitleEditorID,
            isTimelineSubtitleTextFocused: isTimelineSubtitleTextFocused,
            editingTimelineSubtitleID: editingTimelineSubtitleID,
            keyboardHeight: layoutKeyboardHeight
        )
    }

    var subtitleListAllowsActiveAutoScroll: Bool {
        // Owner (07-18 v3): editing always centers; ordinary KEYBOARD-LESS
        // playback centers again (round-2 feedback restored it); only
        // keyboard-up non-editing playback stays still.
        (editorInputScene.allowsActiveSubtitleCentering || layoutKeyboardHeight <= 80)
            && pendingSubtitleSplitDraft == nil
            && pendingSilencePlayheadAddDraft == nil
            && pendingSubtitleMergeProposal == nil
            && pendingSubtitleSelectionAction == nil
            && pendingPlayheadSliceAction == nil
            && pendingNLEClipMergeProposal == nil
            && pendingTimelineMarkerMemo == nil
            && !isSubtitleStylePopupPresented
            && !isWhisperRecognitionPopupPresented
    }

    var isPendingSliceDraftInteractionPresented: Bool {
        pendingSubtitleSplitDraft != nil || pendingSilencePlayheadAddDraft != nil
    }

    var effectiveEditorLayoutPreference: EditorWidgetLayoutPreference? {
        KeyboardConfig.shared.forcedEditorLayoutPreference ?? activeEditorLayoutPreference
    }

    /// ui357-B1: the loaded source aspect ratio (width / height) driving the
    /// default pad-landscape video widget width so its chrome hugs the media
    /// frame with no left blank band; `nil` while unloaded so the 16:9 fallback
    /// applies.
    var loadedVideoSourceAspectRatio: CGFloat? {
        let resolution = videoState.resolution
        guard resolution.width.isFinite,
              resolution.height.isFinite,
              resolution.width > 0,
              resolution.height > 0 else {
            return nil
        }
        return resolution.width / resolution.height
    }

    var bottomMenuSelectionID: BottomMenuItemID? {
        BottomMenuSelectionPolicy.selectedItemID(
            for: BottomMenuSelectionState(
                hasUnsavedChanges: hasUnsavedPersistenceMetadataChanges,
                isSettingsPresented: isEditorSettingsPopupPresented,
                isProjectMenuPresented: isProjectMenuPopupPresented,
                isSubtitleExportPresented: isSubtitleStyleExportPopupPresented,
                isSubtitleStylePresented: isSubtitleStylePopupPresented,
                isAutoCaptionPresented: isWhisperRecognitionPopupPresented,
                isChapterListPresented: isChapterNavigationListPresented,
                isVoiceActive: voiceScriptState.isActive
                    || voiceInputSpeechSessionState != nil
                    || isVoiceInputPanelPresented
                    || voiceInputBoundaryStartFrame != nil
            )
        )
    }

    var body: some View {
        let _ = updateTextInputNavigationClosures()
        #if DEBUG
        let _ = NLEReactiveBodyInstrumentationPolicy.logReactiveBodyEval(
            surface: "editorCanvasView",
            playbackClockIsPlaying: isPlaying
        )
        #endif
        let editorContent = GeometryReader { proxy in
            let chromeStyle = effectiveEditorInterfaceSettings.palette
            let keyboardFocus = currentKeyboardFocusContext
            let baseLayoutMode = EditorWidgetLayoutBuilder.mode(for: proxy.size, keyboardFocus: .none)
            let usesPhonePortraitTopCompaction = baseLayoutMode == .phonePortrait
            let topReservedHeight = EditorTopBannerLayout.paidPublicReservedHeight(
                safeAreaTop: proxy.safeAreaInsets.top,
                legacyBannerVisible: false,
                usesPhonePortraitTopCompaction: usesPhonePortraitTopCompaction
            )
            let layoutKeyboardFocus = EditorWidgetLayoutBuilder.layoutFocusContextForEditorCanvas(
                keyboardFocus: keyboardFocus,
                size: proxy.size,
                topReservedHeight: topReservedHeight
            )
            let editorUIMode = editorUIMode(
                for: proxy.size,
                topReservedHeight: topReservedHeight,
                keyboardFocus: keyboardFocus
            )
            let layoutSize = EditorWidgetLayoutBuilder.availableSize(
                for: proxy.size,
                topReservedHeight: topReservedHeight
            )
            let videoSourceAspectRatio = loadedVideoSourceAspectRatio
            let specs = layoutWidgetSpecs(
                size: proxy.size,
                keyboardFocus: layoutKeyboardFocus,
                topReservedHeight: topReservedHeight,
                sourceAspectRatio: videoSourceAspectRatio
            )
            let widgetSpecs = keyboardLiftedWidgetSpecs(
                from: specs,
                topReservedHeight: topReservedHeight,
                containerHeight: proxy.size.height
            )
            let subtitleSegmentsWidgetFrame = widgetFrame(
                for: .subtitleSegments,
                from: widgetSpecs,
                topReservedHeight: topReservedHeight
            )
            let waveformWidgetFrame = waveformWidgetFrame(
                from: widgetSpecs,
                topReservedHeight: topReservedHeight
            )
            let bottomMenuWidgetFrame = bottomMenuWidgetFrame(
                from: widgetSpecs,
                topReservedHeight: topReservedHeight
            )
            let padLandscapeLayout = timelineInteraction.prepareNormalFrameLayout(
                containerSize: proxy.size,
                topReservedHeight: topReservedHeight,
                layoutPreference: effectiveEditorLayoutPreference,
                sourceAspectRatio: videoSourceAspectRatio
            )
            // Owner 2026-07-29 spec 7: the edit-mode ruler / clip / subtitle
            // segment / global-canvas heights are resolved from the SAME normal
            // mode layout this canvas already built, so they are provably the
            // same values rather than a separate percentage that drifted.
            let preparedLandscapeEditingKeyboardHeight = timelineInteraction
                .landscapeEditingKeyboardHeightForPreparation(
                    containerSize: proxy.size,
                    topReservedHeight: topReservedHeight,
                    liveKeyboardHeight: EditorFrameLayout
                        .landscapeEditingVisibleKeyboardHeight(
                            from: layoutKeyboardHeight
                        )
                )
            let landscapeEditingTimelineStackHeights = padLandscapeLayout.map { normalLayout in
                LandscapeEditingTimelineStackHeightPolicy.heights(
                    normalModeWaveformHeight: normalLayout.waveformHeight,
                    normalModeSegmentsPanelHeight: normalLayout.segmentsHeight,
                    segmentBlockHeight: EditorTextScaleMetrics.timelineSegmentBlockHeight(
                        for: editorInterfaceSettings
                    ),
                    availableFrameHeight: max(
                        1,
                        proxy.size.height
                            - topReservedHeight
                            - preparedLandscapeEditingKeyboardHeight
                            - EditorFrameLayout.landscapeEditingKeyboardSafetyInset
                    )
                )
            }
            let landscapeEditingControlColumnOnLeading = TimelineTrackpadControlColumnPolicy
                .showsControlColumnOnLeft(
                    toolColumnSide: editorInterfaceSettings.trackpadToolColumnSide
                )
            let preparedLandscapeEditingFrameLayout = timelineInteraction
                .prepareLandscapeEditingFrameLayout(
                    containerSize: proxy.size,
                    topReservedHeight: topReservedHeight,
                    liveKeyboardHeight: EditorFrameLayout.landscapeEditingVisibleKeyboardHeight(
                        from: layoutKeyboardHeight
                    ),
                    videoStartX: activeLandscapeEditingVideoStartX,
                    timelineStackBottomY: activeLandscapeEditingVideoBottomY,
                    sourceAspectRatio: videoSourceAspectRatio,
                    timelineStackHeights: landscapeEditingTimelineStackHeights,
                    controlColumnOnLeading: landscapeEditingControlColumnOnLeading
                )
            let landscapeEditingFrameLayout = editorUIMode == .landscapeEditing
                ? preparedLandscapeEditingFrameLayout
                : nil
            let activeSubtitleSegmentsWidgetFrame = landscapeEditingFrameLayout?
                .slot(for: .timelineStack)?
                .frame ?? subtitleSegmentsWidgetFrame
            let normalTransitionViewportWidth = padLandscapeLayout?
                .canvasSize.width
                ?? waveformWidgetFrame?.width
                ?? subtitleSegmentsWidgetFrame?.width
                ?? proxy.size.width
            let landscapeEditingTransitionViewportWidth =
                landscapeEditingFrameLayout?
                    .slot(for: .timelineStack)?.frame.width
            // Resolve the incoming branch's logical frame-to-X geometry before
            // SwiftUI constructs its retained timeline host.  Waiting for the
            // adjacent `onChange` let the new host seed once with the outgoing
            // viewport width, then redraw at the preserved width, which looked
            // like two subtitle timelines overlapping during either handoff.
            let _ = timelineInteraction
                .prepareModeTransitionPresentationIfNeeded(
                    transitionGeneration:
                        editorModeTransitionStore.transitionGeneration,
                    layoutMode: editorUIMode == .landscapeEditing
                        ? .landscapeEditing
                        : .embedded,
                    normalViewportWidth: normalTransitionViewportWidth,
                    landscapeEditingViewportWidth:
                        landscapeEditingTransitionViewportWidth,
                    playheadFrame: videoState.currentFrame,
                    totalFrames: timelineTotalFrames
                )

            ZStack(alignment: .topLeading) {
                if let landscapeEditingFrameLayout {
                    if topReservedHeight > 0 {
                        Color.clear
                            .frame(width: proxy.size.width, height: topReservedHeight)
                    }

                    TimelineInteractionReader(store: timelineInteraction) {
                        landscapeEditingFrameSurface(
                            layout: landscapeEditingFrameLayout,
                            containerHeight: proxy.size.height,
                            timelineStackHeights: landscapeEditingTimelineStackHeights
                        )
                    }
                } else {
                    VStack(spacing: 0) {
                        if topReservedHeight > 0 {
                            // Owner: the reserved strip is part of the ONE
                            // unified top menu-bar color.
                            Rectangle()
                                .fill(editorInterfaceSettings.palette.topMenuBarBackground)
                                .frame(height: topReservedHeight)
                                .ignoresSafeArea(edges: .top)
                        }

                        if EditorWidgetHostInteractionFencePolicy.isEnabled {
                            // Audit lever #1 (dark flag): per-widget interaction
                            // fences — a zoom/viewport publish re-evaluates only
                            // the widgets that consume it, not all six through
                            // the host's AnyView box.
                            EditorLayoutTransientPreviewHost(
                                committedSpecs: widgetSpecs,
                                committedLayout: padLandscapeLayout,
                                isEditing: editorMode.isEditing,
                                hidesCornerHandle: isVideoCanvasSettingsPopoverPresented,
                                content: { spec, renderedSpecs, previewLayout in
                                    AnyView(
                                        fencedWidgetView(
                                            for: spec.kind,
                                            editorUIMode: editorUIMode,
                                            padLandscapeLayout: previewLayout,
                                            renderedSpecs: renderedSpecs,
                                            topReservedHeight: topReservedHeight,
                                            containerHeight: proxy.size.height
                                        )
                                    )
                                },
                                onPreferenceCommitted: { preference in
                                    activeEditorLayoutPreference = preference
                                }
                            )
                            .frame(width: layoutSize.width, height: layoutSize.height)
                        } else {
                            TimelineInteractionReader(store: timelineInteraction) {
                                EditorLayoutTransientPreviewHost(
                                    committedSpecs: widgetSpecs,
                                    committedLayout: padLandscapeLayout,
                                    isEditing: editorMode.isEditing,
                                    hidesCornerHandle: isVideoCanvasSettingsPopoverPresented,
                                    content: { spec, renderedSpecs, previewLayout in
                                        AnyView(
                                            widgetView(
                                                for: spec.kind,
                                                editorUIMode: editorUIMode,
                                                padLandscapeLayout: previewLayout,
                                                renderedSpecs: renderedSpecs,
                                                topReservedHeight: topReservedHeight,
                                                containerHeight: proxy.size.height
                                            )
                                        )
                                    },
                                    onPreferenceCommitted: { preference in
                                        activeEditorLayoutPreference = preference
                                    }
                                )
                                .frame(width: layoutSize.width, height: layoutSize.height)
                            }
                        }
                    }
                }
                BetaDeviceTestProbeView(requestID: betaDeviceTestEditModeProbeRequestID) { requestID in
                    handleBetaDeviceTestEditModeProbe(requestID: requestID)
                }
                .frame(width: 0, height: 0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                BetaDeviceTestProbeView(requestID: betaDeviceTestVideoInfoProbeRequestID) { requestID in
                    handleBetaDeviceTestVideoInfoProbe(requestID: requestID)
                }
                .frame(width: 0, height: 0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                #if DEBUG
                Color.clear
                    .frame(width: 1, height: 1)
                    .accessibilityElement()
                    .accessibilityIdentifier("debug.external_keyboard_layout_contract")
                    .accessibilityValue(
                        "hardwareKeyboard \(isHardwareKeyboardActiveForInputRouting ? 1 : 0) | "
                            + "layoutKeyboardHeight \(Int(layoutKeyboardHeight.rounded())) | "
                            + "uiMode \(editorUIMode?.logValue ?? "fallback") | "
                            + "textEntryMode \(editorTextEntryMode.rawValue) | "
                            + "editing \(editorMode.isEditing ? 1 : 0)"
                    )
                    .allowsHitTesting(false)
                #endif
            }
            .overlay(alignment: .topLeading) {
                if landscapeEditingFrameLayout == nil {
                    TimelineInteractionReader(store: timelineInteraction) {
                        editorWidgetOverlay(
                            waveformWidgetFrame: waveformWidgetFrame,
                            subtitleSegmentsWidgetFrame: subtitleSegmentsWidgetFrame,
                            bottomMenuWidgetFrame: bottomMenuWidgetFrame,
                            containerHeight: proxy.size.height,
                            phonePreviewHandleBoundaryY: widgetFrame(
                                for: .videoPlayer,
                                from: widgetSpecs,
                                topReservedHeight: topReservedHeight
                            )?.maxY,
                            anchorsPhoneTransportPill: PhoneTransportPillPlacement.isActive(
                                    isPhoneIdiom: UIDevice.current.userInterfaceIdiom == .phone,
                                    editorUIMode: editorUIMode
                                )
                        )
                    }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
            .coordinateSpace(name: EditorCanvasRootCoordinateSpace.name)
            .overlayPreferenceValue(PlaybackTransportFramePreferenceKey.self) { frames in
                // Transport frames are already global, like every tour anchor.
                Color.clear.preference(
                    key: HelpCoreTutorialAnchorKey.self,
                    value: frames.first.map {
                        [HelpCoreTutorialAnchor.playbackTransport: $0]
                    } ?? [:]
                )
            }
            .overlayPreferenceValue(PlaybackSpeedSliderAnchorKey.self) { anchor in
                // SPDSLD1205: the playback speed slider above every editor lane.
                if let anchor {
                    GeometryReader { root in
                        PlaybackSpeedSliderOverlay(
                            anchor: anchor,
                            rootOrigin: root.frame(in: .global).origin,
                            rootSize: root.size
                        )
                    }
                }
            }
            .overlayPreferenceValue(HelpCoreTutorialGlobalFrameKey.self) { controlFrames in
                // The tour overlay draws in global space. Root-space frames are offset by
                // the canvas root's global origin, so convert them here, where it is known.
                GeometryReader { root in
                    let origin = root.frame(in: .global).origin
                    let rootFrames: [HelpCoreTutorialAnchor: CGRect] = [
                        HelpCoreTutorialAnchor.clipTimeline: waveformWidgetFrame,
                        HelpCoreTutorialAnchor.bottomMenu: bottomMenuWidgetFrame,
                    ]
                        .compactMapValues { $0 }
                        .mapValues { $0.offsetBy(dx: origin.x, dy: origin.y) }
                    Color.clear.preference(
                        key: HelpCoreTutorialAnchorKey.self,
                        value: controlFrames.merging(rootFrames) { _, root in root }
                    )
                }
            }
            .environment(\.playbackTransportFrames, playbackTransportFrames)
            .background(chromeStyle.appBackground)
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(chromeStyle.divider)
                    .frame(height: EditorTopChromePresentation.dividerHeight)
                    .accessibilityHidden(true)
            }
            // Geometry changes at the normal/editing branch boundary must be
            // published as one retained surface. An implicit animation here
            // keeps the old host alive while the new host is being mounted,
            // which briefly exposes duplicate subtitle bodies/borders and
            // makes the same frame appear to change width. Per-surface
            // retained animations remain owned by their interaction paths.
            .overlay(alignment: .topLeading) {
                phoneOutsideKeyboardEditDismissOverlay(
                    containerSize: proxy.size,
                    baseMode: baseLayoutMode
                )
            }
            .overlay(alignment: .topLeading) {
                softwareKeyboardEditingToolbar(
                    transportFrames: playbackTransportFrames,
                    containerFrame: proxy.frame(in: .global),
                    compactPreview: baseLayoutMode == .phonePortrait
                        ? widgetFrame(for: .videoPlayer, from: widgetSpecs,
                                      topReservedHeight: topReservedHeight)
                        : nil
                )
            }
            // Owner: the Home recents card sits BEHIND settings and every
            // other popup — applied before the popup overlays so later
            // overlays stack on top.
            .overlay(alignment: .topLeading) {
                if isHomeRecentProjectListVisible {
                    HomeRecentProjectsView(
                        entries: recentProjects,
                        highlightedIndex: homeRecentTrackpadState?.highlightedIndex ?? 0,
                        onOpenProject: onOpenRecentProject,
                        onRemoveMediaSession: onRemoveRecentMediaSession
                    )
                    .padding(
                        .top,
                        topReservedHeight
                            + EditorTopChromePresentation.topMenuBarHeight
                    )
                    .padding(.leading, HomeRecentProjectsCardMetrics.leadingInset)
                    .frame(
                        maxWidth: HomeRecentProjectsCardMetrics.width(
                            forContainerWidth: proxy.size.width
                        ),
                        alignment: .leading
                    )
                }
            }
            // UXD015H C9: first launch on iPad/regular width has no recents, so
            // Home showed nothing to tap. The card reuses the bottom menu's
            // own Open Files action (iPhone Home has its own cards).
            .overlay(alignment: .topLeading) {
                if isHomeScreen && recentProjects.isEmpty && baseLayoutMode != .phonePortrait {
                    homeEmptyOpenFilesCard
                        .padding(
                            .top,
                            topReservedHeight
                                + EditorTopChromePresentation.topMenuBarHeight
                        )
                        .padding(.leading, HomeRecentProjectsCardMetrics.leadingInset)
                        .frame(
                            maxWidth: HomeRecentProjectsCardMetrics.width(
                                forContainerWidth: proxy.size.width
                            ),
                            alignment: .leading
                        )
                }
            }
            .overlay {
                // Popup availability reads zoom state (e.g. fit-to-view
                // guards), so popups sit inside the interaction fence too.
                TimelineInteractionReader(store: timelineInteraction) {
                    popupOverlays()
                }
            }
            .onPreferenceChange(
                SubtitleSplitPopupInteractionFramePreferenceKey.self
            ) { frame in
                subtitleSplitPopupInteractionFrame = frame
            }
            .onPreferenceChange(
                SubtitleSplitTrackpadInteractionFramePreferenceKey.self
            ) { frame in
                subtitleSplitTrackpadInteractionFrame = frame
            }
            .onPreferenceChange(
                TouchWidgetTrackpadInteractionFramePreferenceKey.self
            ) { frame in
                touchWidgetTrackpadInteractionFrame = frame
            }
            .onPreferenceChange(PlaybackTransportFramePreferenceKey.self) { frames in
                if playbackTransportFrames != frames {
                    playbackTransportFrames = frames
                }
            }
            .onChange(of: pendingSubtitleSplitDraft?.id) { _, draftID in
                if draftID == nil {
                    subtitleSplitPopupInteractionFrame = nil
                    subtitleSplitTrackpadInteractionFrame = nil
                }
            }
            .overlay {
                subtitleSplitOutsideDismissOverlay()
            }
            .overlay {
                outsideEditorPanelDismissOverlay(subtitleSegmentsWidgetFrame: activeSubtitleSegmentsWidgetFrame)
            }
            .onPreferenceChange(
                VideoCanvasControlsInteractionFramePreferenceKey.self
            ) { frame in
                videoCanvasSettingsInteractionFrame = frame
            }
            // Observe taps without placing another hit-test surface above the
            // Canvas card. The previous four-rectangle overlay looked
            // transparent but still won UIKit delivery before the card's
            // sliders and buttons, leaving every visible control inert.
            .simultaneousGesture(
                SpatialTapGesture().onEnded { event in
                    guard isVideoCanvasSettingsPopoverPresented,
                          isVideoCanvasOutsideDismissArmed,
                          let videoCanvasSettingsInteractionFrame,
                          !videoCanvasSettingsInteractionFrame.insetBy(
                              dx: -4,
                              dy: -4
                          ).contains(event.location) else {
                        return
                    }
                    AutomationLogger.shared.log(
                        "video_canvas_settings_outside_dismissed",
                        fields: [
                            "excluded_min_x": .double(
                                Double(videoCanvasSettingsInteractionFrame.minX)
                            ),
                            "excluded_min_y": .double(
                                Double(videoCanvasSettingsInteractionFrame.minY)
                            ),
                            "excluded_width": .double(
                                Double(videoCanvasSettingsInteractionFrame.width)
                            ),
                            "excluded_height": .double(
                                Double(videoCanvasSettingsInteractionFrame.height)
                            ),
                            "status": .string("dismissed")
                        ]
                    )
                    NotificationCenter.default.post(
                        name: .taptionDismissVideoCanvasControls,
                        object: nil
                    )
                },
                including: .all
            )
            .background {
                Color.clear
                    .onChange(of: editorUIMode) { oldValue, newValue in
                        clearLandscapeEditingVideoStartXIfNeeded(
                            previousMode: oldValue,
                            currentMode: newValue
                        )
                        preservePlayheadViewportAcrossEditorModeTransition(
                            previousMode: oldValue,
                            currentMode: newValue,
                            // `widgetSpecs` is narrowed for the keyboard/edit
                            // density before this onChange runs. The normal
                            // logical owner is the unmodified landscape canvas,
                            // not that incoming edit-lane width.
                            normalViewportWidth:
                                normalTransitionViewportWidth,
                            landscapeEditingViewportWidth:
                                landscapeEditingTransitionViewportWidth
                                    ?? proxy.size.width
                        )
                    }
            }
        }
        .background(effectiveEditorInterfaceSettings.palette.appBackground)
        .environment(\.editorInterfaceSettings, effectiveEditorInterfaceSettings)
        .overlay(alignment: .topLeading) {
            if TimelineRulerCutBoundaryPinAccessibilityPolicy.isExposed {
                let frames = timelineCutBoundaryCandidates.candidates.map(\.frame).sorted()
                let value = frames.map(String.init).joined(separator: ",")
                Color.clear
                    .frame(width: 1, height: 1)
                    .id("cut-boundary-model-state-\(value)")
                    .accessibilityElement()
                    .accessibilityIdentifier("debug.cut_boundary_model_state")
                    .accessibilityValue("frames \(value)")
                    .allowsHitTesting(false)
            }
        }
        .overlay {
            EditorMultiFingerUndoRedoGestureLayer(
                onUndo: onUndoSubtitleEdit,
                onRedo: onRedoSubtitleEdit,
                canUndo: canUndoSubtitleEdit,
                canRedo: canRedoSubtitleEdit,
                isEnabled: !isAppModalInputBlocked && !isDocumentEditingBlocked && !isWritingOnTrackpad,
                triggersActionHaptics: editorInterfaceSettings.trackpadHapticsEnabled
            )
            .frame(width: 1, height: 1)
            .allowsHitTesting(false)
        }
        .overlay {
            KeyboardRetentionResponderView(controller: textInputNavigationController)
                .frame(width: 1, height: 1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .overlay {
            if !isWritingOnTrackpad { globalKeyboardShortcutOverlay }
        }
        .overlay {
            // Owner (07-18): scissors mode toggle needs an unmissable cue —
            // a centered 1s toast in addition to the bottom status log.
            // Phone Phase 1 (batch 2026-08-04 #10): status messages ride this
            // SAME lane as transient toasts, so failures borrow the footer
            // log's warning ink and templates localize with replacements.
            if let message = centerToastMessage {
                Text(appUILocalization.text(message, replacements: centerToastReplacements))
                    .font(.system(size: TaptionTypographyMetrics.panelTitleFontSize, weight: .semibold))
                    .foregroundStyle(
                        BottomMenuStatusPresentation.severity(for: message) == .failure
                            ? editorInterfaceSettings.palette.accentWarning
                            : editorInterfaceSettings.palette.primaryText
                    )
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .frame(maxWidth: 420)
                    .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
                    .transition(.opacity)
                    .allowsHitTesting(false)
                    .accessibilityIdentifier("toast.editor_center")
            }
        }
        // Phone Phase 1: the persistent BottomMenuStatusLogView left the phone
        // bottom bar, so BOTH status channels (the leaf `statusMessageStore`
        // and the template/replacements notification lane) are routed into the
        // center-toast lane. Observing inside `EditorPhoneStatusToastBridge`
        // keeps footer status updates from invalidating `EditorCanvasView`.
        .modifier(
            EditorPhoneStatusToastBridge(
                statusMessageStore: statusMessageStore,
                statusMessageOverride: statusMessageOverride,
                onMessageChanged: { presentPhoneStatusToast($0) }
            )
        )
        .onReceive(
            NotificationCenter.default.publisher(for: .taptionEditorStatusEvent)
        ) { notification in
            guard let message = notification.userInfo?[EditorStatusEventCenter.messageKey] as? String else {
                return
            }
            let replacements = notification.userInfo?[
                EditorStatusEventCenter.replacementsKey
            ] as? [String: String] ?? [:]
            presentPhoneStatusToast(message, replacements: replacements)
        }
        // Owner (07-18, KEYBOARD_INPUT_SCENES.md): with a hardware keyboard
        // attached, every editor text input swaps in an empty inputView —
        // the software keyboard can never appear in external scenes.
        .environment(
            \.suppressesSoftwareKeyboardForHardwareKeyboard,
            isHardwareKeyboardActiveForInputRouting
        )
        .environment(
            \.locksSoftwareKeyboardForPersistentEditing,
            keepsKeyboardLockedDuringTextEditing
        )
        .ignoresSafeArea(.container, edges: phoneIgnoredSafeAreaEdges)
        .modifier(
            SubtitleEditorKeyboardOverlayModifier(
                ignoresKeyboard: ignoresKeyboard
            )
        )
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { notification in
            updateKeyboardHeight(from: notification)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { notification in
            handleKeyboardWillShow(notification)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { notification in
            handleKeyboardDidShow(notification)
        }
        .modifier(
            EditorHardwareKeyboardObserverModifier(
                onConnectionCandidate: recordHardwareKeyboardConnectionCandidate,
                onActivity: recordHardwareKeyboardActivity,
                onDisconnect: recordHardwareKeyboardDisconnect
            )
        )
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            handleKeyboardWillHide()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidHideNotification)) { _ in
            finalizeKeyboardDismissIfNeeded()
        }
        .onAppear(perform: handleEditorCanvasAppear)
        .onChange(of: finalierAISettingsRequest.wrappedValue, initial: true) { _, request in
            guard request != nil, !isDocumentEditingBlocked else { return }
            editorSettingsInitialCategory = .ai
            isEditorSettingsPopupPresented = true
            finalierAISettingsRequest.wrappedValue = nil
        }
        .onDisappear(perform: handleEditorCanvasDisappear)
        .onChange(of: isDocumentEditingBlocked, initial: true) { _, locked in
            if !locked, finalierAISettingsRequest.wrappedValue != nil {
                editorSettingsInitialCategory = .ai
                isEditorSettingsPopupPresented = true
                finalierAISettingsRequest.wrappedValue = nil
            }
            guard locked else { return }
            commitAndExitSubtitleEditing(
                trigger: .softwareKeyboardHide,
                source: "batch_caption_queue_document_lock"
            )
            isEditorSettingsPopupPresented = false
            isSubtitleStylePopupPresented = false
            isSubtitleStyleExportPopupPresented = false
            liveSubtitleStyleSettings = nil
            isVideoCanvasSettingsPopoverPresented = false
            isVideoCanvasOutsideDismissArmed = false
            videoCanvasSettingsInteractionFrame = nil
            NotificationCenter.default.post(
                name: .taptionDismissVideoCanvasControls,
                object: nil
            )
        }
        .onChange(of: isEditorSettingsPopupPresented
            || isSubtitleStylePopupPresented || isSubtitleStyleExportPopupPresented) { _, presented in
            guard presented, isDocumentEditingBlocked else { return }
            isEditorSettingsPopupPresented = false
            isSubtitleStylePopupPresented = false
            isSubtitleStyleExportPopupPresented = false
            liveSubtitleStyleSettings = nil
        }
        .onChange(of: timelineSubtitles.count) { _, _ in
            requestForcedPopupFixturesIfNeeded()
        }
        .onChange(of: editorSubtitles.count) { _, _ in
            requestForcedPopupFixturesIfNeeded()
        }
        .onChange(of: editorMode.isEditing) { _, isEditing in
            // The `ui_surface_visibility_check` epoch is advanced by the SINGLE
            // writer in `EditorMode.publish`, before `mode` publishes. Advancing
            // it again here made two epochs per real normal↔editing crossing, so
            // a surface that re-evaluated on both sides emitted two rows for one
            // transition and the phase numbering counted every crossing twice.
            onEditingModeChanged(isEditing)
        }
        .onChange(of: isPlaying) { oldValue, newValue in
            if !newValue {
                applyDeferredPlaybackEditingSessionSelection()
            } else {
                editingFollowSelectionMirror.hasAppliedPlaybackSessionSelection = false
                editingFollowSelectionMirror.deferredSessionSelectionID = nil
            }
            handlePlaybackStateChangedForTimelineTextFocus(
                wasPlaying: oldValue,
                isPlaying: newValue
            )
            if !newValue {
                // After this update's selection handler has consumed the stop
                // commit, drop the mirror so a later manual selection of the
                // same row is never mistaken for it.
                let mirror = editingFollowSelectionMirror
                DispatchQueue.main.async {
                    mirror.lastMirroredID = nil
                    mirror.releasedSelectionID = nil
                }
            }
        }
        .onReceive(PlaybackActiveSubtitleVisualTransactionBus.publisher) { transaction in
            // Edit-session playback keeps `selectedSubtitleID` pending while
            // playing; mirror the live target exactly where the selection
            // observer used to receive it.
            guard transaction.carriesEditingFollowSelection else { return }
            editingFollowSelectionMirror.lastMirroredID = transaction.editingFollowSelectionID
            if let released = transaction.editingFollowReleasedSelectionID {
                editingFollowSelectionMirror.releasedSelectionID = released
            }
            // PLB928R249 #3: once this run holds the playback visual selection,
            // a boundary only records its target; republishing the edit session
            // per boundary re-evaluated the whole editor canvas.
            if deferPlaybackEditingSessionSelectionIfPossible(
                transaction.editingFollowSelectionID
            ) {
                return
            }
            handleSelectedSubtitleIDChange(
                oldValue: transaction.previousSubtitleID,
                newValue: transaction.editingFollowSelectionID
            )
            if isPlaying, editorMode.isEditing,
               let id = transaction.editingFollowSelectionID,
               editableTimelineTextTargetID(id) != nil {
                editingFollowSelectionMirror.hasAppliedPlaybackSessionSelection = true
            }
        }
        .onChange(of: videoState.totalFrames) { _, _ in
            requestForcedVideoDependentPopupsIfNeeded()
        }
        .onChange(of: isVideoLoaded) { _, _ in
            requestForcedVideoDependentPopupsIfNeeded()
        }
        // Owner (screenshot): the moment a project opens or the Home card
        // hides, the touch widget returns to its shipped contracts and the
        // highlight returns to the shipped default row.
        .onChange(of: isHomeRecentProjectListVisible) { _, isVisible in
            if !isVisible {
                homeRecentHighlightIndex = 0
            }
        }
        .modifier(
            HomeRecentProjectHighlightReconciliationModifier(
                entryIDs: recentProjects.map(\.id),
                highlightedIndex: $homeRecentHighlightIndex
            )
        )
        .onChange(of: textInputNavigationController.isKeyboardRetentionActive) { oldValue, newValue in
            if oldValue && !newValue {
                if preserveKeyboardForLockedEditingIfNeeded() {
                    return
                }
                if keyboardHeight <= 80 {
                    finalizeKeyboardDismissIfNeeded()
                }
            }
        }
        .onChange(of: selectedSubtitleID) { oldValue, newValue in
            let mirror = editingFollowSelectionMirror
            // PLB928R249: the edit-follow release to nil and the stop commit
            // of the target the bus already delivered are not new selections.
            if newValue == nil, let released = mirror.releasedSelectionID, oldValue == released {
                mirror.releasedSelectionID = nil
                return
            }
            if !isPlaying, oldValue == nil, let committed = newValue,
               committed == mirror.lastMirroredID {
                mirror.lastMirroredID = nil
                applyDeferredPlaybackEditingSessionSelection()
                return
            }
            if !isPlaying {
                // A real paused selection supersedes any boundary target.
                mirror.deferredSessionSelectionID = nil
            }
            handleSelectedSubtitleIDChange(oldValue: oldValue, newValue: newValue)
        }
        .onChange(of: subtitleEditHistoryFocusTarget) { _, newValue in
            applySubtitleEditHistoryFocusTarget(newValue)
        }
        .onChange(of: currentKeyboardFocusContext) { _, newValue in
            if newValue == .none {
                guard !textInputNavigationController.shouldPreserveFocusTransitionState else {
                    logEditorInteractionTrace(
                        action: "keyboard_focus_context",
                        phase: "none_preserved_transition_state",
                        source: "keyboard",
                        flush: true
                    )
                    return
                }
                // Like every other teardown clearer (the did-hide finalize and
                // the editing→normal transition), this focus-context teardown
                // must carry the explicit-hide state through `clear()`. The
                // default argument dropped the session withhold armed by the
                // responder's typed Hide, and 36 ms later retention re-claimed
                // first responder and re-summoned the dismissed keyboard
                // (device session 962536F5, 22:45:00.789 → 00.825 → 01.336
                // 460 pt re-show flash).
                textInputNavigationController.clear(
                    preservingExplicitKeyboardHide:
                        textInputNavigationController
                            .isExplicitKeyboardHideSuppressionActive
                )
                logEditorInteractionTrace(
                    action: "keyboard_focus_context",
                    phase: "none_cleared_navigation_controller",
                    source: "keyboard",
                    flush: true
                )
            }
        }
        // The root body takes no dependency on the interaction store, so
        // zoom sync listens to the store's publisher directly. The closure
        // only schedules the store-owned debounce (no root @State writes),
        // keeping pinch ticks from re-evaluating the editor root.
        .modifier(
            EditorTimelineWorkspaceSynchronizationModifier(
                timelineInteraction: timelineInteraction,
                publishedZoomScale: timelineZoomScale,
                publishedViewportContentOffsetX: timelineViewportContentOffsetX,
                restoredEditTarget: restoredTimelineSliceEditTarget,
                onZoomTick: handleTimelineZoomStateTick,
                onViewportTick: handleTimelineViewportStateTick,
                onEditTargetChanged: { timelineSliceEditTarget = $0 }
            )
        )
        .diagnosticsLogSharePresentation(
            shareItem: $diagnosticsLogPackageShareItem,
            successMessage: $diagnosticsLogExportSuccessMessage,
            isSuccessPresented: $isDiagnosticsLogExportSuccessPresented,
            sentReportID: $bugReportSentID,
            errorMessage: $diagnosticsLogExportErrorMessage,
            isErrorPresented: $isDiagnosticsLogExportErrorPresented
        )

        return editorContent
        .allowsHitTesting(!isWritingOnTrackpad)
        .accessibilityHidden(isWritingOnTrackpad)
        .overlay { handwritingTrackpadOverlay }
        .onChange(of: isVideoLoaded) { _, loaded in
            if !loaded { isWritingOnTrackpad = false }
        }
        .accessibilityElement(children: .contain)
        .accessibilityValue(editorAccessibilityValue)
        .accessibilityIdentifier("screen.editor")
        .overlay(alignment: .topLeading) {
            if ProcessInfo.processInfo.environment["AISS_ENABLE_KEYBOARD_HIDE_DEBUG"] == "1" {
                Button(appUILocalization.text("Editor diagnostics")) {}
                    .buttonStyle(.plain)
                    .font(.system(size: 1))
                    .frame(width: 2, height: 2)
                    .clipped()
                    .disabled(true)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(
                        appUILocalization.text("Editor diagnostics")
                    )
                    .accessibilityIdentifier("debug.editor.metrics")
                    .accessibilityValue(editorAccessibilityValue)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .betaDeviceTestClipEditTargetRequested)) { _ in
            guard ProcessInfo.processInfo.environment["TAPTION_BETA_DEVICE_TEST"] == "1" else { return }
            focusClipSliceEditTarget(source: "beta_device_test_hook")
        }
        .environment(\.appKeyboardShortcutOverrides, keyboardShortcutOverrides)
    }

    private var editorAccessibilityValue: String {
        let overlapValue = overlappingSubtitleIDs.isEmpty
            ? "overlap 0"
            : "overlap \(overlappingSubtitleIDs.count)"
        guard ProcessInfo.processInfo.environment["AISS_ENABLE_KEYBOARD_HIDE_DEBUG"] == "1" else {
            return overlapValue
        }
        let subtitles = timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles
        let selectedIndex = selectedSubtitleID.flatMap { id in
            subtitles.first(where: { $0.id == id })?.index
        } ?? -1
        let editingTimelineIndex = editingTimelineSubtitleID.flatMap { id in
            subtitles.first(where: { $0.id == id })?.index
        } ?? -1
        let routesSpecialNavigationToTextEditing =
            editingTimelineSubtitleID != nil
            || textInputNavigationController.shouldRouteSpecialNavigationToTextEditing
        return [
            overlapValue,
            "keyboardHide \(keyboardHideEventCount)",
            "keyboardWillShow \(keyboardWillShowEventCount)",
            "keyboardDidShow \(keyboardDidShowEventCount)",
            "editingSession \(editorMode.isEditing ? 1 : 0)",
            "editingSurface \(editorMode.activeEditingSession.map { "\($0.surface)" } ?? "normal")",
            "route \(routesSpecialNavigationToTextEditing ? 1 : 0)",
            "controllerRoute \(textInputNavigationController.shouldRouteSpecialNavigationToTextEditing ? 1 : 0)",
            "retain \(textInputNavigationController.isKeyboardRetentionActive ? 1 : 0)",
            "retentionResponder \(textInputNavigationController.keyboardRetentionTextFieldIsFirstResponderForDiagnostics ? 1 : 0)",
            "activeReg \(textInputNavigationController.hasAnyActiveTextInputRegistration ? 1 : 0)",
            "focusedReg \(textInputNavigationController.hasFocusedTextInputRegistration ? 1 : 0)",
            "textResponder \(textInputNavigationController.activeTextViewIsFirstResponderForDiagnostics ? 1 : 0)",
            "visibleSession \(keyboardWasVisibleDuringTextEditingSession ? 1 : 0)",
            "hardwareKeyboard \(isHardwareKeyboardActiveForInputRouting ? 1 : 0)",
            "layoutKeyboardHeight \(Int(layoutKeyboardHeight.rounded()))",
            "pending \(textInputNavigationController.pendingSubtitleEditorTransferTargetID != nil ? 1 : 0)",
            "acquire \(textInputNavigationController.hasPendingSubtitleEditorFocusAcquisition ? 1 : 0)",
            "selectedIndex \(selectedIndex)",
            "editingTimelineIndex \(editingTimelineIndex)",
            "editingTimeline \(editingTimelineSubtitleID != nil ? 1 : 0)",
            "forceTimeline \(KeyboardConfig.shared.forceTimelineInlineEdit ? 1 : 0)",
            "didForceTimeline \(didRequestForcedTimelineInlineEdit ? 1 : 0)",
            "editorCount \(editorSubtitles.count)",
            "timelineCount \(timelineSubtitles.count)",
            "drawnTotal \(timelineTotalFrames)",
            // FEAT-027 / DEX-177. The strip is handed this clip list; a device
            // test that sees two clip boxes with a gap between them cannot tell
            // whether the gap is in these frames or in the layout that maps them,
            // so both sides publish what they were given.
            "drawnClips \(nleTimelineClips.map { "\($0.timelineStartFrame)-\($0.timelineEndFrame)" }.joined(separator: ","))",
            "hiddenMarkers \(nleHiddenClipMarkers.map { "\($0.displayFrame)x\($0.clipCount)" }.joined(separator: ","))",
            "lastTrace \(editorInteractionDebugSummary)"
        ].joined(separator: " | ")
    }

    private func handleEditorCanvasAppear() {
        requestForcedPopupFixturesIfNeeded()
        if !editorMode.isEditing {
            editorModeTransitionStore.updateNormalSelection(selectedSubtitleID)
        }
        onEditingModeChanged(editorMode.isEditing)
        logEditorInteractionTrace(
            action: "editor_canvas",
            phase: "appeared",
            source: "view_lifecycle",
            fields: [
                "render_spine_enabled": .bool(TimelineRenderSpinePolicy.isEnabled),
                "hardware_keyboard_present": .bool(GCKeyboard.coalesced != nil)
            ]
        )
        timelineInteraction.restoreWorkspace(
            zoomScale: timelineZoomScale,
            viewportContentOffsetX: timelineViewportContentOffsetX
        )
        timelineSliceEditTarget = restoredTimelineSliceEditTarget
    }

    private func handleTimelineZoomStateTick(_ newValue: TimelineZoomState) {
        timelineInteraction.scheduleZoomScalePropagation(
            scale: newValue.scale,
            publishedScale: timelineZoomScale,
            onSettled: { scale in
                onTimelineZoomScaleChanged(scale)
            }
        )
    }

    private func handleTimelineViewportStateTick(_ newValue: TimelineViewportState) {
        timelineInteraction.scheduleViewportOffsetPropagation(
            offsetX: newValue.contentOffsetX,
            publishedOffsetX: timelineViewportContentOffsetX,
            onSettled: { offsetX in
                onTimelineViewportContentOffsetXChanged(offsetX)
            }
        )
    }

    private func handleEditorCanvasDisappear() {
        let _ = logKeyboardLifecycleFunction()
        // Surface teardown is not edit intent. Keep the logical editor mode;
        // a later remount will rebuild responder registrations for the same
        // session instead of manufacturing an editing -> normal transition.
        cancelDeferredSubtitleEditTextFocus()
        subtitleEditTextFocusTargetID = nil
        keyboardHideBeganWithActiveTextInput = false
        keyboardWasVisibleDuringTextEditingSession = false
        textInputNavigationController.clear()
        textInputNavigationController.clearLifecycleCallbacks()
        timelineInteraction.flushZoomScalePropagation(
            publishedScale: timelineZoomScale,
            onSettled: { scale in
                onTimelineZoomScaleChanged(scale)
            }
        )
        timelineInteraction.flushViewportOffsetPropagation(
            publishedOffsetX: timelineViewportContentOffsetX,
            onSettled: { offsetX in
                onTimelineViewportContentOffsetXChanged(offsetX)
            }
        )
    }

    private func handleKeyboardWillHide() {
        let _ = logKeyboardLifecycleFunction()
        keyboardHideEventCount += 1

        let keyboardHeightBeforeNotification = keyboardHeight
        let collapseDeferred = defersKeyboardCollapseForLiveEditingSession
        if collapseDeferred {
            // A live session's will-hide is UIKit responder churn until the
            // settle window proves otherwise; zeroing here flips
            // `editorUIMode` and remounts the normal/editing branch.
            scheduleKeyboardCollapseSettle(source: "keyboard_will_hide")
        } else {
            keyboardHeight = 0
        }
        let boundaryDragKeyboardPreservationActive =
            textInputNavigationController.isBoundaryDragKeyboardPreservationActive
        let activeTextViewIsFirstResponder =
            textInputNavigationController.activeTextViewIsFirstResponderForDiagnostics
        let keyboardRetentionTextFieldIsFirstResponder =
            textInputNavigationController.keyboardRetentionTextFieldIsFirstResponderForDiagnostics
        let hasAnyActiveTextInputRegistration =
            textInputNavigationController.hasAnyActiveTextInputRegistration
        let keyboardWillHideContext = KeyboardHideContextClassifier.classify(
            boundaryDragKeyboardPreservationActive: boundaryDragKeyboardPreservationActive,
            activeTextViewIsFirstResponder: activeTextViewIsFirstResponder,
            keyboardRetentionTextFieldIsFirstResponder:
                keyboardRetentionTextFieldIsFirstResponder,
            hasAnyActiveTextInputRegistration: hasAnyActiveTextInputRegistration
        ).rawValue

        // UIKeyboard notifications report layout/responder consequences only.
        // They never prove a user exit intent; the responder's typed Hide token
        // and the pencil callback are the two terminal owners.
        logEditorInteractionTrace(
            action: "keyboard_hide",
            phase: "will_hide_notification_observed",
            source: "keyboard_notification",
            fields: [
                "keyboard_hide_event_count": .int(keyboardHideEventCount),
                "keyboard_height_before_notification": .double(
                    Double(keyboardHeightBeforeNotification)
                ),
                "keyboard_height_after_notification": .double(Double(keyboardHeight)),
                "collapse_deferred_for_live_session": .bool(collapseDeferred),
                "keyboard_will_hide_context": .string(keyboardWillHideContext),
                "active_text_view_is_first_responder": .bool(
                    activeTextViewIsFirstResponder
                ),
                "keyboard_retention_text_field_is_first_responder": .bool(
                    keyboardRetentionTextFieldIsFirstResponder
                ),
                "has_active_text_input_registration": .bool(
                    hasAnyActiveTextInputRegistration
                ),
                "has_editing_session": .bool(
                    editorMode.activeEditingSession != nil
                ),
                "terminal_exit": .bool(false),
                "hide_intent_inferred": .bool(false)
            ],
            flush: true
        )
    }

    private func handleKeyboardWillShow(_ notification: Notification) {
        let _ = logKeyboardLifecycleFunction()
        keyboardWillShowEventCount += 1
        let endFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey]
            as? CGRect
        logEditorInteractionTrace(
            action: "keyboard_show",
            phase: "will_show",
            source: "keyboard_notification",
            fields: [
                "keyboard_will_show_event_count": .int(keyboardWillShowEventCount),
                "keyboard_end_height": .double(Double(endFrame?.height ?? -1)),
                "active_text_view_is_first_responder": .bool(
                    textInputNavigationController.activeTextViewIsFirstResponderForDiagnostics
                ),
                "retention_text_field_is_first_responder": .bool(
                    textInputNavigationController.keyboardRetentionTextFieldIsFirstResponderForDiagnostics
                ),
                "has_active_text_input_registration": .bool(
                    textInputNavigationController.hasAnyActiveTextInputRegistration
                ),
                "has_pending_explicit_keyboard_hide": .bool(
                    textInputNavigationController.isExplicitKeyboardHideSuppressionActive
                ),
                "active_editing_surface": .string(
                    editorMode.activeEditingSession.map { "\($0.surface)" } ?? "normal"
                )
            ],
            flush: true
        )
    }

    private func handleKeyboardDidShow(_ notification: Notification) {
        let _ = logKeyboardLifecycleFunction()
        keyboardDidShowEventCount += 1
        keyboardWasVisibleDuringTextEditingSession =
            keyboardWasVisibleDuringTextEditingSession || editorMode.isEditing
        let endFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey]
            as? CGRect
        logEditorInteractionTrace(
            action: "keyboard_show",
            phase: "did_show",
            source: "keyboard_notification",
            fields: [
                "keyboard_did_show_event_count": .int(keyboardDidShowEventCount),
                "keyboard_end_height": .double(Double(endFrame?.height ?? -1)),
                "active_text_view_is_first_responder": .bool(
                    textInputNavigationController.activeTextViewIsFirstResponderForDiagnostics
                ),
                "retention_text_field_is_first_responder": .bool(
                    textInputNavigationController.keyboardRetentionTextFieldIsFirstResponderForDiagnostics
                ),
                "has_focused_text_input_registration": .bool(
                    textInputNavigationController.hasFocusedTextInputRegistration
                ),
                "active_editing_surface": .string(
                    editorMode.activeEditingSession.map { "\($0.surface)" } ?? "normal"
                )
            ],
            flush: true
        )
        // Owner 10-step items 7+8: the same terminal fact, in latest.jsonl and
        // joined to the popup that was on screen.
        KeyboardVisibilityDiagnostics.shared.recordVisibility(
            isVisible: true,
            keyboardHeight: endFrame?.height ?? keyboardHeight,
            phase: "did_show",
            editorModeKind: editorMode.activeEditingSession
                .map { "\($0.surface)" } ?? "normal"
        )
    }

    private func finalizeKeyboardDismissIfNeeded() {
        let _ = logKeyboardLifecycleFunction()
        let hadEditingSession = editorMode.activeEditingSession != nil
        let hadResidualResponderState =
            !hadEditingSession
            && (
                textInputNavigationController.activeSegmentID != nil
                || textInputNavigationController.hasAnyActiveTextInputRegistration
                || textInputNavigationController.isKeyboardRetentionActive
            )

        if defersKeyboardCollapseForLiveEditingSession {
            // Responder-replacement churn posts a full hide cycle (including
            // did-hide) mid-session; the settle window decides whether this
            // collapse is real. Session state is untouched, so there is no
            // residual debris to release here either.
            scheduleKeyboardCollapseSettle(source: "keyboard_did_hide")
            logEditorInteractionTrace(
                action: "keyboard_hide",
                phase: "did_hide_collapse_deferred_for_live_session",
                source: "keyboard_notification",
                fields: [
                    "held_keyboard_height": .double(Double(keyboardHeight))
                ],
                flush: true
            )
            return
        }

        keyboardHeight = 0
        keyboardHideBeganWithActiveTextInput = false
        keyboardWasVisibleDuringTextEditingSession = false

        // A completed hide may release responder debris only after the canonical
        // editing session is already gone. This cleanup observes normal mode; it
        // does not classify why the keyboard hid or publish a mode transition.
        if hadResidualResponderState {
            textInputNavigationController.clear(
                preservingExplicitKeyboardHide:
                    textInputNavigationController
                        .isExplicitKeyboardHideSuppressionActive
            )
        }

        logEditorInteractionTrace(
            action: "keyboard_hide",
            phase: "did_hide_notification_observed",
            source: "keyboard_notification",
            fields: [
                "keyboard_height_after_notification": .double(Double(keyboardHeight)),
                "had_editing_session": .bool(hadEditingSession),
                "terminal_exit": .bool(false),
                "hide_intent_inferred": .bool(false),
                "residual_responder_state_released": .bool(
                    hadResidualResponderState
                )
            ],
            flush: true
        )
        // Owner 10-step items 7+8: paired with the `did_show` row above. Emitted
        // from the COMPLETED hide only, so a deferred live-session collapse
        // never reports a keyboard that is still up.
        KeyboardVisibilityDiagnostics.shared.recordVisibility(
            isVisible: false,
            keyboardHeight: keyboardHeight,
            phase: "did_hide",
            editorModeKind: editorMode.activeEditingSession
                .map { "\($0.surface)" } ?? "normal"
        )
    }

    func handleTabPressed(source: String) {
        if let proposal = onTabPressed(source) {
            requestSubtitleMergeProposal(proposal)
        }
    }

    private func handleBetaDeviceTestEditModeProbe(requestID: UUID) {
        let _ = logKeyboardLifecycleFunction()
        guard let segmentID = betaDeviceTestEditModeProbeSegmentID,
              timelineSubtitles.contains(where: { $0.id == segmentID })
        else { return }
        guard handledBetaDeviceTestEditModeProbeRequestID != requestID else { return }
        handledBetaDeviceTestEditModeProbeRequestID = requestID
        let requiresEditableZoomPreparation = !allowsSubtitleTimelineEditingAtCurrentZoom
        if requiresEditableZoomPreparation {
            let duration = videoState.duration > 0
                ? videoState.duration
                : Double(max(timelineTotalFrames, 1)) / max(videoState.normalizedFPS, 0.001)
            timelineZoomState.setVisibleDuration(
                seconds: editorInterfaceSettings.zoomWindowDurationSeconds,
                totalDuration: duration,
                probeSource: "beta_device_test.edit_mode_probe"
            )
        }
        let zoomPreparationDelay = requiresEditableZoomPreparation ? 0.30 : 0
        DispatchQueue.main.asyncAfter(deadline: .now() + zoomPreparationDelay) {
            let activeSessionBeforeRequest = editorMode.activeEditingSession
            let alreadyEditingTarget = editorMode.isEditing
                && activeSessionBeforeRequest?.targetSegmentID == segmentID
            if !alreadyEditingTarget {
                beginSubtitleEditorTextEditing(
                    segmentID,
                    syncPlayback: false,
                    recenterSelection: true,
                    immediateFocus: true,
                    centersEditorRow: true,
                    admission: .entry(.pencil)
                )
            }
            let inspectionDelay = alreadyEditingTarget ? 0.15 : 0.75
            DispatchQueue.main.asyncAfter(deadline: .now() + inspectionDelay) {
                let activeSession = editorMode.activeEditingSession
                let targetMatches = activeSession?.targetSegmentID == segmentID
                let focusReady = activeSession?.focusState == .focused
                    || textInputNavigationController.hasAnyActiveTextInputRegistration
                    || textInputNavigationController.isKeyboardRetentionActive
                #if DEBUG
                let shiftSelectionEvidence =
                    textInputNavigationController
                        .runBetaDeviceTestShiftArrowSelectionSequence()
                #else
                let shiftSelectionEvidence =
                    BetaDeviceTestShiftArrowSelectionEvidence.unavailable
                #endif
                let hardwareKeyboardActive = isHardwareKeyboardActiveForInputRouting
                let observedKeyboardHeight = keyboardHeight
                let softwareKeyboardVisible = !hardwareKeyboardActive
                    && observedKeyboardHeight > 80
                    && keyboardWasVisibleDuringTextEditingSession
                let hardwareKeyboardInputReady = hardwareKeyboardActive
                    && observedKeyboardHeight <= 1
                    && (
                        (
                            textInputNavigationController.hasAnyActiveTextInputRegistration
                                && textInputNavigationController
                                    .activeTextViewIsFirstResponderForDiagnostics
                        )
                            || (
                                textInputNavigationController.isKeyboardRetentionActive
                                    && textInputNavigationController
                                        .keyboardRetentionTextFieldIsFirstResponderForDiagnostics
                            )
                    )
                let evidence = BetaDeviceTestEditModeProbeEvidence(
                    keyboardHeight: Double(observedKeyboardHeight),
                    softwareKeyboardVisible: softwareKeyboardVisible,
                    hardwareKeyboardActive: hardwareKeyboardActive,
                    editorIsEditing: editorMode.isEditing,
                    retentionActive: textInputNavigationController.isKeyboardRetentionActive,
                    hasActiveTextInputRegistration:
                        textInputNavigationController.hasAnyActiveTextInputRegistration,
                    hasFocusedTextInputRegistration:
                        textInputNavigationController.hasFocusedTextInputRegistration,
                    activeTextViewIsFirstResponder:
                        textInputNavigationController.activeTextViewIsFirstResponderForDiagnostics,
                    retentionResponderIsFirstResponder:
                        textInputNavigationController
                            .keyboardRetentionTextFieldIsFirstResponderForDiagnostics,
                    shiftArrowSelectionPassed: shiftSelectionEvidence.passed,
                    shiftBackwardRange: shiftSelectionEvidence.backwardRange,
                    shiftForwardRange: shiftSelectionEvidence.forwardRange,
                    shiftDocumentStartRange: shiftSelectionEvidence.documentStartRange,
                    shiftDocumentEndRange: shiftSelectionEvidence.documentEndRange
                )
                let success = editorMode.isEditing
                    && targetMatches
                    && focusReady
                    && (softwareKeyboardVisible || hardwareKeyboardInputReady)
                onBetaDeviceTestEditModeProbeResolved(
                    requestID,
                    success,
                    targetMatches
                        ? "subtitleEditor"
                        : activeSession.map { "\($0.surface)" } ?? "normal",
                    evidence
                )
            }
        }
    }

    private func handleBetaDeviceTestVideoInfoProbe(requestID: UUID) {
        guard isVideoLoaded else {
            onBetaDeviceTestVideoInfoProbeResolved(requestID, false, "video_not_loaded")
            return
        }
        guard handledBetaDeviceTestVideoInfoProbeRequestID != requestID else { return }
        handledBetaDeviceTestVideoInfoProbeRequestID = requestID
        requestVideoInfo()
        DispatchQueue.main.async {
            let success = isVideoInfoPopupPresented
            onBetaDeviceTestVideoInfoProbeResolved(
                requestID,
                success,
                success ? "popup_presented" : "popup_not_presented"
            )
            if success {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                    isVideoInfoPopupPresented = false
                    onBetaDeviceTestVideoInfoProbeResolved(
                        requestID,
                        !isVideoInfoPopupPresented,
                        isVideoInfoPopupPresented ? "popup_still_presented" : "popup_dismissed"
                    )
                }
            }
        }
    }
}

/// Keeps the large editor root's generic view expression bounded while the
/// interaction owner synchronizes its debounced persistence state.
private struct EditorTimelineWorkspaceSynchronizationModifier: ViewModifier {
    let timelineInteraction: TimelineInteractionStateStore
    let publishedZoomScale: Double
    let publishedViewportContentOffsetX: Double
    let restoredEditTarget: TimelineSliceEditTarget
    let onZoomTick: (TimelineZoomState) -> Void
    let onViewportTick: (TimelineViewportState) -> Void
    let onEditTargetChanged: (TimelineSliceEditTarget) -> Void

    func body(content: Content) -> some View {
        content
            .onReceive(timelineInteraction.zoomStateDistinctPublisher, perform: onZoomTick)
            .onReceive(timelineInteraction.viewportStateDistinctPublisher, perform: onViewportTick)
            .onChange(of: publishedZoomScale) { _, newValue in
                timelineInteraction.synchronizePublishedZoomScale(newValue)
            }
            .onChange(of: publishedViewportContentOffsetX) { _, newValue in
                timelineInteraction.restoreViewportContentOffsetX(newValue)
            }
            .onChange(of: restoredEditTarget) { _, newValue in
                onEditTargetChanged(newValue)
            }
    }
}

private struct BetaDeviceTestProbeView: View {
    let requestID: UUID?
    let onRequest: (UUID) -> Void
    @State private var handledRequestID: UUID?

    var body: some View {
        Color.clear
            .onAppear {
                if let requestID {
                    handle(requestID)
                }
            }
            .onChange(of: requestID) { _, newValue in
                guard let newValue else { return }
                handle(newValue)
            }
    }

    private func handle(_ requestID: UUID) {
        guard handledRequestID != requestID else { return }
        handledRequestID = requestID
        onRequest(requestID)
    }
}


extension EditorCanvasView {
    /// Empty-Home call to action (UXD015H C9): says what to do and offers the
    /// same Open Files action the bottom menu's File item performs.
    var homeEmptyOpenFilesCard: some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
            Text(appUILocalization.text(
                key: "uxd.c3.home.empty.title",
                source: "No project open yet"
            ))
                .font(.system(
                    size: TaptionTypographyMetrics.panelTitleFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            Text(appUILocalization.text(
                key: "uxd.c3.home.empty.detail",
                source: "Open a video from your files to start captioning."
            ))
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .regular
                ))
                .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Button(appUILocalization.text("Open Files")) {
                // Home has no popup or selection to clean up first, so the
                // bottom menu's preparation step is a no-op here.
                onOpenFiles()
            }
            .buttonStyle(.plain)
            .taptionPopupTextStyle(
                .primaryAction,
                palette: editorInterfaceSettings.palette
            )
            .taptionButtonFamilyBox(.popupPrimary)
            .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
            )
            .taptionButtonFamilyHitTarget(.popupPrimary)
            .accessibilityIdentifier("button.home.empty.open_files")
        }
        .padding(TaptionPopupMetrics.contentPadding)
        .frame(maxWidth: TaptionPopupMetrics.standardCardWidth, alignment: .leading)
        .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("card.home.empty")
    }
}
