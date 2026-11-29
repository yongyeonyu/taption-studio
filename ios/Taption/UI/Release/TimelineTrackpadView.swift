import SwiftUI
import TaptionCoreEngine
import UIKit

struct TimelineTrackpadView: View {
    static let globalCanvasPanSensitivity =
        TouchWidgetTrackpadNavigationPolicy.globalCanvasPanSensitivity
    static let trackpadDetailedPinchSensitivity =
        TouchWidgetTrackpadNavigationPolicy.detailedPinchSensitivity
    /// Owner 668: "정밀 탐색 모드 ... 더 느리게 해줘".
    ///
    /// This constant only reaches the FALLBACK zoom-dependent mapping (the
    /// fixed 8pt-per-frame detent mapping owns the shipped default path and
    /// carries its own slowdown), so both paths divide by the same factor and
    /// stay in step.
    private static let playheadDetailDragSensitivity: CGFloat =
        TouchWidgetTrackpadNavigationPolicy.preciseFallbackSensitivity(
            slowdownFactor: TrackpadFrameDetentPolicy.preciseScrubSlowdownFactor
        )

    let videoState: VideoPresentationState
    let totalFrames: Int
    let segmentBoundaryIndex: TouchWidgetSegmentBoundaryIndex
    let viewportWidthOverride: CGFloat?
    var showsBorder = true
    let isPlaying: Bool
    @Binding var zoomState: TimelineZoomState
    @Binding var viewportState: TimelineViewportState
    let interactionState: TouchWidgetPopupInteractionState
    let forcePlayheadMovementMode: Bool
    let allowsTwoFingerSlice: Bool
    let preservesKeyboardOnTouch: Bool
    let subtitleSplitDividerFrame: Int?
    /// Live position of the 자막 분할 dialog's diamond handle. Present only while
    /// that dialog is up, which is exactly when a pad drag may claim it.
    let subtitleSplitHandle: SubtitleSplitTrackpadHandleState?
    /// Live state of the Home 최근 프로젝트 card. Present only while that card
    /// is on screen, which is exactly when a pad drag / double tap may claim it.
    var homeRecentList: HomeRecentProjectTrackpadState?
    let touchPointEdgeInset: CGFloat
    let onTouchShouldDismissEditing: () -> Bool
    let onCanonicalPlayheadFrameChanged: (Int, Bool) -> Void
    let onSubtitleSplitDividerFrameChanged: (Int, Bool) -> Void
    let onSubtitleSplitHandleCursorChanged: (Int) -> Void
    var onHomeRecentHighlightChanged: (Int) -> Void = { _ in }
    var onHomeRecentOpenHighlighted: () -> Void = {}
    let onTrackpadSingleTap: () -> Void
    let onTrackpadDoubleTap: (Int) -> Void
    let onTrackpadTwoFingerTapTriggered: (String) -> Void
    let onTrackpadHistoryAction: (TimelineTrackpadHistoryAction) -> Bool
    let onTwoFingerSliceTriggered: () -> Void
    let onTwoFingerSliceVisualOffsetChanged: (CGFloat) -> Void
    let onCanonicalPreciseScrubFrame: (Int, Bool) -> Void
    let onPlayheadMovementModeChanged: (Bool) -> Void
    let onUserNavigationStarted: () -> Void
    let onTimelineInteractionAnchorFrame: () -> Int
    let onKeyboardNavigationTouchBegan: () -> Void
    let onKeyboardNavigationTouchEnded: () -> Void
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale
    @Environment(\.appUILocalization) private var appUILocalization

    @State private var isPlayheadMovementModeActive = false
    @State private var lastNotifiedFocusFrame: Int?
    @State private var lastNotifiedFocusCommandFrame: Int?
    @State private var panGlobalCanvasAnchorFrame: Int?
    @State private var playheadDetailDragAnchor: (frame: Int, x: CGFloat)?
    @State private var splitHandleDragAnchor: (cursor: Int, x: CGFloat)?
    @State private var homeRecentSelectionDragAnchor: (index: Int, y: CGFloat)?
    @State private var preciseScrubRate: CGFloat = TrackpadPreciseScrubRatePolicy.initialRate
    @State private var trackpadPinchAnchor:
        (projectFrame: Int, baseScale: Double)?
    @State private var playheadDragFrameJitterFilter = PlayheadDragFrameJitterFilter.immediateResponse()
    @State private var automationTwoFingerSliceReplayToken = 0
    @State private var shuttleController = TrackpadShuttleController()
    @State private var frameDetentEmitter = TrackpadFrameDetentEmitter()
    @State private var segmentBoundaryHapticEmitter =
        TrackpadSegmentBoundaryHapticEmitter()
    @ObservedObject private var knobModeStore = TimelinePlayheadKnobModeStore.shared
    /// PLAYRT1129: while playing faster or slower, a horizontal slide adjusts
    /// the rate instead of moving the playhead. Latched at touch-down.
    @ObservedObject private var rateStore = PlaybackRateStore.shared
    @State private var isRateSlideActive = false
    @StateObject private var frameXCacheOwner = TimelineFrameXCoordinateCacheOwner()

    var body: some View {
        GeometryReader { proxy in
            let touchSurfaceWidth = max(1, proxy.size.width)
            let viewportWidth = max(1, viewportWidthOverride ?? touchSurfaceWidth)
            let resolvedTotalFrames = max(totalFrames, 1)
            let contentWidth = zoomState.contentWidth(fitting: viewportWidth)
            let frameXCache: TimelineFrameXCoordinateCache? = TimelineFrameXCoordinateCachePolicy.shouldResolveCache(
                viewportWidth: viewportWidth,
                totalFrames: resolvedTotalFrames
            )
                ? frameXCacheOwner.resolve(
                    contentWidth: contentWidth,
                    totalFrames: resolvedTotalFrames,
                    displayScale: displayScale,
                    isPlaying: isPlaying,
                    surfaceRole: "timeline_trackpad",
                    widthSource: "trackpad.viewport_width",
                    fittingViewportWidth: viewportWidth,
                    zoomScale: Double(zoomState.scale),
                    isFitToView: zoomState.isFitToView
                )
                : nil
            let layout = TimelineViewportLayout.make(
                viewportWidth: viewportWidth,
                currentFrame: videoState.currentFrame,
                totalFrames: resolvedTotalFrames,
                zoomState: zoomState,
                displayScale: displayScale,
                frameXCache: frameXCache
            )

            ZStack(alignment: .topLeading) {
                Rectangle()
                    .fill(editorInterfaceSettings.palette.touchWidgetBase)
                TimelineTrackpadDotPatternView(touchPointEdgeInset: touchPointEdgeInset)
                TimelineTrackpadTouchSurface(
                    accessibilityLabel: AppUIStrings.timelineTrackpadTitle,
                    accessibilityValue: interactionState.trackpadAccessibilityValue(
                        baseHint: trackpadAccessibilityHint
                    ),
                    touchPointFillColor: UIColor(
                        editorInterfaceSettings.palette.accentTrackpadTouchFill
                    ),
                    touchPointStrokeColor: UIColor(
                        editorInterfaceSettings.palette.accentTrackpadTouchStroke
                    ),
                    touchIndicatorsEnabled: interactionState.allowsTrackpadGestures,
                    isInteractionEnabled: interactionState.allowsTrackpadGestures,
                    preservesKeyboardOnTouch: preservesKeyboardOnTouch,
                    onKeyboardPreservingTouchBegan: onKeyboardNavigationTouchBegan,
                    onKeyboardPreservingTouchEnded: onKeyboardNavigationTouchEnded,
                    onTouchShouldDismissEditing: onTouchShouldDismissEditing,
                    onPanBegan: { location in
                        if usesPlaybackRateRouting {
                            isRateSlideActive = true
                            logTrackpadGestureRoute(gesture: "playback_rate_slide")
                            rateStore.beginSlide()
                            return
                        }
                        if usesPersistentFastSearchRouting {
                            beginShuttle(
                                totalFrames: resolvedTotalFrames,
                                initialDisplacement: 0
                            )
                        } else {
                            beginPan(
                                at: location,
                                touchSurfaceWidth: touchSurfaceWidth,
                                layout: layout
                            )
                        }
                    },
                    onPanChanged: { translationX, location in
                        if isRateSlideActive {
                            rateStore.updateSlide(translation: rateSlideTranslation(
                                translationX, touchSurfaceWidth: touchSurfaceWidth))
                            return
                        }
                        if usesPersistentFastSearchRouting {
                            shuttleController.update(
                                displacement: TimelineTrackpadPanDirection.viewportDelta(
                                    forTouchTranslation: translationX,
                                    touchWidth: touchSurfaceWidth,
                                    viewportWidth: layout.viewportWidth,
                                    isInverted: editorInterfaceSettings
                                        .invertsTrackpadDirection
                                )
                            )
                        } else {
                            updatePan(
                                at: location,
                                touchTranslationX: translationX,
                                touchSurfaceWidth: touchSurfaceWidth,
                                layout: layout
                            )
                        }
                    },
                    onPanEnded: { translationX, location in
                        if isRateSlideActive {
                            isRateSlideActive = false
                            rateStore.endSlide(translation: rateSlideTranslation(
                                translationX, touchSurfaceWidth: touchSurfaceWidth))
                            return
                        }
                        if usesPersistentFastSearchRouting {
                            shuttleController.update(
                                displacement: TimelineTrackpadPanDirection.viewportDelta(
                                    forTouchTranslation: translationX,
                                    touchWidth: touchSurfaceWidth,
                                    viewportWidth: layout.viewportWidth,
                                    isInverted: editorInterfaceSettings
                                        .invertsTrackpadDirection
                                )
                            )
                            finishShuttle()
                        } else {
                            finishPan(
                                at: location,
                                touchTranslationX: translationX,
                                touchSurfaceWidth: touchSurfaceWidth,
                                layout: layout
                            )
                        }
                    },
                    onSingleTap: { _, tapTiming in
                        logTrackpadGestureRoute(
                            gesture: "single_tap",
                            isOneFingerTap: true,
                            tapTiming: tapTiming
                        )
                        triggerTrackpadLightHaptic()
                        knobModeStore.setPlaybackSearchMode(.normal)
                        onTrackpadSingleTap()
                    },
                    onDoubleTap: { location, tapTiming in
                        logTrackpadGestureRoute(
                            gesture: "double_tap",
                            isOneFingerTap: true,
                            tapTiming: tapTiming
                        )
                        let route = TouchWidgetTrackpadCompletedDoubleTapRouting.route(
                            presentation: touchWidgetPresentation,
                            recognizesTap: true,
                            didEngageFastSearch: false
                        )
                        switch route {
                        case .none:
                            return
                        case .openHomeRecentProject:
                            onHomeRecentOpenHighlighted()
                            triggerTrackpadMediumHaptic()
                            return
                        case .confirmSubtitleSplit, .transportAlignment:
                            break
                        }
                        // A held horizontal tail is consumed by fast search in
                        // the touch surface and never reaches this callback. A
                        // completed pair routes either the presentation-scoped
                        // action or the ordinary transport-I action.
                        triggerTrackpadMediumHaptic()
                        let viewportX = TimelineTrackpadPanDirection.viewportX(
                            forTouchX: location.x,
                            touchWidth: touchSurfaceWidth,
                            viewportWidth: layout.viewportWidth,
                            isInverted: editorInterfaceSettings.invertsTrackpadDirection
                        )
                        onTrackpadDoubleTap(
                            NLEDragSkimmingPolicy.frame(
                                atViewportX: viewportX,
                                layout: layout,
                                totalFrames: totalFrames,
                                surface: .widgetPlayheadDrag
                            )
                        )
                    },
                    allowsDoubleTapFastSearch:
                        !claimsOneFingerTaps && routedHomeRecentList == nil,
                    onShuttleBegan: { displacement in
                        beginShuttle(
                            totalFrames: resolvedTotalFrames,
                            initialDisplacement: TimelineTrackpadPanDirection.viewportDelta(
                                forTouchTranslation: displacement,
                                touchWidth: touchSurfaceWidth,
                                viewportWidth: layout.viewportWidth,
                                isInverted: editorInterfaceSettings.invertsTrackpadDirection
                            )
                        )
                    },
                    onShuttleChanged: { displacement in
                        // Owner 07-30: the shuttle now follows the same
                        // direction-inversion setting as panning and precise
                        // scrub, through the exact same signed function — no
                        // separate inversion logic. When the setting is off
                        // (or touch/viewport width match, the common case)
                        // this is byte-identical to the raw displacement.
                        let invertedDisplacement = TimelineTrackpadPanDirection.viewportDelta(
                            forTouchTranslation: displacement,
                            touchWidth: touchSurfaceWidth,
                            viewportWidth: layout.viewportWidth,
                            isInverted: editorInterfaceSettings.invertsTrackpadDirection
                        )
                        shuttleController.update(displacement: invertedDisplacement)
                    },
                    onShuttleEnded: {
                        finishShuttle()
                    },
                    onFastSearchTailHoldChanged: { isHeld in
                        knobModeStore.setFastSearchTailHeld(isHeld)
                        if isHeld {
                            let destination = knobModeStore
                                .applyTouchWidgetFastSearchGesture()
                            if destination == .normal {
                                logTrackpadGestureRoute(
                                    gesture: "fast_search_mode_exit"
                                )
                            }
                        }
                    },
                    allowsTwoFingerSlice: allowsTwoFingerSlice,
                    isPlaying: isPlaying,
                    onTwoFingerSliceTriggered: {
                        logTrackpadGestureRoute(gesture: "two_finger_slice")
                        triggerTrackpadMediumHaptic()
                        onUserNavigationStarted()
                        onTwoFingerSliceTriggered()
                    },
                    onTwoFingerTapTriggered: {
                        logTrackpadGestureRoute(
                            gesture: "two_finger_boundary_alignment"
                        )
                        guard allowsTwoFingerSlice else { return }
                        triggerTrackpadMediumHaptic()
                        onUserNavigationStarted()
                        onTrackpadTwoFingerTapTriggered(
                            "trackpad_two_finger_double_tap_boundary_alignment"
                        )
                    },
                    onHistoryActionTriggered: { action in
                        let didPerformAction = onTrackpadHistoryAction(action)
                        if didPerformAction {
                            triggerTrackpadMediumHaptic()
                        }
                        return didPerformAction
                    },
                    onTwoFingerSliceVisualOffsetChanged: onTwoFingerSliceVisualOffsetChanged,
                    onPinchBegan: {
                        logTrackpadGestureRoute(gesture: "pinch")
                        guard !interactionState.routesTrackpadToIsolatedSubtitleSplit else {
                            return
                        }
                        triggerTrackpadLightHaptic()
                        beginPinch()
                    },
                    onPinchChanged: { magnification in
                        guard !interactionState.routesTrackpadToIsolatedSubtitleSplit else {
                            return
                        }
                        updatePinch(magnification)
                    },
                    onPinchEnded: { magnification in
                        guard !interactionState.routesTrackpadToIsolatedSubtitleSplit else {
                            return
                        }
                        finishPinch(magnification, layout: layout)
                    },
                    onPlayheadHold: {
                        guard !forcePlayheadMovementMode,
                              !claimsOneFingerTaps else {
                            return .beginPlayheadDrag
                        }
                        let destination = knobModeStore.playbackSearchMode
                            .touchWidgetLongPressDestination
                        knobModeStore.setPlaybackSearchMode(destination)
                        if destination == .normal {
                            logTrackpadGestureRoute(gesture: "precise_search_mode_exit")
                        }
                        return destination == .precise ? .beginPlayheadDrag : .consume
                    },
                    onPlayheadDragBegan: { location in
                        beginPlayheadDrag(
                            at: location,
                            touchSurfaceWidth: touchSurfaceWidth
                        )
                    },
                    onPlayheadDragChanged: { location in
                        updatePlayheadDrag(
                            at: location,
                            touchSurfaceWidth: touchSurfaceWidth,
                            layout: layout
                        )
                    },
                    onPlayheadDragEnded: { location in
                        finishPlayheadDrag(
                            at: location,
                            touchSurfaceWidth: touchSurfaceWidth,
                            layout: layout
                        )
                    },
                    onPlayheadMovementModeChanged: { isActive in
                        isPlayheadMovementModeActive = isActive
                        // Owner 668: precise scrub squares the red playhead
                        // grip. Single writer for that flag — this is already
                        // the one callback the touch surface publishes the mode
                        // from (`setPlayheadMovementModeActive`).
                        knobModeStore.setPreciseScrubbing(isActive)
                        if isActive,
                           !forcePlayheadMovementMode,
                           !claimsOneFingerTaps {
                            knobModeStore.setPlaybackSearchMode(.precise)
                        }
                        onPlayheadMovementModeChanged(isActive)
                    },
                    forcesPlayheadMovementMode: forcePlayheadMovementMode
                        || knobModeStore.playbackSearchMode == .precise,
                    recognizesTapsWhilePlayheadMovementForced: claimsOneFingerTaps
                        || knobModeStore.playbackSearchMode == .precise,
                    automationTwoFingerSliceReplayToken: automationTwoFingerSliceReplayToken
                )
                .allowsHitTesting(interactionState.allowsTrackpadGestures)

            }
            .onAppear {
                logTrackpadSurfaceState(
                    reason: "appear",
                    size: proxy.size,
                    touchSurfaceWidth: touchSurfaceWidth,
                    viewportWidth: viewportWidth
                )
                recordSurfaceVisibilityCheck(
                    size: proxy.size,
                    touchSurfaceWidth: touchSurfaceWidth,
                    totalFrames: resolvedTotalFrames
                )
            }
            .onChange(of: proxy.size) { _, nextSize in
                logTrackpadSurfaceState(
                    reason: "size_changed",
                    size: nextSize,
                    touchSurfaceWidth: touchSurfaceWidth,
                    viewportWidth: viewportWidth
                )
            }
            .onChange(of: interactionState) { _, _ in
                logTrackpadSurfaceState(
                    reason: "interaction_state_changed",
                    size: proxy.size,
                    touchSurfaceWidth: touchSurfaceWidth,
                    viewportWidth: viewportWidth
                )
            }
            .onChange(of: allowsTwoFingerSlice) { _, _ in
                logTrackpadSurfaceState(
                    reason: "slice_permission_changed",
                    size: proxy.size,
                    touchSurfaceWidth: touchSurfaceWidth,
                    viewportWidth: viewportWidth
                )
            }
            .onChange(of: preservesKeyboardOnTouch) { _, _ in
                logTrackpadSurfaceState(
                    reason: "keyboard_preservation_changed",
                    size: proxy.size,
                    touchSurfaceWidth: touchSurfaceWidth,
                    viewportWidth: viewportWidth
                )
                // Flips exactly at the normal↔editing boundary, so this is the
                // widget's own mode-transition edge for the shared check.
                recordSurfaceVisibilityCheck(
                    size: proxy.size,
                    touchSurfaceWidth: touchSurfaceWidth,
                    totalFrames: resolvedTotalFrames
                )
            }
            .overlay {
                if showsBorder {
                    RoundedRectangle(
                        cornerRadius: TrackpadSpecialTouchAreaStyle.cardCornerRadius,
                        style: .continuous
                    )
                        .stroke(editorInterfaceSettings.palette.touchWidgetBorder, lineWidth: 1)
                }
            }
            .overlay {
                if Self.showsAutomationTwoFingerSliceReplayControl {
                    Button {
                        automationTwoFingerSliceReplayToken += 1
                    } label: {
                        Rectangle()
                            .fill(Color.white.opacity(0.001))
                    }
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("button.trackpad.two_finger_slice_replay")
                    .accessibilityLabel(
                        appUILocalization.text("Two finger slice replay")
                    )
                    .zIndex(20)
                }
            }
        }
        .onChange(of: interactionState) { previousState, nextState in
            if !nextState.allowsTrackpadGestures {
                // A popup can take the surface away mid-shuttle. Parking here
                // keeps wake/park paired even when no touch ever ends.
                if let settledFrame = shuttleController.end() {
                    publishTrackpadFrame(
                        settledFrame,
                        finished: true,
                        destination: previousState.trackpadFrameDestination
                    )
                }
                frameDetentEmitter.end()
                segmentBoundaryHapticEmitter.end()
                isPlayheadMovementModeActive = false
                TimelinePlayheadKnobModeStore.shared.setPreciseScrubbing(false)
                lastNotifiedFocusFrame = nil
                lastNotifiedFocusCommandFrame = nil
                panGlobalCanvasAnchorFrame = nil
                playheadDetailDragAnchor = nil
                homeRecentSelectionDragAnchor = nil
                preciseScrubRate = resolvedPreciseScrubRate
                playheadDragFrameJitterFilter.reset()
                onTwoFingerSliceVisualOffsetChanged(0)
                onPlayheadMovementModeChanged(false)
            }
        }
        .onDisappear {
            TimelinePlayheadKnobModeStore.shared.setFastSearchTailHeld(false)
        }
    }

    private var trackpadAccessibilityHint: String {
        let baseHint = effectivePlayheadMovementMode
            ? AppUIStrings.timelineTrackpadPlayheadLockedHint
            : AppUIStrings.timelineTrackpadHint
        return "\(baseHint). \(shuttleAccessibilityHint). \(frameDetentAccessibilityHint)"
    }

    private var shuttleAccessibilityHint: String {
        appUILocalization.text(
            "Double-tap, keep holding, then drag sideways for fast search"
        )
    }

    private var frameDetentAccessibilityHint: String {
        appUILocalization.text(
            "Press and hold, then drag to step one frame per detent"
        )
    }

    private var effectivePlayheadMovementMode: Bool {
        forcePlayheadMovementMode
            || knobModeStore.playbackSearchMode == .precise
            || isPlayheadMovementModeActive
    }

    private var resolvedPreciseScrubRate: CGFloat {
        knobModeStore.playbackSearchMode == .precise
            ? TrackpadPreciseScrubRatePolicy.selectedModeRate
            : TrackpadPreciseScrubRatePolicy.initialRate
    }

    private var usesPlaybackRateRouting: Bool {
        isPlaying
            && rateStore.direction != nil
            && !claimsOneFingerTaps
            && routedHomeRecentList == nil
    }

    /// Same signed direction rule as panning, at touch scale.
    private func rateSlideTranslation(
        _ translationX: CGFloat,
        touchSurfaceWidth: CGFloat
    ) -> CGFloat {
        TimelineTrackpadPanDirection.viewportDelta(
            forTouchTranslation: translationX,
            touchWidth: touchSurfaceWidth,
            viewportWidth: touchSurfaceWidth,
            isInverted: editorInterfaceSettings.invertsTrackpadDirection
        )
    }

    private var usesPersistentFastSearchRouting: Bool {
        knobModeStore.playbackSearchMode == .fast
            && !claimsOneFingerTaps
            && routedHomeRecentList == nil
    }

    private static var showsAutomationTwoFingerSliceReplayControl: Bool {
        ProcessInfo.processInfo.environment["TAPTION_XCUI_TRACKPAD_TWO_FINGER_SLICE_REPLAY"] == "1"
    }

    private var surfaceState: String {
        if !interactionState.allowsTrackpadGestures {
            return "hit_testing_disabled"
        }
        if !allowsTwoFingerSlice {
            return "slice_muted"
        }
        return "enabled"
    }

    private var surfaceDisableReason: String {
        if !interactionState.allowsTrackpadGestures {
            return "popup_presented"
        }
        if !allowsTwoFingerSlice && preservesKeyboardOnTouch {
            return "keyboard_preserving_slice_disabled"
        }
        if !allowsTwoFingerSlice {
            return "slice_disabled"
        }
        return "none"
    }

    /// Shared startup / mode-transition visibility answer for the touch pad
    /// widget. `contentReady` is the pad's own precondition: a measured touch
    /// surface over a real frame span.
    private func recordSurfaceVisibilityCheck(
        size: CGSize,
        touchSurfaceWidth: CGFloat,
        totalFrames: Int
    ) {
        UISurfaceVisibilityCheckLedger.shared.record(
            surface: UISurfaceVisibilityCheckSurface.trackpadWidget,
            mounted: true,
            frameWidth: size.width,
            frameHeight: size.height,
            contentReady: touchSurfaceWidth > 1 && totalFrames > 0
        )
    }

    /// Owner 10-step items 7+8: one row per touch-widget GESTURE naming the
    /// owner that won it. Emitted from gesture-begin / tap callbacks only —
    /// never from an update sample — so a 240 Hz drag still produces exactly one
    /// record, and a report of "터치 위젯이 안 먹음" separates a gesture that never
    /// started from one a popup or the 자막 분할 handle legitimately claimed.
    private func logTrackpadGestureRoute(
        gesture: String,
        isOneFingerTap: Bool = false,
        tapTiming: TimelineTrackpadTapTiming? = nil
    ) {
        // A tap inside 자막 분할 모드 reaches the dialog's 취소/확인, not the handle
        // the same dialog gives the drag. Name that owner instead.
        let claimsSplitTapAction = isOneFingerTap && claimsOneFingerTaps
        let claimsSplitHandle = !claimsSplitTapAction && routedSubtitleSplitHandle != nil
        let claimsHomeRecentList = !claimsSplitTapAction
            && !claimsSplitHandle
            && routedHomeRecentList != nil
        let destination = interactionState.trackpadFrameDestination
        let route = TouchWidgetTrackpadGestureRoute.resolve(
            destination: destination,
            claimsSubtitleSplitHandle: claimsSplitHandle,
            claimsHomeRecentList: claimsHomeRecentList,
            claimsSubtitleSplitTapAction: claimsSplitTapAction
        )
        // Read-only publication of the same route for the hands-on tutorial's poll.
        HelpPracticeSignalLedger.shared.recordTrackpadGesture(gesture, route: route.rawValue)
        AutomationLogger.shared.log(
            "trackpad_gesture_route_resolved",
            fields: [
                "gesture": .string(gesture),
                "winning_route": .string(route.rawValue),
                "frame_destination": .string(destination.diagnosticName),
                "interaction_state": .string(interactionState.diagnosticName),
                "allows_trackpad_gestures": .bool(interactionState.allowsTrackpadGestures),
                "allows_two_finger_slice": .bool(allowsTwoFingerSlice),
                "preserves_keyboard_on_touch": .bool(preservesKeyboardOnTouch),
                "force_playhead_movement_mode": .bool(forcePlayheadMovementMode),
                "split_handle_present": .bool(subtitleSplitHandle != nil),
                "home_recent_list_present": .bool(homeRecentList != nil),
                "is_playing": .bool(isPlaying),
                "video_current_frame": .int(videoState.currentFrame),
                "total_frames": .int(totalFrames),
                // Owner (build 39): the window a tap was decided against, so the
                // next device log proves the timing instead of leaving it to be
                // inferred from row order. `-1` = not observed / not a tap.
                "interval_ms": .double(
                    Self.milliseconds(tapTiming?.secondsSincePreviousTap)
                ),
                "post_scrub_interval_ms": .double(
                    Self.milliseconds(tapTiming?.secondsSinceScrubEnded)
                ),
                "tap_decision_window_ms": .double(
                    Self.milliseconds(tapTiming?.decisionWindow)
                )
            ]
        )
    }

    /// Milliseconds for a measured interval, or `-1` when the pad never
    /// observed one. A fabricated `0` would read as "instantaneous".
    private static func milliseconds(_ seconds: TimeInterval?) -> Double {
        guard let seconds else { return -1 }
        return seconds * 1_000
    }

    private func logTrackpadSurfaceState(
        reason: String,
        size: CGSize,
        touchSurfaceWidth: CGFloat,
        viewportWidth: CGFloat
    ) {
        InteractionDiagnosticsLogger.shared.log(
            "input_touch_trackpad_surface_state",
            fields: [
                "reason": .string(reason),
                "screen": .string("editor"),
                "input_kind": .string("ui_layout"),
                "surface_state": .string(surfaceState),
                "disable_reason": .string(surfaceDisableReason),
                "allows_hit_testing": .bool(interactionState.allowsTrackpadGestures),
                "allows_two_finger_slice": .bool(allowsTwoFingerSlice),
                "preserves_keyboard": .bool(preservesKeyboardOnTouch),
                "force_playhead_movement_mode": .bool(forcePlayheadMovementMode),
                "surface_width": .double(Double(size.width)),
                "surface_height": .double(Double(size.height)),
                "touch_surface_width": .double(Double(touchSurfaceWidth)),
                "viewport_width": .double(Double(viewportWidth))
            ],
            flush: true
        )
    }

    /// Holding the second tap and dragging sideways starts fast shuttle search.
    /// Long press belongs to the separate frame-exact slow-search path.
    ///
    /// `onUserNavigationStarted()` is the same entry the pan and precise-scrub
    /// paths use and is what pauses playback, so the shuttle cannot leave a
    /// playing player behind it (owner Q7: release always stops).
    private func beginShuttle(
        totalFrames resolvedTotalFrames: Int,
        initialDisplacement: CGFloat
    ) {
        logTrackpadGestureRoute(gesture: "shuttle")
        // The split gate claims the pad's one-finger taps for 취소/확인 and its
        // drag for the dialog handle; the held one-finger shuttle has no route
        // there, and letting it run would scrub the split
        // divider instead. Withheld exactly like the two-finger slice, and
        // before `begin`, so wake/park stays paired.
        guard !claimsOneFingerTaps else { return }
        if !interactionState.routesTrackpadToIsolatedSubtitleSplit {
            onUserNavigationStarted()
            viewportState.releasePlaybackFollow()
        }
        guard let anchorFrame = resolvedTrackpadInteractionAnchorFrame() else {
            return
        }
        shuttleController.configure(
            onAdvance: { frame in
                publishTrackpadFrame(frame, finished: false)
            },
            onDetent: {
                triggerTrackpadLightHaptic()
            }
        )
        shuttleController.begin(
            fromFrame: anchorFrame,
            fps: videoState.normalizedFPS,
            totalFrames: resolvedTotalFrames,
            maximumRate: Double(editorInterfaceSettings.fastSearchMaximumRate)
        )
        beginSegmentBoundaryHaptics(atFrame: anchorFrame)
        // Initial engagement and its first visible frame are one input
        // transaction. A synchronous SwiftUI callback update can no longer
        // separate begin from the displacement that caused it.
        shuttleController.update(displacement: initialDisplacement)
    }

    /// Release: park the tick, drop every scrap of rate, and commit the exact
    /// frame once. There is no coasting — the settle frame is the frame the
    /// last tick published, so the snap is already frame-exact.
    private func finishShuttle() {
        guard let settledFrame = shuttleController.end() else { return }
        publishTrackpadFrame(settledFrame, finished: true)
    }

    /// Owner (build 34): while 자막 분할 is presented, a pad drag IS the dialog's
    /// diamond handle. Anchoring on touch-down (not on the first move) keeps the
    /// very first delivered sample measured from where the finger actually
    /// landed, the same way `beginPlayheadDrag` anchors the precise scrub.
    ///
    /// Returns `true` once the drag belongs to the handle, so the shipped frame
    /// paths never also run for the same input. Falls through when the draft has
    /// no text to split, which leaves the shipped divider scrub exactly as it is.
    private func armSubtitleSplitHandleDragAnchorIfNeeded(
        at location: CGPoint,
        touchSurfaceWidth: CGFloat
    ) -> Bool {
        guard let handle = routedSubtitleSplitHandle else { return false }
        splitHandleDragAnchor = (
            cursor: handle.cursor,
            x: Self.clampedTouchX(location.x, touchSurfaceWidth: touchSurfaceWidth)
        )
        return true
    }

    /// True while a presentation-scoped gate owns the pad's one-finger taps.
    ///
    /// Read from the SAME gate that gives those taps their meaning
    /// (`routesTapToSplitCancel` / `routesDoubleTapToSplitConfirm`), so the
    /// touch surface can never recognize a tap the routing layer would then
    /// drop, and dismissing the dialog restores the shipped tap contract with
    /// no second source of truth.
    private var claimsOneFingerTaps: Bool {
        SubtitleSplitTrackpadHandleRoutingPolicy.routesTapToSplitCancel(
            isSplitDialogPresented: interactionState.routesTrackpadToIsolatedSubtitleSplit
        )
    }

    private var touchWidgetPresentation: TouchWidgetTrackpadPresentation {
        TouchWidgetTrackpadPresentationPolicy.presentation(
            isSubtitleSplitPresented:
                interactionState.routesTrackpadToIsolatedSubtitleSplit,
            isVideoFrameJumpPresented: false,
            isHomeRecentListVisible: routedHomeRecentList != nil
        )
    }

    private var routedSubtitleSplitHandle: SubtitleSplitTrackpadHandleState? {
        guard SubtitleSplitTrackpadHandleRoutingPolicy.routesDragToSplitHandle(
            isSplitDialogPresented: interactionState.routesTrackpadToIsolatedSubtitleSplit
        ),
              let subtitleSplitHandle,
              subtitleSplitHandle.textLength > 0 else {
            return nil
        }
        return subtitleSplitHandle
    }

    /// Publishes the handle position for one input sample. Transient dialog
    /// state only — the drag itself commits nothing, exactly like dragging the
    /// diamond, and confirming the split stays the single undoable mutation.
    private func routeDragToSubtitleSplitHandleIfNeeded(
        at location: CGPoint,
        touchSurfaceWidth: CGFloat,
        layout: TimelineViewportLayout,
        finished: Bool
    ) -> Bool {
        guard let handle = routedSubtitleSplitHandle else { return false }
        let touchX = Self.clampedTouchX(location.x, touchSurfaceWidth: touchSurfaceWidth)
        let anchor = splitHandleDragAnchor ?? (cursor: handle.cursor, x: touchX)
        if splitHandleDragAnchor == nil {
            splitHandleDragAnchor = anchor
        }
        // The same signed transform pan, precise scrub and the shuttle use, so
        // the direction-inversion setting reaches the handle unchanged and a
        // rightward drag moves the handle right.
        let translationX = TimelineTrackpadPanDirection.viewportDelta(
            forTouchTranslation: touchX - anchor.x,
            touchWidth: touchSurfaceWidth,
            viewportWidth: layout.viewportWidth,
            isInverted: editorInterfaceSettings.invertsTrackpadDirection
        )
        if let targetCursor = SubtitleSplitTrackpadHandleRoutingPolicy.targetCursor(
            anchorCursor: anchor.cursor,
            translationX: translationX,
            textLength: handle.textLength
        ), targetCursor != handle.cursor {
            onSubtitleSplitHandleCursorChanged(targetCursor)
        }
        if finished {
            splitHandleDragAnchor = nil
        }
        return true
    }

    // MARK: - Home 최근 프로젝트 routing (owner screenshot)

    /// The Home list as the gate sees it, or `nil` when the pad must keep every
    /// shipped contract. Reads the presentation state the view already
    /// publishes, so there is no second source of truth to keep in sync.
    private var routedHomeRecentList: HomeRecentProjectTrackpadState? {
        guard HomeRecentProjectTrackpadRoutingPolicy.routesDragToHomeRecentSelection(
            isHomeRecentListVisible: homeRecentList != nil
        ),
              let homeRecentList,
              homeRecentList.visibleEntryCount > 0 else {
            return nil
        }
        return homeRecentList
    }

    /// Anchoring on touch-down (not on the first move) keeps the very first
    /// delivered sample measured from where the finger actually landed, the same
    /// way the split handle and the precise scrub anchor.
    ///
    /// Returns `true` once the drag belongs to the Home list, so the shipped
    /// frame paths never also run for the same input.
    private func armHomeRecentSelectionDragAnchorIfNeeded(at location: CGPoint) -> Bool {
        guard let list = routedHomeRecentList else { return false }
        homeRecentSelectionDragAnchor = (index: list.highlightedIndex, y: location.y)
        return true
    }

    /// Publishes the highlighted row for one input sample. Transient selection
    /// only — the drag commits nothing, and opening stays a separate gesture.
    private func routeDragToHomeRecentSelectionIfNeeded(
        at location: CGPoint,
        finished: Bool
    ) -> Bool {
        guard let list = routedHomeRecentList else { return false }
        let anchor = homeRecentSelectionDragAnchor
            ?? (index: list.highlightedIndex, y: location.y)
        if homeRecentSelectionDragAnchor == nil {
            homeRecentSelectionDragAnchor = anchor
        }
        // Raw view-space Y (down is positive), so dragging down moves the
        // highlight down the list. The direction-inversion setting belongs to
        // the frame/X mapping and deliberately does not reach a vertical list.
        if let targetIndex = HomeRecentProjectTrackpadRoutingPolicy.targetIndex(
            anchorIndex: anchor.index,
            translationY: location.y - anchor.y,
            visibleEntryCount: list.visibleEntryCount
        ), targetIndex != list.highlightedIndex {
            onHomeRecentHighlightChanged(targetIndex)
        }
        if finished {
            homeRecentSelectionDragAnchor = nil
        }
        return true
    }

    private func beginPan(
        at location: CGPoint,
        touchSurfaceWidth: CGFloat,
        layout: TimelineViewportLayout
    ) {
        logTrackpadGestureRoute(gesture: "pan")
        triggerTrackpadLightHaptic()
        if armSubtitleSplitHandleDragAnchorIfNeeded(
            at: location,
            touchSurfaceWidth: touchSurfaceWidth
        ) {
            return
        }
        if armHomeRecentSelectionDragAnchorIfNeeded(at: location) {
            return
        }
        // The begin callback's wall/CPU split says whether this body ran the
        // stalled time; these three scopes say which part of it did. They cost
        // two clock reads each and only while a gesture has armed the probe.
        if !interactionState.routesTrackpadToIsolatedSubtitleSplit {
            MainActorStallProbe.measure("pan_begin_user_navigation") {
                onUserNavigationStarted()
            }
            MainActorStallProbe.measure("pan_begin_release_playback_follow") {
                viewportState.releasePlaybackFollow()
            }
        }
        lastNotifiedFocusFrame = nil
        lastNotifiedFocusCommandFrame = nil
        let resolvedAnchorFrame = MainActorStallProbe.measure("pan_begin_anchor_frame") {
            resolvedTrackpadInteractionAnchorFrame()
        }
        guard let anchorFrame = resolvedAnchorFrame else {
            panGlobalCanvasAnchorFrame = nil
            return
        }
        panGlobalCanvasAnchorFrame = anchorFrame
        beginSegmentBoundaryHaptics(atFrame: anchorFrame)
    }

    private func resolvedTrackpadInteractionAnchorFrame() -> Int? {
        let frame: Int
        switch interactionState.trackpadFrameDestination {
        case .canonicalPlayhead:
            frame = onTimelineInteractionAnchorFrame()
        case .subtitleSplitDivider:
            guard let subtitleSplitDividerFrame else { return nil }
            frame = subtitleSplitDividerFrame
        case .none:
            return nil
        }
        return FrameClockSync.clampedFrame(frame, totalFrames: max(totalFrames, 1))
    }

    private func publishTrackpadFrame(
        _ frame: Int,
        finished: Bool,
        destination: TouchWidgetTrackpadFrameDestination? = nil
    ) {
        switch destination ?? interactionState.trackpadFrameDestination {
        case .canonicalPlayhead:
            segmentBoundaryHapticEmitter.note(frame: frame)
            onCanonicalPlayheadFrameChanged(frame, finished)
        case .subtitleSplitDivider:
            onSubtitleSplitDividerFrameChanged(frame, finished)
        case .none:
            break
        }
        if finished {
            segmentBoundaryHapticEmitter.end()
        }
    }

    private func updatePan(
        at location: CGPoint,
        touchTranslationX: CGFloat,
        touchSurfaceWidth: CGFloat,
        layout: TimelineViewportLayout
    ) {
        let trace = TimelineDragPerformanceTrace.begin("trackpad_update_pan")
        MainActorStallProbe.measure("trackpad_pan_callback") {
            navigateTrackpadLikeGlobalCanvas(
                at: location,
                touchTranslationX: touchTranslationX,
                touchSurfaceWidth: touchSurfaceWidth,
                finished: false,
                layout: layout
            )
        }
        TimelineDragPerformanceTrace.end(trace)
    }

    private func finishPan(
        at location: CGPoint,
        touchTranslationX: CGFloat,
        touchSurfaceWidth: CGFloat,
        layout: TimelineViewportLayout
    ) {
        let trace = TimelineDragPerformanceTrace.begin("trackpad_finish_pan")
        navigateTrackpadLikeGlobalCanvas(
            at: location,
            touchTranslationX: touchTranslationX,
            touchSurfaceWidth: touchSurfaceWidth,
            finished: true,
            layout: layout
        )
        TimelineDragPerformanceTrace.end(trace)
    }

    private func beginPinch() {
        let baseScale = zoomState.scale
        let projectFrame = FrameClockSync.clampedFrame(
            videoState.currentFrame,
            totalFrames: max(totalFrames, 1)
        )
        trackpadPinchAnchor = (
            projectFrame: projectFrame,
            baseScale: baseScale
        )
        viewportState.releasePlaybackFollow()
        zoomState.beginPinch()
        TimelinePinchSurfaceCoordinator.shared.begin(
            sourceRole: "timeline_trackpad",
            isPlaying: isPlaying,
            projectFrame: projectFrame,
            baseScale: baseScale
        )
    }

    private func updatePinch(_ magnification: CGFloat) {
        let previewScale = zoomState.detailedPinchPreviewScale(
            magnification: magnification,
            sensitivity: Self.trackpadDetailedPinchSensitivity
        )
        let anchor = trackpadPinchAnchor ?? (
            projectFrame: videoState.currentFrame,
            baseScale: zoomState.scale
        )
        TimelinePinchSurfaceCoordinator.shared.update(
            sourceRole: "timeline_trackpad",
            scaleX: pinchScaleX(
                for: previewScale,
                baseScale: anchor.baseScale
            ),
            projectFrame: anchor.projectFrame
        )
    }

    private func finishPinch(
        _ magnification: CGFloat,
        layout: TimelineViewportLayout
    ) {
        let anchor = trackpadPinchAnchor ?? (
            projectFrame: videoState.currentFrame,
            baseScale: zoomState.scale
        )
        let targetScale = zoomState.detailedPinchEndScale(
            magnification: magnification,
            fitThreshold: 0,
            sensitivity: Self.trackpadDetailedPinchSensitivity
        )
        TimelinePinchSurfaceCoordinator.shared.finish(
            sourceRole: "timeline_trackpad",
            scaleX: pinchScaleX(
                for: targetScale,
                baseScale: anchor.baseScale
            ),
            projectFrame: anchor.projectFrame,
            targetScale: targetScale
        )
        zoomState.endDetailedPinch(
            magnification: magnification,
            fitThreshold: 0,
            sensitivity: Self.trackpadDetailedPinchSensitivity
        )
        alignViewportToPlayhead(layout: layout)
        trackpadPinchAnchor = nil
    }

    private func pinchScaleX(
        for targetScale: Double,
        baseScale: Double
    ) -> CGFloat {
        // IMPORTANT!! `layout.contentWidth` may still be materializing the
        // preceding release when a rapid next pinch begins. Derive this
        // gesture's relative scale from its committed model base instead, so
        // the coordinator can compose it onto the GPU page already visible.
        return TouchWidgetTrackpadNavigationPolicy.relativePinchScale(
            targetScale: targetScale,
            baseScale: baseScale
        )
    }

    private func beginPlayheadDrag(
        at location: CGPoint,
        touchSurfaceWidth: CGFloat
    ) {
        logTrackpadGestureRoute(gesture: "precise_scrub")
        if armSubtitleSplitHandleDragAnchorIfNeeded(
            at: location,
            touchSurfaceWidth: touchSurfaceWidth
        ) {
            return
        }
        if armHomeRecentSelectionDragAnchorIfNeeded(at: location) {
            return
        }
        if !interactionState.routesTrackpadToIsolatedSubtitleSplit {
            onUserNavigationStarted()
            viewportState.releasePlaybackFollow()
        }
        guard let anchorFrame = resolvedTrackpadInteractionAnchorFrame() else {
            playheadDetailDragAnchor = nil
            return
        }
        playheadDetailDragAnchor = (
            frame: anchorFrame,
            x: Self.clampedTouchX(location.x, touchSurfaceWidth: touchSurfaceWidth)
        )
        preciseScrubRate = resolvedPreciseScrubRate
        TimelinePlayheadKnobModeStore.shared.setPreciseScrubRate(preciseScrubRate)
        playheadDragFrameJitterFilter.reset(anchorFrame: anchorFrame)
        frameDetentEmitter.setHapticsEnabled(editorInterfaceSettings.trackpadHapticsEnabled)
        triggerTrackpadLightHaptic()
        frameDetentEmitter.begin(atFrame: anchorFrame)
        beginSegmentBoundaryHaptics(atFrame: anchorFrame)
    }

    /// Precise-scrub anchors are kept in TOUCH space (clamped to the pad face,
    /// which is what the previous `viewportX` mapping did) so the gesture's
    /// translation can pass through the SAME inversion function panning uses.
    private static func clampedTouchX(
        _ touchX: CGFloat,
        touchSurfaceWidth: CGFloat
    ) -> CGFloat {
        TouchWidgetTrackpadTouchGeometry.clampedX(
            touchX,
            width: touchSurfaceWidth
        )
    }

    private func updatePlayheadDrag(
        at location: CGPoint,
        touchSurfaceWidth: CGFloat,
        layout: TimelineViewportLayout
    ) {
        MainActorStallProbe.measure("trackpad_playhead_drag_callback") {
            scrubPlayhead(
                at: location,
                touchSurfaceWidth: touchSurfaceWidth,
                finished: false,
                layout: layout
            )
        }
    }

    private func finishPlayheadDrag(
        at location: CGPoint,
        touchSurfaceWidth: CGFloat,
        layout: TimelineViewportLayout
    ) {
        scrubPlayhead(
            at: location,
            touchSurfaceWidth: touchSurfaceWidth,
            finished: true,
            layout: layout
        )
    }

    private func scrubPlayhead(
        at location: CGPoint,
        touchSurfaceWidth: CGFloat,
        finished: Bool,
        layout: TimelineViewportLayout
    ) {
        if routeDragToSubtitleSplitHandleIfNeeded(
            at: location,
            touchSurfaceWidth: touchSurfaceWidth,
            layout: layout,
            finished: finished
        ) {
            return
        }
        if routeDragToHomeRecentSelectionIfNeeded(at: location, finished: finished) {
            return
        }
        let resolvedTotalFrames = max(totalFrames, 1)
        let touchX = Self.clampedTouchX(location.x, touchSurfaceWidth: touchSurfaceWidth)
        guard let resolvedAnchorFrame = resolvedTrackpadInteractionAnchorFrame() else {
            return
        }
        let anchor = playheadDetailDragAnchor ?? (
            frame: resolvedAnchorFrame,
            x: touchX
        )
        if playheadDetailDragAnchor == nil {
            playheadDetailDragAnchor = anchor
        }
        let viewportTranslationX = TimelineTrackpadPanDirection.viewportDelta(
            forTouchTranslation: touchX - anchor.x,
            touchWidth: touchSurfaceWidth,
            viewportWidth: layout.viewportWidth,
            isInverted: editorInterfaceSettings.invertsTrackpadDirection
        )
        // Owner Q4: the precise-scrub mode maps a FIXED points-per-frame,
        // independent of zoom, so frame stepping no longer requires zooming in.
        // Owner 668 slowed that mapping down; the detent interval IS the
        // points-per-frame, and the detent count is derived from the PUBLISHED
        // frames, so widening it stretches the detent spacing without changing
        // the one-tick-per-frame contract.
        let pointsPerFrame = TrackpadPreciseScrubRatePolicy.pointsPerFrame(
            base: TrackpadFrameDetentPolicy.preciseScrubPointsPerFrame,
            rate: preciseScrubRate,
            speedMultiplier: knobModeStore.playbackSearchMode == .precise
                ? TrackpadPreciseScrubRatePolicy.selectedModeSpeedMultiplier
                : 1
        )
        // The shipped zoom-dependent mapping stays as the fail-closed fallback
        // and is used verbatim whenever the fixed mapping cannot be trusted
        // (flag off, non-finite translation, empty timeline).
        let targetFrame = TrackpadFrameDetentPolicy.resolvedFrame(
            anchorFrame: anchor.frame,
            translationX: viewportTranslationX,
            totalFrames: resolvedTotalFrames,
            pointsPerFrame: pointsPerFrame
        ) ?? NLEDragSkimmingPolicy.widgetPlayheadFrame(
            anchorFrame: anchor.frame,
            viewportTranslationX: viewportTranslationX,
            contentWidth: layout.contentWidth,
            totalFrames: resolvedTotalFrames,
            sensitivity: Self.playheadDetailDragSensitivity
                * (knobModeStore.playbackSearchMode == .precise
                    ? TrackpadPreciseScrubRatePolicy.selectedModeSpeedMultiplier
                    : 1)
        )
        // The callback owns the absolute default timeline contract: the complete
        // playhead stays at the shared center X while the active editor row,
        // clip/subtitle blocks (with text), and both containing-frame highlights
        // move from this exact filtered frame on every input update.
        // This leaf must only map the gesture; it must not apply a second
        // viewport translation, defer a surface until release, or move the
        // playhead independently.
        let filteredFrame = playheadDragFrameJitterFilter.filteredFrame(targetFrame, finished: finished)
        if interactionState.trackpadFrameDestination == .subtitleSplitDivider {
            onSubtitleSplitDividerFrameChanged(filteredFrame, finished)
        } else if interactionState.trackpadFrameDestination == .canonicalPlayhead {
            segmentBoundaryHapticEmitter.note(frame: filteredFrame)
            onCanonicalPreciseScrubFrame(filteredFrame, finished)
        }
        // One detent per frame boundary actually crossed, measured from the
        // published frame so the tick count can never drift from the frame
        // truth this surface just committed.
        if TrackpadFrameDetentPolicy.isEnabled {
            frameDetentEmitter.note(frame: filteredFrame)
        }
        if finished {
            frameDetentEmitter.end()
            segmentBoundaryHapticEmitter.end()
            playheadDetailDragAnchor = nil
            preciseScrubRate = resolvedPreciseScrubRate
            TimelinePlayheadKnobModeStore.shared.setPreciseScrubRate(
                resolvedPreciseScrubRate
            )
        }
    }

    private func alignViewportToPlayhead(layout: TimelineViewportLayout) {
        guard !zoomState.isFitToView else {
            viewportState.resetToFit()
            return
        }
        viewportState.centerOnScaledContentX(
            viewportWidth: layout.viewportWidth,
            oldContentWidth: layout.contentWidth,
            newContentWidth: zoomState.contentWidth(fitting: layout.viewportWidth),
            contentX: layout.playheadContentX,
            contentScreenX: layout.playheadScreenX
        )
    }

    private func triggerTrackpadLightHaptic() {
        guard editorInterfaceSettings.trackpadHapticsEnabled else { return }
        EditorHaptics.triggerLightFeedback()
    }

    private func triggerTrackpadMediumHaptic() {
        guard editorInterfaceSettings.trackpadHapticsEnabled else { return }
        EditorHaptics.triggerMediumFeedback()
    }

    private func beginSegmentBoundaryHaptics(atFrame frame: Int) {
        guard interactionState.trackpadFrameDestination == .canonicalPlayhead else {
            segmentBoundaryHapticEmitter.end()
            return
        }
        segmentBoundaryHapticEmitter.begin(
            atFrame: frame,
            index: segmentBoundaryIndex,
            hapticsEnabled: editorInterfaceSettings.trackpadHapticsEnabled
        )
    }

    private func navigateTrackpadLikeGlobalCanvas(
        at location: CGPoint,
        touchTranslationX: CGFloat,
        touchSurfaceWidth: CGFloat,
        finished: Bool,
        layout: TimelineViewportLayout
    ) {
        if routeDragToSubtitleSplitHandleIfNeeded(
            at: location,
            touchSurfaceWidth: touchSurfaceWidth,
            layout: layout,
            finished: finished
        ) {
            return
        }
        if routeDragToHomeRecentSelectionIfNeeded(at: location, finished: finished) {
            return
        }
        let trace = TimelineDragPerformanceTrace.begin("trackpad_navigate_global_canvas")
        let resolvedTotalFrames = max(totalFrames, 1)
        guard let anchorFrame = panGlobalCanvasAnchorFrame else {
            TimelineDragPerformanceTrace.end(
                trace,
                fields: [
                    "finished": .bool(finished),
                    "route_available": .bool(false)
                ]
            )
            return
        }
        let targetFrame = NLEDragSkimmingPolicy.touchWidgetNavigationFrame(
            anchorFrame: anchorFrame,
            touchTranslationX: touchTranslationX,
            touchSurfaceWidth: touchSurfaceWidth,
            layout: layout,
            totalFrames: resolvedTotalFrames,
            zoomScale: zoomState.scale,
            isFitToView: zoomState.isFitToView,
            horizontalSensitivityMultiplier:
                editorInterfaceSettings.trackpadHorizontalSensitivityMultiplier,
            isInverted: editorInterfaceSettings.invertsTrackpadDirection,
            surface: .widgetPlayheadDrag
        )
        // IMPORTANT!! Visible full-surface movement is delivered below through
        // the destination-specific frame callback for every distinct input frame. This
        // separate viewport write only persists the settled release position;
        // treating it as the visual driver would violate the product contract.
        let shouldPersistViewportState =
            !interactionState.routesTrackpadToIsolatedSubtitleSplit
            && TimelineTrackpadGesturePolicy
                .shouldPersistViewportStateForTrackpadFocusFrame(
                    finished: finished
                )
        let shouldWriteViewport = shouldPersistViewportState
            && TimelineTrackpadGesturePolicy.shouldWriteViewportForTrackpadFocusFrame(
                lastNotifiedFrame: lastNotifiedFocusFrame,
                targetFrame: targetFrame,
                finished: finished
            )
        if shouldWriteViewport {
            viewportState.centerOnFrame(
                targetFrame,
                totalFrames: resolvedTotalFrames,
                viewportWidth: layout.viewportWidth,
                contentWidth: layout.contentWidth
            )
            lastNotifiedFocusFrame = targetFrame
        }
        if TimelineTrackpadGesturePolicy.shouldNotifyCommandForTrackpadFocusFrame(
            lastNotifiedFrame: lastNotifiedFocusCommandFrame,
            targetFrame: targetFrame,
            finished: finished
        ) {
            lastNotifiedFocusCommandFrame = targetFrame
            publishTrackpadFrame(targetFrame, finished: finished)
        }
        if finished {
            panGlobalCanvasAnchorFrame = nil
            lastNotifiedFocusCommandFrame = nil
        }
        TimelineDragPerformanceTrace.end(
            trace,
            fields: [
                "target_frame": .int(targetFrame),
                "finished": .bool(finished),
                "uses_fixed_center_presentation": .bool(true),
                "viewport_state_published": .bool(shouldWriteViewport)
            ]
        )
    }

}

private struct TimelineTrackpadDotPatternView: View {
    let touchPointEdgeInset: CGFloat
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        GeometryReader { proxy in
            let excludedRects = TimelineTrackpadDotPattern.defaultExcludedRects(for: proxy.size)

            Canvas(rendersAsynchronously: true) { context, size in
                let dotColor = editorInterfaceSettings.palette.trackpadDot
                let dotPath = TimelineTrackpadDotPattern.dotPath(
                    in: size,
                    excludedRects: excludedRects,
                    dotEdgeInset: touchPointEdgeInset
                )
                context.fill(Path(dotPath), with: .color(dotColor))
            }
            .allowsHitTesting(false)
        }
    }
}
