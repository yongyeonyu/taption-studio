import Foundation
import Testing
@testable import Taption

/// C1 follow-up (owner-confirmed): the editor accent is user-selectable, so no
/// view may hardcode its accent. Hardcoded cyan read as on-brand under the
/// default blue theme but clashed under orange/green/yellow, which is exactly
/// what these pins exist to keep from creeping back.
struct EditorAccentCyanSweepSourceTests {
    @Test func noViewHardcodesCyanAccent() throws {
        let offenders = try appSourceFiles()
            .filter { try fileText($0).contains("Color.cyan") }
            .map(\.lastPathComponent)
            .sorted()
        #expect(offenders.isEmpty, "Route these through EditorChromePalette: \(offenders)")
    }

    /// The old zoom-badge cyan (#00C8FF), written as a numeric literal rather
    /// than `Color.cyan` — it slipped the first sweep because it does not grep
    /// alike, and one form spanned several lines.
    ///
    /// Views still may not spell a 200/255 green component at all: a view has
    /// no business writing a raw channel. `EditorChromePalette` is the one
    /// sanctioned home for color literals, and the 15-theme batch legitimately
    /// gave it two non-cyan 200-greens (cobaltSplit #4FC8F0, amberShieldDark
    /// #A7C85C), so the green component alone no longer identifies the legacy
    /// cyan there. The palette is pinned against the exact legacy triple
    /// instead, so #00C8FF cannot return under a theme name.
    @Test func noViewHardcodesTheLegacyZoomBadgeCyan() throws {
        let legacyGreenForms = [
            "green: 200 / 255",
            "green: 200.0 / 255.0",
            "green: 200/255",
        ]
        // Pin the matcher first: a pattern that stopped compiling would report
        // "no offender" for every file and leave the palette unguarded.
        #expect(containsLegacyZoomBadgeCyan("Color(red: 0, green: 200 / 255, blue: 1)"))
        #expect(containsLegacyZoomBadgeCyan(
            "Color(\n    red: 0.0 / 255.0,\n    green: 200.0 / 255.0,\n    blue: 255.0 / 255.0\n)"
        ))
        #expect(!containsLegacyZoomBadgeCyan(
            "Color(red: 79.0 / 255.0, green: 200.0 / 255.0, blue: 240.0 / 255.0)"
        ))

        let paletteURL = appSource("UX/Common/EditorChromePalette.swift")
        let palettePath = paletteURL.standardizedFileURL.path
        var sawPalette = false

        for file in try appSourceFiles() {
            let text = try fileText(file)
            #expect(
                !containsLegacyZoomBadgeCyan(text),
                "\(file.lastPathComponent) still hardcodes the legacy zoom-badge cyan #00C8FF"
            )
            guard file.standardizedFileURL.path != palettePath else {
                sawPalette = true
                continue
            }
            for form in legacyGreenForms {
                #expect(
                    !text.contains(form),
                    "\(file.lastPathComponent) hardcodes a raw accent channel: \(form)"
                )
            }
        }

        #expect(sawPalette, "EditorChromePalette.swift moved — the exemption is now blind.")
    }

    @Test func themedSurfacesReadTheAccentFromThePalette() throws {
        let zoomBadge = try fileText(appSource("UI/Release/VideoTimelinePanels.swift"))
        #expect(zoomBadge.contains("editorInterfaceSettings.palette.controlAccentB"))

        let scrollbar = try fileText(
            appSource("UI/Release/SubtitleEditorViewportAndScrollSupport.swift")
        )
        #expect(scrollbar.contains("uiView.thumbColor = UIColor(editorInterfaceSettings.palette.infoAccentColor)"))

        // The split popup's confirm button keeps both accent surfaces on the
        // palette: the fill and the on-accent label. Its container border is no
        // longer an accent stroke — the popup-styling batch folded every popup
        // frame into `taptionMainScreenPopupChrome`, which strokes
        // `palette.cardBorder` — so the frame is pinned through that modifier.
        let splitPopup = try fileText(appSource("UI/Release/TouchWidgetPopupViews.swift"))
        #expect(splitPopup.contains("editorInterfaceSettings.palette.accentPrimaryStrongFill"))
        #expect(splitPopup.contains("editorInterfaceSettings.palette.accentOnPrimary"))
        #expect(splitPopup.contains(".taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)"))

        // Help badges use the dedicated context-help roles for upper and
        // global-canvas surfaces so custom palettes resolve both consistently.
        let helpPopup = try fileText(appSource("UI/Release/Components/Help/ContextHelpPopupView.swift"))
        #expect(helpPopup.contains("palette.globalCanvasContextHelpBadgeAccent"))
        #expect(helpPopup.contains("palette.contextHelpBadgeAccent"))
        #expect(helpPopup.contains("palette.contextHelpBadgeFill("))
        #expect(helpPopup.contains("Circle().stroke(badgeAccent, lineWidth: 1)"))
    }

    @Test func themeChangesInvalidateEquatableEditorSurfaces() throws {
        let globalCanvas = try fileText(appSource("UI/Release/SubtitleGlobalCanvasView.swift"))
        #expect(globalCanvas.contains("lhs.accentTheme == rhs.accentTheme"))

        let subtitleTrack = try fileText(appSource("UI/Release/SubtitleFrameTrackView.swift"))
        #expect(subtitleTrack.contains("lhs.accentTheme == rhs.accentTheme"))

        let timelineBlock = try fileText(appSource("UI/Release/SegmentTimelineBlockView.swift"))
        #expect(timelineBlock.contains("lhs.accentTheme == rhs.accentTheme"))

        let editorRow = try fileText(appSource("UI/Release/SubtitleEditorRowView.swift"))
        #expect(editorRow.contains("lhs.accentTheme == rhs.accentTheme"))
    }

    /// Owner defect 7 (build 34, portrait): "세로모드에서 테마 변경시 룰러 부분은
    /// 드래그 한 이후에 바뀜" — the timeline ruler kept the previous palette until
    /// the user dragged.
    ///
    /// The `.equatable()` surfaces above are only half of the contract. The
    /// ruler is not one of them: it lives inside the RETAINED `waveform_panel`
    /// page, a `UIHostingController` whose root view is replaced only when
    /// `TimelineLiveSurfacePresentationPolicy.shouldRefreshMaterializedContent`
    /// says so. That gate refuses a refresh whenever the lane is live and the
    /// materialization identity is unchanged, and the only content-side input
    /// to that identity is `WaveformPanelRenderIdentity` (media + frames +
    /// load state). A theme change moved none of those, so the rasterized page
    /// survived until an unrelated identity member (`materializationFrame`)
    /// moved — i.e. until the first drag.
    ///
    /// The two sibling lanes already carry the palette in their own rebuild
    /// authority; this pins all three together so no retained timeline surface
    /// can go palette-blind again.
    @Test func themeChangesInvalidateRetainedTimelineLaneIdentities() throws {
        let waveformPanel = try fileText(appSource("UI/Release/WaveformPanelView.swift"))
        // The ruler/waveform page identity carries the palette...
        #expect(waveformPanel.contains("let paletteIdentity: String"))
        #expect(waveformPanel.contains("paletteIdentity: editorInterfaceSettings.paletteIdentity"))
        #expect(waveformPanel.contains("usesWhiteMode: editorInterfaceSettings.whiteModeEnabled"))
        // ...and that identity is exactly what invalidates the retained page
        // and the SwiftUI content subtree the ruler is built in.
        #expect(waveformPanel.contains("contentInvalidationID: AnyHashable(waveformRenderIdentity)"))
        #expect(waveformPanel.contains(".id(waveformRenderIdentity)"))
        // The Metal waveform on the same lane keys its style the same way.
        #expect(waveformPanel.contains("accentThemeRawValue:"))

        // Sibling retained lane: the subtitle-segment static surface.
        let subtitleTrack = try fileText(appSource("UI/Release/SubtitleFrameTrackView.swift"))
        #expect(subtitleTrack.contains("paletteIdentity: editorInterfaceSettings.paletteIdentity"))

        // And the rebuild authority that classifies a palette move as a real
        // rebuild rather than a placement update.
        let rebuildPolicy = try fileText(
            appSource("Core/Engine/Presentation/SegmentTimelineStaticSurfaceRebuildPolicy.swift")
        )
        #expect(rebuildPolicy.contains("if previous.paletteIdentity != current.paletteIdentity"))
    }

    // MARK: - Helpers

    private func appRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Taption")
    }

    private func appSource(_ path: String) -> URL {
        appRoot().appendingPathComponent(path)
    }

    /// Matches the legacy zoom-badge cyan #00C8FF as a `Color(red:green:blue:)`
    /// literal in any spelling the codebase uses: `0`/`0.0`, bare or `/ 255`,
    /// `blue: 255 / 255` or `blue: 1`, on one line or wrapped over several.
    private func containsLegacyZoomBadgeCyan(_ text: String) -> Bool {
        let pattern = #"""
        red:\s*0(?:\.0*)?(?:\s*/\s*255(?:\.0*)?)?\s*,\s*\#
        green:\s*200(?:\.0*)?\s*/\s*255(?:\.0*)?\s*,\s*\#
        blue:\s*(?:255(?:\.0*)?\s*/\s*255(?:\.0*)?|1(?:\.0*)?)
        """#
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return false }
        let range = NSRange(text.startIndex..., in: text)
        return expression.firstMatch(in: text, range: range) != nil
    }

    private func fileText(_ url: URL) throws -> String {
        try String(contentsOf: url, encoding: .utf8)
    }

    private func appSourceFiles() throws -> [URL] {
        let root = appRoot()
        let enumerator = try #require(
            FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)
        )
        let files = enumerator.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        #expect(files.count > 50, "Source walk found too few files — the root moved.")
        return files
    }
}
