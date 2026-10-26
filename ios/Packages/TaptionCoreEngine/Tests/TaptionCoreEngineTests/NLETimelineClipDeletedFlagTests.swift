import Foundation
import Testing
import TaptionCoreEngine

/// `NLETimelineClip.isDeleted` is a field nothing reads yet (FEAT-027 step 1).
/// These tests pin the two properties that make carrying it safe: existing
/// callers mean "not deleted", and every in-memory transform keeps the value
/// instead of quietly resetting it. They do not claim anything about behaviour —
/// no engine path consults the flag, and `delete` still closes the gap.
@Suite("NLETimelineClip deleted flag")
struct NLETimelineClipDeletedFlagTests {
    private static func clip(isDeleted: Bool? = nil) -> NLETimelineClip {
        NLETimelineClip(
            id: "clip-1",
            trackID: "video-1",
            trackType: "video",
            trackOrder: 0,
            order: 0,
            timelineStartFrame: 0,
            timelineEndFrame: 60,
            sourceStartFrame: 0,
            sourceEndFrame: 60,
            sourceMediaFrameCount: 900,
            sourceFPS: 30,
            sourceInstanceID: "instance-1",
            isVideo: true,
            isDeleted: isDeleted ?? false
        )
    }

    /// Every pre-existing call site omits the parameter. If the default were
    /// `true`, the whole timeline would read as deleted the moment a reader
    /// started consulting it.
    @Test func omittingTheParameterMeansNotDeleted() {
        let clip = NLETimelineClip(
            id: "clip-1",
            trackID: "video-1",
            trackType: "video",
            trackOrder: 0,
            order: 0,
            timelineStartFrame: 0,
            timelineEndFrame: 60,
            sourceStartFrame: 0,
            sourceEndFrame: 60,
            sourceMediaFrameCount: 900,
            sourceFPS: 30,
            sourceInstanceID: "instance-1",
            isVideo: true
        )
        #expect(clip.isDeleted == false)
    }

    /// `remapped` is what gap-closing and reordering call. Dropping the flag
    /// there would turn a tombstone back into footage while compacting — with
    /// nothing to notice, since no reader consults the flag yet.
    @Test func remappedCarriesTheFlagBothWays() {
        #expect(Self.clip(isDeleted: true).remapped(order: 3).isDeleted)
        #expect(Self.clip(isDeleted: true).remapped(timelineStartFrame: 90, timelineEndFrame: 150).isDeleted)
        #expect(Self.clip(isDeleted: false).remapped(order: 3).isDeleted == false)
    }

    @Test func remappedKeepsEveryOtherFieldIntact() {
        let original = Self.clip(isDeleted: true)
        let moved = original.remapped(timelineStartFrame: 90, timelineEndFrame: 150)
        #expect(moved.id == original.id)
        #expect(moved.trackID == original.trackID)
        #expect(moved.sourceStartFrame == original.sourceStartFrame)
        #expect(moved.sourceEndFrame == original.sourceEndFrame)
        #expect(moved.sourceMediaFrameCount == original.sourceMediaFrameCount)
        #expect(moved.sourceInstanceID == original.sourceInstanceID)
        #expect(moved.timelineStartFrame == 90)
        #expect(moved.timelineFrameCount == 60)
    }

    /// A tombstone is not interchangeable with the footage it replaces, even
    /// though both occupy the same frames. Equality and hashing have to say so,
    /// or a set or diff keyed by clip would merge the two.
    @Test func equalityAndHashingDistinguishATombstone() {
        #expect(Self.clip(isDeleted: true) != Self.clip(isDeleted: false))
        #expect(Self.clip(isDeleted: true) == Self.clip(isDeleted: true))
        #expect(Set([Self.clip(isDeleted: true), Self.clip(isDeleted: false)]).count == 2)
        // Same frames, different flag: the frames alone do not decide identity.
        let tombstone = Self.clip(isDeleted: true)
        let footage = Self.clip(isDeleted: false)
        #expect(tombstone.timelineStartFrame == footage.timelineStartFrame)
        #expect(tombstone.timelineEndFrame == footage.timelineEndFrame)
    }
}
