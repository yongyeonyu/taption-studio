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
        TimelineFrameXTransform(
            contentWidth: max(contentWidth, viewportWidth),
            totalFrames: totalFrames
        ).contentX(forFrame: frame)
    }

    static func clipGeometry(
        startFrame: Int,
        endFrame: Int,
        totalFrames: Int,
        layout: TimelineViewportLayout
    ) -> ClipGeometry {
        let transform = TimelineFrameXTransform(
            contentWidth: max(layout.contentWidth, layout.viewportWidth),
            totalFrames: totalFrames
        )
        let startX = transform.contentX(forFrame: startFrame)
        let endX = transform.contentX(forFrame: endFrame)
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

    /// One full-height surface owns the selected clip highlight. The filename
    /// rail stays transparent so it cannot split the waveform into separately
    /// tinted upper/lower bands.
    static var selectedClipWaveformSurface: Color {
        let theme = EditorAccentThemeRuntime.currentTheme
        return theme.clipEmphasis.opacity(theme.prefersLightAppearance ? 0.24 : 0.20)
    }

    static var selectedClipBoxStroke: Color {
        EditorAccentThemeRuntime.currentTheme.clipEmphasis
    }

    static let selectedClipBoxStrokeLineWidth: CGFloat = 1.5
    static let movingClipBoxStrokeLineWidth: CGFloat = 2
    static let clipLabelCornerRadius: CGFloat = 4
    static let filenameHorizontalPadding: CGFloat = 5
    static let selectedFilenameTrimInset: CGFloat =
        SubtitleBoundaryArrowMetrics.visibleWidth / 2 + filenameHorizontalPadding
    static let reorderInsertionGuideWidth: CGFloat = 3
    static let reorderInsertionGuideDash: [CGFloat] = [5, 4]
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
    @Environment(\.displayScale) private var displayScale
    /// Owner 07-29 control column reposition (zoom toolbar + special buttons).
    @ObservedObject private var repositionController = EditorWidgetRepositionController.shared

    private var isControlColumnRepositionActive: Bool {
        repositionController.isActive(.controlColumn)
    }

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

    /// Which surface's `?` help popup is showing, if any. `nil` = no popup.
    @State private var presentedContextHelpSurface: ContextHelpBadgePolicy.Surface?

    /// Bottom corner the trackpad `?` badge occupies — always the complement of
    /// the special-button column, derived (never re-decided) from the same
    /// setting the column reads.
    private var trackpadContextHelpAlignment: Alignment {
        ContextHelpBadgePolicy.trackpadBadgeSide(
            toolColumnSide: editorInterfaceSettings.trackpadToolColumnSide,
            forceRightForLandscapeTextEditing: forceRightControlColumnForLandscapeTextEditing
        ) == .leading ? .bottomLeading : .bottomTrailing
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
        // Presented app-modally rather than as a local `.overlay`: this panel is
        // only a few hundred points tall, so an in-place overlay would be clipped
        // by the timeline stack. `.presentationBackground(.clear)` keeps the
        // editor visible behind the popup's own scrim so it still reads as a
        // popup, not as a screen change.
        .fullScreenCover(item: $presentedContextHelpSurface) { surface in
            ContextHelpPopupView(surface: surface) {
                presentedContextHelpSurface = nil
            }
            .presentationBackground(.clear)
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
            zoomState: context.zoomState,
            viewportState: context.viewportState,
            followsPlaybackCentered: context.followsPlaybackCentered,
            isPlaying: context.playbackClockIsPlaying,
            nleTimelineClips: context.nleTimelineClips,
            selectedNLEClipID: context.selectedNLEClipID,
            timelineMarkers: context.timelineMarkers,
            onMarkerTap: callbacks.onJumpToTimelineMarker,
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
            zoomState: context.zoomState.wrappedValue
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
                    // The touch widget already centers its viewport locally.
                    // Route its playhead frame through the detailed trackpad
                    // navigation path so subtitle selection crosses boundaries
                    // while the finger is still down. The global-canvas
                    // overview path intentionally defers selection at fit zoom
                    // and therefore must not own this surface.
                    callbacks.onTrackpadPlayheadScrubToFrame(frame, finished)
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
        // Owner 2026-07-29: the trackpad help "?" sits in the bottom corner
        // OPPOSITE the special-button column, so flipping the tool column in
        // Settings moves the badge with it. The side is derived from the same
        // `trackpadToolColumnSide` input the column itself reads — see
        // `ContextHelpBadgePolicy.trackpadBadgeSide`, whose test fails if the two
        // ever land on the same side.
        //
        // The badge is an ordinary SwiftUI button layered over the trackpad's
        // touch surface (same pattern as the automation replay control inside
        // `TimelineTrackpadView`), so it takes only the taps that land on its own
        // 30pt box; drags starting anywhere else still scrub. Unlike the ruler
        // badge there is no blocking UIKit scrub overlay here, so no exclusion
        // rect is needed — see
        // `ContextHelpBadgePolicy.timelineSegmentsBadgeScrubExclusionRects`
        // for the case that does.
        .overlay(alignment: trackpadContextHelpAlignment) {
            ContextHelpBadgeButton(surface: .trackpad) {
                presentedContextHelpSurface = .trackpad
            }
            .padding(ContextHelpBadgePolicy.edgeInset)
            .allowsHitTesting(!isTouchWidgetPopupPresented)
        }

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
                    },
                    // Owner 07-29: 1s hold on the special area's play button.
                    onEnterControlColumnReposition: {
                        repositionController.activate(.controlColumn)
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
        // Owner 07-29: the activated border wraps the WHOLE column — zoom widget
        // included ("줌위젯까지 하이라이트"), which is already one
        // `controlColumnFrame` with the special buttons.
        .overlay {
            if isControlColumnRepositionActive {
                Rectangle()
                    .stroke(editorInterfaceSettings.palette.accentPrimary, lineWidth: 2)
                    .allowsHitTesting(false)
            }
        }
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
        .overlay {
            if isControlColumnRepositionActive, showsControlColumn {
                let columnWidth = specialColumnLayout.controlColumnFrame.width
                let destinationCenterX = showsControlColumnOnLeft
                    ? totalWidth - columnWidth / 2
                    : columnWidth / 2
                WidgetRepositionDestinationGuide(
                    axis: .horizontal,
                    offset: destinationCenterX - totalWidth / 2,
                    isSnapped: repositionController.snapState == .snapped,
                    displayScale: displayScale
                )
            }
        }
        .modifier(
            WidgetRepositionDragModifier(
                isActive: isControlColumnRepositionActive && showsControlColumn,
                translation: { $0.width },
                plan: WidgetRepositionDragPlan(
                    destinationOffset: (showsControlColumnOnLeft ? 1 : -1)
                        * max(1, totalWidth - specialColumnLayout.controlColumnFrame.width),
                    commit: {
                        callbacks.onCommitTrackpadToolColumnSide(
                            showsControlColumnOnLeft ? .right : .left
                        )
                    }
                ),
                controller: repositionController
            )
        )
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
    @Environment(\.appUILocalization) private var appUILocalization

    private var selectedDescriptor: WhisperRecognitionModelDescriptor? {
        WhisperRecognitionModelCatalog.descriptor(for: state.selectedModelID)
    }

    private var selectedModelCanDownload: Bool {
        WhisperRecognitionMenuPresentation.canDownloadModel(state.selectedModelID)
    }

    private var selectedModelCanDelete: Bool {
        WhisperRecognitionMenuPresentation.canDeleteModel(state.selectedModelID)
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
            Section(appUILocalization.text("Recognition Model")) {
                ForEach(WhisperRecognitionModelCatalog.unifiedDescriptors, id: \.id) { descriptor in
                    Button {
                        onSelectModel(descriptor.id)
                    } label: {
                        Label(
                            modelTitle(for: descriptor),
                            systemImage: state.slot(for: descriptor.id) != nil
                                ? "checkmark.circle.fill"
                                : "circle"
                        )
                    }
                    .disabled(
                        !WhisperRecognitionMenuPresentation.isModelSelectable(descriptor.id)
                    )
                }
            }
            Section(appUILocalization.text("Model Files")) {
                Button {
                    onDownloadModel()
                } label: {
                    Label(appUILocalization.text("Download Model"), systemImage: "arrow.down.circle")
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
                        Label(appUILocalization.text("Update Model"), systemImage: "arrow.triangle.2.circlepath")
                    }
                    .disabled(!selectedModelCanDownload || isModelOperationBusy || state.isRecognitionRunning)
                }

                Button(role: .destructive) {
                    onDeleteModel()
                } label: {
                    Label(appUILocalization.text("Delete Model"), systemImage: "trash")
                }
                .disabled(!selectedModelCanDelete || isModelOperationBusy || state.isRecognitionRunning)
            }
            Section(appUILocalization.text("Auto Caption")) {
                if showsSTT2CandidateControls {
                    Toggle(
                        appUILocalization.text("Use STT2"),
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
                    Label(appUILocalization.text("Start Auto Caption"), systemImage: "waveform.badge.mic")
                }
                .disabled(!canStartRecognition)

                Button {
                    onStopRecognition()
                } label: {
                    Label(appUILocalization.text("Stop Auto Caption"), systemImage: "stop.circle")
                }
                .disabled(!state.isRecognitionRunning)
            }
            Section {
                Text(appUILocalization.text(selectedModelStatusText))
                if let modelVersionStatusText {
                    Text(appUILocalization.text(modelVersionStatusText))
                }
                Text(appUILocalization.text(state.detailText))
                if showsSTT2CandidateControls {
                    Text(appUILocalization.text(state.compactEnsembleStatusText))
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
        .accessibilityLabel(appUILocalization.text("Auto Caption"))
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
