import SwiftUI
import Combine
import QuartzCore
import UIKit

nonisolated enum EditorPlaybackBoundaryJumpDirection {
    case backward
    case forward
}

/// Pure geometry checks backing `landscape_main_playback_frame`, split out
/// so the interval-overlap math can be proven directly instead of only
/// through a live SwiftUI `GeometryReader` pass.
///
/// `overlapsVideo` needs both inner edges of the two side-by-side rects —
/// the transport must start before the video ends AND end after the video
/// starts. The original implementation compared only the outer pair
/// (transport's right edge vs. video's left edge), which reads true
/// whenever the transport sits anywhere right of a near-zero video `minX`,
/// i.e. almost unconditionally — exactly why every logged sample showed
/// `transport_overlaps_video=true` even though `.videoPlayer` and
/// `.mainPlayback` never actually touch (see
/// `EditorFrameLayout.landscapeEditingMainPlaybackHalfWidth`'s "never
/// overlaps" comment in `EditorFrameLayout+LandscapeEditing.swift`).
nonisolated enum LandscapeEditingMainPlaybackFrameHealthPolicy {
    static func overflowsSlot(transportReservedWidth: CGFloat, slotWidth: CGFloat) -> Bool {
        transportReservedWidth > slotWidth + 0.5
    }

    static func overlapsVideo(
        transportMinX: CGFloat,
        transportMaxX: CGFloat,
        videoMinX: CGFloat,
        videoMaxX: CGFloat
    ) -> Bool {
        transportMinX < videoMaxX - 0.5 && transportMaxX > videoMinX + 0.5
    }
}

extension EditorCanvasView {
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
              activeLandscapeEditingVideoStartX != nil
                || activeLandscapeEditingVideoBottomY != nil else {
            return
        }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeLandscapeEditingVideoStartX = nil
            activeLandscapeEditingVideoBottomY = nil
        }
    }

    @ViewBuilder
    func landscapeEditingFrameSurface(
        layout: EditorFrameLayout,
        specs: [EditorWidgetSpec],
        containerHeight: CGFloat,
        timelineStackHeights: LandscapeEditingTimelineStackHeightPolicy.Heights? = nil
    ) -> some View {
        let renderedSpecs = landscapeEditingRenderedSpecs(
            from: layout,
            timelineStackHeights: timelineStackHeights
        )
        let timelineContext = timelinePresentationContext(
            editorUIMode: .landscapeEditing,
            padLandscapeLayout: nil,
            renderedSpecs: renderedSpecs,
            topReservedHeight: 0,
            containerHeight: containerHeight,
            route: .landscapeEditing
        )
        let callbacks = timelineInteractionCallbacks(route: .landscapeEditing)

        ZStack(alignment: .topLeading) {
            EditorFrameHostView(layout: layout) { slot in
                switch slot.kind {
                case .touchpad:
                    // Owner spec 1/8 + the 2026-07-29 second pass: the
                    // three-line subtitle overlay rides the TOP of the touch
                    // widget, opposite the special column. It is now a code
                    // editor, so its three rows take touches — the rest of the
                    // pad keeps every gesture it had.
                    ZStack(alignment: .topLeading) {
                        TimelineLandscapeEditingTouchpadFrameView(
                            context: timelineContext,
                            callbacks: callbacks
                        )

                        EditModeSubtitleOverlayView(
                            subtitles: timelineContext.subtitles,
                            subtitlesRevision: timelineContext.subtitlesRevision,
                            editingSubtitleID: timelineContext.editingSubtitleID,
                            selectedSubtitleID: timelineContext.selectedSubtitleID,
                            activeSubtitleID: timelineContext.activeSubtitleID,
                            focusedEditingSubtitleID: timelineContext.focusedEditingSubtitleID,
                            fps: timelineContext.videoState.normalizedFPS,
                            keyboardNavigationController: timelineContext.keyboardNavigationController,
                            keyboardNavigationMode: timelineContext.keyboardNavigationMode,
                            suppressesTextFocusAcquisition:
                                timelineContext.suppressesInlineTextFocusAcquisition,
                            // Owner: tapping a row that is not the current one
                            // moves the playhead there. This is the host's
                            // `selectTimelineSubtitleSegment`, which reaches the
                            // discrete-seek path fixed on 2026-07-29 so the jump
                            // is published on the live position bus.
                            onSelectRow: { callbacks.onSelectSubtitleSegment($0, nil) },
                            onBeginTextEditing: callbacks.onBeginSubtitleTextEditing,
                            onEditText: callbacks.onEditSubtitleText,
                            onTextFocusChanged: callbacks.onTimelineTextFocusChanged,
                            onSplitAtCursor: { segmentID, cursor, text in
                                splitSubtitleFromOverlayCursor(
                                    segmentID: segmentID,
                                    cursor: cursor,
                                    text: text
                                )
                            },
                            onMergeWithPrevious: { segmentID in
                                mergeSubtitleWithPreviousFromOverlay(segmentID: segmentID)
                            },
                            onEscapePressed: callbacks.onKeyboardEscapePressed,
                            onReturnCommit: callbacks.onKeyboardReturnCommit
                        )
                        // Spec 10 budget: skip the body entirely unless the
                        // resolved window identity actually changed.
                        .equatable()
                    }
                case .timelineStack:
                    landscapeEditingTimelineStackFrameView(
                        context: timelineContext,
                        callbacks: callbacks,
                        timelineStackHeights: timelineStackHeights
                    )
                case .subtitleEditor:
                    // Removed by owner spec 1. `landscapeEditingOrder` no longer
                    // emits this slot; the branch stays only to keep the switch
                    // exhaustive over `EditorFrameKind`.
                    EmptyView()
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

            if !isVideoCanvasSettingsPopoverPresented {
                landscapeEditingVideoResizeHandle(layout: layout)
            }

            // The absolute-frame edit surface bypasses the normal widget host,
            // so it must mount the shared playhead overlay explicitly. Without
            // this, only the static center line remained and the red/green
            // handles (and all of their slice gestures) disappeared.
            editorWidgetOverlay(
                waveformWidgetFrame: renderedSpecs.first(where: { $0.kind == .waveform })?.frame,
                subtitleSegmentsWidgetFrame: renderedSpecs.first(where: { $0.kind == .subtitleSegments })?.frame,
                bottomMenuWidgetFrame: layout.slot(for: .mainPlayback)?.frame,
                editorUIMode: .landscapeEditing,
                padLandscapeLayout: nil,
                topReservedHeight: 0,
                containerHeight: containerHeight
            )
        }
    }

    func preservePlayheadViewportAcrossEditorModeTransition(
        previousMode: EditorUIMode?,
        currentMode: EditorUIMode?,
        normalViewportWidth: CGFloat,
        landscapeEditingViewportWidth: CGFloat
    ) {
        guard previousMode != currentMode else { return }
        let viewportWidth = currentMode == .landscapeEditing
            ? landscapeEditingViewportWidth
            : normalViewportWidth
        guard viewportWidth > 1 else { return }

        // Defer until the new frame host has taken ownership, then center the
        // same immutable source frame in its new viewport. No seek is issued.
        let preservedFrame = videoState.currentFrame
        DispatchQueue.main.async {
            var viewport = timelineViewportState
            viewport.centerOnFrame(
                preservedFrame,
                totalFrames: max(timelineTotalFrames, 1),
                viewportWidth: viewportWidth,
                contentWidth: timelineZoomState.contentWidth(fitting: viewportWidth)
            )
            timelineViewportState = viewport
        }
    }

    private func landscapeEditingRenderedSpecs(
        from layout: EditorFrameLayout,
        timelineStackHeights: LandscapeEditingTimelineStackHeightPolicy.Heights?
    ) -> [EditorWidgetSpec] {
        let timelineFrame = layout.slot(for: .timelineStack)?.frame ?? .zero
        let waveformHeight = landscapeEditingWaveformHeight(
            for: timelineFrame.height,
            heights: timelineStackHeights
        )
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
            EditorWidgetSpec(kind: .videoPlayer, frame: layout.slot(for: .videoPlayer)?.frame ?? .zero),
            EditorWidgetSpec(kind: .waveform, frame: waveformFrame),
            EditorWidgetSpec(kind: .subtitleSegments, frame: subtitleSegmentsFrame),
            EditorWidgetSpec(kind: .bottomMenu, frame: layout.slot(for: .mainPlayback)?.frame ?? .zero)
        ]
    }

    private func landscapeEditingWaveformHeight(
        for timelineStackHeight: CGFloat,
        heights: LandscapeEditingTimelineStackHeightPolicy.Heights?
    ) -> CGFloat {
        // Single source of truth shared with the frame re-anchoring pass so the
        // video-widget bottom equals this rendered waveform bottom exactly.
        EditorFrameLayout.landscapeEditingWaveformHeight(
            forTimelineStackHeight: timelineStackHeight,
            heights: heights
        )
    }

    @ViewBuilder
    private func landscapeEditingTimelineStackFrameView(
        context: TimelinePresentationContext,
        callbacks: TimelineInteractionCallbacks,
        timelineStackHeights: LandscapeEditingTimelineStackHeightPolicy.Heights?
    ) -> some View {
        GeometryReader { proxy in
            let waveformHeight = landscapeEditingWaveformHeight(
                for: proxy.size.height,
                heights: timelineStackHeights
            )
            let subtitleSegmentsHeight = max(1, proxy.size.height - waveformHeight)
            // Absolute invariant: ruler, waveform, subtitle segments, the
            // global-canvas bounds, and the shared playhead overlay all inherit
            // this single timeline-stack width. Controls may overlay or move,
            // but no lower lane may subtract its own trailing rail again.
            let canonicalLaneViewportWidth = proxy.size.width

            VStack(alignment: .leading, spacing: 0) {
                WaveformPanelView(
                    presentationStore: waveformPresentationStore,
                    speechRegionLoadState: waveformSpeechRegionLoadState,
                    speechRegionDisplayProgress: waveformSpeechRegionDisplayProgress,
                    speechRanges: waveformSpeechRanges,
                    isPlayheadSnapped: isPlayheadSnapped,
                    videoState: videoState,
                    timelineTotalFrames: timelineTotalFrames,
                    timelineDuration: timelineDuration,
                    isPlaying: isPlaying,
                    followsPlaybackCentered: isPlaying,
                    followsPlayheadClipHighlightDuringPlayback:
                        editorMode.activeEditingSession != nil,
                    playheadVisualState: currentPlayheadVisualState,
                    onRequestFrameJump: requestVideoFrameJump,
                    zoomState: timelineInteraction.zoomStateBinding,
                    viewportState: timelineInteraction.viewportStateBinding,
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
                    canonicalLaneViewportWidth: canonicalLaneViewportWidth,
                    verticalScale: 1,
                    sliceEditTarget: timelineSliceEditTarget,
                    onClipSliceEditTargetActivated: {
                        activateClipSliceEditTarget(source: "nle_clip_strip")
                    },
                    onClipSliceEditTargetFocusedAtFrame: { frame in
                        focusClipSliceEditTarget(
                            playheadFrame: frame,
                            source: "waveform_panel"
                        )
                    },
                    nleTimelineClips: context.nleTimelineClips,
                    selectedNLEClipID: context.selectedNLEClipID,
                    onSelectNLEClip: callbacks.onSelectNLEClip,
                    onMoveNLEClip: callbacks.onMoveNLEClip,
                    onAdjustSelectedNLEClip: callbacks.onAdjustSelectedNLEClip,
                    onRequestNLEClipMergeProposal: callbacks.onRequestNLEClipMergeProposal,
                    onDeleteNLEClipCutBoundary: callbacks.onDeleteNLEClipCutBoundary,
                    clipTrimSnapCandidateProvider: onResolveClipTrimSnapCandidates
                )
                .frame(height: waveformHeight)

                SubtitleSegmentsPanelView(
                    context: context,
                    callbacks: callbacks,
                    canonicalLaneViewportWidth: canonicalLaneViewportWidth,
                    whisperMenuState: whisperRecognitionMenuState,
                    onSelectWhisperModel: onSelectWhisperRecognitionModel,
                    onDownloadWhisperModel: onDownloadWhisperRecognitionModel,
                    onUpdateWhisperModel: onUpdateWhisperRecognitionModel,
                    onDeleteWhisperModel: onDeleteWhisperRecognitionModel,
                    onDownloadWhisperSTT2TurboModel: onDownloadWhisperRecognitionSTT2TurboModel,
                    onDeleteWhisperSTT2TurboModel: onDeleteWhisperRecognitionSTT2TurboModel,
                    onToggleWhisperSTT2Candidate: onToggleWhisperRecognitionSTT2Candidate,
                    onToggleWhisperSTT2FullComparison: onToggleWhisperRecognitionSTT2FullComparison,
                    onStartWhisperRecognition: onStartWhisperRecognition,
                    onStopWhisperRecognition: onStopWhisperRecognition
                )
                // The zoom/special rail now begins below this entire strip, so
                // the subtitle-segment/global-canvas surface can reach the
                // video-player edge just like the ruler and waveform above.
                .frame(width: proxy.size.width, height: subtitleSegmentsHeight, alignment: .leading)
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
                    videoFrame: videoSlot.frame
                ),
                containerSize: layout.containerSize
            )
            LandscapeEditingVideoCornerHandleView(
                videoStartX: videoSlot.percentRect.maxX,
                videoBottomY: videoSlot.frame.maxY,
                frameWidth: layout.frameWidth,
                onDragChanged: { targetVideoStartX, targetVideoBottomY in
                    setLandscapeEditingVideoGeometry(
                        targetVideoStartX: targetVideoStartX,
                        targetVideoBottomY: targetVideoBottomY,
                        layout: layout
                    )
                }
            )
            .allowsHitTesting(true)
            .zIndex(EditorLayoutLHandleTouchTarget.topmostZIndex)
            .position(
                x: handleFrame.midX,
                y: handleFrame.midY
            )
        }
    }

    private func setLandscapeEditingVideoGeometry(
        targetVideoStartX: CGFloat,
        targetVideoBottomY: CGFloat,
        layout: EditorFrameLayout
    ) {
        // Owner spec 6: the vertical axis now moves the WHOLE segment cluster
        // (ruler, clip segments, subtitle segments, global canvas) and the video
        // with it, so minimising the cluster grows the touch widget. The
        // horizontal axis is capped at the letterbox-free 16:9 width for the
        // resulting cluster height.
        let clampedTimelineStackBottomY = LandscapeEditingTimelineStackHeightPolicy
            .clampedTimelineStackBottomY(
                targetVideoBottomY,
                frameTopY: layout.frameTopY,
                keyboardTopY: layout.keyboardTopY
            )
        let aspectMatchedVideoStartX = LandscapeEditingTimelineStackHeightPolicy
            .aspectMatchedVideoTrailingEdgePercent(
                timelineStackHeight: max(1, clampedTimelineStackBottomY - layout.frameTopY),
                containerWidth: layout.containerSize.width,
                aspectRatio: EditorWidgetLayoutBuilder.resolvedPadLandscapeVideoAspectRatio(
                    loadedVideoSourceAspectRatio
                )
            )
        let clampedVideoStartX = EditorFrameLayout.clampedLandscapeEditingVideoStartX(
            targetVideoStartX,
            maximumVideoStartX: EditorFrameLayout.resolvedLandscapeEditingMaximumVideoStartX(
                aspectMatchedVideoStartX: aspectMatchedVideoStartX,
                containerWidth: layout.containerSize.width
            )
        )
        let clampedVideoBottomY = clampedTimelineStackBottomY
        if let activeLandscapeEditingVideoStartX,
           let activeLandscapeEditingVideoBottomY,
           abs(activeLandscapeEditingVideoStartX - clampedVideoStartX) <= 0.02,
           abs(activeLandscapeEditingVideoBottomY - clampedVideoBottomY) <= 0.5 {
            return
        }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeLandscapeEditingVideoStartX = clampedVideoStartX
            activeLandscapeEditingVideoBottomY = clampedVideoBottomY
        }
    }

    @ViewBuilder
    private func landscapeEditingMainPlaybackFrameView(layout: EditorFrameLayout) -> some View {
        GeometryReader { proxy in
            let transportButtonSize: CGFloat = 62 * 0.7
            let transportIconSize: CGFloat = 44 * 0.7
            let transportReservedWidth: CGFloat = 646 * 0.7 // 9 buttons incl. pencil + eraser (was 574/8-btn)
            let transportHorizontalSpacing: CGFloat = 6 * 0.7

            FooterVideoTransportControlsView(
                isVideoLoaded: isVideoLoaded,
                isPlaying: isPlaying,
                isClipEditTargetActive: isClipTransportJumpActive,
                compact: false,
                size: transportButtonSize,
                iconFontSize: transportIconSize,
                buttonSpacing: transportHorizontalSpacing,
                onJumpBackward: {
                    handleEditingPlaybackBoundaryJump(
                        direction: .backward,
                        layout: layout,
                        action: onJumpBackward
                    )
                },
                onStepBackwardFrame: onStepBackwardFrame,
                onTogglePlayback: togglePlaybackFromSubtitleEditingTimeline,
                onTabTiming: {
                    requestTrackpadTabTiming(source: "main_playback_transport")
                },
                onStepForwardFrame: onStepForwardFrame,
                onJumpForward: {
                    handleEditingPlaybackBoundaryJump(
                        direction: .forward,
                        layout: layout,
                        action: onJumpForward
                    )
                },
                onSlice: performPlayheadSlice,
                isSliceEnabled: playheadSliceEnabled,
                onToggleSliceTarget: {
                    let nextAction = editorInterfaceSettings.playheadSliceAction.toggled
                    if let onTogglePlayheadSliceAction {
                        onTogglePlayheadSliceAction()
                    } else {
                        onApplyEditorInterfaceSettings(
                            editorInterfaceSettings.updatingPlayheadSliceAction(
                                nextAction
                            )
                        )
                    }
                    // ui13 parity (review A9): same toggle feedback as the
                    // portrait transport.
                    let toggleMessage = nextAction == .subtitle
                        ? AppUIStrings.subtitleScissorsSelectedMessage
                        : AppUIStrings.clipScissorsSelectedMessage
                    EditorStatusEventCenter.post(toggleMessage)
                    presentCenterToast(toggleMessage)
                },
                // Owner 2026-07-25: the pencil stays enabled at every zoom; a
                // below-window zoom auto-prepares the editable window on entry.
                isEditActionEnabled: isVideoLoaded || !editorSubtitles.isEmpty,
                isEditModeActive: editorMode.activeEditingSession != nil,
                onToggleEditMode: {
                    handleEditModeTogglePressed(source: "landscape_transport_pencil")
                },
                isEraseClipActionEnabled: playheadEraseResolution.isClipDeleteEnabled,
                isEraseSubtitleActionEnabled: playheadEraseResolution.isSubtitleDeleteEnabled,
                onEraseClipSegment: performPlayheadEraseClip,
                onEraseSubtitleSegment: performPlayheadEraseSubtitle
            )
            .frame(width: min(transportReservedWidth, max(1, proxy.size.width)), alignment: .center)
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .center)
            .onAppear {
                logLandscapeEditingMainPlaybackFrame(
                    layout: layout,
                    proxySize: proxy.size,
                    transportReservedWidth: transportReservedWidth
                )
            }
            .onChange(of: proxy.size) { _, newSize in
                logLandscapeEditingMainPlaybackFrame(
                    layout: layout,
                    proxySize: newSize,
                    transportReservedWidth: transportReservedWidth
                )
            }
            .onChange(of: layout.slot(for: .mainPlayback)?.frame ?? .zero) { _, _ in
                logLandscapeEditingMainPlaybackFrame(
                    layout: layout,
                    proxySize: proxy.size,
                    transportReservedWidth: transportReservedWidth
                )
            }
            .clipped()
        }
    }

    private func logLandscapeEditingMainPlaybackFrame(
        layout: EditorFrameLayout,
        proxySize: CGSize,
        transportReservedWidth: CGFloat
    ) {
        guard let playbackSlot = layout.slot(for: .mainPlayback) else { return }
        let videoFrame = layout.slot(for: .videoPlayer)?.frame ?? .zero
        let slotWidth = max(1, proxySize.width)
        let resolvedTransportWidth = min(transportReservedWidth, slotWidth)
        let overflowsSlot = LandscapeEditingMainPlaybackFrameHealthPolicy.overflowsSlot(
            transportReservedWidth: transportReservedWidth,
            slotWidth: slotWidth
        )
        let transportMinX = playbackSlot.frame.midX - resolvedTransportWidth / 2
        let transportMaxX = playbackSlot.frame.midX + resolvedTransportWidth / 2
        let overlapsVideo = LandscapeEditingMainPlaybackFrameHealthPolicy.overlapsVideo(
            transportMinX: transportMinX,
            transportMaxX: transportMaxX,
            videoMinX: videoFrame.minX,
            videoMaxX: videoFrame.maxX
        )
        AutomationLogger.shared.log(
            "landscape_main_playback_frame",
            fields: [
                "status": .string(overflowsSlot || overlapsVideo ? "needs_tuning" : "ok"),
                "slot_x": .double(Double(playbackSlot.frame.minX)),
                "slot_max_x": .double(Double(playbackSlot.frame.maxX)),
                "slot_width": .double(Double(slotWidth)),
                "slot_height": .double(Double(proxySize.height)),
                "transport_reserved_width": .double(Double(transportReservedWidth)),
                "resolved_transport_width": .double(Double(resolvedTransportWidth)),
                "transport_min_x": .double(Double(transportMinX)),
                "transport_max_x": .double(Double(transportMaxX)),
                "transport_overflows_slot": .bool(overflowsSlot),
                "transport_overlaps_video": .bool(overlapsVideo),
                "video_min_x": .double(Double(videoFrame.minX)),
                "video_width": .double(Double(videoFrame.width))
            ]
        )
    }

    static let boundaryJumpEditingSyncDebounceNanoseconds: UInt64 = 150_000_000

    static let boundaryJumpInputThrottleInterval: TimeInterval = 0.13

    func handleEditingPlaybackBoundaryJump(
        direction: EditorPlaybackBoundaryJumpDirection,
        layout: EditorFrameLayout? = nil,
        action: () -> Void
    ) {
        let _ = logKeyboardLifecycleFunction()
        // ipad-boundary-jump-input-throttle (owner: "빠르게 들어온 값은 무시해"):
        // while editing, thin out a rapid << / >> burst so only spaced jumps run —
        // this keeps the keyboard from being churned by a backlog of presses. The
        // keyboard is armed even for an ignored press so it never drops mid-burst.
        if editorMode.isEditing {
            textInputNavigationController.beginKeyboardNavigationInteraction(
                from: editingTimelineSubtitleID ?? editingSubtitleEditorID ?? selectedSubtitleID
            )
            textInputNavigationController.noteBoundaryJumpKeyboardPreservation()
            guard textInputNavigationController.acceptBoundaryJumpInputIfNotThrottled(
                minimumInterval: Self.boundaryJumpInputThrottleInterval
            ) else {
                logEditorInteractionTrace(
                    action: "nle_boundary_jump_editing_sync",
                    phase: "throttled_ignored",
                    source: "boundary_jump",
                    fields: ["direction": .string("\(direction)")],
                    flush: true
                )
                return
            }
        }
        let targetFrame: Int
        if editorMode.isEditing {
            let subtitles = timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles
            let currentSubtitleID = editingTimelineSubtitleID
                ?? editingSubtitleEditorID
                ?? selectedSubtitleID
                ?? activeSubtitleID
            let navigationDirection: PlaybackBoundaryNavigationDirection
            switch direction {
            case .backward:
                navigationDirection = .backward
            case .forward:
                navigationDirection = .forward
            }
            guard let target = EditingSubtitleTransportNavigationPolicy.target(
                direction: navigationDirection,
                currentSubtitleID: currentSubtitleID,
                currentFrame: videoState.currentFrame,
                subtitles: subtitles,
                fps: videoState.normalizedFPS,
                totalFrames: timelineTotalFrames
            ) else {
                logEditorInteractionTrace(
                    action: "edit_mode_subtitle_transport",
                    phase: "no_adjacent_subtitle",
                    source: "boundary_jump",
                    fields: [
                        "direction": .string("\(direction)"),
                        "current_segment_id": .string(currentSubtitleID?.uuidString ?? "")
                    ],
                    flush: true
                )
                return
            }
            targetFrame = target.frame
            // The boundary jump can replace the active subtitle UITextView.
            // Claim the stable responder before that mutation so UIKit never
            // emits a keyboard 498 -> 0 -> 498 collapse.
            textInputNavigationController.prepareKeyboardRetentionForViewReplacement()
            onSelectSubtitleWithPlayhead(target.segmentID, targetFrame)
            logEditorInteractionTrace(
                action: "edit_mode_subtitle_transport",
                phase: "adjacent_subtitle_selected",
                source: "boundary_jump",
                fields: [
                    "direction": .string("\(direction)"),
                    "source_segment_id": .string(currentSubtitleID?.uuidString ?? ""),
                    "target_segment_id": .string(target.segmentID.uuidString),
                    "target_frame": .int(targetFrame),
                    "navigation_kind": .string("adjacent_subtitle")
                ],
                flush: true
            )
        } else {
            targetFrame = landscapeEditingPlaybackBoundaryTargetFrame(direction: direction)
            action()
        }
        if editorMode.isEditing {
            // Coalesce the editing-target focus transfer so an accepted burst settles
            // once (keyboard already armed above, so a mid-burst will-hide is kept).
            scheduleBoundaryJumpEditingTargetSync(at: targetFrame)
        } else {
            syncEditingBoundaryJumpEditingTarget(at: targetFrame)
        }
        if let layout {
            centerLandscapeEditingTimeline(
                on: targetFrame,
                layout: layout,
                source: "landscape_playback_jump",
                scrollFollowSource: .boundaryJump
            )
        }
    }

    private func scheduleBoundaryJumpEditingTargetSync(at frame: Int) {
        let _ = logKeyboardLifecycleFunction()
        pendingBoundaryJumpEditingSyncTask?.cancel()
        pendingBoundaryJumpEditingSyncTask = Task { @MainActor in
            try? await Task.sleep(
                nanoseconds: Self.boundaryJumpEditingSyncDebounceNanoseconds
            )
            guard !Task.isCancelled, editorMode.isEditing else { return }
            pendingBoundaryJumpEditingSyncTask = nil
            // Refresh the grace window at settle time too: the will-hide the OS
            // emits for the burst often arrives shortly after this final focus
            // transfer, not the last raw press.
            textInputNavigationController.noteBoundaryJumpKeyboardPreservation()
            // ipad-boundary-jump-rapid-keyboard-loss diagnostics: one settle per
            // rapid burst confirms the coalesce collapsed N presses into 1 focus
            // transfer. Compare this count to video_jump_* press count in the log.
            logEditorInteractionTrace(
                action: "nle_boundary_jump_editing_sync",
                phase: "coalesced_settle",
                source: "boundary_jump",
                fields: ["settle_frame": .int(frame)],
                flush: true
            )
            syncEditingBoundaryJumpEditingTarget(at: frame)
        }
    }

    /// Kept for the shared footer signature. Main `<<` / `>>` navigation is
    /// always selection-independent, so its yellow tint no longer depends on
    /// this value.
    var isClipTransportJumpActive: Bool {
        false
    }

    private func landscapeEditingPlaybackBoundaryTargetFrame(
        direction: EditorPlaybackBoundaryJumpDirection
    ) -> Int {
        let fps = videoState.normalizedFPS
        let subtitles = timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles
        let clipBoundaryFrames = nleTimelineClips
            .filter { $0.kind == .video || $0.timelineTrackType == "video" }
            .flatMap { [$0.timelineStartFrame, $0.timelineEndFrame] }
        return PlaybackBoundaryNavigationPolicy.targetFrame(
            direction: direction == .backward ? .backward : .forward,
            currentFrame: videoState.currentFrame,
            subtitles: subtitles,
            clipBoundaryFrames: clipBoundaryFrames,
            fps: fps,
            totalFrames: timelineTotalFrames
        )
    }

    private func centerLandscapeEditingTimeline(
        on frame: Int,
        layout: EditorFrameLayout,
        source: String,
        scrollFollowSource: SubtitleEditorScrollFollowSource = .timelineTrackpad
    ) {
        guard let timelineSlot = layout.slot(for: .timelineStack) else { return }
        let targetFrame = FrameClockSync.clampedFrame(frame, totalFrames: timelineTotalFrames)
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            timelineNavigationFocusFrame = targetFrame
            subtitleEditorScrollFollowSource = scrollFollowSource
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

    private func syncEditingBoundaryJumpEditingTarget(at frame: Int) {
        let _ = logKeyboardLifecycleFunction()
        guard editorMode.isEditing else { return }
        let rows = timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles
        // C-4: reuse ContentViewModel's resident timeline-cache index when it is
        // provably aligned with these rows. Fail-closed: any mismatch rebuilds
        // the full-document index exactly as before.
        let frameIndexResolveStartedAt = CACurrentMediaTime()
        let residentIndex = EditorBoundaryJumpFrameIndexReusePolicy.residentIndex(
            timelineSubtitleFrameIndex,
            matching: rows
        )
        let index = residentIndex ?? FrameClockSegmentIndex(
            subtitles: rows,
            fps: videoState.normalizedFPS
        )
        let frameIndexElapsedMS =
            max(0, CACurrentMediaTime() - frameIndexResolveStartedAt) * 1_000
        guard let targetID = PlaybackSubtitleSync.boundaryJumpSelectionID(
            in: index,
            currentFrame: frame
        ) else {
            return
        }

        let sourceID = editingTimelineSubtitleID
            ?? editingSubtitleEditorID
            ?? selectedSubtitleID
            ?? activeSubtitleID
        textInputNavigationController.beginFastVerticalNavigation(
            to: targetID,
            from: sourceID
        )
        cancelDeferredSubtitleEditTextFocus()
        subtitleEditTextFocusTargetID = nil
        // v360 (device 20260718-163012 + owner): this settle moved only the
        // editing-target id with .keyboardRetained and never armed a focus
        // acquisition, so after << / >> the caret (first responder) stayed on the
        // OUTGOING row — navigation looked applied in the controller but the
        // active text input never moved (row-transfer XCUI: final active input
        // stayed on row 1). Mirror the proven scrub-settle
        // (synchronizeTimelineEditingTargetAfterPlayheadScrub): when the target
        // row does not already hold the focused registration, arm fast-navigation
        // focus acquisition and defer the text focus so selection, editing
        // target, focus and caret land together with the keyboard retained.
        let targetHasFocusedRegistration =
            textInputNavigationController.hasActiveTextInputRegistration(
                mode: .timeline,
                segmentID: targetID
            )
            && textInputNavigationController.hasFocusedTextInputRegistration
        // 659 (owner caret contract): a `<<` / `>>` settle is a STOPPED highlight
        // change, so the acquired caret belongs at the end of the new segment,
        // not wherever the outgoing row left it. The decision still runs through
        // the shared policy so playback and a live drag keep suppressing it.
        let caretDecision = PlayheadHighlightCaretRequestPolicy.decision(
            ownership: playheadHighlightCaretOwnership,
            isPlaying: isPlaying,
            hasEditableTarget: editableTimelineTextTargetID(targetID) != nil
        )
        if targetHasFocusedRegistration {
            editorMode = editorMode.updatingEditingTarget(
                targetID,
                focusState: .keyboardRetained
            )
        } else {
            if caretDecision.requestsCaret {
                textInputNavigationController.requestDocumentEndCaretOnNextFocus(
                    for: targetID
                )
            }
            textInputNavigationController.prepareFastNavigationFocusAcquisition(to: targetID)
            scheduleDeferredSubtitleEditTextFocus(to: targetID)
            editorMode = editorMode
                .updatingEditingTarget(targetID, focusState: .pendingAcquisition)
                .updatingKeyboardNavigation(
                    active: textInputNavigationController.isKeyboardNavigationInteractionActive
                )
        }
        logEditorInteractionTrace(
            action: "nle_boundary_jump_editing_sync",
            phase: targetHasFocusedRegistration
                ? "settle_kept_focused_target"
                : "settle_armed_focus_acquisition",
            source: "boundary_jump",
            fields: [
                "target_segment_id": .string(targetID.uuidString),
                "settle_frame": .int(frame),
                // C-4 budget evidence: which path produced the settle index and
                // how long it took. A resident reuse is O(1); the fallback is
                // the pre-C-4 whole-document build.
                "frame_index_source": .string(
                    EditorBoundaryJumpFrameIndexReusePolicy.measurementSource(
                        reusedResidentIndex: residentIndex != nil
                    )
                ),
                "frame_index_row_count": .int(rows.count),
                "frame_index_elapsed_ms": .double(frameIndexElapsedMS),
                "target_has_focused_registration": .bool(targetHasFocusedRegistration),
                "caret_ownership": .string("\(playheadHighlightCaretOwnership)"),
                "caret_requested_on_highlight": .bool(
                    caretDecision.requestsCaret && !targetHasFocusedRegistration
                ),
                "caret_request_suppressed_reason": .string(caretDecision.suppressionReason)
            ],
            flush: true
        )
        subtitleEditorScrollFollowSource = .boundaryJump
        timelineNavigationFocusFrame = FrameClockSync.clampedFrame(
            frame,
            totalFrames: timelineTotalFrames
        )
    }
}

private struct LandscapeEditingVideoCornerHandleView: View {
    let videoStartX: CGFloat
    let videoBottomY: CGFloat
    let frameWidth: CGFloat
    let onDragChanged: (CGFloat, CGFloat) -> Void

    @State private var isDragActive = false
    @State private var dragStartVideoStartX: CGFloat?
    @State private var dragStartVideoBottomY: CGFloat?
    @State private var dragStartLocation: CGPoint?

    var body: some View {
        ZStack(alignment: .topLeading) {
            LShapeHandle(isActive: isDragActive, isMirrored: true)
                .shadow(color: Color.black.opacity(0.48), radius: 5, x: -1, y: 1)
                .offset(EditorLayoutLHandleTouchTarget.landscapeEditingVisibleOffset)
        }
        .frame(
            width: EditorLayoutLHandleTouchTarget.landscapeEditingSize.width,
            height: EditorLayoutLHandleTouchTarget.landscapeEditingSize.height,
            alignment: .topLeading
        )
        .background(Color.black.opacity(EditorLayoutLHandleTouchTarget.invisibleHitAreaOpacity))
        .contentShape(Rectangle())
        .overlay {
            LandscapeEditingVideoCornerHitSurface(
                videoStartX: videoStartX,
                videoBottomY: videoBottomY,
                frameWidth: frameWidth,
                onActiveChanged: setDragActive,
                onDragChanged: onDragChanged
            )
            .frame(
                width: EditorLayoutLHandleTouchTarget.landscapeEditingSize.width,
                height: EditorLayoutLHandleTouchTarget.landscapeEditingSize.height
            )
        }
        .zIndex(EditorLayoutLHandleTouchTarget.topmostZIndex)
        .highPriorityGesture(cornerDragGesture, including: .all)
    }

    private var cornerDragGesture: some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .global)
            .onChanged { value in
                let isStarting = dragStartVideoStartX == nil
                    || dragStartVideoBottomY == nil
                if !isDragActive {
                    var transaction = Transaction(animation: nil)
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        isDragActive = true
                    }
                }
                if dragStartVideoStartX == nil {
                    dragStartVideoStartX = videoStartX
                    dragStartVideoBottomY = videoBottomY
                    dragStartLocation = value.startLocation
                }

                let startLocation = dragStartLocation ?? value.startLocation
                let translation = CGSize(
                    width: value.location.x - startLocation.x,
                    height: value.location.y - startLocation.y
                )
                let targetVideoStartX = EditorLayoutLHandleTouchTarget.landscapeEditingTargetVideoStartX(
                    startVideoStartX: dragStartVideoStartX ?? videoStartX,
                    translationX: translation.width,
                    frameWidth: frameWidth
                )
                let targetVideoBottomY =
                    (dragStartVideoBottomY ?? videoBottomY) + translation.height
                if isStarting {
                    logDrag(
                        phase: "began",
                        translation: translation,
                        targetVideoStartX: targetVideoStartX,
                        targetVideoBottomY: targetVideoBottomY
                    )
                }
                onDragChanged(targetVideoStartX, targetVideoBottomY)
            }
            .onEnded { value in
                let startLocation = dragStartLocation ?? value.startLocation
                let translation = CGSize(
                    width: value.location.x - startLocation.x,
                    height: value.location.y - startLocation.y
                )
                let targetVideoStartX = EditorLayoutLHandleTouchTarget.landscapeEditingTargetVideoStartX(
                    startVideoStartX: dragStartVideoStartX ?? videoStartX,
                    translationX: translation.width,
                    frameWidth: frameWidth
                )
                let targetVideoBottomY =
                    (dragStartVideoBottomY ?? videoBottomY) + translation.height
                logDrag(
                    phase: "ended",
                    translation: translation,
                    targetVideoStartX: targetVideoStartX,
                    targetVideoBottomY: targetVideoBottomY
                )
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    isDragActive = false
                }
                dragStartVideoStartX = nil
                dragStartVideoBottomY = nil
                dragStartLocation = nil
            }
    }

    private func setDragActive(_ active: Bool) {
        guard isDragActive != active else { return }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            isDragActive = active
        }
    }

    private func logDrag(
        phase: String,
        translation: CGSize,
        targetVideoStartX: CGFloat,
        targetVideoBottomY: CGFloat
    ) {
        AutomationLogger.shared.log(
            "editor_layout_l_handle_drag",
            fields: [
                "phase": .string(phase),
                "mode": .string("landscape_editing"),
                "touch_source": .string("l_handle"),
                "hit_target": .string("video_bottom_left_resize"),
                "translation_x": .double(Double(translation.width)),
                "translation_y": .double(Double(translation.height)),
                "video_start_x": .double(Double(videoStartX)),
                "video_bottom_y": .double(Double(videoBottomY)),
                "target_video_start_x": .double(Double(targetVideoStartX)),
                "target_video_bottom_y": .double(Double(targetVideoBottomY)),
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

private struct LandscapeEditingVideoCornerHitSurface: UIViewRepresentable {
    let videoStartX: CGFloat
    let videoBottomY: CGFloat
    let frameWidth: CGFloat
    let onActiveChanged: (Bool) -> Void
    let onDragChanged: (CGFloat, CGFloat) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            videoStartX: videoStartX,
            videoBottomY: videoBottomY,
            frameWidth: frameWidth,
            onActiveChanged: onActiveChanged,
            onDragChanged: onDragChanged
        )
    }

    func makeUIView(context: Context) -> UIView {
        let view = FrontmostLHandleHitView(frame: .zero)
        view.isOpaque = false
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = true
        view.isAccessibilityElement = true
        view.accessibilityIdentifier = "handle.video.bottom_left_resize"
        view.accessibilityLabel = AppUIStrings.editorLayoutVerticalResizeHandleTitle
        view.accessibilityHint = "Drag horizontally or vertically to resize the video player"
        view.coordinator = context.coordinator
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.videoStartX = videoStartX
        context.coordinator.videoBottomY = videoBottomY
        context.coordinator.frameWidth = frameWidth
        context.coordinator.onActiveChanged = onActiveChanged
        context.coordinator.onDragChanged = onDragChanged
        (uiView as? FrontmostLHandleHitView)?.coordinator = context.coordinator
    }

    final class Coordinator: NSObject {
        var videoStartX: CGFloat
        var videoBottomY: CGFloat
        var frameWidth: CGFloat
        var onActiveChanged: (Bool) -> Void
        var onDragChanged: (CGFloat, CGFloat) -> Void
        private var dragStartVideoStartX: CGFloat?
        private var dragStartVideoBottomY: CGFloat?

        init(
            videoStartX: CGFloat,
            videoBottomY: CGFloat,
            frameWidth: CGFloat,
            onActiveChanged: @escaping (Bool) -> Void,
            onDragChanged: @escaping (CGFloat, CGFloat) -> Void
        ) {
            self.videoStartX = videoStartX
            self.videoBottomY = videoBottomY
            self.frameWidth = frameWidth
            self.onActiveChanged = onActiveChanged
            self.onDragChanged = onDragChanged
        }

        func handleTouchBegan(hitSurface: String) {
            dragStartVideoStartX = videoStartX
            dragStartVideoBottomY = videoBottomY
            onActiveChanged(true)
            let targetStartX = targetVideoStartX(translationX: 0)
            let targetBottomY = targetVideoBottomY(translationY: 0)
            logDrag(
                phase: "began",
                translation: .zero,
                targetVideoStartX: targetStartX,
                targetVideoBottomY: targetBottomY,
                hitSurface: hitSurface
            )
        }

        func handleTouchMoved(translation: CGSize) {
            onDragChanged(
                targetVideoStartX(translationX: translation.width),
                targetVideoBottomY(translationY: translation.height)
            )
        }

        func handleTouchEnded(translation: CGSize, hitSurface: String) {
            let targetStartX = targetVideoStartX(translationX: translation.width)
            let targetBottomY = targetVideoBottomY(translationY: translation.height)
            logDrag(
                phase: "ended",
                translation: translation,
                targetVideoStartX: targetStartX,
                targetVideoBottomY: targetBottomY,
                hitSurface: hitSurface
            )
            onActiveChanged(false)
            dragStartVideoStartX = nil
            dragStartVideoBottomY = nil
        }

        func handleTouchCancelled(translation: CGSize, hitSurface: String) {
            logDrag(
                phase: "cancelled",
                translation: translation,
                targetVideoStartX: targetVideoStartX(translationX: translation.width),
                targetVideoBottomY: targetVideoBottomY(translationY: translation.height),
                hitSurface: hitSurface
            )
            onActiveChanged(false)
            dragStartVideoStartX = nil
            dragStartVideoBottomY = nil
        }

        private func targetVideoStartX(translationX: CGFloat) -> CGFloat {
            EditorLayoutLHandleTouchTarget.landscapeEditingTargetVideoStartX(
                startVideoStartX: dragStartVideoStartX ?? videoStartX,
                translationX: translationX,
                frameWidth: frameWidth
            )
        }

        private func targetVideoBottomY(translationY: CGFloat) -> CGFloat {
            (dragStartVideoBottomY ?? videoBottomY) + translationY
        }

        private func logDrag(
            phase: String,
            translation: CGSize,
            targetVideoStartX: CGFloat,
            targetVideoBottomY: CGFloat,
            hitSurface: String
        ) {
            AutomationLogger.shared.log(
                "editor_layout_l_handle_drag",
                fields: [
                    "phase": .string(phase),
                    "mode": .string("landscape_editing"),
                    "touch_source": .string("l_handle"),
                    "hit_target": .string("video_bottom_left_resize"),
                    "translation_x": .double(Double(translation.width)),
                    "translation_y": .double(Double(translation.height)),
                    "video_start_x": .double(Double(videoStartX)),
                    "video_bottom_y": .double(Double(videoBottomY)),
                    "target_video_start_x": .double(Double(targetVideoStartX)),
                    "target_video_bottom_y": .double(Double(targetVideoBottomY)),
                    "target_video_start_x_clamped": .double(
                        Double(EditorFrameLayout.clampedLandscapeEditingVideoStartX(targetVideoStartX))
                    ),
                    "touch_target_width": .double(Double(EditorLayoutLHandleTouchTarget.landscapeEditingSize.width)),
                    "touch_target_height": .double(Double(EditorLayoutLHandleTouchTarget.landscapeEditingSize.height)),
                    "topmost_z_index": .double(EditorLayoutLHandleTouchTarget.topmostZIndex),
                    "hit_test_priority": .string("frontmost_l_handle"),
                    "hit_surface": .string(hitSurface)
                ]
            )
        }
    }

    final class FrontmostLHandleHitView: UIView, UIGestureRecognizerDelegate {
        weak var coordinator: Coordinator?
        private var didLogReady = false
        private var didLogPointInside = false
        private var didLogWindowGestureRejected = false
        private var touchStartPoint: CGPoint?
        // The touch `touchesBegan` admitted, and the only thing the terminal
        // phases may consult. The policy arms mid-gesture, so a resize begun while
        // dormant must still be able to finish: re-asking on the way out would
        // strand `touchStartPoint` and leave the coordinator mid-resize permanently.
        private var trackedTouch: UITouch?
        private var windowPanGR: UIPanGestureRecognizer?
        private var isWindowPanningHandle = false

        override func layoutSubviews() {
            super.layoutSubviews()
            promoteToFront()
            guard !didLogReady else { return }
            didLogReady = true
            AutomationLogger.shared.log(
                "editor_layout_l_handle_hit_surface_ready",
                fields: [
                    "mode": .string("landscape_editing"),
                    "hit_target": .string("video_bottom_left_resize"),
                    "bounds_width": .double(Double(bounds.width)),
                    "bounds_height": .double(Double(bounds.height)),
                    "frame_x": .double(Double(frame.minX)),
                    "frame_y": .double(Double(frame.minY)),
                    "frame_width": .double(Double(frame.width)),
                    "frame_height": .double(Double(frame.height)),
                    "topmost_z_index": .double(EditorLayoutLHandleTouchTarget.topmostZIndex),
                    "hit_test_priority": .string("frontmost_l_handle")
                ]
            )
        }

        override func didMoveToSuperview() {
            super.didMoveToSuperview()
            promoteToFront()
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            promoteToFront()
            installWindowGestureIfNeeded()
        }

        override func willMove(toWindow newWindow: UIWindow?) {
            if newWindow == nil {
                removeWindowGesture()
            }
            super.willMove(toWindow: newWindow)
        }

        private func promoteToFront() {
            layer.zPosition = CGFloat(EditorLayoutLHandleTouchTarget.topmostZIndex)
            superview?.bringSubviewToFront(self)
        }

        private func installWindowGestureIfNeeded() {
            guard windowPanGR == nil,
                  let window else { return }
            let recognizer = UIPanGestureRecognizer(
                target: self,
                action: #selector(handleWindowPan(_:))
            )
            recognizer.cancelsTouchesInView = false
            recognizer.delaysTouchesBegan = false
            recognizer.delaysTouchesEnded = false
            recognizer.delegate = self
            window.addGestureRecognizer(recognizer)
            windowPanGR = recognizer
            AutomationLogger.shared.log(
                "editor_layout_l_handle_window_gesture_installed",
                fields: [
                    "mode": .string("landscape_editing"),
                    "hit_target": .string("video_bottom_left_resize"),
                    "topmost_z_index": .double(EditorLayoutLHandleTouchTarget.topmostZIndex),
                    "hit_test_priority": .string("frontmost_l_handle")
                ]
            )
        }

        private func removeWindowGesture() {
            if let recognizer = windowPanGR {
                recognizer.view?.removeGestureRecognizer(recognizer)
                windowPanGR = nil
                isWindowPanningHandle = false
                AutomationLogger.shared.log(
                    "editor_layout_l_handle_window_gesture_removed",
                    fields: [
                        "mode": .string("landscape_editing"),
                        "hit_target": .string("video_bottom_left_resize")
                    ]
                )
            }
        }

        private func isWindowPointInsideHandle(_ windowPoint: CGPoint) -> Bool {
            guard let window else { return false }
            let localPoint = convert(windowPoint, from: window)
            return bounds.contains(localPoint)
        }

        private func isWindowPointOwnedByHandle(_ windowPoint: CGPoint) -> Bool {
            guard let window,
                  isWindowPointInsideHandle(windowPoint),
                  let hitView = window.hitTest(windowPoint, with: nil)
            else { return false }
            return hitView === self || hitView.isDescendant(of: self)
        }

        private func logWindowGestureRejected(reason: String) {
            guard !didLogWindowGestureRejected else { return }
            didLogWindowGestureRejected = true
            AutomationLogger.shared.log(
                "editor_layout_l_handle_window_gesture_rejected",
                fields: [
                    "mode": .string("landscape_editing"),
                    "hit_target": .string("video_bottom_left_resize"),
                    "reason": .string(reason),
                    "topmost_z_index": .double(EditorLayoutLHandleTouchTarget.topmostZIndex),
                    "hit_test_priority": .string("frontmost_l_handle")
                ]
            )
        }

        private func localPoint(fromWindowPoint windowPoint: CGPoint) -> CGPoint {
            convert(windowPoint, from: window)
        }

        @objc private func handleWindowPan(_ recognizer: UIPanGestureRecognizer) {
            guard let window else { return }
            let windowPoint = recognizer.location(in: window)
            let localPoint = localPoint(fromWindowPoint: windowPoint)
            switch recognizer.state {
            case .began:
                isWindowPanningHandle = bounds.contains(localPoint)
                guard isWindowPanningHandle else { return }
                touchStartPoint = localPoint
                coordinator?.handleTouchBegan(hitSurface: "window_pan_overlay")
            case .changed:
                guard isWindowPanningHandle else { return }
                let startPoint = touchStartPoint ?? localPoint
                coordinator?.handleTouchMoved(translation: CGSize(
                    width: localPoint.x - startPoint.x,
                    height: localPoint.y - startPoint.y
                ))
            case .ended:
                guard isWindowPanningHandle else { return }
                let startPoint = touchStartPoint ?? localPoint
                coordinator?.handleTouchEnded(
                    translation: CGSize(
                        width: localPoint.x - startPoint.x,
                        height: localPoint.y - startPoint.y
                    ),
                    hitSurface: "window_pan_overlay"
                )
                isWindowPanningHandle = false
                touchStartPoint = nil
            case .cancelled, .failed:
                guard isWindowPanningHandle else { return }
                let startPoint = touchStartPoint ?? localPoint
                coordinator?.handleTouchCancelled(
                    translation: CGSize(
                        width: localPoint.x - startPoint.x,
                        height: localPoint.y - startPoint.y
                    ),
                    hitSurface: "window_pan_overlay"
                )
                isWindowPanningHandle = false
                touchStartPoint = nil
            default:
                break
            }
        }

        override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            if gestureRecognizer === windowPanGR {
                let windowPoint = gestureRecognizer.location(in: window)
                guard isWindowPointInsideHandle(windowPoint) else {
                    return false
                }
                guard isWindowPointOwnedByHandle(windowPoint) else {
                    logWindowGestureRejected(reason: "frontmost_view_mismatch")
                    return false
                }
                return true
            }
            return true
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            gestureRecognizer === windowPanGR
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRequireFailureOf otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            false
        }

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            let inside = bounds.contains(point)
            if inside && !didLogPointInside {
                didLogPointInside = true
                AutomationLogger.shared.log(
                    "editor_layout_l_handle_hit_surface_point_inside",
                    fields: [
                        "mode": .string("landscape_editing"),
                        "hit_target": .string("video_bottom_left_resize"),
                        "point_x": .double(Double(point.x)),
                        "point_y": .double(Double(point.y)),
                        "bounds_width": .double(Double(bounds.width)),
                        "bounds_height": .double(Double(bounds.height)),
                        "topmost_z_index": .double(EditorLayoutLHandleTouchTarget.topmostZIndex),
                        "hit_test_priority": .string("frontmost_l_handle")
                    ]
                )
            }
            return inside
        }

        // This surface is forced topmost, so it sees the palm before anything
        // beneath it can: without a type filter a palm resting near the handle
        // starts a resize that the Pencil never asked for.
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            PencilInputPolicy.noteTouches(touches)
            super.touchesBegan(touches, with: event)
            guard let touch = PencilInputPolicy.admissible(touches).first else { return }
            trackedTouch = touch
            touchStartPoint = touch.location(in: self)
            coordinator?.handleTouchBegan(hitSurface: "uikit_raw_touch_overlay")
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            super.touchesMoved(touches, with: event)
            // Tracked-ness, not the policy, decides moves (decided once at
            // .began) — re-asking froze an admitted resize drag when the
            // policy armed mid-gesture.
            guard let touch = trackedTouch, touches.contains(touch) else { return }
            let location = touch.location(in: self)
            let startPoint = touchStartPoint ?? location
            coordinator?.handleTouchMoved(translation: CGSize(
                width: location.x - startPoint.x,
                height: location.y - startPoint.y
            ))
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            super.touchesEnded(touches, with: event)
            guard let touch = trackedTouch, touches.contains(touch) else { return }
            let location = touch.location(in: self)
            let startPoint = touchStartPoint ?? location
            trackedTouch = nil
            coordinator?.handleTouchEnded(
                translation: CGSize(
                    width: location.x - startPoint.x,
                    height: location.y - startPoint.y
                ),
                hitSurface: "uikit_raw_touch_overlay"
            )
            touchStartPoint = nil
        }

        // A palm's cancellation must not tear down the resize the Pencil is
        // driving, nor clear the origin that resize is still measured against —
        // tracked-ness already says so, since the palm was refused at began.
        // System cancellation (gesture takeover, incoming call, etc.) routes the
        // most easily-mistaken touches through here, so consulting the policy
        // again would strand precisely the resize it is meant to protect.
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            super.touchesCancelled(touches, with: event)
            guard let touch = trackedTouch, touches.contains(touch) else { return }
            let location = touch.location(in: self)
            let startPoint = touchStartPoint ?? location
            trackedTouch = nil
            coordinator?.handleTouchCancelled(
                translation: CGSize(
                    width: location.x - startPoint.x,
                    height: location.y - startPoint.y
                ),
                hitSurface: "uikit_raw_touch_overlay"
            )
            touchStartPoint = nil
        }
    }
}
