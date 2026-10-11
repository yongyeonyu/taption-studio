import Testing
@testable import Taption

struct VideoCutAnalysisInspectionPolicyTests {
    private func plan(
        _ ranges: [WaveformSpeechRange] = [.init(start: 10, end: 50)],
        precision: Int = 5, ready: Bool = true, fps: Double = 30, frames: Int = 1800
    ) -> VideoCutAnalysisInspectionPlan {
        VideoCutAnalysisInspectionPolicy.plan(
            totalFrames: frames, fps: fps, precisionStep: precision,
            speechRanges: ranges, hasCompletedVAD: ready
        )
    }

    @Test func onlyLowerPrecisionSkipsSpeechInteriors() {
        for level in [-10, 0, 5] {
            let result = plan(precision: level)
            #expect(result.ranges == [0..<331, 1470..<1800])
            #expect(result.inspectedFrameCount == 661)
            #expect(result.skippedFrameCount == 1139)
        }
        for level in [6, 10] { #expect(plan(precision: level).ranges == [0..<1800]) }
    }

    @Test func exactOneSecondEdgesAndAllSilenceRemainInspectable() {
        let result = plan()
        for frame in [0, 270, 300, 330, 1470, 1500, 1530, 1799] {
            #expect(result.contains(frame))
        }
        for frame in [331, 900, 1469] { #expect(!result.contains(frame)) }
        #expect(!result.contains(-1))
        #expect(!result.contains(1800))
    }

    @Test func invalidMissingOrUnfinishedVADRetainsFullInspection() {
        #expect(plan(ready: false).skippedFrameCount == 0)
        #expect(plan([]).skippedFrameCount == 0)
        for range in [WaveformSpeechRange(start: -1, end: 50),
                      .init(start: 0, end: .infinity), .init(start: 0, end: 100),
                      .init(start: 10, end: 10)] {
            #expect(plan([.init(start: 10, end: 50), range]).skippedFrameCount == 0)
        }
        #expect(plan(fps: .nan).skippedFrameCount == 0)
    }

    @Test func shortSpeechAndEveryOverlappingVADEdgeArePreserved() {
        #expect(plan([.init(start: 10, end: 12)]).skippedFrameCount == 0)
        let result = plan([.init(start: 10, end: 40), .init(start: 20, end: 50)])
        for second in [9, 10, 11, 19, 20, 21, 39, 40, 41, 49, 50, 51] {
            #expect(result.contains(second * 30))
        }
        #expect(!result.contains(15 * 30))
        #expect(!result.contains(30 * 30))
    }

    @Test func fractionalFPSKeepsEveryFrameWithinEachEdgeMargin() {
        let fps = 60_000.0 / 1_001
        let speech = WaveformSpeechRange(start: 3.13, end: 29.81)
        let result = plan([speech], fps: fps, frames: 2048)
        for frame in 0..<2048 {
            let time = Double(frame) / fps
            let expected = time <= speech.start + 1 || time >= speech.end - 1
            #expect(result.contains(frame) == expected)
        }
    }

    @Test func selectedWindowsKeepOriginalClockBoundsAndSingleOwnership() throws {
        let selection = plan([.init(start: 2, end: 275)], fps: 60, frames: 18000)
        let windows = try VideoCutAnalysisWindow.plan(totalFrames: 18000, inspection: selection)
        var owned = Set<Int>()
        for window in windows {
            #expect(window.decodedFrames.lowerBound.isMultiple(of: 64))
            #expect(window.decodedFrames.count <= 4608)
            for frame in window.ownedFrames {
                #expect(owned.insert(frame).inserted)
                #expect(selection.contains(frame))
            }
            #expect(window.sourceFrame(forLocalFrame: window.decodedFrames.count) == nil)
        }
        #expect(owned.count == selection.inspectedFrameCount)
        #expect(windows.inspectedFrameCount == selection.inspectedFrameCount)
        #expect(windows.count < 5)
    }

    @Test func malformedInspectionCoverageIsRejectedBeforeDecode() {
        for ranges in [[100..<200, 150..<300], [200..<300, 100..<150], [-1..<30], [0..<2000], []] {
            #expect(throws: (any Error).self) {
                try VideoCutAnalysisWindow.plan(
                    totalFrames: 1800,
                    inspection: .init(totalFrames: 1800, ranges: ranges)
                )
            }
        }
    }
}
