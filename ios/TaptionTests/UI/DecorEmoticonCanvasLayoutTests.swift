import CoreGraphics
import FinalierDecorKit
import Foundation
import Testing
@testable import Taption

/// EMOCNV1209: the Emoticon Canvas row stacks overlapping items in lanes,
/// draws them on the global canvas's time axis, and turns a touch into a
/// selection, a move or a trim.
@MainActor
struct DecorEmoticonCanvasLayoutTests {
    private typealias Layout = DecorEmoticonCanvasLayout

    private func item(
        _ id: String, _ range: Range<Int>, layer: Int = 0, locked: Bool = false,
        attachment: DecorAttachment? = nil, content: DecorContent? = nil
    ) -> DecorItem {
        DecorItem(
            id: id, startFrame: range.lowerBound, endFrameExclusive: range.upperBound,
            layer: layer, isLocked: locked, attachment: attachment,
            content: content ?? .text(DecorTextSticker(text: "와!"))
        )
    }

    private let size = CGSize(width: 1000, height: 44)

    @Test func itemsThatOverlapInTimeGetDifferentLanes() {
        let lanes = Layout.lanes(for: [
            item("a", 0..<100), item("b", 50..<150), item("c", 60..<70), item("d", 100..<200),
        ])
        #expect(lanes["a"] == 0)
        #expect(lanes["b"] == 1)
        #expect(lanes["c"] == 2)
        // "d" starts exactly where "a" ends, so it reuses the first lane.
        #expect(lanes["d"] == 0)
    }

    @Test func itemsThatDoNotOverlapShareOneLane() {
        let lanes = Layout.lanes(for: [item("b", 300..<400), item("a", 0..<100), item("c", 100..<300)])
        #expect(Set(lanes.values) == [0])
    }

    @Test func barsUseTheGlobalCanvasTimeAxis() throws {
        let total = 1_800
        let document = DecorDocument(items: [item("a", 300..<900), item("b", 301..<900)])
        let bars = Layout.bars(for: document, size: size, totalFrames: total)
        let a = try #require(bars.first { $0.id == "a" })
        let b = try #require(bars.first { $0.id == "b" })
        let expectedStart = SubtitleGlobalCanvasFrameGeometry.x(forFrame: 300, canvasWidth: 1000, totalFrames: total)
        let expectedEnd = SubtitleGlobalCanvasFrameGeometry.x(forFrame: 900, canvasWidth: 1000, totalFrames: total)
        #expect(abs(a.rect.minX - expectedStart) < 0.001)
        #expect(abs(a.rect.maxX - expectedEnd) < 0.001)
        #expect(expectedEnd > expectedStart)
        // One frame later is drawn further right: the mapping is not constant.
        #expect(b.rect.minX > a.rect.minX)
        #expect(a.lane != b.lane)
        #expect(a.rect.intersects(b.rect) == false)
    }

    @Test func aVeryShortItemStaysVisibleAndInsideTheRow() throws {
        let total = 100_000
        let bars = Layout.bars(
            for: DecorDocument(items: [item("a", 99_999..<100_000)]), size: size, totalFrames: total)
        let bar = try #require(bars.first)
        #expect(bar.rect.width == Layout.minimumBarWidth)
        #expect(bar.rect.maxX <= size.width + 0.001)
    }

    @Test func noBarsWithoutAVideo() {
        #expect(Layout.bars(for: DecorDocument(items: [item("a", 0..<10)]), size: size, totalFrames: 0).isEmpty)
    }

    @Test func aTouchFindsTheBarAndItsZone() throws {
        let bars = Layout.bars(
            for: DecorDocument(items: [item("a", 100..<400)]), size: size, totalFrames: 1_000)
        let bar = try #require(bars.first)
        #expect(bar.rect.width >= Layout.minimumWidthForEdgeZones)
        #expect(Layout.hit(at: CGPoint(x: bar.rect.midX, y: 20), bars: bars) == Layout.Hit(id: "a", zone: .body))
        #expect(Layout.hit(at: CGPoint(x: bar.rect.minX + 2, y: 20), bars: bars) == Layout.Hit(id: "a", zone: .start))
        #expect(Layout.hit(at: CGPoint(x: bar.rect.maxX - 2, y: 20), bars: bars) == Layout.Hit(id: "a", zone: .end))
        #expect(Layout.hit(at: CGPoint(x: bar.rect.maxX + 30, y: 20), bars: bars) == nil)
    }

    @Test func aThinBarIsReachedLikeAFullTouchTargetAndOnlyMoves() throws {
        let bars = Layout.bars(
            for: DecorDocument(items: [item("a", 500..<505)]), size: size, totalFrames: 1_000)
        let bar = try #require(bars.first)
        #expect(bar.rect.width < Layout.minimumHitWidth)
        #expect(Layout.hit(at: CGPoint(x: bar.rect.midX + 20, y: 40), bars: bars) == Layout.Hit(id: "a", zone: .body))
        #expect(Layout.hit(at: CGPoint(x: bar.rect.midX + 30, y: 40), bars: bars) == nil)
    }

    @Test func aTouchPicksTheLaneUnderTheFinger() throws {
        let bars = Layout.bars(
            for: DecorDocument(items: [item("a", 0..<500), item("b", 100..<600)]), size: size, totalFrames: 1_000)
        let a = try #require(bars.first { $0.id == "a" })
        let b = try #require(bars.first { $0.id == "b" })
        #expect(Layout.hit(at: CGPoint(x: 300, y: a.rect.midY), bars: bars)?.id == "a")
        #expect(Layout.hit(at: CGPoint(x: 300, y: b.rect.midY), bars: bars)?.id == "b")
    }

    @Test func draggingTheBodyMovesTheItemAndKeepsItsLength() {
        let source = item("a", 100..<160)
        // 1000 pt for 1000 frames: 25 pt is 25 frames.
        let moved = Layout.dragged(source, zone: .body, translationX: 25, width: 1000, totalFrames: 1_000)
        #expect(moved.startFrame == 125)
        #expect(moved.endFrameExclusive == 185)
        let pastTheEnd = Layout.dragged(source, zone: .body, translationX: 5_000, width: 1000, totalFrames: 1_000)
        #expect(pastTheEnd.startFrame == 940)
        #expect(pastTheEnd.endFrameExclusive == 1_000)
        let beforeTheStart = Layout.dragged(source, zone: .body, translationX: -5_000, width: 1000, totalFrames: 1_000)
        #expect(beforeTheStart.startFrame == 0)
        #expect(beforeTheStart.frameCount == 60)
    }

    @Test func draggingAnEndTrimsOnlyThatEnd() {
        let source = item("a", 100..<160)
        let later = Layout.dragged(source, zone: .start, translationX: 20, width: 1000, totalFrames: 1_000)
        #expect(later.startFrame == 120)
        #expect(later.endFrameExclusive == 160)
        let collapsed = Layout.dragged(source, zone: .start, translationX: 900, width: 1000, totalFrames: 1_000)
        #expect(collapsed.startFrame == 159)
        #expect(collapsed.frameCount == 1)
        let longer = Layout.dragged(source, zone: .end, translationX: 40, width: 1000, totalFrames: 1_000)
        #expect(longer.startFrame == 100)
        #expect(longer.endFrameExclusive == 200)
        let clamped = Layout.dragged(source, zone: .end, translationX: 5_000, width: 1000, totalFrames: 1_000)
        #expect(clamped.endFrameExclusive == 1_000)
        let shortest = Layout.dragged(source, zone: .end, translationX: -5_000, width: 1000, totalFrames: 1_000)
        #expect(shortest.endFrameExclusive == 101)
    }

    @Test func lockedAndAttachedItemsDoNotMove() {
        let locked = item("a", 100..<160, locked: true)
        #expect(Layout.dragged(locked, zone: .body, translationX: 50, width: 1000, totalFrames: 1_000) == locked)
        let attached = item("b", 100..<160, attachment: DecorAttachment(subtitleSegmentID: "s"))
        #expect(Layout.dragged(attached, zone: .end, translationX: 50, width: 1000, totalFrames: 1_000) == attached)
    }

    @Test func kindsAreToldApartWithoutColor() throws {
        var bubble = DecorTextSticker(text: "안녕")
        bubble.backdrop = DecorBackdrop(shape: .bubbleRound)
        var boxed = DecorTextSticker(text: "안녕")
        boxed.backdrop = DecorBackdrop(shape: .box)
        #expect(Layout.kind(of: .text(DecorTextSticker(text: "안녕"))) == .text)
        #expect(Layout.kind(of: .text(boxed)) == .text)
        #expect(Layout.kind(of: .text(bubble)) == .bubble)
        let shape = try #require(DecorBuiltInPresets.shapeTemplates.first?.content)
        #expect([Layout.Kind.shape, .drawing].contains(Layout.kind(of: shape)))
        let emoji = try #require(DecorEmojiPack.templates.first?.content)
        #expect(Layout.kind(of: emoji) == .image)

        let symbols = Layout.Kind.allCases.map(Layout.symbolName(for:))
        #expect(Set(symbols).count == Layout.Kind.allCases.count)
        // Text and speech bubble share a hue, so their brightness must differ.
        #expect(Layout.fillOpacity(for: .text) != Layout.fillOpacity(for: .bubble))
    }

    @Test func theEditorPanelFollowsSelectionAndTheAddMenu() {
        let decor = DecorCoordinator()
        decor.load(DecorDocument(items: [item("a", 0..<10)]))
        #expect(decor.editorPanel == nil)
        decor.isAddMenuPresented = true
        #expect(decor.editorPanel == .add)
        // Selecting an item (a tap, or a newly added sticker) shows its menu.
        decor.selectedItemID = "a"
        #expect(decor.isAddMenuPresented == false)
        #expect(decor.editorPanel == .edit)
        decor.isAddMenuPresented = true
        #expect(decor.editorPanel == .add)
        decor.closeEditorPanel()
        #expect(decor.editorPanel == nil)
        #expect(decor.selectedItemID == nil)
        // An id that is not in the document shows nothing.
        decor.selectedItemID = "missing"
        #expect(decor.editorPanel == nil)
    }

    @Test func theRowTakesItsHeightFromTheTouchWidgetOnlyWhenThereIsRoom() {
        let roomy = SubtitleSegmentsPanelLayoutMetrics.resolve(for: 520)
        #expect(roomy.emoticonCanvasHeight == SubtitleSegmentsPanelLayoutMetrics.emoticonCanvasRowHeight)
        #expect(
            roomy.trackHeight + roomy.trackToGlobalCanvasSpacing + roomy.globalCanvasHeight
                + roomy.emoticonCanvasHeight + roomy.trackpadHeight == 520)
        #expect(roomy.trackpadHeight >= SubtitleSegmentsPanelLayoutMetrics.minimumTrackpadHeightBelowEmoticonCanvas)
        let tight = SubtitleSegmentsPanelLayoutMetrics.resolve(for: 240)
        #expect(tight.emoticonCanvasHeight == 0)
        let editing = SubtitleSegmentsPanelLayoutMetrics.timelineStackOnly(for: 520, trackHeightOverride: 90)
        #expect(editing.emoticonCanvasHeight == 0)
    }
}
