import Foundation
import Testing
@testable import TaptionCoreEngine

/// FEAT-027 step 3: the writer. `markDeleted` hides a clip where it stands and
/// `restore` brings it back, so the hole is exactly the clip's own span. The
/// other commands are tested here for what they must *refuse*, because a command
/// that silently repacks a timeline with holes would destroy the thing the flag
/// exists to preserve.
@Suite("NLESingleVideoTrackEngine hides instead of removing")
struct NLESingleVideoTrackEngineDeletedClipTests {
    private func clip(
        _ id: String,
        _ start: Int,
        _ end: Int,
        order: Int,
        deleted: Bool = false
    ) -> NLETimelineClip {
        NLETimelineClip(
            id: id,
            trackID: "video_track_0",
            trackType: "video",
            trackOrder: 0,
            order: order,
            timelineStartFrame: start,
            timelineEndFrame: end,
            sourceStartFrame: 0,
            sourceEndFrame: end - start,
            sourceMediaFrameCount: 900,
            sourceFPS: 30,
            sourceInstanceID: id,
            isVideo: true,
            isDeleted: deleted
        )
    }

    private func threeClips() -> [NLETimelineClip] {
        [clip("a", 0, 60, order: 0), clip("b", 60, 120, order: 1), clip("c", 120, 180, order: 2)]
    }

    private func visibility(
        _ command: NLESingleVideoTrackCommand,
        clips: [NLETimelineClip]
    ) throws -> NLEClipVisibilityResult {
        let outcome = try NLESingleVideoTrackEngine.apply(command, to: clips, timelineFPS: 30).get()
        guard case .visibilityChanged(let result) = outcome else {
            Issue.record("expected a visibility change, got \(outcome)")
            throw NLESingleVideoTrackFailure.operationUnavailable
        }
        return result
    }

    @Test func markingKeepsTheClipInPlaceAndKeepsTheLength() throws {
        let result = try visibility(.markDeleted(clipID: "b"), clips: threeClips())
        #expect(result.isDeleted)
        #expect(result.clipID == "b")
        // Same frames, same order: a hole, not a removal.
        #expect(result.clips.map(\.timelineStartFrame) == [0, 60, 120])
        #expect(result.clips.map(\.timelineEndFrame) == [60, 120, 180])
        #expect(result.clips.map(\.order) == [0, 1, 2])
        #expect(result.clips.map(\.isDeleted) == [false, true, false])
        #expect(result.timelineTotalFrames == 180)
        #expect(result.visibleVideoClipCount == 2)
    }

    @Test func restoreBringsTheClipBackExactly() throws {
        let hidden = try visibility(.markDeleted(clipID: "b"), clips: threeClips())
        let restored = try visibility(.restore(clipID: "b"), clips: hidden.clips)
        #expect(restored.isDeleted == false)
        #expect(restored.clips == threeClips())
        #expect(restored.visibleVideoClipCount == 3)
        #expect(restored.timelineTotalFrames == 180)
    }

    /// A caller that thinks it just hid something should hear that it did not,
    /// rather than get a success that changes nothing.
    @Test func markingTwiceIsRefused() throws {
        let hidden = try visibility(.markDeleted(clipID: "b"), clips: threeClips())
        let second = NLESingleVideoTrackEngine.apply(.markDeleted(clipID: "b"), to: hidden.clips, timelineFPS: 30)
        #expect(second == .failure(.operationUnavailable))
    }

    @Test func restoringFootageIsRefused() {
        let result = NLESingleVideoTrackEngine.apply(.restore(clipID: "b"), to: threeClips(), timelineFPS: 30)
        #expect(result == .failure(.operationUnavailable))
    }

    @Test func markingAnUnknownClipFails() {
        let result = NLESingleVideoTrackEngine.apply(.markDeleted(clipID: "nope"), to: threeClips(), timelineFPS: 30)
        #expect(result == .failure(.targetIsNotVideoClip))
    }

    /// Resizing a hole is a timeline-model decision nobody has made yet.
    @Test func trimmingATombstoneIsRefused() throws {
        let hidden = try visibility(.markDeleted(clipID: "b"), clips: threeClips())
        let result = NLESingleVideoTrackEngine.apply(
            .trim(clipID: "b", edge: .trailing, direction: .shorten, frameDelta: 10, minimumFrameCount: 1),
            to: hidden.clips,
            timelineFPS: 30
        )
        #expect(result == .failure(.operationUnavailable))
    }

    @Test func cuttingATombstoneIsRefused() throws {
        let hidden = try visibility(.markDeleted(clipID: "b"), clips: threeClips())
        let result = NLESingleVideoTrackEngine.apply(
            .addCut(clipID: "b", timelineFrame: 90, minimumSideFrames: 1),
            to: hidden.clips,
            timelineFPS: 30
        )
        #expect(result == .failure(.operationUnavailable))
    }

    /// `move` repacks every clip from a positionally indexed gap list, so a hole
    /// would be consumed by whichever index it landed on. Refusing is the only
    /// honest answer until reordering has a hole-aware rule.
    @Test func movingIsRefusedWhileTheTimelineHasHoles() throws {
        let hidden = try visibility(.markDeleted(clipID: "b"), clips: threeClips())
        #expect(NLESingleVideoTrackEngine.apply(.move(clipID: "a", direction: .next), to: hidden.clips, timelineFPS: 30)
            == .failure(.operationUnavailable))
        #expect(NLESingleVideoTrackEngine.apply(.moveToIndex(clipID: "c", sameTrackIndex: 0), to: hidden.clips, timelineFPS: 30)
            == .failure(.operationUnavailable))
    }

    /// Removal stays coherent with holes: it shifts every later clip, tombstones
    /// included, so the hole travels with its clip instead of being closed.
    @Test func removalShiftsTheHoleWithItsClip() throws {
        let hidden = try visibility(.markDeleted(clipID: "b"), clips: threeClips())
        let outcome = try NLESingleVideoTrackEngine.apply(.delete(clipID: "a"), to: hidden.clips, timelineFPS: 30).get()
        guard case .deleted(let result) = outcome else {
            Issue.record("expected a removal, got \(outcome)")
            return
        }
        #expect(result.clips.map(\.id) == ["b", "c"])
        #expect(result.clips.map(\.timelineStartFrame) == [0, 60])
        #expect(result.clips.map(\.isDeleted) == [true, false])
        #expect(result.timelineTotalFrames == 120)
    }

    /// A project can legitimately hold nothing but tombstones. That is not an
    /// empty timeline, so the output invariant must not reject it.
    @Test func markingEveryClipLeavesAValidTimelineWithNoFootage() throws {
        let first = try visibility(.markDeleted(clipID: "a"), clips: threeClips())
        let second = try visibility(.markDeleted(clipID: "b"), clips: first.clips)
        let third = try visibility(.markDeleted(clipID: "c"), clips: second.clips)
        #expect(third.visibleVideoClipCount == 0)
        #expect(third.timelineTotalFrames == 180)
        // Key-path form trips the macro's rethrows analysis; the plain map does not.
        #expect(third.clips.map(\.isDeleted) == [true, true, true])
    }

    /// The writer and the reader have to agree, or step 2 proved nothing about
    /// what step 3 produces.
    @Test func theIndexSeesTheHoleTheWriterMade() throws {
        let hidden = try visibility(.markDeleted(clipID: "b"), clips: threeClips())
        let index = NLETimelineIndex(clips: hidden.clips)
        #expect(index.videoClip(at: 30)?.id == "a")
        #expect(index.videoClip(at: 90) == nil)
        #expect(index.videoClip(at: 120)?.id == "c")
        #expect(index.totalFrames == 180)
        #expect(index.visibleVideoClipCount == 2)
        #expect(index.clip(id: "b")?.isDeleted == true)
    }

    @Test func theNewCommandsSurviveTheTransport() throws {
        let mark = try TaptionEditingCommandEnvelope.Command(operation: .markDeleted, clipID: "b").command()
        #expect(mark == .markDeleted(clipID: "b"))
        let restore = try TaptionEditingCommandEnvelope.Command(operation: .restore, clipID: "b").command()
        #expect(restore == .restore(clipID: "b"))
        // Round trip through the encoder, because the operation travels as a raw string.
        let data = try JSONEncoder().encode(TaptionEditingCommandEnvelope.Command(operation: .markDeleted, clipID: "b"))
        let decoded = try JSONDecoder().decode(TaptionEditingCommandEnvelope.Command.self, from: data)
        try #expect(decoded.command() == .markDeleted(clipID: "b"))
    }
}
