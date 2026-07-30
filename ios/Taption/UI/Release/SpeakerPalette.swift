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
    static var unassignedGlyphColor: Color {
        SpeakerSlotChromePalette.unassignedGlyph(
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
