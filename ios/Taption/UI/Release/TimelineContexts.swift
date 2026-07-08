import SwiftUI
import Combine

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

    /// Monotonic token advanced whenever the subtitle source mutates.
    let subtitlesRevision: Int

    /// Current video presentation state containing timing and playback details
    let videoState: VideoPresentationState

    let playTimePublisher: PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>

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

    /// The UUID of the subtitle segment currently being text-edited on the timeline
    let editingSubtitleID: UUID?

    /// The timeline subtitle segment that should actively reclaim text focus.
    let focusedEditingSubtitleID: UUID?

    /// Resolved iPad UI mode. Nil means the phone/fallback layout path is active.
    let editorUIMode: EditorUIMode?

    /// Portrait integrated edit mode keeps the touch widget visible beside the software keyboard.
    let keepsTouchWidgetVisibleDuringEditing: Bool

    /// Whether the software keyboard is currently visible for timeline text editing.
    let isSoftwareKeyboardVisibleDuringEditing: Bool

    /// Keyboard navigation mode to render as a fixed touch-widget control in portrait editing.
    let keyboardNavigationMode: KeyboardNavigationOverlayMode?

    /// Extra vertical reach for the portrait special control column so it can end just above the software keyboard.
    let portraitSpecialControlColumnBottomExtension: CGFloat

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

    /// The currently selected NLE clip ID, if any.
    let selectedNLEClipID: String?

    /// Flag indicating whether the playhead is currently snapped to VAD
    let isPlayheadSnapped: Bool

    /// Locking mode configuration for trackpad playhead scrubbing
    let forceTrackpadPlayheadMovementMode: Bool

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
}

/// Consolidated interaction closures and event handlers for the timeline component hierarchy.
/// This struct wraps all closure parameters to resolve prop drilling.
struct TimelineInteractionCallbacks {
    let onTouchSelectSubtitleSegment: (UUID) -> Void
    let onSelectSubtitleSegment: (UUID, Int?) -> Void
    let onDismissEditingTouch: () -> Void
    let onAddSubtitleFromSilenceSegment: (SubtitleSegment) -> Void
    let onRequestSilencePlayheadAdd: (SubtitleSegment, Int) -> Void
    let onBeginSubtitleTextEditing: (UUID) -> Void
    let onEditSubtitleText: (UUID, String) -> Void
    let onTimelineTextFocusChanged: (UUID, Bool) -> Void
    let onRequestSubtitleSplit: (UUID, Int) -> Void
    let onCancelSubtitleSplit: () -> Void
    let onSubtitleSplitCursorChanged: (Int) -> Void
    let onConfirmSubtitleSplit: (String, String) -> Void
    let onCancelSilencePlayheadAdd: () -> Void
    let onConfirmSilencePlayheadAdd: (SilencePlayheadAddDirection) -> Void
    let onCancelSubtitleMergeProposal: () -> Void
    let onConfirmSubtitleMerge: (SubtitleMergeStyle) -> Void
    let onConfirmSubtitleOverwrite: () -> Void
    let onConfirmDeleteSubtitleMergeProposal: () -> Void
    let onCancelSubtitleSelectionAction: () -> Void
    let onConfirmSubtitleSelectionMerge: (SubtitleMergeStyle) -> Void
    let onConfirmSubtitleSelectionOverwrite: () -> Void
    let onConfirmDeleteSubtitleSelection: () -> Void
    let onRequestSubtitleSelectionActionFromDrag: (SubtitleSegmentSelectionActionState) -> Void
    let onBeginSubtitleBoundaryDrag: (UUID, SubtitleBoundaryEdge, SubtitleBoundaryDragBehavior) -> Void
    let onFinishSubtitleBoundaryDrag: (UUID, SubtitleBoundaryEdge, SubtitleBoundaryDragBehavior, Int) -> Void
    let onCancelSubtitleBoundaryDrag: () -> Void
    let onRequestSubtitleMergeProposal: (SubtitleSegmentMergeProposal) -> Void
    let onCancelSubtitleSelectionMove: () -> Void
    let onBeginSubtitleSelectionMove: (SubtitleSegmentSelectionActionState) -> Void
    let onFinishSubtitleSelectionMove: (SubtitleSegmentSelectionActionState, Int) -> Void
    let onBeginSubtitleSegmentMove: (UUID) -> Void
    let onFinishSubtitleSegmentMove: (UUID, Int) -> Void
    let onAssignNextSpeaker: (UUID) -> Void
    let onScrubToFrame: (Int, Bool) -> Void
    let onTogglePlaybackNormal: () -> Void
    let onTogglePlaybackEditing: () -> Void
    let onToggleSelectedSubtitleLoopPlayback: () -> Void
    let onSelectPreviousVoiceScriptSegment: () -> Void
    let onSelectNextVoiceScriptSegment: () -> Void
    let onRestartVoiceScriptRecording: () -> Void
    let onToggleVoiceScriptRecording: () -> Void
    let onFocusViewportCenterFrame: (Int, Bool) -> Void
    let onTrackpadTouchShouldDismissEditing: () -> Bool
    let onTrackpadDoubleTap: (Int) -> Void
    let onTrackpadTwoFingerSliceTriggered: () -> Void
    let onTrackpadTwoFingerTapTriggered: (String) -> Void
    let onTrackpadTwoFingerSliceVisualOffsetChanged: (CGFloat) -> Void
    let onTrackpadPlayheadScrubToFrame: (Int, Bool) -> Void
    let onSelectNLEClip: (String) -> Void
    let onMoveSelectedNLEClip: (
        NLEMulticlipTimelinePlanner.ClipMoveDirection
    ) -> Bool
    let onAdjustSelectedNLEClip: (
        NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        NLEMulticlipTimelinePlanner.ClipAdjustmentDirection,
        Int
    ) -> Bool
    let onCloseSelectedNLEClipPreviousGap: (String) -> Bool
    let onRequestNLEClipMergeProposal: (
        NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        Int?
    ) -> Bool
    let onTrackpadPlayheadMovementModeChanged: (Bool) -> Void
    let onUserNavigationStarted: () -> Void
    let onTimelineInteractionAnchorFrame: () -> Int
    let onKeyboardNavigationTouchBegan: () -> Void
    let onKeyboardNavigationTouchEnded: () -> Void
    let onKeyboardNavigationEnter: () -> Void
    let onKeyboardNavigationMoveUp: () -> Void
    let onKeyboardNavigationMoveDown: () -> Void
    let onKeyboardNavigationMoveLeft: () -> Void
    let onKeyboardNavigationMoveRight: () -> Void
    let onKeyboardEscapePressed: () -> Void
    let onTogglePortraitKeyboardPosition: () -> Void
    let onOpenVideoFromVoicePanel: () -> Void
    let onMarkVoiceInputBoundaryStart: () -> Void
    let onStartVoiceInputLiveVADPanel: () -> Void
    let onStartVoiceInputLiveVADCapture: () -> Void
    let onStopVoiceInputLiveVADCapture: () -> Void
    let onStartVoiceScriptAuthoringFromPanel: () -> Void
    let onCreateTemporaryVoiceInputSegment: () -> Void
    let onStartVoiceInputSpeechSession: () -> Void
    let onStopVoiceInputSpeechSession: () -> Void
    let onConfirmVoiceInputSpeechSession: () -> Void
    let onCancelVoiceInputPanels: () -> Void
    let onPlayheadSnapChanged: (Bool) -> Void

    func togglePlayback(for mode: TimelineInteractionMode) {
        switch mode {
        case .normal:
            onTogglePlaybackNormal()
        case .subtitleEditing:
            onTogglePlaybackEditing()
        }
    }
}
