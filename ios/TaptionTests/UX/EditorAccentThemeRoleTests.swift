import Foundation
import SwiftUI
import Testing
@testable import Taption

/// Owner directive: switching accent themes must move whole functional color
/// families together (old yellow / blue / purple / cyan families), not just
/// the single accent — with complementary pairing inside each theme. The
/// persisted `.blue` slot is the migration-safe default, now rendered as Red
/// Bull chrome.
struct EditorAccentThemeRoleTests {
    @Test func blueDefaultUsesRedBullRoleColors() {
        let blue = EditorAccentTheme.blue
        #expect(blue.darkAccent == Color(red: 74.0 / 255.0, green: 130.0 / 255.0, blue: 1.0))
        #expect(blue.clipEmphasis == Color(red: 1.0, green: 210.0 / 255.0, blue: 0.0))
        #expect(blue.subtitleCutTint == Color(red: 99.0 / 255.0, green: 179.0 / 255.0, blue: 1.0))
        #expect(blue.selectedGapFillBase == Color(red: 1.0, green: 210.0 / 255.0, blue: 0.0))
        #expect(blue.selectedGapStrokeBase == Color(red: 1.0, green: 230.0 / 255.0, blue: 109.0 / 255.0))
        #expect(blue.silenceLane == Color(red: 225.0 / 255.0, green: 6.0 / 255.0, blue: 0.0))
        #expect(blue.infoAccent == Color(red: 56.0 / 255.0, green: 217.0 / 255.0, blue: 1.0))
        #expect(blue.menuSelectionAccent == Color(red: 1.0, green: 75.0 / 255.0, blue: 85.0 / 255.0))
        #expect(blue.subtitlePreviewAccent == Color(red: 1.0, green: 227.0 / 255.0, blue: 71.0 / 255.0))
        #expect(blue.clipPlayheadAccent == Color(red: 1.0, green: 216.0 / 255.0, blue: 74.0 / 255.0))
        #expect(blue.playheadRestingAccent == Color(red: 66.0 / 255.0, green: 245.0 / 255.0, blue: 123.0 / 255.0))
    }

    @Test func everyThemeContrastsClipEmphasisAgainstPrimary() {
        for theme in EditorAccentTheme.allCases {
            #expect(theme.clipEmphasis != theme.darkAccent)
            #expect(theme.clipEmphasis != theme.subtitleCutTint)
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
            let palette = EditorChromePalette(isWhiteModeEnabled: false, accentTheme: theme)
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

    @Test func playheadWidgetsUsePaletteRolesInsteadOfLegacyBlackAndCyan() throws {
        let source = try sourceText("Taption/UI/Release/TimelinePlayheadView.swift")

        #expect(source.contains(".foregroundStyle(settings.palette.infoAccentColor)"))
        #expect(
            source.components(separatedBy: ".background(settings.palette.surfaceRecessed.opacity(0.92))").count
                == 3
        )
        #expect(!source.contains(".foregroundStyle(Color.cyan)"))
        #expect(!source.contains(".background(Color.black.opacity(0.72))"))
        #expect(!source.contains(".background(Color.black.opacity(0.85))"))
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
