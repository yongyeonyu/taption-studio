import Foundation
import SwiftUI
import Testing
@testable import Taption

/// Owner directive: switching accent themes must move whole functional color
/// families together (old yellow / blue / purple / cyan families), not just
/// the single accent — with complementary pairing inside each theme. The blue
/// theme must preserve today's exact colors so the default look (and the
/// scissors-tint pins) never drift.
struct EditorAccentThemeRoleTests {
    @Test func blueThemePreservesLegacyExactColors() {
        let blue = EditorAccentTheme.blue
        #expect(blue.clipEmphasis == Color.yellow)
        #expect(blue.subtitleCutTint == Color.blue)
        #expect(blue.selectedGapFillBase == Color(red: 1.0, green: 0.93, blue: 0.0))
        #expect(blue.selectedGapStrokeBase == Color(red: 1.0, green: 0.95, blue: 0.0))
        #expect(blue.silenceLane == Color(red: 191.0 / 255.0, green: 90.0 / 255.0, blue: 242.0 / 255.0))
        #expect(blue.infoAccent == Color(red: 0.000, green: 0.920, blue: 1.000))
        #expect(blue.menuSelectionAccent == Color(red: 1.0, green: 10.0 / 255.0, blue: 168.0 / 255.0))
        #expect(blue.subtitlePreviewAccent == Color(red: 1.0, green: 242.0 / 255.0, blue: 0.0))
        #expect(blue.clipPlayheadAccent == Color(red: 1.0, green: 216.0 / 255.0, blue: 74.0 / 255.0))
        #expect(blue.playheadRestingAccent == Color(red: 68.0 / 255.0, green: 1.0, blue: 136.0 / 255.0))
    }

    @Test func everyThemeContrastsClipEmphasisAgainstPrimary() {
        for theme in EditorAccentTheme.allCases {
            #expect(theme.clipEmphasis != theme.darkAccent)
            #expect(theme.clipEmphasis != theme.subtitleCutTint)
        }
    }

    @Test func familiesAreDistinctAcrossThemes() {
        let clips = EditorAccentTheme.allCases.map(\.clipEmphasis)
        let silences = EditorAccentTheme.allCases.map(\.silenceLane)
        let destructive = EditorAccentTheme.allCases.map(\.destructiveAccent)
        let menuSelections = EditorAccentTheme.allCases.map(\.menuSelectionAccent)
        #expect(Set(clips.map(String.init(describing:))).count == clips.count)
        #expect(Set(silences.map(String.init(describing:))).count == silences.count)
        #expect(Set(destructive.map(String.init(describing:))).count == destructive.count)
        #expect(Set(menuSelections.map(String.init(describing:))).count == menuSelections.count)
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
