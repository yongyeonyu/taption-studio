import Foundation
import Testing
import FinalierDecorKit
@testable import Taption

struct NLEClipLinksTests {
    private func clips(fps: Double) -> [AISSProjectMappedClip] {
        // Consecutive splits of one original. Both sides match a trim.
        func clip(_ id: String, _ order: Int, _ start: Int, _ end: Int) -> AISSProjectMappedClip {
            let t = { (frame: Int) in FrameClockSync.time(for: frame, fps: fps) }
            return AISSProjectMappedClip(
                id: id, order: order, kind: .video, sourceURL: URL(fileURLWithPath: "/example.mp4"),
                displayName: id, timelineStartFrame: start, timelineEndFrame: end,
                timelineStart: t(start), timelineEnd: t(end), sourceFrameCount: end - start,
                sourceDuration: t(end - start), sourceStartFrame: start, sourceEndFrame: end,
                sourceMediaFrameCount: 360, fps: fps, sourceSize: .zero, sourceInstanceID: "same")
        }
        return [clip("A", 0, 0, 90), clip("B", 1, 90, 270), clip("C", 2, 270, 360)]
    }

    private func item(_ id: String, _ start: Int, _ end: Int) -> DecorItem {
        DecorItem(id: id, startFrame: start, endFrameExclusive: end, content: .shape(.init(kind: .star)))
    }

    @Test(arguments: [23.976, 24, 29.97, 30, 59.94, 60])
    func retainedItemsFollowTheirClipAcrossSaveMoveAndRestore(fps: Double) throws {
        for leading in [false, true] {
            let a = clips(fps: fps)
            let edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge = leading ? .leading : .trailing
            func resize(_ input: [AISSProjectMappedClip], _ shorten: Bool) throws -> [AISSProjectMappedClip] {
                try NLESingleVideoTrackEditor.apply(
                    .trim(clipID: "B", edge: edge, direction: shorten ? .shorten : .lengthen,
                          frameDelta: 60, minimumFrameCount: 1),
                    to: input, timelineFPS: fps, retainingTrimmedFootage: true).get().clips
            }
            var links = NLEClipLinks()
            func layout(_ input: [AISSProjectMappedClip]) -> NLEClipLinkLayout {
                NLEClipLinkLayout(input, fps: fps, owners: links.trims)
            }
            let b = try resize(a, true)
            links.recordTrim(of: "B", before: a, after: b)
            let entry = layout(a), trimmed = layout(b)
            let hidden = leading ? item("hidden", 94, 113) : item("hidden", 240, 269)
            let initial = DecorDocument(items: [item("camera", 129, 232), hidden, item("sun", 298, 343)])
            let shortened = links.projecting(initial, from: entry, to: trimmed)
            #expect(shortened.items.map(\.id) == ["camera", "sun"])
            #expect(shortened.items[0].endFrameExclusive == (leading ? 172 : 210))
            #expect(shortened.items[1].startFrame == 238)
            links = try JSONDecoder().decode(NLEClipLinks.self, from: JSONEncoder().encode(links))
            let restoredDoc = try DecorDocumentCodec.decode(DecorDocumentCodec.encode(shortened))
            let plan = try #require(NLEClipReorderPreviewLayoutPlan(clips: b, timelineFPS: fps, owners: links.trims))
            let ids = ["B", "A", b[leading ? 1 : 2].id, "C"]
            let c = try #require(plan.reorderedClips(orderedClipIDs: ids))
            #expect(c[leading ? 0 : 1].isDeleted)
            let moved = layout(c)
            #expect(moved.groups["B"] == 0..<180)
            let row = SubtitleSegment(index: 3, start: FrameClockSync.time(for: 102, fps: fps),
                                      end: FrameClockSync.time(for: 251, fps: fps), text: "숲길", speaker: "1")
            let captions = links.movingCaptions([row], from: trimmed, to: moved) { _ in [] }
            let cue = try #require(captions.first)
            #expect(cue.id == row.id && cue.text == row.text && cue.speaker == row.speaker)
            #expect(moved.range(of: cue) == 12..<161)
            #expect(moved.drawn(moved.range(of: cue)) == (leading ? 0..<101 : 12..<120))
            let shifted = links.projecting(restoredDoc, from: trimmed, to: moved)
            #expect(shifted.items.first?.startFrame == (leading ? 0 : 39))
            let d = try resize(c, false)
            links.recordTrim(of: "B", before: c, after: d)
            let full = layout(d)
            let restored = links.projecting(shifted, from: moved, to: full)
            #expect(restored.items.map(\.id) == ["camera", "hidden", "sun"])
            #expect(restored.items.map(\.startFrame) == [39, hidden.startFrame - 90, 298])
            #expect(restored.items.map(\.endFrameExclusive) == [142, hidden.endFrameExclusive - 90, 343])
            #expect(full.drawn(full.range(of: cue)) == 12..<161)
            #expect(links.isEmpty)
        }
    }

    @Test func pinsStayOnPlaybackClockAndIndependentCopiesStaySeparate() throws {
        let a = clips(fps: 30)
        let old = NLEClipLinkLayout(a, fps: 30, owners: [:])
        let plan = try #require(NLEClipReorderPreviewLayoutPlan(clips: a, timelineFPS: 30))
        let b = try #require(plan.reorderedClips(orderedClipIDs: ["B", "A", "C"]))
        let new = NLEClipLinkLayout(b, fps: 30, owners: [:])
        var links = NLEClipLinks()
        let row = SubtitleSegment(index: 1, start: 4, end: 5, text: "고정")
        links.pins[NLEClipLinks.caption(row.id)] = .init(reference: "B", offset: 30, playback: 120..<150)
        links.pins[NLEClipLinks.sticker("fixed")] = .init(reference: "B", offset: 39, playback: 129..<232)
        let document = DecorDocument(items: [item("fixed", 129, 232), item("moving", 129, 232)])
        let result = links.projecting(document, from: old, to: new)
        #expect(result.items.map(\.startFrame) == [129, 39])
        #expect(links.movingCaptions([row], from: old, to: new) { _ in [] } == [row])
        #expect(old.owner(at: 90) == "B")
        #expect(old.owner(at: 270) == "C")
    }

    @Test func repeatedTrimsKeepHiddenLayersAndManualTimingChanges() throws {
        var a = clips(fps: 30)
        var links = NLEClipLinks()
        let original = DecorDocument(items: [item("one", 91, 109), item("two", 125, 145),
                                             item("three", 221, 240), item("next", 270, 293)])
        var document = original
        for (step, amount) in [30, 30, -30, -30].enumerated() {
            let next = try NLESingleVideoTrackEditor.apply(
                .trim(clipID: "B", edge: .leading, direction: amount > 0 ? .shorten : .lengthen,
                      frameDelta: abs(amount), minimumFrameCount: 1),
                to: a, timelineFPS: 30, retainingTrimmedFootage: true).get().clips
            let old = NLEClipLinkLayout(a, fps: 30, owners: links.trims)
            links.recordTrim(of: "B", before: a, after: next)
            let new = NLEClipLinkLayout(next, fps: 30, owners: links.trims)
            document = links.projecting(document, from: old, to: new)
            if step == 1 {
                #expect(document.items.map(\.id) == ["three", "next"])
                document.items[0].startFrame += 2
            }
            a = next
        }
        var expected = original
        expected.items[2].startFrame += 2
        #expect(document == expected)
        #expect(links.isEmpty)
    }

    @Test @MainActor func pinAllRestoreHistoryAndReconnectAfterLeadingTrim() throws {
        let model = ContentViewModel(previewMode: false)
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = clips(fps: 30)
        let row = SubtitleSegment(index: 1, start: 4, end: 6, text: "고정")
        model.subtitles = [row]
        model.decor.load(DecorDocument(items: [item("camera", 129, 232)]))
        let keys: Set<String> = [NLEClipLinks.sticker("camera"), NLEClipLinks.caption(row.id)]
        let before = model.currentNLETimelineEditSnapshot()
        model.changeClipLinks(keys, on: "B", target: nil)
        let pinned = model.currentNLETimelineEditSnapshot()
        #expect(Set(pinned.clipLinks.pins.keys) == keys)
        var history = try JSONDecoder().decode(SubtitleEditHistory.self,
                                               from: JSONEncoder().encode(model.subtitleEditHistory))
        let undo = history.undo(current: [row], currentNLE: pinned)
        #expect(undo?.nleSnapshot?.clipLinks == before.clipLinks)
        #expect(!history.canUndo)
        let redo = history.redo(current: [row], currentNLE: before)
        #expect(redo?.nleSnapshot?.clipLinks == pinned.clipLinks)
        model.nleTimelineClips = try NLESingleVideoTrackEditor.apply(
            .trim(clipID: "B", edge: .leading, direction: .shorten, frameDelta: 60, minimumFrameCount: 1),
            to: pinned.nleTimelineClips, timelineFPS: 30, retainingTrimmedFootage: true).get().clips
        _ = model.applyLinkedEdit(.trim("B"), from: pinned)
        #expect(model.decor.document.items.first?.startFrame == 129)
        let fixedRow = try #require(model.subtitles.first)
        #expect(model.clipLinkLayout.drawn(model.clipLinkLayout.range(of: fixedRow)) == 120..<180)
        model.changeClipLinks(keys, on: "B", target: "B")
        #expect(model.clipLinks.pins.isEmpty)
        #expect(model.clipLinks.retained["camera"]?.stored == 129..<232)
        #expect(model.decor.document.items.first?.startFrame == 90)
        let relinked = try #require(model.subtitles.first)
        #expect(model.clipLinkLayout.range(of: relinked) == 120..<180)
        let shortened = model.currentNLETimelineEditSnapshot()
        model.nleTimelineClips = before.nleTimelineClips
        _ = model.applyLinkedEdit(.trim("B"), from: shortened)
        #expect(model.decor.document.items == [item("camera", 129, 232)])
        #expect(model.clipLinks.isEmpty)
    }
}
