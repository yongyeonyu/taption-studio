import SwiftUI

struct SpeakerLineAssignmentIconView: View {
    let lineIndex: Int
    let speaker: String?
    var isActive = false
    var iconWidth: CGFloat
    var lineHeight: CGFloat
    let action: () -> Void
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        let slot = SpeakerPresentation.slotIfKnown(for: speaker)
        let accentColor = slot.map { SpeakerPalette.chromeColor(hex: $0.colorHex) } ?? SpeakerPalette.unassignedChromeColor
        let iconLabel = slot?.shortLabel ?? "--"

        Button(action: action) {
            Text(iconLabel)
                .font(.system(size: max(8, min(11, iconWidth * 0.36)), weight: .black, design: .monospaced))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .foregroundStyle(slot == nil ? SpeakerPalette.unassignedGlyphColor : accentColor)
                .frame(width: iconWidth, height: max(16, lineHeight - 3), alignment: .center)
                .background((slot == nil ? SpeakerPalette.unassignedChromeColor : accentColor).opacity(isActive ? 0.18 : 0.10))
                .overlay {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .stroke(
                            accentColor.opacity(isActive ? 0.92 : 0.54),
                            style: StrokeStyle(lineWidth: isActive ? 1.25 : 1, dash: slot == nil ? [3, 2] : [])
                        )
                }
                .frame(width: iconWidth, height: lineHeight, alignment: .center)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            appUILocalization.text(
                "Assign line \(lineIndex + 1) \(slot.map { appUILocalization.text($0.name) } ?? appUILocalization.text(SpeakerPresentation.noneLabel))"
            )
        )
        .accessibilityIdentifier("button.speaker_assign.icon.\(lineIndex).\(slot?.id ?? "none")")
    }
}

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
