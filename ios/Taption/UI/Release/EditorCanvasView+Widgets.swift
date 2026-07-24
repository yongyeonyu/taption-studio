import SwiftUI

extension EditorCanvasView {
    func widgetFrame(
        for kind: EditorWidgetKind,
        from specs: [EditorWidgetSpec],
        topReservedHeight: CGFloat
    ) -> CGRect? {
        specs.first { spec in
            spec.kind == kind
        }.map { spec in
            spec.frame.offsetBy(dx: 0, dy: topReservedHeight)
        }
    }

    func keyboardLiftedWidgetSpecs(
        from specs: [EditorWidgetSpec],
        topReservedHeight: CGFloat,
        containerHeight: CGFloat
    ) -> [EditorWidgetSpec] {
        let liftedSegmentsFrame = subtitleSegmentsWidgetFrame(
            from: specs,
            topReservedHeight: topReservedHeight,
            containerHeight: containerHeight
        )
        let liftedEditorFrame = subtitleEditorWidgetFrame(
            from: specs,
            topReservedHeight: topReservedHeight,
            containerHeight: containerHeight,
            liftedSegmentsFrame: liftedSegmentsFrame
        )
        let keyboardEditingFrames = keyboardEditingWidgetFrames(
            from: specs,
            topReservedHeight: topReservedHeight,
            containerHeight: containerHeight,
            liftedSegmentsFrame: liftedSegmentsFrame,
            liftedEditorFrame: liftedEditorFrame
        )

        return specs.map { spec in
            if let frame = keyboardEditingFrames[spec.kind] {
                let liftedHostFrame = frame.offsetBy(dx: 0, dy: -topReservedHeight)
                return EditorWidgetSpec(
                    kind: spec.kind,
                    frame: liftedHostFrame,
                    opacity: spec.opacity,
                    allowsHitTesting: spec.allowsHitTesting,
                    accessibilityHidden: spec.accessibilityHidden
                )
            } else {
                return spec
            }
        }
    }

    func keyboardEditingWidgetFrames(
        from specs: [EditorWidgetSpec],
        topReservedHeight: CGFloat,
        containerHeight: CGFloat,
        liftedSegmentsFrame: CGRect?,
        liftedEditorFrame: CGRect?
    ) -> [EditorWidgetKind: CGRect] {
        var frames: [EditorWidgetKind: CGRect] = [:]
        if let liftedSegmentsFrame {
            frames[.subtitleSegments] = liftedSegmentsFrame
        }
        if let liftedEditorFrame {
            frames[.subtitleEditor] = liftedEditorFrame
        }

        guard layoutKeyboardHeight > 80,
              editingTimelineSubtitleID != nil,
              let liftedSegmentsFrame,
              let subtitleEditorFrame = widgetFrame(
                for: .subtitleEditor,
                from: specs,
                topReservedHeight: topReservedHeight
              ),
              let videoPlayerFrame = widgetFrame(
                for: .videoPlayer,
                from: specs,
                topReservedHeight: topReservedHeight
              ),
              let waveformFrame = widgetFrame(
                for: .waveform,
                from: specs,
                topReservedHeight: topReservedHeight
              ),
              let bottomMenuFrame = widgetFrame(
                for: .bottomMenu,
                from: specs,
                topReservedHeight: topReservedHeight
              ) else {
            return frames
        }

        let usesLandscapeEditingDensity = usesLandscapeKeyboardEditingDensity(
            bottomMenuFrame: bottomMenuFrame,
            containerHeight: containerHeight
        )
        frames.merge(
            EditorWidgetLayoutBuilder.keyboardEditingFrames(
                containerHeight: containerHeight,
                keyboardHeight: layoutKeyboardHeight,
                topReservedHeight: topReservedHeight,
                liftedSegmentsFrame: liftedSegmentsFrame,
                subtitleEditorFrame: subtitleEditorFrame,
                videoPlayerFrame: videoPlayerFrame,
                waveformFrame: waveformFrame,
                bottomMenuFrame: bottomMenuFrame,
                usesLandscapeEditingDensity: usesLandscapeEditingDensity
            )
        ) { _, new in new }

        return frames
    }

    func usesLandscapeKeyboardEditingDensity(
        bottomMenuFrame: CGRect?,
        containerHeight: CGFloat
    ) -> Bool {
        layoutKeyboardHeight > 80
            && editingTimelineSubtitleID != nil
            && (bottomMenuFrame?.width ?? 0) > containerHeight
    }

    func waveformVerticalScale(
        waveformFrame: CGRect?,
        bottomMenuFrame: CGRect?,
        containerHeight: CGFloat
    ) -> CGFloat {
        usesLandscapeKeyboardEditingDensity(
            bottomMenuFrame: bottomMenuFrame,
            containerHeight: containerHeight
        ) && (waveformFrame?.width ?? 0) > containerHeight
            ? EditorWaveformLayoutMetrics.landscapeKeyboardEditingWaveformHeightScale
            : 1
    }

    func waveformWidgetFrame(
        from specs: [EditorWidgetSpec],
        topReservedHeight: CGFloat
    ) -> CGRect? {
        widgetFrame(for: .waveform, from: specs, topReservedHeight: topReservedHeight)
    }

    func bottomMenuWidgetFrame(
        from specs: [EditorWidgetSpec],
        topReservedHeight: CGFloat
    ) -> CGRect? {
        widgetFrame(for: .bottomMenu, from: specs, topReservedHeight: topReservedHeight)
    }

    func transportLiftAdjustment(
        subtitleSegmentsFrame: CGRect?,
        bottomMenuFrame: CGRect?,
        containerHeight: CGFloat
    ) -> CGFloat {
        if usesLandscapeKeyboardEditingDensity(
            bottomMenuFrame: bottomMenuFrame,
            containerHeight: containerHeight
        ) {
            return 0
        }
        guard editorInterfaceSettings.playbackWidgetPosition == .topOfTouchpad,
              let subtitleSegmentsFrame else {
            return 0
        }
        let trackGeometry = TimelineSubtitleTrackGeometry.resolve(
            subtitleSegmentsFrame: subtitleSegmentsFrame,
            editorInterfaceSettings: editorInterfaceSettings
        )
        return trackGeometry.trackpadHeight
            + TimelineTrackpadSurfaceLayout.transportLiftExtension(isPlaybackWidgetAtTop: true)
    }

    func timelinePlayheadBridge(
        waveformFrame: CGRect?,
        subtitleSegmentsFrame: CGRect?,
        bottomMenuFrame: CGRect?,
        containerHeight: CGFloat
    ) -> TimelinePlayheadBridge? {
        guard let waveformFrame,
              let subtitleSegmentsFrame,
              videoState.totalFrames > 0 else {
            return nil
        }
        let verticalScale = waveformVerticalScale(
            waveformFrame: waveformFrame,
            bottomMenuFrame: bottomMenuFrame,
            containerHeight: containerHeight
        )
        let trackGeometry = TimelineSubtitleTrackGeometry.resolve(
            subtitleSegmentsFrame: subtitleSegmentsFrame,
            editorInterfaceSettings: editorInterfaceSettings
        )
        guard let bridgeLayout = TimelinePlayheadBridgeLayout.resolve(
            waveformFrame: waveformFrame,
            subtitleSegmentsFrame: subtitleSegmentsFrame,
            trackGeometry: trackGeometry,
            waveformVerticalScale: verticalScale
        ) else { return nil }

        let viewportLayout = TimelineViewportLayout.make(
            viewportWidth: max(1, waveformFrame.width),
            currentFrame: videoState.currentFrame,
            totalFrames: max(timelineTotalFrames, 1),
            zoomState: timelineZoomState,
            viewportState: timelineViewportState,
            followsPlaybackCentered: playbackClockIsPlaying
        )
        return TimelinePlayheadBridge(
            xPosition: waveformFrame.minX + viewportLayout.playheadScreenX,
            topY: bridgeLayout.topY,
            bottomY: bridgeLayout.bottomY
        )
    }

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
            let bottomMenuCanvasFrame = widgetFrame(
                for: .bottomMenu,
                from: renderedSpecs,
                topReservedHeight: topReservedHeight
            )
            let currentWaveformFrame = widgetFrame(
                for: .waveform,
                from: renderedSpecs,
                topReservedHeight: topReservedHeight
            )
            let verticalScale = waveformVerticalScale(
                waveformFrame: currentWaveformFrame,
                bottomMenuFrame: bottomMenuCanvasFrame,
                containerHeight: containerHeight
            )
            WaveformPanelView(
                presentationStore: waveformPresentationStore,
                speechRegionLoadState: waveformSpeechRegionLoadState,
                speechRegionDisplayProgress: waveformSpeechRegionDisplayProgress,
                speechRanges: waveformSpeechRanges,
                isPlayheadSnapped: isPlayheadSnapped,
                videoState: videoState,
                timelineTotalFrames: timelineTotalFrames,
                timelineDuration: timelineDuration,
                isPlaying: playbackClockIsPlaying,
                followsPlaybackCentered: playbackClockIsPlaying,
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
                canonicalLaneViewportWidth: currentWaveformFrame?.width,
                verticalScale: verticalScale,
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
                nleTimelineClips: nleTimelineClips,
                timelineMarkers: timelineMarkers,
                onCreateTimelineMarker: onCreateTimelineMarkerAtFrame,
                onEditTimelineMarkerMemo: { marker in
                    AutomationLogger.shared.log(
                        "timeline_marker_memo_popup_requested",
                        fields: [
                            "marker_id": .string(marker.id),
                            "frame": .int(marker.frame),
                            "source": .string("timeline_ruler")
                        ]
                    )
                    pendingTimelineMarkerMemo = marker
                },
                onDeleteTimelineMarker: { marker in
                    if pendingTimelineMarkerMemo?.id == marker.id {
                        pendingTimelineMarkerMemo = nil
                    }
                    onRemoveTimelineMarker(marker.id)
                },
                cutBoundaries: timelineCutBoundaryCandidates,
                cutBoundaryEditingEnabled: cutBoundaryEditingEnabled,
                onCutBoundaryDragEnded: onCutBoundaryDragEnded,
                onCutBoundaryAdd: onCutBoundaryAdd,
                onCutBoundaryDelete: onCutBoundaryDelete,
                selectedNLEClipID: selectedNLEClipID,
                onSelectNLEClip: onSelectNLEClip,
                onMoveNLEClip: onMoveNLEClip,
                onAdjustSelectedNLEClip: requestSelectedNLEClipAdjustment,
                onCloseSelectedNLEClipPreviousGap: onCloseSelectedNLEClipPreviousGap,
                onRequestNLEClipMergeProposal: requestSelectedNLEClipMergeProposal,
                onDeleteNLEClipCutBoundary: { deleteNLEClipCutBoundary(atSeamFrame: $0) }
            )
            .overlay {
                if isPendingSliceDraftInteractionPresented {
                    EditorTapDismissOverlay(onDismiss: cancelPendingSliceDraftInteractions)
                }
            }
            .environment(\.editorInterfaceSettings, editorInterfaceSettings)
        case .subtitleSegments:
            let canonicalLaneViewportWidth = widgetFrame(
                for: .waveform,
                from: renderedSpecs,
                topReservedHeight: topReservedHeight
            )?.width
            let timelineContext = timelinePresentationContext(
                editorUIMode: editorUIMode,
                padLandscapeLayout: padLandscapeLayout,
                renderedSpecs: renderedSpecs,
                topReservedHeight: topReservedHeight,
                containerHeight: containerHeight,
                route: .embeddedWidget
            )
            SubtitleSegmentsPanelView(
                context: timelineContext,
                callbacks: timelineInteractionCallbacks(route: .embeddedWidget),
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
            .zIndex(timelineContext.keepsTouchWidgetVisibleDuringEditing ? 2 : 0)
            .environment(\.editorInterfaceSettings, editorInterfaceSettings)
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
