import Foundation

/// Which keyboard the shortcut help draws and names (owner 2026-11-06). iPadOS maps a PC
/// keyboard's Windows key to Command and Alt to Option, so the same chord reads
/// "⌘+B" on an Apple keyboard and "Win+B" on a Windows one. Display only: the chords and
/// their routing do not change.
nonisolated enum HelpKeyboardLayout: String, CaseIterable, Sendable {
    case apple
    case windows

    static let storageKey = "help.shortcuts.keyboardLayout"

    static func stored(_ defaults: UserDefaults = .standard) -> HelpKeyboardLayout {
        defaults.string(forKey: storageKey).flatMap(HelpKeyboardLayout.init(rawValue:)) ?? .apple
    }

    var titleKey: String { "help.shortcuts.layout.\(rawValue)" }

    func label(for modifier: SpecialButtonKeyModifier) -> String {
        switch (self, modifier) {
        case (.apple, _): return modifier.displaySymbol
        case (.windows, .command): return "Win"
        case (.windows, .option): return "Alt"
        case (.windows, .control): return "Ctrl"
        case (.windows, .shift): return "Shift"
        }
    }

    /// One key cap of a chord, in the order the reader presses them.
    func keyLabels(for chord: SpecialButtonKeyChord) -> [String] {
        let key: String
        switch chord.keyInput {
        case "shift": return [label(for: .shift)]
        case "escape": key = "Esc"
        case "tab": key = "Tab"
        case "f2": key = "F2"
        case "return": key = self == .windows ? "Enter" : "Return"
        default:
            key = KeyboardShortcutCatalog.displayString(
                for: SpecialButtonKeyChord(keyInput: chord.keyInput, modifiers: [])
            )
        }
        return chord.modifiers.sorted().map(label(for:)) + [token(key)]
    }

    /// Renames one Apple symbol (`⌘`, `⌥`, `⌃`, `⇧`, `⌫`, `⌦`) for this layout; any other
    /// text, and every token on the Apple layout, is returned unchanged.
    func token(_ token: String) -> String {
        guard self == .windows else { return token }
        switch token {
        case "⌘": return "Win"
        case "⌥": return "Alt"
        case "⌃": return "Ctrl"
        case "⇧": return "Shift"
        case "⌫": return "Backspace"
        case "⌦": return "Delete"
        default: return token
        }
    }

    /// A help display string such as `"⌘+B"` or `"⌫ / ⌦"` renamed part by part.
    func display(_ helpString: String) -> String {
        helpString.split(separator: "+", omittingEmptySubsequences: false)
            .map { part in
                part.split(separator: " ", omittingEmptySubsequences: false)
                    .map { token(String($0)) }
                    .joined(separator: " ")
            }
            .joined(separator: "+")
    }
}

/// The shortcut a hands-on step asks for, resolved against the reader's own remapping.
nonisolated enum HelpShortcutPractice {
    /// Undo is a fixed menu command, not a remappable action.
    static let undoActionID = "undo_subtitle_edit"

    /// Fixed keys the editor reports to the practice by these IDs (not remappable).
    static let redoActionID = "redo_subtitle_edit"
    static let stopPlaybackActionID = "stop_playback"
    static let snapBoundaryActionID = "tab"
    static let editTextActionID = "edit_selected"
    static let escapeActionID = "escape"
    static let splitConfirmActionID = "split_confirm"
    static let popupNavigationActionID = "popup_navigation"
    static let popupConfirmActionID = "merge_popup_confirm"
    static let softBreakActionID = "soft_break"
    static let selectTextActionID = "select_text"
    static let commitTextActionID = "text_commit"

    static let fixedChords: [String: SpecialButtonKeyChord] = [
        undoActionID: SpecialButtonKeyChord(keyInput: "z", modifiers: [.command]),
        redoActionID: SpecialButtonKeyChord(keyInput: "z", modifiers: [.shift, .command]),
        // Any arrow stops playback; the card shows ↓.
        stopPlaybackActionID: SpecialButtonKeyChord(keyInput: "downArrow", modifiers: []),
        snapBoundaryActionID: SpecialButtonKeyChord(keyInput: "tab", modifiers: []),
        editTextActionID: SpecialButtonKeyChord(keyInput: "f2", modifiers: []),
        escapeActionID: SpecialButtonKeyChord(keyInput: "escape", modifiers: []),
        splitConfirmActionID: SpecialButtonKeyChord(keyInput: "return", modifiers: []),
        popupNavigationActionID: SpecialButtonKeyChord(keyInput: "downArrow", modifiers: []),
        popupConfirmActionID: SpecialButtonKeyChord(keyInput: "return", modifiers: []),
        softBreakActionID: SpecialButtonKeyChord(keyInput: "return", modifiers: [.shift]),
        selectTextActionID: SpecialButtonKeyChord(keyInput: "upArrow", modifiers: [.shift]),
        commitTextActionID: SpecialButtonKeyChord(keyInput: "return", modifiers: []),
        // Split subtitle has no remappable default: a lone Shift press opens its popup.
        "slice_subtitle": SpecialButtonKeyChord(keyInput: "shift", modifiers: []),
    ]

    static func chord(
        for actionID: String,
        overrides: [KeyboardShortcutCatalog.Override]
    ) -> SpecialButtonKeyChord? {
        if let override = KeyboardShortcutCatalog.override(for: actionID, in: overrides) {
            return override.chord
        }
        if let fixed = fixedChords[actionID] {
            return fixed
        }
        guard let action = KeyboardShortcutCatalog.remappableActions.first(where: { $0.id == actionID }) else {
            return nil
        }
        return KeyboardShortcutCatalog.effectiveChord(for: action, in: overrides)
    }

    /// The remappable action a keyboard route runs (`step_frame_right` → `step_frame_next`);
    /// a route with no remappable action keeps its own name.
    static func actionID(forRoute route: String) -> String {
        KeyboardShortcutCatalog.remappableActions.first { $0.routeID == route }?.id ?? route
    }

    static func actionID(for command: NLEClipKeyboardCommand) -> String {
        switch command {
        case .splitAtPlayhead: return "split_clip"
        case .trimLeadingToPlayhead: return "trim_clip_leading"
        case .trimTrailingToPlayhead: return "trim_clip_trailing"
        case .movePrevious: return "move_clip_previous"
        case .moveNext: return "move_clip_next"
        }
    }
}
