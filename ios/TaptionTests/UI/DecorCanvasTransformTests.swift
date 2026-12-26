import Combine
import CoreGraphics
import FinalierDecorKit
import Testing
import UIKit
@testable import Taption

@MainActor
struct DecorCanvasTransformTests {
    private let canvas = CGSize(width: 800, height: 400)
    private let midpoint = CGPoint(x: 400, y: 200)

    private func scene(_ item: DecorItem) -> (DecorCoordinator, DecorCanvasUIView) {
        let decor = DecorCoordinator()
        decor.load(.init(items: [item]))
        decor.selectedItemID = item.id
        let view = DecorCanvasUIView(frame: CGRect(origin: .zero, size: canvas))
        view.bind(decor: decor, playTime: .init())
        return (decor, view)
    }

    private func item(_ content: DecorContent = .shape(.init(kind: .star))) -> DecorItem {
        DecorItem(id: "one", startFrame: 0, endFrameExclusive: 20, content: content)
    }

    @Test func rotatedCornerKeepsTheOppositeCornerAndTheFlip() {
        let geometry = DecorCanvasTransform(canvas: canvas, naturalSize: CGSize(width: 180, height: 96))
        let initial = DecorTransform(centerX: 0.5, centerY: 0.5, rotationDegrees: 37, isFlippedHorizontally: true)
        let original = geometry.selection(initial)
        for i in 0..<4 {
            let p = original.corners[i]
            let fixed = original.corners[(i + 2) % 4]
            #expect(original.handle(at: p) == .corner(i))
            let next = geometry.resize(
                initial, corner: i, delta: CGPoint(x: p.x - midpoint.x, y: p.y - midpoint.y))
            let after = geometry.selection(next).corners[(i + 2) % 4]
            #expect(abs(after.x - fixed.x) < 0.0001)
            #expect(abs(after.y - fixed.y) < 0.0001)
            #expect(next.scale > 1.4)
            #expect(next.isFlippedHorizontally && next.rotationDegrees == 37)
        }
        #expect(original.handle(at: midpoint) == nil)
    }

    @Test func cornerTracksFingerWithoutScalingTheControlPadding() {
        let geometry = DecorCanvasTransform(canvas: canvas, naturalSize: CGSize(width: 160, height: 80))
        let original = geometry.selection(.centered)
        let delta = CGPoint(x: 80, y: 40)
        let result = geometry.resize(.centered, corner: 2, delta: delta)
        let after = geometry.selection(result)
        #expect(result.scale == 1.5)
        #expect(abs(after.corners[2].x - original.corners[2].x - delta.x) < 0.001)
        #expect(abs(after.corners[2].y - original.corners[2].y - delta.y) < 0.001)
        // The stored normalized center passes through 0.55, which can
        // round by one representable point value when mapped back.
        let anchor = original.corners[0]
        #expect(abs(after.corners[0].x - anchor.x) <= anchor.x.ulp)
        #expect(abs(after.corners[0].y - anchor.y) <= anchor.y.ulp)
    }

    @Test func knobsResizeAndRotateAllCanvasContent() throws {
        let contents: [DecorContent] = [
            .text(.init(text: "안녕하세요")),
            .text(.init(text: "말풍선", backdrop: .init(shape: .bubbleRound))),
            .image(.init(source: .bundled(pack: "studio", asset: "pals_raccoon_camera"))),
            .shape(.init(kind: .star)),
            .drawing(.init(strokes: [.init(points: [.init(x: 0, y: 0, timeMS: 0), .init(x: 1, y: 1, timeMS: 90)])]))
        ]
        for content in contents {
            let original = item(content)
            let (decor, view) = scene(original)
            let selection = view.geometry(for: original).selection(original.transform)
            var commits = [DecorItem]()
            view.onCommit = { commits.append($0) }
            let p = selection.corners[2]
            let target = CGPoint(x: p.x + 30, y: p.y + 30)
            view.updatePan(.began, from: p, to: target)
            let scaled = try #require(decor.liveItem)
            #expect(scaled.transform.scale > 1)
            #expect(scaled.content == original.content)
            #expect(decor.document.items == [original])
            view.updatePan(.cancelled, from: p, to: target)
            #expect(decor.liveItem == nil && commits.isEmpty)
            let knob = selection.rotationKnob
            let turn = CGPoint(x: midpoint.x - (knob.y - midpoint.y), y: midpoint.y + knob.x - midpoint.x)
            view.updatePan(.began, from: knob, to: knob)
            view.updatePan(.ended, from: knob, to: turn)
            #expect(commits.count == 1)
            let result = try #require(commits.first)
            #expect(result.transform.rotationDegrees == 90)
            #expect(result.transform.scale == 1)
            #expect(result.content == original.content)
        }
    }

    @Test func simultaneousScaleRotateMoveSurvivesFingerChangesAndCommitsOnce() throws {
        let original = item()
        let (decor, view) = scene(original)
        var commits: [DecorItem] = []
        var broadInvalidations = 0
        var canvasSamples = 0
        let a = decor.objectWillChange.sink { broadInvalidations += 1 }
        let b = decor.canvasTransformChanged.sink { canvasSamples += 1 }
        defer { a.cancel(); b.cancel() }
        view.onCommit = { commits.append($0) }
        let moved = CGPoint(x: 420, y: 200)
        view.updatePan(.began, from: midpoint, to: moved)
        view.beginPair(first: CGPoint(x: 370, y: 200), second: CGPoint(x: 470, y: 200))
        let remaining = CGPoint(x: 440, y: 120)
        view.updatePair(first: remaining, second: CGPoint(x: 440, y: 320))
        let live = try #require(decor.liveItem)
        #expect(live.transform.scale == 2)
        #expect(live.transform.rotationDegrees == 90)
        #expect(live.transform.centerX == 0.55 && live.transform.centerY == 0.55)
        #expect(decor.selectedItem == live && decor.presentedDocument.items == [live])
        #expect(canvasSamples == 2 && broadInvalidations == 0)
        #expect(decor.document.items == [original] && commits.isEmpty)
        view.continueMoving(at: remaining)
        view.updatePan(.changed, from: remaining, to: remaining)
        #expect(decor.liveItem == live)
        view.updatePan(.ended, from: remaining, to: CGPoint(x: 480, y: 120))
        view.finishInteraction()
        let final = try #require(commits.first)
        #expect(commits.count == 1 && decor.liveItem == nil)
        #expect(abs(final.transform.centerX - 0.6) < 0.0001)
        #expect(final.transform.scale == 2 && final.transform.rotationDegrees == 90)
        let saved = try DecorDocumentCodec.encode(DecorDocument(items: commits))
        let restored = try DecorDocumentCodec.decode(saved)
        #expect(restored.items == commits)
    }

    @Test func pinchUsesMidpointAndRightAngleSnap() {
        let geometry = DecorCanvasTransform(canvas: canvas, naturalSize: CGSize(width: 100, height: 80))
        let origin = DecorCanvasTransform.Pair(first: midpoint, second: CGPoint(x: 500, y: 200))
        let result = geometry.combined(.centered, from: origin, to: .init(
            first: CGPoint(x: 450, y: 100), second: CGPoint(x: 450, y: 300)))
        #expect(result.scale == 2 && result.rotationDegrees == 90)
        #expect(result.centerX == 0.5625 && result.centerY == 0.25)
        let near = geometry.rotate(.centered, from: CGPoint(x: 400, y: 100), to: CGPoint(x: 500, y: 198))
        #expect(near.rotationDegrees == 90)
        let tiny = DecorCanvasTransform(canvas: canvas, naturalSize: CGSize(width: 2, height: 2))
        #expect(tiny.selection(.centered).handle(at: midpoint) == nil)
        let edge = tiny.selection(.init(centerX: 0.5, centerY: 0.02))
        #expect(edge.rotationKnob.y > edge.center.y)
    }

    @Test func previewAccessibilityActionsUseTheSameCommitPath() {
        let original = item()
        let (decor, view) = scene(original)
        var edits: [DecorItem] = []
        view.onCommit = {
            edits.append($0)
            decor.replace(.init(items: [$0]))
        }
        #expect(view.adjustSelection(factor: 1.1, degrees: 0))
        #expect(view.adjustSelection(factor: 1, degrees: -15))
        #expect(edits.count == 2)
        #expect(decor.selectedItem?.transform.rotationDegrees == -15)
        #expect(decor.selectedItem?.transform.scale == 1.1)
        view.isInteractive = false
        #expect(!view.adjustSelection(factor: 1.1, degrees: 0))
        #expect(edits.count == 2)
    }

    @Test func locksReadOnlyAndProjectSwitchCannotCommit() {
        var locked = item()
        locked.isLocked = true
        let (decor, view) = scene(locked)
        var commits = 0
        view.onCommit = { _ in commits += 1 }
        let destination = CGPoint(x: 500, y: 220)
        view.updatePan(.began, from: midpoint, to: destination)
        #expect(decor.liveItem == nil)
        decor.load(.init(items: [item()]))
        view.updatePan(.began, from: midpoint, to: destination)
        #expect(decor.liveItem != nil)
        view.isInteractive = false
        view.updatePan(.ended, from: midpoint, to: destination)
        #expect(decor.liveItem == nil)
        view.isInteractive = true
        view.updatePan(.began, from: midpoint, to: destination)
        decor.load(.init(items: [locked]))
        view.updatePan(.ended, from: midpoint, to: destination)
        #expect(commits == 0 && decor.liveItem == nil)
        #expect(decor.document.items == [locked])
    }
}
