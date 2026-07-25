import Testing
@testable import Taption

struct KeyboardShortcutReferenceTests {
    @Test func catalogCoversEveryHandledShortcutGroup() {
        let sectionIDs = Set(KeyboardShortcutReference.sections.map(\.id))
        #expect(sectionIDs == Set(KeyboardShortcutCatalogShape.sectionIDs))
    }

    @Test func everyEntryHasKeysAndALabel() {
        for section in KeyboardShortcutReference.sections {
            for entry in section.entries {
                #expect(!entry.keys.isEmpty)
                #expect(!entry.fallbackLabel.isEmpty)
                #expect(!entry.localizationKey.isEmpty)
            }
        }
    }

    @Test func entryIdentifiersAreUnique() {
        let ids = KeyboardShortcutReference.sections.flatMap { $0.entries.map(\.id) }
        #expect(Set(ids).count == ids.count)
    }

    @Test func catalogGuardsAgainstAccidentalTruncation() {
        // Derived from the single pinned catalog shape so this guard cannot go
        // stale on its own the way the hand-copied "= 17" total did when the
        // clip_editing section landed.
        #expect(KeyboardShortcutReference.totalEntryCount == KeyboardShortcutCatalogShape.totalEntryCount)
    }
}
