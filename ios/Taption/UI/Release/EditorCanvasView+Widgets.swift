import SwiftUI
import AVKit
import Combine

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
            let hidesSubtitleEditorTopMenu =
                SubtitleEditorEditingChromePolicy.hidesTopMenu(
                    editorUIMode: editorUIMode
                )
            let hidesSoftwareKeyboardEditingChrome =
                SubtitleEditorEditingChromePolicy.hidesAuxiliaryChrome(
                    editorUIMode: editorUIMode,
                    keyboardHeight: layoutKeyboardHeight
                )
            let suppressSubtitleEditorRowTextFocus =
                KeyboardNavigationOverlayPolicy.shouldSuppressSubtitleEditorRowTextFocus(
                    hasActiveTimelineEditingSession: editingTimelineSubtitleID != nil,
                    hasActiveSubtitleEditorEditingSession: editingSubtitleEditorID != nil,
                    isTimelineTextFocusFlagSet: isTimelineSubtitleTextFocused,
                    isPlaying: isPlaying,
                    hasPlaybackEditingSuspension: playbackEditingSuspensionID != nil
                )
            // Owner (07-18 v3): keyboard-less playback centers again;
            // keyboard-up non-editing playback stays still.
            let subtitleEditorPlaybackTargetID =
                isPlaying && (editorInputScene.allowsActiveSubtitleCentering || layoutKeyboardHeight <= 80)
                ? (activeSubtitleID ?? selectedSubtitleID)
                : nil
            // Ordinary playback keeps selection chrome hidden. An active
            // editing session is the explicit exception: the playback row is
            // painted and centered so hardware-F2 and software-keyboard edit
            // surfaces stay synchronized.
            let subtitleEditorEffectiveSelectedID = selectedSubtitleID
            let subtitleEditorEffectiveScrollFollowSource: SubtitleEditorScrollFollowSource = isPlaying
                ? .playback
                : subtitleEditorScrollFollowSource
            SubtitleEditorPanelView(
                subtitles: editorPanelSubtitles,
                subtitlesRevision: subtitleSourceRevision,
                sourceName: videoState.sourceName,
                isPlaying: isPlaying,
                showsPlaybackSelectionChrome:
                    editorMode.activeEditingSession != nil ||
                    playbackEditingSuspensionID != nil,
                activeSubtitleID: activeSubtitleID,
                selectedSubtitleID: subtitleEditorEffectiveSelectedID,
                visibleTarget: SubtitleEditorScrollFollowPolicy.visibleTarget(
                    editingTimelineSubtitleID: editingTimelineSubtitleID,
                    editingSubtitleEditorID: editingSubtitleEditorID,
                    selectedSubtitleID: selectedSubtitleID,
                    playbackSubtitleID: subtitleEditorPlaybackTargetID
                ),
                navigationFocusFrame: timelineNavigationFocusFrame,
                overlappingSubtitleIDs: overlappingSubtitleIDs,
                subtitleLintFindings: subtitleLintFindings,
                lowConfidenceSubtitleIDs: lowConfidenceSubtitleIDs,
                unsavedSubtitleChanges: unsavedSubtitleChanges,
                subtitleStyleSettings: effectiveSubtitleStyleSettings,
                isPremiumActive: isPremiumActive,
                showsSpeakerIcon: featureAccessSnapshot.speakerSettings.isVisible,
                allowsEditing: timelineEditingGateOverride ?? allowsSubtitleTimelineEditingAtCurrentZoom,
                hidesTopActions: hidesSubtitleEditorTopMenu,
                hidesTimeTags: hidesSoftwareKeyboardEditingChrome,
                onSelectSubtitle: { segmentID in
                    if !handlePlaybackSuspendedSubtitleRowTap(
                        segmentID,
                        preferredSurface: .subtitleEditor,
                        source: "subtitle_editor_row_select"
                    ) {
                        selectSubtitleFromEditor(segmentID)
                    }
                },
                onAssignNextSpeaker: onAssignNextSpeaker,
                onEditText: onEditSubtitleText,
                onEditTiming: { segmentID, startText, endText in
                    onEditSubtitleTiming(segmentID, startText, endText, false)
                },
                onRequestTimeTagEdit: requestSubtitleTimeEdit,
                onAddRow: onAddSubtitleRow,
                onDeleteRow: onDeleteSubtitleRow,
                onDeleteSilenceSegment: onDeleteSilenceSegment,
                onSplitSilenceSegment: onSplitSilenceSegment,
                onAddSubtitleFromSilenceSegment: onAddSubtitleFromSilenceSegment,
                onCloseSubtitles: {
                    dismissActiveSubtitleEditor()
                    onCloseSubtitlesForRegeneration()
                },
                activeEditingSubtitleEditorID: editingSubtitleEditorID ?? editingTimelineSubtitleID,
                focusedSubtitleEditorID: suppressSubtitleEditorRowTextFocus
                    ? nil
                    : (editingSubtitleEditorID != nil ? subtitleEditTextFocusTargetID : nil),
                suppressRowTextFocus: suppressSubtitleEditorRowTextFocus,
                allowsActiveAutoScroll: subtitleListAllowsActiveAutoScroll,
                scrollFollowSource: subtitleEditorEffectiveScrollFollowSource,
                keyboardNavigationController: textInputNavigationController,
                editorLayoutForScrollbarResize: padLandscapeLayout,
                onEditorLayoutResizePreferenceChanged: { preference in
                    activeEditorLayoutPreference = preference
                },
                onDismissEditingTouch: {
                    if playbackEditingSuspensionID != nil {
                        logEditorInteractionTrace(
                            action: "playback_text_focus",
                            phase: "editing_dismiss_blocked_during_playback_suspension",
                            source: "subtitle_editor_row",
                            flush: true
                        )
                    } else if editorMode.activeEditingSession != nil {
                        commitAndExitSubtitleEditing(source: "editing_dismiss_touch")
                    } else {
                        dismissActiveSubtitleEditor()
                    }
                },
                onBeginTextEditing: beginSubtitleEditorTextEditing,
                onTextFocusChanged: handleSubtitleEditorTextFocusChanged,
                onKeyboardEscapePressed: handleKeyboardEscapePressed,
                onKeyboardReturnCommit: {
                    commitAndExitSubtitleEditing(source: "return_key_subtitle_editor")
                },
                onSubtitleListScrollActivity: {
                    textInputNavigationController.noteSubtitleListScrollActivity()
                },
                onSegmentContextAction: handleSubtitleEditorRowContextAction,
                onShowSubtitleWarnings: onShowSubtitleWarnings,
                timelineMarkerFrames: timelineMarkers.map(\.frame),
                timelineMarkersFPS: videoState.normalizedFPS,
                // Owner 07-17: the row flag edits the marker's memo (the
                // playhead jump it used to perform is removed). The frame is
                // the row's primary (earliest) marker per the row policy.
                onMarkerFlagTap: { frame in
                    if let marker = timelineMarkers.first(where: { $0.frame == frame }) {
                        AutomationLogger.shared.log(
                            "timeline_marker_memo_popup_requested",
                            fields: [
                                "marker_id": .string(marker.id),
                                "frame": .int(marker.frame),
                                "source": .string("subtitle_editor_row_flag")
                            ]
                        )
                        pendingTimelineMarkerMemo = marker
                    }
                },
                onDeleteMarkersInSegment: deleteMarkersInSegment,
                topMenuRailLift: topReservedHeight
            )
            .overlay {
                if isPendingSliceDraftInteractionPresented {
                    EditorTapDismissOverlay(onDismiss: cancelPendingSliceDraftInteractions)
                }
            }
            .environment(\.editorInterfaceSettings, editorInterfaceSettings)
        case .videoPlayer:
            let preservesVideoKeyboardOnTouch = isEditingOrRetainingKeyboard(editorUIMode: editorUIMode)
            let hidesSoftwareKeyboardEditingChrome =
                SubtitleEditorEditingChromePolicy.hidesAuxiliaryChrome(
                    editorUIMode: editorUIMode,
                    keyboardHeight: layoutKeyboardHeight
                )
            VideoPlayerPanelView(
                player: player,
                videoState: videoState,
                videoCanvasDisplaySettings: videoCanvasDisplaySettings,
                isVideoLoaded: isVideoLoaded,
                isPlaying: isPlaying,
                playTimePublisher: playTimePublisher,
                activeSubtitleText: activeSubtitleText,
                subtitleStyleSettings: effectiveSubtitleStyleSettings,
                activeSubtitleSegment: activeSubtitleSegment,
                isPremiumActive: isPremiumActive,
                shouldInterceptEditingDismiss: false,
                onDismissEditingTouch: {
                    _ = endSubtitleEditorTextEditingForVideoWidgetTouch()
                },
                preservesKeyboardOnTouch: preservesVideoKeyboardOnTouch,
                onKeyboardPreservingTouchBegan: beginKeyboardNavigationInteraction,
                onKeyboardPreservingTouchEnded: endKeyboardNavigationInteraction,
                onTogglePlayback: {
                    if isEditingOrRetainingKeyboard(editorUIMode: editorUIMode) {
                        togglePlaybackFromSubtitleEditingTimeline()
                    } else {
                        togglePlaybackFromNormalTimeline(source: "video_widget")
                    }
                },
                onSeekZero: onSeekZero,
                onRequestFrameJump: requestVideoFrameJump,
                projectDisplayName: projectDisplayName,
                onUpdateVideoCanvasDisplaySettings: onUpdateVideoCanvasDisplaySettings,
                onCommitCanvasAdjustment: onCommitCanvasAdjustment,
                onApplyVideoCanvasDisplaySettingsToAllClips: onApplyVideoCanvasDisplaySettingsToAllClips,
                onPrepareNonTextPopupPresentation: prepareNonTextPopupPresentation,
                onCanvasControlsPresentationChanged: { presented in
                    if isVideoCanvasSettingsPopoverPresented != presented {
                        isVideoCanvasSettingsPopoverPresented = presented
                    }
                },
                onRequestVideoInfo: requestVideoInfo,
                clipDeletionConfirmation: videoPlayerClipDeletionConfirmation,
                allowsVideoClose: allowsVideoPlayerClose && !hidesSoftwareKeyboardEditingChrome,
                onCloseVideo: {
                    _ = endSubtitleEditorTextEditingForVideoWidgetTouch()
                    onCloseVideo()
                },
                onDeleteNLEClip: {
                    _ = endSubtitleEditorTextEditingForVideoWidgetTouch()
                    onDeleteNLEClipFromVideoPlayer()
                },
                phoneTopMenuOverlay: AnyView(phoneVideoOverlayMainMenuButton()),
                topMenuRailLift: topReservedHeight,
                hidesTopMenu: hidesSoftwareKeyboardEditingChrome,
                videoHorizontalAlignment: editorUIMode == .landscapeEditing
                    ? .center
                    : .leading
            )
            // .clipped() removed: blocks UIKit gesture delivery to volume slider
            .overlay {
                if isPendingSliceDraftInteractionPresented {
                    EditorTapDismissOverlay(onDismiss: cancelPendingSliceDraftInteractions)
                }
            }
            .environment(\.editorInterfaceSettings, editorInterfaceSettings)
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
            let preservesTimelineTextEditing = editingTimelineSubtitleID != nil
            let resolvedKeyboardNavigationMode = activeKeyboardNavigationMode
                ?? textInputNavigationController.activeMode
                ?? (editingTimelineSubtitleID != nil ? .timeline : nil)
                ?? (editingSubtitleEditorID != nil ? .subtitleEditor : nil)
            let hasKeyboardNavigationContext = resolvedKeyboardNavigationMode != nil
                || textInputNavigationController.shouldRouteSpecialNavigationToTextEditing
            let suppressesInlineTextFocusAcquisition = suppressTimelineInlineTextFocusDuringUserNavigation
                || isPlaying
                || editingSubtitleEditorID != nil
            let focusedTimelineSubtitleID = KeyboardNavigationOverlayPolicy.focusedTimelineSubtitleID(
                explicitFocusTargetID: editingTimelineSubtitleID == nil
                    ? nil
                    : subtitleEditTextFocusTargetID,
                editingSubtitleID: editingTimelineSubtitleID,
                suppressesFocusAcquisition: suppressesInlineTextFocusAcquisition,
                hasPendingExplicitKeyboardHide: textInputNavigationController.hasPendingExplicitKeyboardHide,
                hasFocusedTextInputRegistration: textInputNavigationController.hasFocusedTextInputRegistration
            )
            let surfaceMode = internalBuildConfiguration?.productSurfaceMode ?? .release
            let subtitleSegmentsSurfaceWidth = widgetFrame(
                for: .subtitleSegments,
                from: renderedSpecs,
                topReservedHeight: topReservedHeight
            )?.width ?? .greatestFiniteMagnitude
            let canonicalLaneViewportWidth = widgetFrame(
                for: .waveform,
                from: renderedSpecs,
                topReservedHeight: topReservedHeight
            )?.width
            let policyPortraitIntegratedEditMode = KeyboardNavigationOverlayPolicy.shouldUsePortraitIntegratedTouchWidget(
                padLandscapeLayoutIsActive: padLandscapeLayout != nil,
                containerHeight: containerHeight,
                subtitleSegmentsSurfaceWidth: subtitleSegmentsSurfaceWidth,
                keyboardHeight: layoutKeyboardHeight,
                preservesTimelineTextEditing: preservesTimelineTextEditing
            )
            let isPortraitIntegratedEditMode = editorUIMode == .portraitEditing
                || (editorUIMode == nil && policyPortraitIntegratedEditMode)
            let portraitSpecialControlColumnBottomExtension = TimelineSpecialControlColumnExtensionPolicy.bottomExtensionToKeyboardTop(
                isPortraitIntegratedEditMode: isPortraitIntegratedEditMode,
                subtitleSegmentsFrame: widgetFrame(
                    for: .subtitleSegments,
                    from: renderedSpecs,
                    topReservedHeight: topReservedHeight
                ),
                bottomMenuFrame: widgetFrame(
                    for: .bottomMenu,
                    from: renderedSpecs,
                    topReservedHeight: topReservedHeight
                )
            )
            SubtitleSegmentsPanelView(
                context: TimelinePresentationContext(
                    subtitles: timelineSubtitles,
                    subtitlesRevision: subtitleSourceRevision,
                    videoState: videoState,
                    playTimePublisher: playTimePublisher,
                    timelineTotalFrames: timelineTotalFrames,
                    isVideoLoaded: isVideoLoaded,
                    isPremiumActive: isPremiumActive,
                    isBetaMode: surfaceMode == .beta,
                    activeSubtitleID: activeSubtitleID,
                    selectedSubtitleID: selectedSubtitleID,
                    overlappingSubtitleIDs: overlappingSubtitleIDs,
                    unsavedSubtitleChanges: unsavedSubtitleChanges,
                    selectionFocusToken: timelineSelectionFocusToken,
                    selectionFollowBehavior: timelineSelectionFollowBehavior,
                    navigationFocusFrame: timelineNavigationFocusFrame,
                    isPlaying: isPlaying,
                    playbackClockIsPlaying: playbackClockIsPlaying,
                    isSelectedSubtitleLoopPlaybackActive: isSelectedSubtitleLoopPlaybackActive,
                    editingSubtitleID: editingTimelineSubtitleID ?? editingSubtitleEditorID,
                    focusedEditingSubtitleID: focusedTimelineSubtitleID,
                    editorUIMode: editorUIMode,
                    keepsTouchWidgetVisibleDuringEditing: isPortraitIntegratedEditMode,
                    isSoftwareKeyboardVisibleDuringEditing: layoutKeyboardHeight > 80 && hasKeyboardNavigationContext,
                    keyboardNavigationMode: hasKeyboardNavigationContext ? resolvedKeyboardNavigationMode : nil,
                    portraitSpecialControlColumnBottomExtension: portraitSpecialControlColumnBottomExtension,
                    showsEmbeddedTouchControls: true,
                    splitPreview: pendingSubtitleSplitDraft?.preview,
                    subtitleSplitDraft: pendingSubtitleSplitDraft,
                    silencePlayheadAddDraft: pendingSilencePlayheadAddDraft,
                    subtitleMergeProposal: pendingSubtitleMergeProposal,
                    subtitleSelectionActionState: pendingSubtitleSelectionAction,
                    nleClipMergeProposal: pendingNLEClipMergeProposal,
                    subtitleSelectionMoveState: activeSubtitleSelectionMove,
                    playheadVisualState: currentPlayheadVisualState,
                    showsPlayheadLine: !isPlayheadSliceDragActive,
                    trackpadSliceVisualOffsetY: trackpadSliceVisualOffsetY,
                    sliceEditTarget: timelineSliceEditTarget,
                    voiceScriptState: voiceScriptState,
                    speechRanges: waveformSpeechRanges,
                    cutBoundaryCandidates: timelineCutBoundaryCandidates,
                    nleTimelineClips: nleTimelineClips,
                    selectedNLEClipID: selectedNLEClipID,
                    isPlayheadSnapped: isPlayheadSnapped,
                    forceTrackpadPlayheadMovementMode: KeyboardConfig.shared.forcePlayheadMovementLock,
                    isVoiceInputPanelVisible: isVoiceInputPanelVisible,
                    isVoiceInputBoundaryPanelVisible: isVoiceInputBoundaryPanelVisible,
                    voiceInputBoundaryDraft: voiceInputBoundaryDraft,
                    voiceInputMenuState: voiceInputMenuState,
                    voiceInputLiveVADSessionState: voiceInputLiveVADSessionState,
                    voiceInputSpeechSessionState: voiceInputSpeechSessionState,
                    keyboardNavigationController: textInputNavigationController,
                    suppressesInlineTextFocusAcquisition: suppressesInlineTextFocusAcquisition,
                    zoomState: timelineInteraction.zoomStateBinding,
                    viewportState: timelineInteraction.viewportStateBinding
                ),
                callbacks: TimelineInteractionCallbacks(
                    onTouchSelectSubtitleSegment: touchSelectTimelineSubtitleSegment,
                    onSelectSubtitleSegment: selectTimelineSubtitleSegment,
                    onDismissEditingTouch: {
                        // Owner (07-18): a session-ending touch exits with the
                        // scene's style (internal keeps the keyboard); without
                        // a session the legacy dismiss still sweeps stray state.
                        if editorMode.activeEditingSession != nil {
                            commitAndExitSubtitleEditing(source: "editing_dismiss_touch")
                        } else {
                            dismissActiveSubtitleEditor()
                        }
                    },
                    onAddSubtitleFromSilenceSegment: onAddSubtitleFromSilenceSegment,
                    onRequestSilencePlayheadAdd: requestSilencePlayheadAdd,
                    onBeginSubtitleTextEditing: beginTimelineSubtitleTextEditing,
                    onEditSubtitleText: onEditSubtitleText,
                    onTimelineTextFocusChanged: handleTimelineTextFocusChanged,
                    onRequestSubtitleSplit: requestSubtitleSplit,
                    onCancelSubtitleSplit: cancelSubtitleSplitPopup,
                    onSubtitleSplitCursorChanged: updateSubtitleSplitCursor,
                    onConfirmSubtitleSplit: confirmSubtitleSplit,
                    onCancelSilencePlayheadAdd: cancelSilencePlayheadAddPopup,
                    onConfirmSilencePlayheadAdd: confirmSilencePlayheadAdd,
                    onCancelSubtitleMergeProposal: cancelSubtitleMergeProposalPopup,
                    onConfirmSubtitleMerge: confirmSubtitleMergeProposal,
                    onConfirmSubtitleOverwrite: confirmSubtitleOverwriteProposal,
                    onConfirmDeleteSubtitleMergeProposal: confirmDeleteSubtitleMergeProposal,
                    onCancelSubtitleSelectionAction: cancelSubtitleSelectionActionPopup,
                    onConfirmSubtitleSelectionMerge: confirmSubtitleSelectionMerge,
                    onConfirmSubtitleSelectionOverwrite: confirmSubtitleSelectionOverwrite,
                    onConfirmDeleteSubtitleSelection: confirmDeleteSubtitleSelection,
                    onRequestSubtitleSelectionActionFromDrag: requestSubtitleSelectionAction,
                    onBeginSubtitleBoundaryDrag: beginSubtitleBoundaryDragFromTimeline,
                    onFinishSubtitleBoundaryDrag: finishSubtitleBoundaryDragFromTimeline,
                    onCancelSubtitleBoundaryDrag: cancelSubtitleBoundaryDragFromTimeline,
                    onRequestSubtitleMergeProposal: requestSubtitleMergeProposal,
                    onCancelSubtitleSelectionMove: cancelSubtitleSelectionMove,
                    onBeginSubtitleSelectionMove: onBeginSubtitleSelectionMove,
                    onFinishSubtitleSelectionMove: onFinishSubtitleSelectionMove,
                    onBeginSubtitleSegmentMove: onBeginSubtitleSegmentMove,
                    onFinishSubtitleSegmentMove: onFinishSubtitleSegmentMove,
                    onAssignNextSpeaker: { segmentID in
                        onAssignNextSpeaker(segmentID, nil, nil)
                    },
                    onScrubToFrame: scrubGlobalCanvasTimelineNavigation,
                    onTogglePlaybackNormal: { togglePlaybackFromNormalTimeline() },
                    onTogglePlaybackEditing: togglePlaybackFromSubtitleEditingTimeline,
                    onToggleSelectedSubtitleLoopPlayback: onToggleSelectedSubtitleLoopPlayback,
                    onSelectPreviousVoiceScriptSegment: onSelectPreviousVoiceScriptSegment,
                    onSelectNextVoiceScriptSegment: onSelectNextVoiceScriptSegment,
                    onRestartVoiceScriptRecording: {
                        guard isPremiumActive else {
                            presentPremiumFeaturePrompt(.speechRecognition)
                            return
                        }
                        onRestartVoiceScriptRecording()
                    },
                    onToggleVoiceScriptRecording: {
                        guard isPremiumActive else {
                            presentPremiumFeaturePrompt(.speechRecognition)
                            return
                        }
                        onToggleVoiceScriptRecording()
                    },
                    onFocusViewportCenterFrame: scrubGlobalCanvasTimelineNavigation,
                    onTrackpadTouchShouldDismissEditing: endInlineTextEditingForTouchWidgetTouch,
                    // Owner (07-18, KEYBOARD_INPUT_SCENES.md): trackpad
                    // double-tap no longer enters text editing — drags were
                    // misread as taps and flashed the keyboard. Editing is
                    // entered only via the pencil button / F2.
                    onTrackpadDoubleTap: { _ in },
                    onTrackpadTwoFingerSliceTriggered: requestTrackpadTwoFingerSlice,
                    onTrackpadTwoFingerTapTriggered: requestTrackpadTabTiming,
                    onTrackpadTwoFingerSliceVisualOffsetChanged: updateTrackpadSliceVisualOffset,
                    onTrackpadPlayheadScrubToFrame: scrubTrackpadPlayheadTimelineNavigation,
                    onSelectNLEClip: onSelectNLEClip,
                    onMoveNLEClip: onMoveNLEClip,
                    onAdjustSelectedNLEClip: requestSelectedNLEClipAdjustment,
                    onCloseSelectedNLEClipPreviousGap: onCloseSelectedNLEClipPreviousGap,
                    onRequestNLEClipMergeProposal: requestSelectedNLEClipMergeProposal,
                    onDeleteNLEClipCutBoundary: { deleteNLEClipCutBoundary(atSeamFrame: $0) },
                    onTrackpadPlayheadMovementModeChanged: { isPlayheadMovementVisualActive = $0 },
                    onUserNavigationStarted: handleTimelineUserNavigationStarted,
                    onTimelineInteractionAnchorFrame: onTimelineInteractionAnchorFrame,
                    onKeyboardNavigationTouchBegan: beginKeyboardNavigationInteraction,
                    onKeyboardNavigationTouchEnded: endKeyboardNavigationInteraction,
                    onKeyboardNavigationEnter: pressKeyboardNavigationEnter,
                    onKeyboardNavigationMoveUp: moveKeyboardNavigationUp,
                    onKeyboardNavigationMoveDown: moveKeyboardNavigationDown,
                    onKeyboardNavigationMoveLeft: moveKeyboardNavigationLeft,
                    onKeyboardNavigationMoveRight: moveKeyboardNavigationRight,
                    onKeyboardEscapePressed: handleKeyboardEscapePressed,
                    onKeyboardReturnCommit: {
                        commitAndExitSubtitleEditing(source: "return_key_embedded_timeline")
                    },
                    onTogglePortraitKeyboardPosition: {
                        onApplyEditorInterfaceSettings(editorInterfaceSettings.toggledPortraitKeyboardPosition())
                    },
                    onOpenVideoFromVoicePanel: openVideoFromVoicePanel,
                    onMarkVoiceInputBoundaryStart: markVoiceInputBoundaryStart,
                    onStartVoiceInputLiveVADPanel: presentVoiceInputLiveVADPanel,
                    onStartVoiceInputLiveVADCapture: onStartVoiceInputLiveVADSession,
                    onStopVoiceInputLiveVADCapture: onStopVoiceInputLiveVADSession,
                    onStartVoiceScriptAuthoringFromPanel: startVoiceScriptAuthoringFromVoicePanel,
                    onCreateTemporaryVoiceInputSegment: createTemporaryVoiceInputSegment,
                    onStartVoiceInputSpeechSession: onStartVoiceInputSpeechSession,
                    onStopVoiceInputSpeechSession: onStopVoiceInputSpeechSession,
                    onConfirmVoiceInputSpeechSession: onConfirmVoiceInputSpeechSession,
                    onCancelVoiceInputPanels: cancelVoiceInputPanels,
                    onPlayheadSnapChanged: onPlayheadSnapChanged
                ),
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
            .zIndex(isPortraitIntegratedEditMode ? 2 : 0)
            .environment(\.editorInterfaceSettings, editorInterfaceSettings)
        case .bottomMenu:
            let bottomMenuCanvasFrame = widgetFrame(
                for: .bottomMenu,
                from: renderedSpecs,
                topReservedHeight: topReservedHeight
            )
            let locksPlaybackTransportToKeyboardEdge =
                layoutKeyboardHeight > 80
                && editingTimelineSubtitleID != nil
            let playbackTransportLiftAdjustment = transportLiftAdjustment(
                subtitleSegmentsFrame: widgetFrame(
                    for: .subtitleSegments,
                    from: renderedSpecs,
                    topReservedHeight: topReservedHeight
                ),
                bottomMenuFrame: bottomMenuCanvasFrame,
                containerHeight: containerHeight
            )
            BottomMenuBarView(
                statusMessage: statusMessage,
                onOpenFiles: {
                    cancelVoiceInputPanels()
                    onStopVoiceScriptAuthoring()
                    pendingSubtitleSelectionAction = nil
                    activeSubtitleSelectionMove = nil
                    onOpenFiles()
                },
                onOpenVideo: {
                    cancelVoiceInputPanels()
                    onStopVoiceScriptAuthoring()
                    pendingSubtitleSelectionAction = nil
                    activeSubtitleSelectionMove = nil
                    onOpenVideo()
                },
                onOpenProjectFile: {
                    cancelVoiceInputPanels()
                    onStopVoiceScriptAuthoring()
                    pendingSubtitleSelectionAction = nil
                    activeSubtitleSelectionMove = nil
                    onOpenProjectFile()
                },
                onImportProjectFile: {
                    cancelVoiceInputPanels()
                    onStopVoiceScriptAuthoring()
                    pendingSubtitleSelectionAction = nil
                    activeSubtitleSelectionMove = nil
                    onImportProjectFile()
                },
                onPresentProjectExport: {
                    cancelVoiceInputPanels()
                    onStopVoiceScriptAuthoring()
                    pendingSubtitleSelectionAction = nil
                    activeSubtitleSelectionMove = nil
                    onPresentProjectExport()
                },
                whisperRecognitionMenuState: whisperRecognitionMenuState,
                showsSTT2CandidateControls: showsSTT2CandidateControls,
                onSTTRecognitionMenu: {
                    prepareNonTextPopupPresentation("stt_recognition")
                    cancelVoiceInputPanels()
                    onStopVoiceScriptAuthoring()
                    pendingSubtitleSelectionAction = nil
                    activeSubtitleSelectionMove = nil
                    isEditorSettingsPopupPresented = false
                    isSubtitleStylePopupPresented = false
                    isWaveformVADPopupPresented = false
                    onPrewarmWhisperRecognitionModel()
                    isWhisperRecognitionPopupPresented = true
                },
                onVADMenu: {
                    prepareNonTextPopupPresentation("waveform_vad")
                    cancelVoiceInputPanels()
                    onStopVoiceScriptAuthoring()
                    pendingSubtitleSelectionAction = nil
                    activeSubtitleSelectionMove = nil
                    isEditorSettingsPopupPresented = false
                    isSubtitleStylePopupPresented = false
                    isWhisperRecognitionPopupPresented = false
                    isWaveformVADPopupPresented = true
                },
                // VAD analysis is a separate mode from video / cut analysis, so a
                // VAD run keeps the video-analysis indicator at 0 / off
                // (owner: "vad 분석시 영상 분석 값은 0으로"). Only a real clip / cut
                // analysis (published clipAnalysisProgress) lights this up.
                isVideoAnalysisRunning: BottomMenuProgressPresentation.videoAnalysisIndicatorActive(
                    isVADSpeechRegionLoading: {
                        if case .loading = waveformSpeechRegionLoadState { return true }
                        return false
                    }(),
                    clipAnalysisProgress: clipAnalysisProgress
                ),
                clipAnalysisProgress: clipAnalysisProgress,
                onVoice: {
                    switch VoiceInputMenuContextResolver.primaryToolbarButtonAction(
                        isPremiumActive: isPremiumActive,
                        isVoiceScriptModeActive: voiceScriptState.isActive,
                        hasActiveSpeechSession: voiceInputSpeechSessionState != nil,
                        hasActiveLiveVADSession: voiceInputLiveVADSessionState != nil,
                        isVoiceInputPanelPresented: isVoiceInputPanelPresented,
                        directTargetSegmentID: directVoiceInputTargetSegmentID
                    ) {
                    case .presentPremiumPrompt:
                        presentPremiumFeaturePrompt(.speechRecognition)
                    case .exitCurrentMode:
                        cancelVoiceInputPanels()
                        onStopVoiceScriptAuthoring()
                    case .startDirectInput(let targetSegmentID):
                        beginDirectVoiceInputMode(targetSegmentID: targetSegmentID)
                    case .noTarget:
                        break
                    }
                },
                onSettings: {
                    prepareNonTextPopupPresentation("editor_settings")
                    cancelVoiceInputPanels()
                    onStopVoiceScriptAuthoring()
                    pendingSubtitleSelectionAction = nil
                    activeSubtitleSelectionMove = nil
                    isSubtitleStylePopupPresented = false
                    isWhisperRecognitionPopupPresented = false
                    isWaveformVADPopupPresented = false
                    editorSettingsInitialCategory = .control
                    onRefreshTemporaryWorkspaceUsage()
                    isEditorSettingsPopupPresented = true
                },
                isVoiceEnabled: featureAccessSnapshot.voiceTools.isEnabled,
                showsVoiceMenu: featureAccessSnapshot.voiceTools.isVisible,
                showsFCPXMLMenu: featureAccessSnapshot.finalCutProjectExport.isVisible,
                showsLumaMenu: featureAccessSnapshot.lumaTools.isVisible,
                showsYouTubeChaptersMenu: showsYouTubeChaptersMenu,
                isVoiceScriptModeActive: voiceScriptState.isActive
                    || voiceInputSpeechSessionState != nil
                    || voiceInputLiveVADSessionState != nil
                    || isVoiceInputPanelPresented,
                isVoiceScriptRecordingActive: voiceInputSpeechSessionState?.phase == .listening
                    || voiceInputSpeechSessionState?.phase == .requestingPermissions
                    || voiceInputSpeechSessionState?.phase == .finalizing,
                isVideoLoaded: isVideoLoaded,
                isPlaying: isPlaying,
                isClipEditTargetActive: isClipTransportJumpActive,
                onJumpBackward: {
                    handleEditingPlaybackBoundaryJump(
                        direction: .backward,
                        action: onJumpBackward
                    )
                },
                onStepBackwardFrame: onStepBackwardFrame,
                onTogglePlayback: {
                    if isEditingOrRetainingKeyboard(editorUIMode: editorUIMode) {
                        togglePlaybackFromSubtitleEditingTimeline()
                    } else {
                        togglePlaybackFromNormalTimeline(source: "video_widget")
                    }
                },
                onTabTiming: {
                    requestTrackpadTabTiming(source: "main_playback_transport")
                },
                onStepForwardFrame: onStepForwardFrame,
                onJumpForward: {
                    handleEditingPlaybackBoundaryJump(
                        direction: .forward,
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
                    let toggleMessage = nextAction == .subtitle
                        ? AppUIStrings.subtitleScissorsSelectedMessage
                        : AppUIStrings.clipScissorsSelectedMessage
                    EditorStatusEventCenter.post(toggleMessage)
                    presentCenterToast(toggleMessage)
                },
                isEditActionEnabled: (isVideoLoaded || !editorSubtitles.isEmpty)
                    && allowsSubtitleTimelineEditingAtCurrentZoom,
                isEditModeActive: editorMode.activeEditingSession != nil,
                onToggleEditMode: {
                    handleEditModeTogglePressed(source: "transport_pencil")
                },
                onSaveSRT: {
                    NotificationCenter.default.post(
                        name: .taptionCommitPendingSubtitleTextEdits,
                        object: nil
                    )
                    cancelVoiceInputPanels()
                    onStopVoiceScriptAuthoring()
                    pendingSubtitleSelectionAction = nil
                    activeSubtitleSelectionMove = nil
                    persistCurrentTimelineWorkspace()
                    onSaveSRT()
                },
                onExportFCPXML: { mode in
                    cancelVoiceInputPanels()
                    onStopVoiceScriptAuthoring()
                    pendingSubtitleSelectionAction = nil
                    activeSubtitleSelectionMove = nil
                    guard isPremiumActive else {
                        presentPremiumFeaturePrompt(.finalCutProjectExport)
                        return
                    }
                    persistCurrentTimelineWorkspace()
                    onExportFCPXML(mode)
                },
                onExportLuma: {
                    cancelVoiceInputPanels()
                    onStopVoiceScriptAuthoring()
                    pendingSubtitleSelectionAction = nil
                    activeSubtitleSelectionMove = nil
                    guard isPremiumActive else {
                        presentPremiumFeaturePrompt(.lumaTools)
                        return
                    }
                    onExportLuma()
                },
                onExportYouTubeChapters: {
                    cancelVoiceInputPanels()
                    onStopVoiceScriptAuthoring()
                    pendingSubtitleSelectionAction = nil
                    activeSubtitleSelectionMove = nil
                    onExportYouTubeChapters()
                },
                onStyle: {
                    prepareNonTextPopupPresentation("subtitle_style")
                    cancelVoiceInputPanels()
                    onStopVoiceScriptAuthoring()
                    pendingSubtitleSelectionAction = nil
                    isEditorSettingsPopupPresented = false
                    isWhisperRecognitionPopupPresented = false
                    isWaveformVADPopupPresented = false
                    isSubtitleStylePopupPresented = true
                },
                isPremiumActive: isPremiumActive,
                transportLiftAdjustment: playbackTransportLiftAdjustment,
                locksPlaybackTransportToKeyboardEdge: locksPlaybackTransportToKeyboardEdge,
                selectedMenuID: bottomMenuSelectionID,
                onHelp: {
                    cancelVoiceInputPanels()
                    onStopVoiceScriptAuthoring()
                    pendingSubtitleSelectionAction = nil
                    isEditorSettingsPopupPresented = false
                    isSubtitleStylePopupPresented = false
                    isWhisperRecognitionPopupPresented = false
                    isWaveformVADPopupPresented = false
                    onHelp()
                },
                onExit: {
                    cancelVoiceInputPanels()
                    onStopVoiceScriptAuthoring()
                    pendingSubtitleSelectionAction = nil
                    isEditorSettingsPopupPresented = false
                    isSubtitleStylePopupPresented = false
                    isWhisperRecognitionPopupPresented = false
                    isWaveformVADPopupPresented = false
                    persistCurrentTimelineWorkspace()
                    onExit()
                }
            )
            .environment(\.editorInterfaceSettings, editorInterfaceSettings)
        case .keyboardEditBar:
            KeyboardEditBarView()
                .environment(\.editorInterfaceSettings, editorInterfaceSettings)
        }
    }

    func phoneVideoOverlayMainMenuButton() -> some View {
        PhoneVideoOverlayMainMenuButton(
            onOpenFiles: {
                preparePhoneMainMenuAction()
                onOpenFiles()
            },
            onOpenVideo: {
                preparePhoneMainMenuAction()
                onOpenVideo()
            },
            onOpenProjectFile: {
                preparePhoneMainMenuAction()
                onOpenProjectFile()
            },
            onImportProjectFile: {
                preparePhoneMainMenuAction()
                onImportProjectFile()
            },
            onPresentProjectExport: {
                preparePhoneMainMenuAction()
                onPresentProjectExport()
            },
            onSave: {
                NotificationCenter.default.post(
                    name: .taptionCommitPendingSubtitleTextEdits,
                    object: nil
                )
                preparePhoneMainMenuAction()
                persistCurrentTimelineWorkspace()
                onSaveSRT()
            },
            showsFCPXMLMenu: featureAccessSnapshot.finalCutProjectExport.isVisible,
            onExportFCPXML: { mode in
                preparePhoneMainMenuAction()
                guard isPremiumActive else {
                    presentPremiumFeaturePrompt(.finalCutProjectExport)
                    return
                }
                persistCurrentTimelineWorkspace()
                onExportFCPXML(mode)
            },
            showsLumaMenu: featureAccessSnapshot.lumaTools.isVisible,
            onExportLuma: {
                preparePhoneMainMenuAction()
                guard isPremiumActive else {
                    presentPremiumFeaturePrompt(.lumaTools)
                    return
                }
                onExportLuma()
            },
            showsYouTubeChaptersMenu: showsYouTubeChaptersMenu,
            onExportYouTubeChapters: {
                preparePhoneMainMenuAction()
                onExportYouTubeChapters()
            },
            showsVoiceMenu: featureAccessSnapshot.voiceTools.isVisible,
            isVoiceEnabled: featureAccessSnapshot.voiceTools.isEnabled,
            onVoice: {
                switch VoiceInputMenuContextResolver.primaryToolbarButtonAction(
                    isPremiumActive: isPremiumActive,
                    isVoiceScriptModeActive: voiceScriptState.isActive,
                    hasActiveSpeechSession: voiceInputSpeechSessionState != nil,
                    hasActiveLiveVADSession: voiceInputLiveVADSessionState != nil,
                    isVoiceInputPanelPresented: isVoiceInputPanelPresented,
                    directTargetSegmentID: directVoiceInputTargetSegmentID
                ) {
                case .presentPremiumPrompt:
                    presentPremiumFeaturePrompt(.speechRecognition)
                case .exitCurrentMode:
                    cancelVoiceInputPanels()
                    onStopVoiceScriptAuthoring()
                case .startDirectInput(let targetSegmentID):
                    beginDirectVoiceInputMode(targetSegmentID: targetSegmentID)
                case .noTarget:
                    break
                }
            },
            onStyle: {
                preparePhoneMainMenuAction()
                prepareNonTextPopupPresentation("subtitle_style")
                isSubtitleStylePopupPresented = true
            },
            onAutoCaption: {
                preparePhoneMainMenuAction()
                prepareNonTextPopupPresentation("stt_recognition")
                onPrewarmWhisperRecognitionModel()
                isWhisperRecognitionPopupPresented = true
            },
            onVideoAnalysis: {
                preparePhoneMainMenuAction()
                prepareNonTextPopupPresentation("waveform_vad")
                isWaveformVADPopupPresented = true
            },
            onSettings: {
                preparePhoneMainMenuAction()
                prepareNonTextPopupPresentation("editor_settings")
                editorSettingsInitialCategory = .control
                onRefreshTemporaryWorkspaceUsage()
                isEditorSettingsPopupPresented = true
            },
            onHelp: {
                preparePhoneMainMenuAction()
                onHelp()
            },
            onExit: {
                preparePhoneMainMenuAction()
                persistCurrentTimelineWorkspace()
                onExit()
            }
        )
        .environment(\.editorInterfaceSettings, editorInterfaceSettings)
    }

    func persistCurrentTimelineWorkspace() {
        onTimelineZoomScaleChanged(timelineZoomState.scale)
        onTimelineViewportContentOffsetXChanged(Double(timelineViewportState.contentOffsetX))
        onTimelineSliceEditTargetChanged(timelineSliceEditTarget)
    }

    private func preparePhoneMainMenuAction() {
        cancelVoiceInputPanels()
        onStopVoiceScriptAuthoring()
        pendingSubtitleSelectionAction = nil
        activeSubtitleSelectionMove = nil
        isEditorSettingsPopupPresented = false
        isSubtitleStylePopupPresented = false
        isWhisperRecognitionPopupPresented = false
        isWaveformVADPopupPresented = false
    }
}
