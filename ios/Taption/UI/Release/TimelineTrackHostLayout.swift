import CoreGraphics
import QuartzCore
import UIKit

struct TimelineTrackHostLayout: Equatable {
    let color: UIColor
    let topY: CGFloat
    let height: CGFloat
    let opacity: CGFloat
    let xOffset: CGFloat

    var normalizedHeight: CGFloat { max(1, height) }
    var normalizedOpacity: Float { Float(max(0, min(1, opacity))) }

    func applyStaticGeometry(to layer: CALayer) {
        layer.backgroundColor = color.cgColor
        layer.opacity = normalizedOpacity
        layer.bounds = CGRect(x: 0, y: 0, width: 1, height: normalizedHeight)
        layer.position = CGPoint(x: layer.position.x, y: topY)
    }
}
