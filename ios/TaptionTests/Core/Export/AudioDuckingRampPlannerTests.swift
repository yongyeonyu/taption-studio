import Foundation
import Testing
@testable import Taption

/// Q5 — background-music ducking. Device-free coverage of the ramp planner: where
/// the fades sit, segment merging, boundary clamping, and the −12 dB gain.
struct AudioDuckingRampPlannerTests {
    private func approx(_ a: Double, _ b: Double, tol: Double = 1e-6) -> Bool { abs(a - b) <= tol }
    private func approxF(_ a: Float, _ b: Float, tol: Float = 1e-4) -> Bool { abs(a - b) <= tol }
    private func speech(_ s: TimeInterval, _ e: TimeInterval) -> WaveformSpeechRange {
        WaveformSpeechRange(start: s, end: e)
    }

    @Test func minusTwelveDecibelsIsQuarterGain() {
        #expect(approxF(AudioDuckingRampPlanner.linearGain(decibels: -12), 0.251_188_64, tol: 1e-5))
        #expect(approxF(AudioDuckingRampPlanner.defaultDuckedGain, 0.251_188_64, tol: 1e-5))
        #expect(approxF(AudioDuckingRampPlanner.linearGain(decibels: 0), 1))
    }

    @Test func noSpeechLeavesMusicUnducked() {
        let plan = AudioDuckingRampPlanner.plan(speechRanges: [], totalDuration: 10)
        #expect(plan.ramps.isEmpty)
        #expect(plan.initialVolume == 1.0)
    }

    @Test func midTimelineSpeechDucksDownThenUp() {
        let plan = AudioDuckingRampPlanner.plan(
            speechRanges: [speech(2, 4)], totalDuration: 10, rampDuration: 0.25
        )
        #expect(plan.initialVolume == 1.0)
        #expect(plan.ramps.count == 2)
        let down = plan.ramps[0]
        #expect(approx(down.start, 1.75) && approx(down.end, 2.0))
        #expect(down.fromVolume == 1.0 && approxF(down.toVolume, AudioDuckingRampPlanner.defaultDuckedGain))
        let up = plan.ramps[1]
        #expect(approx(up.start, 4.0) && approx(up.end, 4.25))
        #expect(approxF(up.fromVolume, AudioDuckingRampPlanner.defaultDuckedGain) && up.toVolume == 1.0)
    }

    @Test func speechAtStartOpensDuckedWithoutDownRamp() {
        let plan = AudioDuckingRampPlanner.plan(
            speechRanges: [speech(0, 3)], totalDuration: 10, rampDuration: 0.25
        )
        #expect(approxF(plan.initialVolume, AudioDuckingRampPlanner.defaultDuckedGain))
        #expect(plan.ramps.count == 1)
        #expect(approx(plan.ramps[0].start, 3.0) && approx(plan.ramps[0].end, 3.25))
    }

    @Test func speechAtEndHasNoUpRamp() {
        let plan = AudioDuckingRampPlanner.plan(
            speechRanges: [speech(9, 10)], totalDuration: 10, rampDuration: 0.25
        )
        #expect(plan.ramps.count == 1)
        let down = plan.ramps[0]
        #expect(approx(down.start, 8.75) && approx(down.end, 9.0))
    }

    @Test func closeSegmentsMergeSoMusicStaysDucked() {
        // Gap 0.1 cannot fit an up + down ramp → merged into one span [2, 4].
        let plan = AudioDuckingRampPlanner.plan(
            speechRanges: [speech(2, 3), speech(3.1, 4)], totalDuration: 10, rampDuration: 0.25
        )
        #expect(plan.ramps.count == 2)
        #expect(approx(plan.ramps[0].start, 1.75) && approx(plan.ramps[0].end, 2.0))
        #expect(approx(plan.ramps[1].start, 4.0) && approx(plan.ramps[1].end, 4.25))
    }

    @Test func intermediateGapMergesInsteadOfProducingOverlappingRamps() {
        // Gap 0.4 is longer than one 0.25s ramp but cannot fit both the up and
        // down ramps. Treating these as independent would overlap [3.15, 3.25].
        let plan = AudioDuckingRampPlanner.plan(
            speechRanges: [speech(2, 3), speech(3.4, 4)], totalDuration: 10, rampDuration: 0.25
        )
        #expect(plan.ramps.count == 2)
        #expect(approx(plan.ramps[0].start, 1.75) && approx(plan.ramps[0].end, 2.0))
        #expect(approx(plan.ramps[1].start, 4.0) && approx(plan.ramps[1].end, 4.25))
    }

    @Test func farSegmentsDuckIndependently() {
        let plan = AudioDuckingRampPlanner.plan(
            speechRanges: [speech(2, 3), speech(5, 6)], totalDuration: 10, rampDuration: 0.25
        )
        #expect(plan.ramps.count == 4)
        #expect(approx(plan.ramps[0].start, 1.75)) // down before first
        #expect(approx(plan.ramps[1].start, 3.0))  // up after first
        #expect(approx(plan.ramps[2].start, 4.75)) // down before second
        #expect(approx(plan.ramps[3].start, 6.0))  // up after second
    }

    @Test func upRampStaysBeforeNextSegment() {
        // Segments 0.3 apart (> rampDuration 0.1, so not merged): the up ramp after
        // the first segment fades over end→end+ramp and never reaches the next start.
        let plan = AudioDuckingRampPlanner.plan(
            speechRanges: [speech(2, 3), speech(3.3, 4)], totalDuration: 10, rampDuration: 0.1
        )
        let up = plan.ramps[1]
        #expect(approx(up.start, 3.0))
        #expect(up.end <= 3.3 + 1e-9)
    }

    @Test func rangesBeyondDurationAreClamped() {
        let plan = AudioDuckingRampPlanner.plan(
            speechRanges: [speech(8, 20)], totalDuration: 10, rampDuration: 0.25
        )
        // Clamped to [8, 10]; ends at the clip end so no up ramp.
        #expect(plan.ramps.count == 1)
        #expect(approx(plan.ramps[0].end, 8.0))
    }
}
