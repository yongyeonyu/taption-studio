import AVFoundation
import Combine
import SwiftUI
import TaptionCoreEngine
import QuartzCore
import UIKit

struct SubtitleSplitTrackpadInteractionFramePreferenceKey: PreferenceKey {
    static var defaultValue: CGRect?

    static func reduce(value: inout CGRect?, nextValue: () -> CGRect?) {
        guard let next = nextValue() else { return }
        value = value.map { $0.union(next) } ?? next
    }
}

struct TouchWidgetTrackpadInteractionFramePreferenceKey: PreferenceKey {
    static var defaultValue: CGRect?

    static func reduce(value: inout CGRect?, nextValue: () -> CGRect?) {
        guard let next = nextValue() else { return }
        value = value.map { $0.union(next) } ?? next
    }
}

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
    static let clipLabelCornerRadius: CGFloat = 4
    static let filenameHorizontalPadding: CGFloat = 5
    static let selectedFilenameTrimInset: CGFloat =
        SubtitleBoundaryArrowMetrics.visibleWidth / 2 + filenameHorizontalPadding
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
    let context: TimelinePresentationContext
    let callbacks: TimelineInteractionCallbacks
    let gestureManager: SubtitleFrameTrackGestureManager
    /// Detailed subtitle projection must use the same viewport width as the
    /// ruler/waveform lane. The global canvas keeps its overview scale but
    /// shares this panel's physical leading/trailing bounds.
    let canonicalLaneViewportWidth: CGFloat?

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale
    @Environment(\.batchCaptionQueueCoordinator) private var batchCaptionQueue
    @Environment(\.batchCaptionQueueCutExportPresentation) private var cutExportPresentation
    @Environment(\.batchCaptionQueueMode) private var isBatchCaptionQueueMode
    @Environment(\.playbackTransportFrames) private var playbackTransportFrames
    @Environment(\.appUILocalization) private var appUILocalization
    /// Owner 07-29 control column reposition (zoom toolbar + special buttons).
    @ObservedObject private var repositionController = EditorWidgetRepositionController.shared
    @StateObject private var subtitleMoveModeCoordinator = SubtitleMoveModeCoordinator()
    /// IPHN019A1 stage 2: the phone portrait key column folds away with the
    /// collapsed editing tools and returns when they are expanded.
    @ObservedObject private var phoneToolsStore = PhoneEditorToolsExpansionStore.shared

    private var isControlColumnRepositionActive: Bool {
        repositionController.isActive(.controlColumn)
    }

    init(
        context: TimelinePresentationContext,
        callbacks: TimelineInteractionCallbacks,
        gestureManager: SubtitleFrameTrackGestureManager,
        canonicalLaneViewportWidth: CGFloat? = nil
    ) {
        self.context = context
        self.callbacks = callbacks
        self.gestureManager = gestureManager
        self.canonicalLaneViewportWidth = canonicalLaneViewportWidth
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

    private var selectedSpeakerAvatarTarget: TrackpadSpeakerAvatarTarget? {
        TrackpadSpeakerAvatarTargetResolver.resolve(
            subtitles: context.subtitles,
            selectedSubtitleID: context.selectedSubtitleID,
            activeSubtitleID: context.activeSubtitleID,
            settings: context.subtitleStyleSettings
        )
    }

    private var subtitleMoveModeActions: SubtitleMoveModeActionSet {
        let manager = gestureManager
        return SubtitleMoveModeActionSet(
            begin: {
                manager.beginSubtitleMoveMode(
                    subtitles: context.subtitles,
                    videoState: context.videoState
                )
            },
            advance: { direction in
                manager.advanceSubtitleMoveMode(
                    direction: direction,
                    subtitles: context.subtitles,
                    videoState: context.videoState
                )
            },
            finish: {
                manager.finishSubtitleMoveMode(
                    subtitles: context.subtitles,
                    videoState: context.videoState
                )
            },
            cancel: {
                manager.cancelSubtitleMoveMode()
            }
        )
    }

    private func chooseSelectedSpeakerAvatarExpression(
        _ choice: SpeakerAvatarEditChoice,
        _ scope: SpeakerAvatarEditScope
    ) {
        guard let target = selectedSpeakerAvatarTarget else { return }
        callbacks.onEditSpeakerAvatar(
            target.segment.id,
            target.lineIndex,
            choice,
            scope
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
                let isPlaybackWidgetAtTop = !context.clipReorderModePresentation.isActive
                    && editorInterfaceSettings.playbackWidgetPosition.usesTopPlaybackLane
                let putsTouchWidgetAboveTimeline = context.keepsTouchWidgetVisibleDuringEditing
                    && editorInterfaceSettings.portraitKeyboardPosition == .aboveTrackpad
                // Phase 2 (batch 2026-08-04 #10): on restructured phone
                // portrait the transport pill anchors ABOVE the timeline
                // (PhoneTransportPillPlacement), so the old in-panel transport
                // lane is no longer reserved; the inline zoom strip lane below
                // the global canvas takes its place.
                let usesPhonePortraitRestructure = PhoneTransportPillPlacement.isActive(
                    isPhoneIdiom: UIDevice.current.userInterfaceIdiom == .phone,
                    editorUIMode: context.editorUIMode
                )
                let reservesPhonePlaybackTransportLane = UIDevice.current.userInterfaceIdiom == .phone
                    && isPlaybackWidgetAtTop
                    && !putsTouchWidgetAboveTimeline
                    && !usesPhonePortraitRestructure
                let usesLandscapeEditingControlColumn = !context.clipReorderModePresentation.isActive
                    && context.showsEmbeddedTouchControls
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
                // Phase 2 inline zoom strip: zoom +/- · window seconds · %
                // move out of the trackpad control column into one compact
                // strip directly under the timeline. 0 = inactive (the column
                // keeps its zoom row, ids stay unique either way).
                let phoneZoomStripLaneHeight = PhoneTimelineZoomStripPresentation.laneHeight(
                    isPhoneIdiom: UIDevice.current.userInterfaceIdiom == .phone,
                    editorUIMode: context.editorUIMode,
                    // The landscape-editing control column renders its own zoom
                    // row; never let both mount (duplicate zoom ids).
                    showsEmbeddedTouchControls: context.showsEmbeddedTouchControls
                        && !usesLandscapeEditingControlColumn
                        && !context.clipReorderModePresentation.isActive,
                    putsTouchWidgetAboveTimeline: putsTouchWidgetAboveTimeline,
                    trackpadHeight: metrics.touchWidgetHeight
                )
                let showsPhoneZoomStrip = phoneZoomStripLaneHeight > 0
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
                let clipReorderOverlayHeight = ClipReorderTouchpadLayout.presentationHeight(
                    containerHeight: max(
                        0,
                        metrics.touchWidgetHeight - phoneZoomStripLaneHeight
                    ),
                    isCompact: proxy.size.width < 600
                )
                ZStack(alignment: .topLeading) {
                    VStack(spacing: 0) {
                        if showsTouchWidgetArea, putsTouchWidgetAboveTimeline {
                            touchWidgetArea(
                                trackpadHeight: metrics.trackpadHeight,
                                totalWidth: timelineContentWidth,
                                showsControlColumn: !usesLandscapeEditingControlColumn
                                    && !context.clipReorderModePresentation.isActive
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

                        if showsPhoneZoomStrip {
                            phoneZoomStrip(
                                viewportWidth: timelineContentWidth,
                                laneHeight: phoneZoomStripLaneHeight
                            )
                        }

                        if showsTouchWidgetArea, !putsTouchWidgetAboveTimeline {
                            if metrics.playbackTransportLaneHeight > 0 {
                                Color.clear
                                    .frame(height: metrics.playbackTransportLaneHeight)
                                    .accessibilityHidden(true)
                            }
                            touchWidgetArea(
                                trackpadHeight: max(
                                    0,
                                    metrics.touchWidgetHeight - phoneZoomStripLaneHeight
                                ),
                                totalWidth: timelineContentWidth,
                                showsControlColumn: !usesLandscapeEditingControlColumn
                                    && !context.clipReorderModePresentation.isActive,
                                showsZoomToolbar: !showsPhoneZoomStrip,
                                showsPhoneCompactZoom: showsPhoneZoomStrip
                            )
                        }
                    }
                    .frame(width: timelineContentWidth, height: proxy.size.height, alignment: .topLeading)

                    if context.clipReorderModePresentation.isActive,
                       context.editorUIMode != .landscapeEditing {
                        clipReorderTouchpadArea(
                            trackpadHeight: clipReorderOverlayHeight,
                            totalWidth: timelineContentWidth
                        )
                        .frame(
                            width: timelineContentWidth,
                            height: proxy.size.height,
                            alignment: putsTouchWidgetAboveTimeline ? .top : .bottom
                        )
                        .zIndex(90)
                    }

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
            gestureManager: gestureManager,
            trackHeight: metrics.trackHeight,
            canonicalLaneViewportWidth: canonicalLaneViewportWidth,
            accentTheme: editorInterfaceSettings.accentTheme,
            paletteIdentity: editorInterfaceSettings.paletteIdentity
        )
        // S1/A4: skip whole-track body re-evaluation when the regenerated
        // context is value-equal (per-tick playhead fields excluded).
        .equatable()
        .frame(height: metrics.trackHeight)
        .helpCoreTutorialAnchor(.subtitleTrack)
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
            paletteIdentity: editorInterfaceSettings.paletteIdentity,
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
            timelineFillerState: context.timelineFillerState,
            selectedNLEClipID: context.selectedNLEClipID,
            timelineMarkers: context.timelineMarkers,
            onMarkerTap: callbacks.onJumpToTimelineMarker,
            // The root bridge is the single shared playhead across waveform
            // and subtitle lanes. The overview must not add a second line.
            showsPlayheadIndicator: false,
            prefersHighPriorityScrubGesture:
                GlobalCanvasScrubGesturePriorityPolicy.prefersHighPriority(
                    isTimelineTextEditingOrPreservingKeyboard:
                        context.isTimelineTextEditingOrPreservingKeyboard
            ),
            onUserNavigationStarted: callbacks.onUserNavigationStarted,
            onScrubFrame: { frame, finished in
                callbacks.onTrackpadPlayheadScrubToFrame(
                    frame,
                    finished,
                    .globalCanvas
                )
            }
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
        if context.clipReorderModePresentation.isActive {
            return .popupPresented
        }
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

    private func segmentToolButtons(
        viewportWidth: CGFloat,
        buttonSize: CGFloat = 28,
        textFontSize: CGFloat = 8,
        publishesTutorialAnchors: Bool = true
    ) -> some View {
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
                accessibilityLabel: "Zoom subtitle segments in",
                size: buttonSize
            ) {
                dismissPortraitEditingForTouchpadInput()
                updateZoom(viewportWidth: viewportWidth, tool: "zoom_in") {
                    context.zoomState.wrappedValue.zoomIn()
                }
            }
            .helpCoreTutorialAnchor(publishesTutorialAnchors ? .zoomIn : nil)
            SegmentToolButton(
                systemName: "minus",
                accessibilityID: "button.trackpad.zoom_out",
                accessibilityLabel: "Zoom subtitle segments out",
                size: buttonSize
            ) {
                dismissPortraitEditingForTouchpadInput()
                updateZoom(viewportWidth: viewportWidth, tool: "zoom_out") {
                    context.zoomState.wrappedValue.zoomOut()
                }
            }
            .helpCoreTutorialAnchor(publishesTutorialAnchors ? .zoomOut : nil)
            SegmentTextToolButton(
                title: editorInterfaceSettings.zoomWindowDurationDisplayText,
                accessibilityID: "button.trackpad.one_frame_scale",
                accessibilityLabel: "Show \(Int(editorInterfaceSettings.zoomWindowDurationSeconds.rounded())) seconds zoom scale",
                accentColor: editorInterfaceSettings.palette.timelineFitDurationAccent,
                borderColor: editorInterfaceSettings.palette.timelineFitDurationAccent,
                size: buttonSize,
                fontSize: textFontSize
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
            .helpCoreTutorialAnchor(publishesTutorialAnchors ? .zoomWindow : nil)
            SegmentTextToolButton(
                title: "\(percent)%",
                accessibilityID: "button.trackpad.fit_timeline",
                accessibilityLabel: "Fit timeline",
                accentColor: editorInterfaceSettings.palette.controlAccentB,
                borderColor: editorInterfaceSettings.palette.controlAccentB,
                size: buttonSize,
                fontSize: textFontSize
            ) {
                dismissPortraitEditingForTouchpadInput()
                beginZoomToolInteractionIfNeeded()
                context.zoomState.wrappedValue.fitToView(probeSource: "video_timeline_panels.fit_button")
                context.viewportState.wrappedValue.resetToFit()
                logTrackpadToolInteraction("fit_timeline")
            }
            .helpCoreTutorialAnchor(publishesTutorialAnchors ? .zoomFit : nil)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("toolbar.trackpad.zoom")
    }

    /// Phase 2 (batch 2026-08-04 #10): the phone inline zoom strip under the
    /// timeline. Same four controls, actions and accessibility ids as the
    /// trackpad control column's zoom row (which is suppressed while this is
    /// mounted), sized up to the shared minimum touch target and dressed in
    /// the batch-9 island language (controlIslandBackground + hairline).
    private func phoneZoomStrip(
        viewportWidth: CGFloat,
        laneHeight: CGFloat
    ) -> some View {
        // IPHN019A1 stage 4: the lane above the touch widget is reserved for
        // the floating transport pill (anchored by EditorCanvasView from the
        // measured touch-widget frame). Zoom and the tools toggle live in the
        // touch widget's bottom-right corner (`phoneCompactZoomOverlay`).
        Color.clear
            .frame(height: laneHeight)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// Compact zoom + tools toggle for the iPhone portrait touch widget.
    /// Same actions and accessibility ids as the former zoom strip; smaller
    /// boxes by owner request (stage 4), sitting under the key column.
    private func phoneCompactZoomOverlay(viewportWidth: CGFloat) -> some View {
        HStack(spacing: TimelineTrackpadSurfaceLayout.toolButtonSpacing) {
            segmentToolButtons(
                viewportWidth: viewportWidth,
                buttonSize: PhoneTimelineZoomStripPresentation.compactControlSize,
                textFontSize: PhoneTimelineZoomStripPresentation.compactControlFontSize,
                publishesTutorialAnchors: false
            )
            SegmentToolButton(
                systemName: phoneToolsStore.isExpanded ? "chevron.down.circle" : "ellipsis.circle",
                accessibilityID: "button.video.phoneTools",
                accessibilityLabel: appUILocalization.text(
                    phoneToolsStore.isExpanded
                        ? "Show fewer editing controls"
                        : "Show all editing controls"
                ),
                size: PhoneTimelineZoomStripPresentation.compactControlSize
            ) {
                withAnimation(.easeOut(duration: 0.18)) {
                    phoneToolsStore.toggle()
                }
            }
        }
        .padding(TaptionDesignMetrics.compactSpacing / 2)
        .background(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                style: .continuous
            )
                .fill(editorInterfaceSettings.palette.controlIslandBackground)
                .overlay(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                        style: .continuous
                    )
                        .stroke(editorInterfaceSettings.palette.cardBorder, lineWidth: 1)
                )
        )
        .padding(.horizontal, TimelineTrackpadSurfaceLayout.controlColumnTrailingInset)
        .padding(.bottom, TimelineTrackpadSurfaceLayout.controlColumnTopInset)
        .allowsHitTesting(!isTouchWidgetPopupPresented)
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
            forceCenterPlayhead: forceCenterPlayhead
        )
        logTrackpadToolInteraction(tool)
    }

    private func touchWidgetArea(
        trackpadHeight: CGFloat,
        totalWidth: CGFloat,
        showsControlColumn: Bool = true,
        showsZoomToolbar: Bool = true,
        showsPhoneCompactZoom: Bool = false
    ) -> some View {
        let routesSpecialNavigationToTextEditing = shouldRouteSpecialPreviousNextToTextEditing
        // IPHN019A1 stage 4: the special buttons stay on screen but 20% narrower
        // on iPhone (owner: "스페셜 버튼 좀 줄여 가로 폭을").
        let phoneSpecialWidthScale: CGFloat = UIDevice.current.userInterfaceIdiom == .phone ? 0.8 : 1
        let specialColumnHeight = min(
            trackpadHeight,
            TimelineTrackpadSurfaceLayout.compactControlColumnHeight
        )
        let touchWidgetVisibleHeight = trackpadHeight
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
        let showsControlColumnOnLeft = TimelineTrackpadControlColumnPolicy.showsControlColumnOnLeft(
            toolColumnSide: editorInterfaceSettings.trackpadToolColumnSide,
            forceRightForLandscapeTextEditing: forceRightControlColumnForLandscapeTextEditing
        )
        let navigationWidgetAlignment: Alignment = showsControlColumnOnLeft ? .topLeading : .topTrailing
        // The compact zoom + special card owns only its visible control-column height.
        // In portrait, overlay that card on the full-width trackpad instead of
        // reserving its width through the entire (often 600pt+) touch surface.
        // The card still intercepts its own touches; the blank area below it is
        // now part of the main drag surface.
        let usesFloatingPortraitControlColumn = showsControlColumn
            && TimelineTrackpadControlColumnPolicy.usesFloatingPortraitControlColumn(
                editorUIMode: context.editorUIMode,
                keepsTouchWidgetVisibleDuringEditing: context.keepsTouchWidgetVisibleDuringEditing
            )
        // The gesture surface always spans the full touch-widget width. The
        // zoom/special card is overlaid above it and owns only its visible
        // controls, so the empty column below the card remains trackpad input.
        let mainTrackpadWidth = totalWidth
        let specialAreaHeight = specialColumnLayout.specialAreaFrame.height
        let shouldHideLandscapeEditingBoundary = forceRightControlColumnForLandscapeTextEditing

        let trackpadMainArea = ZStack(alignment: navigationWidgetAlignment) {
                TimelineTrackpadView(
                    videoState: context.videoState,
                    totalFrames: context.timelineTotalFrames,
                    segmentBoundaryIndex: context.trackpadSegmentBoundaryIndex,
                viewportWidthOverride: totalWidth,
                showsBorder: false,
                isPlaying: context.isPlaying,
                zoomState: context.zoomState,
                viewportState: context.viewportState,
                interactionState: touchWidgetPopupInteractionState,
                forcePlayheadMovementMode: context.forceTrackpadPlayheadMovementMode,
                // Split mode reserves the live touch widget for horizontal
                // split-playhead movement plus single/double tap actions.
                allowsTwoFingerSlice: context.subtitleSplitDraft == nil,
                preservesKeyboardOnTouch: context.isTimelineTextEditingOrPreservingKeyboard,
                subtitleSplitDividerFrame: context.subtitleSplitDraft?.splitFrame,
                subtitleSplitHandle: context.subtitleSplitDraft?.trackpadHandleState,
                // Present only while the Home 최근 프로젝트 card is on screen;
                // `nil` keeps every shipped trackpad contract in force.
                homeRecentList: context.homeRecentTrackpadState,
                touchPointEdgeInset: shouldHideLandscapeEditingBoundary
                    ? 0
                    : TimelineTrackpadDotPattern.edgeInset,
                onTouchShouldDismissEditing: callbacks.onTrackpadTouchShouldDismissEditing,
                onCanonicalPlayheadFrameChanged: { frame, finished in
                    dismissPortraitEditingForTouchpadInput()
                    // The touch widget already centers its viewport locally.
                    // Route its playhead frame through the detailed trackpad
                    // navigation path so subtitle selection crosses boundaries
                    // while the finger is still down.
                    callbacks.onTrackpadPlayheadScrubToFrame(
                        frame,
                        finished,
                        .touchWidget
                    )
                },
                onSubtitleSplitDividerFrameChanged: callbacks.onSubtitleSplitDividerScrubToFrame,
                onSubtitleSplitHandleCursorChanged: callbacks.onSubtitleSplitHandleCursorScrub,
                onHomeRecentHighlightChanged: callbacks.onHomeRecentHighlightScrub,
                onHomeRecentOpenHighlighted: callbacks.onHomeRecentOpenHighlighted,
                onTrackpadSingleTap: {
                    if subtitleMoveModeCoordinator.finishIfActive() {
                        return
                    }
                    callbacks.onTrackpadSingleTap()
                },
                onTrackpadDoubleTap: { frame in
                    dismissPortraitEditingForTouchpadInput()
                    callbacks.onTrackpadDoubleTap(frame)
                },
                onTrackpadTwoFingerTapTriggered: callbacks.onTrackpadTwoFingerTapTriggered,
                onTrackpadHistoryAction: callbacks.onTrackpadHistoryAction,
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
                onCanonicalPreciseScrubFrame: { frame, finished in
                    dismissPortraitEditingForTouchpadInput()
                    callbacks.onTrackpadPlayheadScrubToFrame(
                        frame,
                        finished,
                        .touchWidget
                    )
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
            .allowsHitTesting(!context.clipReorderModePresentation.isActive)

        }
        .frame(width: mainTrackpadWidth, height: trackpadHeight)
        // Owner 2026-09-16: the trackpad's own `?` badge is REMOVED. It sat on
        // the app's busiest scrub surface, and its 34-slide gesture guide now
        // lives in the main Help screen (하단 메뉴 › 도움말) next to every other
        // feature instead of behind a second, partial entry point.
        let trackpadZoomToolbar = segmentToolButtons(viewportWidth: totalWidth)
            .frame(width: specialColumnLayout.zoomToolbarFrame.width, alignment: .trailing)
            .allowsHitTesting(
                !isTouchWidgetPopupPresented
                    && !context.clipReorderModePresentation.isActive
            )
        let trackpadSpecialArea =
            ZStack(alignment: .topLeading) {
                TrackpadSpecialTouchAreaView(
                    isVideoLoaded: context.isVideoLoaded,
                    isPlaying: context.isPlaying,
                    isSelectedSubtitleLoopPlaybackActive: context.isSelectedSubtitleLoopPlaybackActive,
                    mode: voiceSurfaceState.specialMode,
                    showsRecordPremiumBadge: !context.isPremiumActive,
                    isEnabled: routesSpecialNavigationToTextEditing || voiceSurfaceState.specialAreaRemainsEnabled,
                    isEditingText: routesSpecialNavigationToTextEditing,
                    subtitleMoveModeActions: routesSpecialNavigationToTextEditing
                        ? nil
                        : subtitleMoveModeActions,
                    subtitleMoveModeCoordinator: subtitleMoveModeCoordinator,
                    onTogglePlayback: togglePlaybackFromSpecialArea,
                    onToggleSelectedSubtitleLoopPlayback: toggleSelectedSubtitleLoopPlaybackFromSpecialArea,
                    onTabTiming: {
                        dismissPortraitEditingForTouchpadInput()
                        callbacks.onOpenMarkerMemo()
                        logTrackpadSpecialAction("marker_memo")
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
                    speakerAvatarTarget: selectedSpeakerAvatarTarget,
                    onChooseSpeakerAvatarExpression: chooseSelectedSpeakerAvatarExpression,
                    // Owner 07-29: 1s hold on the special area's play button.
                    onEnterControlColumnReposition: {
                        repositionController.activate(.controlColumn)
                    },
                    isClipReorderModeActive: context.clipReorderModePresentation.isActive,
                    canBeginClipReorderMode:
                        context.nleTimelineClips.filter(\.isVideoTimelineClip).count > 1,
                    onBeginClipReorderMode: {
                        callbacks.onBeginNLEClipReorderMode(context.selectedNLEClipID)
                    },
                    canEditSelectedClipTransition:
                        context.selectedNLEClipTransitionPair != nil,
                    onEditSelectedClipTransition:
                        callbacks.onEditSelectedNLEClipTransition,
                    canUndo: context.canUndoSubtitleEdit,
                    undoCount: context.subtitleUndoCount,
                    onUndo: {
                        _ = callbacks.onTrackpadHistoryAction(.undo)
                    },
                    canRedo: context.canRedoSubtitleEdit,
                    onRedo: {
                        _ = callbacks.onTrackpadHistoryAction(.redo)
                    }
                )
            }
            .frame(width: specialColumnLayout.specialAreaFrame.width * phoneSpecialWidthScale, height: specialAreaHeight)
            .helpCoreTutorialAnchor(.specialColumn)

        let trackpadControlColumn = VStack(alignment: .trailing, spacing: TimelineTrackpadSurfaceLayout.controlColumnSpacing) {
            // Phase 2: while the phone inline zoom strip is active it owns the
            // zoom controls (and their accessibility ids); the column keeps
            // only the special buttons so `button.trackpad.zoom_*` stay unique.
            if showsZoomToolbar {
                trackpadZoomToolbar
            }
            trackpadSpecialArea
            Spacer(minLength: 0)
        }
        .padding(.top, TimelineTrackpadSurfaceLayout.controlColumnTopInset)
        // Owner: the zoom/special column keeps a right margin equal to its
        // top inset instead of hugging the screen edge.
        .padding(.trailing, TimelineTrackpadSurfaceLayout.controlColumnTrailingInset)
        .frame(width: specialColumnLayout.controlColumnFrame.width * phoneSpecialWidthScale, height: specialColumnHeight, alignment: .top)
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
            "column_text_nav",
            routesSpecialNavigationToTextEditing ? "text_nav" : "normal",
            context.isSoftwareKeyboardVisibleDuringEditing ? "keyboard" : "no_keyboard"
        ].joined(separator: "|")

        return ZStack(alignment: .topLeading) {
            trackpadMainArea
            if showsControlColumn {
                trackpadControlColumn
                    .frame(maxHeight: .infinity, alignment: .top)
                    .frame(
                        maxWidth: .infinity,
                        alignment: showsControlColumnOnLeft ? .topLeading : .topTrailing
                    )
            }

            if showsPhoneCompactZoom {
                phoneCompactZoomOverlay(viewportWidth: totalWidth)
                    .frame(
                        maxWidth: .infinity,
                        maxHeight: .infinity,
                        alignment: showsControlColumnOnLeft ? .bottomTrailing : .bottomLeading
                    )
            }

            if isBatchCaptionQueueMode, let queue = batchCaptionQueue {
                GeometryReader { proxy in
                    let container = proxy.frame(in: .global)
                    let isPortraitMode = context.editorUIMode?.isPortrait == true
                    let controlColumnFrame = showsControlColumn ? CGRect(
                        x: showsControlColumnOnLeft ? container.minX
                            : container.maxX - specialColumnLayout.controlColumnFrame.width,
                        y: container.minY,
                        width: specialColumnLayout.controlColumnFrame.width,
                        height: specialColumnHeight
                    ) : nil
                    let layout = BatchCaptionQueuePanelLayout.resolve(
                        container: container,
                        transportFrames: playbackTransportFrames,
                        controlColumnWidth: showsControlColumn ? specialColumnLayout.controlColumnFrame.width : 0,
                        prefersTrailing: showsControlColumnOnLeft,
                        isCollapsed: queue.isCollapsed,
                        prefersWideRows: isPortraitMode,
                        gap: TaptionPopupMetrics.actionSpacing,
                        minimumTouchHeight: TaptionControlMetrics.minimumTouchTargetHeight,
                        controlColumnFrame: controlColumnFrame
                    )
                    if !layout.frame.isEmpty {
                        BatchCaptionQueuePanelView(
                            coordinator: queue,
                            collapsedHeight: layout.collapsedHeight,
                            availableHeight: layout.frame.height,
                            availableWidth: layout.frame.width,
                            isPortraitMode: isPortraitMode,
                            cutExportIsRunning: cutExportPresentation.isRunning,
                            cutExportProgress: cutExportPresentation.progress,
                            onCancelCutExport: cutExportPresentation.cancel,
                            outputIsRunning: cutExportPresentation.outputIsRunning,
                            outputProgress: cutExportPresentation.outputProgress,
                            onCancelOutput: cutExportPresentation.outputCancel
                        )
                        .frame(width: layout.frame.width, height: layout.frame.height, alignment: .top)
                        .position(
                            x: layout.frame.midX - container.minX,
                            y: layout.frame.midY - container.minY
                        )
                    }
                }
                .zIndex(90)
            }

            if !context.clipReorderModePresentation.isActive,
               TouchWidgetDraftDismissPolicy.showsSilenceDraftDismissOverlay(
                hasSilencePlayheadAddDraft: context.silencePlayheadAddDraft != nil
            ) {
                EditorTapDismissOverlay(onDismiss: callbacks.onCancelSilencePlayheadAdd)
            }

        }
        .frame(height: touchWidgetVisibleHeight, alignment: .top)
        .background {
            GeometryReader { trackpadProxy in
                let frame = trackpadProxy.frame(in: .global)
                Color.clear
                    .preference(
                        key: TouchWidgetTrackpadInteractionFramePreferenceKey.self,
                        value: frame
                    )
                    .preference(
                        key: SubtitleSplitTrackpadInteractionFramePreferenceKey.self,
                        value: context.subtitleSplitDraft == nil ? nil : frame
                    )
            }
        }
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
            if ClipReorderTouchWidgetChromePolicy.showsBoundary(
                isClipReorderModeActive: context.clipReorderModePresentation.isActive,
                isOtherwiseHidden: shouldHideLandscapeEditingBoundary
            ) {
                Rectangle()
                    .strokeBorder(editorInterfaceSettings.palette.touchWidgetBorder, lineWidth: 1)
                    .frame(width: totalWidth, height: trackpadHeight - 1)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .top) {
            if ClipReorderTouchWidgetChromePolicy.showsBoundary(
                isClipReorderModeActive: context.clipReorderModePresentation.isActive,
                isOtherwiseHidden: shouldHideLandscapeEditingBoundary
            ) {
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
                usesFloatingTextNavigationWidget: false,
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
                usesFloatingTextNavigationWidget: false,
                routesSpecialNavigationToTextEditing: routesSpecialNavigationToTextEditing
            )
        }
    }

    private func clipReorderTouchpadArea(
        trackpadHeight: CGFloat,
        totalWidth: CGFloat
    ) -> some View {
        ClipReorderTouchpadView(
            filmstripTopInset: 0,
            onSelect: callbacks.onSelectNLEClipReorderThumbnail,
            onSelectSubtitle: { callbacks.onSelectSubtitleSegment($0, nil) },
            onMove: callbacks.onMoveNLEClipReorderThumbnail,
            onDragEnded: callbacks.onEndNLEClipReorderThumbnailDrag,
            onReset: callbacks.onResetNLEClipReorderMode,
            onCancel: callbacks.onCancelNLEClipReorderMode,
            onConfirm: callbacks.onConfirmNLEClipReorderMode,
            onDelete: callbacks.onDeleteSelectedNLEClipInReorderMode,
            canUndo: context.canUndoSubtitleEdit,
            onUndo: { _ = callbacks.onTrackpadHistoryAction(.undo) },
            canRedo: context.canRedoSubtitleEdit,
            onRedo: { _ = callbacks.onTrackpadHistoryAction(.redo) }
        )
        .frame(width: totalWidth, height: trackpadHeight)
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
            totalSize: CGSize(width: totalWidth, height: effectiveTrackpadHeight),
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
        let showsControlColumnOnLeft = TimelineTrackpadControlColumnPolicy.showsControlColumnOnLeft(
            toolColumnSide: editorInterfaceSettings.trackpadToolColumnSide,
            forceRightForLandscapeTextEditing: forceRightControlColumnForLandscapeTextEditing
        )
        let trackpadZoomToolbar = segmentToolButtons(viewportWidth: totalWidth)
            .frame(width: layout.zoomToolbarFrame.width, alignment: .trailing)
            .allowsHitTesting(
                !isTouchWidgetPopupPresented
                    && !context.clipReorderModePresentation.isActive
            )
        let trackpadSpecialArea = TrackpadSpecialTouchAreaView(
            isVideoLoaded: context.isVideoLoaded,
            isPlaying: context.isPlaying,
            isSelectedSubtitleLoopPlaybackActive: context.isSelectedSubtitleLoopPlaybackActive,
            mode: voiceSurfaceState.specialMode,
            showsRecordPremiumBadge: !context.isPremiumActive,
            isEnabled: routesSpecialNavigationToTextEditing || voiceSurfaceState.specialAreaRemainsEnabled,
            isEditingText: routesSpecialNavigationToTextEditing,
            subtitleMoveModeActions: routesSpecialNavigationToTextEditing
                ? nil
                : subtitleMoveModeActions,
            subtitleMoveModeCoordinator: subtitleMoveModeCoordinator,
            onTogglePlayback: togglePlaybackFromSpecialArea,
            onToggleSelectedSubtitleLoopPlayback: toggleSelectedSubtitleLoopPlaybackFromSpecialArea,
            onTabTiming: {
                dismissPortraitEditingForTouchpadInput()
                callbacks.onOpenMarkerMemo()
                logTrackpadSpecialAction("marker_memo")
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
            speakerAvatarTarget: selectedSpeakerAvatarTarget,
            onChooseSpeakerAvatarExpression: chooseSelectedSpeakerAvatarExpression,
            isClipReorderModeActive: context.clipReorderModePresentation.isActive,
            canBeginClipReorderMode:
                context.nleTimelineClips.filter(\.isVideoTimelineClip).count > 1,
            onBeginClipReorderMode: {
                callbacks.onBeginNLEClipReorderMode(context.selectedNLEClipID)
            },
            canEditSelectedClipTransition:
                context.selectedNLEClipTransitionPair != nil,
            onEditSelectedClipTransition:
                callbacks.onEditSelectedNLEClipTransition,
            canUndo: context.canUndoSubtitleEdit,
            undoCount: context.subtitleUndoCount,
            onUndo: {
                _ = callbacks.onTrackpadHistoryAction(.undo)
            },
            canRedo: context.canRedoSubtitleEdit,
            onRedo: {
                _ = callbacks.onTrackpadHistoryAction(.redo)
            }
        )
        .frame(width: layout.specialAreaFrame.width, height: layout.specialAreaFrame.height)
        .helpCoreTutorialAnchor(.specialColumn)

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
        "control_column"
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
