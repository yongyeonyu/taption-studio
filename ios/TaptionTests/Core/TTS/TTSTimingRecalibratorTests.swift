import Foundation
import Testing
@testable import Taption

struct TTSTimingRecalibratorTests {
    private func seg(_ index: Int, _ start: Double, _ end: Double, _ text: String = "x", gap: Bool = false) -> SubtitleSegment {
        SubtitleSegment(index: index, start: start, end: end, text: text, isGap: gap)
    }

    @Test func rippleLaysRowsBackToBackPreservingGaps() {
        let a = seg(1, 0, 1)
        let b = seg(2, 1.5, 2.0) // 0.5s gap before b
        let measured: [UUID: TimeInterval] = [a.id: 2.0, b.id: 1.0]
        let out = TTSTimingRecalibrator.recalibrate(segments: [a, b], measuredDurations: measured, mode: .ripple)
        #expect(out[0].start == 0 && out[0].end == 2.0)      // a takes 2.0s
        #expect(out[1].start == 2.5 && out[1].end == 3.5)    // 0.5s gap preserved, b takes 1.0s
    }

    @Test func anchorKeepsStartsAndClampsToNextRow() {
        let a = seg(1, 0, 1)
        let b = seg(2, 2, 3)
        // a measured longer (1.5s) fits before b's start; b measured 0.5s.
        let out = TTSTimingRecalibrator.recalibrate(
            segments: [a, b], measuredDurations: [a.id: 1.5, b.id: 0.5], mode: .anchorStarts
        )
        #expect(out[0].start == 0 && out[0].end == 1.5)
        #expect(out[1].start == 2 && out[1].end == 2.5)
    }

    @Test func anchorClampsOverlongRowToNextStart() {
        let a = seg(1, 0, 1)
        let b = seg(2, 2, 3)
        // a measured 5.0s would overrun b's start (2.0) → clamped.
        let out = TTSTimingRecalibrator.recalibrate(
            segments: [a, b], measuredDurations: [a.id: 5.0], mode: .anchorStarts
        )
        #expect(out[0].end == 2.0) // clamped to b.start
    }

    @Test func rowsWithoutMeasurementKeepOriginalDuration() {
        let a = seg(1, 0, 1)
        let b = seg(2, 1, 3) // 2.0s, no measurement
        let out = TTSTimingRecalibrator.recalibrate(
            segments: [a, b], measuredDurations: [a.id: 0.5], mode: .ripple
        )
        #expect(out[0].end == 0.5)
        #expect(out[1].end - out[1].start == 2.0) // original duration retained
    }

    @Test func preservesTextSpeakerAndGapFlag() {
        let a = SubtitleSegment(index: 1, start: 0, end: 1, text: "hi", speaker: "2")
        let out = TTSTimingRecalibrator.recalibrate(segments: [a], measuredDurations: [a.id: 3.0], mode: .anchorStarts)
        #expect(out[0].text == "hi")
        #expect(out[0].speaker == "2")
        #expect(out[0].end == 3.0)
    }

    @Test func emptyInputReturnsEmpty() {
        #expect(TTSTimingRecalibrator.recalibrate(segments: [], measuredDurations: [:], mode: .ripple).isEmpty)
    }
}
