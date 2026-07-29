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
/// Order in both: marker flag → warning triangle → Del.
///
/// Owner (07-29) 3 — "자막로그가 팝업으로 빠졌으니 자막을 더 길게 표시해" — took
/// the edit-log column out of the trailing lane on BOTH surfaces. It renders in
/// the highlight popup instead, and its width went back to the subtitle text.
/// Both surfaces have to drop it together: dropping it on one only would
/// re-open mismatch #9b in reverse, where a drag release makes the label appear
/// out of nowhere.
struct SubtitleEditorSurfaceTrailingLaneParityTests {
    @Test func ShippingRowDrawsMarkerThenWarningThenDeleteInTheTrailingLane() throws {
        let rowSource = try sourceText("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        let row = try sourceSlice(
            in: rowSource,
            from: "var subtitleRow: some View",
            to: "/// Owner P2/P4 + 07-17"
        )

        #expect(row.contains("markerFlagBadge"))
        #expect(row.contains("subtitleWarningTriangleButton"))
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
                second: "SubtitleEditorCircularDeleteButton"
            )
        )
    }

    /// Owner (07-29) 3: the row draws no edit-log column at all. Both the old
    /// inline-after-the-text shape and the 1-C fixed trailing column are
    /// rejected here, so neither can come back and re-narrow the text lane.
    @Test func ShippingRowNoLongerDrawsTheEditLogColumn() throws {
        let rowSource = try sourceText("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        let row = try sourceSlice(
            in: rowSource,
            from: "var subtitleRow: some View",
            to: "/// Owner P2/P4 + 07-17"
        )

        #expect(!row.contains("SubtitleEditLogDisplayPolicy.displayText("))
        #expect(!row.contains("subtitleSourceLabelView"))
        #expect(!row.contains("subtitleSourceLabelText"))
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
        // visual order: warning, then marker.
        #expect(
            sourceOrder(
                in: String(draw),
                first: "presentation.warningColor",
                second: "presentation.markerColor"
            )
        )
        // Owner (07-29) 3: the edit-log column is gone from this surface too,
        // so the scrub surface and the shipping row still end on the same
        // trailing geometry and a drag release cannot make a label appear.
        #expect(!draw.contains("presentation.editLogText"))
        #expect(
            !draw.contains("SubtitleEditorPanelLayoutMetrics.subtitleSourceLabelColumnWidth")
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
        // Owner (07-29) 3: the popup is where the edit log lives now, and it
        // reuses the row's own column definition rather than a second copy.
        #expect(overlay.contains("subtitleSourceLabelView"))
        #expect(
            sourceOrder(
                in: String(overlay),
                first: "subtitleWarningTriangleIcon",
                second: "subtitleSourceLabelView"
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

    /// 1-F(1) + owner (07-29, build 667): the subtitle editor filename still
    /// takes its numbers from the shared typography token — now via the +2pt
    /// subtitle-editor derivation — and the video player's filename still
    /// renders at the unmodified base values.
    @Test func EditorAndVideoFilenamesShareOneTypographyContract() throws {
        let panelSource = try sourceText("Taption/UI/Release/SubtitleEditorPanelView.swift")
        let metadata = try sourceSlice(
            in: panelSource,
            from: "private var subtitleEditorMetadata: some View",
            to: "@ViewBuilder"
        )

        #expect(metadata.contains("EditorSourceTitleTypography.subtitleEditorFilenameFontSize"))
        #expect(
            metadata.contains(
                "EditorSourceTitleTypography.subtitleEditorFilenameMinimumScaleFactor"
            )
        )
        #expect(metadata.contains("EditorSourceTitleTypography.filenamePrimaryTextOpacity"))
        // The label is centered in the rail band; the old lift is still gone and
        // the old bottom-attach padding is retired.
        #expect(metadata.contains("subtitleFilenameBandHeight"))
        #expect(metadata.contains("alignment: .center"))
        #expect(!metadata.contains("menuRailVerticalOffset"))
        #expect(!metadata.contains("subtitleFilenameTopPadding"))
        // "잘리지 않고 전체가 나오게": no fixed 220pt box, and the trailing action
        // rail is what bounds the label instead.
        #expect(!metadata.contains("maxWidth: 220"))
        #expect(metadata.contains("maxWidth: .infinity"))
        #expect(metadata.contains("subtitleFilenameTrailingReservation"))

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
