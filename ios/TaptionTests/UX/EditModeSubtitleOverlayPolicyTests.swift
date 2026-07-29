import Testing
import Foundation
@testable import Taption

/// Owner 2026-07-29 edit-mode redesign. Pins the view-only subtitle overlay's
/// selection window, placement, truncation and refresh contracts.
@Suite("EditModeSubtitleOverlayPolicy")
struct EditModeSubtitleOverlayPolicyTests {
    private func ids(_ count: Int) -> [UUID] {
        (0..<count).map { _ in UUID() }
    }

    // MARK: - Spec 3 / 10: three slots, current always centred

    @Test func windowIsPreviousCurrentNextInThatOrder() {
        let subtitleIDs = ids(5)
        let window = EditModeSubtitleOverlayWindowPolicy.window(
            subtitleIDs: subtitleIDs,
            currentSegmentID: subtitleIDs[2]
        )
        #expect(window.entries.map(\.slot) == [.previous, .current, .next])
        #expect(window.entries.map(\.segmentIndex) == [1, 2, 3])
        #expect(window.entries.count == EditModeSubtitleOverlayWindowPolicy.lineCount)
    }

    @Test func firstSubtitleKeepsAnEmptyPreviousSlotInsteadOfSliding() {
        let subtitleIDs = ids(4)
        let window = EditModeSubtitleOverlayWindowPolicy.window(
            subtitleIDs: subtitleIDs,
            currentSegmentID: subtitleIDs[0]
        )
        // The window must NOT become [0, 1, 2]; the current line stays centred.
        #expect(window.entries.map(\.segmentIndex) == [nil, 0, 1])
        #expect(window.currentSegmentIndex == 0)
    }

    @Test func lastSubtitleKeepsAnEmptyNextSlotInsteadOfSliding() {
        let subtitleIDs = ids(4)
        let window = EditModeSubtitleOverlayWindowPolicy.window(
            subtitleIDs: subtitleIDs,
            currentSegmentID: subtitleIDs[3]
        )
        #expect(window.entries.map(\.segmentIndex) == [2, 3, nil])
        #expect(window.currentSegmentIndex == 3)
    }

    @Test func singleSubtitleDocumentReservesBothNeighbourSlots() {
        let subtitleIDs = ids(1)
        let window = EditModeSubtitleOverlayWindowPolicy.window(
            subtitleIDs: subtitleIDs,
            currentSegmentID: subtitleIDs[0]
        )
        #expect(window.entries.map(\.segmentIndex) == [nil, 0, nil])
    }

    @Test func unknownOrMissingCurrentProducesTheEmptyWindow() {
        let subtitleIDs = ids(3)
        #expect(
            EditModeSubtitleOverlayWindowPolicy.window(
                subtitleIDs: subtitleIDs,
                currentSegmentID: nil
            ) == .empty
        )
        #expect(
            EditModeSubtitleOverlayWindowPolicy.window(
                subtitleIDs: subtitleIDs,
                currentSegmentID: UUID()
            ).isEmpty
        )
    }

    @Test func currentResolutionPrefersEditingThenSelectionThenPlayhead() {
        let editing = UUID()
        let selected = UUID()
        let active = UUID()
        #expect(
            EditModeSubtitleOverlayWindowPolicy.currentSegmentID(
                editingSubtitleID: editing,
                selectedSubtitleID: selected,
                activeSubtitleID: active
            ) == editing
        )
        #expect(
            EditModeSubtitleOverlayWindowPolicy.currentSegmentID(
                editingSubtitleID: nil,
                selectedSubtitleID: selected,
                activeSubtitleID: active
            ) == selected
        )
        #expect(
            EditModeSubtitleOverlayWindowPolicy.currentSegmentID(
                editingSubtitleID: nil,
                selectedSubtitleID: nil,
                activeSubtitleID: active
            ) == active
        )
    }

    // MARK: - Spec 1 / 2: view only, no delete control

    @Test func overlayNeverTakesTouchesAndNeverShowsDelete() {
        #expect(EditModeSubtitleOverlayWindowPolicy.allowsHitTesting == false)
        #expect(EditModeSubtitleOverlayWindowPolicy.showsDeleteControl == false)
    }

    @Test func emphasisFollowsTheKeyboardEditSessionOnly() {
        #expect(
            EditModeSubtitleOverlayWindowPolicy.emphasisesCurrentLine(editingSubtitleID: nil) == false
        )
        #expect(
            EditModeSubtitleOverlayWindowPolicy.emphasisesCurrentLine(editingSubtitleID: UUID())
        )
    }

    // MARK: - Spec 8: side + alignment

    @Test func overlayIsNeverOnTheSameSideAsTheSpecialColumn() {
        for side in [EditorInterfaceSettings.TrackpadToolColumnSide.left, .right] {
            let special = EditModeSubtitleOverlayPlacementPolicy.specialColumnSide(
                toolColumnSide: side
            )
            let overlay = EditModeSubtitleOverlayPlacementPolicy.overlaySide(
                toolColumnSide: side
            )
            #expect(special != overlay)
        }
    }

    @Test func flippingTheToolColumnSettingFlipsBothOverlaySideAndAlignment() {
        let rightColumn = EditModeSubtitleOverlayPlacementPolicy.overlaySide(toolColumnSide: .right)
        let leftColumn = EditModeSubtitleOverlayPlacementPolicy.overlaySide(toolColumnSide: .left)
        #expect(rightColumn == .leading)
        #expect(leftColumn == .trailing)
        #expect(EditModeSubtitleOverlayPlacementPolicy.textAlignment(for: rightColumn) == .leading)
        #expect(EditModeSubtitleOverlayPlacementPolicy.textAlignment(for: leftColumn) == .trailing)
    }

    // MARK: - Spec 9: line breaks and truncation

    @Test func authoredLineBreaksSurviveAndBlankEdgeLinesAreDropped() {
        #expect(EditModeSubtitleOverlayTextPolicy.preservesAuthoredLineBreaks)
        #expect(EditModeSubtitleOverlayTextPolicy.displayText(for: "a\r\nb") == "a\nb")
        #expect(EditModeSubtitleOverlayTextPolicy.displayText(for: "\na\nb\n") == "a\nb")
        #expect(EditModeSubtitleOverlayTextPolicy.renderedLineCount(for: "a\nb") == 2)
    }

    @Test func renderedLineCountIsCappedSoOneRowCannotPushTheOthersOut() {
        let many = (0..<12).map(String.init).joined(separator: "\n")
        #expect(
            EditModeSubtitleOverlayTextPolicy.renderedLineCount(for: many)
                == EditModeSubtitleOverlayTextPolicy.maximumRenderedLinesPerSubtitle
        )
        #expect(EditModeSubtitleOverlayTextPolicy.renderedLineCount(for: "") == 1)
    }

    // MARK: - Spec 10: boundary-only refresh

    @Test func refreshHappensOnSegmentChangeNotOnEveryTick() {
        let a = UUID()
        let b = UUID()
        #expect(
            EditModeSubtitleOverlayRefreshPolicy.shouldRefresh(
                renderedSegmentID: a,
                incomingSegmentID: a
            ) == false
        )
        #expect(
            EditModeSubtitleOverlayRefreshPolicy.shouldRefresh(
                renderedSegmentID: a,
                incomingSegmentID: b
            )
        )
        #expect(
            EditModeSubtitleOverlayRefreshPolicy.shouldRefresh(
                renderedSegmentID: nil,
                incomingSegmentID: a
            )
        )
    }

    @Test func playbackCannotDragTheOverlayOffAnActiveEditSession() {
        #expect(
            EditModeSubtitleOverlayRefreshPolicy.acceptsPlaybackDrivenSegment(editingSubtitleID: nil)
        )
        #expect(
            EditModeSubtitleOverlayRefreshPolicy
                .acceptsPlaybackDrivenSegment(editingSubtitleID: UUID()) == false
        )
    }

    // MARK: - Spec 4: caret surface routing

    @Test func landscapeEditingRoutesEveryEditEntryToTheTimelineSegment() {
        #expect(
            EditModeTextEditingSurfaceRoutePolicy.routesToTimelineSegment(
                source: EditModeTextEditingSurfaceRoutePolicy.landscapeEditingPencilSource
            )
        )
        #expect(
            EditModeTextEditingSurfaceRoutePolicy.routesToTimelineSegment(
                source: EditModeTextEditingSurfaceRoutePolicy.keyboardF2Source
            )
        )
        // Surfaces that still own a subtitle editor panel keep their old
        // destination.
        #expect(
            EditModeTextEditingSurfaceRoutePolicy.routesToTimelineSegment(
                source: "transport_pencil"
            ) == false
        )
    }
}
