import Foundation
import CoreGraphics

enum TimelineTrackpadSingleFingerGestureDecision: Equatable {
    case pending
    case playheadDrag
    case pan
}

enum TimelineTrackpadTwoFingerGestureDecision: Equatable {
    case pending
    case pinch
}

enum TimelineTrackpadGesturePolicy {
    static let singleFingerPlayheadHoldDelay: TimeInterval = 0.20
    static let singleFingerPanTranslationThreshold: CGFloat = 10
    static let twoFingerPinchScaleThreshold: CGFloat = 0.035
    static let twoFingerPinchDominanceRatio: CGFloat = 0.60
    static let postMultiTouchDoubleTapSuppressionWindow: TimeInterval = 0.32

    static func shouldConsumeTouchForEditingDismiss(
        isSubtitleEditorTextFocused: Bool,
        isTimelineSubtitleTextFocused: Bool,
        editingSubtitleEditorID: UUID?,
        editingTimelineSubtitleID: UUID?
    ) -> Bool {
        isSubtitleEditorTextFocused
            || isTimelineSubtitleTextFocused
            || editingSubtitleEditorID != nil
            || editingTimelineSubtitleID != nil
    }

    static func shouldConsumeVideoWidgetTouchForSubtitleEditorDismiss(
        isSubtitleEditorTextFocused: Bool,
        editingSubtitleEditorID: UUID?
    ) -> Bool {
        isSubtitleEditorTextFocused || editingSubtitleEditorID != nil
    }

    static func singleFingerDecision(
        startPoint: CGPoint,
        currentPoint: CGPoint,
        elapsedTime: TimeInterval,
        playheadHoldDelay: TimeInterval = Self.singleFingerPlayheadHoldDelay,
        panTranslationThreshold: CGFloat = Self.singleFingerPanTranslationThreshold
    ) -> TimelineTrackpadSingleFingerGestureDecision {
        let translationDistance = startPoint.distance(to: currentPoint)

        if translationDistance >= panTranslationThreshold {
            return .pan
        }

        if elapsedTime >= playheadHoldDelay {
            return .playheadDrag
        }

        return .pending
    }

    static func twoFingerDecision(
        startCentroid: CGPoint,
        currentCentroid: CGPoint,
        startDistance: CGFloat,
        currentDistance: CGFloat,
        pinchScaleThreshold: CGFloat = Self.twoFingerPinchScaleThreshold,
        pinchDominanceRatio: CGFloat = Self.twoFingerPinchDominanceRatio
    ) -> TimelineTrackpadTwoFingerGestureDecision {
        let safeStartDistance = max(1, startDistance)
        let safeCurrentDistance = max(1, currentDistance)
        let centroidDelta = hypot(currentCentroid.x - startCentroid.x, currentCentroid.y - startCentroid.y)
        let distanceDelta = abs(safeCurrentDistance - safeStartDistance)
        let scaleDelta = abs(safeCurrentDistance / safeStartDistance - 1)

        if scaleDelta >= pinchScaleThreshold,
           distanceDelta >= max(3, centroidDelta * pinchDominanceRatio) {
            return .pinch
        }

        return .pending
    }

    static func panTranslationWhenPromotingFromPending(
        pendingTranslationX: CGFloat,
        preservePendingTravel: Bool = false
    ) -> CGFloat {
        guard preservePendingTravel else { return 0 }
        return pendingTranslationX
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

private extension CGPoint {
    func distance(to other: CGPoint) -> CGFloat {
        hypot(x - other.x, y - other.y)
    }
}
