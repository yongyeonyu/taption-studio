import Foundation

/// Owner-approved commercial-NLE UX candidate: keyboard shortcuts help.
///
/// Pure, testable catalog of every hardware-keyboard shortcut the editor
/// actually handles (see `GlobalKeyboardShortcutResponder`). The help
/// overlay renders this catalog; keeping it as data (not hardcoded in the
/// view) means the cheat sheet can never silently drift from a single
/// source of truth. Clean-room reference to OpenCut's `shortcuts-dialog`
/// pattern — a discoverable list — with no code imported.
nonisolated struct KeyboardShortcutReference: Equatable, Sendable {
    /// One shortcut row: the key caps to render plus a localizable label.
    nonisolated struct Entry: Equatable, Sendable, Identifiable {
        let id: String
        /// Key caps rendered left-to-right (e.g. `["⌃", "⌫"]`).
        let keys: [String]
        let localizationKey: String
        let fallbackLabel: String
    }

    /// A titled group of shortcut rows.
    nonisolated struct Section: Equatable, Sendable, Identifiable {
        let id: String
        let localizationKey: String
        let fallbackTitle: String
        let entries: [Entry]
    }

    /// The catalog rendered by the help overlay, grouped by intent. Mirrors
    /// the exact key handling in `GlobalKeyboardShortcutResponder`.
    nonisolated static let sections: [Section] = [
        Section(
            id: "playback",
            localizationKey: "shortcuts.section.playback",
            fallbackTitle: "Playback",
            entries: [
                Entry(
                    id: "play_pause",
                    keys: ["Space"],
                    localizationKey: "shortcuts.play_pause",
                    fallbackLabel: "Play / Pause"
                ),
                Entry(
                    id: "stop_playback",
                    keys: ["← / → / ↑ / ↓"],
                    localizationKey: "shortcuts.stop_playback",
                    fallbackLabel: "Stop playback without moving the current frame"
                )
            ]
        ),
        Section(
            id: "navigation",
            localizationKey: "shortcuts.section.navigation",
            fallbackTitle: "Navigation",
            entries: [
                Entry(
                    id: "step_frame",
                    keys: ["← / →"],
                    localizationKey: "shortcuts.step_frame",
                    fallbackLabel: "Step one frame back / forward (hold to repeat)"
                ),
                Entry(
                    id: "jump_playback_boundary",
                    keys: ["Esc", "← / →"],
                    localizationKey: "shortcuts.jump_playback_boundary",
                    fallbackLabel: "Jump to the previous / next playback boundary (same as << / >>)"
                ),
                Entry(
                    id: "move_subtitle",
                    keys: ["↑ / ↓"],
                    localizationKey: "shortcuts.move_subtitle",
                    fallbackLabel: "Go to the current subtitle or silence start / end; otherwise select the adjacent subtitle"
                ),
                Entry(
                    id: "snap_boundary",
                    keys: ["Tab"],
                    localizationKey: "shortcuts.snap_boundary",
                    fallbackLabel: "Align the nearest subtitle boundary within 3 seconds to the playhead"
                )
            ]
        ),
        Section(
            id: "editing",
            localizationKey: "shortcuts.section.editing",
            fallbackTitle: "Editing",
            entries: [
                Entry(
                    id: "edit_text",
                    keys: ["F2"],
                    localizationKey: "shortcuts.edit_text",
                    // Owner (07-18, KEYBOARD_INPUT_SCENES.md): F2 mirrors the
                    // pencil transport button — a toggle, not entry-only.
                    fallbackLabel: "Toggle subtitle editing at the playhead (pause first; Enter/ESC saves and exits)"
                ),
                Entry(
                    id: "delete_subtitle",
                    keys: ["⌫"],
                    localizationKey: "shortcuts.delete_subtitle",
                    fallbackLabel: "Delete text at the caret, or delete the selected subtitle outside text entry"
                ),
                Entry(
                    id: "soft_break",
                    keys: ["⇧", "Return"],
                    localizationKey: "shortcuts.soft_break",
                    fallbackLabel: "Insert a line break in the current subtitle"
                ),
                Entry(
                    id: "slice",
                    keys: ["⇧"],
                    localizationKey: "shortcuts.slice",
                    fallbackLabel: "Open subtitle slicing; use arrows and Return to apply"
                ),
                Entry(
                    id: "confirm_cancel",
                    keys: ["Return", "Esc"],
                    localizationKey: "shortcuts.confirm_cancel",
                    fallbackLabel: "Confirm the active edit or popup / cancel and close it"
                ),
                Entry(
                    id: "undo_redo",
                    keys: ["⌘Z", "⇧⌘Z / ⌘Y"],
                    localizationKey: "shortcuts.undo_redo",
                    fallbackLabel: "Undo / Redo subtitle editing"
                ),
                Entry(
                    id: "popup_navigation",
                    keys: ["↑ / ↓ / ← / →"],
                    localizationKey: "shortcuts.popup_navigation",
                    fallbackLabel: "Move the focused action in a merge / overwrite popup"
                ),
                Entry(
                    id: "select_text",
                    keys: ["⇧", "← / → / ↑ / ↓"],
                    localizationKey: "shortcuts.select_text",
                    fallbackLabel: "Extend the text selection by character or to the subtitle start / end"
                )
            ]
        ),
        Section(
            id: "markers",
            localizationKey: "shortcuts.section.markers",
            fallbackTitle: "Markers",
            entries: [
                Entry(
                    id: "toggle_marker",
                    keys: ["M"],
                    localizationKey: "shortcuts.toggle_marker",
                    fallbackLabel: "Add a marker memo at the playhead"
                ),
                Entry(
                    id: "jump_marker",
                    keys: ["[ / ]"],
                    localizationKey: "shortcuts.jump_marker",
                    fallbackLabel: "Jump to the previous / next marker"
                )
            ]
        ),
        Section(
            id: "clip_editing",
            localizationKey: "shortcuts.section.clip_editing",
            fallbackTitle: "Clip editing",
            entries: [
                Entry(
                    id: "split_clip",
                    keys: ["⌘B"],
                    localizationKey: "shortcuts.split_clip",
                    fallbackLabel: "Split the clip at the playhead"
                ),
                Entry(
                    id: "trim_clip_to_playhead",
                    keys: ["⌥[", "⌥]"],
                    localizationKey: "shortcuts.trim_clip_to_playhead",
                    fallbackLabel: "Trim the selected clip start / end to the playhead"
                ),
                Entry(
                    id: "move_clip",
                    keys: ["⌘⌥←", "⌘⌥→"],
                    localizationKey: "shortcuts.move_clip",
                    fallbackLabel: "Move the selected clip one position backward / forward"
                )
            ]
        ),
        Section(
            id: "boundary_adjust",
            localizationKey: "shortcuts.section.boundary_adjust",
            fallbackTitle: "Adjust boundaries",
            entries: [
                Entry(
                    id: "adjust_start",
                    keys: ["⌃/⌘", "←", "→"],
                    localizationKey: "shortcuts.adjust_start",
                    fallbackLabel: "Pull in / push out the subtitle start"
                ),
                Entry(
                    id: "adjust_end",
                    keys: ["⌥", "←", "→"],
                    localizationKey: "shortcuts.adjust_end",
                    fallbackLabel: "Pull in / push out the subtitle end (⌥ + arrows)"
                ),
                Entry(
                    id: "overwrite_neighbor",
                    keys: ["⇧", "← / →"],
                    localizationKey: "shortcuts.overwrite_neighbor",
                    fallbackLabel: "Open overwrite actions for the previous / next subtitle from the current selection"
                ),
                Entry(
                    id: "overwrite_neighbor_chord",
                    keys: ["↓", "← / →"],
                    localizationKey: "shortcuts.overwrite_neighbor_chord",
                    fallbackLabel: "Alternative chord for previous / next subtitle overwrite actions (either key order)"
                )
            ]
        )
    ]

    /// Flattened entry count — used by tests to guard the catalog against
    /// accidental truncation.
    nonisolated static var totalEntryCount: Int {
        sections.reduce(0) { $0 + $1.entries.count }
    }
}
