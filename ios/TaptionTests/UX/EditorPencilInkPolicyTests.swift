import Foundation
import Testing
@testable import Taption

/// The marked pencil location follows the catalog's shared pair: B in normal
/// mode and A in edit mode. Split themes resolve both against the lower control
/// surface, so changing theme HEX values never changes the position contract.
@MainActor
struct EditorPencilInkPolicyTests {
    private static func palette(_ theme: EditorAccentTheme) -> EditorChromePalette {
        EditorChromePalette(
            isWhiteModeEnabled: theme.prefersLightAppearance,
            accentTheme: theme
        )
    }

    @Test func everyThemeUsesBForNormalAndAForEditPencilInk() {
        for theme in EditorAccentTheme.allCases {
            let palette = Self.palette(theme)
            #expect(palette.pencilNormalInk == palette.controlAccentB)
            #expect(palette.pencilEditInk == palette.controlAccentA)
            #expect(palette.pencilNormalInk != palette.pencilEditInk)
        }
    }

    @Test func bothPencilModesClearTheGraphicBarOnTheControlIsland() {
        for theme in EditorAccentTheme.allCases {
            let palette = Self.palette(theme)
            for (mode, ink) in [
                ("normal", palette.pencilNormalInk),
                ("edit", palette.pencilEditInk)
            ] {
                let ratio = ContrastMath.ratio(
                    of: ink,
                    on: palette.controlIslandBackground
                )
                #expect(
                    ratio >= 3,
                    "\(theme.rawValue) \(mode) pencil ink is \(ratio):1"
                )
            }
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
