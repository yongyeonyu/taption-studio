import CoreGraphics
import Foundation
import QuartzCore
import TaptionCoreEngine

nonisolated enum TimelineTrackpadHistoryAction: Equatable {
    case undo
    case redo
}

nonisolated enum TimelineTrackpadMultiFingerTapResolution: Equatable {
    case none
    case scheduleUndo
    case redo
    case alignNearestSubtitleBoundary
}

nonisolated enum TimelineTrackpadTwoFingerGestureDecision: Equatable {
    case pending
    case slice
    case pinch
}

nonisolated struct TimelineTrackpadTwoFingerDecisionTrace: Equatable {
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

nonisolated enum TimelineTrackpadPresentationTapDecision: Equatable {
    case notATap
    case doubleTapCandidateOnly
    case tapAction
}

nonisolated struct TimelineTrackpadTapTiming: Equatable {
    let secondsSincePreviousTap: TimeInterval?
    let secondsSinceScrubEnded: TimeInterval?
    let decisionWindow: TimeInterval

    static let notObserved = TimelineTrackpadTapTiming(
        secondsSincePreviousTap: nil,
        secondsSinceScrubEnded: nil,
        decisionWindow: TouchWidgetTrackpadTapPolicy.doubleTapInterval
    )
}

nonisolated enum TimelineTrackpadSingleFingerGestureDecision: Equatable {
    case pending
    case playheadDrag
    case pan
}

nonisolated enum PlayheadHandleDragIntentDecision: Equatable {
    case pending
    case playheadDrag
    case slice
}

/// Mutable wall-clock suppression remains in the app. Every deterministic
/// gesture decision it gates is owned by `TaptionCoreEngine` below.
enum TimelineTrackpadGestureSuppression {
    static let historyTapSuppressionDuration: TimeInterval = 0.45
    private static var historyTapSuppressedUntil: CFTimeInterval = 0

    static func suppressHistoryForCurrentPinchSession(
        currentTime: CFTimeInterval = CACurrentMediaTime(),
        duration: TimeInterval = historyTapSuppressionDuration
    ) {
        suppressHistoryTap(currentTime: currentTime, duration: duration)
    }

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

/// Source-compatible app seam. UIKit and app state keep these names while all
/// deterministic touch-widget policy runs in the Core Engine library.
nonisolated enum TimelineTrackpadGesturePolicy {
    static let singleFingerPlayheadHoldDelay =
        TouchWidgetTrackpadGesturePolicy.singleFingerHoldDelay
    static let singleFingerPanTranslationThreshold =
        TouchWidgetTrackpadGesturePolicy.singleFingerPanTranslationThreshold
    static let singleFingerContinuationPanTranslationThreshold =
        TouchWidgetTrackpadGesturePolicy.singleFingerContinuationPanTranslationThreshold
    static let twoFingerPinchScaleThreshold =
        TouchWidgetTrackpadGesturePolicy.twoFingerPinchScaleThreshold
    static let twoFingerPinchDistanceThreshold =
        TouchWidgetTrackpadGesturePolicy.twoFingerPinchDistanceThreshold
    static let twoFingerPinchDominanceRatio =
        TouchWidgetTrackpadGesturePolicy.twoFingerPinchDominanceRatio
    static let twoFingerSliceTranslationThreshold =
        TouchWidgetTrackpadGesturePolicy.twoFingerSliceTranslationThreshold
    static let twoFingerSliceVerticalDominanceRatio =
        TouchWidgetTrackpadGesturePolicy.twoFingerSliceVerticalDominanceRatio
    static let twoFingerSliceMaximumScaleDelta =
        TouchWidgetTrackpadGesturePolicy.twoFingerSliceMaximumScaleDelta
    static let twoFingerTapMaximumDuration =
        TouchWidgetTrackpadTapPolicy.twoFingerTapMaximumDuration
    static let twoFingerTapMaximumCentroidTravel =
        TouchWidgetTrackpadTapPolicy.twoFingerTapMaximumCentroidTravel
    static let twoFingerTapMaximumDistanceDelta =
        TouchWidgetTrackpadTapPolicy.twoFingerTapMaximumDistanceDelta
    static let postMultiTouchDoubleTapSuppressionWindow =
        TouchWidgetTrackpadGesturePolicy.postMultiTouchDoubleTapSuppressionWindow
    static let singleFingerPanHighVelocityThreshold =
        TouchWidgetTrackpadGesturePolicy.singleFingerPanHighVelocityThreshold
    static let singleFingerPlayheadHoldDeadZone =
        TouchWidgetTrackpadGesturePolicy.singleFingerHoldDeadZone
    static let playheadHandleAxisTranslationThreshold =
        TouchWidgetTrackpadGesturePolicy.playheadHandleAxisTranslationThreshold
    static let playheadHandleAxisDominanceRatio =
        TouchWidgetTrackpadGesturePolicy.playheadHandleAxisDominanceRatio
    static let playheadAxisArbitrationThreshold = playheadHandleAxisTranslationThreshold
    static let playheadAxisDominanceRatio = playheadHandleAxisDominanceRatio
    static let doubleTapInterval = TouchWidgetTrackpadTapPolicy.doubleTapInterval
    static let doubleTapMaximumDistance =
        TouchWidgetTrackpadTapPolicy.doubleTapMaximumDistance
    static let presentationTapDecisionInterval =
        TouchWidgetTrackpadGesturePolicy.presentationTapDecisionInterval
    static let presentationTapMaximumContactDuration =
        TouchWidgetTrackpadGesturePolicy.presentationTapMaximumContactDuration
    static let presentationTapPostScrubCancelGrace =
        TouchWidgetTrackpadGesturePolicy.presentationTapPostScrubCancelGrace
    static let singleFingerTapMaximumTravel =
        TouchWidgetTrackpadGesturePolicy.singleFingerTapMaximumTravel
    static let trackpadFocusCommandMinimumFrameDelta =
        TouchWidgetTrackpadGesturePolicy.trackpadFocusCommandMinimumFrameDelta

    static func recognizesTapWhilePlayheadMovementForced(
        forcesPlayheadMovementMode: Bool,
        presentationClaimsTaps: Bool,
        travelDistanceSquared: CGFloat,
        maximumTravel: CGFloat = Self.singleFingerTapMaximumTravel
    ) -> Bool {
        TouchWidgetTrackpadGesturePolicy.recognizesTapWhileMovementForced(
            forcesMovementMode: forcesPlayheadMovementMode,
            presentationClaimsTaps: presentationClaimsTaps,
            travelDistanceSquared: travelDistanceSquared,
            maximumTravel: maximumTravel
        )
    }

    static func oneFingerTapDecisionInterval(
        presentationClaimsTaps: Bool,
        presentationInterval: TimeInterval = Self.presentationTapDecisionInterval,
        shippedInterval: TimeInterval = Self.doubleTapInterval
    ) -> TimeInterval {
        TouchWidgetTrackpadGesturePolicy.oneFingerTapDecisionInterval(
            presentationClaimsTaps: presentationClaimsTaps,
            presentationInterval: presentationInterval,
            standardInterval: shippedInterval
        )
    }

    static func presentationTapDecision(
        presentationClaimsTaps: Bool,
        contactDuration: TimeInterval,
        secondsSinceScrubEnded: TimeInterval?,
        maximumContactDuration: TimeInterval = Self.presentationTapMaximumContactDuration,
        postScrubCancelGrace: TimeInterval = Self.presentationTapPostScrubCancelGrace
    ) -> TimelineTrackpadPresentationTapDecision {
        switch TouchWidgetTrackpadGesturePolicy.presentationTapDecision(
            presentationClaimsTaps: presentationClaimsTaps,
            contactDuration: contactDuration,
            secondsSinceScrubEnded: secondsSinceScrubEnded,
            maximumContactDuration: maximumContactDuration,
            postScrubCancelGrace: postScrubCancelGrace
        ) {
        case .notATap: return .notATap
        case .doubleTapCandidateOnly: return .doubleTapCandidateOnly
        case .tapAction: return .tapAction
        }
    }

    static func completesSingleFingerDoubleTapAction(
        recognizesTap: Bool,
        didEngageShuttle: Bool
    ) -> Bool {
        TouchWidgetTrackpadTapPolicy.completesSingleFingerDoubleTapAction(
            recognizesTap: recognizesTap,
            didEngageShuttle: didEngageShuttle
        )
    }

    static func shouldBeginLongPressSlowSearch(
        elapsedTime: TimeInterval,
        travelDistanceSquared: CGFloat
    ) -> Bool {
        TouchWidgetTrackpadLongPressPolicy.shouldBeginSlowSearch(
            elapsedTime: elapsedTime,
            travelDistanceSquared: travelDistanceSquared
        )
    }

    static func historyAction(
        forTapTouchCount touchCount: Int
    ) -> TimelineTrackpadHistoryAction? {
        switch TouchWidgetTrackpadTapPolicy.historyAction(
            forTapTouchCount: touchCount
        ) {
        case .undo: return .undo
        case .redo: return .redo
        case nil: return nil
        }
    }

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
        case .none: return .none
        case .scheduleUndo: return .scheduleUndo
        case .redo: return .redo
        case .alignNearestSubtitleBoundary: return .alignNearestSubtitleBoundary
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
        TouchWidgetTrackpadGesturePolicy.shouldConsumeTouchForEditingDismiss(
            isSubtitleEditorTextFocused: isSubtitleEditorTextFocused,
            isTimelineSubtitleTextFocused: isTimelineSubtitleTextFocused,
            hasEditingSubtitleEditorID: editingSubtitleEditorID != nil,
            hasEditingTimelineSubtitleID: editingTimelineSubtitleID != nil
        )
    }

    static func shouldConsumeVideoWidgetTouchForSubtitleEditorDismiss(
        isSubtitleEditorTextFocused: Bool,
        editingSubtitleEditorID: UUID?,
        isTimelineSubtitleTextFocused: Bool = false,
        editingTimelineSubtitleID: UUID? = nil
    ) -> Bool {
        shouldConsumeTouchForEditingDismiss(
            isSubtitleEditorTextFocused: isSubtitleEditorTextFocused,
            isTimelineSubtitleTextFocused: isTimelineSubtitleTextFocused,
            editingSubtitleEditorID: editingSubtitleEditorID,
            editingTimelineSubtitleID: editingTimelineSubtitleID
        )
    }

    static func shouldRouteTwoFingerSliceCallbacks(
        isEditingSubtitle: Bool
    ) -> Bool {
        TouchWidgetTrackpadGesturePolicy.shouldRouteTwoFingerSliceCallbacks(
            isEditingSubtitle: isEditingSubtitle
        )
    }

    static func shouldWriteViewportForTrackpadFocusFrame(
        lastNotifiedFrame: Int?,
        targetFrame: Int,
        finished: Bool
    ) -> Bool {
        TouchWidgetTrackpadGesturePolicy.shouldWriteViewportForFocusFrame(
            lastNotifiedFrame: lastNotifiedFrame,
            targetFrame: targetFrame,
            finished: finished
        )
    }

    static func shouldPersistViewportStateForTrackpadFocusFrame(
        finished: Bool
    ) -> Bool {
        TouchWidgetTrackpadGesturePolicy.shouldPersistViewportStateForFocusFrame(
            finished: finished
        )
    }

    static func isFullSurfaceVisualActive(finished: Bool) -> Bool {
        TouchWidgetTrackpadGesturePolicy.isFullSurfaceVisualActive(
            finished: finished
        )
    }

    static func shouldNotifyCommandForTrackpadFocusFrame(
        lastNotifiedFrame: Int?,
        targetFrame: Int,
        finished: Bool,
        minimumFrameDelta: Int = Self.trackpadFocusCommandMinimumFrameDelta
    ) -> Bool {
        TouchWidgetTrackpadGesturePolicy.shouldNotifyCommandForFocusFrame(
            lastNotifiedFrame: lastNotifiedFrame,
            targetFrame: targetFrame,
            finished: finished,
            minimumFrameDelta: minimumFrameDelta
        )
    }

    static func singleFingerDecisionPoint(
        startPoint: CGPoint,
        actualPoint: CGPoint,
        coalescedPoints: [CGPoint]
    ) -> CGPoint {
        TouchWidgetTrackpadGesturePolicy.singleFingerDecisionPoint(
            startPoint: startPoint,
            actualPoint: actualPoint,
            coalescedPoints: coalescedPoints
        )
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
        switch TouchWidgetTrackpadGesturePolicy.singleFingerDecision(
            startPoint: startPoint,
            currentPoint: currentPoint,
            elapsedTime: elapsedTime,
            holdDelay: playheadHoldDelay,
            panTranslationThreshold: panTranslationThreshold,
            highVelocityThreshold: highVelocityThreshold,
            holdDeadZone: holdDeadZone
        ) {
        case .pending: .pending
        case .preciseSearch: .playheadDrag
        case .pan: .pan
        }
    }

    static func singleFingerContinuationDecision(
        startPoint: CGPoint,
        currentPoint: CGPoint,
        panTranslationThreshold: CGFloat = Self.singleFingerContinuationPanTranslationThreshold
    ) -> TimelineTrackpadSingleFingerGestureDecision {
        switch TouchWidgetTrackpadGesturePolicy.singleFingerContinuationDecision(
            startPoint: startPoint,
            currentPoint: currentPoint,
            panTranslationThreshold: panTranslationThreshold
        ) {
        case .pending: .pending
        case .preciseSearch: .playheadDrag
        case .pan: .pan
        }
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
        switch TouchWidgetTrackpadGesturePolicy.twoFingerDecision(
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
        ) {
        case .pending: return .pending
        case .slice: return .slice
        case .pinch: return .pinch
        }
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
        let trace = TouchWidgetTrackpadGesturePolicy.twoFingerDecisionTrace(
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
        )
        let decision: TimelineTrackpadTwoFingerGestureDecision
        switch trace.decision {
        case .pending: decision = .pending
        case .slice: decision = .slice
        case .pinch: decision = .pinch
        }
        return TimelineTrackpadTwoFingerDecisionTrace(
            decision: decision,
            translationX: trace.translationX,
            translationY: trace.translationY,
            distanceDelta: trace.distanceDelta,
            scaleDelta: trace.scaleDelta,
            sliceTranslationMet: trace.sliceTranslationMet,
            sliceAxisDominanceMet: trace.sliceAxisDominanceMet,
            sliceDistanceDominanceMet: trace.sliceDistanceDominanceMet,
            sliceScaleStabilityMet: trace.sliceScaleStabilityMet,
            pinchScaleMet: trace.pinchScaleMet,
            pinchDistanceMet: trace.pinchDistanceMet,
            pinchCentroidDominanceMet: trace.pinchCentroidDominanceMet,
            pinchVerticalDominanceMet: trace.pinchVerticalDominanceMet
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
        TouchWidgetTrackpadGesturePolicy.panTranslationWhenPromotingFromPending(
            pendingTranslationX: pendingTranslationX,
            panTranslationThreshold: panTranslationThreshold
        )
    }

    static func twoFingerSliceVisualOffsetY(
        startCentroid: CGPoint,
        currentCentroid: CGPoint
    ) -> CGFloat {
        TouchWidgetTrackpadGesturePolicy.twoFingerSliceVisualOffsetY(
            startCentroid: startCentroid,
            currentCentroid: currentCentroid,
            maximumOffset: SubtitleSegmentSliceGesture.playheadSliceDeleteThreshold * 1.25
        )
    }

    static func playheadHandleDragIntent(
        translation: CGSize,
        axisTranslationThreshold: CGFloat = Self.playheadHandleAxisTranslationThreshold,
        axisDominanceRatio: CGFloat = Self.playheadHandleAxisDominanceRatio
    ) -> PlayheadHandleDragIntentDecision {
        switch TouchWidgetTrackpadGesturePolicy.playheadHandleDragIntent(
            translation: translation,
            axisTranslationThreshold: axisTranslationThreshold,
            axisDominanceRatio: axisDominanceRatio
        ) {
        case .pending: .pending
        case .preciseSearch: .playheadDrag
        case .slice: .slice
        }
    }

    static func allowsDoubleTap(
        currentTime: CFTimeInterval,
        lastMultiTouchInteractionTime: CFTimeInterval?,
        suppressionWindow: TimeInterval = Self.postMultiTouchDoubleTapSuppressionWindow
    ) -> Bool {
        TouchWidgetTrackpadGesturePolicy.allowsDoubleTap(
            currentTime: currentTime,
            lastMultiTouchInteractionTime: lastMultiTouchInteractionTime,
            suppressionWindow: suppressionWindow
        )
    }
}

struct PlayheadDragFrameJitterFilter: Equatable, Sendable {
    private var smoother = SubtitleDragFrameSmoother(
        jitterFrames: 1,
        reverseConfirmations: 2
    )

    static func immediateResponse() -> PlayheadDragFrameJitterFilter {
        PlayheadDragFrameJitterFilter(smoother: .immediateResponse())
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
