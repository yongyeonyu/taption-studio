import CoreGraphics
import Foundation
import TaptionCoreEngine

/// - `frameJumpValue`: a horizontal drag steps the 프레임 이동 popup's frame number
/// - `cancelFrameJump`: one-finger single tap immediately dismisses the popup,
///   mutating nothing
/// - `shippedTrackpadContract`: everything the touch widget already owns
typealias VideoFrameJumpTrackpadRoute = TaptionCoreEngine.VideoFrameJumpTrackpadRoute

/// Presentation-scoped routing gate and drag mapping for the 프레임 이동 popup.
///
/// Owner (build 36): while that popup is up, a horizontal trackpad drag must
/// adjust the frame number and the first single tap outside the card must cancel
/// immediately. The popup installs no double-tap recognizer, so dismissal never
/// waits for a second tap and the consumed tap cannot reach the editor below.
///
/// Same shape as `SubtitleSplitTrackpadHandleRoutingPolicy`: a pure
/// `(isPresented, input) -> route` gate that yields `.shippedTrackpadContract`
/// everywhere else, so dismissing the popup restores every shipped pad contract
/// with no second source of truth. This owner decides only where an
/// already-classified input goes and how many discrete frames a drag is worth;
/// the mutation itself still runs through the popup's existing
/// `VideoFrameJumpDraftState.step` path (the same one `<` / `>` use) and the
/// commit still runs through the popup's explicit 확인 closure. Nothing here can
/// commit.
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
        if input == .doubleTap {
            return .shippedTrackpadContract
        }
        return TaptionCoreEngine.VideoFrameJumpTrackpadRouting.route(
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
        if input == .doubleTap {
            return .shippedTrackpadContract
        }
        return TaptionCoreEngine.VideoFrameJumpTrackpadRouting.route(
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

    /// Whether a 취소 callback still belongs to the currently presented popup.
    ///
    /// The tap now dismisses immediately, but the presentation token remains the
    /// editor's final stale-callback guard if another action resolved the popup
    /// first. Only the presentation that issued a cancellation may be dismissed
    /// by it.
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
