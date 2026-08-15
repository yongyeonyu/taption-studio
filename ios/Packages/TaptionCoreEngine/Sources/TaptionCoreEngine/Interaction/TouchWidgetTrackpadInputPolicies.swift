import CoreGraphics
import Foundation

/// One measured UIKit sample after the app adapter has stripped UIKit types.
/// Predicted samples are intentionally excluded from this value.
public struct TouchWidgetTrackpadMeasuredTouchSample: Equatable, Sendable {
    public let timestamp: TimeInterval
    public let location: CGPoint

    public init(timestamp: TimeInterval, location: CGPoint) {
        self.timestamp = timestamp
        self.location = location
    }
}

public enum TouchWidgetTrackpadMeasuredTouchPolicy {
    public static func chronological(
        _ samples: [TouchWidgetTrackpadMeasuredTouchSample]
    ) -> [TouchWidgetTrackpadMeasuredTouchSample] {
        samples.enumerated()
            .filter { $0.element.timestamp.isFinite }
            .sorted { lhs, rhs in
                if lhs.element.timestamp == rhs.element.timestamp {
                    return lhs.offset < rhs.offset
                }
                return lhs.element.timestamp < rhs.element.timestamp
            }
            .map(\.element)
    }
}

/// Actual terminal motion measured by the app touch adapter. A release uses
/// only measured samples, so predicted presentation hints cannot change the
/// committed zoom destination.
public struct TouchWidgetTrackpadPinchReleaseMetrics: Equatable, Sendable {
    public let magnification: CGFloat
    public let cumulativeScaleTravel: CGFloat
    public let terminalScaleVelocity: CGFloat
    public let terminalDirectionIsConsistent: Bool

    public init(
        magnification: CGFloat,
        cumulativeScaleTravel: CGFloat,
        terminalScaleVelocity: CGFloat,
        terminalDirectionIsConsistent: Bool
    ) {
        self.magnification = magnification
        self.cumulativeScaleTravel = cumulativeScaleTravel
        self.terminalScaleVelocity = terminalScaleVelocity
        self.terminalDirectionIsConsistent = terminalDirectionIsConsistent
    }
}

/// Allocation-free terminal-motion accumulator used by the app's UIKit seam.
public struct TouchWidgetTrackpadPinchMotionTracker: Equatable, Sendable {
    public static let minimumMotionDelta: CGFloat = 0.005
    public static let maximumTerminalSampleAge: TimeInterval = 0.06
    private static let minimumTerminalMotionSampleCount = 3
    private static let minimumTerminalDirectionalTravel: CGFloat = 0.12

    private var lastMagnification: CGFloat = 1
    private var lastTimestamp: TimeInterval?
    private var lastMotionVelocity: CGFloat = 0
    private var lastMotionTimestamp: TimeInterval?
    private var lastMotionDirection: CGFloat?
    private var didReverseDirection = false
    private var terminalMotionSampleCount = 0
    private var terminalDirectionalTravel: CGFloat = 0
    public private(set) var cumulativeScaleTravel: CGFloat = 0

    public init() {}

    public mutating func reset(
        magnification: CGFloat = 1,
        timestamp: TimeInterval
    ) {
        lastMagnification = magnification.isFinite ? max(0.05, magnification) : 1
        lastTimestamp = timestamp.isFinite ? timestamp : nil
        lastMotionVelocity = 0
        lastMotionTimestamp = nil
        lastMotionDirection = nil
        didReverseDirection = false
        terminalMotionSampleCount = 0
        terminalDirectionalTravel = 0
        cumulativeScaleTravel = 0
    }

    public mutating func record(
        magnification: CGFloat,
        timestamp: TimeInterval
    ) {
        guard magnification.isFinite,
              timestamp.isFinite,
              let previousTimestamp = lastTimestamp,
              timestamp >= previousTimestamp else {
            return
        }
        let resolvedMagnification = max(0.05, magnification)
        let delta = resolvedMagnification - lastMagnification
        cumulativeScaleTravel += abs(delta)
        let elapsed = timestamp - previousTimestamp
        if abs(delta) >= Self.minimumMotionDelta, elapsed > 0 {
            let direction: CGFloat = delta < 0 ? -1 : 1
            if let lastMotionDirection, lastMotionDirection != direction {
                didReverseDirection = true
                terminalMotionSampleCount = 0
                terminalDirectionalTravel = 0
            }
            lastMotionDirection = direction
            terminalMotionSampleCount += 1
            terminalDirectionalTravel += abs(delta)
            lastMotionVelocity = delta / CGFloat(elapsed)
            lastMotionTimestamp = timestamp
        }
        lastMagnification = resolvedMagnification
        lastTimestamp = timestamp
    }

    public mutating func release(
        magnification: CGFloat,
        timestamp: TimeInterval
    ) -> TouchWidgetTrackpadPinchReleaseMetrics {
        guard timestamp.isFinite,
              lastTimestamp.map({ timestamp >= $0 }) ?? true else {
            return TouchWidgetTrackpadPinchReleaseMetrics(
                magnification: magnification.isFinite
                    ? max(0.05, magnification)
                    : lastMagnification,
                cumulativeScaleTravel: cumulativeScaleTravel,
                terminalScaleVelocity: 0,
                terminalDirectionIsConsistent: false
            )
        }
        record(magnification: magnification, timestamp: timestamp)
        let terminalSampleAge = lastMotionTimestamp.map { max(0, timestamp - $0) }
        let terminalVelocity = terminalSampleAge.map {
            $0 <= Self.maximumTerminalSampleAge ? lastMotionVelocity : 0
        } ?? 0
        let displacement = lastMagnification - 1
        let terminalDirectionIsConsistent =
            !didReverseDirection
            && terminalMotionSampleCount >= Self.minimumTerminalMotionSampleCount
            && terminalDirectionalTravel >= Self.minimumTerminalDirectionalTravel
            && ((displacement < 0 && terminalVelocity < 0)
                || (displacement > 0 && terminalVelocity > 0))
        return TouchWidgetTrackpadPinchReleaseMetrics(
            magnification: lastMagnification,
            cumulativeScaleTravel: cumulativeScaleTravel,
            terminalScaleVelocity: terminalVelocity,
            terminalDirectionIsConsistent: terminalDirectionIsConsistent
        )
    }
}

public enum TouchWidgetTrackpadPinchFlingDestination: Equatable, Sendable {
    case continuous
    case fitToView
}

public enum TouchWidgetTrackpadPinchFlingPolicy {
    public static let minimumCumulativeScaleTravel: CGFloat = 0.34
    public static let minimumTerminalScaleVelocity: CGFloat = 2

    public static func destination(
        for metrics: TouchWidgetTrackpadPinchReleaseMetrics,
        minimumTravel: CGFloat = Self.minimumCumulativeScaleTravel,
        minimumTerminalVelocity: CGFloat = Self.minimumTerminalScaleVelocity
    ) -> TouchWidgetTrackpadPinchFlingDestination {
        guard metrics.magnification.isFinite,
              metrics.cumulativeScaleTravel.isFinite,
              metrics.terminalScaleVelocity.isFinite,
              metrics.cumulativeScaleTravel >= minimumTravel,
              abs(metrics.magnification - 1) >= minimumTravel,
              abs(metrics.terminalScaleVelocity) >= minimumTerminalVelocity,
              metrics.terminalDirectionIsConsistent else {
            return .continuous
        }
        if metrics.magnification < 1, metrics.terminalScaleVelocity < 0 {
            return .fitToView
        }
        // Outward/zoom-in release always keeps the measured continuous scale.
        // The explicit triangle button is the only owner of that preset.
        return .continuous
    }
}

/// Chooses a presentation-only predicted point. The caller must still commit
/// the final measured location.
public enum TouchWidgetTrackpadPredictedTouchPolicy {
    public static func previewPoint(
        actual: CGPoint,
        coalesced: CGPoint?,
        predicted: CGPoint?
    ) -> CGPoint {
        predicted ?? coalesced ?? actual
    }
}
