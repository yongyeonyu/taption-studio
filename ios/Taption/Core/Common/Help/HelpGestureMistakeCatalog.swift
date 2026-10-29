import CoreGraphics
import Foundation

// MARK: - Help gesture mistakes (HLPTW1029A)
//
// "Not like this" scenes for the touch-widget chapter. Each mistake plays the
// gesture the way it most often goes wrong, next to the correct gesture spec
// (`correctSpecID`). Like `HelpGestureSpecCatalog`, every distance and time comes
// from `HelpGestureConstants`, and the copy lives under
// `help.guidebook.gesture.<id>.*` in `Language/screens/help_gesture_mistakes.json`.

nonisolated struct HelpGestureMistake: Equatable, Sendable, Identifiable {
    let spec: HelpGestureSpec
    let correctSpecID: String

    var id: String { spec.id }
}

nonisolated enum HelpGestureMistakeCatalog {
    static let all: [HelpGestureMistake] = [
        HelpGestureMistake(spec: slowSearchMoved(), correctSpecID: "help-touch-widget-slide-2"),
        HelpGestureMistake(spec: undoHeld(), correctSpecID: "help-touch-widget-slide-13"),
        HelpGestureMistake(spec: clipSliceShort(), correctSpecID: "help-touch-widget-slide-12")
    ]

    static func mistake(for id: String) -> HelpGestureMistake? {
        all.first { $0.id == id }
    }

    private typealias Layout = HelpGestureStageLayout
    private typealias K = HelpGestureConstants

    private static let widgetStage = CGSize(width: Layout.width, height: Layout.widgetHeight)
    private static let sliceStage = CGSize(width: Layout.width, height: Layout.sliceHeight)

    private static func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
    private static func waypoint(_ t: TimeInterval, _ x: CGFloat, _ y: CGFloat) -> HelpGestureWaypoint {
        HelpGestureWaypoint(t: t, point: CGPoint(x: x, y: y))
    }

    /// Moving before the hold time is up starts a plain scrub, not slow search.
    private static func slowSearchMoved() -> HelpGestureSpec {
        let y = Layout.fingerRowY
        let down: TimeInterval = 0.4
        // Leaves the stationary circle well before the hold completes.
        let leave = down + K.slowSearchHold * 0.4
        let moveEnd: TimeInterval = 1.9
        let lift: TimeInterval = 2.1
        let duration: TimeInterval = 2.8
        let start: CGFloat = 100
        let end: CGFloat = 240
        return HelpGestureSpec(
            id: "help-mistake-slow-search-moved",
            category: .fingerGesture,
            scene: .scrub(keyboardOpen: false),
            stage: widgetStage,
            duration: duration,
            contacts: [HelpGestureContact(slot: 0, down: down, up: lift, path: [
                waypoint(down, start, y), waypoint(leave, start + K.slowSearchStationary * 2, y), waypoint(moveEnd, end, y)
            ])],
            holdRings: [HelpGestureHoldRing(center: point(start, y), start: down, duration: K.slowSearchHold, visibleUntil: leave)],
            ripples: [HelpGestureRipple(center: point(start, y), time: down, fingerCount: 1)],
            zones: [HelpGestureZone(
                .circle(center: point(start, y), radius: K.slowSearchStationary),
                role: .tolerance, from: down, to: leave + 0.3,
                labelValue: Double(K.slowSearchStationary), labelUnit: .points
            )],
            series: [
                HelpGestureSeries(.playheadX, [(0, 110), (leave, 110), (moveEnd, 250)]),
                HelpGestureSeries(.slowRate, [(0, 0)], interpolation: .step)
            ],
            phases: [
                HelpGesturePhase(0, leave),
                HelpGesturePhase(leave, moveEnd, values: ["hold": K.slowSearchHold, "radius": Double(K.slowSearchStationary)]),
                HelpGesturePhase(moveEnd, duration)
            ],
            thresholds: [
                HelpGestureThreshold(.slowSearchHoldSeconds, K.slowSearchHold, .seconds),
                HelpGestureThreshold(.slowSearchStationaryPoints, K.slowSearchStationary, .points)
            ]
        )
    }

    /// Two fingers held longer than a tap: nothing is undone.
    private static func undoHeld() -> HelpGestureSpec {
        let y = Layout.fingerRowY
        let cx = Layout.centerX
        let down: TimeInterval = 0.4
        let limit = down + K.multiFingerTapSeconds
        let up = limit + 0.6
        let duration = up + 0.9
        return HelpGestureSpec(
            id: "help-mistake-undo-held",
            category: .fingerGesture,
            scene: .history(redo: false),
            stage: widgetStage,
            duration: duration,
            contacts: [
                .still(slot: 0, at: point(cx - 16, y), down: down, up: up),
                .still(slot: 1, at: point(cx + 16, y), down: down, up: up)
            ],
            holdRings: [HelpGestureHoldRing(center: point(cx, y), start: down, duration: K.multiFingerTapSeconds, visibleUntil: up)],
            ripples: [HelpGestureRipple(center: point(cx, y), time: down, fingerCount: 2)],
            zones: [],
            series: [HelpGestureSeries(.result, [(0, 0)])],
            phases: [
                HelpGesturePhase(0, limit, values: ["tap": K.multiFingerTapSeconds]),
                HelpGesturePhase(limit, up),
                HelpGesturePhase(up, duration)
            ],
            thresholds: [HelpGestureThreshold(.multiFingerTapSeconds, K.multiFingerTapSeconds, .seconds)]
        )
    }

    /// Lifting two fingers before the catch line: the clip is not split.
    private static func clipSliceShort() -> HelpGestureSpec {
        let y0: CGFloat = 250
        let catchY = y0 - K.sliceCatchTravel
        let shortY = y0 - K.sliceCatchTravel * 0.55
        let restY = Layout.playheadCenterY
        let midY = Layout.clipMidpointY
        let partialY = restY + (midY - restY) * 0.55
        let down: TimeInterval = 0.3
        let rest: TimeInterval = 0.5
        let reach: TimeInterval = 1.2
        let lift: TimeInterval = 1.5
        let duration: TimeInterval = 2.7
        let contacts = [Layout.centerX - 30, Layout.centerX + 30].enumerated().map { slot, x in
            HelpGestureContact(slot: slot, down: down, up: lift, path: [
                waypoint(down, x, y0), waypoint(rest, x, y0), waypoint(reach, x, shortY)
            ])
        }
        return HelpGestureSpec(
            id: "help-mistake-clip-slice-short",
            category: .fingerGesture,
            scene: .slice(target: .clip, viaHandle: false),
            stage: sliceStage,
            duration: duration,
            contacts: contacts,
            holdRings: [],
            ripples: [HelpGestureRipple(center: point(Layout.centerX, y0), time: down, fingerCount: 2)],
            zones: [HelpGestureZone(
                .horizontalLine(y: catchY), role: .catchLine, from: down, to: duration,
                labelValue: Double(K.sliceCatchTravel), labelUnit: .points
            )],
            series: [
                HelpGestureSeries(.beanY, [(0, Double(restY)), (rest, Double(restY)), (reach, Double(partialY)), (lift, Double(partialY)), (lift + 0.3, Double(restY))]),
                HelpGestureSeries(.beanState, [(0, 0), (rest, 1), (lift, 0)], interpolation: .step),
                HelpGestureSeries(.splitResult, [(0, 0)]),
                HelpGestureSeries(.deleteResult, [(0, 0)])
            ],
            phases: [
                HelpGesturePhase(0, rest),
                HelpGesturePhase(rest, lift, values: ["catch": Double(K.sliceCatchTravel)]),
                HelpGesturePhase(lift, duration)
            ],
            thresholds: [HelpGestureThreshold(.sliceCatchTravelPoints, K.sliceCatchTravel, .points)]
        )
    }
}
