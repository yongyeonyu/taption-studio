import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// Owner (07-29, build 667) — bottom menu `프로젝트` popup:
/// "빨간 원 부분이 잘리는데 잘리지 않게 오른쪽으로 더 이동해줘. 그리고 전체
/// 가로폭을 늘려도 된다. 썸네일 10장 + 왼쪽 오른쪽 마진 추가해".
///
/// On the device the card's left edge was cut: `How-to-Filter-…` rendered as
/// `ow-to-Filter-…`, `저장일:`/`프로젝트 위치:`/`영상 위치:` each lost their first
/// glyph, and the filmstrip's first thumbnail was sliced. The cause was the
/// filmstrip demanding more width than the card could give it (see
/// `ProjectCardFilmstripMetrics`), so the oversized content was centred and
/// spilled past *both* card edges.
@Suite struct ProjectBrowserCardLayoutOwner0729Tests {

    /// Container sizes the popup must hold up in: iPad 12.9/11/mini and a phone,
    /// landscape and portrait.
    private static let containerWidths: [CGFloat] = [
        1_366, 1_024, 1_194, 834, 1_133, 744, 932, 430
    ]

    // MARK: - Owner: exactly ten thumbnails

    @Test func filmstripKeepsExactlyTenThumbnails() {
        #expect(ProjectCardFilmstripMetrics.thumbnailCount == 10)
        #expect(ProjectThumbnailStripPolicy.defaultCount == 10)
        #expect(ProjectThumbnailStripPolicy.sampleFractions().count == 10)
    }

    // MARK: - Owner: left/right margins on the filmstrip

    @Test func filmstripKeepsLeadingAndTrailingMargins() {
        #expect(ProjectCardFilmstripMetrics.horizontalMargin > 0)

        for width in Self.containerWidths {
            let available = ProjectBrowserPanelLayout.cardContentWidth(containerWidth: width)
            let thumbnail = ProjectCardFilmstripMetrics.flexibleThumbnailWidth(
                availableWidth: available
            )
            let occupied = ProjectCardFilmstripMetrics.requiredWidth(
                thumbnailWidth: thumbnail
            )
            // Both margins are inside the available width, never added to it.
            #expect(abs(occupied - available) < 0.001)
            // And each end of the strip really is inset from the card edge.
            let leadingGap = ProjectBrowserPanelLayout.filmstripLeadingEdge(containerWidth: width)
                - ProjectBrowserPanelLayout.cardContentLeadingEdge(containerWidth: width)
            #expect(leadingGap == ProjectCardFilmstripMetrics.horizontalMargin)
            #expect(leadingGap > 0)
            let trailingGap = available
                - (ProjectCardFilmstripMetrics.horizontalMargin
                    + (thumbnail * CGFloat(ProjectCardFilmstripMetrics.thumbnailCount))
                    + (ProjectCardFilmstripMetrics.interThumbnailSpacing
                        * CGFloat(ProjectCardFilmstripMetrics.thumbnailCount - 1)))
            #expect(abs(trailingGap - ProjectCardFilmstripMetrics.horizontalMargin) < 0.001)
            #expect(trailingGap > 0)
        }
    }

    // MARK: - Owner: nothing may be clipped on the left

    @Test func cardContentNeverSpillsPastTheCardLeadingEdge() {
        for width in Self.containerWidths {
            let available = ProjectBrowserPanelLayout.cardContentWidth(containerWidth: width)
            #expect(available > 0)

            let overflow = ProjectCardFilmstripMetrics.horizontalOverflowPerEdge(
                availableWidth: available,
                thumbnailWidth: ProjectBrowserPanelLayout.thumbnailWidth(containerWidth: width)
            )
            #expect(overflow < 0.001)

            // Strictly inside the panel: a negative edge is the 667 defect.
            #expect(ProjectBrowserPanelLayout.cardContentLeadingEdge(containerWidth: width) > 0)
            #expect(ProjectBrowserPanelLayout.filmstripLeadingEdge(containerWidth: width) > 0)
            #expect(
                ProjectBrowserPanelLayout.cardContentLeadingEdge(containerWidth: width)
                    == ProjectBrowserPanelLayout.cardContentLeadingInset(containerWidth: width)
            )
            #expect(ProjectBrowserPanelLayout.thumbnailWidth(containerWidth: width) > 0)
        }
    }

    /// The regression itself, stated as arithmetic on the geometry that actually
    /// shipped in 667: ten cells pinned to the poster's `.fill` width did not fit
    /// inside the card, so the row centred them and ate a glyph off each side.
    @Test func theSixSixSevenAspectFillGeometryOverflowedAndFlexibleCellsDoNot() {
        let fillWidth = ProjectCardFilmstripMetrics.aspectFillMinimumThumbnailWidth()
        #expect(abs(fillWidth - (46.0 * 16.0 / 9.0)) < 0.001)

        // 667, 12.9" landscape: 0.62 panel, 18pt panel padding, 8pt row margin,
        // 14pt card padding, no filmstrip margin.
        let legacyPanel: CGFloat = min(max(1, 1_366 - 32), max(360, 1_366 * 0.62))
        let legacyCardContent: CGFloat = legacyPanel - 36 - 16 - 28
        let legacyDemanded: CGFloat = (fillWidth * 10) + (2 * 9)
        #expect(legacyDemanded > legacyCardContent)
        // Wide enough to swallow a leading glyph on every line of the card,
        // which is exactly what the owner photographed.
        #expect(((legacyDemanded - legacyCardContent) / 2) > 8)

        // Same 667 panel width, today's flexible cells: no spill at all.
        #expect(
            ProjectCardFilmstripMetrics.horizontalOverflowPerEdge(
                availableWidth: legacyCardContent,
                thumbnailWidth: ProjectCardFilmstripMetrics.flexibleThumbnailWidth(
                    availableWidth: legacyCardContent
                )
            ) < 0.001
        )

        // And a pinned-width cell still overflows the narrowest container the
        // app runs on, so the flexible layout is load-bearing, not incidental.
        let compact = ProjectBrowserPanelLayout.cardContentWidth(containerWidth: 430)
        #expect(
            ProjectCardFilmstripMetrics.horizontalOverflowPerEdge(
                availableWidth: compact,
                thumbnailWidth: fillWidth
            ) > 0
        )
    }

    // MARK: - Owner: the popup may get wider, but must stay on screen

    @Test func panelIsWiderThanBeforeAndStaysInsideTheContainer() {
        #expect(ProjectBrowserPanelLayout.widthFraction > 0.62)

        for width in Self.containerWidths {
            let panel = ProjectBrowserPanelLayout.panelWidth(containerWidth: width)
            #expect(panel <= width - (ProjectBrowserPanelLayout.screenMargin * 2) + 0.001)
            #expect(panel > 0)

            // Never narrower than the shipped 667 panel.
            let legacy = min(max(1, width - 32), max(360, width * 0.62))
            #expect(panel >= legacy)
        }

        // Widened where it matters (the iPad sizes the owner runs).
        for width in [CGFloat(1_366), 1_024, 1_194, 834] {
            let legacy = min(max(1, width - 32), max(360, width * 0.62))
            #expect(ProjectBrowserPanelLayout.panelWidth(containerWidth: width) > legacy)
        }
    }

    @Test func panelHeightStaysInsideTheContainerInBothOrientations() {
        for height in Self.containerWidths {
            let panel = ProjectBrowserPanelLayout.panelHeight(containerHeight: height)
            #expect(panel <= height - (ProjectBrowserPanelLayout.screenMargin * 2) + 0.001)
            #expect(panel > 0)
        }
    }

    // MARK: - Composition guards (mutation detection for the root cause)

    @Test func filmstripCellCannotFeedItsPosterAspectBackIntoLayout() throws {
        let source = try sourceText("Taption/UI/Common/ProjectThumbnailProvider.swift")
        let strip = try sourceSlice(
            in: source,
            from: "struct ProjectCardThumbnailStripView: View {",
            to: "private extension Array {"
        )

        // The poster is a decoration, never a sibling that can size the cell.
        #expect(strip.contains(".overlay { filmstripCellContent(at: index) }"))
        #expect(strip.contains("Rectangle()"))
        #expect(strip.contains(".frame(maxWidth: .infinity, maxHeight: .infinity)"))
        #expect(strip.contains(".clipped()"))
        // A ZStack around the aspect-fill poster is exactly what clipped the
        // owner's card; it must not come back. Match the view declaration, not
        // this explanatory comment.
        #expect(strip.contains("ZStack {") == false)
        // Margins and count come from the metrics, not from loose literals.
        #expect(strip.contains("ProjectCardFilmstripMetrics.horizontalMargin"))
        #expect(strip.contains("ProjectCardFilmstripMetrics.thumbnailCount"))
        #expect(strip.contains("ProjectCardFilmstripMetrics.interThumbnailSpacing"))
        #expect(strip.contains(".frame(height: 46)") == false)
    }

    @Test func projectBrowserOverlayUsesTheSharedPanelLayout() throws {
        let source = try sourceText("Taption/ContentView.swift")
        let overlay = try sourceSlice(
            in: source,
            from: "private var projectBrowserOverlay: some View {",
            to: "private var lumaPromptTitle: String {"
        )
        let collapsed = overlay.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        #expect(
            collapsed.contains(
                "ProjectBrowserPanelLayout.panelWidth( containerWidth: proxy.size.width )"
            )
        )
        #expect(
            collapsed.contains(
                "ProjectBrowserPanelLayout.panelHeight( containerHeight: proxy.size.height )"
            )
        )
        // The hand-rolled fractions are gone, so the panel has one definition.
        // (`Color.black.opacity(0.62)` is the dimming scrim, not a width.)
        #expect(overlay.contains("proxy.size.width * 0.62") == false)
        #expect(overlay.contains("proxy.size.height * 0.76") == false)
        #expect(overlay.contains("max(360,") == false)
        #expect(overlay.contains(".frame(width: panelWidth, height: panelHeight)"))
        // The browser is a Canvas-style popup: theme scrim plus the shared
        // popup chrome supplied by ProjectBrowserView, not a local black
        // literal/shadow that ignores the active Canvas theme.
        #expect(overlay.contains("model.editorInterfaceSettings.palette.overlayScrim"))
        #expect(!overlay.contains("Color.black.opacity(0.62)"))
        #expect(!overlay.contains(".shadow("))
    }

    /// The width chain mirrors `ProjectBrowserView`'s own padding; if the view's
    /// padding changes, this pins the mirror to change with it.
    @Test func panelPaddingMirrorsTheProjectBrowserView() throws {
        let source = try sourceText("Taption/UI/Common/SharedEditorHomeViews.swift")
        let browser = try sourceSlice(
            in: source,
            from: "struct ProjectBrowserView: View {",
            to: "private struct ProjectCardPressedFeedbackButtonStyle: ButtonStyle {"
        )
        #expect(browser.contains(".padding(TaptionDesignMetrics.roomySpacing)"))
        #expect(TaptionDesignMetrics.roomySpacing == 18)
        #expect(ProjectBrowserPanelLayout.panelPadding == 18)
        #expect(ProjectBrowserCardMetrics.rowOuterHorizontalMargin > 0)
        #expect(ProjectBrowserCardMetrics.cardHorizontalPadding > 0)
    }

    /// A long filename and a long absolute path must truncate, never widen the
    /// row — otherwise the card would spill again for a different reason.
    @Test func longNamesAndPathsTruncateInsteadOfWideningTheCard() throws {
        let source = try sourceText("Taption/UI/Common/SharedEditorHomeViews.swift")
        let browser = try sourceSlice(
            in: source,
            from: "struct ProjectBrowserView: View {",
            to: "private struct ProjectCardPressedFeedbackButtonStyle: ButtonStyle {"
        )
        #expect(browser.contains(".lineLimit(1)"))
        #expect(browser.contains(".truncationMode(.middle)"))
        // Nothing in the card is allowed to opt out of the proposed width.
        #expect(browser.contains(".fixedSize(horizontal: true") == false)
        #expect(browser.contains("sheet.project_browser"))
        #expect(browser.contains("\"button.project_browser.\\(index)\""))
    }

    // MARK: - Helpers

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

    private func sourceSlice(in source: String, from: String, to: String) throws -> String {
        guard let start = source.range(of: from) else {
            Issue.record("marker not found: \(from)")
            throw CocoaError(.fileReadUnknown)
        }
        guard let end = source.range(of: to, range: start.upperBound..<source.endIndex) else {
            Issue.record("marker not found: \(to)")
            throw CocoaError(.fileReadUnknown)
        }
        return String(source[start.lowerBound..<end.lowerBound])
    }
}
