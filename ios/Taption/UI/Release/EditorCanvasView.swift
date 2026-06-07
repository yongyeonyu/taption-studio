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
    let editorCanvasActions: EditorCanvasActions
    let canUndoSubtitleEdit: Bool
    let onUndoSubtitleEdit: () -> Void
    let canRedoSubtitleEdit: Bool
    let onRedoSubtitleEdit: () -> Void
    let player: AVPlayer?
    let videoState: VideoPresentationState
    let waveformCache: WaveformLowResolutionCache
    let waveformLoadState: WaveformLoadState
    let waveformSpeechRegionLoadState: WaveformSpeechRegionLoadState
    let waveformSpeechRanges: [WaveformSpeechRange]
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
    let onExportLuma: () -> Void
    let onContinueSRTExportAdGate: () -> Void
    let onContinueSRTSaveAsAdGate: () -> Void
    let onCancelSRTExportAdGate: () -> Void
    let onContinueSubtitleVideoExportAdGate: () -> Void
    let onCancelSubtitleVideoExportAdGate: () -> Void
    let onCancelSubtitleVideoExport: () -> Void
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
    let onToggleAdminMode: () -> Void
    let temporaryWorkspaceUsage: TaptionTemporaryWorkspaceUsage
    let onRefreshTemporaryWorkspaceUsage: () -> Void
    let onClearTemporaryWorkspace: () -> Void
    let onOpenAdPrivacyOptions: () -> Void
    let onHelp: () -> Void
    let onExit: () -> Void
    @State var keyboardHeight: CGFloat = 0
    @State var isSubtitleEditorTextFocused = false
    @State var isTimelineSubtitleTextFocused = false
    @State var editingTimelineSubtitleID: UUID?
    @State var editingSubtitleEditorID: UUID?
    @State var timelineSelectionFocusToken: String?
    @State var timelineNavigationFocusFrame: Int?
    @State var subtitleEditorScrollFollowSource: SubtitleEditorScrollFollowSource = .none
    @State var timelineZoomState = TimelineZoomState()
    @State var timelineViewportState = TimelineViewportState()
    @State var pendingSubtitleSplitDraft: SubtitleSplitDraftState?
    @State var pendingSilencePlayheadAddDraft: SilencePlayheadAddDraftState?
    @State var pendingSubtitleMergeProposal: SubtitleSegmentMergeProposal?
    @State var pendingSubtitleSelectionAction: SubtitleSegmentSelectionActionState?
    @State var activeSubtitleSelectionMove: SubtitleSegmentSelectionActionState?
    @State var pendingVideoFrameJumpDraft: VideoFrameJumpDraftState?
    @State var pendingSubtitleTimeEditDraft: SubtitleTimeEditDraftState?
    @State var isSubtitleStylePopupPresented = false
    @State var isEditorSettingsPopupPresented = false
    @State var premiumFeaturePrompt: PremiumFeature?
    @State var isVoiceInputPanelPresented = false
    @State var voiceInputBoundaryStartFrame: Int?
    @State var isVideoInfoPopupPresented = false
    @State var isPlayheadMovementVisualActive = false
    @State var isPlayheadSliceDragActive = false
    @State var trackpadSliceVisualOffsetY: CGFloat = 0
    @State var activeEditorLayoutPreference: EditorWidgetLayoutPreference?
    @State var liveSubtitleStyleSettings: SubtitleStyleSettings?
    @State var didRequestForcedSubtitleSplitPopup = false
    @State var didRequestForcedSilencePlayheadAddPopup = false
    @State var didRequestForcedSubtitleMergePopup = false
    @State var didRequestForcedSegmentLongPressMergePopup = false
    @State var didRequestForcedSegmentSelectionPopup = false
    @State var didRequestForcedSubtitleStylePopup = false
    @State var didRequestForcedEditorSettingsPopup = false
    @State var didRequestForcedVoiceInputPanel = false
    @State var didRequestForcedVoiceInputSpeechPanel = false
    @State var didRequestForcedVoiceInputLiveVADPanel = false
    @State var didRequestForcedVideoFrameJumpPopup = false
    @State var didRequestForcedVideoInfoPopup = false
    @State var floatingKeyboardNavigationCenter: CGPoint?
    @StateObject var textInputNavigationController = EditorTextInputNavigationController()
    @Environment(\.appUILocalization) var appUILocalization

    var effectiveSubtitleStyleSettings: SubtitleStyleSettings {
        (liveSubtitleStyleSettings ?? subtitleStyleSettings).normalized
    }

    var displayedPremiumFeaturePrompt: PremiumFeature? {
        premiumFeaturePrompt ?? externalPremiumFeaturePrompt
    }

    var activeKeyboardNavigationMode: KeyboardNavigationOverlayMode? {
        guard keyboardHeight > 80 else {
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

    var effectiveKeyboardNavigationHeight: CGFloat {
        if keyboardHeight > 80 {
            return keyboardHeight
        }
        return KeyboardConfig.shared.forcedKeyboardNavigationOverlayMode == nil
            ? 0
            : KeyboardNavigationOverlayPolicy.simulatedKeyboardHeight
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

    var onMergeSubtitleSegments: (SubtitleSegmentMergeProposal) -> Void {
        editorCanvasActions.onMergeSubtitleSegments
    }

    var onOverwriteSubtitleMergeProposal: (SubtitleSegmentMergeProposal) -> Void {
        editorCanvasActions.onOverwriteSubtitleMergeProposal
    }

    var onDeleteSubtitleMergeProposal: (SubtitleSegmentMergeProposal) -> Void {
        editorCanvasActions.onDeleteSubtitleMergeProposal
    }

    var onMergeSubtitleSelection: (SubtitleSegmentSelectionActionState) -> Void {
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

    var onUpdateSubtitleSelectionMove: (SubtitleSegmentSelectionActionState, Int) -> Void {
        editorCanvasActions.onUpdateSubtitleSelectionMove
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

    var selectedVoiceInputPlaceholderID: UUID? {
        voiceInputPresentationState.selectedPendingPlaceholderID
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
            keyboardHeight: keyboardHeight
        )
    }

    var subtitleListAllowsActiveAutoScroll: Bool {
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

    var isPendingSliceDraftInteractionPresented: Bool {
        pendingSubtitleSplitDraft != nil || pendingSilencePlayheadAddDraft != nil
    }

    var effectiveEditorLayoutPreference: EditorWidgetLayoutPreference? {
        KeyboardConfig.shared.forcedEditorLayoutPreference ?? activeEditorLayoutPreference
    }

    var bottomMenuSelectionID: BottomMenuItemID? {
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

    var body: some View {
        GeometryReader { proxy in
            let chromeStyle = editorInterfaceSettings.palette
            let keyboardFocus = currentKeyboardFocusContext
            let topReservedHeight = homeBannerAdPresentation.isVisible
                ? EditorTopBannerLayout.reservedHeight(for: proxy.size)
                : proxy.safeAreaInsets.top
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
                } else if topReservedHeight > 0 {
                    Color.clear
                        .frame(height: topReservedHeight)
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
            }
            .overlay(alignment: .topLeading) {
                editorWidgetOverlay(
                    waveformWidgetFrame: waveformWidgetFrame,
                    subtitleSegmentsWidgetFrame: subtitleSegmentsWidgetFrame,
                    padLandscapeLayout: padLandscapeLayout,
                    topReservedHeight: topReservedHeight
                )
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
            .background(chromeStyle.appBackground)
            .animation(.easeOut(duration: 0.18), value: specs)
            .overlay {
                popupOverlays()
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
        .onChange(of: selectedSubtitleID) { _, newValue in
            requestForcedVoiceInputSpeechPanelIfNeeded()
            if voiceScriptState.isActive, let newValue {
                timelineSelectionFocusToken = "voice-script-select:\(newValue.uuidString):\(UUID().uuidString)"
            }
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
        .accessibilityElement(children: .contain)
        .accessibilityValue(editorAccessibilityValue)
        .accessibilityIdentifier("screen.editor")
    }

    private var editorAccessibilityValue: String {
        if overlappingSubtitleIDs.isEmpty {
            return "overlap 0"
        }
        return "overlap \(overlappingSubtitleIDs.count)"
    }
    #if false
    @ViewBuilder
    private func editorWidgetOverlay(
        waveformWidgetFrame: CGRect?,
        subtitleSegmentsWidgetFrame: CGRect?,
        padLandscapeLayout: EditorPadLandscapeLayout?,
        topReservedHeight: CGFloat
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
                    activeSubtitleText: activeSubtitleText,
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
                    },
                    requestSubtitleDelete: { segmentID in
                        requestSubtitleDelete(segmentID: segmentID)
                    },
                    onSliceDragOffsetChanged: { offset in
                        updateTrackpadSliceVisualOffset(offset)
                    },
                    onRequestFrameJump: requestVideoFrameJump
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .zIndex(80)
            }
            if let padLandscapeLayout {
                EditorLayoutSplitHandleLayer(
                    layout: padLandscapeLayout,
                    topReservedHeight: topReservedHeight,
                    onPreferenceChanged: { preference in
                        activeEditorLayoutPreference = preference
                    }
                )
            }
        }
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
                showsSpeakerIcon: featureAccessSnapshot.speakerSettings.isVisible,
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
            // .clipped() removed: blocks UIKit gesture delivery to volume slider
            .overlay {
                if isPendingSliceDraftInteractionPresented {
                    GeometryReader { geo in
                        EditorTapDismissOverlay(onDismiss: cancelPendingSliceDraftInteractions)
                            .frame(width: max(0, geo.size.width - 160))
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    }
                }
            }
        case .waveform:
            WaveformPanelView(
                cache: waveformCache,
                loadState: waveformLoadState,
                speechRanges: waveformSpeechRanges,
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
                },
                activeSubtitleText: activeSubtitleText
            )
            .overlay {
                if isPendingSliceDraftInteractionPresented {
                    EditorTapDismissOverlay(onDismiss: cancelPendingSliceDraftInteractions)
                }
            }
        case .subtitleSegments:
            let surfaceMode = internalBuildConfiguration?.productSurfaceMode ?? .release
            SubtitleSegmentsPanelView(
                subtitles: timelineSubtitles,
                videoState: videoState,
                timelineTotalFrames: timelineTotalFrames,
                isVideoLoaded: isVideoLoaded,
                isPremiumActive: isPremiumActive,
                isBetaMode: surfaceMode == .beta,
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
                trackpadSliceVisualOffsetY: trackpadSliceVisualOffsetY,
                voiceScriptState: voiceScriptState,
                speechRanges: waveformSpeechRanges,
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
                forceTrackpadPlayheadMovementMode: KeyboardConfig.shared.forcePlayheadMovementLock,
                onUserNavigationStarted: handleTimelineUserNavigationStarted,
                isVoiceInputPanelVisible: isVoiceInputPanelVisible,
                isVoiceInputBoundaryPanelVisible: isVoiceInputBoundaryPanelVisible,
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
            .padding(.bottom, isSubtitleEditorTextFocused ? keyboardHeight : 0)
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
                    switch VoiceInputMenuContextResolver.primaryToolbarButtonAction(
                        isPremiumActive: isPremiumActive,
                        isVoiceScriptModeActive: voiceScriptState.isActive,
                        hasActiveSpeechSession: voiceInputSpeechSessionState != nil,
                        hasActiveLiveVADSession: voiceInputLiveVADSessionState != nil,
                        isVoiceInputPanelPresented: isVoiceInputPanelPresented,
                        directTargetSegmentID: directVoiceInputTargetSegmentID
                    ) {
                    case .presentPremiumPrompt:
                        presentPremiumFeaturePrompt(.speechRecognition)
                    case .exitCurrentMode:
                        cancelVoiceInputPanels()
                        onStopVoiceScriptAuthoring()
                    case .startDirectInput(let targetSegmentID):
                        beginDirectVoiceInputMode(targetSegmentID: targetSegmentID)
                    case .noTarget:
                        break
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
                onExportLuma: {
                    cancelVoiceInputPanels()
                    onStopVoiceScriptAuthoring()
                    pendingSubtitleSelectionAction = nil
                    activeSubtitleSelectionMove = nil
                    guard isPremiumActive else {
                        presentPremiumFeaturePrompt(.lumaTools)
                        return
                    }
                    onExportLuma()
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

    func cancelSilencePlayheadAddPopup() {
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

    func requestSubtitleSplit(segmentID: UUID, splitFrame: Int) {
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
    #endif
}
