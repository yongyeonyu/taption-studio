import CoreGraphics
import Foundation

/// The sizes the tutorial chrome shares: the tour and the hands-on coach draw the
/// same spotlight and the same connector from these, so a change here moves both.
/// Pure values; the SwiftUI drawing lives in `HelpTourChrome`.
nonisolated struct HelpTourChromeMetrics: Equatable, Sendable {
    /// How far the spotlight cutout stands off the target frame.
    var spotlightInset: CGFloat = 8
    var spotlightCornerRadius: CGFloat = 14
    /// Shaft stroke, spotlight ring and the head's outline share one width.
    var strokeWidth: CGFloat = 2
    /// Gap between the card edge and the connector's tail.
    var cardStandoff: CGFloat = 6
    /// The tail keeps this far from the card's corners so it leaves a flat edge.
    var tailInset: CGFloat = 24
    /// The tip stops this far outside the spotlight edge, never on the control.
    var tipGap: CGFloat = 4
    /// Arrowhead from base to tip, and half its base width.
    var headLength: CGFloat = 12
    var headHalfWidth: CGFloat = 6
    /// A shaft shorter than this reads as a blob; no connector is drawn instead.
    var minimumShaftLength: CGFloat = 8
    /// Fraction of the axial distance each control point sits from its end point.
    /// Both controls lie on the axis, so the curve leaves the card and enters the
    /// target perpendicular to their edges: a gentle S when the ends are offset,
    /// a straight line when they align, no kink either way.
    var bend: CGFloat = 0.5

    static let standard = HelpTourChromeMetrics()
}

/// One connector from a callout card to a spotlit target: a cubic shaft that ends
/// at the base of a filled arrowhead, whose axis is the curve's end tangent. Pure
/// geometry so a phone-sized step is checked without drawing it.
nonisolated struct HelpConnectorGeometry: Equatable, Sendable {
    /// Where the shaft leaves the card.
    let tail: CGPoint
    let control1: CGPoint
    let control2: CGPoint
    /// Where the shaft stops: the centre of the arrowhead's base.
    let shaftEnd: CGPoint
    /// The arrowhead's point, just outside the spotlight.
    let tip: CGPoint
    let headLeft: CGPoint
    let headRight: CGPoint

    /// Tip first, then the two base corners.
    var headTriangle: [CGPoint] { [tip, headLeft, headRight] }

    /// Unit vector from the head's base to its tip.
    var headDirection: CGPoint {
        Self.normalized(CGPoint(x: tip.x - shaftEnd.x, y: tip.y - shaftEnd.y))
    }

    /// The shaft's cubic Bezier at `t` in 0...1.
    func shaftPoint(at t: CGFloat) -> CGPoint {
        let u = 1 - t
        let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
        return CGPoint(
            x: a * tail.x + b * control1.x + c * control2.x + d * shaftEnd.x,
            y: a * tail.y + b * control1.y + c * control2.y + d * shaftEnd.y
        )
    }

    /// The shaft's derivative at `t`, not normalised.
    func shaftTangent(at t: CGFloat) -> CGPoint {
        let u = 1 - t
        let a = 3 * u * u, b = 6 * u * t, c = 3 * t * t
        return CGPoint(
            x: a * (control1.x - tail.x) + b * (control2.x - control1.x) + c * (shaftEnd.x - control2.x),
            y: a * (control1.y - tail.y) + b * (control2.y - control1.y) + c * (shaftEnd.y - control2.y)
        )
    }

    /// The spotlight cutout around a target, as both overlays draw it.
    static func spotlight(around target: CGRect, metrics: HelpTourChromeMetrics = .standard) -> CGRect {
        target.insetBy(dx: -metrics.spotlightInset, dy: -metrics.spotlightInset)
    }

    /// The connector for a card placed on `side` of `target`, or nil when none
    /// should be drawn: the card touches the spotlight (a fallback placement that
    /// covers part of the target) or the room between them is too short for a
    /// shaft and a head. A missing connector is better than an inverted one.
    static func connector(
        card: CGRect,
        target: CGRect,
        side: HelpCoreTutorialCardLayout.Side,
        metrics: HelpTourChromeMetrics = .standard
    ) -> HelpConnectorGeometry? {
        let spot = spotlight(around: target, metrics: metrics)
        guard !card.isEmpty, !target.isEmpty, !card.intersects(spot) else { return nil }

        // Unit axis from the card toward the target, the tail on the card's facing
        // edge, the tip just outside the spotlight's facing edge.
        let direction: CGPoint
        let tail: CGPoint
        let tip: CGPoint
        switch side {
        case .above:
            direction = CGPoint(x: 0, y: 1)
            tail = CGPoint(x: clamp(target.midX, card.minX, card.maxX, inset: metrics.tailInset), y: card.maxY + metrics.cardStandoff)
            tip = CGPoint(x: target.midX, y: spot.minY - metrics.tipGap)
        case .below:
            direction = CGPoint(x: 0, y: -1)
            tail = CGPoint(x: clamp(target.midX, card.minX, card.maxX, inset: metrics.tailInset), y: card.minY - metrics.cardStandoff)
            tip = CGPoint(x: target.midX, y: spot.maxY + metrics.tipGap)
        case .leading:
            direction = CGPoint(x: 1, y: 0)
            tail = CGPoint(x: card.maxX + metrics.cardStandoff, y: clamp(target.midY, card.minY, card.maxY, inset: metrics.tailInset))
            tip = CGPoint(x: spot.minX - metrics.tipGap, y: target.midY)
        case .trailing:
            direction = CGPoint(x: -1, y: 0)
            tail = CGPoint(x: card.minX - metrics.cardStandoff, y: clamp(target.midY, card.minY, card.maxY, inset: metrics.tailInset))
            tip = CGPoint(x: spot.maxX + metrics.tipGap, y: target.midY)
        case .center:
            return nil
        }

        // Room along the axis from tail to tip; a card clamped past its target has none.
        let reach = dot(CGPoint(x: tip.x - tail.x, y: tip.y - tail.y), direction)
        guard reach >= metrics.headLength + metrics.minimumShaftLength else { return nil }

        let shaftEnd = CGPoint(x: tip.x - direction.x * metrics.headLength, y: tip.y - direction.y * metrics.headLength)
        let axial = (reach - metrics.headLength) * metrics.bend
        let control1 = CGPoint(x: tail.x + direction.x * axial, y: tail.y + direction.y * axial)
        let control2 = CGPoint(x: shaftEnd.x - direction.x * axial, y: shaftEnd.y - direction.y * axial)
        let normal = CGPoint(x: -direction.y, y: direction.x)
        return HelpConnectorGeometry(
            tail: tail,
            control1: control1,
            control2: control2,
            shaftEnd: shaftEnd,
            tip: tip,
            headLeft: CGPoint(x: shaftEnd.x + normal.x * metrics.headHalfWidth, y: shaftEnd.y + normal.y * metrics.headHalfWidth),
            headRight: CGPoint(x: shaftEnd.x - normal.x * metrics.headHalfWidth, y: shaftEnd.y - normal.y * metrics.headHalfWidth)
        )
    }

    /// `value` kept `inset` inside `lower...upper`; the middle when the span is too small.
    private static func clamp(_ value: CGFloat, _ lower: CGFloat, _ upper: CGFloat, inset: CGFloat) -> CGFloat {
        guard upper - lower > inset * 2 else { return (lower + upper) / 2 }
        return min(max(value, lower + inset), upper - inset)
    }

    private static func dot(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        a.x * b.x + a.y * b.y
    }

    static func normalized(_ vector: CGPoint) -> CGPoint {
        let length = (vector.x * vector.x + vector.y * vector.y).squareRoot()
        guard length > 0 else { return .zero }
        return CGPoint(x: vector.x / length, y: vector.y / length)
    }
}
