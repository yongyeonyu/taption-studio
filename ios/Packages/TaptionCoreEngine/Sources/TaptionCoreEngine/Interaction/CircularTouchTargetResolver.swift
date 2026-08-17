import CoreGraphics
import Foundation

/// Deterministic arbitration for a circular touch footprint over rectangular
/// UI targets. This type intentionally has no UIKit or SwiftUI dependency;
/// the app adapter supplies geometry in its own coordinate space.
public enum CircularTouchTargetResolver {
    /// The editor's circular touch indicator is 30pt across.
    public static let defaultTouchDiameter: CGFloat = 30
    public static let defaultTouchRadius: CGFloat = 15

    /// A hard ceiling keeps the input callback bounded even if a malformed or
    /// dense surface supplies an unexpectedly large target list.
    public static let defaultMaximumTargetCount = 256

    @frozen
    public struct TouchFootprint: Equatable, Sendable {
        public let center: CGPoint
        public let radius: CGFloat

        public init(center: CGPoint, radius: CGFloat = 15) {
            // Preserve invalid coordinates so the resolver can fail closed.
            // Substituting (0, 0) would turn a malformed touch into a real
            // hit whenever a target happens to cover the origin.
            self.center = center
            self.radius = radius.isFinite ? max(0, radius) : 0
        }

        public static func thirtyPoint(center: CGPoint) -> Self {
            Self(center: center, radius: defaultTouchRadius)
        }

    }

    @frozen
    public struct RectTarget: Equatable, Sendable {
        public let stableID: String
        public let rect: CGRect
        public let zOrder: Int

        public init(stableID: String, rect: CGRect, zOrder: Int) {
            self.stableID = stableID
            self.rect = rect.standardized
            self.zOrder = zOrder
        }
    }

    @frozen
    public struct Resolution: Equatable, Sendable {
        public let target: RectTarget
        public let intersectionArea: CGFloat

        public init(target: RectTarget, intersectionArea: CGFloat) {
            self.target = target
            self.intersectionArea = intersectionArea
        }
    }

    /// Resolves one target in O(n), with a fixed amount of work per target.
    ///
    /// The largest circle/rectangle intersection wins. Equal areas are
    /// resolved by higher z-order, then lexicographically smaller stable ID;
    /// this makes the result independent of SwiftUI/UIKit target order.
    public static func resolve(
        footprint: TouchFootprint,
        targets: [RectTarget],
        maximumTargetCount: Int = defaultMaximumTargetCount
    ) -> Resolution? {
        guard footprint.radius > 0,
              footprint.center.x.isFinite,
              footprint.center.y.isFinite else { return nil }
        let limit = min(max(0, maximumTargetCount), targets.count)
        guard limit > 0 else { return nil }

        var best: Resolution?
        for target in targets.prefix(limit) {
            let area = intersectionArea(footprint: footprint, rect: target.rect)
            guard area > 0 else { continue }
            let candidate = Resolution(target: target, intersectionArea: area)
            guard let current = best else {
                best = candidate
                continue
            }
            if isPreferred(candidate, over: current) {
                best = candidate
            }
        }
        return best
    }

    /// Convenience entry point for the app's 30pt touch indicator.
    public static func resolve(
        center: CGPoint,
        targets: [RectTarget],
        maximumTargetCount: Int = defaultMaximumTargetCount
    ) -> Resolution? {
        resolve(
            footprint: .thirtyPoint(center: center),
            targets: targets,
            maximumTargetCount: maximumTargetCount
        )
    }

    /// Returns the geometric area shared by a circle and an axis-aligned
    /// rectangle. A fixed 16-point Gauss rule is split at the circle/rectangle
    /// boundary crossings, making the result deterministic and bounded while
    /// avoiding a per-touch iterative convergence loop.
    public static func intersectionArea(
        footprint: TouchFootprint,
        rect: CGRect
    ) -> CGFloat {
        let radius = Double(footprint.radius)
        guard radius > 0,
              radius.isFinite,
              footprint.center.x.isFinite,
              footprint.center.y.isFinite else { return 0 }
        let rectangle = rect.standardized
        guard rectangle.width > 0,
              rectangle.height > 0,
              rectangle.minX.isFinite,
              rectangle.maxX.isFinite,
              rectangle.minY.isFinite,
              rectangle.maxY.isFinite else { return 0 }

        let minX = Double(rectangle.minX) - Double(footprint.center.x)
        let maxX = Double(rectangle.maxX) - Double(footprint.center.x)
        let minY = Double(rectangle.minY) - Double(footprint.center.y)
        let maxY = Double(rectangle.maxY) - Double(footprint.center.y)
        let lowerX = max(minX, -radius)
        let upperX = min(maxX, radius)
        guard lowerX < upperX else { return 0 }

        let radiusSquared = radius * radius
        let circleArea = Double.pi * radiusSquared
        if minX <= -radius, maxX >= radius,
           minY <= -radius, maxY >= radius {
            return CGFloat(circleArea)
        }

        let corners = [(minX, minY), (minX, maxY), (maxX, minY), (maxX, maxY)]
        if corners.allSatisfy({ $0 * $0 + $1 * $1 <= radiusSquared }) {
            return CGFloat((maxX - minX) * (maxY - minY))
        }

        var boundaries = [lowerX, upperX]
        for y in [minY, maxY] where abs(y) < radius {
            let span = sqrt(max(0, radiusSquared - y * y))
            boundaries.append(max(lowerX, min(upperX, -span)))
            boundaries.append(max(lowerX, min(upperX, span)))
        }
        boundaries.sort()

        var area = 0.0
        for index in 0..<(boundaries.count - 1) {
            let start = boundaries[index]
            let end = boundaries[index + 1]
            guard end > start else { continue }
            let halfWidth = (end - start) * 0.5
            let midpoint = (end + start) * 0.5
            for nodeIndex in gaussNodes.indices {
                let x = midpoint + halfWidth * gaussNodes[nodeIndex]
                let height = sqrt(max(0, radiusSquared - x * x))
                let clippedLower = max(minY, -height)
                let clippedUpper = min(maxY, height)
                if clippedUpper > clippedLower {
                    area += gaussWeights[nodeIndex]
                        * (clippedUpper - clippedLower)
                        * halfWidth
                }
            }
        }
        return CGFloat(max(0, min(circleArea, area)))
    }

    private static func isPreferred(
        _ candidate: Resolution,
        over current: Resolution
    ) -> Bool {
        let scale = max(1, max(candidate.intersectionArea, current.intersectionArea))
        let areaTieEpsilon = CGFloat.ulpOfOne * 64 * scale
        if candidate.intersectionArea > current.intersectionArea + areaTieEpsilon {
            return true
        }
        guard abs(candidate.intersectionArea - current.intersectionArea)
            <= areaTieEpsilon else {
            return false
        }
        if candidate.target.zOrder != current.target.zOrder {
            return candidate.target.zOrder > current.target.zOrder
        }
        return candidate.target.stableID < current.target.stableID
    }

    // 16-point Gauss-Legendre nodes and weights on [-1, 1].
    private static let gaussNodes: [Double] = [
        -0.09501250983763744, 0.09501250983763744,
        -0.2816035507792589, 0.2816035507792589,
        -0.4580167776572274, 0.4580167776572274,
        -0.6178762444026438, 0.6178762444026438,
        -0.755404408355003, 0.755404408355003,
        -0.8656312023878318, 0.8656312023878318,
        -0.9445750230732326, 0.9445750230732326,
        -0.9894009349916499, 0.9894009349916499
    ]

    private static let gaussWeights: [Double] = [
        0.1894506104550685, 0.1894506104550685,
        0.1826034150449236, 0.1826034150449236,
        0.16915651939500254, 0.16915651939500254,
        0.14959598881657673, 0.14959598881657673,
        0.12462897125553387, 0.12462897125553387,
        0.09515851168249278, 0.09515851168249278,
        0.06225352393864789, 0.06225352393864789,
        0.027152459411754095, 0.027152459411754095
    ]
}
