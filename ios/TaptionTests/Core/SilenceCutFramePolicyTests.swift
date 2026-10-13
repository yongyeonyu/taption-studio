import XCTest
@testable import Taption

final class SilenceCutFramePolicyTests: XCTestCase {
    func testLeadingMiddleAndTrailingSilenceUseGuardAndMinimum() {
        let ranges = SilenceCutFramePolicy.removableRanges(
            speechRanges: [
                WaveformSpeechRange(start: 1, end: 2),
                WaveformSpeechRange(start: 3, end: 4)
            ],
            totalFrames: 300,
            fps: 30
        )
        XCTAssertEqual(ranges, [0..<24, 66..<84, 126..<300])
        XCTAssertEqual(
            SilenceCutFramePolicy.boundaryFrames(for: ranges, totalFrames: 300),
            [24, 66, 84, 126]
        )
    }

    func testShortGapAndSpeechFreeInputDoNotDeleteMedia() {
        XCTAssertEqual(SilenceCutFramePolicy.removableRanges(
            speechRanges: [
                WaveformSpeechRange(start: 0, end: 1),
                WaveformSpeechRange(start: 1.4, end: 2.0)
            ], totalFrames: 60, fps: 30
        ), [])
        XCTAssertEqual(SilenceCutFramePolicy.removableRanges(
            speechRanges: [
                WaveformSpeechRange(start: 0, end: 1),
                WaveformSpeechRange(start: 1.6, end: 2.0)
            ], totalFrames: 60, fps: 30
        ), [36..<42])
        XCTAssertEqual(SilenceCutFramePolicy.removableRanges(
            speechRanges: [], totalFrames: 600, fps: 30
        ), [])
    }

    func testOutOfMediaSpeechRangeRefusesAutomaticDeletion() {
        let valid = WaveformSpeechRange(start: 1, end: 2)
        let outside = WaveformSpeechRange(start: 12, end: 13)
        XCTAssertEqual(SilenceCutFramePolicy.removableRanges(
            speechRanges: [valid, outside], totalFrames: 300, fps: 30
        ), [])
        XCTAssertEqual(SilenceCutFramePolicy.removableRanges(
            speechRanges: [valid, WaveformSpeechRange(start: -2, end: -1)],
            totalFrames: 300, fps: 30
        ), [])
    }

    func testSelectedMinimumAndSpeechMarginChangeExactRemovableFrames() {
        let speech = [
            WaveformSpeechRange(start: 1, end: 2),
            WaveformSpeechRange(start: 3, end: 4)
        ]
        XCTAssertEqual(SilenceCutFramePolicy.removableRanges(
            speechRanges: speech, totalFrames: 180, fps: 30,
            minimumSilenceSeconds: 1.2, speechGuardSeconds: 0.1
        ), [123..<180])
        XCTAssertEqual(SilenceCutFramePolicy.removableRanges(
            speechRanges: speech, totalFrames: 180, fps: 30,
            minimumSilenceSeconds: 0.5, speechGuardSeconds: 0.5
        ), [0..<15, 135..<180])
        XCTAssertEqual(SilenceCutFramePolicy.normalizedMinimumSilenceSeconds(.infinity), 0.5)
        XCTAssertEqual(SilenceCutFramePolicy.normalizedMinimumSilenceSeconds(5), 3.0)
        XCTAssertEqual(SilenceCutFramePolicy.normalizedSpeechGuardSeconds(-1), 0.1)
        XCTAssertEqual(SilenceCutFramePolicy.normalizedSpeechGuardSeconds(0.26), 0.3)
    }
}
