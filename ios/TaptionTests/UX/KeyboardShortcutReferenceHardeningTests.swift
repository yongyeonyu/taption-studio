import Foundation
import Testing
@testable import Taption

// Coverage hardening for KeyboardShortcutReference.
// New file — does not touch the existing KeyboardShortcutReferenceTests.
@Suite struct KeyboardShortcutReferenceHardeningTests {

    private var sections: [KeyboardShortcutReference.Section] { KeyboardShortcutReference.sections }

    @Test func sectionOrderIsStable() {
        #expect(sections.map(\.id) == ["playback", "navigation", "editing", "markers", "boundary_adjust"])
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
        let combos = sections.flatMap { $0.entries.map { $0.keys.joined(separator: "+") } }
        #expect(Set(combos).count == combos.count)
    }

    @Test func perSectionEntryCountsArePinned() {
        let counts = Dictionary(uniqueKeysWithValues: sections.map { ($0.id, $0.entries.count) })
        #expect(counts == [
            "playback": 1,
            "navigation": 4,
            "editing": 7,
            "markers": 2,
            "boundary_adjust": 3
        ])
    }

    @Test func modifierBearingEntriesCarryTheirModifiers() {
        let entries = Dictionary(uniqueKeysWithValues: sections.flatMap { $0.entries }.map { ($0.id, $0) })
        #expect(entries["delete_subtitle"]?.keys == ["⌫"])
        #expect(entries["soft_break"]?.keys == ["⇧", "Return"])
        #expect(entries["adjust_start"]?.keys.first == "⌃/⌘")
        #expect(entries["adjust_end"]?.keys.first == "⌥")
    }

    @Test func totalEntryCountMatchesFlattenedEntries() {
        #expect(KeyboardShortcutReference.totalEntryCount == sections.flatMap { $0.entries }.count)
    }
}
