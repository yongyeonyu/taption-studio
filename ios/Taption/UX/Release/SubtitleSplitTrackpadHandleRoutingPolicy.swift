import CoreGraphics
import Foundation

/// Which touch-widget input the routing gate is being asked about.
///
/// Only a DRAG can ever be claimed by the split handle. Taps and multi-finger
/// gestures keep their shipped `TimelineTrackpadGesturePolicy` meaning while the
/// dialog is up (single tap cancels, double tap confirms, two-finger
/// slice/undo/redo unchanged), which is why they are spelled out here instead of
/// being left implicit.
nonisolated enum TouchWidgetTrackpadInputKind: Equatable, Sendable {
    case drag
    /// One-finger single tap.
    case tap
    /// One-finger double tap. Spelled separately from `tap` because the Home
    /// recent-list gate claims it (open the highlighted project) while the
    /// split-dialog gate must keep leaving it to the shipped contract.
    case doubleTap
    case twoFinger
}

nonisolated enum SubtitleSplitTrackpadRoute: Equatable, Sendable {
    /// The 자막 분할 dialog's handle consumes the drag.
    case splitHandle
    /// Everything the touch widget already owns: scrub, shuttle, slice, taps.
    case shippedTrackpadContract
}

/// The 자막 분할 dialog handle as the touch widget needs to see it: the character
/// split index it sits on, and the length that bounds it.
nonisolated struct SubtitleSplitTrackpadHandleState: Equatable, Sendable {
    let cursor: Int
    let textLength: Int
}

/// Presentation-scoped routing gate and drag mapping for the 자막 분할 dialog
/// handle.
///
/// Owner (build 34): dragging the touch widget must move the split handle
/// exactly as dragging the diamond does. This owner decides only two things —
/// whether a drag belongs to the handle, and how many discrete steps it is worth
/// — so the mutation itself still runs through the dialog's existing cursor path
/// (`SubtitleSplitDraftState.updatingTextCursor`). Nothing here can commit; the
/// confirm button remains the single undoable mutation.
///
/// `TimelineTrackpadGesturePolicy` is deliberately untouched. Its constants
/// still classify the gesture; this gate only decides where the already-resolved
/// drag is delivered.
nonisolated enum SubtitleSplitTrackpadHandleRoutingPolicy {
    /// One handle step per trackpad detent, using the precise-scrub base
    /// interval (pointsPerFrame × slowdown factor = 16 pt).
    ///
    /// Derived, not invented — but note the live scrub additionally divides
    /// this constant by the user's precise-scrub rate setting (default 0.5 →
    /// 32 pt/frame), which the handle mapping deliberately does not: character
    /// stepping keeps one fixed feel regardless of that frame-rate preference,
    /// so the two paths coincide only at rate 1.0.
    static let pointsPerHandleStep: CGFloat = TrackpadFrameDetentPolicy.preciseScrubPointsPerFrame

    static func route(
        isSplitDialogPresented: Bool,
        input: TouchWidgetTrackpadInputKind
    ) -> SubtitleSplitTrackpadRoute {
        guard isSplitDialogPresented, input == .drag else {
            return .shippedTrackpadContract
        }
        return .splitHandle
    }

    static func routesDragToSplitHandle(isSplitDialogPresented: Bool) -> Bool {
        route(
            isSplitDialogPresented: isSplitDialogPresented,
            input: .drag
        ) == .splitHandle
    }

    /// Discrete handle steps for a continuous drag translation.
    ///
    /// Truncates toward zero exactly like `TrackpadFrameDetentPolicy`'s frame
    /// mapping, so travel that has not yet paid a full interval moves nothing,
    /// and `nil` (rather than a guessed 0) marks an input that cannot be trusted.
    static func handleStepDelta(
        translationX: CGFloat,
        pointsPerStep: CGFloat = Self.pointsPerHandleStep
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

    /// Handle position for a drag, clamped to the same bounds the dialog's
    /// `<` / `>` buttons stop at (`SubtitleTextSlice.characterSplitIndex`).
    /// `nil` means the caller must leave the handle where it is.
    static func targetCursor(
        anchorCursor: Int,
        translationX: CGFloat,
        textLength: Int,
        pointsPerStep: CGFloat = Self.pointsPerHandleStep
    ) -> Int? {
        guard textLength > 0,
              let steps = handleStepDelta(
                  translationX: translationX,
                  pointsPerStep: pointsPerStep
              ) else {
            return nil
        }
        return max(0, min(textLength, anchorCursor + steps))
    }
}
