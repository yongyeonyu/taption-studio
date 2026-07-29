import CoreGraphics
import Foundation

/// Shape of the red playhead grip ("빨콩").
///
/// Owner 668, two instructions on the same pixel:
/// - "이거 더블탭 후 드래그 모드라고 알 수 있어야 할 것 같은데 빨콩을 원에서
///   가로 타원으로 바꿀까?" — shuttle engaged.
/// - "터치위젯을 꾹 눌러서 정밀 탐색 모드로 들어가면 빨콩을 네모로 만들어줘" —
///   precise scrub engaged.
///
/// Because two independent modes now write one pixel, the decision lives in ONE
/// pure function. Neither mode is allowed to reshape the knob on its own.
nonisolated enum PlayheadKnobShape: String, Equatable, Sendable, CaseIterable {
    /// Idle: the shipped circle.
    case circle
    /// Trackpad shuttle: wide, because the finger is choosing a left/right SPEED.
    case horizontalEllipse = "horizontal_ellipse"
    /// Precise scrub: square, because the finger is stepping frames.
    case square
}

nonisolated enum PlayheadKnobShapePolicy {
    /// Shipped resting diameter of the red grip.
    static let restingDiameter: CGFloat = 8

    /// The shuttle bean is the same height, 2.5x the width. Wide enough to read
    /// as "this moves sideways" at a glance without growing the knob's vertical
    /// footprint into the clip/subtitle lanes it sits between.
    static let shuttleWidth: CGFloat = restingDiameter * 2.5

    /// A square only reads as a square if its corners survive. At the resting
    /// 8pt the corners are ~1pt of ink, so the precise-mode knob is a touch
    /// larger; it still fits inside the 14pt marker diameter above it.
    static let preciseSide: CGFloat = 10
    static let preciseCornerRadius: CGFloat = 1.5

    /// Resolution order. The two modes are mutually exclusive at the gesture
    /// layer (`TimelineTrackpadTouchSurface` routes a held double-tap tail to
    /// the shuttle and returns before the precise-hold path can run), so this
    /// ordering can only ever be exercised by a future regression — which is
    /// exactly why it is defined instead of left to whichever writer ran last.
    /// The shuttle wins because it is the mode that keeps moving the timeline
    /// on its own.
    static func shape(isShuttling: Bool, isPreciseScrubbing: Bool) -> PlayheadKnobShape {
        if isShuttling { return .horizontalEllipse }
        if isPreciseScrubbing { return .square }
        return .circle
    }

    static func size(for shape: PlayheadKnobShape) -> CGSize {
        switch shape {
        case .circle:
            return CGSize(width: restingDiameter, height: restingDiameter)
        case .horizontalEllipse:
            return CGSize(width: shuttleWidth, height: restingDiameter)
        case .square:
            return CGSize(width: preciseSide, height: preciseSide)
        }
    }

    /// The same shape's size, rescaled to a knob whose resting (idle-circle)
    /// diameter differs from the red grip's `restingDiameter` — e.g. the
    /// green resting-selection bean, which is drawn at
    /// `PlayheadVisualState.subtitleTrackMarkerDiameter` instead of 8pt.
    ///
    /// Both axes are multiplied by the same factor, so the shipped ratios
    /// (2.5x-wide ellipse, 1:1 square) are identical to `size(for:)` — only
    /// the overall scale changes. This keeps every playhead knob answering
    /// to the one shape decision instead of each caller re-deriving its own
    /// proportions.
    static func size(
        for shape: PlayheadKnobShape,
        scaledToRestingDiameter targetRestingDiameter: CGFloat
    ) -> CGSize {
        let scale = targetRestingDiameter / restingDiameter
        let base = size(for: shape)
        return CGSize(width: base.width * scale, height: base.height * scale)
    }

    /// Every non-idle shape is strictly wider than, or as wide as, the circle,
    /// so a mode change can never make the knob harder to see.
    static var everyModeShapeIsAtLeastAsLargeAsResting: Bool {
        PlayheadKnobShape.allCases.allSatisfy { shape in
            let size = size(for: shape)
            return size.width >= restingDiameter && size.height >= restingDiameter
        }
    }
}
