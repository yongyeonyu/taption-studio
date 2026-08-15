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

    /// A completed double tap may still perform a presentation-scoped action
    /// such as split confirmation or opening the highlighted Home item. Once
    /// its held horizontal tail engages fast search, it owns no tap action.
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

/// A stationary one-finger hold enters frame-exact slow search. Fast shuttle
/// search belongs to the held horizontal tail of a double tap.
public enum TouchWidgetTrackpadLongPressPolicy {
    public static let slowSearchActivationDuration: TimeInterval = 0.18
    public static let maximumStationaryTravel: CGFloat = 12

    public static func shouldBeginSlowSearch(
        elapsedTime: TimeInterval,
        travelDistanceSquared: CGFloat,
        activationDuration: TimeInterval = Self.slowSearchActivationDuration,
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

    /// Compatibility spelling retained for existing source clients. The
    /// threshold now admits slow search, not shuttle playback.
    @available(*, deprecated, renamed: "shouldBeginSlowSearch")
    public static func shouldBeginShuttle(
        elapsedTime: TimeInterval,
        travelDistanceSquared: CGFloat,
        activationDuration: TimeInterval = Self.slowSearchActivationDuration,
        maximumStationaryTravel: CGFloat = Self.maximumStationaryTravel
    ) -> Bool {
        shouldBeginSlowSearch(
            elapsedTime: elapsedTime,
            travelDistanceSquared: travelDistanceSquared,
            activationDuration: activationDuration,
            maximumStationaryTravel: maximumStationaryTravel
        )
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
        guard translationX.isFinite else { return 0 }
        let naturalTranslation = -translationX
        return isInverted ? -naturalTranslation : naturalTranslation
    }

    public static func logicalTranslation(
        forTouchTranslation translationX: CGFloat,
        touchWidth: CGFloat,
        viewportWidth: CGFloat
    ) -> CGFloat {
        guard translationX.isFinite else { return 0 }
        return translationX * viewportScale(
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
        guard translationX.isFinite,
              touchWidth.isFinite,
              sensitivity.isFinite else {
            return 0
        }
        return (translationX / max(1, touchWidth)) * sensitivity
    }

    public static func detailPlayheadFrame(
        anchorFrame: Int,
        viewportTranslationX: CGFloat,
        contentWidth: CGFloat,
        totalFrames: Int,
        sensitivity: CGFloat
    ) -> Int {
        let resolvedTotalFrames = max(totalFrames, 1)
        guard viewportTranslationX.isFinite,
              contentWidth.isFinite,
              sensitivity.isFinite else {
            return max(0, min(resolvedTotalFrames - 1, anchorFrame))
        }
        let frameDelta = CGFloat(resolvedTotalFrames)
            * (viewportTranslationX / max(1, contentWidth))
            * sensitivity
        guard frameDelta.isFinite,
              abs(frameDelta) < CGFloat(Int.max / 2) else {
            return max(0, min(resolvedTotalFrames - 1, anchorFrame))
        }
        let (candidate, overflow) = anchorFrame.addingReportingOverflow(
            Int(frameDelta.rounded())
        )
        guard !overflow else {
            return frameDelta < 0 ? 0 : resolvedTotalFrames - 1
        }
        return max(
            0,
            min(
                resolvedTotalFrames - 1,
                candidate
            )
        )
    }

    public static func viewportX(
        forTouchX touchX: CGFloat,
        viewportWidth: CGFloat,
        isInverted: Bool = false
    ) -> CGFloat {
        _ = isInverted
        guard touchX.isFinite, viewportWidth.isFinite else { return 0 }
        let resolvedWidth = max(0, viewportWidth)
        return max(0, min(resolvedWidth, touchX))
    }

    public static func viewportX(
        forTouchX touchX: CGFloat,
        touchWidth: CGFloat,
        viewportWidth: CGFloat,
        isInverted: Bool = false
    ) -> CGFloat {
        _ = isInverted
        guard touchX.isFinite,
              touchWidth.isFinite,
              viewportWidth.isFinite else {
            return 0
        }
        let scaledTouchX = max(0, min(max(1, touchWidth), touchX))
            * viewportScale(touchWidth: touchWidth, viewportWidth: viewportWidth)
        return viewportX(
            forTouchX: scaledTouchX,
            viewportWidth: viewportWidth
        )
    }

    private static func viewportScale(
        touchWidth: CGFloat,
        viewportWidth: CGFloat
    ) -> CGFloat {
        guard touchWidth.isFinite, viewportWidth.isFinite else { return 1 }
        return max(1, viewportWidth) / max(1, touchWidth)
    }
}

public enum TouchWidgetTrackpadShuttlePolicy {
    public static let minimumSelectableMaximumRate = 2
    public static let maximumSelectableMaximumRate = 6
    public static let defaultMaximumRate = maximumSelectableMaximumRate
    public static let speedStepCount = 11
    public static let speedSteps = speedSteps(maximumRate: Double(defaultMaximumRate))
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

    /// Eleven evenly spaced rates from x1.0 through the selected integer
    /// ceiling. Rounding to one decimal keeps the visual ruler, detents and
    /// runtime rate on the exact same values for every supported maximum.
    public static func speedSteps(maximumRate: Double) -> [Double] {
        let maximum = normalizedMaximumRate(maximumRate)
        let interval = (maximum - 1) / Double(speedStepCount - 1)
        return (0..<speedStepCount).map { index in
            ((1 + Double(index) * interval) * 10).rounded() / 10
        }
    }

    public static func normalizedMaximumRate(_ maximumRate: Double) -> Double {
        guard maximumRate.isFinite else { return Double(defaultMaximumRate) }
        let minimum = Double(minimumSelectableMaximumRate)
        let maximum = Double(maximumSelectableMaximumRate)
        guard maximumRate > minimum else { return minimum }
        guard maximumRate < maximum else { return maximum }
        return maximumRate.rounded()
    }

    public static func isEngaged(displacement: CGFloat) -> Bool {
        displacement.isFinite && abs(displacement) >= engagementDeadZone
    }

    public static func step(
        forDisplacement displacement: CGFloat,
        maximumRate: Double = Double(defaultMaximumRate)
    ) -> Int {
        guard isEngaged(displacement: displacement) else { return 0 }
        let rates = speedSteps(maximumRate: maximumRate)
        let travel = abs(displacement) - engagementDeadZone
        let rawStep = floor(travel / max(1, stepBandWidth)) + 1
        guard rawStep < CGFloat(rates.count) else {
            return rates.count
        }
        return max(1, Int(rawStep))
    }

    public static func signedStep(
        forDisplacement displacement: CGFloat,
        maximumRate: Double = Double(defaultMaximumRate)
    ) -> Int {
        let magnitude = step(
            forDisplacement: displacement,
            maximumRate: maximumRate
        )
        guard magnitude > 0 else { return 0 }
        return displacement < 0 ? -magnitude : magnitude
    }

    public static func rate(
        forDisplacement displacement: CGFloat,
        maximumRate: Double = Double(defaultMaximumRate)
    ) -> Double {
        let rates = speedSteps(maximumRate: maximumRate)
        let step = step(
            forDisplacement: displacement,
            maximumRate: maximumRate
        )
        guard step > 0 else { return 0 }
        let magnitude = rates[step - 1]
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
        let (candidate, overflow) = currentFrame.addingReportingOverflow(
            frameAdvance
        )
        if overflow {
            return frameAdvance < 0 ? 0 : lastFrame
        }
        return max(0, min(lastFrame, candidate))
    }

    public static func crossesDetent(
        previousSignedStep: Int,
        currentSignedStep: Int
    ) -> Bool {
        previousSignedStep != currentSignedStep
    }

    /// Fast search must publish visible movement in the input callback that
    /// first crosses the engagement dead zone. The display clock continues
    /// from this single exact frame; later speed-step changes do not add jumps.
    public static func immediateEngagementFrameAdvance(
        previousSignedStep: Int,
        currentSignedStep: Int
    ) -> Int {
        guard previousSignedStep == 0, currentSignedStep != 0 else { return 0 }
        return currentSignedStep < 0 ? -1 : 1
    }
}

/// Package-owned numeric policy for the held slow-search mode. Persistence of
/// the selected rate and visual labels remain in the app adapter.
public enum TouchWidgetTrackpadPreciseScrubPolicy {
    public static let rates: [CGFloat] = [
        0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1
    ]
    public static let defaultRate: CGFloat = 0.5
    public static let selectedModeSpeedMultiplier: CGFloat = 2

    public static func normalizedRate(_ rate: CGFloat) -> CGFloat {
        rates.min(by: { abs($0 - rate) < abs($1 - rate) }) ?? defaultRate
    }

    public static func pointsPerFrame(
        base: CGFloat,
        rate: CGFloat,
        speedMultiplier: CGFloat = 1
    ) -> CGFloat {
        let resolvedRate = max(rates.first ?? 0.1, min(1, rate))
        let resolvedMultiplier = speedMultiplier.isFinite
            ? max(1, speedMultiplier)
            : 1
        return base / resolvedRate / resolvedMultiplier
    }

    public static func label(for rate: CGFloat) -> String {
        String(format: "x%.1f", Double(max(rates.first ?? 0.1, min(1, rate))))
    }

    public static func cornerRadius(for rate: CGFloat, side: CGFloat) -> CGFloat {
        switch rate {
        case ..<0.35: 0
        case ..<0.65: side * 0.18
        case ..<0.95: side * 0.34
        default: side / 2
        }
    }
}

/// Numeric audio admission for fast search. AVFoundation playback and pitch
/// algorithm selection remain in the app adapter.
public enum TouchWidgetTrackpadShuttleAudioRatePolicy {
    public static let maximumAudibleRate =
        TouchWidgetTrackpadShuttlePolicy.maximumRate
    public static let supportedRateRange: ClosedRange<Double> =
        (1.0 / 32.0)...32.0

    public static func isAudible(shuttleRate: Double) -> Bool {
        shuttleRate.isFinite
            && shuttleRate > 0
            && shuttleRate <= maximumAudibleRate
            && supportedRateRange.contains(shuttleRate)
    }

    public static var audibleLadderSteps: [Double] {
        TouchWidgetTrackpadShuttlePolicy.speedSteps.filter {
            isAudible(shuttleRate: $0)
        }
    }

    public static func playerRate(forShuttleRate shuttleRate: Double) -> Float {
        guard isAudible(shuttleRate: shuttleRate) else { return 0 }
        return Float(min(shuttleRate, TouchWidgetTrackpadShuttlePolicy.maximumRate))
    }

    public static var everyAudibleStepIsInsidePitchRange: Bool {
        TouchWidgetTrackpadShuttlePolicy.speedSteps
            .filter { $0 <= maximumAudibleRate }
            .allSatisfy { isAudible(shuttleRate: $0) }
    }

    public static func effectiveRate(
        shuttleRate: Double,
        frame: Int,
        totalFrames: Int
    ) -> Double {
        guard shuttleRate.isFinite else { return 0 }
        let lastFrame = max(0, max(1, totalFrames) - 1)
        if shuttleRate > 0, frame >= lastFrame { return 0 }
        if shuttleRate < 0, frame <= 0 { return 0 }
        return isAudible(shuttleRate: shuttleRate) ? shuttleRate : 0
    }
}
