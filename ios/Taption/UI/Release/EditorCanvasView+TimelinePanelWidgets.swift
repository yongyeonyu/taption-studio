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
            clipTrimLivePreviewStore: nleClipTrimLivePreviewStore,
            speechRanges: waveformSpeechRanges,
            isPlayheadSnapped: isPlayheadSnapped,
            videoState: videoState,
            timelineTotalFrames: timelineTotalFrames,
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
                scrubTrackpadPlayheadTimelineNavigation(
                    toFrame: frame,
                    finished: finished,
                    inputSource: .waveformPanel
                )
            },
            activeSubtitleText: activeSubtitleText,
            playTimePublisher: playTimePublisher,
            canonicalLaneViewportWidth: currentWaveformFrame?.width,
            verticalScale: verticalScale,
            onClipSliceEditTargetActivated: {
                activateClipSliceEditTarget(source: "nle_clip_strip")
            },
            onClipSliceEditTargetFocusedAtFrame: { frame in
                focusClipSliceEditTarget(
                    playheadFrame: frame,
                    source: "waveform_panel",
                    selectsSyncedClip: false
                )
            },
            nleTimelineClips: nleTimelineClips,
            nleHiddenClipMarkers: nleHiddenClipMarkers,
            onRestoreHiddenNLEClip: onRestoreHiddenNLEClip,
            timelineFillerState:
                subtitleTimingPreviewFillerState ?? .empty,
            nleTimelineClipsRevision: nleTimelineClipsRevision,
            nleClipTransitions: nleClipTransitions,
            nleClipTransitionProjection: nleClipTransitionProjection,
            nleClipTransitionProjectionKey: nleClipTransitionProjectionKey,
            selectedNLEClipTransitionPair: selectedNLEClipTransitionPair,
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
            onMoveTimelineMarker: { marker, destinationFrame in
                onMoveTimelineMarker(marker.id, destinationFrame)
            },
            markerSnapCandidateProvider: {
                SubtitleBoundarySnapping.candidates(
                    from: timelineSubtitles,
                    fps: videoState.normalizedFPS,
                    totalFrames: timelineTotalFrames,
                    excluding: UUID(),
                    speechRanges: waveformSpeechRanges,
                    cutCandidates: timelineMagneticCutBoundaryCandidates
                )
            },
            markerSnappingEnabled: editorInterfaceSettings.enableMagnetSnapping,
            markerSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep,
            cutBoundaries: timelineCutBoundaryCandidates,
            cutBoundaryEditingEnabled: cutBoundaryEditingEnabled,
            onCutBoundaryDragEnded: onCutBoundaryDragEnded,
            onCutBoundaryAdd: onCutBoundaryAdd,
            onCutBoundaryDelete: onCutBoundaryDelete,
            selectedNLEClipID: selectedNLEClipID,
            onSelectNLEClip: { clipID in
                selectedNLEClipTransitionPair = nil
                onSelectNLEClip(clipID)
            },
            onSelectNLEClipForScrub: { clipID in
                selectedNLEClipTransitionPair = nil
                onSelectNLEClipForScrub(clipID)
            },
            onSelectNLEClipTransition: { pair, frame in
                onClearNLEClipSelection()
                selectedNLEClipTransitionPair = pair
                activateClipSliceEditTarget(source: "nle_clip_transition")
                scrubGlobalCanvasTimelineNavigation(toFrame: frame, finished: true)
            },
            onRequestNewNLEClipTransition: { pair in
                onEditNLEClipTransition(pair)
            },
            onResizeNLEClipTransition: onResizeNLEClipTransition,
            onAdjustSelectedNLEClip: requestSelectedNLEClipAdjustment,
            onClipTrimLivePreviewEvent: { event in
                if case .began = event {
                    handleTimelineUserNavigationStarted()
                    activateClipSliceEditTarget(
                        source: "nle_clip_trim_live_preview"
                    )
                }
                onClipTrimLivePreviewEvent(event)
            },
            onCloseSelectedNLEClipPreviousGap: onCloseSelectedNLEClipPreviousGap,
            onRequestNLEClipMergeProposal: requestSelectedNLEClipMergeProposal,
            onBeginNLEClipInPlaceReorder: onBeginNLEClipInPlaceReorder,
            onMoveNLEClipInPlaceReorder: onMoveNLEClipInPlaceReorder,
            onEndNLEClipInPlaceReorder: onEndNLEClipInPlaceReorder,
            clipTrimSnapCandidateProvider: onResolveClipTrimSnapCandidates,
            liveScrubAnchorFrame: onTimelineInteractionAnchorFrame,
            speechCleanupCoordinator: speechCleanupCoordinator
        )
        .equatable()
        .overlay {
            if isPendingSliceDraftInteractionPresented {
                EditorTapDismissOverlay(onDismiss: cancelPendingSliceDraftInteractions)
            }
        }
        .environment(\.editorInterfaceSettings, effectiveEditorInterfaceSettings)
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
            gestureManager: timelineInteraction.subtitleGestureManager,
            canonicalLaneViewportWidth: canonicalLaneViewportWidth
        )
        .environment(
            \.decorEmoticonCanvas,
            decorTab.map {
                DecorEmoticonCanvasEnvironment(binding: $0, isEditable: !isDocumentEditingBlocked)
            }
        )
        .zIndex(timelineContext.keepsTouchWidgetVisibleDuringEditing ? 2 : 0)
        .environment(\.editorInterfaceSettings, effectiveEditorInterfaceSettings)
    }
}
