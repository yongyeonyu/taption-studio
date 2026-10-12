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

    /// App-wide remapping is deliberately separate from project-specific
    /// `SpecialButtonKeyBinding` values. IDs here are stable command IDs used
    /// by persistence, the help editor, raw input routing and UIKeyCommands.
    nonisolated struct RemappableAction: Equatable, Sendable, Identifiable {
        let id: String
        let shortcutID: String
        let titleKey: String
        let titleFallback: String
        let defaultChord: SpecialButtonKeyChord?
        let routeID: String
    }

    nonisolated struct Override: Codable, Equatable, Sendable, Identifiable {
        let actionID: String
        let chord: SpecialButtonKeyChord
        var id: String { actionID }
    }

    nonisolated struct PreferencesDocument: Codable, Equatable, Sendable {
        static let currentSchemaVersion = 1
        let schemaVersion: Int
        let overrides: [Override]

        init(overrides: [Override]) {
            schemaVersion = Self.currentSchemaVersion
            self.overrides = KeyboardShortcutCatalog.normalized(overrides)
        }

        func validated(projectChords: [SpecialButtonKeyChord] = []) -> Bool {
            schemaVersion == Self.currentSchemaVersion
                && KeyboardShortcutCatalog.validationError(
                    for: overrides,
                    projectChords: projectChords
                ) == nil
                && overrides == KeyboardShortcutCatalog.normalized(overrides)
        }
    }

    nonisolated enum OverrideValidationError: Equatable, Sendable {
        case unsupportedAction(String)
        case duplicateAction(String)
        case duplicateChord(String)
        case requiresCommandOrControl(String)
        case reservedSystemChord(String)
        case conflictsWithProjectShortcut(String)
        case conflictsWithDefaultShortcut(String)
    }

    private static func chord(_ key: String, _ modifiers: Set<SpecialButtonKeyModifier> = []) -> SpecialButtonKeyChord {
        SpecialButtonKeyChord(keyInput: key, modifiers: modifiers)
    }

    /// Directions are separate action IDs so users can assign different keys
    /// to previous/next and pull/push operations.
    nonisolated static let remappableActions: [RemappableAction] = [
        .init(id: "play_pause", shortcutID: "play_pause", titleKey: "shortcuts.play_pause", titleFallback: "Play / Pause", defaultChord: chord("space"), routeID: "play_pause"),
        .init(id: "step_frame_previous", shortcutID: "step_frame", titleKey: "shortcuts.step_frame.previous", titleFallback: "Step one frame backward", defaultChord: chord("leftArrow"), routeID: "step_frame_left"),
        .init(id: "step_frame_next", shortcutID: "step_frame", titleKey: "shortcuts.step_frame.next", titleFallback: "Step one frame forward", defaultChord: chord("rightArrow"), routeID: "step_frame_right"),
        .init(id: "move_subtitle_start", shortcutID: "move_subtitle", titleKey: "shortcuts.move_subtitle.start", titleFallback: "Move to subtitle start", defaultChord: chord("upArrow"), routeID: "move_up"),
        .init(id: "move_subtitle_end", shortcutID: "move_subtitle", titleKey: "shortcuts.move_subtitle.end", titleFallback: "Move to subtitle end", defaultChord: chord("downArrow"), routeID: "move_down"),
        .init(id: "slice_subtitle", shortcutID: "slice", titleKey: "shortcuts.slice", titleFallback: "Open subtitle slicing", defaultChord: nil, routeID: "slice"),
        .init(id: "merge_previous", shortcutID: "merge_neighbor", titleKey: "shortcuts.merge_neighbor.previous", titleFallback: "Open merge popup with previous subtitle", defaultChord: chord("leftArrow", [.shift]), routeID: "merge_previous"),
        .init(id: "merge_next", shortcutID: "merge_neighbor", titleKey: "shortcuts.merge_neighbor.next", titleFallback: "Open merge popup with next subtitle", defaultChord: chord("rightArrow", [.shift]), routeID: "merge_next"),
        .init(id: "delete_subtitle", shortcutID: "delete_subtitle", titleKey: "shortcuts.delete_subtitle", titleFallback: "Delete selected subtitle", defaultChord: chord("backspace"), routeID: "delete_selected"),
        .init(id: "adjust_start_pull", shortcutID: "adjust_start", titleKey: "shortcuts.adjust_start.pull", titleFallback: "Pull in subtitle start", defaultChord: chord("leftArrow", [.control]), routeID: "adjust_start_pull"),
        .init(id: "adjust_start_push", shortcutID: "adjust_start", titleKey: "shortcuts.adjust_start.push", titleFallback: "Push out subtitle start", defaultChord: chord("rightArrow", [.control]), routeID: "adjust_start_push"),
        .init(id: "adjust_end_pull", shortcutID: "adjust_end", titleKey: "shortcuts.adjust_end.pull", titleFallback: "Pull in subtitle end", defaultChord: chord("leftArrow", [.option]), routeID: "adjust_end_pull"),
        .init(id: "adjust_end_push", shortcutID: "adjust_end", titleKey: "shortcuts.adjust_end.push", titleFallback: "Push out subtitle end", defaultChord: chord("rightArrow", [.option]), routeID: "adjust_end_push"),
        .init(id: "toggle_marker", shortcutID: "toggle_marker", titleKey: "shortcuts.toggle_marker", titleFallback: "Add a marker memo at the playhead", defaultChord: chord("m"), routeID: "toggle_marker"),
        .init(id: "jump_previous_marker", shortcutID: "jump_marker", titleKey: "shortcuts.jump_marker.previous", titleFallback: "Jump to previous marker", defaultChord: chord("["), routeID: "jump_previous_marker"),
        .init(id: "jump_next_marker", shortcutID: "jump_marker", titleKey: "shortcuts.jump_marker.next", titleFallback: "Jump to next marker", defaultChord: chord("]"), routeID: "jump_next_marker"),
        .init(id: "split_clip", shortcutID: "split_clip", titleKey: "shortcuts.split_clip", titleFallback: "Split the clip at the playhead", defaultChord: chord("b", [.command]), routeID: "split_clip"),
        .init(id: "trim_clip_leading", shortcutID: "trim_clip_to_playhead", titleKey: "shortcuts.trim_clip.leading", titleFallback: "Trim clip start to the playhead", defaultChord: chord("[", [.option]), routeID: "trim_clip_leading"),
        .init(id: "trim_clip_trailing", shortcutID: "trim_clip_to_playhead", titleKey: "shortcuts.trim_clip.trailing", titleFallback: "Trim clip end to the playhead", defaultChord: chord("]", [.option]), routeID: "trim_clip_trailing"),
        .init(id: "move_clip_previous", shortcutID: "move_clip", titleKey: "shortcuts.move_clip.previous", titleFallback: "Move selected clip backward", defaultChord: chord("leftArrow", [.command, .option]), routeID: "move_clip_previous"),
        .init(id: "move_clip_next", shortcutID: "move_clip", titleKey: "shortcuts.move_clip.next", titleFallback: "Move selected clip forward", defaultChord: chord("rightArrow", [.command, .option]), routeID: "move_clip_next")
    ]

    nonisolated static func override(for actionID: String, in overrides: [Override]) -> Override? {
        overrides.first { $0.actionID == actionID }
    }

    /// A project owns its special-button chords while it is open. Keep the
    /// app-wide preference on disk so it becomes active again in other projects.
    nonisolated static func activeOverrides(
        from overrides: [Override],
        projectChords: [SpecialButtonKeyChord]
    ) -> [Override] {
        let occupied = Set(projectChords)
        return normalized(overrides).filter { !occupied.contains($0.chord) }
    }

    nonisolated static func actionID(
        forInput input: String?,
        modifiers: UIKeyModifierFlags,
        in overrides: [Override]
    ) -> String? {
        guard let input else { return nil }
        let keyInput: String
        switch input {
        case UIKeyCommand.inputLeftArrow: keyInput = "leftArrow"
        case UIKeyCommand.inputRightArrow: keyInput = "rightArrow"
        case UIKeyCommand.inputUpArrow: keyInput = "upArrow"
        case UIKeyCommand.inputDownArrow: keyInput = "downArrow"
        case " ": keyInput = "space"
        default: keyInput = SpecialButtonKeyChord.normalizedKeyInput(input)
        }
        var resolved: Set<SpecialButtonKeyModifier> = []
        if modifiers.contains(.command) { resolved.insert(.command) }
        if modifiers.contains(.shift) { resolved.insert(.shift) }
        if modifiers.contains(.alternate) { resolved.insert(.option) }
        if modifiers.contains(.control) { resolved.insert(.control) }
        let chord = SpecialButtonKeyChord(keyInput: keyInput, modifiers: resolved)
        return overrides.first(where: { $0.chord == chord })?.actionID
    }

    nonisolated static func effectiveChord(for action: RemappableAction, in overrides: [Override]) -> SpecialButtonKeyChord? {
        override(for: action.id, in: overrides)?.chord ?? action.defaultChord
    }

    nonisolated static func displayString(for chord: SpecialButtonKeyChord) -> String {
        let key: String
        switch chord.keyInput {
        case "space": key = "Space"
        case "leftArrow": key = "←"
        case "rightArrow": key = "→"
        case "upArrow": key = "↑"
        case "downArrow": key = "↓"
        case "backspace": key = "⌫"
        case "delete": key = "⌦"
        default: key = chord.keyInput.count == 1 ? chord.keyInput.uppercased() : chord.keyInput
        }
        return chord.modifiers.sorted().map(\.displaySymbol).joined() + key
    }

    nonisolated static func action(forBindingID bindingID: String) -> RemappableAction? {
        let actionID: String?
        switch bindingID {
        case "global.space": actionID = "play_pause"
        case "text.document_start": actionID = "move_subtitle_start"
        case "text.document_end": actionID = "move_subtitle_end"
        case "global.merge_previous", "text.merge_previous": actionID = "merge_previous"
        case "global.merge_next", "text.merge_next": actionID = "merge_next"
        case "global.split_clip", "text.split_clip": actionID = "split_clip"
        case "global.trim_clip_leading", "text.trim_clip_leading": actionID = "trim_clip_leading"
        case "global.trim_clip_trailing", "text.trim_clip_trailing": actionID = "trim_clip_trailing"
        case "global.move_clip_previous", "text.move_clip_previous": actionID = "move_clip_previous"
        case "global.move_clip_next", "text.move_clip_next": actionID = "move_clip_next"
        default: actionID = nil
        }
        guard let actionID else { return nil }
        return remappableActions.first { $0.id == actionID }
    }

    nonisolated static func isOverrideAvailable(
        actionID: String,
        host: Host,
        availability: Availability
    ) -> Bool {
        // The global responder owns app commands only outside text editing and
        // popups. Text input offers just the actions it already supported (and
        // the Shift-only subtitle slice), leaving playback, deletion and plain
        // character entry to their existing owners.
        if host == .global { return availability == .interactiveOnly }
        guard availability == .always else { return false }
        let textActions = Set(shortcuts.flatMap { shortcut in
            shortcut.bindings.compactMap { binding in
                binding.host == .subtitleTextInput
                    ? action(forBindingID: binding.id)?.id : nil
            }
        }).union(["slice_subtitle"])
        return textActions.contains(actionID)
    }

    nonisolated static func overrideCommandSpecs(
        host: Host,
        availability: Availability,
        overrides: [Override]
    ) -> [KeyCommandSpec] {
        return normalized(overrides).compactMap { item in
            guard isOverrideAvailable(
                actionID: item.actionID,
                host: host,
                availability: availability
            ) else { return nil }
            guard let action = remappableActions.first(where: { $0.id == item.actionID }),
                  let input = Input(shortcutKeyInput: item.chord.keyInput) else { return nil }
            return KeyCommandSpec(
                id: "override.\(host.rawValue).\(action.id)",
                input: input,
                modifiers: Modifiers(item.chord.modifiers),
                wantsPriorityOverSystemBehavior: true,
                titleKey: action.titleKey,
                titleFallback: action.titleFallback
            )
        }
    }

    nonisolated static func normalized(_ overrides: [Override]) -> [Override] {
        var byAction: [String: SpecialButtonKeyChord] = [:]
        var chordOwner: [SpecialButtonKeyChord: String] = [:]
        var order: [String] = []
        for item in overrides {
            guard remappableActions.contains(where: { $0.id == item.actionID }),
                  item.chord.modifiers.contains(.command) || item.chord.modifiers.contains(.control),
                  !isReservedSystemChord(item.chord) else { continue }
            if let previous = chordOwner[item.chord], previous != item.actionID { byAction[previous] = nil }
            if let old = byAction[item.actionID], old != item.chord { chordOwner[old] = nil }
            if !order.contains(item.actionID) { order.append(item.actionID) }
            byAction[item.actionID] = item.chord
            chordOwner[item.chord] = item.actionID
        }
        return order.compactMap { actionID in
            guard let chord = byAction[actionID],
                  let action = remappableActions.first(where: { $0.id == actionID }),
                  chord != action.defaultChord else { return nil }
            return Override(actionID: actionID, chord: chord)
        }
    }

    nonisolated static func validationError(
        for overrides: [Override],
        projectChords: [SpecialButtonKeyChord] = []
    ) -> OverrideValidationError? {
        var seenActions = Set<String>()
        var seenChords = Set<SpecialButtonKeyChord>()
        for item in overrides {
            guard remappableActions.contains(where: { $0.id == item.actionID }) else {
                return .unsupportedAction(item.actionID)
            }
            guard seenActions.insert(item.actionID).inserted else { return .duplicateAction(item.actionID) }
            guard seenChords.insert(item.chord).inserted else { return .duplicateChord(displayString(for: item.chord)) }
            guard item.chord.modifiers.contains(.command) || item.chord.modifiers.contains(.control) else {
                return .requiresCommandOrControl(item.actionID)
            }
            guard !isReservedSystemChord(item.chord) else { return .reservedSystemChord(displayString(for: item.chord)) }
            guard !remappableActions.contains(where: {
                $0.id != item.actionID && $0.defaultChord == item.chord
            }) else { return .conflictsWithDefaultShortcut(displayString(for: item.chord)) }
            guard !projectChords.contains(item.chord) else { return .conflictsWithProjectShortcut(displayString(for: item.chord)) }
        }
        return nil
    }

    nonisolated static func isReservedSystemChord(_ chord: SpecialButtonKeyChord) -> Bool {
        let key = chord.keyInput
        let mods = chord.modifiers
        if ["escape", "return", "enter", "tab", "backspace", "delete", "f2"].contains(key) { return true }
        if key == "space" && (mods.contains(.command) || mods.contains(.control)) { return true }
        if ["m", "w"].contains(key), mods.contains(.command) { return true }
        if ["3", "4"].contains(key), mods.contains(.command), mods.contains(.shift) { return true }
        if ["z", "y", "c", "v", "x", "a"].contains(key), mods.contains(.command) { return true }
        if ["leftArrow", "rightArrow", "upArrow", "downArrow"].contains(key),
           mods.contains(.option) || mods.contains(.command) || mods.contains(.control) { return true }
        return false
    }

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

        nonisolated init?(shortcutKeyInput: String) {
            switch shortcutKeyInput {
            case "space": self = .space
            case "leftArrow": self = .leftArrow
            case "rightArrow": self = .rightArrow
            case "upArrow": self = .upArrow
            case "downArrow": self = .downArrow
            case let value where value.count == 1: self = .character(value)
            default: return nil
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

        nonisolated init(_ modifiers: Set<SpecialButtonKeyModifier>) {
            var flags: Self = []
            if modifiers.contains(.command) { flags.insert(.command) }
            if modifiers.contains(.shift) { flags.insert(.shift) }
            if modifiers.contains(.option) { flags.insert(.alternate) }
            if modifiers.contains(.control) { flags.insert(.control) }
            self = flags
        }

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
        sections: [SectionSpec] = sectionSpecs,
        overrides: [Override] = []
    ) -> [KeyboardShortcutReference.Section] {
        sections.compactMap { spec in
            let entries = catalog
                .filter { $0.sectionID == spec.id }
                .map { shortcut in
                    let actions = remappableActions.filter { $0.shortcutID == shortcut.id }
                    let effectiveKeys = actions.compactMap { action in
                        effectiveChord(for: action, in: overrides).map { displayString(for: $0) }
                    }
                    let usesBuiltInKeys = actions.allSatisfy {
                        override(for: $0.id, in: overrides) == nil
                    }
                    return KeyboardShortcutReference.Entry(
                        id: shortcut.id,
                        keys: effectiveKeys.isEmpty || usesBuiltInKeys
                            ? shortcut.keys
                            : effectiveKeys,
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

    nonisolated static func effectiveKeyCommandSpecs(
        host: Host,
        availability: Availability,
        overrides: [Override],
        from catalog: [Shortcut] = shortcuts
    ) -> [KeyCommandSpec] {
        let overriddenIDs = Set(normalized(overrides).map(\.actionID))
        let builtIn = keyCommandSpecs(host: host, availability: availability, from: catalog)
            .filter { spec in
                guard let action = action(forBindingID: spec.id) else { return true }
                return !overriddenIDs.contains(action.id)
            }
        return builtIn + overrideCommandSpecs(
            host: host,
            availability: availability,
            overrides: overrides
        )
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
        if spec.id.hasPrefix("override.") {
            command.allowsAutomaticLocalization = false
        }
        // Same string the help sheet renders — one localisation key, two surfaces.
        command.discoverabilityTitle = localization.text(
            key: spec.titleKey,
            source: spec.titleFallback
        )
        return command
    }
}
