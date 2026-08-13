import CoreGraphics
import Foundation
import TaptionCoreEngine

/// Source-compatible app seam for package-owned fast-search shuttle math.
nonisolated enum TrackpadShuttleGesturePolicy {
    static let speedSteps = TouchWidgetTrackpadShuttlePolicy.speedSteps
    static var maximumRate: Double { TouchWidgetTrackpadShuttlePolicy.maximumRate }
    static let engagementDeadZone = TouchWidgetTrackpadShuttlePolicy.engagementDeadZone
    static let previousStepBandWidth =
        TouchWidgetTrackpadShuttlePolicy.previousStepBandWidth
    static let dragRangeScale = TouchWidgetTrackpadShuttlePolicy.dragRangeScale
    static let stepBandWidth = TouchWidgetTrackpadShuttlePolicy.stepBandWidth
    static var maximumRateReachTravel: CGFloat {
        TouchWidgetTrackpadShuttlePolicy.maximumRateReachTravel
    }
    static let maximumFrameAdvancePerTick =
        TouchWidgetTrackpadShuttlePolicy.maximumFrameAdvancePerTick

    static func isEngaged(displacement: CGFloat) -> Bool {
        TouchWidgetTrackpadShuttlePolicy.isEngaged(displacement: displacement)
    }

    static func step(forDisplacement displacement: CGFloat) -> Int {
        TouchWidgetTrackpadShuttlePolicy.step(forDisplacement: displacement)
    }

    static func signedStep(forDisplacement displacement: CGFloat) -> Int {
        TouchWidgetTrackpadShuttlePolicy.signedStep(forDisplacement: displacement)
    }

    static func rate(forDisplacement displacement: CGFloat) -> Double {
        TouchWidgetTrackpadShuttlePolicy.rate(forDisplacement: displacement)
    }

    static func frameAdvance(
        rate: Double,
        fps: Double,
        deltaTime: TimeInterval,
        accumulator: Double
    ) -> (frames: Int, accumulator: Double) {
        TouchWidgetTrackpadShuttlePolicy.frameAdvance(
            rate: rate,
            fps: fps,
            deltaTime: deltaTime,
            accumulator: accumulator
        )
    }

    static func advancedFrame(
        currentFrame: Int,
        frameAdvance: Int,
        totalFrames: Int
    ) -> Int {
        TouchWidgetTrackpadShuttlePolicy.advancedFrame(
            currentFrame: currentFrame,
            frameAdvance: frameAdvance,
            totalFrames: totalFrames
        )
    }

    static func crossesDetent(
        previousSignedStep: Int,
        currentSignedStep: Int
    ) -> Bool {
        TouchWidgetTrackpadShuttlePolicy.crossesDetent(
            previousSignedStep: previousSignedStep,
            currentSignedStep: currentSignedStep
        )
    }

    static func immediateEngagementFrameAdvance(
        previousSignedStep: Int,
        currentSignedStep: Int
    ) -> Int {
        TouchWidgetTrackpadShuttlePolicy.immediateEngagementFrameAdvance(
            previousSignedStep: previousSignedStep,
            currentSignedStep: currentSignedStep
        )
    }
}
