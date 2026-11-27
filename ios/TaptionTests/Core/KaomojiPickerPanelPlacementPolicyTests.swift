import CoreGraphics
import Testing
@testable import Taption

/// `KAO1125A01`: the picker opens beside the floating keyboard toolbar, inside
/// the safe bounds, never over the toolbar.
struct KaomojiPickerPanelPlacementPolicyTests {
    private let iPad = CGRect(x: 0, y: 24, width: 1376, height: 1008)

    @Test func opensAboveTheToolbarWhenThereIsRoom() throws {
        let toolbar = CGRect(x: 535, y: 700, width: 306, height: 56)
        let panel = try #require(KaomojiPickerPanelPlacementPolicy.frame(toolbar: toolbar, bounds: iPad))
        #expect(panel.size == KaomojiPickerPanelPlacementPolicy.preferredSize)
        #expect(panel.maxY == toolbar.minY - KaomojiPickerPanelPlacementPolicy.gap)
        #expect(panel.midX == toolbar.midX)
    }

    @Test func opensBelowWhenTheToolbarIsNearTheTop() throws {
        let toolbar = CGRect(x: 535, y: 60, width: 306, height: 56)
        let panel = try #require(KaomojiPickerPanelPlacementPolicy.frame(toolbar: toolbar, bounds: iPad))
        #expect(panel.minY == toolbar.maxY + KaomojiPickerPanelPlacementPolicy.gap)
        #expect(!panel.intersects(toolbar))
    }

    @Test func staysInsideTheBoundsAtEveryEdgeAndNeverCoversTheToolbar() throws {
        let bounds = CGRect(x: 0, y: 59, width: 393, height: 700)
        for x in [bounds.minX, bounds.midX - 153, bounds.maxX - 306] {
            for y in [bounds.minY, bounds.midY - 28, bounds.maxY - 56] {
                let toolbar = CGRect(x: x, y: y, width: 306, height: 56)
                let panel = try #require(KaomojiPickerPanelPlacementPolicy.frame(toolbar: toolbar, bounds: bounds))
                #expect(bounds.insetBy(dx: 6, dy: 6).contains(panel))
                #expect(!panel.intersects(toolbar))
                #expect(panel.width >= KaomojiPickerPanelPlacementPolicy.minimumSize.width)
                #expect(panel.height >= KaomojiPickerPanelPlacementPolicy.minimumSize.height)
            }
        }
    }

    @Test func shrinksToTheTallerSideOrRefusesWhenNothingFits() throws {
        let short = CGRect(x: 0, y: 0, width: 800, height: 520)
        // 236 pt above, 200 pt below: neither fits 320, so the taller side wins.
        let toolbar = CGRect(x: 247, y: 250, width: 306, height: 56)
        let panel = try #require(KaomojiPickerPanelPlacementPolicy.frame(toolbar: toolbar, bounds: short))
        #expect(panel.height < KaomojiPickerPanelPlacementPolicy.preferredSize.height)
        #expect(panel.maxY == toolbar.minY - KaomojiPickerPanelPlacementPolicy.gap)

        let tiny = CGRect(x: 0, y: 0, width: 800, height: 300)
        #expect(KaomojiPickerPanelPlacementPolicy.frame(
            toolbar: CGRect(x: 247, y: 120, width: 306, height: 56), bounds: tiny
        ) == nil)
        #expect(KaomojiPickerPanelPlacementPolicy.frame(toolbar: .null, bounds: iPad) == nil)
    }
}
