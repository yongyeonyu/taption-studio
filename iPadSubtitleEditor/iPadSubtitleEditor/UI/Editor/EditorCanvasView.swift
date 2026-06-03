import AVKit
import SwiftUI
import UIKit

struct EditorCanvasView: View {
    let statusMessage: String
    let editorSubtitles: [SubtitleSegment]
    let editorPanelSubtitles: [SubtitleSegment]
    let timelineSubtitles: [SubtitleSegment]
    let activeSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let subtitleEditHistoryFocusTarget: SubtitleEditHistoryFocusTarget?
    let overlappingSubtitleIDs: Set<UUID>
    let unsavedSubtitleChanges: SubtitleUnsavedChangeSet
    let timelineTotalFrames: Int
    let timelineDuration: TimeInterval
    let isHomeScreen: Bool
    let recentProjects: [RecentProjectEntry]
    let homeBannerAdPresentation: HomeBannerAdPresentation
    let srtExportAdGatePresentation: ExportAdGatePresentation?
    let subtitleVideoExportAdGatePresentation: ExportAdGatePresentation?
    let subtitleAutosaveRecoveryPrompt: SubtitleAutosaveRecoveryPromptState?
    let subtitleImportRepairPrompt: SubtitleImportRepairPromptState?
    let subtitleSpeakerSavePrompt: SubtitleSpeakerSavePromptState?
    let voiceInputSpeechSessionState: VoiceSegmentSpeechInputSessionState?
    let voiceInputLiveVADSessionState: VoiceInputLiveVADSessionState?
    let voiceScriptState: VoiceScriptAuthoringState
    let onSelectSubtitle: (UUID) -> Void
    let onSelectSubtitleWithPlayhead: (UUID, Int?) -> Void
    let onAssignNextSpeaker: (UUID, Int?, Int?) -> Void
    let onEditSubtitleText: (UUID, String) -> Void
    let onEditSubtitleTiming: (UUID, String, String) -> Void
    let onAddSubtitleRow: () -> Void
    let onDeleteSubtitleRow: (UUID) -> Void
    let onDeleteSilenceSegment: (SubtitleSegment) -> Void
    let onSplitSilenceSegment: (SubtitleSegment) -> Void
    let onSplitSubtitleSegment: (UUID, Int, String, String) -> Void
    let onAddSubtitleFromSilenceSegment: (SubtitleSegment) -> Void
    let onCreateTemporaryVoiceInputSegment: (Int, Int) -> Bool
    let onPresentVoiceInputSpeechSession: (UUID) -> Void
    let onPresentVoiceInputLiveVADSession: () -> Void
    let onStartVoiceInputSpeechSession: () -> Void
    let onStopVoiceInputSpeechSession: () -> Void
    let onConfirmVoiceInputSpeechSession: () -> Void
    let onCancelVoiceInputSpeechSession: () -> Void
    let onStartVoiceInputLiveVADSession: () -> Void
    let onStopVoiceInputLiveVADSession: () -> Void
    let onCancelVoiceInputLiveVADSession: () -> Void
    let onStartVoiceScriptAuthoring: () -> Void
    let onStopVoiceScriptAuthoring: () -> Void
    let onSelectPreviousVoiceScriptSegment: () -> Void
    let onSelectNextVoiceScriptSegment: () -> Void
    let onRestartVoiceScriptRecording: () -> Void
    let onToggleVoiceScriptRecording: () -> Void
    let onBeginSubtitleBoundaryDrag: (UUID, SubtitleBoundaryEdge, SubtitleBoundaryDragBehavior) -> Void
    let onFinishSubtitleBoundaryDrag: (UUID, SubtitleBoundaryEdge, SubtitleBoundaryDragBehavior, Int) -> Void
    let onCancelSubtitleBoundaryDrag: () -> Void
    let onMergeSubtitleSegments: (SubtitleSegmentMergeProposal) -> Void
    let onOverwriteSubtitleMergeProposal: (SubtitleSegmentMergeProposal) -> Void
    let onDeleteSubtitleMergeProposal: (SubtitleSegmentMergeProposal) -> Void
    let onMergeSubtitleSelection: (SubtitleSegmentSelectionActionState) -> Void
    let onOverwriteSubtitleSelection: (SubtitleSegmentSelectionActionState) -> Void
    let onRequestSubtitleSelectionActionFromDrag: (SubtitleSegmentSelectionActionState) -> Void
    let onBeginSubtitleSelectionMove: (SubtitleSegmentSelectionActionState) -> Void
    let onUpdateSubtitleSelectionMove: (SubtitleSegmentSelectionActionState, Int) -> Void
    let onFinishSubtitleSelectionMove: (SubtitleSegmentSelectionActionState, Int) -> Void
    let onDeleteSubtitleSelection: (SubtitleSegmentSelectionActionState) -> Void
    let onBeginSubtitleSegmentMove: (UUID) -> Void
    let onFinishSubtitleSegmentMove: (UUID, Int) -> Void
    let canUndoSubtitleEdit: Bool
    let onUndoSubtitleEdit: () -> Void
    let canRedoSubtitleEdit: Bool
    let onRedoSubtitleEdit: () -> Void
    let player: AVPlayer?
    let videoState: VideoPresentationState
    let waveformCache: WaveformLowResolutionCache
    let waveformLoadState: WaveformLoadState
    let subtitleStyleSettings: SubtitleStyleSettings
    let isPremiumActive: Bool
    let featureAccessSnapshot: FeatureAccessSnapshot
    let internalBuildConfiguration: InternalBuildConfiguration?
    let externalPremiumFeaturePrompt: PremiumFeature?
    let premiumProductPresentation: RemoveAdsProductPresentation
    let isPremiumPurchaseInProgress: Bool
    let isPremiumRestoreInProgress: Bool
    let onPurchasePremium: () -> Void
    let onRestorePremium: () -> Void
    let onDismissExternalPremiumFeaturePrompt: () -> Void
    let editorInterfaceSettings: EditorInterfaceSettings
    let isAdPrivacyOptionsRequired: Bool
    let isVideoLoaded: Bool
    let isSubtitleVideoExportInProgress: Bool
    let subtitleVideoExportOperation: SubtitleVideoExportProgressOperation?
    let subtitleVideoExportProgress: Double
    let isPlaying: Bool
    let isSelectedSubtitleLoopPlaybackActive: Bool
    let activeSubtitleText: String
    let onOpenFiles: () -> Void
    let onOpenVideo: () -> Void
    let onOpenRecentProject: (RecentProjectEntry) -> Void
    let onJumpBackward: () -> Void
    let onStepBackwardFrame: () -> Void
    let onTogglePlayback: () -> Void
    let onToggleSelectedSubtitleLoopPlayback: () -> Void
    let onStepForwardFrame: () -> Void
    let onJumpForward: () -> Void
    let onSeekZero: () -> Void
    let onPreviewFrameJump: (Int) -> Void
    let onCancelPreviewedFrameJump: (Int) -> Void
    let onSeekToFrame: (Int) -> Void
    let onOpenVideoInfo: () -> Void
    let onPausePlaybackForTimelineInteraction: () -> Void
    let onScrubWaveformToFrame: (Int, Bool, Bool) -> Void
    let onScrubTimelineNavigationToFrame: (Int, Bool, Bool, Bool) -> Void
    let onSaveSRT: () -> Void
    let onExportFCPXML: (FinalCutProjectExportVideoMode) -> Void
    let onExportLuma: (LumaProjectAction) -> Void
    let onContinueSRTExportAdGate: () -> Void
    let onContinueSRTSaveAsAdGate: () -> Void
    let onCancelSRTExportAdGate: () -> Void
    let onContinueSubtitleVideoExportAdGate: () -> Void
    let onCancelSubtitleVideoExportAdGate: () -> Void
    let onConfirmSpeakerTaggedSRTSave: (Bool) -> Void
    let onCancelSpeakerTaggedSRTSave: () -> Void
    let onRestoreSubtitleAutosaveRecovery: () -> Void
    let onDismissSubtitleAutosaveRecovery: () -> Void
    let onConfirmSubtitleImportRepair: () -> Void
    let onCancelSubtitleImportRepair: () -> Void
    let onApplySubtitleStyle: (SubtitleStyleSettings) -> Void
    let onLoadSubtitleStyleUserSettings: () -> SubtitleStyleSettings
    let onSaveSubtitleStyleUserSettings: (SubtitleStyleSettings) -> Void
    let onExportSubtitleVideo: (SubtitleStyleSettings, SubtitleVideoExportWidthMode, Int?) -> Void
    let onExportVideoWithSubtitles: (SubtitleStyleSettings) -> Void
    let onApplyEditorInterfaceSettings: (EditorInterfaceSettings) -> Void
    let onRefreshEditorInterfaceUserSettings: () -> Void
    let onLoadEditorInterfaceUserSettings: () -> Void
    let onSaveEditorInterfaceUserSettings: (EditorInterfaceSettings) -> Void
    let onUpdateInternalProductSurfaceMode: (ProductSurfaceMode) -> Void
    let onUpdateInternalAccessMode: (InternalAccessMode) -> Void
    let onResetInternalBuildConfiguration: () -> Void
    let temporaryWorkspaceUsage: TaptionTemporaryWorkspaceUsage
    let onRefreshTemporaryWorkspaceUsage: () -> Void
    let onClearTemporaryWorkspace: () -> Void
    let onOpenAdPrivacyOptions: () -> Void
    let onHelp: () -> Void
    let onExit: () -> Void
    @State private var keyboardHeight: CGFloat = 0
    @State private var isSubtitleEditorTextFocused = false
    @State private var isTimelineSubtitleTextFocused = false
    @State private var editingTimelineSubtitleID: UUID?
    @State private var editingSubtitleEditorID: UUID?
    @State private var timelineSelectionFocusToken: String?
    @State private var timelineNavigationFocusFrame: Int?
    @State private var subtitleEditorScrollFollowSource: SubtitleEditorScrollFollowSource = .none
    @State private var timelineZoomState = TimelineZoomState()
    @State private var timelineViewportState = TimelineViewportState()
    @State private var pendingSubtitleSplitDraft: SubtitleSplitDraftState?
    @State private var pendingSilencePlayheadAddDraft: SilencePlayheadAddDraftState?
    @State private var pendingSubtitleMergeProposal: SubtitleSegmentMergeProposal?
    @State private var pendingSubtitleSelectionAction: SubtitleSegmentSelectionActionState?
    @State private var activeSubtitleSelectionMove: SubtitleSegmentSelectionActionState?
    @State private var pendingVideoFrameJumpDraft: VideoFrameJumpDraftState?
    @State private var pendingSubtitleTimeEditDraft: SubtitleTimeEditDraftState?
    @State private var isSubtitleStylePopupPresented = false
    @State private var isEditorSettingsPopupPresented = false
    @State private var premiumFeaturePrompt: PremiumFeature?
    @State private var isVoiceInputPanelPresented = false
    @State private var voiceInputBoundaryStartFrame: Int?
    @State private var isVideoInfoPopupPresented = false
    @State private var isPlayheadMovementVisualActive = false
    @State private var isPlayheadSliceDragActive = false
    @State private var trackpadSliceVisualOffsetY: CGFloat = 0
    @State private var activeEditorLayoutPreference: EditorWidgetLayoutPreference?
    @State private var liveSubtitleStyleSettings: SubtitleStyleSettings?
    @State private var didRequestForcedSubtitleSplitPopup = false
    @State private var didRequestForcedSilencePlayheadAddPopup = false
    @State private var didRequestForcedSubtitleMergePopup = false
    @State private var didRequestForcedSegmentLongPressMergePopup = false
    @State private var didRequestForcedSegmentSelectionPopup = false
    @State private var didRequestForcedSubtitleStylePopup = false
    @State private var didRequestForcedEditorSettingsPopup = false
    @State private var didRequestForcedVoiceInputPanel = false
    @State private var didRequestForcedVoiceInputSpeechPanel = false
    @State private var didRequestForcedVoiceInputLiveVADPanel = false
    @State private var didRequestForcedVideoFrameJumpPopup = false
    @State private var didRequestForcedVideoInfoPopup = false
    @State private var floatingKeyboardNavigationCenter: CGPoint?
    @StateObject private var textInputNavigationController = EditorTextInputNavigationController()

    private var forceKeyboardLayout: Bool {
        ProcessInfo.processInfo.environment["AISS_FORCE_KEYBOARD_LAYOUT"] == "1"
    }

    private var effectiveSubtitleStyleSettings: SubtitleStyleSettings {
        (liveSubtitleStyleSettings ?? subtitleStyleSettings).normalized
    }

    private var displayedPremiumFeaturePrompt: PremiumFeature? {
        premiumFeaturePrompt ?? externalPremiumFeaturePrompt
    }

    private var forceTimelineInlineEdit: Bool {
        ProcessInfo.processInfo.environment["AISS_FORCE_TIMELINE_INLINE_EDIT"] == "1"
    }

    private var forceSubtitleEditorInlineEdit: Bool {
        ProcessInfo.processInfo.environment["AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT"] == "1"
    }

    private var forceVoiceInputLiveVADPanel: Bool {
        ProcessInfo.processInfo.environment["AISS_FORCE_VOICE_LIVE_VAD_PANEL"] == "1"
    }

    private var forceSubtitleSplitPopup: Bool {
        ProcessInfo.processInfo.environment["AISS_FORCE_SUBTITLE_SPLIT_POPUP"] == "1"
    }

    private var forceSilencePlayheadAddPopup: Bool {
        ProcessInfo.processInfo.environment["AISS_FORCE_SILENCE_PLAYHEAD_ADD_POPUP"] == "1"
    }

    private var forceSubtitleMergePopup: Bool {
        ProcessInfo.processInfo.environment["AISS_FORCE_SUBTITLE_MERGE_POPUP"] == "1"
    }

    private var forceSegmentLongPressMergePopup: Bool {
        ProcessInfo.processInfo.environment["AISS_FORCE_SEGMENT_LONG_PRESS_MERGE_POPUP"] == "1"
    }

    private var forceSegmentSelectionPopup: Bool {
        ProcessInfo.processInfo.environment["AISS_FORCE_SEGMENT_SELECTION_POPUP"] == "1"
    }

    private var forceSubtitleStylePopup: Bool {
        ProcessInfo.processInfo.environment["AISS_FORCE_SUBTITLE_STYLE_POPUP"] == "1"
    }

    private var forceEditorSettingsPopup: Bool {
        ProcessInfo.processInfo.environment["AISS_FORCE_EDITOR_SETTINGS_POPUP"] == "1"
    }

    private var forceVoiceInputPanel: Bool {
        ProcessInfo.processInfo.environment["AISS_FORCE_VOICE_INPUT_PANEL"] == "1"
    }

    private var forceVoiceInputSpeechPanel: Bool {
        ProcessInfo.processInfo.environment["AISS_FORCE_VOICE_SPEECH_PANEL"] == "1"
    }

    private var forceVideoFrameJumpPopup: Bool {
        ProcessInfo.processInfo.environment["AISS_FORCE_VIDEO_FRAME_JUMP_POPUP"] == "1"
    }

    private var forceVideoInfoPopup: Bool {
        ProcessInfo.processInfo.environment["AISS_FORCE_VIDEO_INFO_POPUP"] == "1"
    }

    private var forcePlayheadMovementLock: Bool {
        ProcessInfo.processInfo.environment["AISS_FORCE_PLAYHEAD_MOVEMENT_LOCK"] == "1"
    }

    private var forcedKeyboardNavigationOverlayMode: KeyboardNavigationOverlayMode? {
        KeyboardNavigationOverlayMode(
            forcedEnvironmentValue: ProcessInfo.processInfo.environment["AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE"]
        )
    }

    private var forcedEditorLayoutPreference: EditorWidgetLayoutPreference? {
        guard let json = ProcessInfo.processInfo.environment["AISS_FORCE_EDITOR_LAYOUT_PREFERENCE_JSON"],
              let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(EditorWidgetLayoutPreference.self, from: data) else {
            return nil
        }
        return decoded
    }

    private var activeKeyboardNavigationMode: KeyboardNavigationOverlayMode? {
        if let forcedKeyboardNavigationOverlayMode {
            return forcedKeyboardNavigationOverlayMode
        }
        guard keyboardHeight > 80 else {
            return nil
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

    private var effectiveKeyboardNavigationHeight: CGFloat {
        if keyboardHeight > 80 {
            return keyboardHeight
        }
        return forcedKeyboardNavigationOverlayMode == nil
            ? 0
            : KeyboardNavigationOverlayPolicy.simulatedKeyboardHeight
    }

    private var currentPlayheadVisualState: PlayheadVisualState {
        forcePlayheadMovementLock || isPlayheadMovementVisualActive ? .moving : .normal
    }

    private var selectedVoiceInputPlaceholderID: UUID? {
        timelineSubtitles.first { $0.id == selectedSubtitleID && VoiceInputPlaceholderPolicy.isPendingPlaceholder($0) }?.id
    }

    private var voiceInputBoundaryDraft: VoiceInputBoundaryDraftState {
        VoiceInputBoundaryDraftState(
            currentFrame: videoState.currentFrame,
            totalFrames: videoState.totalFrames,
            fps: videoState.normalizedFPS,
            startFrame: voiceInputBoundaryStartFrame
        )
    }

    private var voiceInputRangeOverlapsExistingSubtitle: Bool {
        guard let candidateRange = voiceInputBoundaryDraft.candidateRange else {
            return false
        }
        let fps = videoState.normalizedFPS
        return timelineSubtitles.contains { segment in
            guard !segment.isGap else { return false }
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
            return candidateRange.lowerBound < range.upperBound
                && candidateRange.upperBound > range.lowerBound
        }
    }

    private var isVoicePlayheadInGap: Bool {
        let fps = videoState.normalizedFPS
        return timelineSubtitles.contains { segment in
            guard segment.isGap else { return false }
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
            return voiceInputBoundaryDraft.currentFrame >= range.lowerBound
                && voiceInputBoundaryDraft.currentFrame <= range.upperBound
        }
    }

    private var voiceInputMenuState: VoiceInputMenuState {
        VoiceInputMenuState(
            isVideoReady: isVideoLoaded && videoState.totalFrames > 0,
            isPlayheadInGap: isVoicePlayheadInGap,
            hasSelectedPlaceholder: selectedVoiceInputPlaceholderID != nil,
            hasMarkedStart: voiceInputBoundaryDraft.hasMarkedStart,
            hasCandidateRange: voiceInputBoundaryDraft.candidateRange != nil,
            overlapsExistingSubtitle: voiceInputRangeOverlapsExistingSubtitle
        )
    }

    private var isVoiceInputPanelVisible: Bool {
        voiceInputSpeechSessionState != nil
    }

    private var directVoiceInputTargetSegmentID: UUID? {
        if let selectedSubtitleID,
           timelineSubtitles.contains(where: { $0.id == selectedSubtitleID && !$0.isGap }) {
            return selectedSubtitleID
        }
        if let activeSubtitleID,
           timelineSubtitles.contains(where: { $0.id == activeSubtitleID && !$0.isGap }) {
            return activeSubtitleID
        }
        return timelineSubtitles.first(where: { !$0.isGap })?.id
    }

    private var currentKeyboardFocusContext: EditorKeyboardFocusContext {
        if forceKeyboardLayout {
            return .timeline
        }
        if isSubtitleEditorTextFocused || editingSubtitleEditorID != nil {
            return .subtitleEditor
        }
        guard keyboardHeight > 80 else {
            return .none
        }
        if isTimelineSubtitleTextFocused || editingTimelineSubtitleID != nil {
            return .timeline
        }
        return .none
    }

    private var subtitleListAllowsActiveAutoScroll: Bool {
        !isSubtitleEditorTextFocused
            && !isTimelineSubtitleTextFocused
            && editingSubtitleEditorID == nil
            && editingTimelineSubtitleID == nil
            && pendingSubtitleSplitDraft == nil
            && pendingSilencePlayheadAddDraft == nil
            && pendingSubtitleMergeProposal == nil
            && pendingSubtitleSelectionAction == nil
            && !isSubtitleStylePopupPresented
            && srtExportAdGatePresentation == nil
    }

    private var isPendingSliceDraftInteractionPresented: Bool {
        pendingSubtitleSplitDraft != nil || pendingSilencePlayheadAddDraft != nil
    }

    private var effectiveEditorLayoutPreference: EditorWidgetLayoutPreference? {
        forcedEditorLayoutPreference ?? activeEditorLayoutPreference
    }

    private var bottomMenuSelectionID: BottomMenuItemID? {
        if isEditorSettingsPopupPresented {
            return .settings
        }
        if isSubtitleStylePopupPresented {
            return .style
        }
        if voiceScriptState.isActive
            || voiceInputSpeechSessionState != nil
            || isVoiceInputPanelPresented
            || voiceInputBoundaryStartFrame != nil {
            return .voice
        }
        return nil
    }

    private func widgetFrame(
        for kind: EditorWidgetKind,
        from specs: [EditorWidgetSpec],
        topReservedHeight: CGFloat
    ) -> CGRect? {
        specs.first { spec in
            spec.kind == kind
        }.map { spec in
            spec.frame.offsetBy(dx: 0, dy: topReservedHeight)
        }
    }

    private func subtitleSegmentsWidgetFrame(
        from specs: [EditorWidgetSpec],
        topReservedHeight: CGFloat
    ) -> CGRect? {
        widgetFrame(for: .subtitleSegments, from: specs, topReservedHeight: topReservedHeight)
    }

    private func waveformWidgetFrame(
        from specs: [EditorWidgetSpec],
        topReservedHeight: CGFloat
    ) -> CGRect? {
        widgetFrame(for: .waveform, from: specs, topReservedHeight: topReservedHeight)
    }

    private func bottomMenuWidgetFrame(
        from specs: [EditorWidgetSpec],
        topReservedHeight: CGFloat
    ) -> CGRect? {
        widgetFrame(for: .bottomMenu, from: specs, topReservedHeight: topReservedHeight)
    }

    private func transportLiftAdjustment(
        subtitleSegmentsFrame: CGRect?,
        bottomMenuFrame: CGRect?
    ) -> CGFloat {
        guard editorInterfaceSettings.playbackWidgetPosition == .topOfTouchpad,
              let subtitleSegmentsFrame,
              let bottomMenuFrame else {
            return 0
        }

        let segmentBlockHeight = EditorTextScaleMetrics.timelineSegmentBlockHeight(for: editorInterfaceSettings)
        let metrics = SubtitleSegmentsPanelLayoutMetrics.resolve(
            for: subtitleSegmentsFrame.height,
            trackHeightOverride: segmentBlockHeight + 6
        )
        let availableLift = subtitleSegmentsFrame.maxY - bottomMenuFrame.minY
        return max(0, min(metrics.trackpadHeight, availableLift))
    }

    private func timelinePlayheadBridge(
        waveformFrame: CGRect?,
        subtitleSegmentsFrame: CGRect?
    ) -> TimelinePlayheadBridge? {
        guard let waveformFrame,
              let subtitleSegmentsFrame,
              videoState.totalFrames > 0 else {
            return nil
        }
        let segmentBlockHeight = EditorTextScaleMetrics.timelineSegmentBlockHeight(for: editorInterfaceSettings)
        let trackHeight = SubtitleSegmentsPanelLayoutMetrics.resolve(
            for: subtitleSegmentsFrame.height,
            trackHeightOverride: segmentBlockHeight + 6
        ).trackHeight
        guard let bridgeLayout = TimelinePlayheadBridgeLayout.resolve(
            waveformFrame: waveformFrame,
            subtitleSegmentsFrame: subtitleSegmentsFrame,
            trackHeight: trackHeight,
            segmentBlockHeight: segmentBlockHeight
        ) else { return nil }

        let viewportLayout = TimelineViewportLayout.make(
            viewportWidth: max(1, waveformFrame.width),
            currentFrame: videoState.currentFrame,
            totalFrames: max(timelineTotalFrames, 1),
            zoomState: timelineZoomState,
            viewportState: timelineViewportState,
            followsPlaybackCentered: isPlaying
        )
        return TimelinePlayheadBridge(
            xPosition: waveformFrame.minX + viewportLayout.playheadScreenX,
            topY: bridgeLayout.topY,
            bottomY: bridgeLayout.bottomY
        )
    }

    var body: some View {
        GeometryReader { proxy in
            let chromeStyle = editorInterfaceSettings.palette
            let keyboardFocus = currentKeyboardFocusContext
            let topReservedHeight = homeBannerAdPresentation.isVisible
                ? EditorTopBannerLayout.reservedHeight(for: proxy.size)
                : 0
            let layoutKeyboardFocus = EditorWidgetLayoutBuilder.layoutFocusContextForEditorCanvas(
                keyboardFocus: keyboardFocus,
                size: proxy.size,
                topReservedHeight: topReservedHeight
            )
            let layoutSize = EditorWidgetLayoutBuilder.availableSize(
                for: proxy.size,
                topReservedHeight: topReservedHeight
            )
            let specs = EditorWidgetLayoutBuilder.specs(
                for: proxy.size,
                keyboardFocus: layoutKeyboardFocus,
                topReservedHeight: topReservedHeight,
                layoutPreference: effectiveEditorLayoutPreference
            )
            let subtitleSegmentsWidgetFrame = subtitleSegmentsWidgetFrame(
                from: specs,
                topReservedHeight: topReservedHeight
            )
            let waveformWidgetFrame = waveformWidgetFrame(
                from: specs,
                topReservedHeight: topReservedHeight
            )
            let padLandscapeLayout = EditorWidgetLayoutBuilder.padLandscapeLayout(
                for: proxy.size,
                topReservedHeight: topReservedHeight,
                layoutPreference: effectiveEditorLayoutPreference
            )

            VStack(spacing: 0) {
                if homeBannerAdPresentation.isVisible {
                    HomeBannerAdSurfaceView(presentation: homeBannerAdPresentation)
                        .padding(.horizontal, 0)
                        .padding(.vertical, 6)
                        .frame(height: topReservedHeight)
                        .background(chromeStyle.panelBackground)
                }

                EditorWidgetHostView(specs: specs) { spec in
                    AnyView(
                        widgetView(
                            for: spec.kind,
                            padLandscapeLayout: padLandscapeLayout,
                            specs: specs,
                            topReservedHeight: topReservedHeight
                        )
                    )
                }
                .frame(width: layoutSize.width, height: layoutSize.height)
                .overlay(alignment: .topLeading) {
                    editorWidgetOverlay(
                        waveformWidgetFrame: waveformWidgetFrame,
                        subtitleSegmentsWidgetFrame: subtitleSegmentsWidgetFrame,
                        padLandscapeLayout: padLandscapeLayout
                    )
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
            .background(chromeStyle.appBackground)
            .animation(.easeOut(duration: 0.18), value: specs)
            .overlay {
                if isEditorSettingsPopupPresented {
                    EditorSettingsPopupView(
                        settings: editorInterfaceSettings,
                        isPremiumActive: isPremiumActive,
                        showsVoiceSettings: featureAccessSnapshot.voiceTools.isVisible,
                        showsSpeakerSettings: featureAccessSnapshot.speakerSettings.isVisible,
                        internalBuildConfiguration: internalBuildConfiguration,
                        showsAdPrivacyOptions: isAdPrivacyOptionsRequired,
                        temporaryWorkspaceUsage: temporaryWorkspaceUsage,
                        onChange: onApplyEditorInterfaceSettings,
                        onRefreshUserDefault: onRefreshEditorInterfaceUserSettings,
                        onLoadUserDefault: onLoadEditorInterfaceUserSettings,
                        onSaveUserDefault: onSaveEditorInterfaceUserSettings,
                        onUpdateInternalProductSurfaceMode: onUpdateInternalProductSurfaceMode,
                        onUpdateInternalAccessMode: onUpdateInternalAccessMode,
                        onResetInternalBuildConfiguration: onResetInternalBuildConfiguration,
                        onRequestPremiumFeature: { feature in
                            presentPremiumFeaturePrompt(feature)
                        },
                        onRefreshTemporaryWorkspaceUsage: onRefreshTemporaryWorkspaceUsage,
                        onClearTemporaryWorkspace: onClearTemporaryWorkspace,
                        onOpenAdPrivacyOptions: {
                            isEditorSettingsPopupPresented = false
                            onOpenAdPrivacyOptions()
                        },
                        onDismiss: {
                            isEditorSettingsPopupPresented = false
                        }
                    )
                }
                if isSubtitleStylePopupPresented {
                    SubtitleStylePopupView(
                        settings: subtitleStyleSettings,
                        isPremiumActive: isPremiumActive,
                        showsVideoWithSubtitlesExport: featureAccessSnapshot.videoWithSubtitlesExport.isVisible,
                        showsCustomFontImport: featureAccessSnapshot.customFontImport.isVisible,
                        currentVideoName: videoState.sourceName,
                        currentVideoResolution: videoState.resolution,
                        isSubtitleVideoExportInProgress: isSubtitleVideoExportInProgress,
                        subtitleVideoExportOperation: subtitleVideoExportOperation,
                        onPurchase: onPurchasePremium,
                        onRestore: onRestorePremium,
                        onCancel: {
                            liveSubtitleStyleSettings = nil
                            isSubtitleStylePopupPresented = false
                        },
                        onRequestPremiumFeature: { feature in
                            presentPremiumFeaturePrompt(feature)
                        },
                        onExportSubtitleVideo: { settings, widthMode, customWidth in
                            liveSubtitleStyleSettings = nil
                            isSubtitleStylePopupPresented = false
                            onExportSubtitleVideo(settings, widthMode, customWidth)
                        },
                        onExportVideoWithSubtitles: { settings in
                            isSubtitleStylePopupPresented = false
                            liveSubtitleStyleSettings = nil
                            onExportVideoWithSubtitles(settings)
                        },
                        onChange: { settings in
                            liveSubtitleStyleSettings = settings
                        },
                        onApply: { settings in
                            liveSubtitleStyleSettings = nil
                            onApplySubtitleStyle(settings)
                            isSubtitleStylePopupPresented = false
                        },
                        onLoadUserDefault: {
                            onLoadSubtitleStyleUserSettings()
                        },
                        onSaveUserDefault: { settings in
                            onSaveSubtitleStyleUserSettings(settings)
                        }
                    )
                }
                if isSubtitleVideoExportInProgress {
                    SubtitleVideoExportProgressPopupView(
                        operation: subtitleVideoExportOperation ?? .subtitleOnly,
                        outputFormat: editorInterfaceSettings.videoExportFormat,
                        progress: subtitleVideoExportProgress
                    )
                }
                if let draft = pendingVideoFrameJumpDraft {
                    VideoFrameJumpPopupView(
                        draft: draft,
                        onPreview: { frame in
                            onPreviewFrameJump(frame)
                        },
                        onCancel: { originalFrame in
                            onCancelPreviewedFrameJump(originalFrame)
                            pendingVideoFrameJumpDraft = nil
                        },
                        onCommit: { frame in
                            onSeekToFrame(frame)
                            pendingVideoFrameJumpDraft = nil
                        }
                    )
                }
                if isVideoInfoPopupPresented {
                    VideoInfoDetailPopupView(
                        videoState: videoState,
                        onDismiss: {
                            isVideoInfoPopupPresented = false
                        }
                    )
                }
                if let displayedPremiumFeaturePrompt {
                    PremiumFeaturePopupView(
                        feature: displayedPremiumFeaturePrompt,
                        product: premiumProductPresentation,
                        isPurchasing: isPremiumPurchaseInProgress,
                        isRestoring: isPremiumRestoreInProgress,
                        onPurchase: {
                            onPurchasePremium()
                        },
                        onRestore: {
                            onRestorePremium()
                        },
                        onDismiss: {
                            dismissPremiumFeaturePrompt()
                        }
                    )
                }
                if let draft = pendingSubtitleTimeEditDraft {
                    ZStack {
                        Color.black.opacity(0.58)
                            .contentShape(Rectangle())
                            .onTapGesture(perform: cancelSubtitleTimeEditPopup)

                        SubtitleTimeEditPopupView(
                            draft: draft,
                            onApply: { startText, endText in
                                commitSubtitleTimeEdit(
                                    segmentID: draft.segmentID,
                                    startText: startText,
                                    endText: endText
                                )
                            }
                        )
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                if let exportGate = srtExportAdGatePresentation {
                    ExportAdGatePlaceholderView(
                        presentation: exportGate,
                        onSave: onContinueSRTExportAdGate,
                        onSaveAs: onContinueSRTSaveAsAdGate,
                        onCancel: onCancelSRTExportAdGate
                    )
                }
                if let exportGate = subtitleVideoExportAdGatePresentation {
                    TimedExportAdGateView(
                        presentation: exportGate,
                        onContinue: onContinueSubtitleVideoExportAdGate,
                        onCancel: onCancelSubtitleVideoExportAdGate
                    )
                }
                if let speakerSavePrompt = subtitleSpeakerSavePrompt {
                    ZStack {
                        Color.black.opacity(0.58)
                            .contentShape(Rectangle())
                            .onTapGesture(perform: onCancelSpeakerTaggedSRTSave)

                        SubtitleSpeakerSavePopupView(
                            prompt: speakerSavePrompt,
                            onSavePlain: {
                                onConfirmSpeakerTaggedSRTSave(false)
                            },
                            onSaveSpeakerColors: {
                                onConfirmSpeakerTaggedSRTSave(true)
                            },
                            onCancel: onCancelSpeakerTaggedSRTSave
                        )
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                if let recoveryPrompt = subtitleAutosaveRecoveryPrompt {
                    ZStack {
                        Color.black.opacity(0.58)
                            .contentShape(Rectangle())
                                .onTapGesture(perform: onDismissSubtitleAutosaveRecovery)

                            SubtitleAutosaveRecoveryPopupView(
                                prompt: recoveryPrompt,
                                onRestore: onRestoreSubtitleAutosaveRecovery,
                                onLater: onDismissSubtitleAutosaveRecovery
                            )
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    if let repairPrompt = subtitleImportRepairPrompt {
                        ZStack {
                            Color.black.opacity(0.58)
                                .contentShape(Rectangle())
                                .onTapGesture(perform: onCancelSubtitleImportRepair)

                            SubtitleImportRepairPopupView(
                                prompt: repairPrompt,
                                onConfirm: onConfirmSubtitleImportRepair
                            )
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            .overlay {
                outsideEditorPanelDismissOverlay(subtitleSegmentsWidgetFrame: subtitleSegmentsWidgetFrame)
            }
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
            .overlay(alignment: .topLeading) {
                keyboardNavigationOverlay(containerSize: proxy.size)
            }
        }
        .background(editorInterfaceSettings.palette.appBackground)
        .environment(\.editorInterfaceSettings, editorInterfaceSettings)
        .overlay {
            EditorMultiFingerUndoRedoGestureLayer(
                onUndo: onUndoSubtitleEdit,
                onRedo: onRedoSubtitleEdit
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
        .ignoresSafeArea(.container, edges: .bottom)
        .modifier(
            SubtitleEditorKeyboardOverlayModifier(
                ignoresKeyboard: isSubtitleEditorTextFocused || editingSubtitleEditorID != nil
            )
        )
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { notification in
            updateKeyboardHeight(from: notification)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            guard !textInputNavigationController.isKeyboardRetentionActive,
                  textInputNavigationController.pendingSubtitleEditorTransferTargetID == nil else {
                return
            }
            keyboardHeight = 0
            isSubtitleEditorTextFocused = false
            isTimelineSubtitleTextFocused = false
            editingTimelineSubtitleID = nil
            editingSubtitleEditorID = nil
            floatingKeyboardNavigationCenter = nil
            textInputNavigationController.clear()
        }
        .onAppear(perform: requestForcedPopupFixturesIfNeeded)
        .onChange(of: timelineSubtitles.count) { _, _ in
            requestForcedPopupFixturesIfNeeded()
        }
        .onChange(of: videoState.totalFrames) { _, _ in
            requestForcedVideoDependentPopupsIfNeeded()
        }
        .onChange(of: isVideoLoaded) { _, _ in
            requestForcedVideoDependentPopupsIfNeeded()
        }
        .onChange(of: isPremiumActive) { _, newValue in
            if newValue {
                premiumFeaturePrompt = nil
            }
        }
        .onChange(of: selectedSubtitleID) { _, _ in
            requestForcedVoiceInputSpeechPanelIfNeeded()
        }
        .onChange(of: subtitleEditHistoryFocusTarget) { _, newValue in
            applySubtitleEditHistoryFocusTarget(newValue)
        }
        .onChange(of: currentKeyboardFocusContext) { _, newValue in
            if newValue == .none {
                floatingKeyboardNavigationCenter = nil
                textInputNavigationController.clear()
            }
        }
        .accessibilityValue(editorAccessibilityValue)
        .accessibilityIdentifier("screen.editor")
    }

    private var editorAccessibilityValue: String {
        if overlappingSubtitleIDs.isEmpty {
            return "overlap 0"
        }
        return "overlap \(overlappingSubtitleIDs.count)"
    }

    private func requestForcedPopupFixturesIfNeeded() {
        requestForcedTimelineInlineEditIfNeeded()
        requestForcedSubtitleEditorInlineEditIfNeeded()
        requestForcedSubtitleSplitPopupIfNeeded()
        requestForcedSilencePlayheadAddPopupIfNeeded()
        requestForcedSubtitleMergePopupIfNeeded()
        requestForcedSegmentLongPressMergePopupIfNeeded()
        requestForcedSegmentSelectionPopupIfNeeded()
        requestForcedSubtitleStylePopupIfNeeded()
        requestForcedEditorSettingsPopupIfNeeded()
        requestForcedVoiceInputPanelIfNeeded()
        requestForcedVoiceInputSpeechPanelIfNeeded()
        requestForcedVoiceInputLiveVADPanelIfNeeded()
        requestForcedVideoFrameJumpPopupIfNeeded()
        requestForcedVideoInfoPopupIfNeeded()
    }

    private func requestForcedVideoDependentPopupsIfNeeded() {
        requestForcedSilencePlayheadAddPopupIfNeeded()
        requestForcedVoiceInputPanelIfNeeded()
        requestForcedVoiceInputSpeechPanelIfNeeded()
        requestForcedVoiceInputLiveVADPanelIfNeeded()
        requestForcedVideoFrameJumpPopupIfNeeded()
        requestForcedVideoInfoPopupIfNeeded()
    }

    @ViewBuilder
    private func editorWidgetOverlay(
        waveformWidgetFrame: CGRect?,
        subtitleSegmentsWidgetFrame: CGRect?,
        padLandscapeLayout: EditorPadLandscapeLayout?
    ) -> some View {
        ZStack(alignment: .topLeading) {
            if let waveformWidgetFrame,
               let subtitleSegmentsWidgetFrame,
               let playheadBridge = timelinePlayheadBridge(
                waveformFrame: waveformWidgetFrame,
                subtitleSegmentsFrame: subtitleSegmentsWidgetFrame
            ) {
                let playheadScrubLayout = TimelineViewportLayout.make(
                    viewportWidth: waveformWidgetFrame.width,
                    currentFrame: videoState.currentFrame,
                    totalFrames: timelineTotalFrames,
                    zoomState: timelineZoomState,
                    viewportState: timelineViewportState,
                    followsPlaybackCentered: isPlaying
                )
                TimelinePlayheadOverlayView(
                    playheadBridge: playheadBridge,
                    waveformWidgetFrame: waveformWidgetFrame,
                    subtitleSegmentsWidgetFrame: subtitleSegmentsWidgetFrame,
                    videoState: videoState,
                    timelineTotalFrames: timelineTotalFrames,
                    timelineSubtitles: timelineSubtitles,
                    currentPlayheadVisualState: currentPlayheadVisualState,
                    showsBridgeLine: !isPlayheadSliceDragActive,
                    trackpadSliceVisualOffsetY: trackpadSliceVisualOffsetY,
                    playheadScrubLayout: playheadScrubLayout,
                    onBeginSliceDrag: {
                        onPausePlaybackForTimelineInteraction()
                    },
                    onSliceDragActivityChanged: { isActive in
                        isPlayheadMovementVisualActive = isActive
                        isPlayheadSliceDragActive = isActive
                    },
                    onBeginPlayheadScrub: handleTimelineUserNavigationStarted,
                    onPlayheadScrubActivityChanged: { isActive in
                        isPlayheadMovementVisualActive = isActive
                    },
                    onScrubPlayheadFrame: { frame, finished in
                        onScrubWaveformToFrame(
                            frame,
                            finished,
                            !timelineZoomState.isFitToView
                        )
                    },
                    requestSubtitleSplit: { segmentID, splitFrame in
                        requestSubtitleSplit(segmentID: segmentID, splitFrame: splitFrame)
                    },
                    requestSilencePlayheadAdd: { silence, playheadFrame in
                        requestSilencePlayheadAdd(silence: silence, playheadFrame: playheadFrame)
                    }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .zIndex(80)
            }
            if let padLandscapeLayout {
                EditorLayoutSplitHandleLayer(
                    layout: padLandscapeLayout,
                    onPreferenceChanged: { preference in
                        activeEditorLayoutPreference = preference
                    }
                )
            }
        }
    }

    @ViewBuilder
    private func outsideEditorPanelDismissOverlay(subtitleSegmentsWidgetFrame: CGRect?) -> some View {
        if let subtitleSegmentsWidgetFrame {
            ZStack {
                if pendingSilencePlayheadAddDraft != nil {
                    outsideRectDismissOverlay(
                        excludedRect: subtitleSegmentsWidgetFrame,
                        action: cancelSilencePlayheadAddPopup
                    )
                }
                if isVoiceInputPanelVisible {
                    outsideRectDismissOverlay(
                        excludedRect: subtitleSegmentsWidgetFrame,
                        action: cancelVoiceInputPanels
                    )
                }
            }
        }
    }

    private func outsideRectDismissOverlay(
        excludedRect: CGRect,
        action: @escaping () -> Void
    ) -> some View {
        Color.black.opacity(0.001)
            .contentShape(
                EditorCanvasOutsideRectDismissShape(excludedRect: excludedRect),
                eoFill: true
            )
            .onTapGesture(perform: action)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityHidden(true)
    }

    private func updateKeyboardHeight(from notification: Notification) {
        guard let keyboardFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else {
            keyboardHeight = 0
            return
        }
        let screenHeight = UIScreen.main.bounds.height
        keyboardHeight = max(0, screenHeight - keyboardFrame.minY)
    }

    private func keyboardNavigationOverlay(containerSize: CGSize) -> some View {
        Group {
            if let activeKeyboardNavigationMode {
                let centerBinding = Binding<CGPoint>(
                    get: {
                        KeyboardNavigationOverlayPolicy.resolvedCenter(
                            preferred: floatingKeyboardNavigationCenter,
                            in: containerSize,
                            keyboardHeight: effectiveKeyboardNavigationHeight
                        )
                    },
                    set: { newValue in
                        floatingKeyboardNavigationCenter = KeyboardNavigationOverlayPolicy.clampedCenter(
                            newValue,
                            in: containerSize,
                            keyboardHeight: effectiveKeyboardNavigationHeight
                        )
                    }
                )

                FloatingKeyboardNavigationOverlayView(
                    center: centerBinding,
                    mode: activeKeyboardNavigationMode,
                    clampCenter: { candidate in
                        KeyboardNavigationOverlayPolicy.clampedCenter(
                            candidate,
                            in: containerSize,
                            keyboardHeight: effectiveKeyboardNavigationHeight
                        )
                    },
                    onDirectionalControlTouchBegan: beginKeyboardNavigationInteraction,
                    onMoveUp: moveKeyboardNavigationUp,
                    onMoveDown: moveKeyboardNavigationDown,
                    onMoveLeft: moveKeyboardNavigationLeft,
                    onMoveRight: moveKeyboardNavigationRight
                )
            }
        }
    }

    private func applySubtitleEditHistoryFocusTarget(_ target: SubtitleEditHistoryFocusTarget?) {
        guard let target else { return }
        timelineNavigationFocusFrame = target.frame
        subtitleEditorScrollFollowSource = .historyEdit
        timelineSelectionFocusToken = "history-edit:\(target.token.uuidString)"
    }

    @ViewBuilder
    private func widgetView(
        for kind: EditorWidgetKind,
        padLandscapeLayout: EditorPadLandscapeLayout?,
        specs: [EditorWidgetSpec],
        topReservedHeight: CGFloat
    ) -> some View {
        switch kind {
        case .subtitleEditor:
            SubtitleEditorPanelView(
                subtitles: editorPanelSubtitles,
                activeSubtitleID: activeSubtitleID,
                selectedSubtitleID: selectedSubtitleID,
                navigationFocusFrame: timelineNavigationFocusFrame,
                overlappingSubtitleIDs: overlappingSubtitleIDs,
                unsavedSubtitleChanges: unsavedSubtitleChanges,
                subtitleStyleSettings: effectiveSubtitleStyleSettings,
                isPremiumActive: isPremiumActive,
                onSelectSubtitle: { segmentID in
                    selectSubtitleFromEditor(segmentID)
                },
                onAssignNextSpeaker: onAssignNextSpeaker,
                onEditText: onEditSubtitleText,
                onEditTiming: onEditSubtitleTiming,
                onRequestTimeTagEdit: requestSubtitleTimeEdit,
                onAddRow: onAddSubtitleRow,
                onDeleteRow: onDeleteSubtitleRow,
                onDeleteSilenceSegment: onDeleteSilenceSegment,
                onSplitSilenceSegment: onSplitSilenceSegment,
                onAddSubtitleFromSilenceSegment: onAddSubtitleFromSilenceSegment,
                focusedSubtitleEditorID: editingSubtitleEditorID,
                allowsActiveAutoScroll: subtitleListAllowsActiveAutoScroll,
                scrollFollowSource: subtitleEditorScrollFollowSource,
                keyboardNavigationController: textInputNavigationController,
                editorLayoutForScrollbarResize: padLandscapeLayout,
                onEditorLayoutResizePreferenceChanged: { preference in
                    activeEditorLayoutPreference = preference
                },
                onBeginTextEditing: beginSubtitleEditorTextEditing,
                onTextFocusChanged: { segmentID, focused in
                    if focused {
                        isSubtitleEditorTextFocused = true
                        editingSubtitleEditorID = segmentID
                        isTimelineSubtitleTextFocused = false
                        editingTimelineSubtitleID = nil
                    } else if textInputNavigationController.shouldPreserveKeyboardDuringSubtitleEditorTransfer(
                        from: segmentID
                    ) {
                        isSubtitleEditorTextFocused = true
                    } else if editingSubtitleEditorID == segmentID {
                        isSubtitleEditorTextFocused = false
                        textInputNavigationController.cancelPendingSubtitleEditorTransfer()
                        editingSubtitleEditorID = nil
                    }
                }
            )
            .overlay {
                if isPendingSliceDraftInteractionPresented {
                    EditorTapDismissOverlay(onDismiss: cancelPendingSliceDraftInteractions)
                }
            }
        case .videoPlayer:
            VideoPlayerPanelView(
                player: player,
                videoState: videoState,
                isVideoLoaded: isVideoLoaded,
                isPlaying: isPlaying,
                activeSubtitleText: activeSubtitleText,
                subtitleStyleSettings: effectiveSubtitleStyleSettings,
                activeSubtitleSegment: activeSubtitleID.flatMap { id in
                    editorSubtitles.first(where: { $0.id == id })
                },
                isPremiumActive: isPremiumActive,
                shouldInterceptEditingDismiss: shouldCaptureVideoWidgetTouchForEditingDismiss,
                onDismissEditingTouch: {
                    _ = endSubtitleEditorTextEditingForVideoWidgetTouch()
                },
                onTogglePlayback: onTogglePlayback,
                onSeekZero: onSeekZero,
                onRequestFrameJump: requestVideoFrameJump,
                onRequestVideoInfo: requestVideoInfo
            )
            .clipped()
            .overlay {
                if isPendingSliceDraftInteractionPresented {
                    EditorTapDismissOverlay(onDismiss: cancelPendingSliceDraftInteractions)
                }
            }
        case .waveform:
            WaveformPanelView(
                cache: waveformCache,
                loadState: waveformLoadState,
                videoState: videoState,
                timelineTotalFrames: timelineTotalFrames,
                timelineDuration: timelineDuration,
                isPlaying: isPlaying,
                playheadVisualState: currentPlayheadVisualState,
                onRequestFrameJump: requestVideoFrameJump,
                zoomState: $timelineZoomState,
                viewportState: $timelineViewportState,
                onUserNavigationStarted: handleTimelineUserNavigationStarted,
                onPlayheadScrubActivityChanged: { isPlayheadMovementVisualActive = $0 },
                onScrubToFrame: { frame, finished in
                    onScrubWaveformToFrame(
                        frame,
                        finished,
                        !timelineZoomState.isFitToView
                    )
                }
            )
            .overlay {
                if isPendingSliceDraftInteractionPresented {
                    EditorTapDismissOverlay(onDismiss: cancelPendingSliceDraftInteractions)
                }
            }
        case .subtitleSegments:
            SubtitleSegmentsPanelView(
                subtitles: timelineSubtitles,
                videoState: videoState,
                timelineTotalFrames: timelineTotalFrames,
                isVideoLoaded: isVideoLoaded,
                isPremiumActive: isPremiumActive,
                activeSubtitleID: activeSubtitleID,
                selectedSubtitleID: selectedSubtitleID,
                overlappingSubtitleIDs: overlappingSubtitleIDs,
                unsavedSubtitleChanges: unsavedSubtitleChanges,
                selectionFocusToken: timelineSelectionFocusToken,
                navigationFocusFrame: timelineNavigationFocusFrame,
                isPlaying: isPlaying,
                isSelectedSubtitleLoopPlaybackActive: isSelectedSubtitleLoopPlaybackActive,
                editingSubtitleID: editingTimelineSubtitleID,
                splitPreview: pendingSubtitleSplitDraft?.preview,
                subtitleSplitDraft: pendingSubtitleSplitDraft,
                silencePlayheadAddDraft: pendingSilencePlayheadAddDraft,
                subtitleMergeProposal: pendingSubtitleMergeProposal,
                subtitleSelectionActionState: pendingSubtitleSelectionAction,
                subtitleSelectionMoveState: activeSubtitleSelectionMove,
                playheadVisualState: currentPlayheadVisualState,
                showsPlayheadLine: !isPlayheadSliceDragActive,
                voiceScriptState: voiceScriptState,
                zoomState: $timelineZoomState,
                viewportState: $timelineViewportState,
                onTouchSelectSubtitleSegment: touchSelectTimelineSubtitleSegment,
                onSelectSubtitleSegment: selectTimelineSubtitleSegment,
                onAddSubtitleFromSilenceSegment: onAddSubtitleFromSilenceSegment,
                onRequestSilencePlayheadAdd: requestSilencePlayheadAdd,
                keyboardNavigationController: textInputNavigationController,
                onBeginSubtitleTextEditing: beginTimelineSubtitleTextEditing,
                onEditSubtitleText: onEditSubtitleText,
                onTimelineTextFocusChanged: handleTimelineTextFocusChanged,
                onRequestSubtitleSplit: requestSubtitleSplit,
                onCancelSubtitleSplit: cancelSubtitleSplitPopup,
                onSubtitleSplitCursorChanged: updateSubtitleSplitCursor,
                onConfirmSubtitleSplit: confirmSubtitleSplit,
                onCancelSilencePlayheadAdd: cancelSilencePlayheadAddPopup,
                onConfirmSilencePlayheadAdd: confirmSilencePlayheadAdd,
                onCancelSubtitleMergeProposal: cancelSubtitleMergeProposalPopup,
                onConfirmSubtitleMerge: confirmSubtitleMergeProposal,
                onConfirmSubtitleOverwrite: confirmSubtitleOverwriteProposal,
                onConfirmDeleteSubtitleMergeProposal: confirmDeleteSubtitleMergeProposal,
                onCancelSubtitleSelectionAction: cancelSubtitleSelectionActionPopup,
                onConfirmSubtitleSelectionMerge: confirmSubtitleSelectionMerge,
                onConfirmSubtitleSelectionOverwrite: confirmSubtitleSelectionOverwrite,
                onConfirmDeleteSubtitleSelection: confirmDeleteSubtitleSelection,
                onRequestSubtitleSelectionActionFromDrag: requestSubtitleSelectionAction,
                onBeginSubtitleBoundaryDrag: onBeginSubtitleBoundaryDrag,
                onFinishSubtitleBoundaryDrag: onFinishSubtitleBoundaryDrag,
                onCancelSubtitleBoundaryDrag: onCancelSubtitleBoundaryDrag,
                onRequestSubtitleMergeProposal: requestSubtitleMergeProposal,
                onCancelSubtitleSelectionMove: cancelSubtitleSelectionMove,
                onBeginSubtitleSelectionMove: onBeginSubtitleSelectionMove,
                onUpdateSubtitleSelectionMove: onUpdateSubtitleSelectionMove,
                onFinishSubtitleSelectionMove: onFinishSubtitleSelectionMove,
                onBeginSubtitleSegmentMove: onBeginSubtitleSegmentMove,
                onFinishSubtitleSegmentMove: onFinishSubtitleSegmentMove,
                onAssignNextSpeaker: { segmentID in
                    onAssignNextSpeaker(segmentID, nil, nil)
                },
                onScrubToFrame: scrubGlobalCanvasTimelineNavigation,
                onTogglePlayback: onTogglePlayback,
                onToggleSelectedSubtitleLoopPlayback: onToggleSelectedSubtitleLoopPlayback,
                onSelectPreviousVoiceScriptSegment: onSelectPreviousVoiceScriptSegment,
                onSelectNextVoiceScriptSegment: onSelectNextVoiceScriptSegment,
                onRestartVoiceScriptRecording: {
                    guard isPremiumActive else {
                        presentPremiumFeaturePrompt(.speechRecognition)
                        return
                    }
                    onRestartVoiceScriptRecording()
                },
                onToggleVoiceScriptRecording: {
                    guard isPremiumActive else {
                        presentPremiumFeaturePrompt(.speechRecognition)
                        return
                    }
                    onToggleVoiceScriptRecording()
                },
                onFocusViewportCenterFrame: scrubGlobalCanvasTimelineNavigation,
                onTrackpadTouchShouldDismissEditing: endInlineTextEditingForTouchWidgetTouch,
                onTrackpadDoubleTap: beginTrackpadSubtitleTextEditing,
                onTrackpadTwoFingerSliceTriggered: requestTrackpadTwoFingerSlice,
                onTrackpadTwoFingerSliceVisualOffsetChanged: updateTrackpadSliceVisualOffset,
                onTrackpadPlayheadScrubToFrame: scrubTrackpadPlayheadTimelineNavigation,
                onTrackpadPlayheadMovementModeChanged: { isPlayheadMovementVisualActive = $0 },
                forceTrackpadPlayheadMovementMode: forcePlayheadMovementLock,
                onUserNavigationStarted: handleTimelineUserNavigationStarted,
                isVoiceInputPanelVisible: isVoiceInputPanelVisible,
                isVoiceInputBoundaryPanelVisible: isVoiceInputPanelPresented || voiceInputBoundaryStartFrame != nil,
                voiceInputBoundaryDraft: voiceInputBoundaryDraft,
                voiceInputMenuState: voiceInputMenuState,
                voiceInputLiveVADSessionState: voiceInputLiveVADSessionState,
                voiceInputSpeechSessionState: voiceInputSpeechSessionState,
                onOpenVideoFromVoicePanel: openVideoFromVoicePanel,
                onMarkVoiceInputBoundaryStart: markVoiceInputBoundaryStart,
                onStartVoiceInputLiveVADPanel: presentVoiceInputLiveVADPanel,
                onStartVoiceInputLiveVADCapture: onStartVoiceInputLiveVADSession,
                onStopVoiceInputLiveVADCapture: onStopVoiceInputLiveVADSession,
                onStartVoiceScriptAuthoringFromPanel: startVoiceScriptAuthoringFromVoicePanel,
                onCreateTemporaryVoiceInputSegment: createTemporaryVoiceInputSegment,
                onStartVoiceInputSpeechSession: onStartVoiceInputSpeechSession,
                onStopVoiceInputSpeechSession: onStopVoiceInputSpeechSession,
                onConfirmVoiceInputSpeechSession: onConfirmVoiceInputSpeechSession,
                onCancelVoiceInputPanels: cancelVoiceInputPanels
            )
        case .bottomMenu:
            let playbackTransportLiftAdjustment = transportLiftAdjustment(
                subtitleSegmentsFrame: subtitleSegmentsWidgetFrame(
                    from: specs,
                    topReservedHeight: topReservedHeight
                ),
                bottomMenuFrame: bottomMenuWidgetFrame(
                    from: specs,
                    topReservedHeight: topReservedHeight
                )
            )
            BottomMenuBarView(
                statusMessage: statusMessage,
                onOpenFiles: {
                    cancelVoiceInputPanels()
                    onStopVoiceScriptAuthoring()
                    pendingSubtitleSelectionAction = nil
                    activeSubtitleSelectionMove = nil
                    onOpenFiles()
                },
                onOpenVideo: {
                    cancelVoiceInputPanels()
                    onStopVoiceScriptAuthoring()
                    pendingSubtitleSelectionAction = nil
                    activeSubtitleSelectionMove = nil
                    onOpenVideo()
                },
                onVoice: {
                    guard isPremiumActive else {
                        presentPremiumFeaturePrompt(.speechRecognition)
                        return
                    }
                    if voiceScriptState.isActive
                        || voiceInputSpeechSessionState != nil
                        || voiceInputLiveVADSessionState != nil
                        || isVoiceInputPanelPresented {
                        cancelVoiceInputPanels()
                        onStopVoiceScriptAuthoring()
                    } else {
                        beginDirectVoiceInputMode()
                    }
                },
                onSettings: {
                    cancelVoiceInputPanels()
                    onStopVoiceScriptAuthoring()
                    pendingSubtitleSelectionAction = nil
                    activeSubtitleSelectionMove = nil
                    isSubtitleStylePopupPresented = false
                    isEditorSettingsPopupPresented = true
                },
                isVoiceEnabled: featureAccessSnapshot.voiceTools.isEnabled,
                showsVoiceMenu: featureAccessSnapshot.voiceTools.isVisible,
                showsFCPXMLMenu: featureAccessSnapshot.finalCutProjectExport.isVisible,
                showsLumaMenu: featureAccessSnapshot.lumaTools.isVisible,
                isVoiceScriptModeActive: voiceScriptState.isActive
                    || voiceInputSpeechSessionState != nil
                    || voiceInputLiveVADSessionState != nil
                    || isVoiceInputPanelPresented,
                isVoiceScriptRecordingActive: voiceInputSpeechSessionState?.phase == .listening
                    || voiceInputSpeechSessionState?.phase == .requestingPermissions
                    || voiceInputSpeechSessionState?.phase == .finalizing,
                isVideoLoaded: isVideoLoaded,
                isPlaying: isPlaying,
                onJumpBackward: onJumpBackward,
                onStepBackwardFrame: onStepBackwardFrame,
                onTogglePlayback: onTogglePlayback,
                onStepForwardFrame: onStepForwardFrame,
                onJumpForward: onJumpForward,
                onSaveSRT: {
                    cancelVoiceInputPanels()
                    onStopVoiceScriptAuthoring()
                    pendingSubtitleSelectionAction = nil
                    activeSubtitleSelectionMove = nil
                    onSaveSRT()
                },
                onExportFCPXML: { mode in
                    cancelVoiceInputPanels()
                    onStopVoiceScriptAuthoring()
                    pendingSubtitleSelectionAction = nil
                    activeSubtitleSelectionMove = nil
                    guard isPremiumActive else {
                        presentPremiumFeaturePrompt(.finalCutProjectExport)
                        return
                    }
                    onExportFCPXML(mode)
                },
                onExportLuma: { action in
                    cancelVoiceInputPanels()
                    onStopVoiceScriptAuthoring()
                    pendingSubtitleSelectionAction = nil
                    activeSubtitleSelectionMove = nil
                    guard isPremiumActive else {
                        presentPremiumFeaturePrompt(.lumaTools)
                        return
                    }
                    onExportLuma(action)
                },
                onStyle: {
                    cancelVoiceInputPanels()
                    onStopVoiceScriptAuthoring()
                    pendingSubtitleSelectionAction = nil
                    isEditorSettingsPopupPresented = false
                    isSubtitleStylePopupPresented = true
                },
                isPremiumActive: isPremiumActive,
                transportLiftAdjustment: playbackTransportLiftAdjustment,
                selectedMenuID: bottomMenuSelectionID,
                onHelp: {
                    cancelVoiceInputPanels()
                    onStopVoiceScriptAuthoring()
                    pendingSubtitleSelectionAction = nil
                    isEditorSettingsPopupPresented = false
                    onHelp()
                },
                onExit: {
                    cancelVoiceInputPanels()
                    onStopVoiceScriptAuthoring()
                    pendingSubtitleSelectionAction = nil
                    isEditorSettingsPopupPresented = false
                    onExit()
                }
            )
        case .keyboardEditBar:
            KeyboardEditBarView()
        }
    }

    private func cancelSubtitleSplitPopup() {
        pendingSubtitleSplitDraft = nil
    }

    private func cancelPendingSliceDraftInteractions() {
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        trackpadSliceVisualOffsetY = 0
    }

    private func updateTrackpadSliceVisualOffset(_ offsetY: CGFloat) {
        let nextOffsetY = max(0, offsetY)
        if nextOffsetY > 0, trackpadSliceVisualOffsetY <= 0 {
            handleTimelineUserNavigationStarted()
            onPausePlaybackForTimelineInteraction()
        }
        trackpadSliceVisualOffsetY = nextOffsetY
    }

    private func requestSubtitleTimeEdit(_ segment: SubtitleSegment) {
        cancelSubtitleSplitPopup()
        cancelSilencePlayheadAddPopup()
        cancelSubtitleMergeProposalPopup()
        cancelSubtitleSelectionActionPopup()
        cancelSubtitleSelectionMove()
        onPausePlaybackForTimelineInteraction()
        isSubtitleStylePopupPresented = false
        isEditorSettingsPopupPresented = false
        isSubtitleEditorTextFocused = false
        isTimelineSubtitleTextFocused = false
        editingSubtitleEditorID = nil
        editingTimelineSubtitleID = nil
        isVideoInfoPopupPresented = false
        pendingVideoFrameJumpDraft = nil
        cancelVoiceInputPanels()

        pendingSubtitleTimeEditDraft = SubtitleTimeEditDraftState(
            segmentID: segment.id,
            segmentIndex: segment.index,
            startTime: segment.start,
            endTime: segment.end
        )
    }

    private func commitSubtitleTimeEdit(segmentID: UUID, startText: String, endText: String) {
        onEditSubtitleTiming(segmentID, startText, endText)
        pendingSubtitleTimeEditDraft = nil
    }

    private func cancelSubtitleTimeEditPopup() {
        pendingSubtitleTimeEditDraft = nil
    }

    private func updateSubtitleSplitCursor(_ cursor: Int) {
        pendingSubtitleSplitDraft = pendingSubtitleSplitDraft?.updatingTextCursor(cursor)
    }

    private func confirmSubtitleSplit(leftText: String, rightText: String) {
        guard let draft = pendingSubtitleSplitDraft else { return }
        onSplitSubtitleSegment(draft.segmentID, draft.splitFrame, leftText, rightText)
        pendingSubtitleSplitDraft = nil
    }

    private func cancelSilencePlayheadAddPopup() {
        pendingSilencePlayheadAddDraft = nil
    }

    private func confirmSilencePlayheadAdd(direction: SilencePlayheadAddDirection) {
        guard let draft = pendingSilencePlayheadAddDraft else { return }
        if let segment = draft.subtitleSegment(direction: direction) {
            onAddSubtitleFromSilenceSegment(segment)
        }
        pendingSilencePlayheadAddDraft = nil
    }

    private func cancelSubtitleMergeProposalPopup() {
        pendingSubtitleMergeProposal = nil
    }

    private func confirmSubtitleMergeProposal() {
        guard let proposal = pendingSubtitleMergeProposal else { return }
        onMergeSubtitleSegments(proposal)
        pendingSubtitleMergeProposal = nil
    }

    private func confirmSubtitleOverwriteProposal() {
        guard let proposal = pendingSubtitleMergeProposal else { return }
        onOverwriteSubtitleMergeProposal(proposal)
        pendingSubtitleMergeProposal = nil
    }

    private func confirmDeleteSubtitleMergeProposal() {
        guard let proposal = pendingSubtitleMergeProposal else { return }
        onDeleteSubtitleMergeProposal(proposal)
        pendingSubtitleMergeProposal = nil
    }

    private func cancelSubtitleSelectionActionPopup() {
        pendingSubtitleSelectionAction = nil
    }

    private func confirmSubtitleSelectionMerge() {
        guard let selection = pendingSubtitleSelectionAction else { return }
        onMergeSubtitleSelection(selection)
        pendingSubtitleSelectionAction = nil
    }

    private func confirmSubtitleSelectionOverwrite() {
        guard let selection = pendingSubtitleSelectionAction else { return }
        onOverwriteSubtitleSelection(selection)
        pendingSubtitleSelectionAction = nil
    }

    private func confirmDeleteSubtitleSelection() {
        guard let selection = pendingSubtitleSelectionAction else { return }
        onDeleteSubtitleSelection(selection)
        pendingSubtitleSelectionAction = nil
    }

    private func cancelSubtitleSelectionMove() {
        activeSubtitleSelectionMove = nil
    }

    private func beginTimelineSubtitleTextEditing(_ segmentID: UUID) {
        handleTimelineUserNavigationStarted()
        cancelVoiceInputPanels()
        onSelectSubtitleWithPlayhead(segmentID, nil)
        timelineSelectionFocusToken = nil
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        activeSubtitleSelectionMove = nil
        isSubtitleEditorTextFocused = false
        editingSubtitleEditorID = nil
        isTimelineSubtitleTextFocused = true
        editingTimelineSubtitleID = segmentID
    }

    private func beginTrackpadSubtitleTextEditing() {
        guard let segmentID = trackpadEditableSubtitleID else { return }
        beginTimelineSubtitleTextEditing(segmentID)
    }

    private func endInlineTextEditingForTouchWidgetTouch() -> Bool {
        let shouldConsumeTouch = TimelineTrackpadGesturePolicy.shouldConsumeTouchForEditingDismiss(
            isSubtitleEditorTextFocused: isSubtitleEditorTextFocused,
            isTimelineSubtitleTextFocused: isTimelineSubtitleTextFocused,
            editingSubtitleEditorID: editingSubtitleEditorID,
            editingTimelineSubtitleID: editingTimelineSubtitleID
        )
        guard shouldConsumeTouch else {
            return false
        }
        textInputNavigationController.cancelPendingSubtitleEditorTransfer()
        isSubtitleEditorTextFocused = false
        isTimelineSubtitleTextFocused = false
        editingSubtitleEditorID = nil
        editingTimelineSubtitleID = nil
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        return true
    }

    private func endSubtitleEditorTextEditingForVideoWidgetTouch() -> Bool {
        let shouldConsumeTouch = TimelineTrackpadGesturePolicy.shouldConsumeVideoWidgetTouchForSubtitleEditorDismiss(
            isSubtitleEditorTextFocused: isSubtitleEditorTextFocused,
            editingSubtitleEditorID: editingSubtitleEditorID
        )
        guard shouldConsumeTouch else {
            return false
        }
        textInputNavigationController.cancelPendingSubtitleEditorTransfer()
        isSubtitleEditorTextFocused = false
        editingSubtitleEditorID = nil
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        return true
    }

    private var shouldCaptureVideoWidgetTouchForEditingDismiss: Bool {
        TimelineTrackpadGesturePolicy.shouldConsumeVideoWidgetTouchForSubtitleEditorDismiss(
            isSubtitleEditorTextFocused: isSubtitleEditorTextFocused,
            editingSubtitleEditorID: editingSubtitleEditorID
        )
    }

    private func beginSubtitleEditorTextEditing(_ segmentID: UUID) {
        onPausePlaybackForTimelineInteraction()
        cancelVoiceInputPanels()
        onSelectSubtitleWithPlayhead(segmentID, nil)
        timelineSelectionFocusToken = "editor-edit:\(segmentID.uuidString):\(UUID().uuidString)"
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        activeSubtitleSelectionMove = nil
        isTimelineSubtitleTextFocused = false
        editingTimelineSubtitleID = nil
        isSubtitleEditorTextFocused = true
        editingSubtitleEditorID = segmentID
    }

    private func moveKeyboardNavigationUp() {
        guard activeKeyboardNavigationMode == .subtitleEditor,
              let currentID = textInputNavigationController.keyboardNavigationCurrentSegmentID(
                fallback: editingSubtitleEditorID
              ),
              let targetID = KeyboardNavigationOverlayPolicy.adjacentEditableSubtitleID(
                in: editorSubtitles,
                currentID: currentID,
                direction: .up
              ) else {
            return
        }
        textInputNavigationController.prepareSubtitleEditorTransfer(to: targetID)
        beginSubtitleEditorTextEditing(targetID)
    }

    private func moveKeyboardNavigationDown() {
        guard activeKeyboardNavigationMode == .subtitleEditor,
              let currentID = textInputNavigationController.keyboardNavigationCurrentSegmentID(
                fallback: editingSubtitleEditorID
              ),
              let targetID = KeyboardNavigationOverlayPolicy.adjacentEditableSubtitleID(
                in: editorSubtitles,
                currentID: currentID,
                direction: .down
              ) else {
            return
        }
        textInputNavigationController.prepareSubtitleEditorTransfer(to: targetID)
        beginSubtitleEditorTextEditing(targetID)
    }

    private func moveKeyboardNavigationLeft() {
        _ = textInputNavigationController.moveCursorLeft()
    }

    private func moveKeyboardNavigationRight() {
        _ = textInputNavigationController.moveCursorRight()
    }

    private func beginKeyboardNavigationInteraction() {
        guard activeKeyboardNavigationMode == .subtitleEditor else {
            return
        }
        textInputNavigationController.beginKeyboardNavigationInteraction(
            from: editingSubtitleEditorID
        )
    }

    private func prepareForTimelineSubtitleSelection() {
        handleTimelineUserNavigationStarted()
        cancelVoiceInputPanels()
        timelineSelectionFocusToken = nil
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        activeSubtitleSelectionMove = nil
        isSubtitleEditorTextFocused = false
        isTimelineSubtitleTextFocused = false
        editingSubtitleEditorID = nil
        editingTimelineSubtitleID = nil
        pendingVideoFrameJumpDraft = nil
    }

    private func touchSelectTimelineSubtitleSegment(_ segmentID: UUID) {
        prepareForTimelineSubtitleSelection()
        onSelectSubtitle(segmentID)
    }

    private func selectTimelineSubtitleSegment(_ segmentID: UUID, preferredFrame: Int?) {
        prepareForTimelineSubtitleSelection()
        onSelectSubtitleWithPlayhead(segmentID, preferredFrame)
    }

    private var trackpadEditableSubtitleID: UUID? {
        TimelineTrackpadEditTarget.segmentID(
            in: timelineSubtitles,
            selectedSubtitleID: selectedSubtitleID,
            activeSubtitleID: activeSubtitleID,
            currentFrame: videoState.currentFrame,
            fps: videoState.normalizedFPS
        )
    }

    private func requestSubtitleSplit(segmentID: UUID, splitFrame: Int) {
        guard let segment = timelineSubtitles.first(where: { $0.id == segmentID && !$0.isGap }) else { return }
        handleTimelineUserNavigationStarted()
        cancelVoiceInputPanels()
        onSelectSubtitle(segmentID)
        timelineSelectionFocusToken = nil
        isSubtitleEditorTextFocused = false
        isTimelineSubtitleTextFocused = false
        editingTimelineSubtitleID = nil
        editingSubtitleEditorID = nil
        pendingVideoFrameJumpDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleSplitDraft = SubtitleSplitDraftState(
            segment: segment,
            splitFrame: splitFrame,
            fps: videoState.normalizedFPS
        )
    }

    private func requestTrackpadTwoFingerSlice() {
        guard isVideoLoaded, timelineTotalFrames > 0 else { return }
        let playheadFrame = FrameClockSync.clampedFrame(videoState.currentFrame, totalFrames: timelineTotalFrames)
        guard let targets = resolvePlayheadSliceTargets(
            timelineSubtitles: timelineSubtitles,
            playheadFrame: playheadFrame,
            fps: videoState.normalizedFPS
        ) else {
            return
        }
        onPausePlaybackForTimelineInteraction()
        if let slice = targets.slice {
            requestSubtitleSplit(segmentID: slice.segmentID, splitFrame: slice.splitFrame)
        } else if let silence = targets.silence {
            requestSilencePlayheadAdd(
                silence: silence.silenceSegment,
                playheadFrame: silence.playheadFrame
            )
        }
    }

    private func requestForcedSubtitleStylePopupIfNeeded() {
        guard forceSubtitleStylePopup,
              !didRequestForcedSubtitleStylePopup else {
            return
        }
        didRequestForcedSubtitleStylePopup = true
        isSubtitleStylePopupPresented = true
    }

    private func requestVoiceInputBoundaryPanel() {
        if voiceScriptState.isActive || voiceInputSpeechSessionState != nil {
            // 삭제 금지: bottom voice button acts as a true toggle.
            // First tap enters voice/script mode, second tap exits that mode.
            cancelVoiceInputPanels()
            onStopVoiceScriptAuthoring()
            return
        }
        /*
         Legacy voice route menu disabled per requested direct-voice-input flow.
         Keep the previous boundary/placeholder/live-VAD routing here for later revival.
        onStopVoiceScriptAuthoring()
        onPausePlaybackForTimelineInteraction()
        if let selectedVoiceInputPlaceholderID {
            voiceInputBoundaryStartFrame = nil
            isVoiceInputPanelPresented = false
            pendingSubtitleSelectionAction = nil
            onCancelVoiceInputLiveVADSession()
            onPresentVoiceInputSpeechSession(selectedVoiceInputPlaceholderID)
            return
        }
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        pendingVideoFrameJumpDraft = nil
        isVideoInfoPopupPresented = false
        isSubtitleStylePopupPresented = false
        onCancelVoiceInputSpeechSession()
        onCancelVoiceInputLiveVADSession()
        isSubtitleEditorTextFocused = false
        isTimelineSubtitleTextFocused = false
        editingTimelineSubtitleID = nil
        editingSubtitleEditorID = nil

        if voiceInputBoundaryStartFrame != nil {
            isVoiceInputPanelPresented = true
        } else {
            isVoiceInputPanelPresented.toggle()
        }
        */
        beginDirectVoiceInputMode()
    }

    private func beginDirectVoiceInputMode() {
        guard isPremiumActive else {
            presentPremiumFeaturePrompt(.speechRecognition)
            return
        }
        guard let targetSegmentID = directVoiceInputTargetSegmentID else { return }
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        pendingVideoFrameJumpDraft = nil
        pendingSubtitleTimeEditDraft = nil
        isVideoInfoPopupPresented = false
        isSubtitleStylePopupPresented = false
        isEditorSettingsPopupPresented = false
        activeSubtitleSelectionMove = nil
        voiceInputBoundaryStartFrame = nil
        isVoiceInputPanelPresented = false
        isSubtitleEditorTextFocused = false
        isTimelineSubtitleTextFocused = false
        editingTimelineSubtitleID = nil
        editingSubtitleEditorID = nil
        onCancelVoiceInputLiveVADSession()
        onCancelVoiceInputSpeechSession()
        onPausePlaybackForTimelineInteraction()
        onSelectSubtitle(targetSegmentID)
        // 삭제 금지: direct voice entry must first activate script authoring mode.
        // Voice input is a speech-recognition tool inside script mode, not a separate mode.
        onStartVoiceScriptAuthoring()
        onPresentVoiceInputSpeechSession(targetSegmentID)
    }

    private func openVideoFromVoicePanel() {
        cancelVoiceInputPanels()
        pendingSubtitleSelectionAction = nil
        activeSubtitleSelectionMove = nil
        pendingVideoFrameJumpDraft = nil
        onOpenVideo()
    }

    private func markVoiceInputBoundaryStart() {
        guard isVideoLoaded, videoState.totalFrames > 0 else { return }
        voiceInputBoundaryStartFrame = voiceInputBoundaryDraft.currentFrame
        isVoiceInputPanelPresented = true
    }

    private func cancelVoiceInputBoundaryPanel() {
        voiceInputBoundaryStartFrame = nil
        isVoiceInputPanelPresented = false
    }

    private func cancelVoiceInputPanels() {
        cancelVoiceInputBoundaryPanel()
        onCancelVoiceInputSpeechSession()
        onCancelVoiceInputLiveVADSession()
        onStopVoiceScriptAuthoring()
    }

    private func createTemporaryVoiceInputSegment() {
        guard let candidateRange = voiceInputBoundaryDraft.candidateRange,
              !voiceInputRangeOverlapsExistingSubtitle else {
            return
        }
        if onCreateTemporaryVoiceInputSegment(candidateRange.lowerBound, candidateRange.upperBound) {
            cancelVoiceInputBoundaryPanel()
        }
    }

    private func startVoiceScriptAuthoringFromVoicePanel() {
        guard isPremiumActive else {
            presentPremiumFeaturePrompt(.speechRecognition)
            return
        }
        guard timelineSubtitles.contains(where: { !$0.isGap }) else { return }
        cancelVoiceInputPanels()
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        pendingVideoFrameJumpDraft = nil
        isVideoInfoPopupPresented = false
        isSubtitleStylePopupPresented = false
        isEditorSettingsPopupPresented = false
        activeSubtitleSelectionMove = nil
        onStartVoiceScriptAuthoring()
    }

    private func presentVoiceInputLiveVADPanel() {
        guard isPremiumActive else {
            presentPremiumFeaturePrompt(.speechRecognition)
            return
        }
        guard isVideoLoaded, videoState.totalFrames > 0 else { return }
        cancelVoiceInputBoundaryPanel()
        onCancelVoiceInputSpeechSession()
        onPresentVoiceInputLiveVADSession()
    }

    private func presentPremiumFeaturePrompt(_ feature: PremiumFeature) {
        premiumFeaturePrompt = feature
    }

    private func dismissPremiumFeaturePrompt() {
        if premiumFeaturePrompt != nil {
            premiumFeaturePrompt = nil
        } else {
            onDismissExternalPremiumFeaturePrompt()
        }
    }

    private func requestSubtitleMergeProposal(_ proposal: SubtitleSegmentMergeProposal) {
        handleTimelineUserNavigationStarted()
        cancelVoiceInputPanels()
        onCancelSubtitleBoundaryDrag()
        onSelectSubtitle(proposal.draggedSegmentID)
        timelineSelectionFocusToken = nil
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        isSubtitleEditorTextFocused = false
        isTimelineSubtitleTextFocused = false
        editingTimelineSubtitleID = nil
        editingSubtitleEditorID = nil
        pendingVideoFrameJumpDraft = nil
        pendingSubtitleMergeProposal = proposal
        pendingSubtitleSelectionAction = nil
        activeSubtitleSelectionMove = nil
    }

    private func requestSubtitleSelectionAction(_ selection: SubtitleSegmentSelectionActionState) {
        handleTimelineUserNavigationStarted()
        cancelVoiceInputPanels()
        onCancelSubtitleBoundaryDrag()
        onSelectSubtitle(selection.anchorSegmentID)
        timelineSelectionFocusToken = nil
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingVideoFrameJumpDraft = nil
        isSubtitleEditorTextFocused = false
        isTimelineSubtitleTextFocused = false
        editingTimelineSubtitleID = nil
        editingSubtitleEditorID = nil
        pendingSubtitleSelectionAction = selection
        activeSubtitleSelectionMove = nil
    }

    private func requestSilencePlayheadAdd(silence: SubtitleSegment, playheadFrame: Int) {
        guard silence.isGap else { return }
        handleTimelineUserNavigationStarted()
        cancelVoiceInputPanels()
        timelineSelectionFocusToken = nil
        pendingSubtitleSplitDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        activeSubtitleSelectionMove = nil
        isSubtitleEditorTextFocused = false
        isTimelineSubtitleTextFocused = false
        editingTimelineSubtitleID = nil
        editingSubtitleEditorID = nil
        pendingVideoFrameJumpDraft = nil
        pendingSilencePlayheadAddDraft = SilencePlayheadAddDraftState(
            silenceSegment: silence,
            playheadFrame: playheadFrame,
            fps: videoState.normalizedFPS
        )
    }

    private func requestForcedTimelineInlineEditIfNeeded() {
        guard forceTimelineInlineEdit,
              editingTimelineSubtitleID == nil,
              let segmentID = timelineSubtitles.first(where: { !$0.isGap })?.id else {
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            beginTimelineSubtitleTextEditing(segmentID)
        }
    }

    private func requestForcedSubtitleEditorInlineEditIfNeeded() {
        guard forceSubtitleEditorInlineEdit,
              editingSubtitleEditorID == nil,
              let segmentID = editorSubtitles.first(where: { !$0.isGap })?.id else {
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            beginSubtitleEditorTextEditing(segmentID)
        }
    }

    private func requestForcedVoiceInputPanelIfNeeded() {
        guard forceVoiceInputPanel,
              !didRequestForcedVoiceInputPanel else {
            return
        }
        didRequestForcedVoiceInputPanel = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            isVoiceInputPanelPresented = true
        }
    }

    private func requestForcedVoiceInputSpeechPanelIfNeeded() {
        guard forceVoiceInputSpeechPanel,
              !didRequestForcedVoiceInputSpeechPanel,
              voiceInputSpeechSessionState == nil,
              let selectedVoiceInputPlaceholderID else {
            return
        }
        didRequestForcedVoiceInputSpeechPanel = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            onPresentVoiceInputSpeechSession(selectedVoiceInputPlaceholderID)
        }
    }

    private func requestForcedVoiceInputLiveVADPanelIfNeeded() {
        guard forceVoiceInputLiveVADPanel,
              !didRequestForcedVoiceInputLiveVADPanel,
              voiceInputLiveVADSessionState == nil,
              isVideoLoaded,
              videoState.totalFrames > 0 else {
            return
        }
        didRequestForcedVoiceInputLiveVADPanel = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            onPresentVoiceInputLiveVADSession()
        }
    }

    private func requestForcedSubtitleSplitPopupIfNeeded() {
        guard forceSubtitleSplitPopup,
              !didRequestForcedSubtitleSplitPopup,
              pendingSubtitleSplitDraft == nil,
              let segment = timelineSubtitles.first(where: { !$0.isGap }) else {
            return
        }
        didRequestForcedSubtitleSplitPopup = true
        let fps = videoState.normalizedFPS
        let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
        let splitFrame = range.lowerBound + max(1, (range.upperBound - range.lowerBound) / 2)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            requestSubtitleSplit(segmentID: segment.id, splitFrame: splitFrame)
        }
    }

    private func requestForcedSilencePlayheadAddPopupIfNeeded() {
        guard forceSilencePlayheadAddPopup,
              !didRequestForcedSilencePlayheadAddPopup,
              pendingSilencePlayheadAddDraft == nil,
              videoState.totalFrames > 0 else {
            return
        }
        let fps = videoState.normalizedFPS
        guard let silence = timelineSubtitles.first(where: { segment in
            guard segment.isGap else { return false }
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
            return range.upperBound - range.lowerBound >= 2
        }) ?? forcedSilencePlayheadAddDraftFallback(fps: fps) else {
            return
        }
        didRequestForcedSilencePlayheadAddPopup = true
        let range = FrameClockSync.segmentFrameRange(for: silence, fps: fps)
        let playheadFrame = range.lowerBound + max(1, (range.upperBound - range.lowerBound) / 2)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
        onScrubTimelineNavigationToFrame(
            playheadFrame,
            true,
            !timelineZoomState.isFitToView,
            false
        )
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                requestSilencePlayheadAdd(silence: silence, playheadFrame: playheadFrame)
            }
        }
    }

    private func forcedSilencePlayheadAddDraftFallback(fps: Double) -> SubtitleSegment? {
        let totalFrames = max(videoState.totalFrames, 0)
        guard totalFrames >= 6 else {
            return nil
        }
        let syntheticStartFrame = max(1, min(totalFrames - 4, totalFrames / 3))
        let syntheticEndFrame = min(
            totalFrames - 1,
            syntheticStartFrame + max(3, Int(round(FrameClockSync.normalizeFPS(fps) * 0.4)))
        )
        guard syntheticEndFrame - syntheticStartFrame >= 2 else {
            return nil
        }
        let indexSeed = timelineSubtitles.first?.index ?? 0
        return SubtitleTimelineRows.silenceSegment(
            startFrame: syntheticStartFrame,
            endFrame: syntheticEndFrame,
            fps: fps,
            index: indexSeed
        )
    }

    private func requestForcedSubtitleMergePopupIfNeeded() {
        guard forceSubtitleMergePopup,
              !didRequestForcedSubtitleMergePopup,
              pendingSubtitleMergeProposal == nil else {
            return
        }
        let realSubtitles = timelineSubtitles.filter { !$0.isGap }.sorted {
            if $0.start == $1.start { return $0.index < $1.index }
            return $0.start < $1.start
        }
        guard realSubtitles.count >= 2 else { return }
        didRequestForcedSubtitleMergePopup = true
        let fps = videoState.normalizedFPS
        let left = realSubtitles[0]
        let right = realSubtitles[1]
        let leftRange = FrameClockSync.segmentFrameRange(for: left, fps: fps)
        let rightRange = FrameClockSync.segmentFrameRange(for: right, fps: fps)
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: left.id,
            rightSegmentID: right.id,
            keepSegmentID: left.id,
            coveredSegmentIDs: [right.id],
            draggedSegmentID: left.id,
            target: .next,
            proposedStartFrame: leftRange.lowerBound,
            proposedEndFrame: rightRange.upperBound
        )
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            requestSubtitleMergeProposal(proposal)
        }
    }

    private func requestForcedSegmentLongPressMergePopupIfNeeded() {
        guard forceSegmentLongPressMergePopup,
              !didRequestForcedSegmentLongPressMergePopup,
              pendingSubtitleSelectionAction == nil else {
            return
        }
        let realSubtitles = timelineSubtitles.filter { !$0.isGap }.sorted {
            if $0.start == $1.start { return $0.index < $1.index }
            return $0.start < $1.start
        }
        guard realSubtitles.count >= 2,
              let selection = SubtitleSegmentSelectionActionState.resolve(
                from: realSubtitles,
                anchorSegmentID: realSubtitles[0].id,
                translationX: SubtitleSegmentLongPressMergeGesturePolicy.minimumHorizontalTranslation + 8,
                targetFrame: FrameClockSync.segmentFrameRange(for: realSubtitles[1], fps: videoState.normalizedFPS).lowerBound,
                fps: videoState.normalizedFPS
              ) else {
            return
        }
        didRequestForcedSegmentLongPressMergePopup = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            requestSubtitleSelectionAction(selection)
        }
    }

    private func requestForcedSegmentSelectionPopupIfNeeded() {
        guard forceSegmentSelectionPopup,
              !didRequestForcedSegmentSelectionPopup,
              pendingSubtitleSelectionAction == nil else {
            return
        }
        let realSubtitles = timelineSubtitles.filter { !$0.isGap }.sorted {
            if $0.start == $1.start { return $0.index < $1.index }
            return $0.start < $1.start
        }
        guard realSubtitles.count >= 2,
              let selection = SubtitleSegmentSelectionActionState.resolve(
                from: realSubtitles,
                anchorSegmentID: realSubtitles[0].id,
                translationX: SubtitleSegmentLongPressMergeGesturePolicy.minimumHorizontalTranslation + 8,
                targetFrame: FrameClockSync.segmentFrameRange(for: realSubtitles[1], fps: videoState.normalizedFPS).lowerBound,
                fps: videoState.normalizedFPS
              ) else {
            return
        }
        didRequestForcedSegmentSelectionPopup = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            requestSubtitleSelectionAction(selection)
        }
    }

    private func handleTimelineTextFocusChanged(segmentID: UUID, focused: Bool) {
        if focused {
            cancelVoiceInputPanels()
            onSelectSubtitleWithPlayhead(segmentID, nil)
            timelineSelectionFocusToken = nil
            isSubtitleEditorTextFocused = false
            editingSubtitleEditorID = nil
            isTimelineSubtitleTextFocused = true
            editingTimelineSubtitleID = segmentID
            pendingSubtitleSelectionAction = nil
        } else if editingTimelineSubtitleID == segmentID {
            isTimelineSubtitleTextFocused = false
            editingTimelineSubtitleID = nil
        }
    }

    private func selectSubtitleFromEditor(_ segmentID: UUID) {
        cancelVoiceInputPanels()
        timelineNavigationFocusFrame = nil
        subtitleEditorScrollFollowSource = .editorSelection
        timelineSelectionFocusToken = "editor-select:\(segmentID.uuidString):\(UUID().uuidString)"
        onSelectSubtitleWithPlayhead(segmentID, nil)
    }

    private func scrubGlobalCanvasTimelineNavigation(toFrame frame: Int, finished: Bool) {
        timelineNavigationFocusFrame = frame
        subtitleEditorScrollFollowSource = .globalCanvas
        // CORE UX: global canvas drag and touch-widget drag must stay on the same navigation path.
        // 삭제 금지 - touching on this surface should also keep playhead and selection synchronized,
        // with edge behavior matching touch-widget playhead scrubs.
        timelineSelectionFocusToken = nil
        onScrubTimelineNavigationToFrame(
            frame,
            finished,
            !timelineZoomState.isFitToView,
            false
        )
    }

    private func scrubTrackpadPlayheadTimelineNavigation(toFrame frame: Int, finished: Bool) {
        timelineNavigationFocusFrame = frame
        subtitleEditorScrollFollowSource = .timelineTrackpad
        // 삭제 금지: 현재 터치 위젯 드래그 시나리오는 이 경로가 정답이다.
        // 드래그 중에는 플레이헤드가 따라오고, 사용자가 기대하는 현재 iPad UX와 일치한다.
        onScrubTimelineNavigationToFrame(
            frame,
            finished,
            !timelineZoomState.isFitToView,
            true
        )
    }

    private func handleTimelineUserNavigationStarted() {
        timelineSelectionFocusToken = nil
        timelineNavigationFocusFrame = nil
        subtitleEditorScrollFollowSource = .none
        onPausePlaybackForTimelineInteraction()
    }

    private func requestVideoFrameJump() {
        guard videoState.totalFrames > 0 else { return }
        onPausePlaybackForTimelineInteraction()
        cancelVoiceInputPanels()
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        isSubtitleEditorTextFocused = false
        isTimelineSubtitleTextFocused = false
        editingTimelineSubtitleID = nil
        editingSubtitleEditorID = nil
        pendingVideoFrameJumpDraft = VideoFrameJumpDraftState(
            currentFrame: videoState.currentFrame,
            totalFrames: videoState.totalFrames,
            fps: videoState.normalizedFPS
        )
    }

    private func requestVideoInfo() {
        guard isVideoLoaded else { return }
        onOpenVideoInfo()
        cancelVoiceInputPanels()
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        pendingVideoFrameJumpDraft = nil
        isSubtitleEditorTextFocused = false
        isTimelineSubtitleTextFocused = false
        editingTimelineSubtitleID = nil
        editingSubtitleEditorID = nil
        isVideoInfoPopupPresented = true
    }

    private func requestForcedVideoFrameJumpPopupIfNeeded() {
        guard forceVideoFrameJumpPopup,
              !didRequestForcedVideoFrameJumpPopup,
              pendingVideoFrameJumpDraft == nil,
              videoState.totalFrames > 0 else {
            return
        }
        didRequestForcedVideoFrameJumpPopup = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            requestVideoFrameJump()
        }
    }

    private func requestForcedVideoInfoPopupIfNeeded() {
        guard forceVideoInfoPopup,
              !didRequestForcedVideoInfoPopup,
              isVideoLoaded,
              !isVideoInfoPopupPresented else {
            return
        }
        didRequestForcedVideoInfoPopup = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            requestVideoInfo()
        }
    }

    private func requestForcedEditorSettingsPopupIfNeeded() {
        guard forceEditorSettingsPopup,
              !didRequestForcedEditorSettingsPopup,
              !isEditorSettingsPopupPresented else {
            return
        }
        didRequestForcedEditorSettingsPopup = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            isEditorSettingsPopupPresented = true
        }
    }
}

private struct TimelinePlayheadBridge: Equatable {
    let xPosition: CGFloat
    let topY: CGFloat
    let bottomY: CGFloat
}

private struct TimelinePlayheadBridgeView: View {
    let xPosition: CGFloat
    let topY: CGFloat
    let bottomY: CGFloat
    let visualState: PlayheadVisualState
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        let height = max(1, bottomY - topY)
        Rectangle()
            .fill(
                Color.playheadAccent(
                    for: visualState,
                    whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
                )
                .opacity(0.72)
            )
            .frame(width: 1, height: height)
            .position(x: xPosition, y: topY + height / 2)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct PlayheadSliceTarget: Equatable, Sendable {
    let segmentID: UUID
    let splitFrame: Int
}

private struct PlayheadSilenceTarget: Equatable, Sendable {
    let silenceSegment: SubtitleSegment
    let playheadFrame: Int
}

private struct PlayheadInteractiveSliceLayout: Equatable, Sendable {
    let ovalHandleCenterY: CGFloat
    let ovalHandleTouchHeight: CGFloat
    let gripRestingCenterY: CGFloat
    let segmentTopY: CGFloat
    let segmentKnobCenterY: CGFloat
}

private func resolvePlayheadSliceTargets(
    timelineSubtitles: [SubtitleSegment],
    playheadFrame: Int,
    fps: Double
) -> (slice: PlayheadSliceTarget?, silence: PlayheadSilenceTarget?)? {
    let minimumSideFrames = max(1, FrameClockSync.frame(for: 0.1, fps: fps, mode: .ceil))
    var sliceTarget: PlayheadSliceTarget?
    var silenceTarget: PlayheadSilenceTarget?

    for segment in timelineSubtitles {
        let startFrame = FrameClockSync.frame(for: segment.start, fps: fps)
        let endFrame = FrameClockSync.frame(for: segment.end, fps: fps)

        if segment.isGap {
            if silenceTarget == nil,
               playheadFrame > startFrame,
               playheadFrame < endFrame {
                silenceTarget = PlayheadSilenceTarget(
                    silenceSegment: segment,
                    playheadFrame: playheadFrame
                )
            }
            continue
        }

        guard sliceTarget == nil else { continue }
        guard playheadFrame >= startFrame,
              playheadFrame <= endFrame else {
            continue
        }
        if let splitFrame = SubtitleSegmentSliceGesture.playheadSplitFrame(
            currentFrame: playheadFrame,
            segmentStartFrame: startFrame,
            segmentEndFrame: endFrame,
            minimumSideFrames: minimumSideFrames
        ) {
            sliceTarget = PlayheadSliceTarget(segmentID: segment.id, splitFrame: splitFrame)
        }
    }

    return (sliceTarget, silenceTarget)
}

private struct PlayheadInteractiveSliceOverlay: View {
    let xPosition: CGFloat
    let ovalHandleVisualState: PlayheadVisualState
    let ovalHandleCenterY: CGFloat
    let ovalHandleTouchHeight: CGFloat
    let gripRestingCenterY: CGFloat
    let segmentTopY: CGFloat
    let segmentKnobCenterY: CGFloat
    let externalSliceDragOffsetY: CGFloat
    let playheadScrubLayout: TimelineViewportLayout
    let timelineTotalFrames: Int
    let target: PlayheadSliceTarget?
    let silenceTarget: PlayheadSilenceTarget?
    let onBeginSliceDrag: () -> Void
    let onSliceDragActivityChanged: (Bool) -> Void
    let onBeginPlayheadScrub: () -> Void
    let onPlayheadScrubActivityChanged: (Bool) -> Void
    let onScrubPlayheadFrame: (Int, Bool) -> Void
    let onCommitSlice: (PlayheadSliceTarget) -> Void
    let onCommitSilenceAdd: (PlayheadSilenceTarget) -> Void

    @State private var isDragging = false
    @State private var dragIntent: PlayheadHandleDragIntentDecision = .pending
    @State private var dragStartLocY: CGFloat = 0
    @State private var dragCurrentLocY: CGFloat = 0
    @State private var playheadDragStartLayout: TimelineViewportLayout?
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    private var isScrubbingActive: Bool {
        ovalHandleVisualState == .moving && dragIntent == .pending && !isDragging
    }

    var body: some View {
        let effectiveVisualState = isSliceVisualActive ? PlayheadVisualState.moving : ovalHandleVisualState
        let accent = Color.playheadAccent(
            for: effectiveVisualState,
            whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
        )
        let knobDiameter = CGFloat(PlayheadVisualState.subtitleTrackMarkerDiameter)
        let gripDiameter: CGFloat = 8

        ZStack(alignment: .topLeading) {
            Path { path in
                path.move(to: CGPoint(x: xPosition, y: currentHandleLineStartY))
                path.addLine(to: CGPoint(x: xPosition, y: draggingKnobTopY))
            }
            .stroke(accent.opacity(0.9), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            .allowsHitTesting(false)
            .opacity(revealsSliceKnob ? 1.0 : 0.0)
            .zIndex(1)

            Circle()
                .fill(isCommitAvailable ? accent : accent.opacity(0.48))
                .frame(width: knobDiameter, height: knobDiameter)
                .overlay(
                    Circle()
                        .stroke(Color.white.opacity(0.86), lineWidth: 1)
                )
                .shadow(color: accent.opacity(0.65), radius: 8, y: 2)
                .position(x: xPosition, y: draggingKnobCenterY)
                .allowsHitTesting(false)
                .opacity(revealsSliceKnob ? 1.0 : 0.0)
                .zIndex(2)

            Circle()
                .fill(Color(red: 1.0, green: 0.24, blue: 0.16))
                .frame(width: gripDiameter, height: gripDiameter)
                .overlay(
                    Circle()
                        .stroke(Color.white.opacity(0.88), lineWidth: 0.8)
                )
                .position(x: xPosition, y: gripRestingCenterY)
                .allowsHitTesting(false)
                .zIndex(2)

            Rectangle()
                .fill(Color.white.opacity(0.001))
                .frame(
                    width: CGFloat(PlayheadVisualState.subtitleTrackHandleTouchTargetSize),
                    height: ovalHandleTouchHeight
                )
                .contentShape(Rectangle())
                .position(x: xPosition, y: ovalHandleCenterY)
                .allowsHitTesting(!isScrubbingActive)
                .highPriorityGesture(playheadSliceGesture)
                .zIndex(3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .transaction { transaction in
            transaction.disablesAnimations = true
            transaction.animation = nil
        }
    }

    private var currentHandleLineStartY: CGFloat {
        gripRestingCenterY + CGFloat(PlayheadVisualState.subtitleTrackMarkerDiameter / 2)
    }

    private var draggingKnobCenterY: CGFloat {
        let anchorY = isDragging ? dragStartLocY : gripRestingCenterY
        let offsetY = isDragging ? dragCurrentLocY - dragStartLocY : externalSliceDragOffsetY
        return PlayheadVisualState.subtitleTrackSliceKnobCenterY(
            gripRestingCenterY: anchorY,
            segmentKnobCenterY: segmentKnobCenterY,
            dragOffsetY: offsetY
        )
    }

    private var draggingKnobTopY: CGFloat {
        draggingKnobCenterY - CGFloat(PlayheadVisualState.subtitleTrackMarkerDiameter / 2)
    }

    private var isCommitAvailable: Bool {
        target != nil || silenceTarget != nil
    }

    private var revealsSliceKnob: Bool {
        isSliceVisualActive && effectiveOvalHandleIsPurple
    }

    private var isSliceVisualActive: Bool {
        isDragging || externalSliceDragOffsetY >= CGFloat(PlayheadVisualState.subtitleTrackSliceKnobRevealThreshold)
    }

    private var effectiveOvalHandleIsPurple: Bool {
        isSliceVisualActive || ovalHandleVisualState == .moving
    }

    private var playheadSliceGesture: some Gesture {
        DragGesture(minimumDistance: TimelineTrackpadGesturePolicy.playheadHandleAxisTranslationThreshold, coordinateSpace: .local)
            .onChanged { value in
                if dragIntent == .pending {
                    switch TimelineTrackpadGesturePolicy.playheadHandleDragIntent(translation: value.translation) {
                    case .pending:
                        return
                    case .slice:
                        dragIntent = .slice
                        isDragging = true
                        dragStartLocY = gripRestingCenterY
                        onBeginSliceDrag()
                        onSliceDragActivityChanged(true)
                    case .playheadDrag:
                        dragIntent = .playheadDrag
                        playheadDragStartLayout = playheadScrubLayout
                        onBeginPlayheadScrub()
                        onPlayheadScrubActivityChanged(true)
                    }
                }

                switch dragIntent {
                case .slice:
                    dragCurrentLocY = gripRestingCenterY + value.translation.height
                case .playheadDrag:
                    onScrubPlayheadFrame(
                        playheadFrame(forHorizontalTranslation: value.translation.width),
                        false
                    )
                case .pending:
                    break
                }
            }
            .onEnded { value in
                switch dragIntent {
                case .slice:
                    guard isDragging else {
                        resetDragState()
                        return
                    }
                    let finalStartLocY = dragStartLocY
                    let finalCurrentLocY = draggingKnobCenterY

                    defer {
                        onSliceDragActivityChanged(false)
                        withAnimation(.easeOut(duration: 0.12)) {
                            resetDragState()
                        }
                    }

                    guard SubtitleSegmentSliceGesture.isCommittedPlayheadSlice(
                            translation: value.translation,
                            startY: finalStartLocY,
                            currentY: finalCurrentLocY,
                            segmentTopY: segmentTopY
                          ) else {
                        return
                    }
                    if let target {
                        onCommitSlice(target)
                    } else if let silenceTarget {
                        onCommitSilenceAdd(silenceTarget)
                    }
                case .playheadDrag:
                    onScrubPlayheadFrame(
                        playheadFrame(forHorizontalTranslation: value.translation.width),
                        true
                    )
                    onPlayheadScrubActivityChanged(false)
                    resetDragState()
                case .pending:
                    resetDragState()
                }
            }
    }

    private func playheadFrame(forHorizontalTranslation translationX: CGFloat) -> Int {
        let layout = playheadDragStartLayout ?? playheadScrubLayout
        let viewportX = layout.playheadScreenX + translationX
        return layout.frame(atViewportX: viewportX, totalFrames: timelineTotalFrames)
    }

    private func resetDragState() {
        isDragging = false
        dragIntent = .pending
        dragStartLocY = 0
        dragCurrentLocY = 0
        playheadDragStartLayout = nil
    }
}

private struct TimelinePlayheadOverlayView: View {
    let playheadBridge: TimelinePlayheadBridge
    let waveformWidgetFrame: CGRect
    let subtitleSegmentsWidgetFrame: CGRect
    let videoState: VideoPresentationState
    let timelineTotalFrames: Int
    let timelineSubtitles: [SubtitleSegment]
    let currentPlayheadVisualState: PlayheadVisualState
    let showsBridgeLine: Bool
    let trackpadSliceVisualOffsetY: CGFloat
    let playheadScrubLayout: TimelineViewportLayout
    let onBeginSliceDrag: () -> Void
    let onSliceDragActivityChanged: (Bool) -> Void
    let onBeginPlayheadScrub: () -> Void
    let onPlayheadScrubActivityChanged: (Bool) -> Void
    let onScrubPlayheadFrame: (Int, Bool) -> Void
    let requestSubtitleSplit: (UUID, Int) -> Void
    let requestSilencePlayheadAdd: (SubtitleSegment, Int) -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        ZStack(alignment: .topLeading) {
            if showsBridgeLine {
                bridgeView
                    .zIndex(1)
            }
            interactiveSliceOverlay
                .zIndex(2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var bridgeView: some View {
        TimelinePlayheadBridgeView(
            xPosition: playheadBridge.xPosition,
            topY: playheadBridge.topY,
            bottomY: playheadBridge.bottomY,
            visualState: currentPlayheadVisualState
        )
    }

    @ViewBuilder
    private var interactiveSliceOverlay: some View {
        if let targets = playheadSliceTargets(
            playheadFrame: FrameClockSync.clampedFrame(videoState.currentFrame, totalFrames: timelineTotalFrames),
            fps: videoState.normalizedFPS
        ) {
            let layout = interactiveSliceLayout()
            PlayheadInteractiveSliceOverlay(
                xPosition: playheadBridge.xPosition,
                ovalHandleVisualState: currentPlayheadVisualState,
                ovalHandleCenterY: layout.ovalHandleCenterY,
                ovalHandleTouchHeight: layout.ovalHandleTouchHeight,
                gripRestingCenterY: layout.gripRestingCenterY,
                segmentTopY: layout.segmentTopY,
                segmentKnobCenterY: layout.segmentKnobCenterY,
                externalSliceDragOffsetY: trackpadSliceVisualOffsetY,
                playheadScrubLayout: playheadScrubLayout,
                timelineTotalFrames: timelineTotalFrames,
                target: targets.slice,
                silenceTarget: targets.silence,
                onBeginSliceDrag: onBeginSliceDrag,
                onSliceDragActivityChanged: onSliceDragActivityChanged,
                onBeginPlayheadScrub: onBeginPlayheadScrub,
                onPlayheadScrubActivityChanged: onPlayheadScrubActivityChanged,
                onScrubPlayheadFrame: onScrubPlayheadFrame,
                onCommitSlice: { target in
                    requestSubtitleSplit(target.segmentID, target.splitFrame)
                },
                onCommitSilenceAdd: { target in
                    requestSilencePlayheadAdd(target.silenceSegment, target.playheadFrame)
                }
            )
        }
    }

    private func interactiveSliceLayout() -> PlayheadInteractiveSliceLayout {
        let segmentBlockHeight = EditorTextScaleMetrics.timelineSegmentBlockHeight(for: editorInterfaceSettings)
        let trackHeight = SubtitleSegmentsPanelLayoutMetrics.resolve(
            for: subtitleSegmentsWidgetFrame.height,
            trackHeightOverride: segmentBlockHeight + 6
        ).trackHeight
        let segmentCenterOffsetY = trackHeight / 2
        let segmentTopY = subtitleSegmentsWidgetFrame.minY + (segmentCenterOffsetY - segmentBlockHeight / 2)
        let segmentKnobCenterY = PlayheadVisualState.subtitleTrackSliceKnobCenterY(segmentTopY: segmentTopY)
        let ovalHandleCenterY = waveformWidgetFrame.minY + TimelineWaveformPlayheadMetrics.waveformHandleCenterY(
            canvasHeight: waveformWidgetFrame.height,
            lineEndY: nil
        )
        let ovalHandleHeight = max(
            CGFloat(PlayheadVisualState.subtitleTrackHandleTouchTargetSize),
            TimelineWaveformPlayheadMetrics.waveformAreaHeight(
                canvasHeight: waveformWidgetFrame.height,
                lineEndY: nil
            )
        )
        let gripRestingCenterY = waveformWidgetFrame.minY + TimelineWaveformPlayheadMetrics.resolvedSliceGripCenterY(
            waveformWidgetHeight: waveformWidgetFrame.height,
            lineEndY: nil
        )
        return PlayheadInteractiveSliceLayout(
            ovalHandleCenterY: ovalHandleCenterY,
            ovalHandleTouchHeight: ovalHandleHeight,
            gripRestingCenterY: gripRestingCenterY,
            segmentTopY: segmentTopY,
            segmentKnobCenterY: segmentKnobCenterY
        )
    }

    private func playheadSliceTargets(
        playheadFrame: Int,
        fps: Double
    ) -> (slice: PlayheadSliceTarget?, silence: PlayheadSilenceTarget?)? {
        resolvePlayheadSliceTargets(
            timelineSubtitles: timelineSubtitles,
            playheadFrame: playheadFrame,
            fps: fps
        )
    }
}

private struct SubtitleEditorKeyboardOverlayModifier: ViewModifier {
    let ignoresKeyboard: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if ignoresKeyboard {
            content.ignoresSafeArea(.keyboard, edges: .bottom)
        } else {
            content
        }
    }
}

private struct EditorCanvasOutsideRectDismissShape: Shape {
    let excludedRect: CGRect

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRect(rect)
        path.addRect(excludedRect)
        return path
    }
}
