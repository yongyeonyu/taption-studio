import CoreGraphics
import Testing
@testable import iPadSubtitleEditor

struct SubtitleEditorPanelLayoutMetricsTests {
    @Test func alwaysVisibleScrollbarUsesDesktopDoubleWidth() {
        #expect(SubtitleEditorPanelLayoutMetrics.systemScrollbarWidth == 4)
        #expect(
            SubtitleEditorPanelLayoutMetrics.alwaysVisibleScrollbarWidth
                == SubtitleEditorPanelLayoutMetrics.systemScrollbarWidth * 2
        )
        #expect(SubtitleEditorPanelLayoutMetrics.alwaysVisibleScrollbarWidth == 8)
        #expect(
            SubtitleEditorPanelLayoutMetrics.scrollbarHitWidth
                == 28 + EditorLayoutSplitHandleMetrics.thickness
        )
        #expect(SubtitleEditorPanelLayoutMetrics.scrollbarHitWidth == 40)
        #expect(SubtitleEditorPanelLayoutMetrics.scrollbarMinimumThumbHeight == 24)
        #expect(SubtitleEditorPanelLayoutMetrics.scrollbarThumbHex == "#00C8FF")
    }

    @Test func timeTagsReserveSelectionSafeLeadingInset() {
        #expect(SubtitleEditorPanelLayoutMetrics.rowContentLeadingPadding == 6)
        #expect(SubtitleEditorPanelLayoutMetrics.rowContentLeadingPadding >= 4)
        #expect(SubtitleEditorPanelLayoutMetrics.rowContentTrailingPadding == 4)
        #expect(
            SubtitleEditorPanelLayoutMetrics.scrollbarClearanceFromRows
                == SubtitleEditorPanelLayoutMetrics.scrollbarHitWidth + SubtitleEditorPanelLayoutMetrics.scrollbarTrailingInset
        )
        #expect(SubtitleEditorPanelLayoutMetrics.timeTagColumnWidth == 76)
        #expect(SubtitleEditorPanelLayoutMetrics.selectionSafeHorizontalInset == 2)
        #expect(SubtitleEditorPanelLayoutMetrics.selectionSafeVerticalInset == 3)
    }

    @Test func rowContentHeightMatchesSubtitleRows() {
        let rows = [
            SubtitleSegment(index: 1, start: 0, end: 2, text: "One line"),
            SubtitleSegment(index: 2, start: 2, end: 3, text: "Two\nlines"),
            SubtitleSegment(index: 3, start: 3, end: 5, text: "", isGap: true)
        ]

        #expect(SubtitleEditorPanelLayoutMetrics.rowHeight(for: rows[0]) == 32)
        #expect(SubtitleEditorPanelLayoutMetrics.rowHeight(for: rows[1]) == 54)
        #expect(SubtitleEditorPanelLayoutMetrics.rowHeight(for: rows[2]) == 32)
        #expect(SubtitleEditorPanelLayoutMetrics.contentHeight(for: rows) == 118)
    }

    @Test func rowHeightsFollowSharedTextScaleSettings() {
        let single = SubtitleSegment(index: 1, start: 0, end: 2, text: "One line")
        let multi = SubtitleSegment(index: 2, start: 2, end: 3, text: "Two\nlines")
        let larger = EditorInterfaceSettings(textSizeStep: 4)
        let smaller = EditorInterfaceSettings(textSizeStep: -4)

        #expect(SubtitleEditorPanelLayoutMetrics.rowHeight(for: single, settings: larger) > 32)
        #expect(SubtitleEditorPanelLayoutMetrics.rowHeight(for: multi, settings: larger) > 54)
        #expect(SubtitleEditorPanelLayoutMetrics.rowHeight(for: single, settings: smaller) < 32)
        #expect(SubtitleEditorPanelLayoutMetrics.rowHeight(for: multi, settings: smaller) < 54)
    }

    @Test func scrollbarThumbTracksClampedScrollOffset() {
        let metrics = SubtitleEditorScrollbarMetrics.resolve(
            contentHeight: 1_000,
            viewportHeight: 250,
            contentOffsetY: 375
        )

        #expect(metrics.thumbHeight == 62.5)
        #expect(metrics.thumbOffsetY == 93.75)

        let clamped = SubtitleEditorScrollbarMetrics.resolve(
            contentHeight: 1_000,
            viewportHeight: 250,
            contentOffsetY: 2_000
        )

        #expect(clamped.thumbOffsetY == 187.5)
    }

    @Test func scrollbarShowsFullThumbWhenRowsFitViewport() {
        let metrics = SubtitleEditorScrollbarMetrics.resolve(
            contentHeight: 120,
            viewportHeight: 250,
            contentOffsetY: 40
        )

        #expect(metrics.thumbHeight == 250)
        #expect(metrics.thumbOffsetY == 0)
    }

    @Test func contentOffsetReconstructsThumbDragPosition() {
        let contentOffset = SubtitleEditorScrollbarMetrics.contentOffset(
            forThumbOffsetY: 93.75,
            contentHeight: 1_000,
            viewportHeight: 250
        )

        #expect(contentOffset == 375)

        let clamped = SubtitleEditorScrollbarMetrics.contentOffset(
            forThumbOffsetY: 1_000,
            contentHeight: 1_000,
            viewportHeight: 250
        )

        #expect(clamped == 750)
    }
}
