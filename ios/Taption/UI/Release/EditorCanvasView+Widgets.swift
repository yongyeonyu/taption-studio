import SwiftUI

extension EditorCanvasView {
    @ViewBuilder
    func editorWidgetOverlay(
        waveformWidgetFrame: CGRect?,
        subtitleSegmentsWidgetFrame: CGRect?,
        bottomMenuWidgetFrame: CGRect?,
        editorUIMode: EditorUIMode?,
        padLandscapeLayout: EditorPadLandscapeLayout?,
        topReservedHeight: CGFloat,
        containerHeight: CGFloat
    ) -> some View {
        ZStack(alignment: .topLeading) {
            if let padLandscapeLayout {
                EditorPanelBoundaryLayer(
                    layout: padLandscapeLayout,
                    topReservedHeight: topReservedHeight
                )
            }
            if let waveformWidgetFrame,
               let subtitleSegmentsWidgetFrame,
               let playheadBridge = timelinePlayheadBridge(
                waveformFrame: waveformWidgetFrame,
                subtitleSegmentsFrame: subtitleSegmentsWidgetFrame,
                bottomMenuFrame: bottomMenuWidgetFrame,
                containerHeight: containerHeight
            ) {
                // Use the shared waveformVerticalScale helper so the overlay scale
                // and the WaveformPanelView scale always share the same condition
                // (including the bottomMenuFrame.width guard that distinguishes
                // landscape from wide-portrait layouts).
                let waveformOverlayVerticalScale = waveformVerticalScale(
                    waveformFrame: waveformWidgetFrame,
                    bottomMenuFrame: bottomMenuWidgetFrame,
                    containerHeight: containerHeight
                )
                let playheadScrubLayout = TimelineViewportLayout.make(
                    viewportWidth: waveformWidgetFrame.width,
                    currentFrame: videoState.currentFrame,
                    totalFrames: timelineTotalFrames,
                    zoomState: timelineZoomState,
                    viewportState: timelineViewportState,
                    followsPlaybackCentered: playbackClockIsPlaying
                )
                TimelinePlayheadOverlayView(
                    playheadBridge: playheadBridge,
                    waveformWidgetFrame: waveformWidgetFrame,
                    subtitleSegmentsWidgetFrame: subtitleSegmentsWidgetFrame,
                    videoState: videoState,
                    playTimePublisher: playTimePublisher,
                    timelineTotalFrames: timelineTotalFrames,
                    timelineSubtitles: timelineSubtitles,
                    timelineSubtitlesRevision: subtitleSourceRevision,
                    nleTimelineClips: nleTimelineClips,
                    nleTimelineClipIndex: TimelinePlayheadClipIndex(clips: nleTimelineClips),
                    selectedNLEClipID: selectedNLEClipID,
                    currentPlayheadVisualState: currentPlayheadVisualState,
                    showsBridgeLine: !isPlayheadSliceDragActive,
                    trackpadSliceVisualOffsetY: trackpadSliceVisualOffsetY,
                    sliceEditTarget: timelineSliceEditTarget,
                    playheadScrubLayout: playheadScrubLayout,
                    activeSubtitleText: activeSubtitleText,
                    isPlaying: playbackClockIsPlaying,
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
                    requestNLEClipSplit: { _, splitFrame in
                        _ = performPlayheadSliceGestureAction(
                            .clipSplit,
                            playheadFrame: splitFrame,
                            source: "playhead_slice_handle"
                        )
                    },
                    requestNLEClipBoundaryDelete: { playheadFrame in
                        _ = performPlayheadSliceGestureAction(
                            .clipBoundaryDelete,
                            playheadFrame: playheadFrame,
                            source: "playhead_slice_handle"
                        )
                    },
                    requestSubtitleDelete: { segmentID in
                        let playheadFrame = FrameClockSync.clampedFrame(
                            videoState.currentFrame,
                            totalFrames: timelineTotalFrames
                        )
                        guard !isPlayheadOnSubtitleBoundary(playheadFrame, segmentID: segmentID) else { return }
                        requestSubtitleDelete(
                            segmentID: segmentID,
                            source: "playhead_slice_handle_subtitle_delete",
                            requiresSelection: false
                        )
                    },
                    requestSilenceDelete: { silence in
                        let playheadFrame = FrameClockSync.clampedFrame(
                            videoState.currentFrame,
                            totalFrames: timelineTotalFrames
                        )
                        guard !isPlayheadOnSegmentBoundary(playheadFrame, segment: silence) else { return }
                        onDeleteSilenceSegment(silence)
                    },
                    requestSubtitleTimingAlignment: {
                        requestTrackpadTabTiming(source: "playhead_handle_single_finger_slice")
                    },
                    onSliceDragOffsetChanged: { offset in
                        updateTrackpadSliceVisualOffset(offset)
                    },
                    onRequestFrameJump: requestVideoFrameJump,
                    onPlayheadKnobLongPress: presentPlayheadKnobActionPopup,
                    waveformVerticalScale: waveformOverlayVerticalScale,
                    hidesPlayheadWidgets: isVideoCanvasSettingsPopoverPresented
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .zIndex(80)
            }
            if let padLandscapeLayout {
                EditorLayoutSplitHandleLayer(
                    layout: padLandscapeLayout,
                    topReservedHeight: topReservedHeight,
                    isEditing: editorMode.isEditing,
                    hidesCornerHandle: isVideoCanvasSettingsPopoverPresented,
                    onPreferenceChanged: { preference in
                        activeEditorLayoutPreference = preference
                    }
                )
            }
        }
    }

    /// Flag-on host path (EditorWidgetHostInteractionFencePolicy): wraps each
    /// widget in exactly the interaction fence it needs, so a zoom/viewport
    /// publish no longer re-evaluates widgets that do not consume it.
    @ViewBuilder
    func fencedWidgetView(
        for kind: EditorWidgetKind,
        editorUIMode: EditorUIMode?,
        padLandscapeLayout: EditorPadLandscapeLayout?,
        specs: [EditorWidgetSpec],
        renderedSpecs: [EditorWidgetSpec],
        topReservedHeight: CGFloat,
        containerHeight: CGFloat
    ) -> some View {
        switch EditorWidgetHostInteractionFencePolicy.fence(for: kind) {
        case .interactionReader:
            TimelineInteractionReader(store: timelineInteraction) {
                widgetView(
                    for: kind,
                    editorUIMode: editorUIMode,
                    padLandscapeLayout: padLandscapeLayout,
                    specs: specs,
                    renderedSpecs: renderedSpecs,
                    topReservedHeight: topReservedHeight,
                    containerHeight: containerHeight
                )
            }
        case .editingGateReader:
            let duration = videoState.duration > 0
                ? videoState.duration
                : Double(max(timelineTotalFrames, 1)) / max(videoState.normalizedFPS, 0.001)
            let detailWindowDuration = editorInterfaceSettings.zoomWindowDurationSeconds
            TimelineEditingGateReader(
                store: timelineInteraction,
                resolveGate: { zoomState in
                    return zoomState.allowsTimelineEditing(
                        totalDuration: duration,
                        detailWindowDuration: detailWindowDuration
                    )
                }
            ) { editingGate in
                widgetView(
                    for: kind,
                    editorUIMode: editorUIMode,
                    padLandscapeLayout: padLandscapeLayout,
                    specs: specs,
                    renderedSpecs: renderedSpecs,
                    topReservedHeight: topReservedHeight,
                    containerHeight: containerHeight,
                    timelineEditingGateOverride: editingGate
                )
            }
            .id(
                TimelineEditingGateDependencyKey(
                    totalDuration: duration,
                    detailWindowDuration: detailWindowDuration
                )
            )
        case .none:
            widgetView(
                for: kind,
                editorUIMode: editorUIMode,
                padLandscapeLayout: padLandscapeLayout,
                specs: specs,
                renderedSpecs: renderedSpecs,
                topReservedHeight: topReservedHeight,
                containerHeight: containerHeight
            )
        }
    }

    @ViewBuilder
    func widgetView(
        for kind: EditorWidgetKind,
        editorUIMode: EditorUIMode?,
        padLandscapeLayout: EditorPadLandscapeLayout?,
        specs: [EditorWidgetSpec],
        renderedSpecs: [EditorWidgetSpec],
        topReservedHeight: CGFloat,
        containerHeight: CGFloat,
        timelineEditingGateOverride: Bool? = nil
    ) -> some View {
        switch kind {
        case .subtitleEditor:
            subtitleEditorWidgetView(
                editorUIMode: editorUIMode,
                padLandscapeLayout: padLandscapeLayout,
                topReservedHeight: topReservedHeight,
                timelineEditingGateOverride: timelineEditingGateOverride
            )
        case .videoPlayer:
            videoPlayerWidgetView(
                editorUIMode: editorUIMode,
                topReservedHeight: topReservedHeight
            )
        case .waveform:
            waveformWidgetView(
                renderedSpecs: renderedSpecs,
                topReservedHeight: topReservedHeight,
                containerHeight: containerHeight
            )
        case .subtitleSegments:
            subtitleSegmentsWidgetView(
                editorUIMode: editorUIMode,
                padLandscapeLayout: padLandscapeLayout,
                renderedSpecs: renderedSpecs,
                topReservedHeight: topReservedHeight,
                containerHeight: containerHeight
            )
        case .bottomMenu:
            bottomMenuWidgetView(
                editorUIMode: editorUIMode,
                renderedSpecs: renderedSpecs,
                topReservedHeight: topReservedHeight,
                containerHeight: containerHeight
            )
        case .keyboardEditBar:
            KeyboardEditBarView()
                .environment(\.editorInterfaceSettings, editorInterfaceSettings)
        }
    }
}
