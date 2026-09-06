import SwiftUI
import AVFoundation
import Combine
import TaptionCoreEngine

nonisolated enum EditorThemePreviewLayout {
    static let iPadLandscapeCanvasSize = CGSize(width: 1024, height: 768)
    static let iPadLandscapeAspectRatio: CGFloat =
        iPadLandscapeCanvasSize.width / iPadLandscapeCanvasSize.height

    static func aspectFitScale(
        contentSize: CGSize = iPadLandscapeCanvasSize,
        viewportSize: CGSize
    ) -> CGFloat {
        guard contentSize.width.isFinite,
              contentSize.height.isFinite,
              viewportSize.width.isFinite,
              viewportSize.height.isFinite,
              contentSize.width > 0,
              contentSize.height > 0,
              viewportSize.width > 0,
              viewportSize.height > 0 else {
            return 1
        }
        return min(
            viewportSize.width / contentSize.width,
            viewportSize.height / contentSize.height
        )
    }

    static func boundedOffset(
        _ value: CGSize,
        viewportSize: CGSize,
        fittedScale: CGFloat,
        zoomScale: CGFloat
    ) -> CGSize {
        guard viewportSize.width > 0, viewportSize.height > 0 else { return .zero }
        let renderedWidth = iPadLandscapeCanvasSize.width * fittedScale * zoomScale
        let renderedHeight = iPadLandscapeCanvasSize.height * fittedScale * zoomScale
        let maximumX = max(0, (renderedWidth - viewportSize.width) / 2)
        let maximumY = max(0, (renderedHeight - viewportSize.height) / 2)
        return CGSize(
            width: min(maximumX, max(-maximumX, value.width)),
            height: min(maximumY, max(-maximumY, value.height))
        )
    }
}

/// A read-only editor preview laid out by the same iPad landscape geometry
/// policy as the app and rendered through the regular app palette adapters.
struct EditorThemePreviewScene: View {
    let settings: EditorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @State private var scale: CGFloat = 1
    @State private var committedScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var committedOffset: CGSize = .zero
    @State private var viewportSize: CGSize = .zero

    private var palette: EditorChromePalette { settings.palette }
    private var percent: Int { Int((scale * 100).rounded()) }

    @StateObject private var fixture = EditorThemePreviewFixture()
    private static let previewEditorLayout =
        EditorWidgetLayoutBuilder.makePadLandscapeLayout(
            for: EditorThemePreviewLayout.iPadLandscapeCanvasSize,
            hasTopBanner: false,
            layoutPreference: nil,
            sourceAspectRatio: 16.0 / 9.0
        )

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(previewText(AppUIStrings.settingsAccentThemePreviewTitle))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.primaryText)
                Spacer(minLength: 2)
                Button(previewText(AppUIStrings.settingsAccentThemePreviewFitTitle), action: fit)
                Button(previewText(AppUIStrings.settingsAccentThemePreviewResetTitle), action: reset)
                Button(action: zoomIn) {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(previewText(AppUIStrings.settingsAccentThemePreviewZoomInTitle))
                Button(action: zoomOut) {
                    Image(systemName: "minus")
                }
                .accessibilityLabel(previewText(AppUIStrings.settingsAccentThemePreviewZoomOutTitle))
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(palette.primaryText)

            previewViewport
        }
        .padding(10)
        .background(palette.panelBackground)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(palette.border, lineWidth: 1)
        )
    }

    private var previewViewport: some View {
        GeometryReader { proxy in
            let fittedScale = EditorThemePreviewLayout.aspectFitScale(
                viewportSize: proxy.size
            )

            ZStack {
                palette.surfaceRecessed

                previewContent
                    .scaleEffect(fittedScale * scale)
                    .offset(offset)
                    .accessibilityHidden(true)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .contentShape(Rectangle())
            .gesture(
                MagnificationGesture()
                    .onChanged { value in
                        scale = boundedScale(committedScale * value)
                        offset = EditorThemePreviewLayout.boundedOffset(
                            offset,
                            viewportSize: proxy.size,
                            fittedScale: fittedScale,
                            zoomScale: scale
                        )
                    }
                    .onEnded { _ in
                        committedScale = scale
                        committedOffset = offset
                    }
            )
            .simultaneousGesture(
                DragGesture()
                    .onChanged { value in
                        offset = EditorThemePreviewLayout.boundedOffset(
                            CGSize(
                                width: committedOffset.width + value.translation.width,
                                height: committedOffset.height + value.translation.height
                            ),
                            viewportSize: proxy.size,
                            fittedScale: fittedScale,
                            zoomScale: scale
                        )
                    }
                    .onEnded { _ in committedOffset = offset }
            )
            .onAppear { updateViewportSize(proxy.size) }
            .onChange(of: proxy.size) { _, newSize in
                updateViewportSize(newSize)
            }
        }
        .aspectRatio(EditorThemePreviewLayout.iPadLandscapeAspectRatio, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .clipped()
        .background(palette.surfaceRecessed)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(previewText(AppUIStrings.settingsAccentThemePreviewAccessibilityLabel))
        .accessibilityValue(
            appUILocalization.text(
                AppUIStrings.settingsAccentThemePreviewZoomValueTemplate,
                replacements: ["{percent}": String(percent)]
            )
        )
        .accessibilityIdentifier("preview.settings.custom_theme.ipad_landscape")
    }

    private var previewContent: some View {
        ZStack(alignment: .topLeading) {
            palette.appBackground
            EditorLayoutTransientPreviewHost(
                committedSpecs: Self.previewEditorLayout.specs,
                committedLayout: Self.previewEditorLayout,
                isEditing: false,
                hidesCornerHandle: false,
                content: { spec, _, _ in
                    switch spec.kind {
                    case .subtitleEditor: return AnyView(previewSubtitlePanel)
                    case .videoPlayer: return AnyView(playerPreview)
                    case .waveform: return AnyView(timelinePreview)
                    case .subtitleSegments: return AnyView(previewSegmentsPanel)
                    case .bottomMenu: return AnyView(touchControlsPreview)
                    case .keyboardEditBar: return AnyView(EmptyView())
                    }
                },
                onPreferenceCommitted: { _ in }
            )
            playheadPreview
        }
        .frame(
            width: EditorThemePreviewLayout.iPadLandscapeCanvasSize.width,
            height: EditorThemePreviewLayout.iPadLandscapeCanvasSize.height
        )
        .background(palette.appBackground)
        .clipped()
        .environment(\.editorInterfaceSettings, settings)
        .environment(\.horizontalSizeClass, .regular)
        .environment(\.verticalSizeClass, .regular)
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private var playheadPreview: some View {
        let waveformFrame = previewFrame(for: .waveform)
        let segmentsFrame = previewFrame(for: .subtitleSegments)
        let trackGeometry = TimelineSubtitleTrackGeometry.resolve(
            subtitleSegmentsFrame: segmentsFrame, editorInterfaceSettings: settings
        )
        if let bridge = TimelinePlayheadBridgeLayout.resolve(
            waveformFrame: waveformFrame, subtitleSegmentsFrame: segmentsFrame,
            trackGeometry: trackGeometry, waveformVerticalScale: 1
        ) {
            let viewport = TimelineViewportLayout.make(
                viewportWidth: waveformFrame.width,
                currentFrame: fixture.videoState.currentFrame,
                totalFrames: fixture.videoState.totalFrames,
                zoomState: TimelineZoomState()
            )
            TimelinePlayheadOverlayView(
                playheadBridge: TimelinePlayheadBridge(
                    xPosition: viewport.playheadScreenX, topY: bridge.topY, bottomY: bridge.bottomY
                ),
                waveformWidgetFrame: waveformFrame, subtitleSegmentsWidgetFrame: segmentsFrame,
                videoState: fixture.videoState, playTimePublisher: fixture.playTimePublisher,
                timelineTotalFrames: fixture.videoState.totalFrames,
                timelineSubtitles: previewSubtitles, timelineSubtitlesRevision: 0,
                nleTimelineClips: fixture.clips, nleTimelineClipsRevision: 0,
                selectedNLEClipID: nil, currentPlayheadVisualState: .normal,
                showsBridgeLine: true, trackpadSliceVisualOffsetY: 0, sliceEditTarget: .subtitle,
                playheadScrubLayout: viewport,
                activeSubtitleText: previewText(AppUIStrings.settingsAccentThemePreviewSubtitle),
                isPlaying: false,
                onBeginSliceDrag: {}, onSliceDragActivityChanged: { _ in },
                onBeginPlayheadScrub: {}, onPlayheadScrubActivityChanged: { _ in },
                onScrubPlayheadFrame: { _, _ in }, requestSubtitleSplit: { _, _ in },
                requestSilencePlayheadAdd: { _, _ in }, requestNLEClipSplit: { _, _ in },
                requestNLEClipBoundaryDelete: { _ in }, requestSubtitleDelete: { _ in },
                requestSilenceDelete: { _ in }, onSliceDragOffsetChanged: { _ in },
                onRequestFrameJump: {}
            )
        }
    }

    private func previewFrame(for kind: EditorWidgetKind) -> CGRect {
        Self.previewEditorLayout.specs.first { $0.kind == kind }?.frame ?? .zero
    }

    private var previewSubtitles: [SubtitleSegment] {
        fixture.subtitles.map { segment in
            segment.updatingText(previewText(AppUIStrings.settingsAccentThemePreviewSubtitle))
        }
    }

    private var previewSubtitlePanel: some View {
        SubtitleEditorPanelView(
            subtitles: previewSubtitles,
            subtitlesRevision: 0,
            committedPresentationCoordinator: fixture.committedPresentation,
            sourceName: fixture.videoState.sourceName,
            subtitleSourceFilename: "Taption.srt",
            isPlaying: false,
            showsPlaybackSelectionChrome: true,
            activeSubtitleID: fixture.subtitles.first?.id,
            selectedSubtitleID: fixture.subtitles.first?.id,
            visibleTarget: nil,
            navigationFocusFrame: nil,
            overlappingSubtitleIDs: [],
            subtitleLintFindings: [:],
            unsavedSubtitleChanges: .empty,
            subtitleStyleSettings: .desktopDefault,
            isPremiumActive: true,
            showsSpeakerIcon: false,
            allowsEditing: false,
            onSelectSubtitle: { _ in },
            onEditText: { _, _ in },
            onRequestTimeTagEdit: { _ in },
            onDeleteRow: { _ in },
            onDeleteSilenceSegment: { _ in },
            onSplitSilenceSegment: { _ in },
            onAddSubtitleFromSilenceSegment: { _ in },
            onCloseSubtitles: {},
            activeEditingSubtitleEditorID: nil,
            focusedSubtitleEditorID: nil,
            suppressRowTextFocus: true,
            allowsActiveAutoScroll: false,
            scrollFollowSource: .none,
            keyboardNavigationController: fixture.keyboardNavigation,
            onDismissEditingTouch: {},
            onBeginTextEditing: { _ in },
            onTextFocusChanged: { _, _ in },
            onKeyboardEscapePressed: {}
        )
    }

    private var playerPreview: some View {
        VideoPlayerPanelView(
            player: fixture.player,
            videoState: fixture.videoState,
            videoCanvasDisplaySettings: TaptionFactoryDefaults.current.videoCanvasDisplay,
            isVideoLoaded: fixture.player != nil,
            isPlaying: false,
            playTimePublisher: fixture.playTimePublisher,
            activeSubtitleText: previewText(AppUIStrings.settingsAccentThemePreviewSubtitle),
            subtitleStyleSettings: .desktopDefault,
            activeSubtitleSegment: previewSubtitles.first,
            isPremiumActive: true,
            inputEnabled: false,
            shouldInterceptEditingDismiss: false,
            onDismissEditingTouch: {},
            preservesKeyboardOnTouch: false,
            onKeyboardPreservingTouchBegan: {},
            onKeyboardPreservingTouchEnded: {},
            onTogglePlayback: {},
            onSeekZero: {},
            onRequestFrameJump: {},
            projectDisplayName: "Taption",
            onUpdateVideoCanvasDisplaySettings: { _ in },
            onApplyVideoCanvasDisplaySettingsToAllClips: { _ in },
            onPrepareNonTextPopupPresentation: { _ in },
            onRequestVideoInfo: {},
            clipDeletionConfirmation: nil,
            allowsVideoClose: true,
            showsContextHelpBadge: true,
            onCloseVideo: {},
            onDeleteNLEClip: {}
        )
    }

    private var timelinePreview: some View {
        WaveformPanelView(
            presentationStore: fixture.waveform,
            clipTrimLivePreviewStore: fixture.clipTrimPreview,
            speechRanges: [],
            isPlayheadSnapped: false,
            videoState: fixture.videoState,
            timelineTotalFrames: fixture.videoState.totalFrames,
            isPlaying: false,
            followsPlaybackCentered: false,
            playheadVisualState: .normal,
            onRequestFrameJump: {},
            zoomState: .constant(TimelineZoomState()),
            viewportState: .constant(TimelineViewportState()),
            onUserNavigationStarted: {},
            onPlayheadScrubActivityChanged: { _ in },
            onScrubToFrame: nil,
            activeSubtitleText: previewText(AppUIStrings.settingsAccentThemePreviewSubtitle),
            playTimePublisher: fixture.playTimePublisher,
            canonicalLaneViewportWidth: EditorThemePreviewLayout.iPadLandscapeCanvasSize.width,
            nleTimelineClips: fixture.clips,
            contextHelpEditorUIMode: .landscapeNormal
        )
    }

    private var previewSegmentsPanel: some View {
        SubtitleSegmentsPanelView(
            context: fixture.timelineContext(subtitles: previewSubtitles),
            callbacks: EditorThemePreviewFixture.timelineCallbacks,
            gestureManager: fixture.gestureManager,
            canonicalLaneViewportWidth: EditorThemePreviewLayout.iPadLandscapeCanvasSize.width
        )
    }

    private var touchControlsPreview: some View {
        let trackGeometry = TimelineSubtitleTrackGeometry.resolve(
            subtitleSegmentsFrame: previewFrame(for: .subtitleSegments),
            editorInterfaceSettings: settings
        )
        let lift = trackGeometry.trackpadHeight
            + TimelineTrackpadSurfaceLayout.transportLiftExtension(isPlaybackWidgetAtTop: true)
        return PadBottomMenuBarView(
            statusMessage: previewText(AppUIStrings.previewStatusMessage),
            onOpenFiles: {}, onOpenVideo: {}, onOpenProjectFile: {}, onProjectMenuPopup: {},
            whisperRecognitionMenuState: WhisperRecognitionMenuState(),
            showsSTT2CandidateControls: false,
            onSTTRecognitionMenu: {}, onVoice: {}, onSettings: {},
            isVoiceEnabled: true, showsVoiceMenu: true,
            isVoiceScriptModeActive: false, isVoiceScriptRecordingActive: false,
            isVideoLoaded: true, isPlaying: false,
            onJumpBackward: {}, onStepBackwardFrame: {}, onTogglePlayback: {},
            onTabTiming: {}, onStepForwardFrame: {}, onJumpForward: {},
            isSliceEnabled: true, isEditActionEnabled: true,
            onSaveSRT: {}, onSubtitleStyleExport: {}, onStyle: {},
            isPremiumActive: true,
            transportLiftAdjustment: settings.playbackWidgetPosition.usesTopPlaybackLane ? lift : 0,
            prospectiveTopTransportLiftAdjustment: lift,
            locksPlaybackTransportToKeyboardEdge: false,
            onHelp: {}, onExit: {}
        )
    }

    private func boundedScale(_ value: CGFloat) -> CGFloat {
        min(2.5, max(0.65, value))
    }

    private func previewText(_ source: String) -> String {
        appUILocalization.text(source)
    }

    private func updateViewportSize(_ newSize: CGSize) {
        viewportSize = newSize
        let fittedScale = EditorThemePreviewLayout.aspectFitScale(viewportSize: newSize)
        let clampedOffset = EditorThemePreviewLayout.boundedOffset(
            offset,
            viewportSize: newSize,
            fittedScale: fittedScale,
            zoomScale: scale
        )
        offset = clampedOffset
        committedOffset = clampedOffset
    }

    private func fit() {
        scale = 1
        committedScale = 1
        offset = .zero
        committedOffset = .zero
    }

    private func reset() {
        fit()
    }

    private func zoomIn() {
        setScale(scale + 0.1)
    }

    private func zoomOut() {
        setScale(scale - 0.1)
    }

    private func setScale(_ newScale: CGFloat) {
        scale = boundedScale(newScale)
        committedScale = scale
        let fittedScale = EditorThemePreviewLayout.aspectFitScale(
            viewportSize: viewportSize
        )
        let clampedOffset = EditorThemePreviewLayout.boundedOffset(
            offset,
            viewportSize: viewportSize,
            fittedScale: fittedScale,
            zoomScale: scale
        )
        offset = clampedOffset
        committedOffset = clampedOffset
    }
}

/// Isolated sample state: no document model, persistence or running playback.
@MainActor
private final class EditorThemePreviewFixture: ObservableObject {
    let playTimePublisher = PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>()
    let committedPresentation = SubtitleTimelineCommittedPresentationCoordinator()
    let keyboardNavigation = EditorTextInputNavigationController()
    let gestureManager = SubtitleFrameTrackGestureManager()
    let clipTrimPreview = NLEClipTrimLivePreviewStore()
    let player: AVPlayer?
    let waveform: WaveformPresentationStore
    let videoState = VideoPresentationState(
        currentTime: 0.5, duration: 236.0 / 30, currentFrame: 15,
        totalFrames: 236, fps: 30,
        resolution: CGSize(width: 640, height: 360), sourceName: "Taption.mp4"
    )
    let subtitles = (0..<7).map { index in
        SubtitleSegment(index: index + 1, start: Double(index), end: Double(index + 1), text: "")
    }
    let clips: [AISSProjectMappedClip]

    init() {
        let sampleURL = Bundle.main.url(forResource: "taption_test_sample", withExtension: "mp4")
        player = sampleURL.map { AVPlayer(url: $0) }
        player?.isMuted = true
        player?.seek(to: CMTime(value: 15, timescale: 30), toleranceBefore: .zero, toleranceAfter: .zero)
        clips = [AISSProjectMappedClip(
            id: "theme-preview", order: 0, kind: .video,
            sourceURL: sampleURL, displayName: videoState.sourceName,
            timelineStartFrame: 0, timelineEndFrame: videoState.totalFrames,
            timelineStart: 0, timelineEnd: videoState.duration,
            sourceFrameCount: videoState.totalFrames, sourceDuration: videoState.duration,
            fps: videoState.fps, sourceSize: videoState.resolution
        )]
        let peaks: [Float] = [0.18, 0.72, 0.28, 0.58, 0.34, 0.82, 0.25, 0.66, 0.31, 0.92, 0.42]
        let cache = WaveformLowResolutionCache.build(
            peaks: peaks, duration: videoState.duration, fps: videoState.fps,
            sourceID: videoState.sourceName
        )
        waveform = WaveformPresentationStore(state: WaveformPresentationState(
            peaks: peaks, cache: cache,
            loadState: .loaded(requestID: UUID(), peakCount: peaks.count, cacheLevelCount: cache.levels.count)
        ))
    }

    func timelineContext(subtitles: [SubtitleSegment]) -> TimelinePresentationContext {
        return TimelinePresentationContext(
            subtitles: subtitles,
            subtitleStyleSettings: .desktopDefault,
            subtitlesRevision: 0,
            canonicalSubtitlesRevision: 0,
            hasTransientSubtitlePresentation: false,
            videoState: videoState,
            playTimePublisher: playTimePublisher,
            committedSubtitlePresentationCoordinator:
                committedPresentation,
            timelineTotalFrames: videoState.totalFrames,
            isVideoLoaded: true,
            isPremiumActive: true,
            isBetaMode: false,
            activeSubtitleID: subtitles.first?.id,
            selectedSubtitleID: subtitles.first?.id,
            overlappingSubtitleIDs: [],
            unsavedSubtitleChanges: .empty,
            selectionFocusToken: nil,
            selectionFollowBehavior: .center,
            navigationFocusFrame: nil,
            isPlaying: false,
            playbackClockIsPlaying: false,
            isSelectedSubtitleLoopPlaybackActive: false,
            canUndoSubtitleEdit: false,
            subtitleUndoCount: 0,
            canRedoSubtitleEdit: false,
            subtitleRedoCount: 0,
            editingSubtitleID: nil,
            focusedEditingSubtitleID: nil,
            editorUIMode: .landscapeNormal,
            editorModeTransitionGeneration: 0,
            hostsEditModeSubtitleOverlayEditor: false,
            keepsTouchWidgetVisibleDuringEditing: false,
            isSoftwareKeyboardVisibleDuringEditing: false,
            keyboardNavigationMode: nil,
            showsEmbeddedTouchControls: true,
            splitPreview: nil,
            subtitleSplitDraft: nil,
            silencePlayheadAddDraft: nil,
            subtitleMergeProposal: nil,
            subtitleSelectionActionState: nil,
            nleClipMergeProposal: nil,
            subtitleSelectionMoveState: nil,
            playheadVisualState: .normal,
            showsPlayheadLine: true,
            trackpadSliceVisualOffsetY: 0,
            sliceEditTarget: .subtitle,
            voiceScriptState: VoiceScriptAuthoringState(),
            speechRanges: [],
            cutBoundaryCandidates: .empty,
            nleTimelineClips: clips,
            selectedNLEClipTransitionPair: nil,
            trackpadSegmentBoundaryIndex: .init(
                subtitleFrames: [],
                clipFrames: []
            ),
            selectedNLEClipID: nil,
            isPlayheadSnapped: false,
            forceTrackpadPlayheadMovementMode: false,
            homeRecentTrackpadState: nil,
            isVoiceInputPanelVisible: false,
            isVoiceInputBoundaryPanelVisible: false,
            voiceInputBoundaryDraft: VoiceInputBoundaryDraftState(
                currentFrame: videoState.currentFrame,
                totalFrames: videoState.totalFrames,
                fps: videoState.fps
            ),
            voiceInputMenuState: VoiceInputMenuState(
                isVideoReady: true,
                isPlayheadInGap: false,
                hasSelectedPlaceholder: false,
                hasMarkedStart: false,
                hasCandidateRange: false,
                overlapsExistingSubtitle: false
            ),
            voiceInputLiveVADSessionState: nil,
            voiceInputSpeechSessionState: nil,
            keyboardNavigationController: keyboardNavigation,
            suppressesInlineTextFocusAcquisition: true,
            zoomState: .constant(TimelineZoomState()),
            viewportState: .constant(TimelineViewportState())
        )
    }

    static let timelineCallbacks = TimelineInteractionCallbacks(
        onTouchSelectSubtitleSegment: { _ in  },
        onSelectSubtitleSegment: { _, _ in  },
        onDismissEditingTouch: {  },
        onAddSubtitleFromSilenceSegment: { _ in  },
        onBeginSubtitleTextEditing: { _ in  },
        onEditSubtitleText: { _, _ in  },
        onTimelineTextFocusChanged: { _, _ in  },
        onCancelSubtitleSplit: {  },
        onCancelSilencePlayheadAdd: {  },
        onCancelSubtitleSelectionAction: {  },
        onRequestSubtitleSelectionActionFromDrag: { _ in  },
        onBeginSubtitleBoundaryDrag: { _, _, _ in  },
        onFinishSubtitleBoundaryDrag: { _, _, _, _ in  },
        onCancelSubtitleBoundaryDrag: {  },
        onRequestSubtitleMergeProposal: { _ in  },
        onApplySubtitleSegmentUXCommitPlan: { _, _ in  },
        onCancelSubtitleSelectionMove: {  },
        onBeginSubtitleSelectionMove: { _ in  },
        onFinishSubtitleSelectionMove: { _, _ in  },
        onBeginSubtitleSegmentMove: { _ in  },
        onFinishSubtitleSegmentMove: { _, _ in nil },
        onCancelSubtitleSegmentMove: { _ in  },
        onJumpToTimelineMarker: { _ in  },
        onScrubToFrame: { _, _ in  },
        onCommitSubtitleMoveToFrame: { _ in  },
        onTogglePlaybackNormal: {  },
        onTogglePlaybackEditing: {  },
        onToggleSelectedSubtitleLoopPlayback: {  },
        onEditSpeakerAvatar: { _, _, _, _ in  },
        onSelectPreviousVoiceScriptSegment: {  },
        onSelectNextVoiceScriptSegment: {  },
        onRestartVoiceScriptRecording: {  },
        onToggleVoiceScriptRecording: {  },
        onFocusViewportCenterFrame: { _, _ in  },
        onTrackpadTouchShouldDismissEditing: { false },
        onTrackpadSingleTap: {  },
        onTrackpadDoubleTap: { _ in  },
        onTrackpadTwoFingerSliceTriggered: {  },
        onTrackpadTwoFingerTapTriggered: { _ in  },
        onOpenMarkerMemo: {  },
        onTrackpadHistoryAction: { _ in false },
        onTrackpadTwoFingerSliceVisualOffsetChanged: { _ in  },
        onTrackpadPlayheadScrubToFrame: { _, _, _ in  },
        onSubtitleSplitDividerScrubToFrame: { _, _ in  },
        onSubtitleSplitHandleCursorScrub: { _ in  },
        onHomeRecentHighlightScrub: { _ in  },
        onHomeRecentOpenHighlighted: {  },
        onSelectNLEClip: { _ in  },
        onMoveNLEClip: { _, _ in false },
        onAdjustSelectedNLEClip: { _, _, _ in false },
        onClipTrimLivePreviewEvent: { _ in  },
        onRequestNLEClipMergeProposal: { _, _ in false },
        onDeleteNLEClipCutBoundary: { _ in  },
        onTrackpadPlayheadMovementModeChanged: { _ in  },
        onUserNavigationStarted: {  },
        onTimelineInteractionAnchorFrame: { 15 },
        onKeyboardNavigationTouchBegan: {  },
        onKeyboardNavigationTouchEnded: {  },
        onKeyboardNavigationMoveUp: {  },
        onKeyboardNavigationMoveDown: {  },
        onKeyboardNavigationMoveLeft: {  },
        onKeyboardNavigationMoveRight: {  },
        onKeyboardEscapePressed: {  },
        onConfirmVoiceInputSpeechSession: {  },
        onPlayheadSnapChanged: { _ in  }
    )
}
