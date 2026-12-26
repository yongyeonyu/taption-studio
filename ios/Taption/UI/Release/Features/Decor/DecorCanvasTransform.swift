import CoreGraphics
import FinalierDecorKit
import Foundation

/// Screen-space geometry shared by the selection drawing and touch routing.
/// Size and rotation are in points and degrees. Only the final transform uses
/// normalized project coordinates, including for non-square video.
nonisolated struct DecorCanvasTransform {
    enum Handle: Equatable {
        case corner(Int)
        case rotation
    }

    struct Selection {
        let center: CGPoint
        let corners: [CGPoint]
        let rotationStem: CGPoint
        let rotationKnob: CGPoint

        func handle(at point: CGPoint) -> Handle? {
            // Leave the middle of even the smallest sticker available to move.
            if hypot(point.x - rotationKnob.x, point.y - rotationKnob.y) <= 21 { return .rotation }
            for (index, p) in corners.enumerated() where hypot(point.x - p.x, point.y - p.y) <= 22 {
                return .corner(index)
            }
            return nil
        }
    }

    let canvas: CGSize
    /// Measured once at touch-down. No text layout or stroke normalization
    /// is required to calculate a new handle position.
    let naturalSize: CGSize

    func center(of transform: DecorTransform) -> CGPoint {
        CGPoint(x: transform.centerX * canvas.width, y: transform.centerY * canvas.height)
    }

    func selection(_ transform: DecorTransform) -> Selection {
        let c = center(of: transform)
        let w = max(23, naturalSize.width * transform.scale / 2 + 6)
        let h = max(23, naturalSize.height * transform.scale / 2 + 6)
        let radians = transform.rotationDegrees * .pi / 180
        let cosine = cos(radians), sine = sin(radians)
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: c.x + x * cosine - y * sine, y: c.y + x * sine + y * cosine)
        }
        let corners = [point(-w, -h), point(w, -h), point(w, h), point(-w, h)]
        let sides = [
            (point(0, -h), point(0, -h - 36)),
            (point(0, h), point(0, h + 36)),
            (point(w, 0), point(w + 36, 0)),
            (point(-w, 0), point(-w - 36, 0))
        ]
        let visible = CGRect(origin: .zero, size: canvas).insetBy(dx: 12, dy: 12)
        let knob = sides.first { visible.contains($0.1) } ?? sides[0]
        return Selection(center: c, corners: corners, rotationStem: knob.0, rotationKnob: knob.1)
    }

    /// Project the drag onto the rotated diagonal. The opposite corner stays
    /// put while the original aspect ratio and horizontal flip are preserved.
    func resize(_ start: DecorTransform, corner: Int, delta: CGPoint) -> DecorTransform {
        guard (0..<4).contains(corner) else { return start }
        // Use the artwork diagonal, excluding the constant selection padding
        // and minimum touch box. A 50% diagonal drag must grow the art by 50%.
        let dx = (corner == 0 || corner == 3 ? -naturalSize.width : naturalSize.width)
        let dy = (corner < 2 ? -naturalSize.height : naturalSize.height)
        let radians = start.rotationDegrees * .pi / 180
        let x = dx * cos(radians) - dy * sin(radians)
        let y = dx * sin(radians) + dy * cos(radians)
        let lengthSquared = x * x + y * y
        guard lengthSquared > 0 else { return start }
        var next = start
        next.scale += (delta.x * x + delta.y * y) / lengthSquared
        next = next.normalized()
        // Translate by half the actual growth, including when scale is
        // clamped. The fixed point belongs to the content, even for tiny art.
        let halfGrowth = (next.scale - start.scale) / 2
        next.centerX += x * halfGrowth / canvas.width
        next.centerY += y * halfGrowth / canvas.height
        return next.normalized()
    }

    func rotate(_ start: DecorTransform, from origin: CGPoint, to point: CGPoint) -> DecorTransform {
        let c = center(of: start)
        guard hypot(point.x - c.x, point.y - c.y) > 2 else { return start }
        var next = start
        let angle = atan2(point.y - c.y, point.x - c.x) - atan2(origin.y - c.y, origin.x - c.x)
        next.rotationDegrees = Self.rotation(from: start.rotationDegrees, delta: angle)
        return next.normalized()
    }

    struct Pair {
        let first: CGPoint
        let second: CGPoint
        var midpoint: CGPoint { CGPoint(x: (first.x + second.x) / 2, y: (first.y + second.y) / 2) }
        var distance: CGFloat { hypot(second.x - first.x, second.y - first.y) }
        var angle: CGFloat { atan2(second.y - first.y, second.x - first.x) }
    }

    /// A single similarity transform keeps the point between the fingers
    /// under the moving midpoint, even when the pinch starts off-center.
    func combined(_ start: DecorTransform, from origin: Pair, to pair: Pair) -> DecorTransform {
        guard origin.distance > 2, pair.distance > 2 else { return start }
        var next = start
        next.scale = start.scale * pair.distance / origin.distance
        next.rotationDegrees = Self.rotation(from: start.rotationDegrees, delta: pair.angle - origin.angle)
        next = next.normalized()
        let radians = (next.rotationDegrees - start.rotationDegrees) * .pi / 180
        let ratio = next.scale / start.scale
        let c = center(of: start)
        let x = (c.x - origin.midpoint.x) * ratio, y = (c.y - origin.midpoint.y) * ratio
        next.centerX = (pair.midpoint.x + x * cos(radians) - y * sin(radians)) / canvas.width
        next.centerY = (pair.midpoint.y + x * sin(radians) + y * cos(radians)) / canvas.height
        return next.normalized()
    }

    private static func rotation(from degrees: Double, delta: CGFloat) -> Double {
        guard abs(delta) > 0.000_001 else { return degrees }
        let value = degrees + delta * 180 / .pi
        let nearest = (value / 90).rounded() * 90
        return abs(value - nearest) < 3 ? nearest : value
    }
}
