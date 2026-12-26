import Testing
@testable import TaptionCoreEngine

@Suite("Subtitle cue frame schedule")
struct SubtitleCueFrameScheduleTests {
    @Test func adjacentCuesOwnExactHalfOpenFramesAtCommonRates() throws {
        for fps in [23.976, 24, 29.97, 30, 59.94, 60] {
            let boundary = FrameTimeQuantizer.time(for: 48, fps: fps)
            let nextBoundary = FrameTimeQuantizer.time(for: 49, fps: fps)
            let first = try #require(SubtitleCueFrameSchedule.interval(
                startSeconds: FrameTimeQuantizer.time(for: 47, fps: fps),
                endSeconds: boundary,
                fps: fps
            ))
            let second = try #require(SubtitleCueFrameSchedule.interval(
                startSeconds: boundary,
                endSeconds: nextBoundary,
                fps: fps
            ))

            #expect(first == .init(startFrame: 47, endFrameExclusive: 48))
            #expect(first.contains(47))
            #expect(!first.contains(48))
            #expect(second == .init(startFrame: 48, endFrameExclusive: 49))
        }
    }

    @Test func negativeStartsClampAndCuesEndingBeforeZeroAreOmitted() {
        #expect(SubtitleCueFrameSchedule.interval(
            startSeconds: -1,
            endSeconds: -0.1,
            fps: 30
        ) == nil)
        #expect(SubtitleCueFrameSchedule.interval(
            startSeconds: -0.5,
            endSeconds: 0.5,
            fps: 30
        ) == .init(startFrame: 0, endFrameExclusive: 15))
    }

    @Test func everyPositiveCueOwnsAtLeastOneFrame() throws {
        let interval = try #require(SubtitleCueFrameSchedule.interval(
            startSeconds: 0.2,
            endSeconds: 0.200_001,
            fps: 30
        ))
        #expect(interval.frameCount >= 1)
    }

    @Test func unrepresentableCueFramesAreOmitted() {
        #expect(SubtitleCueFrameSchedule.interval(
            startSeconds: Double(Int.max),
            endSeconds: Double(Int.max),
            fps: 30
        ) == nil)
        #expect(SubtitleCueFrameSchedule.interval(
            startSeconds: 0,
            endSeconds: .greatestFiniteMagnitude,
            fps: 60
        ) == nil)
    }
}
