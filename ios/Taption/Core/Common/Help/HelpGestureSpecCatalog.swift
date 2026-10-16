import CoreGraphics
import Foundation
import TaptionCoreEngine

// MARK: - Help gesture spec catalog
//
// One spec per `gestureSpecID` used by `help_guide_manifest.json`, plus the
// reference-only playhead-handle drag. Every number a spec shows comes from an
// engine policy constant listed in `HelpGestureConstants`; the specs never type
// a threshold twice.
//
// Two slice rules that must never be mixed:
// - TWO-FINGER slice is PUSH based: caught at the target's 50% midpoint after
//   `sliceCatchTravel` of finger travel, then `slicePushTravel` more points
//   arm delete / merge.
// - PLAYHEAD-HANDLE single-finger drag is TIME based: caught at 50%, a
//   stationary `handleDwellSeconds` arms delete / merge, returning to the centre
//   also needs `handleDwellSeconds`, and release at the centre does nothing.

/// The engine constants the help reads. Each line is the single reference.
nonisolated enum HelpGestureConstants {
    // One finger
    static let slowSearchHold: TimeInterval = TouchWidgetTrackpadLongPressPolicy.slowSearchActivationDuration
    static let slowSearchStationary: CGFloat = TouchWidgetTrackpadLongPressPolicy.maximumStationaryTravel
    static let scrubPan: CGFloat = TouchWidgetTrackpadGesturePolicy.singleFingerPanTranslationThreshold
    static let scrubHighVelocity: CGFloat = TouchWidgetTrackpadGesturePolicy.singleFingerPanHighVelocityThreshold
    static let tapMaximumSeconds: TimeInterval = TouchWidgetTrackpadGesturePolicy.presentationTapMaximumContactDuration
    static let tapMaximumTravel: CGFloat = TouchWidgetTrackpadGesturePolicy.singleFingerTapMaximumTravel
    static let doubleTapInterval: TimeInterval = TouchWidgetTrackpadTapPolicy.doubleTapInterval
    static let doubleTapDistance: CGFloat = TouchWidgetTrackpadTapPolicy.doubleTapMaximumDistance
    static let shuttleDeadZone: CGFloat = TouchWidgetTrackpadShuttlePolicy.engagementDeadZone
    static let shuttleBand: CGFloat = TouchWidgetTrackpadShuttlePolicy.stepBandWidth
    static let shuttleMaximumRate = Double(TouchWidgetTrackpadShuttlePolicy.defaultMaximumRate)
    static let shuttleMinimumSelectableRate = Double(TouchWidgetTrackpadShuttlePolicy.minimumSelectableMaximumRate)
    static let slowSearchRate = Double(TouchWidgetTrackpadPreciseScrubPolicy.defaultRate)
    // Two / three fingers
    static let multiFingerTapSeconds: TimeInterval = TouchWidgetTrackpadTapPolicy.twoFingerTapMaximumDuration
    static let multiFingerTapTravel: CGFloat = TouchWidgetTrackpadTapPolicy.twoFingerTapMaximumCentroidTravel
    static let twoFingerTapDistanceDelta: CGFloat = TouchWidgetTrackpadTapPolicy.twoFingerTapMaximumDistanceDelta
    static let pinchScale: CGFloat = TouchWidgetTrackpadGesturePolicy.twoFingerPinchScaleThreshold
    static let pinchDistance: CGFloat = TouchWidgetTrackpadGesturePolicy.twoFingerPinchDistanceThreshold
    static let sliceMinimumTravel: CGFloat = TouchWidgetTrackpadGesturePolicy.twoFingerSliceTranslationThreshold
    static let sliceVerticalDominance: CGFloat = TouchWidgetTrackpadGesturePolicy.twoFingerSliceVerticalDominanceRatio
    static let sliceMaximumScale: CGFloat = TouchWidgetTrackpadGesturePolicy.twoFingerSliceMaximumScaleDelta
    static let sliceCatchTravel: CGFloat = SubtitleSegmentSliceGesture.playheadSliceSplitThreshold
    static let slicePushTravel: CGFloat = PlayheadSelectionBeanPolicy.deletePushTravel
    static let sliceDeleteTravel: CGFloat = SubtitleSegmentSliceGesture.playheadSliceDeleteThreshold
    // Playhead handle
    static let handleDwell: TimeInterval = PlayheadSliceTemporalDetentState.dwellDuration
    // Buttons
    static let buttonRepositionHold: TimeInterval = WidgetRepositionGesturePolicy.activationHoldSeconds
    static let buttonRepositionSnap: CGFloat = WidgetRepositionGesturePolicy.snapDistance
    static let buttonRepositionMinimumTravel: CGFloat = WidgetRepositionGesturePolicy.minimumTravel
    /// Mirrors the literals in `VideoTransportButton`
    /// (`SharedEditorBottomMenuViews.swift`: `longPressToggle != nil ? 0.5 : 0.32`),
    /// which are not named constants. `HelpGestureSpecTests` scans that file so
    /// a change there fails the help test instead of silently drifting.
    static let buttonToggleHold: TimeInterval = 0.5
    static let buttonRepeatHold: TimeInterval = 0.32
}

nonisolated enum HelpGestureSpecCatalog {
    /// Reference-only: the playhead-handle drag (not a manifest gestureSpecID).
    static let handleDragID = "help-gesture-handle-drag"

    static let all: [HelpGestureSpec] = [
        scrub(), slowSearch(), fastShuttle(), pinch(), boundaryAlign(), keyboardScrub(),
        playButton(), skipButtons(), zoomButtons(), slice(.subtitle), slice(.clip),
        undo(), redo(), searchMode(), targetMode(), moveMenu(), stepFrames(), loop(),
        cutSubtitle(), eraseSelection(), lasso(), spelling(), editText(), handleDrag()
    ]

    static func spec(for id: String) -> HelpGestureSpec? {
        all.first { $0.id == id }
    }

    /// The gesture specs a guide reader can compare (finger gestures).
    static var fingerGestures: [HelpGestureSpec] {
        all.filter { $0.category == .fingerGesture }
    }

    // MARK: Shared geometry

    private typealias Layout = HelpGestureStageLayout
    private typealias K = HelpGestureConstants

    private static func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
    private static func waypoint(_ t: TimeInterval, _ x: CGFloat, _ y: CGFloat) -> HelpGestureWaypoint {
        HelpGestureWaypoint(t: t, point: CGPoint(x: x, y: y))
    }

    private static let widgetStage = CGSize(width: Layout.width, height: Layout.widgetHeight)
    private static let sliceStage = CGSize(width: Layout.width, height: Layout.sliceHeight)
    private static let railStage = CGSize(width: Layout.width, height: Layout.railHeight)
    private static let moveMenuStage = CGSize(width: Layout.width, height: Layout.moveMenuHeight)

    private static var fingerY: CGFloat { Layout.fingerRowY }

    /// The standard transport rail: skip, frame, play, frame, skip.
    private static let transportRail: [HelpGestureRailItem] = [
        .symbol("chevron.left.2"), .symbol("chevron.left"), .symbol("play.fill"),
        .symbol("chevron.right"), .symbol("chevron.right.2")
    ]

    // MARK: One finger

    private static func scrub() -> HelpGestureSpec {
        let y = fingerY
        let down: TimeInterval = 0.4
        let start: CGFloat = 100
        let end: CGFloat = 260
        let moveEnd: TimeInterval = 1.7
        let lift: TimeInterval = 2.1
        return HelpGestureSpec(
            id: "help-touch-widget-slide-1",
            category: .fingerGesture,
            scene: .scrub(keyboardOpen: false),
            stage: widgetStage,
            duration: 2.9,
            contacts: [HelpGestureContact(slot: 0, down: down, up: lift, path: [
                waypoint(down, start, y), waypoint(down + 0.04, start, y), waypoint(moveEnd, end, y)
            ])],
            holdRings: [HelpGestureHoldRing(
                center: point(start, y), start: down, duration: K.slowSearchHold, visibleUntil: down + 0.14
            )],
            ripples: [HelpGestureRipple(center: point(start, y), time: down, fingerCount: 1)],
            zones: [HelpGestureZone(
                .circle(center: point(start, y), radius: K.slowSearchStationary),
                role: .tolerance, from: down, to: down + 0.5,
                labelValue: Double(K.slowSearchStationary), labelUnit: .points
            )],
            series: [HelpGestureSeries(.playheadX, [(0, 110), (down + 0.04, 110), (moveEnd, 270)])],
            phases: [
                HelpGesturePhase(0, down + 0.04),
                HelpGesturePhase(down + 0.04, moveEnd, values: [
                    "pan": Double(K.scrubPan), "hold": K.slowSearchHold
                ]),
                HelpGesturePhase(moveEnd, 2.9)
            ],
            thresholds: [
                HelpGestureThreshold(.slowSearchHoldSeconds, K.slowSearchHold, .seconds),
                HelpGestureThreshold(.slowSearchStationaryPoints, K.slowSearchStationary, .points),
                HelpGestureThreshold(.scrubPanPoints, K.scrubPan, .points),
                HelpGestureThreshold(.scrubHighVelocityPoints, K.scrubHighVelocity, .points)
            ]
        )
    }

    private static func slowSearch() -> HelpGestureSpec {
        let y = fingerY
        let down: TimeInterval = 0.4
        let armed = down + K.slowSearchHold
        let dragStart: TimeInterval = 1.1
        let dragEnd: TimeInterval = 2.5
        let lift: TimeInterval = 2.9
        let start: CGFloat = 100
        let end: CGFloat = 240
        let rate = K.slowSearchRate
        let playheadStart: CGFloat = 150
        return HelpGestureSpec(
            id: "help-touch-widget-slide-2",
            category: .fingerGesture,
            scene: .scrub(keyboardOpen: false),
            stage: widgetStage,
            duration: 3.4,
            contacts: [HelpGestureContact(slot: 0, down: down, up: lift, path: [
                waypoint(down, start, y), waypoint(dragStart, start, y), waypoint(dragEnd, end, y)
            ])],
            holdRings: [HelpGestureHoldRing(
                center: point(start, y), start: down, duration: K.slowSearchHold, visibleUntil: dragStart
            )],
            ripples: [HelpGestureRipple(center: point(start, y), time: down, fingerCount: 1)],
            zones: [HelpGestureZone(
                .circle(center: point(start, y), radius: K.slowSearchStationary),
                role: .tolerance, from: down, to: dragStart + 0.25,
                labelValue: Double(K.slowSearchStationary), labelUnit: .points
            )],
            series: [
                HelpGestureSeries(
                    .playheadX,
                    [(0, Double(playheadStart)), (dragStart, Double(playheadStart)),
                     (dragEnd, Double(playheadStart) + Double(end - start) * rate)]
                ),
                HelpGestureSeries(.slowRate, [(0, 0), (armed, 0), (armed + 0.001, rate)], interpolation: .step)
            ],
            phases: [
                HelpGesturePhase(0, armed, values: ["hold": K.slowSearchHold, "radius": Double(K.slowSearchStationary)]),
                HelpGesturePhase(armed, dragStart),
                HelpGesturePhase(dragStart, dragEnd, values: ["rate": rate]),
                HelpGesturePhase(dragEnd, 3.4)
            ],
            thresholds: [
                HelpGestureThreshold(.slowSearchHoldSeconds, K.slowSearchHold, .seconds),
                HelpGestureThreshold(.slowSearchStationaryPoints, K.slowSearchStationary, .points),
                HelpGestureThreshold(.slowSearchDefaultRate, rate, .multiplier)
            ]
        )
    }

    private static func fastShuttle() -> HelpGestureSpec {
        let y = fingerY
        let x0: CGFloat = 60
        let tap1Down: TimeInterval = 0.3
        let tap1Up: TimeInterval = 0.4
        let tap2Down: TimeInterval = 0.58
        let dragStart: TimeInterval = 1.0
        let dragEnd: TimeInterval = 2.6
        // One point past the last band edge so the final sample is the maximum rate.
        let fullDisplacement = K.shuttleDeadZone + CGFloat(10) * K.shuttleBand + 1
        let samples = 16
        var speedPoints: [HelpGestureSeriesPoint] = [HelpGestureSeriesPoint(t: 0, value: 0)]
        var playheadPoints: [HelpGestureSeriesPoint] = [HelpGestureSeriesPoint(t: 0, value: 80)]
        var playhead = 80.0
        var previousT = dragStart
        for index in 0...samples {
            let fraction = Double(index) / Double(samples)
            let t = dragStart + (dragEnd - dragStart) * fraction
            let displacement = CGFloat(fraction) * fullDisplacement
            let rate = abs(TouchWidgetTrackpadShuttlePolicy.rate(
                forDisplacement: displacement,
                maximumRate: K.shuttleMaximumRate
            ))
            speedPoints.append(HelpGestureSeriesPoint(t: t, value: rate))
            playhead += rate * 16 * (t - previousT)
            previousT = t
            playheadPoints.append(HelpGestureSeriesPoint(t: t, value: playhead))
        }
        let engageTime = dragStart + (dragEnd - dragStart) * Double(K.shuttleDeadZone / fullDisplacement)
        return HelpGestureSpec(
            id: "help-touch-widget-slide-3",
            category: .fingerGesture,
            scene: .scrub(keyboardOpen: false),
            stage: widgetStage,
            duration: 3.6,
            contacts: [
                HelpGestureContact.still(slot: 0, at: point(x0, y), down: tap1Down, up: tap1Up),
                HelpGestureContact(slot: 0, down: tap2Down, up: 3.0, path: [
                    waypoint(tap2Down, x0, y), waypoint(dragStart, x0, y),
                    waypoint(dragEnd, x0 + fullDisplacement, y)
                ])
            ],
            holdRings: [],
            ripples: [
                HelpGestureRipple(center: point(x0, y), time: tap1Down, fingerCount: 1),
                HelpGestureRipple(center: point(x0, y), time: tap2Down, fingerCount: 1)
            ],
            zones: [
                HelpGestureZone(
                    .circle(center: point(x0, y), radius: K.doubleTapDistance),
                    role: .tolerance, from: tap1Down, to: engageTime,
                    labelValue: Double(K.doubleTapDistance), labelUnit: .points
                )
            ],
            series: [
                HelpGestureSeries(.speed, speedPoints, interpolation: .step),
                HelpGestureSeries(.playheadX, playheadPoints)
            ],
            phases: [
                HelpGesturePhase(0, tap1Up),
                HelpGesturePhase(tap1Up, dragStart, values: [
                    "window": K.doubleTapInterval, "radius": Double(K.doubleTapDistance)
                ]),
                HelpGesturePhase(dragStart, engageTime, values: ["dead": Double(K.shuttleDeadZone)]),
                HelpGesturePhase(engageTime, dragEnd, values: [
                    "max": K.shuttleMaximumRate, "min": K.shuttleMinimumSelectableRate
                ]),
                HelpGesturePhase(dragEnd, 3.6)
            ],
            thresholds: [
                HelpGestureThreshold(.doubleTapSeconds, K.doubleTapInterval, .seconds),
                HelpGestureThreshold(.doubleTapPoints, K.doubleTapDistance, .points),
                HelpGestureThreshold(.shuttleDeadZonePoints, K.shuttleDeadZone, .points),
                HelpGestureThreshold(.shuttleBandPoints, K.shuttleBand, .points),
                HelpGestureThreshold(.shuttleMaximumRate, K.shuttleMaximumRate, .multiplier),
                HelpGestureThreshold(.shuttleMinimumSelectableRate, K.shuttleMinimumSelectableRate, .multiplier)
            ]
        )
    }

    private static func keyboardScrub() -> HelpGestureSpec {
        let y: CGFloat = 116
        let down: TimeInterval = 0.5
        let moveEnd: TimeInterval = 1.8
        let start: CGFloat = 100
        let end: CGFloat = 260
        return HelpGestureSpec(
            id: "help-touch-widget-slide-7",
            category: .fingerGesture,
            scene: .scrub(keyboardOpen: true),
            stage: widgetStage,
            duration: 3.0,
            contacts: [HelpGestureContact(slot: 0, down: down, up: 2.2, path: [
                waypoint(down, start, y), waypoint(down + 0.04, start, y), waypoint(moveEnd, end, y)
            ])],
            holdRings: [],
            ripples: [HelpGestureRipple(center: point(start, y), time: down, fingerCount: 1)],
            zones: [],
            series: [HelpGestureSeries(.playheadX, [(0, 110), (down + 0.04, 110), (moveEnd, 270)])],
            phases: [
                HelpGesturePhase(0, down),
                HelpGesturePhase(down, moveEnd),
                HelpGesturePhase(moveEnd, 3.0)
            ],
            thresholds: [
                HelpGestureThreshold(.scrubPanPoints, K.scrubPan, .points)
            ]
        )
    }

    // MARK: Two and three fingers

    private static func pinch() -> HelpGestureSpec {
        let y = fingerY
        let inner: CGFloat = 30
        let outer: CGFloat = 80
        let cx = Layout.centerX
        let spreadStart: TimeInterval = 0.6
        let spreadEnd: TimeInterval = 1.5
        let pinchStart: TimeInterval = 1.9
        let pinchEnd: TimeInterval = 2.7
        let zoomOut = Double(outer / inner)
        return HelpGestureSpec(
            id: "help-touch-widget-slide-4",
            category: .fingerGesture,
            scene: .zoomPinch,
            stage: widgetStage,
            duration: 3.5,
            contacts: [
                HelpGestureContact(slot: 0, down: 0.3, up: 3.1, path: [
                    waypoint(0.3, cx - inner, y), waypoint(spreadStart, cx - inner, y),
                    waypoint(spreadEnd, cx - outer, y), waypoint(pinchStart, cx - outer, y),
                    waypoint(pinchEnd, cx - inner, y)
                ]),
                HelpGestureContact(slot: 1, down: 0.3, up: 3.1, path: [
                    waypoint(0.3, cx + inner, y), waypoint(spreadStart, cx + inner, y),
                    waypoint(spreadEnd, cx + outer, y), waypoint(pinchStart, cx + outer, y),
                    waypoint(pinchEnd, cx + inner, y)
                ])
            ],
            holdRings: [],
            ripples: [HelpGestureRipple(center: point(cx, y), time: 0.3, fingerCount: 2)],
            zones: [],
            series: [HelpGestureSeries(.zoom, [
                (0, 1), (spreadStart, 1), (spreadEnd, zoomOut), (pinchStart, zoomOut), (pinchEnd, 1)
            ])],
            phases: [
                HelpGesturePhase(0, spreadStart),
                HelpGesturePhase(spreadStart, pinchStart, values: [
                    "scale": Double(K.pinchScale * 100), "distance": Double(K.pinchDistance)
                ]),
                HelpGesturePhase(pinchStart, pinchEnd),
                HelpGesturePhase(pinchEnd, 3.5)
            ],
            thresholds: [
                HelpGestureThreshold(.pinchScaleRatio, K.pinchScale, .ratio),
                HelpGestureThreshold(.pinchDistancePoints, K.pinchDistance, .points),
                HelpGestureThreshold(.sliceMinimumTravelPoints, K.sliceMinimumTravel, .points)
            ]
        )
    }

    private static func boundaryAlign() -> HelpGestureSpec {
        let y = fingerY
        let cx = Layout.centerX
        let tap1Down: TimeInterval = 0.3
        let tap1Up: TimeInterval = 0.48
        let tap2Down: TimeInterval = 0.62
        let tap2Up: TimeInterval = 0.8
        let dx: CGFloat = 16
        return HelpGestureSpec(
            id: "help-touch-widget-slide-5",
            category: .fingerGesture,
            scene: .boundaryAlign,
            stage: widgetStage,
            duration: 2.8,
            contacts: [
                HelpGestureContact.still(slot: 0, at: point(cx - dx, y), down: tap1Down, up: tap1Up),
                HelpGestureContact.still(slot: 1, at: point(cx + dx, y), down: tap1Down, up: tap1Up),
                HelpGestureContact.still(slot: 0, at: point(cx - dx + 3, y), down: tap2Down, up: tap2Up),
                HelpGestureContact.still(slot: 1, at: point(cx + dx + 3, y), down: tap2Down, up: tap2Up)
            ],
            holdRings: [],
            ripples: [
                HelpGestureRipple(center: point(cx, y), time: tap1Up, fingerCount: 2),
                HelpGestureRipple(center: point(cx + 3, y), time: tap2Up, fingerCount: 2)
            ],
            zones: [HelpGestureZone(
                .circle(center: point(cx, y), radius: K.doubleTapDistance),
                role: .tolerance, from: tap1Up, to: tap2Up + 0.1,
                labelValue: Double(K.doubleTapDistance), labelUnit: .points
            )],
            series: [
                HelpGestureSeries(.playheadX, [(0, 200)]),
                HelpGestureSeries(.boundaryX, [(0, 130), (1.0, 130), (1.7, 200)])
            ],
            phases: [
                HelpGesturePhase(0, tap1Up, values: [
                    "tap": K.multiFingerTapSeconds, "travel": Double(K.multiFingerTapTravel)
                ]),
                HelpGesturePhase(tap1Up, tap2Up, values: [
                    "window": K.doubleTapInterval, "radius": Double(K.doubleTapDistance)
                ]),
                HelpGesturePhase(tap2Up, 2.8)
            ],
            thresholds: [
                HelpGestureThreshold(.multiFingerTapSeconds, K.multiFingerTapSeconds, .seconds),
                HelpGestureThreshold(.multiFingerTapTravelPoints, K.multiFingerTapTravel, .points),
                HelpGestureThreshold(.doubleTapSeconds, K.doubleTapInterval, .seconds),
                HelpGestureThreshold(.doubleTapPoints, K.doubleTapDistance, .points)
            ]
        )
    }

    private static func undo() -> HelpGestureSpec {
        let y = fingerY
        let cx = Layout.centerX
        let down: TimeInterval = 0.4
        let up: TimeInterval = 0.55
        let runs = up + K.doubleTapInterval
        return HelpGestureSpec(
            id: "help-touch-widget-slide-13",
            category: .fingerGesture,
            scene: .history(redo: false),
            stage: widgetStage,
            duration: 2.4,
            contacts: [
                HelpGestureContact.still(slot: 0, at: point(cx - 16, y), down: down, up: up),
                HelpGestureContact.still(slot: 1, at: point(cx + 16, y), down: down, up: up)
            ],
            holdRings: [HelpGestureHoldRing(
                center: point(cx, y), start: up, duration: K.doubleTapInterval, visibleUntil: runs + 0.1
            )],
            ripples: [HelpGestureRipple(center: point(cx, y), time: up, fingerCount: 2)],
            zones: [],
            series: [HelpGestureSeries(.result, [(0, 0), (runs, 0), (runs + 0.45, 1)])],
            phases: [
                HelpGesturePhase(0, up, values: [
                    "tap": K.multiFingerTapSeconds, "travel": Double(K.multiFingerTapTravel)
                ]),
                HelpGesturePhase(up, runs, values: ["window": K.doubleTapInterval]),
                HelpGesturePhase(runs, 2.4)
            ],
            thresholds: [
                HelpGestureThreshold(.multiFingerTapSeconds, K.multiFingerTapSeconds, .seconds),
                HelpGestureThreshold(.multiFingerTapTravelPoints, K.multiFingerTapTravel, .points),
                HelpGestureThreshold(.twoFingerTapDistanceDeltaPoints, K.twoFingerTapDistanceDelta, .points),
                HelpGestureThreshold(.doubleTapSeconds, K.doubleTapInterval, .seconds)
            ]
        )
    }

    private static func redo() -> HelpGestureSpec {
        let y = fingerY
        let cx = Layout.centerX
        let down: TimeInterval = 0.4
        let up: TimeInterval = 0.55
        return HelpGestureSpec(
            id: "help-touch-widget-slide-14",
            category: .fingerGesture,
            scene: .history(redo: true),
            stage: widgetStage,
            duration: 2.2,
            contacts: [
                HelpGestureContact.still(slot: 0, at: point(cx - 34, y), down: down, up: up),
                HelpGestureContact.still(slot: 1, at: point(cx, y - 8), down: down, up: up),
                HelpGestureContact.still(slot: 2, at: point(cx + 34, y), down: down, up: up)
            ],
            holdRings: [],
            ripples: [HelpGestureRipple(center: point(cx, y), time: up, fingerCount: 3)],
            zones: [],
            series: [HelpGestureSeries(.result, [(0, 0), (up, 0), (up + 0.45, 1)])],
            phases: [
                HelpGesturePhase(0, up, values: [
                    "tap": K.multiFingerTapSeconds, "travel": Double(K.multiFingerTapTravel)
                ]),
                HelpGesturePhase(up, 2.2)
            ],
            thresholds: [
                HelpGestureThreshold(.multiFingerTapSeconds, K.multiFingerTapSeconds, .seconds),
                HelpGestureThreshold(.multiFingerTapTravelPoints, K.multiFingerTapTravel, .points)
            ]
        )
    }

    // MARK: Slice (two fingers) and the playhead handle

    private static func slice(_ target: HelpGestureSliceTarget) -> HelpGestureSpec {
        let isSubtitle = target == .subtitle
        let sign: CGFloat = isSubtitle ? 1 : -1
        let y0: CGFloat = isSubtitle ? 146 : 250
        let catchY = y0 + sign * K.sliceCatchTravel
        let armY = y0 + sign * K.sliceDeleteTravel
        let restY = Layout.playheadCenterY
        let midY = isSubtitle ? Layout.subtitleMidpointY : Layout.clipMidpointY
        let edgeY = isSubtitle ? Layout.subtitleDeleteEdgeY : Layout.clipDeleteEdgeY
        let xs: [CGFloat] = [Layout.centerX - 30, Layout.centerX + 30]

        // Pass 1: lift at the catch = split.
        let p1Down: TimeInterval = 0.3
        let p1Rest: TimeInterval = 0.5
        let p1Catch: TimeInterval = 1.1
        let p1Lift: TimeInterval = 2.0
        // Pass 2: push past the catch = delete / merge.
        let p2Down: TimeInterval = 3.6
        let p2Rest: TimeInterval = 3.8
        let p2Catch: TimeInterval = 4.4
        let p2Armed: TimeInterval = 5.5
        let p2Lift: TimeInterval = 6.5
        let duration: TimeInterval = 7.9

        let contacts = xs.enumerated().map { slot, x in
            [
                HelpGestureContact(slot: slot, down: p1Down, up: p1Lift, path: [
                    waypoint(p1Down, x, y0), waypoint(p1Rest, x, y0),
                    waypoint(p1Catch, x, catchY), waypoint(p1Lift, x, catchY)
                ]),
                HelpGestureContact(slot: slot, down: p2Down, up: p2Lift, path: [
                    waypoint(p2Down, x, y0), waypoint(p2Rest, x, y0),
                    waypoint(p2Catch, x, catchY), waypoint(p2Armed, x, armY),
                    waypoint(p2Lift, x, armY)
                ])
            ]
        }.flatMap { $0 }

        let beanY = HelpGestureSeries(.beanY, [
            (0, Double(restY)), (p1Rest, Double(restY)), (p1Catch, Double(midY)), (p1Lift, Double(midY)),
            (p1Lift + 0.3, Double(restY)),
            (p2Rest, Double(restY)), (p2Catch, Double(midY)), (p2Armed, Double(midY)),
            (p2Armed + 0.06, Double(edgeY)), (p2Lift, Double(edgeY)), (p2Lift + 0.3, Double(restY))
        ])
        let beanState = HelpGestureSeries(.beanState, [
            (0, 0), (p1Rest, 1), (p1Catch, 2), (p1Lift, 0),
            (p2Rest, 1), (p2Catch, 2), (p2Armed + 0.06, 3), (p2Lift, 0)
        ], interpolation: .step)
        // Subtitle: the split piece resets before pass 2. Clip: the split stays
        // so pass 2 can merge across a real cut boundary.
        let splitValues: [(TimeInterval, Double)] = isSubtitle
            ? [(0, 0), (p1Lift, 0), (p1Lift + 0.5, 1), (2.9, 1), (3.3, 0)]
            : [(0, 0), (p1Lift, 0), (p1Lift + 0.5, 1)]
        let deleteValues: [(TimeInterval, Double)] = [(0, 0), (p2Lift, 0), (p2Lift + 0.6, 1)]

        let zones: [HelpGestureZone] = [
            HelpGestureZone(
                .horizontalLine(y: catchY), role: .catchLine, from: p1Down, to: duration,
                labelValue: Double(K.sliceCatchTravel), labelUnit: .points
            ),
            HelpGestureZone(
                .horizontalLine(y: armY), role: .pushLine, from: p2Down, to: duration,
                labelValue: Double(K.slicePushTravel), labelUnit: .points, labelIsRelative: true
            ),
            HelpGestureZone(
                .horizontalLine(y: midY), role: .catchLine, from: 0, to: duration,
                labelValue: 50, labelUnit: .percent
            )
        ]

        return HelpGestureSpec(
            id: isSubtitle ? "help-touch-widget-slide-11" : "help-touch-widget-slide-12",
            category: .fingerGesture,
            scene: .slice(target: target, viaHandle: false),
            stage: sliceStage,
            duration: duration,
            contacts: contacts,
            holdRings: [],
            ripples: [
                HelpGestureRipple(center: point(Layout.centerX, y0), time: p1Down, fingerCount: 2),
                HelpGestureRipple(center: point(Layout.centerX, y0), time: p2Down, fingerCount: 2)
            ],
            zones: zones,
            series: [
                beanY, beanState,
                HelpGestureSeries(.splitResult, splitValues),
                HelpGestureSeries(.deleteResult, deleteValues)
            ],
            phases: [
                HelpGesturePhase(0, p1Rest),
                HelpGesturePhase(p1Rest, p1Catch, values: [
                    "min": Double(K.sliceMinimumTravel), "dominance": Double(K.sliceVerticalDominance)
                ]),
                HelpGesturePhase(p1Catch, p1Lift, values: ["catch": Double(K.sliceCatchTravel)]),
                HelpGesturePhase(p1Lift, p2Down),
                HelpGesturePhase(p2Down, p2Catch),
                HelpGesturePhase(p2Catch, p2Armed, values: ["push": Double(K.slicePushTravel)]),
                HelpGesturePhase(p2Armed, p2Lift),
                HelpGesturePhase(p2Lift, duration)
            ],
            thresholds: [
                HelpGestureThreshold(.sliceMinimumTravelPoints, K.sliceMinimumTravel, .points),
                HelpGestureThreshold(.sliceVerticalDominanceRatio, K.sliceVerticalDominance, .ratio),
                HelpGestureThreshold(.sliceMaximumScaleRatio, K.sliceMaximumScale, .ratio),
                HelpGestureThreshold(.sliceCatchTravelPoints, K.sliceCatchTravel, .points),
                HelpGestureThreshold(.slicePushTravelPoints, K.slicePushTravel, .points),
                HelpGestureThreshold(.sliceDeleteTravelPoints, K.sliceDeleteTravel, .points)
            ]
        )
    }

    /// The playhead-handle single-finger drag: TIME based, never push based.
    private static func handleDrag() -> HelpGestureSpec {
        let dwell = K.handleDwell
        let cx = Layout.centerX
        let restY = Layout.playheadCenterY
        let midY = Layout.subtitleMidpointY
        let edgeY = Layout.subtitleDeleteEdgeY
        // Pass 1: release before the dwell completes = split.
        let p1Down: TimeInterval = 0.3
        let p1Catch: TimeInterval = 0.9
        let p1Lift: TimeInterval = 1.25
        // Pass 2: stay still for the dwell = armed; return to centre = dwell again.
        let p2Down: TimeInterval = 2.8
        let p2Catch: TimeInterval = 3.4
        let p2Armed = p2Catch + dwell
        let p2Back: TimeInterval = p2Armed + 0.7
        let p2Center = p2Back + 0.6
        let p2CenterDwell = p2Center + dwell
        let p2Lift = p2CenterDwell + 0.3
        let duration = p2Lift + 1.2

        return HelpGestureSpec(
            id: handleDragID,
            category: .fingerGesture,
            scene: .slice(target: .subtitle, viaHandle: true),
            stage: sliceStage,
            duration: duration,
            contacts: [
                HelpGestureContact(slot: 0, down: p1Down, up: p1Lift, path: [
                    waypoint(p1Down, cx, restY), waypoint(p1Catch, cx, midY), waypoint(p1Lift, cx, midY)
                ]),
                HelpGestureContact(slot: 0, down: p2Down, up: p2Lift, path: [
                    waypoint(p2Down, cx, restY), waypoint(p2Catch, cx, midY), waypoint(p2Back, cx, midY),
                    waypoint(p2Center, cx, restY), waypoint(p2Lift, cx, restY)
                ])
            ],
            holdRings: [
                HelpGestureHoldRing(center: point(cx, midY), start: p1Catch, duration: dwell, visibleUntil: p1Lift),
                HelpGestureHoldRing(center: point(cx, midY), start: p2Catch, duration: dwell, visibleUntil: p2Back),
                HelpGestureHoldRing(center: point(cx, restY), start: p2Center, duration: dwell, visibleUntil: p2Lift)
            ],
            ripples: [
                HelpGestureRipple(center: point(cx, restY), time: p1Down, fingerCount: 1),
                HelpGestureRipple(center: point(cx, restY), time: p2Down, fingerCount: 1)
            ],
            zones: [HelpGestureZone(
                .horizontalLine(y: midY), role: .catchLine, from: 0, to: duration,
                labelValue: 50, labelUnit: .percent
            )],
            series: [
                HelpGestureSeries(.beanY, [
                    (0, Double(restY)), (p1Down, Double(restY)), (p1Catch, Double(midY)), (p1Lift, Double(midY)),
                    (p1Lift + 0.3, Double(restY)),
                    (p2Down, Double(restY)), (p2Catch, Double(midY)), (p2Armed, Double(midY)),
                    (p2Armed + 0.06, Double(edgeY)), (p2Back, Double(edgeY)), (p2Back + 0.2, Double(midY)),
                    (p2Center, Double(restY)), (p2Lift, Double(restY))
                ]),
                HelpGestureSeries(.beanState, [
                    (0, 0), (p1Down, 1), (p1Catch, 2), (p1Lift, 0),
                    (p2Down, 1), (p2Catch, 2), (p2Armed + 0.06, 3), (p2Back, 2), (p2Center, 0)
                ], interpolation: .step),
                HelpGestureSeries(.splitResult, [(0, 0), (p1Lift, 0), (p1Lift + 0.5, 1), (2.4, 1), (2.7, 0)]),
                HelpGestureSeries(.deleteResult, [(0, 0)])
            ],
            phases: [
                HelpGesturePhase(0, p1Catch),
                HelpGesturePhase(p1Catch, p1Lift, values: ["dwell": dwell]),
                HelpGesturePhase(p1Lift, p2Down),
                HelpGesturePhase(p2Down, p2Catch),
                HelpGesturePhase(p2Catch, p2Armed, values: ["dwell": dwell]),
                HelpGesturePhase(p2Armed, p2Back),
                HelpGesturePhase(p2Back, p2CenterDwell, values: ["dwell": dwell]),
                HelpGesturePhase(p2CenterDwell, duration)
            ],
            thresholds: [
                HelpGestureThreshold(.handleDwellSeconds, dwell, .seconds)
            ]
        )
    }

    // MARK: Buttons

    private static func railTarget(index: Int, count: Int) -> CGPoint {
        Layout.railItemCenter(index: index, count: count)
    }

    private static func tapContact(at point: CGPoint, down: TimeInterval) -> HelpGestureContact {
        HelpGestureContact.still(slot: 0, at: point, down: down, up: down + 0.12)
    }

    private static func playButton() -> HelpGestureSpec {
        let tap: TimeInterval = 0.5
        let target = railTarget(index: 2, count: 5)
        return HelpGestureSpec(
            id: "help-touch-widget-slide-8",
            category: .buttonAction,
            scene: .buttons(items: transportRail, highlighted: 2, result: .playback),
            stage: railStage,
            duration: 3.0,
            contacts: [tapContact(at: target, down: tap)],
            holdRings: [],
            ripples: [HelpGestureRipple(center: target, time: tap, fingerCount: 1)],
            zones: [],
            series: [
                HelpGestureSeries(.playheadX, [(0, 100), (tap + 0.12, 100), (2.6, 250)]),
                HelpGestureSeries(.result, [(0, 0), (tap + 0.12, 0), (tap + 0.13, 1)], interpolation: .step)
            ],
            phases: [HelpGesturePhase(0, tap + 0.12), HelpGesturePhase(tap + 0.12, 3.0)],
            thresholds: []
        )
    }

    private static func skipButtons() -> HelpGestureSpec {
        let first: TimeInterval = 0.5
        let second: TimeInterval = 1.5
        let target = railTarget(index: 4, count: 5)
        return HelpGestureSpec(
            id: "help-touch-widget-slide-9",
            category: .buttonAction,
            scene: .buttons(items: transportRail, highlighted: 4, result: .playheadJump),
            stage: railStage,
            duration: 3.0,
            contacts: [tapContact(at: target, down: first), tapContact(at: target, down: second)],
            holdRings: [],
            ripples: [
                HelpGestureRipple(center: target, time: first, fingerCount: 1),
                HelpGestureRipple(center: target, time: second, fingerCount: 1)
            ],
            zones: [],
            series: [HelpGestureSeries(.playheadX, [
                (0, 126), (first + 0.12, 126), (first + 0.35, 150),
                (second + 0.12, 150), (second + 0.35, 260)
            ])],
            phases: [HelpGesturePhase(0, second), HelpGesturePhase(second, 3.0)],
            thresholds: []
        )
    }

    private static func zoomButtons() -> HelpGestureSpec {
        let items: [HelpGestureRailItem] = [.symbol("minus"), .symbol("plus"), .glyph("%")]
        let zoomInTap: TimeInterval = 0.4
        let zoomOutTap: TimeInterval = 1.4
        let fitTap: TimeInterval = 2.4
        let plus = railTarget(index: 1, count: 3)
        let minus = railTarget(index: 0, count: 3)
        let fit = railTarget(index: 2, count: 3)
        return HelpGestureSpec(
            id: "help-touch-widget-slide-10",
            category: .buttonAction,
            scene: .buttons(items: items, highlighted: 1, result: .zoom),
            stage: railStage,
            duration: 3.6,
            contacts: [
                tapContact(at: plus, down: zoomInTap),
                tapContact(at: minus, down: zoomOutTap),
                tapContact(at: fit, down: fitTap)
            ],
            holdRings: [],
            ripples: [
                HelpGestureRipple(center: plus, time: zoomInTap, fingerCount: 1),
                HelpGestureRipple(center: minus, time: zoomOutTap, fingerCount: 1),
                HelpGestureRipple(center: fit, time: fitTap, fingerCount: 1)
            ],
            zones: [],
            series: [HelpGestureSeries(.zoom, [
                (0, 1), (zoomInTap + 0.12, 1), (zoomInTap + 0.6, 1.6),
                (zoomOutTap + 0.12, 1.6), (zoomOutTap + 0.6, 1),
                (fitTap + 0.12, 1), (fitTap + 0.6, 0.55)
            ])],
            phases: [
                HelpGesturePhase(0, zoomOutTap - 0.1),
                HelpGesturePhase(zoomOutTap - 0.1, fitTap - 0.1),
                HelpGesturePhase(fitTap - 0.1, 3.6)
            ],
            thresholds: []
        )
    }

    private static func holdButtonSpec(
        id: String,
        items: [HelpGestureRailItem],
        highlighted: Int,
        result: HelpGestureButtonResult
    ) -> HelpGestureSpec {
        let down: TimeInterval = 0.4
        let hold = K.buttonToggleHold
        let fires = down + hold
        let lift = fires + 0.8
        let target = railTarget(index: highlighted, count: items.count)
        return HelpGestureSpec(
            id: id,
            category: .buttonAction,
            scene: .buttons(items: items, highlighted: highlighted, result: result),
            stage: railStage,
            duration: lift + 1.0,
            contacts: [HelpGestureContact.still(slot: 0, at: target, down: down, up: lift)],
            holdRings: [HelpGestureHoldRing(center: target, start: down, duration: hold, visibleUntil: lift)],
            ripples: [HelpGestureRipple(center: target, time: down, fingerCount: 1)],
            zones: [],
            series: [HelpGestureSeries(.result, [(0, 0), (fires, 0), (fires + 0.001, 1)], interpolation: .step)],
            phases: [
                HelpGesturePhase(0, fires, values: ["hold": hold]),
                HelpGesturePhase(fires, lift),
                HelpGesturePhase(lift, lift + 1.0)
            ],
            thresholds: [HelpGestureThreshold(.buttonToggleHoldSeconds, hold, .seconds)]
        )
    }

    private static func searchMode() -> HelpGestureSpec {
        holdButtonSpec(
            id: "help-touch-widget-slide-17",
            items: transportRail,
            highlighted: 2,
            result: .searchMode
        )
    }

    private static func targetMode() -> HelpGestureSpec {
        holdButtonSpec(
            id: "help-touch-widget-slide-18",
            items: [.symbol("scissors"), .symbol("eraser")],
            highlighted: 0,
            result: .targetToggle
        )
    }

    private static func moveMenu() -> HelpGestureSpec {
        let hold = K.buttonRepositionHold
        let ys = Layout.moveMenuSlotYs
        let railY = ys[2]
        let destinationY = ys[1]
        let down: TimeInterval = 0.4
        let ready = down + hold
        let dragEnd = ready + 0.8
        let lift = dragEnd + 0.3
        let finger = Layout.railItemCenter(index: 0, count: 3, centerY: railY)
        let end = CGPoint(x: finger.x, y: destinationY)
        let slotShows = ready + 0.35
        return HelpGestureSpec(
            id: "help-touch-widget-slide-19",
            category: .buttonAction,
            scene: .moveMenu,
            stage: moveMenuStage,
            duration: lift + 1.4,
            contacts: [HelpGestureContact(slot: 0, down: down, up: lift, path: [
                HelpGestureWaypoint(t: down, point: finger), HelpGestureWaypoint(t: ready, point: finger),
                HelpGestureWaypoint(t: dragEnd, point: end), HelpGestureWaypoint(t: lift, point: end)
            ])],
            holdRings: [HelpGestureHoldRing(center: finger, start: down, duration: hold, visibleUntil: ready + 0.2)],
            ripples: [HelpGestureRipple(center: finger, time: down, fingerCount: 1)],
            zones: ys.map { y in
                HelpGestureZone(.horizontalLine(y: y), role: .guide, from: 0, to: lift + 1.4)
            } + [HelpGestureZone(
                .circle(center: end, radius: K.buttonRepositionSnap),
                role: .tolerance, from: ready, to: lift,
                labelValue: Double(K.buttonRepositionSnap), labelUnit: .points
            )],
            series: [
                HelpGestureSeries(.railY, [
                    (0, Double(railY)), (lift, Double(railY)), (lift + 0.5, Double(destinationY))
                ]),
                HelpGestureSeries(.slot, [(0, 0), (slotShows, 2), (lift, 0)], interpolation: .step)
            ],
            phases: [
                HelpGesturePhase(0, ready, values: ["hold": hold]),
                HelpGesturePhase(ready, lift, values: [
                    "snap": Double(K.buttonRepositionSnap), "min": Double(K.buttonRepositionMinimumTravel)
                ]),
                HelpGesturePhase(lift, lift + 1.4)
            ],
            thresholds: [
                HelpGestureThreshold(.buttonRepositionHoldSeconds, hold, .seconds),
                HelpGestureThreshold(.buttonRepositionSnapPoints, K.buttonRepositionSnap, .points),
                HelpGestureThreshold(.buttonRepositionMinimumTravelPoints, K.buttonRepositionMinimumTravel, .points)
            ]
        )
    }

    private static func stepFrames() -> HelpGestureSpec {
        let tapDown: TimeInterval = 0.4
        let holdDown: TimeInterval = 1.5
        let hold = K.buttonRepeatHold
        let repeats = holdDown + hold
        let lift: TimeInterval = 3.1
        let target = railTarget(index: 3, count: 5)
        var frames: [(TimeInterval, Double)] = [(0, 24), (tapDown + 0.12, 25)]
        var t = repeats
        var interval = 0.16
        var value = 25.0
        while t < lift {
            value += 1
            frames.append((t, value))
            t += interval
            interval = max(0.05, interval * 0.82)
        }
        let playheadPoints = frames.map { ($0.0, 120 + ($0.1 - 24) * 3) }
        return HelpGestureSpec(
            id: "help-touch-widget-slide-20",
            category: .buttonAction,
            scene: .buttons(items: transportRail, highlighted: 3, result: .frameStep),
            stage: railStage,
            duration: 3.8,
            contacts: [
                tapContact(at: target, down: tapDown),
                HelpGestureContact.still(slot: 0, at: target, down: holdDown, up: lift)
            ],
            holdRings: [HelpGestureHoldRing(center: target, start: holdDown, duration: hold, visibleUntil: repeats + 0.15)],
            ripples: [
                HelpGestureRipple(center: target, time: tapDown, fingerCount: 1),
                HelpGestureRipple(center: target, time: holdDown, fingerCount: 1)
            ],
            zones: [],
            series: [
                HelpGestureSeries(.frame, frames.map { HelpGestureSeriesPoint(t: $0.0, value: $0.1) }, interpolation: .step),
                HelpGestureSeries(.playheadX, playheadPoints.map { HelpGestureSeriesPoint(t: $0.0, value: $0.1) }, interpolation: .step)
            ],
            phases: [
                HelpGesturePhase(0, holdDown - 0.2),
                HelpGesturePhase(holdDown - 0.2, repeats, values: ["hold": hold]),
                HelpGesturePhase(repeats, lift),
                HelpGesturePhase(lift, 3.8)
            ],
            thresholds: [HelpGestureThreshold(.buttonRepeatHoldSeconds, hold, .seconds)]
        )
    }

    private static func singleTapSpec(
        id: String,
        items: [HelpGestureRailItem],
        highlighted: Int,
        result: HelpGestureButtonResult,
        series: [HelpGestureSeries],
        phaseSplit: TimeInterval = 0.62,
        duration: TimeInterval = 2.8,
        extraContacts: [HelpGestureContact] = []
    ) -> HelpGestureSpec {
        let tap: TimeInterval = 0.5
        let target = railTarget(index: highlighted, count: items.count)
        return HelpGestureSpec(
            id: id,
            category: .buttonAction,
            scene: .buttons(items: items, highlighted: highlighted, result: result),
            stage: railStage,
            duration: duration,
            contacts: [tapContact(at: target, down: tap)] + extraContacts,
            holdRings: [],
            ripples: [HelpGestureRipple(center: target, time: tap, fingerCount: 1)],
            zones: [],
            series: series,
            phases: [HelpGesturePhase(0, phaseSplit), HelpGesturePhase(phaseSplit, duration)],
            thresholds: []
        )
    }

    private static func loop() -> HelpGestureSpec {
        singleTapSpec(
            id: "help-touch-widget-slide-22",
            items: [.symbol("repeat")],
            highlighted: 0,
            result: .loop,
            series: [
                HelpGestureSeries(.result, [(0, 0), (0.62, 0), (0.63, 1)], interpolation: .step),
                HelpGestureSeries(.playheadX, [
                    (0, 150), (0.62, 150), (1.4, 260), (1.41, 150), (2.2, 260), (2.21, 150), (3.0, 260)
                ])
            ],
            duration: 3.4
        )
    }

    private static func cutSubtitle() -> HelpGestureSpec {
        singleTapSpec(
            id: "help-touch-widget-slide-24",
            items: [.glyph("I"), .symbol("scissors")],
            highlighted: 1,
            result: .split,
            series: [
                HelpGestureSeries(.playheadX, [(0, 200)]),
                HelpGestureSeries(.result, [(0, 0), (0.62, 0), (1.0, 1)])
            ]
        )
    }

    private static func eraseSelection() -> HelpGestureSpec {
        singleTapSpec(
            id: "help-touch-widget-slide-26",
            items: [.symbol("scissors"), .symbol("eraser")],
            highlighted: 1,
            result: .erase,
            series: [
                HelpGestureSeries(.playheadX, [(0, 200)]),
                HelpGestureSeries(.result, [(0, 0), (0.62, 0), (1.1, 1)])
            ]
        )
    }

    private static func spelling() -> HelpGestureSpec {
        singleTapSpec(
            id: "help-touch-widget-slide-28",
            items: [.symbol("textformat.abc")],
            highlighted: 0,
            result: .spelling,
            series: [HelpGestureSeries(.result, [(0, 0), (0.62, 0), (1.3, 1)])]
        )
    }

    private static func lasso() -> HelpGestureSpec {
        let tap: TimeInterval = 0.4
        let target = railTarget(index: 0, count: 1)
        let sweepY: CGFloat = 36
        let sweepStart: TimeInterval = 1.0
        let sweepEnd: TimeInterval = 2.0
        return HelpGestureSpec(
            id: "help-touch-widget-slide-27",
            category: .buttonAction,
            scene: .buttons(items: [.symbol("lasso")], highlighted: 0, result: .selectRange),
            stage: railStage,
            duration: 3.6,
            contacts: [
                tapContact(at: target, down: tap),
                HelpGestureContact(slot: 0, down: sweepStart, up: sweepEnd + 0.1, path: [
                    waypoint(sweepStart, 24, sweepY), waypoint(sweepEnd, 336, sweepY)
                ])
            ],
            holdRings: [],
            ripples: [HelpGestureRipple(center: target, time: tap, fingerCount: 1)],
            zones: [],
            series: [
                HelpGestureSeries(.result, [(0, 0), (sweepStart, 0), (sweepEnd, 1)]),
                HelpGestureSeries(.popup, [(0, 0), (sweepEnd + 0.1, 0), (sweepEnd + 0.4, 1)])
            ],
            phases: [
                HelpGesturePhase(0, sweepStart - 0.2),
                HelpGesturePhase(sweepStart - 0.2, sweepEnd + 0.1),
                HelpGesturePhase(sweepEnd + 0.1, 3.6)
            ],
            thresholds: []
        )
    }

    private static func editText() -> HelpGestureSpec {
        let start: TimeInterval = 0.5
        let end: TimeInterval = 2.4
        let target = railTarget(index: 0, count: 1)
        return HelpGestureSpec(
            id: "help-touch-widget-slide-30",
            category: .buttonAction,
            scene: .buttons(items: [.symbol("pencil")], highlighted: 0, result: .editText),
            stage: railStage,
            duration: 3.6,
            contacts: [tapContact(at: target, down: start), tapContact(at: target, down: end)],
            holdRings: [],
            ripples: [
                HelpGestureRipple(center: target, time: start, fingerCount: 1),
                HelpGestureRipple(center: target, time: end, fingerCount: 1)
            ],
            zones: [],
            series: [HelpGestureSeries(.result, [
                (0, 0), (start + 0.12, 0), (start + 0.6, 1), (end + 0.12, 1), (end + 0.5, 0)
            ])],
            phases: [
                HelpGesturePhase(0, start + 0.12),
                HelpGesturePhase(start + 0.12, end - 0.1),
                HelpGesturePhase(end - 0.1, 3.6)
            ],
            thresholds: []
        )
    }
}
