import SwiftUI

/// A small keyboard drawn in the editor's palette, with the keys of `chord` lit
/// (owner 2026-11-06). The bottom row follows `layout`: fn ⌃ ⌥ ⌘ on an Apple keyboard,
/// Ctrl Win Alt on a Windows one. Decorative: the card's text names the keys, so the
/// picture is hidden from VoiceOver.
struct HelpShortcutKeyboardView: View {
    let chord: SpecialButtonKeyChord?
    let layout: HelpKeyboardLayout

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    var body: some View {
        let rows = HelpShortcutKeyboardLayout.rows(for: layout)
        let lit = HelpShortcutKeyboardLayout.litKeyIDs(for: chord)
        GeometryReader { proxy in
            let spacing: CGFloat = 3
            let units = rows.map { row in row.reduce(0) { $0 + $1.width } }.max() ?? 15
            let widest = rows.max { $0.count < $1.count }?.count ?? 15
            let unit = max(8, (proxy.size.width - spacing * CGFloat(widest - 1)) / units)
            VStack(alignment: .leading, spacing: spacing) {
                ForEach(rows.indices, id: \.self) { index in
                    HStack(spacing: spacing) {
                        ForEach(rows[index]) { key in
                            keyCap(key, isLit: lit.contains(key.keyID), width: unit * key.width + spacing * (key.width - 1))
                        }
                    }
                }
            }
        }
        .frame(height: 5 * 26 + 4 * 3)
        .accessibilityHidden(true)
    }

    private func keyCap(_ key: HelpShortcutKeyboardLayout.Key, isLit: Bool, width: CGFloat) -> some View {
        Text(key.label)
            .font(.system(size: 10, weight: isLit ? .bold : .regular))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .foregroundStyle(isLit ? palette.accentOnPrimary : palette.chromeInk(0.7))
            .frame(width: max(0, width), height: 26)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(isLit ? palette.accentPrimaryStrongFill : palette.subtleControlFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .stroke(isLit ? palette.accentPrimary : palette.border, lineWidth: 1)
            )
    }
}

/// The keys the picture draws, as data, so which keys light up can be tested.
nonisolated enum HelpShortcutKeyboardLayout {
    nonisolated struct Key: Identifiable, Equatable, Sendable {
        /// The chord's `keyInput` for a plain key, or `mod.<modifier>` for a modifier.
        let keyID: String
        let label: String
        var width: CGFloat = 1
        /// A second copy of a modifier (the right-hand ⌘) shares the left one's `keyID`.
        var instance = 0

        var id: String { "\(keyID)#\(instance)" }
    }

    static func rows(for layout: HelpKeyboardLayout) -> [[Key]] {
        func plain(_ characters: String) -> [Key] {
            characters.map { Key(keyID: String($0).lowercased(), label: String($0).uppercased()) }
        }
        func mod(_ modifier: SpecialButtonKeyModifier, width: CGFloat = 1.25, instance: Int = 0) -> Key {
            Key(keyID: "mod.\(modifier.rawValue)", label: layout.label(for: modifier), width: width, instance: instance)
        }
        let bottom: [Key]
        switch layout {
        case .apple:
            bottom = [
                Key(keyID: "fn", label: "fn"), mod(.control, width: 1), mod(.option, width: 1),
                mod(.command), Key(keyID: "space", label: "Space", width: 5),
                mod(.command, instance: 1), mod(.option, width: 1, instance: 1),
            ]
        case .windows:
            bottom = [
                mod(.control), mod(.command), mod(.option), Key(keyID: "space", label: "Space", width: 5.5),
                mod(.option, instance: 1), mod(.control, instance: 1),
            ]
        }
        return [
            plain("`1234567890-=") + [Key(keyID: "backspace", label: layout.token("⌫"), width: 1.5)],
            [Key(keyID: "tab", label: "Tab", width: 1.5)] + plain("QWERTYUIOP[]"),
            [Key(keyID: "caps", label: "Caps", width: 1.75)] + plain("ASDFGHJKL;") + [Key(keyID: "return", label: layout == .windows ? "Enter" : "return", width: 1.75)],
            [mod(.shift, width: 2.25)] + plain("ZXCVBNM,./") + [mod(.shift, width: 2.25, instance: 1)],
            bottom + [
                Key(keyID: "leftArrow", label: "←"), Key(keyID: "upArrow", label: "↑"),
                Key(keyID: "downArrow", label: "↓"), Key(keyID: "rightArrow", label: "→"),
            ],
        ]
    }

    /// Every key of `chord`: its modifiers (both sides) and its key.
    static func litKeyIDs(for chord: SpecialButtonKeyChord?) -> Set<String> {
        guard let chord else { return [] }
        let key = chord.keyInput.count == 1 ? chord.keyInput.lowercased() : chord.keyInput
        return Set(chord.modifiers.map { "mod.\($0.rawValue)" } + [key])
    }
}
