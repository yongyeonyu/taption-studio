import CoreGraphics
import Foundation

// MARK: - Help gesture spec
//
// A `HelpGestureSpec` is the Swift-defined, data-only script of one touch-widget
// gesture: which fingers touch where and when, the timed phases, the guides
// drawn around them and the numeric thresholds. It owns NO sentences. Phase
// labels, titles and notes are localization keys resolved from
// `Language/screens/help_guide_gestures.json`:
//
//   help.guidebook.gesture.<specId>.title
//   help.guidebook.gesture.<specId>.note
//   help.guidebook.gesture.<specId>.phase.<n>      (n is 1-based)
//
// Every threshold the animation shows is read from the engine policy constants
// (see `HelpGestureSpecCatalog`), never typed again, so changing a constant in
// the editor changes the help. `HelpGestureSpecTests` fails when a spec number
// diverges from its constant.
//
// Coordinates are "stage points": a fixed 360-wide logical stage, so a 12 pt
// dead zone is drawn 12 pt wide relative to a 24 pt double-tap radius.

nonisolated enum HelpGestureCategory: String, Equatable, Sendable {
    /// Fingers act on the touch-widget surface or the playhead handle.
    case fingerGesture
    /// A tap or hold on one of the widget's buttons.
    case buttonAction
}

nonisolated enum HelpGestureUnit: String, Equatable, Sendable {
    case seconds
    case points
    case ratio
    case multiplier
    case percent
}

/// Every number the help animation derives from an engine policy constant.
nonisolated enum HelpGestureThresholdID: String, CaseIterable, Sendable {
    // One finger
    case slowSearchHoldSeconds
    case slowSearchStationaryPoints
    case scrubPanPoints
    case scrubHighVelocityPoints
    case tapMaximumSeconds
    case tapMaximumTravelPoints
    case doubleTapSeconds
    case doubleTapPoints
    case shuttleDeadZonePoints
    case shuttleBandPoints
    case shuttleMaximumRate
    case shuttleMinimumSelectableRate
    case slowSearchDefaultRate
    // Two / three fingers
    case multiFingerTapSeconds
    case multiFingerTapTravelPoints
    case twoFingerTapDistanceDeltaPoints
    case pinchScaleRatio
    case pinchDistancePoints
    case sliceMinimumTravelPoints
    case sliceVerticalDominanceRatio
    case sliceMaximumScaleRatio
    case sliceCatchTravelPoints
    case slicePushTravelPoints
    case sliceDeleteTravelPoints
    // Playhead handle (time based)
    case handleDwellSeconds
    // Buttons
    case buttonToggleHoldSeconds
    case buttonSearchModeHoldSeconds
    case buttonRepeatHoldSeconds
    case buttonRepositionHoldSeconds
    case buttonRepositionSnapPoints
    case buttonRepositionMinimumTravelPoints
}

nonisolated struct HelpGestureThreshold: Equatable, Sendable {
    let id: HelpGestureThresholdID
    let value: Double
    let unit: HelpGestureUnit

    init(_ id: HelpGestureThresholdID, _ value: Double, _ unit: HelpGestureUnit) {
        self.id = id
        self.value = value
        self.unit = unit
    }

    init(_ id: HelpGestureThresholdID, _ value: CGFloat, _ unit: HelpGestureUnit) {
        self.init(id, Double(value), unit)
    }
}

// MARK: Geometry shared by the specs and the renderer

nonisolated enum HelpGestureStageLayout {
    static let width: CGFloat = 360

    /// Scenes with one timeline strip on top and the touch surface below.
    static let widgetHeight: CGFloat = 200
    /// Slice scenes: clip row, playhead centre, subtitle row, then the surface.
    static let sliceHeight: CGFloat = 270
    /// Button scenes: a timeline strip and one rail of buttons.
    static let railHeight: CGFloat = 170
    /// Playback-menu repositioning needs the five vertical guides.
    static let moveMenuHeight: CGFloat = 250

    static let centerX: CGFloat = 180
    static let surfaceInset: CGFloat = 8

    // Widget scenes
    static let timelineStripBottom: CGFloat = 72
    static let playheadTop: CGFloat = 10
    static let playheadBottom: CGFloat = 62
    static let widgetSurface = CGRect(x: 8, y: 84, width: 344, height: 108)
    static let fingerRowY: CGFloat = 138

    // Slice scenes
    static let clipRow = CGRect(x: 8, y: 10, width: 344, height: 32)
    static let playheadCenterY: CGFloat = 56
    static let subtitleRow = CGRect(x: 8, y: 70, width: 344, height: 40)
    static let sliceSurface = CGRect(x: 8, y: 126, width: 344, height: 138)
    static var clipMidpointY: CGFloat { clipRow.midY }
    static var clipDeleteEdgeY: CGFloat { clipRow.minY }
    static var subtitleMidpointY: CGFloat { subtitleRow.midY }
    static var subtitleDeleteEdgeY: CGFloat { subtitleRow.maxY }

    // Button scenes
    static let railItemSide: CGFloat = 52
    static let railItemGap: CGFloat = 10
    static let railCenterY: CGFloat = 126
    static let buttonTimelineBottom: CGFloat = 70

    static func railItemCenter(index: Int, count: Int, centerY: CGFloat = railCenterY) -> CGPoint {
        let total = CGFloat(count) * railItemSide + CGFloat(max(0, count - 1)) * railItemGap
        let startX = centerX - total / 2 + railItemSide / 2
        return CGPoint(x: startX + CGFloat(index) * (railItemSide + railItemGap), y: centerY)
    }

    // Move-menu scene
    static let moveMenuSlotYs: [CGFloat] = [34, 79, 124, 169, 214]
}

// MARK: Scene description

nonisolated enum HelpGestureSliceTarget: String, Equatable, Sendable {
    case subtitle
    case clip
}

nonisolated enum HelpGestureRailItem: Equatable, Sendable {
    /// SF Symbol name.
    case symbol(String)
    /// A glyph that is not translatable copy (for example "I" or "%").
    case glyph(String)
}

nonisolated enum HelpGestureButtonResult: String, Equatable, Sendable {
    case playback
    case playheadJump
    case zoom
    case frameStep
    case loop
    case split
    case erase
    case searchMode
    case targetToggle
    case selectRange
    case spelling
    case editText
}

nonisolated enum HelpGestureScene: Equatable, Sendable {
    /// Timeline strip + touch surface; the playhead follows series `.playheadX`.
    case scrub(keyboardOpen: Bool)
    /// Timeline strip whose ruler follows series `.zoom`.
    case zoomPinch
    /// A subtitle boundary (series `.boundaryX`) snaps to the playhead.
    case boundaryAlign
    /// Undo / redo result glyph follows series `.result`.
    case history(redo: Bool)
    /// Clip row above, subtitle row below, a bean on the playhead.
    case slice(target: HelpGestureSliceTarget, viaHandle: Bool)
    /// A rail of buttons. `highlighted` is the primary button.
    case buttons(items: [HelpGestureRailItem], highlighted: Int, result: HelpGestureButtonResult)
    /// Five vertical guides for the playback menu.
    case moveMenu
    /// Clip and subtitle rows drawn from keyframes (segment-editing pages).
    case segments(HelpSegmentScene)
}

// MARK: Timeline pieces

nonisolated struct HelpGestureWaypoint: Equatable, Sendable {
    let t: TimeInterval
    let point: CGPoint
}

/// One touch, from touch-down to lift. `slot` is a stable finger number so the
/// renderer can tell a two-finger drag from two sequential taps.
nonisolated struct HelpGestureContact: Equatable, Sendable {
    let slot: Int
    let down: TimeInterval
    let up: TimeInterval
    /// Absolute-time waypoints. Before the first the finger rests on it; after
    /// the last it rests on the last.
    let path: [HelpGestureWaypoint]

    init(slot: Int, down: TimeInterval, up: TimeInterval, path: [HelpGestureWaypoint]) {
        precondition(!path.isEmpty)
        self.slot = slot
        self.down = down
        self.up = up
        self.path = path
    }

    /// A finger that stays where it lands.
    static func still(slot: Int, at point: CGPoint, down: TimeInterval, up: TimeInterval) -> HelpGestureContact {
        HelpGestureContact(slot: slot, down: down, up: up, path: [HelpGestureWaypoint(t: down, point: point)])
    }

    func position(at time: TimeInterval) -> CGPoint {
        guard let first = path.first, let last = path.last else { return .zero }
        if time <= first.t { return first.point }
        if time >= last.t { return last.point }
        for index in 1..<path.count {
            let next = path[index]
            if time <= next.t {
                let previous = path[index - 1]
                let span = next.t - previous.t
                let fraction = span > 0 ? (time - previous.t) / span : 1
                return CGPoint(
                    x: previous.point.x + (next.point.x - previous.point.x) * fraction,
                    y: previous.point.y + (next.point.y - previous.point.y) * fraction
                )
            }
        }
        return last.point
    }

    func isDown(at time: TimeInterval) -> Bool {
        time >= down && time < up
    }
}

/// A ring that fills while a finger stays still (hold time).
nonisolated struct HelpGestureHoldRing: Equatable, Sendable {
    let center: CGPoint
    let start: TimeInterval
    /// Seconds the ring needs to complete; always a policy constant.
    let duration: TimeInterval
    /// The ring stays drawn as "complete" until this time.
    let visibleUntil: TimeInterval
}

nonisolated struct HelpGestureRipple: Equatable, Sendable {
    let center: CGPoint
    let time: TimeInterval
    let fingerCount: Int

    static let lifetime: TimeInterval = 0.5
}

nonisolated enum HelpGestureZoneRole: String, Equatable, Sendable {
    /// A tolerance radius (dead zone, tap travel, double-tap radius).
    case tolerance
    /// The 50% midpoint / catch line.
    case catchLine
    /// The line after which delete / merge arms.
    case pushLine
    /// A destination guide (move-menu slots).
    case guide
}

nonisolated enum HelpGestureZoneShape: Equatable, Sendable {
    case circle(center: CGPoint, radius: CGFloat)
    case horizontalLine(y: CGFloat)
}

nonisolated struct HelpGestureZone: Equatable, Sendable {
    let shape: HelpGestureZoneShape
    let role: HelpGestureZoneRole
    let from: TimeInterval
    let to: TimeInterval
    /// Number printed next to the guide (always derived from a constant).
    let labelValue: Double?
    let labelUnit: HelpGestureUnit?
    /// Optional "+" prefix for relative labels such as the 80 pt push.
    let labelIsRelative: Bool

    init(
        _ shape: HelpGestureZoneShape,
        role: HelpGestureZoneRole,
        from: TimeInterval,
        to: TimeInterval,
        labelValue: Double? = nil,
        labelUnit: HelpGestureUnit? = nil,
        labelIsRelative: Bool = false
    ) {
        self.shape = shape
        self.role = role
        self.from = from
        self.to = to
        self.labelValue = labelValue
        self.labelUnit = labelUnit
        self.labelIsRelative = labelIsRelative
    }
}

nonisolated enum HelpGestureSeriesID: String, Equatable, Hashable, Sendable {
    case playheadX
    case boundaryX
    case zoom
    /// Fast-shuttle rate (0 when not engaged).
    case speed
    /// Slow-search rate readout (0 when not engaged).
    case slowRate
    case beanY
    /// 0 resting, 1 approaching, 2 caught at 50%, 3 delete armed.
    case beanState
    /// 0...1 progress of the visible result (undo, redo, loop, spelling, ...).
    case result
    /// 0...1 progress of a split result (slice scenes).
    case splitResult
    /// 0...1 progress of a delete / merge result (slice scenes).
    case deleteResult
    /// 0...1 visibility of a popup menu (lasso).
    case popup
    /// Integer frame readout.
    case frame
    case railY
    /// 1-based move-menu slot proposed by the held finger; 0 = none.
    case slot
}

nonisolated enum HelpGestureInterpolation: Equatable, Sendable {
    case linear
    case step
}

nonisolated struct HelpGestureSeriesPoint: Equatable, Sendable {
    let t: TimeInterval
    let value: Double
}

nonisolated struct HelpGestureSeries: Equatable, Sendable {
    let id: HelpGestureSeriesID
    let points: [HelpGestureSeriesPoint]
    let interpolation: HelpGestureInterpolation

    init(
        _ id: HelpGestureSeriesID,
        _ points: [HelpGestureSeriesPoint],
        interpolation: HelpGestureInterpolation = .linear
    ) {
        self.id = id
        self.points = points
        self.interpolation = interpolation
    }

    init(
        _ id: HelpGestureSeriesID,
        _ pairs: [(TimeInterval, Double)],
        interpolation: HelpGestureInterpolation = .linear
    ) {
        self.init(
            id,
            pairs.map { HelpGestureSeriesPoint(t: $0.0, value: $0.1) },
            interpolation: interpolation
        )
    }

    func value(at time: TimeInterval) -> Double {
        guard let first = points.first, let last = points.last else { return 0 }
        if time <= first.t { return first.value }
        if time >= last.t { return last.value }
        for index in 1..<points.count {
            let next = points[index]
            if time <= next.t {
                let previous = points[index - 1]
                switch interpolation {
                case .step:
                    return time >= next.t ? next.value : previous.value
                case .linear:
                    let span = next.t - previous.t
                    let fraction = span > 0 ? (time - previous.t) / span : 1
                    return previous.value + (next.value - previous.value) * fraction
                }
            }
        }
        return last.value
    }
}

/// One timed step. `values` fill the `{name}` placeholders of the localized
/// label; they are read from the same constants as the thresholds.
nonisolated struct HelpGesturePhase: Equatable, Sendable {
    let start: TimeInterval
    let end: TimeInterval
    let values: [String: Double]

    init(_ start: TimeInterval, _ end: TimeInterval, values: [String: Double] = [:]) {
        self.start = start
        self.end = end
        self.values = values
    }

    var duration: TimeInterval { end - start }

    /// The instant that best shows the finished step (for static key frames).
    var keyTime: TimeInterval { max(start, end - 0.05) }
}

// MARK: Spec

nonisolated struct HelpGestureSpec: Equatable, Sendable, Identifiable {
    let id: String
    let category: HelpGestureCategory
    let scene: HelpGestureScene
    let stage: CGSize
    /// Total loop length, including the pause on the finished state.
    let duration: TimeInterval
    let contacts: [HelpGestureContact]
    let holdRings: [HelpGestureHoldRing]
    let ripples: [HelpGestureRipple]
    let zones: [HelpGestureZone]
    let series: [HelpGestureSeries]
    let phases: [HelpGesturePhase]
    let thresholds: [HelpGestureThreshold]

    var titleKey: String { HelpGestureCopyKeys.title(specID: id) }
    var noteKey: String { HelpGestureCopyKeys.note(specID: id) }
    func phaseKey(_ index: Int) -> String { HelpGestureCopyKeys.phase(specID: id, number: index + 1) }

    /// The most fingers touching at once.
    var maximumFingerCount: Int {
        var best = 0
        for contact in contacts {
            let simultaneous = contacts.filter {
                $0.down < contact.up && contact.down < $0.up
            }.count
            best = max(best, simultaneous)
        }
        return best
    }

    func threshold(_ id: HelpGestureThresholdID) -> Double? {
        thresholds.first { $0.id == id }?.value
    }

    func phaseIndex(at time: TimeInterval) -> Int {
        guard !phases.isEmpty else { return 0 }
        for (index, phase) in phases.enumerated() where time < phase.end {
            return index
        }
        return phases.count - 1
    }

    /// The loop time as a clamped value in `0...duration`.
    func clamped(_ time: TimeInterval) -> TimeInterval {
        guard time.isFinite else { return 0 }
        return min(max(0, time), duration)
    }

    func frame(at rawTime: TimeInterval) -> HelpGestureFrame {
        let time = clamped(rawTime)
        let fingers: [HelpGestureFrame.Finger] = contacts
            .filter { $0.isDown(at: time) }
            .map { HelpGestureFrame.Finger(slot: $0.slot, point: $0.position(at: time), age: time - $0.down) }
            .sorted { $0.slot < $1.slot }
        let rings: [HelpGestureFrame.Ring] = holdRings.compactMap { ring in
            guard time >= ring.start, time <= ring.visibleUntil else { return nil }
            let elapsed = min(ring.duration, time - ring.start)
            return HelpGestureFrame.Ring(
                center: ring.center,
                progress: ring.duration > 0 ? elapsed / ring.duration : 1,
                elapsed: elapsed,
                total: ring.duration
            )
        }
        let activeRipples: [HelpGestureFrame.Ripple] = ripples.compactMap { ripple in
            let age = time - ripple.time
            guard age >= 0, age <= HelpGestureRipple.lifetime else { return nil }
            return HelpGestureFrame.Ripple(
                center: ripple.center,
                progress: age / HelpGestureRipple.lifetime,
                fingerCount: ripple.fingerCount
            )
        }
        let activeZones = zones.filter { time >= $0.from && time <= $0.to }
        var values: [HelpGestureSeriesID: Double] = [:]
        for item in series { values[item.id] = item.value(at: time) }
        return HelpGestureFrame(
            time: time,
            phaseIndex: phaseIndex(at: time),
            fingers: fingers,
            rings: rings,
            ripples: activeRipples,
            zones: activeZones,
            series: values
        )
    }
}

nonisolated struct HelpGestureFrame: Equatable, Sendable {
    struct Finger: Equatable, Sendable {
        let slot: Int
        let point: CGPoint
        let age: TimeInterval
    }

    struct Ring: Equatable, Sendable {
        let center: CGPoint
        let progress: Double
        let elapsed: TimeInterval
        let total: TimeInterval
        var isComplete: Bool { progress >= 1 }
    }

    struct Ripple: Equatable, Sendable {
        let center: CGPoint
        let progress: Double
        let fingerCount: Int
    }

    let time: TimeInterval
    let phaseIndex: Int
    let fingers: [Finger]
    let rings: [Ring]
    let ripples: [Ripple]
    let zones: [HelpGestureZone]
    let series: [HelpGestureSeriesID: Double]

    func value(_ id: HelpGestureSeriesID, default fallback: Double = 0) -> Double {
        series[id] ?? fallback
    }
}

// MARK: Copy keys and number formatting

nonisolated enum HelpGestureCopyKeys {
    static func title(specID: String) -> String { "help.guidebook.gesture.\(specID).title" }
    static func note(specID: String) -> String { "help.guidebook.gesture.\(specID).note" }
    static func phase(specID: String, number: Int) -> String {
        "help.guidebook.gesture.\(specID).phase.\(number)"
    }
    static let fingersOne = "help.guidebook.gesture.ui.fingers.1"
    static let fingersTwo = "help.guidebook.gesture.ui.fingers.2"
    static let fingersThree = "help.guidebook.gesture.ui.fingers.3"

    static func fingers(_ count: Int) -> String {
        switch count {
        case ...1: return fingersOne
        case 2: return fingersTwo
        default: return fingersThree
        }
    }
}

nonisolated enum HelpGestureNumberFormat {
    /// "0.18", "12", "1.8", "0.5": at most two decimals, no trailing zeros.
    static func string(_ value: Double) -> String {
        guard value.isFinite else { return "0" }
        let rounded = (value * 100).rounded() / 100
        if rounded == rounded.rounded() { return String(Int(rounded)) }
        var text = String(format: "%.2f", rounded)
        while text.hasSuffix("0") { text.removeLast() }
        return text
    }

    /// `{name}` -> formatted number replacements for a phase label.
    static func replacements(_ values: [String: Double]) -> [String: String] {
        var result: [String: String] = [:]
        for (name, value) in values { result["{\(name)}"] = string(value) }
        return result
    }
}

// MARK: Playback clock

/// The animation clock: normal speed or half speed, pause, seek. Pure, so the
/// "0.5x" control can be tested without a view.
nonisolated struct HelpGesturePlaybackClock: Equatable, Sendable {
    static let normalRate = 1.0
    static let halfRate = 0.5

    let duration: TimeInterval
    private(set) var anchorTime: TimeInterval = 0
    private(set) var anchorReference: TimeInterval = 0
    private(set) var rate: Double = HelpGesturePlaybackClock.normalRate
    private(set) var isPlaying = false

    init(duration: TimeInterval, isPlaying: Bool = false, at reference: TimeInterval = 0) {
        self.duration = max(0.001, duration)
        self.isPlaying = isPlaying
        self.anchorReference = reference
    }

    var isHalfSpeed: Bool { rate == Self.halfRate }

    func time(at reference: TimeInterval) -> TimeInterval {
        guard isPlaying else { return min(max(0, anchorTime), duration) }
        let advanced = anchorTime + max(0, reference - anchorReference) * rate
        return advanced.truncatingRemainder(dividingBy: duration)
    }

    mutating func play(at reference: TimeInterval) {
        guard !isPlaying else { return }
        if anchorTime >= duration - 0.05 { anchorTime = 0 }
        anchorReference = reference
        isPlaying = true
    }

    mutating func pause(at reference: TimeInterval) {
        anchorTime = time(at: reference)
        anchorReference = reference
        isPlaying = false
    }

    /// Jumps to `time`, keeping the play / pause state.
    mutating func seek(to time: TimeInterval, at reference: TimeInterval) {
        anchorTime = min(max(0, time), duration)
        anchorReference = reference
    }

    mutating func setRate(_ newRate: Double, at reference: TimeInterval) {
        anchorTime = time(at: reference)
        anchorReference = reference
        rate = newRate
    }
}
