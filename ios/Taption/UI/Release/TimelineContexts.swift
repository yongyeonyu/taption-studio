import SwiftUI
import Combine
import TaptionCoreEngine

enum TimelineInteractionMode: String, Equatable, Sendable {
    case normal
    case subtitleEditing = "subtitle_editing"
}

/// Consolidated read-only state and configuration context for timeline view components.
/// This struct groups properties that were previously drilled down step-by-step
/// from `EditorCanvasView` to `SubtitleSegmentsPanelView`, `SubtitleFrameTrackView`, and others.
struct TimelinePresentationContext {
    /// List of all subtitle segments to render
    let subtitles: [SubtitleSegment]

    /// Effective project avatar configuration used by the selected-segment
    /// special button and its expression picker.
    let subtitleStyleSettings: SubtitleStyleSettings

    /// Identity for the currently materialized subtitle rows. Timing and Voice
    /// previews deliberately use a non-canonical fingerprint here.
    let subtitlesRevision: Int

    /// Monotonic document revision used by synchronous committed packets.
    let canonicalSubtitlesRevision: Int

    /// Distinguishes a legitimate same-document preview from a stale SwiftUI
    /// reconciliation captured before the committed packet was published.
    let hasTransientSubtitlePresentation: Bool

    /// Current video presentation state containing timing and playback details
    let videoState: VideoPresentationState

    let playTimePublisher: PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>

    /// Synchronous post-cache publication path for the mounted retained
    /// subtitle surface. SwiftUI context refresh is reconciliation only.
    let committedSubtitlePresentationCoordinator:
        SubtitleTimelineCommittedPresentationCoordinator

    /// The total duration of the timeline measured in frames
    let timelineTotalFrames: Int

    /// Flag indicating whether the video media has finished loading
    let isVideoLoaded: Bool

    /// Flag indicating whether premium features are unlocked/active
    let isPremiumActive: Bool

    /// Flag indicating whether the application is running in beta mode
    let isBetaMode: Bool

    /// The UUID of the currently active subtitle segment (closest to the playhead)
    let activeSubtitleID: UUID?

    /// The UUID of the currently selected subtitle segment
    let selectedSubtitleID: UUID?

    /// A set of UUIDs of subtitle segments that overlap with others
    let overlappingSubtitleIDs: Set<UUID>

    /// Unsaved changes for editing subtitles
    let unsavedSubtitleChanges: SubtitleUnsavedChangeSet

    /// Token representing the current selection focus source/mode
    let selectionFocusToken: String?

    /// How the viewport should respond when a selection focus token changes
    let selectionFollowBehavior: TimelineSelectionFollowBehavior

    /// Frame number to focus navigation on, if specified
    let navigationFocusFrame: Int?

    /// Flag indicating whether video playback is active
    let isPlaying: Bool

    /// Ungated playback clock state for lightweight live surfaces.
    let playbackClockIsPlaying: Bool

    /// Flag indicating whether the loop playback mode for the selected subtitle is active
    let isSelectedSubtitleLoopPlaybackActive: Bool

    let canUndoSubtitleEdit: Bool
    let subtitleUndoCount: Int
    let canRedoSubtitleEdit: Bool
    let subtitleRedoCount: Int

    /// The UUID of the subtitle segment currently being text-edited on the timeline
    let editingSubtitleID: UUID?

    /// The timeline subtitle segment that should actively reclaim text focus.
    let focusedEditingSubtitleID: UUID?

    /// Resolved iPad UI mode. Nil means the phone/fallback layout path is active.
    let editorUIMode: EditorUIMode?

    /// Diagnostic join key advanced only when normal/editing ownership crosses
    /// the mode boundary. It lets retained UIKit hosts, SwiftUI fallback
    /// ownership, and the transition store be correlated in device logs.
    let editorModeTransitionGeneration: UInt64

    /// Stable text-input ownership derived from the mounted timeline surface
    /// route, not from keyboard height or an animated UI-mode transition.
    let hostsEditModeSubtitleOverlayEditor: Bool

    /// Portrait integrated edit mode keeps the touch widget visible beside the software keyboard.
    let keepsTouchWidgetVisibleDuringEditing: Bool

    /// Whether the software keyboard is currently visible for timeline text editing.
    let isSoftwareKeyboardVisibleDuringEditing: Bool

    /// Keyboard navigation mode to render as a fixed touch-widget control in portrait editing.
    let keyboardNavigationMode: KeyboardNavigationOverlayMode?

    /// Extra vertical reach for the portrait special control column so it can end just above the software keyboard.

    /// Whether the timeline panel owns its touchpad, zoom, and special controls inline.
    let showsEmbeddedTouchControls: Bool

    /// Visual preview helper for split operations
    let splitPreview: SubtitleSegmentSplitPreview?

    /// State of draft split operations
    let subtitleSplitDraft: SubtitleSplitDraftState?

    /// State of draft playhead silence additions
    let silencePlayheadAddDraft: SilencePlayheadAddDraftState?

    /// Active merge proposal between adjacent subtitles
    let subtitleMergeProposal: SubtitleSegmentMergeProposal?

    /// Selection action state for multi-select
    let subtitleSelectionActionState: SubtitleSegmentSelectionActionState?

    /// Active merge/overwrite proposal for selected NLE clip editing.
    let nleClipMergeProposal: NLEMulticlipTimelinePlanner.ClipMergeProposal?

    /// Selection move state for drag-and-move
    let subtitleSelectionMoveState: SubtitleSegmentSelectionActionState?

    /// Current visual playhead rendering state
    let playheadVisualState: PlayheadVisualState

    /// Flag indicating whether the playhead line should be drawn on the track
    let showsPlayheadLine: Bool

    /// Vertical drag offset for touchpad slice interaction
    let trackpadSliceVisualOffsetY: CGFloat

    /// Surface currently targeted by the playhead oval/red slice grip.
    let sliceEditTarget: TimelineSliceEditTarget

    /// Recording/voice script authoring state
    let voiceScriptState: VoiceScriptAuthoringState

    /// Recognized speech ranges to display on the waveform/track
    let speechRanges: [WaveformSpeechRange]

    /// Immutable cut-boundary candidates from project sidecar or background detection
    let cutBoundaryCandidates: TimelineCutBoundaryCandidateStore

    /// Video clip manifest for the NLE timeline strip.
    let nleTimelineClips: [AISSProjectMappedClip]
    var timelineFillerState: TaptionTimelineFillerState = .empty
    var nleClipTransitions: [NLEClipTransition] = []
    var nleClipTransitionProjection: NLEClipTransitionProjection? = nil
    let selectedNLEClipTransitionPair: NLEClipTransitionPair?

    /// Transient thumbnail-order mode. The feature coordinator owns this value;
    /// the timeline only renders it and routes intents back to that owner.
    var clipReorderModePresentation: ClipReorderModePresentation = .idle

    /// Prebuilt boundary lookup for touch-widget haptics. Constructed only
    /// when subtitle/clip source state changes; 240 Hz gesture samples perform
    /// binary searches without rebuilding or allocating.
    let trackpadSegmentBoundaryIndex: TouchWidgetSegmentBoundaryIndex

    /// The currently selected NLE clip ID, if any.
    let selectedNLEClipID: String?

    /// Flag indicating whether the playhead is currently snapped to VAD
    let isPlayheadSnapped: Bool

    /// Locking mode configuration for trackpad playhead scrubbing
    let forceTrackpadPlayheadMovementMode: Bool

    /// The Home 최근 프로젝트 card as the touch widget sees it, or `nil`
    /// whenever that card is not on screen — which is exactly when every
    /// shipped trackpad contract stays in force
    /// (`HomeRecentProjectTrackpadRoutingPolicy`).
    let homeRecentTrackpadState: HomeRecentProjectTrackpadState?

    /// Flag indicating whether the voice input panel is visible
    let isVoiceInputPanelVisible: Bool

    /// Flag indicating whether the voice boundary marking panel is visible
    let isVoiceInputBoundaryPanelVisible: Bool

    /// Boundary draft state for voice scripts
    let voiceInputBoundaryDraft: VoiceInputBoundaryDraftState

    /// Menu presentation state of the voice input tool
    let voiceInputMenuState: VoiceInputMenuState

    /// Active state of Live VAD capture session
    let voiceInputLiveVADSessionState: VoiceInputLiveVADSessionState?

    /// Active state of voice segment speech session
    let voiceInputSpeechSessionState: VoiceSegmentSpeechInputSessionState?

    /// Text input navigation coordinator
    let keyboardNavigationController: EditorTextInputNavigationController

    /// True while scrub/touch navigation should keep the keyboard alive without
    /// letting freshly mounted inline text views repeatedly steal focus.
    let suppressesInlineTextFocusAcquisition: Bool

    /// True while timeline text editing is active, the editing surface is still
    /// mounted, or UIKit is between text fields during a preserved transition.
    var hasTimelineTextEditingOrKeyboardContext: Bool {
        editingSubtitleID != nil
            || keyboardNavigationMode != nil
            || keyboardNavigationController.shouldRouteSpecialNavigationToTextEditing
    }

    var isTimelineTextEditingOrPreservingKeyboard: Bool {
        hasTimelineTextEditingOrKeyboardContext
            || suppressesInlineTextFocusAcquisition
    }

    var interactionMode: TimelineInteractionMode {
        isTimelineTextEditingOrPreservingKeyboard ? .subtitleEditing : .normal
    }

    var followsPlaybackCentered: Bool {
        isPlaying
    }

    // Bindings passed through context

    /// Binding to the timeline's zoom status
    let zoomState: Binding<TimelineZoomState>

    /// Binding to the viewport layout offset and visible scale
    let viewportState: Binding<TimelineViewportState>

    /// User bookmarks rendered as red ticks on the global mini-map band.
    var timelineMarkers: [TimelineMarker] = []
}

/// S1/A4 render lever: the parent regenerates this context on every
/// tick/scroll invalidation, and without an equality signal SwiftUI must
/// re-evaluate every consumer body unconditionally. During playback the
/// custom `==` excludes exactly the per-tick playhead fields
/// (`videoState.currentTime`/`currentFrame`) because leaf surfaces
/// (playhead render clock, `playTimePublisher` subscribers) own tick
/// rendering; at idle those fields are compared so scrubs keep
/// re-evaluating consumers (the viewport canvas resyncs the playhead via
/// `onChange(of: videoState.currentFrame)`, which never fires on a
/// skipped body). Everything else a consumer body can read must be
/// compared here — an over-exclusion shows up as a stale render.
extension TimelinePresentationContext: Equatable {
    static func == (lhs: TimelinePresentationContext, rhs: TimelinePresentationContext) -> Bool {
        isSourceStateEqual(lhs, rhs) &&
            isSelectionStateEqual(lhs, rhs) &&
            isEditingStateEqual(lhs, rhs) &&
            isOverlayStateEqual(lhs, rhs) &&
            isVoiceStateEqual(lhs, rhs) &&
            isViewportStateEqual(lhs, rhs)
    }

    /// `videoState` comparison that treats playhead motion as equal only
    /// while both sides are playing; leaves own playback-tick rendering
    /// (S3), but idle scrubbing must invalidate consumers.
    private static func isPlaybackTickInsensitiveVideoStateEqual(
        _ lhs: TimelinePresentationContext,
        _ rhs: TimelinePresentationContext
    ) -> Bool {
        let bothPlaying = lhs.isPlaying && rhs.isPlaying
        return (bothPlaying ||
                (lhs.videoState.currentTime == rhs.videoState.currentTime &&
                 lhs.videoState.currentFrame == rhs.videoState.currentFrame)) &&
            lhs.videoState.duration == rhs.videoState.duration &&
            lhs.videoState.totalFrames == rhs.videoState.totalFrames &&
            lhs.videoState.fps == rhs.videoState.fps &&
            lhs.videoState.resolution == rhs.videoState.resolution &&
            lhs.videoState.sourceName == rhs.videoState.sourceName &&
            lhs.videoState.details == rhs.videoState.details &&
            lhs.videoState.sourceTimecode == rhs.videoState.sourceTimecode
    }

    private static func isSourceStateEqual(
        _ lhs: TimelinePresentationContext,
        _ rhs: TimelinePresentationContext
    ) -> Bool {
        // The materialization identity stands in for the O(N) row comparison;
        // canonical revision and transient state keep its revision domain
        // explicit for the retained packet consumer.
        lhs.subtitlesRevision == rhs.subtitlesRevision &&
            lhs.canonicalSubtitlesRevision == rhs.canonicalSubtitlesRevision &&
            lhs.hasTransientSubtitlePresentation ==
                rhs.hasTransientSubtitlePresentation &&
            lhs.subtitleStyleSettings == rhs.subtitleStyleSettings &&
            isPlaybackTickInsensitiveVideoStateEqual(lhs, rhs) &&
            lhs.playTimePublisher === rhs.playTimePublisher &&
            lhs.committedSubtitlePresentationCoordinator
                === rhs.committedSubtitlePresentationCoordinator &&
            lhs.timelineTotalFrames == rhs.timelineTotalFrames &&
            lhs.isVideoLoaded == rhs.isVideoLoaded &&
            lhs.isPremiumActive == rhs.isPremiumActive &&
            lhs.isBetaMode == rhs.isBetaMode &&
            lhs.nleTimelineClips == rhs.nleTimelineClips &&
            lhs.timelineFillerState == rhs.timelineFillerState &&
            lhs.nleClipTransitions == rhs.nleClipTransitions &&
            lhs.clipReorderModePresentation == rhs.clipReorderModePresentation &&
            lhs.speechRanges == rhs.speechRanges &&
            lhs.cutBoundaryCandidates == rhs.cutBoundaryCandidates
    }

    private static func isSelectionStateEqual(
        _ lhs: TimelinePresentationContext,
        _ rhs: TimelinePresentationContext
    ) -> Bool {
        lhs.activeSubtitleID == rhs.activeSubtitleID &&
            lhs.selectedSubtitleID == rhs.selectedSubtitleID &&
            lhs.overlappingSubtitleIDs == rhs.overlappingSubtitleIDs &&
            lhs.selectionFocusToken == rhs.selectionFocusToken &&
            lhs.selectionFollowBehavior == rhs.selectionFollowBehavior &&
            lhs.navigationFocusFrame == rhs.navigationFocusFrame &&
            lhs.selectedNLEClipID == rhs.selectedNLEClipID &&
            lhs.selectedNLEClipTransitionPair == rhs.selectedNLEClipTransitionPair &&
            lhs.subtitleSelectionActionState == rhs.subtitleSelectionActionState &&
            lhs.subtitleSelectionMoveState == rhs.subtitleSelectionMoveState
    }

    private static func isEditingStateEqual(
        _ lhs: TimelinePresentationContext,
        _ rhs: TimelinePresentationContext
    ) -> Bool {
        lhs.editingSubtitleID == rhs.editingSubtitleID &&
            lhs.focusedEditingSubtitleID == rhs.focusedEditingSubtitleID &&
            lhs.unsavedSubtitleChanges == rhs.unsavedSubtitleChanges &&
            lhs.editorUIMode == rhs.editorUIMode &&
            lhs.editorModeTransitionGeneration ==
                rhs.editorModeTransitionGeneration &&
            lhs.hostsEditModeSubtitleOverlayEditor == rhs.hostsEditModeSubtitleOverlayEditor &&
            lhs.keepsTouchWidgetVisibleDuringEditing == rhs.keepsTouchWidgetVisibleDuringEditing &&
            lhs.isSoftwareKeyboardVisibleDuringEditing == rhs.isSoftwareKeyboardVisibleDuringEditing &&
            lhs.keyboardNavigationMode == rhs.keyboardNavigationMode &&
            lhs.showsEmbeddedTouchControls == rhs.showsEmbeddedTouchControls &&
            lhs.keyboardNavigationController === rhs.keyboardNavigationController &&
            lhs.suppressesInlineTextFocusAcquisition == rhs.suppressesInlineTextFocusAcquisition
    }

    private static func isOverlayStateEqual(
        _ lhs: TimelinePresentationContext,
        _ rhs: TimelinePresentationContext
    ) -> Bool {
        lhs.splitPreview == rhs.splitPreview &&
            lhs.subtitleSplitDraft == rhs.subtitleSplitDraft &&
            lhs.silencePlayheadAddDraft == rhs.silencePlayheadAddDraft &&
            lhs.subtitleMergeProposal == rhs.subtitleMergeProposal &&
            lhs.nleClipMergeProposal == rhs.nleClipMergeProposal &&
            lhs.playheadVisualState == rhs.playheadVisualState &&
            lhs.showsPlayheadLine == rhs.showsPlayheadLine &&
            lhs.trackpadSliceVisualOffsetY == rhs.trackpadSliceVisualOffsetY &&
            lhs.sliceEditTarget == rhs.sliceEditTarget &&
            lhs.isPlayheadSnapped == rhs.isPlayheadSnapped &&
            lhs.forceTrackpadPlayheadMovementMode == rhs.forceTrackpadPlayheadMovementMode &&
            lhs.homeRecentTrackpadState == rhs.homeRecentTrackpadState
    }

    private static func isVoiceStateEqual(
        _ lhs: TimelinePresentationContext,
        _ rhs: TimelinePresentationContext
    ) -> Bool {
        lhs.voiceScriptState == rhs.voiceScriptState &&
            lhs.isVoiceInputPanelVisible == rhs.isVoiceInputPanelVisible &&
            lhs.isVoiceInputBoundaryPanelVisible == rhs.isVoiceInputBoundaryPanelVisible &&
            lhs.voiceInputBoundaryDraft == rhs.voiceInputBoundaryDraft &&
            lhs.voiceInputMenuState == rhs.voiceInputMenuState &&
            lhs.voiceInputLiveVADSessionState == rhs.voiceInputLiveVADSessionState &&
            lhs.voiceInputSpeechSessionState == rhs.voiceInputSpeechSessionState
    }

    private static func isViewportStateEqual(
        _ lhs: TimelinePresentationContext,
        _ rhs: TimelinePresentationContext
    ) -> Bool {
        // Bindings compare by current value: zoom/offset changes must
        // re-evaluate consumers (culling windows depend on them), while
        // playback/engine ticks that bypass these bindings stay skippable.
        lhs.isPlaying == rhs.isPlaying &&
            lhs.playbackClockIsPlaying == rhs.playbackClockIsPlaying &&
            lhs.isSelectedSubtitleLoopPlaybackActive == rhs.isSelectedSubtitleLoopPlaybackActive &&
            lhs.canUndoSubtitleEdit == rhs.canUndoSubtitleEdit &&
            lhs.subtitleUndoCount == rhs.subtitleUndoCount &&
            lhs.canRedoSubtitleEdit == rhs.canRedoSubtitleEdit &&
            lhs.subtitleRedoCount == rhs.subtitleRedoCount &&
            lhs.timelineMarkers == rhs.timelineMarkers &&
            lhs.zoomState.wrappedValue == rhs.zoomState.wrappedValue &&
            lhs.viewportState.wrappedValue == rhs.viewportState.wrappedValue
    }
}

/// Consolidated interaction closures and event handlers for the timeline component hierarchy.
/// This struct wraps all closure parameters to resolve prop drilling.
struct TimelineInteractionCallbacks {
    let onTouchSelectSubtitleSegment: (UUID) -> Void
    let onSelectSubtitleSegment: (UUID, Int?) -> Void
    let onDismissEditingTouch: () -> Void
    let onAddSubtitleFromSilenceSegment: (SubtitleSegment) -> Void
    let onBeginSubtitleTextEditing: (UUID) -> Void
    let onEditSubtitleText: (UUID, String) -> Void
    let onTimelineTextFocusChanged: (UUID, Bool) -> Void
    let onCancelSubtitleSplit: () -> Void
    let onCancelSilencePlayheadAdd: () -> Void
    let onCancelSubtitleSelectionAction: () -> Void
    let onRequestSubtitleSelectionActionFromDrag: (SubtitleSegmentSelectionActionState) -> Void
    let onBeginSubtitleBoundaryDrag: (UUID, SubtitleBoundaryEdge, SubtitleBoundaryDragBehavior) -> Void
    let onFinishSubtitleBoundaryDrag: (UUID, SubtitleBoundaryEdge, SubtitleBoundaryDragBehavior, Int) -> Void
    let onCancelSubtitleBoundaryDrag: () -> Void
    let onRequestSubtitleMergeProposal: (SubtitleSegmentMergeProposal) -> Void
    let onApplySubtitleSegmentUXCommitPlan:
        (SubtitleSegmentUXCommitPlan, SubtitleBoundaryEdge) -> Void
    let onCancelSubtitleSelectionMove: () -> Void
    let onBeginSubtitleSelectionMove: (SubtitleSegmentSelectionActionState) -> Void
    let onFinishSubtitleSelectionMove: (SubtitleSegmentSelectionActionState, Int) -> Void
    let onBeginSubtitleSegmentMove: (UUID) -> Void
    let onFinishSubtitleSegmentMove: (UUID, Int) -> Int?
    let onCancelSubtitleSegmentMove: (UUID) -> Void
    let onJumpToTimelineMarker: (TimelineMarker) -> Void
    let onScrubToFrame: (Int, Bool) -> Void
    let onCommitSubtitleMoveToFrame: (Int) -> Void
    let onTogglePlaybackNormal: () -> Void
    let onTogglePlaybackEditing: () -> Void
    let onToggleSelectedSubtitleLoopPlayback: () -> Void
    let onEditSpeakerAvatar: (
        UUID,
        Int,
        SpeakerAvatarEditChoice,
        SpeakerAvatarEditScope
    ) -> Void
    let onSelectPreviousVoiceScriptSegment: () -> Void
    let onSelectNextVoiceScriptSegment: () -> Void
    let onRestartVoiceScriptRecording: () -> Void
    let onToggleVoiceScriptRecording: () -> Void
    let onFocusViewportCenterFrame: (Int, Bool) -> Void
    let onTrackpadTouchShouldDismissEditing: () -> Bool
    let onTrackpadSingleTap: () -> Void
    let onTrackpadDoubleTap: (Int) -> Void
    let onTrackpadTwoFingerSliceTriggered: () -> Void
    let onTrackpadTwoFingerTapTriggered: (String) -> Void
    let onOpenMarkerMemo: () -> Void
    let onTrackpadHistoryAction: (TimelineTrackpadHistoryAction) -> Bool
    let onTrackpadTwoFingerSliceVisualOffsetChanged: (CGFloat) -> Void
    let onTrackpadPlayheadScrubToFrame:
        (Int, Bool, TimelinePlayheadDragInputSource) -> Void
    let onSubtitleSplitDividerScrubToFrame: (Int, Bool) -> Void
    let onSubtitleSplitHandleCursorScrub: (Int) -> Void
    /// Publishes the row the Home 최근 프로젝트 highlight moved to.
    let onHomeRecentHighlightScrub: (Int) -> Void
    /// Opens the highlighted Home recent project through the SAME closure a
    /// direct tap on that row runs.
    let onHomeRecentOpenHighlighted: () -> Void
    let onSelectNLEClip: (String) -> Void
    let onMoveNLEClip: (String, Int) -> Bool
    let onAdjustSelectedNLEClip: (
        NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        NLEMulticlipTimelinePlanner.ClipAdjustmentDirection,
        Int
    ) -> Bool
    let onClipTrimLivePreviewEvent: (NLEClipTrimLivePreviewEvent) -> Void
    let onRequestNLEClipMergeProposal: (
        NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        Int?
    ) -> Bool
    /// Owner 349: delete a same-source cut boundary (merge the two clips).
    let onDeleteNLEClipCutBoundary: (Int) -> Void
    let onTrackpadPlayheadMovementModeChanged: (Bool) -> Void
    let onUserNavigationStarted: () -> Void
    let onTimelineInteractionAnchorFrame: () -> Int
    let onKeyboardNavigationTouchBegan: () -> Void
    let onKeyboardNavigationTouchEnded: () -> Void
    let onKeyboardNavigationMoveUp: () -> Void
    let onKeyboardNavigationMoveDown: () -> Void
    let onKeyboardNavigationMoveLeft: () -> Void
    let onKeyboardNavigationMoveRight: () -> Void
    let onKeyboardEscapePressed: () -> Void
    var onKeyboardReturnCommit: () -> Void = {}
    let onConfirmVoiceInputSpeechSession: () -> Void
    let onPlayheadSnapChanged: (Bool) -> Void
    /// Owner 07-29: commits the control column (zoom widget + special buttons)
    /// to the swiped side. Defaulted so existing construction sites — including
    /// the landscape editing controls — compile and stay opted out.
    var onCommitTrackpadToolColumnSide: (EditorInterfaceSettings.TrackpadToolColumnSide) -> Void = { _ in }
    var onBeginNLEClipReorderMode: (String?) -> Void = { _ in }
    var onEditSelectedNLEClipTransition: () -> Void = {}
    var onSelectNLEClipReorderThumbnail: (String) -> Void = { _ in }
    var onMoveNLEClipReorderThumbnail: (String, Int) -> Bool = { _, _ in
        false
    }
    var onEndNLEClipReorderThumbnailDrag: () -> Void = {}
    var onResetNLEClipReorderMode: () -> Void = {}
    var onDeleteSelectedNLEClipInReorderMode: () -> Void = {}
    var onCancelNLEClipReorderMode: () -> Void = {}
    var onConfirmNLEClipReorderMode: () -> Void = {}
    var onBeginNLEClipInPlaceReorder: (String) -> Bool = { _ in false }
    var onMoveNLEClipInPlaceReorder: (String, Int) -> Bool = { _, _ in false }
    var onEndNLEClipInPlaceReorder: (_ cancelled: Bool) -> Void = { _ in }

    func togglePlayback(for mode: TimelineInteractionMode) {
        switch mode {
        case .normal:
            onTogglePlaybackNormal()
        case .subtitleEditing:
            onTogglePlaybackEditing()
        }
    }
}

// MARK: - TouchWidgetSegmentBoundaryIndex

extension TouchWidgetSegmentBoundaryIndex {
    /// A boundary index with no frames, used for previews and initial states
    /// where the full interaction model is not yet active.
    static var empty: TouchWidgetSegmentBoundaryIndex {
        .init(subtitleFrames: [], clipFrames: [])
    }
}
