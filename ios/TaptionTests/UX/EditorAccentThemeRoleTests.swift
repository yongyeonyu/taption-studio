import Foundation
import SwiftUI
import TaptionThemeKit
import Testing
@testable import Taption

private let editorThemeHostSourceCheckoutAvailable = FileManager.default.fileExists(
    atPath: #filePath
)

/// Owner directive: switching accent themes must move whole functional color
/// families together (old yellow / blue / purple / cyan families), not just
/// the single accent — with complementary pairing inside each theme. The
/// persisted `.blue` slot is the migration-safe default, now rendered as
/// Gilded Eclipse chrome.
@Suite(.serialized)
struct EditorAccentThemeRoleTests {
    @Test func blueDefaultUsesObsidianGoldRoleColors() {
        let blue = EditorAccentTheme.blue
        #expect(blue.darkAccent == Color(red: 239.0 / 255.0, green: 215.0 / 255.0, blue: 120.0 / 255.0))
        #expect(blue.clipEmphasis == Color(red: 239.0 / 255.0, green: 215.0 / 255.0, blue: 120.0 / 255.0))
        #expect(blue.subtitleCutTint == Color(red: 200.0 / 255.0, green: 207.0 / 255.0, blue: 214.0 / 255.0))
        #expect(blue.silenceLane == blue.accentB)
        #expect(blue.infoAccent == blue.accentB)
        #expect(blue.menuSelectionAccent == blue.accentA)
        #expect(blue.subtitlePreviewAccent == Color(red: 240.0 / 255.0, green: 207.0 / 255.0, blue: 120.0 / 255.0))
        #expect(blue.clipPlayheadAccent == blue.accentA)
        #expect(blue.playheadRestingAccent == Color(red: 240.0 / 255.0, green: 239.0 / 255.0, blue: 237.0 / 255.0))
    }

    @Test func everyThemeUsesAForEmphasisAndBForSupport() {
        for theme in EditorAccentTheme.allCases {
            #expect(theme.darkAccent == theme.accentA)
            #expect(theme.clipEmphasis == theme.accentA)
            #expect(theme.menuSelectionAccent == theme.accentA)
            #expect(theme.subtitleCutTint == theme.accentB)
            #expect(theme.silenceLane == theme.accentB)
            #expect(theme.infoAccent == theme.accentB)
            #expect(theme.playheadRestingAccent == theme.playheadMovingAccent)
            // Selected arrows and diamonds intentionally keep separate catalog
            // roles so adjacent boundary controls remain distinguishable.
            #expect(theme.boundaryHandleColors.arrowSelected != theme.boundaryHandleColors.diamondSelected)
            #expect(theme.accentA != theme.accentB)
        }
    }

    @Test func completeFunctionalFamiliesAreDistinctAcrossThemes() {
        let signatures = EditorAccentTheme.allCases.map { theme in
            [
                theme.darkAccent,
                theme.clipEmphasis,
                theme.subtitleCutTint,
                theme.silenceLane,
                theme.infoAccent,
                theme.menuSelectionAccent,
                theme.destructiveAccent,
                theme.timingEditAccent,
                theme.playheadRestingAccent
            ]
            .map(String.init(describing:))
            .joined(separator: "|")
        }
        #expect(Set(signatures).count == EditorAccentTheme.allCases.count)
    }

    @Test func paletteRoutesFamiliesThroughTheme() {
        for theme in EditorAccentTheme.allCases {
            let palette = EditorChromePalette(
                isWhiteModeEnabled: theme.prefersLightAppearance,
                accentTheme: theme
            )
            #expect(palette.accentSecondary == theme.silenceLane)
            #expect(palette.recognizedVoiceInputTextAccent == theme.infoAccent)
            #expect(palette.clipEmphasisAccent == theme.clipEmphasis)
            #expect(palette.destructiveAccent == theme.destructiveAccent)
            #expect(palette.menuSelectionAccent == theme.menuSelectionAccent)
            #expect(palette.timingEditAccent == theme.timingEditAccent)
            #expect(palette.playheadRestingAccent == theme.playheadRestingAccent)
        }
    }

    @Test func runtimeMirrorDefaultsToBlue() {
        #expect(EditorAccentThemeRuntime.currentTheme == .blue)
    }

    @Test func playheadAccentResolvesCustomPaletteAndMissingPayloadFallback() throws {
        let original = EditorAccentThemeRuntime.currentSnapshot
        defer {
            EditorAccentThemeRuntime.update(
                theme: original.theme,
                customPalette: original.customPalette
            )
        }

        let seed = try EditorThemeCustomPalette.factorySeed()
        var colors = seed.colors
        colors[EditorThemeColorID.playheadTail + ".onDark"] = "#123456"
        let custom = try EditorThemeCustomPalette(
            baseThemeID: seed.baseThemeID,
            appearanceFamily: seed.appearanceFamily,
            splitArrangement: seed.splitArrangement,
            colors: colors
        )

        EditorAccentThemeRuntime.update(theme: .custom, customPalette: custom)
        let customExpected = EditorChromePalette(
            isWhiteModeEnabled: false,
            accentTheme: .custom,
            customTheme: custom
        ).playheadRestingAccent
        #expect(Color.playheadAccent(for: .normal) == customExpected)
        #expect(customExpected != EditorAccentTheme.blue.playheadRestingAccent)

        EditorAccentThemeRuntime.update(theme: .custom, customPalette: nil)
        #expect(
            Color.playheadAccent(for: .normal)
                == EditorAccentTheme.blue.playheadRestingAccent
        )
    }

    @Test(.disabled(
        if: !editorThemeHostSourceCheckoutAvailable,
        "Source inspection requires the host checkout."
    ))
    func playheadWidgetsUsePaletteRolesInsteadOfLegacyBlackAndCyan() throws {
        let source = try sourceText("Taption/UI/Release/TimelinePlayheadView.swift")
        let colorSource = try sourceText("Taption/UI/Release/PlayheadVisualColor.swift")

        #expect(source.contains(".foregroundStyle(settings.palette.infoAccentColor)"))
        #expect(
            source.components(separatedBy: ".background(settings.palette.surfaceRecessed.opacity(0.92))").count
                == 3
        )
        #expect(!source.contains(".foregroundStyle(Color.cyan)"))
        #expect(!source.contains(".background(Color.black.opacity(0.72))"))
        #expect(!source.contains(".background(Color.black.opacity(0.85))"))
        #expect(colorSource.contains("EditorChromePalette.runtimeMirror.playheadRestingAccent"))
        #expect(!colorSource.contains("EditorThemePaletteCatalog.bundled"))
        #expect(!colorSource.contains("currentTheme.rawValue"))
        #expect(!colorSource.contains("EditorChromePalette(isWhiteModeEnabled: true)"))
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
}
