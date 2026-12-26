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

    @Test("Decoded VAD context has one owner and a stable publication range")
    func decodedVADContextCoverage() {
        let plan = SpeechRuntimeProgressivePlanner.plan(
            duration: 200, windowDuration: 8, performanceProfile: highProfile,
            windowStrategy: .aggregatedContextWindow,
            vadSpeechRanges: [
                .init(start: 0, end: 34.217517),
                .init(start: 40.8388, end: 60),
                .init(start: 64, end: 85),
                .init(start: 150, end: 180)
            ], vadWindowPolicy: .overlapMerge
        )
        #expect(plan.usesAggregatedDecodeContext)
        #expect(plan.windows.map(\.id) == plan.decodeWindows.flatMap { $0.publishWindows.map(\.id) })
        for time in stride(from: 0.0, to: 200.0, by: 0.125) {
            let decoded = plan.decodeWindows.contains { $0.decodeRange.start <= time && time < $0.decodeRange.end }
            let owners = plan.decodeWindows.filter { $0.owns(midpoint: time, isFinal: false) }
            let stable = plan.windows.filter { $0.timeRange.start <= time && time < $0.timeRange.end }
            #expect(owners.count == (decoded ? 1 : 0))
            #expect(stable.count == (decoded ? 1 : 0))
        }
        // A gap wider than the short-gap guard is still decoded as context.
        #expect(plan.decodeWindows.filter { $0.owns(midpoint: 36.2, isFinal: false) }.count == 1)
        // Existing speech inside the next decode group still has one stable range.
        #expect(plan.windows.filter { $0.timeRange.start <= 61.7 && 61.7 < $0.timeRange.end }.count == 1)
        #expect(!plan.decodeWindows.contains { $0.decodeRange.start <= 120 && 120 < $0.decodeRange.end })
    }

    @Test("Context ownership does not widen decoder input or raw VAD windows")
    func contextAssignmentKeepsInputAndRawPolicy() {
        let ranges = [SpeechRuntimeTimeRange(start: 0, end: 30), .init(start: 40, end: 60)]
        let plan = SpeechRuntimeProgressivePlanner.plan(
            duration: 100, windowDuration: 8, performanceProfile: highProfile,
            windowStrategy: .aggregatedContextWindow, vadSpeechRanges: ranges,
            vadWindowPolicy: .overlapMerge
        )
        #expect(plan.decodeWindows.map(\.decodeRange) == [
            .init(start: 0, end: 11),
            .init(start: 5, end: 34.25),
            .init(start: 35.75, end: 64.25)
        ])
        let raw = SpeechRuntimeProgressivePlanner.plan(
            duration: 100, windowDuration: 8, performanceProfile: highProfile,
            windowStrategy: .aggregatedContextWindow, vadSpeechRanges: ranges,
            vadWindowPolicy: .raw
        )
        #expect(raw.windows.first?.timeRange == .init(start: 0, end: 8))
        #expect(raw.windows.contains { $0.timeRange == .init(start: 24, end: 30) })
        #expect(raw.windows.contains { $0.timeRange == .init(start: 40, end: 48) })
        #expect(!raw.windows.contains { $0.timeRange.start < 35 && $0.timeRange.end > 35 })
    }

    @Test("Short false-silence holes retain quiet speech input without filling long silence")
    func shortVADBreakRetainsSentenceContext() {
        for speechGap in [4.621283, 5.25] {
            let plan = SpeechRuntimeProgressivePlanner.plan(
                duration: 100, windowDuration: 8, performanceProfile: highProfile,
                windowStrategy: .adaptiveWindow,
                vadSpeechRanges: [.init(start: 0, end: 34), .init(start: 34 + speechGap, end: 60)],
                vadWindowPolicy: .overlapMerge
            )
            let midpoint = 34 + speechGap / 2
            #expect(plan.decodeWindows.filter { $0.owns(midpoint: midpoint, isFinal: false) }.count == 1)
            #expect(!plan.decodeWindows.contains { $0.decodeRange.start <= 80 && 80 < $0.decodeRange.end })
            #expect(plan.effectiveWindowDuration == 8)
            #expect(plan.firstStableWindowDuration == nil)
        }
    }

    @Test("Bridging short speech ranges preserves their existing minimum context")
    func shortBridgePreservesExistingMinimumPadding() {
        let plan = SpeechRuntimeProgressivePlanner.plan(
            duration: 30, windowDuration: 8, performanceProfile: highProfile,
            windowStrategy: .adaptiveWindow,
            vadSpeechRanges: [.init(start: 10, end: 10.2), .init(start: 15.3, end: 15.5)],
            vadWindowPolicy: .overlapMerge
        )
        // With an eight-second decode setting the pre-existing minimum is
        // five seconds, centred at 10.1 and 15.4 before the bridge is applied.
        #expect(abs((plan.windows.first?.timeRange.start ?? -1) - 7.6) < 0.000_001)
        #expect(abs((plan.windows.last?.timeRange.end ?? -1) - 17.9) < 0.000_001)
    }

    @Test("Cut boundaries hard-partition publish and decode windows without straddling")
    func cutBoundariesHardPartitionPublishAndDecodeWindows() {
        let cuts: [TimeInterval] = [25.0, 60.0, 95.0]
        let plan = SpeechRuntimeProgressivePlanner.plan(
            duration: 120,
            windowDuration: 8,
            performanceProfile: highProfile,
            windowStrategy: .aggregatedContextWindow,
            vadSpeechRanges: [SpeechRuntimeTimeRange(start: 0, end: 120)],
            vadWindowPolicy: .overlapMerge,
            cutBoundaryTimes: cuts
        )
        #expect(plan.decodeWindows.count >= 4)
        for cut in cuts {
            for win in plan.windows {
                #expect(!(win.timeRange.start < cut - 1e-6 && win.timeRange.end > cut + 1e-6))
            }
            for dWin in plan.decodeWindows {
                #expect(!(dWin.decodeRange.start < cut - 1e-6 && dWin.decodeRange.end > cut + 1e-6))
                #expect(!(dWin.publishRange.start < cut - 1e-6 && dWin.publishRange.end > cut + 1e-6))
            }
        }
        #expect(plan.windows.first?.timeRange.start == 0)
        #expect(plan.windows.last?.timeRange.end == 120)
        #expect(plan.windows.map(\.sequence) == Array(1...plan.windows.count))
    }

    @Test("Maximum decode window duration caps aggregated decode span")
    func maximumDecodeWindowDurationCapsAggregatedDecodeSpan() {
        let plan = SpeechRuntimeProgressivePlanner.plan(
            duration: 400,
            windowDuration: 8,
            performanceProfile: highProfile,
            windowStrategy: .aggregatedContextWindow,
            vadWindowPolicy: .disabled,
            maximumDecodeWindowDuration: 60
        )
        #expect(plan.decodeWindowDuration == 60)
        #expect(plan.decodeWindows.allSatisfy { $0.publishRange.duration <= 60.001 })
    }
}
