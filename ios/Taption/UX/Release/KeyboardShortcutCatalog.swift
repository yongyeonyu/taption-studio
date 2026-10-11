import Foundation
import UIKit

/// Owner 2026-07-29 (A): "도움말 목록과 `discoverabilityTitle`을 같은 원본에서
/// 뽑게 해서 둘이 영원히 어긋나지 않게 / 해주고 단축키는 하나의 소스코드 파일에
/// 모아줘."
///
/// THIS FILE IS THE SINGLE SOURCE OF TRUTH FOR EVERY HARDWARE-KEYBOARD SHORTCUT.
///
/// Before this file the same shortcut was written down three times — once as a
/// `UIKeyCommand` in `GlobalKeyboardShortcutResponder`, once again as a
/// `UIKeyCommand` in `SubtitleMultilineUITextView`, and once more as a hand-typed
/// row in `KeyboardShortcutReference` for the help sheet. Nothing tied the three
/// together, so a new chord could ship with no help row and no ⌘-HUD title.
///
/// Now there is exactly one declaration per shortcut (`Shortcut.all`) and three
/// *derivations*:
///
///   1. `helpSections(from:)`      → the keyboard-shortcut help sheet.
///   2. `keyCommandSpecs(host:availability:from:)` → the `UIKeyCommand` lists
///      each responder builds, including `discoverabilityTitle` (the iPadOS
///      ⌘-hold HUD).
///   3. `discoverabilityTitleKeys(from:)` → localisation coverage checks.
///
/// Adding one `Shortcut` therefore lands in the help sheet AND in the ⌘ HUD with
/// no second edit. `KeyboardShortcutCatalogDerivationTests` pins that by running
/// the derivations over a synthetic catalog with one extra record.
///
/// # How to add a shortcut
/// 1. Append a `Shortcut` to `Shortcut.all` (pick the section, write the key
///    caps, add a `titleKey` that exists in `Language/screens/help.json`).
/// 2. If it is a real `UIKeyCommand`, give it one `Binding` per owning responder.
/// 3. Add the matching `#selector` to that responder's `selector(for:)` switch —
///    the responder tests fail until every binding id has one.
/// Nothing else. Do not hand-write a `UIKeyCommand` anywhere else; a source scan
/// test (`keyCommandsAreConstructedOnlyFromTheCatalog`) fails if you do.
nonisolated enum KeyboardShortcutCatalog {

    // MARK: - Vocabulary

    /// The responder that owns a `UIKeyCommand`. The same chord can be owned by
    /// both (⌘Z works in and out of text entry) — that is two `Binding`s, not
    /// one, because the two responders use different selectors and can even want
    /// different system-priority behaviour (Esc is priority-owned globally but
    /// not inside the text view).
    nonisolated enum Host: String, CaseIterable, Equatable, Sendable {
        /// `GlobalKeyboardShortcutResponder`.
        case global
        /// `SubtitleMultilineUITextView`.
        case subtitleTextInput
    }

    /// When a responder offers a binding. The global responder swaps its command
    /// list by editor state; this enum is that switch expressed as data.
    nonisolated enum Availability: String, CaseIterable, Equatable, Sendable {
        /// Always offered, editing or not.
        case always
        /// Only while the subtitle split popup is up.
        case subtitleSplitPopup
        /// Only while the subtitle merge popup is up.
        case subtitleMergePopup
        /// Only when no text edit and no popup is active (e.g. Space = play).
        case interactiveOnly
    }

    /// UIKit input strings, spelled once.
    nonisolated enum Input: Equatable, Sendable {
        case escape
        case returnKey
        case space
        case leftArrow
        case rightArrow
        case upArrow
        case downArrow
        case character(String)

        var uiKeyCommandInput: String {
            switch self {
            case .escape: return UIKeyCommand.inputEscape
            case .returnKey: return "\r"
            case .space: return " "
            case .leftArrow: return UIKeyCommand.inputLeftArrow
            case .rightArrow: return UIKeyCommand.inputRightArrow
            case .upArrow: return UIKeyCommand.inputUpArrow
            case .downArrow: return UIKeyCommand.inputDownArrow
            case .character(let value): return value
            }
        }
    }

    nonisolated struct Modifiers: OptionSet, Equatable, Sendable, Hashable {
        let rawValue: Int
        init(rawValue: Int) { self.rawValue = rawValue }

        static let command = Modifiers(rawValue: 1 << 0)
        static let shift = Modifiers(rawValue: 1 << 1)
        static let alternate = Modifiers(rawValue: 1 << 2)
        static let control = Modifiers(rawValue: 1 << 3)

        var uiKeyModifierFlags: UIKeyModifierFlags {
            var flags: UIKeyModifierFlags = []
            if contains(.command) { flags.insert(.command) }
            if contains(.shift) { flags.insert(.shift) }
            if contains(.alternate) { flags.insert(.alternate) }
            if contains(.control) { flags.insert(.control) }
            return flags
        }
    }

    /// One concrete `UIKeyCommand` a responder must build.
    nonisolated struct Binding: Equatable, Sendable, Identifiable {
        /// Stable id the responder maps to a `#selector`.
        let id: String
        let host: Host
        let input: Input
        let modifiers: Modifiers
        let availability: Availability
        let wantsPriorityOverSystemBehavior: Bool

        init(
            id: String,
            host: Host,
            input: Input,
            modifiers: Modifiers = [],
            availability: Availability = .always,
            wantsPriorityOverSystemBehavior: Bool = true
        ) {
            self.id = id
            self.host = host
            self.input = input
            self.modifiers = modifiers
            self.availability = availability
            self.wantsPriorityOverSystemBehavior = wantsPriorityOverSystemBehavior
        }
    }

    /// One user-facing shortcut: one help row plus the zero-or-more
    /// `UIKeyCommand`s that implement it.
    ///
    /// `bindings` is empty for shortcuts routed through `pressesBegan` instead of
    /// `keyCommands` (bare arrows, Tab, F2, M, ⌫, Shift chords). Those cannot
    /// carry a `discoverabilityTitle` — UIKit only shows the HUD for
    /// `UIKeyCommand`s — but they still belong in the help sheet, which is why
    /// the record exists with no binding rather than not existing at all.
    nonisolated struct Shortcut: Equatable, Sendable, Identifiable {
        let id: String
        let sectionID: String
        /// Key caps rendered left-to-right in the help sheet (e.g. `["⌃", "⌫"]`).
        let keys: [String]
        let titleKey: String
        let titleFallback: String
        let bindings: [Binding]
    }

    nonisolated struct SectionSpec: Equatable, Sendable {
        let id: String
        let titleKey: String
        let titleFallback: String
    }

    // MARK: - Declared sections (render order)

    nonisolated static let sectionSpecs: [SectionSpec] = [
        SectionSpec(
            id: "playback",
            titleKey: "shortcuts.section.playback",
            titleFallback: "Playback"
        ),
        SectionSpec(
            id: "navigation",
            titleKey: "shortcuts.section.navigation",
            titleFallback: "Navigation"
        ),
        SectionSpec(
            id: "editing",
            titleKey: "shortcuts.section.editing",
            titleFallback: "Editing"
        ),
        SectionSpec(
            id: "markers",
            titleKey: "shortcuts.section.markers",
            titleFallback: "Markers"
        ),
        SectionSpec(
            id: "clip_editing",
            titleKey: "shortcuts.section.clip_editing",
            titleFallback: "Clip editing"
        ),
        SectionSpec(
            id: "boundary_adjust",
            titleKey: "shortcuts.section.boundary_adjust",
            titleFallback: "Adjust boundaries"
        )
    ]

    // MARK: - The catalog

    nonisolated static let shortcuts: [Shortcut] = [
        // ---- playback ----
        Shortcut(
            id: "play_pause",
            sectionID: "playback",
            keys: ["Space"],
            titleKey: "shortcuts.play_pause",
            titleFallback: "Play / Pause",
            bindings: [
                Binding(
                    id: "global.space",
                    host: .global,
                    input: .space,
                    availability: .interactiveOnly,
                    wantsPriorityOverSystemBehavior: false
                )
            ]
        ),
        Shortcut(
            id: "stop_playback",
            sectionID: "playback",
            keys: ["← / → / ↑ / ↓"],
            titleKey: "shortcuts.stop_playback",
            titleFallback: "Stop playback without moving the current frame",
            bindings: []
        ),

        // ---- navigation (all pressesBegan-routed) ----
        Shortcut(
            id: "step_frame",
            sectionID: "navigation",
            keys: ["← / →"],
            titleKey: "shortcuts.step_frame",
            titleFallback: "Step one frame back / forward (hold to repeat)",
            bindings: []
        ),
        Shortcut(
            id: "jump_playback_boundary",
            sectionID: "navigation",
            keys: ["Esc", "← / →"],
            titleKey: "shortcuts.jump_playback_boundary",
            titleFallback: "Jump to the previous / next playback boundary (same as << / >>)",
            bindings: []
        ),
        Shortcut(
            id: "move_subtitle",
            sectionID: "navigation",
            keys: ["↑ / ↓"],
            titleKey: "shortcuts.move_subtitle",
            titleFallback: "While editing, move the caret to the subtitle start / end; otherwise move the playhead to the selected subtitle's first / last frame",
            bindings: [
                Binding(
                    id: "text.document_start",
                    host: .subtitleTextInput,
                    input: .upArrow
                ),
                Binding(
                    id: "text.document_end",
                    host: .subtitleTextInput,
                    input: .downArrow
                )
            ]
        ),
        Shortcut(
            id: "snap_boundary",
            sectionID: "navigation",
            keys: ["Tab"],
            titleKey: "shortcuts.snap_boundary",
            titleFallback: "Align the nearest subtitle boundary within 3 seconds to the playhead",
            bindings: []
        ),

        // ---- editing ----
        Shortcut(
            id: "edit_text",
            sectionID: "editing",
            keys: ["F2"],
            titleKey: "shortcuts.edit_text",
            // Owner (08-02, KEYBOARD_INPUT_SCENES.md): F2 starts editing only;
            // it never ends a live edit session.
            titleFallback: "Start subtitle editing at the playhead; finish with Enter, the pencil, or software keyboard Hide",
            bindings: []
        ),
        Shortcut(
            id: "delete_subtitle",
            sectionID: "editing",
            keys: ["⌫"],
            titleKey: "shortcuts.delete_subtitle",
            titleFallback: "Delete text at the caret, or delete the selected subtitle outside text entry",
            bindings: []
        ),
        Shortcut(
            id: "soft_break",
            sectionID: "editing",
            keys: ["⇧", "Return"],
            titleKey: "shortcuts.soft_break",
            titleFallback: "Insert a line break in the current subtitle",
            bindings: [
                Binding(
                    id: "text.shift_return",
                    host: .subtitleTextInput,
                    input: .returnKey,
                    modifiers: [.shift]
                )
            ]
        ),
        Shortcut(
            id: "slice",
            sectionID: "editing",
            keys: ["⇧"],
            titleKey: "shortcuts.slice",
            titleFallback: "Open subtitle slicing; use arrows and Return to apply",
            bindings: [
                Binding(
                    id: "global.split_popup_left",
                    host: .global,
                    input: .leftArrow,
                    availability: .subtitleSplitPopup
                ),
                Binding(
                    id: "global.split_popup_right",
                    host: .global,
                    input: .rightArrow,
                    availability: .subtitleSplitPopup
                ),
                Binding(
                    id: "global.split_popup_confirm",
                    host: .global,
                    input: .returnKey,
                    availability: .subtitleSplitPopup
                )
            ]
        ),
        Shortcut(
            id: "confirm_cancel",
            sectionID: "editing",
            keys: ["Return", "Esc"],
            titleKey: "shortcuts.confirm_cancel",
            titleFallback: "Finish subtitle editing or confirm a popup; Escape cancels the popup",
            bindings: [
                Binding(
                    id: "global.escape",
                    host: .global,
                    input: .escape
                ),
                Binding(
                    id: "text.escape",
                    host: .subtitleTextInput,
                    input: .escape,
                    // Historic: the text view deliberately leaves Esc to the
                    // system default priority.
                    wantsPriorityOverSystemBehavior: false
                ),
                Binding(
                    id: "text.return_key",
                    host: .subtitleTextInput,
                    input: .returnKey
                )
            ]
        ),
        Shortcut(
            id: "undo_redo",
            sectionID: "editing",
            keys: ["⌘Z", "⇧⌘Z / ⌘Y"],
            titleKey: "shortcuts.undo_redo",
            titleFallback: "Undo / Redo subtitle editing",
            bindings: [
                Binding(
                    id: "global.undo",
                    host: .global,
                    input: .character("z"),
                    modifiers: [.command]
                ),
                Binding(
                    id: "global.redo",
                    host: .global,
                    input: .character("z"),
                    modifiers: [.command, .shift]
                ),
                Binding(
                    id: "global.redo_alias",
                    host: .global,
                    input: .character("y"),
                    modifiers: [.command]
                ),
                Binding(
                    id: "text.undo",
                    host: .subtitleTextInput,
                    input: .character("z"),
                    modifiers: [.command]
                ),
                Binding(
                    id: "text.redo",
                    host: .subtitleTextInput,
                    input: .character("z"),
                    modifiers: [.command, .shift]
                ),
                Binding(
                    id: "text.redo_alias",
                    host: .subtitleTextInput,
                    input: .character("y"),
                    modifiers: [.command]
                )
            ]
        ),
        Shortcut(
            id: "popup_navigation",
            sectionID: "editing",
            keys: ["↑ / ↓ / ← / →"],
            titleKey: "shortcuts.popup_navigation",
            titleFallback: "Move the focused action in a merge / overwrite popup",
            bindings: [
                Binding(
                    id: "global.merge_popup_left",
                    host: .global,
                    input: .leftArrow,
                    availability: .subtitleMergePopup
                ),
                Binding(
                    id: "global.merge_popup_right",
                    host: .global,
                    input: .rightArrow,
                    availability: .subtitleMergePopup
                ),
                Binding(
                    id: "global.merge_popup_up",
                    host: .global,
                    input: .upArrow,
                    availability: .subtitleMergePopup
                ),
                Binding(
                    id: "global.merge_popup_down",
                    host: .global,
                    input: .downArrow,
                    availability: .subtitleMergePopup
                ),
                Binding(
                    id: "global.merge_popup_confirm",
                    host: .global,
                    input: .returnKey,
                    availability: .subtitleMergePopup
                )
            ]
        ),
        Shortcut(
            id: "select_text",
            sectionID: "editing",
            keys: ["⇧", "↑ / ↓"],
            titleKey: "shortcuts.select_text",
            titleFallback: "Extend the text selection to the start / end of the subtitle",
            bindings: [
                Binding(
                    id: "text.shift_up",
                    host: .subtitleTextInput,
                    input: .upArrow,
                    modifiers: [.shift]
                ),
                Binding(
                    id: "text.shift_down",
                    host: .subtitleTextInput,
                    input: .downArrow,
                    modifiers: [.shift]
                )
            ]
        ),
        Shortcut(
            id: "merge_neighbor",
            sectionID: "editing",
            keys: ["⇧", "← / →"],
            titleKey: "shortcuts.merge_neighbor",
            titleFallback: "Open the merge popup with the previous / next subtitle",
            bindings: [
                Binding(
                    id: "text.merge_previous",
                    host: .subtitleTextInput,
                    input: .leftArrow,
                    modifiers: [.shift]
                ),
                Binding(
                    id: "text.merge_next",
                    host: .subtitleTextInput,
                    input: .rightArrow,
                    modifiers: [.shift]
                ),
                Binding(
                    id: "global.merge_previous",
                    host: .global,
                    input: .leftArrow,
                    modifiers: [.shift],
                    availability: .interactiveOnly
                ),
                Binding(
                    id: "global.merge_next",
                    host: .global,
                    input: .rightArrow,
                    modifiers: [.shift],
                    availability: .interactiveOnly
                )
            ]
        ),

        // ---- markers (pressesBegan-routed) ----
        Shortcut(
            id: "toggle_marker",
            sectionID: "markers",
            keys: ["M"],
            titleKey: "shortcuts.toggle_marker",
            titleFallback: "Add a marker memo at the playhead",
            bindings: []
        ),
        Shortcut(
            id: "jump_marker",
            sectionID: "markers",
            keys: ["[ / ]"],
            titleKey: "shortcuts.jump_marker",
            titleFallback: "Jump to the previous / next marker",
            bindings: []
        ),

        // ---- clip editing ----
        Shortcut(
            id: "split_clip",
            sectionID: "clip_editing",
            keys: ["⌘B"],
            titleKey: "shortcuts.split_clip",
            titleFallback: "Split the clip at the playhead",
            bindings: [
                Binding(
                    id: "global.split_clip",
                    host: .global,
                    input: .character("b"),
                    modifiers: [.command]
                ),
                Binding(
                    id: "text.split_clip",
                    host: .subtitleTextInput,
                    input: .character("b"),
                    modifiers: [.command]
                )
            ]
        ),
        Shortcut(
            id: "trim_clip_to_playhead",
            sectionID: "clip_editing",
            keys: ["⌥[", "⌥]"],
            titleKey: "shortcuts.trim_clip_to_playhead",
            titleFallback: "Trim the selected clip start / end to the playhead",
            bindings: [
                Binding(
                    id: "global.trim_clip_leading",
                    host: .global,
                    input: .character("["),
                    modifiers: [.alternate]
                ),
                Binding(
                    id: "global.trim_clip_trailing",
                    host: .global,
                    input: .character("]"),
                    modifiers: [.alternate]
                ),
                Binding(
                    id: "text.trim_clip_leading",
                    host: .subtitleTextInput,
                    input: .character("["),
                    modifiers: [.alternate]
                ),
                Binding(
                    id: "text.trim_clip_trailing",
                    host: .subtitleTextInput,
                    input: .character("]"),
                    modifiers: [.alternate]
                )
            ]
        ),
        Shortcut(
            id: "move_clip",
            sectionID: "clip_editing",
            keys: ["⌘⌥←", "⌘⌥→"],
            titleKey: "shortcuts.move_clip",
            titleFallback: "Move the selected clip one position backward / forward",
            bindings: [
                Binding(
                    id: "global.move_clip_previous",
                    host: .global,
                    input: .leftArrow,
                    modifiers: [.command, .alternate]
                ),
                Binding(
                    id: "global.move_clip_next",
                    host: .global,
                    input: .rightArrow,
                    modifiers: [.command, .alternate]
                ),
                Binding(
                    id: "text.move_clip_previous",
                    host: .subtitleTextInput,
                    input: .leftArrow,
                    modifiers: [.command, .alternate]
                ),
                Binding(
                    id: "text.move_clip_next",
                    host: .subtitleTextInput,
                    input: .rightArrow,
                    modifiers: [.command, .alternate]
                )
            ]
        ),

        // ---- boundary adjust (pressesBegan-routed) ----
        Shortcut(
            id: "adjust_start",
            sectionID: "boundary_adjust",
            keys: ["⌃/⌘", "←", "→"],
            titleKey: "shortcuts.adjust_start",
            titleFallback: "Pull in / push out the subtitle start",
            bindings: []
        ),
        Shortcut(
            id: "adjust_end",
            sectionID: "boundary_adjust",
            keys: ["⌥", "←", "→"],
            titleKey: "shortcuts.adjust_end",
            titleFallback: "Pull in / push out the subtitle end (⌥ + arrows)",
            bindings: []
        ),
        Shortcut(
            id: "overwrite_neighbor",
            sectionID: "boundary_adjust",
            keys: ["⇧", "← / →"],
            titleKey: "shortcuts.overwrite_neighbor",
            titleFallback: "Open overwrite actions for the previous / next subtitle from the current selection",
            bindings: []
        ),
        Shortcut(
            id: "overwrite_neighbor_chord",
            sectionID: "boundary_adjust",
            keys: ["↓", "← / →"],
            titleKey: "shortcuts.overwrite_neighbor_chord",
            titleFallback: "Alternative chord for previous / next subtitle overwrite actions (either key order)",
            bindings: []
        )
    ]

    // MARK: - Derivation 1: the help sheet

    /// Groups a catalog into the help sheet's sections, in `sectionSpecs` order.
    /// Sections with no shortcut are dropped, so a catalog-only edit can never
    /// leave an empty header behind.
    nonisolated static func helpSections(
        from catalog: [Shortcut] = shortcuts,
        sections: [SectionSpec] = sectionSpecs
    ) -> [KeyboardShortcutReference.Section] {
        sections.compactMap { spec in
            let entries = catalog
                .filter { $0.sectionID == spec.id }
                .map { shortcut in
                    KeyboardShortcutReference.Entry(
                        id: shortcut.id,
                        keys: shortcut.keys,
                        localizationKey: shortcut.titleKey,
                        fallbackLabel: shortcut.titleFallback
                    )
                }
            guard !entries.isEmpty else { return nil }
            return KeyboardShortcutReference.Section(
                id: spec.id,
                localizationKey: spec.titleKey,
                fallbackTitle: spec.titleFallback,
                entries: entries
            )
        }
    }

    // MARK: - Derivation 2: the responders' UIKeyCommands

    /// A `UIKeyCommand` a responder must build, with the ⌘-HUD title already
    /// resolved from the owning shortcut. `titleKey`/`titleFallback` come from
    /// the shortcut, never from the binding, which is what makes the HUD text and
    /// the help row literally the same string.
    nonisolated struct KeyCommandSpec: Equatable, Sendable, Identifiable {
        let id: String
        let input: Input
        let modifiers: Modifiers
        let wantsPriorityOverSystemBehavior: Bool
        let titleKey: String
        let titleFallback: String
    }

    /// Every command `host` must offer for `availability`, in catalog order.
    nonisolated static func keyCommandSpecs(
        host: Host,
        availability: Availability,
        from catalog: [Shortcut] = shortcuts
    ) -> [KeyCommandSpec] {
        catalog.flatMap { shortcut in
            shortcut.bindings.compactMap { binding -> KeyCommandSpec? in
                guard binding.host == host, binding.availability == availability else {
                    return nil
                }
                return KeyCommandSpec(
                    id: binding.id,
                    input: binding.input,
                    modifiers: binding.modifiers,
                    wantsPriorityOverSystemBehavior: binding.wantsPriorityOverSystemBehavior,
                    titleKey: shortcut.titleKey,
                    titleFallback: shortcut.titleFallback
                )
            }
        }
    }

    /// Every binding id `host` owns, across all availabilities. Responder tests
    /// compare this against the responder's selector table so a binding added
    /// here without a selector — or a selector left behind after a binding is
    /// removed — fails instead of silently doing nothing.
    nonisolated static func bindingIDs(
        host: Host,
        from catalog: [Shortcut] = shortcuts
    ) -> [String] {
        catalog.flatMap { shortcut in
            shortcut.bindings.filter { $0.host == host }.map(\.id)
        }
    }

    nonisolated static func allBindings(from catalog: [Shortcut] = shortcuts) -> [Binding] {
        catalog.flatMap(\.bindings)
    }

    // MARK: - Derivation 3: ⌘-HUD title coverage

    /// The localisation keys that must resolve for the ⌘ HUD to be readable —
    /// i.e. every shortcut that actually reaches UIKit as a `UIKeyCommand`.
    nonisolated static func discoverabilityTitleKeys(
        from catalog: [Shortcut] = shortcuts
    ) -> [String] {
        catalog.filter { !$0.bindings.isEmpty }.map(\.titleKey)
    }
}

/// The ONLY place in the app that constructs a `UIKeyCommand`.
///
/// Owner 2026-07-29: every registered shortcut carries a `discoverabilityTitle`
/// so holding ⌘ on a hardware keyboard brings up the full iPadOS shortcut HUD —
/// "도움말이 딱히 필요 없는 앱". There is deliberately NO filter that trims the
/// HUD to "important" shortcuts: `KeyboardShortcutCatalogDerivationTests` pins
/// HUD-exposed count == registered binding count, so adding such a filter fails.
nonisolated enum KeyboardShortcutCommandFactory {
    static func makeCommand(
        spec: KeyboardShortcutCatalog.KeyCommandSpec,
        action: Selector,
        localization: AppUILocalization
    ) -> UIKeyCommand {
        let command = UIKeyCommand(
            input: spec.input.uiKeyCommandInput,
            modifierFlags: spec.modifiers.uiKeyModifierFlags,
            action: action
        )
        command.wantsPriorityOverSystemBehavior = spec.wantsPriorityOverSystemBehavior
        // Same string the help sheet renders — one localisation key, two surfaces.
        command.discoverabilityTitle = localization.text(
            key: spec.titleKey,
            source: spec.titleFallback
        )
        return command
    }
}
