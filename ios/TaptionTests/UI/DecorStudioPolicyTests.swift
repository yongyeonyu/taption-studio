import FinalierDecorKit
import Foundation
import Testing
@testable import Taption

struct DecorStudioPolicyTests {
    private func item(_ id: String, _ a: Int, _ b: Int) -> DecorItem {
        DecorItem(id: id, startFrame: a, endFrameExclusive: b, content: .text(.init(text: id)))
    }

    @Test func stickerExitSurvivesReopeningWithoutChangingEntrance() throws {
        var sticker = DecorItem(id: "photo", startFrame: 10, endFrameExclusive: 70,
            animation: DecorAnimation(entrance: .pop, entranceFrames: 8, exitFrames: 9),
            content: .image(.init(source: .bundled(pack: "studio", asset: "foil_heart"), widthFraction: 0.18)))
        let original = sticker
        DecorStudioPolicy.setExit(.slideFromBottom, on: &sticker)
        let data = try JSONEncoder().encode(sticker)
        let saved = try JSONDecoder().decode(DecorItem.self, from: data)
        #expect(saved.animation.exit == .slideFromBottom)
        #expect(saved.animation.exitFrames == 9)
        let end = DecorAnimationEvaluator.state(animation: saved.animation, itemID: saved.id,
            startFrame: 10, endFrameExclusive: 70, frame: 69)
        #expect(abs(end.opacity - 1.0 / 3.0) < 0.000001)
        #expect(!saved.isActive(atFrame: 70))
        #expect(end.offsetY > 0)
        DecorStudioPolicy.setExit(.none, on: &sticker)
        #expect(sticker == original)
    }

    @Test func stickerExitChoicesFadeOutOnlyAtTheEnd() {
        for effect in [DecorAnimation.Entrance.fade, .pop, .zoom, .spin, .bounce,
                       .slideFromLeft, .slideFromRight, .slideFromTop, .slideFromBottom] {
            var sticker = item("exit", 0, 60)
            DecorStudioPolicy.setExit(effect, on: &sticker)
            func state(_ frame: Int) -> DecorUnitState {
                DecorAnimationEvaluator.state(animation: sticker.animation, itemID: sticker.id,
                    startFrame: 0, endFrameExclusive: 60, frame: frame)
            }
            #expect(state(30).opacity == 1)
            #expect(state(58).opacity > 0 && state(58).opacity < 1)
            #expect(state(59).opacity < state(58).opacity)
            #expect(sticker.isActive(atFrame: 59))
            #expect(!sticker.isActive(atFrame: 60))
        }
    }

    @Test func stickerExitUsesLastFrameEvenOnShortSegments() {
        var sticker = item("short", 5, 9)
        sticker.animation.exitFrames = 0
        DecorStudioPolicy.setExit(.fade, on: &sticker)
        #expect(sticker.animation.exitFrames == 12)
        let opacity = (5..<9).map { frame in
            DecorAnimationEvaluator.state(animation: sticker.animation, itemID: sticker.id,
                startFrame: 5, endFrameExclusive: 9, frame: frame).opacity
        }
        #expect(opacity[0] == 1 && opacity[1] == 1)
        // Exit mirrors the entrance. The end frame is exclusive.
        #expect(opacity[2] == 1)
        #expect(opacity[3] == 0.875)
        #expect(!sticker.isActive(atFrame: 9))
    }

    @Test func disjointCutsKeepFrameBoundariesAndReopenLosslessly() throws {
        let document = DecorDocument(items: [
            item("before", 0, 10), item("inside", 10, 13), item("span", 8, 25), item("after", 24, 25)
        ])
        let original = try DecorDocumentCodec.encode(document)
        let result = DecorStudioPolicy.TimeEdit.cut([20..<24, 10..<13, 12..<14]).apply(to: document)
        #expect(result.items == [item("before", 0, 10), item("span", 8, 17), item("after", 16, 17)])
        #expect(try DecorDocumentCodec.decode(original) == document)
    }

    @Test func reorderMovesTheEntireClipIncludingTheLastFrameOnly() {
        let original = DecorDocument(items: [
            item("a", 0, 14), item("b", 14, 15), item("cross", 13, 16), item("c", 24, 27)
        ])
        let move = DecorStudioPolicy.TimeEdit.reorder([
            .init(original: 14..<24, newStart: 0), .init(original: 0..<14, newStart: 10)
        ])
        #expect(move.apply(to: original).items == [
            item("a", 10, 24), item("b", 0, 1), item("cross", 13, 16), item("c", 24, 27)
        ])
    }

    @Test func fittedInkCompletesAfterCutAndRetainsItsOriginalPoints() throws {
        let original = DecorDocument(items: [ink("a", layer: 0, duration: 900)])
        let fitted = DecorStudioPolicy.sequence(original, selectedID: "a", together: false)
        let result = DecorStudioPolicy.TimeEdit.cut([18..<88]).apply(to: fitted)
        let item = try #require(result.items.first)
        #expect(item.frameCount == 10)
        #expect(item.animation.entranceFrames == 10)
        #expect(item.content == fitted.items[0].content)
        guard case .drawing(let drawing) = item.content else { return }
        let progress = DecorDrawingPlayback.progress(
            drawing: drawing, startFrame: item.startFrame, frame: item.endFrameExclusive - 1,
            entranceFrames: item.animation.entranceFrames, framesPerSecond: 30)
        #expect(progress == 1)
        let spans = DecorHandwritingStrokeAudioEngine.strokeSpans(for: item, fps: 30)
        let last = try #require(spans.last)
        #expect(abs(last.endSeconds - 10.0 / 30) < 0.00001)
    }

    @Test func closingOneGapDoesNotShiftOtherClips() {
        let input = DecorDocument(items: [
            item("gap", 10, 15), item("touch", 9, 12), item("move", 15, 25),
            item("boundary", 23, 26), item("later", 25, 36)
        ])
        let result = DecorStudioPolicy.TimeEdit.closeGap(gap: 10..<15, clipEnd: 25).apply(to: input)
        #expect(result.items == [item("touch", 9, 10), item("move", 10, 20),
                                 item("boundary", 23, 26), item("later", 25, 36)])
    }

    @Test func trimUsesAppliedRippleAfterGapConsumption() throws {
        typealias Edit = DecorStudioPolicy.TimeEdit
        let input = DecorDocument(items: [item("head", 10, 12), item("tail", 18, 20), item("next", 23, 25)])
        func edited(_ updated: Range<Int>, leading: Bool, next: Int) -> [DecorItem] {
            let edit = Edit.trim(original: 10..<20, updated: updated, leading: leading,
                                 nextStart: 23, updatedNextStart: next)
            return edit?.apply(to: input).items ?? input.items
        }
        #expect(edited(10..<18, leading: true, next: 21) == [item("tail", 16, 18), item("next", 21, 23)])
        #expect(edited(10..<18, leading: false, next: 21) == [item("head", 10, 12), item("next", 21, 23)])
        #expect(edited(8..<20, leading: true, next: 23) == input.items)
        #expect(edited(8..<21, leading: true, next: 24).map(\.startFrame) == [11, 19, 24])
        #expect(edited(10..<22, leading: false, next: 23) == input.items)
        #expect(edited(10..<25, leading: false, next: 25).map(\.startFrame) == [10, 18, 25])
    }

    @Test func onlyTheLastVisibleMatchingSpeakerGuidesPlacement() throws {
        var bubble = DecorStudioPolicy.bubble(text: "네", speaker: "01", at: 0, in: DecorDocument())
        bubble.sticker.backdrop?.tailAngleDegrees = 133
        var first = item("1", 0, 30)
        first.transform = .init(centerX: 0.26, centerY: 0.31, scale: 4)
        first.content = .text(bubble.sticker)
        var hidden = first
        hidden.id = "2"
        hidden.isHidden = true
        hidden.startFrame = 20
        hidden.transform.centerX = 0.7
        var future = hidden
        future.id = "3"
        future.isHidden = false
        future.startFrame = 90
        future.endFrameExclusive = 120
        let doc = DecorDocument(items: [first, hidden, future])
        let reopened = try DecorDocumentCodec.decode(DecorDocumentCodec.encode(doc))
        let copied = DecorStudioPolicy.bubble(text: "다시", speaker: " 01 ", at: 40, in: reopened)
        #expect(copied.transform == .init(centerX: 0.26, centerY: 0.31))
        #expect(copied.sticker.text == "다시")
        #expect(copied.sticker.backdrop?.tailAngleDegrees == 133)
        for other in ["02", " ", nil] {
            #expect(DecorStudioPolicy.bubble(text: "다른 말", speaker: other, at: 40, in: doc).transform.centerX == 0.5)
        }
        guard case .text(let saved) = DecorStudioPolicy.templateContent(first.content) else {
            Issue.record("Expected text")
            return
        }
        #expect(saved.captionBubble?.speaker == nil)
        #expect(saved.backdrop == bubble.sticker.backdrop)
    }

    @Test func changingShapeKeepsTypographyAndTailUntilRemoved() {
        var value = DecorTextSticker(text: "안녕", fontSize: 183, tracking: 42)
        DecorStudioPolicy.BubbleStyle.auto.apply(to: &value)
        value.backdrop?.tailAngleDegrees = -45
        value.captionBubble?.wrapWidth = 880
        DecorStudioPolicy.BubbleStyle.thought.apply(to: &value)
        #expect(value.resolvedBackdrop(lineCount: 3)?.shape == .bubbleThought)
        #expect(value.backdrop?.tailAngleDegrees == -45)
        #expect(value.captionBubble?.wrapWidth == 880)
        DecorStudioPolicy.BubbleStyle.off.apply(to: &value)
        #expect(value == DecorTextSticker(text: "안녕", fontSize: 183, tracking: 42))
    }

    private func ink(_ id: String, layer: Int, duration: Int) -> DecorItem {
        let stroke = DecorDrawing.Stroke(points: [
            .init(x: 0, y: 0, timeMS: 0), .init(x: 1, y: 1, timeMS: duration, force: 0.45)
        ])
        let drawing = DecorDrawing(strokes: [stroke], playback: .asWritten, soundEffectID: "chalk")
        return DecorItem(id: id, startFrame: 12, endFrameExclusive: 92, layer: layer, content: .drawing(drawing))
    }

    @Test func sequentialInkRetainsStrokesSoundAndOutPoints() throws {
        let front = ink("front", layer: 6, duration: 300)
        let back = ink("back", layer: 2, duration: 100)
        var locked = ink("lock", layer: 1, duration: 300)
        locked.isLocked = true
        var hidden = ink("hidden", layer: 0, duration: 300)
        hidden.isHidden = true
        var other = ink("other", layer: 2, duration: 300)
        other.startFrame += 1
        let doc = DecorDocument(items: [front, back, locked, hidden, other])
        #expect(DecorStudioPolicy.canSequence(doc, selected: front))
        let result = DecorStudioPolicy.sequence(doc, selectedID: front.id, together: true)
        #expect(result.items.map(\.startFrame) == [30, 12, 12, 12, 13])
        #expect(result.items[0].animation.entranceFrames == 52)
        #expect(result.items[1].animation.entranceFrames == 18)
        #expect(result.items.map(\.endFrameExclusive) == doc.items.map(\.endFrameExclusive))
        #expect(result.items.dropFirst(2) == doc.items.dropFirst(2))
        #expect(try DecorDocumentCodec.decode(DecorDocumentCodec.encode(result)) == result)
        for index in 0...1 {
            guard case .drawing(var original) = doc.items[index].content else { continue }
            original.playback = .fitEntrance
            #expect(result.items[index].content == .drawing(original))
        }
        let spans = DecorHandwritingStrokeAudioEngine.strokeSpans(for: result.items[1], fps: 30)
        let last = try #require(spans.last)
        #expect(abs(last.endSeconds - 18.0 / 30) < 0.00001)
        let single = DecorStudioPolicy.sequence(doc, selectedID: back.id, together: false)
        #expect(single.items[1].animation.entranceFrames == 70)
        #expect(single.items[0] == front)
        #expect(DecorStudioPolicy.sequence(doc, selectedID: locked.id, together: true) == doc)
    }

    @Test func veryShortDrawingsNeverGetZeroFramesOrSpillIntoTheNextClip() {
        var first = ink("a", layer: 0, duration: 1)
        var second = ink("b", layer: 0, duration: 2000)
        first.endFrameExclusive = 13
        second.endFrameExclusive = 14
        var doc = DecorDocument(items: [first, second])
        #expect(!DecorStudioPolicy.canSequence(doc, selected: first))
        #expect(DecorStudioPolicy.sequence(doc, selectedID: "a", together: true) == doc)
        doc.items[0].endFrameExclusive = 14
        let result = DecorStudioPolicy.sequence(doc, selectedID: "b", together: true)
        #expect(result.items.map(\.startFrame) == [12, 13])
        #expect(result.items.map(\.animation.entranceFrames) == [1, 1])
    }
}
