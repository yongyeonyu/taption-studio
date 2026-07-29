import CoreGraphics
import CoreText
import Combine
import Foundation

enum EditorViewportWindowingFeature {
    /// Default-on shipping path. Device A/B can force the legacy all-row
    /// editor / retained playback materialization with `0` in the launch env.
    static let isEnabled = ProcessInfo.processInfo.environment[
        "AISS_EDITOR_SUBTITLE_VIEWPORT_WINDOWING"
    ] != "0"
}

nonisolated enum SubtitleEditorEditingChromePolicy {
    static func hidesTopMenu(editorUIMode: EditorUIMode?) -> Bool {
        editorUIMode?.isEditing == true
    }

    static func hidesAuxiliaryChrome(
        editorUIMode: EditorUIMode?,
        keyboardHeight: CGFloat
    ) -> Bool {
        editorUIMode?.isEditing == true && keyboardHeight > 80
    }

    /// Owner (07-29): edit mode switches the subtitle rows to their edit-mode
    /// presentation — start-time-only time tags (1-A) and the in-place
    /// full-text overlay on the playhead row (1-B). Unlike
    /// `hidesAuxiliaryChrome` this is NOT gated on the software keyboard: the
    /// owner's rule is "설정과 무관하게 편집 모드에서는 시작시간만", which has to
    /// hold whether or not the keyboard is currently raised.
    static func usesEditModeRowPresentation(editorUIMode: EditorUIMode?) -> Bool {
        editorUIMode?.isEditing == true
    }
}

nonisolated struct SubtitleEditorRowTextLayout: Equatable {
    let displayLines: [String]
    let rowHeight: CGFloat
}

nonisolated struct SubtitleEditorRowTextLayoutKey: Hashable {
    let text: String
    let widthPixels: Int
    let fontSizeMilliPoints: Int
    let displayScaleMilli: Int
    let maxLines: Int
    let isGap: Bool
}

/// Bounded row-layout memoization retained by the editor panel while viewport
/// rows recycle. Width/font/scale are part of the key so a rotation, Dynamic
/// Type change, or display-scale change cannot reuse stale measurements.
final class SubtitleEditorRowTextLayoutCache: ObservableObject {
    private let capacity: Int
    private var storage: [SubtitleEditorRowTextLayoutKey: SubtitleEditorRowTextLayout] = [:]
    private var insertionOrder: [SubtitleEditorRowTextLayoutKey] = []
    private(set) var hitCount = 0
    private(set) var missCount = 0

    init(capacity: Int = 4_096) {
        self.capacity = max(1, capacity)
        storage.reserveCapacity(min(self.capacity, 4_096))
        insertionOrder.reserveCapacity(min(self.capacity, 4_096))
    }

    func resolve(
        text: String,
        width: CGFloat,
        fontSize: CGFloat,
        displayScale: CGFloat,
        maxLines: Int,
        isGap: Bool,
        settings: EditorInterfaceSettings
    ) -> SubtitleEditorRowTextLayout {
        let normalizedScale = max(1, displayScale)
        let key = SubtitleEditorRowTextLayoutKey(
            text: text,
            widthPixels: Int((max(0, width) * normalizedScale).rounded()),
            fontSizeMilliPoints: Int((max(0, fontSize) * 1_000).rounded()),
            displayScaleMilli: Int((normalizedScale * 1_000).rounded()),
            maxLines: max(1, maxLines),
            isGap: isGap
        )
        if let cached = storage[key] {
            hitCount += 1
            return cached
        }

        missCount += 1
        let displayLines = SubtitleEditorLineWrappingPolicy.displayLines(
            for: text,
            width: SubtitleEditorPanelLayoutMetrics.subtitleTextWrappingWidth(
                forPanelWidth: width
            ),
            fontSize: fontSize,
            maxLines: key.maxLines
        )
        let value = SubtitleEditorRowTextLayout(
            displayLines: displayLines,
            rowHeight: isGap
                ? EditorTextScaleMetrics.editorSingleLineRowHeight(for: settings)
                : SubtitleEditorPanelLayoutMetrics.rowHeight(
                    forDisplayedLineCount: displayLines.count,
                    settings: settings,
                    maxLineCount: key.maxLines
                )
        )
        storage[key] = value
        insertionOrder.append(key)
        trimIfNeeded()
        return value
    }

    var entryCount: Int { storage.count }

    private func trimIfNeeded() {
        guard insertionOrder.count > capacity else { return }
        let overflow = insertionOrder.count - capacity
        for key in insertionOrder.prefix(overflow) {
            storage.removeValue(forKey: key)
        }
        insertionOrder.removeFirst(overflow)
    }
}

/// Width-aware subtitle display wrapping shared by the timeline and subtitle
/// editor. Source text and export remain untouched. CoreText works in UTF-16
/// offsets, so Korean and mixed-script text break at valid composed-character
/// boundaries without a per-glyph SwiftUI measurement pass.
nonisolated enum SubtitleEditorLineWrappingPolicy {
    static let explicitLineBreakMarker = "⏎"

    static func displayLines(
        for text: String,
        width: CGFloat,
        fontSize: CGFloat,
        maxLines: Int
    ) -> [String] {
        let limit = max(1, maxLines)
        let explicitLines = SubtitleLineDisplayPolicy.displayLines(
            for: text,
            maxLines: Int.max
        )
        guard width.isFinite, width > 1 else {
            return Array(explicitLines.prefix(limit))
        }

        var result: [String] = []
        result.reserveCapacity(min(limit, explicitLines.count))
        let font = CTFontCreateWithName(
            "HelveticaNeue" as CFString,
            max(1, fontSize),
            nil
        )
        let fontKey = NSAttributedString.Key(kCTFontAttributeName as String)

        for (explicitLineIndex, explicitLine) in explicitLines.enumerated() {
            guard result.count < limit else { break }
            let hasExplicitLineBreak = explicitLineIndex < explicitLines.count - 1
            if explicitLine.isEmpty {
                result.append(hasExplicitLineBreak ? explicitLineBreakMarker : "")
                continue
            }

            let attributed = NSAttributedString(
                string: explicitLine,
                attributes: [fontKey: font]
            )
            let typesetter = CTTypesetterCreateWithAttributedString(attributed)
            let source = explicitLine as NSString
            let markerWidth: Double = {
                guard hasExplicitLineBreak else { return 0 }
                let markerLine = CTLineCreateWithAttributedString(
                    NSAttributedString(
                        string: " \(explicitLineBreakMarker)",
                        attributes: [fontKey: font]
                    )
                )
                return CTLineGetTypographicBounds(markerLine, nil, nil, nil)
            }()
            var offset = 0

            while offset < source.length, result.count < limit {
                var suggested = CTTypesetterSuggestLineBreak(
                    typesetter,
                    offset,
                    Double(width)
                )
                let reachesExplicitLineEnd = offset + suggested >= source.length
                if reachesExplicitLineEnd, hasExplicitLineBreak, markerWidth < Double(width) {
                    suggested = CTTypesetterSuggestLineBreak(
                        typesetter,
                        offset,
                        max(1, Double(width) - markerWidth)
                    )
                }
                let count = max(1, min(suggested, source.length - offset))
                var line = source.substring(with: NSRange(location: offset, length: count))
                line = line.trimmingCharacters(in: .whitespaces)
                let reachesSourceEnd = offset + count >= source.length
                if reachesSourceEnd, hasExplicitLineBreak {
                    line += " \(explicitLineBreakMarker)"
                }
                result.append(line.isEmpty ? " " : line)
                offset += count
                while offset < source.length,
                      let scalar = Unicode.Scalar(source.character(at: offset)),
                      CharacterSet.whitespaces.contains(scalar) {
                    offset += 1
                }
            }

            if hasExplicitLineBreak,
               result.count == limit,
               result.last?.hasSuffix(explicitLineBreakMarker) != true {
                result[result.count - 1] += " \(explicitLineBreakMarker)"
            }
        }

        return result.isEmpty ? [""] : result
    }
}

enum SubtitleEditorPanelLayoutMetrics {
    /// Height reserved above the first subtitle row for the floating
    /// search/close rail (34pt close hit target + 2pt top padding). The rail
    /// is lifted into the reserved status strip by `topMenuRailLift`, so the
    /// same lift is credited back — mirroring the video panel's baselineY
    /// reservation. Without this the first rows (and their Del column)
    /// rendered underneath the rail and climbed into the top strip.
    /// The rail's top padding — SubtitleEditorPanelView applies this same
    /// constant, so the reservation and the view cannot drift.
    static let topActionRailTopPadding: CGFloat = 2

    /// Owner (07-30) "자막 파일명이 두 줄로 줄바꿈": the filename label no longer
    /// shrinks to fit one line, it wraps to two. The single-line rail (32pt,
    /// the shared `EditorTopChromePresentation.topMenuBarHeight`) cannot hold
    /// two 12pt lines with any breathing room, so it grows by this amount
    /// (32 → 48pt). The owner explicitly accepted the matching 16pt shrink of
    /// the scrolling row viewport below it — this constant IS that 16pt, and
    /// it is folded into `topActionRailReservation` (not a second, separate
    /// reservation) so every consumer of the rail band — the non-scrolling
    /// Rectangle that actually reserves the row-list space, the marker-preview
    /// bubble's top padding, and `markerPreviewPopupTopOffset` — grows in
    /// lockstep instead of only one of them moving.
    static let filenameTwoLineRailIncrease: CGFloat = 16

    static func topActionRailReservation(topMenuRailLift: CGFloat) -> CGFloat {
        // The rail band IS the unified top menu bar: reserve exactly the bar
        // height below the lifted strip so the whole band reads as one bar,
        // plus the two-line filename's extra 16pt.
        max(0, EditorTopChromePresentation.topMenuBarHeight - max(0, topMenuRailLift))
            + filenameTwoLineRailIncrease
    }

    /// Owner (07-29, build 667) "글자 세로 가운데": the subtitle filename is
    /// centered inside the reserved top rail instead of being bottom-attached to
    /// it. The band it centers in IS `topActionRailReservation`, so the rail
    /// height — and therefore the editor viewport height and its fixed-center
    /// clamp — stays exactly what it was. The floor keeps the band from
    /// collapsing below the label's own line box on a fully lifted rail, where
    /// the reservation goes to zero.
    static func subtitleFilenameBandHeight(topMenuRailLift: CGFloat) -> CGFloat {
        max(
            EditorSourceTitleTypography.subtitleEditorFilenameLineHeight,
            topActionRailReservation(topMenuRailLift: topMenuRailLift)
        )
    }

    /// Owner (07-29, build 667) "잘리지 않고 전체가 나오게": the filename label used a
    /// fixed 220pt box, which ellipsized any real project name. It now spans the
    /// whole panel width except this trailing band, which is what the top action
    /// rail (subtitle count readout + search + close) occupies. Widening the
    /// label costs nothing else — it is a non-hit-testing overlay.
    ///
    /// Measured from the rail's own parts: "Subtitles: 1234" at
    /// `subtitleCountFontSize` monospaced (~99pt) + search (34) + close (34) +
    /// their 4pt spacings + the scrollbar clearance the rail already pads by.
    static let topActionRailReservedTrailingWidth: CGFloat = 190

    static let subtitleFilenameLeadingInset: CGFloat = 10

    /// The narrowest pad split is 320pt and phone landscape is 200pt, where a
    /// flat 190pt reservation would leave the label 130pt / 0pt — the second one
    /// would make the name disappear entirely, which is worse than the
    /// truncation the owner reported. So the rail may never take more than half
    /// the usable width; below that the label is allowed to reach under the
    /// count readout, which is right-aligned and short.
    static func subtitleFilenameTrailingReservation(panelWidth: CGFloat) -> CGFloat {
        let usableWidth = max(0, panelWidth - subtitleFilenameLeadingInset)
        return min(topActionRailReservedTrailingWidth, usableWidth / 2)
    }

    static let systemScrollbarWidth: CGFloat = 4
    static let alwaysVisibleScrollbarWidth: CGFloat = systemScrollbarWidth * 2
    // Expand the touch target by the old editor/video split-handle thickness.
    static let scrollbarHitWidth: CGFloat = 28 + EditorLayoutSplitHandleMetrics.thickness
    static let scrollbarMinimumThumbHeight: CGFloat = 24
    static let scrollbarTrailingInset: CGFloat = 1
    // Keep the thumb visible, and maintain exactly a 3px visual margin between row content and visible scrollbar.
    static let scrollbarClearanceFromRows: CGFloat = alwaysVisibleScrollbarWidth + scrollbarTrailingInset + 3
    static let scrollbarTrackOpacity: CGFloat = 0.96
    // Keep the expanded editor fully visible; do not push the time tags
    // outside the panel's clipping bounds.
    // Owner: the start-time column sat flush against the panel edge.
    static let rowContentLeadingPadding: CGFloat = 10
    static let rowContentTrailingPadding: CGFloat = 1
    static let timeTagColumnWidth: CGFloat = 110
    /// Gap between the subtitle row's top-level lanes (`HStack(spacing:)`).
    static let rowLaneSpacing: CGFloat = 16
    /// Owner (07-29) 1-C: the recognition-source label ("Apple STT", "Whisper
    /// STT", "Text edit"…) owns a FIXED trailing column so every row's label
    /// starts on the same vertical line. It used to sit inline right after the
    /// subtitle text, so its x moved with each row's text length and it ate an
    /// unpredictable slice of the flexible text lane.
    static let subtitleSourceLabelColumnWidth: CGFloat = 68
    /// Fixed lanes surrounding the flexible subtitle text: time tags, row
    /// spacings, warning lane, source-label column, Del button and scrollbar
    /// clearance. Keeping this in the shared metrics file makes viewport
    /// row-height indexing and the actual row use the same wrap width.
    ///
    /// Owner (07-29) 1-C: this used to be a flat 104, which did not account
    /// for the source label at all — so display lines were wrapped wider than
    /// the lane that actually rendered them and every line tail-truncated to
    /// "…". Deriving it from the real lane widths is what makes the subtitle
    /// text show in full.
    ///
    /// Owner (07-29) 3 — "자막로그가 팝업으로 빠졌으니 자막을 더 길게 표시해":
    /// the edit-log column no longer renders in the shipping row (it lives in
    /// the highlight popup), so its 68pt column and the 16pt lane gap ahead of
    /// it come back to the subtitle text. Row height is untouched — this only
    /// widens the lane, so the same text wraps into the same or fewer lines and
    /// the visible row count can only go up.
    static let subtitleTextFixedLaneBudget: CGFloat =
        // time column → content
        rowLaneSpacing
        // content → Spacer(minLength: 8) → trailing lane
        + rowLaneSpacing + 8 + rowLaneSpacing
        // reserved warning slot (kept reserved so the trailing lane cannot
        // shift between a warned and an unwarned row)
        + SubtitleEditorRowWarningPresentation.reservedWidth
        + rowLaneSpacing
        + SubtitleEditorDeleteControlVisualContract.hitTargetSize
        + 2

    /// Owner (07-29) 3, second half of the same fix.
    ///
    /// `subtitleTextWrappingWidth` budgets a FLAT `timeTagColumnWidth` (110) for
    /// the time column, but the row renders
    /// `SubtitleEditorSpeakerLaneLayout.timeTagColumnWidth(…)`, which at the
    /// default 16pt editor font is ~174pt for the start+end pair and ~90pt for
    /// the start-only edit-mode column. So the wrap laid every line out for a
    /// lane ~64pt WIDER than the one that drew it, and each full line lost its
    /// tail to the row's `.lineLimit(1) / .truncationMode(.tail)` — visible as
    /// "…" on exactly the captions the owner wanted to read in full.
    ///
    /// Folding the real column width into the panel width the budget is derived
    /// from makes the wrapped line and the lane that renders it the same width.
    /// The existing `hidesTimeTags` compensation is the degenerate case of this
    /// function (rendered width 0 ⇒ `+ timeTagColumnWidth`), so it is expressed
    /// here instead of being repeated at each call site.
    static func rowTextLayoutWidth(
        scrollViewportWidth: CGFloat,
        renderedTimeTagColumnWidth: CGFloat
    ) -> CGFloat {
        scrollViewportWidth
            + timeTagColumnWidth
            - max(0, renderedTimeTagColumnWidth)
    }
    /// Symmetric breathing room inside the start/end time-pair border.
    static let timeTagPairHorizontalInset: CGFloat = 7
    /// The selected-row stroke is centered on its path. Keep one visible pixel
    /// outside that stroke so the leading edge is never clipped by the panel.
    static let selectionChromeVisibleLeadingMargin: CGFloat = 1
    static let selectionChromeStrokeWidth: CGFloat = 2
    static let selectionSafeHorizontalInset: CGFloat =
        selectionChromeVisibleLeadingMargin + selectionChromeStrokeWidth / 2
    static let timeTagCellSpacing: CGFloat = 5
    /// Bring the start/end timestamp centers slightly closer without changing
    /// the single-tag layout used when one timestamp is hidden.
    static let timeTagPairWidthScale: CGFloat = 0.97
    static let selectionSafeVerticalInset: CGFloat = 3
    /// Content keeps its readable inset while selection chrome reaches the
    /// physical leading edge of the subtitle editor.
    static let selectionChromeLeadingOverflow: CGFloat = rowContentLeadingPadding
    nonisolated static let singleLineRowHeight: CGFloat = 32
    static let subtitleLineSpacing: CGFloat = 2

    static func subtitleTextWrappingWidth(forPanelWidth panelWidth: CGFloat) -> CGFloat {
        max(
            64,
            panelWidth
                - rowContentLeadingPadding
                - rowContentTrailingPadding
                - scrollbarClearanceFromRows
                - timeTagColumnWidth
                - subtitleTextFixedLaneBudget
        )
    }

    static func timeTagCellWidth(
        columnWidth: CGFloat,
        visibleCellCount: Int,
        spacing: CGFloat,
        dividerWidth: CGFloat
    ) -> CGFloat {
        let contentWidth = max(0, columnWidth - timeTagPairHorizontalInset * 2)
        guard visibleCellCount > 1 else {
            return max(42, contentWidth)
        }
        return max(42, (contentWidth - spacing - dividerWidth) / 2)
    }

    static func tightenedTimeTagColumnWidth(
        baseWidth: CGFloat,
        visibleCellCount: Int
    ) -> CGFloat {
        guard visibleCellCount > 1 else { return baseWidth }
        return baseWidth * timeTagPairWidthScale
    }

    /// The width the time column ACTUALLY renders at. Owner (07-29) 3: the row
    /// and the text-wrap budget must read this one function, otherwise the wrap
    /// width and the lane that draws the wrapped line drift apart again and the
    /// captions tail-truncate to "…".
    static func renderedTimeTagColumnWidth(
        fontSize: CGFloat,
        hidesCentiseconds: Bool,
        visibleCellCount: Int
    ) -> CGFloat {
        guard visibleCellCount > 0 else { return 0 }
        return tightenedTimeTagColumnWidth(
            baseWidth: SubtitleEditorSpeakerLaneLayout.timeTagColumnWidth(
                fontSize: fontSize,
                hidesCentiseconds: hidesCentiseconds,
                visibleCellCount: visibleCellCount
            ),
            visibleCellCount: visibleCellCount
        )
    }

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

/// Revision-scoped vertical index for the subtitle editor. The editor keeps the
/// complete subtitle document in memory, but SwiftUI only receives the rows
/// intersecting the viewport window. Prefix offsets make row lookup and
/// scrollbar/follow calculations O(log n) without walking all 1,000 rows on
/// playback or scroll ticks.
struct SubtitleEditorViewportIndex {
    let rowOffsets: [CGFloat]
    let rowIndexByID: [UUID: Int]

    var rowCount: Int {
        max(0, rowOffsets.count - 1)
    }

    var contentHeight: CGFloat {
        rowOffsets.last ?? 0
    }

    init(
        subtitles: [SubtitleSegment],
        settings: EditorInterfaceSettings = EditorInterfaceSettings(),
        maxLineCount: Int = SubtitleEditorSpeakerLaneLayout.subtitleEditorDisplayMaxLineCount,
        textLayoutCache: SubtitleEditorRowTextLayoutCache? = nil,
        layoutWidth: CGFloat = 0,
        displayScale: CGFloat = 1
    ) {
        var offsets: [CGFloat] = []
        offsets.reserveCapacity(subtitles.count + 1)
        offsets.append(0)

        var indices: [UUID: Int] = [:]
        indices.reserveCapacity(subtitles.count)
        var runningHeight: CGFloat = 0
        for (index, subtitle) in subtitles.enumerated() {
            indices[subtitle.id] = index
            if let textLayoutCache {
                runningHeight += textLayoutCache.resolve(
                    text: subtitle.text,
                    width: layoutWidth,
                    fontSize: EditorTextScaleMetrics.editorFontSize(for: settings),
                    displayScale: displayScale,
                    maxLines: maxLineCount,
                    isGap: subtitle.isGap,
                    settings: settings
                ).rowHeight
            } else {
                runningHeight += SubtitleEditorPanelLayoutMetrics.rowHeight(
                    for: subtitle,
                    settings: settings,
                    maxLineCount: maxLineCount
                )
            }
            offsets.append(runningHeight)
        }

        rowOffsets = offsets
        rowIndexByID = indices
    }

    init(rowOffsets: [CGFloat], rowIndexByID: [UUID: Int]) {
        self.rowOffsets = rowOffsets
        self.rowIndexByID = rowIndexByID
    }

    func verticalRange(for id: UUID) -> (minY: CGFloat, maxY: CGFloat)? {
        guard let index = rowIndexByID[id], index >= 0, index < rowCount else {
            return nil
        }
        return (rowOffsets[index], rowOffsets[index + 1])
    }

    func rowID(atContentOffsetY offsetY: CGFloat, subtitles: [SubtitleSegment]) -> UUID? {
        guard rowCount > 0, subtitles.count == rowCount else { return nil }
        let clampedOffset = min(max(0, offsetY), max(0, contentHeight))
        let index = firstRowWhoseBottomIsAfter(clampedOffset)
        return subtitles[min(max(0, index), subtitles.count - 1)].id
    }

    func materializedRange(
        contentOffsetY: CGFloat,
        viewportHeight: CGFloat,
        marginViewportCount: CGFloat
    ) -> Range<Int> {
        materializedRange(
            contentOffsetY: contentOffsetY,
            viewportHeight: viewportHeight,
            precedingMarginViewportCount: marginViewportCount,
            followingMarginViewportCount: marginViewportCount
        )
    }

    func materializedRange(
        contentOffsetY: CGFloat,
        viewportHeight: CGFloat,
        precedingMarginViewportCount: CGFloat,
        followingMarginViewportCount: CGFloat
    ) -> Range<Int> {
        guard rowCount > 0 else { return 0..<0 }
        let resolvedViewportHeight = max(1, viewportHeight)
        let precedingMargin = max(0, precedingMarginViewportCount) * resolvedViewportHeight
        let followingMargin = max(0, followingMarginViewportCount) * resolvedViewportHeight
        let lowerY = max(0, contentOffsetY - precedingMargin)
        let upperY = min(
            contentHeight,
            max(0, contentOffsetY) + resolvedViewportHeight + followingMargin
        )
        let lowerIndex = firstRowWhoseBottomIsAfter(lowerY)
        let upperIndex = firstRowWhoseTopIsAfter(upperY)
        let clampedLower = min(max(0, lowerIndex), rowCount - 1)
        let clampedUpper = min(rowCount, max(clampedLower + 1, upperIndex))
        return clampedLower..<clampedUpper
    }

    func topSpacerHeight(for range: Range<Int>) -> CGFloat {
        guard !range.isEmpty, range.lowerBound < rowOffsets.count else { return 0 }
        return rowOffsets[range.lowerBound]
    }

    func bottomSpacerHeight(for range: Range<Int>) -> CGFloat {
        guard !range.isEmpty, range.upperBound < rowOffsets.count else { return 0 }
        return max(0, contentHeight - rowOffsets[range.upperBound])
    }

    func covers(
        _ candidate: Range<Int>,
        with retainedRange: Range<Int>
    ) -> Bool {
        !candidate.isEmpty &&
            !retainedRange.isEmpty &&
            retainedRange.lowerBound <= candidate.lowerBound &&
            retainedRange.upperBound >= candidate.upperBound
    }

    private func firstRowWhoseBottomIsAfter(_ y: CGFloat) -> Int {
        var low = 0
        var high = rowCount
        while low < high {
            let mid = (low + high) / 2
            if rowOffsets[mid + 1] <= y {
                low = mid + 1
            } else {
                high = mid
            }
        }
        return min(max(0, low), max(0, rowCount - 1))
    }

    private func firstRowWhoseTopIsAfter(_ y: CGFloat) -> Int {
        var low = 0
        var high = rowCount
        while low < high {
            let mid = (low + high) / 2
            if rowOffsets[mid] <= y {
                low = mid + 1
            } else {
                high = mid
            }
        }
        return min(max(0, low), rowCount)
    }
}

/// Sendable inputs for the exact subtitle-editor vertical index. The initial
/// project-open render uses the cheap line-count index above, while this builder
/// performs width-aware CoreText wrapping away from the main actor. Only compact
/// row offsets and UUID indexes return to SwiftUI.
nonisolated struct SubtitleEditorViewportIndexBuildItem: Sendable {
    let id: UUID
    let text: String
    let isGap: Bool
}

nonisolated struct SubtitleEditorViewportIndexBuildMetrics: Sendable, Equatable {
    let wrappingWidth: CGFloat
    let fontSize: CGFloat
    let maxLineCount: Int
    let singleLineRowHeight: CGFloat
    let multiLineRowHeight: CGFloat
    let subtitleLineSpacing: CGFloat
}

/// Decides when the subtitle editor's viewport index may be invalidated and
/// HOW. Popup present/apply/cancel paths churn `EditorInterfaceSettings`
/// identity freely (locale, trackpad, VAD, palette...) without moving a single
/// row, so the index is keyed on the resolved height inputs — never on whole
/// settings identity. When a rebuild is unavoidable while the row count is
/// intact, the installed index keeps serving synchronously (zero blank
/// frames) and the exact index re-installs from the background pass.
nonisolated enum SubtitleEditorViewportIndexInvalidationPolicy {
    nonisolated struct Signature: Equatable, Sendable {
        let subtitlesRevision: Int
        let subtitleCount: Int
        let displayScale: CGFloat
        let metrics: SubtitleEditorViewportIndexBuildMetrics
    }

    nonisolated enum Action: Equatable, Sendable {
        /// No height-relevant input changed: the installed index and every
        /// materialized row stay untouched. All popup cancel/apply paths that
        /// only mutate non-layout settings land here.
        case keepInstalledIndex
        /// The installed index cannot describe the new rows (row count
        /// differs, or nothing usable is installed): swap in the synchronous
        /// approximate index, then install the exact one in background.
        case rebuildFromApproximate
        /// Height inputs or texts changed but the row count is intact: keep
        /// serving the installed index synchronously — the visible rows must
        /// never blank out — while the exact index rebuilds in background.
        case preserveInstalledIndexAndRebuild
        /// A bounded edit landed on an already-exact index under unchanged
        /// metrics: re-lay out only the touched rows and re-accumulate the
        /// untouched suffix, on the main actor, with no background pass.
        /// `SubtitleEditorViewportIndexRebuildPolicy` is the only producer.
        case incrementalSplice
    }

    static func action(
        previous: Signature?,
        next: Signature,
        installedRowCount: Int
    ) -> Action {
        guard previous != next else {
            return .keepInstalledIndex
        }
        guard installedRowCount == next.subtitleCount, installedRowCount > 0 else {
            return .rebuildFromApproximate
        }
        return .preserveInstalledIndexAndRebuild
    }
}

nonisolated struct SubtitleEditorViewportIndexBuildResult: Sendable {
    let rowOffsets: [CGFloat]
    let rowIndexByID: [UUID: Int]
}

nonisolated enum SubtitleEditorViewportIndexBuilder {
    /// The single source of truth for one exact row height. `build` and
    /// `splice` must never compute a height any other way: the incremental
    /// splice is only equivalent to a full rebuild because both call this.
    static func exactRowHeight(
        text: String,
        isGap: Bool,
        metrics: SubtitleEditorViewportIndexBuildMetrics
    ) -> CGFloat {
        guard !isGap else { return metrics.singleLineRowHeight }
        let maxLineCount = max(1, metrics.maxLineCount)
        let lineCount = SubtitleEditorLineWrappingPolicy.displayLines(
            for: text,
            width: metrics.wrappingWidth,
            fontSize: metrics.fontSize,
            maxLines: maxLineCount
        ).count
        let resolvedLineCount = max(1, min(lineCount, maxLineCount))
        guard resolvedLineCount > 1 else { return metrics.singleLineRowHeight }
        let stackedLineHeight =
            SubtitleEditorSpeakerLaneLayout.subtitleLineHeight(
                fontSize: metrics.fontSize
            )
            * CGFloat(resolvedLineCount)
            + metrics.subtitleLineSpacing * CGFloat(resolvedLineCount - 1)
            + 10
        return max(metrics.multiLineRowHeight, ceil(stackedLineHeight))
    }

    static func build(
        items: [SubtitleEditorViewportIndexBuildItem],
        metrics: SubtitleEditorViewportIndexBuildMetrics
    ) -> SubtitleEditorViewportIndexBuildResult {
        var offsets: [CGFloat] = []
        offsets.reserveCapacity(items.count + 1)
        offsets.append(0)

        var indices: [UUID: Int] = [:]
        indices.reserveCapacity(items.count)
        var runningHeight: CGFloat = 0
        for (index, item) in items.enumerated() {
            if Task.isCancelled {
                return SubtitleEditorViewportIndexBuildResult(
                    rowOffsets: [],
                    rowIndexByID: [:]
                )
            }
            indices[item.id] = index
            runningHeight += exactRowHeight(
                text: item.text,
                isGap: item.isGap,
                metrics: metrics
            )
            offsets.append(runningHeight)
        }
        return SubtitleEditorViewportIndexBuildResult(
            rowOffsets: offsets,
            rowIndexByID: indices
        )
    }

    /// Rebuilds only the rows a bounded edit touched, then re-accumulates the
    /// untouched suffix from row heights recovered out of the installed prefix
    /// sums. Every row height in this editor is `ceil`ed (see
    /// `EditorTextScaleMetrics`), so `offsets[k + 1] - offsets[k]` returns the
    /// original height bit-exactly and the re-accumulation reproduces the same
    /// operand sequence a full `build` would use.
    ///
    /// Fail-closed: every precondition that would make the result diverge from
    /// a full rebuild returns nil so the caller falls back to the full pass.
    /// `installedRowOffsets` MUST come from an exact build under the same
    /// `metrics` — splicing exact heights into the synchronous approximate
    /// index would mix two height models.
    static func splice(
        installedRowOffsets: [CGFloat],
        installedRowIndexByID: [UUID: Int],
        before: [SubtitleSegment],
        after: [SubtitleSegment],
        beforeRange: Range<Int>,
        afterRange: Range<Int>,
        metrics: SubtitleEditorViewportIndexBuildMetrics
    ) -> SubtitleEditorViewportIndexBuildResult? {
        guard installedRowOffsets.count == before.count + 1,
              installedRowOffsets.first == 0,
              beforeRange.lowerBound >= 0,
              beforeRange.upperBound <= before.count,
              afterRange.lowerBound == beforeRange.lowerBound,
              afterRange.lowerBound >= 0,
              afterRange.upperBound <= after.count,
              // The untouched suffix must line up positionally on both sides,
              // otherwise the recovered heights belong to different rows.
              before.count - beforeRange.upperBound == after.count - afterRange.upperBound else {
            return nil
        }

        var offsets: [CGFloat] = []
        offsets.reserveCapacity(after.count + 1)
        offsets.append(contentsOf: installedRowOffsets[0...beforeRange.lowerBound])
        var runningHeight = offsets[offsets.count - 1]
        for position in afterRange {
            let row = after[position]
            runningHeight += exactRowHeight(
                text: row.text,
                isGap: row.isGap,
                metrics: metrics
            )
            offsets.append(runningHeight)
        }
        for position in beforeRange.upperBound..<before.count {
            runningHeight += installedRowOffsets[position + 1] - installedRowOffsets[position]
            offsets.append(runningHeight)
        }

        guard offsets.count == after.count + 1 else { return nil }
        // Structural fail-closed check: a spliced index that is not monotonic
        // would break every binary search in `SubtitleEditorViewportIndex`.
        for position in 1..<offsets.count where offsets[position] < offsets[position - 1] {
            return nil
        }

        let idsPreserved = beforeRange.count == afterRange.count
            && (0..<beforeRange.count).allSatisfy { offset in
                before[beforeRange.lowerBound + offset].id
                    == after[afterRange.lowerBound + offset].id
            }
        let indices: [UUID: Int]
        if idsPreserved {
            // Prefix, replaced region and suffix all keep their ids at their
            // existing positions, so the installed map already equals the map a
            // full rebuild would produce.
            indices = installedRowIndexByID
        } else {
            var rebuilt: [UUID: Int] = [:]
            rebuilt.reserveCapacity(after.count)
            for (position, row) in after.enumerated() {
                rebuilt[row.id] = position
            }
            indices = rebuilt
        }
        return SubtitleEditorViewportIndexBuildResult(
            rowOffsets: offsets,
            rowIndexByID: indices
        )
    }
}

/// Row-height-scoped difference between two subtitle snapshots.
///
/// A subtitle editor row height derives from `text` (wrapped at the current
/// width) and `isGap` only — see `SubtitleEditorViewportIndexBuildItem`, which
/// is the complete input to the exact builder. Timing, speaker and source
/// fields cannot move a single row offset, yet every one of them advances
/// `subtitleSourceRevision` and therefore used to schedule an all-row rebuild.
/// This classifier is what lets the cache tell those apart.
nonisolated enum SubtitleEditorViewportRowContentDiff {
    nonisolated enum Shape: Equatable, Sendable {
        /// Identical ids, texts and gap flags in identical order — no row
        /// offset can have moved.
        case rowContentUnchanged
        /// Equal prefix and suffix around one bounded changed middle.
        case boundedReplacement(before: Range<Int>, after: Range<Int>)
        /// The changed middle is wider than the bound, so a full rebuild is
        /// the cheaper honest answer.
        case wholeDocument
    }

    nonisolated struct Result: Equatable, Sendable {
        let shape: Shape
        /// Only meaningful with `rowContentUnchanged`: distinguishes a retime
        /// commit from a revision bump that moved no layout input at all.
        let hasTimingDifference: Bool
    }

    static func classify(
        before: [SubtitleSegment],
        after: [SubtitleSegment],
        maximumReplacementWidth: Int
    ) -> Result {
        let beforeCount = before.count
        let afterCount = after.count
        let sharedLimit = min(beforeCount, afterCount)
        var prefixCount = 0
        var hasTimingDifference = false
        while prefixCount < sharedLimit,
              rowContentMatches(before[prefixCount], after[prefixCount]) {
            let previous = before[prefixCount]
            let current = after[prefixCount]
            if previous.start != current.start || previous.end != current.end {
                hasTimingDifference = true
            }
            prefixCount += 1
        }
        if prefixCount == beforeCount, prefixCount == afterCount {
            return Result(
                shape: .rowContentUnchanged,
                hasTimingDifference: hasTimingDifference
            )
        }
        var suffixCount = 0
        while suffixCount < sharedLimit - prefixCount,
              rowContentMatches(
                before[beforeCount - 1 - suffixCount],
                after[afterCount - 1 - suffixCount]
              ) {
            suffixCount += 1
        }
        let beforeMiddle = prefixCount..<(beforeCount - suffixCount)
        let afterMiddle = prefixCount..<(afterCount - suffixCount)
        guard max(beforeMiddle.count, afterMiddle.count) <= max(0, maximumReplacementWidth) else {
            return Result(shape: .wholeDocument, hasTimingDifference: false)
        }
        return Result(
            shape: .boundedReplacement(before: beforeMiddle, after: afterMiddle),
            hasTimingDifference: false
        )
    }

    @inline(__always)
    private static func rowContentMatches(
        _ lhs: SubtitleSegment,
        _ rhs: SubtitleSegment
    ) -> Bool {
        lhs.id == rhs.id && lhs.isGap == rhs.isGap && lhs.text == rhs.text
    }
}

/// Why the subtitle-editor viewport index was invalidated. `rebuild_action`
/// records the outcome; this records the cause, which is the only way to tell
/// a retime drag (must cost nothing) from a text edit (must cost one row) from
/// a panel resize (must cost the document).
nonisolated enum SubtitleEditorViewportIndexRebuildReason: String, Sendable {
    /// Nothing height-relevant moved; the resolve did not reach the planner.
    case signatureUnchanged = "signature_unchanged"
    /// No usable index is installed yet (project open, first geometry pass).
    case firstBuild = "first_build"
    /// The document holds no rows, so there is nothing to index. This used to
    /// schedule a debounced background pass over zero subtitles — the source of
    /// the "0 subtitles took 270.9 ms" record, which was measuring the debounce.
    case emptyDocument = "empty_document"
    /// Text scale / row-height metrics changed: every row height changes.
    case fontChange = "font_change"
    /// The wrapping width changed: every soft-wrapped row may change.
    case viewportResize = "viewport_resize"
    case displayScaleChange = "display_scale_change"
    /// Same ids/texts/gaps, different segment times. Row offsets cannot move.
    case timingOnly = "timing_only"
    /// Same row-height inputs and same timings — a revision bump from a field
    /// the editor layout does not read (speaker, source, index renumber).
    case revisionBumpNoLayoutChange = "revision_bump_no_layout_change"
    /// A bounded region changed with the row count intact.
    case textEdit = "text_edit"
    /// A bounded region changed the row count (add/delete/split/merge).
    case countChange = "count_change"
    /// The change is wider than the bound, or the installed index no longer
    /// describes the incoming document.
    case documentReplaced = "document_replaced"
}

/// Refines `SubtitleEditorViewportIndexInvalidationPolicy` with the row-content
/// diff so a signature change no longer implies an all-row rebuild.
nonisolated enum SubtitleEditorViewportIndexRebuildPolicy {
    /// Rows re-laid out synchronously on the main actor by the incremental
    /// splice. One `SubtitleEditorLineWrappingPolicy.displayLines` call per row
    /// is tens of microseconds; the common edits (text edit, split, merge,
    /// add/delete row) touch one to three rows. Anything wider takes the
    /// background pass rather than risk the 240Hz input budget.
    static let incrementalRowBudget = 8

    /// Bound handed to the diff. Wider changes are reported as
    /// `document_replaced` instead of pretending to be a local edit.
    static let maximumReplacementWidth = 64

    nonisolated struct Decision: Equatable, Sendable {
        let action: SubtitleEditorViewportIndexInvalidationPolicy.Action
        let reason: SubtitleEditorViewportIndexRebuildReason
    }

    /// `rowContentDiff` is a closure because the diff is an O(n) walk that must
    /// not run when the metrics already invalidated every row.
    static func decide(
        previous: SubtitleEditorViewportIndexInvalidationPolicy.Signature?,
        next: SubtitleEditorViewportIndexInvalidationPolicy.Signature,
        installedRowCount: Int,
        installedIndexIsExactForInstalledContent: Bool,
        incrementalRowBudget: Int = SubtitleEditorViewportIndexRebuildPolicy.incrementalRowBudget,
        rowContentDiff: () -> SubtitleEditorViewportRowContentDiff.Result
    ) -> Decision {
        // An empty document's exact index is the empty index the cache already
        // starts with, so there is never anything to build for it.
        guard next.subtitleCount > 0 || installedRowCount > 0 else {
            return Decision(
                action: .keepInstalledIndex,
                reason: previous == next ? .signatureUnchanged : .emptyDocument
            )
        }
        guard let previous else {
            return Decision(action: .rebuildFromApproximate, reason: .firstBuild)
        }
        guard previous != next else {
            return Decision(action: .keepInstalledIndex, reason: .signatureUnchanged)
        }
        guard installedRowCount > 0 else {
            return Decision(action: .rebuildFromApproximate, reason: .firstBuild)
        }

        // Metrics dominate the document diff: they move every row height, so
        // no local splice can help and the diff is not worth walking.
        let fullRebuild: SubtitleEditorViewportIndexInvalidationPolicy.Action =
            installedRowCount == next.subtitleCount
                ? .preserveInstalledIndexAndRebuild
                : .rebuildFromApproximate
        if previous.metrics.fontSize != next.metrics.fontSize
            || previous.metrics.singleLineRowHeight != next.metrics.singleLineRowHeight
            || previous.metrics.multiLineRowHeight != next.metrics.multiLineRowHeight
            || previous.metrics.subtitleLineSpacing != next.metrics.subtitleLineSpacing
            || previous.metrics.maxLineCount != next.metrics.maxLineCount {
            return Decision(action: fullRebuild, reason: .fontChange)
        }
        if previous.metrics.wrappingWidth != next.metrics.wrappingWidth {
            return Decision(action: fullRebuild, reason: .viewportResize)
        }
        if previous.displayScale != next.displayScale {
            return Decision(action: fullRebuild, reason: .displayScaleChange)
        }

        let diff = rowContentDiff()
        switch diff.shape {
        case .rowContentUnchanged:
            // A stale installed row count can only be recovered by a rebuild,
            // even though the document itself did not move a row.
            guard installedRowCount == next.subtitleCount else {
                return Decision(action: .rebuildFromApproximate, reason: .documentReplaced)
            }
            return Decision(
                action: .keepInstalledIndex,
                reason: diff.hasTimingDifference ? .timingOnly : .revisionBumpNoLayoutChange
            )
        case let .boundedReplacement(beforeRange, afterRange):
            let reason: SubtitleEditorViewportIndexRebuildReason =
                beforeRange.count == afterRange.count ? .textEdit : .countChange
            if installedIndexIsExactForInstalledContent,
               max(beforeRange.count, afterRange.count) <= max(0, incrementalRowBudget) {
                return Decision(action: .incrementalSplice, reason: reason)
            }
            return Decision(action: fullRebuild, reason: reason)
        case .wholeDocument:
            return Decision(action: fullRebuild, reason: .documentReplaced)
        }
    }
}

enum SubtitleEditorViewportWindowPolicy {
    static let settledMarginViewportCount: CGFloat = 1

    enum MovementDirection: Equatable {
        case towardEarlierRows
        case towardLaterRows
        case stationary
    }

    /// During movement the already-materialized retained window is recycled.
    /// If the viewport leaves it, only the newly visible rows enter. The
    /// one-screen prewarm is added once the reusable scroll-driver timer reports
    /// settle, preventing off-screen row creation on every pan/playback tick.
    static func resolve(
        index: SubtitleEditorViewportIndex,
        contentOffsetY: CGFloat,
        viewportHeight: CGFloat,
        previousRange: Range<Int>?,
        isMovementSettled: Bool,
        lastMovementDirection: MovementDirection = .stationary,
        requiredRowID: UUID? = nil,
        isWindowingEnabled: Bool = EditorViewportWindowingFeature.isEnabled
    ) -> Range<Int> {
        guard isWindowingEnabled else { return 0..<index.rowCount }
        let resolvedContentOffsetY: CGFloat
        if let requiredRowID,
           let requiredRowIndex = index.rowIndexByID[requiredRowID],
           let requiredRowRange = index.verticalRange(for: requiredRowID) {
            let currentVisibleRange = index.materializedRange(
                contentOffsetY: contentOffsetY,
                viewportHeight: viewportHeight,
                marginViewportCount: 0
            )
            resolvedContentOffsetY = currentVisibleRange.contains(requiredRowIndex)
                ? contentOffsetY
                : max(
                    0,
                    (requiredRowRange.minY + requiredRowRange.maxY) / 2
                        - viewportHeight / 2
                )
        } else {
            resolvedContentOffsetY = contentOffsetY
        }
        let visibleRange = index.materializedRange(
            contentOffsetY: resolvedContentOffsetY,
            viewportHeight: viewportHeight,
            marginViewportCount: 0
        )
        guard !visibleRange.isEmpty else { return visibleRange }

        if !isMovementSettled,
           let previousRange,
           index.covers(visibleRange, with: previousRange) {
            return previousRange
        }

        guard isMovementSettled else { return visibleRange }
        let directionalMargins: (preceding: CGFloat, following: CGFloat)
        switch lastMovementDirection {
        case .towardEarlierRows:
            directionalMargins = (1.5, 0.5)
        case .towardLaterRows:
            directionalMargins = (0.5, 1.5)
        case .stationary:
            directionalMargins = (settledMarginViewportCount, settledMarginViewportCount)
        }
        return index.materializedRange(
            contentOffsetY: resolvedContentOffsetY,
            viewportHeight: viewportHeight,
            precedingMarginViewportCount: directionalMargins.preceding,
            followingMarginViewportCount: directionalMargins.following
        )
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
