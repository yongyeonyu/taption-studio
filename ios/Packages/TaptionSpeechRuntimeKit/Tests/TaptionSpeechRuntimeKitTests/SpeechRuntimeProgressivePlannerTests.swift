import Foundation
import Testing
@testable import TaptionSpeechRuntimeKit

@Suite("Speech runtime progressive planner")
struct SpeechRuntimeProgressivePlannerTests {
    private let highProfile = SpeechRuntimePerformanceProfile(
        deviceTier: .high,
        transcriptionWorkerCount: 4,
        stagePublishMinimumInterval: 0.25,
        firstProofClipLimit: 60,
        firstStableWindowDuration: 8,
        keepsPlaybackLaneIndependent: true,
        batchesDraftSubtitlePublishes: true
    )

    @Test("Adaptive plan preserves fast first paint and complete coverage")
    func adaptivePlan() {
        let plan = SpeechRuntimeProgressivePlanner.plan(
            duration: 70,
            windowDuration: 180,
            performanceProfile: highProfile,
            windowStrategy: .adaptiveWindow,
            vadWindowPolicy: .disabled
        )

        #expect(plan.windows.map(\.timeRange) == [
            SpeechRuntimeTimeRange(start: 0, end: 8),
            SpeechRuntimeTimeRange(start: 8, end: 30),
            SpeechRuntimeTimeRange(start: 30, end: 60),
            SpeechRuntimeTimeRange(start: 60, end: 70)
        ])
        #expect(plan.decodeWindows.count == plan.windows.count)
        #expect(plan.decodeOverlapDuration == 0)
    }

    @Test("Aggregated plan keeps publish windows and groups later decode context")
    func aggregatedPlan() {
        let plan = SpeechRuntimeProgressivePlanner.plan(
            duration: 400,
            windowDuration: 8,
            performanceProfile: highProfile,
            windowStrategy: .aggregatedContextWindow,
            vadWindowPolicy: .disabled
        )

        #expect(plan.windows.first?.timeRange == SpeechRuntimeTimeRange(start: 0, end: 8))
        #expect(plan.decodeWindows.first?.publishWindows.count == 1)
        #expect(plan.decodeWindows.dropFirst().contains { $0.publishWindows.count > 1 })
        #expect(plan.decodeWindowDuration == 180)
        #expect(plan.decodeOverlapDuration == 3)
        #expect(plan.usesAggregatedDecodeContext)
    }

    @Test("VAD overlap-merge skips long silence while raw policy preserves edges")
    func vadPlans() {
        let ranges = [
            SpeechRuntimeTimeRange(start: 10, end: 12),
            SpeechRuntimeTimeRange(start: 13, end: 15),
            SpeechRuntimeTimeRange(start: 80, end: 84)
        ]
        let merged = SpeechRuntimeProgressivePlanner.plan(
            duration: 100,
            windowDuration: 30,
            performanceProfile: highProfile,
            windowStrategy: .adaptiveWindow,
            vadSpeechRanges: ranges,
            vadWindowPolicy: .overlapMerge
        )
        let raw = SpeechRuntimeProgressivePlanner.plan(
            duration: 100,
            windowDuration: 30,
            performanceProfile: highProfile,
            windowStrategy: .adaptiveWindow,
            vadSpeechRanges: ranges,
            vadWindowPolicy: .raw
        )

        #expect(merged.windows.count == 2)
        #expect(raw.windows.map(\.timeRange) == ranges)
        #expect(merged.windows[0].timeRange.start < ranges[0].start)
        #expect(merged.windows[1].timeRange.start > merged.windows[0].timeRange.end)
    }
}
