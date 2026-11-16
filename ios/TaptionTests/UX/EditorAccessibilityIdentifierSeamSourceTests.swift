import Foundation
import Testing

/// DEVUI017: the physical-iPad XCUITest smoke (d2) failed on identifiers that
/// the product still exposes. The device accessibility hierarchy shows every
/// seam present; the harness queried the wrong element type or the device
/// lacked fixtures. These pins keep each product seam in place and keep the
/// repaired harness queries from drifting back to `app.buttons[...]`, which
/// cannot match an icon-only transport or bottom-menu control on device.
struct EditorAccessibilityIdentifierSeamSourceTests {
    // MARK: - Product seams

    @Test func transportRailKeepsEveryControlIdentifierOnTheSharedButton() throws {
        let source = try sourceText("Taption/UI/Common/SharedEditorBottomMenuTransportViews.swift")
        let rail = try sourceSlice(
            in: source,
            from: "struct FooterVideoTransportControlsView",
            to: "struct VideoTransportButton"
        )
        for identifier in [
            "button.video.prevCut", "button.video.prevFrame", "button.video.slice",
            "button.video.erase", "button.video.playPause", "button.video.tabTiming",
            "button.video.editSubtitle", "button.video.nextFrame", "button.video.nextCut"
        ] {
            #expect(rail.contains("accessibilityID: \"\(identifier)\""), "rail lost \(identifier)")
        }
        // The shared button publishes the identifier itself (the element the
        // device tree exposes as the identified wrapper).
        let button = try sourceSlice(
            in: source,
            from: "struct VideoTransportButton: View",
            to: "private func handleLongPress()"
        )
        #expect(button.contains(".accessibilityIdentifier(accessibilityID)"))
        #expect(button.contains(".accessibilityLabel(title)"))
    }

    @Test func padBottomMenuKeepsIdentifierAndLabelWithoutCaptions() throws {
        let pad = try sourceText("Taption/UI/Release/Pad/PadBottomMenuBarView.swift")
        #expect(pad.contains(#"accessibilityID: "button.\(itemID.rawValue)""#))

        let shared = try sourceText("Taption/UI/Common/SharedEditorBottomMenuViews.swift")
        let menuButton = try sourceSlice(
            in: shared,
            from: "struct BottomMenuTextButton: View",
            to: ".bottomMenuItemAffordance("
        )
        // Icon-only rule: the title is spoken, never drawn, so the label must
        // stay attached to the identified element.
        #expect(menuButton.contains(".accessibilityLabel(title)"))
        #expect(menuButton.contains(".accessibilityIdentifier(accessibilityID)"))
        #expect(!menuButton.contains("iconTitleText("))
    }

    @Test func playheadTimeFrameWidgetKeepsItsSeamIdentifier() throws {
        let source = try sourceText("Taption/UI/Release/TimelinePlayheadView.swift")
        let widget = try sourceSlice(
            in: source,
            from: "struct PlayheadTimeFrameWidget: View",
            to: ".padding(.horizontal, TaptionDesignMetrics.tightSpacing)"
        )
        #expect(widget.contains(#".accessibilityIdentifier("widget.playhead.time_frame")"#))
    }

    @Test func subtitleRowKeepsRowIdentifierBesideTheCombinedTextElement() throws {
        let row = try sourceText("Taption/UI/Release/SubtitleEditorRowView.swift")
        #expect(row.contains(#".accessibilityIdentifier("row.subtitle_segment.\(displayIndex)")"#))

        // The combined VoiceOver element wraps only the display text; the row
        // container keeps its identifier, so `row.subtitle_segment.N` stays
        // reachable while the text reads as one element.
        let components = try sourceText("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        #expect(components.contains("subtitleRowAccessibilityElement(subtitleEditorDisplayText)"))
        let accessibility = try sourceText("Taption/UI/Release/SubtitleEditorRowAccessibility.swift")
        let element = try sourceSlice(
            in: accessibility,
            from: "func subtitleRowAccessibilityElement<Content: View>(",
            to: ".accessibilityAction {"
        )
        #expect(element.contains(".accessibilityElement(children: .ignore)"))
        #expect(!element.contains(".accessibilityIdentifier("), "the combined text element must not override the row identifier")
    }

    // MARK: - Harness queries (negative control: the stale form must be absent)

    @Test func physicalSmokeSuitesQueryTransportAndSettingsByIdentifierAcrossTypes() throws {
        let coverage = try sourceText("TaptionUITests/BasicInteractionCoverageUITests.swift")
        #expect(!coverage.contains("app.buttons[\"button.video."))
        #expect(coverage.contains("private func transportControl(_ app: XCUIApplication, _ identifier: String) -> XCUIElement"))
        #expect(coverage.contains("transportControl(app, \"button.video.slice\")"))

        let popupCancel = try sourceText("TaptionUITests/PopupCancelSubtitleEditorUITests.swift")
        #expect(!popupCancel.contains("app.buttons[\"Settings\"]"))
        #expect(popupCancel.contains("app.descendants(matching: .any)[\"button.settings\"].firstMatch"))
    }

    @Test func physicalCoverageSuiteStagesTheBundledHelpSampleByDefault() throws {
        let coverage = try sourceText("TaptionUITests/BasicInteractionCoverageUITests.swift")
        #expect(coverage.contains(#"static let defaultStagedMediaFilename = "finalier_sample_en_16x9.mp4""#))
        #expect(coverage.contains(#"static let defaultStagedSubtitleFilename = "finalier_sample_en_16x9.srt""#))
        #expect(coverage.contains(#""finalier_sample_en_16x9": "71.2""#))
        #expect(!coverage.contains(#"defaultValue: "taption-heydealer-first180s"#))
        // d6: a wrong medium (queue preview) must fail the staged gate fast.
        #expect(coverage.contains("private func assertStagedMediaIsLoaded(_ app: XCUIApplication)"))
        #expect(coverage.contains("assertStagedMediaIsLoaded(app)"))

        // The declared duration must agree with the bundled sample's provenance
        // (independent source: the committed JSON, not the harness).
        // 71.2 s = 2136 frames / 30 fps.
        let provenance = try sourceText("Taption/Resources/HelpSample/finalier_sample.provenance.json")
        #expect(provenance.contains(#""video": "finalier_sample_en_16x9.mp4""#))
        #expect(provenance.contains(#""totalFrames": 2136"#))
        // The paired SRT the lead copies next to the mp4 is the committed reference.
        let reference = try sourceText("Taption/Resources/HelpSample/finalier_sample_en_reference.srt")
        #expect(reference.components(separatedBy: "-->").count - 1 == 18)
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
