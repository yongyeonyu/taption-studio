import Testing
import TaptionEditorTestSupport
@testable import Taption

@Suite struct EditingLatencyTierBProbeTests {
    @Test func counterAccumulatorGroupsBodiesAndMainHopAllocation() {
        var accumulator = EditingLatencyCounterAccumulator()
        accumulator.recordReactiveBodyEval(surface: "ContentView")
        accumulator.recordReactiveBodyEval(surface: "EditorCanvasView")
        accumulator.recordReactiveBodyEval(surface: "ContentView")
        accumulator.recordMainHop(allocated: false)
        accumulator.recordMainHop(allocated: true)

        let snapshot = accumulator.snapshot
        #expect(snapshot.bodyEvalCount == 3)
        #expect(snapshot.bodyEvalCountsBySurface["ContentView"] == 2)
        #expect(snapshot.topBodyEvalSurface == "ContentView")
        #expect(snapshot.bodyEvalCountsSummary == "ContentView=2,EditorCanvasView=1")
        #expect(snapshot.mainHopCount == 2)
        #expect(snapshot.allocatedMainHopCount == 1)
    }

    @Test func counterSummaryIsStableForTiesAndEmptySnapshots() {
        var accumulator = EditingLatencyCounterAccumulator()
        accumulator.recordReactiveBodyEval(surface: "TimelineViewportCanvas")
        accumulator.recordReactiveBodyEval(surface: "ContentView")

        #expect(accumulator.snapshot.bodyEvalCountsSummary == "ContentView=1,TimelineViewportCanvas=1")
        #expect(EditingLatencyCounterSnapshot.empty.bodyEvalCountsSummary == "none")
    }

    @Test func counterSnapshotDeltaIsPhaseLocalAndNeverNegative() {
        let baseline = EditingLatencyCounterSnapshot(
            bodyEvalCount: 3,
            bodyEvalCountsBySurface: [
                "TimelineViewportCanvas": 2,
                "ContentView": 1
            ],
            mainHopCount: 4,
            allocatedMainHopCount: 1
        )
        let current = EditingLatencyCounterSnapshot(
            bodyEvalCount: 6,
            bodyEvalCountsBySurface: [
                "TimelineViewportCanvas": 4,
                "ContentView": 1,
                "EditorCanvasView": 1
            ],
            mainHopCount: 7,
            allocatedMainHopCount: 1
        )

        let delta = current.delta(since: baseline)
        #expect(delta.bodyEvalCount == 3)
        #expect(delta.bodyEvalCountsSummary == "TimelineViewportCanvas=2,EditorCanvasView=1")
        #expect(delta.mainHopCount == 3)
        #expect(delta.allocatedMainHopCount == 0)
        #expect(baseline.delta(since: current) == .empty)
    }

    @Test func distributionUsesNearestRankPercentiles() {
        let summary = EditingLatencyDistributionSummary.make(
            samplesMS: [1, 2, 3, 4, 5, .nan, -1]
        )

        #expect(summary.sampleCount == 5)
        #expect(summary.p50Milliseconds == 3)
        #expect(summary.p95Milliseconds == 5)
        #expect(summary.maximumMilliseconds == 5)
    }

    @Test func inputCommitUsesCurrentPresentationTimestampNotNextDeadline() {
        #expect(
            EditingLatencyDisplayCommitTimestampPolicy.resolvedTimestamp(
                timestamp: 10,
                targetTimestamp: 10.008333
            ) == 10
        )
        #expect(
            EditingLatencyDisplayCommitTimestampPolicy.resolvedTimestamp(
                timestamp: .nan,
                targetTimestamp: 10.008333
            ) == 10.008333
        )
    }

    @Test func consumedFrameWindowKeepsAnExplicitSingleInputBaseline() {
        var accumulator = PlaybackVSyncFrameTimingAccumulator()
        accumulator.record(timestamp: 1.0)
        _ = accumulator.consumeSnapshot(preferredDisplayFPS: 120)
        accumulator.record(timestamp: 1.025)

        let snapshot = accumulator.snapshot(preferredDisplayFPS: 120)
        #expect(snapshot.sampleCount == 1)
        #expect(snapshot.frameTimeMaxMilliseconds == 25.0)
        #expect(snapshot.overBudgetCount == 1)
    }

    @Test func tierBWarmupSeedsOnlyWhenNoRealDisplayIntervalExists() {
        #expect(
            EditingLatencyTierBWarmupPolicy.requiresManualBaselineSeed(
                warmupSampleCount: 0
            )
        )
        #expect(
            !EditingLatencyTierBWarmupPolicy.requiresManualBaselineSeed(
                warmupSampleCount: 1
            )
        )
        #expect(
            !EditingLatencyTierBWarmupPolicy.requiresManualBaselineSeed(
                warmupSampleCount: 2
            )
        )
    }

    @Test func presentedGenerationMustAdvanceAfterInputOnTheSameSurface() {
        let baseline = EditingLatencyPresentedGenerationObservation(
            source: "retained_subtitle_frame_track_transform",
            generation: 41,
            inputPublicationGeneration: 100
        )
        #expect(!EditingLatencyPresentedGenerationPolicy.acknowledges(
            baseline: nil,
            observed: EditingLatencyPresentedGenerationObservation(
                source: baseline.source,
                generation: 42,
                inputPublicationGeneration: 101
            ),
            inputStartedUptime: 10,
            lastAcknowledgedGeneration: nil,
            expectedInputPublicationGeneration: 101
        ))
        #expect(!EditingLatencyPresentedGenerationPolicy.acknowledges(
            baseline: baseline,
            observed: baseline,
            inputStartedUptime: 10,
            lastAcknowledgedGeneration: nil,
            expectedInputPublicationGeneration: 101
        ))
        #expect(!EditingLatencyPresentedGenerationPolicy.acknowledges(
            baseline: baseline,
            observed: EditingLatencyPresentedGenerationObservation(
                source: "different_surface",
                generation: 42,
                inputPublicationGeneration: 101
            ),
            inputStartedUptime: 10,
            lastAcknowledgedGeneration: nil,
            expectedInputPublicationGeneration: 101
        ))
        #expect(EditingLatencyPresentedGenerationPolicy.acknowledges(
            baseline: baseline,
            observed: EditingLatencyPresentedGenerationObservation(
                source: baseline.source,
                generation: 42,
                inputPublicationGeneration: 101
            ),
            inputStartedUptime: 10,
            lastAcknowledgedGeneration: 41,
            expectedInputPublicationGeneration: 101
        ))
        #expect(!EditingLatencyPresentedGenerationPolicy.acknowledges(
            baseline: baseline,
            observed: EditingLatencyPresentedGenerationObservation(
                source: baseline.source,
                generation: 42,
                inputPublicationGeneration: 102
            ),
            inputStartedUptime: 10,
            lastAcknowledgedGeneration: 41,
            expectedInputPublicationGeneration: 101
        ))
        #expect(!EditingLatencyPresentedGenerationPolicy.acknowledges(
            baseline: baseline,
            observed: EditingLatencyPresentedGenerationObservation(
                source: baseline.source,
                generation: 42,
                inputPublicationGeneration: 101,
                presentedUptime: 9.99
            ),
            inputStartedUptime: 10,
            lastAcknowledgedGeneration: nil,
            expectedInputPublicationGeneration: 101
        ))
    }

    @Test func presentationAcceptanceKeepsP95AndIndividualDropsSeparate() {
        #expect(EditingLatencyPresentationAcceptancePolicy.passes(
            p95Milliseconds: 7.96,
            maximumMilliseconds: 24.16,
            displayFrameBudgetMilliseconds: 8.34,
            stallBudgetMilliseconds: 33.34,
            timeoutCount: 0
        ))
        #expect(!EditingLatencyPresentationAcceptancePolicy.passes(
            p95Milliseconds: 8.35,
            maximumMilliseconds: 24.16,
            displayFrameBudgetMilliseconds: 8.34,
            stallBudgetMilliseconds: 33.34,
            timeoutCount: 0
        ))
        #expect(!EditingLatencyPresentationAcceptancePolicy.passes(
            p95Milliseconds: 7.96,
            maximumMilliseconds: 34,
            displayFrameBudgetMilliseconds: 8.34,
            stallBudgetMilliseconds: 33.34,
            timeoutCount: 0
        ))
    }

    @Test func matrixCatalogContainsThirtyNineUniqueCases() {
        #expect(EditingLatencyMatrixCatalog.caseIDs.count == 39)
        #expect(Set(EditingLatencyMatrixCatalog.caseIDs).count == 39)
        #expect(EditingLatencyMatrixCatalog.caseIDs.first == "A1")
        #expect(EditingLatencyMatrixCatalog.caseIDs.last == "H2")
    }

}
