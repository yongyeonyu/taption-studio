import CoreGraphics
import Foundation

/// Which touch-widget input a routing gate is being asked about.
///
/// Spelled out per input kind because each presentation-scoped gate claims a
/// different subset, and every multi-finger gesture stays with the shipped
/// trackpad contract everywhere.
public enum TouchWidgetTrackpadInputKind: Equatable, Sendable {
    case drag
    /// One-finger single tap.
    case tap
    /// One-finger double tap. Spelled separately from `tap` because the gates
    /// give the two different meanings.
    case doubleTap
    case twoFinger
}

/// Which presentation-scoped trackpad gate currently owns the pad's inputs.
///
/// The gates themselves each answer a single `(isPresented, input) -> route`
/// question. This enum is the one place that says which of them may ask at all,
/// so two gates can never claim the same input.
public enum TouchWidgetTrackpadPresentation: Equatable, Sendable, CaseIterable {
    /// No presentation-scoped gate: every shipped pad contract is in force.
    case none
    /// Subtitle-split (slice-mode) dialog.
    case subtitleSplit
    /// Frame-jump popup.
    case videoFrameJump
    /// Home recent-project card.
    case homeRecentList
}

/// Priority resolver shared by every presentation-scoped trackpad gate.
///
/// Priority order, highest first: `subtitleSplit` > `videoFrameJump` >
/// `homeRecentList`. The order is a tie-break of last resort, not a schedule —
/// the editor already guarantees the three are mutually exclusive.
/// `isMutuallyExclusive` exposes that invariant so a test can assert it instead
/// of trusting the ordering to paper over a future overlap.
public enum TouchWidgetTrackpadPresentationPolicy {
    public static func presentation(
        isSubtitleSplitPresented: Bool,
        isVideoFrameJumpPresented: Bool,
        isHomeRecentListVisible: Bool
    ) -> TouchWidgetTrackpadPresentation {
        if isSubtitleSplitPresented {
            return .subtitleSplit
        }
        if isVideoFrameJumpPresented {
            return .videoFrameJump
        }
        if isHomeRecentListVisible {
            return .homeRecentList
        }
        return .none
    }

    /// True when at most one presentation-scoped gate claims the pad. The
    /// resolver stays total anyway, so a violation degrades to a documented
    /// priority instead of two live gates.
    public static func isMutuallyExclusive(
        isSubtitleSplitPresented: Bool,
        isVideoFrameJumpPresented: Bool,
        isHomeRecentListVisible: Bool
    ) -> Bool {
        [
            isSubtitleSplitPresented,
            isVideoFrameJumpPresented,
            isHomeRecentListVisible
        ].filter { $0 }.count <= 1
    }
}

public enum SubtitleSplitTrackpadRoute: Equatable, Sendable {
    /// The split dialog's handle consumes the drag.
    case splitHandle
    /// One-finger single tap dismisses the dialog, mutating nothing.
    case cancelSplit
    /// One-finger double tap commits through the dialog's own confirm path.
    case confirmSplit
    /// Everything the touch widget already owns.
    case shippedTrackpadContract
}

/// Routing gate and drag mapping for the subtitle-split dialog handle.
///
/// This owner decides only where an already-classified input is delivered and
/// how many discrete steps a drag is worth. Nothing here can commit: every
/// mutation still runs through the dialog's own paths in the app.
public enum SubtitleSplitTrackpadHandleRouting {
    public static func route(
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
            // draft owns the pad.
            return .shippedTrackpadContract
        }
    }

    /// Discrete handle steps for a continuous drag translation.
    public static func handleStepDelta(
        translationX: CGFloat,
        pointsPerStep: CGFloat = TrackpadFrameDetentMetrics.preciseScrubPointsPerFrame
    ) -> Int? {
        TrackpadFrameDetentMetrics.stepDelta(
            translation: translationX,
            pointsPerStep: pointsPerStep
        )
    }

    /// Handle position for a drag, clamped to the same bounds the dialog's
    /// step buttons stop at. `nil` means the caller must leave the handle where
    /// it is.
    public static func targetCursor(
        anchorCursor: Int,
        translationX: CGFloat,
        textLength: Int,
        pointsPerStep: CGFloat = TrackpadFrameDetentMetrics.preciseScrubPointsPerFrame
    ) -> Int? {
        guard textLength > 0 else { return nil }
        return TrackpadFrameDetentMetrics.steppedValue(
            anchor: anchorCursor,
            translation: translationX,
            lowerBound: 0,
            upperBound: textLength,
            pointsPerStep: pointsPerStep
        )
    }
}

public enum VideoFrameJumpTrackpadRoute: Equatable, Sendable {
    /// A horizontal drag steps the frame-jump popup's frame number.
    case frameJumpValue
    /// One-finger single tap dismisses the popup, mutating nothing.
    case cancelFrameJump
    /// One-finger double tap applies through the popup's own confirm path.
    case confirmFrameJump
    /// Everything the touch widget already owns.
    case shippedTrackpadContract
}

/// Routing gate and drag mapping for the frame-jump popup.
///
/// Same shape as `SubtitleSplitTrackpadHandleRouting`: a pure
/// `(isPresented, input) -> route` gate that yields `.shippedTrackpadContract`
/// everywhere else, so dismissing the popup restores every shipped pad contract
/// with no second source of truth. Nothing here can commit.
public enum VideoFrameJumpTrackpadRouting {
    public static func route(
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

    /// The gate as the popup asks it: the popup routes an input only while it
    /// is the presentation that owns the pad.
    public static func route(
        presentation: TouchWidgetTrackpadPresentation,
        input: TouchWidgetTrackpadInputKind
    ) -> VideoFrameJumpTrackpadRoute {
        route(
            isFrameJumpPopupPresented: presentation == .videoFrameJump,
            input: input
        )
    }

    /// Whether a cancel that one popup presentation scheduled on the single-tap
    /// debounce may still run.
    ///
    /// Identity, never value: two presentations opened on the same frame carry
    /// identical frame numbers, so a value-equality guard would let a stale
    /// dismissal resolve a fresh popup and roll the playhead back over a jump
    /// the user already committed.
    public static func allowsDebouncedCancel(
        scheduledPresentation: UUID,
        presentedPresentation: UUID?
    ) -> Bool {
        guard let presentedPresentation else { return false }
        return presentedPresentation == scheduledPresentation
    }

    /// Discrete frame steps for a continuous horizontal drag translation.
    public static func frameStepDelta(
        translationX: CGFloat,
        pointsPerStep: CGFloat = TrackpadFrameDetentMetrics.preciseScrubPointsPerFrame
    ) -> Int? {
        TrackpadFrameDetentMetrics.stepDelta(
            translation: translationX,
            pointsPerStep: pointsPerStep
        )
    }

    /// Frame for a drag, clamped to the popup's own valid range
    /// (`0...totalFrames`, the range its label advertises and its step buttons
    /// stop at). `nil` means the caller must leave the number where it is.
    ///
    /// Deliberately not the scrub mapping, which shares the interval and the
    /// truncation but clamps to the last frame INDEX and fails closed behind a
    /// runtime flag. A popup control must reach every value it advertises, and
    /// must not stop working because a scrub experiment is switched off.
    public static func targetFrame(
        anchorFrame: Int,
        translationX: CGFloat,
        totalFrames: Int,
        pointsPerStep: CGFloat = TrackpadFrameDetentMetrics.preciseScrubPointsPerFrame
    ) -> Int? {
        guard totalFrames > 0 else { return nil }
        return TrackpadFrameDetentMetrics.steppedValue(
            anchor: anchorFrame,
            translation: translationX,
            lowerBound: 0,
            upperBound: totalFrames,
            pointsPerStep: pointsPerStep
        )
    }
}
