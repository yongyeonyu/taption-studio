import Testing
@testable import TaptionCoreEngine

struct NLETrimClockTests {
    @Test func bothEdgesLeaveReversibleFootageAtItsOriginalPosition() throws {
        let original = [(0, 90), (90, 270), (270, 360)].enumerated().map { index, pair in
            NLETimelineClip(
                id: ["A", "B", "C"][index], trackID: "video", trackType: "video", trackOrder: 0,
                order: index, timelineStartFrame: pair.0, timelineEndFrame: pair.1,
                sourceStartFrame: pair.0, sourceEndFrame: pair.1, sourceMediaFrameCount: 360,
                sourceFPS: 30, sourceInstanceID: "sample", isVideo: true)
        }
        for edge in [NLEClipEdge.leading, .trailing] {
            func change(_ clips: [NLETimelineClip], _ direction: NLEClipAdjustmentDirection,
                        _ count: Int) throws -> [NLETimelineClip] {
                try NLESingleVideoTrackEngine.apply(
                    .trim(clipID: "B", edge: edge, direction: direction, frameDelta: count, minimumFrameCount: 1),
                    to: clips, timelineFPS: 30, retainingTrimmedFootage: true
                ).get().clips
            }
            let edited = try change(original, .shorten, 60)
            let piece = try #require(edited.first { $0.isDeleted })
            let join = edge == .leading ? 90 : 210
            #expect(NLETrimClock.isTrimID(piece.id))
            #expect(piece.timelineStartFrame == join)
            #expect(piece.sourceStartFrame == join)
            #expect(piece.sourceEndFrame == join + 60)
            #expect(edited.last?.timelineStartFrame == 270)
            let shorter = try change(edited, .shorten, 20)
            #expect(shorter.filter(\.isDeleted).map(\.id) == [piece.id])
            let partial = try change(shorter, .lengthen, 20)
            #expect(partial == edited)
            let restored = try change(partial, .lengthen, 60)
            #expect(restored == original)
        }
    }

    @Test func aJoinHasDistinctEndAndStartEdgesButNoElapsedFrames() {
        let clock = NLETrimClock(ordered: [("first", 210, 60)])
        #expect(clock.visual(210, end: true) == 210)
        #expect(clock.tick(210, total: 300) == 270)
        #expect(clock.visualPosition(209.5) == 209.5)
        #expect(clock.visualPosition(210.5) == 270.5)
        #expect((210...270).allSatisfy { clock.media($0) == 210 })
        #expect((0..<300).allSatisfy { clock.media(clock.visual($0)) == $0 })
        #expect(clock.tick(300, total: 300) == 360)
        #expect(clock.tick(301, total: 300) == nil)
    }

    @Test func adjacentAndEndTrimsDoNotInventTicksOrReverseTime() {
        let clock = NLETrimClock(ordered: [("head", 0, 2), ("a", 3, 5), ("b", 3, 1), ("tail", 6, 4)])
        #expect((0...6).compactMap { clock.tick($0, total: 6) } == [2, 3, 4, 11, 12, 13])
        #expect(clock.visual(3, end: true) == 5)
        #expect(clock.omittedCount == 12)
        #expect(!NLETrimClock.isTrimID("trimmed-existing-user-clip"))
    }
}
