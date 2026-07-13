import CoreGraphics

enum SubtitleEditorPanelLayoutMetrics {
    static let systemScrollbarWidth: CGFloat = 4
    static let alwaysVisibleScrollbarWidth: CGFloat = systemScrollbarWidth * 2
    // Expand the touch target by the old editor/video split-handle thickness.
    static let scrollbarHitWidth: CGFloat = 28 + EditorLayoutSplitHandleMetrics.thickness
    static let scrollbarMinimumThumbHeight: CGFloat = 24
    static let scrollbarTrailingInset: CGFloat = 1
    // Keep the thumb visible, and maintain exactly a 3px visual margin between row content and visible scrollbar.
    static let scrollbarClearanceFromRows: CGFloat = alwaysVisibleScrollbarWidth + scrollbarTrailingInset + 3
    static let scrollbarThumbHex = "#00C8FF"
    static let scrollbarTrackOpacity: CGFloat = 0.96
    // Keep the expanded editor fully visible; do not push the time tags
    // outside the panel's clipping bounds.
    static let rowContentLeadingPadding: CGFloat = 4
    static let rowContentTrailingPadding: CGFloat = 1
    static let timeTagColumnWidth: CGFloat = 110
    static let selectionSafeHorizontalInset: CGFloat = 0
    static let selectionSafeVerticalInset: CGFloat = 3
    nonisolated static let singleLineRowHeight: CGFloat = 32
    static let multilineRowHeight: CGFloat = 54
    static let subtitleLineSpacing: CGFloat = 2

    static func rowHeight(
        for segment: SubtitleSegment,
        settings: EditorInterfaceSettings = EditorInterfaceSettings(),
        maxLineCount: Int = SubtitleEditorSpeakerLaneLayout.subtitleEditorDisplayMaxLineCount
    ) -> CGFloat {
        guard !segment.isGap else {
            return EditorTextScaleMetrics.editorSingleLineRowHeight(for: settings)
        }
        let displayLineCount = SubtitleLineDisplayPolicy.displayLines(
            for: segment.text,
            maxLines: maxLineCount
        ).count
        return rowHeight(
            forDisplayedLineCount: displayLineCount,
            settings: settings,
            maxLineCount: maxLineCount
        )
    }

    static func rowHeight(
        forDisplayedLineCount lineCount: Int,
        settings: EditorInterfaceSettings = EditorInterfaceSettings(),
        maxLineCount: Int = SubtitleEditorSpeakerLaneLayout.subtitleEditorDisplayMaxLineCount
    ) -> CGFloat {
        let resolvedLineCount = max(1, min(lineCount, max(1, maxLineCount)))
        guard resolvedLineCount > 1 else {
            return EditorTextScaleMetrics.editorSingleLineRowHeight(for: settings)
        }
        let fontSize = EditorTextScaleMetrics.editorFontSize(for: settings)
        let stackedLineHeight = SubtitleEditorSpeakerLaneLayout.subtitleLineHeight(fontSize: fontSize)
            * CGFloat(resolvedLineCount)
            + subtitleLineSpacing * CGFloat(resolvedLineCount - 1)
            + 10
        return max(
            EditorTextScaleMetrics.editorMultiLineRowHeight(for: settings),
            ceil(stackedLineHeight)
        )
    }

    static func contentHeight(
        for subtitles: [SubtitleSegment],
        settings: EditorInterfaceSettings = EditorInterfaceSettings(),
        maxLineCount: Int = SubtitleEditorSpeakerLaneLayout.subtitleEditorDisplayMaxLineCount
    ) -> CGFloat {
        subtitles.reduce(0) { total, segment in
            total + rowHeight(
                for: segment,
                settings: settings,
                maxLineCount: maxLineCount
            )
        }
    }
}

struct SubtitleEditorScrollbarMetrics: Equatable, Sendable {
    let thumbHeight: CGFloat
    let thumbOffsetY: CGFloat

    static func resolve(
        contentHeight: CGFloat,
        viewportHeight: CGFloat,
        contentOffsetY: CGFloat
    ) -> SubtitleEditorScrollbarMetrics {
        guard viewportHeight > 0, contentHeight > 0 else {
            return SubtitleEditorScrollbarMetrics(thumbHeight: 0, thumbOffsetY: 0)
        }

        guard contentHeight > viewportHeight else {
            return SubtitleEditorScrollbarMetrics(thumbHeight: viewportHeight, thumbOffsetY: 0)
        }

        let rawThumbHeight = viewportHeight * (viewportHeight / contentHeight)
        let thumbHeight = min(
            viewportHeight,
            max(SubtitleEditorPanelLayoutMetrics.scrollbarMinimumThumbHeight, rawThumbHeight)
        )
        let maximumContentOffset = max(0, contentHeight - viewportHeight)
        let clampedContentOffset = min(max(0, contentOffsetY), maximumContentOffset)
        let scrollProgress = maximumContentOffset > 0 ? clampedContentOffset / maximumContentOffset : 0
        let maximumThumbOffset = max(0, viewportHeight - thumbHeight)
        return SubtitleEditorScrollbarMetrics(
            thumbHeight: thumbHeight,
            thumbOffsetY: maximumThumbOffset * scrollProgress
        )
    }

    static func contentOffset(
        forThumbOffsetY thumbOffsetY: CGFloat,
        contentHeight: CGFloat,
        viewportHeight: CGFloat
    ) -> CGFloat {
        guard viewportHeight > 0, contentHeight > viewportHeight else {
            return 0
        }

        let metrics = resolve(
            contentHeight: contentHeight,
            viewportHeight: viewportHeight,
            contentOffsetY: 0
        )
        let maximumThumbOffset = max(0, viewportHeight - metrics.thumbHeight)
        let clampedThumbOffset = min(max(0, thumbOffsetY), maximumThumbOffset)
        let progress = maximumThumbOffset > 0 ? clampedThumbOffset / maximumThumbOffset : 0
        return progress * max(0, contentHeight - viewportHeight)
    }
}
