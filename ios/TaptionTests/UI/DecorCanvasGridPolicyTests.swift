import Combine
import CoreGraphics
import FinalierDecorKit
import Testing
import UIKit
@testable import Taption

@MainActor
struct DecorCanvasGridPolicyTests {
    @Test func selectingSpacingShowsTheGridAndOffPreservesItsLastSpacing() {
        var settings = DecorCanvasGridPolicy.Settings()
        for spacing in DecorCanvasGridPolicy.Spacing.allCases {
            settings.select(spacing)
            #expect(settings.showsGrid(adjustingVideo: false))
            #expect(settings.spacing == spacing)
            settings.select(nil)
            #expect(!settings.showsGrid(adjustingVideo: false))
            #expect(settings.spacing == spacing)
        }
    }

    @Test func guideWeightsStayCenteredOnPartialCells() {
        #expect(DecorCanvasGridPolicy.overlayOpacity == 0.3)
        for spacing in DecorCanvasGridPolicy.Spacing.allCases {
            let size = CGSize(width: 375, height: 211)
            let lines = DecorCanvasGridPolicy.lines(length: size.width, size: size, spacing: spacing)
            let center = lines.count / 2
            #expect(DecorCanvasGridPolicy.isMajor(index: center, count: lines.count, spacing: spacing))
            #expect(!DecorCanvasGridPolicy.isMajor(index: center + 1, count: lines.count, spacing: spacing))
        }
    }

    @Test func adjustmentUsesItsOwnGuideAndRestoresTheStickerGrid() {
        var settings = DecorCanvasGridPolicy.Settings()
        #expect(!settings.showsGrid(adjustingVideo: false))
        settings.isVisible = true
        #expect(settings.showsGrid(adjustingVideo: false))
        #expect(!settings.showsGrid(adjustingVideo: true))
        #expect(settings.showsGrid(adjustingVideo: false))
    }

    @Test func gridLinesAndSnappingUseTheSameSquareCellsInBothOrientations() {
        for size in [CGSize(width: 400, height: 200), CGSize(width: 200, height: 400)] {
            let xs = DecorCanvasGridPolicy.lines(length: size.width, size: size, spacing: .medium)
            let ys = DecorCanvasGridPolicy.lines(length: size.height, size: size, spacing: .medium)
            #expect(xs[1] == 25)
            #expect(ys[1] == 25)
            #expect(xs.last == size.width)
            #expect(ys.last == size.height)
            let snapped = DecorCanvasGridPolicy.snappedCenter(
                CGPoint(x: 0.43, y: 0.61), size: size, spacing: .medium)
            #expect(xs.contains { abs($0 - snapped.x * size.width) < 0.000_001 })
            #expect(ys.contains { abs($0 - snapped.y * size.height) < 0.000_001 })
        }
    }

    @Test func spacingAndPartialEdgeCellsUseTheVisibleLines() {
        let size = CGSize(width: 375, height: 211)
        let coarse = DecorCanvasGridPolicy.lines(length: size.width, size: size, spacing: .coarse)
        let fine = DecorCanvasGridPolicy.lines(length: size.width, size: size, spacing: .fine)
        #expect(fine.count > coarse.count)
        #expect(fine.last == 375)
        #expect(fine.contains(size.width / 2))
        for spacing in DecorCanvasGridPolicy.Spacing.allCases {
            let center = CGPoint(x: 0.5, y: 0.5)
            #expect(DecorCanvasGridPolicy.snappedCenter(center, size: size, spacing: spacing) == center)
        }
        let edge = DecorCanvasGridPolicy.snappedCenter(
            CGPoint(x: 0.999, y: 0.001), size: size, spacing: .medium)
        #expect(edge == CGPoint(x: 1, y: 0))
        let candidate = CGPoint(x: 0.37, y: 0.42)
        #expect(DecorCanvasGridPolicy.snappedCenter(candidate, size: .zero, spacing: .medium) == candidate)
    }

    @Test func draggingEveryDecorationKindSnapsPreviewAndCommitsOnce() {
        let contents: [DecorContent] = [
            .text(DecorTextSticker(text: "Grid")),
            .image(DecorImageSticker(source: .bundled(pack: "test", asset: "test"))),
            .shape(DecorShape(kind: .star)),
            .drawing(DecorDrawing(strokes: [
                .init(points: [.init(x: 0, y: 0, timeMS: 0), .init(x: 1, y: 1, timeMS: 10)])
            ]))
        ]
        for content in contents {
            let item = DecorItem(id: "item", startFrame: 0, endFrameExclusive: 30, content: content)
            let decor = DecorCoordinator()
            decor.load(DecorDocument(items: [item]))
            let view = DecorCanvasUIView(frame: CGRect(x: 0, y: 0, width: 400, height: 200))
            view.bind(decor: decor, playTime: PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>())
            view.gridSettings = .init(isVisible: true, spacing: .medium)
            var commits: [DecorItem] = []
            view.onCommit = { commits.append($0) }
            let origin = CGPoint(x: 200, y: 100)
            let destination = CGPoint(x: 213, y: 108)
            view.updatePan(.began, from: origin, to: destination)
            #expect(decor.liveItem?.transform.centerX == 0.5625)
            #expect(decor.liveItem?.transform.centerY == 0.5)
            #expect(decor.document.items == [item])
            #expect(commits.isEmpty)
            view.updatePan(.ended, from: origin, to: destination)
            #expect(commits.count == 1)
            #expect(commits.first?.transform.centerX == 0.5625)
        }
    }

    @Test func disabledGridPreservesFreeMovementAndCancellation() {
        let item = DecorItem(
            id: "item", startFrame: 0, endFrameExclusive: 30, content: .text(DecorTextSticker(text: "Grid")))
        let decor = DecorCoordinator()
        decor.load(DecorDocument(items: [item]))
        let view = DecorCanvasUIView(frame: CGRect(x: 0, y: 0, width: 400, height: 200))
        view.bind(decor: decor, playTime: PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>())
        let origin = CGPoint(x: 200, y: 100)
        view.updatePan(.began, from: origin, to: CGPoint(x: 213, y: 108))
        #expect(abs((decor.liveItem?.transform.centerX ?? 0) - 0.5325) < 0.000_001)
        view.updatePan(.cancelled, from: origin, to: CGPoint(x: 213, y: 108))
        #expect(decor.liveItem == nil)
        #expect(decor.document.items == [item])
    }
}
