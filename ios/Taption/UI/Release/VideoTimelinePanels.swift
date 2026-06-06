import AVFoundation
import Combine
import SwiftUI
import QuartzCore
import UIKit

struct SubtitleSegmentsPanelView: View {
    fileprivate static let subtitlePlayheadLineEndY: CGFloat = 126

    let subtitles: [SubtitleSegment]
    let videoState: VideoPresentationState
    let timelineTotalFrames: Int
    let isVideoLoaded: Bool
    let isPremiumActive: Bool
    let isBetaMode: Bool
    let activeSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let overlappingSubtitleIDs: Set<UUID>
    let unsavedSubtitleChanges: SubtitleUnsavedChangeSet
    let selectionFocusToken: String?
    let navigationFocusFrame: Int?
    let isPlaying: Bool
    let isSelectedSubtitleLoopPlaybackActive: Bool
    let editingSubtitleID: UUID?
    let splitPreview: SubtitleSegmentSplitPreview?
    let subtitleSplitDraft: SubtitleSplitDraftState?
    let silencePlayheadAddDraft: SilencePlayheadAddDraftState?
    let subtitleMergeProposal: SubtitleSegmentMergeProposal?
    let subtitleSelectionActionState: SubtitleSegmentSelectionActionState?
    let subtitleSelectionMoveState: SubtitleSegmentSelectionActionState?
    let playheadVisualState: PlayheadVisualState
    let showsPlayheadLine: Bool
    let trackpadSliceVisualOffsetY: CGFloat
    let voiceScriptState: VoiceScriptAuthoringState
    let speechRanges: [WaveformSpeechRange]
    @Binding var zoomState: TimelineZoomState
    @Binding var viewportState: TimelineViewportState
    let onTouchSelectSubtitleSegment: (UUID) -> Void
    let onSelectSubtitleSegment: (UUID, Int?) -> Void
    let onAddSubtitleFromSilenceSegment: (SubtitleSegment) -> Void
    let onRequestSilencePlayheadAdd: (SubtitleSegment, Int) -> Void
    let keyboardNavigationController: EditorTextInputNavigationController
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
    let onConfirmSubtitleMerge: () -> Void
    let onConfirmSubtitleOverwrite: () -> Void
    let onConfirmDeleteSubtitleMergeProposal: () -> Void
    let onCancelSubtitleSelectionAction: () -> Void
    let onConfirmSubtitleSelectionMerge: () -> Void
    let onConfirmSubtitleSelectionOverwrite: () -> Void
    let onConfirmDeleteSubtitleSelection: () -> Void
    let onRequestSubtitleSelectionActionFromDrag: (SubtitleSegmentSelectionActionState) -> Void
    let onBeginSubtitleBoundaryDrag: (UUID, SubtitleBoundaryEdge, SubtitleBoundaryDragBehavior) -> Void
    let onFinishSubtitleBoundaryDrag: (UUID, SubtitleBoundaryEdge, SubtitleBoundaryDragBehavior, Int) -> Void
    let onCancelSubtitleBoundaryDrag: () -> Void
    let onRequestSubtitleMergeProposal: (SubtitleSegmentMergeProposal) -> Void
    let onCancelSubtitleSelectionMove: () -> Void
    let onBeginSubtitleSelectionMove: (SubtitleSegmentSelectionActionState) -> Void
    let onUpdateSubtitleSelectionMove: (SubtitleSegmentSelectionActionState, Int) -> Void
    let onFinishSubtitleSelectionMove: (SubtitleSegmentSelectionActionState, Int) -> Void
    let onBeginSubtitleSegmentMove: (UUID) -> Void
    let onFinishSubtitleSegmentMove: (UUID, Int) -> Void
    let onAssignNextSpeaker: (UUID) -> Void
    let onScrubToFrame: (Int, Bool) -> Void
    let onTogglePlayback: () -> Void
    let onToggleSelectedSubtitleLoopPlayback: () -> Void
    let onSelectPreviousVoiceScriptSegment: () -> Void
    let onSelectNextVoiceScriptSegment: () -> Void
    let onRestartVoiceScriptRecording: () -> Void
    let onToggleVoiceScriptRecording: () -> Void
    let onFocusViewportCenterFrame: (Int, Bool) -> Void
    let onTrackpadTouchShouldDismissEditing: () -> Bool
    let onTrackpadDoubleTap: () -> Void
    let onTrackpadTwoFingerSliceTriggered: () -> Void
    let onTrackpadTwoFingerSliceVisualOffsetChanged: (CGFloat) -> Void
    let onTrackpadPlayheadScrubToFrame: (Int, Bool) -> Void
    let onTrackpadPlayheadMovementModeChanged: (Bool) -> Void
    let forceTrackpadPlayheadMovementMode: Bool
    let onUserNavigationStarted: () -> Void
    let isVoiceInputPanelVisible: Bool
    let isVoiceInputBoundaryPanelVisible: Bool
    let voiceInputBoundaryDraft: VoiceInputBoundaryDraftState
    let voiceInputMenuState: VoiceInputMenuState
    let voiceInputLiveVADSessionState: VoiceInputLiveVADSessionState?
    let voiceInputSpeechSessionState: VoiceSegmentSpeechInputSessionState?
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
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        BorderPanel(title: AppUIStrings.subtitleSegmentsPanelTitle, showsTitle: false) {
            GeometryReader { proxy in
                let segmentBlockHeight = EditorTextScaleMetrics.timelineSegmentBlockHeight(for: editorInterfaceSettings)
                let isPlaybackWidgetAtTop = editorInterfaceSettings.playbackWidgetPosition == .topOfTouchpad
                let metrics = SubtitleSegmentsPanelLayoutMetrics.resolve(
                    for: proxy.size.height,
                    trackHeightOverride: segmentBlockHeight + 6,
                    isPlaybackWidgetAtTop: isPlaybackWidgetAtTop
                )
                VStack(spacing: 0) {
                    SubtitleFrameTrackView(
                        subtitles: subtitles,
                        videoState: videoState,
                        totalFrames: timelineTotalFrames,
                        activeSubtitleID: activeSubtitleID,
                        selectedSubtitleID: selectedSubtitleID,
                        baseOverlappingSubtitleIDs: overlappingSubtitleIDs,
                        unsavedSubtitleChanges: unsavedSubtitleChanges,
                        selectionFocusToken: selectionFocusToken,
                        navigationFocusFrame: navigationFocusFrame,
                        isPlaying: isPlaying,
                        editingSubtitleID: editingSubtitleID,
                        splitPreview: splitPreview,
                        silencePlayheadAddDraft: silencePlayheadAddDraft,
                        subtitleMergeProposal: subtitleMergeProposal,
                        subtitleSelectionActionState: subtitleSelectionActionState,
                        subtitleSelectionMoveState: subtitleSelectionMoveState,
                        playheadVisualState: playheadVisualState,
                        showsPlayheadLine: showsPlayheadLine,
                        trackpadSliceVisualOffsetY: trackpadSliceVisualOffsetY,
                        interactionState: touchWidgetPopupInteractionState,
                        trackHeight: metrics.trackHeight,
                        zoomState: $zoomState,
                        viewportState: $viewportState,
                        onTouchSelectSubtitleSegment: onTouchSelectSubtitleSegment,
                        onSelectSubtitleSegment: onSelectSubtitleSegment,
                        onAddSubtitleFromSilenceSegment: onAddSubtitleFromSilenceSegment,
                        onRequestSilencePlayheadAdd: onRequestSilencePlayheadAdd,
                        keyboardNavigationController: keyboardNavigationController,
                        onBeginSubtitleTextEditing: onBeginSubtitleTextEditing,
                        onEditSubtitleText: onEditSubtitleText,
                        onTimelineTextFocusChanged: onTimelineTextFocusChanged,
                        onRequestSubtitleSplit: onRequestSubtitleSplit,
                        onCancelSilencePlayheadAdd: onCancelSilencePlayheadAdd,
                        onConfirmSilencePlayheadAdd: onConfirmSilencePlayheadAdd,
                        onBeginSubtitleBoundaryDrag: onBeginSubtitleBoundaryDrag,
                        onFinishSubtitleBoundaryDrag: onFinishSubtitleBoundaryDrag,
                        onCancelSubtitleBoundaryDrag: onCancelSubtitleBoundaryDrag,
                        onRequestSubtitleMergeProposal: onRequestSubtitleMergeProposal,
                        onCancelSubtitleSelectionMove: onCancelSubtitleSelectionMove,
                        onCancelSubtitleSelectionAction: onCancelSubtitleSelectionAction,
                        onBeginSubtitleSelectionMove: onBeginSubtitleSelectionMove,
                        onUpdateSubtitleSelectionMove: onUpdateSubtitleSelectionMove,
                        onFinishSubtitleSelectionMove: onFinishSubtitleSelectionMove,
                        onBeginSubtitleSegmentMove: onBeginSubtitleSegmentMove,
                        onFinishSubtitleSegmentMove: onFinishSubtitleSegmentMove,
                        onAssignNextSpeaker: onAssignNextSpeaker,
                        onRequestSubtitleSelectionActionFromDrag: onRequestSubtitleSelectionActionFromDrag,
                        speechRanges: speechRanges,
                        onUserNavigationStarted: onUserNavigationStarted
                    )
                    .frame(height: metrics.trackHeight)
                    .overlay {
                        if subtitleSplitDraft != nil {
                            EditorTapDismissOverlay(onDismiss: onCancelSubtitleSplit)
                        }
                    }

                    SubtitleGlobalCanvasView(
                        subtitles: subtitles,
                        overlappingSubtitleIDs: overlappingSubtitleIDs,
                        videoState: videoState,
                        totalFrames: timelineTotalFrames,
                        navigationFocusFrame: navigationFocusFrame,
                        zoomState: zoomState,
                        viewportState: $viewportState,
                        followsPlaybackCentered: isPlaying,
                        onUserNavigationStarted: onUserNavigationStarted,
                        onScrubFrame: onScrubToFrame
                    )
                    .frame(height: metrics.globalCanvasHeight)
                    .overlay {
                        if isSliceDraftPresented {
                            EditorTapDismissOverlay(onDismiss: cancelPendingSliceDraft)
                        }
                    }
                    .overlay(alignment: .topLeading) {
                        AccessibilitySentinel(
                            label: "Global canvas",
                            value: overlappingSubtitleIDs.isEmpty ? "overlap 0" : "overlap \(overlappingSubtitleIDs.count)",
                            identifier: "panel.global_canvas"
                        )
                    }



                    touchWidgetArea(
                        trackpadHeight: metrics.trackpadHeight,
                        totalWidth: proxy.size.width,
                        isVoiceInputPanelVisible: isVoiceInputPanelVisible,
                        isVoiceInputBoundaryPanelVisible: isVoiceInputBoundaryPanelVisible,
                        voiceInputBoundaryDraft: voiceInputBoundaryDraft,
                        voiceInputMenuState: voiceInputMenuState,
                        voiceInputLiveVADSessionState: voiceInputLiveVADSessionState,
                        voiceInputSpeechSessionState: voiceInputSpeechSessionState,
                        onOpenVideoFromVoicePanel: onOpenVideoFromVoicePanel,
                        onMarkVoiceInputBoundaryStart: onMarkVoiceInputBoundaryStart,
                        onStartVoiceInputLiveVADPanel: onStartVoiceInputLiveVADPanel,
                        onStartVoiceInputLiveVADCapture: onStartVoiceInputLiveVADCapture,
                        onStopVoiceInputLiveVADCapture: onStopVoiceInputLiveVADCapture,
                        onStartVoiceScriptAuthoringFromPanel: onStartVoiceScriptAuthoringFromPanel,
                        onCreateTemporaryVoiceInputSegment: onCreateTemporaryVoiceInputSegment,
                        onStartVoiceInputSpeechSession: onStartVoiceInputSpeechSession,
                        onStopVoiceInputSpeechSession: onStopVoiceInputSpeechSession,
                        onCancelVoiceInputPanels: onCancelVoiceInputPanels
                    )
                }
            }
        }
        .overlay(alignment: .top) {
            // 삭제 금지: 자막 세그먼트 바로 위에 보이는 불필요한 상단 실선을 가린다.
            Rectangle()
                .fill(editorInterfaceSettings.palette.panelBackground)
                .frame(height: 1)
        }
        .overlay(alignment: .topLeading) {
            AccessibilitySentinel(
                label: AppUIStrings.subtitleSegmentsPanelTitle,
                value: TimelinePlayerSync.accessibilityValue(for: videoState),
                identifier: "panel.subtitle_track"
            )
        }
        .overlay(alignment: .bottom) {
            // 삭제 금지: 터치 위젯 상단 형광선과 겹쳐 보이는 회색 이중선 제거.
            // 자막 세그먼트 패널 하단 테두리는 가리고, 터치 위젯 상단 라인만 남긴다.
            Rectangle()
                .fill(editorInterfaceSettings.palette.panelBackground)
                .frame(height: 1)
        }
    }

    private var touchWidgetPopupInteractionState: TouchWidgetPopupInteractionState {
        isTouchWidgetPopupPresented ? .popupPresented : .idle
    }

    private var isTouchWidgetPopupPresented: Bool {
        subtitleSplitDraft != nil
            || silencePlayheadAddDraft != nil
            || subtitleMergeProposal != nil
            || subtitleSelectionActionState != nil
    }

    private var isSliceDraftPresented: Bool {
        subtitleSplitDraft != nil || silencePlayheadAddDraft != nil
    }

    private func segmentToolButtons(viewportWidth: CGFloat) -> some View {
        HStack(spacing: 10) {
            SegmentToolButton(
                systemName: "plus",
                accessibilityID: "button.trackpad.zoom_in",
                accessibilityLabel: "Zoom subtitle segments in"
            ) {
                updateZoom(viewportWidth: viewportWidth, tool: "zoom_in") {
                    zoomState.zoomIn()
                }
            }
            SegmentToolButton(
                systemName: "minus",
                accessibilityID: "button.trackpad.zoom_out",
                accessibilityLabel: "Zoom subtitle segments out"
            ) {
                updateZoom(viewportWidth: viewportWidth, tool: "zoom_out") {
                    zoomState.zoomOut()
                }
            }
            SegmentToolButton(
                systemName: "triangle",
                accessibilityID: "button.trackpad.one_frame_scale",
                accessibilityLabel: "Show 8 seconds zoom scale",
                iconAccentColor: zoomToolIconColor(for: .oneFrameScale)
            ) {
                updateZoom(viewportWidth: viewportWidth, tool: "one_frame_scale", forceCenterPlayhead: true) {
                    let totalDuration = videoState.duration > 0
                        ? videoState.duration
                        : Double(timelineTotalFrames) / videoState.normalizedFPS
                    zoomState.setVisibleDuration(seconds: 8, totalDuration: totalDuration)
                }
            }
            ZStack {
                SegmentToolButton(
                    systemName: "rectangle",
                    accessibilityID: "button.trackpad.fit_timeline",
                    accessibilityLabel: "Fit timeline",
                    size: 32.2,
                    iconSizeOverride: 24,
                    fontWeightOverride: .light
                ) {
                    onUserNavigationStarted()
                    zoomState.fitToView()
                    viewportState.resetToFit()
                    logTrackpadToolInteraction("fit_timeline")
                }

                let percent: Int = {
                    let minScale = TimelineZoomState.fitScale
                    let maxScale = TimelineZoomState.maximumScale
                    let currentScale = max(minScale, min(maxScale, zoomState.scale))
                    let logMin = log(minScale)
                    let logMax = log(maxScale)
                    let logCurrent = log(currentScale)
                    let progress = logMax > logMin ? (logCurrent - logMin) / (logMax - logMin) : 0.0
                    return Int((progress * 100).rounded())
                }()

                Text("\(percent)%")
                    .font(.system(size: 8, weight: .heavy, design: .monospaced))
                    .foregroundStyle(
                        editorInterfaceSettings.whiteModeEnabled
                            ? editorInterfaceSettings.palette.accentPrimary
                            : Color(red: 0.0, green: 200.0 / 255.0, blue: 1.0)
                    )
                    .allowsHitTesting(false)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("toolbar.trackpad.zoom")
    }

    private func zoomToolIconColor(for tool: TrackpadZoomToolGlyphColorPolicy.Tool) -> Color? {
        guard let rgb = TrackpadZoomToolGlyphColorPolicy.glyphRGB(for: tool) else { return nil }
        return Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }

    private func updateZoom(
        viewportWidth: CGFloat,
        tool: String,
        forceCenterPlayhead: Bool = false,
        update: () -> Void
    ) {
        onUserNavigationStarted()
        let oldViewport = TimelineViewportLayout.make(
            viewportWidth: viewportWidth,
            currentFrame: videoState.currentFrame,
            totalFrames: timelineTotalFrames,
            zoomState: zoomState,
            viewportState: viewportState,
            followsPlaybackCentered: false
        )
        update()
        alignViewportToPlayhead(
            viewportWidth: viewportWidth,
            oldContentWidth: oldViewport.contentWidth,
            oldPlayheadContentX: oldViewport.playheadContentX,
            oldPlayheadScreenX: oldViewport.playheadScreenX,
            forceCenterPlayhead: forceCenterPlayhead
        )
        logTrackpadToolInteraction(tool)
    }

    private func touchWidgetArea(
        trackpadHeight: CGFloat,
        totalWidth: CGFloat,
        isVoiceInputPanelVisible: Bool,
        isVoiceInputBoundaryPanelVisible: Bool,
        voiceInputBoundaryDraft: VoiceInputBoundaryDraftState,
        voiceInputMenuState: VoiceInputMenuState,
        voiceInputLiveVADSessionState: VoiceInputLiveVADSessionState?,
        voiceInputSpeechSessionState: VoiceSegmentSpeechInputSessionState?,
        onOpenVideoFromVoicePanel: @escaping () -> Void,
        onMarkVoiceInputBoundaryStart: @escaping () -> Void,
        onStartVoiceInputLiveVADPanel: @escaping () -> Void,
        onStartVoiceInputLiveVADCapture: @escaping () -> Void,
        onStopVoiceInputLiveVADCapture: @escaping () -> Void,
        onStartVoiceScriptAuthoringFromPanel: @escaping () -> Void,
        onCreateTemporaryVoiceInputSegment: @escaping () -> Void,
        onStartVoiceInputSpeechSession: @escaping () -> Void,
        onStopVoiceInputSpeechSession: @escaping () -> Void,
        onCancelVoiceInputPanels: @escaping () -> Void
    ) -> some View {
        let layout = TimelineTrackpadSurfaceLayout(
            totalSize: CGSize(width: totalWidth, height: trackpadHeight)
        )
        let isPlaybackWidgetAtTop = editorInterfaceSettings.playbackWidgetPosition == .topOfTouchpad
        let bottomBorderExtension = TimelineTrackpadSurfaceLayout.bottomBorderExtension(
            isPlaybackWidgetAtTop: isPlaybackWidgetAtTop
        )
        let voiceSurfaceState = TimelineTrackpadVoiceSurfaceState.resolve(
            voiceScriptIsActive: voiceScriptState.isActive,
            hasVoiceScriptRecordingSegment: voiceScriptState.recordingSegmentID != nil,
            speechSessionPhase: voiceInputSpeechSessionState?.phase,
            hasVoiceSpeechSession: voiceInputSpeechSessionState != nil,
            isVoiceInputPanelVisible: isVoiceInputPanelVisible,
            isTouchWidgetPopupPresented: isTouchWidgetPopupPresented,
        )
        let speechPanelWidth = TimelineTrackpadControlColumnPolicy.speechPanelWidth(
            specialAreaWidth: layout.specialAreaFrame.width,
            mainTrackpadWidth: layout.mainTrackpadSize.width
        )
        let showsControlColumnOnLeft = TimelineTrackpadControlColumnPolicy.showsControlColumnOnLeft(
            toolColumnSide: editorInterfaceSettings.trackpadToolColumnSide
        )

        let trackpadMainArea = ZStack(alignment: .topTrailing) {
            TimelineTrackpadView(
                videoState: videoState,
                totalFrames: timelineTotalFrames,
                followsPlaybackCentered: isPlaying,
                viewportWidthOverride: totalWidth,
                showsBorder: false,
                zoomState: $zoomState,
                viewportState: $viewportState,
                interactionState: touchWidgetPopupInteractionState,
                forcePlayheadMovementMode: forceTrackpadPlayheadMovementMode,
                onTouchShouldDismissEditing: onTrackpadTouchShouldDismissEditing,
                onTrackpadFocusFrameChanged: onFocusViewportCenterFrame,
                onTrackpadDoubleTap: onTrackpadDoubleTap,
                onTwoFingerSliceTriggered: onTrackpadTwoFingerSliceTriggered,
                onTwoFingerSliceVisualOffsetChanged: onTrackpadTwoFingerSliceVisualOffsetChanged,
                onPlayheadDragFrame: onTrackpadPlayheadScrubToFrame,
                onPlayheadMovementModeChanged: onTrackpadPlayheadMovementModeChanged,
                onUserNavigationStarted: onUserNavigationStarted
            )

            if voiceSurfaceState.showsSpeechPanel, let voiceInputSpeechSessionState {
                // CORE UX: keep the special touch column visible and move the voice menu
                // left into the main touch widget area. 삭제 금지 - voice panel must not
                // replace the special button column again.
                VoiceInputSpeechPanelView(
                    session: voiceInputSpeechSessionState,
                    onStartListening: onStartVoiceInputSpeechSession,
                    onConfirm: onConfirmVoiceInputSpeechSession,
                    layoutStyle: .touchWidgetCompact
                )
                .frame(
                    width: speechPanelWidth,
                    height: max(1, trackpadHeight - 2),
                    alignment: .topLeading
                )
                .clipped()
                .padding(.vertical, 1)
                .padding(.trailing, 4)
            }
        }
        .frame(width: layout.mainTrackpadSize.width, height: trackpadHeight)

        let trackpadZoomToolbar = segmentToolButtons(viewportWidth: totalWidth)
            .frame(width: layout.zoomToolbarFrame.width, alignment: .trailing)
            .allowsHitTesting(!isTouchWidgetPopupPresented)
        let trackpadSpecialArea =
            ZStack(alignment: .topLeading) {
                TrackpadSpecialTouchAreaView(
                    isVideoLoaded: isVideoLoaded,
                    isPlaying: isPlaying,
                    isSelectedSubtitleLoopPlaybackActive: isSelectedSubtitleLoopPlaybackActive,
                    isBetaMode: isBetaMode,
                    mode: voiceSurfaceState.specialMode,
                    showsRecordPremiumBadge: !isPremiumActive,
                    isEnabled: voiceSurfaceState.specialAreaRemainsEnabled,
                    onTogglePlayback: togglePlaybackFromSpecialArea,
                    onToggleSelectedSubtitleLoopPlayback: toggleSelectedSubtitleLoopPlaybackFromSpecialArea,
                    onScriptPrevious: {
                        onSelectPreviousVoiceScriptSegment()
                        logTrackpadSpecialAction("script_previous")
                    },
                    onScriptNext: {
                        onSelectNextVoiceScriptSegment()
                        logTrackpadSpecialAction("script_next")
                    },
                    onScriptRestart: {
                        onRestartVoiceScriptRecording()
                        logTrackpadSpecialAction("script_restart")
                    },
                    onScriptRecordToggle: {
                        onToggleVoiceScriptRecording()
                        logTrackpadSpecialAction("script_record_toggle")
                    }
                )
                /*
                 Legacy voice popup routes disabled for now.
                 Keep these branches for later restoration, but do not run them.
                 if let voiceInputLiveVADSessionState {
                     VoiceInputLiveVADPanelView(...)
                 } else {
                     VoiceInputBoundaryPanelView(...)
                 }
                 */
            }
            .frame(width: layout.specialAreaFrame.width, height: layout.specialAreaFrame.height)

        let trackpadControlColumn = VStack(alignment: .trailing, spacing: TimelineTrackpadSurfaceLayout.controlColumnSpacing) {
            trackpadZoomToolbar
            trackpadSpecialArea
            Spacer(minLength: 0)
        }
        .padding(.top, TimelineTrackpadSurfaceLayout.controlColumnTopInset)
        .frame(width: layout.controlColumnFrame.width, height: trackpadHeight, alignment: .top)
        .background(editorInterfaceSettings.palette.touchWidgetBase)

        return ZStack(alignment: .topLeading) {
            HStack(spacing: 0) {
                if showsControlColumnOnLeft {
                    trackpadControlColumn
                    trackpadMainArea
                } else {
                    trackpadMainArea
                    trackpadControlColumn
                }
            }

            if TouchWidgetDraftDismissPolicy.showsSilenceDraftDismissOverlay(
                hasSilencePlayheadAddDraft: silencePlayheadAddDraft != nil
            ) {
                EditorTapDismissOverlay(onDismiss: onCancelSilencePlayheadAdd)
            }

            TouchWidgetEditPopupLayer(
                subtitleSplitDraft: subtitleSplitDraft,
                subtitleMergeProposal: subtitleMergeProposal,
                subtitleSelectionActionState: subtitleSelectionActionState,
                onCancelSubtitleSplit: onCancelSubtitleSplit,
                onSubtitleSplitCursorChanged: onSubtitleSplitCursorChanged,
                onConfirmSubtitleSplit: onConfirmSubtitleSplit,
                onCancelSubtitleMergeProposal: onCancelSubtitleMergeProposal,
                onConfirmSubtitleMerge: onConfirmSubtitleMerge,
                onConfirmSubtitleOverwrite: onConfirmSubtitleOverwrite,
                onConfirmDeleteSubtitleMergeProposal: onConfirmDeleteSubtitleMergeProposal,
                onCancelSubtitleSelectionAction: onCancelSubtitleSelectionAction,
                onConfirmSubtitleSelectionMerge: onConfirmSubtitleSelectionMerge,
                onConfirmSubtitleSelectionOverwrite: onConfirmSubtitleSelectionOverwrite,
                onConfirmDeleteSubtitleSelection: onConfirmDeleteSubtitleSelection
            )
        }
        .frame(height: trackpadHeight)
        .overlay(alignment: .topLeading) {
            Rectangle()
                .strokeBorder(editorInterfaceSettings.palette.touchWidgetBorder, lineWidth: 1)
                .frame(width: totalWidth, height: trackpadHeight - 1)
                .allowsHitTesting(false)
        }
    }

    private func cancelPendingSliceDraft() {
        switch TouchWidgetDraftDismissPolicy.dismissTarget(
            hasSilencePlayheadAddDraft: silencePlayheadAddDraft != nil,
            hasSubtitleSplitDraft: subtitleSplitDraft != nil
        ) {
        case .silenceDraft:
            onCancelSilencePlayheadAdd()
        case .subtitleSplitDraft:
            onCancelSubtitleSplit()
        case .none:
            break
        }
    }

    private func alignViewportToPlayhead(
        viewportWidth: CGFloat,
        oldContentWidth: CGFloat,
        oldPlayheadContentX: CGFloat,
        oldPlayheadScreenX: CGFloat,
        forceCenterPlayhead: Bool = false
    ) {
        guard !zoomState.isFitToView else {
            viewportState.resetToFit()
            return
        }

        let targetScreenX: CGFloat
        if forceCenterPlayhead {
            targetScreenX = viewportWidth / 2
        } else {
            let minScale = TimelineZoomState.fitScale
            let maxScale = TimelineZoomState.maximumScale
            let currentScale = max(minScale, min(maxScale, zoomState.scale))
            let logMin = log(minScale)
            let logMax = log(maxScale)
            let logCurrent = log(currentScale)
            let t = logMax > logMin ? (logCurrent - logMin) / (logMax - logMin) : 0.0

            let total = max(1, timelineTotalFrames)
            let current = max(0, min(total, videoState.currentFrame))
            let fitPlayheadScreenX = viewportWidth * CGFloat(Double(current) / Double(total))
            let centerPlayheadScreenX = viewportWidth / 2

            targetScreenX = fitPlayheadScreenX + CGFloat(t) * (centerPlayheadScreenX - fitPlayheadScreenX)
        }

        viewportState.centerOnScaledContentX(
            viewportWidth: viewportWidth,
            oldContentWidth: oldContentWidth,
            newContentWidth: zoomState.contentWidth(fitting: viewportWidth),
            contentX: oldPlayheadContentX,
            contentScreenX: targetScreenX
        )
    }

    private func logTrackpadToolInteraction(_ tool: String) {
        AutomationLogger.shared.log(
            "trackpad_zoom_tool_used",
            fields: [
                "tool": .string(tool),
                "scale": .double(zoomState.scale),
                "fit_to_view": .bool(zoomState.isFitToView),
                "status": .string("ok")
            ]
        )
    }

    private func togglePlaybackFromSpecialArea() {
        let action = isPlaying ? "pause" : "play"
        onTogglePlayback()
        logTrackpadSpecialAction(action)
    }

    private func toggleSelectedSubtitleLoopPlaybackFromSpecialArea() {
        onToggleSelectedSubtitleLoopPlayback()
        logTrackpadSpecialAction(
            isSelectedSubtitleLoopPlaybackActive
                ? "segment_loop_stop"
                : "segment_loop_start"
        )
    }

    private func logTrackpadSpecialAction(_ action: String) {
        let control = action.hasPrefix("script_") ? "script_controls" : "playback_toggle"
        AutomationLogger.shared.log(
            "trackpad_special_action_used",
            fields: [
                "action": .string(action),
                "control": .string(control),
                "status": .string("ok")
            ]
        )
    }
}


struct SubtitleSegmentsPanelLayoutMetrics: Equatable {
    static let trackpadToolTopInset: CGFloat = 5

    let trackHeight: CGFloat
    let globalCanvasHeight: CGFloat
    let trackpadHeight: CGFloat

    static func resolve(
        for height: CGFloat,
        trackHeightOverride: CGFloat? = nil,
        isPlaybackWidgetAtTop: Bool = false
    ) -> SubtitleSegmentsPanelLayoutMetrics {
        let panelHeight = height
        let desiredGlobalHeight = min(44, max(30, panelHeight * 0.10))
        let trackHeight = trackHeightOverride ?? min(max(82, panelHeight * 0.25), max(1, panelHeight - desiredGlobalHeight))
        let globalCanvasHeight = min(desiredGlobalHeight, max(1, panelHeight - trackHeight))
        let trackpadHeight = max(0, panelHeight - trackHeight - globalCanvasHeight)

        return SubtitleSegmentsPanelLayoutMetrics(
            trackHeight: trackHeight,
            globalCanvasHeight: globalCanvasHeight,
            trackpadHeight: trackpadHeight
        )
    }
}

struct AccessibilitySentinel: View {
    let label: String
    var value: String?
    let identifier: String

    var body: some View {
        Text(label)
            .font(.system(size: 1, weight: .regular))
            .foregroundStyle(Color.white.opacity(0.01))
            .lineLimit(1)
            .frame(width: 1, height: 1)
            .clipped()
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue(value ?? "")
            .accessibilityIdentifier(identifier)
    }
}

struct TimelineRulerView: View {
    private struct SecondMarkRenderData: Identifiable {
        let second: Int
        let frame: Int
        let x: CGFloat
        let showsLabel: Bool

        var id: Int { second }
    }

    let videoState: VideoPresentationState
    let totalFrames: Int
    let layout: TimelineViewportLayout
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        GeometryReader { proxy in
            let totalFrames = max(totalFrames, 1)
            let fps = videoState.normalizedFPS
            let width = max(proxy.size.width, 1)
            let visibleFrameRange = layout.visibleFrameRange(totalFrames: totalFrames)
            let startFrame = FrameClockSync.clampedFrame(visibleFrameRange.lowerBound, totalFrames: totalFrames)
            let endFrame = max(startFrame + 1, FrameClockSync.clampedFrame(visibleFrameRange.upperBound, totalFrames: totalFrames))
            let rulerRange = startFrame...endFrame
            let frameTickFrames = TimelineRulerTickPolicy.frameTickFrames(
                visibleFrameRange: rulerRange,
                totalFrames: totalFrames,
                fps: fps,
                width: width
            )
            let secondMarks = TimelineRulerTickPolicy.secondMarks(
                visibleFrameRange: rulerRange,
                fps: fps,
                width: width
            )
            let labelSecondStep = TimelineRulerTickPolicy.labelSecondStep(
                visibleFrameRange: rulerRange,
                fps: fps,
                width: width
            )
            let firstVisibleSecond = secondMarks.first ?? 0
            let lastVisibleSecond = secondMarks.last ?? firstVisibleSecond
            let frameTickPixelPositions: [CGFloat] = {
                let pixels = uniquePixelPositions(
                    for: frameTickFrames,
                    totalFrames: totalFrames,
                    visibleStartFrame: startFrame,
                    visibleEndFrame: endFrame,
                    width: width
                )
                return pixels.isEmpty ? [0, width] : pixels
            }()
            let secondMarkRenderData: [SecondMarkRenderData] = secondMarks.map { second in
                let frame = TimelineRulerTickPolicy.secondMarkFrame(
                    second: second,
                    fps: fps,
                    totalFrames: totalFrames
                )
                let x = clampedViewportX(
                    frame: frame,
                    totalFrames: totalFrames,
                    visibleStartFrame: startFrame,
                    visibleEndFrame: endFrame,
                    width: width
                )
                return SecondMarkRenderData(
                    second: second,
                    frame: frame,
                    x: x,
                    showsLabel: TimelineRulerTickPolicy.shouldShowSecondLabel(
                        second: second,
                        firstVisibleSecond: firstVisibleSecond,
                        lastVisibleSecond: lastVisibleSecond,
                        labelStep: labelSecondStep
                    )
                )
            }
            let labelCandidates = secondMarkRenderData
                .filter(\.showsLabel)
                .map { TimelineRulerTickPolicy.SecondLabelCandidate(second: $0.second, x: $0.x) }
            let resolvedSecondLabels = TimelineRulerTickPolicy.resolvedSecondLabels(
                candidates: labelCandidates
            )
            let secondTickPixelPositions: [CGFloat] = {
                let pixels = uniquePixelPositions(
                    forXValues: secondMarkRenderData.map(\.x),
                    width: width
                )
                return pixels.isEmpty ? [0, width] : pixels
            }()
            ZStack(alignment: .topLeading) {
                Rectangle().fill(editorInterfaceSettings.palette.panelBackground)
                Canvas(rendersAsynchronously: true) { context, size in
                    var frameTickPath = Path()
                    for x in frameTickPixelPositions {
                        frameTickPath.move(to: CGPoint(x: x, y: 33))
                        frameTickPath.addLine(to: CGPoint(x: x, y: 43))
                    }
                    context.stroke(
                        frameTickPath,
                        with: .color(editorInterfaceSettings.palette.mutedText.opacity(0.76)),
                        lineWidth: 1
                    )

                    var secondTickPath = Path()
                    for x in secondTickPixelPositions {
                        secondTickPath.move(to: CGPoint(x: x, y: 18.5))
                        secondTickPath.addLine(to: CGPoint(x: x, y: 43.5))
                    }
                    context.stroke(
                        secondTickPath,
                        with: .color(editorInterfaceSettings.palette.primaryText.opacity(0.92)),
                        lineWidth: 1
                    )
                }
                .allowsHitTesting(false)

                ForEach(secondMarkRenderData) { mark in
                    if resolvedSecondLabels.contains(mark.second) {
                        Text(FrameClockSync.clockText(frame: mark.frame, fps: fps))
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText.opacity(0.94))
                            .fixedSize()
                            .position(x: max(22, min(width - 22, mark.x)), y: 12)
                    }
                }
            }
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(editorInterfaceSettings.palette.divider.opacity(0.72))
                    .frame(height: 1)
            }
            .coordinateSpace(name: TimelineBoundaryDragCoordinateSpace.name)
        }
    }

    private func uniquePixelPositions(
        for frames: [Int],
        totalFrames: Int,
        visibleStartFrame: Int,
        visibleEndFrame: Int,
        width: CGFloat
    ) -> [CGFloat] {
        // `frameTickFrames` / `secondMarks` are ascending, so we can de-dupe
        // adjacent rounded pixels without a Set/sort pass.
        var pixels: [CGFloat] = []
        pixels.reserveCapacity(frames.count)
        var lastPixel: Int?
        let minPixel = -1
        let maxPixel = Int(width.rounded(.up)) + 1

        for frame in frames {
            let x = resolvedViewportX(
                frame: frame,
                totalFrames: totalFrames,
                visibleStartFrame: visibleStartFrame,
                visibleEndFrame: visibleEndFrame,
                width: width
            )
            guard x.isFinite else { continue }
            let pixel = Int(x.rounded())
            guard pixel >= minPixel && pixel <= maxPixel else { continue }
            guard lastPixel != pixel else { continue }
            pixels.append(CGFloat(pixel))
            lastPixel = pixel
        }

        return pixels
    }

    private func uniquePixelPositions(
        forXValues xValues: [CGFloat],
        width: CGFloat
    ) -> [CGFloat] {
        var pixels: [CGFloat] = []
        pixels.reserveCapacity(xValues.count)
        var lastPixel: Int?
        let minPixel = -1
        let maxPixel = Int(width.rounded(.up)) + 1

        for x in xValues {
            guard x.isFinite else { continue }
            let pixel = Int(x.rounded())
            guard pixel >= minPixel && pixel <= maxPixel else { continue }
            guard lastPixel != pixel else { continue }
            pixels.append(CGFloat(pixel))
            lastPixel = pixel
        }

        return pixels
    }

    private func clampedViewportX(
        frame: Int,
        totalFrames: Int,
        visibleStartFrame: Int,
        visibleEndFrame: Int,
        width: CGFloat
    ) -> CGFloat {
        let x = resolvedViewportX(
            frame: frame,
            totalFrames: totalFrames,
            visibleStartFrame: visibleStartFrame,
            visibleEndFrame: visibleEndFrame,
            width: width
        )
        guard x.isFinite else { return width / 2 }
        return min(width - 1, max(1, x))
    }

    private func resolvedViewportX(
        frame: Int,
        totalFrames: Int,
        visibleStartFrame: Int,
        visibleEndFrame: Int,
        width: CGFloat
    ) -> CGFloat {
        let rawX = layout.viewportX(frame: frame, totalFrames: totalFrames)
        if rawX.isFinite {
            return rawX
        }
        let clampedFrame = min(visibleEndFrame, max(visibleStartFrame, frame))
        let visibleSpan = max(1, visibleEndFrame - visibleStartFrame)
        let ratio = CGFloat(clampedFrame - visibleStartFrame) / CGFloat(visibleSpan)
        return width * ratio
    }
}

@MainActor
final class TimelineDragPreviewClock: ObservableObject {
    private var displayLink: CADisplayLink?
    private var pendingBoundaryFrameRanges: [UUID: SubtitleBoundaryFrameRange]?
    private var pendingSegmentMoveFrameRanges: [UUID: SubtitleBoundaryFrameRange]?
    private var displayFPS = PlaybackRefreshClock.fallbackDisplayFPS
    private var isInteractionActive = false
    private var onBoundaryFrameRanges: (([UUID: SubtitleBoundaryFrameRange]) -> Void)?
    private var onSegmentMoveFrameRanges: (([UUID: SubtitleBoundaryFrameRange]) -> Void)?

    func configure(
        displayFPS: Int,
        onBoundaryFrameRanges: @escaping ([UUID: SubtitleBoundaryFrameRange]) -> Void,
        onSegmentMoveFrameRanges: @escaping ([UUID: SubtitleBoundaryFrameRange]) -> Void
    ) {
        self.displayFPS = PlaybackRefreshClock.normalizedDisplayFPS(displayFPS)
        self.onBoundaryFrameRanges = onBoundaryFrameRanges
        self.onSegmentMoveFrameRanges = onSegmentMoveFrameRanges
        updateDisplayLinkFrameRate()
    }

    func beginInteraction() {
        isInteractionActive = true
        startIfNeeded()
    }

    func endInteraction() {
        isInteractionActive = false
        stopIfIdle()
    }

    func scheduleBoundaryFrameRanges(_ ranges: [UUID: SubtitleBoundaryFrameRange]) {
        guard pendingBoundaryFrameRanges != ranges else { return }
        pendingBoundaryFrameRanges = ranges
        startIfNeeded()
    }

    func scheduleSegmentMoveFrameRanges(_ ranges: [UUID: SubtitleBoundaryFrameRange]) {
        guard pendingSegmentMoveFrameRanges != ranges else { return }
        pendingSegmentMoveFrameRanges = ranges
        startIfNeeded()
    }

    func clearBoundaryFrameRanges() {
        pendingBoundaryFrameRanges = nil
        stopIfIdle()
    }

    func clearSegmentMoveFrameRanges() {
        pendingSegmentMoveFrameRanges = nil
        stopIfIdle()
    }

    func stop() {
        displayLink?.invalidate()
        displayLink = nil
        pendingBoundaryFrameRanges = nil
        pendingSegmentMoveFrameRanges = nil
        isInteractionActive = false
    }

    private func startIfNeeded() {
        guard displayLink == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(displayLinkDidTick))
        if #available(iOS 15.0, *) {
            let fps = Float(PlaybackRefreshClock.normalizedDisplayFPS(displayFPS))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: fps, preferred: fps)
        } else {
            link.preferredFramesPerSecond = PlaybackRefreshClock.normalizedDisplayFPS(displayFPS)
        }
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    private func updateDisplayLinkFrameRate() {
        guard let displayLink else { return }
        if #available(iOS 15.0, *) {
            let fps = Float(PlaybackRefreshClock.normalizedDisplayFPS(displayFPS))
            displayLink.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: fps, preferred: fps)
        } else {
            displayLink.preferredFramesPerSecond = PlaybackRefreshClock.normalizedDisplayFPS(displayFPS)
        }
    }

    private func stopIfIdle() {
        guard !isInteractionActive,
              pendingBoundaryFrameRanges == nil,
              pendingSegmentMoveFrameRanges == nil else { return }
        displayLink?.invalidate()
        displayLink = nil
    }

    @objc private func displayLinkDidTick() {
        if let ranges = pendingBoundaryFrameRanges {
            pendingBoundaryFrameRanges = nil
            onBoundaryFrameRanges?(ranges)
        }
        if let ranges = pendingSegmentMoveFrameRanges {
            pendingSegmentMoveFrameRanges = nil
            onSegmentMoveFrameRanges?(ranges)
        }
        stopIfIdle()
    }
}

struct TimelineSegmentTapRecognizerOverlay: UIViewRepresentable {
    var onSingleTap: (CGFloat) -> Void
    var onDoubleTap: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onSingleTap: onSingleTap, onDoubleTap: onDoubleTap)
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.backgroundColor = .clear
        view.isAccessibilityElement = false

        let singleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleSingleTap(_:)))
        singleTap.numberOfTapsRequired = 1

        let doubleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2

        // 삭제 금지: 딜레이 없는 즉시 자막 선택을 위해 require(toFail:)을 사용하지 않음
        view.addGestureRecognizer(singleTap)
        view.addGestureRecognizer(doubleTap)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.onSingleTap = onSingleTap
        context.coordinator.onDoubleTap = onDoubleTap
    }

    final class Coordinator: NSObject {
        var onSingleTap: (CGFloat) -> Void
        var onDoubleTap: () -> Void
        private var doubleTapFilter = DoubleTapLocationFilter()

        init(onSingleTap: @escaping (CGFloat) -> Void, onDoubleTap: @escaping () -> Void) {
            self.onSingleTap = onSingleTap
            self.onDoubleTap = onDoubleTap
        }

        @objc func handleSingleTap(_ recognizer: UITapGestureRecognizer) {
            let location = recognizer.location(in: recognizer.view)
            doubleTapFilter.recordSingleTap(at: location, timestamp: CACurrentMediaTime())
            onSingleTap(location.x)
        }

        @objc func handleDoubleTap(_ recognizer: UITapGestureRecognizer) {
            let location = recognizer.location(in: recognizer.view)
            guard doubleTapFilter.shouldAcceptDoubleTap(
                at: location,
                timestamp: CACurrentMediaTime()
            ) else {
                return
            }
            // 삭제 금지: 같은 위치를 다시 더블클릭했을 때만 편집모드 진입.
            // 위치가 크게 달라진 두 번째 탭은 선택 유지로만 처리한다.
            onDoubleTap()
        }
    }
}
