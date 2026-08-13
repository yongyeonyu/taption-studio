import CoreGraphics
import Foundation

public enum TouchWidgetTrackpadSingleFingerGestureDecision: Equatable, Sendable {
    case pending
    case preciseSearch
    case pan
}

public enum TouchWidgetTrackpadTwoFingerGestureDecision: Equatable, Sendable {
    case pending
    case slice
    case pinch
}

public struct TouchWidgetTrackpadTwoFingerDecisionTrace: Equatable, Sendable {
    public let decision: TouchWidgetTrackpadTwoFingerGestureDecision
    public let translationX: CGFloat
    public let translationY: CGFloat
    public let distanceDelta: CGFloat
    public let scaleDelta: CGFloat
    public let sliceTranslationMet: Bool
    public let sliceAxisDominanceMet: Bool
    public let sliceDistanceDominanceMet: Bool
    public let sliceScaleStabilityMet: Bool
    public let pinchScaleMet: Bool
    public let pinchDistanceMet: Bool
    public let pinchCentroidDominanceMet: Bool
    public let pinchVerticalDominanceMet: Bool

    public init(
        decision: TouchWidgetTrackpadTwoFingerGestureDecision,
        translationX: CGFloat,
        translationY: CGFloat,
        distanceDelta: CGFloat,
        scaleDelta: CGFloat,
        sliceTranslationMet: Bool,
        sliceAxisDominanceMet: Bool,
        sliceDistanceDominanceMet: Bool,
        sliceScaleStabilityMet: Bool,
        pinchScaleMet: Bool,
        pinchDistanceMet: Bool,
        pinchCentroidDominanceMet: Bool,
        pinchVerticalDominanceMet: Bool
    ) {
        self.decision = decision
        self.translationX = translationX
        self.translationY = translationY
        self.distanceDelta = distanceDelta
        self.scaleDelta = scaleDelta
        self.sliceTranslationMet = sliceTranslationMet
        self.sliceAxisDominanceMet = sliceAxisDominanceMet
        self.sliceDistanceDominanceMet = sliceDistanceDominanceMet
        self.sliceScaleStabilityMet = sliceScaleStabilityMet
        self.pinchScaleMet = pinchScaleMet
        self.pinchDistanceMet = pinchDistanceMet
        self.pinchCentroidDominanceMet = pinchCentroidDominanceMet
        self.pinchVerticalDominanceMet = pinchVerticalDominanceMet
    }
}

public enum TouchWidgetPlayheadHandleDragIntent: Equatable, Sendable {
    case pending
    case preciseSearch
    case slice
}

public enum TouchWidgetTrackpadPresentationTapDecision: Equatable, Sendable {
    case notATap
    case doubleTapCandidateOnly
    case tapAction
}

public struct TouchWidgetTrackpadTapTiming: Equatable, Sendable {
    public let secondsSincePreviousTap: TimeInterval?
    public let secondsSinceScrubEnded: TimeInterval?
    public let decisionWindow: TimeInterval

    public init(
        secondsSincePreviousTap: TimeInterval?,
        secondsSinceScrubEnded: TimeInterval?,
        decisionWindow: TimeInterval
    ) {
        self.secondsSincePreviousTap = secondsSincePreviousTap
        self.secondsSinceScrubEnded = secondsSinceScrubEnded
        self.decisionWindow = decisionWindow
    }

    public static let notObserved = TouchWidgetTrackpadTapTiming(
        secondsSincePreviousTap: nil,
        secondsSinceScrubEnded: nil,
        decisionWindow: TouchWidgetTrackpadTapPolicy.doubleTapInterval
    )
}

/// UI-free intent arbitration for the complete touch-widget surface. UIKit
/// supplies measured points; the app executes the returned decision.
public enum TouchWidgetTrackpadGesturePolicy {
    public static let singleFingerHoldDelay =
        TouchWidgetTrackpadLongPressPolicy.slowSearchActivationDuration
    public static let singleFingerPanTranslationThreshold: CGFloat = 4.5
    public static let singleFingerContinuationPanTranslationThreshold: CGFloat = 1.5
    public static let twoFingerPinchScaleThreshold: CGFloat = 0.005
    public static let twoFingerPinchDistanceThreshold: CGFloat = 2.5
    public static let twoFingerPinchDominanceRatio: CGFloat = 0.60
    public static let twoFingerSliceTranslationThreshold: CGFloat = 14
    public static let twoFingerSliceVerticalDominanceRatio: CGFloat = 1.8
    public static let twoFingerSliceMaximumScaleDelta: CGFloat = 0.06
    public static let postMultiTouchDoubleTapSuppressionWindow: TimeInterval = 0.32
    public static let singleFingerPanHighVelocityThreshold: CGFloat = 24
    public static let singleFingerHoldDeadZone: CGFloat = 12
    public static let playheadHandleAxisTranslationThreshold: CGFloat = 8
    public static let playheadHandleAxisDominanceRatio: CGFloat = 1.2
    public static let presentationTapDecisionInterval: TimeInterval = 0.60
    public static let presentationTapMaximumContactDuration: TimeInterval = 0.50
    public static let presentationTapPostScrubCancelGrace: TimeInterval = 0.75
    public static let singleFingerTapMaximumTravel: CGFloat = 6
    public static let trackpadFocusCommandMinimumFrameDelta = 2

    public static func recognizesTapWhileMovementForced(
        forcesMovementMode: Bool,
        presentationClaimsTaps: Bool,
        travelDistanceSquared: CGFloat,
        maximumTravel: CGFloat = Self.singleFingerTapMaximumTravel
    ) -> Bool {
        guard forcesMovementMode, presentationClaimsTaps else { return false }
        return travelDistanceSquared < maximumTravel * maximumTravel
    }

    public static func oneFingerTapDecisionInterval(
        presentationClaimsTaps: Bool,
        presentationInterval: TimeInterval = Self.presentationTapDecisionInterval,
        standardInterval: TimeInterval = TouchWidgetTrackpadTapPolicy.doubleTapInterval
    ) -> TimeInterval {
        presentationClaimsTaps ? presentationInterval : standardInterval
    }

    public static func presentationTapDecision(
        presentationClaimsTaps: Bool,
        contactDuration: TimeInterval,
        secondsSinceScrubEnded: TimeInterval?,
        maximumContactDuration: TimeInterval = Self.presentationTapMaximumContactDuration,
        postScrubCancelGrace: TimeInterval = Self.presentationTapPostScrubCancelGrace
    ) -> TouchWidgetTrackpadPresentationTapDecision {
        guard presentationClaimsTaps else { return .tapAction }
        guard contactDuration <= maximumContactDuration else { return .notATap }
        if let secondsSinceScrubEnded,
           secondsSinceScrubEnded >= 0,
           secondsSinceScrubEnded <= postScrubCancelGrace {
            return .doubleTapCandidateOnly
        }
        return .tapAction
    }

    public static func shouldConsumeTouchForEditingDismiss(
        isSubtitleEditorTextFocused: Bool,
        isTimelineSubtitleTextFocused: Bool,
        hasEditingSubtitleEditorID: Bool,
        hasEditingTimelineSubtitleID: Bool
    ) -> Bool {
        _ = isSubtitleEditorTextFocused
        _ = isTimelineSubtitleTextFocused
        _ = hasEditingSubtitleEditorID
        _ = hasEditingTimelineSubtitleID
        return false
    }

    public static func shouldRouteTwoFingerSliceCallbacks(
        isEditingSubtitle: Bool
    ) -> Bool {
        _ = isEditingSubtitle
        return true
    }

    public static func shouldWriteViewportForFocusFrame(
        lastNotifiedFrame: Int?,
        targetFrame: Int,
        finished: Bool
    ) -> Bool {
        finished || lastNotifiedFrame != targetFrame
    }

    public static func shouldPersistViewportStateForFocusFrame(
        finished: Bool
    ) -> Bool {
        finished
    }

    public static func isFullSurfaceVisualActive(finished: Bool) -> Bool {
        !finished
    }

    public static func shouldNotifyCommandForFocusFrame(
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

    public static func singleFingerDecisionPoint(
        startPoint: CGPoint,
        actualPoint: CGPoint,
        coalescedPoints: [CGPoint]
    ) -> CGPoint {
        var decisionPoint = actualPoint
        var farthestDistanceSquared = squaredDistance(startPoint, actualPoint)
        for point in coalescedPoints {
            let distanceSquared = squaredDistance(startPoint, point)
            guard distanceSquared > farthestDistanceSquared else { continue }
            farthestDistanceSquared = distanceSquared
            decisionPoint = point
        }
        return decisionPoint
    }

    public static func singleFingerDecision(
        startPoint: CGPoint,
        currentPoint: CGPoint,
        elapsedTime: TimeInterval,
        holdDelay: TimeInterval = Self.singleFingerHoldDelay,
        panTranslationThreshold: CGFloat = Self.singleFingerPanTranslationThreshold,
        highVelocityThreshold: CGFloat = Self.singleFingerPanHighVelocityThreshold,
        holdDeadZone: CGFloat = Self.singleFingerHoldDeadZone
    ) -> TouchWidgetTrackpadSingleFingerGestureDecision {
        let distanceSquared = squaredDistance(startPoint, currentPoint)
        if distanceSquared >= highVelocityThreshold * highVelocityThreshold {
            return .pan
        }
        if elapsedTime >= holdDelay {
            return distanceSquared < holdDeadZone * holdDeadZone ? .preciseSearch : .pan
        }
        if distanceSquared >= panTranslationThreshold * panTranslationThreshold {
            return .pan
        }
        return .pending
    }

    public static func singleFingerContinuationDecision(
        startPoint: CGPoint,
        currentPoint: CGPoint,
        panTranslationThreshold: CGFloat = Self.singleFingerContinuationPanTranslationThreshold
    ) -> TouchWidgetTrackpadSingleFingerGestureDecision {
        squaredDistance(startPoint, currentPoint)
            >= panTranslationThreshold * panTranslationThreshold ? .pan : .pending
    }

    public static func twoFingerDecision(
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
    ) -> TouchWidgetTrackpadTwoFingerGestureDecision {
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

    public static func twoFingerDecisionTrace(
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
    ) -> TouchWidgetTrackpadTwoFingerDecisionTrace {
        let safeStartDistance = max(1, startDistance)
        let safeCurrentDistance = max(1, currentDistance)
        let translationX = currentCentroid.x - startCentroid.x
        let translationY = currentCentroid.y - startCentroid.y
        let centroidDeltaSquared = translationX * translationX + translationY * translationY
        let distanceDelta = abs(safeCurrentDistance - safeStartDistance)
        let distanceDeltaSquared = distanceDelta * distanceDelta
        let scaleDelta = abs(safeCurrentDistance / safeStartDistance - 1)
        let ratio = max(0, pinchDominanceRatio)
        let sliceTranslationMet = abs(translationY) >= sliceTranslationThreshold
        let sliceAxisDominanceMet = abs(translationY) > abs(translationX) * sliceVerticalDominanceRatio
        let sliceDistanceDominanceMet = abs(translationY) > distanceDelta * sliceVerticalDominanceRatio
        let sliceScaleStabilityMet = scaleDelta <= sliceMaximumScaleDelta
        let pinchScaleMet = scaleDelta >= pinchScaleThreshold
        let pinchDistanceMet = distanceDelta >= pinchDistanceThreshold
        let pinchCentroidDominanceMet = distanceDeltaSquared >= centroidDeltaSquared * ratio * ratio
        let pinchVerticalDominanceMet = distanceDelta > abs(translationY) * 1.5
        let decision: TouchWidgetTrackpadTwoFingerGestureDecision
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
            decision = .pinch
        } else {
            decision = .pending
        }
        return TouchWidgetTrackpadTwoFingerDecisionTrace(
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

    public static func panTranslationWhenPromotingFromPending(
        pendingTranslationX: CGFloat,
        panTranslationThreshold: CGFloat = Self.singleFingerPanTranslationThreshold
    ) -> CGFloat {
        let magnitude = abs(pendingTranslationX)
        guard magnitude > panTranslationThreshold else { return 0 }
        let overflow = magnitude - panTranslationThreshold
        return pendingTranslationX.sign == .minus ? -overflow : overflow
    }

    public static func twoFingerSliceVisualOffsetY(
        startCentroid: CGPoint,
        currentCentroid: CGPoint,
        maximumOffset: CGFloat
    ) -> CGFloat {
        let dy = currentCentroid.y - startCentroid.y
        return dy < 0 ? max(-maximumOffset, dy) : min(maximumOffset, dy)
    }

    public static func playheadHandleDragIntent(
        translation: CGSize,
        axisTranslationThreshold: CGFloat = Self.playheadHandleAxisTranslationThreshold,
        axisDominanceRatio: CGFloat = Self.playheadHandleAxisDominanceRatio
    ) -> TouchWidgetPlayheadHandleDragIntent {
        let absoluteX = abs(translation.width)
        let absoluteY = abs(translation.height)
        guard max(absoluteX, absoluteY) >= axisTranslationThreshold else {
            return .pending
        }
        if absoluteY >= axisTranslationThreshold,
           absoluteY > absoluteX * axisDominanceRatio {
            return .slice
        }
        if absoluteX >= axisTranslationThreshold,
           absoluteX > absoluteY * axisDominanceRatio {
            return .preciseSearch
        }
        return .pending
    }

    public static func allowsDoubleTap(
        currentTime: TimeInterval,
        lastMultiTouchInteractionTime: TimeInterval?,
        suppressionWindow: TimeInterval = Self.postMultiTouchDoubleTapSuppressionWindow
    ) -> Bool {
        guard let lastMultiTouchInteractionTime, lastMultiTouchInteractionTime > 0 else {
            return true
        }
        return currentTime - lastMultiTouchInteractionTime > suppressionWindow
    }

    private static func squaredDistance(_ lhs: CGPoint, _ rhs: CGPoint) -> CGFloat {
        let dx = lhs.x - rhs.x
        let dy = lhs.y - rhs.y
        return dx * dx + dy * dy
    }
}
