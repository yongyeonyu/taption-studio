import Testing
@testable import Taption

struct KeyboardShortcutReferenceTests {
    @Test func catalogCoversEveryHandledShortcutGroup() {
        let sectionIDs = Set(KeyboardShortcutReference.sections.map(\.id))
        #expect(sectionIDs == ["playback", "navigation", "editing", "markers", "boundary_adjust"])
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
        // Playback(1) + Navigation(3) + Editing(4) + Markers(2) + Boundary(2) = 12.
        #expect(KeyboardShortcutReference.totalEntryCount == 12)
    }
}
