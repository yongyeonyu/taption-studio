import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// Owner (screenshot): on the Home state — editor with no media loaded and the
/// 최근 프로젝트 card visible — dragging the touch widget up/down moves the
/// highlighted row, and a one-finger double tap opens it.
///
/// These are tripwires for a gate that sits on the app's busiest input surface.
/// The pad already owns pan, precise scrub, shuttle, pinch, two-finger slice and
/// the undo/redo taps; a routing gate that leaked outside the Home card, or
/// claimed anything other than a vertical drag and a double tap, would silently
/// take one of those away.
struct HomeRecentProjectTrackpadRoutingPolicyTests {

    // MARK: - Routing gate

    @Test func routingGateClaimsOnlyDragAndDoubleTapAndOnlyWhileTheHomeListIsVisible() {
        #expect(
            HomeRecentProjectTrackpadRoutingPolicy.route(
                isHomeRecentListVisible: true,
                input: .drag
            ) == .homeRecentSelection
        )
        #expect(
            HomeRecentProjectTrackpadRoutingPolicy.route(
                isHomeRecentListVisible: true,
                input: .doubleTap
            ) == .homeRecentOpen
        )
        // A single tap and every two-finger gesture keep their shipped meaning.
        #expect(
            HomeRecentProjectTrackpadRoutingPolicy.route(
                isHomeRecentListVisible: true,
                input: .tap
            ) == .shippedTrackpadContract
        )
        #expect(
            HomeRecentProjectTrackpadRoutingPolicy.route(
                isHomeRecentListVisible: true,
                input: .twoFinger
            ) == .shippedTrackpadContract
        )

        // The instant a project opens or the card hides, every shipped pad
        // contract resumes untouched.
        for input in [
            TouchWidgetTrackpadInputKind.drag,
            .tap,
            .doubleTap,
            .twoFinger
        ] {
            #expect(
                HomeRecentProjectTrackpadRoutingPolicy.route(
                    isHomeRecentListVisible: false,
                    input: input
                ) == .shippedTrackpadContract
            )
        }

        #expect(
            HomeRecentProjectTrackpadRoutingPolicy
                .routesDragToHomeRecentSelection(isHomeRecentListVisible: true)
        )
        #expect(
            !HomeRecentProjectTrackpadRoutingPolicy
                .routesDragToHomeRecentSelection(isHomeRecentListVisible: false)
        )
        #expect(
            HomeRecentProjectTrackpadRoutingPolicy
                .routesDoubleTapToHomeRecentOpen(isHomeRecentListVisible: true)
        )
        #expect(
            !HomeRecentProjectTrackpadRoutingPolicy
                .routesDoubleTapToHomeRecentOpen(isHomeRecentListVisible: false)
        )
    }

    /// The two presentation-scoped gates must not overlap: the split dialog only
    /// exists with media loaded, the Home card only without it, and neither
    /// claims the other's input kinds.
    @Test func homeGateAndSplitGateStayDisjoint() {
        #expect(
            SubtitleSplitTrackpadHandleRoutingPolicy.route(
                isSplitDialogPresented: true,
                input: .doubleTap
            ) == .shippedTrackpadContract
        )
        #expect(
            HomeRecentProjectTrackpadRoutingPolicy.route(
                isHomeRecentListVisible: true,
                input: .tap
            ) == .shippedTrackpadContract
        )
    }

    // MARK: - Visible-window state

    @Test func trackpadStateExistsOnlyForAVisibleNonEmptyCardAndClampsTheHighlight() throws {
        #expect(
            HomeRecentProjectTrackpadRoutingPolicy.trackpadState(
                isHomeRecentListVisible: false,
                entryCount: 4,
                highlightedIndex: 2
            ) == nil
        )
        #expect(
            HomeRecentProjectTrackpadRoutingPolicy.trackpadState(
                isHomeRecentListVisible: true,
                entryCount: 0,
                highlightedIndex: 0
            ) == nil
        )

        // The Home card renders `entries.prefix(5)`; the reachable highlight
        // range IS that rendered window, so the highlighted row is always on
        // screen without the card scrolling.
        let saturated = try #require(
            HomeRecentProjectTrackpadRoutingPolicy.trackpadState(
                isHomeRecentListVisible: true,
                entryCount: 10,
                highlightedIndex: 9
            )
        )
        #expect(saturated.visibleEntryCount == HomeRecentProjectTrackpadRoutingPolicy.visibleEntryLimit)
        #expect(saturated.visibleEntryCount == 5)
        #expect(saturated.highlightedIndex == 4)

        // A shrinking list can never leave the highlight pointing at a row
        // that is gone.
        let shrunk = try #require(
            HomeRecentProjectTrackpadRoutingPolicy.trackpadState(
                isHomeRecentListVisible: true,
                entryCount: 2,
                highlightedIndex: 4
            )
        )
        #expect(shrunk.visibleEntryCount == 2)
        #expect(shrunk.highlightedIndex == 1)
        let negative = try #require(
            HomeRecentProjectTrackpadRoutingPolicy.trackpadState(
                isHomeRecentListVisible: true,
                entryCount: 3,
                highlightedIndex: -7
            )
        )
        #expect(negative.highlightedIndex == 0)
    }

    // MARK: - Step metric

    @Test func selectionStepIntervalIsTheShippedTrackpadDetentInterval() {
        // Derived from the existing precise-scrub detent, not a fresh literal:
        // one row step costs exactly what one frame step costs, which is also
        // exactly what one 자막 분할 handle step costs.
        #expect(
            HomeRecentProjectTrackpadRoutingPolicy.pointsPerSelectionStep
                == TrackpadFrameDetentPolicy.preciseScrubPointsPerFrame
        )
        #expect(
            HomeRecentProjectTrackpadRoutingPolicy.pointsPerSelectionStep
                == TrackpadFrameDetentPolicy.pointsPerFrame
                * TrackpadFrameDetentPolicy.preciseScrubSlowdownFactor
        )
        #expect(
            HomeRecentProjectTrackpadRoutingPolicy.pointsPerSelectionStep
                == SubtitleSplitTrackpadHandleRoutingPolicy.pointsPerHandleStep
        )
        #expect(HomeRecentProjectTrackpadRoutingPolicy.pointsPerSelectionStep == 16)
    }

    // MARK: - Translation to steps

    @Test func verticalTranslationBecomesDiscreteStepsInBothDirections() {
        let step = HomeRecentProjectTrackpadRoutingPolicy.pointsPerSelectionStep

        #expect(HomeRecentProjectTrackpadRoutingPolicy.selectionStepDelta(translationY: 0) == 0)
        // Travel that has not paid a full interval moves nothing.
        #expect(
            HomeRecentProjectTrackpadRoutingPolicy
                .selectionStepDelta(translationY: step - 0.01) == 0
        )
        #expect(
            HomeRecentProjectTrackpadRoutingPolicy
                .selectionStepDelta(translationY: -(step - 0.01)) == 0
        )
        #expect(HomeRecentProjectTrackpadRoutingPolicy.selectionStepDelta(translationY: step) == 1)
        #expect(HomeRecentProjectTrackpadRoutingPolicy.selectionStepDelta(translationY: -step) == -1)
        #expect(
            HomeRecentProjectTrackpadRoutingPolicy
                .selectionStepDelta(translationY: step * 2.9) == 2
        )
        #expect(
            HomeRecentProjectTrackpadRoutingPolicy
                .selectionStepDelta(translationY: step * -2.9) == -2
        )
        #expect(
            HomeRecentProjectTrackpadRoutingPolicy
                .selectionStepDelta(translationY: .nan) == nil
        )
        #expect(
            HomeRecentProjectTrackpadRoutingPolicy
                .selectionStepDelta(translationY: step, pointsPerStep: 0) == nil
        )
    }

    @Test func downwardDragMovesTheHighlightDownAndUpwardMovesItUp() {
        let step = HomeRecentProjectTrackpadRoutingPolicy.pointsPerSelectionStep

        // View-space Y grows downward, so a downward drag walks down the list.
        #expect(
            HomeRecentProjectTrackpadRoutingPolicy.targetIndex(
                anchorIndex: 1,
                translationY: step * 2,
                visibleEntryCount: 5
            ) == 3
        )
        #expect(
            HomeRecentProjectTrackpadRoutingPolicy.targetIndex(
                anchorIndex: 3,
                translationY: step * -2,
                visibleEntryCount: 5
            ) == 1
        )
    }

    @Test func highlightClampsAtBothListEndsAndRefusesUntrustedInput() {
        let step = HomeRecentProjectTrackpadRoutingPolicy.pointsPerSelectionStep

        #expect(
            HomeRecentProjectTrackpadRoutingPolicy.targetIndex(
                anchorIndex: 3,
                translationY: step * 400,
                visibleEntryCount: 5
            ) == 4
        )
        #expect(
            HomeRecentProjectTrackpadRoutingPolicy.targetIndex(
                anchorIndex: 2,
                translationY: step * -400,
                visibleEntryCount: 5
            ) == 0
        )
        // A single-row card cannot move at all.
        #expect(
            HomeRecentProjectTrackpadRoutingPolicy.targetIndex(
                anchorIndex: 0,
                translationY: step * 3,
                visibleEntryCount: 1
            ) == 0
        )
        #expect(
            HomeRecentProjectTrackpadRoutingPolicy.targetIndex(
                anchorIndex: 0,
                translationY: step * 2,
                visibleEntryCount: 0
            ) == nil
        )
        #expect(
            HomeRecentProjectTrackpadRoutingPolicy.targetIndex(
                anchorIndex: 1,
                translationY: .infinity,
                visibleEntryCount: 5
            ) == nil
        )
    }

    /// A full sweep of the rendered list, one detent at a time, from a single
    /// touch-down anchor — the gesture the owner actually performs.
    @Test func aSingleAnchoredDragWalksTheWholeRenderedList() throws {
        let step = HomeRecentProjectTrackpadRoutingPolicy.pointsPerSelectionStep
        let state = try #require(
            HomeRecentProjectTrackpadRoutingPolicy.trackpadState(
                isHomeRecentListVisible: true,
                entryCount: 8,
                highlightedIndex: 0
            )
        )
        let walked = (0...6).map { sample in
            HomeRecentProjectTrackpadRoutingPolicy.targetIndex(
                anchorIndex: state.highlightedIndex,
                translationY: step * CGFloat(sample),
                visibleEntryCount: state.visibleEntryCount
            )
        }
        #expect(walked == [0, 1, 2, 3, 4, 4, 4])
    }

    // MARK: - Double tap opens the highlighted row

    /// The double tap must resolve to the SAME entry the highlighted row
    /// renders — the pad and a finger tap cannot land on different projects.
    @Test func doubleTapResolvesTheEntryTheHighlightedRowRenders() throws {
        let entries = (0..<8).map { index in
            RecentProjectEntry(
                id: "/p/Project \(index).fcpxml|opened:\(index)",
                displayName: "Project \(index)",
                path: "/p/Project \(index).fcpxml",
                bookmarkData: nil,
                lastOpenedAt: Date(timeIntervalSince1970: TimeInterval(100 - index)),
                sourceKind: .fcpxmlProject
            )
        }
        // The card renders `entries.prefix(5)` and indexes rows from 0.
        let rendered = Array(
            entries.prefix(HomeRecentProjectTrackpadRoutingPolicy.visibleEntryLimit)
        )

        for highlighted in 0..<rendered.count {
            let state = try #require(
                HomeRecentProjectTrackpadRoutingPolicy.trackpadState(
                    isHomeRecentListVisible: true,
                    entryCount: entries.count,
                    highlightedIndex: highlighted
                )
            )
            let opened = try #require(
                HomeRecentProjectTrackpadRoutingPolicy.highlightedEntry(
                    in: entries,
                    state: state
                )
            )
            #expect(opened == rendered[highlighted])
        }

        // Card hidden -> nothing to open, so the double tap keeps its shipped
        // meaning.
        #expect(
            HomeRecentProjectTrackpadRoutingPolicy.highlightedEntry(
                in: entries,
                state: HomeRecentProjectTrackpadRoutingPolicy.trackpadState(
                    isHomeRecentListVisible: false,
                    entryCount: entries.count,
                    highlightedIndex: 2
                )
            ) == nil
        )
        // A state that outlived its list resolves to nothing rather than to a
        // wrong project.
        #expect(
            HomeRecentProjectTrackpadRoutingPolicy.highlightedEntry(
                in: [RecentProjectEntry](),
                state: HomeRecentProjectTrackpadState(
                    highlightedIndex: 3,
                    visibleEntryCount: 5
                )
            ) == nil
        )
    }

    // MARK: - Call-site wiring

    @Test func touchWidgetRoutesHomeInputThroughTheGateAndTheRowsOwnOpenPath() throws {
        let trackpadSource = try Self.sourceText("Taption/UI/Release/TimelineTrackpadView.swift")
        let factorySource = try Self.sourceText(
            "Taption/UI/Release/EditorCanvasView+TimelineContextFactory.swift"
        )
        let canvasSource = try Self.sourceText("Taption/UI/Release/EditorCanvasView.swift")
        let homeViewsSource = try Self.sourceText("Taption/UI/Common/SharedEditorHomeViews.swift")

        #expect(trackpadSource.contains(
            "HomeRecentProjectTrackpadRoutingPolicy.routesDragToHomeRecentSelection("
        ))
        #expect(trackpadSource.contains(
            "HomeRecentProjectTrackpadRoutingPolicy.routesDoubleTapToHomeRecentOpen("
        ))
        #expect(trackpadSource.contains(
            "HomeRecentProjectTrackpadRoutingPolicy.targetIndex("
        ))
        #expect(trackpadSource.contains("onHomeRecentHighlightChanged(targetIndex)"))
        #expect(trackpadSource.contains("onHomeRecentOpenHighlighted()"))
        // The shipped split-handle route still runs FIRST on both drag paths,
        // and the shipped frame publication is still reachable.
        #expect(trackpadSource.contains(
            "if routeDragToSubtitleSplitHandleIfNeeded(\n            at: location,\n"
                + "            touchSurfaceWidth: touchSurfaceWidth,\n"
                + "            layout: layout,\n            finished: finished\n        ) {\n"
                + "            return\n        }\n"
                + "        if routeDragToHomeRecentSelectionIfNeeded(at: location, finished: finished) {"
        ))
        #expect(trackpadSource.contains("onCanonicalPreciseScrubFrame(filteredFrame, finished)"))
        #expect(trackpadSource.contains("onTrackpadDoubleTap("))

        // The card's visibility is the single gate input, shared by the overlay
        // and the pad.
        #expect(factorySource.contains(
            "var isHomeRecentProjectListVisible: Bool {\n        isHomeScreen && !recentProjects.isEmpty\n    }"
        ))
        #expect(canvasSource.contains("if isHomeRecentProjectListVisible {"))
        #expect(canvasSource.contains(
            "highlightedIndex: homeRecentTrackpadState?.highlightedIndex ?? 0"
        ))

        // Double tap opens through the SAME closure the row's Button runs.
        #expect(homeViewsSource.contains("Button {\n            onOpenProject(entry)\n        } label: {"))
        #expect(factorySource.contains(
            "func openHighlightedHomeRecentProject() {"
        ))
        #expect(factorySource.contains("onOpenRecentProject(entry)"))
        #expect(factorySource.contains(
            "onHomeRecentOpenHighlighted: openHighlightedHomeRecentProject"
        ))
        // Nothing on the Home path saves, exports or mutates a document.
        #expect(!factorySource.contains("requestProjectSave"))
    }

    private static func sourceText(_ path: String) throws -> String {
        let testFile = URL(fileURLWithPath: #filePath)
        let iosDirectory = testFile
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosDirectory.appendingPathComponent(path),
            encoding: .utf8
        )
    }
}
