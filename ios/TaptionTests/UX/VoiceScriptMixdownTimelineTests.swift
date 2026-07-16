import Foundation
import Testing
@testable import Taption

struct VoiceScriptMixdownTimelineTests {
    private typealias Clip = VoiceScriptMixdownTimeline.Clip

    @Test func backToBackClipsHaveNoSilence() {
        let placements = VoiceScriptMixdownTimeline.plan(clips: [
            Clip(startSeconds: 0, durationSeconds: 1),
            Clip(startSeconds: 1, durationSeconds: 1)
        ])
        #expect(placements.map(\.startSeconds) == [0, 1])
        #expect(placements.map(\.precedingSilenceSeconds) == [0, 0])
        #expect(VoiceScriptMixdownTimeline.totalDurationSeconds(of: placements) == 2)
    }

    @Test func gapBetweenClipsBecomesSilence() {
        // Clip 2 starts at 5s but clip 1 ends at 1s → 4s of silence precedes it.
        let placements = VoiceScriptMixdownTimeline.plan(clips: [
            Clip(startSeconds: 0, durationSeconds: 1),
            Clip(startSeconds: 5, durationSeconds: 1)
        ])
        #expect(placements[0].precedingSilenceSeconds == 0)
        #expect(placements[1].startSeconds == 5)
        #expect(placements[1].precedingSilenceSeconds == 4)
        #expect(VoiceScriptMixdownTimeline.totalDurationSeconds(of: placements) == 6)
    }

    @Test func leadingSilenceBeforeFirstClip() {
        let placements = VoiceScriptMixdownTimeline.plan(clips: [
            Clip(startSeconds: 3, durationSeconds: 2)
        ])
        #expect(placements.count == 1)
        #expect(placements[0].startSeconds == 3)
        #expect(placements[0].precedingSilenceSeconds == 3)
        #expect(VoiceScriptMixdownTimeline.totalDurationSeconds(of: placements) == 5)
    }

    @Test func overlappingClipIsPushedToCursorWithoutSilence() {
        // Clip 2's start (0.5) falls inside clip 1 (ends at 1.0) → delayed to
        // 1.0, no destructive overlap, no silence.
        let placements = VoiceScriptMixdownTimeline.plan(clips: [
            Clip(startSeconds: 0, durationSeconds: 1),
            Clip(startSeconds: 0.5, durationSeconds: 1)
        ])
        #expect(placements[1].startSeconds == 1.0)
        #expect(placements[1].precedingSilenceSeconds == 0)
        #expect(VoiceScriptMixdownTimeline.totalDurationSeconds(of: placements) == 2.0)
    }

    @Test func placementsAreOneToOneWithInput() {
        let clips = [
            Clip(startSeconds: 0, durationSeconds: 1),
            Clip(startSeconds: 2, durationSeconds: 1),
            Clip(startSeconds: 10, durationSeconds: 1)
        ]
        let placements = VoiceScriptMixdownTimeline.plan(clips: clips)
        #expect(placements.count == clips.count)
        #expect(placements.map(\.durationSeconds) == clips.map(\.durationSeconds))
    }

    @Test func emptyInputYieldsEmptyPlan() {
        let placements = VoiceScriptMixdownTimeline.plan(clips: [])
        #expect(placements.isEmpty)
        #expect(VoiceScriptMixdownTimeline.totalDurationSeconds(of: placements) == 0)
    }
}
