import FinalierDecorKit
import SwiftUI
import Testing
import UIKit
@testable import Taption

/// HWDONE1213 / HWPAD1213 / HWFX1213 / EMOCAT1213 (owner 2026-12-13).
@MainActor
struct DecorHandwritingPadTests {
    /// Owner: tapping ✓ on the handwriting screen also played or paused the
    /// video behind it. The stage's window recognizers claim any touch that no
    /// exclusion covers; every point of the handwriting screen must be covered,
    /// the ✓ corner included.
    @Test func theHandwritingScreenShieldsTheVideoStageEverywhere() async throws {
        let size = CGSize(width: 1_180, height: 820)
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let previousKey = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        let host = UIHostingController(rootView: DecorHandwritingSheet(onDone: { _ in }, onCancel: {}))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true; previousKey?.makeKey() }
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(150))

        // ✓ sits in the top-right corner of the screen.
        let doneCorner = CGPoint(
            x: size.width - 24 - TaptionControlMetrics.minimumTouchTargetHeight / 2,
            y: host.view.safeAreaInsets.top + 14 + TaptionControlMetrics.minimumTouchTargetHeight / 2)
        for point in [doneCorner, CGPoint(x: size.width / 2, y: size.height / 2), CGPoint(x: 30, y: size.height - 30)] {
            #expect(VideoSurfaceControlExclusionRegistry.contains(point, in: window), "\(point)")
        }
    }

    @Test func trackpadUsesTheMeasuredWidgetInsideAnOffsetWindow() {
        let container = CGRect(x: 90, y: 120, width: 1024, height: 768)
        let widget = CGRect(x: 170, y: 670, width: 680, height: 152)
        let pad = DecorHandwritingPadLayout.trackpad(measured: widget, container: container)
        #expect(pad == CGRect(x: 80, y: 550, width: 680, height: 152))
        for size in [CGSize(width: 390, height: 844), CGSize(width: 844, height: 390)] {
            let window = CGRect(origin: .zero, size: size)
            let fallback = DecorHandwritingPadLayout.trackpad(measured: nil, container: window)
            #expect(window.contains(fallback))
            #expect(fallback.minY >= 112)
            #expect(fallback.maxY == size.height - 6)
        }
    }

    @Test func trackpadPreviewStaysOutsideTheDocumentAndClearsOnLoad() throws {
        let owner = DecorCoordinator()
        let pad = DecorHandwritingCanvasUIView(frame: CGRect(x: 0, y: 0, width: 760, height: 128))
        pad.previewOwner = owner
        owner.handwritingPad = pad
        pad.setStrokes([.init(tool: .pen, colorHex: "#FFFFFF", width: 4, samples: [
            .init(x: 14, y: 30, time: 0, force: 1), .init(x: 120, y: 84, time: 0.4, force: 1)])])
        let preview = try #require(owner.handwritingPad?.previewItem(at: 50))
        #expect(preview.isActive(atFrame: 50))
        #expect(!preview.isActive(atFrame: 51))
        #expect(owner.document.isEmpty)
        #expect(!owner.hasUnsavedChanges)
        owner.load(.init())
        #expect(owner.handwritingPad == nil)
        #expect(owner.presentedDocument.isEmpty)
    }

    // MARK: Pad layout

    @Test func cellsAreSquaresInARowAndSixFillTheVideoWidth() {
        let metrics = DecorHandwritingPadLayout.metrics(viewport: CGSize(width: 1_000, height: 400))
        let first = DecorHandwritingPadLayout.cellRect(0, metrics)
        let second = DecorHandwritingPadLayout.cellRect(1, metrics)
        #expect(first.width == first.height)
        #expect(first.midY == 200)
        #expect(second.minX - first.maxX == metrics.gap)
        #expect(DecorHandwritingPadLayout.frameWidth(metrics) == 6 * metrics.pitch)
    }

    @Test func theRowGrowsTwoEmptyCellsPastTheInkAndScrollsNoFurther() {
        let viewport = CGSize(width: 1_000, height: 400)
        let metrics = DecorHandwritingPadLayout.metrics(viewport: viewport)
        let empty = DecorHandwritingPadLayout.cellCount(viewportWidth: viewport.width, inkMaxX: nil, metrics)
        #expect(DecorHandwritingPadLayout.contentWidth(
            cellCount: empty, viewportWidth: viewport.width, metrics) >= viewport.width)
        // Ink in the fifth cell: cells up to the seventh.
        let ink = DecorHandwritingPadLayout.cellRect(4, metrics).midX
        let count = DecorHandwritingPadLayout.cellCount(viewportWidth: viewport.width, inkMaxX: ink, metrics)
        #expect(count == max(empty, 7))
        let content = DecorHandwritingPadLayout.contentWidth(cellCount: count, viewportWidth: viewport.width, metrics)
        #expect(content > viewport.width)
        #expect(DecorHandwritingPadLayout.clampedOffset(
            10_000, contentWidth: content, viewportWidth: viewport.width) == content - viewport.width)
        #expect(DecorHandwritingPadLayout.clampedOffset(-5, contentWidth: content, viewportWidth: viewport.width) == 0)
        // A page step keeps the last cell in view.
        let step = DecorHandwritingPadLayout.pageStep(viewportWidth: viewport.width, metrics)
        #expect(step > 0 && step <= viewport.width - metrics.cell)
    }

    @Test func oneCharacterBecomesASixthOfTheVideoWidth() throws {
        let metrics = DecorHandwritingPadLayout.metrics(viewport: CGSize(width: 1_000, height: 400))
        let cell = DecorHandwritingPadLayout.cellRect(2, metrics)
        let stroke = DecorHandwritingCapture.RawStroke(
            tool: .pen, colorHex: "#FFFFFF", width: 1,
            samples: [
                .init(x: cell.minX, y: cell.minY, time: 0, force: 1),
                .init(x: cell.maxX, y: cell.maxY, time: 0.2, force: 1),
            ])
        let drawing = try #require(DecorHandwritingCapture.drawing(
            from: [stroke], frameWidth: DecorHandwritingPadLayout.frameWidth(metrics),
            playback: .asWritten, speed: 1.5))
        #expect(abs(drawing.widthFraction - (cell.width + 4) / DecorHandwritingPadLayout.frameWidth(metrics)) < 0.001)
        #expect(drawing.speed == 1.5)
        // Wider than the video: fitted to its width.
        let long = DecorHandwritingCapture.RawStroke(
            tool: .pen, colorHex: "#FFFFFF", width: 1,
            samples: [.init(x: 0, y: 0, time: 0, force: 1), .init(x: 9_000, y: 10, time: 1, force: 1)])
        let fitted = try #require(DecorHandwritingCapture.drawing(from: [long], frameWidth: 600, playback: .none))
        #expect(fitted.widthFraction == 1)
    }

    /// Strokes are kept in row coordinates: a stroke written after scrolling
    /// lands where it was written on the row, not at the left of the pad.
    @Test func aStrokeAfterScrollingIsStoredInRowCoordinates() {
        let canvas = DecorHandwritingCanvasUIView(frame: CGRect(x: 0, y: 0, width: 600, height: 300))
        canvas.contentWidth = 2_000
        canvas.setOffset(500, animated: false)
        #expect(canvas.offset == 500)
        canvas.setOffset(9_999, animated: false)
        #expect(canvas.offset == 1_400)
        #expect(canvas.gestureRecognizerShouldBegin(canvas.scrollRecognizer))
        #expect(!canvas.gestureRecognizerShouldBegin(UIPanGestureRecognizer()))
    }

    @Test func thePreviewLoopsTheReplayAndHoldsTheFinishedDrawing() {
        let drawing = DecorDrawing(
            strokes: [.init(points: [.init(x: 0, y: 0, timeMS: 0), .init(x: 1, y: 1, timeMS: 1_000)])],
            playback: .asWritten)
        let replay = DecorDrawingPlayback.replayFrames(drawing, framesPerSecond: 30)
        #expect(DecorHandwritingPreview.frame(of: drawing, elapsed: 0) == 0)
        #expect(DecorHandwritingPreview.frame(of: drawing, elapsed: 0.5) == 15)
        let cycle = Double(replay + DecorHandwritingPreview.holdFrames) / 30
        #expect(DecorHandwritingPreview.frame(of: drawing, elapsed: cycle + 0.5) == 15)
        var still = drawing
        still.playback = .none
        #expect(DecorHandwritingPreview.frame(of: still, elapsed: 3) == 0)
    }

    // MARK: Writing effect (HWFX1213)

    @Test func aSlowerWritingEffectLengthensTheStickerSoTheWritingEnds() throws {
        let model = ContentViewModel(previewMode: true)
        let drawing = DecorDrawing(
            strokes: [.init(points: [.init(x: 0, y: 0, timeMS: 0), .init(x: 1, y: 1, timeMS: 4_000)])],
            playback: .none)
        let id = model.addDecorItem(content: .drawing(drawing), startFrame: 0, frameCount: 90)
        let fps = model.decorFPS

        model.setDecorDrawingEffect(id, playback: .asWritten, speed: 0.75)

        let item = try #require(model.decor.document.items.first { $0.id == id })
        guard case .drawing(let stored) = item.content else { Issue.record("not a drawing"); return }
        #expect(stored.playback == .asWritten)
        #expect(stored.speed == 0.75)
        let replay = DecorDrawingPlayback.replayFrames(stored, framesPerSecond: fps)
        #expect(item.frameCount >= replay)

        // Turning it off keeps the length; it never shortens a sticker.
        let before = item.frameCount
        model.setDecorDrawingEffect(id, playback: .none, speed: 0.75)
        let after = try #require(model.decor.document.items.first { $0.id == id })
        #expect(after.frameCount == before)
    }

    // MARK: Add menu (EMOCAT1213)

    @Test func everyBundledEmojiIsInExactlyOneCategory() {
        let categorized = DecorEmojiPack.Category.allCases.flatMap { DecorEmojiPack.assets(in: $0) }
        #expect(categorized.count == Set(categorized).count)
        #expect(Set(categorized) == Set(DecorEmojiPack.assets))
        for category in DecorEmojiPack.Category.allCases {
            #expect(DecorEmojiPack.templates(in: category).count == DecorEmojiPack.assets(in: category).count)
        }
    }

    /// Every listed emoji, the 111 added with the owner's yes included, is
    /// in the app bundle and loads.
    @Test func everyListedEmojiLoadsFromTheBundle() {
        #expect(DecorEmojiPack.assets.count == 171)
        let missing = DecorEmojiPack.assets.filter { asset in
            DecorImageProvider.shared.image(
                for: .bundled(pack: DecorEmojiPack.pack, asset: asset), elapsedFrames: 0, framesPerSecond: 30) == nil
        }
        #expect(missing.isEmpty, "\(missing)")
    }

    @Test func myStickersTabAppearsOnlyWithSavedStickers() {
        #expect(!DecorAddMenuTab.visibleTabs(hasMyStickers: false).contains(.mine))
        #expect(DecorAddMenuTab.visibleTabs(hasMyStickers: true).last == .mine)
        let tabs = DecorAddMenuTab.visibleTabs(hasMyStickers: false)
        #expect(DecorAddMenuTab.resolved(.mine, among: tabs) == .emoji)
        #expect(DecorAddMenuTab.resolved(.handwriting, among: tabs) == .handwriting)
    }
}
