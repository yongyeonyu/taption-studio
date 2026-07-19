import AVFoundation
import Combine
import SwiftUI
import QuartzCore
import UIKit

nonisolated enum NLEClipStripTimelineLayout {
    struct ClipGeometry: Equatable, Sendable {
        let startX: CGFloat
        let endX: CGFloat
        let visualWidth: CGFloat
        let centerX: CGFloat
    }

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

    static func clipGeometry(
        startFrame: Int,
        endFrame: Int,
        totalFrames: Int,
        layout: TimelineViewportLayout
    ) -> ClipGeometry {
        let startX = contentX(
            forFrame: startFrame,
            totalFrames: totalFrames,
            contentWidth: layout.contentWidth,
            viewportWidth: layout.viewportWidth
        )
        let endX = contentX(
            forFrame: endFrame,
            totalFrames: totalFrames,
            contentWidth: layout.contentWidth,
            viewportWidth: layout.viewportWidth
        )
        let visualWidth = max(1, endX - startX)
        return ClipGeometry(
            startX: startX,
            endX: endX,
            visualWidth: visualWidth,
            centerX: startX + (visualWidth / 2)
        )
    }
}

enum NLEClipStripVisualStyle {
    static let playheadFillHex = "#FFD84A"

    static var playheadFill: Color {
        EditorAccentThemeRuntime.currentTheme.clipPlayheadAccent
    }

    static var filenameForeground: Color {
        EditorAccentThemeRuntime.currentTheme.prefersLightAppearance ? Color.black : Color.white
    }

    static var clipBoxStroke: Color {
        EditorAccentThemeRuntime.currentTheme.subtitleCutTint
    }

    static var inactiveClipWaveformSurface: Color {
        let theme = EditorAccentThemeRuntime.currentTheme
        return theme.subtitleCutTint.opacity(theme.prefersLightAppearance ? 0.10 : 0.055)
    }

    static var selectedClipBoxStroke: Color {
        EditorAccentThemeRuntime.currentTheme.clipEmphasis
    }

    static let selectedClipBoxStrokeLineWidth: CGFloat = 1.5
}

/// Clip length-adjust arrows on the selected NLE clip. Re-enabled by default
/// (owner 2026-07-11: reverses the 2026-07-10 deferral) so the clip-boundary
/// shadow-preview (KPD-169) is reachable. `AISS_NLE_CLIP_TRIM_HANDLES=0` can
/// still force them off for a controlled comparison.
nonisolated enum NLEClipTrimHandlesVisualPolicy {
    nonisolated static let defaultIsEnabled = true

    nonisolated static let isEnabled: Bool = {
        guard let rawValue = getenv("AISS_NLE_CLIP_TRIM_HANDLES") else {
            return defaultIsEnabled
        }
        switch String(cString: rawValue).lowercased() {
        case "1", "true", "yes", "on":
            return true
        case "0", "false", "no", "off":
            return false
        default:
            return defaultIsEnabled
        }
    }()
}

/// XCUI-only probe for the clip-trim edge auto-scroll replay. Launch-frozen: the
/// probe key was previously read via `ProcessInfo.processInfo.environment[...]`,
/// which materializes the ENTIRE environment dictionary on every access — and the
/// reads sit on hot paths (a ViewBuilder beside `ForEach(visibleBlocks)`, and the
/// auto-scroll display-link tick). The value cannot change after launch, so freeze
/// it once via `getenv` (same pattern as `NLEClipTrimHandlesVisualPolicy` above).
nonisolated enum NLEClipEdgeAutoScrollProbePolicy {
    nonisolated static let isEnabled: Bool = {
        guard let rawValue = getenv("TAPTION_XCUI_NLE_CLIP_EDGE_AUTO_SCROLL_PROBE") else {
            return false
        }
        return String(cString: rawValue) == "1"
    }()
}

struct SubtitleSegmentsPanelView: View {
    fileprivate static let subtitlePlayheadLineEndY: CGFloat = 126

    let context: TimelinePresentationContext
    let callbacks: TimelineInteractionCallbacks
    /// Detailed subtitle projection must use the same viewport width as the
    /// ruler/waveform lane. The global canvas keeps its overview scale but
    /// shares this panel's physical leading/trailing bounds.
    let canonicalLaneViewportWidth: CGFloat?
    let whisperMenuState: WhisperRecognitionMenuState
    let onSelectWhisperModel: (WhisperRecognitionModelID) -> Void
    let onDownloadWhisperModel: () -> Void
    let onUpdateWhisperModel: () -> Void
    let onDeleteWhisperModel: () -> Void
    let onDownloadWhisperSTT2TurboModel: () -> Void
    let onDeleteWhisperSTT2TurboModel: () -> Void
    let onToggleWhisperSTT2Candidate: (Bool) -> Void
    let onToggleWhisperSTT2FullComparison: (Bool) -> Void
    let onStartWhisperRecognition: () -> Void
    let onStopWhisperRecognition: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    init(
        context: TimelinePresentationContext,
        callbacks: TimelineInteractionCallbacks,
        canonicalLaneViewportWidth: CGFloat? = nil,
        whisperMenuState: WhisperRecognitionMenuState = WhisperRecognitionMenuState(),
        onSelectWhisperModel: @escaping (WhisperRecognitionModelID) -> Void = { _ in },
        onDownloadWhisperModel: @escaping () -> Void = {},
        onUpdateWhisperModel: @escaping () -> Void = {},
        onDeleteWhisperModel: @escaping () -> Void = {},
        onDownloadWhisperSTT2TurboModel: @escaping () -> Void = {},
        onDeleteWhisperSTT2TurboModel: @escaping () -> Void = {},
        onToggleWhisperSTT2Candidate: @escaping (Bool) -> Void = { _ in },
        onToggleWhisperSTT2FullComparison: @escaping (Bool) -> Void = { _ in },
        onStartWhisperRecognition: @escaping () -> Void = {},
        onStopWhisperRecognition: @escaping () -> Void = {}
    ) {
        self.context = context
        self.callbacks = callbacks
        self.canonicalLaneViewportWidth = canonicalLaneViewportWidth
        self.whisperMenuState = whisperMenuState
        self.onSelectWhisperModel = onSelectWhisperModel
        self.onDownloadWhisperModel = onDownloadWhisperModel
        self.onUpdateWhisperModel = onUpdateWhisperModel
        self.onDeleteWhisperModel = onDeleteWhisperModel
        self.onDownloadWhisperSTT2TurboModel = onDownloadWhisperSTT2TurboModel
        self.onDeleteWhisperSTT2TurboModel = onDeleteWhisperSTT2TurboModel
        self.onToggleWhisperSTT2Candidate = onToggleWhisperSTT2Candidate
        self.onToggleWhisperSTT2FullComparison = onToggleWhisperSTT2FullComparison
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

    private var timelineEditingAccessibilityValue: String {
        let duration = context.videoState.duration > 0
            ? context.videoState.duration
            : Double(max(context.timelineTotalFrames, 1)) / max(context.videoState.normalizedFPS, 0.001)
        let isEditingAllowed = context.zoomState.wrappedValue.allowsTimelineEditing(
            totalDuration: duration,
            detailWindowDuration: editorInterfaceSettings.zoomWindowDurationSeconds
        )
        return isEditingAllowed ? "Editing enabled" : "Read only. Zoom to the triangle scale to edit"
    }

    var body: some View {
        BorderPanel(title: AppUIStrings.subtitleSegmentsPanelTitle, showsTitle: false, drawsBorder: false) {
            GeometryReader { proxy in
                let segmentBlockHeight = EditorTextScaleMetrics.timelineSegmentBlockHeight(for: editorInterfaceSettings)
                let isPlaybackWidgetAtTop = editorInterfaceSettings.playbackWidgetPosition == .topOfTouchpad
                let putsTouchWidgetAboveTimeline = context.keepsTouchWidgetVisibleDuringEditing
                    && editorInterfaceSettings.portraitKeyboardPosition == .aboveTrackpad
                let reservesPhonePlaybackTransportLane = UIDevice.current.userInterfaceIdiom == .phone
                    && isPlaybackWidgetAtTop
                    && !putsTouchWidgetAboveTimeline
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
                        reservesPlaybackTransportLane: reservesPhonePlaybackTransportLane,
                        globalCanvasHeightScale: globalCanvasHeightScale
                    )
                    : SubtitleSegmentsPanelLayoutMetrics.timelineStackOnly(
                        for: proxy.size.height,
                        trackHeightOverride: segmentBlockHeight + 6
                    )
                let showsTouchWidgetArea = context.showsEmbeddedTouchControls && metrics.trackpadHeight > 0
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
                        Color.clear
                            .frame(height: metrics.trackToGlobalCanvasSpacing)
                            .accessibilityHidden(true)
                        globalCanvas(metrics: metrics)

                        if showsTouchWidgetArea, !putsTouchWidgetAboveTimeline {
                            if metrics.playbackTransportLaneHeight > 0 {
                                Color.clear
                                    .frame(height: metrics.playbackTransportLaneHeight)
                                    .accessibilityHidden(true)
                            }
                            touchWidgetArea(
                                trackpadHeight: metrics.touchWidgetHeight,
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
                value: "\(TimelinePlayerSync.accessibilityValue(for: context.videoState)); \(timelineEditingAccessibilityValue)",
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
            trackHeight: metrics.trackHeight,
            canonicalLaneViewportWidth: canonicalLaneViewportWidth,
            accentTheme: editorInterfaceSettings.accentTheme
        )
        // S1/A4: skip whole-track body re-evaluation when the regenerated
        // context is value-equal (per-tick playhead fields excluded).
        .equatable()
        .frame(height: metrics.trackHeight)
        .overlay {
            if context.subtitleSplitDraft != nil {
                EditorTapDismissOverlay(onDismiss: callbacks.onCancelSubtitleSplit)
            }
        }
    }

    private func globalCanvas(metrics: SubtitleSegmentsPanelLayoutMetrics) -> some View {
        SubtitleGlobalCanvasView(
            subtitles: context.subtitles,
            subtitlesRevision: context.subtitlesRevision,
            accentTheme: editorInterfaceSettings.accentTheme,
            overlappingSubtitleIDs: context.overlappingSubtitleIDs,
            videoState: context.videoState,
            playTimePublisher: context.playTimePublisher,
            totalFrames: context.timelineTotalFrames,
            navigationFocusFrame: context.navigationFocusFrame,
            zoomState: context.zoomState.wrappedValue,
            viewportState: context.viewportState,
            followsPlaybackCentered: context.followsPlaybackCentered,
            isPlaying: context.playbackClockIsPlaying,
            nleTimelineClips: context.nleTimelineClips,
            selectedNLEClipID: context.selectedNLEClipID,
            timelineMarkers: context.timelineMarkers,
            showsPlayheadIndicator: true,
            prefersHighPriorityScrubGesture:
                GlobalCanvasScrubGesturePriorityPolicy.prefersHighPriority(
                    isTimelineTextEditingOrPreservingKeyboard:
                        context.isTimelineTextEditingOrPreservingKeyboard
                ),
            onUserNavigationStarted: callbacks.onUserNavigationStarted,
            onScrubFrame: callbacks.onScrubToFrame
        )
        .equatable()
        .frame(height: metrics.globalCanvasHeight)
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
        if context.subtitleSplitDraft != nil {
            return .subtitleSplitPresented
        }
        return isTouchWidgetPopupPresented ? .popupPresented : .idle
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
        return HStack(spacing: TimelineTrackpadSurfaceLayout.toolButtonSpacing) {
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
                accessibilityLabel: "Show \(Int(editorInterfaceSettings.zoomWindowDurationSeconds.rounded())) seconds zoom scale",
                iconAccentColor: editorInterfaceSettings.palette.accentAlert,
                borderAccentColor: editorInterfaceSettings.palette.accentAlert
            ) {
                dismissPortraitEditingForTouchpadInput()
                updateZoom(viewportWidth: viewportWidth, tool: "one_frame_scale", forceCenterPlayhead: true) {
                    let totalDuration = context.videoState.duration > 0
                        ? context.videoState.duration
                        : Double(context.timelineTotalFrames) / context.videoState.normalizedFPS
                    context.zoomState.wrappedValue.setVisibleDuration(
                        seconds: editorInterfaceSettings.zoomWindowDurationSeconds,
                        totalDuration: totalDuration,
                    probeSource: "video_timeline_panels.one_frame_scale"
                    )
                }
            }
            SegmentTextToolButton(
                title: "\(percent)%",
                accessibilityID: "button.trackpad.fit_timeline",
                accessibilityLabel: "Fit timeline",
                accentColor: editorInterfaceSettings.palette.infoAccentColor,
                borderColor: editorInterfaceSettings.palette.infoAccentColor,
                size: 28,
                fontSize: 8
            ) {
                dismissPortraitEditingForTouchpadInput()
                beginZoomToolInteractionIfNeeded()
                context.zoomState.wrappedValue.fitToView(probeSource: "video_timeline_panels.fit_button")
                context.viewportState.wrappedValue.resetToFit()
                logTrackpadToolInteraction("fit_timeline")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("toolbar.trackpad.zoom")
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
        // Owner: the special touch widget fills the column down to the
        // bottom menu instead of capping at 112pt and leaving a dead strip.
        let layout = TimelineTrackpadSurfaceLayout(
            totalSize: CGSize(width: totalWidth, height: trackpadHeight),
            stretchesSpecialArea: true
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
            stretchesSpecialArea: true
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
                allowsTwoFingerSlice: true,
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
                onTwoFingerTapTriggered: {
                    guard TimelineTrackpadGesturePolicy.shouldRouteTwoFingerSliceCallbacks(
                        isEditingSubtitle: context.isTimelineTextEditingOrPreservingKeyboard
                    ) else {
                        return
                    }
                    dismissPortraitEditingForTouchpadInput()
                    callbacks.onTrackpadTwoFingerTapTriggered("trackpad_two_finger_tap")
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
                onTimelineInteractionAnchorFrame: callbacks.onTimelineInteractionAnchorFrame,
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
                    onTabTiming: {
                        dismissPortraitEditingForTouchpadInput()
                        callbacks.onTrackpadTwoFingerTapTriggered("trackpad_special_button")
                        logTrackpadSpecialAction("tab_timing")
                    },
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
                    onBackspace: {
                        _ = context.keyboardNavigationController.deleteBackward()
                        logTrackpadSpecialAction("backspace")
                    },
                    onInsertSpace: {
                        _ = context.keyboardNavigationController.insertSpace()
                        logTrackpadSpecialAction("space")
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
        // Owner: the zoom/special column keeps a right margin equal to its
        // top inset instead of hugging the screen edge.
        .padding(.trailing, TimelineTrackpadSurfaceLayout.controlColumnTrailingInset)
        .frame(width: specialColumnLayout.controlColumnFrame.width, height: specialColumnHeight, alignment: .top)
        .background(editorInterfaceSettings.palette.panelBackground)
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
                    onBackspace: {
                        _ = context.keyboardNavigationController.deleteBackward()
                        logTrackpadSpecialAction("backspace")
                    },
                    onInsertSpace: {
                        _ = context.keyboardNavigationController.insertSpace()
                        logTrackpadSpecialAction("space")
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
        .overlay(alignment: .top) {
            if !shouldHideLandscapeEditingBoundary {
                // ui357-B2: the waveform/global-segment bottom ↔ touch-surface top
                // boundary uses the SAME canonical vertical-divider metric
                // (palette.divider @ interWidgetDividerThickness, full opacity)
                // as the center divider, drawn on top of the surface outline's
                // near-identical top edge so there is no offset double rule. The
                // segment panel's bottom mask (do-not-delete) still hides its own
                // border beneath this line.
                Rectangle()
                    .fill(editorInterfaceSettings.palette.divider)
                    .frame(width: totalWidth, height: EditorTopChromePresentation.interWidgetDividerThickness)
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
            onTabTiming: {
                dismissPortraitEditingForTouchpadInput()
                callbacks.onTrackpadTwoFingerTapTriggered("trackpad_special_button")
                logTrackpadSpecialAction("tab_timing")
            },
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
            onBackspace: {
                _ = context.keyboardNavigationController.deleteBackward()
                logTrackpadSpecialAction("backspace")
            },
            onInsertSpace: {
                _ = context.keyboardNavigationController.insertSpace()
                logTrackpadSpecialAction("space")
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
            .background(editorInterfaceSettings.palette.panelBackground)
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

@MainActor
private final class NLEClipTrimEdgeAutoScrollSession {
    var isActive = false
    var dragScreenX: CGFloat = 0
    var currentFrame = 0
}

enum NLEClipStripRenderWindow {
    static func indexRange(
        blocks: [NLEMulticlipTimelinePlanner.ClipStripBlock],
        totalFrames: Int,
        layout: TimelineViewportLayout
    ) -> ClosedRange<Int>? {
        let frameRange = SubtitleSegmentRenderWindow.visibleFrameRangeWithViewportPadding(
            for: layout,
            totalFrames: totalFrames
        )
        return SubtitleSegmentRenderWindow.visibleBlockIndexRange(
            count: blocks.count,
            lowerBoundFrame: frameRange.lowerBound,
            upperBoundFrame: frameRange.upperBound,
            startFrameAt: { blocks[$0].timelineStartFrame },
            endFrameAt: { blocks[$0].timelineEndFrame }
        )
    }

    static func blocks(
        from blocks: [NLEMulticlipTimelinePlanner.ClipStripBlock],
        totalFrames: Int,
        layout: TimelineViewportLayout
    ) -> ArraySlice<NLEMulticlipTimelinePlanner.ClipStripBlock> {
        guard let range = indexRange(blocks: blocks, totalFrames: totalFrames, layout: layout) else {
            return blocks[blocks.startIndex..<blocks.startIndex]
        }
        return blocks[range]
    }
}

struct NLEClipStripView: View {
    static let height: CGFloat = 34
    private static let selectedMinimumWidth: CGFloat = 148
    private static let moveDragMinimumDistance: CGFloat = 22
    private static let moveDragMinimumTranslation: CGFloat = 32

    let blocks: [NLEMulticlipTimelinePlanner.ClipStripBlock]
    let selectedAvailability: NLEMulticlipTimelinePlanner.ClipAdjustmentAvailability?
    let moveAvailability: NLEMulticlipTimelinePlanner.ClipMoveAvailability?
    let totalFrames: Int
    let layout: TimelineViewportLayout
    @Binding var viewportState: TimelineViewportState
    let dragCoordinateSpaceName: String
    let currentFrame: Int
    let isPlaying: Bool
    /// The filename rail stays 34pt tall, while trim arrows center within the
    /// full waveform clip surface to match subtitle-segment arrow placement.
    var trimHandleSurfaceHeight: CGFloat = Self.height
    let onEdgeAutoScrollFrameNudge: (Int, Bool) -> Void
    let onSelectClip: (String) -> Void
    let onMoveClip: (
        NLEMulticlipTimelinePlanner.ClipMoveDirection
    ) -> Bool
    let onAdjustClip: (
        NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        NLEMulticlipTimelinePlanner.ClipAdjustmentDirection,
        Int
    ) -> Bool
    let onClosePreviousGap: (String) -> Bool
    let onRequestClipMergeProposal: (
        NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        Int?
    ) -> Bool
    /// Owner 2026-07-11 ("클립 선택 후 클립 경계면 조정 진행 시 클립 경계면이
    /// 그림자 처럼 미리보기 되어야 한(다)"): reports the frame-quantized ghost
    /// destination of an in-progress selected-clip trim drag as `(edge,
    /// boundaryFrame)`, then `(nil, nil)` on release/cancel. The panel draws a
    /// KPD-147-style shadow there while dragging; the real clip box never moves
    /// mid-drag and the commit still lands on release through the existing
    /// `onAdjustClip` (`adjustSelectedNLEClip`) path.
    var onClipTrimGhostPreview: (
        NLEMulticlipTimelinePlanner.ClipAdjustmentEdge?,
        Int?
    ) -> Void = { _, _ in }
    /// Owner 349: tap-to-delete a video-analysis cut boundary. Fires with the
    /// seam frame (a clip's trailing edge) for seams whose two clips are the
    /// same source video + contiguous; routed to the existing clip-join engine.
    var onDeleteCutBoundary: (Int) -> Void = { _ in }

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var trimEdgeAutoScrollClock = TimelineDragEdgeAutoScrollClock()
    @State private var trimEdgeAutoScrollSession = NLEClipTrimEdgeAutoScrollSession()
    @State private var activeTrimInteractionState = NLEClipTrimStagedInteractionState.inactive
    @State private var activeTrimLongPressEdge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge?
    @State private var activeTrimRawTranslationX: CGFloat?
    @State private var activeTrimDragViewportX: CGFloat?
    @State private var activeTrimAutoScrollTargetFrame: Int?
    @State private var activeTrimConsumedContentOffsetDelta: CGFloat = 0

    var body: some View {
        ZStack(alignment: .leading) {
            Rectangle()
                .fill(Color.clear)
                .allowsHitTesting(false)
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(editorInterfaceSettings.palette.primaryText.opacity(0.10))
                        .frame(height: 1)
                }

            ForEach(visibleBlocks) { block in
                clipButton(block)
            }

            ForEach(visibleBlocks.filter(\.deletableTrailingBoundary)) { block in
                cutBoundaryDeleteControl(block)
            }

            if NLEClipEdgeAutoScrollProbePolicy.isEnabled,
               let selectedTrimBlock {
                Button {
                    runClipTrimEdgeAutoScrollReplay()
                } label: {
                    Color.clear
                        .frame(width: 44, height: Self.height)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Replay clip trim edge auto-scroll")
                .accessibilityIdentifier("button.nle_clip.edge_auto_scroll_replay")
                .position(
                    x: contentX(forFrame: selectedTrimBlock.timelineStartFrame),
                    y: trimHandleSurfaceHeight / 2
                )
                .zIndex(20)
            }
        }
        .frame(
            width: max(layout.contentWidth, layout.viewportWidth),
            height: trimHandleSurfaceHeight
        )
        .clipped()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("strip.nle_clips")
    }

    private var visibleBlocks: ArraySlice<NLEMulticlipTimelinePlanner.ClipStripBlock> {
        NLEClipStripRenderWindow.blocks(
            from: blocks,
            totalFrames: totalFrames,
            layout: layout
        )
    }

    // Owner 349: tappable "delete cut boundary" control at a same-source seam.
    // Merges the two contiguous clips back into one via the existing join engine.
    private func cutBoundaryDeleteControl(
        _ block: NLEMulticlipTimelinePlanner.ClipStripBlock
    ) -> some View {
        Button {
            onDeleteCutBoundary(block.timelineEndFrame)
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 8, weight: .heavy))
                .foregroundStyle(Color.white)
                .frame(width: 15, height: 15)
                .background(Circle().fill(editorInterfaceSettings.palette.destructiveAccent))
                .overlay(Circle().stroke(Color.white.opacity(0.75), lineWidth: 1))
        }
        .buttonStyle(.plain)
        // Sit at the TOP of the 34pt rail so the ✕ clears the vertically-centered
        // clip trim handles + tap-to-seek zone; explicit zIndex keeps it tappable
        // above the clip buttons.
        .position(x: contentX(forFrame: block.timelineEndFrame), y: 8)
        .zIndex(3)
        .accessibilityIdentifier("button.nle_clip.delete_cut_boundary.\(block.timelineEndFrame)")
    }

    private func clipButton(_ block: NLEMulticlipTimelinePlanner.ClipStripBlock) -> some View {
        let geometry = NLEClipStripTimelineLayout.clipGeometry(
            startFrame: block.timelineStartFrame,
            endFrame: block.timelineEndFrame,
            totalFrames: totalFrames,
            layout: layout
        )
        let visualWidth = geometry.visualWidth
        let hitWidth = max(block.isSelected ? Self.selectedMinimumWidth : 22, visualWidth)
        return ZStack(alignment: .top) {
            Button {
                onSelectClip(block.id)
            } label: {
                Text(block.displayName)
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .foregroundStyle(NLEClipStripVisualStyle.filenameForeground)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .padding(.horizontal, 5)
                    .padding(.top, 3)
                    .frame(width: visualWidth, height: Self.height, alignment: .topLeading)
                    .background(Color.clear)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .simultaneousGesture(
                SpatialTapGesture()
                    .onEnded { value in
                        onSelectClip(block.id)
                        let targetFrame = NLEClipTapSeekPolicy.targetFrame(
                            localX: value.location.x,
                            visualWidth: visualWidth,
                            startFrame: block.timelineStartFrame,
                            endFrame: block.timelineEndFrame
                        )
                        onEdgeAutoScrollFrameNudge(targetFrame, true)
                    }
            )
            .simultaneousGesture(clipMoveDragGesture(block: block, visualWidth: visualWidth))
            .accessibilityLabel(block.displayName)
            .accessibilityValue(block.isSelected ? "Selected clip, drag left or right to move" : "Clip")
            .accessibilityIdentifier("button.nle_clip.\(block.id)")
            .zIndex(0)

            if NLEClipTrimArrowPlaybackVisibilityPolicy.shows(
                isFeatureEnabled: NLEClipTrimHandlesVisualPolicy.isEnabled,
                isSelected: block.isSelected,
                isPlaying: isPlaying
            ) {
                if let selectedAvailability,
                   selectedAvailability.clipID == block.id {
                    clipTrimDragHandles(
                        totalFrames: max(totalFrames, block.timelineEndFrame),
                        visualWidth: visualWidth
                    )
                    .frame(
                        width: visualWidth,
                        height: trimHandleSurfaceHeight,
                        alignment: .center
                    )
                    .zIndex(2)
                } else {
                    clipTrimInactiveHandles(visualWidth: visualWidth)
                        .zIndex(1)
                }
            }
        }
        .frame(width: hitWidth, height: trimHandleSurfaceHeight, alignment: .top)
        .position(x: geometry.centerX, y: trimHandleSurfaceHeight / 2)
    }

    private func clipTrimDragHandles(totalFrames: Int, visualWidth: CGFloat) -> some View {
        HStack(spacing: 0) {
            clipTrimDragHandle(edge: .leading, totalFrames: totalFrames)
            Spacer(minLength: 0)
            clipTrimDragHandle(edge: .trailing, totalFrames: totalFrames)
        }
        .frame(width: visualWidth, height: trimHandleSurfaceHeight, alignment: .center)
        .padding(.horizontal, 1)
    }

    private func clipTrimInactiveHandles(visualWidth: CGFloat) -> some View {
        HStack(spacing: 0) {
            NLEClipTrimArrowHandleView(edge: .leading, phase: .inactive)
            Spacer(minLength: 0)
            NLEClipTrimArrowHandleView(edge: .trailing, phase: .inactive)
        }
        .frame(width: visualWidth, height: trimHandleSurfaceHeight, alignment: .center)
        .padding(.horizontal, 1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func clipTrimDragHandle(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        totalFrames: Int
    ) -> some View {
        let trimPhase = trimArrowHandlePhase(edge: edge)
        return NLEClipTrimArrowHandleView(
            edge: edge,
            phase: trimPhase
        )
            .contentShape(Rectangle())
            .highPriorityGesture(clipTrimDragGesture(edge: edge, totalFrames: totalFrames))
            .simultaneousGesture(clipTrimMergeProposalGesture(edge: edge, totalFrames: totalFrames))
            .simultaneousGesture(clipPreviousGapDoubleTapGesture(edge: edge))
            .simultaneousGesture(clipTrimArmTapGesture(edge: edge))
            .accessibilityLabel(edge == .leading ? "Trim clip leading edge" : "Trim clip trailing edge")
            .accessibilityValue(trimPhase.accessibilityValue)
            .accessibilityIdentifier(edge == .leading ? "handle.nle_clip.leading.trim" : "handle.nle_clip.trailing.trim")
    }

    private func clipMoveDragGesture(
        block: NLEMulticlipTimelinePlanner.ClipStripBlock,
        visualWidth: CGFloat
    ) -> some Gesture {
        DragGesture(minimumDistance: Self.moveDragMinimumDistance)
            .onEnded { value in
                guard block.isSelected,
                      let moveAvailability,
                      moveAvailability.clipID == block.id else {
                    return
                }
                let threshold = max(
                    Self.moveDragMinimumTranslation,
                    min(96, max(visualWidth, Self.selectedMinimumWidth) * 0.24)
                )
                guard abs(value.translation.width) >= threshold else { return }
                if value.translation.width < 0, moveAvailability.canMovePrevious {
                    _ = onMoveClip(.previous)
                } else if value.translation.width > 0, moveAvailability.canMoveNext {
                    _ = onMoveClip(.next)
                }
            }
    }

    private func clipTrimDragGesture(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        totalFrames: Int
    ) -> some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .named(dragCoordinateSpaceName))
            .onChanged { value in
                guard activeTrimLongPressEdge != edge else { return }
                if activeTrimRawTranslationX == nil {
                    activeTrimConsumedContentOffsetDelta = 0
                }
                activeTrimRawTranslationX = value.translation.width
                activeTrimDragViewportX = value.location.x
                updateClipTrimDragPreview(
                    edge: edge,
                    translationX: effectiveClipTrimTranslation(value.translation.width),
                    totalFrames: totalFrames
                )
                updateClipTrimEdgeAutoScrollSession(dragScreenX: value.location.x)
            }
            .onEnded { value in
                let effectiveTranslationX = effectiveClipTrimTranslation(value.translation.width)
                if activeTrimLongPressEdge != edge {
                    logClipTrimGhostCommit(
                        edge: edge,
                        translationX: effectiveTranslationX,
                        totalFrames: totalFrames
                    )
                    commitClipTrimDrag(
                        edge: edge,
                        translationX: effectiveTranslationX,
                        totalFrames: totalFrames
                    )
                }
                activeTrimInteractionState = .inactive
                onClipTrimGhostPreview(nil, nil)
                resetClipTrimAutoScrollState()
            }
    }

    private func clipTrimArmTapGesture(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge
    ) -> some Gesture {
        TapGesture()
            .onEnded {
                let output = NLEClipTrimStagedInteractionPolicy.arm(
                    edge: edge,
                    isAvailable: clipTrimEdgeIsAvailable(edge)
                )
                activeTrimInteractionState = output.state
            }
    }

    private func clipPreviousGapDoubleTapGesture(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge
    ) -> some Gesture {
        TapGesture(count: 2)
            .onEnded {
                guard edge == .leading,
                      let selectedAvailability,
                      selectedAvailability.previousGapFrames > 0 else {
                    return
                }
                _ = onClosePreviousGap("nle_clip_leading_double_tap")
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
                activeTrimInteractionState = .inactive
                resetClipTrimAutoScrollState()
                // A merge long-press is not a boundary trim: drop any shadow the
                // drag preview may have started so the two gestures don't fight.
                onClipTrimGhostPreview(nil, nil)
            default:
                break
            }
        }
        .onEnded { value in
            defer {
                activeTrimLongPressEdge = nil
                activeTrimInteractionState = .inactive
                onClipTrimGhostPreview(nil, nil)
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

    private func updateClipTrimDragPreview(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        translationX: CGFloat,
        totalFrames: Int
    ) {
        let baseState = resolvedClipTrimInteractionState(edge: edge)
        let output = NLEClipTrimStagedInteractionPolicy.preview(
            from: baseState,
            edge: edge,
            translationX: translationX,
            totalFrames: totalFrames,
            contentWidth: trimTimelineWidth
        )
        activeTrimInteractionState = output.state

        // Owner 2026-07-11 ("클립 경계 그림자 프리뷰"): report the frame-quantized
        // ghost boundary so the panel renders a shadow at the destination. The
        // real clip box stays put; the commit still lands on release through
        // `commitClipTrimDrag` → `onAdjustClip`.
        if let ghost = resolveClipTrimGhost(
            edge: edge,
            translationX: translationX,
            totalFrames: totalFrames
        ) {
            activeTrimAutoScrollTargetFrame = ghost.ghostBoundaryFrame
            onClipTrimGhostPreview(edge, ghost.ghostBoundaryFrame)
        } else {
            activeTrimAutoScrollTargetFrame = nil
        }
    }

    private func consumeClipTrimAutoScroll(_ consumedContentOffsetDelta: CGFloat) {
        guard consumedContentOffsetDelta.isFinite, consumedContentOffsetDelta != 0,
              let edge = activeTrimInteractionState.edge,
              let rawTranslationX = activeTrimRawTranslationX else {
            return
        }
        activeTrimConsumedContentOffsetDelta += consumedContentOffsetDelta
        updateClipTrimDragPreview(
            edge: edge,
            translationX: effectiveClipTrimTranslation(rawTranslationX),
            totalFrames: totalFrames
        )
    }

    private func effectiveClipTrimTranslation(_ rawTranslationX: CGFloat) -> CGFloat {
        TimelineDragEdgeAutoScrollPolicy.effectiveDragTranslation(
            rawTranslationX: rawTranslationX,
            consumedContentOffsetDelta: activeTrimConsumedContentOffsetDelta
        )
    }

    private func runClipTrimEdgeAutoScrollReplay() {
        let edge = NLEMulticlipTimelinePlanner.ClipAdjustmentEdge.leading
        let rawTranslationX: CGFloat = 24
        activeTrimConsumedContentOffsetDelta = 0
        activeTrimRawTranslationX = rawTranslationX
        activeTrimDragViewportX = max(0, layout.viewportWidth - 4)
        updateClipTrimDragPreview(
            edge: edge,
            translationX: rawTranslationX,
            totalFrames: totalFrames
        )
        updateClipTrimEdgeAutoScrollSession(dragScreenX: max(0, layout.viewportWidth - 4))

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            let effectiveTranslationX = effectiveClipTrimTranslation(rawTranslationX)
            logClipTrimGhostCommit(
                edge: edge,
                translationX: effectiveTranslationX,
                totalFrames: totalFrames
            )
            commitClipTrimDrag(
                edge: edge,
                translationX: effectiveTranslationX,
                totalFrames: totalFrames
            )
            activeTrimInteractionState = .inactive
            onClipTrimGhostPreview(nil, nil)
            resetClipTrimAutoScrollState()
        }
    }

    private func updateClipTrimEdgeAutoScrollSession(dragScreenX: CGFloat) {
        trimEdgeAutoScrollSession.dragScreenX = dragScreenX
        guard !trimEdgeAutoScrollSession.isActive else { return }

        trimEdgeAutoScrollSession.isActive = true
        trimEdgeAutoScrollSession.currentFrame = currentFrame
        if NLEClipEdgeAutoScrollProbePolicy.isEnabled {
            AutomationLogger.shared.log(
                "timeline_drag_edge_auto_scroll_probe",
                fields: [
                    "source": .string("nle_clip_trim_direct"),
                    "phase": .string("session_start"),
                    "drag_screen_x": .double(Double(dragScreenX)),
                    "viewport_width": .double(Double(layout.viewportWidth)),
                    "content_width": .double(Double(layout.contentWidth)),
                    "current_frame": .int(currentFrame)
                ]
            )
        }
        trimEdgeAutoScrollClock.configure { dt in
            let resolvedDragScreenX = trimEdgeAutoScrollSession.dragScreenX
            let velocity = TimelineDragEdgeAutoScrollPolicy.contentOffsetVelocity(
                dragScreenX: resolvedDragScreenX,
                viewportWidth: layout.viewportWidth
            )
            if NLEClipEdgeAutoScrollProbePolicy.isEnabled {
                AutomationLogger.shared.log(
                    "timeline_drag_edge_auto_scroll_probe",
                    fields: [
                        "source": .string("nle_clip_trim_direct"),
                        "phase": .string("clock_tick"),
                        "drag_screen_x": .double(Double(resolvedDragScreenX)),
                        "viewport_width": .double(Double(layout.viewportWidth)),
                        "velocity_points_per_sec": .double(Double(velocity)),
                        "interval_sec": .double(dt)
                    ]
                )
            }
            guard velocity != 0 else { return }

            let requestedDelta = velocity * CGFloat(dt)
            let beforeOffset = viewportState.contentOffsetX
            let consumedDelta: CGFloat
            let navigationMode: String
            if FixedCenterPlayheadScrollPolicy.isEnabled {
                guard let nudge = TimelineDragEdgeAutoScrollPolicy.fixedCenterNudge(
                    requestedContentOffsetDelta: requestedDelta,
                    contentWidth: layout.contentWidth,
                    totalFrames: totalFrames,
                    currentFrame: trimEdgeAutoScrollSession.currentFrame
                ) else { return }
                trimEdgeAutoScrollSession.currentFrame = nudge.targetFrame
                consumedDelta = nudge.consumedContentOffsetDelta
                onEdgeAutoScrollFrameNudge(nudge.targetFrame, false)
                navigationMode = "fixed_center_frame"
            } else {
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                var resolvedConsumedDelta: CGFloat = 0
                withTransaction(transaction) {
                    resolvedConsumedDelta = viewportState.nudgeContentOffset(
                        by: requestedDelta,
                        viewportWidth: layout.viewportWidth,
                        contentWidth: layout.contentWidth
                    )
                }
                consumedDelta = resolvedConsumedDelta
                navigationMode = "viewport_offset"
            }
            guard consumedDelta != 0 else { return }

            consumeClipTrimAutoScroll(consumedDelta)
            if NLEClipEdgeAutoScrollProbePolicy.isEnabled {
                AutomationLogger.shared.log(
                    "timeline_drag_edge_auto_scroll_tick",
                    fields: [
                        "source": .string("nle_clip_trim"),
                        "target_frame": .int(activeTrimAutoScrollTargetFrame ?? -1),
                        "drag_screen_x": .double(Double(resolvedDragScreenX)),
                        "viewport_width": .double(Double(layout.viewportWidth)),
                        "content_width": .double(Double(layout.contentWidth)),
                        "velocity_points_per_sec": .double(Double(velocity)),
                        "requested_delta_x": .double(Double(requestedDelta)),
                        "consumed_delta_x": .double(Double(consumedDelta)),
                        "content_offset_before_x": .double(Double(beforeOffset)),
                        "content_offset_after_x": .double(Double(beforeOffset + consumedDelta)),
                        "navigation_mode": .string(navigationMode),
                        "status": .string("consumed")
                    ]
                )
            }
        }
        // Apply one frame immediately so edge scrolling never waits for the
        // second CADisplayLink callback (the first callback only seeds dt).
        trimEdgeAutoScrollClock.start(immediateTickInterval: 1.0 / 60.0)
    }

    private func resetClipTrimAutoScrollState() {
        let didAutoScroll = activeTrimConsumedContentOffsetDelta != 0
        let finalAutoScrollFrame = trimEdgeAutoScrollSession.currentFrame
        trimEdgeAutoScrollClock.stop()
        trimEdgeAutoScrollSession.isActive = false
        activeTrimRawTranslationX = nil
        activeTrimDragViewportX = nil
        activeTrimAutoScrollTargetFrame = nil
        activeTrimConsumedContentOffsetDelta = 0
        if didAutoScroll {
            onEdgeAutoScrollFrameNudge(finalAutoScrollFrame, true)
        }
    }

    /// The selected clip's strip block (the one carrying the trim handles).
    private var selectedTrimBlock: NLEMulticlipTimelinePlanner.ClipStripBlock? {
        guard let selectedAvailability else { return nil }
        return blocks.first(where: { $0.id == selectedAvailability.clipID })
    }

    /// The dragged edge's current timeline frame (leading = block start,
    /// trailing = block end).
    private func clipTrimEdgeFrame(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        block: NLEMulticlipTimelinePlanner.ClipStripBlock
    ) -> Int {
        edge == .leading ? block.timelineStartFrame : block.timelineEndFrame
    }

    /// Resolve the pure clip-boundary ghost for a drag sample. The achievable
    /// range is derived from the selected clip's frames and its
    /// `ClipAdjustmentAvailability`, matching exactly what `adjustingClip`
    /// commits on release:
    /// - trailing: `[start + minimumFrames, end + trailingLengthenRoomFrames]`
    /// - leading:  `[start − previousGapFrames, end − minimumFrames]`
    ///   (a leading-lengthen drag closes the preceding gap; past the gap the
    ///   trailing end ripples, so the leading boundary never crosses the gap).
    private func resolveClipTrimGhost(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        translationX: CGFloat,
        totalFrames: Int
    ) -> NLEClipBoundaryGhostPolicy.Output? {
        guard let block = selectedTrimBlock,
              let availability = selectedAvailability else {
            return nil
        }
        let frameCount = max(0, block.timelineEndFrame - block.timelineStartFrame)
        let shortenRoom = max(0, frameCount - availability.minimumFrameCount)
        let edgeFrame = clipTrimEdgeFrame(edge: edge, block: block)
        let lowerBound: Int
        let upperBound: Int
        switch edge {
        case .leading:
            lowerBound = edgeFrame - max(0, availability.previousGapFrames)
            upperBound = edgeFrame + shortenRoom
        case .trailing:
            lowerBound = edgeFrame - shortenRoom
            upperBound = edgeFrame + max(0, availability.trailingLengthenRoomFrames)
        }
        return NLEClipBoundaryGhostPolicy.resolve(
            edge: edge,
            edgeFrame: edgeFrame,
            translationX: translationX,
            totalFrames: totalFrames,
            contentWidth: trimTimelineWidth,
            lowerBoundFrame: lowerBound,
            upperBoundFrame: upperBound
        )
    }

    /// One diagnostic row per ghost-drag commit at drag end (event
    /// `clip_boundary_ghost_drag_committed`, from → to frame), mirroring the
    /// KPD-147 arrow logging. A zero-effect release (ghost pinned to the
    /// boundary) logs nothing, matching the commit's own no-op path.
    private func logClipTrimGhostCommit(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        translationX: CGFloat,
        totalFrames: Int
    ) {
        guard let block = selectedTrimBlock,
              let ghost = resolveClipTrimGhost(
                edge: edge,
                translationX: translationX,
                totalFrames: totalFrames
              ),
              let commit = ghost.commit else {
            return
        }
        AutomationLogger.shared.log(
            "clip_boundary_ghost_drag_committed",
            fields: [
                "clip_id": .string(block.id),
                "edge": .string(edge == .leading ? "leading" : "trailing"),
                "direction": .string(commit.direction == .lengthen ? "lengthen" : "shorten"),
                "from_frame": .int(clipTrimEdgeFrame(edge: edge, block: block)),
                "to_frame": .int(ghost.ghostBoundaryFrame),
                "frame_delta": .int(commit.frameDelta)
            ]
        )
    }

    private func commitClipTrimDrag(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        translationX: CGFloat,
        totalFrames: Int
    ) {
        activeTrimInteractionState = .inactive
        guard let commit = resolveClipTrimGhost(
            edge: edge,
            translationX: translationX,
            totalFrames: totalFrames
        )?.commit else { return }
        _ = onAdjustClip(commit.edge, commit.direction, commit.frameDelta)
    }

    private func resolvedClipTrimInteractionState(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge
    ) -> NLEClipTrimStagedInteractionState {
        if activeTrimInteractionState.edge == edge,
           activeTrimInteractionState.phase == .armed || activeTrimInteractionState.phase == .editingPreview {
            return activeTrimInteractionState
        }
        let output = NLEClipTrimStagedInteractionPolicy.arm(
            edge: edge,
            isAvailable: clipTrimEdgeIsAvailable(edge)
        )
        activeTrimInteractionState = output.state
        return output.state
    }

    private func clipTrimEdgeIsAvailable(
        _ edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge
    ) -> Bool {
        guard let selectedAvailability else { return false }
        switch edge {
        case .leading:
            return selectedAvailability.canShortenLeading
                || selectedAvailability.canLengthenLeading
                || selectedAvailability.previousGapFrames > 0
        case .trailing:
            return selectedAvailability.canShortenTrailing
                || selectedAvailability.canLengthenTrailing
        }
    }

    private func trimArrowHandlePhase(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge
    ) -> NLEClipTrimArrowHandlePhase {
        if activeTrimLongPressEdge == edge {
            return .armed
        }
        guard activeTrimInteractionState.edge == edge else {
            return .inactive
        }
        switch activeTrimInteractionState.phase {
        case .inactive:
            return .inactive
        case .armed:
            return .armed
        case .editingPreview:
            return .editing
        }
    }

    private func signedTrimFrameDelta(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        translationX: CGFloat,
        totalFrames: Int
    ) -> Int {
        NLEClipTrimStagedInteractionPolicy.signedFrameDelta(
            edge: edge,
            translationX: translationX,
            totalFrames: totalFrames,
            contentWidth: trimTimelineWidth
        )
    }

    private var trimTimelineWidth: CGFloat {
        max(layout.contentWidth, layout.viewportWidth, 1)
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

/// Every visible clip keeps inactive trim arrows. Only the selected clip owns
/// the interactive gesture graph and can advance its arrows to armed/editing;
/// release returns those handles to the shared inactive appearance.
nonisolated enum NLEClipTrimArrowPlaybackVisibilityPolicy {
    static func shows(
        isFeatureEnabled: Bool,
        isSelected _: Bool,
        isPlaying _: Bool
    ) -> Bool {
        isFeatureEnabled
    }
}

private enum NLEClipTrimArrowHandlePhase: Sendable {
    case inactive
    case armed
    case editing

    var accessibilityValue: String {
        switch self {
        case .inactive:
            return "Inactive"
        case .armed:
            return "Armed"
        case .editing:
            return "Editing"
        }
    }
}

private struct NLEClipTrimArrowHandleView: View {
    let edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge
    let phase: NLEClipTrimArrowHandlePhase

    var body: some View {
        let subtitleEdge: SubtitleBoundaryEdge = edge == .leading ? .start : .end
        let visualState = SubtitleBoundaryHandleVisualState.resolve(
            kind: .arrow,
            isSelected: phase == .armed,
            isMovingMode: phase == .editing
        )
        let fill = Color(
            red: visualState.fill.red,
            green: visualState.fill.green,
            blue: visualState.fill.blue
        )
        return ZStack {
            Rectangle()
                .fill(Color.clear)
            SubtitleBoundaryArrowShape(edge: subtitleEdge)
                .fill(fill)
                .overlay(
                    SubtitleBoundaryArrowShape(edge: subtitleEdge)
                        .stroke(Color.black.opacity(0.94), lineWidth: phase == .inactive ? 1 : 1.4)
                )
                .frame(
                    width: BoundaryHandleInteractionTuning.arrowVisibleWidth,
                    height: BoundaryHandleInteractionTuning.arrowVisibleHeight
                )
        }
        .frame(
            width: BoundaryHandleInteractionTuning.touchTargetSize,
            height: BoundaryHandleInteractionTuning.touchTargetSize
        )
        .accessibilityHidden(true)
    }
}


struct SubtitleSegmentsPanelLayoutMetrics: Equatable {
    static let trackpadToolTopInset: CGFloat = 5

    let trackHeight: CGFloat
    let trackToGlobalCanvasSpacing: CGFloat
    let globalCanvasHeight: CGFloat
    let trackpadHeight: CGFloat
    let playbackTransportLaneHeight: CGFloat

    var touchWidgetHeight: CGFloat {
        max(0, trackpadHeight - playbackTransportLaneHeight)
    }

    var keyboardLiftVisibleHeight: CGFloat {
        trackHeight + trackToGlobalCanvasSpacing + globalCanvasHeight
    }

    var landscapeEditingControlColumnHeight: CGFloat {
        trackHeight + trackToGlobalCanvasSpacing + globalCanvasHeight + trackpadHeight
    }

    var landscapeKeyboardLiftVisibleHeight: CGFloat {
        landscapeEditingControlColumnHeight
    }

    static func resolve(
        for height: CGFloat,
        trackHeightOverride: CGFloat? = nil,
        isPlaybackWidgetAtTop: Bool = false,
        reservesPlaybackTransportLane: Bool = false,
        globalCanvasHeightScale: CGFloat = 1
    ) -> SubtitleSegmentsPanelLayoutMetrics {
        let panelHeight = height
        let resolvedGlobalCanvasHeightScale = max(0.1, globalCanvasHeightScale)
        let trackToGlobalCanvasSpacing = min(
            EditorWaveformLayoutMetrics.subtitleTrackBottomSpacing,
            max(0, panelHeight - 2)
        )
        let baseDesiredGlobalHeight = min(44, max(30, panelHeight * 0.10))
        let desiredGlobalHeight = max(
            24,
            baseDesiredGlobalHeight - trackToGlobalCanvasSpacing
        ) * resolvedGlobalCanvasHeightScale
        let maximumTrackHeight = max(1, panelHeight - trackToGlobalCanvasSpacing - 1)
        let trackHeight = min(
            trackHeightOverride ?? min(max(82, panelHeight * 0.25), max(1, panelHeight - desiredGlobalHeight)),
            maximumTrackHeight
        )
        let globalCanvasHeight = min(
            desiredGlobalHeight,
            max(1, panelHeight - trackHeight - trackToGlobalCanvasSpacing)
        )
        let trackpadHeight = max(
            0,
            panelHeight - trackHeight - trackToGlobalCanvasSpacing - globalCanvasHeight
        )
        let playbackTransportLaneHeight = reservesPlaybackTransportLane && isPlaybackWidgetAtTop
            ? min(TimelineTrackpadSurfaceLayout.phoneTopPlaybackTransportLaneHeight, trackpadHeight)
            : 0

        return SubtitleSegmentsPanelLayoutMetrics(
            trackHeight: trackHeight,
            trackToGlobalCanvasSpacing: trackToGlobalCanvasSpacing,
            globalCanvasHeight: globalCanvasHeight,
            trackpadHeight: trackpadHeight,
            playbackTransportLaneHeight: playbackTransportLaneHeight
        )
    }

    static func timelineStackOnly(
        for height: CGFloat,
        trackHeightOverride: CGFloat
    ) -> SubtitleSegmentsPanelLayoutMetrics {
        let panelHeight = max(1, height)
        let trackToGlobalCanvasSpacing = min(
            EditorWaveformLayoutMetrics.subtitleTrackBottomSpacing,
            max(0, panelHeight - 2)
        )
        let trackHeight = min(
            max(1, trackHeightOverride),
            max(1, panelHeight - trackToGlobalCanvasSpacing - 1)
        )
        return SubtitleSegmentsPanelLayoutMetrics(
            trackHeight: trackHeight,
            trackToGlobalCanvasSpacing: trackToGlobalCanvasSpacing,
            globalCanvasHeight: max(1, panelHeight - trackHeight - trackToGlobalCanvasSpacing),
            trackpadHeight: 0,
            playbackTransportLaneHeight: 0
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
        // Owner: model download progress lives on the popup's model row (the
        // whole box fills) — this mini bar shows recognition only.
        if state.isRecognitionRunning {
            return min(max(state.progressFraction, 0.12), 1)
        }
        return nil
    }

    private var progressTint: Color {
        state.phase == .downloading
            ? editorInterfaceSettings.palette.menuSelectionAccent
            : editorInterfaceSettings.palette.accentPrimary
    }

    private var iconTint: Color {
        if state.phase == .downloading {
            return editorInterfaceSettings.palette.menuSelectionAccent
        }
        return state.isRecognitionRunning
            ? editorInterfaceSettings.palette.accentPrimary
            : editorInterfaceSettings.palette.primaryText
    }

    var body: some View {
        Menu {
            Section("Whisper Model") {
                ForEach(WhisperRecognitionModelCatalog.primaryDescriptors, id: \.id) { descriptor in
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
                        .accessibilityIdentifier("progress.stt_recognition")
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
            let resolvedDisplayFPS = PlaybackRefreshClock.normalizedDisplayFPS(displayFPS)
            let fps = Float(resolvedDisplayFPS)
            link.preferredFrameRateRange = CAFrameRateRange(
                minimum: Float(PlaybackRefreshClock.preferredFrameRateMinimum(forDisplayFPS: resolvedDisplayFPS)),
                maximum: fps,
                preferred: fps
            )
        } else {
            link.preferredFramesPerSecond = PlaybackRefreshClock.normalizedDisplayFPS(displayFPS)
        }
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    private func updateDisplayLinkFrameRate() {
        guard let displayLink else { return }
        if #available(iOS 15.0, *) {
            let resolvedDisplayFPS = PlaybackRefreshClock.normalizedDisplayFPS(displayFPS)
            let fps = Float(resolvedDisplayFPS)
            displayLink.preferredFrameRateRange = CAFrameRateRange(
                minimum: Float(PlaybackRefreshClock.preferredFrameRateMinimum(forDisplayFPS: resolvedDisplayFPS)),
                maximum: fps,
                preferred: fps
            )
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
    var onDoubleTapAt: ((CGFloat) -> Void)? = nil
    var allowsHitAt: ((CGFloat) -> Bool)? = nil
    var onLongPressBegan: ((CGFloat) -> Void)? = nil
    var onLongPressChanged: ((CGFloat, CGFloat) -> Void)? = nil
    var onLongPressEnded: ((CGFloat, CGFloat) -> Void)? = nil
    var onLongPressCancelled: (() -> Void)? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator(
            onSingleTap: onSingleTap,
            onDoubleTap: onDoubleTap,
            onDoubleTapAt: onDoubleTapAt,
            allowsHitAt: allowsHitAt,
            onLongPressBegan: onLongPressBegan,
            onLongPressChanged: onLongPressChanged,
            onLongPressEnded: onLongPressEnded,
            onLongPressCancelled: onLongPressCancelled
        )
    }

    func makeUIView(context: Context) -> UIView {
        let view = HitFilteredView(frame: .zero)
        view.backgroundColor = .clear
        view.isAccessibilityElement = false
        view.allowsHitAt = { point in
            context.coordinator.allowsHitAt?(point.x) ?? true
        }

        let singleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleSingleTap(_:)))
        singleTap.numberOfTapsRequired = 1
        singleTap.delegate = context.coordinator
        let doubleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        doubleTap.delegate = context.coordinator
        let longPress = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleLongPress(_:)))
        longPress.minimumPressDuration = SubtitleSegmentLongPressMergeGesturePolicy.activationDuration
        longPress.allowableMovement = SubtitleSegmentLongPressMergeGesturePolicy.maximumTouchTravel
        longPress.delegate = context.coordinator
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
        context.coordinator.onDoubleTapAt = onDoubleTapAt
        context.coordinator.allowsHitAt = allowsHitAt
        context.coordinator.onLongPressBegan = onLongPressBegan
        context.coordinator.onLongPressChanged = onLongPressChanged
        context.coordinator.onLongPressEnded = onLongPressEnded
        context.coordinator.onLongPressCancelled = onLongPressCancelled
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var onSingleTap: (CGFloat) -> Void
        var onDoubleTap: () -> Void
        var onDoubleTapAt: ((CGFloat) -> Void)?
        var allowsHitAt: ((CGFloat) -> Bool)?
        var onLongPressBegan: ((CGFloat) -> Void)?
        var onLongPressChanged: ((CGFloat, CGFloat) -> Void)?
        var onLongPressEnded: ((CGFloat, CGFloat) -> Void)?
        var onLongPressCancelled: (() -> Void)?
        private var longPressStartX: CGFloat?

        init(
            onSingleTap: @escaping (CGFloat) -> Void,
            onDoubleTap: @escaping () -> Void,
            onDoubleTapAt: ((CGFloat) -> Void)?,
            allowsHitAt: ((CGFloat) -> Bool)?,
            onLongPressBegan: ((CGFloat) -> Void)?,
            onLongPressChanged: ((CGFloat, CGFloat) -> Void)?,
            onLongPressEnded: ((CGFloat, CGFloat) -> Void)?,
            onLongPressCancelled: (() -> Void)?
        ) {
            self.onSingleTap = onSingleTap
            self.onDoubleTap = onDoubleTap
            self.onDoubleTapAt = onDoubleTapAt
            self.allowsHitAt = allowsHitAt
            self.onLongPressBegan = onLongPressBegan
            self.onLongPressChanged = onLongPressChanged
            self.onLongPressEnded = onLongPressEnded
            self.onLongPressCancelled = onLongPressCancelled
        }

        // A palm arrives as `.direct`, byte-identical to a deliberate finger, so
        // touch type is the only thing separating them. The long press merges
        // segments and a resting palm satisfies both `minimumPressDuration` and
        // `allowableMovement` by doing nothing at all, so an unfiltered palm
        // destroys subtitle boundaries just by staying still.
        // Asked per touch rather than pinned via `allowedTouchTypes`, because the
        // policy can arm mid-session and a static array would not hear about it.
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldReceive touch: UITouch
        ) -> Bool {
            {
                // Owner (07-18): navigation surface — never palm-gated;
                // noting keeps the editing-canvas window fresh.
                PencilInputPolicy.noteTouches([touch])
                return true
            }()
        }

        @objc func handleSingleTap(_ recognizer: UITapGestureRecognizer) {
            let location = recognizer.location(in: recognizer.view)
            onSingleTap(location.x)
        }

        @objc func handleDoubleTap(_ recognizer: UITapGestureRecognizer) {
            if let onDoubleTapAt {
                let location = recognizer.location(in: recognizer.view)
                onDoubleTapAt(location.x)
                return
            }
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

    final class HitFilteredView: UIView {
        var allowsHitAt: ((CGPoint) -> Bool)?

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            guard super.point(inside: point, with: event) else { return false }
            return allowsHitAt?(point) ?? true
        }
    }
}
