import Testing
import Foundation
@testable import Taption

/// Pins the edit-mode subtitle overlay's expanded selection window, placement,
/// complete-text presentation and playback refresh contracts.
@Suite("EditModeSubtitleOverlayPolicy")
struct EditModeSubtitleOverlayPolicyTests {
    private func ids(_ count: Int) -> [UUID] {
        (0..<count).map { _ in UUID() }
    }

    // MARK: - Second-row anchor and expanded following rows

    @Test func windowIsPreviousCurrentNextInThatOrder() {
        let subtitleIDs = ids(5)
        let window = EditModeSubtitleOverlayWindowPolicy.window(
            subtitleIDs: subtitleIDs,
            currentSegmentID: subtitleIDs[2]
        )
        #expect(window.entries.map(\.slot) == [.previous, .current, .next])
        #expect(window.entries.map(\.segmentIndex) == [1, 2, 3])
        #expect(
            window.entries.count
                == EditModeSubtitleOverlayWindowPolicy.minimumVisibleRowCount
        )
    }

    @Test func expandedWindowKeepsCurrentSecondAndFillsFollowingRows() {
        let subtitleIDs = ids(8)
        let window = EditModeSubtitleOverlayWindowPolicy.window(
            subtitleIDs: subtitleIDs,
            currentSegmentID: subtitleIDs[2],
            visibleRowCount: 7
        )

        #expect(window.entries.map(\.relativeOffset) == [-1, 0, 1, 2, 3, 4, 5])
        #expect(
            window.entries.map(\.slot)
                == [.previous, .current, .next, .following, .following, .following, .following]
        )
        #expect(window.entries.map(\.segmentIndex) == [1, 2, 3, 4, 5, 6, 7])
        #expect(window.entries[1].slot == .current)
    }

    @Test func visibleRowCountUsesTheAvailableRedRegionHeight() {
        #expect(
            EditModeSubtitleOverlayWindowPolicy.visibleRowCount(
                availableHeight: 192,
                rowHeight: 22,
                topPadding: 8,
                rowSpacing: 1
            ) == 8
        )
        #expect(
            EditModeSubtitleOverlayWindowPolicy.visibleRowCount(
                availableHeight: 20,
                rowHeight: 22,
                topPadding: 8,
                rowSpacing: 1
            ) == EditModeSubtitleOverlayWindowPolicy.minimumVisibleRowCount
        )
    }

    @Test func firstSubtitleKeepsAnEmptyPreviousSlotInsteadOfSliding() {
        let subtitleIDs = ids(4)
        let window = EditModeSubtitleOverlayWindowPolicy.window(
            subtitleIDs: subtitleIDs,
            currentSegmentID: subtitleIDs[0],
            visibleRowCount: 6
        )
        // The current line remains in the second slot at the document start.
        #expect(window.entries.map(\.segmentIndex) == [nil, 0, 1, 2, 3, nil])
        #expect(window.currentSegmentIndex == 0)
    }

    @Test func lastSubtitleKeepsAnEmptyNextSlotInsteadOfSliding() {
        let subtitleIDs = ids(4)
        let window = EditModeSubtitleOverlayWindowPolicy.window(
            subtitleIDs: subtitleIDs,
            currentSegmentID: subtitleIDs[3],
            visibleRowCount: 6
        )
        #expect(window.entries.map(\.segmentIndex) == [2, 3, nil, nil, nil, nil])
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

    @Test func livePlayheadUsesOneActiveSubtitleOrClearsTheWindowInAGap() {
        let editing = UUID()
        let selected = UUID()
        let active = UUID()
        #expect(
            EditModeSubtitleOverlayWindowPolicy.currentSegmentID(
                followsLivePlayhead: true,
                editingSubtitleID: editing,
                selectedSubtitleID: selected,
                activeSubtitleID: active
            ) == active
        )
        #expect(
            EditModeSubtitleOverlayWindowPolicy.currentSegmentID(
                followsLivePlayhead: true,
                editingSubtitleID: editing,
                selectedSubtitleID: selected,
                activeSubtitleID: nil
            ) == nil
        )
    }

    // MARK: - Owner 2026-07-29 second pass: editable, still no delete control

    @Test func overlayTakesTouchesSoItsTextCanBeEditedButStillHasNoDelete() {
        // The morning "표시만 하는거야" decision was reversed the same day:
        // "이 텍스트도 선택되서 편집되게 하는거야."
        #expect(EditModeSubtitleOverlayWindowPolicy.allowsHitTesting)
        #expect(EditModeSubtitleOverlayWindowPolicy.showsDeleteControl == false)
    }

    /// Exactly one surface may materialize the segment's
    /// `SubtitleMultilineTextInputView` — a second, suppressed one steals the
    /// software keyboard (see `shouldRenderTimelineTextInput`'s own doc). In
    /// landscape edit mode that surface is the overlay; everywhere else it stays
    /// the timeline block.
    @Test func editModeOverlayAndTimelineNeverBothRenderTheTextInput() {
        let segmentID = UUID()
        for hostsOverlayEditor in [true, false] {
            let timeline = KeyboardNavigationOverlayPolicy.shouldRenderTimelineTextInput(
                editingSubtitleID: segmentID,
                segmentID: segmentID,
                keyboardNavigationMode: .timeline,
                hostsEditModeSubtitleOverlayEditor: hostsOverlayEditor
            )
            let overlay = KeyboardNavigationOverlayPolicy.shouldRenderEditModeOverlayTextInput(
                editingSubtitleID: segmentID,
                segmentID: segmentID,
                keyboardNavigationMode: .timeline,
                hostsEditModeSubtitleOverlayEditor: hostsOverlayEditor
            )
            #expect(timeline != overlay)
            #expect(overlay == hostsOverlayEditor)
        }
        // Neither surface materializes anything for a segment that is not the
        // editing target.
        #expect(
            KeyboardNavigationOverlayPolicy.shouldRenderEditModeOverlayTextInput(
                editingSubtitleID: UUID(),
                segmentID: segmentID,
                keyboardNavigationMode: .timeline,
                hostsEditModeSubtitleOverlayEditor: true
            ) == false
        )
        // Callers that never opt in keep the pre-existing behaviour bit for bit.
        #expect(
            KeyboardNavigationOverlayPolicy.shouldRenderTimelineTextInput(
                editingSubtitleID: segmentID,
                segmentID: segmentID,
                keyboardNavigationMode: .timeline
            )
        )
    }

    @Test func onlyTheMountedLandscapeEditingRouteHostsTheOverlayTextEditor() {
        #expect(EditorTimelineSurfaceRoute.landscapeEditing.hostsEditModeSubtitleOverlayEditor)
        #expect(!EditorTimelineSurfaceRoute.embeddedWidget.hostsEditModeSubtitleOverlayEditor)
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

    // MARK: - Complete authored subtitle text

    @Test func oneSubtitleKeepsEveryAuthoredLine() {
        let many = (0..<12).map(String.init).joined(separator: "\n")
        #expect(EditModeSubtitleOverlayTextPolicy.renderedLineCount(for: many) == 12)
        #expect(EditModeSubtitleOverlayTextPolicy.renderedLineCount(for: "a\nb") == 2)
        #expect(EditModeSubtitleOverlayTextPolicy.renderedLineCount(for: "") == 1)
    }

    @Test func theOverlayKeepsAtLeastThreeSubtitleSlots() {
        #expect(EditModeSubtitleOverlayWindowPolicy.minimumVisibleRowCount == 3)
        #expect(EditModeSubtitleOverlayTextPolicy.timeTagSharesTextLine)
    }

    @Test func overlayDrawsNoCardOrBorder() {
        // Owner: "배경이나 이런거 필요없어."
        #expect(EditModeSubtitleOverlayTextPolicy.rendersBackgroundChrome == false)
    }

    @Test func authoredLineBreaksRemainVisibleLinesIncludingBlankEdges() {
        #expect(EditModeSubtitleOverlayTextPolicy.preservesAuthoredLineBreaks)
        #expect(EditModeSubtitleOverlayTextPolicy.displayText(for: "a\r\nb") == "a\nb")
        #expect(EditModeSubtitleOverlayTextPolicy.displayText(for: "\na\nb\n") == "\na\nb\n")
        #expect(EditModeSubtitleOverlayTextPolicy.displayText(for: "a\u{2028}b") == "a\nb")
        #expect(EditModeSubtitleOverlayTextPolicy.renderedLineCount(for: "\na\nb\n") == 4)
        #expect(EditModeSubtitleOverlayTextPolicy.displayText(for: "plain") == "plain")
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

    @Test func playbackRequiresPlayingButTimelineSearchDrivesThePausedOverlay() {
        #expect(
            EditModeSubtitleOverlayRefreshPolicy
                .acceptsVisualTransaction(
                    isPlaying: true,
                    isTimelineScrub: false
                )
        )
        #expect(
            EditModeSubtitleOverlayRefreshPolicy
                .acceptsVisualTransaction(
                    isPlaying: false,
                    isTimelineScrub: false
                ) == false
        )
        #expect(
            EditModeSubtitleOverlayRefreshPolicy
                .acceptsVisualTransaction(
                    isPlaying: false,
                    isTimelineScrub: true
                )
        )
    }

    @Test func timelineSearchOverrideClearsOnlyAfterTheFinalFrame() {
        #expect(
            EditModeSubtitleOverlayRefreshPolicy.retainsLiveOverride(
                isTimelineScrub: true,
                isFinal: false
            )
        )
        #expect(
            EditModeSubtitleOverlayRefreshPolicy.retainsLiveOverride(
                isTimelineScrub: true,
                isFinal: true
            ) == false
        )
        #expect(
            EditModeSubtitleOverlayRefreshPolicy.retainsLiveOverride(
                isTimelineScrub: false,
                isFinal: true
            )
        )
    }

}
