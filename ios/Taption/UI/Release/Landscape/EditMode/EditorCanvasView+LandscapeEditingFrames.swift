import SwiftUI
import Combine

extension EditorCanvasView {
    func resolvedLandscapeEditingVideoStartX(
        padLandscapeLayout: EditorPadLandscapeLayout?
    ) -> CGFloat? {
        if let activeLandscapeEditingVideoStartX {
            return activeLandscapeEditingVideoStartX
        }
        guard let padLandscapeLayout else { return nil }
        return EditorFrameLayout.landscapeEditingVideoStartX(from: padLandscapeLayout)
    }

    func syncPadLandscapePreferenceFromLandscapeEditingVideoStartX(
        _ videoStartX: CGFloat?,
        padLandscapeLayout: EditorPadLandscapeLayout?,
        editorUIMode: EditorUIMode?
    ) {
        guard editorUIMode == .landscapeEditing,
              KeyboardConfig.shared.forcedEditorLayoutPreference == nil,
              let padLandscapeLayout else {
            return
        }
        let resolvedVideoStartX = videoStartX
            ?? EditorFrameLayout.landscapeEditingVideoStartX(from: padLandscapeLayout)
        let mappedPreference = EditorFrameLayout.padLandscapePreference(
            forLandscapeEditingVideoStartX: resolvedVideoStartX,
            layout: padLandscapeLayout
        )
        let currentPreference = activeEditorLayoutPreference ?? padLandscapeLayout.preference
        guard abs(currentPreference.subtitleWidthFraction - mappedPreference.subtitleWidthFraction) > 0.0005 else {
            return
        }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeEditorLayoutPreference = mappedPreference
        }
    }

    func clearLandscapeEditingVideoStartXIfNeeded(
        previousMode: EditorUIMode?,
        currentMode: EditorUIMode?
    ) {
        guard previousMode == .landscapeEditing,
              currentMode != .landscapeEditing,
              activeLandscapeEditingVideoStartX != nil else {
            return
        }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeLandscapeEditingVideoStartX = nil
        }
    }

    @ViewBuilder
    func landscapeEditingFrameSurface(
        layout: EditorFrameLayout,
        specs: [EditorWidgetSpec],
        containerHeight: CGFloat
    ) -> some View {
        let renderedSpecs = landscapeEditingRenderedSpecs(from: layout)
        let timelineContext = timelinePresentationContext(
            editorUIMode: .landscapeEditing,
            padLandscapeLayout: nil,
            renderedSpecs: renderedSpecs,
            topReservedHeight: 0,
            containerHeight: containerHeight,
            showsEmbeddedTouchControls: false
        )
        let callbacks = timelineInteractionCallbacks()

        ZStack(alignment: .topLeading) {
            EditorFrameHostView(layout: layout) { slot in
                AnyView(
                    Group {
                        switch slot.kind {
                        case .touchpad:
                            TimelineLandscapeEditingTouchpadFrameView(
                                context: timelineContext,
                                callbacks: callbacks
                            )
                        case .timelineStack:
                            landscapeEditingTimelineStackFrameView(
                                context: timelineContext,
                                callbacks: callbacks
                            )
                        case .subtitleEditor:
                            widgetView(
                                for: .subtitleEditor,
                                editorUIMode: .landscapeEditing,
                                padLandscapeLayout: nil,
                                specs: specs,
                                renderedSpecs: renderedSpecs,
                                topReservedHeight: 0,
                                containerHeight: containerHeight
                            )
                        case .mainPlayback:
                            landscapeEditingMainPlaybackFrameView(layout: layout)
                        case .videoPlayer:
                            widgetView(
                                for: .videoPlayer,
                                editorUIMode: .landscapeEditing,
                                padLandscapeLayout: nil,
                                specs: specs,
                                renderedSpecs: renderedSpecs,
                                topReservedHeight: 0,
                                containerHeight: containerHeight
                            )
                        case .specialButtons:
                            TimelineLandscapeEditingSpecialButtonsFrameView(
                                context: timelineContext,
                                callbacks: callbacks
                            )
                        case .zoomWidget:
                            TimelineLandscapeEditingZoomWidgetFrameView(
                                context: timelineContext,
                                callbacks: callbacks
                            )
                        }
                    }
                )
            }

            landscapeEditingVideoResizeHandle(layout: layout)
        }
    }

    private func landscapeEditingRenderedSpecs(from layout: EditorFrameLayout) -> [EditorWidgetSpec] {
        let timelineFrame = layout.slot(for: .timelineStack)?.frame ?? .zero
        let waveformHeight = landscapeEditingWaveformHeight(for: timelineFrame.height)
        let waveformFrame = CGRect(
            x: timelineFrame.minX,
            y: timelineFrame.minY,
            width: timelineFrame.width,
            height: waveformHeight
        )
        let subtitleSegmentsFrame = CGRect(
            x: timelineFrame.minX,
            y: waveformFrame.maxY,
            width: timelineFrame.width,
            height: max(1, timelineFrame.height - waveformHeight)
        )

        return [
            EditorWidgetSpec(kind: .subtitleEditor, frame: layout.slot(for: .subtitleEditor)?.frame ?? .zero),
            EditorWidgetSpec(kind: .videoPlayer, frame: layout.slot(for: .videoPlayer)?.frame ?? .zero),
            EditorWidgetSpec(kind: .waveform, frame: waveformFrame),
            EditorWidgetSpec(kind: .subtitleSegments, frame: subtitleSegmentsFrame),
            EditorWidgetSpec(kind: .bottomMenu, frame: layout.slot(for: .mainPlayback)?.frame ?? .zero)
        ]
    }

    private func landscapeEditingWaveformHeight(for timelineStackHeight: CGFloat) -> CGFloat {
        min(max(54, timelineStackHeight * 0.38), max(1, timelineStackHeight - 72))
    }

    @ViewBuilder
    private func landscapeEditingTimelineStackFrameView(
        context: TimelinePresentationContext,
        callbacks: TimelineInteractionCallbacks
    ) -> some View {
        GeometryReader { proxy in
            let waveformHeight = landscapeEditingWaveformHeight(for: proxy.size.height)
            let subtitleSegmentsHeight = max(1, proxy.size.height - waveformHeight)

            VStack(spacing: 0) {
                WaveformPanelView(
                    cache: waveformCache,
                    loadState: waveformLoadState,
                    speechRegionLoadState: waveformSpeechRegionLoadState,
                    speechRegionDisplayProgress: waveformSpeechRegionDisplayProgress,
                    speechRanges: waveformSpeechRanges,
                    isPlayheadSnapped: isPlayheadSnapped,
                    videoState: videoState,
                    timelineTotalFrames: timelineTotalFrames,
                    timelineDuration: timelineDuration,
                    isPlaying: isPlaying,
                    followsPlaybackCentered: isPlaying,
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
                    activeSubtitleText: activeSubtitleText,
                    playTimePublisher: playTimePublisher,
                    verticalScale: 1
                )
                .frame(height: waveformHeight)

                SubtitleSegmentsPanelView(
                    context: context,
                    callbacks: callbacks,
                    whisperMenuState: whisperRecognitionMenuState,
                    onSelectWhisperModel: onSelectWhisperRecognitionModel,
                    onDownloadWhisperModel: onDownloadWhisperRecognitionModel,
                    onDeleteWhisperModel: onDeleteWhisperRecognitionModel,
                    onToggleWhisperSTT2Candidate: onToggleWhisperRecognitionSTT2Candidate,
                    onStartWhisperRecognition: onStartWhisperRecognition,
                    onStopWhisperRecognition: onStopWhisperRecognition
                )
                .frame(height: subtitleSegmentsHeight)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            .clipped()
        }
    }

    @ViewBuilder
    private func landscapeEditingVideoResizeHandle(layout: EditorFrameLayout) -> some View {
        if let videoSlot = layout.slot(for: .videoPlayer) {
            let handleFrame = EditorLayoutLHandleTouchTarget.landscapeEditingFrame(
                anchoredAt: EditorLayoutLHandleTouchTarget.landscapeEditingVisibleCorner(
                    videoFrame: videoSlot.frame,
                    keyboardTopY: layout.keyboardTopY
                ),
                containerSize: layout.containerSize
            )
            LandscapeEditingVideoCornerHandleView(
                videoStartX: videoSlot.percentRect.minX,
                frameWidth: layout.frameWidth,
                onDragChanged: setLandscapeEditingVideoStartX
            )
            .allowsHitTesting(true)
            .zIndex(EditorLayoutLHandleTouchTarget.topmostZIndex)
            .position(
                x: handleFrame.midX,
                y: handleFrame.midY
            )
        }
    }

    private func setLandscapeEditingVideoStartX(_ targetVideoStartX: CGFloat) {
        let clampedVideoStartX = EditorFrameLayout
            .clampedLandscapeEditingVideoStartX(targetVideoStartX)
        if let activeLandscapeEditingVideoStartX,
           abs(activeLandscapeEditingVideoStartX - clampedVideoStartX) <= 0.02 {
            return
        }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeLandscapeEditingVideoStartX = clampedVideoStartX
        }
    }

    @ViewBuilder
    private func landscapeEditingMainPlaybackFrameView(layout: EditorFrameLayout) -> some View {
        GeometryReader { proxy in
            let transportButtonSize: CGFloat = 62 * 0.7
            let transportIconSize: CGFloat = 44 * 0.7
            let transportReservedWidth: CGFloat = 362 * 0.7
            let transportHorizontalSpacing: CGFloat = 6 * 0.7

            FooterVideoTransportControlsView(
                isVideoLoaded: isVideoLoaded,
                isPlaying: isPlaying,
                compact: false,
                size: transportButtonSize,
                iconFontSize: transportIconSize,
                buttonSpacing: transportHorizontalSpacing,
                onJumpBackward: {
                    handleLandscapeEditingPlaybackBoundaryJump(
                        direction: .backward,
                        layout: layout,
                        action: onJumpBackward
                    )
                },
                onStepBackwardFrame: onStepBackwardFrame,
                onTogglePlayback: togglePlaybackFromSubtitleEditingTimeline,
                onStepForwardFrame: onStepForwardFrame,
                onJumpForward: {
                    handleLandscapeEditingPlaybackBoundaryJump(
                        direction: .forward,
                        layout: layout,
                        action: onJumpForward
                    )
                }
            )
            .frame(width: min(transportReservedWidth, max(1, proxy.size.width)), alignment: .center)
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .center)
            .clipped()
        }
    }

    private enum LandscapeEditingPlaybackJumpDirection {
        case backward
        case forward
    }

    private func handleLandscapeEditingPlaybackBoundaryJump(
        direction: LandscapeEditingPlaybackJumpDirection,
        layout: EditorFrameLayout,
        action: () -> Void
    ) {
        let targetFrame = landscapeEditingPlaybackBoundaryTargetFrame(direction: direction)
        action()
        centerLandscapeEditingTimeline(on: targetFrame, layout: layout, source: "landscape_playback_jump")
    }

    private func landscapeEditingPlaybackBoundaryTargetFrame(
        direction: LandscapeEditingPlaybackJumpDirection
    ) -> Int {
        let fps = videoState.normalizedFPS
        let subtitles = timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles
        let boundaries = subtitles
            .map { FrameClockSync.frame(for: $0.start, fps: fps) }
            .sorted()
        switch direction {
        case .backward:
            let threshold = max(videoState.currentFrame - max(1, Int((fps * 0.15).rounded())), 0)
            return boundaries.last(where: { $0 < threshold }) ?? 0
        case .forward:
            let threshold = videoState.currentFrame + max(1, Int((fps * 0.15).rounded()))
            let fallback = FrameClockSync.clampedFrame(
                videoState.currentFrame + Int((fps * 5).rounded()),
                totalFrames: timelineTotalFrames
            )
            return boundaries.first(where: { $0 > threshold }) ?? fallback
        }
    }

    private func centerLandscapeEditingTimeline(
        on frame: Int,
        layout: EditorFrameLayout,
        source: String
    ) {
        guard let timelineSlot = layout.slot(for: .timelineStack) else { return }
        let targetFrame = FrameClockSync.clampedFrame(frame, totalFrames: timelineTotalFrames)
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            timelineNavigationFocusFrame = targetFrame
            subtitleEditorScrollFollowSource = .timelineTrackpad
            timelineSelectionFollowBehavior = .center
            timelineSelectionFocusToken = "\(source):\(targetFrame):\(UUID().uuidString)"
            timelineViewportState.centerOnFrame(
                targetFrame,
                totalFrames: timelineTotalFrames,
                viewportWidth: timelineSlot.frame.width,
                contentWidth: timelineZoomState.contentWidth(fitting: timelineSlot.frame.width)
            )
        }
    }
}

private struct LandscapeEditingVideoCornerHandleView: View {
    let videoStartX: CGFloat
    let frameWidth: CGFloat
    let onDragChanged: (CGFloat) -> Void

    @State private var isDragActive = false
    @State private var dragStartVideoStartX: CGFloat?
    @State private var dragStartLocationX: CGFloat?

    var body: some View {
        ZStack(alignment: .topLeading) {
            LShapeHandle(isActive: isDragActive)
                .shadow(color: Color.black.opacity(0.48), radius: 5, x: -1, y: 1)
                .offset(EditorLayoutLHandleTouchTarget.landscapeEditingVisibleOffset)
        }
        .frame(
            width: EditorLayoutLHandleTouchTarget.landscapeEditingSize.width,
            height: EditorLayoutLHandleTouchTarget.landscapeEditingSize.height,
            alignment: .topLeading
        )
        .background(Color.black.opacity(0.001))
        .contentShape(Rectangle())
        .overlay {
            Rectangle()
                .fill(Color.black.opacity(0.001))
                .contentShape(Rectangle())
                .highPriorityGesture(cornerDragGesture, including: .all)
        }
        .zIndex(EditorLayoutLHandleTouchTarget.topmostZIndex)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(AppUIStrings.editorLayoutVerticalResizeHandleTitle)
        .accessibilityHint("Drag horizontally to resize the video player")
        .accessibilityIdentifier("handle.video.bottom_left_resize")
        .highPriorityGesture(cornerDragGesture, including: .all)
    }

    private var cornerDragGesture: some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .global)
            .onChanged { value in
                let isStarting = dragStartVideoStartX == nil
                if !isDragActive {
                    var transaction = Transaction(animation: nil)
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        isDragActive = true
                    }
                }
                if dragStartVideoStartX == nil {
                    dragStartVideoStartX = videoStartX
                    dragStartLocationX = value.startLocation.x
                }

                let translationX = value.location.x - (dragStartLocationX ?? value.startLocation.x)
                let targetVideoStartX = EditorLayoutLHandleTouchTarget.landscapeEditingTargetVideoStartX(
                    startVideoStartX: dragStartVideoStartX ?? videoStartX,
                    translationX: translationX,
                    frameWidth: frameWidth
                )
                if isStarting {
                    logDrag(phase: "began", translationX: translationX, targetVideoStartX: targetVideoStartX)
                }
                onDragChanged(targetVideoStartX)
            }
            .onEnded { value in
                let translationX = value.location.x - (dragStartLocationX ?? value.startLocation.x)
                let targetVideoStartX = EditorLayoutLHandleTouchTarget.landscapeEditingTargetVideoStartX(
                    startVideoStartX: dragStartVideoStartX ?? videoStartX,
                    translationX: translationX,
                    frameWidth: frameWidth
                )
                logDrag(phase: "ended", translationX: translationX, targetVideoStartX: targetVideoStartX)
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    isDragActive = false
                }
                dragStartVideoStartX = nil
                dragStartLocationX = nil
            }
    }

    private func logDrag(
        phase: String,
        translationX: CGFloat,
        targetVideoStartX: CGFloat
    ) {
        AutomationLogger.shared.log(
            "editor_layout_l_handle_drag",
            fields: [
                "phase": .string(phase),
                "mode": .string("landscape_editing"),
                "touch_source": .string("l_handle"),
                "hit_target": .string("video_bottom_left_resize"),
                "translation_x": .double(Double(translationX)),
                "translation_y": .double(0),
                "video_start_x": .double(Double(videoStartX)),
                "target_video_start_x": .double(Double(targetVideoStartX)),
                "target_video_start_x_clamped": .double(
                    Double(EditorFrameLayout.clampedLandscapeEditingVideoStartX(targetVideoStartX))
                ),
                "touch_target_width": .double(Double(EditorLayoutLHandleTouchTarget.landscapeEditingSize.width)),
                "touch_target_height": .double(Double(EditorLayoutLHandleTouchTarget.landscapeEditingSize.height)),
                "topmost_z_index": .double(EditorLayoutLHandleTouchTarget.topmostZIndex),
                "hit_test_priority": .string("frontmost_l_handle")
            ]
        )
    }
}
