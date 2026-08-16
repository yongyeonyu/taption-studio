import CoreGraphics
import Foundation

/// App-run-only search mode selected by the transport play button or by an
/// actual touch-widget search gesture. The store intentionally never persists
/// this value: every app launch starts in normal x1 navigation.
nonisolated enum PlaybackSearchMode: String, Equatable, Sendable, CaseIterable {
    case normal
    case fast
    case precise

    var next: Self {
        switch self {
        case .normal: .fast
        case .fast: .precise
        case .precise: .normal
        }
    }

    /// A stationary hold on the touch widget is a direct x0.5 toggle. Keep it
    /// separate from `next`, which remains the transport button's three-state
    /// normal -> fast -> precise cycle.
    var touchWidgetLongPressDestination: Self {
        switch self {
        case .normal, .fast: .precise
        case .precise: .normal
        }
    }

    /// Crossing the held-double-tap horizontal dead zone is a direct fast-mode
    /// toggle. Keep it separate from `next` and the stationary-hold x0.5
    /// transition so each physical gesture has one unambiguous destination.
    var touchWidgetFastSearchDestination: Self {
        switch self {
        case .normal, .precise: .fast
        case .fast: .normal
        }
    }

    var playIconScale: CGSize {
        switch self {
        case .normal: CGSize(width: 1, height: 1)
        case .fast: CGSize(width: 1, height: 0.5)
        case .precise: CGSize(width: 0.5, height: 1)
        }
    }
}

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

    /// Owner, on the 671 device: "타원이 크다. 원래 원 사이즈 폭에 맞춰서" —
    /// the ellipse must not outgrow the circle it replaces. Same width as the
    /// resting circle, flattened vertically, so the shape change reads without
    /// the knob getting bigger.
    static let shuttleWidth: CGFloat = restingDiameter
    static let shuttleHeight: CGFloat = 5

    /// Owner, same pass: "네모 변경도 조금 줄여줘." One point down from the
    /// first cut; corners still survive at this size.
    static let preciseSide: CGFloat = 9
    static let preciseCornerRadius: CGFloat = 1.5

    /// Resolution order. The two modes are mutually exclusive at the gesture
    /// layer (`TimelineTrackpadTouchSurface` routes a held double-tap tail to
    /// the shuttle and returns before the precise-hold path can run), so this
    /// ordering can only ever be exercised by a future regression — which is
    /// exactly why it is defined instead of left to whichever writer ran last.
    /// The shuttle wins because it is the mode that keeps moving the timeline
    /// on its own.
    static func shape(
        selectedMode: PlaybackSearchMode = .normal,
        isShuttling: Bool,
        isPreciseScrubbing: Bool,
        shuttleRate: Double = 0,
        preciseScrubRate: CGFloat = TrackpadPreciseScrubRatePolicy.initialRate
    ) -> PlayheadKnobShape {
        if selectedMode == .fast { return .horizontalEllipse }
        if selectedMode == .precise { return .square }
        // Shuttle rate is the single shape input: x1 remains the familiar
        // circle, then the same value that drives the guide continuously
        // flattens the grip through the intermediate steps to x6.
        if isShuttling, abs(shuttleRate) > 1.000_001 { return .horizontalEllipse }
        if isPreciseScrubbing, preciseScrubRate < 0.999 { return .square }
        return .circle
    }

    static func size(
        for shape: PlayheadKnobShape,
        shuttleRate: Double = 0,
        preciseScrubRate: CGFloat = 1
    ) -> CGSize {
        switch shape {
        case .circle:
            return CGSize(width: restingDiameter, height: restingDiameter)
        case .horizontalEllipse:
            // 1x starts circular; rate growth progressively flattens to the
            // full 6x ellipse without growing outside the resting footprint.
            let progress = max(0, min(1, (abs(shuttleRate) - 1) / 5))
            return CGSize(
                width: shuttleWidth,
                height: restingDiameter - (restingDiameter - shuttleHeight) * CGFloat(progress)
            )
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
    /// (circle-width flattened ellipse, 1:1 square) are identical to `size(for:)` — only
    /// the overall scale changes. This keeps every playhead knob answering
    /// to the one shape decision instead of each caller re-deriving its own
    /// proportions.
    static func size(
        for shape: PlayheadKnobShape,
        scaledToRestingDiameter targetRestingDiameter: CGFloat,
        shuttleRate: Double = 0,
        preciseScrubRate: CGFloat = 1
    ) -> CGSize {
        let scale = targetRestingDiameter / restingDiameter
        let base = size(
            for: shape,
            shuttleRate: shuttleRate,
            preciseScrubRate: preciseScrubRate
        )
        return CGSize(width: base.width * scale, height: base.height * scale)
    }

    /// Owner contract after the 671 device pass: a mode change may reshape the
    /// knob but must not grow it — nothing exceeds the resting footprint by
    /// more than a single point in any axis, so the knob never bleeds into the
    /// lanes around it.
    static var noModeShapeOutgrowsTheRestingFootprint: Bool {
        PlayheadKnobShape.allCases.allSatisfy { shape in
            let size = size(for: shape)
            return size.width <= restingDiameter + 1 && size.height <= restingDiameter + 1
        }
    }
}

extension PlayheadKnobShape {
    func cornerRadius(preciseScrubRate: CGFloat) -> CGFloat {
        guard self == .square else { return 99 }
        return TrackpadPreciseScrubRatePolicy.cornerRadius(
            for: preciseScrubRate,
            side: PlayheadKnobShapePolicy.preciseSide
        )
    }
}

nonisolated enum PlayheadShuttleRateLabelPolicy {
    static func text(rate: Double, isShuttling: Bool) -> String? {
        guard isShuttling, rate.isFinite, rate != 0 else { return nil }
        let halfSteps = Int((abs(rate) * 2).rounded())
        guard halfSteps > 0 else { return nil }
        if halfSteps.isMultiple(of: 2) {
            return "x\(halfSteps / 2)"
        }
        return "x\(halfSteps / 2).5"
    }
}

/// One visible rate label for both playhead-motion modes.  The transport guide
/// and the red knob read the same store, so a rate can never be shown for one
/// mode while geometry follows the other.
nonisolated enum PlayheadKnobRateLabelPolicy {
    static func text(
        shuttleRate: Double,
        isShuttling: Bool,
        preciseScrubRate: CGFloat,
        isPreciseScrubbing: Bool
    ) -> String? {
        if let shuttle = PlayheadShuttleRateLabelPolicy.text(
            rate: shuttleRate,
            isShuttling: isShuttling
        ) {
            return shuttle
        }
        guard isPreciseScrubbing else { return nil }
        return TrackpadPreciseScrubRatePolicy.label(for: preciseScrubRate)
    }
}
