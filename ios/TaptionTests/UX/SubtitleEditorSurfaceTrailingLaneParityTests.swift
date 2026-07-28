import Foundation
import Testing
@testable import Taption

/// B-3 surface parity, item #9b — owner (07-29) decided the trailing anchor
/// wins. These tests pin the NEW contract on both surfaces and reject the old
/// shapes so the mismatch cannot come back:
///
/// * shipping SwiftUI row (`SubtitleEditorRowComponents.swift`)
/// * retained scrub transcript (`SubtitleEditorScrubTranscriptSurface.swift`)
///
/// Order in both: marker flag → warning triangle → source label → Del.
struct SubtitleEditorSurfaceTrailingLaneParityTests {
    @Test func ShippingRowDrawsWarningThenSourceLabelInTheTrailingLane() throws {
        let rowSource = try sourceText("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        let row = try sourceSlice(
            in: rowSource,
            from: "var subtitleRow: some View",
            to: "/// Owner P2/P4 + 07-17"
        )

        #expect(row.contains("markerFlagBadge"))
        #expect(row.contains("subtitleWarningTriangleButton"))
        #expect(row.contains("subtitleSourceLabelView"))
        #expect(
            sourceOrder(
                in: String(row),
                first: "markerFlagBadge",
                second: "subtitleWarningTriangleButton"
            )
        )
        #expect(
            sourceOrder(
                in: String(row),
                first: "subtitleWarningTriangleButton",
                second: "subtitleSourceLabelView"
            )
        )
        #expect(
            sourceOrder(
                in: String(row),
                first: "subtitleSourceLabelView",
                second: "SubtitleEditorCircularDeleteButton"
            )
        )
    }

    /// Old shape rejected: the source label used to be built inline right
    /// after the subtitle text, before the `Spacer`, so its x followed each
    /// row's text length.
    @Test func ShippingRowNoLongerAnchorsTheSourceLabelToTheTextTail() throws {
        let rowSource = try sourceText("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        let row = try sourceSlice(
            in: rowSource,
            from: "var subtitleRow: some View",
            to: "/// Owner P2/P4 + 07-17"
        )

        #expect(!row.contains("SubtitleEditLogDisplayPolicy.displayText("))
        #expect(
            sourceOrder(
                in: String(row),
                first: "Spacer(minLength: 8)",
                second: "subtitleSourceLabelView"
            )
        )
    }

    @Test func ShippingRowGivesTheSourceLabelAFixedRightAlignedColumn() throws {
        let rowSource = try sourceText("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        let label = try sourceSlice(
            in: rowSource,
            from: "var subtitleSourceLabelView: some View",
            to: "var rendersHighlightFullTextOverlay"
        )

        #expect(label.contains("SubtitleEditorPanelLayoutMetrics.subtitleSourceLabelColumnWidth"))
        #expect(label.contains("alignment: .trailing"))
        // A flexible `maxWidth` would let the column move again.
        #expect(!label.contains("maxWidth: 120"))
    }

    @Test func ScrubSurfaceDrawsTheSameTrailingOrderAsTheShippingRow() throws {
        let scrubSource = try sourceText(
            "Taption/UI/Release/SubtitleEditorScrubTranscriptSurface.swift"
        )
        let draw = try sourceSlice(
            in: scrubSource,
            from: "var trailingX = deleteFrame.minX",
            to: "if let primary = presentation.gapPrimaryActionText"
        )

        // Drawn right-to-left, so the source order is the reverse of the
        // visual order: label, then warning, then marker.
        #expect(
            sourceOrder(
                in: String(draw),
                first: "presentation.editLogText",
                second: "presentation.warningColor"
            )
        )
        #expect(
            sourceOrder(
                in: String(draw),
                first: "presentation.warningColor",
                second: "presentation.markerColor"
            )
        )
        #expect(draw.contains("drawTrailingText("))
        #expect(
            draw.contains("SubtitleEditorPanelLayoutMetrics.subtitleSourceLabelColumnWidth")
        )
    }

    @Test func BothSurfacesShareOneTrailingLaneSpacingConstant() throws {
        let scrubSource = try sourceText(
            "Taption/UI/Release/SubtitleEditorScrubTranscriptSurface.swift"
        )
        #expect(
            scrubSource.contains("SubtitleEditorRowTrailingLanePolicy.elementSpacing")
        )
        #expect(
            SubtitleEditorRowTrailingLanePolicy.elementSpacing
                == SubtitleEditorPanelLayoutMetrics.rowLaneSpacing
        )

        let rowSource = try sourceText("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        let row = try sourceSlice(
            in: rowSource,
            from: "var subtitleRow: some View",
            to: "/// Owner P2/P4 + 07-17"
        )
        #expect(row.contains("spacing: SubtitleEditorPanelLayoutMetrics.rowLaneSpacing"))
    }

    /// 1-C(5): the 1-B in-place overlay repeats the same trailing group, so
    /// the overlay and the row underneath cannot read as two layouts.
    @Test func HighlightOverlayRepeatsTheSameTrailingGroup() throws {
        let rowSource = try sourceText("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        let overlay = try sourceSlice(
            in: rowSource,
            from: "var subtitleHighlightFullTextOverlay: some View",
            to: "var subtitleHighlightFullTextOverlayBackground"
        )

        #expect(overlay.contains("subtitleWarningTriangleIcon"))
        #expect(overlay.contains("subtitleSourceLabelText"))
        #expect(
            sourceOrder(
                in: String(overlay),
                first: "subtitleWarningTriangleIcon",
                second: "subtitleSourceLabelText"
            )
        )
        #expect(overlay.contains("allowsHitTesting(false)"))
    }

    /// Promotion (owner 07-29): the scrub surface renders in edit mode too, so
    /// its time cells forward the panel's own mode flag through the shared
    /// policy — never a hardcoded normal-mode override. Both surfaces resolve
    /// the same cells (start-only in edit mode per 1-A) from one call.
    @Test func ScrubSurfacePresentationForwardsThePanelTimeTagMode() throws {
        let panelSource = try sourceText("Taption/UI/Release/SubtitleEditorPanelView.swift")
        let presentation = try sourceSlice(
            in: panelSource,
            from: "private func scrubTranscriptRowPresentation",
            to: "let visibleTimeCellCount"
        )

        #expect(
            presentation.contains(
                "usesEditModeRowPresentation: usesEditModeRowPresentation"
            )
        )
        #expect(!presentation.contains("usesEditModeRowPresentation: false"))
        #expect(presentation.contains("settingsShowsStart:"))
        #expect(presentation.contains("settingsShowsEnd:"))
    }

    /// 1-F(1): the subtitle editor filename reuses the shared typography token
    /// instead of a second hard-coded copy, and the video player's filename
    /// still renders at those exact values.
    @Test func EditorAndVideoFilenamesShareOneTypographyContract() throws {
        let panelSource = try sourceText("Taption/UI/Release/SubtitleEditorPanelView.swift")
        let metadata = try sourceSlice(
            in: panelSource,
            from: "private var subtitleEditorMetadata: some View",
            to: "@ViewBuilder"
        )

        #expect(metadata.contains("EditorSourceTitleTypography.filenameFontSize"))
        #expect(metadata.contains("EditorSourceTitleTypography.filenameMinimumScaleFactor"))
        #expect(metadata.contains("EditorSourceTitleTypography.filenamePrimaryTextOpacity"))
        // The label is bottom-attached to the rail; the old lift is gone.
        #expect(metadata.contains("subtitleFilenameTopPadding"))
        #expect(!metadata.contains("menuRailVerticalOffset"))

        let videoSource = try sourceText(
            "Taption/UI/Release/VideoPlayerPanelOverlays.swift"
        )
        let videoTitle = try sourceSlice(
            in: videoSource,
            from: "if !resolvedTitleText.isEmpty {",
            to: "label.video.filename"
        )
        #expect(
            videoTitle.contains(
                "size: \(Int(EditorSourceTitleTypography.filenameFontSize)), weight: .bold"
            )
        )
        #expect(
            videoTitle.contains(
                "minimumScaleFactor(\(EditorSourceTitleTypography.filenameMinimumScaleFactor))"
            )
        )
    }

    /// Task 2: the project browser card keeps a symmetric outer margin so the
    /// thumbnail strip and the title stop clipping at the sheet edge, and the
    /// title still truncates rather than wrapping.
    @Test func ProjectBrowserCardKeepsSymmetricHorizontalMargins() throws {
        #expect(ProjectBrowserCardMetrics.rowOuterHorizontalMargin > 0)
        #expect(
            ProjectBrowserCardMetrics.cardHorizontalPadding
                > ProjectBrowserCardMetrics.rowOuterHorizontalMargin
        )

        let homeSource = try sourceText("Taption/UI/Common/SharedEditorHomeViews.swift")
        #expect(
            homeSource.contains("leading: ProjectBrowserCardMetrics.rowOuterHorizontalMargin")
        )
        #expect(
            homeSource.contains("trailing: ProjectBrowserCardMetrics.rowOuterHorizontalMargin")
        )
        #expect(!homeSource.contains("EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0)"))

        let card = try sourceSlice(
            in: homeSource,
            from: "private func entryRowLabel",
            to: "private func metadataLine"
        )
        #expect(card.contains(".lineLimit(1)"))
        #expect(card.contains(".truncationMode(.middle)"))
        #expect(card.contains("ProjectBrowserCardMetrics.cardHorizontalPadding"))
    }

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

    private func sourceOrder(in source: String, first: String, second: String) -> Bool {
        guard let firstRange = source.range(of: first),
              let secondRange = source.range(
                of: second,
                range: firstRange.upperBound..<source.endIndex
              ) else {
            return false
        }
        return firstRange.lowerBound < secondRange.lowerBound
    }
}
