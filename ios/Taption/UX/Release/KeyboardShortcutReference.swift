import Foundation

/// Owner-approved commercial-NLE UX candidate: keyboard shortcuts help.
///
/// The *presentation shape* of the shortcut cheat sheet. As of 2026-07-29 this
/// type no longer declares any shortcut: `sections` is derived from
/// `KeyboardShortcutCatalog`, the one file that declares every shortcut and also
/// feeds the `UIKeyCommand`s and their `discoverabilityTitle`s. Owner (A):
/// "도움말 목록과 discoverabilityTitle을 같은 원본에서 뽑게 해서 둘이 영원히
/// 어긋나지 않게."
///
/// Add shortcuts in `KeyboardShortcutCatalog.shortcuts` — never here. Clean-room
/// reference to OpenCut's `shortcuts-dialog` pattern — a discoverable list — with
/// no code imported.
nonisolated struct KeyboardShortcutReference: Equatable, Sendable {
    /// One shortcut row: the key caps to render plus a localizable label.
    nonisolated struct Entry: Equatable, Sendable, Identifiable {
        let id: String
        /// Key caps rendered left-to-right (e.g. `["⌃", "⌫"]`).
        let keys: [String]
        let localizationKey: String
        let fallbackLabel: String

        /// Mode-specific prose is authored in Language/screens/help.json.
        /// Keys and command titles remain derived from the runtime catalog.
        var descriptionLocalizationKey: String { "shortcuts.guide.\(id)" }
    }

    /// A titled group of shortcut rows.
    nonisolated struct Section: Equatable, Sendable, Identifiable {
        let id: String
        let localizationKey: String
        let fallbackTitle: String
        let entries: [Entry]
    }

    /// The catalog rendered by the help overlay, grouped by intent.
    ///
    /// DERIVED — do not hand-write rows here. `KeyboardShortcutCatalog` declares
    /// each shortcut once and this projection turns it into help sections, while
    /// the same declaration builds the `UIKeyCommand`s and their ⌘-HUD titles.
    /// `KeyboardShortcutCatalogDerivationTests` proves a new catalog record shows
    /// up in both places with no second edit.
    nonisolated static let sections: [Section] = KeyboardShortcutCatalog.helpSections()

    /// Flattened entry count — used by tests to guard the catalog against
    /// accidental truncation.
    nonisolated static var totalEntryCount: Int {
        sections.reduce(0) { $0 + $1.entries.count }
    }
}
