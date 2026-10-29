import CoreGraphics
import Foundation

// MARK: - Help segment scene (HLPTW1029A)
//
// The drawn timeline used by the segment-editing pages: a clip row and a
// subtitle row whose blocks, handles and markers move along keyframed curves.
// It is one more `HelpGestureScene`, so the finger contacts, phases, scrubber
// and Reduce Motion stills of `HelpGestureAnimationView` work unchanged. Data
// only: no sentences, no colours.
//
// Coordinates are stage points on the same 360-wide stage as the gestures.

/// A value over the loop, interpolated like `HelpGestureSeries`.
nonisolated struct HelpKeyframes: Equatable, Sendable {
    let points: [HelpGestureSeriesPoint]
    let interpolation: HelpGestureInterpolation

    init(_ constant: Double) {
        points = [HelpGestureSeriesPoint(t: 0, value: constant)]
        interpolation = .step
    }

    init(_ pairs: [(TimeInterval, Double)], interpolation: HelpGestureInterpolation = .linear) {
        points = pairs.map { HelpGestureSeriesPoint(t: $0.0, value: $0.1) }
        self.interpolation = interpolation
    }

    func value(at time: TimeInterval) -> Double {
        HelpGestureSeries(.result, points, interpolation: interpolation).value(at: time)
    }
}

nonisolated enum HelpSegmentTrack: String, Equatable, Sendable {
    case clip
    case subtitle
}

nonisolated enum HelpSegmentBlockStyle: String, Equatable, Sendable {
    case solid
    /// A silent gap: dashed outline with a plus in the middle.
    case silence
    /// A drag preview: dashed outline, no fill.
    case ghost
    /// A clip transition: dimmed with a bowtie.
    case transition
}

/// One subtitle or clip block. `selected`, `opacity`, `lift`, `text` and
/// `caret` are 0...1.
nonisolated struct HelpSegmentBlock: Equatable, Sendable {
    let track: HelpSegmentTrack
    var start: HelpKeyframes
    var end: HelpKeyframes
    var opacity = HelpKeyframes(1)
    var selected = HelpKeyframes(0)
    var style = HelpSegmentBlockStyle.solid
    /// Raised above its row while dragged.
    var lift = HelpKeyframes(0)
    /// Width of the text line drawn inside a subtitle, as a share of the block.
    var text = HelpKeyframes(0.62)
    /// Text-editing caret at the end of the text line.
    var caret = HelpKeyframes(0)
    /// A short token drawn in the block (a clip number), never a sentence.
    var label: String?
}

nonisolated enum HelpSegmentHandleKind: String, Equatable, Sendable {
    /// Moves one block's start edge.
    case arrowStart
    /// Moves one block's end edge.
    case arrowEnd
    /// Moves the boundary two touching blocks share.
    case diamond
}

nonisolated struct HelpSegmentHandle: Equatable, Sendable {
    let kind: HelpSegmentHandleKind
    let track: HelpSegmentTrack
    let x: HelpKeyframes
    /// 0 hidden ... 1 shown.
    let visible: HelpKeyframes
    /// 0 resting ... 1 held by the finger.
    var active = HelpKeyframes(0)
}

/// A vertical marker across one row (a cut, a split point), with an optional
/// SF Symbol drawn above it.
nonisolated struct HelpSegmentMarker: Equatable, Sendable {
    let track: HelpSegmentTrack
    let x: HelpKeyframes
    let visible: HelpKeyframes
    var symbol: String?
}

nonisolated enum HelpSegmentPanelItemKind: Equatable, Sendable {
    /// SF Symbol name.
    case symbol(String)
    /// A short token ("1", "N", "<", "F2"), never a sentence.
    case glyph(String)
    /// An on/off switch driven by `value` (0 off ... 1 on).
    case toggle
    /// An integer readout driven by `value` (a frame number).
    case number
}

nonisolated struct HelpSegmentPanelItem: Equatable, Sendable {
    let kind: HelpSegmentPanelItemKind
    let center: CGPoint
    /// Horizontal position over time when the item moves (reorder tiles).
    var x: HelpKeyframes?
    /// 0 resting ... 1 pressed / chosen.
    var highlighted = HelpKeyframes(0)
    /// Toggle state or number value.
    var value = HelpKeyframes(0)
    var isDestructive = false

    init(
        _ kind: HelpSegmentPanelItemKind,
        at center: CGPoint,
        x: HelpKeyframes? = nil,
        highlighted: HelpKeyframes = HelpKeyframes(0),
        value: HelpKeyframes = HelpKeyframes(0),
        isDestructive: Bool = false
    ) {
        self.kind = kind
        self.center = center
        self.x = x
        self.highlighted = highlighted
        self.value = value
        self.isDestructive = isDestructive
    }
}

/// A popup, window or button row. Without chrome only its items are drawn
/// (a row of widget buttons).
nonisolated struct HelpSegmentPanel: Equatable, Sendable {
    let frame: CGRect
    let visible: HelpKeyframes
    var hasChrome = true
    let items: [HelpSegmentPanelItem]
}

nonisolated struct HelpSegmentScene: Equatable, Sendable {
    var blocks: [HelpSegmentBlock]
    var handles: [HelpSegmentHandle] = []
    var markers: [HelpSegmentMarker] = []
    /// Drawn above the rows, in order.
    var panels: [HelpSegmentPanel] = []
    /// Draws the touch-widget surface under the rows (gestures made on the widget).
    var showsWidget = false
    /// Keeps the lower area for panels without drawing the widget surface.
    var usesLowerArea = false

    var stageHeight: CGFloat {
        HelpSegmentStageLayout.height(showsWidget: showsWidget || usesLowerArea)
    }
}

nonisolated enum HelpSegmentStageLayout {
    static let width = HelpGestureStageLayout.width
    static let clipRow = CGRect(x: 8, y: 24, width: 344, height: 34)
    static let subtitleRow = CGRect(x: 8, y: 66, width: 344, height: 38)
    /// Blocks start after the row's track symbol.
    static let contentMinX: CGFloat = 32
    static let rowsBottom: CGFloat = 112
    static let widgetSurface = CGRect(x: 8, y: 118, width: 344, height: 74)
    static let heightWithoutWidget: CGFloat = 140
    static let heightWithWidget: CGFloat = 200

    static func row(_ track: HelpSegmentTrack) -> CGRect {
        track == .clip ? clipRow : subtitleRow
    }

    static func height(showsWidget: Bool) -> CGFloat {
        showsWidget ? heightWithWidget : heightWithoutWidget
    }
}
