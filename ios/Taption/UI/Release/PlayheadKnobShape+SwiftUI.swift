import SwiftUI

extension PlayheadKnobShape {
    /// The single place a resolved knob shape becomes geometry.
    ///
    /// `AnyShape` (iOS 16+, the project targets 18) keeps one view node in the
    /// overlay's `ZStack` across all three modes: only the shape's path and the
    /// `.frame` change, so a mode switch is a redraw, not a structural identity
    /// change that would tear down and remount the knob.
    var swiftUIShape: AnyShape {
        switch self {
        case .circle, .horizontalEllipse:
            // A circle IS the equal-sided ellipse, so idle and shuttle share one
            // path type and differ only by the policy's width.
            return AnyShape(Ellipse())
        case .square:
            return AnyShape(
                RoundedRectangle(
                    cornerRadius: PlayheadKnobShapePolicy.preciseCornerRadius,
                    style: .continuous
                )
            )
        }
    }
}
