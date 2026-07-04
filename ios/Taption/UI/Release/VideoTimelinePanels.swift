import AVFoundation
import Combine
import SwiftUI
import QuartzCore
import UIKit
import UniformTypeIdentifiers

nonisolated enum NLEClipStripTimelineLayout {
    static func contentX(
        forFrame frame: Int,
        totalFrames: Int,
        contentWidth: CGFloat,
        viewportWidth: CGFloat
    ) -> CGFloat {
        let resolvedTotalFrames = max(totalFrames, 1)
        let clampedFrame = FrameClockSync.clampedFrame(frame, totalFrames: resolvedTotalFrames)
        return max(contentWidth, viewportWidth)
            * CGFloat(clampedFrame)
            / CGFloat(resolvedTotalFrames)
    }
}

enum NLEClipStripVisualStyle {
    static let selectedFillHex = "#44FF88"

    static var selectedFill: Color {
        Color(red: 68.0 / 255.0, green: 1.0, blue: 136.0 / 255.0)
    }

    static var selectedForeground: Color {
        Color.black.opacity(0.92)
    }

    static var selectedStroke: Color {
        Color.black.opacity(0.56)
    }
}

struct SubtitleSegmentsPanelView: View {
    fileprivate static let subtitlePlayheadLineEndY: CGFloat = 126

    let context: TimelinePresentationContext
    let callbacks: TimelineInteractionCallbacks
    let whisperMenuState: WhisperRecognitionMenuState
    let onSelectWhisperModel: (WhisperRecognitionModelID) -> Void
    let onDownloadWhisperModel: () -> Void
    let onUpdateWhisperModel: () -> Void
    let onDeleteWhisperModel: () -> Void
    let onToggleWhisperSTT2Candidate: (Bool) -> Void
    let onStartWhisperRecognition: () -> Void
    let onStopWhisperRecognition: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var isNLEClipReorderPresented = false

    init(
        context: TimelinePresentationContext,
        callbacks: TimelineInteractionCallbacks,
        whisperMenuState: WhisperRecognitionMenuState = WhisperRecognitionMenuState(),
        onSelectWhisperModel: @escaping (WhisperRecognitionModelID) -> Void = { _ in },
        onDownloadWhisperModel: @escaping () -> Void = {},
        onUpdateWhisperModel: @escaping () -> Void = {},
        onDeleteWhisperModel: @escaping () -> Void = {},
        onToggleWhisperSTT2Candidate: @escaping (Bool) -> Void = { _ in },
        onStartWhisperRecognition: @escaping () -> Void = {},
        onStopWhisperRecognition: @escaping () -> Void = {}
    ) {
        self.context = context
        self.callbacks = callbacks
        self.whisperMenuState = whisperMenuState
        self.onSelectWhisperModel = onSelectWhisperModel
        self.onDownloadWhisperModel = onDownloadWhisperModel
        self.onUpdateWhisperModel = onUpdateWhisperModel
        self.onDeleteWhisperModel = onDeleteWhisperModel
        self.onToggleWhisperSTT2Candidate = onToggleWhisperSTT2Candidate
        self.onStartWhisperRecognition = onStartWhisperRecognition
        self.onStopWhisperRecognition = onStopWhisperRecognition
    }

    private var forceRightControlColumnForLandscapeTextEditing: Bool {
        let fallback = context.isTimelineTextEditingOrPreservingKeyboard
            && context.isSoftwareKeyboardVisibleDuringEditing
            && !context.keepsTouchWidgetVisibleDuringEditing
        return VideoTimelineModePresentationPolicy.forcesRightControlColumn(
            editorUIMode: context.editorUIMode,
            fallback: fallback
        )
    }

    var body: some View {
        BorderPanel(title: AppUIStrings.subtitleSegmentsPanelTitle, showsTitle: false) {
            GeometryReader { proxy in
                let segmentBlockHeight = EditorTextScaleMetrics.timelineSegmentBlockHeight(for: editorInterfaceSettings)
                let isPlaybackWidgetAtTop = editorInterfaceSettings.playbackWidgetPosition == .topOfTouchpad
                let usesLandscapeEditingControlColumn = context.showsEmbeddedTouchControls
                    && VideoTimelineModePresentationPolicy.usesLandscapeEditingControlColumn(
                    editorUIMode: context.editorUIMode,
                    isTimelineTextEditingOrPreservingKeyboard: context.isTimelineTextEditingOrPreservingKeyboard,
                    keepsTouchWidgetVisibleDuringEditing: context.keepsTouchWidgetVisibleDuringEditing,
                    isSoftwareKeyboardVisibleDuringEditing: context.isSoftwareKeyboardVisibleDuringEditing
                )
                let globalCanvasHeightScale = usesLandscapeEditingControlColumn
                    ? EditorWaveformLayoutMetrics.landscapeKeyboardEditingSurfaceHeightScale
                    : 1
                let metrics = context.showsEmbeddedTouchControls
                    ? SubtitleSegmentsPanelLayoutMetrics.resolve(
                        for: proxy.size.height,
                        trackHeightOverride: segmentBlockHeight + 6,
                        isPlaybackWidgetAtTop: isPlaybackWidgetAtTop,
                        globalCanvasHeightScale: globalCanvasHeightScale
                    )
                    : SubtitleSegmentsPanelLayoutMetrics.timelineStackOnly(
                        for: proxy.size.height,
                        trackHeightOverride: segmentBlockHeight + 6
                    )
                let showsTouchWidgetArea = context.showsEmbeddedTouchControls && metrics.trackpadHeight > 0
                let putsTouchWidgetAboveTimeline = context.keepsTouchWidgetVisibleDuringEditing
                    && editorInterfaceSettings.portraitKeyboardPosition == .aboveTrackpad
                let showsControlColumnOnLeft = TimelineTrackpadControlColumnPolicy.showsControlColumnOnLeft(
                    toolColumnSide: editorInterfaceSettings.trackpadToolColumnSide,
                    forceRightForLandscapeTextEditing: forceRightControlColumnForLandscapeTextEditing
                )
                let reservedLandscapeControlColumnWidth = usesLandscapeEditingControlColumn
                    ? min(
                        TimelineTrackpadSurfaceLayout.controlColumnWidth,
                        max(0, proxy.size.width - TimelineTrackpadSurfaceLayout.minimumMainTrackpadWidth)
                    )
                    : 0
                let timelineContentWidth = max(1, proxy.size.width - reservedLandscapeControlColumnWidth)
                ZStack(alignment: .topLeading) {
                    VStack(spacing: 0) {
                        if showsTouchWidgetArea, putsTouchWidgetAboveTimeline {
                            touchWidgetArea(
                                trackpadHeight: metrics.trackpadHeight,
                                totalWidth: timelineContentWidth,
                                showsControlColumn: !usesLandscapeEditingControlColumn
                            )
                            // Portrait integrated edit mode lets the special
                            // control column extend downward over the timeline
                            // rows. Keep the whole touch-widget surface above
                            // later siblings so << / >> keeps owning taps
                            // instead of the subtitle boundary handles below.
                            .zIndex(context.keepsTouchWidgetVisibleDuringEditing ? 80 : 0)
                        }

                        subtitleFrameTrack(metrics: metrics)
                        nleClipStrip(viewportWidth: timelineContentWidth)
                        globalCanvas(metrics: metrics)

                        if showsTouchWidgetArea, !putsTouchWidgetAboveTimeline {
                            touchWidgetArea(
                                trackpadHeight: metrics.trackpadHeight,
                                totalWidth: timelineContentWidth,
                                showsControlColumn: !usesLandscapeEditingControlColumn
                            )
                        }
                    }
                    .frame(width: timelineContentWidth, height: proxy.size.height, alignment: .topLeading)

                    if usesLandscapeEditingControlColumn {
                        let columnHeight = metrics.landscapeEditingControlColumnHeight
                        trackpadControlColumn(
                            trackpadHeight: columnHeight,
                            totalWidth: proxy.size.width
                        )
                        .frame(width: proxy.size.width, height: columnHeight, alignment: showsControlColumnOnLeft ? .topLeading : .topTrailing)
                    }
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
                value: TimelinePlayerSync.accessibilityValue(for: context.videoState),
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

    private func subtitleFrameTrack(metrics: SubtitleSegmentsPanelLayoutMetrics) -> some View {
        SubtitleFrameTrackView(
            context: context,
            callbacks: callbacks,
            trackHeight: metrics.trackHeight
        )
        .frame(height: metrics.trackHeight)
        .overlay {
            if context.subtitleSplitDraft != nil {
                EditorTapDismissOverlay(onDismiss: callbacks.onCancelSubtitleSplit)
            }
        }
    }

    @ViewBuilder
    private func nleClipStrip(viewportWidth: CGFloat) -> some View {
        let totalFrames = max(context.timelineTotalFrames, 1)
        let blocks = NLEMulticlipTimelinePlanner.clipStripBlocks(
            for: context.nleTimelineClips,
            totalFrames: totalFrames,
            selectedClipID: context.selectedNLEClipID
        )
        if blocks.count > 1 {
            let reorderBlocks = reorderableNLEClipBlocks(from: blocks)
            let selectedAvailability = context.selectedNLEClipID.flatMap { clipID in
                NLEMulticlipTimelinePlanner.adjustmentAvailability(
                    for: clipID,
                    in: context.nleTimelineClips,
                    timelineFPS: context.videoState.normalizedFPS,
                    minimumFrameCount: 1
                )
            }
            ZStack(alignment: .trailing) {
                TimelineViewportCanvas(
                    videoState: context.videoState,
                    totalFrames: totalFrames,
                    zoomState: context.zoomState,
                    viewportState: context.viewportState,
                    followsPlaybackCentered: context.followsPlaybackCentered,
                    circleY: NLEClipStripView.height / 2,
                    allowsPan: false,
                    allowsPinch: false,
                    showsPlayheadMarker: false,
                    showsPlayheadLine: true,
                    playheadLineEndY: NLEClipStripView.height,
                    playheadVisualState: context.playheadVisualState,
                    isPlayheadSnapped: context.isPlayheadSnapped,
                    onUserNavigationStarted: callbacks.onUserNavigationStarted,
                    activeSubtitleText: "",
                    diagnosticSurfaceRole: "nle_clip_strip",
                    playTimePublisher: context.playTimePublisher
                ) { layout, _ in
                    NLEClipStripView(
                        blocks: blocks,
                        selectedAvailability: selectedAvailability,
                        totalFrames: max(totalFrames, blocks.map(\.timelineEndFrame).max() ?? 1),
                        layout: layout,
                        onSelectClip: callbacks.onSelectNLEClip,
                        onAdjustClip: callbacks.onAdjustSelectedNLEClip,
                        onRequestClipMergeProposal: callbacks.onRequestNLEClipMergeProposal
                    )
                }
                if reorderBlocks.count > 1 {
                    nleClipReorderButton
                }
            }
            .frame(width: viewportWidth, height: NLEClipStripView.height)
            .overlay(alignment: .topTrailing) {
                if isNLEClipReorderPresented, reorderBlocks.count > 1 {
                    NLEClipReorderPanel(
                        blocks: reorderBlocks,
                        selectedClipID: context.selectedNLEClipID,
                        availableWidth: viewportWidth,
                        onSelectClip: callbacks.onSelectNLEClip,
                        onReorderClipIDs: callbacks.onReorderNLEClips,
                        onClose: {
                            isNLEClipReorderPresented = false
                        }
                    )
                    .offset(y: NLEClipStripView.height + 6)
                    .zIndex(95)
                }
            }
            .zIndex(isNLEClipReorderPresented ? 95 : 35)
        }
    }

    private var nleClipReorderButton: some View {
        Button {
            isNLEClipReorderPresented.toggle()
        } label: {
            Image(systemName: "rectangle.grid.2x2")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                .frame(width: 28, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(editorInterfaceSettings.palette.panelBackground.opacity(0.90))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(editorInterfaceSettings.palette.primaryText.opacity(0.28), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .padding(.trailing, 4)
        .accessibilityLabel("Reorder clips")
        .accessibilityIdentifier("button.nle_clip.reorder")
    }

    private func reorderableNLEClipBlocks(
        from blocks: [NLEMulticlipTimelinePlanner.ClipStripBlock]
    ) -> [NLEMulticlipTimelinePlanner.ClipStripBlock] {
        guard let firstBlock = blocks.first,
              let firstClip = context.nleTimelineClips.first(where: { $0.id == firstBlock.id }) else {
            return blocks
        }
        let sameTrackClipIDs = Set(
            context.nleTimelineClips
                .filter {
                    $0.timelineTrackID == firstClip.timelineTrackID &&
                        $0.timelineTrackType == firstClip.timelineTrackType &&
                        $0.timelineTrackOrder == firstClip.timelineTrackOrder
                }
                .map(\.id)
        )
        return blocks.filter { sameTrackClipIDs.contains($0.id) }
    }

    private func globalCanvas(metrics: SubtitleSegmentsPanelLayoutMetrics) -> some View {
        SubtitleGlobalCanvasView(
            subtitles: context.subtitles,
            overlappingSubtitleIDs: context.overlappingSubtitleIDs,
            videoState: context.videoState,
            totalFrames: context.timelineTotalFrames,
            navigationFocusFrame: context.navigationFocusFrame,
            zoomState: context.zoomState.wrappedValue,
            viewportState: context.viewportState,
            followsPlaybackCentered: context.followsPlaybackCentered,
            showsPlayheadIndicator: !context.keepsTouchWidgetVisibleDuringEditing,
            prefersHighPriorityScrubGesture: !context.isTimelineTextEditingOrPreservingKeyboard,
            onUserNavigationStarted: callbacks.onUserNavigationStarted,
            onScrubFrame: callbacks.onScrubToFrame
        )
        .frame(height: metrics.globalCanvasHeight)
        .padding(.top, -2)
        .overlay {
            if isSliceDraftPresented {
                EditorTapDismissOverlay(onDismiss: cancelPendingSliceDraft)
            }
        }
        .overlay(alignment: .topLeading) {
            AccessibilitySentinel(
                label: "Global canvas",
                value: context.overlappingSubtitleIDs.isEmpty ? "overlap 0" : "overlap \(context.overlappingSubtitleIDs.count)",
                identifier: "panel.global_canvas"
            )
        }
    }

    private var touchWidgetPopupInteractionState: TouchWidgetPopupInteractionState {
        isTouchWidgetPopupPresented ? .popupPresented : .idle
    }

    private var isTouchWidgetPopupPresented: Bool {
        context.subtitleSplitDraft != nil
            || context.silencePlayheadAddDraft != nil
            || context.subtitleMergeProposal != nil
            || context.subtitleSelectionActionState != nil
            || context.nleClipMergeProposal != nil
    }

    private var isSliceDraftPresented: Bool {
        context.subtitleSplitDraft != nil || context.silencePlayheadAddDraft != nil
    }

    private func segmentToolButtons(viewportWidth: CGFloat) -> some View {
        HStack(spacing: 10) {
            SegmentToolButton(
                systemName: "plus",
                accessibilityID: "button.trackpad.zoom_in",
                accessibilityLabel: "Zoom subtitle segments in"
            ) {
                dismissPortraitEditingForTouchpadInput()
                updateZoom(viewportWidth: viewportWidth, tool: "zoom_in") {
                    context.zoomState.wrappedValue.zoomIn()
                }
            }
            SegmentToolButton(
                systemName: "minus",
                accessibilityID: "button.trackpad.zoom_out",
                accessibilityLabel: "Zoom subtitle segments out"
            ) {
                dismissPortraitEditingForTouchpadInput()
                updateZoom(viewportWidth: viewportWidth, tool: "zoom_out") {
                    context.zoomState.wrappedValue.zoomOut()
                }
            }
            SegmentToolButton(
                systemName: "triangle",
                accessibilityID: "button.trackpad.one_frame_scale",
                accessibilityLabel: "Show 8 seconds zoom scale",
                iconAccentColor: zoomToolIconColor(for: .oneFrameScale)
            ) {
                dismissPortraitEditingForTouchpadInput()
                updateZoom(viewportWidth: viewportWidth, tool: "one_frame_scale", forceCenterPlayhead: true) {
                    let totalDuration = context.videoState.duration > 0
                        ? context.videoState.duration
                        : Double(context.timelineTotalFrames) / context.videoState.normalizedFPS
                    context.zoomState.wrappedValue.setVisibleDuration(seconds: 8, totalDuration: totalDuration)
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
                    dismissPortraitEditingForTouchpadInput()
                    beginZoomToolInteractionIfNeeded()
                    context.zoomState.wrappedValue.fitToView()
                    context.viewportState.wrappedValue.resetToFit()
                    logTrackpadToolInteraction("fit_timeline")
                }

                let percent: Int = {
                    let minScale = TimelineZoomState.fitScale
                    let maxScale = TimelineZoomState.maximumScale
                    let currentScale = max(minScale, min(maxScale, context.zoomState.wrappedValue.scale))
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
        beginZoomToolInteractionIfNeeded()
        let oldViewport = TimelineViewportLayout.make(
            viewportWidth: viewportWidth,
            currentFrame: context.videoState.currentFrame,
            totalFrames: context.timelineTotalFrames,
            zoomState: context.zoomState.wrappedValue,
            viewportState: context.viewportState.wrappedValue,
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
        showsControlColumn: Bool = true
    ) -> some View {
        let layout = TimelineTrackpadSurfaceLayout(
            totalSize: CGSize(width: totalWidth, height: trackpadHeight),
            stretchesSpecialArea: false
        )
        let routesSpecialNavigationToTextEditing = shouldRouteSpecialPreviousNextToTextEditing
        let specialColumnBottomExtension = showsControlColumn
            ? context.portraitSpecialControlColumnBottomExtension
            : 0
        let requestedSpecialColumnHeight = trackpadHeight + specialColumnBottomExtension
        let specialColumnHeight = routesSpecialNavigationToTextEditing
            ? max(requestedSpecialColumnHeight, TimelineTrackpadSurfaceLayout.compactControlColumnHeight)
            : requestedSpecialColumnHeight
        let touchWidgetVisibleHeight = max(trackpadHeight, specialColumnHeight)
        let specialColumnLayout = TimelineTrackpadSurfaceLayout(
            totalSize: CGSize(width: totalWidth, height: specialColumnHeight),
            stretchesSpecialArea: false
        )
        let voiceSurfaceState = TimelineTrackpadVoiceSurfaceState.resolve(
            voiceScriptIsActive: context.voiceScriptState.isActive,
            hasVoiceScriptRecordingSegment: context.voiceScriptState.recordingSegmentID != nil,
            speechSessionPhase: context.voiceInputSpeechSessionState?.phase,
            hasVoiceSpeechSession: context.voiceInputSpeechSessionState != nil,
            isVoiceInputPanelVisible: context.isVoiceInputPanelVisible,
            isTouchWidgetPopupPresented: isTouchWidgetPopupPresented
        )
        let speechPanelWidth = TimelineTrackpadControlColumnPolicy.speechPanelWidth(
            specialAreaWidth: layout.specialAreaFrame.width,
            mainTrackpadWidth: layout.mainTrackpadSize.width
        )
        let showsControlColumnOnLeft = TimelineTrackpadControlColumnPolicy.showsControlColumnOnLeft(
            toolColumnSide: editorInterfaceSettings.trackpadToolColumnSide,
            forceRightForLandscapeTextEditing: forceRightControlColumnForLandscapeTextEditing
        )
        let navigationWidgetAlignment: Alignment = showsControlColumnOnLeft ? .topLeading : .topTrailing
        let usesFloatingPortraitControlColumn = showsControlColumn && context.keepsTouchWidgetVisibleDuringEditing
        let mainTrackpadWidth =
            showsControlColumn && !usesFloatingPortraitControlColumn
            ? layout.mainTrackpadSize.width
            : totalWidth
        let usesFloatingTextNavigationWidget = TimelineTrackpadControlColumnPolicy.usesFloatingTextNavigationWidget(
            routesSpecialNavigationToTextEditing: routesSpecialNavigationToTextEditing,
            showsControlColumn: showsControlColumn,
            keepsTouchWidgetVisibleDuringEditing: context.keepsTouchWidgetVisibleDuringEditing
        )
        let specialAreaHeight = specialColumnBottomExtension > 0 && routesSpecialNavigationToTextEditing
            ? specialColumnLayout.specialAreaFrame.height
            : layout.specialAreaFrame.height
        let floatingNavigationSideLength = min(
            TimelineTrackpadSurfaceLayout.compactSpecialAreaHeight,
            KeyboardNavigationOverlayPolicy.fixedTouchWidgetSide(availableHeight: trackpadHeight)
        )
        let floatingNavigationTopInset =
            TimelineTrackpadSurfaceLayout.controlColumnTopInset
            + TimelineTrackpadSurfaceLayout.toolButtonSize
            + TimelineTrackpadSurfaceLayout.controlColumnSpacing
        let floatingNavigationHorizontalInset = max(
            0,
            (specialColumnLayout.controlColumnFrame.width - floatingNavigationSideLength) / 2
        )
        let shouldHideLandscapeEditingBoundary = forceRightControlColumnForLandscapeTextEditing

        let trackpadMainArea = ZStack(alignment: navigationWidgetAlignment) {
                TimelineTrackpadView(
                    videoState: context.videoState,
                    totalFrames: context.timelineTotalFrames,
                    followsPlaybackCentered: context.followsPlaybackCentered,
                viewportWidthOverride: totalWidth,
                showsBorder: false,
                isPlaying: context.isPlaying,
                zoomState: context.zoomState,
                viewportState: context.viewportState,
                interactionState: touchWidgetPopupInteractionState,
                forcePlayheadMovementMode: context.forceTrackpadPlayheadMovementMode,
                allowsTwoFingerSlice: !context.isTimelineTextEditingOrPreservingKeyboard,
                preservesKeyboardOnTouch: context.isTimelineTextEditingOrPreservingKeyboard,
                touchPointEdgeInset: shouldHideLandscapeEditingBoundary
                    ? 0
                    : TimelineTrackpadDotPattern.edgeInset,
                onTouchShouldDismissEditing: callbacks.onTrackpadTouchShouldDismissEditing,
                onTrackpadFocusFrameChanged: { frame, finished in
                    dismissPortraitEditingForTouchpadInput()
                    callbacks.onFocusViewportCenterFrame(frame, finished)
                },
                onTrackpadDoubleTap: { frame in
                    dismissPortraitEditingForTouchpadInput()
                    callbacks.onTrackpadDoubleTap(frame)
                },
                onTwoFingerSliceTriggered: {
                    guard TimelineTrackpadGesturePolicy.shouldRouteTwoFingerSliceCallbacks(
                        isEditingSubtitle: context.isTimelineTextEditingOrPreservingKeyboard
                    ) else {
                        return
                    }
                    dismissPortraitEditingForTouchpadInput()
                    callbacks.onTrackpadTwoFingerSliceTriggered()
                },
                onTwoFingerSliceVisualOffsetChanged: { offset in
                    guard TimelineTrackpadGesturePolicy.shouldRouteTwoFingerSliceCallbacks(
                        isEditingSubtitle: context.isTimelineTextEditingOrPreservingKeyboard
                    ) else {
                        return
                    }
                    dismissPortraitEditingForTouchpadInput()
                    callbacks.onTrackpadTwoFingerSliceVisualOffsetChanged(offset)
                },
                onPlayheadDragFrame: { frame, finished in
                    dismissPortraitEditingForTouchpadInput()
                    callbacks.onTrackpadPlayheadScrubToFrame(frame, finished)
                },
                onPlayheadMovementModeChanged: callbacks.onTrackpadPlayheadMovementModeChanged,
                onUserNavigationStarted: {
                    dismissPortraitEditingForTouchpadInput()
                    callbacks.onUserNavigationStarted()
                },
                onKeyboardNavigationTouchBegan: callbacks.onKeyboardNavigationTouchBegan,
                onKeyboardNavigationTouchEnded: callbacks.onKeyboardNavigationTouchEnded
            )

            if voiceSurfaceState.showsSpeechPanel, let voiceInputSpeechSessionState = context.voiceInputSpeechSessionState {
                // CORE UX: keep the special touch column visible and move the voice menu
                // left into the main touch widget area. 삭제 금지 - voice panel must not
                // replace the special button column again.
                VoiceInputSpeechPanelView(
                    session: voiceInputSpeechSessionState,
                    onStartListening: callbacks.onStartVoiceInputSpeechSession,
                    onConfirm: callbacks.onConfirmVoiceInputSpeechSession,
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
        .frame(width: mainTrackpadWidth, height: trackpadHeight)

        let trackpadZoomToolbar = segmentToolButtons(viewportWidth: totalWidth)
            .frame(width: specialColumnLayout.zoomToolbarFrame.width, alignment: .trailing)
            .allowsHitTesting(!isTouchWidgetPopupPresented)
        let trackpadSpecialArea =
            ZStack(alignment: .topLeading) {
                TrackpadSpecialTouchAreaView(
                    isVideoLoaded: context.isVideoLoaded,
                    isPlaying: context.isPlaying,
                    isSelectedSubtitleLoopPlaybackActive: context.isSelectedSubtitleLoopPlaybackActive,
                    isBetaMode: context.isBetaMode,
                    mode: voiceSurfaceState.specialMode,
                    showsRecordPremiumBadge: !context.isPremiumActive,
                    isEnabled: routesSpecialNavigationToTextEditing || voiceSurfaceState.specialAreaRemainsEnabled,
                    isEditingText: routesSpecialNavigationToTextEditing,
                    onTogglePlayback: togglePlaybackFromSpecialArea,
                    onToggleSelectedSubtitleLoopPlayback: toggleSelectedSubtitleLoopPlaybackFromSpecialArea,
                    onScriptPrevious: {
                        triggerSpecialPrevious()
                    },
                    onScriptNext: {
                        triggerSpecialNext()
                    },
                    onCursorLeft: {
                        dismissPortraitEditingForTouchpadInput()
                        callbacks.onKeyboardNavigationMoveLeft()
                        logTrackpadSpecialAction("cursor_left")
                    },
                    onCursorRight: {
                        dismissPortraitEditingForTouchpadInput()
                        callbacks.onKeyboardNavigationMoveRight()
                        logTrackpadSpecialAction("cursor_right")
                    },
                    onEditingNavigationTouchBegan: callbacks.onKeyboardNavigationTouchBegan,
                    onEditingNavigationTouchEnded: callbacks.onKeyboardNavigationTouchEnded,
                    onScriptRestart: {
                        dismissPortraitEditingForTouchpadInput()
                        callbacks.onRestartVoiceScriptRecording()
                        logTrackpadSpecialAction("script_restart")
                    },
                    onScriptRecordToggle: {
                        dismissPortraitEditingForTouchpadInput()
                        callbacks.onToggleVoiceScriptRecording()
                        logTrackpadSpecialAction("script_record_toggle")
                    }
                )
            }
            .frame(width: specialColumnLayout.specialAreaFrame.width, height: specialAreaHeight)

        let trackpadControlColumn = VStack(alignment: .trailing, spacing: TimelineTrackpadSurfaceLayout.controlColumnSpacing) {
            trackpadZoomToolbar
            if !usesFloatingTextNavigationWidget {
                trackpadSpecialArea
            }
            Spacer(minLength: 0)
        }
        .padding(.top, TimelineTrackpadSurfaceLayout.controlColumnTopInset)
        .frame(width: specialColumnLayout.controlColumnFrame.width, height: specialColumnHeight, alignment: .top)
        .background(Color.black)
        .contentShape(Rectangle())
        // Portrait integrated edit mode extends this control column over the
        // subtitle track edge. Keep it above boundary handles so `<<` / `>>`
        // taps do not get rerouted into the selected segment's drag affordances.
        .zIndex(routesSpecialNavigationToTextEditing ? 80 : 0)

        let layoutDiagnosticsSignature = [
            "touch_widget_area",
            "\(Int(totalWidth.rounded()))",
            "\(Int(trackpadHeight.rounded()))",
            "\(Int(specialColumnHeight.rounded()))",
            showsControlColumnOnLeft ? "left" : "right",
            usesFloatingPortraitControlColumn ? "portrait_floating" : "inline",
            usesFloatingTextNavigationWidget ? "floating_text_nav" : "column_text_nav",
            routesSpecialNavigationToTextEditing ? "text_nav" : "normal",
            context.isSoftwareKeyboardVisibleDuringEditing ? "keyboard" : "no_keyboard"
        ].joined(separator: "|")

        return ZStack(alignment: .topLeading) {
            if usesFloatingPortraitControlColumn {
                trackpadMainArea
                if showsControlColumn {
                    trackpadControlColumn
                        .frame(maxHeight: .infinity, alignment: .top)
                        .frame(maxWidth: .infinity, alignment: showsControlColumnOnLeft ? .topLeading : .topTrailing)
                }
            } else {
                HStack(alignment: .top, spacing: 0) {
                    if showsControlColumn, showsControlColumnOnLeft {
                        trackpadControlColumn
                        trackpadMainArea
                    } else if showsControlColumn {
                        trackpadMainArea
                        trackpadControlColumn
                    } else {
                        trackpadMainArea
                    }
                }
            }

            if usesFloatingTextNavigationWidget {
                TrackpadFloatingTextNavigationWidgetView(
                    sideLength: floatingNavigationSideLength,
                    onPrevious: triggerSpecialPrevious,
                    onNext: triggerSpecialNext,
                    onCursorLeft: {
                        dismissPortraitEditingForTouchpadInput()
                        callbacks.onKeyboardNavigationMoveLeft()
                        logTrackpadSpecialAction("cursor_left")
                    },
                    onCursorRight: {
                        dismissPortraitEditingForTouchpadInput()
                        callbacks.onKeyboardNavigationMoveRight()
                        logTrackpadSpecialAction("cursor_right")
                    },
                    onTouchBegan: callbacks.onKeyboardNavigationTouchBegan,
                    onTouchEnded: callbacks.onKeyboardNavigationTouchEnded
                )
                .frame(
                    maxWidth: .infinity,
                    maxHeight: .infinity,
                    alignment: showsControlColumnOnLeft ? .topLeading : .topTrailing
                )
                .padding(.top, floatingNavigationTopInset)
                .padding(
                    showsControlColumnOnLeft ? .leading : .trailing,
                    floatingNavigationHorizontalInset
                )
                .zIndex(120)
            }

            if TouchWidgetDraftDismissPolicy.showsSilenceDraftDismissOverlay(
                hasSilencePlayheadAddDraft: context.silencePlayheadAddDraft != nil
            ) {
                EditorTapDismissOverlay(onDismiss: callbacks.onCancelSilencePlayheadAdd)
            }

        }
        .frame(height: touchWidgetVisibleHeight, alignment: .top)
        .overlay(alignment: .topLeading) {
            if !shouldHideLandscapeEditingBoundary {
                Rectangle()
                    .strokeBorder(editorInterfaceSettings.palette.touchWidgetBorder, lineWidth: 1)
                    .frame(width: totalWidth, height: trackpadHeight - 1)
                    .allowsHitTesting(false)
            }
        }
        .onAppear {
            logTrackpadControlLayout(
                source: "touch_widget_area",
                reason: "appear",
                trackpadHeight: trackpadHeight,
                totalWidth: totalWidth,
                touchWidgetVisibleHeight: touchWidgetVisibleHeight,
                controlColumnFrame: specialColumnLayout.controlColumnFrame,
                zoomToolbarFrame: specialColumnLayout.zoomToolbarFrame,
                specialAreaFrame: specialColumnLayout.specialAreaFrame,
                showsControlColumnOnLeft: showsControlColumnOnLeft,
                usesFloatingPortraitControlColumn: usesFloatingPortraitControlColumn,
                usesFloatingTextNavigationWidget: usesFloatingTextNavigationWidget,
                routesSpecialNavigationToTextEditing: routesSpecialNavigationToTextEditing
            )
        }
        .onChange(of: layoutDiagnosticsSignature) { _, _ in
            logTrackpadControlLayout(
                source: "touch_widget_area",
                reason: "changed",
                trackpadHeight: trackpadHeight,
                totalWidth: totalWidth,
                touchWidgetVisibleHeight: touchWidgetVisibleHeight,
                controlColumnFrame: specialColumnLayout.controlColumnFrame,
                zoomToolbarFrame: specialColumnLayout.zoomToolbarFrame,
                specialAreaFrame: specialColumnLayout.specialAreaFrame,
                showsControlColumnOnLeft: showsControlColumnOnLeft,
                usesFloatingPortraitControlColumn: usesFloatingPortraitControlColumn,
                usesFloatingTextNavigationWidget: usesFloatingTextNavigationWidget,
                routesSpecialNavigationToTextEditing: routesSpecialNavigationToTextEditing
            )
        }
    }

    private func trackpadControlColumn(
        trackpadHeight: CGFloat,
        totalWidth: CGFloat
    ) -> some View {
        let routesSpecialNavigationToTextEditing = shouldRouteSpecialPreviousNextToTextEditing
        let effectiveTrackpadHeight = routesSpecialNavigationToTextEditing
            ? max(trackpadHeight, TimelineTrackpadSurfaceLayout.compactControlColumnHeight)
            : trackpadHeight
        let layout = TimelineTrackpadSurfaceLayout(
            totalSize: CGSize(width: totalWidth, height: effectiveTrackpadHeight)
        )
        let voiceSurfaceState = TimelineTrackpadVoiceSurfaceState.resolve(
            voiceScriptIsActive: context.voiceScriptState.isActive,
            hasVoiceScriptRecordingSegment: context.voiceScriptState.recordingSegmentID != nil,
            speechSessionPhase: context.voiceInputSpeechSessionState?.phase,
            hasVoiceSpeechSession: context.voiceInputSpeechSessionState != nil,
            isVoiceInputPanelVisible: context.isVoiceInputPanelVisible,
            isTouchWidgetPopupPresented: isTouchWidgetPopupPresented
        )
        let showsControlColumnOnLeft = TimelineTrackpadControlColumnPolicy.showsControlColumnOnLeft(
            toolColumnSide: editorInterfaceSettings.trackpadToolColumnSide,
            forceRightForLandscapeTextEditing: forceRightControlColumnForLandscapeTextEditing
        )
        let trackpadZoomToolbar = segmentToolButtons(viewportWidth: totalWidth)
            .frame(width: layout.zoomToolbarFrame.width, alignment: .trailing)
            .allowsHitTesting(!isTouchWidgetPopupPresented)
        let trackpadSpecialArea = TrackpadSpecialTouchAreaView(
            isVideoLoaded: context.isVideoLoaded,
            isPlaying: context.isPlaying,
            isSelectedSubtitleLoopPlaybackActive: context.isSelectedSubtitleLoopPlaybackActive,
            isBetaMode: context.isBetaMode,
            mode: voiceSurfaceState.specialMode,
            showsRecordPremiumBadge: !context.isPremiumActive,
            isEnabled: routesSpecialNavigationToTextEditing || voiceSurfaceState.specialAreaRemainsEnabled,
            isEditingText: routesSpecialNavigationToTextEditing,
            onTogglePlayback: togglePlaybackFromSpecialArea,
            onToggleSelectedSubtitleLoopPlayback: toggleSelectedSubtitleLoopPlaybackFromSpecialArea,
            onScriptPrevious: {
                triggerSpecialPrevious()
            },
            onScriptNext: {
                triggerSpecialNext()
            },
            onCursorLeft: {
                dismissPortraitEditingForTouchpadInput()
                callbacks.onKeyboardNavigationMoveLeft()
                logTrackpadSpecialAction("cursor_left")
            },
            onCursorRight: {
                dismissPortraitEditingForTouchpadInput()
                callbacks.onKeyboardNavigationMoveRight()
                logTrackpadSpecialAction("cursor_right")
            },
            onEditingNavigationTouchBegan: callbacks.onKeyboardNavigationTouchBegan,
            onEditingNavigationTouchEnded: callbacks.onKeyboardNavigationTouchEnded,
            onScriptRestart: {
                dismissPortraitEditingForTouchpadInput()
                callbacks.onRestartVoiceScriptRecording()
                logTrackpadSpecialAction("script_restart")
            },
            onScriptRecordToggle: {
                dismissPortraitEditingForTouchpadInput()
                callbacks.onToggleVoiceScriptRecording()
                logTrackpadSpecialAction("script_record_toggle")
            }
        )
        .frame(width: layout.specialAreaFrame.width, height: layout.specialAreaFrame.height)

        let layoutDiagnosticsSignature = [
            "landscape_control_column",
            "\(Int(totalWidth.rounded()))",
            "\(Int(effectiveTrackpadHeight.rounded()))",
            showsControlColumnOnLeft ? "left" : "right",
            "column_text_nav",
            routesSpecialNavigationToTextEditing ? "text_nav" : "normal",
            context.isSoftwareKeyboardVisibleDuringEditing ? "keyboard" : "no_keyboard"
        ].joined(separator: "|")

        return ZStack(alignment: showsControlColumnOnLeft ? .topLeading : .topTrailing) {
            VStack(alignment: .trailing, spacing: TimelineTrackpadSurfaceLayout.controlColumnSpacing) {
                trackpadZoomToolbar
                trackpadSpecialArea
                Spacer(minLength: 0)
            }
            .padding(.top, TimelineTrackpadSurfaceLayout.controlColumnTopInset)
            .frame(width: layout.controlColumnFrame.width, height: effectiveTrackpadHeight, alignment: .top)
            .background(Color.black)
        }
        .onAppear {
            logTrackpadControlLayout(
                source: "landscape_control_column",
                reason: "appear",
                trackpadHeight: effectiveTrackpadHeight,
                totalWidth: totalWidth,
                touchWidgetVisibleHeight: effectiveTrackpadHeight,
                controlColumnFrame: layout.controlColumnFrame,
                zoomToolbarFrame: layout.zoomToolbarFrame,
                specialAreaFrame: layout.specialAreaFrame,
                showsControlColumnOnLeft: showsControlColumnOnLeft,
                usesFloatingPortraitControlColumn: false,
                usesFloatingTextNavigationWidget: false,
                routesSpecialNavigationToTextEditing: routesSpecialNavigationToTextEditing
            )
        }
        .onChange(of: layoutDiagnosticsSignature) { _, _ in
            logTrackpadControlLayout(
                source: "landscape_control_column",
                reason: "changed",
                trackpadHeight: effectiveTrackpadHeight,
                totalWidth: totalWidth,
                touchWidgetVisibleHeight: effectiveTrackpadHeight,
                controlColumnFrame: layout.controlColumnFrame,
                zoomToolbarFrame: layout.zoomToolbarFrame,
                specialAreaFrame: layout.specialAreaFrame,
                showsControlColumnOnLeft: showsControlColumnOnLeft,
                usesFloatingPortraitControlColumn: false,
                usesFloatingTextNavigationWidget: false,
                routesSpecialNavigationToTextEditing: routesSpecialNavigationToTextEditing
            )
        }
    }

    private func moveKeyboardNavigationUpFromControlColumn() {
        dismissPortraitEditingForTouchpadInput()
        callbacks.onKeyboardNavigationMoveUp()
        logTrackpadSpecialAction("edit_previous")
    }

    private func moveKeyboardNavigationDownFromControlColumn() {
        dismissPortraitEditingForTouchpadInput()
        callbacks.onKeyboardNavigationMoveDown()
        logTrackpadSpecialAction("edit_next")
    }

    private func moveKeyboardNavigationLeftFromControlColumn() {
        dismissPortraitEditingForTouchpadInput()
        callbacks.onKeyboardNavigationMoveLeft()
        logTrackpadSpecialAction("cursor_left")
    }

    private func moveKeyboardNavigationRightFromControlColumn() {
        dismissPortraitEditingForTouchpadInput()
        callbacks.onKeyboardNavigationMoveRight()
        logTrackpadSpecialAction("cursor_right")
    }

    private func triggerSpecialPrevious() {
        dismissPortraitEditingForTouchpadInput()
        if shouldRouteSpecialPreviousNextToTextEditing {
            callbacks.onKeyboardNavigationMoveUp()
            logTrackpadSpecialAction("edit_previous")
        } else {
            callbacks.onSelectPreviousVoiceScriptSegment()
            logTrackpadSpecialAction("script_previous")
        }
    }

    private func triggerSpecialNext() {
        dismissPortraitEditingForTouchpadInput()
        if shouldRouteSpecialPreviousNextToTextEditing {
            callbacks.onKeyboardNavigationMoveDown()
            logTrackpadSpecialAction("edit_next")
        } else {
            callbacks.onSelectNextVoiceScriptSegment()
            logTrackpadSpecialAction("script_next")
        }
    }

    private var shouldRouteSpecialPreviousNextToTextEditing: Bool {
        context.keyboardNavigationMode != nil
            || context.keyboardNavigationController.shouldRouteSpecialNavigationToTextEditing
    }

    private func beginZoomToolInteractionIfNeeded() {
        guard !context.isTimelineTextEditingOrPreservingKeyboard else {
            return
        }
        callbacks.onUserNavigationStarted()
    }

    private func dismissPortraitEditingForTouchpadInput() {
        // Portrait integrated editing is keyboard-always-on: touchpad, zoom,
        // playback, and special controls must not end text editing.
    }

    private func cancelPendingSliceDraft() {
        switch TouchWidgetDraftDismissPolicy.dismissTarget(
            hasSilencePlayheadAddDraft: context.silencePlayheadAddDraft != nil,
            hasSubtitleSplitDraft: context.subtitleSplitDraft != nil
        ) {
        case .silenceDraft:
            callbacks.onCancelSilencePlayheadAdd()
        case .subtitleSplitDraft:
            callbacks.onCancelSubtitleSplit()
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
        guard !context.zoomState.wrappedValue.isFitToView else {
            context.viewportState.wrappedValue.resetToFit()
            return
        }

        let targetScreenX: CGFloat
        if forceCenterPlayhead {
            targetScreenX = viewportWidth / 2
        } else {
            let minScale = TimelineZoomState.fitScale
            let maxScale = TimelineZoomState.maximumScale
            let currentScale = max(minScale, min(maxScale, context.zoomState.wrappedValue.scale))
            let logMin = log(minScale)
            let logMax = log(maxScale)
            let logCurrent = log(currentScale)
            let t = logMax > logMin ? (logCurrent - logMin) / (logMax - logMin) : 0.0

            let total = max(1, context.timelineTotalFrames)
            let current = max(0, min(total, context.videoState.currentFrame))
            let fitPlayheadScreenX = viewportWidth * CGFloat(Double(current) / Double(total))
            let centerPlayheadScreenX = viewportWidth / 2

            targetScreenX = fitPlayheadScreenX + CGFloat(t) * (centerPlayheadScreenX - fitPlayheadScreenX)
        }

        context.viewportState.wrappedValue.centerOnScaledContentX(
            viewportWidth: viewportWidth,
            oldContentWidth: oldContentWidth,
            newContentWidth: context.zoomState.wrappedValue.contentWidth(fitting: viewportWidth),
            contentX: oldPlayheadContentX,
            contentScreenX: targetScreenX
        )
    }

    private func logTrackpadToolInteraction(_ tool: String) {
        AutomationLogger.shared.log(
            "trackpad_zoom_tool_used",
            fields: [
                "tool": .string(tool),
                "scale": .double(context.zoomState.wrappedValue.scale),
                "fit_to_view": .bool(context.zoomState.wrappedValue.isFitToView),
                "screen": .string("editor"),
                "screen_mode": .string(trackpadScreenMode),
                "ui_mode": .string(VideoTimelineModePresentationPolicy.uiModeLogValue(context.editorUIMode)),
                "layout_mode": .string(trackpadLayoutMode),
                "special_area_source": .string(specialAreaSourceForCurrentContext),
                "status": .string("ok")
            ]
        )
    }

    private func togglePlaybackFromSpecialArea() {
        dismissPortraitEditingForTouchpadInput()
        let action = context.isPlaying ? "pause" : "play"
        callbacks.togglePlayback(for: context.interactionMode)
        logTrackpadSpecialAction(action)
    }

    private func toggleSelectedSubtitleLoopPlaybackFromSpecialArea() {
        dismissPortraitEditingForTouchpadInput()
        callbacks.onToggleSelectedSubtitleLoopPlayback()
        logTrackpadSpecialAction(
            context.isSelectedSubtitleLoopPlaybackActive
                ? "segment_loop_stop"
                : "segment_loop_start"
        )
    }

    private func logTrackpadSpecialAction(_ action: String) {
        let control: String
        if action.hasPrefix("script_") {
            control = "script_controls"
        } else if action.hasPrefix("edit_") || action.hasPrefix("cursor_") {
            control = "edit_navigation"
        } else {
            control = "playback_toggle"
        }
        let controllerHasTextNavigationContext =
            context.keyboardNavigationController.shouldRouteSpecialNavigationToTextEditing
        var fields: [String: AutomationLogValue] = [
            "action": .string(action),
            "control": .string(control),
            "interaction_mode": .string(context.interactionMode.rawValue),
            "routes_special_navigation_to_text_editing": .bool(shouldRouteSpecialPreviousNextToTextEditing),
            "has_text_navigation_context": .bool(shouldRouteSpecialPreviousNextToTextEditing),
            "controller_has_text_navigation_context": .bool(controllerHasTextNavigationContext),
            "editing_subtitle_id": .string(context.editingSubtitleID?.uuidString ?? ""),
            "selected_subtitle_id": .string(context.selectedSubtitleID?.uuidString ?? ""),
            "active_subtitle_id": .string(context.activeSubtitleID?.uuidString ?? ""),
            "keyboard_navigation_mode": .string(context.keyboardNavigationMode.map { "\($0)" } ?? ""),
            "is_keyboard_visible_during_editing": .bool(context.isSoftwareKeyboardVisibleDuringEditing),
            "keeps_touch_widget_visible_during_editing": .bool(context.keepsTouchWidgetVisibleDuringEditing),
            "voice_script_active": .bool(context.voiceScriptState.isActive),
            "is_playing": .bool(context.isPlaying),
            "video_current_frame": .int(context.videoState.currentFrame),
            "video_total_frames": .int(context.videoState.totalFrames),
            "video_current_time": .double(context.videoState.currentTime),
            "video_duration": .double(context.videoState.duration),
            "keyboard_retention_active": .bool(context.keyboardNavigationController.isKeyboardRetentionActive),
            "keyboard_pending_transfer_id": .string(context.keyboardNavigationController.pendingSubtitleEditorTransferTargetID?.uuidString ?? ""),
            "keyboard_current_navigation_id": .string(context.keyboardNavigationController.keyboardNavigationCurrentSegmentID(fallback: context.selectedSubtitleID ?? context.activeSubtitleID)?.uuidString ?? ""),
            "timeline_zoom_scale": .double(context.zoomState.wrappedValue.scale),
            "timeline_zoom_fit_to_view": .bool(context.zoomState.wrappedValue.isFitToView),
            "timeline_viewport_offset_x": .double(Double(context.viewportState.wrappedValue.contentOffsetX)),
            "ui_mode": .string(VideoTimelineModePresentationPolicy.uiModeLogValue(context.editorUIMode)),
            "layout_mode": .string(trackpadLayoutMode),
            "screen": .string("editor"),
            "screen_mode": .string(trackpadScreenMode),
            "special_area_source": .string(specialAreaSourceForCurrentContext),
            "control_column_side": .string(effectiveControlColumnSide),
            "status": .string("ok")
        ]
        AutomationLogger.shared.log(
            "trackpad_special_action_used",
            fields: fields
        )
        fields["input_kind"] = .string("trackpad_special")
        fields["screen"] = .string("editor")
        fields["screen_mode"] = .string(trackpadScreenMode)
        InteractionDiagnosticsLogger.shared.log(
            "input_trackpad_special_action",
            fields: fields,
            flush: true
        )
    }

    private var trackpadScreenMode: String {
        shouldRouteSpecialPreviousNextToTextEditing ? "editor_text_editing" : "editor"
    }

    private var trackpadLayoutMode: String {
        let fallback: String
        if context.keepsTouchWidgetVisibleDuringEditing {
            fallback = "portrait_integrated"
        } else if forceRightControlColumnForLandscapeTextEditing {
            fallback = "landscape_keyboard_editing"
        } else {
            fallback = "normal"
        }
        return VideoTimelineModePresentationPolicy.layoutLogValue(
            editorUIMode: context.editorUIMode,
            fallback: fallback
        )
    }

    private var effectiveControlColumnSide: String {
        TimelineTrackpadControlColumnPolicy.showsControlColumnOnLeft(
            toolColumnSide: editorInterfaceSettings.trackpadToolColumnSide,
            forceRightForLandscapeTextEditing: forceRightControlColumnForLandscapeTextEditing
        ) ? "left" : "right"
    }

    private var specialAreaSourceForCurrentContext: String {
        let usesFloating = TimelineTrackpadControlColumnPolicy.usesFloatingTextNavigationWidget(
            routesSpecialNavigationToTextEditing: shouldRouteSpecialPreviousNextToTextEditing,
            showsControlColumn: true,
            keepsTouchWidgetVisibleDuringEditing: context.keepsTouchWidgetVisibleDuringEditing
        )
        return usesFloating ? "floating_overlay" : "control_column"
    }

    private func logTrackpadControlLayout(
        source: String,
        reason: String,
        trackpadHeight: CGFloat,
        totalWidth: CGFloat,
        touchWidgetVisibleHeight: CGFloat,
        controlColumnFrame: CGRect,
        zoomToolbarFrame: CGRect,
        specialAreaFrame: CGRect,
        showsControlColumnOnLeft: Bool,
        usesFloatingPortraitControlColumn: Bool,
        usesFloatingTextNavigationWidget: Bool,
        routesSpecialNavigationToTextEditing: Bool
    ) {
        var fields: [String: AutomationLogValue] = [
            "source": .string(source),
            "reason": .string(reason),
            "screen": .string("editor"),
            "screen_mode": .string(trackpadScreenMode),
            "ui_mode": .string(VideoTimelineModePresentationPolicy.uiModeLogValue(context.editorUIMode)),
            "layout_mode": .string(trackpadLayoutMode),
            "special_area_source": .string(usesFloatingTextNavigationWidget ? "floating_overlay" : "control_column"),
            "control_column_side": .string(showsControlColumnOnLeft ? "left" : "right"),
            "routes_special_navigation_to_text_editing": .bool(routesSpecialNavigationToTextEditing),
            "has_text_navigation_context": .bool(shouldRouteSpecialPreviousNextToTextEditing),
            "is_keyboard_visible_during_editing": .bool(context.isSoftwareKeyboardVisibleDuringEditing),
            "keeps_touch_widget_visible_during_editing": .bool(context.keepsTouchWidgetVisibleDuringEditing),
            "uses_floating_portrait_control_column": .bool(usesFloatingPortraitControlColumn),
            "uses_floating_text_navigation_widget": .bool(usesFloatingTextNavigationWidget),
            "editing_subtitle_id": .string(context.editingSubtitleID?.uuidString ?? ""),
            "selected_subtitle_id": .string(context.selectedSubtitleID?.uuidString ?? ""),
            "active_subtitle_id": .string(context.activeSubtitleID?.uuidString ?? ""),
            "keyboard_navigation_mode": .string(context.keyboardNavigationMode.map { "\($0)" } ?? ""),
            "trackpad_height": .double(Double(trackpadHeight)),
            "total_width": .double(Double(totalWidth)),
            "touch_widget_visible_height": .double(Double(touchWidgetVisibleHeight)),
            "timeline_zoom_scale": .double(context.zoomState.wrappedValue.scale),
            "timeline_zoom_fit_to_view": .bool(context.zoomState.wrappedValue.isFitToView),
            "timeline_viewport_offset_x": .double(Double(context.viewportState.wrappedValue.contentOffsetX)),
            "status": .string("ok")
        ]
        fields.merge(rectFields(prefix: "control_column", rect: controlColumnFrame), uniquingKeysWith: { _, new in new })
        fields.merge(rectFields(prefix: "zoom_toolbar", rect: zoomToolbarFrame), uniquingKeysWith: { _, new in new })
        fields.merge(rectFields(prefix: "special_area", rect: specialAreaFrame), uniquingKeysWith: { _, new in new })

        AutomationLogger.shared.log("trackpad_control_layout", fields: fields)
        var interactionFields = fields
        interactionFields["input_kind"] = .string("ui_layout")
        InteractionDiagnosticsLogger.shared.log(
            "input_trackpad_control_layout",
            fields: interactionFields,
            flush: true
        )
    }

    private func rectFields(prefix: String, rect: CGRect) -> [String: AutomationLogValue] {
        [
            "\(prefix)_x": .double(Double(rect.origin.x)),
            "\(prefix)_y": .double(Double(rect.origin.y)),
            "\(prefix)_width": .double(Double(rect.size.width)),
            "\(prefix)_height": .double(Double(rect.size.height))
        ]
    }
}

struct NLEClipStripView: View {
    static let height: CGFloat = 34
    private static let selectedMinimumWidth: CGFloat = 148

    let blocks: [NLEMulticlipTimelinePlanner.ClipStripBlock]
    let selectedAvailability: NLEMulticlipTimelinePlanner.ClipAdjustmentAvailability?
    let totalFrames: Int
    let layout: TimelineViewportLayout
    let onSelectClip: (String) -> Void
    let onAdjustClip: (
        NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        NLEMulticlipTimelinePlanner.ClipAdjustmentDirection,
        Int
    ) -> Bool
    let onRequestClipMergeProposal: (
        NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        Int?
    ) -> Bool

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var activeTrimDragEdge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge?
    @State private var activeTrimDragAppliedSignedFrames = 0
    @State private var activeTrimLongPressEdge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge?

    var body: some View {
        ZStack(alignment: .leading) {
            Rectangle()
                .fill(editorInterfaceSettings.palette.panelBackground.opacity(0.84))
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(editorInterfaceSettings.palette.primaryText.opacity(0.16))
                        .frame(height: 1)
                }

            ForEach(blocks) { block in
                clipButton(block)
            }
        }
        .frame(width: max(layout.contentWidth, layout.viewportWidth), height: Self.height)
        .clipped()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("strip.nle_clips")
    }

    private func clipButton(_ block: NLEMulticlipTimelinePlanner.ClipStripBlock) -> some View {
        let startX = contentX(forFrame: block.timelineStartFrame)
        let endX = contentX(forFrame: block.timelineEndFrame)
        let visualWidth = max(1, endX - startX)
        let hitWidth = max(block.isSelected ? Self.selectedMinimumWidth : 22, visualWidth)
        let blockX = startX + (visualWidth / 2)
        return ZStack {
            Button {
                onSelectClip(block.id)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "film")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(block.isSelected ? NLEClipStripVisualStyle.selectedForeground : editorInterfaceSettings.palette.accentPrimaryStroke)
                        .frame(width: 10, height: 12)
                    Text(block.displayName)
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundStyle(block.isSelected ? NLEClipStripVisualStyle.selectedForeground : editorInterfaceSettings.palette.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, block.isSelected ? 7 : 5)
                .frame(width: visualWidth, height: block.isSelected ? 28 : 18, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(
                            block.isSelected
                                ? NLEClipStripVisualStyle.selectedFill.opacity(0.96)
                                : editorInterfaceSettings.palette.panelBackgroundAlt.opacity(0.74)
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .stroke(
                            block.isSelected
                                ? NLEClipStripVisualStyle.selectedStroke
                                : editorInterfaceSettings.palette.primaryText.opacity(0.20),
                            lineWidth: block.isSelected ? 1.2 : 1
                        )
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(block.displayName)
            .accessibilityValue(block.isSelected ? "Selected clip" : "Clip")
            .accessibilityIdentifier("button.nle_clip.\(block.id)")
            .zIndex(0)

            if block.isSelected, let selectedAvailability, selectedAvailability.clipID == block.id {
                clipTrimDragHandles(
                    totalFrames: max(totalFrames, block.timelineEndFrame),
                    visualWidth: visualWidth
                )
                .frame(width: visualWidth, height: 30)
                .zIndex(2)
            }
        }
        .frame(width: hitWidth, height: block.isSelected ? 30 : 20)
        .position(x: blockX, y: Self.height / 2)
    }

    private func clipTrimDragHandles(totalFrames: Int, visualWidth: CGFloat) -> some View {
        HStack(spacing: 0) {
            clipTrimDragHandle(edge: .leading, totalFrames: totalFrames)
            Spacer(minLength: 0)
            clipTrimDragHandle(edge: .trailing, totalFrames: totalFrames)
        }
        .frame(width: visualWidth, height: 30)
        .padding(.horizontal, 1)
    }

    private func clipTrimDragHandle(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        totalFrames: Int
    ) -> some View {
        Capsule(style: .continuous)
            .fill(Color.white.opacity(0.42))
            .overlay(
                Capsule(style: .continuous)
                    .stroke(editorInterfaceSettings.palette.accentPrimaryStroke.opacity(0.85), lineWidth: 1)
            )
            .frame(width: 9, height: 25)
            .contentShape(Rectangle())
            .highPriorityGesture(clipTrimMergeProposalGesture(edge: edge, totalFrames: totalFrames))
            .gesture(clipTrimDragGesture(edge: edge, totalFrames: totalFrames))
            .accessibilityLabel(edge == .leading ? "Trim clip leading edge" : "Trim clip trailing edge")
            .accessibilityIdentifier(edge == .leading ? "handle.nle_clip.leading.trim" : "handle.nle_clip.trailing.trim")
    }

    private func clipTrimDragGesture(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        totalFrames: Int
    ) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                guard activeTrimLongPressEdge != edge else { return }
                applyClipTrimDrag(
                    edge: edge,
                    translationX: value.translation.width,
                    totalFrames: totalFrames
                )
            }
            .onEnded { value in
                if activeTrimLongPressEdge != edge {
                    applyClipTrimDrag(
                        edge: edge,
                        translationX: value.translation.width,
                        totalFrames: totalFrames
                    )
                }
                activeTrimDragEdge = nil
                activeTrimDragAppliedSignedFrames = 0
            }
    }

    private func clipTrimMergeProposalGesture(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        totalFrames: Int
    ) -> some Gesture {
        LongPressGesture(
            minimumDuration: SubtitleSegmentLongPressMergeGesturePolicy.activationDuration,
            maximumDistance: SubtitleSegmentLongPressMergeGesturePolicy.maximumTouchTravel
        )
        .sequenced(before: DragGesture(minimumDistance: 0))
        .onChanged { value in
            switch value {
            case .first(true), .second(true, _):
                activeTrimLongPressEdge = edge
                activeTrimDragEdge = nil
                activeTrimDragAppliedSignedFrames = 0
            default:
                break
            }
        }
        .onEnded { value in
            defer {
                activeTrimLongPressEdge = nil
                activeTrimDragEdge = nil
                activeTrimDragAppliedSignedFrames = 0
            }
            guard case .second(true, let dragValue?) = value else { return }
            requestClipMergeProposal(
                edge: edge,
                translationX: dragValue.translation.width,
                totalFrames: totalFrames
            )
        }
    }

    private func requestClipMergeProposal(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        translationX: CGFloat,
        totalFrames: Int
    ) {
        guard abs(translationX) >= SubtitleSegmentLongPressMergeGesturePolicy.minimumHorizontalTranslation else {
            return
        }
        let lengthenFrameDelta = signedTrimFrameDelta(
            edge: edge,
            translationX: translationX,
            totalFrames: totalFrames
        )
        guard lengthenFrameDelta > 0 else { return }
        _ = onRequestClipMergeProposal(edge, lengthenFrameDelta)
    }

    private func applyClipTrimDrag(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        translationX: CGFloat,
        totalFrames: Int
    ) {
        if activeTrimDragEdge != edge {
            activeTrimDragEdge = edge
            activeTrimDragAppliedSignedFrames = 0
        }
        let signedTotalFrames = signedTrimFrameDelta(
            edge: edge,
            translationX: translationX,
            totalFrames: totalFrames
        )
        let incrementalFrames = signedTotalFrames - activeTrimDragAppliedSignedFrames
        guard incrementalFrames != 0 else { return }
        let direction: NLEMulticlipTimelinePlanner.ClipAdjustmentDirection =
            incrementalFrames > 0 ? .lengthen : .shorten
        if onAdjustClip(edge, direction, abs(incrementalFrames)) {
            activeTrimDragAppliedSignedFrames += incrementalFrames
        }
    }

    private func signedTrimFrameDelta(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        translationX: CGFloat,
        totalFrames: Int
    ) -> Int {
        let timelineWidth = max(layout.contentWidth, layout.viewportWidth, 1)
        let framesPerPoint = Double(max(totalFrames, 1)) / Double(timelineWidth)
        let signedPoints: CGFloat
        switch edge {
        case .leading:
            signedPoints = -translationX
        case .trailing:
            signedPoints = translationX
        }
        return Int((Double(signedPoints) * framesPerPoint).rounded(.towardZero))
    }

    private func contentX(forFrame frame: Int) -> CGFloat {
        NLEClipStripTimelineLayout.contentX(
            forFrame: frame,
            totalFrames: totalFrames,
            contentWidth: layout.contentWidth,
            viewportWidth: layout.viewportWidth
        )
    }
}

private struct NLEClipReorderPanel: View {
    let blocks: [NLEMulticlipTimelinePlanner.ClipStripBlock]
    let selectedClipID: String?
    let availableWidth: CGFloat
    let onSelectClip: (String) -> Void
    let onReorderClipIDs: ([String]) -> Bool
    let onClose: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var orderedBlocks: [NLEMulticlipTimelinePlanner.ClipStripBlock]
    @State private var draggingClipID: String?

    init(
        blocks: [NLEMulticlipTimelinePlanner.ClipStripBlock],
        selectedClipID: String?,
        availableWidth: CGFloat,
        onSelectClip: @escaping (String) -> Void,
        onReorderClipIDs: @escaping ([String]) -> Bool,
        onClose: @escaping () -> Void
    ) {
        self.blocks = blocks
        self.selectedClipID = selectedClipID
        self.availableWidth = availableWidth
        self.onSelectClip = onSelectClip
        self.onReorderClipIDs = onReorderClipIDs
        self.onClose = onClose
        _orderedBlocks = State(initialValue: blocks)
    }

    var body: some View {
        let resolvedWidth = max(240, availableWidth - 12)
        let columnCount = max(1, Int((resolvedWidth - 24) / 128))
        let rowCount = max(1, Int(ceil(Double(max(orderedBlocks.count, 1)) / Double(columnCount))))
        let preferredHeight = min(360, CGFloat(rowCount) * 76 + 58)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "rectangle.grid.2x2")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimaryStroke)
                Text("Reorder clips")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                Spacer(minLength: 0)
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close reorder clips")
                .accessibilityIdentifier("button.nle_clip.reorder.close")
            }

            ScrollView(.vertical, showsIndicators: orderedBlocks.count > columnCount * 2) {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 118, maximum: 188), spacing: 8)],
                    alignment: .leading,
                    spacing: 8
                ) {
                    ForEach(orderedBlocks) { block in
                        clipThumbnail(block)
                            .onDrag {
                                draggingClipID = block.id
                                return NSItemProvider(object: block.id as NSString)
                            }
                            .onDrop(
                                of: [UTType.plainText.identifier],
                                delegate: NLEClipReorderDropDelegate(
                                    targetClipID: block.id,
                                    orderedBlocks: $orderedBlocks,
                                    draggingClipID: $draggingClipID,
                                    onReorderClipIDs: onReorderClipIDs
                                )
                            )
                    }
                }
                .padding(.bottom, 2)
            }
            .frame(maxHeight: preferredHeight)
        }
        .padding(10)
        .frame(width: resolvedWidth, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(editorInterfaceSettings.palette.panelBackground.opacity(0.98))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(editorInterfaceSettings.palette.primaryText.opacity(0.22), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.28), radius: 10, x: 0, y: 6)
        .onChange(of: blocks) { _, nextBlocks in
            guard draggingClipID == nil else { return }
            orderedBlocks = nextBlocks
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("panel.nle_clip.reorder")
    }

    private func clipThumbnail(_ block: NLEMulticlipTimelinePlanner.ClipStripBlock) -> some View {
        Button {
            onSelectClip(block.id)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                ZStack(alignment: .bottomLeading) {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(
                            block.id == selectedClipID
                                ? NLEClipStripVisualStyle.selectedFill.opacity(0.88)
                                : editorInterfaceSettings.palette.panelBackgroundAlt.opacity(0.84)
                        )
                    Image(systemName: "film")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(
                            block.id == selectedClipID
                                ? NLEClipStripVisualStyle.selectedForeground
                                : editorInterfaceSettings.palette.accentPrimaryStroke.opacity(0.9)
                        )
                    Text(frameRangeLabel(for: block))
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundStyle(
                            block.id == selectedClipID
                                ? NLEClipStripVisualStyle.selectedForeground
                                : editorInterfaceSettings.palette.secondaryText
                        )
                        .padding(.horizontal, 5)
                        .padding(.vertical, 3)
                        .background(Color.black.opacity(block.id == selectedClipID ? 0.10 : 0.28))
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .padding(5)
                }
                .frame(height: 48)

                Text(block.displayName)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(7)
            .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(editorInterfaceSettings.palette.panelBackgroundAlt.opacity(0.76))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(
                        block.id == selectedClipID
                            ? NLEClipStripVisualStyle.selectedFill.opacity(0.95)
                            : editorInterfaceSettings.palette.primaryText.opacity(0.18),
                        lineWidth: block.id == selectedClipID ? 1.5 : 1
                    )
            )
            .opacity(draggingClipID == block.id ? 0.55 : 1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(block.displayName)
        .accessibilityValue(block.id == selectedClipID ? "Selected clip" : "Clip")
        .accessibilityIdentifier("thumbnail.nle_clip.\(block.id)")
    }

    private func frameRangeLabel(for block: NLEMulticlipTimelinePlanner.ClipStripBlock) -> String {
        "\(block.timelineStartFrame)-\(block.timelineEndFrame)"
    }
}

private struct NLEClipReorderDropDelegate: DropDelegate {
    let targetClipID: String
    @Binding var orderedBlocks: [NLEMulticlipTimelinePlanner.ClipStripBlock]
    @Binding var draggingClipID: String?
    let onReorderClipIDs: ([String]) -> Bool

    func dropEntered(info: DropInfo) {
        guard let draggingClipID,
              draggingClipID != targetClipID,
              let fromIndex = orderedBlocks.firstIndex(where: { $0.id == draggingClipID }),
              let toIndex = orderedBlocks.firstIndex(where: { $0.id == targetClipID }) else {
            return
        }
        withAnimation(.snappy(duration: 0.16)) {
            orderedBlocks.move(
                fromOffsets: IndexSet(integer: fromIndex),
                toOffset: toIndex > fromIndex ? toIndex + 1 : toIndex
            )
        }
        _ = onReorderClipIDs(orderedBlocks.map(\.id))
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        draggingClipID = nil
        return true
    }
}


struct SubtitleSegmentsPanelLayoutMetrics: Equatable {
    static let trackpadToolTopInset: CGFloat = 5

    let trackHeight: CGFloat
    let globalCanvasHeight: CGFloat
    let trackpadHeight: CGFloat

    var keyboardLiftVisibleHeight: CGFloat {
        trackHeight + globalCanvasHeight
    }

    var landscapeEditingControlColumnHeight: CGFloat {
        trackHeight + globalCanvasHeight + trackpadHeight
    }

    var landscapeKeyboardLiftVisibleHeight: CGFloat {
        landscapeEditingControlColumnHeight
    }

    static func resolve(
        for height: CGFloat,
        trackHeightOverride: CGFloat? = nil,
        isPlaybackWidgetAtTop: Bool = false,
        globalCanvasHeightScale: CGFloat = 1
    ) -> SubtitleSegmentsPanelLayoutMetrics {
        let panelHeight = height
        let resolvedGlobalCanvasHeightScale = max(0.1, globalCanvasHeightScale)
        let desiredGlobalHeight = min(44, max(30, panelHeight * 0.10))
            * resolvedGlobalCanvasHeightScale
        let trackHeight = trackHeightOverride ?? min(max(82, panelHeight * 0.25), max(1, panelHeight - desiredGlobalHeight))
        let globalCanvasHeight = min(desiredGlobalHeight, max(1, panelHeight - trackHeight))
        let trackpadHeight = max(0, panelHeight - trackHeight - globalCanvasHeight)

        return SubtitleSegmentsPanelLayoutMetrics(
            trackHeight: trackHeight,
            globalCanvasHeight: globalCanvasHeight,
            trackpadHeight: trackpadHeight
        )
    }

    static func timelineStackOnly(
        for height: CGFloat,
        trackHeightOverride: CGFloat
    ) -> SubtitleSegmentsPanelLayoutMetrics {
        let panelHeight = max(1, height)
        let trackHeight = min(max(1, trackHeightOverride), panelHeight)
        return SubtitleSegmentsPanelLayoutMetrics(
            trackHeight: trackHeight,
            globalCanvasHeight: max(1, panelHeight - trackHeight),
            trackpadHeight: 0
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

private struct WhisperRecognitionMenuButton: View {
    let state: WhisperRecognitionMenuState
    var showsSTT2CandidateControls = false
    let onSelectModel: (WhisperRecognitionModelID) -> Void
    let onDownloadModel: () -> Void
    let onUpdateModel: () -> Void
    let onDeleteModel: () -> Void
    let onToggleSTT2Candidate: (Bool) -> Void
    let onStartRecognition: () -> Void
    let onStopRecognition: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    private var selectedDescriptor: WhisperRecognitionModelDescriptor? {
        WhisperRecognitionModelCatalog.descriptor(for: state.selectedModelID)
    }

    private var selectedModelCanDownload: Bool {
        WhisperRecognitionMenuPresentation.canDownloadModel(state.selectedModelID)
    }

    private var selectedModelCanDelete: Bool {
        WhisperRecognitionModelCatalog.descriptor(for: state.selectedModelID) != nil
    }

    private var canStartRecognition: Bool {
        WhisperRecognitionMenuPresentation.canStartRecognition(state)
    }

    private var isModelOperationBusy: Bool {
        switch state.phase {
        case .downloading, .deleting:
            return true
        case .recognizing, .idle, .installed, .cancelled, .failed:
            return false
        }
    }

    private var visibleProgressFraction: Double? {
        if state.phase == .downloading {
            return min(max(state.progressFraction, 0.02), 1)
        }
        if state.isRecognitionRunning {
            return min(max(state.progressFraction, 0.12), 1)
        }
        return nil
    }

    private var progressTint: Color {
        state.phase == .downloading ? Color.pink : Color.blue
    }

    private var iconTint: Color {
        if state.phase == .downloading {
            return Color.pink
        }
        return state.isRecognitionRunning ? Color.blue : editorInterfaceSettings.palette.primaryText
    }

    var body: some View {
        Menu {
            Section("Whisper Model") {
                ForEach(WhisperRecognitionModelCatalog.descriptors, id: \.id) { descriptor in
                    Button {
                        onSelectModel(descriptor.id)
                    } label: {
                        Label(
                            modelTitle(for: descriptor),
                            systemImage: descriptor.id == state.selectedModelID ? "checkmark.circle.fill" : "circle"
                        )
                    }
                }
            }
            Section("Model Files") {
                Button {
                    onDownloadModel()
                } label: {
                    Label("Download Model", systemImage: "arrow.down.circle")
                }
                .disabled(
                    !selectedModelCanDownload
                        || isModelOperationBusy
                        || state.isRecognitionRunning
                        || state.isSelectedModelInstalled
                )

                if state.isSelectedModelUpdateAvailable {
                    Button {
                        onUpdateModel()
                    } label: {
                        Label("Update Model", systemImage: "arrow.triangle.2.circlepath")
                    }
                    .disabled(!selectedModelCanDownload || isModelOperationBusy || state.isRecognitionRunning)
                }

                Button(role: .destructive) {
                    onDeleteModel()
                } label: {
                    Label("Delete Model", systemImage: "trash")
                }
                .disabled(!selectedModelCanDelete || isModelOperationBusy || state.isRecognitionRunning)
            }
            Section("Auto Caption") {
                if showsSTT2CandidateControls {
                    Toggle(
                        "Use STT2",
                        isOn: Binding(
                            get: { state.usesSTT2Candidate },
                            set: onToggleSTT2Candidate
                        )
                    )
                    .disabled(state.phase.isBusy)
                }

                Button {
                    onStartRecognition()
                } label: {
                    Label("Start Auto Caption", systemImage: "waveform.badge.mic")
                }
                .disabled(!canStartRecognition)

                Button {
                    onStopRecognition()
                } label: {
                    Label("Stop Auto Caption", systemImage: "stop.circle")
                }
                .disabled(!state.isRecognitionRunning)
            }
            Section {
                Text(selectedModelStatusText)
                if let modelVersionStatusText {
                    Text(modelVersionStatusText)
                }
                Text(state.detailText)
                if showsSTT2CandidateControls {
                    Text(state.compactEnsembleStatusText)
                }
                if state.isRecognitionRunning {
                    Text("\(Int((state.progressFraction * 100).rounded()))%")
                }
            }
        } label: {
            ZStack(alignment: .bottom) {
                Image(systemName: state.isRecognitionRunning ? "waveform.badge.mic" : "waveform")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(iconTint)
                    .frame(width: 32, height: 28)
                    .background(
                        Circle()
                            .fill(editorInterfaceSettings.palette.panelBackground.opacity(0.92))
                    )
                    .overlay(
                        Circle()
                            .stroke(editorInterfaceSettings.palette.primaryText.opacity(0.22), lineWidth: 1)
                    )
                if let visibleProgressFraction {
                    ProgressView(value: visibleProgressFraction)
                        .progressViewStyle(.linear)
                        .tint(progressTint)
                        .frame(width: 30)
                        .accessibilityIdentifier(state.isRecognitionRunning ? "progress.stt_recognition" : "progress.stt_model_download")
                }
            }
            .frame(width: 38, height: 38)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .accessibilityLabel("Auto Caption")
        .accessibilityValue(accessibilityValue)
        .accessibilityIdentifier("button.subtitle_track.whisper_menu")
    }

    private var accessibilityValue: String {
        var values = [
            selectedDescriptor?.displayName ?? state.selectedModelID.rawValue,
            state.phase.rawValue,
            state.detailText
        ]
        if showsSTT2CandidateControls {
            values.insert(state.compactEnsembleStatusText, at: 2)
        }
        return values.joined(separator: " | ")
    }

    private func modelTitle(for descriptor: WhisperRecognitionModelDescriptor) -> String {
        WhisperRecognitionMenuPresentation.modelTitle(for: descriptor, state: state)
    }

    private var selectedModelStatusText: String {
        WhisperRecognitionMenuPresentation.selectedModelStatusText(
            state: state,
            descriptor: selectedDescriptor
        )
    }

    private var modelVersionStatusText: String? {
        guard let info = state.selectedModelInstallInfo else { return nil }
        let sizeSuffix = info.installedSizeText.map { " · \($0)" } ?? ""
        if info.isUpdateAvailable {
            return "Version \(info.installedVersion) · update \(info.availableVersion)\(sizeSuffix)"
        }
        return "Version \(info.installedVersion)\(sizeSuffix)"
    }

}



@MainActor
private final class TimelineDragPreviewClockTargetProxy: NSObject {
    weak var target: TimelineDragPreviewClock?

    init(target: TimelineDragPreviewClock) {
        self.target = target
    }

    @objc func displayLinkDidTick() {
        target?.displayLinkDidTick()
    }
}

@MainActor
final class TimelineDragPreviewClock: ObservableObject {
    private var displayLink: CADisplayLink?
    private var pendingBoundaryFrameRanges: [UUID: SubtitleBoundaryFrameRange]?
    private var displayFPS = PlaybackRefreshClock.fallbackDisplayFPS
    private var isInteractionActive = false
    private var onBoundaryFrameRanges: (([UUID: SubtitleBoundaryFrameRange]) -> Void)?

    deinit {
        displayLink?.invalidate()
    }

    func configure(
        displayFPS: Int,
        onBoundaryFrameRanges: @escaping ([UUID: SubtitleBoundaryFrameRange]) -> Void
    ) {
        self.displayFPS = PlaybackRefreshClock.normalizedDisplayFPS(displayFPS)
        self.onBoundaryFrameRanges = onBoundaryFrameRanges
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

    func clearBoundaryFrameRanges() {
        pendingBoundaryFrameRanges = nil
        stopIfIdle()
    }

    func stop() {
        displayLink?.invalidate()
        displayLink = nil
        pendingBoundaryFrameRanges = nil
        isInteractionActive = false
    }

    private func startIfNeeded() {
        guard displayLink == nil else { return }
        let link = CADisplayLink(
            target: TimelineDragPreviewClockTargetProxy(target: self),
            selector: #selector(TimelineDragPreviewClockTargetProxy.displayLinkDidTick)
        )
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
              pendingBoundaryFrameRanges == nil else { return }
        displayLink?.invalidate()
        displayLink = nil
    }

    fileprivate func displayLinkDidTick() {
        if let ranges = pendingBoundaryFrameRanges {
            pendingBoundaryFrameRanges = nil
            onBoundaryFrameRanges?(ranges)
        }
        stopIfIdle()
    }
}

struct TimelineSegmentTapRecognizerOverlay: UIViewRepresentable {
    var onSingleTap: (CGFloat) -> Void
    var onDoubleTap: () -> Void
    var onLongPressBegan: ((CGFloat) -> Void)? = nil
    var onLongPressChanged: ((CGFloat, CGFloat) -> Void)? = nil
    var onLongPressEnded: ((CGFloat, CGFloat) -> Void)? = nil
    var onLongPressCancelled: (() -> Void)? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator(
            onSingleTap: onSingleTap,
            onDoubleTap: onDoubleTap,
            onLongPressBegan: onLongPressBegan,
            onLongPressChanged: onLongPressChanged,
            onLongPressEnded: onLongPressEnded,
            onLongPressCancelled: onLongPressCancelled
        )
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.backgroundColor = .clear
        view.isAccessibilityElement = false

        let singleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleSingleTap(_:)))
        singleTap.numberOfTapsRequired = 1
        let doubleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        let longPress = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleLongPress(_:)))
        longPress.minimumPressDuration = SubtitleSegmentLongPressMergeGesturePolicy.activationDuration
        longPress.allowableMovement = SubtitleSegmentLongPressMergeGesturePolicy.maximumTouchTravel
        singleTap.require(toFail: doubleTap)
        singleTap.require(toFail: longPress)

        view.addGestureRecognizer(singleTap)
        view.addGestureRecognizer(doubleTap)
        view.addGestureRecognizer(longPress)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.onSingleTap = onSingleTap
        context.coordinator.onDoubleTap = onDoubleTap
        context.coordinator.onLongPressBegan = onLongPressBegan
        context.coordinator.onLongPressChanged = onLongPressChanged
        context.coordinator.onLongPressEnded = onLongPressEnded
        context.coordinator.onLongPressCancelled = onLongPressCancelled
    }

    final class Coordinator: NSObject {
        var onSingleTap: (CGFloat) -> Void
        var onDoubleTap: () -> Void
        var onLongPressBegan: ((CGFloat) -> Void)?
        var onLongPressChanged: ((CGFloat, CGFloat) -> Void)?
        var onLongPressEnded: ((CGFloat, CGFloat) -> Void)?
        var onLongPressCancelled: (() -> Void)?
        private var longPressStartX: CGFloat?

        init(
            onSingleTap: @escaping (CGFloat) -> Void,
            onDoubleTap: @escaping () -> Void,
            onLongPressBegan: ((CGFloat) -> Void)?,
            onLongPressChanged: ((CGFloat, CGFloat) -> Void)?,
            onLongPressEnded: ((CGFloat, CGFloat) -> Void)?,
            onLongPressCancelled: (() -> Void)?
        ) {
            self.onSingleTap = onSingleTap
            self.onDoubleTap = onDoubleTap
            self.onLongPressBegan = onLongPressBegan
            self.onLongPressChanged = onLongPressChanged
            self.onLongPressEnded = onLongPressEnded
            self.onLongPressCancelled = onLongPressCancelled
        }

        @objc func handleSingleTap(_ recognizer: UITapGestureRecognizer) {
            let location = recognizer.location(in: recognizer.view)
            onSingleTap(location.x)
        }

        @objc func handleDoubleTap(_ recognizer: UITapGestureRecognizer) {
            onDoubleTap()
        }

        @objc func handleLongPress(_ recognizer: UILongPressGestureRecognizer) {
            let location = recognizer.location(in: recognizer.view)
            switch recognizer.state {
            case .began:
                longPressStartX = location.x
                onLongPressBegan?(location.x)
            case .changed:
                guard let longPressStartX else { return }
                onLongPressChanged?(longPressStartX, location.x)
            case .ended:
                guard let longPressStartX else {
                    onLongPressCancelled?()
                    return
                }
                onLongPressEnded?(longPressStartX, location.x)
                self.longPressStartX = nil
            case .cancelled, .failed:
                longPressStartX = nil
                onLongPressCancelled?()
            default:
                break
            }
        }
    }
}
