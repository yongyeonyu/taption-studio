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
    /// alike, and one form spanned several lines. Pin the green component alone:
    /// no other palette color in this app uses 200.
    @Test func noViewHardcodesTheLegacyZoomBadgeCyan() throws {
        let legacyForms = [
            "green: 200 / 255",
            "green: 200.0 / 255.0",
            "green: 200/255",
        ]
        for file in try appSourceFiles() {
            let text = try fileText(file)
            for form in legacyForms {
                #expect(
                    !text.contains(form),
                    "\(file.lastPathComponent) still hardcodes the legacy cyan: \(form)"
                )
            }
        }
    }

    @Test func themedSurfacesReadTheAccentFromThePalette() throws {
        let zoomBadge = try fileText(appSource("UI/Release/VideoTimelinePanels.swift"))
        #expect(zoomBadge.contains("editorInterfaceSettings.palette.infoAccentColor"))

        let scrollbar = try fileText(
            appSource("UI/Release/SubtitleEditorViewportAndScrollSupport.swift")
        )
        #expect(scrollbar.contains("uiView.thumbColor = UIColor(editorInterfaceSettings.palette.infoAccentColor)"))

        let splitPopup = try fileText(appSource("UI/Release/TouchWidgetPopupViews.swift"))
        #expect(splitPopup.contains("editorInterfaceSettings.palette.accentPrimaryStrongFill"))
        #expect(splitPopup.contains("editorInterfaceSettings.palette.accentPrimaryBorder"))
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
