import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// The tutorial connector at the placements the tour meets: the head lies on the
/// shaft's end tangent, the tip stays outside the spotlight, the shaft stops at the
/// head's base, and a card over the target draws nothing rather than a wrong arrow.
struct HelpConnectorGeometryTests {
    private let metrics = HelpTourChromeMetrics.standard
    private let target = CGRect(x: 160, y: 400, width: 80, height: 48)

    /// One card per side, each offset along the target's edge so the tail is clamped
    /// and the shaft bends; a straight line would hide a chord-based head's skew.
    private var placements: [(HelpCoreTutorialCardLayout.Side, CGRect)] {
        [
            (.above, CGRect(x: 240, y: 120, width: 342, height: 200)),
            (.below, CGRect(x: 300, y: 520, width: 342, height: 200)),
            (.leading, CGRect(x: -300, y: 40, width: 360, height: 200)),
            (.trailing, CGRect(x: 320, y: 560, width: 360, height: 200)),
        ]
    }

    private func angle(_ v: CGPoint) -> CGFloat { atan2(v.y, v.x) }

    private func angleDifference(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        var delta = abs(angle(a) - angle(b)).truncatingRemainder(dividingBy: 2 * .pi)
        if delta > .pi { delta = 2 * .pi - delta }
        return delta
    }

    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot()
    }

    @Test func theHeadLiesOnTheShaftsEndTangentForEverySide() throws {
        for (side, card) in placements {
            let geometry = try #require(HelpConnectorGeometry.connector(card: card, target: target, side: side, metrics: metrics))
            // Numeric tangent: a short step back from the shaft's end.
            let end = geometry.shaftPoint(at: 1)
            let back = geometry.shaftPoint(at: 1 - 1e-4)
            let numeric = CGPoint(x: end.x - back.x, y: end.y - back.y)
            #expect(angleDifference(numeric, geometry.headDirection) < 1e-3, "\(side)")
            #expect(angleDifference(geometry.shaftTangent(at: 1), geometry.headDirection) < 1e-6, "\(side)")
            // The tail is clamped off the target's centre line, so the shaft really bends here.
            let offAxis = side == .above || side == .below ? geometry.tail.x - geometry.tip.x : geometry.tail.y - geometry.tip.y
            #expect(abs(offAxis) > 20, "\(side)")
        }
    }

    @Test func theTipStopsJustOutsideTheSpotlight() throws {
        let spotlight = HelpConnectorGeometry.spotlight(around: target, metrics: metrics)
        for (side, card) in placements {
            let geometry = try #require(HelpConnectorGeometry.connector(card: card, target: target, side: side, metrics: metrics))
            #expect(!spotlight.contains(geometry.tip), "\(side)")
            #expect(!target.contains(geometry.tip), "\(side)")
            let gap: CGFloat
            switch side {
            case .above: gap = spotlight.minY - geometry.tip.y
            case .below: gap = geometry.tip.y - spotlight.maxY
            case .leading: gap = spotlight.minX - geometry.tip.x
            case .trailing: gap = geometry.tip.x - spotlight.maxX
            case .center: gap = -1
            }
            #expect(abs(gap - metrics.tipGap) < 1e-9, "\(side)")
        }
    }

    @Test func theShaftEndsAtTheHeadsBase() throws {
        for (side, card) in placements {
            let geometry = try #require(HelpConnectorGeometry.connector(card: card, target: target, side: side, metrics: metrics))
            let base = CGPoint(x: (geometry.headLeft.x + geometry.headRight.x) / 2, y: (geometry.headLeft.y + geometry.headRight.y) / 2)
            #expect(distance(base, geometry.shaftEnd) < 1e-9, "\(side)")
            #expect(abs(distance(geometry.shaftEnd, geometry.tip) - metrics.headLength) < 1e-9, "\(side)")
            #expect(abs(distance(geometry.headLeft, geometry.headRight) - metrics.headHalfWidth * 2) < 1e-9, "\(side)")
            #expect(geometry.headTriangle.count == 3)
        }
    }

    @Test func theConnectorLeavesTheCardAndEntersTheTargetPerpendicularly() throws {
        for (side, card) in placements {
            let geometry = try #require(HelpConnectorGeometry.connector(card: card, target: target, side: side, metrics: metrics))
            let start = geometry.shaftTangent(at: 0)
            let axis = geometry.headDirection
            #expect(angleDifference(start, axis) < 1e-9, "\(side)")
            switch side {
            case .above:
                #expect(abs(geometry.tail.y - (card.maxY + metrics.cardStandoff)) < 1e-9)
                #expect(geometry.tail.x >= card.minX + metrics.tailInset && geometry.tail.x <= card.maxX - metrics.tailInset)
            case .below:
                #expect(abs(geometry.tail.y - (card.minY - metrics.cardStandoff)) < 1e-9)
            case .leading:
                #expect(abs(geometry.tail.x - (card.maxX + metrics.cardStandoff)) < 1e-9)
                #expect(geometry.tail.y >= card.minY + metrics.tailInset && geometry.tail.y <= card.maxY - metrics.tailInset)
            case .trailing:
                #expect(abs(geometry.tail.x - (card.minX - metrics.cardStandoff)) < 1e-9)
            case .center:
                Issue.record("a target never places the card at the centre")
            }
        }
    }

    /// A fallback placement that covers part of the target, as
    /// `HelpCoreTutorialCardLayout.place` returns on a crowded phone, draws no connector.
    @Test func aCardOverTheSpotlightDrawsNoConnector() {
        let covering = CGRect(x: 24, y: 380, width: 342, height: 200)
        #expect(HelpConnectorGeometry.connector(card: covering, target: target, side: .above, metrics: metrics) == nil)
        // Touching the spotlight's 8 pt inset, not the target itself, is still too close.
        let grazing = CGRect(x: 24, y: 200, width: 342, height: 196)
        #expect(HelpConnectorGeometry.connector(card: grazing, target: target, side: .above, metrics: metrics) == nil)
        #expect(HelpConnectorGeometry.connector(card: covering, target: target, side: .center, metrics: metrics) == nil)
    }

    @Test func tooLittleRoomForAShaftAndAHeadDrawsNoConnector() {
        // Clear of the spotlight by 10 pt: less than head (12) + minimum shaft (8) + standoff + gap.
        let tight = CGRect(x: 24, y: 182, width: 342, height: 200)
        #expect(HelpConnectorGeometry.connector(card: tight, target: target, side: .above, metrics: metrics) == nil)
        // A card below the target but declared above it points the wrong way: nothing.
        let inverted = CGRect(x: 24, y: 600, width: 342, height: 200)
        #expect(HelpConnectorGeometry.connector(card: inverted, target: target, side: .above, metrics: metrics) == nil)
    }

    /// The defect this geometry replaces: the old arrow angled its head along the
    /// chord from tail to tip, while the shaft arrived along its end tangent. With a
    /// clamped tail the two differ by tens of degrees, so a chord-based head fails the
    /// tangent check the real head passes.
    @Test func aChordBasedHeadWouldBeSkewedOffTheShaft() throws {
        let card = CGRect(x: 240, y: 120, width: 342, height: 200)
        let geometry = try #require(HelpConnectorGeometry.connector(card: card, target: target, side: .above, metrics: metrics))
        let chord = CGPoint(x: geometry.tip.x - geometry.tail.x, y: geometry.tip.y - geometry.tail.y)
        let skew = angleDifference(chord, geometry.shaftTangent(at: 1))
        #expect(skew > 0.2, "chord skew \(skew) rad")
        #expect(angleDifference(geometry.headDirection, geometry.shaftTangent(at: 1)) < 1e-9)
    }
}
