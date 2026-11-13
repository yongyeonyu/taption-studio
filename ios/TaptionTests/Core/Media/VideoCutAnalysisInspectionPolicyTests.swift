import Testing
@testable import Taption

struct VideoCutAnalysisInspectionPolicyTests {
    private func plan(
        _ ranges: [WaveformSpeechRange] = [.init(start: 10, end: 50)],
        precision: Int = -8, ready: Bool = true, fps: Double = 30, frames: Int = 1800
    ) -> VideoCutAnalysisInspectionPlan {
        VideoCutAnalysisInspectionPolicy.plan(
            totalFrames: frames, fps: fps, precisionStep: precision,
            speechRanges: ranges, hasCompletedVAD: ready
        )
    }

    @Test func recoverySeedPlanInspectsOnlyEachPeakNeighbourhood() throws {
        let plan = try #require(VideoCutAnalysisInspectionPolicy.recoverySeedPlan(
            totalFrames: 10_000, seedFrames: [5_000, 5, 5_020, 9_995, 0, 10_000, -3]
        ))
        // Out-of-range seeds are dropped, edges clamp, overlapping bands merge.
        #expect(plan.ranges == [0..<22, 4_984..<5_037, 9_979..<10_000])
        #expect(plan.totalFrames == 10_000)
        #expect(plan.skippedFrameCount == 10_000 - 22 - 53 - 21)
        for seed in [5, 5_000, 5_020, 9_995] {
            for offset in -2...2 where seed + offset >= 0 { #expect(plan.contains(seed + offset)) }
        }
        #expect(!plan.contains(4_000))
        // The planner accepts the bounded plan with the small recovery context.
        let windows = try VideoCutAnalysisWindow.plan(
            totalFrames: 10_000,
            contextFrames: VideoCutAnalysisInspectionPolicy.recoverySeedContextFrames,
            inspection: plan
        )
        #expect(windows.count == 3)
        #expect(windows.reduce(0) { $0 + $1.decodedFrames.count } < 600)
    }

    @Test func recoverySeedPlanIsAbsentWithoutAUsableSeed() {
        #expect(VideoCutAnalysisInspectionPolicy.recoverySeedPlan(
            totalFrames: 10_000, seedFrames: []
        ) == nil)
        #expect(VideoCutAnalysisInspectionPolicy.recoverySeedPlan(
            totalFrames: 10_000, seedFrames: [0, 10_000, 12_000]
        ) == nil)
        #expect(VideoCutAnalysisInspectionPolicy.recoverySeedPlan(
            totalFrames: 1, seedFrames: [0]
        ) == nil)
    }

    @Test func recoverySeedPlanIsAbsentWhenDensePeaksWouldNotSaveHalfAFullPass() throws {
        // 40 separate bands: 40 x 33 inspected + 40 x 128 context = 6,440 frames.
        let seeds = (1...40).map { $0 * 300 }
        #expect(VideoCutAnalysisInspectionPolicy.recoverySeedPlan(
            totalFrames: 12_879, seedFrames: seeds
        ) == nil)
        let plan = try #require(VideoCutAnalysisInspectionPolicy.recoverySeedPlan(
            totalFrames: 12_880, seedFrames: seeds
        ))
        #expect(plan.ranges.count == 40)
        #expect(plan.inspectedFrameCount == 40 * 33)
    }

    @Test func sixProductStepsIncreaseInspectedCoverageWithoutMovingSourceFrames() {
        let rawLevels = [-8, -3, 5, 6, 8, 9]
        let results = rawLevels.map { plan(precision: $0) }
        #expect(results.map(\.inspectedFrameCount) == [661, 722, 1800, 1800, 1800, 1800])
        for (narrow, wide) in zip(results, results.dropFirst()) {
            for frame in 0..<1800 where narrow.contains(frame) {
                #expect(wide.contains(frame))
            }
        }
        #expect(results[0].ranges == [0..<331, 1470..<1800])
        #expect(results[1].ranges == [0..<331, 870..<931, 1470..<1800])
    }

    @Test func balancedTierInspectsTheMiddleOfSixSecondSpeechAndSkipsOtherInterior() {
        let result = plan([.init(start: 10, end: 16)], precision: 0)
        for second in [10, 11, 12, 13, 14, 15, 16] {
            #expect(result.contains(second * 30))
        }
        for frame in [Int(11.5 * 30), Int(14.5 * 30)] {
            #expect(!result.contains(frame))
        }
        #expect(plan([.init(start: 10, end: 16)], precision: -8).contains(13 * 30) == false)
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
