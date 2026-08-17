import Foundation
import TaptionCoreEngine
import Testing
@testable import Taption

struct NLEClipTransitionSubtitleRemappingTests {
    @Test func transitionPreservesCueCountIdentityMetadataAndDuration() throws {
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

        #expect(result.count == 2)
        #expect(result.map { frame($0.start)..<frame($0.end) } == [0..<30, 30..<40])
        #expect(result[0].id == crossingID)
        #expect(result[1].id == following.id)
        #expect(result[0].index == crossing.index)
        #expect(result[1].index == following.index)
        #expect(result[0].text == crossing.text)
        #expect(result[0].speaker == crossing.speaker)
        #expect(result[0].speakerLineAssignments == crossing.speakerLineAssignments)
        #expect(result[0].source == crossing.source)
        #expect(frame(result[0].end) - frame(result[0].start) == 30)
        #expect(frame(result[1].end) - frame(result[1].start) == 10)
    }

    @Test func applyingThenRemovingTransitionRestoresExactSubtitles() {
        let pair = NLEClipTransitionPair(leftClipID: "left", rightClipID: "right")
        let clips = [clip("left", order: 0, start: 0), clip("right", order: 1, start: 30)]
        let transition = NLEClipTransition(
            leftClipID: pair.leftClipID,
            rightClipID: pair.rightClipID,
            durationFrames: 10
        )
        let withoutTransition = NLEClipTransitionPlanner.project(clips: clips, transitions: [])
        let withTransition = NLEClipTransitionPlanner.project(clips: clips, transitions: [transition])
        let original = [
            SubtitleSegment(index: 4, start: time(10), end: time(40), text: "same cue"),
            SubtitleSegment(index: 8, start: time(40), end: time(50), text: "following")
        ]

        let applied = NLEClipTransitionSubtitleRemapping.remap(
            original,
            pair: pair,
            before: withoutTransition,
            after: withTransition,
            fps: 30
        )
        let restored = NLEClipTransitionSubtitleRemapping.remap(
            applied,
            pair: pair,
            before: withTransition,
            after: withoutTransition,
            fps: 30
        )

        #expect(restored == original)
        #expect(restored.map(\.id) == original.map(\.id))
        #expect(restored.map(\.index) == [4, 8])
    }

    @Test func initialAdjustmentRestoresExactSubtitlesAfterDurationChanges() throws {
        let pair = NLEClipTransitionPair(leftClipID: "left", rightClipID: "right")
        let clips = [clip("left", order: 0, start: 0), clip("right", order: 1, start: 30)]
        let withoutTransition = NLEClipTransitionPlanner.project(clips: clips, transitions: [])
        let initialTransition = NLEClipTransition(
            leftClipID: pair.leftClipID,
            rightClipID: pair.rightClipID,
            durationFrames: 10
        )
        let initialProjection = NLEClipTransitionPlanner.project(
            clips: clips,
            transitions: [initialTransition]
        )
        let resizedProjection = NLEClipTransitionPlanner.project(
            clips: clips,
            transitions: [initialTransition.replacing(durationFrames: 18)]
        )
        let original = [
            SubtitleSegment(index: 1, start: time(10), end: time(40), text: "crossing"),
            SubtitleSegment(index: 2, start: time(40), end: time(50), text: "following")
        ]
        let applied = NLEClipTransitionSubtitleRemapping.remap(
            original,
            pair: pair,
            before: withoutTransition,
            after: initialProjection,
            fps: 30
        )
        let adjustment = try #require(
            NLEClipTransitionSubtitleRemapping.adjustment(
                from: original,
                to: applied,
                pair: pair,
                before: withoutTransition,
                after: initialProjection,
                fps: 30
            )
        )

        #expect(resizedProjection.totalFrames == 42)
        #expect(adjustment.appliedShiftFrames == -10)
        let restored = NLEClipTransitionSubtitleRemapping.restoring(
            applied,
            adjustment: adjustment,
            fps: 30
        )
        #expect(restored == original)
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
        #expect(frame(result[0].start)..<frame(result[0].end) == 0..<30)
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
