import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// Owner (2026-07-29), two instructions in one session:
///
/// 1. "자막에디터에 자막로그가 팝업으로 빠졌으니 자막을 더 길게 표시해"
/// 2. "처음에 파형 불러올 때 클립세그먼트에 눈금은 왜 뜨는 거냐? 없어도 될 것 같은데"
///
/// The first is a WIDTH change, never a height change: the row already grows to
/// fit up to `subtitleEditorDisplayMaxLineCount` lines, so what limited the
/// caption was the horizontal lane. Two things ate it — the 68pt edit-log
/// column (now in the popup) and a wrap budget that assumed a flat 110pt time
/// column while the row rendered ~174pt. Every test below therefore pins BOTH
/// "the lane got wider" AND "no row got taller", because a widening that costs
/// visible rows would be a net loss.
@MainActor
struct SubtitleTextLaneAndLoadingGridOwner0729Tests {

    // MARK: - Fixed reference values

    /// The panel width the rows are laid out in. Any value works; the assertions
    /// are all differences, so the absolute number never leaks into a result.
    private let scrollViewportWidth: CGFloat = 760

    private var defaultSettings: EditorInterfaceSettings { EditorInterfaceSettings() }

    /// What `subtitleTextWrappingWidth` produced before this change: the flat
    /// 110pt time-column assumption plus the 200pt lane budget that still
    /// reserved the edit-log column.
    private func legacyWrappingWidth(hidesTimeTags: Bool) -> CGFloat {
        let legacyFixedLaneBudget: CGFloat = 200
        let legacyPanelWidth = scrollViewportWidth
            + (hidesTimeTags ? SubtitleEditorPanelLayoutMetrics.timeTagColumnWidth : 0)
        return legacyPanelWidth
            - SubtitleEditorPanelLayoutMetrics.rowContentLeadingPadding
            - SubtitleEditorPanelLayoutMetrics.rowContentTrailingPadding
            - SubtitleEditorPanelLayoutMetrics.scrollbarClearanceFromRows
            - SubtitleEditorPanelLayoutMetrics.timeTagColumnWidth
            - legacyFixedLaneBudget
    }

    private func currentWrappingWidth(renderedTimeTagColumnWidth: CGFloat) -> CGFloat {
        SubtitleEditorPanelLayoutMetrics.subtitleTextWrappingWidth(
            forPanelWidth: SubtitleEditorPanelLayoutMetrics.rowTextLayoutWidth(
                scrollViewportWidth: scrollViewportWidth,
                renderedTimeTagColumnWidth: renderedTimeTagColumnWidth
            )
        )
    }

    private func renderedTimeColumn(visibleCellCount: Int) -> CGFloat {
        SubtitleEditorPanelLayoutMetrics.renderedTimeTagColumnWidth(
            fontSize: EditorTextScaleMetrics.editorFontSize(for: defaultSettings),
            hidesCentiseconds: defaultSettings.textSizeStep >= 3,
            visibleCellCount: visibleCellCount
        )
    }

    // MARK: - 1. the subtitle text lane actually got longer

    /// The edit-log column and the 16pt gap ahead of it left the lane budget.
    /// The later fixed marker slot consumes 14 + 16pt of that reclaimed width,
    /// leaving a net 54pt for the caption.
    @Test func editLogColumnLeftTheFixedLaneBudgetAndGaveItsWidthToTheText() {
        let legacyFixedLaneBudget: CGFloat = 200
        let reclaimed = legacyFixedLaneBudget
            - SubtitleEditorPanelLayoutMetrics.subtitleTextFixedLaneBudget
        #expect(
            reclaimed == SubtitleEditorPanelLayoutMetrics.subtitleSourceLabelColumnWidth
                + SubtitleEditorPanelLayoutMetrics.rowLaneSpacing
                - SubtitleEditorRowWarningPresentation.reservedWidth
                - SubtitleEditorPanelLayoutMetrics.rowLaneSpacing
        )
        #expect(reclaimed == 54)
        // The warning slot and the delete control stay reserved — the trailing
        // lane must not shift between a warned and an unwarned row.
        #expect(
            SubtitleEditorPanelLayoutMetrics.subtitleTextFixedLaneBudget
                > SubtitleEditorRowWarningPresentation.reservedWidth
                + SubtitleEditorDeleteControlVisualContract.hitTargetSize
        )
    }

    /// The headline regression guard: in EVERY time-tag configuration the
    /// caption lane is strictly wider than it was. If a later change re-narrows
    /// it, this fails.
    @Test func everyTimeTagConfigurationGivesTheCaptionMoreWidthThanBefore() {
        // start + end (normal mode, default settings)
        let pair = currentWrappingWidth(
            renderedTimeTagColumnWidth: renderedTimeColumn(visibleCellCount: 2)
        )
        #expect(pair > legacyWrappingWidth(hidesTimeTags: false))

        // start only (edit mode, owner 1-A)
        let startOnly = currentWrappingWidth(
            renderedTimeTagColumnWidth: renderedTimeColumn(visibleCellCount: 1)
        )
        #expect(startOnly > legacyWrappingWidth(hidesTimeTags: false))

        // no time column at all
        let none = currentWrappingWidth(renderedTimeTagColumnWidth: 0)
        #expect(none > legacyWrappingWidth(hidesTimeTags: true))

        // A narrower rendered column can only mean a wider caption lane.
        #expect(startOnly > pair)
        #expect(none > startOnly)
    }

    /// The wrap width must equal the lane the row actually draws, otherwise the
    /// per-line `.lineLimit(1) / .truncationMode(.tail)` eats the tail and the
    /// caption reads SHORTER than it is. Reconstructed here from the row's own
    /// geometry rather than from the metrics function, so the two can be
    /// compared independently.
    @Test func wrapWidthEqualsTheLaneTheRowActuallyDraws() {
        for visibleCellCount in [0, 1, 2] {
            let rendered = renderedTimeColumn(visibleCellCount: visibleCellCount)
            let spacing = SubtitleEditorPanelLayoutMetrics.rowLaneSpacing
            // time → content, content → Spacer(8) → trailing lane,
            // fixed marker/warning pair → Del, Del + its 2pt trailing padding.
            let drawnLane = scrollViewportWidth
                - SubtitleEditorPanelLayoutMetrics.scrollbarClearanceFromRows
                - SubtitleEditorPanelLayoutMetrics.rowContentLeadingPadding
                - SubtitleEditorPanelLayoutMetrics.rowContentTrailingPadding
                - rendered
                - spacing
                - (spacing + 8 + spacing)
                - SubtitleEditorRowWarningPresentation.reservedWidth * 2
                - spacing * 2
                - SubtitleEditorDeleteControlVisualContract.hitTargetSize
                - 2

            let wrapped = currentWrappingWidth(renderedTimeTagColumnWidth: rendered)
            #expect(abs(wrapped - drawnLane) < 0.000_001)
        }
    }

    /// The legacy path over-reported the lane by the difference between the
    /// flat 110 and the rendered column — that gap is exactly what produced the
    /// "…" tails. Pinning the sign here documents the bug direction.
    @Test func theOldFlatTimeColumnAssumptionOverReportedTheLane() {
        let renderedPair = renderedTimeColumn(visibleCellCount: 2)
        #expect(renderedPair > SubtitleEditorPanelLayoutMetrics.timeTagColumnWidth)

        let renderedStartOnly = renderedTimeColumn(visibleCellCount: 1)
        #expect(renderedStartOnly < SubtitleEditorPanelLayoutMetrics.timeTagColumnWidth)

        #expect(renderedTimeColumn(visibleCellCount: 0) == 0)
    }

    /// `hidesTimeTags` used to be a bespoke `+ timeTagColumnWidth` at three
    /// call sites. It is now the degenerate case of one function, and it must
    /// still produce the identical number.
    @Test func hiddenTimeTagsStayTheDegenerateCaseOfOneFunction() {
        #expect(
            SubtitleEditorPanelLayoutMetrics.rowTextLayoutWidth(
                scrollViewportWidth: scrollViewportWidth,
                renderedTimeTagColumnWidth: 0
            ) == scrollViewportWidth + SubtitleEditorPanelLayoutMetrics.timeTagColumnWidth
        )
        // A negative rendered width can never widen the lane past the flat
        // assumption.
        #expect(
            SubtitleEditorPanelLayoutMetrics.rowTextLayoutWidth(
                scrollViewportWidth: scrollViewportWidth,
                renderedTimeTagColumnWidth: -50
            ) == scrollViewportWidth + SubtitleEditorPanelLayoutMetrics.timeTagColumnWidth
        )
    }

    // MARK: - 2. no row got taller, so no visible row was lost

    /// The owner asked for a longer caption, not a taller row. A wider lane
    /// wraps the same text into the same or fewer lines, so every row height is
    /// ≤ its old height and the visible row count can only go up.
    @Test func widerLaneNeverMakesARowTallerSoTheListNeverGetsShorter() {
        let settings = defaultSettings
        let fontSize = EditorTextScaleMetrics.editorFontSize(for: settings)
        let maxLines = SubtitleEditorSpeakerLaneLayout.subtitleEditorDisplayMaxLineCount
        let samples = [
            "짧은 자막",
            "이 자막은 한 줄에 다 들어가지 않을 만큼 충분히 길게 작성된 문장입니다.",
            "A reasonably long English caption line that will certainly need to wrap "
                + "more than once inside the subtitle editor row lane.",
            "혼합 script 자막 with English words 그리고 한국어가 함께 들어간 긴 문장 "
                + "테스트 케이스입니다."
        ]

        let legacy = legacyWrappingWidth(hidesTimeTags: false)
        for visibleCellCount in [0, 1, 2] {
            let current = currentWrappingWidth(
                renderedTimeTagColumnWidth: renderedTimeColumn(
                    visibleCellCount: visibleCellCount
                )
            )
            #expect(current > legacy)

            for text in samples {
                let legacyLines = SubtitleEditorLineWrappingPolicy.displayLines(
                    for: text,
                    width: legacy,
                    fontSize: fontSize,
                    maxLines: maxLines
                ).count
                let currentLines = SubtitleEditorLineWrappingPolicy.displayLines(
                    for: text,
                    width: current,
                    fontSize: fontSize,
                    maxLines: maxLines
                ).count
                #expect(currentLines <= legacyLines)

                let legacyHeight = SubtitleEditorPanelLayoutMetrics.rowHeight(
                    forDisplayedLineCount: legacyLines,
                    settings: settings,
                    maxLineCount: maxLines
                )
                let currentHeight = SubtitleEditorPanelLayoutMetrics.rowHeight(
                    forDisplayedLineCount: currentLines,
                    settings: settings,
                    maxLineCount: maxLines
                )
                #expect(currentHeight <= legacyHeight)
            }
        }
    }

    /// The same guarantee at document scale: total content height cannot grow,
    /// so a viewport of fixed height cannot end up showing fewer rows.
    @Test func documentContentHeightNeverGrows() {
        let settings = defaultSettings
        let fontSize = EditorTextScaleMetrics.editorFontSize(for: settings)
        let maxLines = SubtitleEditorSpeakerLaneLayout.subtitleEditorDisplayMaxLineCount
        let legacy = legacyWrappingWidth(hidesTimeTags: false)
        let current = currentWrappingWidth(
            renderedTimeTagColumnWidth: renderedTimeColumn(visibleCellCount: 2)
        )

        var legacyTotal: CGFloat = 0
        var currentTotal: CGFloat = 0
        for index in 0..<40 {
            let text = "자막 \(index) — 이 문장은 편집기 한 줄 폭을 넘도록 충분히 "
                + "길게 만들어진 테스트 캡션입니다."
            for (width, total) in [(legacy, 0), (current, 1)] {
                let lines = SubtitleEditorLineWrappingPolicy.displayLines(
                    for: text,
                    width: width,
                    fontSize: fontSize,
                    maxLines: maxLines
                ).count
                let height = SubtitleEditorPanelLayoutMetrics.rowHeight(
                    forDisplayedLineCount: lines,
                    settings: settings,
                    maxLineCount: maxLines
                )
                if total == 0 {
                    legacyTotal += height
                } else {
                    currentTotal += height
                }
            }
        }
        #expect(currentTotal <= legacyTotal)
    }

    // MARK: - the cell count that sizes the column

    /// The column width is derived from a settings-only cell count, so one
    /// value serves every row. It must agree with what `display` actually
    /// renders for a concrete segment, across the whole switch matrix.
    @Test func settingsOnlyCellCountMatchesWhatDisplayRenders() {
        for rendersTimeTags in [true, false] {
            for usesEditMode in [true, false] {
                for showsStart in [true, false] {
                    for showsEnd in [true, false] {
                        let display = SubtitleRowTimeLabelPolicy.display(
                            startSeconds: 12.5,
                            endSeconds: 15.0,
                            fps: 30,
                            rendersTimeTags: rendersTimeTags,
                            usesEditModeRowPresentation: usesEditMode,
                            settingsShowsStart: showsStart,
                            settingsShowsEnd: showsEnd,
                            format: .clock,
                            includesCentiseconds: true
                        )
                        let rendered = [display.startText, display.endText]
                            .compactMap { $0 }
                            .count
                        let predicted = SubtitleRowTimeLabelPolicy.visibleCellCount(
                            rendersTimeTags: rendersTimeTags,
                            usesEditModeRowPresentation: usesEditMode,
                            settingsShowsStart: showsStart,
                            settingsShowsEnd: showsEnd
                        )
                        #expect(predicted == rendered)
                    }
                }
            }
        }
    }

    /// The row and the wrap budget must read the same function, or the "…"
    /// truncation comes straight back.
    @Test func theRowSizesItsTimeColumnThroughTheSharedFunction() throws {
        let rowSource = try sourceText(
            "Taption/UI/Release/SubtitleEditorRowComponents.swift"
        )
        let column = try sourceSlice(
            in: rowSource,
            from: "var timeTagColumnWidth: CGFloat {",
            to: "var speakerIconLaneWidth"
        )
        #expect(
            column.contains(
                "SubtitleEditorPanelLayoutMetrics.renderedTimeTagColumnWidth("
            )
        )

        let panelSource = try sourceText(
            "Taption/UI/Release/SubtitleEditorPanelView.swift"
        )
        #expect(panelSource.contains("SubtitleEditorPanelLayoutMetrics.rowTextLayoutWidth("))
        // The bespoke per-call-site compensation is gone.
        #expect(
            !panelSource.contains(
                "+ (hidesTimeTags ? SubtitleEditorPanelLayoutMetrics.timeTagColumnWidth : 0)"
            )
        )
    }

    // MARK: - 3. the loading ticks over the clip segments

    /// Owner: the grid drew in the same band as the clip strip, so its
    /// full-height second ticks ran through the clip segments while the
    /// waveform was still decoding.
    @Test func loadingDrawsNoGridWhileThePermanentFallbackKeepsIt() {
        #expect(
            WaveformFallbackTimelineGridPolicy.drawsGrid(
                isLoading: true,
                usesFallbackTimeline: false
            ) == false
        )
        // Loading wins even when the fallback flag is already set: the load is
        // transient and the ruler above already carries the ticks.
        #expect(
            WaveformFallbackTimelineGridPolicy.drawsGrid(
                isLoading: true,
                usesFallbackTimeline: true
            ) == false
        )
        // No audio track at all — the waveform is never coming, so the grid
        // stays as the lane's only time-domain content.
        #expect(
            WaveformFallbackTimelineGridPolicy.drawsGrid(
                isLoading: false,
                usesFallbackTimeline: true
            )
        )
        #expect(
            WaveformFallbackTimelineGridPolicy.drawsGrid(
                isLoading: false,
                usesFallbackTimeline: false
            ) == false
        )
    }

    /// Removing the grid must not leave a blank band. The three things that
    /// keep the lane readable during a load are asserted at the source level,
    /// because they live in three different view builders that a later change
    /// could drop independently.
    @Test func theLoadingLaneIsNotBlankWithoutTheGrid() throws {
        let waveformSource = try sourceText("Taption/UI/Release/WaveformPanelView.swift")

        // 1. The grid is gated through the policy, not deleted outright.
        #expect(waveformSource.contains("WaveformFallbackTimelineGridPolicy.drawsGrid("))
        #expect(waveformSource.contains("isLoading: loadState.isLoading"))

        // 2. "Loading waveform… NN%" still renders, in its screen-space slot.
        #expect(
            waveformSource.contains(
                "private func waveformStatusMessage() -> WaveformStatusMessage?"
            )
        )
        #expect(waveformSource.contains("waveformStatusMessageForeground("))
        #expect(waveformSource.contains("AppUIStrings.loadingWaveformProgressMessage"))

        // 3. The ruler above the lane is gated on the media duration, never on
        //    the waveform, so its ticks and time labels survive the whole load.
        #expect(
            waveformSource.contains(
                "if videoState.duration <= 0, videoState.totalFrames <= 0 {"
            )
        )
        #expect(waveformSource.contains("TimelineRulerView("))

        // 4. The clip segments keep rendering in the same band.
        #expect(waveformSource.contains("NLEClipStripView("))

        // The placeholder keeps its accessibility element either way.
        let fallbackSource = try sourceText(
            "Taption/UI/Release/WaveformFallbackTimelineView.swift"
        )
        #expect(fallbackSource.contains(".accessibilityElement(children: .ignore)"))
        #expect(fallbackSource.contains(".accessibilityLabel(message)"))
        #expect(fallbackSource.contains("if drawsGrid {"))
    }

    // MARK: - source helpers

    private func sourceText(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }

    private func sourceSlice(
        in source: String,
        from startNeedle: String,
        to endNeedle: String
    ) throws -> Substring {
        let start = try #require(source.range(of: startNeedle))
        let end = try #require(
            source.range(of: endNeedle, range: start.upperBound..<source.endIndex)
        )
        return source[start.lowerBound..<end.lowerBound]
    }
}
