import Testing
@testable import TaptionEditorTestSupport

@Suite("Editing latency contracts")
struct EditingLatencyContractsTests {
    @Test("Counters group surfaces and calculate phase-local deltas")
    func counters() {
        var accumulator = EditingLatencyCounterAccumulator()
        accumulator.recordReactiveBodyEval(surface: "ContentView")
        accumulator.recordReactiveBodyEval(surface: "EditorCanvasView")
        accumulator.recordReactiveBodyEval(surface: "ContentView")
        accumulator.recordMainHop(allocated: false)
        accumulator.recordMainHop(allocated: true)

        let snapshot = accumulator.snapshot
        #expect(snapshot.bodyEvalCount == 3)
        #expect(snapshot.topBodyEvalSurface == "ContentView")
        #expect(snapshot.bodyEvalCountsSummary == "ContentView=2,EditorCanvasView=1")
        #expect(snapshot.mainHopCount == 2)
        #expect(snapshot.allocatedMainHopCount == 1)

        let baseline = EditingLatencyCounterSnapshot(
            bodyEvalCount: 2,
            bodyEvalCountsBySurface: ["ContentView": 2],
            mainHopCount: 1,
            allocatedMainHopCount: 1
        )
        let delta = snapshot.delta(since: baseline)
        #expect(delta.bodyEvalCount == 1)
        #expect(delta.bodyEvalCountsSummary == "EditorCanvasView=1")
        #expect(delta.mainHopCount == 1)
        #expect(delta.allocatedMainHopCount == 0)
        #expect(baseline.delta(since: snapshot) == .empty)
    }

    @Test("Distribution filters invalid samples and uses nearest-rank percentiles")
    func distribution() {
        let summary = EditingLatencyDistributionSummary.make(
            samplesMS: [1, 2, 3, 4, 5, .nan, -1]
        )
        #expect(summary.sampleCount == 5)
        #expect(summary.p50Milliseconds == 3)
        #expect(summary.p95Milliseconds == 5)
        #expect(summary.maximumMilliseconds == 5)
    }

    @Test("Display timing and warmup policies fail safe")
    func displayTiming() {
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
    }

    @Test("Presentation acknowledgement requires the same advanced surface")
    func presentationGeneration() {
        let baseline = EditingLatencyPresentedGenerationObservation(
            source: "retained_surface",
            generation: 41,
            inputPublicationGeneration: 100
        )
        #expect(
            EditingLatencyPresentedGenerationPolicy.acknowledges(
                baseline: baseline,
                observed: EditingLatencyPresentedGenerationObservation(
                    source: baseline.source,
                    generation: 42,
                    inputPublicationGeneration: 101
                ),
                inputStartedUptime: 10,
                lastAcknowledgedGeneration: 41,
                expectedInputPublicationGeneration: 101
            )
        )
        #expect(
            !EditingLatencyPresentedGenerationPolicy.acknowledges(
                baseline: baseline,
                observed: EditingLatencyPresentedGenerationObservation(
                    source: "other_surface",
                    generation: 42,
                    inputPublicationGeneration: 101
                ),
                inputStartedUptime: 10,
                lastAcknowledgedGeneration: 41,
                expectedInputPublicationGeneration: 101
            )
        )
    }

    @Test("Acceptance keeps percentile, stall and generation gates separate")
    func acceptance() {
        #expect(
            EditingLatencyPresentationAcceptancePolicy.passes(
                p95Milliseconds: 7.96,
                maximumMilliseconds: 24.16,
                displayFrameBudgetMilliseconds: 8.34,
                stallBudgetMilliseconds: 33.34,
                timeoutCount: 0
            )
        )
        #expect(
            !EditingLatencyPresentationAcceptancePolicy.passes(
                p95Milliseconds: 7.96,
                maximumMilliseconds: 24.16,
                displayFrameBudgetMilliseconds: 8.34,
                stallBudgetMilliseconds: 33.34,
                timeoutCount: 0,
                generationMatched: false
            )
        )
    }

    @Test("The diagnostic matrix remains complete and unique")
    func matrix() {
        #expect(EditingLatencyMatrixCatalog.caseIDs.count == 39)
        #expect(Set(EditingLatencyMatrixCatalog.caseIDs).count == 39)
        #expect(EditingLatencyMatrixCatalog.caseIDs.first == "A1")
        #expect(EditingLatencyMatrixCatalog.caseIDs.last == "H2")
    }
}
