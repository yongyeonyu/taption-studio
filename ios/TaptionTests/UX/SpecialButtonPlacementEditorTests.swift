import Testing
@testable import Taption

struct SpecialButtonPlacementEditorTests {
    @Test func placingInsertsAtIndexAndDedupes() {
        let placements: [SpecialButtonCatalog] = [.playPause, .undo, .redo]
        let result = SpecialButtonPlacementEditor.placing(.microphone, at: 1, in: placements)
        #expect(result == [.playPause, .microphone, .undo, .redo])
    }

    @Test func placingAnExistingButtonReordersRatherThanDuplicating() {
        let placements: [SpecialButtonCatalog] = [.playPause, .undo, .redo]
        let result = SpecialButtonPlacementEditor.placing(.redo, at: 0, in: placements)
        #expect(result == [.redo, .playPause, .undo])
        #expect(result.count == 3)
    }

    @Test func placingClampsIndexAndCapsAtSlotBudget() {
        let full: [SpecialButtonCatalog] = [.skipBoundaries, .stepFrames, .playPause, .loopPlayback, .cutSubtitle, .cutClip]
        #expect(full.count == SpecialButtonCatalog.placementSlotCount)
        // Placing a new button beyond the budget drops the trailing overflow.
        let result = SpecialButtonPlacementEditor.placing(.microphone, at: 0, in: full)
        #expect(result.count == SpecialButtonCatalog.placementSlotCount)
        #expect(result.first == .microphone)
        #expect(!result.contains(.cutClip))
    }

    @Test func appendingRespectsUniquenessAndBudget() {
        let placements: [SpecialButtonCatalog] = [.playPause]
        #expect(SpecialButtonPlacementEditor.appending(.undo, to: placements) == [.playPause, .undo])
        // No duplicate.
        #expect(SpecialButtonPlacementEditor.appending(.playPause, to: placements) == [.playPause])

        let full: [SpecialButtonCatalog] = [.skipBoundaries, .stepFrames, .playPause, .loopPlayback, .cutSubtitle, .cutClip]
        #expect(SpecialButtonPlacementEditor.appending(.microphone, to: full) == full)
    }

    @Test func removingDropsTheButton() {
        let placements: [SpecialButtonCatalog] = [.playPause, .undo, .redo]
        #expect(SpecialButtonPlacementEditor.removing(.undo, from: placements) == [.playPause, .redo])
        // No-op when absent.
        #expect(SpecialButtonPlacementEditor.removing(.microphone, from: placements) == placements)
    }

    @Test func availableIsCatalogMinusPlacedInCatalogOrder() {
        let placements: [SpecialButtonCatalog] = [.redo, .playPause]
        let available = SpecialButtonPlacementEditor.available(given: placements)
        #expect(!available.contains(.redo))
        #expect(!available.contains(.playPause))
        #expect(available.count == SpecialButtonCatalog.allCases.count - 2)
        // Order follows the catalog, not the placement order.
        #expect(available.first == .skipBoundaries)
    }
}
