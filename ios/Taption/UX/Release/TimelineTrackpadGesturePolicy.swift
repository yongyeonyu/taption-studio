import Foundation
import CoreGraphics
import QuartzCore
import TaptionCoreEngine

nonisolated enum TimelineTrackpadHistoryAction: Equatable, Sendable {
    case undo
    case redo
}

nonisolated enum TimelineTrackpadMultiFingerTapResolution: Equatable, Sendable {
    case none
    case scheduleUndo
    case redo
    case alignNearestSubtitleBoundary
}

/// One UX owner for touch-widget gesture classification, history shortcuts,
/// and the conflict window shared with the editor-wide recognizers.
///
/// UI surfaces only collect UIKit samples and forward the resolved action.
/// They must not independently redefine which finger count means undo/redo or
/// how a two-finger single tap coexists with the shipped double-tap `I` action.
enum TimelineTrackpadGestureSuppression {
    static let historyTapSuppressionDuration: TimeInterval = 0.45

    private static var historyTapSuppressedUntil: CFTimeInterval = 0

    static func suppressHistoryForCurrentPinchSession(
        currentTime: CFTimeInterval = CACurrentMediaTime(),
        duration: TimeInterval = historyTapSuppressionDuration
    ) {
        suppressHistoryTap(currentTime: currentTime, duration: duration)
    }

    /// The touch widget owns its multi-finger sequence from first contact while
    /// it classifies slice, pinch, history tap, or the double-tap timing action.
    /// Suppress only the duplicate window-level recognizers; the widget routes
    /// the resolved action itself.
    static func suppressHistoryForTrackpadMultiTouchSession(
        currentTime: CFTimeInterval = CACurrentMediaTime(),
        duration: TimeInterval = historyTapSuppressionDuration
    ) {
        suppressHistoryTap(currentTime: currentTime, duration: duration)
    }

    private static func suppressHistoryTap(
        currentTime: CFTimeInterval,
        duration: TimeInterval
    ) {
        historyTapSuppressedUntil = max(
            historyTapSuppressedUntil,
            currentTime + max(0, duration)
        )
    }

    static func shouldSuppressHistoryTap(
        touchCount: Int,
        currentTime: CFTimeInterval = CACurrentMediaTime()
    ) -> Bool {
        guard touchCount == 2 || touchCount == 3 else { return false }
        return currentTime < historyTapSuppressedUntil
    }

    static func resetForTesting() {
        historyTapSuppressedUntil = 0
    }
}

nonisolated enum TimelineTrackpadSingleFingerGestureDecision: Equatable {
    case pending
    case playheadDrag
    case pan
}

nonisolated enum TimelineTrackpadTwoFingerGestureDecision: Equatable, Sendable {
    case pending
    case slice
    case pinch
}

nonisolated struct TimelineTrackpadTwoFingerDecisionTrace: Equatable, Sendable {
    let decision: TimelineTrackpadTwoFingerGestureDecision
    let translationX: CGFloat
    let translationY: CGFloat
    let distanceDelta: CGFloat
    let scaleDelta: CGFloat
    let sliceTranslationMet: Bool
    let sliceAxisDominanceMet: Bool
    let sliceDistanceDominanceMet: Bool
    let sliceScaleStabilityMet: Bool
    let pinchScaleMet: Bool
    let pinchDistanceMet: Bool
    let pinchCentroidDominanceMet: Bool
    let pinchVerticalDominanceMet: Bool
}

nonisolated enum PlayheadHandleDragIntentDecision: Equatable {
    case pending
    case playheadDrag
    case slice
}

/// What a one-finger lift is worth while a presentation claims the pad's taps
/// (자막 분할 모드: 한 번 탭 = 취소, 두 번 탭 = 확인).
nonisolated enum TimelineTrackpadPresentationTapDecision: Equatable, Sendable {
    /// Held far past a tap: the contact was the handle scrub itself, so it owns
    /// no tap action and cannot arm one either.
    case notATap
    /// A real tap that may still complete 확인, but must not fire 취소 on its
    /// own — the owner has just finished adjusting the handle.
    case doubleTapCandidateOnly
    /// A real tap that fires the shipped single-tap action once the decision
    /// window closes with no second tap.
    case tapAction
}

/// What the pad measured when it decided a one-finger tap. Carried to the
/// gesture-route diagnostic so a device log can prove the window behavior
/// instead of leaving it to be inferred from row order.
nonisolated struct TimelineTrackpadTapTiming: Equatable, Sendable {
    /// Previous tap's LIFT to this tap's touch-DOWN — exactly the interval the
    /// double-tap acceptance test compares. `nil` when there was no predecessor.
    let secondsSincePreviousTap: TimeInterval?
    /// End of the last non-tap one-finger contact (a handle scrub) to this
    /// tap's touch-DOWN. `nil` when no scrub preceded it.
    let secondsSinceScrubEnded: TimeInterval?
    /// The window this tap was actually measured against.
    let decisionWindow: TimeInterval

    static let notObserved = TimelineTrackpadTapTiming(
        secondsSincePreviousTap: nil,
        secondsSinceScrubEnded: nil,
        decisionWindow: TimelineTrackpadGesturePolicy.doubleTapInterval
    )
}

nonisolated enum TimelineTrackpadGesturePolicy {
    static let singleFingerPlayheadHoldDelay =
        TouchWidgetTrackpadLongPressPolicy.shuttleActivationDuration
    static let singleFingerPanTranslationThreshold: CGFloat = 4.5
    /// Travel needed to resume motion after a finger-count change inside an
    /// already-locked sequence. Smaller than the initial threshold because the
    /// user's intent to drag is already established.
    static let singleFingerContinuationPanTranslationThreshold: CGFloat = 1.5
    static let twoFingerPinchScaleThreshold: CGFloat = 0.005
    static let twoFingerPinchDistanceThreshold: CGFloat = 2.5
    static let twoFingerPinchDominanceRatio: CGFloat = 0.60
    static let twoFingerSliceTranslationThreshold: CGFloat = 14
    static let twoFingerSliceVerticalDominanceRatio: CGFloat = 1.8
    static let twoFingerSliceMaximumScaleDelta: CGFloat = 0.06
    static let twoFingerTapMaximumDuration =
        TouchWidgetTrackpadTapPolicy.twoFingerTapMaximumDuration
    static let twoFingerTapMaximumCentroidTravel =
        TouchWidgetTrackpadTapPolicy.twoFingerTapMaximumCentroidTravel
    static let twoFingerTapMaximumDistanceDelta =
        TouchWidgetTrackpadTapPolicy.twoFingerTapMaximumDistanceDelta
    static let postMultiTouchDoubleTapSuppressionWindow: TimeInterval = 0.32
    static let singleFingerPanHighVelocityThreshold: CGFloat = 24
    static let singleFingerPlayheadHoldDeadZone: CGFloat = 12
    static let playheadHandleAxisTranslationThreshold: CGFloat = 8
    static let playheadHandleAxisDominanceRatio: CGFloat = 1.2
    static let playheadAxisArbitrationThreshold = playheadHandleAxisTranslationThreshold
    static let playheadAxisDominanceRatio = playheadHandleAxisDominanceRatio
    static let doubleTapInterval = TouchWidgetTrackpadTapPolicy.doubleTapInterval
    static let doubleTapMaximumDistance =
        TouchWidgetTrackpadTapPolicy.doubleTapMaximumDistance
    /// Tap-decision window for a presentation that claims the pad's one-finger
    /// taps (자막 분할 모드). Deliberately NOT the global `doubleTapInterval`:
    /// every other surface — I alignment, 프레임 이동, and the two-finger boundary
    /// tap — keeps 0.35 s.
    ///
    /// Owner (build 39, device): 자막 분할 모드에서 handle 드래그 → 릴리스 후 팝업이
    /// 갑자기 취소됨. In that session every cancelled dialog ended
    /// `precise_scrub … single_tap` and every confirmed one ended
    /// `double_tap`; the two taps of a working 확인 landed 112-130 ms apart,
    /// so a pair that misses 0.35 s is an ordinary human double tap, not a
    /// decision to discard the work. 취소 firing later is harmless; 확인 being
    /// eaten is not.
    static let presentationTapDecisionInterval: TimeInterval = 0.60
    /// Longest contact a presentation-claimed tap may last. The same session's
    /// cancels came from 740 ms and 1 457 ms contacts that ended within the
    /// 6 pt tap radius (a handle drag that returned near its start) — those are
    /// scrubs, not taps. Real taps measured 36-81 ms, so this keeps ~6x margin.
    static let presentationTapMaximumContactDuration: TimeInterval = 0.50
    /// A tap landing this soon after a handle scrub ended is treated as the
    /// tail of that adjustment, so an accidental brush cannot discard it. The
    /// device evidence shows exactly this shape: a 3.2 s handle drag, then a
    /// 59 ms tap 174 ms later, then 취소.
    static let presentationTapPostScrubCancelGrace: TimeInterval = 0.75
    /// Travel a one-finger lift may show and still be a tap. Already the
    /// shipped `.singleFingerPending` radius (36 = 6²); named here so the
    /// forced-mode answer below cannot drift from it.
    static let singleFingerTapMaximumTravel: CGFloat = 6
    static let trackpadFocusCommandMinimumFrameDelta = 2

    /// Whether a lift still counts as a one-finger tap when the pad locked
    /// FORCED precise-scrub mode on touch-down.
    ///
    /// Owner (build 38, device): in 자막 분할 모드 a single tap on the touch widget
    /// did not cancel. `forceTrackpadPlayheadMovementMode` is true for the whole
    /// dialog, so every finger entered `.singleFingerPlayheadDrag` at touch-DOWN
    /// and the pad's tap classifier — which only ever ran for `.pan` and
    /// `.singleFingerPending` — never armed a tap candidate. The device log for
    /// that session shows six one-finger touches inside the dialog window, all
    /// `playhead_drag`, and zero `single_tap`/`double_tap` rows.
    ///
    /// `presentationClaimsTaps` keeps this scoped to a presentation that gives
    /// the pad's taps a meaning (the split dialog's 취소/확인). The plain
    /// force-lock keeps its shipped tap-free behavior.
    static func recognizesTapWhilePlayheadMovementForced(
        forcesPlayheadMovementMode: Bool,
        presentationClaimsTaps: Bool,
        travelDistanceSquared: CGFloat,
        maximumTravel: CGFloat = Self.singleFingerTapMaximumTravel
    ) -> Bool {
        guard forcesPlayheadMovementMode, presentationClaimsTaps else { return false }
        return travelDistanceSquared < maximumTravel * maximumTravel
    }

    /// How long the pad waits before a lone one-finger tap becomes its action.
    /// The same value bounds the double-tap acceptance test, because the
    /// candidate the second tap latches expires exactly when this window closes.
    static func oneFingerTapDecisionInterval(
        presentationClaimsTaps: Bool,
        presentationInterval: TimeInterval = Self.presentationTapDecisionInterval,
        shippedInterval: TimeInterval = Self.doubleTapInterval
    ) -> TimeInterval {
        presentationClaimsTaps ? presentationInterval : shippedInterval
    }

    /// Whether a one-finger lift that already passed the tap radius may fire
    /// the presentation's single-tap action, only arm its double tap, or is no
    /// tap at all.
    ///
    /// Scoped by `presentationClaimsTaps`: with no presentation claiming the
    /// pad's taps this is the shipped answer for every caller.
    static func presentationTapDecision(
        presentationClaimsTaps: Bool,
        contactDuration: TimeInterval,
        secondsSinceScrubEnded: TimeInterval?,
        maximumContactDuration: TimeInterval = Self.presentationTapMaximumContactDuration,
        postScrubCancelGrace: TimeInterval = Self.presentationTapPostScrubCancelGrace
    ) -> TimelineTrackpadPresentationTapDecision {
        guard presentationClaimsTaps else { return .tapAction }
        guard contactDuration <= maximumContactDuration else { return .notATap }
        if let secondsSinceScrubEnded,
           secondsSinceScrubEnded >= 0,
           secondsSinceScrubEnded <= postScrubCancelGrace {
            return .doubleTapCandidateOnly
        }
        return .tapAction
    }

    /// A simple one-finger double tap runs the transport `I` timing alignment
    /// on release. A cancelled sequence or a held horizontal shuttle owns no
    /// alignment action.
    static func completesSingleFingerDoubleTapAction(
        recognizesTap: Bool,
        didEngageShuttle: Bool
    ) -> Bool {
        TouchWidgetTrackpadTapPolicy.completesSingleFingerDoubleTapAction(
            recognizesTap: recognizesTap,
            didEngageShuttle: didEngageShuttle
        )
    }

    static func shouldBeginLongPressShuttle(
        elapsedTime: TimeInterval,
        travelDistanceSquared: CGFloat
    ) -> Bool {
        TouchWidgetTrackpadLongPressPolicy.shouldBeginShuttle(
            elapsedTime: elapsedTime,
            travelDistanceSquared: travelDistanceSquared
        )
    }

    static func historyAction(forTapTouchCount touchCount: Int) -> TimelineTrackpadHistoryAction? {
        switch TouchWidgetTrackpadTapPolicy.historyAction(forTapTouchCount: touchCount) {
        case .undo: .undo
        case .redo: .redo
        case nil: nil
        }
    }

    /// Two-finger single tap waits only long enough to distinguish the
    /// two-finger double-tap boundary-alignment action. Three-finger redo has
    /// no competing gesture and is therefore immediate.
    static func multiFingerTapResolution(
        touchCount: Int,
        isSecondNearbyTwoFingerTap: Bool,
        allowsBoundaryAlignment: Bool = true
    ) -> TimelineTrackpadMultiFingerTapResolution {
        switch TouchWidgetTrackpadTapPolicy.multiFingerTapResolution(
            touchCount: touchCount,
            isSecondNearbyTwoFingerTap: isSecondNearbyTwoFingerTap,
            allowsBoundaryAlignment: allowsBoundaryAlignment
        ) {
        case .none: .none
        case .scheduleUndo: .scheduleUndo
        case .redo: .redo
        case .alignNearestSubtitleBoundary: .alignNearestSubtitleBoundary
        }
    }

    @MainActor
    static func shouldHandleWindowHistoryTap(
        forTapTouchCount touchCount: Int,
        currentTime: CFTimeInterval = CACurrentMediaTime()
    ) -> Bool {
        guard historyAction(forTapTouchCount: touchCount) != nil else {
            return false
        }
        return !TimelineTrackpadGestureSuppression.shouldSuppressHistoryTap(
            touchCount: touchCount,
            currentTime: currentTime
        )
    }

    static func shouldConsumeTouchForEditingDismiss(
        isSubtitleEditorTextFocused: Bool,
        isTimelineSubtitleTextFocused: Bool,
        editingSubtitleEditorID: UUID?,
        editingTimelineSubtitleID: UUID?
    ) -> Bool {
        // Text editing now exits only via software-keyboard hide or hardware Enter.
        false
    }

    static func shouldConsumeVideoWidgetTouchForSubtitleEditorDismiss(
        isSubtitleEditorTextFocused: Bool,
        editingSubtitleEditorID: UUID?,
        isTimelineSubtitleTextFocused: Bool = false,
        editingTimelineSubtitleID: UUID? = nil
    ) -> Bool {
        // Video-surface touches should no longer collapse text editing sessions.
        false
    }

    static func shouldRouteTwoFingerSliceCallbacks(isEditingSubtitle: Bool) -> Bool {
        // The touchpad gesture is orthogonal to text focus. Keeping the keyboard
        // visible must not remove the playhead slice affordance.
        true
    }

    static func shouldWriteViewportForTrackpadFocusFrame(
        lastNotifiedFrame: Int?,
        targetFrame: Int,
        finished: Bool
    ) -> Bool {
        finished || lastNotifiedFrame != targetFrame
    }

    /// IMPORTANT!! This decides only when to persist the settled viewport; it
    /// does not gate visible movement. Every distinct input frame is still
    /// delivered through `onTrackpadFocusFrameChanged`, which drives the
    /// functional full-surface preview path. Persisting the same frame here too
    /// would create a second SwiftUI invalidation per input. One persistence
    /// write on release preserves exact state without making presentation
    /// release-only.
    static func shouldPersistViewportStateForTrackpadFocusFrame(
        finished: Bool
    ) -> Bool {
        finished
    }

    /// IMPORTANT!! An ordinary one-finger trackpad pan is a live playhead
    /// navigation even though it is not the playhead-handle recognizer's
    /// explicit movement mode. Keep the retained full-surface host armed for
    /// the complete open gesture and clear it only after the exact release
    /// frame has been dispatched.
    static func isFullSurfaceVisualActive(finished: Bool) -> Bool {
        !finished
    }

    static func shouldNotifyCommandForTrackpadFocusFrame(
        lastNotifiedFrame: Int?,
        targetFrame: Int,
        finished: Bool,
        minimumFrameDelta: Int = Self.trackpadFocusCommandMinimumFrameDelta
    ) -> Bool {
        _ = minimumFrameDelta
        guard !finished else { return true }
        guard let lastNotifiedFrame else { return true }
        return targetFrame != lastNotifiedFrame
    }

    /// The sample the single-finger intent decision should read.
    ///
    /// Owner 2026-07-25 (`gesture_intent_lock_ms` p95 44.4): touch events are
    /// delivered at the display cadence, but the digitizer measures at 240 Hz and
    /// hands the intermediate samples over as coalesced touches. Reading only the
    /// last actual location throws that real travel away, so a finger that
    /// physically crossed the pan threshold early in the event does not lock
    /// until the *next* event — a whole delivery interval of dead time.
    ///
    /// Only measured samples participate. Predicted touches are deliberately
    /// excluded: they are an extrapolation, and letting one decide intent could
    /// promote a resting finger (playhead hold) into a pan. Two-finger
    /// arbitration is untouched — it is chosen by touch count before this runs.
    static func singleFingerDecisionPoint(
        startPoint: CGPoint,
        actualPoint: CGPoint,
        coalescedPoints: [CGPoint]
    ) -> CGPoint {
        var decisionPoint = actualPoint
        var farthestDistanceSquared = startPoint.squaredDistance(to: actualPoint)
        for point in coalescedPoints {
            let distanceSquared = startPoint.squaredDistance(to: point)
            guard distanceSquared > farthestDistanceSquared else { continue }
            farthestDistanceSquared = distanceSquared
            decisionPoint = point
        }
        return decisionPoint
    }

    static func singleFingerDecision(
        startPoint: CGPoint,
        currentPoint: CGPoint,
        elapsedTime: TimeInterval,
        playheadHoldDelay: TimeInterval = Self.singleFingerPlayheadHoldDelay,
        panTranslationThreshold: CGFloat = Self.singleFingerPanTranslationThreshold,
        highVelocityThreshold: CGFloat = Self.singleFingerPanHighVelocityThreshold,
        holdDeadZone: CGFloat = Self.singleFingerPlayheadHoldDeadZone
    ) -> TimelineTrackpadSingleFingerGestureDecision {
        let translationDistanceSquared = startPoint.squaredDistance(to: currentPoint)
        let highVelocityThresholdSquared = highVelocityThreshold * highVelocityThreshold
        let holdDeadZoneSquared = holdDeadZone * holdDeadZone
        let panTranslationThresholdSquared = panTranslationThreshold * panTranslationThreshold

        // High-velocity pan escape clause: if the physical gesture start has a large
        // translation distance, immediately promote to pan regardless of elapsed time.
        if translationDistanceSquared >= highVelocityThresholdSquared {
            return .pan
        }

        // Once the hold delay has elapsed, the interaction stays on the playhead-move path
        // only if the cumulative displacement during the hold period remains inside the quiet dead-zone.
        if elapsedTime >= playheadHoldDelay {
            return translationDistanceSquared < holdDeadZoneSquared ? .playheadDrag : .pan
        }

        if translationDistanceSquared >= panTranslationThresholdSquared {
            return .pan
        }

        return .pending
    }

    /// Intent resolution for a finger that is left over from an already-locked
    /// sequence — the second finger of a pinch lifted and one is still down.
    ///
    /// Owner 2026-07-25 (`touch_visual_callback_gap_max_ms` max 155): the surface
    /// resets to `singleFingerPending` when the touch count drops, which re-runs
    /// the *initial* arbitration from the finger's current position. Until it
    /// resolves, the pending branch emits no visual callback at all, so the
    /// timeline can freeze for up to `singleFingerPlayheadHoldDelay` (180 ms)
    /// while the finger is still moving. The observed 155 ms max sits inside
    /// exactly that window.
    ///
    /// Continuation therefore uses a much smaller travel threshold, and
    /// deliberately drops the elapsed-time branch: a sequence that is winding
    /// down (user lifting both fingers) must never auto-lock into a playhead
    /// move just because the remaining finger sat still. Motion resumes fast,
    /// stillness stays inert.
    static func singleFingerContinuationDecision(
        startPoint: CGPoint,
        currentPoint: CGPoint,
        panTranslationThreshold: CGFloat = Self.singleFingerContinuationPanTranslationThreshold
    ) -> TimelineTrackpadSingleFingerGestureDecision {
        let translationDistanceSquared = startPoint.squaredDistance(to: currentPoint)
        let thresholdSquared = panTranslationThreshold * panTranslationThreshold
        return translationDistanceSquared >= thresholdSquared ? .pan : .pending
    }

    static func twoFingerDecision(
        startCentroid: CGPoint,
        currentCentroid: CGPoint,
        startDistance: CGFloat,
        currentDistance: CGFloat,
        allowsSlice: Bool = true,
        pinchScaleThreshold: CGFloat = Self.twoFingerPinchScaleThreshold,
        pinchDistanceThreshold: CGFloat = Self.twoFingerPinchDistanceThreshold,
        pinchDominanceRatio: CGFloat = Self.twoFingerPinchDominanceRatio,
        sliceTranslationThreshold: CGFloat = Self.twoFingerSliceTranslationThreshold,
        sliceVerticalDominanceRatio: CGFloat = Self.twoFingerSliceVerticalDominanceRatio,
        sliceMaximumScaleDelta: CGFloat = Self.twoFingerSliceMaximumScaleDelta
    ) -> TimelineTrackpadTwoFingerGestureDecision {
        twoFingerDecisionTrace(
            startCentroid: startCentroid,
            currentCentroid: currentCentroid,
            startDistance: startDistance,
            currentDistance: currentDistance,
            allowsSlice: allowsSlice,
            pinchScaleThreshold: pinchScaleThreshold,
            pinchDistanceThreshold: pinchDistanceThreshold,
            pinchDominanceRatio: pinchDominanceRatio,
            sliceTranslationThreshold: sliceTranslationThreshold,
            sliceVerticalDominanceRatio: sliceVerticalDominanceRatio,
            sliceMaximumScaleDelta: sliceMaximumScaleDelta
        ).decision
    }

    static func twoFingerDecisionTrace(
        startCentroid: CGPoint,
        currentCentroid: CGPoint,
        startDistance: CGFloat,
        currentDistance: CGFloat,
        allowsSlice: Bool = true,
        pinchScaleThreshold: CGFloat = Self.twoFingerPinchScaleThreshold,
        pinchDistanceThreshold: CGFloat = Self.twoFingerPinchDistanceThreshold,
        pinchDominanceRatio: CGFloat = Self.twoFingerPinchDominanceRatio,
        sliceTranslationThreshold: CGFloat = Self.twoFingerSliceTranslationThreshold,
        sliceVerticalDominanceRatio: CGFloat = Self.twoFingerSliceVerticalDominanceRatio,
        sliceMaximumScaleDelta: CGFloat = Self.twoFingerSliceMaximumScaleDelta
    ) -> TimelineTrackpadTwoFingerDecisionTrace {
        let safeStartDistance = max(1, startDistance)
        let safeCurrentDistance = max(1, currentDistance)
        let translationX = currentCentroid.x - startCentroid.x
        let translationY = currentCentroid.y - startCentroid.y
        let centroidDeltaSquared = translationX * translationX + translationY * translationY
        let distanceDelta = abs(safeCurrentDistance - safeStartDistance)
        let distanceDeltaSquared = distanceDelta * distanceDelta
        let scaleDelta = abs(safeCurrentDistance / safeStartDistance - 1)
        let effectivePinchDominanceRatio = max(0, pinchDominanceRatio)
        let pinchDominanceRatioSquared = effectivePinchDominanceRatio * effectivePinchDominanceRatio
        let sliceTranslationMet = abs(translationY) >= sliceTranslationThreshold
        let sliceAxisDominanceMet = abs(translationY) > abs(translationX) * sliceVerticalDominanceRatio
        let sliceDistanceDominanceMet = abs(translationY) > distanceDelta * sliceVerticalDominanceRatio
        let sliceScaleStabilityMet = scaleDelta <= sliceMaximumScaleDelta
        let pinchScaleMet = scaleDelta >= pinchScaleThreshold
        let pinchDistanceMet = distanceDelta >= pinchDistanceThreshold
        let pinchCentroidDominanceMet = distanceDeltaSquared >= centroidDeltaSquared * pinchDominanceRatioSquared
        let pinchVerticalDominanceMet = distanceDelta > abs(translationY) * 1.5

        // 1. Slice (Vertical Swipe): Dominant vertical translation with minimal scale/pinch change
        let decision: TimelineTrackpadTwoFingerGestureDecision
        if allowsSlice,
           sliceTranslationMet,
           sliceAxisDominanceMet,
           sliceDistanceDominanceMet,
           sliceScaleStabilityMet {
            decision = .slice
        } else if pinchScaleMet,
                  pinchDistanceMet,
                  pinchCentroidDominanceMet,
                  pinchVerticalDominanceMet {
            // 2. Pinch: dominant distance change with minimal centroid drift.
            decision = .pinch
        } else {
            decision = .pending
        }
        return TimelineTrackpadTwoFingerDecisionTrace(
            decision: decision,
            translationX: translationX,
            translationY: translationY,
            distanceDelta: distanceDelta,
            scaleDelta: scaleDelta,
            sliceTranslationMet: sliceTranslationMet,
            sliceAxisDominanceMet: sliceAxisDominanceMet,
            sliceDistanceDominanceMet: sliceDistanceDominanceMet,
            sliceScaleStabilityMet: sliceScaleStabilityMet,
            pinchScaleMet: pinchScaleMet,
            pinchDistanceMet: pinchDistanceMet,
            pinchCentroidDominanceMet: pinchCentroidDominanceMet,
            pinchVerticalDominanceMet: pinchVerticalDominanceMet
        )
    }

    static func isTwoFingerTap(
        startCentroid: CGPoint,
        currentCentroid: CGPoint,
        startDistance: CGFloat,
        currentDistance: CGFloat,
        elapsedTime: TimeInterval,
        maximumDuration: TimeInterval = Self.twoFingerTapMaximumDuration,
        maximumCentroidTravel: CGFloat = Self.twoFingerTapMaximumCentroidTravel,
        maximumDistanceDelta: CGFloat = Self.twoFingerTapMaximumDistanceDelta
    ) -> Bool {
        TouchWidgetTrackpadTapPolicy.isTwoFingerTap(
            startCentroid: startCentroid,
            currentCentroid: currentCentroid,
            startDistance: startDistance,
            currentDistance: currentDistance,
            elapsedTime: elapsedTime,
            maximumDuration: maximumDuration,
            maximumCentroidTravel: maximumCentroidTravel,
            maximumDistanceDelta: maximumDistanceDelta
        )
    }

    /// A two-finger tap is inert until a second nearby tap completes. This
    /// preserves the app-wide single-tap gesture while giving the editor an
    /// explicit shortcut for moving the nearest subtitle boundary to playhead.
    static func isDoubleTwoFingerTap(
        currentTime: CFTimeInterval,
        lastTapTime: CFTimeInterval,
        currentCentroid: CGPoint,
        lastTapCentroid: CGPoint,
        maximumInterval: TimeInterval = Self.doubleTapInterval,
        maximumDistance: CGFloat = Self.doubleTapMaximumDistance
    ) -> Bool {
        TouchWidgetTrackpadTapPolicy.isDoubleTwoFingerTap(
            currentTime: currentTime,
            lastTapTime: lastTapTime,
            currentCentroid: currentCentroid,
            lastTapCentroid: lastTapCentroid,
            maximumInterval: maximumInterval,
            maximumDistance: maximumDistance
        )
    }

    static func panTranslationWhenPromotingFromPending(
        pendingTranslationX: CGFloat,
        panTranslationThreshold: CGFloat = Self.singleFingerPanTranslationThreshold
    ) -> CGFloat {
        let magnitude = abs(pendingTranslationX)
        guard magnitude > panTranslationThreshold else { return 0 }
        let overflow = magnitude - panTranslationThreshold
        return pendingTranslationX.sign == .minus ? -overflow : overflow
    }

    static func twoFingerSliceVisualOffsetY(
        startCentroid: CGPoint,
        currentCentroid: CGPoint
    ) -> CGFloat {
        let dy = currentCentroid.y - startCentroid.y
        let maximumOffset = SubtitleSegmentSliceGesture.playheadSliceDeleteThreshold * 1.25
        if dy < 0 {
            return max(-maximumOffset, dy)
        } else {
            return min(maximumOffset, dy)
        }
    }

    static func playheadHandleDragIntent(
        translation: CGSize,
        axisTranslationThreshold: CGFloat = Self.playheadHandleAxisTranslationThreshold,
        axisDominanceRatio: CGFloat = Self.playheadHandleAxisDominanceRatio
    ) -> PlayheadHandleDragIntentDecision {
        let dx = translation.width
        let dy = translation.height
        let absoluteX = abs(dx)
        let absoluteY = abs(dy)

        guard max(absoluteX, absoluteY) >= axisTranslationThreshold else {
            return .pending
        }

        if absoluteY >= axisTranslationThreshold,
           absoluteY > absoluteX * axisDominanceRatio {
            return .slice
        }

        if absoluteX >= axisTranslationThreshold,
           absoluteX > absoluteY * axisDominanceRatio {
            return .playheadDrag
        }

        return .pending
    }

    static func allowsDoubleTap(
        currentTime: CFTimeInterval,
        lastMultiTouchInteractionTime: CFTimeInterval?,
        suppressionWindow: TimeInterval = Self.postMultiTouchDoubleTapSuppressionWindow
    ) -> Bool {
        guard let lastMultiTouchInteractionTime, lastMultiTouchInteractionTime > 0 else {
            return true
        }
        return (currentTime - lastMultiTouchInteractionTime) > suppressionWindow
    }
}

struct PlayheadDragFrameJitterFilter: Equatable, Sendable {
    private var smoother = SubtitleDragFrameSmoother(jitterFrames: 1, reverseConfirmations: 2)

    static func immediateResponse() -> PlayheadDragFrameJitterFilter {
        PlayheadDragFrameJitterFilter(
            smoother: .immediateResponse()
        )
    }

    mutating func reset(anchorFrame: Int? = nil) {
        smoother.reset(anchorFrame: anchorFrame)
    }

    mutating func filteredFrame(_ requestedFrame: Int, finished: Bool) -> Int {
        guard !finished else {
            reset()
            return requestedFrame
        }
        return smoother.filteredFrame(requestedFrame)
    }
}

private extension CGPoint {
    nonisolated func squaredDistance(to other: CGPoint) -> CGFloat {
        let dx = x - other.x
        let dy = y - other.y
        return dx * dx + dy * dy
    }
}
