import SwiftUI

/// A small keyboard drawn in the editor's palette, with the keys of `chord` lit
/// (owner 2026-11-06). A full US layout: the esc/function row, every row the same width,
/// and the inverted-T arrows (owner 2026-11-07). The bottom row follows `layout`:
/// fn ⌃ ⌥ ⌘ on an Apple keyboard, Ctrl Fn Win Alt on a Windows one. Decorative: the card's text names the keys, so the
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
            // Every row adds up to the same width in key units, and each key gives one
            // gap back, so the rows end flush on the right and the columns line up.
            let unit = (proxy.size.width + Self.spacing) / HelpShortcutKeyboardLayout.rowUnits
            VStack(alignment: .leading, spacing: Self.spacing) {
                ForEach(rows.indices, id: \.self) { index in
                    let height = index == 0 ? Self.functionRowHeight : Self.rowHeight
                    HStack(spacing: Self.spacing) {
                        ForEach(HelpShortcutKeyboardLayout.columns(of: rows[index]), id: \.first!.id) { column in
                            let width = max(0, unit * column[0].width - Self.spacing)
                            if column.count == 2 {
                                // The ↑ / ↓ pair shares one column at half height.
                                VStack(spacing: Self.spacing) {
                                    ForEach(column) { key in
                                        keyCap(key, isLit: lit.contains(key.keyID), width: width,
                                               height: (height - Self.spacing) / 2)
                                    }
                                }
                            } else {
                                keyCap(column[0], isLit: lit.contains(column[0].keyID), width: width, height: height)
                            }
                        }
                    }
                }
            }
        }
        .frame(height: Self.functionRowHeight + 5 * Self.rowHeight + 5 * Self.spacing)
        .accessibilityHidden(true)
    }

    private static let spacing: CGFloat = 3
    private static let rowHeight: CGFloat = 26
    private static let functionRowHeight: CGFloat = 18

    private func keyCap(_ key: HelpShortcutKeyboardLayout.Key, isLit: Bool, width: CGFloat, height: CGFloat) -> some View {
        Text(key.label)
            .font(.system(size: 10, weight: isLit ? .bold : .regular))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .foregroundStyle(isLit ? palette.accentOnPrimary : palette.chromeInk(0.7))
            .frame(width: max(0, width), height: height)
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
        /// Half a row high: the ↑ and ↓ keys share one column.
        var isHalfHeight = false

        var id: String { "\(keyID)#\(instance)" }
    }

    /// Every row's width in key units (a letter key is one unit).
    static let rowUnits: CGFloat = 15

    static func rows(for layout: HelpKeyboardLayout) -> [[Key]] {
        func plain(_ characters: String) -> [Key] {
            characters.map { Key(keyID: String($0).lowercased(), label: String($0).uppercased()) }
        }
        func mod(_ modifier: SpecialButtonKeyModifier, width: CGFloat, instance: Int = 0) -> Key {
            Key(keyID: "mod.\(modifier.rawValue)", label: layout.label(for: modifier), width: width, instance: instance)
        }
        let isWindows = layout == .windows
        // esc, F1–F12 and a closing key fill one row of 15 units.
        let functionKeys = (1...12).map { Key(keyID: "f\($0)", label: "F\($0)") }
        let function = [Key(keyID: "escape", label: "esc".capitalizedIfWindows(isWindows), width: 1.5)]
            + functionKeys
            + [Key(keyID: isWindows ? "delete" : "power", label: isWindows ? "Del" : "", width: 1.5)]
        let bottom: [Key]
        if isWindows {
            bottom = [
                mod(.control, width: 1.25), Key(keyID: "fn", label: "Fn"), mod(.command, width: 1.25), mod(.option, width: 1.25),
                Key(keyID: "space", label: "Space", width: 4.75),
                mod(.option, width: 1.25, instance: 1), mod(.control, width: 1.25, instance: 1),
            ]
        } else {
            bottom = [
                Key(keyID: "fn", label: "fn"), mod(.control, width: 1), mod(.option, width: 1),
                mod(.command, width: 1.25), Key(keyID: "space", label: "Space", width: 5.25),
                mod(.command, width: 1.25, instance: 1), mod(.option, width: 1.25, instance: 1),
            ]
        }
        let arrows = [
            Key(keyID: "leftArrow", label: "←"),
            Key(keyID: "upArrow", label: "↑", isHalfHeight: true),
            Key(keyID: "downArrow", label: "↓", isHalfHeight: true),
            Key(keyID: "rightArrow", label: "→"),
        ]
        return [
            function,
            plain("`1234567890-=") + [Key(keyID: "backspace", label: layout.token("⌫"), width: 2)],
            [Key(keyID: "tab", label: "Tab", width: 1.5)] + plain("QWERTYUIOP[]")
                + [Key(keyID: "\\", label: "\\", width: 1.5)],
            [Key(keyID: "caps", label: "Caps", width: 1.75)] + plain("ASDFGHJKL;'")
                + [Key(keyID: "return", label: isWindows ? "Enter" : "return", width: 2.25)],
            [mod(.shift, width: 2.25)] + plain("ZXCVBNM,./") + [mod(.shift, width: 2.75, instance: 1)],
            bottom + arrows,
        ]
    }

    /// A row's columns: each key on its own, except a ↑ / ↓ pair stacked in one column.
    static func columns(of row: [Key]) -> [[Key]] {
        var columns: [[Key]] = []
        for key in row {
            if key.isHalfHeight, let last = columns.last, last.count == 1, last[0].isHalfHeight {
                columns[columns.count - 1].append(key)
            } else {
                columns.append([key])
            }
        }
        return columns
    }

    /// A row's width in key units, counting a stacked pair once.
    static func units(of row: [Key]) -> CGFloat {
        columns(of: row).reduce(0) { $0 + $1[0].width }
    }

    /// Every key of `chord`: its modifiers (both sides) and its key. A lone Shift press
    /// (`keyInput` `shift`) lights the Shift keys.
    static func litKeyIDs(for chord: SpecialButtonKeyChord?) -> Set<String> {
        guard let chord else { return [] }
        if chord.keyInput == "shift" { return ["mod.shift"] }
        let key = chord.keyInput.count == 1 ? chord.keyInput.lowercased() : chord.keyInput
        return Set(chord.modifiers.map { "mod.\($0.rawValue)" } + [key])
    }
}

private extension String {
    func capitalizedIfWindows(_ isWindows: Bool) -> String { isWindows ? capitalized : self }
}
