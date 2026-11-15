import SwiftUI

struct TimelineLandscapeEditingTouchpadFrameView: View {
    let context: TimelinePresentationContext
    let callbacks: TimelineInteractionCallbacks

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        GeometryReader { proxy in
            let controlColumnLayout = TimelineTrackpadSurfaceLayout(
                totalSize: proxy.size,
                stretchesSpecialArea: false
            )
            ZStack(alignment: .topLeading) {
                TimelineTrackpadView(
                    videoState: context.videoState,
                    totalFrames: context.timelineTotalFrames,
                    segmentBoundaryIndex: context.trackpadSegmentBoundaryIndex,
                    viewportWidthOverride: proxy.size.width,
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
                    touchPointEdgeInset: TimelineTrackpadDotPattern.edgeInset,
                    onTouchShouldDismissEditing: callbacks.onTrackpadTouchShouldDismissEditing,
                    onCanonicalPlayheadFrameChanged: { frame, finished in
                        callbacks.onTrackpadPlayheadScrubToFrame(
                            frame,
                            finished,
                            .touchWidget
                        )
                    },
                    onSubtitleSplitDividerFrameChanged: callbacks.onSubtitleSplitDividerScrubToFrame,
                    onSubtitleSplitHandleCursorChanged: callbacks.onSubtitleSplitHandleCursorScrub,
                    onTrackpadSingleTap: callbacks.onTrackpadSingleTap,
                    onTrackpadDoubleTap: callbacks.onTrackpadDoubleTap,
                    onTrackpadTwoFingerTapTriggered: callbacks.onTrackpadTwoFingerTapTriggered,
                    onTrackpadHistoryAction: callbacks.onTrackpadHistoryAction,
                    onTwoFingerSliceTriggered: {
                        guard TimelineTrackpadGesturePolicy.shouldRouteTwoFingerSliceCallbacks(
                            isEditingSubtitle: context.isTimelineTextEditingOrPreservingKeyboard
                        ) else {
                            return
                        }
                        callbacks.onTrackpadTwoFingerSliceTriggered()
                    },
                    onTwoFingerSliceVisualOffsetChanged: { offset in
                        guard TimelineTrackpadGesturePolicy.shouldRouteTwoFingerSliceCallbacks(
                            isEditingSubtitle: context.isTimelineTextEditingOrPreservingKeyboard
                        ) else {
                            return
                        }
                        callbacks.onTrackpadTwoFingerSliceVisualOffsetChanged(offset)
                    },
                    onCanonicalPreciseScrubFrame: { frame, finished in
                        callbacks.onTrackpadPlayheadScrubToFrame(
                            frame,
                            finished,
                            .touchWidget
                        )
                    },
                    onPlayheadMovementModeChanged: callbacks.onTrackpadPlayheadMovementModeChanged,
                    onUserNavigationStarted: callbacks.onUserNavigationStarted,
                    onTimelineInteractionAnchorFrame: callbacks.onTimelineInteractionAnchorFrame,
                    onKeyboardNavigationTouchBegan: callbacks.onKeyboardNavigationTouchBegan,
                    onKeyboardNavigationTouchEnded: callbacks.onKeyboardNavigationTouchEnded
                )
                .allowsHitTesting(!context.clipReorderModePresentation.isActive)
                .accessibilityHidden(context.clipReorderModePresentation.isActive)

                if context.clipReorderModePresentation.isActive {
                    ClipReorderTouchpadView(
                        filmstripTopInset: controlColumnLayout.specialAreaFrame.minY,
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
                    .zIndex(20)
                }

                if !context.clipReorderModePresentation.isActive,
                   TouchWidgetDraftDismissPolicy.showsSilenceDraftDismissOverlay(
                    hasSilencePlayheadAddDraft: context.silencePlayheadAddDraft != nil
                ) {
                    EditorTapDismissOverlay(onDismiss: callbacks.onCancelSilencePlayheadAdd)
                }

            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .overlay {
                if ClipReorderTouchWidgetChromePolicy.showsBoundary(
                    isClipReorderModeActive: context.clipReorderModePresentation.isActive
                ) {
                    Rectangle()
                        .strokeBorder(
                            editorInterfaceSettings.palette.touchWidgetBorder,
                            lineWidth: 1
                        )
                        .allowsHitTesting(false)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("panel.touchpad.frame")
        }
    }

    private var touchWidgetPopupInteractionState: TouchWidgetPopupInteractionState {
        if context.clipReorderModePresentation.isActive {
            return .popupPresented
        }
        // ui15 parity (review C2): a split draft keeps the trackpad live for
        // the split-playhead scrub in landscape too — .popupPresented froze
        // the whole pad until confirm/cancel.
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
    }
}

struct TimelineLandscapeEditingZoomWidgetFrameView: View {
    let context: TimelinePresentationContext
    let callbacks: TimelineInteractionCallbacks

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        GeometryReader { proxy in
            // Owner (07-29): the zoom row fills the special widget's width.
            // Button sizing and the shared slot width both come from
            // `LandscapeEditingZoomWidgetMetrics` /
            // `landscapeEditingControlRailWidth`, so resizing the special
            // column resizes this row with it. The old local 24pt button cap
            // centered a ~109pt strip inside the wider slot.
            let buttonSize = LandscapeEditingZoomWidgetMetrics.buttonSize(
                slotSize: proxy.size
            )
            let defaultIconSize = buttonSize * (15.0 / 28.0)
            HStack(spacing: LandscapeEditingZoomWidgetMetrics.buttonSpacing) {
                zoomButtonCell {
                    SegmentToolButton(
                        systemName: "plus",
                        accessibilityID: "button.trackpad.zoom_in",
                        accessibilityLabel: AppUIStrings.timelineTrackpadZoomInTitle,
                        size: buttonSize,
                        iconSizeOverride: defaultIconSize
                    ) {
                        updateZoom(viewportWidth: proxy.size.width, tool: "zoom_in") {
                            context.zoomState.wrappedValue.zoomIn()
                        }
                    }
                }
                zoomButtonCell {
                    SegmentToolButton(
                        systemName: "minus",
                        accessibilityID: "button.trackpad.zoom_out",
                        accessibilityLabel: AppUIStrings.timelineTrackpadZoomOutTitle,
                        size: buttonSize,
                        iconSizeOverride: defaultIconSize
                    ) {
                        updateZoom(viewportWidth: proxy.size.width, tool: "zoom_out") {
                            context.zoomState.wrappedValue.zoomOut()
                        }
                    }
                }
                zoomButtonCell {
                    SegmentTextToolButton(
                        title: editorInterfaceSettings.zoomWindowDurationDisplayText,
                        accessibilityID: "button.trackpad.one_frame_scale",
                        accessibilityLabel: AppUIStrings.timelineTrackpadZoomScaleTitle,
                        accentColor: editorInterfaceSettings.palette.timelineFitDurationAccent,
                        borderColor: editorInterfaceSettings.palette.timelineFitDurationAccent,
                        size: buttonSize,
                        fontSize: max(8, buttonSize * 0.28 + 2)
                    ) {
                        updateZoom(viewportWidth: proxy.size.width, tool: "one_frame_scale", forceCenterPlayhead: true) {
                            let totalDuration = context.videoState.duration > 0
                                ? context.videoState.duration
                                : Double(context.timelineTotalFrames) / context.videoState.normalizedFPS
                            context.zoomState.wrappedValue.setVisibleDuration(
                                seconds: editorInterfaceSettings.zoomWindowDurationSeconds,
                                totalDuration: totalDuration,
                            probeSource: "landscape_editing_frame_controls.one_frame_scale"
                            )
                        }
                    }
                }
                zoomButtonCell {
                    SegmentTextToolButton(
                        title: "\(zoomPercent)%",
                        accessibilityID: "button.trackpad.fit_timeline",
                        accessibilityLabel: AppUIStrings.timelineTrackpadFitTimelineTitle,
                        accentColor: editorInterfaceSettings.palette.controlAccentB,
                        borderColor: editorInterfaceSettings.palette.controlAccentB,
                        size: buttonSize,
                        fontSize: max(8, buttonSize * 0.28 + 2)
                    ) {
                        beginZoomToolInteractionIfNeeded()
                        context.zoomState.wrappedValue.fitToView(probeSource: "landscape_editing_frame_controls.fit_button")
                        context.viewportState.wrappedValue.resetToFit()
                        logTrackpadToolInteraction("fit_timeline")
                    }
                }
            }
            .padding(
                .horizontal,
                LandscapeEditingZoomWidgetMetrics.horizontalPadding
            )
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .center)
            .background(editorInterfaceSettings.palette.controlIslandBackground)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("toolbar.trackpad.zoom")
        }
        .allowsHitTesting(!context.clipReorderModePresentation.isActive)
        .opacity(context.clipReorderModePresentation.isActive ? 0 : 1)
        .accessibilityHidden(context.clipReorderModePresentation.isActive)
    }

    /// Flexible cell: even when the slot height clamps the square button size,
    /// the four cells still distribute across the special widget's full width.
    private func zoomButtonCell(
        @ViewBuilder content: () -> some View
    ) -> some View {
        content()
            .frame(maxWidth: .infinity)
    }

    private var zoomPercent: Int {
        context.zoomState.wrappedValue.displayPercent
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

    private func beginZoomToolInteractionIfNeeded() {
        guard !context.isTimelineTextEditingOrPreservingKeyboard else {
            return
        }
        callbacks.onUserNavigationStarted()
    }

    private func logTrackpadToolInteraction(_ tool: String) {
        AutomationLogger.shared.log(
            "trackpad_zoom_tool_used",
            fields: [
                "tool": .string(tool),
                "scale": .double(context.zoomState.wrappedValue.scale),
                "fit_to_view": .bool(context.zoomState.wrappedValue.isFitToView),
                "screen": .string("editor"),
                "screen_mode": .string("ipad_landscape"),
                "ui_mode": .string(VideoTimelineModePresentationPolicy.uiModeLogValue(context.editorUIMode)),
                "layout_mode": .string("landscape_frame"),
                "special_area_source": .string("landscape_frame"),
                "status": .string("ok")
            ]
        )
    }
}

struct TimelineLandscapeEditingSpecialButtonsFrameView: View {
    let context: TimelinePresentationContext
    let callbacks: TimelineInteractionCallbacks
    @StateObject private var subtitleMoveModeCoordinator = SubtitleMoveModeCoordinator()

    var body: some View {
        TrackpadSpecialTouchAreaView(
            isVideoLoaded: context.isVideoLoaded,
            isPlaying: context.isPlaying,
            isSelectedSubtitleLoopPlaybackActive: context.isSelectedSubtitleLoopPlaybackActive,
            mode: .playback,
            showsRecordPremiumBadge: false,
            isEnabled: true,
            isEditingText: true,
            subtitleMoveModeCoordinator: subtitleMoveModeCoordinator,
            onTogglePlayback: {
                callbacks.togglePlayback(for: context.interactionMode)
            },
            onToggleSelectedSubtitleLoopPlayback: callbacks.onToggleSelectedSubtitleLoopPlayback,
            onTabTiming: {
                callbacks.onOpenMarkerMemo()
                logSpecialAction("marker_memo")
            },
            onScriptPrevious: {
                callbacks.onKeyboardNavigationMoveUp()
                logSpecialAction("edit_previous")
            },
            onScriptNext: {
                callbacks.onKeyboardNavigationMoveDown()
                logSpecialAction("edit_next")
            },
            onCursorLeft: {
                callbacks.onKeyboardNavigationMoveLeft()
                logSpecialAction("cursor_left")
            },
            onCursorRight: {
                callbacks.onKeyboardNavigationMoveRight()
                logSpecialAction("cursor_right")
            },
            onBackspace: {
                _ = context.keyboardNavigationController.deleteBackward()
                logSpecialAction("backspace")
            },
            onInsertSpace: {
                _ = context.keyboardNavigationController.insertSpace()
                logSpecialAction("space")
            },
            onEditingNavigationTouchBegan: callbacks.onKeyboardNavigationTouchBegan,
            onEditingNavigationTouchEnded: callbacks.onKeyboardNavigationTouchEnded,
            onScriptRestart: callbacks.onRestartVoiceScriptRecording,
            onScriptRecordToggle: callbacks.onToggleVoiceScriptRecording,
            speakerAvatarTarget: selectedSpeakerAvatarTarget,
            onChooseSpeakerAvatarExpression: { choice, scope in
                guard let target = selectedSpeakerAvatarTarget else { return }
                callbacks.onEditSpeakerAvatar(
                    target.segment.id,
                    target.lineIndex,
                    choice,
                    scope
                )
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
            },
            showsHistoryRow: UIDevice.current.userInterfaceIdiom != .phone
        )
        .padding(.vertical, TaptionDesignMetrics.hairlineSpacing)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("panel.trackpad.special.frame")
        .allowsHitTesting(!context.clipReorderModePresentation.isActive)
        .opacity(context.clipReorderModePresentation.isActive ? 0 : 1)
        .accessibilityHidden(context.clipReorderModePresentation.isActive)
    }

    private var selectedSpeakerAvatarTarget: TrackpadSpeakerAvatarTarget? {
        TrackpadSpeakerAvatarTargetResolver.resolve(
            subtitles: context.subtitles,
            selectedSubtitleID: context.selectedSubtitleID,
            activeSubtitleID: context.activeSubtitleID,
            settings: context.subtitleStyleSettings
        )
    }

    private func logSpecialAction(_ action: String) {
        var fields: [String: AutomationLogValue] = [
            "action": .string(action),
            "screen": .string("editor"),
            "screen_mode": .string("editor_text_editing"),
            "ui_mode": .string(VideoTimelineModePresentationPolicy.uiModeLogValue(context.editorUIMode)),
            "layout_mode": .string("landscape_frame"),
            "special_area_source": .string("landscape_frame"),
            "keyboard_visible": .bool(context.isSoftwareKeyboardVisibleDuringEditing),
            "keyboard_navigation_mode": .string(context.keyboardNavigationMode.map { "\($0)" } ?? ""),
            "routes_special_navigation_to_text_editing": .bool(
                context.keyboardNavigationController.shouldRouteSpecialNavigationToTextEditing
            ),
            "status": .string("ok")
        ]
        AutomationLogger.shared.log(
            "trackpad_special_action",
            fields: fields
        )
        fields["input_kind"] = .string("trackpad_special")
        InteractionDiagnosticsLogger.shared.log(
            "input_trackpad_special_action",
            fields: fields,
            flush: true
        )
    }
}
