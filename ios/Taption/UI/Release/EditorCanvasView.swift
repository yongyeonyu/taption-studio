import AVKit
import GameController
import SwiftUI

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

extension Notification.Name {
    /// Beta device runner hook: enter the real clip edit target mode (the same
    /// route as a physical clip tap) so device proofs can capture clip-mode-only
    /// UI like the yellow `<<`/`>>` transport tint (DEX-114 gap).
    static let betaDeviceTestClipEditTargetRequested = Notification.Name(
        "BetaDeviceTestClipEditTargetRequested"
    )
}

private struct EditorHardwareKeyboardObserverModifier: ViewModifier {
    let onActivity: (String) -> Void
    let onDisconnect: () -> Void

    func body(content: Content) -> some View {
        let _ = logKeyboardLifecycleFunction()
        return content
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name.GCKeyboardDidConnect)) { _ in
                onActivity("gc_keyboard_connected")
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
    let statusMessage: String
    let editorSubtitles: [SubtitleSegment]
    let editorPanelSubtitles: [SubtitleSegment]
    let timelineSubtitles: [SubtitleSegment]
    let subtitleSourceRevision: Int
    let activeSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let subtitleEditHistoryFocusTarget: SubtitleEditHistoryFocusTarget?
    let overlappingSubtitleIDs: Set<UUID>
    let subtitleLintFindings: [UUID: [SubtitleLintFinding]]
    var lowConfidenceSubtitleIDs: Set<UUID> = []
    let onShowSubtitleWarnings: (UUID, Int, [String]) -> Void
    let unsavedSubtitleChanges: SubtitleUnsavedChangeSet
    let hasUnsavedPersistenceMetadataChanges: Bool
    let timelineTotalFrames: Int
    let timelineDuration: TimeInterval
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
    let onSelectWhisperRecognitionModel: (WhisperRecognitionModelID) -> Void
    let onDownloadWhisperRecognitionModel: () -> Void
    let onUpdateWhisperRecognitionModel: () -> Void
    let onCancelWhisperRecognitionModelDownload: () -> Void
    let onDeleteWhisperRecognitionModel: () -> Void
    let onDownloadWhisperRecognitionSTT2TurboModel: () -> Void
    let onDeleteWhisperRecognitionSTT2TurboModel: () -> Void
    let onToggleWhisperRecognitionSTT2Candidate: (Bool) -> Void
    let onToggleWhisperRecognitionSTT2FullComparison: (Bool) -> Void
    let onPrewarmWhisperRecognitionModel: () -> Void
    let onAlignSubtitleCutsAndGaps: () -> Void
    let onStartWhisperRecognition: () -> Void
    let onStopWhisperRecognition: () -> Void
    let onStartWaveformVADDetection: () -> Void
    let onStartVideoClipAnalysis: () -> Void
    let clipAnalysisPrecisionStep: Int
    let autoCutBoundaryDuringVADEnabled: Bool
    let subtitleAutoSnapToCutEnabled: Bool
    let clipAnalysisProgress: Double?
    let speakerDiarizationProgress: Double?
    let onChangeClipAnalysisPrecision: (Int) -> Void
    let onChangeAutoCutBoundaryDuringVAD: (Bool) -> Void
    let onChangeSubtitleAutoSnapToCut: (Bool) -> Void
    let onResetNLETimelineForFreshVAD: () -> Void
    let onStartSpeakerDiarization: () -> Void
    let onSelectSubtitle: (UUID) -> Void
    let onSelectSubtitleWithPlayhead: (UUID, Int?) -> Void
    let onAssignNextSpeaker: (UUID, Int?, Int?) -> Void
    let onEditSubtitleText: (UUID, String) -> Void
    // Owner M: the trailing Bool requests a ripple ("move all subsequent") edit.
    let onEditSubtitleTiming: (UUID, String, String, Bool) -> Void
    let onAddSubtitleRow: () -> Void
    let onDeleteSubtitleRow: (UUID) -> Void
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
    let onUndoSubtitleEdit: () -> Bool
    let canRedoSubtitleEdit: Bool
    let onRedoSubtitleEdit: () -> Bool
    let player: AVPlayer?
    let videoState: VideoPresentationState
    let videoCanvasDisplaySettings: VideoCanvasDisplaySettings
    let waveformPresentationStore: WaveformPresentationStore
    let waveformSpeechRegionLoadState: WaveformSpeechRegionLoadState
    let waveformSpeechRegionDisplayProgress: Double
    let waveformSpeechRanges: [WaveformSpeechRange]
    let timelineCutBoundaryCandidates: TimelineCutBoundaryCandidateStore
    // Owner-approved commercial-NLE UX candidate: user timeline markers.
    var timelineMarkers: [TimelineMarker] = []
    var onJumpToAdjacentTimelineMarker: (_ forward: Bool) -> Void = { _ in }
    var onAddMarkerAtFrame: (_ frame: Int) -> Void = { _ in }
    var onCreateTimelineMarkerAtFrame: (_ frame: Int) -> TimelineMarker? = { _ in nil }
    var onRemoveTimelineMarker: (_ markerID: String) -> Void = { _ in }
    var onUpdateTimelineMarkerMemo: (_ markerID: String, _ memo: String, _ chapterTitle: String) -> Void = { _, _, _ in }
    var cutBoundaryEditingEnabled = false
    var onCutBoundaryDragEnded: (_ fromFrame: Int, _ toFrame: Int) -> Void = { _, _ in }
    var onCutBoundaryAdd: (_ frame: Int) -> Void = { _ in }
    var onCutBoundaryDelete: (_ frame: Int) -> Void = { _ in }
    let nleTimelineClips: [AISSProjectMappedClip]
    let selectedNLEClipID: String?
    let isPlayheadSnapped: Bool
    let subtitleStyleSettings: SubtitleStyleSettings
    let isPremiumActive: Bool
    let featureAccessSnapshot: FeatureAccessSnapshot
    let internalBuildConfiguration: InternalBuildConfiguration?
    let showsSTT2CandidateControls: Bool
    let editorInterfaceSettings: EditorInterfaceSettings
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
    let onJumpBackward: () -> Void
    let onStepBackwardFrame: () -> Void
    let onTogglePlayback: () -> Void
    let onTogglePlaybackPreservingEditing: () -> Void
    let onToggleSelectedSubtitleLoopPlayback: () -> Void
    let onStepForwardFrame: () -> Void
    let onStepFrames: (Int) -> Void
    let onJumpForward: () -> Void
    let onJumpToSelectedClipEdge: (NLEClipTransportJumpEdge) -> Void
    let onSeekZero: () -> Void
    let onPreviewFrameJump: (Int) -> Void
    let onCancelPreviewedFrameJump: (Int) -> Void
    let onSeekToFrame: (Int) -> Void
    var projectDisplayName: String = ""
    let onUpdateVideoCanvasDisplaySettings: (VideoCanvasDisplaySettings) -> Void
    var onCommitCanvasAdjustment: ((VideoCanvasDisplaySettings) -> Void)? = nil
    let onApplyVideoCanvasDisplaySettingsToAllClips: (VideoCanvasDisplaySettings) -> Void
    let onSelectNLEClip: (String) -> Void
    let onClearNLEClipSelection: () -> Void
    let onSplitNLEClip: (String, Int) -> Bool
    let onAdjustSelectedNLEClip: (
        NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        NLEMulticlipTimelinePlanner.ClipAdjustmentDirection,
        Int
    ) -> Bool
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
    let videoPlayerClipDeletionConfirmation: VideoPlayerClipDeletionConfirmation?
    let allowsVideoPlayerClose: Bool
    let onCloseVideo: () -> Void
    let onDeleteNLEClipFromVideoPlayer: () -> Void
    let onPausePlaybackForTimelineInteraction: () -> Void
    let onTimelineInteractionAnchorFrame: () -> Int
    let onScrubWaveformToFrame: (Int, Bool, Bool) -> Void
    let onScrubTimelineNavigationToFrame: (Int, Bool, Bool, Bool, Bool, Bool) -> Void
    let onSaveSRT: () -> Void
    let onExportFCPXML: (FinalCutProjectExportVideoMode) -> Void
    let onExportLuma: () -> Void
    // Q2 YouTube chapter export (markers -> "m:ss title" -> clipboard + share).
    let onExportYouTubeChapters: () -> Void
    let showsYouTubeChaptersMenu: Bool
    let onCancelSubtitleVideoExport: () -> Void
    let onConfirmSpeakerTaggedSRTSave: (Bool) -> Void
    let onCancelSpeakerTaggedSRTSave: () -> Void
    let onConfirmSubtitleImportRepair: () -> Void
    let onCancelSubtitleImportRepair: () -> Void
    let onApplySubtitleStyle: (SubtitleStyleSettings) -> Void
    let onLoadSubtitleStyleUserSettings: () -> SubtitleStyleSettings
    let onSaveSubtitleStyleUserSettings: (SubtitleStyleSettings) -> Void
    let onExportSubtitleVideo: (SubtitleStyleSettings, SubtitleVideoExportWidthMode, Int?) -> Void
    let onExportVideoWithSubtitles: (SubtitleStyleSettings) -> Void
    let onApplyEditorInterfaceSettings: (EditorInterfaceSettings) -> Void
    /// Call-time read of the model's settings — stale-snapshot immunity for
    /// write paths that must rebase on the latest value (popup save/dismiss).
    var latestEditorInterfaceSettings: (() -> EditorInterfaceSettings)? = nil
    /// Model-level scissors toggle (call-time read; see ContentViewModel).
    var onTogglePlayheadSliceAction: (() -> Void)? = nil
    let onRefreshEditorInterfaceUserSettings: () -> Void
    let onLoadEditorInterfaceUserSettings: () -> Void
    let onSaveEditorInterfaceUserSettings: (EditorInterfaceSettings) -> Void
    let onApplyWordCorrections: (String?) -> Void
    let onInstallBilingualSubtitleTrack: ([BilingualCaption], Int, String) -> Bool
    // Phase 3 (A4 #11): trigger the English bilingual-translation prep (ABC button).
    let onPrepareEnglishTranslation: () -> Void
    let onRefreshSubtitleLint: () -> Void
    let onToggleAdminMode: () -> Void
    let temporaryWorkspaceUsage: TaptionTemporaryWorkspaceUsage
    let whisperModelStorageSummary: WhisperModelStorageSummary
    let onDeleteUnusedWhisperModels: () -> Void
    let onRefreshTemporaryWorkspaceUsage: () -> Void
    let onClearTemporaryWorkspace: () -> Void
    let onPrepareDiagnosticsLogPackage: () throws -> URL
    let onHelp: () -> Void
    let onExit: () -> Void
    let onAdjustSubtitleBoundary: (UUID, SubtitleBoundaryEdge, Int) -> SubtitleSegmentMergeProposal?
    let onTabPressed: (String) -> SubtitleSegmentMergeProposal?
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
    @State var isHardwareKeyboardConnected = EditorCanvasDebugOverrides.resolvedHardwareKeyboardConnection(
        coalescedHardwareKeyboardPresent: GCKeyboard.coalesced != nil,
        forcesSoftwareKeyboardConnectionContract:
            EditorCanvasDebugOverrides.current.forceSoftwareKeyboardConnectionContract
    )
    var isHardwareKeyboardActiveForInputRouting: Bool {
        EditorCanvasDebugOverrides.resolvedHardwareKeyboardConnection(
            coalescedHardwareKeyboardPresent:
                isHardwareKeyboardConnected || GCKeyboard.coalesced != nil,
            forcesSoftwareKeyboardConnectionContract:
                EditorCanvasDebugOverrides.current.forceSoftwareKeyboardConnectionContract
        )
    }
    @State var editorMode: EditorMode = .normal(selectedID: nil)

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
    @State var activeSubtitleSelectionMove: SubtitleSegmentSelectionActionState?
    @State var pendingVideoFrameJumpDraft: VideoFrameJumpDraftState?
    @State var pendingSubtitleTimeEditDraft: SubtitleTimeEditDraftState?
    @State var pendingTimelineMarkerMemo: TimelineMarker?
    // Owner P5': the playhead frame captured when the knob long-press opens the
    // action popup (nil = not presented).
    @State var playheadKnobActionFrame: Int?
    @State var isSubtitleStylePopupPresented = false
    @State var isEditorSettingsPopupPresented = false
    @State var isSubtitleLearningPresented = false
    @State var isWhisperRecognitionPopupPresented = false
    @State var isWaveformVADPopupPresented = false
    @State var editorSettingsInitialCategory: EditorSettingsPopupView.SettingsCategory = .control
    @State var isVoiceInputPanelPresented = false
    @State var voiceInputBoundaryStartFrame: Int?
    @State var isVideoInfoPopupPresented = false
    /// Mirrors the canvas-settings popover presentation, delivered by
    /// VideoPlayerPanelView's onCanvasControlsPresentationChanged callback,
    /// so the playhead widget overlay yields instead of covering the popover.
    @State var isVideoCanvasSettingsPopoverPresented = false
    @State private var handledBetaDeviceTestEditModeProbeRequestID: UUID?
    @State private var handledBetaDeviceTestVideoInfoProbeRequestID: UUID?
    @State var isPlayheadMovementVisualActive = false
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
    @State var keyboardHideSuppressedByEscapeUntil: TimeInterval = 0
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
    // ipad-boundary-jump-rapid-keyboard-loss: coalesces the editing-target focus
    // transfer for rapid << / >> boundary jumps so a burst produces one focus
    // settle instead of a per-press backlog that thrashes the text view.
    @State var pendingBoundaryJumpEditingSyncTask: Task<Void, Never>?
    @State var pendingSyntheticTimelineSameSegmentBlurTask: Task<Void, Never>?
    @State var shouldInjectSyntheticTimelineSameSegmentBlur = false
    @State var didRequestForcedTimelineInlineEdit = false
    @State var didRequestForcedSubtitleEditorInlineEdit = false
    @State var diagnosticsLogPackageShareItem: DiagnosticsLogPackageShareItem?
    @State var diagnosticsLogExportSuccessMessage: String?
    @State var isDiagnosticsLogExportSuccessPresented = false
    @State var diagnosticsLogExportErrorMessage: String?
    @State var isDiagnosticsLogExportErrorPresented = false
    @StateObject var textInputNavigationController = EditorTextInputNavigationController()
    @Environment(\.appUILocalization) var appUILocalization
    @State var centerToastMessage: String?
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

    var onCreateTemporaryVoiceInputSegment: (Int, Int) -> Bool {
        editorCanvasActions.onCreateTemporaryVoiceInputSegment
    }

    var onPresentVoiceInputSpeechSession: (UUID) -> Void {
        editorCanvasActions.onPresentVoiceInputSpeechSession
    }

    var onPresentVoiceInputLiveVADSession: () -> Void {
        editorCanvasActions.onPresentVoiceInputLiveVADSession
    }

    var onStartVoiceInputSpeechSession: () -> Void {
        editorCanvasActions.onStartVoiceInputSpeechSession
    }

    var onStopVoiceInputSpeechSession: () -> Void {
        editorCanvasActions.onStopVoiceInputSpeechSession
    }

    var onConfirmVoiceInputSpeechSession: () -> Void {
        editorCanvasActions.onConfirmVoiceInputSpeechSession
    }

    var onCancelVoiceInputSpeechSession: () -> Void {
        editorCanvasActions.onCancelVoiceInputSpeechSession
    }

    var onStartVoiceInputLiveVADSession: () -> Void {
        editorCanvasActions.onStartVoiceInputLiveVADSession
    }

    var onStopVoiceInputLiveVADSession: () -> Void {
        editorCanvasActions.onStopVoiceInputLiveVADSession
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

    var onRequestSubtitleSelectionActionFromDrag: (SubtitleSegmentSelectionActionState) -> Void {
        editorCanvasActions.onRequestSubtitleSelectionActionFromDrag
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

    var onFinishSubtitleSegmentMove: (UUID, Int) -> Void {
        editorCanvasActions.onFinishSubtitleSegmentMove
    }

    var voiceInputPresentationState: VoiceInputPresentationState {
        voiceInputMenuContext.presentationState
    }

    var voiceInputRangeOverlapsExistingSubtitle: Bool {
        voiceInputMenuContext.overlapsExistingSubtitle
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
        if hasUnsavedPersistenceMetadataChanges {
            return .save
        }
        if isEditorSettingsPopupPresented {
            return .settings
        }
        if isSubtitleStylePopupPresented {
            return .style
        }
        if isWhisperRecognitionPopupPresented {
            return .stt
        }
        if isWaveformVADPopupPresented {
            return .vad
        }
        if voiceScriptState.isActive
            || voiceInputSpeechSessionState != nil
            || isVoiceInputPanelPresented
            || voiceInputBoundaryStartFrame != nil {
            return .voice
        }
        return nil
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
            let chromeStyle = editorInterfaceSettings.palette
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
            let specs = EditorWidgetLayoutBuilder.specs(
                for: proxy.size,
                keyboardFocus: layoutKeyboardFocus,
                topReservedHeight: topReservedHeight,
                layoutPreference: effectiveEditorLayoutPreference,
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
            let padLandscapeLayout = EditorWidgetLayoutBuilder.padLandscapeLayout(
                for: proxy.size,
                topReservedHeight: topReservedHeight,
                layoutPreference: effectiveEditorLayoutPreference,
                sourceAspectRatio: videoSourceAspectRatio
            )
            let landscapeEditingFrameLayout = editorUIMode == .landscapeEditing
                ? EditorFrameLayout.landscapeEditing(
                    containerSize: proxy.size,
                    topReservedHeight: topReservedHeight,
                    keyboardHeight: EditorFrameLayout.landscapeEditingVisibleKeyboardHeight(
                        from: layoutKeyboardHeight
                    ),
                    videoStartX: activeLandscapeEditingVideoStartX,
                    videoBottomY: activeLandscapeEditingVideoBottomY,
                    sourceAspectRatio: videoSourceAspectRatio
                )
                : nil
            let activeSubtitleSegmentsWidgetFrame = landscapeEditingFrameLayout?
                .slot(for: .timelineStack)?
                .frame ?? subtitleSegmentsWidgetFrame

            ZStack(alignment: .topLeading) {
                if let landscapeEditingFrameLayout {
                    if topReservedHeight > 0 {
                        Color.clear
                            .frame(width: proxy.size.width, height: topReservedHeight)
                    }

                    TimelineInteractionReader(store: timelineInteraction) {
                        landscapeEditingFrameSurface(
                            layout: landscapeEditingFrameLayout,
                            specs: specs,
                            containerHeight: proxy.size.height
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
                            EditorWidgetHostView(specs: widgetSpecs) { spec in
                                AnyView(
                                    fencedWidgetView(
                                        for: spec.kind,
                                        editorUIMode: editorUIMode,
                                        padLandscapeLayout: padLandscapeLayout,
                                        specs: specs,
                                        renderedSpecs: widgetSpecs,
                                        topReservedHeight: topReservedHeight,
                                        containerHeight: proxy.size.height
                                    )
                                )
                            }
                            .frame(width: layoutSize.width, height: layoutSize.height)
                        } else {
                            TimelineInteractionReader(store: timelineInteraction) {
                                EditorWidgetHostView(specs: widgetSpecs) { spec in
                                    AnyView(
                                        widgetView(
                                            for: spec.kind,
                                            editorUIMode: editorUIMode,
                                            padLandscapeLayout: padLandscapeLayout,
                                            specs: specs,
                                            renderedSpecs: widgetSpecs,
                                            topReservedHeight: topReservedHeight,
                                            containerHeight: proxy.size.height
                                        )
                                    )
                                }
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
                        "hardwareKeyboard \(isHardwareKeyboardConnected ? 1 : 0) | "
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
                            editorUIMode: editorUIMode,
                            padLandscapeLayout: padLandscapeLayout,
                            topReservedHeight: topReservedHeight,
                            containerHeight: proxy.size.height
                        )
                    }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
            .background(chromeStyle.appBackground)
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(chromeStyle.divider)
                    .frame(height: EditorTopChromePresentation.dividerHeight)
                    .accessibilityHidden(true)
            }
            .animation(.easeOut(duration: 0.18), value: widgetSpecs)
            .overlay(alignment: .topLeading) {
                phoneOutsideKeyboardEditDismissOverlay(
                    containerSize: proxy.size,
                    baseMode: baseLayoutMode
                )
            }
            // Owner: the Home recents card sits BEHIND settings and every
            // other popup — applied before the popup overlays so later
            // overlays stack on top.
            .overlay(alignment: .topLeading) {
                if isHomeScreen && !recentProjects.isEmpty {
                    HomeRecentProjectsView(
                        entries: recentProjects,
                        onOpenProject: onOpenRecentProject
                    )
                    .padding(.top, topReservedHeight + 44)
                    .padding(.leading, 18)
                    .frame(maxWidth: min(390, proxy.size.width * 0.46), alignment: .leading)
                }
            }
            .overlay {
                // Popup availability reads zoom state (e.g. fit-to-view
                // guards), so popups sit inside the interaction fence too.
                TimelineInteractionReader(store: timelineInteraction) {
                    popupOverlays()
                }
            }
            .overlay {
                outsideEditorPanelDismissOverlay(subtitleSegmentsWidgetFrame: activeSubtitleSegmentsWidgetFrame)
            }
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
                            normalViewportWidth: waveformWidgetFrame?.width
                                ?? subtitleSegmentsWidgetFrame?.width
                                ?? proxy.size.width,
                            landscapeEditingViewportWidth: landscapeEditingFrameLayout?
                                .slot(for: .timelineStack)?.frame.width
                                ?? proxy.size.width
                        )
                    }
            }
        }
        .background(editorInterfaceSettings.palette.appBackground)
        .environment(\.editorInterfaceSettings, editorInterfaceSettings)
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
                triggersActionHaptics: false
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
            globalKeyboardShortcutOverlay
        }
        .overlay {
            // Owner (07-18): scissors mode toggle needs an unmissable cue —
            // a centered 1s toast in addition to the bottom status log.
            if let message = centerToastMessage {
                Text(appUILocalization.text(message))
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(EditorChromePalette.darkPopupSurface.opacity(0.94))
                    .overlay(Rectangle().stroke(Color.white.opacity(0.22), lineWidth: 1))
                    .transition(.opacity)
                    .allowsHitTesting(false)
                    .accessibilityIdentifier("toast.editor_center")
            }
        }
        // Owner (07-18, KEYBOARD_INPUT_SCENES.md): with a hardware keyboard
        // attached, every editor text input swaps in an empty inputView —
        // the software keyboard can never appear in external scenes.
        .environment(
            \.suppressesSoftwareKeyboardForHardwareKeyboard,
            isHardwareKeyboardConnected
        )
        .environment(
            \.locksSoftwareKeyboardForPersistentEditing,
            keepsKeyboardLockedDuringTextEditing
        )
        .ignoresSafeArea(.container, edges: .bottom)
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
        .onDisappear(perform: handleEditorCanvasDisappear)
        .onChange(of: timelineSubtitles.count) { _, _ in
            requestForcedPopupFixturesIfNeeded()
        }
        .onChange(of: editorSubtitles.count) { _, _ in
            requestForcedPopupFixturesIfNeeded()
        }
        .onChange(of: editorMode.isEditing) { _, isEditing in
            onEditingModeChanged(isEditing)
        }
        .onChange(of: isPlaying) { oldValue, newValue in
            handlePlaybackStateChangedForTimelineTextFocus(
                wasPlaying: oldValue,
                isPlaying: newValue
            )
        }
        .onChange(of: videoState.totalFrames) { _, _ in
            requestForcedVideoDependentPopupsIfNeeded()
        }
        .onChange(of: isVideoLoaded) { _, _ in
            requestForcedVideoDependentPopupsIfNeeded()
        }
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
                textInputNavigationController.clear()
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
            errorMessage: $diagnosticsLogExportErrorMessage,
            isErrorPresented: $isDiagnosticsLogExportErrorPresented
        )

        return editorContent
        .sheet(
            isPresented: subtitleLearningPresentationBinding,
            onDismiss: onRefreshSubtitleLint
        ) {
            SubtitleLearningHostView(
                captions: timelineSubtitles,
                subtitleSourceRevision: subtitleSourceRevision,
                currentLanguageTag: editorInterfaceSettings.voiceInputLocaleIdentifier,
                onApplyWordCorrections: onApplyWordCorrections,
                onInstallBilingualTrack: onInstallBilingualSubtitleTrack,
                onDismiss: { isSubtitleLearningPresented = false }
            )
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
            "hardwareKeyboard \(isHardwareKeyboardConnected ? 1 : 0)",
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
            "lastTrace \(editorInteractionDebugSummary)"
        ].joined(separator: " | ")
    }

    private func updateTextInputNavigationClosures() {
        textInputNavigationController.onMoveUp = {
            self.moveUpForKeyboardShortcut()
        }
        textInputNavigationController.onMoveDown = {
            self.moveDownForKeyboardShortcut()
        }
        textInputNavigationController.onKeyboardRetentionTextInput = { segmentID, text in
            self.handleKeyboardRetentionTextInput(segmentID: segmentID, text: text)
        }
        textInputNavigationController.onSoftwareKeyboardDismissRequested = { source in
            self.handleSoftwareKeyboardDismissRequestedFromResponder(source: source)
        }
    }

    private var globalKeyboardShortcutOverlay: some View {
        GlobalKeyboardShortcutView(
            isEditing: editorMode.isEditing && pendingSubtitleSplitDraft == nil,
            isPlaying: isPlaying,
            editorModeDescription: editorMode.keyboardShortcutDiagnosticsDescription,
            suppressesFocusAcquisitionForKeyboardDismissal:
                textInputNavigationController.isExplicitKeyboardHideSuppressionActive
                && keyboardHeight > 0,
            keyboardLifecycleID: textInputNavigationController.diagnosticLifecycleID,
            firstResponderProbe: {
                GlobalKeyboardFirstResponderProbe(
                    shortcutResponderIsFirstResponder: false,
                    retentionFieldIsFirstResponder:
                        textInputNavigationController.keyboardRetentionTextFieldIsFirstResponderForDiagnostics,
                    activeTextViewIsFirstResponder:
                        textInputNavigationController.activeTextViewIsFirstResponderForDiagnostics,
                    isKeyboardRetentionActive:
                        textInputNavigationController.isKeyboardRetentionActive
                )
            },
            onPlayPause: onTogglePlayback,
            onDeleteSelected: deleteSelectedSubtitleForKeyboardShortcut,
            onEditSelected: editSelectedSubtitleForKeyboardShortcut,
            onAdjustStart: adjustSelectedSubtitleStartForKeyboardShortcut,
            onAdjustEnd: adjustSelectedSubtitleEndForKeyboardShortcut,
            onStepFrame: stepFrameForKeyboardShortcut,
            onJumpBackward: {
                handleEditingPlaybackBoundaryJump(
                    direction: .backward,
                    action: onJumpBackward
                )
            },
            onJumpForward: {
                handleEditingPlaybackBoundaryJump(
                    direction: .forward,
                    action: onJumpForward
                )
            },
            onMoveUp: moveUpForKeyboardShortcut,
            onMoveDown: moveDownForKeyboardShortcut,
            onRequestSubtitleOverwrite: requestSubtitleOverwriteProposalFromKeyboard,
            onTabPressed: { handleTabPressed(source: "keyboard_tab") },
            onEscapePressed: handleKeyboardEscapePressed,
            isSubtitleSplitPopupPresented: pendingSubtitleSplitDraft != nil,
            onAdjustSubtitleSplitPlayhead: adjustSubtitleSplitPlayheadByKeyboard,
            onConfirmSubtitleSplit: confirmPendingSubtitleSplitFromKeyboard,
            isSubtitleMergePopupPresented: pendingSubtitleMergeProposal != nil,
            onNavigateSubtitleMergePopup: navigateSubtitleMergePopupFromKeyboard,
            onConfirmSubtitleMergePopup: confirmSubtitleMergePopupFromKeyboard,
            onToggleMarker: {
                if let marker = onCreateTimelineMarkerAtFrame(videoState.currentFrame) {
                    pendingTimelineMarkerMemo = marker
                }
            },
            onJumpToAdjacentMarker: onJumpToAdjacentTimelineMarker,
            onNLEClipCommand: handleNLEClipKeyboardCommand,
            specialButtonKeyBindings: editorInterfaceSettings.specialButtonKeyBindings,
            onSpecialButtonShortcut: { button in
                SpecialButtonActionDispatcher.dispatch(button, using: specialButtonActionHandlers)
            }
        )
        .frame(width: 1, height: 1)
        .allowsHitTesting(false)
        .onReceive(NotificationCenter.default.publisher(for: .taptionSubtitleSliceShortcutRequested)) { _ in
            guard pendingSubtitleSplitDraft == nil,
                  pendingSubtitleMergeProposal == nil,
                  pendingNLEClipMergeProposal == nil else { return }
            _ = performPlayheadSliceGestureAction(
                .subtitleSplit,
                playheadFrame: videoState.currentFrame,
                source: "hardware_shift_subtitle_split"
            )
        }
        .onReceive(NotificationCenter.default.publisher(for: .taptionAdvanceSubtitleEditingRequested)) { _ in
            advanceSubtitleEditingFromHardwareReturn()
        }
        .onReceive(NotificationCenter.default.publisher(for: .taptionSubtitleUndoRequested)) { _ in
            NotificationCenter.default.post(
                name: .taptionCommitPendingSubtitleTextEdits,
                object: nil
            )
            onUndoSubtitleEdit()
        }
        .onReceive(NotificationCenter.default.publisher(for: .taptionSubtitleRedoRequested)) { _ in
            NotificationCenter.default.post(
                name: .taptionCommitPendingSubtitleTextEdits,
                object: nil
            )
            onRedoSubtitleEdit()
        }
        .onReceive(NotificationCenter.default.publisher(for: .taptionNLEClipKeyboardCommandRequested)) {
            notification in
            guard let rawValue = notification.userInfo?["command"] as? String,
                  let command = NLEClipKeyboardCommand(rawValue: rawValue) else {
                return
            }
            handleNLEClipKeyboardCommand(command)
        }
    }

    private func deleteSelectedSubtitleForKeyboardShortcut() {
        guard allowsSubtitleTimelineEditingAtCurrentZoom else { return }
        guard let selectedID = selectedSubtitleID else { return }
        onDeleteSubtitleRow(selectedID)
    }

    private func editSelectedSubtitleForKeyboardShortcut() {
        // Owner (07-18, KEYBOARD_INPUT_SCENES.md): F2 and the pencil
        // transport button are the same toggle — enter (pausing playback,
        // creating a subtitle on a gap) or commit-and-exit.
        handleEditModeTogglePressed(source: "keyboard_f2")
    }

    private func adjustSelectedSubtitleStartForKeyboardShortcut(
        push: Bool,
        frameCount: Int
    ) {
        guard allowsSubtitleTimelineEditingAtCurrentZoom else { return }
        guard let selectedID = selectedSubtitleID else { return }
        adjustSegmentStart(
            segmentID: selectedID,
            push: push,
            frameCount: frameCount
        )
    }

    private func adjustSelectedSubtitleEndForKeyboardShortcut(
        push: Bool,
        frameCount: Int
    ) {
        guard allowsSubtitleTimelineEditingAtCurrentZoom else { return }
        guard let selectedID = selectedSubtitleID else { return }
        adjustSegmentEnd(
            segmentID: selectedID,
            push: push,
            frameCount: frameCount
        )
    }

    private func stepFrameForKeyboardShortcut(steps: Int) {
        onStepFrames(steps)
    }

    private func moveUpForKeyboardShortcut() {
        if editorMode.isEditing {
            movePlayheadToEditingSubtitleBoundaryForKeyboardShortcut(start: true)
            return
        } else if movePlayheadToCurrentSilenceBoundaryForKeyboardShortcut(start: true) {
            return
        } else {
            selectAdjacentSubtitle(direction: .up)
        }
    }

    private func moveDownForKeyboardShortcut() {
        if editorMode.isEditing {
            movePlayheadToEditingSubtitleBoundaryForKeyboardShortcut(start: false)
            return
        } else if movePlayheadToCurrentSilenceBoundaryForKeyboardShortcut(start: false) {
            return
        } else {
            selectAdjacentSubtitle(direction: .down)
        }
    }

    private func movePlayheadToEditingSubtitleBoundaryForKeyboardShortcut(
        start: Bool
    ) {
        let editingSegmentID =
            editingTimelineSubtitleID
            ?? editingSubtitleEditorID
            ?? selectedSubtitleID
            ?? activeSubtitleID
        let subtitles = timelineSubtitles.isEmpty
            ? editorSubtitles
            : timelineSubtitles
        guard let editingSegmentID,
              let segment = subtitles.first(where: { $0.id == editingSegmentID })
        else {
            logEditorInteractionTrace(
                action: "keyboard_navigation",
                phase: "editing_boundary_missing_target",
                source: start ? "keyboard_up" : "keyboard_down",
                flush: true
            )
            return
        }

        let currentFrame = videoState.currentFrame
        let range = FrameClockSync.segmentFrameRange(
            for: segment,
            fps: videoState.normalizedFPS
        )
        let targetFrame = start ? range.lowerBound : range.upperBound
        onStepFrames(targetFrame - currentFrame)
        logEditorInteractionTrace(
            action: "keyboard_navigation",
            phase: start
                ? "editing_segment_start_selected"
                : "editing_segment_end_selected",
            source: start ? "keyboard_up" : "keyboard_down",
            fields: [
                "segment_id": .string(editingSegmentID.uuidString),
                "origin_frame": .int(currentFrame),
                "target_frame": .int(targetFrame)
            ],
            flush: true
        )
    }

    private func movePlayheadToCurrentSilenceBoundaryForKeyboardShortcut(start: Bool) -> Bool {
        let currentFrame = videoState.currentFrame
        let fps = videoState.normalizedFPS
        for segment in timelineSubtitles where segment.isGap {
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
            guard currentFrame >= range.lowerBound,
                  currentFrame <= range.upperBound else {
                continue
            }
            let targetFrame = start ? range.lowerBound : range.upperBound
            onStepFrames(targetFrame - currentFrame)
            return true
        }
        return false
    }

    /// Phase 3 (A4/Q7): binds the special-button catalog to its already-wired
    /// editor entry points. Shared by the configurable rail (SpecialButtonRailView)
    /// and the Q7 keyboard shortcuts, so a tap and a shortcut run identical code.
    /// All 16 catalog actions are wired (owner-confirmed 2026-07-16): lasso enters
    /// the multi-select cover/merge/delete popup, translate runs the English
    /// bilingual-prep flow.
    ///
    /// Migration note (kpd/phase3-migrated): `onSpellCorrection` and
    /// `onTranslateEnglish` reach Subtitle Learning capabilities that main
    /// disabled after this branch was authored (SubtitleLearningFeature, main
    /// commits 73b17affd/66c24e39c/dbac942d5). Both are gated here with main's
    /// own guard idiom so a Q7 shortcut cannot reopen a surface the release
    /// state closed. Re-enabling stays a single flag change.
    var specialButtonActionHandlers: SpecialButtonActionHandlers {
        var handlers = SpecialButtonActionHandlers()
        handlers.onSkipBoundary = { direction in
            switch direction {
            case .forward: onJumpForward()
            case .backward: onJumpBackward()
            }
        }
        handlers.onStepFrame = { direction in
            switch direction {
            case .forward: onStepForwardFrame()
            case .backward: onStepBackwardFrame()
            }
        }
        handlers.onTogglePlayback = onTogglePlayback
        handlers.onToggleLoopPlayback = onToggleSelectedSubtitleLoopPlayback
        handlers.onAlignTiming = { handleTabPressed(source: "special_button") }
        handlers.onCutSubtitle = {
            _ = performPlayheadSliceGestureAction(
                .subtitleSplit,
                playheadFrame: videoState.currentFrame,
                source: "special_button"
            )
        }
        handlers.onCutClip = {
            _ = performPlayheadSliceGestureAction(
                .clipSplit,
                playheadFrame: videoState.currentFrame,
                source: "special_button"
            )
        }
        handlers.onEraseSelection = deleteSelectedSubtitleForKeyboardShortcut
        handlers.onLassoSelection = beginLassoSelectionFromSpecialButton
        handlers.onSpellCorrection = {
            guard SubtitleLearningFeature.isEnabled else {
                return
            }
            onApplyWordCorrections(nil)
        }
        handlers.onTranslateEnglish = {
            guard SubtitleLearningFeature.isEnabled else {
                return
            }
            onPrepareEnglishTranslation()
        }
        handlers.onEditMode = editSelectedSubtitleForKeyboardShortcut
        handlers.onSaveProject = {
            NotificationCenter.default.post(
                name: .taptionCommitPendingSubtitleTextEdits,
                object: nil
            )
            persistCurrentTimelineWorkspace()
            onSaveSRT()
        }
        handlers.onMicrophone = { beginDirectVoiceInputMode() }
        handlers.onUndo = { _ = onUndoSubtitleEdit() }
        handlers.onRedo = { _ = onRedoSubtitleEdit() }
        return handlers
    }

    private func handleEditorCanvasAppear() {
        requestForcedPopupFixturesIfNeeded()
        if !editorMode.isEditing {
            editorMode = .normal(selectedID: selectedSubtitleID)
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
        if editorMode.isEditing {
            onEditingModeChanged(false)
        }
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
        if suppressKeyboardHideForEscapeIfNeeded() {
            return
        }
        // Review B3: with only the residual hold up (no session) the
        // user-initiated-hide classifier can't fire (it requires a session),
        // leaving a zombie hold that re-summoned the keyboard on the next
        // play press. The hide key always ends the hold.
        let hasEditingSessionAtNotification =
            editorMode.activeEditingSession != nil
            || editingSubtitleEditorID != nil
            || editingTimelineSubtitleID != nil
        if !hasEditingSessionAtNotification {
            textInputNavigationController.endEditExitKeyboardRetentionHoldForUserHide()
        }
        if KeyboardNavigationOverlayPolicy.shouldFinalizeKeyboardHideWithoutEditingTarget(
            hasEditingSession: hasEditingSessionAtNotification,
            activeTextInputSegmentID: textInputNavigationController.activeSegmentID
        ) {
            textInputNavigationController.clear(
                preservingExplicitKeyboardHide:
                    textInputNavigationController.isExplicitKeyboardHideSuppressionActive
            )
            keyboardHeight = 0
            keyboardHideBeganWithActiveTextInput = false
            keyboardWasVisibleDuringTextEditingSession = false
            logEditorInteractionTrace(
                action: "keyboard_hide",
                phase: "will_hide_finalized_without_editing_target",
                source: "keyboard_notification",
                fields: [
                    "keyboard_hide_prevented": .bool(false),
                    "keyboard_dismiss_prevented": .bool(false),
                    "keyboard_hide_decision_reason": .string("no_editing_target"),
                    "active_text_input_segment_id": .string(""),
                    "keyboard_retention_active": .bool(
                        textInputNavigationController.isKeyboardRetentionActive
                    )
                ],
                flush: true
            )
            return
        }
        keyboardHideEventCount += 1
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
            keyboardRetentionTextFieldIsFirstResponder: keyboardRetentionTextFieldIsFirstResponder,
            hasAnyActiveTextInputRegistration: hasAnyActiveTextInputRegistration
        ).rawValue
        let editingSessionTargetID =
            editingTimelineSubtitleID
            ?? editingSubtitleEditorID
            ?? textInputNavigationController.activeSegmentID
            ?? selectedSubtitleID
        let visibleTextInputAvailable =
            textInputNavigationController.activeTextViewIsWindowAttachedForDiagnostics
        let keyboardHideRequestContext = [
            "keyboard_will_hide_context=\(keyboardWillHideContext)",
            "editing_session_target_id=\(editingSessionTargetID?.uuidString ?? "")",
            "active_text_input_segment_id=\(textInputNavigationController.activeSegmentID?.uuidString ?? "")",
            "visible_text_input_available=\(visibleTextInputAvailable ? 1 : 0)",
            "active_text_view_first_responder=\(activeTextViewIsFirstResponder ? 1 : 0)",
            "retention_text_field_first_responder=\(keyboardRetentionTextFieldIsFirstResponder ? 1 : 0)",
            "timeline_viewport_offset_x=\(Double(timelineViewportState.contentOffsetX))"
        ].joined(separator: "|")
        logEditorInteractionTrace(
            action: "keyboard_hide",
            phase: "will_hide",
            source: "keyboard_notification",
            fields: [
                "keyboard_hide_event_count": .int(keyboardHideEventCount),
                "keyboard_height_before_hide_decision": .double(Double(keyboardHeight)),
                "keyboard_will_hide_context": .string(keyboardWillHideContext),
                "keyboard_hide_request_context": .string(keyboardHideRequestContext),
                "cursor_visibility_context": .string(keyboardHideRequestContext),
                "visible_text_input_available": .bool(visibleTextInputAvailable),
                "editing_session_target_id": .string(editingSessionTargetID?.uuidString ?? ""),
                "active_text_input_segment_id": .string(
                    textInputNavigationController.activeSegmentID?.uuidString ?? ""
                ),
                "timeline_viewport_offset_x": .double(Double(timelineViewportState.contentOffsetX)),
                "active_text_view_is_first_responder": .bool(activeTextViewIsFirstResponder),
                "active_text_view_window_attached": .bool(
                    textInputNavigationController.activeTextViewIsWindowAttachedForDiagnostics
                ),
                "keyboard_retention_text_field_is_first_responder": .bool(
                    keyboardRetentionTextFieldIsFirstResponder
                ),
                "keyboard_retention_text_field_window_attached": .bool(
                    textInputNavigationController.keyboardRetentionTextFieldIsWindowAttachedForDiagnostics
                ),
                "keyboard_retention_active": .bool(textInputNavigationController.isKeyboardRetentionActive),
                "boundary_drag_keyboard_preservation_active": .bool(boundaryDragKeyboardPreservationActive),
                "boundary_preservation_elapsed_ms": .int(
                    textInputNavigationController.boundaryDragKeyboardPreservationElapsedMillisecondsForDiagnostics
                ),
                "has_active_text_input_registration": .bool(hasAnyActiveTextInputRegistration),
                "has_focused_text_input_registration": .bool(
                    textInputNavigationController.hasFocusedTextInputRegistration
                )
            ],
            flush: true
        )
        // GCKeyboard connect and physical UIPress promotion can release the
        // hidden software-keyboard retention responder. UIKit delivers that
        // resulting will-hide notification later, sometimes after F2 has
        // already installed the new editing text view. It is a responder
        // normalization event, not a request to end the new editing session.
        if isHardwareKeyboardActiveForInputRouting {
            keyboardHeight = 0
            keyboardHideBeganWithActiveTextInput = false
            keyboardWasVisibleDuringTextEditingSession = false
            logEditorInteractionTrace(
                action: "keyboard_hide",
                phase: "will_hide_ignored_hardware_keyboard_active",
                source: "keyboard_notification",
                fields: [
                    "hardware_keyboard_present": .bool(true),
                    "keyboard_hide_prevented": .bool(true),
                    "keyboard_dismiss_prevented": .bool(true)
                ],
                flush: true
            )
            return
        }
        // Owner ABSOLUTE RULE: a genuine user-initiated soft-keyboard hide (iPad
        // dismiss key) ALWAYS dismisses editing and drops the keyboard — before
        // any preservation branch below can defer it or re-arm focus. During real
        // row-to-row navigation / boundary drag the shield flags are set, so this
        // is false and the existing ladder runs unchanged.
        let hasEditingSessionAtHide = editingSubtitleEditorID != nil || editingTimelineSubtitleID != nil
        let recentBoundaryJumpForUserHide = hasEditingSessionAtHide
            && textInputNavigationController.hasRecentBoundaryJumpKeyboardPreservation(maximumAge: EditorTextInputNavigationController.boundaryJumpUserHideShieldMaximumAge)
        if KeyboardNavigationOverlayPolicy.isUserInitiatedKeyboardHide(
            hasEditingSession: hasEditingSessionAtHide,
            keyboardWasVisibleDuringTextEditingSession: keyboardWasVisibleDuringTextEditingSession,
            activeTextViewIsFirstResponder: activeTextViewIsFirstResponder,
            keyboardRetentionTextFieldIsFirstResponder:
                keyboardRetentionTextFieldIsFirstResponder,
            isHardwareKeyboardActive: isHardwareKeyboardActiveForInputRouting,
            isFloatingNavigationInteractionActive: textInputNavigationController.isKeyboardNavigationInteractionActive,
            hasPendingSubtitleEditorTransfer: textInputNavigationController.pendingSubtitleEditorTransferTargetID != nil,
            isBlockingFocusAcquisitionForKeyboardHide: textInputNavigationController.isBlockingFocusAcquisitionForKeyboardHide,
            isBoundaryDragKeyboardPreservationActive: boundaryDragKeyboardPreservationActive,
            hasRecentBoundaryJumpPreservation: recentBoundaryJumpForUserHide,
            hasRecentKeyboardPreservingTouch: textInputNavigationController.hasRecentKeyboardPreservingTouch(
                maximumAge: EditorTextInputNavigationController.preservingTouchUserHideShieldMaximumAge
            ),
            hasPendingKeyboardRetentionInput: textInputNavigationController.keyboardRetentionInputSegmentID != nil,
            hasRecentSubtitleListScrollRetention: textInputNavigationController.hasRecentSubtitleListScroll()
        ) {
            textInputNavigationController.beginExplicitKeyboardHideRequest(
                for: editingTimelineSubtitleID ?? editingSubtitleEditorID ?? selectedSubtitleID
            )
            cancelDeferredSubtitleEditTextFocusForExplicitKeyboardHide()
            keyboardWasVisibleDuringTextEditingSession = false
            keyboardHeight = 0
            dismissActiveSubtitleEditor()
            logEditorInteractionTrace(
                action: "keyboard_hide",
                phase: "user_initiated_hide_forced_dismiss",
                source: "keyboard_notification",
                fields: ["keyboard_hide_forced_dismiss": .bool(true)],
                flush: true
            )
            return
        }
        if dismissEmptyTimelineEditingOnKeyboardHideIfNeeded(
            source: "keyboard_notification",
            notificationHeight: nil
        ) {
            return
        }
        if dismissGapEditingOnKeyboardHideIfNeeded(
            source: "keyboard_notification",
            notificationHeight: nil
        ) {
            return
        }
        if preserveKeyboardForLockedEditingIfNeeded() {
            keyboardHeight = max(keyboardHeight, KeyboardNavigationOverlayPolicy.simulatedKeyboardHeight)
            keyboardHideBeganWithActiveTextInput = false
            return
        }
        let hasEditingSession = editingSubtitleEditorID != nil || editingTimelineSubtitleID != nil
        let hasFocusedTextInput =
            isSubtitleEditorTextFocused
            || isTimelineSubtitleTextFocused
            || textInputNavigationController.hasFocusedTextInputRegistration
        let currentEditingSegmentID = editingTimelineSubtitleID
            ?? editingSubtitleEditorID
            ?? selectedSubtitleID
        let isBlockingFocusAcquisition =
            textInputNavigationController.isBlockingFocusAcquisitionForKeyboardHide
        let isBoundaryDragKeyboardPreservationActive =
            textInputNavigationController.isBoundaryDragKeyboardPreservationActive
        let hasPendingExplicitKeyboardHide =
            textInputNavigationController.isExplicitKeyboardHideSuppressionActive
        let hasPendingSubtitleEditorTransfer =
            textInputNavigationController.pendingSubtitleEditorTransferTargetID != nil
        let hasRecentKeyboardPreservingTouch =
            textInputNavigationController.hasRecentKeyboardPreservingTouch(
                maximumAge: EditorTextInputNavigationController.preservingTouchUserHideShieldMaximumAge
            )
        let isHardwareKeyboardActive = isHardwareKeyboardActiveForInputRouting
        // ipad-boundary-jump-rapid-keyboard-loss: a keyboard-will-hide triggered by
        // a rapid << / >> burst arrives ~1s after the last press — after the
        // focus-acquisition/retention/recent-touch shields have all expired — so
        // the classifier saw no preservation and dismissed the keyboard. Keep the
        // keyboard preserved for a short grace window after boundary-jump activity.
        let hasRecentBoundaryJumpPreservation =
            hasEditingSession
            && textInputNavigationController.hasRecentBoundaryJumpKeyboardPreservation(maximumAge: EditorTextInputNavigationController.boundaryJumpUserHideShieldMaximumAge)
        let preservesKeyboardForNavigationHide =
            KeyboardNavigationOverlayPolicy.shouldPreserveKeyboardHideForNavigationFocus(
                isKeyboardRetentionActive: textInputNavigationController.isKeyboardRetentionActive,
                isBlockingFocusAcquisitionForKeyboardHide: isBlockingFocusAcquisition,
                hasRecentKeyboardPreservingTouch: hasRecentKeyboardPreservingTouch
            )
            || hasRecentBoundaryJumpPreservation
        let hasFocusPreservationBlocker =
            hasPendingSubtitleEditorTransfer
            || isBlockingFocusAcquisition
            || textInputNavigationController.keyboardRetentionInputSegmentID != nil
            || textInputNavigationController.isKeyboardRetentionActive
        let shouldDismissEditing = KeyboardNavigationOverlayPolicy.shouldDismissEditingOnSoftwareKeyboardHide(
            keyboardHeight: keyboardHeight,
            isHardwareKeyboardActive: isHardwareKeyboardActive,
            isFloatingNavigationInteractionActive: textInputNavigationController.isKeyboardNavigationInteractionActive,
            isKeyboardRetentionActive: textInputNavigationController.isKeyboardRetentionActive,
            isKeyboardPersistenceLocked: keepsKeyboardLockedDuringTextEditing,
            hasPendingSubtitleEditorTransfer: hasPendingSubtitleEditorTransfer,
            isBlockingFocusAcquisitionForKeyboardHide: isBlockingFocusAcquisition,
            hasRecentKeyboardPreservingTouch: hasRecentKeyboardPreservingTouch,
            hasPendingExplicitKeyboardHide: hasPendingExplicitKeyboardHide,
            isSubtitleEditorTextFocused: isSubtitleEditorTextFocused,
            isTimelineSubtitleTextFocused: isTimelineSubtitleTextFocused,
            editingSubtitleEditorID: editingSubtitleEditorID,
            editingTimelineSubtitleID: editingTimelineSubtitleID
        )
        if shouldDismissEditing,
           editingTimelineSubtitleID != nil,
           !keyboardWasVisibleDuringTextEditingSession,
           !hasPendingExplicitKeyboardHide {
            keyboardHeight = max(keyboardHeight, KeyboardNavigationOverlayPolicy.simulatedKeyboardHeight)
            keyboardHideBeganWithActiveTextInput = false
            logEditorInteractionTrace(
                action: "keyboard_hide",
                phase: "will_hide_ignored_during_initial_focus_acquisition",
                source: "keyboard_notification",
                fields: [
                    "keyboard_hide_prevented": .bool(true),
                    "keyboard_dismiss_prevented": .bool(true),
                    "keyboard_preservation_reason": .string("initial_focus_request_remains_authoritative"),
                    "dismiss_prevention_reason": .string("initial_focus_request_remains_authoritative"),
                    "focus_rearm_suppressed": .bool(true),
                    "keyboard_was_visible_during_text_editing": .bool(keyboardWasVisibleDuringTextEditingSession)
                ],
                flush: true
            )
            return
        }
        let focusedHideTreatedAsExplicit =
            hasEditingSession
            && hasFocusedTextInput
            && !isHardwareKeyboardActive
            && !textInputNavigationController.isKeyboardNavigationInteractionActive
            && !hasPendingSubtitleEditorTransfer
            && !isBlockingFocusAcquisition
            && !preservesKeyboardForNavigationHide
        let shouldQueueExplicitKeyboardHide =
            hasEditingSession
            && !shouldDismissEditing
            && !focusedHideTreatedAsExplicit
            && !textInputNavigationController.isKeyboardNavigationInteractionActive
            && hasFocusPreservationBlocker
            && !preservesKeyboardForNavigationHide
        let keyboardHeightBeforeDecision = keyboardHeight
        keyboardHideBeganWithActiveTextInput = hasEditingSession
            && !hasFocusedTextInput
            && !textInputNavigationController.isKeyboardNavigationInteractionActive
            && !hasPendingSubtitleEditorTransfer
            && textInputNavigationController.keyboardRetentionInputSegmentID == nil
            && !isBlockingFocusAcquisition
            && !textInputNavigationController.isKeyboardRetentionActive
        let preservedKeyboardHeight = max(keyboardHeight, KeyboardNavigationOverlayPolicy.simulatedKeyboardHeight)
        keyboardHeight = preservesKeyboardForNavigationHide ? preservedKeyboardHeight : 0
        if shouldQueueExplicitKeyboardHide {
            keyboardHideBeganWithActiveTextInput = true
            keyboardWasVisibleDuringTextEditingSession = false
            textInputNavigationController.beginExplicitKeyboardHideRequest(
                for: currentEditingSegmentID
            )
            cancelDeferredSubtitleEditTextFocusForExplicitKeyboardHide()
            logEditorInteractionTrace(
                action: "keyboard_hide",
                phase: "explicit_keyboard_hide_queued",
                source: "keyboard_notification",
                fields: [
                    "has_editing_session": .bool(hasEditingSession),
                    "has_focused_text_input": .bool(hasFocusedTextInput),
                    "keyboard_hide_request_context": .string(keyboardHideRequestContext),
                    "cursor_visibility_context": .string(keyboardHideRequestContext),
                    "visible_text_input_available": .bool(visibleTextInputAvailable),
                    "editing_session_target_id": .string(editingSessionTargetID?.uuidString ?? ""),
                    "active_text_input_segment_id": .string(
                        textInputNavigationController.activeSegmentID?.uuidString ?? ""
                    ),
                    "timeline_viewport_offset_x": .double(Double(timelineViewportState.contentOffsetX)),
                    "keyboard_height_before_hide_decision": .double(Double(keyboardHeightBeforeDecision)),
                    "keyboard_height_after_hide_decision": .double(Double(keyboardHeight)),
                    "hardware_keyboard_present": .bool(isHardwareKeyboardActive),
                    "has_focus_preservation_blocker": .bool(hasFocusPreservationBlocker),
                    "has_pending_explicit_keyboard_hide": .bool(hasPendingExplicitKeyboardHide),
                    "blocking_focus_acquisition_for_keyboard_hide": .bool(isBlockingFocusAcquisition),
                    "boundary_drag_keyboard_preservation_active": .bool(
                        isBoundaryDragKeyboardPreservationActive
                    ),
                    "is_boundary_drag_active": .bool(isBoundaryDragKeyboardPreservationActive),
                    // ipad-boundary-jump-rapid-keyboard-loss diagnostics: shows
                    // whether the << / >> grace window was active when this hide was
                    // queued (false here means the grace had already expired before
                    // the OS delivered the will-hide -> candidate to widen the grace).
                    "has_recent_boundary_jump_preservation": .bool(hasRecentBoundaryJumpPreservation),
                    "keyboard_preservation_reason": .string(
                        isBoundaryDragKeyboardPreservationActive ? "boundary_drag_active" : ""
                    ),
                    "dismiss_prevention_reason": .string(
                        isBoundaryDragKeyboardPreservationActive ? "boundary_drag_active" : ""
                    ),
                    "keyboard_hide_prevented": .bool(true),
                    "keyboard_dismiss_prevented": .bool(true),
                    "settled_focus_segment_for_keyboard_hide": .bool(
                        textInputNavigationController.isSettledFocusedSegmentForKeyboardHide
                    ),
                    "has_pending_subtitle_editor_transfer": .bool(hasPendingSubtitleEditorTransfer),
                    "has_keyboard_retention_blocker": .bool(textInputNavigationController.isKeyboardRetentionActive),
                    "keyboard_hide_decision_reason": .string("queue_explicit_hide")
                ],
                flush: true
            )
            return
        }
        if shouldDismissEditing || focusedHideTreatedAsExplicit {
            textInputNavigationController.beginExplicitKeyboardHideRequest(
                for: currentEditingSegmentID
            )
            cancelDeferredSubtitleEditTextFocusForExplicitKeyboardHide()
            keyboardWasVisibleDuringTextEditingSession = false
        }
        logEditorInteractionTrace(
            action: "keyboard_hide",
            phase: shouldDismissEditing || focusedHideTreatedAsExplicit
                ? "will_hide_dismiss_editing"
                : "will_hide_preserved",
            source: "keyboard_notification",
            fields: [
                "has_editing_session": .bool(hasEditingSession),
                "has_focused_text_input": .bool(hasFocusedTextInput),
                "keyboard_hide_request_context": .string(keyboardHideRequestContext),
                "cursor_visibility_context": .string(keyboardHideRequestContext),
                "visible_text_input_available": .bool(visibleTextInputAvailable),
                "editing_session_target_id": .string(editingSessionTargetID?.uuidString ?? ""),
                "active_text_input_segment_id": .string(
                    textInputNavigationController.activeSegmentID?.uuidString ?? ""
                ),
                "timeline_viewport_offset_x": .double(Double(timelineViewportState.contentOffsetX)),
                "keyboard_height_before_hide_decision": .double(Double(keyboardHeightBeforeDecision)),
                "keyboard_height_after_hide_decision": .double(Double(keyboardHeight)),
                "keyboard_hide_began_with_active_text_input": .bool(keyboardHideBeganWithActiveTextInput),
                "should_dismiss_editing": .bool(shouldDismissEditing || focusedHideTreatedAsExplicit),
                "focused_hide_treated_as_explicit": .bool(focusedHideTreatedAsExplicit),
                "hardware_keyboard_present": .bool(isHardwareKeyboardActive),
                "has_focus_preservation_blocker": .bool(hasFocusPreservationBlocker),
                "has_pending_explicit_keyboard_hide": .bool(hasPendingExplicitKeyboardHide),
                "has_pending_subtitle_editor_transfer": .bool(hasPendingSubtitleEditorTransfer),
                "blocking_focus_acquisition_for_keyboard_hide": .bool(isBlockingFocusAcquisition),
                "boundary_drag_keyboard_preservation_active": .bool(
                    isBoundaryDragKeyboardPreservationActive
                ),
                "is_boundary_drag_active": .bool(isBoundaryDragKeyboardPreservationActive),
                "boundary_drag_keyboard_preservation_id": .string(
                    textInputNavigationController.boundaryDragKeyboardPreservationSegmentID?.uuidString ?? ""
                ),
                "keyboard_preservation_reason": .string(
                    isBoundaryDragKeyboardPreservationActive ? "boundary_drag_active" : (
                        preservesKeyboardForNavigationHide ? "navigation_focus" : ""
                    )
                ),
                "dismiss_prevention_reason": .string(
                    isBoundaryDragKeyboardPreservationActive ? "boundary_drag_active" : (
                        preservesKeyboardForNavigationHide ? "navigation_focus" : ""
                    )
                ),
                "keyboard_hide_prevented": .bool(!(shouldDismissEditing || focusedHideTreatedAsExplicit)),
                "keyboard_dismiss_prevented": .bool(!(shouldDismissEditing || focusedHideTreatedAsExplicit)),
                "recent_keyboard_preserving_touch": .bool(hasRecentKeyboardPreservingTouch),
                "preserves_keyboard_for_navigation_hide": .bool(preservesKeyboardForNavigationHide),
                "settled_focus_segment_for_keyboard_hide": .bool(
                    textInputNavigationController.isSettledFocusedSegmentForKeyboardHide
                ),
                "keyboard_hide_decision_reason": .string(
                    shouldDismissEditing ? "policy_dismiss" : (
                        focusedHideTreatedAsExplicit ? "focused_hide_explicit" : (
                            preservesKeyboardForNavigationHide ? "navigation_focus_preserved" : "preserved"
                        )
                    )
                )
            ],
            flush: true
        )
        guard shouldDismissEditing || focusedHideTreatedAsExplicit else {
            return
        }
        dismissActiveSubtitleEditor()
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
    }

    private func finalizeKeyboardDismissIfNeeded() {
        let _ = logKeyboardLifecycleFunction()
        defer {
            keyboardHideBeganWithActiveTextInput = false
            keyboardWasVisibleDuringTextEditingSession = false
        }
        guard !suppressKeyboardHideForEscapeIfNeeded() else {
            return
        }
        if dismissEmptyTimelineEditingOnKeyboardHideIfNeeded(
            source: "keyboard_did_hide",
            notificationHeight: nil
        ) {
            return
        }
        if dismissGapEditingOnKeyboardHideIfNeeded(
            source: "keyboard_did_hide",
            notificationHeight: nil
        ) {
            return
        }
        if textInputNavigationController.hasPendingExplicitKeyboardHide,
           editingSubtitleEditorID != nil || editingTimelineSubtitleID != nil,
           !textInputNavigationController.isKeyboardNavigationInteractionActive {
            textInputNavigationController.consumeExplicitKeyboardHideIfReady(
                focusedSegmentID: editingTimelineSubtitleID ?? editingSubtitleEditorID
            )
            cancelDeferredSubtitleEditTextFocusForExplicitKeyboardHide()
            logEditorInteractionTrace(
                action: "keyboard_hide",
                phase: "explicit_keyboard_hide_consumed_after_transition",
                source: "keyboard_notification",
                fields: [
                    "keyboard_hide_began_with_active_text_input": .bool(keyboardHideBeganWithActiveTextInput),
                    "keyboard_was_visible_during_text_editing": .bool(keyboardWasVisibleDuringTextEditingSession),
                    "has_pending_explicit_keyboard_hide": .bool(
                        textInputNavigationController.hasPendingExplicitKeyboardHide
                    ),
                    "keyboard_navigation_interaction_active": .bool(
                        textInputNavigationController.isKeyboardNavigationInteractionActive
                    ),
                    "blocking_focus_acquisition_for_keyboard_hide": .bool(
                        textInputNavigationController.isBlockingFocusAcquisitionForKeyboardHide
                    ),
                    "boundary_drag_keyboard_preservation_active": .bool(
                        textInputNavigationController.isBoundaryDragKeyboardPreservationActive
                    ),
                    "is_boundary_drag_active": .bool(
                        textInputNavigationController.isBoundaryDragKeyboardPreservationActive
                    ),
                    "keyboard_preservation_reason": .string(
                        textInputNavigationController.isBoundaryDragKeyboardPreservationActive
                            ? "boundary_drag_active"
                            : ""
                    ),
                    "dismiss_prevention_reason": .string(
                        textInputNavigationController.isBoundaryDragKeyboardPreservationActive
                            ? "boundary_drag_active"
                            : ""
                    )
                ],
                flush: true
            )
            dismissActiveSubtitleEditor()
            return
        }
        let hasEditingSessionAtDidHide =
            editorMode.activeEditingSession != nil
            || editingSubtitleEditorID != nil
            || editingTimelineSubtitleID != nil
        let activeTextInputSegmentIDAtDidHide =
            textInputNavigationController.activeSegmentID
        if KeyboardNavigationOverlayPolicy
            .shouldFinalizeKeyboardHideWithoutEditingTarget(
                hasEditingSession: hasEditingSessionAtDidHide,
                activeTextInputSegmentID: activeTextInputSegmentIDAtDidHide
            )
        {
            textInputNavigationController.clear(
                preservingExplicitKeyboardHide:
                    textInputNavigationController
                        .isExplicitKeyboardHideSuppressionActive
            )
            keyboardHeight = 0
            keyboardHideBeganWithActiveTextInput = false
            keyboardWasVisibleDuringTextEditingSession = false
            logEditorInteractionTrace(
                action: "keyboard_hide",
                phase: "did_hide_finalized_without_editing_target",
                source: "keyboard_notification",
                fields: [
                    "has_editing_session": .bool(hasEditingSessionAtDidHide),
                    "active_text_input_segment_id": .string(
                        activeTextInputSegmentIDAtDidHide?.uuidString ?? ""
                    )
                ],
                flush: true
            )
            return
        }

        let shouldFinalize = KeyboardNavigationOverlayPolicy.shouldFinalizeEditingOnSoftwareKeyboardDidHide(
            isHardwareKeyboardActive: isHardwareKeyboardActiveForInputRouting,
            isKeyboardRetentionActive: textInputNavigationController.isKeyboardRetentionActive,
            isKeyboardPersistenceLocked: keepsKeyboardLockedDuringTextEditing,
            hasPendingSubtitleEditorTransfer: textInputNavigationController.pendingSubtitleEditorTransferTargetID != nil,
            isBlockingFocusAcquisitionForKeyboardHide: textInputNavigationController.isBlockingFocusAcquisitionForKeyboardHide,
            hasPendingExplicitKeyboardHide: textInputNavigationController.isExplicitKeyboardHideSuppressionActive,
            hasActiveTextInputRegistration: textInputNavigationController.hasAnyActiveTextInputRegistration,
            keyboardHideBeganWithActiveTextInput: keyboardHideBeganWithActiveTextInput,
            keyboardWasVisibleDuringTextEditingSession: keyboardWasVisibleDuringTextEditingSession,
            editingSubtitleEditorID: editingSubtitleEditorID,
            editingTimelineSubtitleID: editingTimelineSubtitleID
        )
        logEditorInteractionTrace(
            action: "keyboard_hide",
            phase: shouldFinalize ? "did_hide_finalize_editing" : "did_hide_preserved",
            source: "keyboard_notification",
            fields: [
                "keyboard_hide_began_with_active_text_input": .bool(keyboardHideBeganWithActiveTextInput),
                "keyboard_was_visible_during_text_editing": .bool(keyboardWasVisibleDuringTextEditingSession),
                "should_finalize_editing": .bool(shouldFinalize),
                "hardware_keyboard_present": .bool(isHardwareKeyboardActiveForInputRouting),
                "has_pending_explicit_keyboard_hide": .bool(
                    textInputNavigationController.isExplicitKeyboardHideSuppressionActive
                ),
                "has_pending_subtitle_editor_transfer": .bool(
                    textInputNavigationController.pendingSubtitleEditorTransferTargetID != nil
                ),
                "blocking_focus_acquisition_for_keyboard_hide": .bool(
                    textInputNavigationController.isBlockingFocusAcquisitionForKeyboardHide
                ),
                "boundary_drag_keyboard_preservation_active": .bool(
                    textInputNavigationController.isBoundaryDragKeyboardPreservationActive
                ),
                "is_boundary_drag_active": .bool(
                    textInputNavigationController.isBoundaryDragKeyboardPreservationActive
                ),
                "boundary_drag_keyboard_preservation_id": .string(
                    textInputNavigationController.boundaryDragKeyboardPreservationSegmentID?.uuidString ?? ""
                ),
                "keyboard_preservation_reason": .string(
                    textInputNavigationController.isBoundaryDragKeyboardPreservationActive
                        ? "boundary_drag_active"
                        : ""
                ),
                "dismiss_prevention_reason": .string(
                    textInputNavigationController.isBoundaryDragKeyboardPreservationActive
                        ? "boundary_drag_active"
                        : ""
                ),
                "keyboard_hide_prevented": .bool(!shouldFinalize),
                "keyboard_dismiss_prevented": .bool(!shouldFinalize),
                "keyboard_retention_active": .bool(textInputNavigationController.isKeyboardRetentionActive),
                "has_active_text_input_registration": .bool(
                    textInputNavigationController.hasAnyActiveTextInputRegistration
                ),
                "has_editing_session": .bool(
                    editingSubtitleEditorID != nil || editingTimelineSubtitleID != nil
                ),
                "editing_session_surface": .string(
                    editorMode.activeEditingSession.map { "\($0.surface)" } ?? ""
                ),
                "keyboard_finalize_decision_reason": .string(
                    shouldFinalize ? "policy_finalize" : "policy_preserve"
                )
            ],
            flush: true
        )
        guard shouldFinalize else {
            return
        }
        dismissActiveSubtitleEditor()
    }

    private func adjustSegmentStart(
        segmentID: UUID,
        push: Bool,
        frameCount: Int = 1
    ) {
        guard let segment = editorSubtitles.first(where: { $0.id == segmentID }) else { return }
        let fps = videoState.normalizedFPS
        let currentFrame = FrameClockSync.frame(for: segment.start, fps: fps)
        let delta = max(1, frameCount) * (push ? 1 : -1)
        let targetFrame = currentFrame + delta
        if let proposal = onAdjustSubtitleBoundary(segmentID, .start, targetFrame) {
            requestSubtitleMergeProposal(proposal)
        }
    }

    private func adjustSegmentEnd(
        segmentID: UUID,
        push: Bool,
        frameCount: Int = 1
    ) {
        guard let segment = editorSubtitles.first(where: { $0.id == segmentID }) else { return }
        let fps = videoState.normalizedFPS
        let currentFrame = FrameClockSync.frame(for: segment.end, fps: fps)
        let delta = max(1, frameCount) * (push ? 1 : -1)
        let targetFrame = currentFrame + delta
        if let proposal = onAdjustSubtitleBoundary(segmentID, .end, targetFrame) {
            requestSubtitleMergeProposal(proposal)
        }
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
                    centersEditorRow: true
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
