import Testing
@testable import Taption

struct VideoCutAnalysisInspectionPolicyTests {
    private func plan(
        _ ranges: [WaveformSpeechRange] = [.init(start: 10, end: 50)],
        precision: Int = -1, ready: Bool = true, fps: Double = 30, frames: Int = 1800
    ) -> VideoCutAnalysisInspectionPlan {
        VideoCutAnalysisInspectionPolicy.plan(
            totalFrames: frames, fps: fps, precisionStep: precision,
            speechRanges: ranges, hasCompletedVAD: ready
        )
    }

    @Test func sevenTiersIncreaseInspectedCoverageWithoutMovingSourceFrames() {
        let rawLevels = [-10, -5, -1, 0, 5, 6, 10]
        let results = rawLevels.map { plan(precision: $0) }
        #expect(results.map(\.inspectedFrameCount) == [631, 645, 661, 722, 1800, 1800, 1800])
        for (narrow, wide) in zip(results, results.dropFirst()) {
            for frame in 0..<1800 where narrow.contains(frame) {
                #expect(wide.contains(frame))
            }
        }
        #expect(results[2].ranges == [0..<331, 1470..<1800])
        #expect(results[3].ranges == [0..<331, 870..<931, 1470..<1800])
    }

    @Test func balancedTierInspectsTheMiddleOfSixSecondSpeechAndSkipsOtherInterior() {
        let result = plan([.init(start: 10, end: 16)], precision: 0)
        for second in [10, 11, 12, 13, 14, 15, 16] {
            #expect(result.contains(second * 30))
        }
        for frame in [Int(11.5 * 30), Int(14.5 * 30)] {
            #expect(!result.contains(frame))
        }
        #expect(plan([.init(start: 10, end: 16)], precision: -1).contains(13 * 30) == false)
        #expect(plan([.init(start: 10, end: 16)], precision: 5).contains(13 * 30))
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
