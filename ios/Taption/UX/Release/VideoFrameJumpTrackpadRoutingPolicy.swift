import CoreGraphics
import Foundation

nonisolated enum VideoFrameJumpTrackpadRoute: Equatable, Sendable {
    /// A horizontal drag steps the 프레임 이동 popup's frame number.
    case frameJumpValue
    /// One-finger single tap dismisses the popup, mutating nothing.
    case cancelFrameJump
    /// One-finger double tap applies through the popup's own 확인 path.
    case confirmFrameJump
    /// Everything the touch widget already owns: scrub, shuttle, slice and the
    /// multi-finger taps (undo/redo, tab timing).
    case shippedTrackpadContract
}

/// Presentation-scoped routing gate and drag mapping for the 프레임 이동 popup.
///
/// Owner (build 36): while that popup is up, a horizontal trackpad drag must
/// adjust the frame number, a single tap must cancel and a double tap must
/// confirm — the same three claims the 자막 분할 dialog already makes.
///
/// Same shape as `SubtitleSplitTrackpadHandleRoutingPolicy`: a pure
/// `(isPresented, input) -> route` gate that yields `.shippedTrackpadContract`
/// everywhere else, so dismissing the popup restores every shipped pad contract
/// with no second source of truth. This owner decides only where an
/// already-classified input goes and how many discrete frames a drag is worth;
/// the mutation itself still runs through the popup's existing
/// `VideoFrameJumpDraftState.step` path (the same one `<` / `>` use) and the
/// commit still runs through the popup's 확인 closure. Nothing here can commit.
///
/// Priority against the other gates is owned by
/// `TouchWidgetTrackpadPresentationPolicy`; only one popup can be presented at a
/// time.
nonisolated enum VideoFrameJumpTrackpadRoutingPolicy {
    /// One frame per trackpad detent, using the precise-scrub base interval
    /// (pointsPerFrame × slowdown factor = 16 pt) — the same interval the 자막
    /// 분할 handle steps on, so a detent costs the same everywhere on the pad.
    /// Derived, not invented.
    static let pointsPerFrameStep: CGFloat = TrackpadFrameDetentPolicy.preciseScrubPointsPerFrame

    static func route(
        isFrameJumpPopupPresented: Bool,
        input: TouchWidgetTrackpadInputKind
    ) -> VideoFrameJumpTrackpadRoute {
        guard isFrameJumpPopupPresented else { return .shippedTrackpadContract }
        switch input {
        case .drag:
            return .frameJumpValue
        case .tap:
            return .cancelFrameJump
        case .doubleTap:
            return .confirmFrameJump
        case .twoFinger:
            return .shippedTrackpadContract
        }
    }

    /// The gate as the popup asks it: the popup routes an input only while it is
    /// the presentation that owns the pad.
    static func route(
        presentation: TouchWidgetTrackpadPresentation,
        input: TouchWidgetTrackpadInputKind
    ) -> VideoFrameJumpTrackpadRoute {
        route(
            isFrameJumpPopupPresented: presentation == .videoFrameJump,
            input: input
        )
    }

    static func routesDragToFrameJumpValue(
        presentation: TouchWidgetTrackpadPresentation
    ) -> Bool {
        route(presentation: presentation, input: .drag) == .frameJumpValue
    }

    static func routesTapToFrameJumpCancel(
        presentation: TouchWidgetTrackpadPresentation
    ) -> Bool {
        route(presentation: presentation, input: .tap) == .cancelFrameJump
    }

    static func routesDoubleTapToFrameJumpConfirm(
        presentation: TouchWidgetTrackpadPresentation
    ) -> Bool {
        route(presentation: presentation, input: .doubleTap) == .confirmFrameJump
    }

    /// Discrete frame steps for a continuous horizontal drag translation.
    ///
    /// Truncates toward zero exactly like `TrackpadFrameDetentPolicy`'s frame
    /// mapping, so travel that has not yet paid a full interval moves nothing,
    /// and `nil` (rather than a guessed 0) marks an input that cannot be
    /// trusted.
    static func frameStepDelta(
        translationX: CGFloat,
        pointsPerStep: CGFloat = Self.pointsPerFrameStep
    ) -> Int? {
        guard translationX.isFinite,
              pointsPerStep.isFinite,
              pointsPerStep > 0 else {
            return nil
        }
        let rawSteps = translationX / pointsPerStep
        guard rawSteps.isFinite, abs(rawSteps) < CGFloat(Int.max / 2) else {
            return nil
        }
        return Int(rawSteps.rounded(.towardZero))
    }

    /// Frame for a drag, clamped to the popup's own valid range (`0...totalFrames`,
    /// the range its `0-N` label advertises and its `<` / `>` buttons stop at).
    /// `nil` means the caller must leave the number where it is.
    ///
    /// Deliberately not `TrackpadFrameDetentPolicy.resolvedFrame`, which shares
    /// the interval and the truncation but clamps to the last frame INDEX
    /// (`totalFrames - 1`) and fails closed behind the fixed-detent A/B flag.
    /// A popup control must reach every value it advertises, and must not stop
    /// working because a scrub experiment is switched off.
    static func targetFrame(
        anchorFrame: Int,
        translationX: CGFloat,
        totalFrames: Int,
        pointsPerStep: CGFloat = Self.pointsPerFrameStep
    ) -> Int? {
        guard totalFrames > 0,
              let steps = frameStepDelta(
                  translationX: translationX,
                  pointsPerStep: pointsPerStep
              ) else {
            return nil
        }
        return max(0, min(totalFrames, anchorFrame + steps))
    }
}
