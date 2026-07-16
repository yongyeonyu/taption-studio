import Foundation

/// Phase 3 (Q7): a device-free model for external-keyboard shortcuts that fire
/// `SpecialButtonCatalog` actions. Kept free of UIKit so it round-trips through
/// `Codable` and is unit-testable without a device; the UIKit bridge
/// (`UIKeyModifierFlags` / `UIKey`) lives next to the keyboard responder.

/// A modifier key, mirroring the four `UIKeyModifierFlags` we care about.
nonisolated enum SpecialButtonKeyModifier: String, CaseIterable, Codable, Sendable, Comparable {
    case command
    case shift
    case option
    case control

    /// Deterministic ordering so a chord's display / encoding is stable.
    nonisolated static func < (lhs: SpecialButtonKeyModifier, rhs: SpecialButtonKeyModifier) -> Bool {
        lhs.sortRank < rhs.sortRank
    }

    private var sortRank: Int {
        switch self {
        case .command: return 0
        case .option: return 1
        case .shift: return 2
        case .control: return 3
        }
    }

    /// Symbol used in the palette / help display (⌘⌥⇧⌃).
    nonisolated var displaySymbol: String {
        switch self {
        case .command: return "⌘"
        case .option: return "⌥"
        case .shift: return "⇧"
        case .control: return "⌃"
        }
    }
}

/// A physical key combination: a normalized key input plus a set of modifiers.
nonisolated struct SpecialButtonKeyChord: Codable, Sendable, Equatable, Hashable {
    /// The `charactersIgnoringModifiers` input, normalized: single letters are
    /// lower-cased so `⌘Z` and `⌘⇧z` compare by the modifier set, not case.
    let keyInput: String
    let modifiers: Set<SpecialButtonKeyModifier>

    nonisolated init(keyInput: String, modifiers: Set<SpecialButtonKeyModifier>) {
        self.keyInput = Self.normalizedKeyInput(keyInput)
        self.modifiers = modifiers
    }

    /// Normalizes a raw key input for stable comparison. Letters fold to
    /// lower-case; other inputs (space, backspace, arrows, digits, symbols) are
    /// preserved verbatim.
    nonisolated static func normalizedKeyInput(_ raw: String) -> String {
        guard raw.count == 1, let scalar = raw.unicodeScalars.first,
              CharacterSet.letters.contains(scalar) else {
            return raw
        }
        return raw.lowercased()
    }

    nonisolated var isEmpty: Bool { keyInput.isEmpty }

    /// A stable display string like `⌘⇧Z` or `Space`.
    nonisolated var displayString: String {
        let mods = modifiers.sorted().map(\.displaySymbol).joined()
        let key: String
        switch keyInput {
        case " ":
            key = "Space"
        case "\u{8}", "\u{7f}":
            key = "⌫"
        case "\t":
            key = "⇥"
        case "\r", "\n":
            key = "↩"
        default:
            key = keyInput.count == 1 ? keyInput.uppercased() : keyInput
        }
        return mods + key
    }

    /// Codable representation keeps modifiers as a sorted array for a stable,
    /// diff-friendly on-disk form.
    private enum CodingKeys: String, CodingKey {
        case keyInput
        case modifiers
    }

    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rawInput = try container.decodeIfPresent(String.self, forKey: .keyInput) ?? ""
        let rawModifiers = try container.decodeIfPresent([SpecialButtonKeyModifier].self, forKey: .modifiers) ?? []
        self.init(keyInput: rawInput, modifiers: Set(rawModifiers))
    }

    nonisolated func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(keyInput, forKey: .keyInput)
        try container.encode(modifiers.sorted(), forKey: .modifiers)
    }
}

/// A user-assigned binding from a physical key chord to a catalog action.
nonisolated struct SpecialButtonKeyBinding: Codable, Sendable, Equatable, Identifiable {
    let action: SpecialButtonCatalog
    let chord: SpecialButtonKeyChord

    nonisolated var id: String { action.rawValue }

    nonisolated init(action: SpecialButtonCatalog, chord: SpecialButtonKeyChord) {
        self.action = action
        self.chord = chord
    }
}

/// Pure resolver mapping a pressed key chord to a bound catalog action. Iterating
/// the persisted binding table replaces the classifier's hardcoded cascade only
/// where a user has opted in — an empty table resolves to `nil`, leaving the
/// built-in shortcuts untouched.
nonisolated enum SpecialButtonShortcutResolver {
    /// Returns the catalog action bound to `keyInput` + `modifiers`, or `nil`
    /// when no binding matches. First match wins (bindings are deduplicated at
    /// the settings layer so at most one matches).
    nonisolated static func action(
        forKeyInput keyInput: String,
        modifiers: Set<SpecialButtonKeyModifier>,
        in bindings: [SpecialButtonKeyBinding]
    ) -> SpecialButtonCatalog? {
        let chord = SpecialButtonKeyChord(keyInput: keyInput, modifiers: modifiers)
        guard !chord.isEmpty else { return nil }
        return bindings.first { $0.chord == chord }?.action
    }

    /// Applies the responder's Q7 gating on top of `action(forKeyInput:...)`:
    ///  - nothing resolves while the subtitle-split popup is up (its keys are
    ///    reserved), and
    ///  - an unmodified chord never fires while editing text, so plain typing is
    ///    never hijacked (modified chords like ⌘Z still work while editing).
    nonisolated static func gatedAction(
        forKeyInput keyInput: String,
        modifiers: Set<SpecialButtonKeyModifier>,
        in bindings: [SpecialButtonKeyBinding],
        isEditingText: Bool,
        isSubtitleSplitPopupPresented: Bool
    ) -> SpecialButtonCatalog? {
        guard !isSubtitleSplitPopupPresented else { return nil }
        guard let action = action(forKeyInput: keyInput, modifiers: modifiers, in: bindings) else {
            return nil
        }
        if modifiers.isEmpty, isEditingText {
            return nil
        }
        return action
    }

    /// Deduplicates a proposed binding list: at most one binding per action and
    /// at most one action per chord, keeping the last write (so a re-assignment
    /// wins). Order of first appearance is otherwise preserved.
    nonisolated static func normalized(_ bindings: [SpecialButtonKeyBinding]) -> [SpecialButtonKeyBinding] {
        var byAction: [SpecialButtonCatalog: SpecialButtonKeyChord] = [:]
        var chordOwner: [SpecialButtonKeyChord: SpecialButtonCatalog] = [:]
        var order: [SpecialButtonCatalog] = []

        for binding in bindings where !binding.chord.isEmpty {
            // A chord can only own one action: reassigning it drops the prior owner.
            if let previousOwner = chordOwner[binding.chord], previousOwner != binding.action {
                byAction[previousOwner] = nil
            }
            // An action moving to a new chord must release its old chord, or the
            // stale ownership entry later wipes this action's new binding when
            // another action claims the old chord (undo ⌘Z→⌘U, then redo ⌘Z
            // erased undo's ⌘U).
            if let previousChord = byAction[binding.action],
               previousChord != binding.chord,
               chordOwner[previousChord] == binding.action {
                chordOwner[previousChord] = nil
            }
            if !order.contains(binding.action) {
                order.append(binding.action)
            }
            byAction[binding.action] = binding.chord
            chordOwner[binding.chord] = binding.action
        }

        return order.compactMap { action in
            guard let chord = byAction[action] else { return nil }
            return SpecialButtonKeyBinding(action: action, chord: chord)
        }
    }
}
