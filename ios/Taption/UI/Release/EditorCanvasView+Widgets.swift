import SwiftUI

extension EditorCanvasView {
    @ViewBuilder
    func editorWidgetOverlay(
        waveformWidgetFrame: CGRect?,
        subtitleSegmentsWidgetFrame: CGRect?,
        bottomMenuWidgetFrame: CGRect?,
        containerHeight: CGFloat,
        phonePreviewHandleBoundaryY: CGFloat? = nil,
        anchorsPhoneTransportPill: Bool = false
    ) -> some View {
        ZStack(alignment: .topLeading) {
            if anchorsPhoneTransportPill, let boundaryY = phonePreviewHandleBoundaryY {
                phonePreviewHeightHandle(
                    boundaryY: boundaryY,
                    maximumRows: phoneHandleMaximumRows(for: CGSize(width: 1, height: containerHeight))
                )
                    .zIndex(85)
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
                    zoomState: timelineZoomState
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
                    nleTimelineClipsRevision: nleTimelineClipsRevision,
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
                        scrubTrackpadPlayheadTimelineNavigation(
                            toFrame: frame,
                            finished: finished,
                            inputSource: .waveformPlayhead
                        )
                    },
                    requestSubtitleSplit: { segmentID, splitFrame in
                        // The handle's subtitle split names its source for the tutorial,
                        // as its clip split already does (`playhead_slice_handle`).
                        HelpPracticeSignalLedger.shared.recordEdit(source: "playhead_slice_handle")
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
                    onSliceDragOffsetChanged: { offset in
                        updateTrackpadSliceVisualOffset(offset)
                    },
                    onRequestFrameJump: requestVideoFrameJump,
                    onPlayheadKnobLongPress: presentPlayheadKnobActionPopup,
                    waveformVerticalScale: waveformOverlayVerticalScale,
                    hidesPlayheadWidgets: isVideoCanvasSettingsPopoverPresented,
                    hangsWidgetsBelowLaneTop: anchorsPhoneTransportPill
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .zIndex(80)
            }
        }
        // This layer draws ABOVE every widget, so the Canvas card — which now
        // reaches past the video widget so all of it is visible — would be
        // crossed by the playhead knob and the panel boundary lines. The same
        // popover already suppresses the playhead widgets and the corner
        // handle; the rest of the layer follows the identical condition and is
        // restored, live and in place, when the card closes.
        .opacity(isVideoCanvasSettingsPopoverPresented ? 0 : 1)
        .allowsHitTesting(!isVideoCanvasSettingsPopoverPresented)
    }

    /// Flag-on host path (EditorWidgetHostInteractionFencePolicy): wraps each
    /// widget in exactly the interaction fence it needs, so a zoom/viewport
    /// publish no longer re-evaluates widgets that do not consume it.
    @ViewBuilder
    func fencedWidgetView(
        for kind: EditorWidgetKind,
        editorUIMode: EditorUIMode?,
        padLandscapeLayout: EditorPadLandscapeLayout?,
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
        renderedSpecs: [EditorWidgetSpec],
        topReservedHeight: CGFloat,
        containerHeight: CGFloat,
        timelineEditingGateOverride: Bool? = nil
    ) -> some View {
        switch kind {
        case .subtitleEditor:
            subtitleEditorWidgetView(
                editorUIMode: editorUIMode,
                topReservedHeight: topReservedHeight,
                timelineEditingGateOverride: timelineEditingGateOverride
            )
        case .videoPlayer:
            videoPlayerWidgetView(
                editorUIMode: editorUIMode,
                topReservedHeight: topReservedHeight,
                canvasControlsAvailableHeight: canvasControlsAvailableHeight(
                    editorUIMode: editorUIMode,
                    renderedSpecs: renderedSpecs,
                    topReservedHeight: topReservedHeight,
                    containerHeight: containerHeight
                )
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
                .environment(\.editorInterfaceSettings, effectiveEditorInterfaceSettings)
        }
    }

    /// Owner ("캔버스 메뉴 팝업이 하단 잘림. 다 보이게 맞춰죠"): the Canvas card is
    /// anchored inside the video widget, but the space it may occupy runs down
    /// to the bottom-menu band (or the software keyboard, whichever is higher).
    /// The landscape-editing video frame clips its slot content, so that route
    /// keeps the widget-sized placement it already had.
    func canvasControlsAvailableHeight(
        editorUIMode: EditorUIMode?,
        renderedSpecs: [EditorWidgetSpec],
        topReservedHeight: CGFloat,
        containerHeight: CGFloat
    ) -> CGFloat {
        let hostHeight = max(1, containerHeight - topReservedHeight)
        return VideoCanvasControlsPopoverLayoutPolicy.canvasAvailableHeight(
            videoWidgetFrame: renderedSpecs.first { $0.kind == .videoPlayer }?.frame ?? .zero,
            hostHeight: hostHeight,
            bottomLimitY: renderedSpecs.first { $0.kind == .bottomMenu }?.frame.minY,
            keyboardHeight: layoutKeyboardHeight,
            isConstrainedToWidget: editorUIMode == .landscapeEditing
        )
    }
}

/// Keeps the normal-mode layout preview local to the widget host. The corner
/// handle can therefore move the two top panels and their geometry chrome on
/// every input sample without publishing the preference through
/// `EditorCanvasView` until the gesture releases.
struct EditorLayoutTransientPreviewHost: View {
    let committedSpecs: [EditorWidgetSpec]
    let committedLayout: EditorPadLandscapeLayout?
    let isEditing: Bool
    let hidesCornerHandle: Bool
    let content: (
        _ spec: EditorWidgetSpec,
        _ renderedSpecs: [EditorWidgetSpec],
        _ layout: EditorPadLandscapeLayout?
    ) -> AnyView
    let onPreferenceCommitted: (EditorWidgetLayoutPreference?) -> Void

    @State private var previewPreference: EditorWidgetLayoutPreference?

    var body: some View {
        let previewLayout = committedLayout?.applying(previewPreference)
        let renderedSpecs = previewLayout?.specs ?? committedSpecs

        ZStack(alignment: .topLeading) {
            EditorWidgetHostView(
                specs: renderedSpecs,
                raisedKind: hidesCornerHandle ? .videoPlayer : nil
            ) { spec in
                content(spec, renderedSpecs, previewLayout)
            }

            if let activeLayout = previewLayout {
                EditorPanelBoundaryLayer(
                    layout: activeLayout,
                    topReservedHeight: 0
                )
                EditorLayoutSplitHandleLayer(
                    layout: activeLayout,
                    topReservedHeight: 0,
                    isEditing: isEditing,
                    hidesCornerHandle: hidesCornerHandle,
                    onPreferenceChanged: { _ in },
                    onPreviewPreferenceChanged: { preference in
                        var transaction = Transaction(animation: nil)
                        transaction.disablesAnimations = true
                        withTransaction(transaction) {
                            previewPreference = preference
                        }
                    },
                    onPreferenceCommitted: { preference in
                        var transaction = Transaction(animation: nil)
                        transaction.disablesAnimations = true
                        withTransaction(transaction) {
                            previewPreference = nil
                        }
                        onPreferenceCommitted(preference)
                    },
                    onPreferenceCancelled: {
                        var transaction = Transaction(animation: nil)
                        transaction.disablesAnimations = true
                        withTransaction(transaction) {
                            previewPreference = nil
                        }
                    }
                )
            }
        }
    }
}

private extension EditorPadLandscapeLayout {
    func applying(_ preference: EditorWidgetLayoutPreference?) -> EditorPadLandscapeLayout {
        guard let preference,
              preference.subtitleWidthFraction.isFinite,
              preference.topHeightFraction.isFinite else {
            return self
        }
        let subtitleWidth = min(
            max(
                topContentWidth * CGFloat(preference.subtitleWidthFraction),
                minSubtitleWidth
            ),
            maxSubtitleWidth
        )
        let topHeight = min(
            max(
                canvasSize.height * CGFloat(preference.topHeightFraction),
                minTopHeight
            ),
            maxTopHeight
        )
        return EditorPadLandscapeLayout(
            canvasSize: canvasSize,
            hasTopBanner: hasTopBanner,
            topHorizontalInset: topHorizontalInset,
            topContentWidth: topContentWidth,
            bottomHeight: bottomHeight,
            waveformHeight: waveformHeight,
            subtitleWidth: subtitleWidth,
            topHeight: topHeight,
            minSubtitleWidth: minSubtitleWidth,
            maxSubtitleWidth: maxSubtitleWidth,
            minTopHeight: minTopHeight,
            maxTopHeight: maxTopHeight
        )
    }
}

extension EditorCanvasView {
    /// IPHN019A1 stage 4: grabber on the preview's bottom edge. Dragging it up
    /// hands the preview's height to the subtitle editor one row at a time.
    func phonePreviewHeightHandle(boundaryY: CGFloat, maximumRows: Int) -> some View {
        PhonePreviewHeightHandleView(
            store: phoneSubtitleRowsStore,
            boundaryY: boundaryY,
            maximumRows: maximumRows,
            rowHeight: phoneSubtitleRowHeight,
            label: appUILocalization.text("Adjust preview height"),
            hint: appUILocalization.text("Swipe up to show more subtitle rows. Swipe down to enlarge the preview."),
            rowsValue: { rows in
                appUILocalization.text("{count} subtitle rows", replacements: ["{count}": "\(rows)"])
            }
        )
    }
}

/// Own view so its gesture state never touches `EditorCanvasView`'s already
/// very large body (type-checker budget) and resets itself on cancelled drags.
struct PhonePreviewHeightHandleView: View {
    @ObservedObject var store: PhoneSubtitleRowsStore
    let boundaryY: CGFloat
    let maximumRows: Int
    let rowHeight: CGFloat
    let label: String
    let hint: String
    let rowsValue: (Int) -> String

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var dragStartRows: Int?
    @GestureState private var isDragging = false

    var body: some View {
        let hit = PhoneSubtitleRowsHandle.hitHeight
        Capsule()
            .fill(editorInterfaceSettings.palette.mutedText.opacity(0.55))
            .frame(width: 40, height: 5)
            .frame(width: PhoneSubtitleRowsHandle.hitWidth, height: hit)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 2, coordinateSpace: .global)
                    .updating($isDragging) { _, state, _ in state = true }
                    .onChanged { value in
                        let start = dragStartRows ?? store.extraRows
                        dragStartRows = start
                        store.setExtraRows(
                            min(
                                maximumRows,
                                PhoneSubtitleRowsHandle.extraRows(
                                    start: start,
                                    verticalTranslation: value.translation.height,
                                    rowHeight: rowHeight
                                )
                            )
                        )
                    }
                    .onEnded { _ in dragStartRows = nil }
            )
            // A cancelled drag (call, Control Center, rotation) skips `onEnded`
            // but still resets the gesture state, which clears the base here.
            .onChange(of: isDragging) { _, dragging in
                if !dragging { dragStartRows = nil }
            }
            // Straddles the preview's bottom edge (the preview's own drag
            // recognizer owns touches above it). Only 120 pt wide and centered,
            // so the editor rail's filename and trailing controls stay clear.
            .frame(maxWidth: .infinity)
            .offset(y: boundaryY - hit / 2)
            .accessibilityLabel(label)
            .accessibilityHint(hint)
            .accessibilityValue(rowsValue(PhoneSubtitleRowsStore.guaranteedRows + store.extraRows))
            .accessibilityIdentifier("handle.phone.previewHeight")
            .accessibilityAdjustableAction { direction in
                let current = store.extraRows
                store.setExtraRows(min(maximumRows, direction == .increment ? current + 1 : current - 1))
            }
    }
}
