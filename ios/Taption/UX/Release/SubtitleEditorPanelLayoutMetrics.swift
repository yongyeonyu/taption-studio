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

    static func topActionRailReservation(topMenuRailLift: CGFloat) -> CGFloat {
        // The rail band IS the unified top menu bar: reserve exactly the bar
        // height below the lifted strip so the whole band reads as one bar.
        max(0, EditorTopChromePresentation.topMenuBarHeight - max(0, topMenuRailLift))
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
    /// Fixed lanes surrounding the flexible subtitle text: time tags, row
    /// spacings, warning/marker lane, Del button and scrollbar clearance.
    /// Keeping this in the shared metrics file makes viewport row-height
    /// indexing and the actual row use the same wrap width.
    static let subtitleTextFixedLaneBudget: CGFloat = 104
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
        let maxLineCount = max(1, metrics.maxLineCount)
        for (index, item) in items.enumerated() {
            if Task.isCancelled {
                return SubtitleEditorViewportIndexBuildResult(
                    rowOffsets: [],
                    rowIndexByID: [:]
                )
            }
            indices[item.id] = index
            if item.isGap {
                runningHeight += metrics.singleLineRowHeight
            } else {
                let lineCount = SubtitleEditorLineWrappingPolicy.displayLines(
                    for: item.text,
                    width: metrics.wrappingWidth,
                    fontSize: metrics.fontSize,
                    maxLines: maxLineCount
                ).count
                let resolvedLineCount = max(1, min(lineCount, maxLineCount))
                if resolvedLineCount == 1 {
                    runningHeight += metrics.singleLineRowHeight
                } else {
                    let stackedLineHeight =
                        SubtitleEditorSpeakerLaneLayout.subtitleLineHeight(
                            fontSize: metrics.fontSize
                        )
                        * CGFloat(resolvedLineCount)
                        + metrics.subtitleLineSpacing * CGFloat(resolvedLineCount - 1)
                        + 10
                    runningHeight += max(
                        metrics.multiLineRowHeight,
                        ceil(stackedLineHeight)
                    )
                }
            }
            offsets.append(runningHeight)
        }
        return SubtitleEditorViewportIndexBuildResult(
            rowOffsets: offsets,
            rowIndexByID: indices
        )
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
