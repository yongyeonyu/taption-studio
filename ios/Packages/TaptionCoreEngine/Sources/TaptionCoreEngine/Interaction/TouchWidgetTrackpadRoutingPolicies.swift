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

/// The one action owned by a completed one-finger double tap after the touch
/// sampler has already ruled out a held fast-search tail.
public enum TouchWidgetTrackpadCompletedDoubleTapRoute: Equatable, Sendable {
    /// No terminal action. Used when the contact did not complete as a tap or
    /// when its held horizontal tail already engaged fast search.
    case none
    /// Confirm through the subtitle-split dialog's existing mutation path.
    case confirmSubtitleSplit
    /// Open the highlighted Home recent-project entry.
    case openHomeRecentProject
    /// Run the same alignment action as the transport `I` control.
    case transportAlignment
}

/// Presentation-priority routing for a completed one-finger double tap.
///
/// UIKit owns recognition and the app owns each mutation. This policy owns the
/// semantic choice so the Home, split and ordinary editor paths cannot drift.
public enum TouchWidgetTrackpadCompletedDoubleTapRouting {
    public static func route(
        presentation: TouchWidgetTrackpadPresentation,
        recognizesTap: Bool,
        didEngageFastSearch: Bool
    ) -> TouchWidgetTrackpadCompletedDoubleTapRoute {
        guard TouchWidgetTrackpadTapPolicy.completesSingleFingerDoubleTapAction(
            recognizesTap: recognizesTap,
            didEngageShuttle: didEngageFastSearch
        ) else {
            return .none
        }
        switch presentation {
        case .subtitleSplit:
            return .confirmSubtitleSplit
        case .homeRecentList:
            return .openHomeRecentProject
        case .none, .videoFrameJump:
            return .transportAlignment
        }
    }
}

/// Popup state that determines which timeline surface may consume trackpad
/// input. The app owns presentation and accessibility copy; this value owns
/// only the UI-free routing decision.
public enum PackagedTouchWidgetPopupInteractionState: Equatable, Sendable {
    case idle
    case subtitleSplitPresented
    case popupPresented

    public var allowsTrackpadGestures: Bool {
        self != .popupPresented
    }

    public var allowsSubtitleTrackGestures: Bool {
        self == .idle
    }

    public var routesTrackpadToIsolatedSubtitleSplit: Bool {
        self == .subtitleSplitPresented
    }

    public var trackpadFrameDestination: PackagedTouchWidgetTrackpadFrameDestination {
        switch self {
        case .idle:
            return .canonicalPlayhead
        case .subtitleSplitPresented:
            return .subtitleSplitDivider
        case .popupPresented:
            return .none
        }
    }

    public var diagnosticName: String {
        switch self {
        case .idle:
            return "idle"
        case .subtitleSplitPresented:
            return "subtitle_split_presented"
        case .popupPresented:
            return "popup_presented"
        }
    }
}

public enum PackagedTouchWidgetTrackpadFrameDestination: Equatable, Sendable {
    case canonicalPlayhead
    case subtitleSplitDivider
    case none

    public var diagnosticName: String {
        switch self {
        case .canonicalPlayhead:
            return "canonical_playhead"
        case .subtitleSplitDivider:
            return "subtitle_split_divider"
        case .none:
            return "none"
        }
    }
}

/// The owner that wins one touch-widget gesture after presentation priority is
/// resolved. Recording this decision lets diagnostics distinguish a canonical
/// move from a split draft, Home list, or popup suppression.
public enum PackagedTouchWidgetTrackpadGestureRoute: String, Equatable, Sendable {
    case canonicalPlayhead = "canonical_playhead"
    case subtitleSplitDivider = "subtitle_split_divider"
    case subtitleSplitHandle = "subtitle_split_handle"
    case subtitleSplitTapAction = "subtitle_split_tap_action"
    case homeRecentList = "home_recent_list"
    case suppressedByPopup = "suppressed_by_popup"

    public static func resolve(
        destination: PackagedTouchWidgetTrackpadFrameDestination,
        claimsSubtitleSplitHandle: Bool,
        claimsHomeRecentList: Bool,
        claimsSubtitleSplitTapAction: Bool = false
    ) -> PackagedTouchWidgetTrackpadGestureRoute {
        if claimsSubtitleSplitTapAction { return .subtitleSplitTapAction }
        if claimsSubtitleSplitHandle { return .subtitleSplitHandle }
        if claimsHomeRecentList { return .homeRecentList }
        switch destination {
        case .canonicalPlayhead:
            return .canonicalPlayhead
        case .subtitleSplitDivider:
            return .subtitleSplitDivider
        case .none:
            return .suppressedByPopup
        }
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
            // Undo/redo and the two-finger boundary-alignment tap keep their
            // shipped meaning; the two-finger slice is separately withheld
            // while a draft owns the pad.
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
    /// Legacy route value retained for source compatibility. The frame-jump
    /// popup no longer claims a double tap; fast search keeps that gesture.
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
            return .shippedTrackpadContract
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

public enum HomeRecentProjectTrackpadRoute: Equatable, Sendable {
    case homeRecentSelection
    case homeRecentOpen
    case shippedTrackpadContract
}

public struct HomeRecentProjectTrackpadState: Equatable, Sendable {
    public let highlightedIndex: Int
    public let visibleEntryCount: Int

    public init(highlightedIndex: Int, visibleEntryCount: Int) {
        self.highlightedIndex = highlightedIndex
        self.visibleEntryCount = visibleEntryCount
    }
}

/// UI-free Home recent-list routing and discrete highlight mapping.
public enum HomeRecentProjectTrackpadRouting {
    public static let visibleEntryLimit = 5
    public static let selectionStepDetentMultiplier: CGFloat = 2
    public static let pointsPerSelectionStep =
        TrackpadFrameDetentMetrics.preciseScrubPointsPerFrame
            * selectionStepDetentMultiplier

    public static func route(
        isHomeRecentListVisible: Bool,
        input: TouchWidgetTrackpadInputKind
    ) -> HomeRecentProjectTrackpadRoute {
        guard isHomeRecentListVisible else { return .shippedTrackpadContract }
        switch input {
        case .drag: return .homeRecentSelection
        case .doubleTap: return .homeRecentOpen
        case .tap, .twoFinger: return .shippedTrackpadContract
        }
    }

    public static func routesDragToHomeRecentSelection(
        isHomeRecentListVisible: Bool
    ) -> Bool {
        route(
            isHomeRecentListVisible: isHomeRecentListVisible,
            input: .drag
        ) == .homeRecentSelection
    }

    public static func routesDoubleTapToHomeRecentOpen(
        isHomeRecentListVisible: Bool
    ) -> Bool {
        route(
            isHomeRecentListVisible: isHomeRecentListVisible,
            input: .doubleTap
        ) == .homeRecentOpen
    }

    public static func trackpadState(
        isHomeRecentListVisible: Bool,
        entryCount: Int,
        highlightedIndex: Int,
        visibleEntryLimit: Int = Self.visibleEntryLimit
    ) -> HomeRecentProjectTrackpadState? {
        let visibleCount = min(max(0, entryCount), max(0, visibleEntryLimit))
        guard isHomeRecentListVisible, visibleCount > 0 else { return nil }
        return HomeRecentProjectTrackpadState(
            highlightedIndex: max(0, min(visibleCount - 1, highlightedIndex)),
            visibleEntryCount: visibleCount
        )
    }

    public static func highlightedEntry<Entry>(
        in entries: [Entry],
        state: HomeRecentProjectTrackpadState?
    ) -> Entry? {
        guard let state,
              state.highlightedIndex >= 0,
              state.highlightedIndex < min(entries.count, state.visibleEntryCount) else {
            return nil
        }
        return entries[state.highlightedIndex]
    }

    public static func selectionStepDelta(
        translationY: CGFloat,
        pointsPerStep: CGFloat = Self.pointsPerSelectionStep
    ) -> Int? {
        TrackpadFrameDetentMetrics.stepDelta(
            translation: translationY,
            pointsPerStep: pointsPerStep
        )
    }

    public static func targetIndex(
        anchorIndex: Int,
        translationY: CGFloat,
        visibleEntryCount: Int,
        pointsPerStep: CGFloat = Self.pointsPerSelectionStep
    ) -> Int? {
        guard visibleEntryCount > 0,
              let steps = selectionStepDelta(
                  translationY: translationY,
                  pointsPerStep: pointsPerStep
              ) else {
            return nil
        }
        return max(0, min(visibleEntryCount - 1, anchorIndex + steps))
    }
}
