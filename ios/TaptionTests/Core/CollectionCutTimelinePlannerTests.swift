import CoreMedia
import Foundation
import Testing
@testable import Taption

struct CollectionCutTimelinePlannerTests {
    typealias Planner = CollectionCutTimelinePlanner

    @Test func mixedNativeRatesAccumulateExactCMTimeBoundaries() throws {
        let ntscID = UUID()
        let thirtyID = UUID()
        let twentyFiveID = UUID()
        let plan = try Planner.plan(children: [
            .init(id: ntscID, clips: [clip("ntsc", timeline: 0..<30, source: 90..<120,
                                          timelineFPS: 30_000.0 / 1_001.0,
                                          sourceFPS: 30_000.0 / 1_001.0)],
                  timelineFPS: 30_000.0 / 1_001.0),
            .init(id: thirtyID, clips: [clip("thirty", timeline: 0..<30, source: 300..<330,
                                            timelineFPS: 30, sourceFPS: 30)],
                  timelineFPS: 30),
            .init(id: twentyFiveID, clips: [clip("twenty-five", timeline: 0..<25, source: 50..<75,
                                                timelineFPS: 25, sourceFPS: 25)],
                  timelineFPS: 25)
        ])

        #expect(plan.clips.map(\.childID) == [ntscID, thirtyID, twentyFiveID])
        #expect(CMTimeCompare(plan.clips[0].sourceRange.start, CMTime(value: 90_090, timescale: 30_000)) == 0)
        #expect(CMTimeCompare(plan.clips[0].outputRange.start, .zero) == 0)
        #expect(CMTimeCompare(plan.clips[0].outputRange.end, CMTime(value: 1_001, timescale: 1_000)) == 0)
        #expect(CMTimeCompare(plan.clips[1].outputRange.start, CMTime(value: 1_001, timescale: 1_000)) == 0)
        #expect(CMTimeCompare(plan.clips[1].outputRange.end, CMTime(value: 2_001, timescale: 1_000)) == 0)
        #expect(CMTimeCompare(plan.clips[2].outputRange.start, CMTime(value: 2_001, timescale: 1_000)) == 0)
        #expect(CMTimeCompare(plan.clips[2].outputRange.end, CMTime(value: 3_001, timescale: 1_000)) == 0)
        #expect(CMTimeCompare(plan.duration, CMTime(value: 3_001, timescale: 1_000)) == 0)
    }

    @Test func exactNativeOffsetDiffersFromRoundingToThirtyFPS() throws {
        let plan = try Planner.plan(children: [
            .init(id: UUID(), clips: [clip("ntsc", timeline: 0..<30, source: 0..<30,
                                          timelineFPS: 30_000.0 / 1_001.0,
                                          sourceFPS: 30_000.0 / 1_001.0)],
                  timelineFPS: 30_000.0 / 1_001.0)
        ])
        let roundedThirtyFPSBoundary = CMTime(value: 30, timescale: 30)

        #expect(CMTimeCompare(plan.duration, CMTime(value: 1_001, timescale: 1_000)) == 0)
        #expect(CMTimeCompare(plan.duration, roundedThirtyFPSBoundary) != 0)
    }

    @Test func offsetsAccumulateAcrossMultipleClipsWithinAChild() throws {
        let childID = UUID()
        let plan = try Planner.plan(children: [
            .init(id: childID, clips: [
                clip("first", timeline: 0..<12, source: 100..<112,
                     timelineFPS: 24, sourceFPS: 24),
                clip("second", timeline: 12..<24, source: 300..<312,
                     timelineFPS: 24, sourceFPS: 24)
            ], timelineFPS: 24)
        ])

        #expect(plan.clips.map(\.clipID) == ["first", "second"])
        #expect(CMTimeCompare(plan.clips[1].outputRange.start, CMTime(value: 1, timescale: 2)) == 0)
        #expect(CMTimeCompare(plan.duration, CMTime(value: 1, timescale: 1)) == 0)
    }

    @Test func rejectsChildGapAndRetime() {
        let gapChild = Planner.ChildInput(id: UUID(), clips: [
            clip("first", timeline: 0..<24, source: 0..<24, timelineFPS: 24, sourceFPS: 24),
            clip("gap", timeline: 25..<49, source: 24..<48, timelineFPS: 24, sourceFPS: 24)
        ], timelineFPS: 24)
        let retimedChild = Planner.ChildInput(id: UUID(), clips: [
            clip("retimed", timeline: 0..<24, source: 0..<30, timelineFPS: 24, sourceFPS: 36)
        ], timelineFPS: 24)
        let negativeSourceChild = Planner.ChildInput(id: UUID(), clips: [
            clip("negative-source", timeline: 0..<24, source: -1..<23,
                 timelineFPS: 24, sourceFPS: 24)
        ], timelineFPS: 24)

        #expect(throws: Planner.Rejection.invalidChildTimeline(gapChild.id)) {
            try Planner.plan(children: [gapChild])
        }
        #expect(throws: Planner.Rejection.invalidChildTimeline(retimedChild.id)) {
            try Planner.plan(children: [retimedChild])
        }
        #expect(throws: Planner.Rejection.invalidChildTimeline(negativeSourceChild.id)) {
            try Planner.plan(children: [negativeSourceChild])
        }
    }

    @Test func rejectsDuplicateChildIDsAndDuplicateClipIDs() {
        let childID = UUID()
        let first = Planner.ChildInput(id: childID,
            clips: [clip("same", timeline: 0..<24, source: 0..<24, timelineFPS: 24, sourceFPS: 24)],
            timelineFPS: 24)
        let duplicateChild = Planner.ChildInput(id: childID,
            clips: [clip("other", timeline: 0..<24, source: 0..<24, timelineFPS: 24, sourceFPS: 24)],
            timelineFPS: 24)

        #expect(throws: Planner.Rejection.duplicateChildID(childID)) {
            try Planner.plan(children: [first, duplicateChild])
        }

        let duplicateClipChild = Planner.ChildInput(id: UUID(), clips: [
            clip("same", timeline: 0..<24, source: 0..<24, timelineFPS: 24, sourceFPS: 24),
            clip("same", timeline: 24..<48, source: 24..<48, timelineFPS: 24, sourceFPS: 24)
        ], timelineFPS: 24)
        #expect(throws: Planner.Rejection.duplicateClipID(childID: duplicateClipChild.id, clipID: "same")) {
            try Planner.plan(children: [duplicateClipChild])
        }
    }

    @Test func rejectsOverflowingExactDurationAccumulation() {
        let hugeClip = { (id: String) in
            clip(id, timeline: 0..<Int.max, source: 0..<Int.max,
                 timelineFPS: 1, sourceFPS: 1)
        }
        let first = Planner.ChildInput(id: UUID(), clips: [hugeClip("first")], timelineFPS: 1)
        let second = Planner.ChildInput(id: UUID(), clips: [hugeClip("second")], timelineFPS: 1)

        #expect(throws: Planner.Rejection.timeOverflow) {
            try Planner.plan(children: [first, second])
        }
    }

    private func clip(
        _ id: String,
        timeline: Range<Int>,
        source: Range<Int>,
        timelineFPS: Double,
        sourceFPS: Double
    ) -> AISSProjectMappedClip {
        AISSProjectMappedClip(
            id: id,
            order: timeline.lowerBound,
            kind: .video,
            sourceURL: URL(fileURLWithPath: "/collection/\(id).mov"),
            displayName: "\(id).mov",
            timelineStartFrame: timeline.lowerBound,
            timelineEndFrame: timeline.upperBound,
            timelineStart: Double(timeline.lowerBound) / timelineFPS,
            timelineEnd: Double(timeline.upperBound) / timelineFPS,
            sourceFrameCount: source.count,
            sourceDuration: Double(source.count) / sourceFPS,
            sourceStartFrame: source.lowerBound,
            sourceEndFrame: source.upperBound,
            sourceStart: Double(source.lowerBound) / sourceFPS,
            sourceEnd: Double(source.upperBound) / sourceFPS,
            sourceMediaFrameCount: source.upperBound,
            sourceMediaDuration: Double(source.upperBound) / sourceFPS,
            fps: sourceFPS,
            sourceSize: nil,
            sourceInstanceID: id
        )
    }
}
