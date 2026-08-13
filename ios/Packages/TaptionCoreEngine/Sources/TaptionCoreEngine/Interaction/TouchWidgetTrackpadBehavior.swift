import CoreGraphics
import Foundation

/// UI-free behavior owned by the timeline touch widget package boundary.
///
/// UIKit still owns touch collection and SwiftUI still owns presentation, but
/// the meaning of a completed gesture lives here so every app surface uses the
/// same deterministic answer.
public enum TouchWidgetTrackpadHistoryAction: Equatable, Sendable {
    case undo
    case redo
}

public enum TouchWidgetTrackpadMultiFingerTapResolution: Equatable, Sendable {
    case none
    case scheduleUndo
    case redo
    case alignNearestSubtitleBoundary
}

public enum TouchWidgetTrackpadTapPolicy {
    public static let doubleTapInterval: TimeInterval = 0.35
    public static let doubleTapMaximumDistance: CGFloat = 24
    public static let twoFingerTapMaximumDuration: TimeInterval = 0.30
    public static let twoFingerTapMaximumCentroidTravel: CGFloat = 10
    public static let twoFingerTapMaximumDistanceDelta: CGFloat = 8

    /// A simple completed one-finger double tap owns the transport `I`
    /// alignment. A cancelled gesture or a held double-tap shuttle owns no tap
    /// action.
    public static func completesSingleFingerDoubleTapAction(
        recognizesTap: Bool,
        didEngageShuttle: Bool
    ) -> Bool {
        recognizesTap && !didEngageShuttle
    }

    public static func historyAction(
        forTapTouchCount touchCount: Int
    ) -> TouchWidgetTrackpadHistoryAction? {
        switch touchCount {
        case 2: .undo
        case 3: .redo
        default: nil
        }
    }

    /// A two-finger single tap stays undo after the discrimination window. A
    /// nearby second two-finger tap consumes that pending undo and runs the
    /// subtitle-boundary command; marker creation is intentionally absent.
    public static func multiFingerTapResolution(
        touchCount: Int,
        isSecondNearbyTwoFingerTap: Bool,
        allowsBoundaryAlignment: Bool = true
    ) -> TouchWidgetTrackpadMultiFingerTapResolution {
        switch touchCount {
        case 2:
            isSecondNearbyTwoFingerTap && allowsBoundaryAlignment
                ? .alignNearestSubtitleBoundary
                : .scheduleUndo
        case 3:
            .redo
        default:
            .none
        }
    }

    public static func isTwoFingerTap(
        startCentroid: CGPoint,
        currentCentroid: CGPoint,
        startDistance: CGFloat,
        currentDistance: CGFloat,
        elapsedTime: TimeInterval,
        maximumDuration: TimeInterval = Self.twoFingerTapMaximumDuration,
        maximumCentroidTravel: CGFloat = Self.twoFingerTapMaximumCentroidTravel,
        maximumDistanceDelta: CGFloat = Self.twoFingerTapMaximumDistanceDelta
    ) -> Bool {
        guard elapsedTime <= maximumDuration else { return false }
        let dx = startCentroid.x - currentCentroid.x
        let dy = startCentroid.y - currentCentroid.y
        guard dx * dx + dy * dy
                <= maximumCentroidTravel * maximumCentroidTravel else {
            return false
        }
        return abs(currentDistance - startDistance) <= maximumDistanceDelta
    }

    public static func isDoubleTwoFingerTap(
        currentTime: TimeInterval,
        lastTapTime: TimeInterval,
        currentCentroid: CGPoint,
        lastTapCentroid: CGPoint,
        maximumInterval: TimeInterval = Self.doubleTapInterval,
        maximumDistance: CGFloat = Self.doubleTapMaximumDistance
    ) -> Bool {
        guard lastTapTime > 0,
              currentTime >= lastTapTime,
              currentTime - lastTapTime <= maximumInterval else {
            return false
        }
        let dx = currentCentroid.x - lastTapCentroid.x
        let dy = currentCentroid.y - lastTapCentroid.y
        return dx * dx + dy * dy <= maximumDistance * maximumDistance
    }
}

/// A stationary one-finger hold owns the touch widget's shuttle. A simple
/// double tap remains the discrete transport `I` command, so the two actions
/// no longer arbitrate the same second tap.
public enum TouchWidgetTrackpadLongPressPolicy {
    public static let shuttleActivationDuration: TimeInterval = 0.18
    public static let maximumStationaryTravel: CGFloat = 12

    public static func shouldBeginShuttle(
        elapsedTime: TimeInterval,
        travelDistanceSquared: CGFloat,
        activationDuration: TimeInterval = Self.shuttleActivationDuration,
        maximumStationaryTravel: CGFloat = Self.maximumStationaryTravel
    ) -> Bool {
        guard elapsedTime.isFinite,
              travelDistanceSquared.isFinite,
              elapsedTime >= activationDuration else {
            return false
        }
        return travelDistanceSquared
            <= maximumStationaryTravel * maximumStationaryTravel
    }
}

/// A fast pinch-in release is a discrete fit-to-screen command. Ordinary
/// pinches remain continuous zoom and pinch-out can never trigger a fit.
public enum TouchWidgetTrackpadPinchPolicy {
    public static let minimumFitContraction = 0.16
    public static let maximumFitDuration: TimeInterval = 0.28
    public static let minimumFitContractionRate = 0.80

    public static func shouldFitToView(
        finalMagnification: Double,
        duration: TimeInterval,
        minimumContraction: Double = Self.minimumFitContraction,
        maximumDuration: TimeInterval = Self.maximumFitDuration,
        minimumContractionRate: Double = Self.minimumFitContractionRate
    ) -> Bool {
        guard finalMagnification.isFinite,
              duration.isFinite,
              duration > 0,
              duration <= maximumDuration,
              finalMagnification < 1 else {
            return false
        }
        let contraction = 1 - finalMagnification
        return contraction >= minimumContraction
            && contraction / duration >= minimumContractionRate
    }
}

public struct TouchWidgetSegmentBoundaryCrossing: OptionSet, Sendable {
    public let rawValue: UInt8

    public init(rawValue: UInt8) {
        self.rawValue = rawValue
    }

    public static let subtitle = Self(rawValue: 1 << 0)
    public static let clip = Self(rawValue: 1 << 1)
}

/// Sorted, deduplicated frame indexes used by the input-frame haptic path.
/// Building is outside a gesture; each 240 Hz sample performs at most two
/// binary searches and allocates nothing.
public struct TouchWidgetSegmentBoundaryIndex: Equatable, Sendable {
    public let subtitleFrames: [Int]
    public let clipFrames: [Int]

    public init(subtitleFrames: [Int], clipFrames: [Int]) {
        self.subtitleFrames = Self.normalized(subtitleFrames)
        self.clipFrames = Self.normalized(clipFrames)
    }

    public func crossings(
        fromFrame: Int,
        toFrame: Int
    ) -> TouchWidgetSegmentBoundaryCrossing {
        guard fromFrame != toFrame else { return [] }
        var result: TouchWidgetSegmentBoundaryCrossing = []
        if Self.crossesFrame(in: subtitleFrames, fromFrame: fromFrame, toFrame: toFrame) {
            result.insert(.subtitle)
        }
        if Self.crossesFrame(in: clipFrames, fromFrame: fromFrame, toFrame: toFrame) {
            result.insert(.clip)
        }
        return result
    }

    private static func normalized(_ frames: [Int]) -> [Int] {
        guard !frames.isEmpty else { return [] }
        var result: [Int] = []
        result.reserveCapacity(frames.count)
        for frame in frames.sorted() where result.last != frame {
            result.append(frame)
        }
        return result
    }

    private static func crossesFrame(
        in frames: [Int],
        fromFrame: Int,
        toFrame: Int
    ) -> Bool {
        guard !frames.isEmpty else { return false }
        if toFrame > fromFrame {
            // Forward travel owns (from, to]: do not repeat a detent at the
            // starting frame, but include a boundary reached on this sample.
            let index = upperBound(in: frames, value: fromFrame)
            return index < frames.count && frames[index] <= toFrame
        }
        // Reverse travel owns [to, from), the exact directional mirror. The
        // previous direction-independent (lower, upper] interval omitted the
        // destination and could tick again for a boundary being left behind.
        let index = lowerBound(in: frames, value: toFrame)
        return index < frames.count && frames[index] < fromFrame
    }

    /// First index whose value is greater than or equal to `value`.
    private static func lowerBound(in frames: [Int], value: Int) -> Int {
        var low = 0
        var high = frames.count
        while low < high {
            let middle = (low + high) >> 1
            if frames[middle] < value {
                low = middle + 1
            } else {
                high = middle
            }
        }
        return low
    }

    /// First index whose value is strictly greater than `value`.
    private static func upperBound(in frames: [Int], value: Int) -> Int {
        var low = 0
        var high = frames.count
        while low < high {
            let middle = (low + high) >> 1
            if frames[middle] <= value {
                low = middle + 1
            } else {
                high = middle
            }
        }
        return low
    }
}

public enum TouchWidgetTrackpadPanPolicy {
    public static let fitToViewNavigationSensitivityMultiplier: CGFloat = 1.5

    public static func navigationSensitivityMultiplier(isFitToView: Bool) -> CGFloat {
        isFitToView ? fitToViewNavigationSensitivityMultiplier : 1
    }

    public static func viewportTranslation(
        forTouchTranslation translationX: CGFloat,
        isInverted: Bool = false
    ) -> CGFloat {
        let naturalTranslation = -translationX
        return isInverted ? -naturalTranslation : naturalTranslation
    }

    public static func logicalTranslation(
        forTouchTranslation translationX: CGFloat,
        touchWidth: CGFloat,
        viewportWidth: CGFloat
    ) -> CGFloat {
        translationX * viewportScale(
            touchWidth: touchWidth,
            viewportWidth: viewportWidth
        )
    }

    public static func viewportDelta(
        forTouchTranslation translationX: CGFloat,
        touchWidth: CGFloat,
        viewportWidth: CGFloat,
        isInverted: Bool = false
    ) -> CGFloat {
        let scaled = logicalTranslation(
            forTouchTranslation: translationX,
            touchWidth: touchWidth,
            viewportWidth: viewportWidth
        )
        return isInverted ? -scaled : scaled
    }

    public static func navigationFractionDelta(
        forTouchTranslation translationX: CGFloat,
        touchWidth: CGFloat,
        sensitivity: CGFloat
    ) -> CGFloat {
        (translationX / max(1, touchWidth)) * sensitivity
    }

    public static func detailPlayheadFrame(
        anchorFrame: Int,
        viewportTranslationX: CGFloat,
        contentWidth: CGFloat,
        totalFrames: Int,
        sensitivity: CGFloat
    ) -> Int {
        let resolvedTotalFrames = max(totalFrames, 1)
        let frameDelta = CGFloat(resolvedTotalFrames)
            * (viewportTranslationX / max(1, contentWidth))
            * sensitivity
        return max(
            0,
            min(
                resolvedTotalFrames - 1,
                anchorFrame + Int(frameDelta.rounded())
            )
        )
    }

    public static func viewportX(
        forTouchX touchX: CGFloat,
        viewportWidth: CGFloat
    ) -> CGFloat {
        max(0, min(max(0, viewportWidth), touchX))
    }

    public static func viewportX(
        forTouchX touchX: CGFloat,
        touchWidth: CGFloat,
        viewportWidth: CGFloat
    ) -> CGFloat {
        let scaledTouchX = max(0, min(max(1, touchWidth), touchX))
            * viewportScale(touchWidth: touchWidth, viewportWidth: viewportWidth)
        return viewportX(forTouchX: scaledTouchX, viewportWidth: viewportWidth)
    }

    private static func viewportScale(
        touchWidth: CGFloat,
        viewportWidth: CGFloat
    ) -> CGFloat {
        max(1, viewportWidth) / max(1, touchWidth)
    }
}

public enum TouchWidgetTrackpadShuttlePolicy {
    public static let speedSteps: [Double] = [
        1, 1.5, 2, 2.5, 3, 3.5, 4, 4.5, 5, 5.5, 6
    ]
    public static var maximumRate: Double { speedSteps.last ?? 1 }
    public static let engagementDeadZone: CGFloat =
        TouchWidgetTrackpadTapPolicy.doubleTapMaximumDistance
    public static let previousStepBandWidth: CGFloat = 16
    public static let dragRangeScale: CGFloat = 1.30
    public static let stepBandWidth: CGFloat = previousStepBandWidth * dragRangeScale
    public static var maximumRateReachTravel: CGFloat {
        engagementDeadZone
            + CGFloat(max(0, speedSteps.count - 1)) * stepBandWidth
    }
    public static let maximumFrameAdvancePerTick = 240

    public static func isEngaged(displacement: CGFloat) -> Bool {
        displacement.isFinite && abs(displacement) >= engagementDeadZone
    }

    public static func step(forDisplacement displacement: CGFloat) -> Int {
        guard isEngaged(displacement: displacement) else { return 0 }
        let travel = abs(displacement) - engagementDeadZone
        return min(Int(floor(travel / max(1, stepBandWidth))) + 1, speedSteps.count)
    }

    public static func signedStep(forDisplacement displacement: CGFloat) -> Int {
        let magnitude = step(forDisplacement: displacement)
        guard magnitude > 0 else { return 0 }
        return displacement < 0 ? -magnitude : magnitude
    }

    public static func rate(forDisplacement displacement: CGFloat) -> Double {
        let step = step(forDisplacement: displacement)
        guard step > 0 else { return 0 }
        let magnitude = speedSteps[step - 1]
        return displacement < 0 ? -magnitude : magnitude
    }

    public static func frameAdvance(
        rate: Double,
        fps: Double,
        deltaTime: TimeInterval,
        accumulator: Double
    ) -> (frames: Int, accumulator: Double) {
        guard rate.isFinite,
              rate != 0,
              fps.isFinite,
              fps > 0,
              deltaTime.isFinite,
              deltaTime > 0,
              accumulator.isFinite else {
            return (0, accumulator.isFinite ? accumulator : 0)
        }
        let total = accumulator + rate * fps * deltaTime
        let whole = total < 0 ? total.rounded(.up) : total.rounded(.down)
        let clamped = max(
            Double(-maximumFrameAdvancePerTick),
            min(Double(maximumFrameAdvancePerTick), whole)
        )
        return (Int(clamped), clamped == whole ? total - whole : 0)
    }

    public static func advancedFrame(
        currentFrame: Int,
        frameAdvance: Int,
        totalFrames: Int
    ) -> Int {
        let lastFrame = max(0, max(1, totalFrames) - 1)
        return max(0, min(lastFrame, currentFrame + frameAdvance))
    }

    public static func crossesDetent(
        previousSignedStep: Int,
        currentSignedStep: Int
    ) -> Bool {
        previousSignedStep != currentSignedStep
    }
}
