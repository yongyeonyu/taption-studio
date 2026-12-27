import CoreGraphics
import FinalierDecorKit
import Foundation
import SwiftUI
import Testing
import UIKit
@testable import Taption

/// EMOCNV1209 / EMOSEG1213: the emoticon row keeps every item in ONE row
/// (overlapping items overlap, the front one drawn last), draws them on the
/// zoomed timeline's and the global canvas's time axes, and turns a touch
/// into a selection, a move or a trim.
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

    @Test func overlapUsesFiveLevelsAndPreservesChangesBeyondFive() {
        let items = (0..<6).map { item(String($0), $0..<(12 - $0)) }
        let document = DecorDocument(items: items.reversed())
        let bars = Layout.bars(for: document, size: size, totalFrames: 12, selectedID: "3")
        let bands = Layout.depthBands(for: bars)
        #expect(bands.map(\.level) == [1, 2, 3, 4, 5, 5, 5, 4, 3, 2, 1])
        #expect(bands.contains(Layout.DepthBand(frames: 5..<7, depth: 6)))
        #expect(Layout.depthBands(for: bars.reversed()) == bands)
    }

    @Test func depthUsesVisibleFramesEvenWhenBarsAreWidened() {
        var hidden = item("hidden", 0..<15)
        hidden.isHidden = true
        let document = DecorDocument(items: [
            item("a", 1..<3), item("b", 3..<5), item("c", 2..<4), hidden, item("d", 8..<9)
        ])
        let bars = Layout.bars(for: document, size: CGSize(width: 10, height: 20), totalFrames: 100)
        #expect(Layout.depthBands(for: bars) == [
            .init(frames: 1..<2, depth: 1), .init(frames: 2..<3, depth: 2),
            .init(frames: 3..<4, depth: 2), .init(frames: 4..<5, depth: 1), .init(frames: 8..<9, depth: 1)
        ])
    }

    @Test func arrowInsetAndSelectedShortBarTrimRatherThanMove() throws {
        let document = DecorDocument(items: [item("wide", 100..<200), item("short", 300..<305)])
        let bars = Layout.bars(for: document, size: size, totalFrames: 1000, selectedID: "short")
        let short = try #require(bars.last)
        #expect(Layout.zone(atX: 115, in: bars[0]) == .start)
        #expect(Layout.showsTrimHandles(for: short))
        #expect(Layout.zone(atX: short.rect.midX, in: short) == .body)
        #expect(Layout.zone(atX: short.rect.midX - 18, in: short) == .start)
        let end = try #require(Layout.hit(at: CGPoint(x: short.rect.midX + 18, y: 20), bars: bars))
        let result = Layout.dragged(document.items[1], zone: end.zone, translationX: 15,
                                    pointsPerFrame: 1, totalFrames: 1000)
        #expect(result.startFrame == 300 && result.endFrameExclusive == 320)
    }

    @Test func overlapChoicesUseActualFrameSpansInFrontToBackOrder() {
        let document = DecorDocument(items: [
            item("a", 100..<200), item("b", 150..<200), item("c", 199..<200), item("d", 200..<201)
        ])
        let bars = Layout.bars(for: document, size: size, totalFrames: 1000, selectedID: "a")
        #expect(Layout.itemsAt(x: 199.5, bars: bars, xForFrame: { CGFloat($0) }) == ["a","c","b"])
        #expect(Layout.itemsAt(x: 200, bars: bars, xForFrame: { CGFloat($0) }) == ["d"])
        #expect(Layout.itemsAt(x: 202, bars: bars, xForFrame: { CGFloat($0) }).isEmpty)
    }

    @Test func overlappingItemsShareTheOneRowAtFullHeight() {
        let bars = Layout.bars(
            for: DecorDocument(items: [
                item("a", 0..<100), item("b", 50..<150), item("c", 60..<70), item("d", 100..<200),
            ]),
            size: size, totalFrames: 1_000)
        #expect(bars.count == 4)
        // Every bar fills the same row: no second lane for an overlap.
        #expect(Set(bars.map(\.rect.minY)) == [1])
        #expect(Set(bars.map(\.rect.height)) == [size.height - 2])
        let a = bars.first { $0.id == "a" }!.rect
        let b = bars.first { $0.id == "b" }!.rect
        #expect(a.intersects(b))
    }

    @Test func theFrontItemIsDrawnLast() {
        let items = [item("a", 0..<100, layer: 2), item("b", 0..<100), item("c", 0..<100), item("d", 0..<100, layer: -1)]
        // Smaller layer behind; same layer: later in the document in front.
        #expect(Layout.drawOrder(of: items).map { items[$0].id } == ["d", "b", "c", "a"])
        // The selected item comes to the front while it is selected.
        #expect(Layout.drawOrder(of: items, selectedID: "b").map { items[$0].id } == ["d", "c", "a", "b"])
        let bars = Layout.bars(for: DecorDocument(items: items), size: size, totalFrames: 1_000)
        #expect(bars.map(\.id) == ["d", "b", "c", "a"])
    }

    @Test func aTouchOnOverlappingBarsPicksTheFrontOne() throws {
        let document = DecorDocument(items: [item("a", 0..<500), item("b", 100..<600)])
        let bars = Layout.bars(for: document, size: size, totalFrames: 1_000)
        // Inside the overlap the front item (later in the document) wins.
        #expect(Layout.hit(at: CGPoint(x: 300, y: 22), bars: bars)?.id == "b")
        // Where only "a" is, "a" is reached.
        #expect(Layout.hit(at: CGPoint(x: 50, y: 22), bars: bars)?.id == "a")
        // A selected "a" comes to the front and takes the overlap.
        let selected = Layout.bars(for: document, size: size, totalFrames: 1_000, selectedID: "a")
        #expect(Layout.hit(at: CGPoint(x: 300, y: 22), bars: selected)?.id == "a")
    }

    @Test func zoomedRowBarsFollowTheZoomedTimelineMapping() throws {
        let total = 3_000
        // A zoomed timeline: 30 000 pt of content for 3 000 frames.
        let layout = TimelineViewportLayout(
            viewportWidth: 1_000, contentWidth: 30_000, contentOffsetX: -12_000,
            playheadContentX: 12_500, playheadScreenX: 500, isPlayheadVisible: true)
        let document = DecorDocument(items: [item("a", 1_200..<1_260), item("b", 1_230..<1_300)])
        let bars = Layout.bars(
            for: document, rowHeight: 44, rowWidth: layout.contentWidth,
            xForFrame: { layout.contentX(frame: $0, totalFrames: total) })
        let a = try #require(bars.first { $0.id == "a" })
        let b = try #require(bars.first { $0.id == "b" })
        // A subtitle block with the same frames starts and ends at the same x.
        #expect(abs(a.rect.minX - layout.contentX(frame: 1_200, totalFrames: total)) < 0.001)
        #expect(abs(a.rect.maxX - layout.contentX(frame: 1_260, totalFrames: total)) < 0.001)
        #expect(abs(a.rect.width - 600) < 0.5)
        #expect(a.rect.minY == b.rect.minY)
        #expect(a.rect.intersects(b.rect))

        // A drag of 100 pt on that row is 10 frames.
        let pointsPerFrame = DecorEmoticonSegmentRowGeometry.pointsPerFrame(
            contentWidth: layout.contentWidth, totalFrames: total)
        let moved = Layout.dragged(
            item("a", 1_200..<1_260), zone: .body, translationX: 100,
            pointsPerFrame: pointsPerFrame, totalFrames: total)
        #expect(moved.startFrame == 1_210)
        #expect(moved.endFrameExclusive == 1_270)
    }

    @Test func onlyTheBarsTakeTouchesInTheRow() throws {
        let bars = Layout.bars(
            for: DecorDocument(items: [item("a", 100..<400), item("thin", 800..<801)]),
            size: size, totalFrames: 1_000)
        let shape = DecorEmoticonBarHitShape(rects: bars.map(DecorEmoticonCanvasView.hitRect(for:)))
            .path(in: CGRect(origin: .zero, size: size))
        let a = try #require(bars.first { $0.id == "a" })
        let thin = try #require(bars.first { $0.id == "thin" })
        #expect(shape.contains(CGPoint(x: a.rect.midX, y: 2)))
        #expect(shape.contains(CGPoint(x: thin.rect.midX + 20, y: 40)))
        // Empty row: the touch belongs to the timeline underneath.
        #expect(shape.contains(CGPoint(x: 600, y: 22)) == false)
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
        // EMOSEG1213: the two overlapping items overlap in the one row.
        #expect(a.rect.minY == b.rect.minY)
        #expect(a.rect.intersects(b.rect))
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

    @Test func trimHandlesShowOnTrimmableBarsAndHideOnLockedOrNarrowBars() {
        let wide = Layout.Bar(
            id: "wide", kind: .image, rect: CGRect(x: 10, y: 1, width: 120, height: 32),
            startFrame: 0, endFrameExclusive: 90, isLocked: false, isHidden: false, isAttached: false
        )
        let narrow = Layout.Bar(
            id: "narrow", kind: .image, rect: CGRect(x: 10, y: 1, width: 28, height: 32),
            startFrame: 0, endFrameExclusive: 10, isLocked: false, isHidden: false, isAttached: false
        )
        let locked = Layout.Bar(
            id: "locked", kind: .image, rect: CGRect(x: 10, y: 1, width: 120, height: 32),
            startFrame: 0, endFrameExclusive: 90, isLocked: true, isHidden: false, isAttached: false
        )
        let attached = Layout.Bar(
            id: "attached", kind: .image, rect: CGRect(x: 10, y: 1, width: 120, height: 32),
            startFrame: 0, endFrameExclusive: 90, isLocked: false, isHidden: false, isAttached: true
        )
        #expect(Layout.showsTrimHandles(for: wide) == true)
        #expect(Layout.showsTrimHandles(for: narrow) == false)
        #expect(Layout.showsTrimHandles(for: locked) == false)
        #expect(Layout.showsTrimHandles(for: attached) == false)
        let arrow = Layout.trimArrowSize(for: 32)
        #expect(arrow.width == 14)
        #expect(arrow.height >= 12 && arrow.height <= 22)
    }

    @Test func backFromSelectedSegmentReturnsToAddBeforeSubtitles() {
        let decor = DecorCoordinator()
        let original = DecorDocument(items: [item("a", 0..<10)])
        decor.load(original)
        for viaAdd in [false, true] {
            decor.isAddMenuPresented = viaAdd
            decor.selectedItemID = "a"
            #expect(decor.editorPanel == .edit)
            decor.closeEditorPanel()
            #expect(decor.editorPanel == .add)
            #expect(decor.selectedItemID == nil)
            decor.closeEditorPanel()
            #expect(decor.editorPanel == nil)
            #expect(decor.document == original)
            #expect(!decor.hasUnsavedChanges)
        }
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

    @Test func theWhiteVisibleWindowBoxCoversTheEmoticonLane() {
        let metrics = SubtitleSegmentsPanelLayoutMetrics.resolve(for: 520)
        let boxHeight = metrics.globalCanvasBoxHeight
        let lane = SubtitleGlobalCanvasView.resolvedEmoticonLaneHeight(
            metrics.emoticonOverviewLaneHeight, boxHeight: boxHeight)
        #expect(lane == metrics.emoticonOverviewLaneHeight)
        #expect(lane > 0)
        // The global canvas view is the whole box; its visible-window box is
        // drawn over its full bounds, so it reaches down through the lane.
        let bounds = CGRect(x: 0, y: 0, width: 1000, height: boxHeight)
        let box = SubtitleGlobalCanvasFrameGeometry.viewportBox(
            startFrame: 100, endFrame: 300, canvasBounds: bounds, totalFrames: 1_000)
        let laneRect = CGRect(x: 0, y: boxHeight - lane, width: 1000, height: lane)
        #expect(box.pathRect.minY <= laneRect.minY)
        // The box's bottom edge (inset 3 pt from the canvas edge) lies below
        // the middle of the lane, so the lane's bars are inside the box.
        #expect(box.pathRect.maxY > laneRect.midY)
        // The lane never crowds out the subtitle lanes above it.
        #expect(SubtitleGlobalCanvasView.resolvedEmoticonLaneHeight(40, boxHeight: 30) == 10)
        #expect(SubtitleGlobalCanvasView.resolvedEmoticonLaneHeight(0, boxHeight: 30) == 0)
    }

    @Test func theRowTakesItsHeightFromTheTouchWidgetOnlyWhenThereIsRoom() {
        let roomy = SubtitleSegmentsPanelLayoutMetrics.resolve(for: 520)
        #expect(roomy.emoticonCanvasHeight == SubtitleSegmentsPanelLayoutMetrics.emoticonCanvasRowHeight)
        // EMOSEG1213: the emoticon lane is inside the global canvas box.
        #expect(roomy.emoticonOverviewLaneHeight == SubtitleSegmentsPanelLayoutMetrics.emoticonOverviewLaneRowHeight)
        #expect(roomy.globalCanvasBoxHeight == roomy.globalCanvasHeight + roomy.emoticonOverviewLaneHeight)
        #expect(
            roomy.trackHeight + roomy.emoticonCanvasHeight + roomy.trackToGlobalCanvasSpacing
                + roomy.globalCanvasBoxHeight + roomy.trackpadHeight == 520)
        // Keyboard lift keeps the row and the whole box visible.
        #expect(
            roomy.keyboardLiftVisibleHeight
                == roomy.trackHeight + roomy.emoticonCanvasHeight + roomy.trackToGlobalCanvasSpacing
                + roomy.globalCanvasBoxHeight)
        #expect(roomy.trackpadHeight >= SubtitleSegmentsPanelLayoutMetrics.minimumTrackpadHeightBelowEmoticonCanvas)
        let tight = SubtitleSegmentsPanelLayoutMetrics.resolve(for: 240)
        #expect(tight.emoticonCanvasHeight == 0)
        #expect(tight.emoticonOverviewLaneHeight == 0)
        let editing = SubtitleSegmentsPanelLayoutMetrics.timelineStackOnly(for: 520, trackHeightOverride: 90)
        #expect(editing.emoticonCanvasHeight == 0)
    }

    @Test func handwritingBarsCarryThePenBadgeSymbolAndOtherKindsDoNot() throws {
        let drawingItem = item(
            "draw", 0..<100,
            content: .drawing(DecorDrawing(strokes: [], playback: .asWritten))
        )
        let textItem = item("txt", 100..<200)
        var bubbleSticker = DecorTextSticker(text: "hi")
        bubbleSticker.backdrop = DecorBackdrop(shape: .bubbleRound)
        let bubbleItem = item("bub", 200..<300, content: .text(bubbleSticker))
        let emojiContent = try #require(DecorEmojiPack.templates.first?.content)
        let imageItem = item("img", 300..<400, content: emojiContent)
        let shapeItem = item("shp", 400..<500, content: .shape(DecorShape(kind: .star)))

        let bars = Layout.bars(
            for: DecorDocument(items: [drawingItem, textItem, bubbleItem, imageItem, shapeItem]),
            size: size, totalFrames: 1_000
        )
        let byID = Dictionary(uniqueKeysWithValues: bars.map { ($0.id, $0) })
        #expect(Layout.penBadgeSymbolName(for: try #require(byID["draw"])) == "pencil.tip")
        #expect(Layout.penBadgeSymbolName(for: try #require(byID["txt"])) == nil)
        #expect(Layout.penBadgeSymbolName(for: try #require(byID["bub"])) == nil)
        #expect(Layout.penBadgeSymbolName(for: try #require(byID["img"])) == nil)
        #expect(Layout.penBadgeSymbolName(for: try #require(byID["shp"])) == nil)
    }

    @Test func barVoiceOverAccessibilityFrameMatchesEachBarsDrawnRect() throws {
        let decor = DecorCoordinator()
        decor.load(DecorDocument(items: [item("a", 200..<400), item("b", 600..<800)]))
        let binding = DecorTabBinding(
            decor: decor,
            add: { _ in },
            update: { _, _ in },
            remove: { _ in },
            duplicate: { _ in },
            restack: { _, _ in },
            library: .shared,
            addFromSubtitle: { false },
            addDrawing: { _ in },
            setDrawingEffect: { _, _, _ in }
        )
        var measuredFrames: [String: CGRect] = [:]
        let view = DecorEmoticonCanvasView(
            environment: DecorEmoticonCanvasEnvironment(binding: binding, isEditable: true),
            totalFrames: 1_000,
            framesPerSecond: 30,
            rowWidth: 1_000,
            pointsPerFrame: 1,
            xForFrame: { CGFloat($0) }
        )
        .frame(width: 1_000, height: 44)
        .onPreferenceChange(DecorEmoticonBarFramePreferenceKey.self) { frames in
            measuredFrames = frames
        }

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1_000, height: 44))
        let host = UIHostingController(rootView: view)
        host.view.frame = window.bounds
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))

        let rectA = try #require(measuredFrames["a"])
        let rectB = try #require(measuredFrames["b"])
        #expect(abs(rectA.minX - 200) <= 1)
        #expect(abs(rectA.minY - 1) <= 1)
        #expect(abs(rectA.width - 200) <= 1)
        #expect(abs(rectA.height - 42) <= 1)
        #expect(abs(rectB.minX - 600) <= 1)
        #expect(abs(rectB.minY - 1) <= 1)
        #expect(abs(rectB.width - 200) <= 1)
        #expect(abs(rectB.height - 42) <= 1)
    }
}
