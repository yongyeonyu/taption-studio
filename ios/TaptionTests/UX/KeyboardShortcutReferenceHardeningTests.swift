import Foundation
import Testing
@testable import Taption

/// The one pinned shape of `KeyboardShortcutReference`: section order plus each
/// section's entry count.
///
/// These guards exist to catch a section or a row silently disappearing, so the
/// expectation has to be stated outside the catalog — it cannot be derived from
/// the thing it is guarding. What *can* be fixed is having only one copy of it:
/// on 2026-07-25 the `clip_editing` section landed and four separate hand-copied
/// "5 sections / 17 entries" expectations went stale at once. Every catalog guard
/// in the test target now reads this single table, so the next catalog change is
/// a one-line update here.
///
/// Every section below is backed by real key handling — see
/// `GlobalKeyboardShortcutView.keyCommands` and its `pressesBegan` routing.
enum KeyboardShortcutCatalogShape {
    static let sections: [(id: String, entryCount: Int)] = [
        ("playback", 2),
        ("navigation", 4),
        ("editing", 9),
        ("markers", 2),
        // ⌘+B split, ⌥+[ / ⌥+] trim to playhead, ⌘+⌥+← / ⌘+⌥+→ move clip.
        ("clip_editing", 3),
        ("boundary_adjust", 4)
    ]

    static var sectionIDs: [String] { sections.map(\.id) }

    static var entryCountsByID: [String: Int] {
        Dictionary(uniqueKeysWithValues: sections.map { ($0.id, $0.entryCount) })
    }

    static var totalEntryCount: Int {
        sections.reduce(0) { $0 + $1.entryCount }
    }
}

// Coverage hardening for KeyboardShortcutReference.
// New file — does not touch the existing KeyboardShortcutReferenceTests.
@Suite struct KeyboardShortcutReferenceHardeningTests {

    private var sections: [KeyboardShortcutReference.Section] { KeyboardShortcutReference.sections }

    @Test func sectionOrderIsStable() {
        #expect(sections.map(\.id) == KeyboardShortcutCatalogShape.sectionIDs)
    }

    @Test func sectionIdentifiersAreUnique() {
        let ids = sections.map(\.id)
        #expect(Set(ids).count == ids.count)
    }

    @Test func everySectionHasTitleFieldsAndAtLeastOneEntry() {
        for section in sections {
            #expect(!section.fallbackTitle.isEmpty)
            #expect(!section.localizationKey.isEmpty)
            #expect(!section.entries.isEmpty)
        }
    }

    @Test func noKeyCapIsEmpty() {
        for section in sections {
            for entry in section.entries {
                for cap in entry.keys {
                    #expect(!cap.isEmpty)
                }
            }
        }
    }

    @Test func keyCombosAreUniqueAcrossCatalog() {
        let keyed = sections.flatMap { section in
            section.entries.map { ($0.keys.joined(separator: " / "), $0.id) }
        }
        let duplicates = Dictionary(grouping: keyed, by: { $0.0 })
            .filter { $0.value.count > 1 }
            .mapValues { $0.map(\.1).sorted() }
        #expect(duplicates == [
            "⇧+← / ⇧+→": ["merge_neighbor", "overwrite_neighbor"]
        ])
    }

    @Test func perSectionEntryCountsArePinned() {
        let counts = Dictionary(uniqueKeysWithValues: sections.map { ($0.id, $0.entries.count) })
        #expect(counts == KeyboardShortcutCatalogShape.entryCountsByID)
    }

    @Test func modifierBearingEntriesCarryTheirModifiers() {
        let entries = Dictionary(uniqueKeysWithValues: sections.flatMap { $0.entries }.map { ($0.id, $0) })
        #expect(entries["delete_subtitle"]?.keys == ["⌫"])
        #expect(entries["soft_break"]?.keys == ["⇧+Return"])
        #expect(entries["adjust_start"]?.keys.first == "⌃+← / ⌘+←")
        #expect(entries["adjust_end"]?.keys.first == "⌥+← / ⌥+→")
        #expect(entries["jump_playback_boundary"]?.keys.first == "Esc+← / Esc+→")
    }

    @Test func totalEntryCountMatchesFlattenedEntries() {
        #expect(KeyboardShortcutReference.totalEntryCount == sections.flatMap { $0.entries }.count)
    }
}
