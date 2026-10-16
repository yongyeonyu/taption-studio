import CoreGraphics
import Foundation
import TaptionCoreEngine

// MARK: - Help practice-pad classifier
//
// The "Try it" pad collects REAL touches and asks this pure classifier what the
// touch widget would have recognised. It calls the very same policy functions
// the editor uses:
//
//   TouchWidgetTrackpadGesturePolicy.singleFingerDecision   (scrub / slow search)
//   TouchWidgetTrackpadLongPressPolicy.shouldBeginSlowSearch
//   TouchWidgetTrackpadTapPolicy.isTwoFingerTap / isDoubleTwoFingerTap /
//                                multiFingerTapResolution
//   TouchWidgetTrackpadGesturePolicy.twoFingerDecisionTrace (slice / pinch)
//   TouchWidgetTrackpadShuttlePolicy.rate                    (fast shuttle)
//   PlayheadSelectionBeanPolicy.phase                        (catch / arm)
//
// It never touches a project: input is a value type, output is a value type
// plus a localization key and numbers for the placeholders.

nonisolated struct HelpPracticeFrame: Equatable, Sendable {
    let time: TimeInterval
    /// Every finger on the glass at `time`, in the order the fingers landed.
    let points: [CGPoint]
}

nonisolated struct HelpPracticeSession: Equatable, Sendable {
    var frames: [HelpPracticeFrame]
    /// Set once the last finger lifts.
    var endTime: TimeInterval?

    init(frames: [HelpPracticeFrame], endTime: TimeInterval? = nil) {
        self.frames = frames
        self.endTime = endTime
    }

    var startTime: TimeInterval { frames.first?.time ?? 0 }
    var peakTouchCount: Int { frames.map { $0.points.count }.max() ?? 0 }
    var isFinished: Bool { endTime != nil }
}

/// The previous finished session, for double-tap pairing.
nonisolated struct HelpPracticePreviousTap: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case oneFinger
        case twoFingers
    }

    let kind: Kind
    let endTime: TimeInterval
    let location: CGPoint
}

nonisolated struct HelpPracticeResult: Equatable, Sendable {
    enum Kind: String, Equatable, Sendable {
        case tap
        case doubleTap
        case scrub
        case slowSearch
        case fastShuttle
        case twoFingerUndo
        case twoFingerAlign
        case threeFingerRedo
        case slice
        case pinch
        case waiting
        case notRecognized
    }

    let kind: Kind
    /// Suffix of `help.guidebook.practice.result.<detailID>`.
    let detailID: String
    /// Numbers for the `{placeholders}` of that message.
    let values: [String: Double]

    var messageKey: String { "help.guidebook.practice.result.\(detailID)" }
    var isRecognized: Bool { kind != .waiting && kind != .notRecognized }
    var replacements: [String: String] { HelpGestureNumberFormat.replacements(values) }
}

nonisolated enum HelpGesturePracticeClassifier {
    private typealias Gesture = TouchWidgetTrackpadGesturePolicy
    private typealias Tap = TouchWidgetTrackpadTapPolicy
    private typealias K = HelpGestureConstants

    /// Floating-point slack for timestamp and distance comparisons (far below any real touch jitter).
    private static let tolerance: Double = 1e-6

    /// Classifies `session` as of `now` (an unfinished session is judged on what
    /// has happened so far, so the pad can show "hold reached" live).
    static func classify(
        _ session: HelpPracticeSession,
        now: TimeInterval,
        previous: HelpPracticePreviousTap? = nil
    ) -> HelpPracticeResult? {
        guard !session.frames.isEmpty else { return nil }
        switch session.peakTouchCount {
        case 1: return classifyOneFinger(session, now: now, previous: previous)
        case 2: return classifyTwoFingers(session, now: now, previous: previous)
        case 3: return classifyThreeFingers(session, now: now)
        default:
            return HelpPracticeResult(
                kind: .notRecognized,
                detailID: "no.tooMany",
                values: ["count": Double(session.peakTouchCount)]
            )
        }
    }

    /// What a finished session leaves behind for the next double-tap check.
    static func previousTap(
        after session: HelpPracticeSession,
        result: HelpPracticeResult?
    ) -> HelpPracticePreviousTap? {
        guard let endTime = session.endTime, let result else { return nil }
        guard let last = session.frames.last, let first = last.points.first else { return nil }
        // The multi-finger run, not the single finger left at the very end.
        let peakFrame = session.frames.last { $0.points.count == session.peakTouchCount } ?? last
        switch result.kind {
        case .tap:
            return HelpPracticePreviousTap(kind: .oneFinger, endTime: endTime, location: first)
        case .twoFingerUndo:
            return HelpPracticePreviousTap(kind: .twoFingers, endTime: endTime, location: centroid(peakFrame.points))
        default:
            return nil
        }
    }

    // MARK: One finger

    private static func classifyOneFinger(
        _ session: HelpPracticeSession,
        now: TimeInterval,
        previous: HelpPracticePreviousTap?
    ) -> HelpPracticeResult {
        let start = session.startTime
        let end = session.endTime ?? now
        let duration = max(0, end - start)
        let origin = session.frames[0].points[0]
        let current = pointAtOrBefore(session, time: end, index: 0) ?? origin
        let travel = distance(origin, current)
        let maximumTravel = maximumTravelFromOrigin(session, until: end)

        // Second touch of a double tap: held tail = fast shuttle.
        if let previous, previous.kind == .oneFinger {
            let gap = start - previous.endTime
            let apart = distance(previous.location, origin)
            if gap >= 0, gap <= Tap.doubleTapInterval + Self.tolerance, apart <= Tap.doubleTapMaximumDistance + Self.tolerance {
                let isTap = duration <= Gesture.presentationTapMaximumContactDuration
                    && maximumTravel < Gesture.singleFingerTapMaximumTravel
                if session.isFinished, isTap {
                    return HelpPracticeResult(kind: .doubleTap, detailID: "doubleTap", values: [
                        "seconds": gap, "points": Double(apart),
                        "maxSeconds": Tap.doubleTapInterval, "maxPoints": Double(Tap.doubleTapMaximumDistance)
                    ])
                }
                let displacement = current.x - origin.x
                if TouchWidgetTrackpadShuttlePolicy.isEngaged(displacement: displacement) {
                    let rate = abs(TouchWidgetTrackpadShuttlePolicy.rate(forDisplacement: displacement))
                    return HelpPracticeResult(kind: .fastShuttle, detailID: "fastShuttle", values: [
                        "points": Double(abs(displacement)), "rate": rate, "max": K.shuttleMaximumRate
                    ])
                }
                if !session.isFinished || duration > Gesture.presentationTapMaximumContactDuration {
                    return HelpPracticeResult(kind: .fastShuttle, detailID: "fastShuttle.waiting", values: [
                        "dead": Double(Tap.doubleTapMaximumDistance)
                    ])
                }
            }
        }

        switch decisiveSingleFinger(session, until: end, origin: origin) {
        case .pan(let atElapsed, let atTravel):
            return HelpPracticeResult(kind: .scrub, detailID: "scrub.fast", values: [
                "points": Double(atTravel), "seconds": atElapsed, "hold": Gesture.singleFingerHoldDelay
            ])
        case .preciseSearch:
            let dragged = abs(current.x - origin.x)
            if travel < 3 {
                return HelpPracticeResult(kind: .slowSearch, detailID: "slowSearch.armed", values: [
                    "hold": Gesture.singleFingerHoldDelay
                ])
            }
            return HelpPracticeResult(kind: .slowSearch, detailID: "slowSearch.drag", values: [
                "hold": Gesture.singleFingerHoldDelay, "points": Double(dragged)
            ])
        case .pending:
            if session.isFinished {
                return HelpPracticeResult(kind: .tap, detailID: "tap", values: [
                    "seconds": duration, "points": Double(maximumTravel),
                    "maxSeconds": Gesture.presentationTapMaximumContactDuration,
                    "maxPoints": Double(Gesture.singleFingerTapMaximumTravel)
                ])
            }
            return HelpPracticeResult(kind: .waiting, detailID: "wait.single", values: ["seconds": duration])
        }
    }

    private enum SingleFingerOutcome {
        case pending
        case pan(elapsed: TimeInterval, travel: CGFloat)
        case preciseSearch
    }

    /// Replays the session through `singleFingerDecision` at every sample and at
    /// the exact hold-delay instant, so a still finger is judged at 0.18 s even
    /// when UIKit sent no move event.
    private static func decisiveSingleFinger(
        _ session: HelpPracticeSession,
        until end: TimeInterval,
        origin: CGPoint
    ) -> SingleFingerOutcome {
        let start = session.startTime
        var times = session.frames.map(\.time).filter { $0 <= end }
        let holdTime = start + Gesture.singleFingerHoldDelay
        if holdTime <= end { times.append(holdTime) }
        times.append(end)
        for time in times.sorted() {
            let position = pointAtOrBefore(session, time: time, index: 0) ?? origin
            // Timestamps are floating point: 10.18 - 10 is 0.17999..., so allow a hair.
            let elapsed = max(0, time - start) + Self.tolerance
            switch Gesture.singleFingerDecision(
                startPoint: origin,
                currentPoint: position,
                elapsedTime: elapsed
            ) {
            case .pending: continue
            case .pan: return .pan(elapsed: elapsed, travel: distance(origin, position))
            case .preciseSearch: return .preciseSearch
            }
        }
        return .pending
    }

    // MARK: Two fingers

    private static func classifyTwoFingers(
        _ session: HelpPracticeSession,
        now: TimeInterval,
        previous: HelpPracticePreviousTap?
    ) -> HelpPracticeResult {
        guard let sample = multiFingerSamples(session, count: 2) else {
            return HelpPracticeResult(kind: .waiting, detailID: "wait.two", values: [:])
        }
        let end = session.endTime ?? now
        let elapsed = max(0, end - sample.startTime)
        let startDistance = distance(sample.start[0], sample.start[1])
        let currentDistance = distance(sample.latest[0], sample.latest[1])
        let startCentroid = centroid(sample.start)
        let currentCentroid = centroid(sample.latest)
        let maximumTravel = sample.maximumTouchTravel

        if session.isFinished {
            let isTap = Tap.isTwoFingerTap(
                startCentroid: startCentroid,
                currentCentroid: currentCentroid,
                startDistance: startDistance,
                currentDistance: currentDistance,
                elapsedTime: elapsed
            ) && maximumTravel <= Tap.twoFingerTapMaximumCentroidTravel
            if isTap {
                var isSecond = false
                if let previous, previous.kind == .twoFingers {
                    isSecond = Tap.isDoubleTwoFingerTap(
                        currentTime: end,
                        lastTapTime: previous.endTime,
                        currentCentroid: currentCentroid,
                        lastTapCentroid: previous.location
                    )
                }
                switch Tap.multiFingerTapResolution(touchCount: 2, isSecondNearbyTwoFingerTap: isSecond) {
                case .alignNearestSubtitleBoundary:
                    return HelpPracticeResult(kind: .twoFingerAlign, detailID: "twoFinger.align", values: [:])
                default:
                    return HelpPracticeResult(kind: .twoFingerUndo, detailID: "twoFinger.undo", values: [
                        "window": Tap.doubleTapInterval
                    ])
                }
            }
        }

        let trace = Gesture.twoFingerDecisionTrace(
            startCentroid: startCentroid,
            currentCentroid: currentCentroid,
            startDistance: startDistance,
            currentDistance: currentDistance
        )
        switch trace.decision {
        case .slice:
            return sliceResult(translationY: trace.translationY)
        case .pinch:
            let grew = currentDistance > startDistance
            return HelpPracticeResult(
                kind: .pinch,
                detailID: grew ? "pinch.out" : "pinch.in",
                values: ["points": Double(trace.distanceDelta)]
            )
        case .pending:
            break
        }

        if !session.isFinished {
            return HelpPracticeResult(kind: .waiting, detailID: "wait.two", values: [:])
        }
        let sliceTravel = abs(trace.translationY)
        if elapsed > Tap.twoFingerTapMaximumDuration, maximumTravel <= Tap.twoFingerTapMaximumCentroidTravel {
            return HelpPracticeResult(kind: .notRecognized, detailID: "no.twoFinger.slow", values: [
                "seconds": elapsed, "max": Tap.twoFingerTapMaximumDuration
            ])
        }
        if !trace.sliceTranslationMet {
            if maximumTravel > Tap.twoFingerTapMaximumCentroidTravel, sliceTravel < Gesture.twoFingerSliceTranslationThreshold {
                return HelpPracticeResult(kind: .notRecognized, detailID: "no.slice.short", values: [
                    "points": Double(sliceTravel), "min": Double(Gesture.twoFingerSliceTranslationThreshold)
                ])
            }
            return HelpPracticeResult(kind: .notRecognized, detailID: "no.twoFinger.moved", values: [
                "points": Double(maximumTravel), "max": Double(Tap.twoFingerTapMaximumCentroidTravel)
            ])
        }
        if !trace.sliceAxisDominanceMet {
            return HelpPracticeResult(kind: .notRecognized, detailID: "no.slice.angle", values: [
                "ratio": Double(Gesture.twoFingerSliceVerticalDominanceRatio)
            ])
        }
        return HelpPracticeResult(kind: .notRecognized, detailID: "no.slice.scale", values: [
            "percent": Double(trace.scaleDelta * 100),
            "max": Double(Gesture.twoFingerSliceMaximumScaleDelta * 100)
        ])
    }

    private static func sliceResult(translationY: CGFloat) -> HelpPracticeResult {
        let travel = abs(translationY)
        let target = translationY >= 0 ? "subtitle" : "clip"
        let past = travel - SubtitleSegmentSliceGesture.playheadSliceSplitThreshold
        let phase = PlayheadSelectionBeanPolicy.phase(travelPastMidpoint: past, isDragging: true)
        let stage: String
        switch phase {
        case .resting, .approaching: stage = "approach"
        case .magnetSnapped: stage = "caught"
        case .deleteArmed: stage = "armed"
        }
        return HelpPracticeResult(kind: .slice, detailID: "slice.\(target).\(stage)", values: [
            "points": Double(travel),
            "catch": Double(SubtitleSegmentSliceGesture.playheadSliceSplitThreshold),
            "push": Double(PlayheadSelectionBeanPolicy.deletePushTravel),
            "past": Double(max(0, past))
        ])
    }

    // MARK: Three fingers

    private static func classifyThreeFingers(
        _ session: HelpPracticeSession,
        now: TimeInterval
    ) -> HelpPracticeResult {
        guard let sample = multiFingerSamples(session, count: 3) else {
            return HelpPracticeResult(kind: .waiting, detailID: "wait.three", values: [:])
        }
        let end = session.endTime ?? now
        let elapsed = max(0, end - sample.startTime)
        guard session.isFinished else {
            return HelpPracticeResult(kind: .waiting, detailID: "wait.three", values: [:])
        }
        // Same test the editor applies to a three-finger sequence.
        if elapsed > Tap.twoFingerTapMaximumDuration {
            return HelpPracticeResult(kind: .notRecognized, detailID: "no.threeFinger.slow", values: [
                "seconds": elapsed, "max": Tap.twoFingerTapMaximumDuration
            ])
        }
        if sample.maximumTouchTravel > Tap.twoFingerTapMaximumCentroidTravel {
            return HelpPracticeResult(kind: .notRecognized, detailID: "no.threeFinger.moved", values: [
                "points": Double(sample.maximumTouchTravel), "max": Double(Tap.twoFingerTapMaximumCentroidTravel)
            ])
        }
        switch Tap.multiFingerTapResolution(touchCount: 3, isSecondNearbyTwoFingerTap: false) {
        case .redo:
            return HelpPracticeResult(kind: .threeFingerRedo, detailID: "threeFinger.redo", values: [:])
        default:
            return HelpPracticeResult(kind: .notRecognized, detailID: "no.tooMany", values: ["count": 3])
        }
    }

    // MARK: Geometry helpers

    private struct MultiFingerSamples {
        let startTime: TimeInterval
        let start: [CGPoint]
        let latest: [CGPoint]
        let maximumTouchTravel: CGFloat
    }

    /// The frames in which exactly `count` fingers are down (the multi-finger run).
    private static func multiFingerSamples(_ session: HelpPracticeSession, count: Int) -> MultiFingerSamples? {
        let run = session.frames.filter { $0.points.count == count }
        guard let first = run.first, let last = run.last else { return nil }
        var travel: CGFloat = 0
        for frame in run {
            for index in 0..<count {
                travel = max(travel, distance(first.points[index], frame.points[index]))
            }
        }
        return MultiFingerSamples(
            startTime: first.time,
            start: first.points,
            latest: last.points,
            maximumTouchTravel: travel
        )
    }

    private static func pointAtOrBefore(_ session: HelpPracticeSession, time: TimeInterval, index: Int) -> CGPoint? {
        var result: CGPoint?
        for frame in session.frames where frame.time <= time && index < frame.points.count {
            result = frame.points[index]
        }
        return result
    }

    private static func maximumTravelFromOrigin(_ session: HelpPracticeSession, until end: TimeInterval) -> CGFloat {
        guard let origin = session.frames.first?.points.first else { return 0 }
        var best: CGFloat = 0
        for frame in session.frames where frame.time <= end {
            if let point = frame.points.first { best = max(best, distance(origin, point)) }
        }
        return best
    }

    private static func distance(_ lhs: CGPoint, _ rhs: CGPoint) -> CGFloat {
        hypot(lhs.x - rhs.x, lhs.y - rhs.y)
    }

    private static func centroid(_ points: [CGPoint]) -> CGPoint {
        guard !points.isEmpty else { return .zero }
        let sum = points.reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.x, y: $0.y + $1.y) }
        return CGPoint(x: sum.x / CGFloat(points.count), y: sum.y / CGFloat(points.count))
    }
}
