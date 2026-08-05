import CoreGraphics
import Foundation
import TaptionCoreEngine

/// - `frameJumpValue`: a horizontal drag steps the 프레임 이동 popup's frame number
/// - `cancelFrameJump`: one-finger single tap dismisses the popup, mutating nothing
/// - `confirmFrameJump`: one-finger double tap applies through the popup's 확인 path
/// - `shippedTrackpadContract`: everything the touch widget already owns
typealias VideoFrameJumpTrackpadRoute = TaptionCoreEngine.VideoFrameJumpTrackpadRoute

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
        TaptionCoreEngine.VideoFrameJumpTrackpadRouting.route(
            isFrameJumpPopupPresented: isFrameJumpPopupPresented,
            input: input
        )
    }

    /// The gate as the popup asks it: the popup routes an input only while it is
    /// the presentation that owns the pad.
    static func route(
        presentation: TouchWidgetTrackpadPresentation,
        input: TouchWidgetTrackpadInputKind
    ) -> VideoFrameJumpTrackpadRoute {
        TaptionCoreEngine.VideoFrameJumpTrackpadRouting.route(
            presentation: presentation,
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

    /// Whether a 취소 that one popup presentation scheduled on the single-tap
    /// debounce may still run.
    ///
    /// The dismissal fires one `doubleTapInterval` after the tap, so its work
    /// item can outlive the presentation that scheduled it: 확인, the OK button
    /// or another request can resolve the popup first, and a new popup can even
    /// be opened inside that same window. Only the presentation that scheduled
    /// a dismissal may be dismissed by it.
    ///
    /// Identity, never value: two presentations opened on the same frame carry
    /// identical frame numbers, so a value-equality guard would let a stale
    /// dismissal resolve a fresh popup and roll the playhead back over a jump
    /// the user already committed.
    static func allowsDebouncedCancel(
        scheduledPresentation: UUID,
        presentedPresentation: UUID?
    ) -> Bool {
        TaptionCoreEngine.VideoFrameJumpTrackpadRouting.allowsDebouncedCancel(
            scheduledPresentation: scheduledPresentation,
            presentedPresentation: presentedPresentation
        )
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
        TaptionCoreEngine.VideoFrameJumpTrackpadRouting.frameStepDelta(
            translationX: translationX,
            pointsPerStep: pointsPerStep
        )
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
        TaptionCoreEngine.VideoFrameJumpTrackpadRouting.targetFrame(
            anchorFrame: anchorFrame,
            translationX: translationX,
            totalFrames: totalFrames,
            pointsPerStep: pointsPerStep
        )
    }
}
