import CoreGraphics
import Foundation

/// Which touch-widget input the routing gate is being asked about.
///
/// Spelled out per input kind because each presentation-scoped gate claims a
/// different subset: the split dialog claims the drag and both one-finger taps,
/// the Home recent-list gate claims the drag and the double tap only, and every
/// multi-finger gesture stays with the shipped `TimelineTrackpadGesturePolicy`
/// contract everywhere.
nonisolated enum TouchWidgetTrackpadInputKind: Equatable, Sendable {
    case drag
    /// One-finger single tap.
    case tap
    /// One-finger double tap. Spelled separately from `tap` because the gates
    /// give the two different meanings (split: cancel vs confirm; Home: shipped
    /// vs open the highlighted project).
    case doubleTap
    case twoFinger
}

nonisolated enum SubtitleSplitTrackpadRoute: Equatable, Sendable {
    /// The 자막 분할 dialog's handle consumes the drag.
    case splitHandle
    /// One-finger single tap dismisses the dialog, mutating nothing.
    case cancelSplit
    /// One-finger double tap commits through the dialog's own 확인 path.
    case confirmSplit
    /// Everything the touch widget already owns: scrub, shuttle, slice and the
    /// multi-finger taps (undo/redo, tab timing).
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
/// exactly as dragging the diamond does. Owner (build 36, 슬라이스 모드): while
/// that dialog is up a one-finger single tap cancels and a double tap confirms.
/// This owner decides only where an already-classified input is delivered and
/// how many discrete steps a drag is worth — every mutation still runs through
/// the dialog's own paths (`SubtitleSplitDraftState.updatingTextCursor` for the
/// handle, `confirmSubtitleSplit` for 확인). Nothing here can commit.
///
/// `TimelineTrackpadGesturePolicy` is deliberately untouched. Its constants
/// still classify the gesture; this gate only decides where the already-resolved
/// input is delivered.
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
        guard isSplitDialogPresented else { return .shippedTrackpadContract }
        switch input {
        case .drag:
            return .splitHandle
        case .tap:
            return .cancelSplit
        case .doubleTap:
            return .confirmSplit
        case .twoFinger:
            // Undo/redo and the tab-timing double tap keep their shipped
            // meaning; the two-finger slice is separately withheld while a
            // draft owns the pad (`allowsTwoFingerSlice`).
            return .shippedTrackpadContract
        }
    }

    static func routesDragToSplitHandle(isSplitDialogPresented: Bool) -> Bool {
        route(
            isSplitDialogPresented: isSplitDialogPresented,
            input: .drag
        ) == .splitHandle
    }

    /// One-finger single tap = 취소. Outside the dialog the pad's single tap
    /// owns nothing, so this claim takes nothing away.
    static func routesTapToSplitCancel(isSplitDialogPresented: Bool) -> Bool {
        route(
            isSplitDialogPresented: isSplitDialogPresented,
            input: .tap
        ) == .cancelSplit
    }

    /// One-finger double tap = 확인. Outside the dialog the same gesture keeps
    /// its shipped Marker & Memo meaning.
    static func routesDoubleTapToSplitConfirm(isSplitDialogPresented: Bool) -> Bool {
        route(
            isSplitDialogPresented: isSplitDialogPresented,
            input: .doubleTap
        ) == .confirmSplit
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
