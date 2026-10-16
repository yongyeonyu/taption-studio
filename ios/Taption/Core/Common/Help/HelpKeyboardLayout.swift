import CoreGraphics
import Foundation

// MARK: - Help keyboard picture model
//
// A drawn US ANSI keyboard (function row, main block, modifier row, arrow
// cluster). Key identities are DERIVED from the catalog's key strings
// (`KeyboardShortcutCatalog.Shortcut.keys`, e.g. "⌃+← / ⌘+←") through
// `HelpGuideKeyCapParser`; this file only maps a split key cap to the key it
// names. A cap it cannot map is reported as unresolved so the view degrades to
// the existing key-cap row instead of guessing.

nonisolated struct HelpKeyboardCell: Equatable, Sendable, Identifiable {
    /// Key identity the highlight refers to ("a", "left", "shift", "esc", ...).
    /// Left and right modifiers share one identity so both light up.
    let identity: String
    /// Unique per physical key.
    let id: String
    let legend: String
    /// Keyboard units (1 unit = a standard letter key).
    let rect: CGRect
    var isModifier: Bool { HelpKeyboardKeyResolver.modifierIdentities.contains(identity) }
}

nonisolated enum HelpKeyboardLayout {
    static let unitsWide: CGFloat = 18.6
    static let unitsHigh: CGFloat = 6.15

    private static let rowHeight: CGFloat = 1
    private static let functionRowHeight: CGFloat = 0.78
    private static let functionRowY: CGFloat = 0
    private static let firstRowY: CGFloat = 1.0

    private static func rowY(_ index: Int) -> CGFloat { firstRowY + CGFloat(index) * rowHeight }

    /// One row of keys from `x`, each `(identity, id, legend, width)`.
    private static func row(
        y: CGFloat,
        height: CGFloat = rowHeight,
        x startX: CGFloat = 0,
        _ keys: [(String, String, String, CGFloat)]
    ) -> [HelpKeyboardCell] {
        var x = startX
        return keys.map { key in
            defer { x += key.3 }
            return HelpKeyboardCell(
                identity: key.0,
                id: key.1,
                legend: key.2,
                rect: CGRect(x: x, y: y, width: key.3, height: height)
            )
        }
    }

    private static func letters(_ text: String, width: CGFloat = 1) -> [(String, String, String, CGFloat)] {
        text.map { (String($0).lowercased(), String($0).lowercased(), String($0), width) }
    }

    static let cells: [HelpKeyboardCell] = {
        var result: [HelpKeyboardCell] = []

        // Function row: Esc, gap, F1-F4, half gap, F5-F8, half gap, F9-F12.
        result += row(y: functionRowY, height: functionRowHeight, [("esc", "esc", "Esc", 1)])
        var functionX: CGFloat = 2
        for group in 0..<3 {
            for offset in 1...4 {
                let number = group * 4 + offset
                result += row(
                    y: functionRowY, height: functionRowHeight, x: functionX,
                    [("f\(number)", "f\(number)", "F\(number)", 1)]
                )
                functionX += 1
            }
            functionX += 0.5
        }

        // Number row.
        var numberRow: [(String, String, String, CGFloat)] = [("`", "`", "`", 1)]
        numberRow += "1234567890".map { (String($0), String($0), String($0), CGFloat(1)) }
        numberRow += [("-", "-", "-", 1), ("=", "=", "=", 1), ("backspace", "backspace", "⌫", 2)]
        result += row(y: rowY(0), numberRow)

        // QWERTY row.
        var topRow: [(String, String, String, CGFloat)] = [("tab", "tab", "Tab", 1.5)]
        topRow += letters("QWERTYUIOP")
        topRow += [("[", "[", "[", 1), ("]", "]", "]", 1), ("\\", "\\", "\\", 1.5)]
        result += row(y: rowY(1), topRow)

        // Home row.
        var homeRow: [(String, String, String, CGFloat)] = [("caps", "caps", "⇪", 1.75)]
        homeRow += letters("ASDFGHJKL")
        homeRow += [(";", ";", ";", 1), ("'", "'", "'", 1), ("return", "return", "Return", 2.25)]
        result += row(y: rowY(2), homeRow)

        // Shift row.
        var shiftRow: [(String, String, String, CGFloat)] = [("shift", "shiftL", "⇧", 2.25)]
        shiftRow += letters("ZXCVBNM")
        shiftRow += [(",", ",", ",", 1), (".", ".", ".", 1), ("/", "/", "/", 1), ("shift", "shiftR", "⇧", 2.75)]
        result += row(y: rowY(3), shiftRow)

        // Bottom row.
        result += row(y: rowY(4), [
            ("fn", "fn", "fn", 1.25), ("ctrl", "ctrlL", "⌃", 1.25), ("opt", "optL", "⌥", 1.25),
            ("cmd", "cmdL", "⌘", 1.25), ("space", "space", "", 6.25), ("cmd", "cmdR", "⌘", 1.25),
            ("opt", "optR", "⌥", 1.25), ("ctrl", "ctrlR", "⌃", 1.25)
        ])

        // Arrow cluster, inverted T beside the main block.
        let arrowX: CGFloat = 15.6
        result += row(y: rowY(3), x: arrowX + 1, [("up", "up", "↑", 1)])
        result += row(y: rowY(4), x: arrowX, [
            ("left", "left", "←", 1), ("down", "down", "↓", 1), ("right", "right", "→", 1)
        ])
        return result
    }()
}

nonisolated enum HelpKeyboardKeyResolver {
    static let modifierIdentities: Set<String> = ["shift", "cmd", "opt", "ctrl"]

    /// Catalog key cap -> key identity, or `nil` when the cap is not a key this
    /// picture can show.
    static func identity(forCap cap: String) -> String? {
        let trimmed = cap.trimmingCharacters(in: .whitespaces)
        switch trimmed {
        case "⇧": return "shift"
        case "⌘": return "cmd"
        case "⌥": return "opt"
        case "⌃": return "ctrl"
        case "Space": return "space"
        case "←": return "left"
        case "→": return "right"
        case "↑": return "up"
        case "↓": return "down"
        case "Esc": return "esc"
        case "Tab": return "tab"
        case "Return": return "return"
        case "⌫": return "backspace"
        default: break
        }
        let lowered = trimmed.lowercased()
        if lowered.count >= 2, lowered.count <= 3, lowered.first == "f",
           let number = Int(lowered.dropFirst()), (1...12).contains(number) {
            return lowered
        }
        if trimmed.count == 1 {
            let known = Set(HelpKeyboardLayout.cells.map(\.identity))
            if known.contains(lowered) { return lowered }
        }
        return nil
    }
}

/// One key combination (one alternative of one catalog key string).
nonisolated struct HelpKeyboardCombo: Equatable, Sendable, Hashable {
    /// The caps exactly as the catalog spells them, left to right.
    let caps: [String]
    /// Resolved identities, in the same order; unresolved caps are skipped.
    let identities: [String]
    let unresolvedCaps: [String]

    var isFullyResolved: Bool { unresolvedCaps.isEmpty && !identities.isEmpty }
}

nonisolated struct HelpKeyboardHighlight: Equatable, Sendable {
    let combos: [HelpKeyboardCombo]
    /// Strong keys: the key that does the action (a lone modifier counts).
    let mainIdentities: Set<String>
    /// Lighter keys: modifiers held together with a main key.
    let modifierIdentities: Set<String>
    let unresolvedCaps: [String]

    /// Whether the picture has anything to highlight.
    var hasHighlight: Bool { !mainIdentities.isEmpty || !modifierIdentities.isEmpty }

    /// Highlights the key strings of `KeyboardShortcutCatalog` entries
    /// (`Entry.keys`, e.g. `["⌘+Z", "⇧+⌘+Z / ⌘+Y"]`).
    static func derive(fromKeyStrings keyStrings: [String]) -> HelpKeyboardHighlight {
        var combos: [HelpKeyboardCombo] = []
        var main = Set<String>()
        var modifiers = Set<String>()
        var unresolved: [String] = []
        for keyString in keyStrings {
            for alternative in HelpGuideKeyCapParser.alternatives(from: keyString) {
                var identities: [String] = []
                var unresolvedHere: [String] = []
                for cap in alternative {
                    if let identity = HelpKeyboardKeyResolver.identity(forCap: cap) {
                        identities.append(identity)
                    } else {
                        unresolvedHere.append(cap)
                    }
                }
                let combo = HelpKeyboardCombo(
                    caps: alternative,
                    identities: identities,
                    unresolvedCaps: unresolvedHere
                )
                if !combos.contains(combo) { combos.append(combo) }
                unresolved += unresolvedHere
                let onlyModifiers = identities.allSatisfy(HelpKeyboardKeyResolver.modifierIdentities.contains)
                for identity in identities {
                    if HelpKeyboardKeyResolver.modifierIdentities.contains(identity), !onlyModifiers {
                        modifiers.insert(identity)
                    } else {
                        main.insert(identity)
                    }
                }
            }
        }
        // A key used strongly anywhere stays strong.
        modifiers.subtract(main)
        return HelpKeyboardHighlight(
            combos: combos,
            mainIdentities: main,
            modifierIdentities: modifiers,
            unresolvedCaps: unresolved
        )
    }

    /// Spoken combination list for VoiceOver (the catalog's own display strings).
    static func spokenText(forKeyStrings keyStrings: [String]) -> String {
        keyStrings.joined(separator: "; ")
    }
}
