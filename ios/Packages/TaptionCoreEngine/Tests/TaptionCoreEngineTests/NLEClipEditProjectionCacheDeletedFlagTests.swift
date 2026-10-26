import Foundation
import Testing
@testable import TaptionCoreEngine

/// FEAT-027 step 2: the projection cache is a persisted archive, so it is the
/// one place where adding `isDeleted` could silently undo the flag *or* resurrect
/// it for every clip in an old project. Both directions are pinned here.
@Suite("NLEClipEditProjectionCache deleted flag")
struct NLEClipEditProjectionCacheDeletedFlagTests {
    private func clip(_ id: String, _ start: Int, deleted: Bool) -> NLETimelineClip {
        NLETimelineClip(
            id: id,
            trackID: "video",
            trackType: "video",
            trackOrder: 0,
            order: start,
            timelineStartFrame: start,
            timelineEndFrame: start + 10,
            sourceStartFrame: 0,
            sourceEndFrame: 10,
            sourceMediaFrameCount: 10,
            sourceFPS: 30,
            sourceInstanceID: id,
            isVideo: true,
            isDeleted: deleted
        )
    }

    private func cache(_ clips: [NLETimelineClip]) throws -> NLEClipEditProjectionCache {
        try #require(NLEClipEditProjectionCache(
            clips: clips,
            subtitles: [],
            transitions: [],
            transitionDetails: [],
            timelineFPS: 30
        ))
    }

    /// Removes every `isDeleted` key, anywhere in the tree, and returns how many
    /// it removed. Written generically so it does not depend on the archive's
    /// outer shape, and so a zero count is a visible failure rather than a test
    /// that silently proves nothing.
    @discardableResult
    private func stripIsDeleted(_ node: inout Any) -> Int {
        if var dictionary = node as? [String: Any] {
            var removed = 0
            if dictionary.removeValue(forKey: "isDeleted") != nil { removed += 1 }
            for key in dictionary.keys {
                var child = dictionary[key] as Any
                removed += stripIsDeleted(&child)
                dictionary[key] = child
            }
            node = dictionary
            return removed
        }
        if var array = node as? [Any] {
            var removed = 0
            for index in array.indices {
                var child = array[index]
                removed += stripIsDeleted(&child)
                array[index] = child
            }
            node = array
            return removed
        }
        return 0
    }

    @Test func aTombstoneSurvivesTheArchiveRoundTrip() throws {
        let source = try cache([clip("a", 0, deleted: false), clip("b", 10, deleted: true)])
        let data = try JSONEncoder().encode(source)
        let restored = try JSONDecoder().decode(NLEClipEditProjectionCache.self, from: data)
        #expect(restored == source)

        // Equality alone would pass if both sides dropped the flag, so read it
        // back out of a materialized projection.
        let materialized = try restored.materialize(orderedClipIDs: ["a", "b"]).get()
        #expect(materialized.clips.map(\.isDeleted) == [false, true])
    }

    /// An archive written before engine 01.30.00 has no such key, and every clip
    /// in it was footage. Decoding a missing key as `true` would turn a whole
    /// old project into tombstones — the failure direction matters more than the
    /// field itself.
    @Test func anArchiveWrittenBeforeTheFlagDecodesAsFootage() throws {
        let source = try cache([clip("a", 0, deleted: true)])
        let data = try JSONEncoder().encode(source)
        var object = try JSONSerialization.jsonObject(with: data)
        #expect(stripIsDeleted(&object) == 1, "the encoded archive must contain the key this test removes")
        let legacy = try JSONSerialization.data(withJSONObject: object)

        let restored = try JSONDecoder().decode(NLEClipEditProjectionCache.self, from: legacy)
        let materialized = try restored.materialize(orderedClipIDs: ["a"]).get()
        #expect(materialized.clips.map(\.isDeleted) == [false])
    }

    /// A clip that is not a tombstone must not gain the key's absence as meaning.
    @Test func aFootageClipStaysFootageAcrossBothForms() throws {
        let source = try cache([clip("a", 0, deleted: false)])
        let data = try JSONEncoder().encode(source)
        let restored = try JSONDecoder().decode(NLEClipEditProjectionCache.self, from: data)
        #expect(try restored.materialize(orderedClipIDs: ["a"]).get().clips.map(\.isDeleted) == [false])
    }
}
