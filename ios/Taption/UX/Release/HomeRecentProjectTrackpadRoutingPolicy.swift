import CoreGraphics
import Foundation
import TaptionCoreEngine

nonisolated enum HomeRecentProjectTrackpadRoute: Equatable, Sendable {
    /// A vertical drag steps the highlight through the 최근 프로젝트 rows.
    case homeRecentSelection
    /// A one-finger double tap opens the highlighted row.
    case homeRecentOpen
    /// Everything the touch widget already owns: scrub, shuttle, slice, taps.
    case shippedTrackpadContract
}

/// The Home 최근 프로젝트 list as the touch widget needs to see it: which row is
/// highlighted, and how many rows the card actually renders.
nonisolated struct HomeRecentProjectTrackpadState: Equatable, Sendable {
    let highlightedIndex: Int
    /// Rows on screen, never the full recent history — see
    /// `HomeRecentProjectTrackpadRoutingPolicy.visibleEntryLimit`.
    let visibleEntryCount: Int
}

/// Presentation-scoped routing gate and drag mapping for the Home recent-project
/// list.
///
/// Owner (screenshot): on the Home state — editor with no media loaded and the
/// 최근 프로젝트 card visible — dragging the touch widget up/down must move the
/// highlighted row, and a one-finger double tap must open the highlighted
/// project. This owner decides only three things: whether an input belongs to
/// the Home list, how many discrete row steps a drag is worth, and which row
/// that lands on. It cannot open anything itself; the call site reuses the exact
/// closure a direct tap on the row already runs.
///
/// Same shape as `SubtitleSplitTrackpadHandleRoutingPolicy`: a pure
/// `(isVisible, input) -> route` gate that yields `.shippedTrackpadContract`
/// everywhere else, so the moment a project opens (or the card hides) every
/// shipped pad contract resumes untouched with no second source of truth.
/// `TimelineTrackpadGesturePolicy` is deliberately not modified — it still
/// classifies the gesture; this gate only decides where the already-resolved
/// input is delivered.
nonisolated enum HomeRecentProjectTrackpadRoutingPolicy {
    /// The Home card renders `entries.prefix(5)` and is not a scroll container,
    /// so the reachable highlight range IS the rendered range. Clamping the
    /// selection to it is what keeps the highlighted row on screen; nothing has
    /// to scroll, and the shipped card layout is unchanged.
    static let visibleEntryLimit = 5

    /// Owner (2026-08-05, 홈 터치위젯 상하 탐색 속도 1/2): a row step costs TWO
    /// precise-scrub detents (2 × 16 = 32 pt) instead of one, so the same
    /// finger travel walks half as many rows and a five-row card is no longer
    /// crossed by an incidental drag.
    ///
    /// Still derived rather than invented: the interval remains a whole
    /// multiple of the shipped precise-scrub base
    /// (`TrackpadFrameDetentPolicy.preciseScrubPointsPerFrame`), so the pad
    /// keeps one consistent detent feel — the Home list simply costs two of
    /// them per row. The 자막 분할 handle (`SubtitleSplitTrackpadHandleRoutingPolicy`)
    /// is deliberately NOT changed; it is a frame-accurate edit, not list
    /// navigation.
    static let selectionStepDetentMultiplier: CGFloat = 2

    static let pointsPerSelectionStep: CGFloat =
        TrackpadFrameDetentPolicy.preciseScrubPointsPerFrame * selectionStepDetentMultiplier

    static func route(
        isHomeRecentListVisible: Bool,
        input: TouchWidgetTrackpadInputKind
    ) -> HomeRecentProjectTrackpadRoute {
        guard isHomeRecentListVisible else { return .shippedTrackpadContract }
        switch input {
        case .drag:
            return .homeRecentSelection
        case .doubleTap:
            return .homeRecentOpen
        case .tap, .twoFinger:
            // A single tap and every two-finger gesture keep their shipped
            // meaning on Home.
            return .shippedTrackpadContract
        }
    }

    static func routesDragToHomeRecentSelection(isHomeRecentListVisible: Bool) -> Bool {
        route(
            isHomeRecentListVisible: isHomeRecentListVisible,
            input: .drag
        ) == .homeRecentSelection
    }

    static func routesDoubleTapToHomeRecentOpen(isHomeRecentListVisible: Bool) -> Bool {
        route(
            isHomeRecentListVisible: isHomeRecentListVisible,
            input: .doubleTap
        ) == .homeRecentOpen
    }

    /// The list state the touch widget should see, or `nil` when the card is not
    /// on screen and the pad must keep every shipped contract.
    ///
    /// `entryCount` is the full recent history; the returned count is the
    /// rendered window, and the highlight is clamped into it so a shrinking
    /// list can never leave the highlight pointing at a row that is gone.
    static func trackpadState(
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

    /// The row a double tap must open: the highlighted entry of the RENDERED
    /// window, resolved from the same array the card renders, so the pad and a
    /// finger tap can never land on different projects. `nil` whenever the card
    /// is not on screen — which is when the double tap keeps its shipped
    /// meaning.
    static func highlightedEntry<Entry>(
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

    /// Discrete row steps for a continuous vertical drag translation.
    ///
    /// Truncates toward zero exactly like `TrackpadFrameDetentPolicy`'s frame
    /// mapping, so travel that has not yet paid a full interval moves nothing,
    /// and `nil` (rather than a guessed 0) marks an input that cannot be
    /// trusted.
    ///
    /// The translation is raw view-space Y (down is positive), NOT the signed
    /// horizontal transform: `invertsTrackpadDirection` is a timeline-navigation
    /// setting bound to the frame/X mapping and must not silently flip a list.
    static func selectionStepDelta(
        translationY: CGFloat,
        pointsPerStep: CGFloat = Self.pointsPerSelectionStep
    ) -> Int? {
        guard translationY.isFinite,
              pointsPerStep.isFinite,
              pointsPerStep > 0 else {
            return nil
        }
        let rawSteps = translationY / pointsPerStep
        guard rawSteps.isFinite, abs(rawSteps) < CGFloat(Int.max / 2) else {
            return nil
        }
        return Int(rawSteps.rounded(.towardZero))
    }

    /// Highlighted row for a drag, clamped at both ends of the rendered list.
    /// `nil` means the caller must leave the highlight where it is.
    static func targetIndex(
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
