import SwiftUI

extension EditorCanvasView {
    func waveformWidgetView(
        renderedSpecs: [EditorWidgetSpec],
        topReservedHeight: CGFloat,
        containerHeight: CGFloat
    ) -> some View {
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

        return WaveformPanelView(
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
            onDeleteNLEClipCutBoundary: { deleteNLEClipCutBoundary(atSeamFrame: $0) },
            clipTrimSnapCandidateProvider: onResolveClipTrimSnapCandidates
        )
        .overlay {
            if isPendingSliceDraftInteractionPresented {
                EditorTapDismissOverlay(onDismiss: cancelPendingSliceDraftInteractions)
            }
        }
        .environment(\.editorInterfaceSettings, editorInterfaceSettings)
    }

    func subtitleSegmentsWidgetView(
        editorUIMode: EditorUIMode?,
        padLandscapeLayout: EditorPadLandscapeLayout?,
        renderedSpecs: [EditorWidgetSpec],
        topReservedHeight: CGFloat,
        containerHeight: CGFloat
    ) -> some View {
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

        return SubtitleSegmentsPanelView(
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
    }
}
