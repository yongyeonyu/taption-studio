import CoreGraphics
import Testing
@testable import Taption

struct SubtitleEditorPanelLayoutMetricsTests {
    @Test func portraitEditingKeepsCanonicalTopMenuWhileLandscapeEditingCompactsIt() {
        #expect(SubtitleEditorEditingChromePolicy.hidesTopMenu(
            editorUIMode: .landscapeEditing
        ))
        #expect(!SubtitleEditorEditingChromePolicy.hidesTopMenu(
            editorUIMode: .portraitEditing
        ))
        #expect(!SubtitleEditorEditingChromePolicy.hidesTopMenu(
            editorUIMode: .landscapeNormal
        ))
    }

    @Test func softwareKeyboardCompactsAuxiliaryChromeOnlyInLandscape() {
        #expect(SubtitleEditorEditingChromePolicy.hidesAuxiliaryChrome(
            editorUIMode: .landscapeEditing,
            keyboardHeight: 320
        ))
        #expect(!SubtitleEditorEditingChromePolicy.hidesAuxiliaryChrome(
            editorUIMode: .portraitEditing,
            keyboardHeight: 320
        ))
        #expect(!SubtitleEditorEditingChromePolicy.hidesAuxiliaryChrome(
            editorUIMode: .landscapeNormal,
            keyboardHeight: 320
        ))
        #expect(!SubtitleEditorEditingChromePolicy.hidesAuxiliaryChrome(
            editorUIMode: .landscapeEditing,
            keyboardHeight: 0
        ))
    }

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
        #expect(SubtitleEditorPanelLayoutMetrics.scrollbarHitWidth == 30)
        #expect(SubtitleEditorPanelLayoutMetrics.scrollbarMinimumThumbHeight == 24)
    }

    @Test func timeTagsReserveSelectionSafeLeadingInset() {
        // Owner: start-time column no longer sits flush against the edge.
        #expect(SubtitleEditorPanelLayoutMetrics.rowContentLeadingPadding == 10)
        #expect(SubtitleEditorPanelLayoutMetrics.rowContentTrailingPadding == 1)
        #expect(
            SubtitleEditorPanelLayoutMetrics.scrollbarClearanceFromRows
                == SubtitleEditorPanelLayoutMetrics.alwaysVisibleScrollbarWidth + SubtitleEditorPanelLayoutMetrics.scrollbarTrailingInset + 3
        )
        #expect(SubtitleEditorPanelLayoutMetrics.timeTagColumnWidth == 110)
        #expect(SubtitleEditorPanelLayoutMetrics.timeTagPairHorizontalInset == 7)
        #expect(SubtitleEditorPanelLayoutMetrics.selectionChromeVisibleLeadingMargin == 1)
        #expect(SubtitleEditorPanelLayoutMetrics.selectionChromeStrokeWidth == 2)
        #expect(SubtitleEditorPanelLayoutMetrics.selectionLeadingAccentWidth == 3)
        #expect(
            SubtitleEditorPanelLayoutMetrics.selectionSafeHorizontalInset
                - SubtitleEditorPanelLayoutMetrics.selectionChromeStrokeWidth / 2
                == 1
        )
        #expect(SubtitleEditorPanelLayoutMetrics.timeTagCellSpacing == 5)
        #expect(SubtitleEditorPanelLayoutMetrics.timeTagPairWidthScale == 0.97)
        #expect(SubtitleEditorPanelLayoutMetrics.selectionSafeVerticalInset == 3)
        #expect(
            SubtitleEditorPanelLayoutMetrics.selectionChromeLeadingOverflow
                == SubtitleEditorPanelLayoutMetrics.rowContentLeadingPadding
        )
        #expect(SubtitleEditorPanelLayoutMetrics.subtitleLineSpacing == 2)
    }

    @Test func timeTagCellsKeepSymmetricOuterInsets() {
        let twoCellWidth = SubtitleEditorPanelLayoutMetrics.timeTagCellWidth(
            columnWidth: 110,
            visibleCellCount: 2,
            spacing: SubtitleEditorPanelLayoutMetrics.timeTagCellSpacing,
            dividerWidth: 0.8
        )
        let oneCellWidth = SubtitleEditorPanelLayoutMetrics.timeTagCellWidth(
            columnWidth: 110,
            visibleCellCount: 1,
            spacing: SubtitleEditorPanelLayoutMetrics.timeTagCellSpacing,
            dividerWidth: 0.8
        )

        #expect(abs(twoCellWidth - 45.1) < 0.001)
        #expect(oneCellWidth == 96)
    }

    @Test func twoTimeTagsMoveThreePercentCloserWithoutChangingSingleTagWidth() {
        let baseWidth: CGFloat = 200
        let pairWidth = SubtitleEditorPanelLayoutMetrics.tightenedTimeTagColumnWidth(
            baseWidth: baseWidth,
            visibleCellCount: 2
        )
        let singleWidth = SubtitleEditorPanelLayoutMetrics.tightenedTimeTagColumnWidth(
            baseWidth: baseWidth,
            visibleCellCount: 1
        )

        #expect(abs(pairWidth - 194) < 0.001)
        #expect(singleWidth == baseWidth)
    }

    @Test func rowContentHeightMatchesSubtitleRows() {
        let rows = [
            SubtitleSegment(index: 1, start: 0, end: 2, text: "One line"),
            SubtitleSegment(index: 2, start: 2, end: 3, text: "Two\nlines"),
            SubtitleSegment(index: 3, start: 3, end: 5, text: "", isGap: true)
        ]

        #expect(SubtitleEditorPanelLayoutMetrics.rowHeight(for: rows[0]) == 31)
        #expect(SubtitleEditorPanelLayoutMetrics.rowHeight(for: rows[1]) == 51)
        #expect(SubtitleEditorPanelLayoutMetrics.rowHeight(for: rows[2]) == 31)
        #expect(SubtitleEditorPanelLayoutMetrics.contentHeight(for: rows) == 113)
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

    @Test func phoneSubtitleRowsCapDisplayAndLayoutAtThreeLines() {
        #expect(
            SubtitleEditorSpeakerLaneLayout.displayMaxLineCount(isPhone: true) == 3
        )
        #expect(
            SubtitleEditorSpeakerLaneLayout.displayMaxLineCount(isPhone: false) == 20
        )

        let subtitle = SubtitleSegment(
            index: 1,
            start: 0,
            end: 2,
            text: "One\nTwo\nThree\nFour\nFive"
        )
        let phoneMaxLineCount = SubtitleEditorSpeakerLaneLayout
            .displayMaxLineCount(isPhone: true)

        #expect(
            SubtitleEditorPanelLayoutMetrics.rowHeight(
                for: subtitle,
                maxLineCount: phoneMaxLineCount
            )
                == SubtitleEditorPanelLayoutMetrics.rowHeight(
                    forDisplayedLineCount: 3,
                    maxLineCount: phoneMaxLineCount
                )
        )
    }

    @Test func viewportIndexBoundsMaterializedRowsForThousandSubtitleDocument() {
        let subtitles = (0..<1_000).map { index in
            SubtitleSegment(
                index: index + 1,
                start: Double(index),
                end: Double(index + 1),
                text: "Row \(index + 1)"
            )
        }
        let viewportIndex = SubtitleEditorViewportIndex(subtitles: subtitles)
        let range = SubtitleEditorViewportWindowPolicy.resolve(
            index: viewportIndex,
            contentOffsetY: 15_000,
            viewportHeight: 310,
            previousRange: nil,
            isMovementSettled: true
        )

        #expect(range.count <= 32)
        #expect(range.count < subtitles.count / 10)
        #expect(viewportIndex.topSpacerHeight(for: range) > 0)
        #expect(viewportIndex.bottomSpacerHeight(for: range) > 0)
        #expect(
            viewportIndex.topSpacerHeight(for: range)
                + subtitles[range].reduce(CGFloat.zero) {
                    $0 + SubtitleEditorPanelLayoutMetrics.rowHeight(for: $1)
                }
                + viewportIndex.bottomSpacerHeight(for: range)
                == viewportIndex.contentHeight
        )
    }

    @Test func editingEntryMaterializesDistantRequiredRowWithoutExpandingWholeDocument() {
        let subtitles = (0..<1_000).map { index in
            SubtitleSegment(
                index: index + 1,
                start: Double(index),
                end: Double(index + 1),
                text: "Row \(index + 1)"
            )
        }
        let targetIndex = 700
        let viewportIndex = SubtitleEditorViewportIndex(subtitles: subtitles)
        let range = SubtitleEditorViewportWindowPolicy.resolve(
            index: viewportIndex,
            contentOffsetY: 0,
            viewportHeight: 310,
            previousRange: nil,
            isMovementSettled: true,
            requiredRowID: subtitles[targetIndex].id
        )

        #expect(range.contains(targetIndex))
        #expect(range.count <= 32)
        #expect(range.count < subtitles.count / 10)
    }

    @Test func deviceABLegacyFlagMaterializesAllEditorRows() {
        let subtitles = (0..<1_000).map { index in
            SubtitleSegment(
                index: index + 1,
                start: Double(index),
                end: Double(index + 1),
                text: "Row \(index + 1)"
            )
        }
        let viewportIndex = SubtitleEditorViewportIndex(subtitles: subtitles)
        let range = SubtitleEditorViewportWindowPolicy.resolve(
            index: viewportIndex,
            contentOffsetY: 15_000,
            viewportHeight: 310,
            previousRange: nil,
            isMovementSettled: true,
            isWindowingEnabled: false
        )

        #expect(range == 0..<1_000)
    }

    @Test func movingViewportReusesWindowAndDefersMarginUntilSettle() {
        let subtitles = (0..<1_000).map { index in
            SubtitleSegment(
                index: index + 1,
                start: Double(index),
                end: Double(index + 1),
                text: "Row \(index + 1)"
            )
        }
        let viewportIndex = SubtitleEditorViewportIndex(subtitles: subtitles)
        let settled = SubtitleEditorViewportWindowPolicy.resolve(
            index: viewportIndex,
            contentOffsetY: 10_000,
            viewportHeight: 310,
            previousRange: nil,
            isMovementSettled: true
        )
        let smallMove = SubtitleEditorViewportWindowPolicy.resolve(
            index: viewportIndex,
            contentOffsetY: 10_050,
            viewportHeight: 310,
            previousRange: settled,
            isMovementSettled: false
        )
        #expect(smallMove == settled)

        let movedOutside = SubtitleEditorViewportWindowPolicy.resolve(
            index: viewportIndex,
            contentOffsetY: 13_000,
            viewportHeight: 310,
            previousRange: settled,
            isMovementSettled: false
        )
        let afterSettle = SubtitleEditorViewportWindowPolicy.resolve(
            index: viewportIndex,
            contentOffsetY: 13_000,
            viewportHeight: 310,
            previousRange: movedOutside,
            isMovementSettled: true
        )

        #expect(movedOutside.count <= 12)
        #expect(afterSettle.count > movedOutside.count)
        #expect(afterSettle.lowerBound < movedOutside.lowerBound)
        #expect(afterSettle.upperBound > movedOutside.upperBound)
    }

    @Test func viewportIndexFindsVariableHeightRowByStableID() {
        let target = SubtitleSegment(index: 2, start: 1, end: 2, text: "Two\nlines")
        let subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "One"),
            target,
            SubtitleSegment(index: 3, start: 2, end: 3, text: "Three")
        ]
        let viewportIndex = SubtitleEditorViewportIndex(subtitles: subtitles)

        let range = viewportIndex.verticalRange(for: target.id)
        #expect(range?.minY == SubtitleEditorPanelLayoutMetrics.rowHeight(for: subtitles[0]))
        #expect(
            range?.maxY == SubtitleEditorPanelLayoutMetrics.rowHeight(for: subtitles[0])
                + SubtitleEditorPanelLayoutMetrics.rowHeight(for: target)
        )
    }

    @Test func settledViewportPrewarmBiasesTowardLastScrollDirection() {
        let subtitles = (0..<1_000).map { index in
            SubtitleSegment(
                index: index + 1,
                start: Double(index),
                end: Double(index + 1),
                text: "Row \(index + 1)"
            )
        }
        let viewportIndex = SubtitleEditorViewportIndex(subtitles: subtitles)
        let later = SubtitleEditorViewportWindowPolicy.resolve(
            index: viewportIndex,
            contentOffsetY: 10_000,
            viewportHeight: 320,
            previousRange: nil,
            isMovementSettled: true,
            lastMovementDirection: .towardLaterRows
        )
        let earlier = SubtitleEditorViewportWindowPolicy.resolve(
            index: viewportIndex,
            contentOffsetY: 10_000,
            viewportHeight: 320,
            previousRange: nil,
            isMovementSettled: true,
            lastMovementDirection: .towardEarlierRows
        )

        #expect(later.count == earlier.count)
        #expect(later.lowerBound > earlier.lowerBound)
        #expect(later.upperBound > earlier.upperBound)
    }

    @Test func rowTextLayoutCacheReusesExactTextWidthFontAndScaleKey() {
        let cache = SubtitleEditorRowTextLayoutCache(capacity: 8)
        let settings = EditorInterfaceSettings()

        let first = cache.resolve(
            text: "First\nSecond",
            width: 640,
            fontSize: 18,
            displayScale: 2,
            maxLines: 3,
            isGap: false,
            settings: settings
        )
        let second = cache.resolve(
            text: "First\nSecond",
            width: 640,
            fontSize: 18,
            displayScale: 2,
            maxLines: 3,
            isGap: false,
            settings: settings
        )

        #expect(first == second)
        #expect(first.displayLines == ["First ⏎", "Second"])
        #expect(cache.entryCount == 1)
        #expect(cache.missCount == 1)
        #expect(cache.hitCount == 1)
    }

    @Test func rowTextLayoutCacheSeparatesWidthFontAndScaleChanges() {
        let cache = SubtitleEditorRowTextLayoutCache(capacity: 8)
        let settings = EditorInterfaceSettings()
        let keys: [(CGFloat, CGFloat, CGFloat)] = [
            (640, 18, 2),
            (641, 18, 2),
            (641, 19, 2),
            (641, 19, 3)
        ]
        for (width, fontSize, scale) in keys {
            _ = cache.resolve(
                text: "Same",
                width: width,
                fontSize: fontSize,
                displayScale: scale,
                maxLines: 3,
                isGap: false,
                settings: settings
            )
        }

        #expect(cache.entryCount == 4)
        #expect(cache.missCount == 4)
        #expect(cache.hitCount == 0)
    }

    @Test func narrowSubtitleEditorWrapsLongKoreanTextWithoutExplicitNewline() {
        let cache = SubtitleEditorRowTextLayoutCache(capacity: 8)
        let settings = EditorInterfaceSettings()
        let layout = cache.resolve(
            text: "여러 개의 검색 결과가 있습니다 하나를 선택하십시오",
            width: 360,
            fontSize: 18,
            displayScale: 2,
            maxLines: 20,
            isGap: false,
            settings: settings
        )

        #expect(layout.displayLines.count > 1)
        #expect(layout.rowHeight > SubtitleEditorPanelLayoutMetrics.singleLineRowHeight)
        #expect(
            layout.displayLines.joined()
                .replacingOccurrences(of: " ", with: "")
                == "여러개의검색결과가있습니다하나를선택하십시오"
        )
    }

    @Test func explicitLineBreakMarkerAppearsOnlyAtManualBreak() {
        let lines = SubtitleEditorLineWrappingPolicy.displayLines(
            for: "자동으로 길게 감기는 첫 번째 문장\n직접 나눈 둘째 줄",
            width: 120,
            fontSize: 18,
            maxLines: 20
        )

        #expect(lines.count > 2)
        #expect(lines.filter { $0.contains("⏎") }.count == 1)
        #expect(
            lines.firstIndex(where: { $0.hasSuffix("⏎") })
                .map { $0 < lines.count - 1 } == true
        )
        #expect(lines.last?.contains("⏎") == false)
    }

    @Test func backgroundViewportIndexMatchesExactWidthAwareRowHeights() {
        let settings = EditorInterfaceSettings()
        let subtitles = [
            SubtitleSegment(
                index: 1,
                start: 0,
                end: 1,
                text: "여러 개의 검색 결과가 있습니다 하나를 선택하십시오"
            ),
            SubtitleSegment(index: 2, start: 1, end: 2, text: "Short"),
            SubtitleSegment(index: 3, start: 2, end: 3, text: "", isGap: true)
        ]
        let panelWidth: CGFloat = 360
        let maxLines = 20
        let cache = SubtitleEditorRowTextLayoutCache(capacity: 8)
        let exact = SubtitleEditorViewportIndex(
            subtitles: subtitles,
            settings: settings,
            maxLineCount: maxLines,
            textLayoutCache: cache,
            layoutWidth: panelWidth,
            displayScale: 2
        )
        let result = SubtitleEditorViewportIndexBuilder.build(
            items: subtitles.map {
                SubtitleEditorViewportIndexBuildItem(
                    id: $0.id,
                    text: $0.text,
                    isGap: $0.isGap
                )
            },
            metrics: SubtitleEditorViewportIndexBuildMetrics(
                wrappingWidth: SubtitleEditorPanelLayoutMetrics.subtitleTextWrappingWidth(
                    forPanelWidth: panelWidth
                ),
                fontSize: EditorTextScaleMetrics.editorFontSize(for: settings),
                maxLineCount: maxLines,
                singleLineRowHeight: EditorTextScaleMetrics.editorSingleLineRowHeight(
                    for: settings
                ),
                multiLineRowHeight: EditorTextScaleMetrics.editorMultiLineRowHeight(
                    for: settings
                ),
                subtitleLineSpacing: SubtitleEditorPanelLayoutMetrics.subtitleLineSpacing
            )
        )

        #expect(result.rowOffsets == exact.rowOffsets)
        #expect(result.rowIndexByID == exact.rowIndexByID)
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
