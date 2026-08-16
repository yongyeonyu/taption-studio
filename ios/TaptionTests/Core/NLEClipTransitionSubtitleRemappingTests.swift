import Foundation
import TaptionCoreEngine
import Testing
@testable import Taption

struct NLEClipTransitionSubtitleRemappingTests {
    @Test func transitionRipplesFollowingCueAndSplitsCrossingCueWithoutDuplicateDisplay() throws {
        let pair = NLEClipTransitionPair(leftClipID: "left", rightClipID: "right")
        let clips = [clip("left", order: 0, start: 0), clip("right", order: 1, start: 30)]
        let before = NLEClipTransitionPlanner.project(clips: clips, transitions: [])
        let after = NLEClipTransitionPlanner.project(
            clips: clips,
            transitions: [NLEClipTransition(
                leftClipID: pair.leftClipID,
                rightClipID: pair.rightClipID,
                durationFrames: 10
            )]
        )
        let crossingID = try #require(UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"))
        let crossing = SubtitleSegment(
            id: crossingID,
            index: 1,
            start: time(10),
            end: time(40),
            text: "same cue",
            speaker: "02",
            speakerLineAssignments: ["02"],
            isGap: false,
            source: "fixture"
        )
        let following = SubtitleSegment(
            index: 2,
            start: time(40),
            end: time(50),
            text: "following"
        )

        let result = NLEClipTransitionSubtitleRemapping.remap(
            [crossing, following],
            pair: pair,
            before: before,
            after: after,
            fps: 30
        )

        #expect(result.count == 3)
        #expect(result.map { frame($0.start)..<frame($0.end) } == [10..<25, 25..<30, 30..<40])
        #expect(result[0].id == crossingID)
        #expect(result[1].id != crossingID)
        #expect(result[0].text == result[1].text)
        #expect(result[0].speaker == result[1].speaker)
        #expect(result[0].speakerLineAssignments == result[1].speakerLineAssignments)
        #expect(result[0].source == result[1].source)
        #expect(result[0].end == result[1].start)
    }

    @Test func removingTransitionKeepsPreviouslySplitCueAsTwoAdjacentSegments() {
        let pair = NLEClipTransitionPair(leftClipID: "left", rightClipID: "right")
        let clips = [clip("left", order: 0, start: 0), clip("right", order: 1, start: 30)]
        let transition = NLEClipTransition(
            leftClipID: pair.leftClipID,
            rightClipID: pair.rightClipID,
            durationFrames: 10
        )
        let before = NLEClipTransitionPlanner.project(clips: clips, transitions: [transition])
        let after = NLEClipTransitionPlanner.project(clips: clips, transitions: [])
        let split = [
            SubtitleSegment(index: 1, start: time(10), end: time(25), text: "same cue"),
            SubtitleSegment(index: 2, start: time(25), end: time(30), text: "same cue")
        ]

        let result = NLEClipTransitionSubtitleRemapping.remap(
            split,
            pair: pair,
            before: before,
            after: after,
            fps: 30
        )

        #expect(result.count == 2)
        #expect(result.map { frame($0.start)..<frame($0.end) } == [10..<35, 35..<40])
        #expect(result[0].end == result[1].start)
        #expect(result[0].id == split[0].id)
        #expect(result[1].id == split[1].id)
    }

    @Test func transitionRipplePreservesSilenceSegmentIdentityWithoutSplittingIt() {
        let pair = NLEClipTransitionPair(leftClipID: "left", rightClipID: "right")
        let clips = [clip("left", order: 0, start: 0), clip("right", order: 1, start: 30)]
        let before = NLEClipTransitionPlanner.project(clips: clips, transitions: [])
        let after = NLEClipTransitionPlanner.project(
            clips: clips,
            transitions: [NLEClipTransition(
                leftClipID: pair.leftClipID,
                rightClipID: pair.rightClipID,
                durationFrames: 10
            )]
        )
        let silenceID = UUID()
        let silence = SubtitleSegment(
            id: silenceID,
            index: 1,
            start: time(10),
            end: time(40),
            text: "",
            isGap: true
        )

        let result = NLEClipTransitionSubtitleRemapping.remap(
            [silence],
            pair: pair,
            before: before,
            after: after,
            fps: 30
        )

        #expect(result.count == 1)
        #expect(result[0].id == silenceID)
        #expect(result[0].isGap)
        #expect(frame(result[0].start)..<frame(result[0].end) == 10..<30)
    }

    private func clip(_ id: String, order: Int, start: Int) -> NLETimelineClip {
        NLETimelineClip(
            id: id,
            trackID: "video",
            trackType: "video",
            trackOrder: 0,
            order: order,
            timelineStartFrame: start,
            timelineEndFrame: start + 30,
            sourceStartFrame: 0,
            sourceEndFrame: 30,
            sourceMediaFrameCount: 30,
            sourceFPS: 30,
            sourceInstanceID: id,
            isVideo: true
        )
    }

    private func time(_ frame: Int) -> Double {
        FrameClockSync.time(for: frame, fps: 30)
    }

    private func frame(_ time: Double) -> Int {
        FrameClockSync.frame(for: time, fps: 30)
    }
}
