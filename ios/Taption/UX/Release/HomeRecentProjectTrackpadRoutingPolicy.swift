import CoreGraphics
import TaptionCoreEngine

enum HomeRecentProjectTrackpadRoute: Equatable {
    case homeRecentSelection
    case homeRecentOpen
    case shippedTrackpadContract
}

struct HomeRecentProjectTrackpadState: Equatable {
    let highlightedIndex: Int
    let visibleEntryCount: Int

    init(highlightedIndex: Int, visibleEntryCount: Int) {
        self.highlightedIndex = highlightedIndex
        self.visibleEntryCount = visibleEntryCount
    }
}

/// Source-compatible app seam for package-owned Home recent-list routing.
nonisolated enum HomeRecentProjectTrackpadRoutingPolicy {
    static let visibleEntryLimit =
        TaptionCoreEngine.HomeRecentProjectTrackpadRouting.visibleEntryLimit
    static let selectionStepDetentMultiplier =
        TaptionCoreEngine.HomeRecentProjectTrackpadRouting.selectionStepDetentMultiplier
    static let pointsPerSelectionStep =
        TaptionCoreEngine.HomeRecentProjectTrackpadRouting.pointsPerSelectionStep

    static func route(
        isHomeRecentListVisible: Bool,
        input: TouchWidgetTrackpadInputKind
    ) -> HomeRecentProjectTrackpadRoute {
        switch TaptionCoreEngine.HomeRecentProjectTrackpadRouting.route(
            isHomeRecentListVisible: isHomeRecentListVisible,
            input: input
        ) {
        case .homeRecentSelection: return .homeRecentSelection
        case .homeRecentOpen: return .homeRecentOpen
        case .shippedTrackpadContract: return .shippedTrackpadContract
        }
    }

    static func routesDragToHomeRecentSelection(
        isHomeRecentListVisible: Bool
    ) -> Bool {
        TaptionCoreEngine.HomeRecentProjectTrackpadRouting
            .routesDragToHomeRecentSelection(
                isHomeRecentListVisible: isHomeRecentListVisible
            )
    }

    static func routesDoubleTapToHomeRecentOpen(
        isHomeRecentListVisible: Bool
    ) -> Bool {
        TaptionCoreEngine.HomeRecentProjectTrackpadRouting
            .routesDoubleTapToHomeRecentOpen(
                isHomeRecentListVisible: isHomeRecentListVisible
            )
    }

    static func trackpadState(
        isHomeRecentListVisible: Bool,
        entryCount: Int,
        highlightedIndex: Int,
        visibleEntryLimit: Int = Self.visibleEntryLimit
    ) -> HomeRecentProjectTrackpadState? {
        guard let state = TaptionCoreEngine.HomeRecentProjectTrackpadRouting.trackpadState(
            isHomeRecentListVisible: isHomeRecentListVisible,
            entryCount: entryCount,
            highlightedIndex: highlightedIndex,
            visibleEntryLimit: visibleEntryLimit
        ) else {
            return nil
        }
        return HomeRecentProjectTrackpadState(
            highlightedIndex: state.highlightedIndex,
            visibleEntryCount: state.visibleEntryCount
        )
    }

    static func highlightedEntry<Entry>(
        in entries: [Entry],
        state: HomeRecentProjectTrackpadState?
    ) -> Entry? {
        guard let state else { return nil }
        return TaptionCoreEngine.HomeRecentProjectTrackpadRouting.highlightedEntry(
            in: entries,
            state: TaptionCoreEngine.HomeRecentProjectTrackpadState(
                highlightedIndex: state.highlightedIndex,
                visibleEntryCount: state.visibleEntryCount
            )
        )
    }

    static func selectionStepDelta(
        translationY: CGFloat,
        pointsPerStep: CGFloat = Self.pointsPerSelectionStep
    ) -> Int? {
        TaptionCoreEngine.HomeRecentProjectTrackpadRouting.selectionStepDelta(
            translationY: translationY,
            pointsPerStep: pointsPerStep
        )
    }

    static func targetIndex(
        anchorIndex: Int,
        translationY: CGFloat,
        visibleEntryCount: Int,
        pointsPerStep: CGFloat = Self.pointsPerSelectionStep
    ) -> Int? {
        TaptionCoreEngine.HomeRecentProjectTrackpadRouting.targetIndex(
            anchorIndex: anchorIndex,
            translationY: translationY,
            visibleEntryCount: visibleEntryCount,
            pointsPerStep: pointsPerStep
        )
    }
}
