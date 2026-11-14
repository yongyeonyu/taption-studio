import CoreGraphics
import Foundation
import Testing
@testable import Taption

struct VideoClipAnalysisTimelineProjectionTests {
    private let started = [
        piece("a", source: 0..<120, timeline: 0..<120),
        piece("b", source: 0..<60, timeline: 120..<180)
    ]

    @Test func aTimelineThatWasOnlySplitKeepsEveryAnalysisFrameWhereItWas() {
        let projection = VideoClipAnalysisTimelineProjection(clips: started, timelineFPS: 30)
        let split = [
            piece("a", source: 0..<30, timeline: 0..<30),
            piece("a", source: 30..<89, timeline: 30..<89),
            piece("a", source: 89..<120, timeline: 89..<120),
            piece("b", source: 0..<60, timeline: 120..<180)
        ]
        for frame in [1, 30, 89, 100, 120, 150, 179] {
            #expect(projection.timelineFrame(forAnalysisFrame: frame, in: split) == frame)
        }
        #expect(!projection.isStale(in: split))
    }

    @Test func aTrimMovesLaterCutsWithTheirFootageAndDropsTheTrimmedOnes() {
        let projection = VideoClipAnalysisTimelineProjection(clips: started, timelineFPS: 30)
        let trimmed = [
            piece("a", source: 0..<79, timeline: 0..<79),
            piece("a", source: 89..<120, timeline: 79..<110),
            piece("b", source: 0..<60, timeline: 110..<170)
        ]
        #expect(projection.timelineFrame(forAnalysisFrame: 40, in: trimmed) == 40)
        #expect(projection.timelineFrame(forAnalysisFrame: 100, in: trimmed) == 90)
        #expect(projection.timelineFrame(forAnalysisFrame: 150, in: trimmed) == 140)
        #expect(projection.timelineFrame(forAnalysisFrame: 85, in: trimmed) == nil)
    }

    @Test func aReorderSendsEachCutToWhereItsFootageWent() {
        let projection = VideoClipAnalysisTimelineProjection(clips: started, timelineFPS: 30)
        let reordered = [
            piece("a", source: 89..<120, timeline: 0..<31),
            piece("a", source: 0..<89, timeline: 31..<120),
            piece("b", source: 0..<60, timeline: 120..<180)
        ]
        #expect(projection.timelineFrame(forAnalysisFrame: 60, in: reordered) == 91)
        #expect(projection.timelineFrame(forAnalysisFrame: 100, in: reordered) == 11)
        #expect(projection.timelineFrame(forAnalysisFrame: 150, in: reordered) == 150)
    }

    @Test func aSourceAtAnotherFrameRateIsFoundThroughItsOwnClock() {
        let projection = VideoClipAnalysisTimelineProjection(
            clips: [piece("a", source: 0..<240, timeline: 0..<120, fps: 60)], timelineFPS: 30
        )
        let trimmed = [piece("a", source: 60..<240, timeline: 0..<90, fps: 60)]
        #expect(projection.timelineFrame(forAnalysisFrame: 50, in: trimmed) == 20)
        #expect(projection.timelineFrame(forAnalysisFrame: 10, in: trimmed) == nil)
    }

    @Test func theRunIsStaleOnlyWhenNoneOfItsFootageIsLeft() {
        let projection = VideoClipAnalysisTimelineProjection(clips: started, timelineFPS: 30)
        #expect(!projection.isStale(in: [piece("b", source: 0..<60, timeline: 0..<60)]))
        #expect(projection.isStale(in: [piece("c", source: 0..<60, timeline: 0..<60)]))
        #expect(projection.isStale(in: []))
    }
}

private func piece(
    _ instance: String, source: Range<Int>, timeline: Range<Int>, fps: Double = 30
) -> AISSProjectMappedClip {
    AISSProjectMappedClip(
        id: "\(instance)-\(source.lowerBound)-\(timeline.lowerBound)",
        order: 0,
        kind: .video,
        sourceURL: URL(fileURLWithPath: "/tmp/\(instance).mov"),
        displayName: "\(instance).mov",
        timelineStartFrame: timeline.lowerBound,
        timelineEndFrame: timeline.upperBound,
        timelineStart: FrameClockSync.time(for: timeline.lowerBound, fps: 30),
        timelineEnd: FrameClockSync.time(for: timeline.upperBound, fps: 30),
        sourceFrameCount: source.count,
        sourceDuration: FrameClockSync.time(for: source.count, fps: fps),
        sourceStartFrame: source.lowerBound,
        sourceEndFrame: source.upperBound,
        sourceMediaFrameCount: 240,
        fps: fps,
        sourceSize: CGSize(width: 1920, height: 1080),
        sourceInstanceID: instance
    )
}
