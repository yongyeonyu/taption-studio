import Foundation
import TaptionThemeKit
import Testing
@testable import Taption

/// The marked pencil location follows the catalog's shared red pair: darker
/// red in normal mode and full red in edit mode. Split themes resolve both
/// against the lower control surface.
@MainActor
struct EditorPencilInkPolicyTests {
    private static func palette(_ theme: EditorAccentTheme) -> EditorChromePalette {
        EditorChromePalette(
            isWhiteModeEnabled: theme.prefersLightAppearance,
            accentTheme: theme
        )
    }

    @Test func everyThemeUsesDisabledAndActiveRedForPencilInk() {
        for theme in EditorAccentTheme.allCases {
            let palette = Self.palette(theme)
            let definition = EditorThemePaletteCatalog.bundled.theme(id: theme.rawValue)
            let lowerIsLight = theme.appearanceFamily == .split
                ? !theme.usesDarkTouchWidgetAppearance
                : theme.prefersLightAppearance
            #expect(palette.pencilNormalInk == definition.pairedColor(
                EditorThemeColorID.timelineEditInactive,
                onLightSurface: lowerIsLight
            ))
            #expect(palette.pencilEditInk == definition.pairedColor(
                EditorThemeColorID.timelineEditActive,
                onLightSurface: lowerIsLight
            ))
            #expect(palette.pencilNormalInk != palette.pencilEditInk)
        }
    }

    @Test func activePencilClearsTheGraphicBarAndInactivePencilIsDarker() {
        for theme in EditorAccentTheme.allCases {
            let palette = Self.palette(theme)
            let ratio = ContrastMath.ratio(
                of: palette.pencilEditInk,
                on: palette.controlIslandBackground
            )
            #expect(ratio >= 3, "\(theme.rawValue) edit pencil ink is \(ratio):1")
            #expect(
                ContrastMath.relativeLuminance(palette.pencilNormalInk)
                    < ContrastMath.relativeLuminance(palette.pencilEditInk)
            )
        }
    }

    @Test func transportPencilReadsOnlyTheTwoPaletteTokens() throws {
        let source = try Self.sourceFile(
            "Taption/UI/Common/SharedEditorBottomMenuViews.swift"
        )
        let start = try #require(source.range(of: "accessibilityID: \"button.video.editSubtitle\""))
        let tail = source[start.lowerBound...]
        let end = try #require(tail.range(of: "onContactBegan:"))
        let pencilBlock = String(tail[..<end.lowerBound])

        #expect(pencilBlock.contains(
            "accentColor: editorInterfaceSettings.palette.pencilEditInk"
        ))
        #expect(pencilBlock.contains(
            "inactiveIconColor: editorInterfaceSettings.palette.pencilNormalInk"
        ))
        #expect(!pencilBlock.contains("Color("))
    }

    private static func sourceFile(_ relativePath: String) throws -> String {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let iosRoot = testFileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }
}
