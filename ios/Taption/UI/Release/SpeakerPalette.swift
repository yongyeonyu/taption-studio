import SwiftUI

/// Speaker chrome colors, shared by the subtitle editor row badge, the style
/// panel, the scrub transcript surface and the bottom menu.
///
/// This file used to also carry `SpeakerLineAssignmentIconView` — a per-line
/// speaker-assign button that nothing ever instantiated (the shipping row badge
/// is built inline in `SubtitleEditorRowComponents`). It was deleted with the
/// `UI/Beta` folder on 2026-07-29; it was dead, and its accessibility label
/// interpolated values *before* the catalog lookup
/// (`appUILocalization.text("Assign line \(n) \(name)")`), so it could never
/// match a catalog key and never localized.
enum SpeakerPalette {
    /// Speaker color as it must render in editor CHROME (row badge, picker,
    /// speaker lane). White mode substitutes the darkened same-family variant
    /// owned by `SpeakerSlotChromePalette` so the badge stays visible on a
    /// light panel. Never use this for subtitle STYLE — `color(hex:)` is the
    /// user's own data and must stay byte-exact.
    ///
    /// Reads the process-wide theme mirror because these call sites are static
    /// tint contexts without the SwiftUI environment, the same escape hatch
    /// `ScissorsTintPolicy` and `PlayheadVisualColor` already use.
    static func chromeColor(hex: String) -> Color {
        color(
            hex: SpeakerSlotChromePalette.chromeHex(
                for: hex,
                isWhiteModeEnabled: EditorAccentThemeRuntime.currentTheme.prefersLightAppearance
            )
        )
    }

    static var unassignedChromeColor: Color {
        SpeakerSlotChromePalette.unassignedChrome(
            isWhiteModeEnabled: EditorAccentThemeRuntime.currentTheme.prefersLightAppearance
        )
    }

    static var unassignedGlyphColor: Color {
        SpeakerSlotChromePalette.unassignedGlyph(
            isWhiteModeEnabled: EditorAccentThemeRuntime.currentTheme.prefersLightAppearance
        )
    }

    static var unmappedSpeakerChromeColor: Color {
        SpeakerSlotChromePalette.unmappedSpeakerChrome(
            isWhiteModeEnabled: EditorAccentThemeRuntime.currentTheme.prefersLightAppearance
        )
    }

    static func color(hex: String) -> Color {
        var raw = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.hasPrefix("#") {
            raw.removeFirst()
        }
        guard raw.count == 6, let value = Int(raw, radix: 16) else {
            return Color.gray
        }
        let red = Double((value >> 16) & 0xff) / 255.0
        let green = Double((value >> 8) & 0xff) / 255.0
        let blue = Double(value & 0xff) / 255.0
        return Color(red: red, green: green, blue: blue)
    }
}
