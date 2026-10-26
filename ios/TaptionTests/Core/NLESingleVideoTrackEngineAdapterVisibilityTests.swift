import CoreGraphics
import Foundation
import TaptionCoreEngine
import Testing
@testable import Taption

/// FEAT-027, the app half of the plumbing: a hidden clip has to survive the trip
/// into the engine and back out again.
///
/// `AISSProjectMappedClip` already carried `isDeleted`, and the project format
/// already round-tripped it, but `packageClip` and `rebuild` both dropped it.
/// Nothing produced a tombstone yet, so nothing broke — the moment the editor
/// starts issuing `markDeleted`, dropping it on the way out of the engine would
/// turn every delete into a resurrection on the next unrelated edit.
struct NLESingleVideoTrackEngineAdapterVisibilityTests {
    @Test func packageClipCarriesTheFlagIntoTheEngine() {
        #expect(packageClip(mapped("a", 0, 60)).isDeleted == false)
        #expect(packageClip(mapped("a", 0, 60, deleted: true)).isDeleted == true)
    }

    /// The rebuild path is what an unrelated edit runs a hidden clip through.
    @Test func rebuildCarriesTheFlagOutOfTheEngine() throws {
        let hidden = mapped("b", 60, 120, deleted: true)
        // Renamed, so the rebuild cannot short-circuit on "unchanged original".
        let packaged = packageClip(hidden).remapped(id: "b_renamed")
        let rebuilt = try #require(NLESingleVideoTrackEngineAdapter.rebuild(
            [packaged],
            originals: [hidden],
            timelineFPS: 30
        )?.first)
        #expect(rebuilt.id == "b_renamed")
        #expect(rebuilt.isDeleted)
    }

    @Test func anUnchangedHiddenClipComesBackIdentical() throws {
        let hidden = mapped("b", 60, 120, deleted: true)
        let rebuilt = try #require(NLESingleVideoTrackEngineAdapter.rebuild(
            [packageClip(hidden)],
            originals: [hidden],
            timelineFPS: 30
        )?.first)
        #expect(rebuilt == hidden)
    }

    /// Hiding a clip and then trimming its neighbour must not bring it back.
    /// This is the resurrection the flag passthrough exists to prevent.
    ///
    /// A shorten ripples every later clip left, tombstones included, so the hole
    /// *moves* — what has to survive is the flag and the hole's width. A
    /// tombstone that kept its flag but lost its span would be a different bug.
    @Test func trimmingANeighbourMovesTheHoleWithoutResurrectingIt() throws {
        let clips = [mapped("a", 0, 60), mapped("b", 60, 120, deleted: true), mapped("c", 120, 180)]
        let application = NLESingleVideoTrackEditor.apply(
            .trim(clipID: "a", edge: .trailing, direction: .shorten, frameDelta: 10, minimumFrameCount: 1),
            to: clips,
            timelineFPS: 30
        )
        guard case let .success(.trimmed(result)) = application else {
            Issue.record("Expected a successful trim, got \(application)")
            return
        }
        let ordered = result.clips.sorted { $0.timelineStartFrame < $1.timelineStartFrame }
        #expect(ordered.map(\.timelineStartFrame) == [0, 50, 110])
        #expect(ordered.map(\.timelineEndFrame) == [50, 110, 170])
        let hidden = try #require(ordered.first(where: { $0.id == "b" }))
        #expect(hidden.isDeleted)
        #expect(hidden.timelineEndFrame - hidden.timelineStartFrame == 60)
    }

    @Test func hidingThroughTheAppEditorKeepsEveryFrame() throws {
        let clips = [mapped("a", 0, 60), mapped("b", 60, 120), mapped("c", 120, 180)]
        let application = NLESingleVideoTrackEditor.apply(.markDeleted(clipID: "b"), to: clips, timelineFPS: 30)
        guard case let .success(.visibilityChanged(result)) = application else {
            Issue.record("Expected a visibility change, got \(application)")
            return
        }
        #expect(result.clipID == "b")
        #expect(result.isDeleted)
        #expect(result.timelineTotalFrames == 180)
        #expect(result.visibleVideoClipCount == 2)
        #expect(result.clips.map(\.id) == ["a", "b", "c"])
        #expect(result.clips.map(\.timelineStartFrame) == [0, 60, 120])
        #expect(result.clips.map(\.isDeleted) == [false, true, false])
    }

    @Test func restoringThroughTheAppEditorReturnsTheOriginalClips() throws {
        let clips = [mapped("a", 0, 60), mapped("b", 60, 120), mapped("c", 120, 180)]
        let hidden = try visibility(.markDeleted(clipID: "b"), clips: clips)
        let restored = try visibility(.restore(clipID: "b"), clips: hidden.clips)
        #expect(restored.isDeleted == false)
        #expect(restored.clips == clips)
        #expect(restored.visibleVideoClipCount == 3)
    }

    @Test func hidingTwiceIsRefusedThroughTheAppEditor() throws {
        let hidden = try visibility(.markDeleted(clipID: "b"), clips: [mapped("a", 0, 60), mapped("b", 60, 120)])
        #expect(NLESingleVideoTrackEditor.apply(.markDeleted(clipID: "b"), to: hidden.clips, timelineFPS: 30)
            == .failure(.operationUnavailable))
    }

    /// The engine refuses to repack a timeline with holes, and that refusal has
    /// to reach the app as a failure rather than as a moved timeline.
    @Test func reorderingIsRefusedWhileAHoleExists() throws {
        let hidden = try visibility(.markDeleted(clipID: "b"), clips: [
            mapped("a", 0, 60), mapped("b", 60, 120), mapped("c", 120, 180)
        ])
        #expect(NLESingleVideoTrackEditor.apply(.move(clipID: "a", direction: .next), to: hidden.clips, timelineFPS: 30)
            == .failure(.operationUnavailable))
    }

    /// The reader the playhead syncs through must not report footage inside a
    /// hole, or the UI would keep naming a clip that is not playing.
    @Test func theIndexAdapterSeesNoClipInsideAHole() throws {
        let hidden = try visibility(.markDeleted(clipID: "b"), clips: [
            mapped("a", 0, 60), mapped("b", 60, 120), mapped("c", 120, 180)
        ])
        let index = NLETimelineIndexAdapter(clips: hidden.clips)
        #expect(index.syncedClipID(at: 30) == "a")
        #expect(index.syncedClipID(at: 90) == nil)
        #expect(index.syncedClipID(at: 150) == "c")
        // `clip(id:)` still finds the tombstone, because restore needs it.
        #expect(index.clip(id: "b")?.isDeleted == true)
    }

    private func visibility(
        _ command: NLESingleVideoTrackEditor.Command,
        clips: [AISSProjectMappedClip]
    ) throws -> NLEMulticlipTimelinePlanner.ClipVisibilityResult {
        guard case let .success(.visibilityChanged(result)) =
            NLESingleVideoTrackEditor.apply(command, to: clips, timelineFPS: 30) else {
            Issue.record("expected a visibility change")
            throw NLESingleVideoTrackEditor.Failure.operationUnavailable
        }
        return result
    }
}

private func mapped(
    _ id: String,
    _ start: Int,
    _ end: Int,
    deleted: Bool = false
) -> AISSProjectMappedClip {
    let frameCount = max(1, end - start)
    return AISSProjectMappedClip(
        id: id,
        order: 0,
        kind: .video,
        sourceURL: URL(fileURLWithPath: "/tmp/\(id).mov"),
        displayName: "\(id).mov",
        timelineStartFrame: start,
        timelineEndFrame: end,
        timelineStart: FrameClockSync.time(for: start, fps: 30),
        timelineEnd: FrameClockSync.time(for: end, fps: 30),
        sourceFrameCount: frameCount,
        sourceDuration: FrameClockSync.time(for: frameCount, fps: 30),
        sourceStartFrame: 0,
        sourceEndFrame: frameCount,
        sourceMediaFrameCount: frameCount,
        fps: 30,
        sourceSize: CGSize(width: 1_920, height: 1_080),
        sourceInstanceID: "instance_\(id)",
        isDeleted: deleted
    )
}
