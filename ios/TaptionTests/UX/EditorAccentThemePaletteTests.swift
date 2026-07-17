import Testing
import SwiftUI
@testable import Taption

/// C1 — dark-gray base + 4 selectable accent themes. These fence the wiring
/// (settings → palette), Codable persistence + legacy default, and that each
/// theme actually drives a distinct primary accent.
@MainActor
struct EditorAccentThemePaletteTests {
    @Test func fourAccentThemesInStableOrder() {
        #expect(EditorAccentTheme.allCases == [.blue, .orange, .green, .yellow])
        #expect(EditorAccentTheme.allCases.map(\.rawValue) == ["blue", "orange", "green", "yellow"])
    }

    @Test func defaultAccentThemeIsBlue() {
        #expect(EditorInterfaceSettings().accentTheme == .blue)
    }

    @Test func updatingAccentThemeSelectsIt() {
        for theme in EditorAccentTheme.allCases {
            let settings = EditorInterfaceSettings().updatingAccentTheme(theme)
            #expect(settings.accentTheme == theme)
        }
    }

    @Test func paletteCarriesSelectedAccentTheme() {
        for theme in EditorAccentTheme.allCases {
            let palette = EditorInterfaceSettings().updatingAccentTheme(theme).palette
            #expect(palette.accentTheme == theme)
        }
    }

    @Test func eachThemeDrivesADistinctPrimaryAccent() {
        let accents = EditorAccentTheme.allCases.map {
            EditorInterfaceSettings().updatingAccentTheme($0).palette.accentPrimary
        }
        for i in accents.indices {
            for j in accents.indices where j > i {
                #expect(accents[i] != accents[j])
            }
        }
    }

    @Test func eachThemeDrivesAWholePaletteInsteadOfOnlyTheSelectionColor() {
        let palettes = EditorAccentTheme.allCases.map {
            EditorInterfaceSettings().updatingAccentTheme($0).palette
        }
        let signatures = palettes.map { palette in
            [
                palette.accentPrimary,
                palette.panelBackground,
                palette.toolbarBackground,
                palette.menuSelectionAccent,
                palette.clipEmphasisAccent,
                palette.destructiveAccent,
                palette.timingEditAccent,
                palette.playheadRestingAccent,
                palette.playheadMovingAccent,
                palette.waveformAccent
            ]
            .map(String.init(describing:))
            .joined(separator: "|")
        }

        #expect(Set(signatures).count == EditorAccentTheme.allCases.count)
        for palette in palettes.dropFirst() {
            #expect(palette.panelBackground != palettes[0].panelBackground)
            #expect(palette.toolbarBackground != palettes[0].toolbarBackground)
        }
    }

    @Test func codableRoundTripPreservesAccentTheme() throws {
        for theme in EditorAccentTheme.allCases {
            let original = EditorInterfaceSettings().updatingAccentTheme(theme)
            let data = try JSONEncoder().encode(original)
            let decoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: data)
            #expect(decoded.accentTheme == theme)
        }
    }

    @Test func legacySettingsWithoutAccentThemeDefaultToBlue() throws {
        // Settings persisted before C1 carry no accentTheme key.
        let json = Data("{\"invertsTrackpadDirection\":true}".utf8)
        let decoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: json)
        #expect(decoded.accentTheme == .blue)
    }
}
