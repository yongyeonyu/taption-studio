import Testing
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

    @Test @MainActor func displayBoundaryWithoutTargetGenerationAdvanceFailsClosed() {
        var generation: UInt64 = 7
        let probe = EditingLatencyTierBProbe(
            caseID: "generation_same",
            maximumFramesPerSecond: 120,
            presentationGenerationProvider: {
                EditingLatencyPresentedGenerationObservation(
                    source: "retained_surface",
                    generation: generation,
                    inputPublicationGeneration: 100
                )
            }
        )
        let expected = probe.recordInputEvent()
        #expect(probe.bindInputToPresentationGeneration(
            inputGeneration: expected,
            targetInputPublicationGeneration: 101
        ))
        probe.resolvePresentationBoundaryForTesting(
            at: ProcessInfo.processInfo.systemUptime,
            observation: EditingLatencyPresentedGenerationObservation(
                source: "retained_surface",
                generation: generation,
                inputPublicationGeneration: 101
            )
        )

        let result = probe.stop()
        #expect(result.issuedInputGenerationCount == 1)
        #expect(result.displayBoundaryAcknowledgedGenerationCount == 0)
        #expect(result.unacknowledgedGenerationCount == 1)
        #expect(!result.displayBoundaryGenerationMatched)
    }

    @Test @MainActor func targetGenerationAdvanceAcknowledgesExactlyOnePendingInput() {
        var generation: UInt64 = 7
        let probe = EditingLatencyTierBProbe(
            caseID: "generation_advance",
            maximumFramesPerSecond: 120,
            presentationGenerationProvider: {
                EditingLatencyPresentedGenerationObservation(
                    source: "retained_surface",
                    generation: generation,
                    inputPublicationGeneration: 100
                )
            }
        )
        _ = probe.recordInputEvent()
        _ = probe.recordInputEvent()
        generation = 8
        #expect(probe.bindInputToPresentationGeneration(
            inputGeneration: 1,
            targetInputPublicationGeneration: 101
        ))
        #expect(probe.bindInputToPresentationGeneration(
            inputGeneration: 2,
            targetInputPublicationGeneration: 101
        ))
        probe.resolvePresentationBoundaryForTesting(
            at: ProcessInfo.processInfo.systemUptime,
            observation: EditingLatencyPresentedGenerationObservation(
                source: "retained_surface",
                generation: generation,
                inputPublicationGeneration: 101
            )
        )

        let result = probe.stop()
        #expect(result.issuedInputGenerationCount == 2)
        #expect(result.displayBoundaryAcknowledgedGenerationCount == 1)
        #expect(result.unacknowledgedGenerationCount == 1)
        #expect(!result.displayBoundaryGenerationMatched)
    }

    @Test @MainActor func missingPresentationProviderCannotBeAcknowledgedByStop() async {
        let probe = EditingLatencyTierBProbe(
            caseID: "generation_unavailable",
            maximumFramesPerSecond: 120
        )
        let expected = probe.recordInputEvent()
        #expect(!(await probe.waitForInputCommit(
            expectedSampleCount: expected
        )))

        let result = probe.stop()
        #expect(result.presentationGenerationUnavailableCount == 1)
        #expect(result.displayBoundaryAcknowledgedGenerationCount == 0)
        #expect(!result.displayBoundaryGenerationMatched)
    }

    @Test func tierBResultSeparatesInputPresentationBudgetFromRawDisplayIntervals() {
        let result = EditingLatencyTierBResult(
            inputLatency: .make(samplesMS: [2, 4]),
            inputLatencySamplesMilliseconds: [2, 4],
            inputStartedAfterPreviousDisplaySamplesMilliseconds: [6, 4],
            inputResolvedDisplayIntervalSamplesMilliseconds: [8, 8],
            frameTiming: PlaybackVSyncFrameTimingSnapshot(
                sampleCount: 10,
                frameTimeP95Milliseconds: 8.33,
                frameTimeMaxMilliseconds: 16.67,
                targetFrameTimeMilliseconds: 8.33,
                overBudgetCount: 1,
                jitterMilliseconds: 8.34
            ),
            counters: EditingLatencyCounterSnapshot(
                bodyEvalCount: 2,
                bodyEvalCountsBySurface: ["ContentView": 2],
                mainHopCount: 2,
                allocatedMainHopCount: 1
            ),
            maximumFramesPerSecond: 120,
            inputTimeoutCount: 0,
            issuedInputGenerationCount: 2,
            displayBoundaryAcknowledgedGenerationCount: 2,
            displayBoundaryGenerationMismatchCount: 0,
            presentationGenerationUnavailableCount: 0,
            inputBoundGenerationUnavailableCount: 0,
            presentationGenerationSource: "retained_surface"
        )

        // The raw display-link stream saw a prior long interval, but both
        // actual input-to-presentation samples met the 120 Hz budget.
        #expect(result.inputPresentationOverBudgetCount == 0)
        #expect(result.refreshHeld)
        #expect(result.displayBoundaryGenerationMatched)
        #expect(result.passesVisiblePresentation(expectedInputCount: 2))
        #expect(result.inputLatencySamplesMilliseconds == [2, 4])
        #expect(
            result.inputStartedAfterPreviousDisplaySamplesMilliseconds == [6, 4]
        )
        #expect(
            result.inputResolvedDisplayIntervalSamplesMilliseconds == [8, 8]
        )
        #expect(result.mainHopsPerTick(inputTickCount: 4) == 0.5)
        #expect(result.allocatedMainHopRatio == 0.5)

        let lateInput = EditingLatencyTierBResult(
            inputLatency: .make(samplesMS: [2, 9]),
            inputLatencySamplesMilliseconds: [2, 9],
            inputStartedAfterPreviousDisplaySamplesMilliseconds: [6, 1],
            inputResolvedDisplayIntervalSamplesMilliseconds: [8, 10],
            frameTiming: result.frameTiming,
            counters: result.counters,
            maximumFramesPerSecond: 120,
            inputTimeoutCount: 0,
            issuedInputGenerationCount: 2,
            displayBoundaryAcknowledgedGenerationCount: 2,
            displayBoundaryGenerationMismatchCount: 0,
            presentationGenerationUnavailableCount: 0,
            inputBoundGenerationUnavailableCount: 0,
            presentationGenerationSource: "retained_surface"
        )
        #expect(lateInput.inputPresentationOverBudgetCount == 1)
        #expect(!lateInput.refreshHeld)
        #expect(!lateInput.passesVisiblePresentation(expectedInputCount: 2))

        let unacknowledged = EditingLatencyTierBResult(
            inputLatency: result.inputLatency,
            inputLatencySamplesMilliseconds: result.inputLatencySamplesMilliseconds,
            inputStartedAfterPreviousDisplaySamplesMilliseconds:
                result.inputStartedAfterPreviousDisplaySamplesMilliseconds,
            inputResolvedDisplayIntervalSamplesMilliseconds:
                result.inputResolvedDisplayIntervalSamplesMilliseconds,
            frameTiming: result.frameTiming,
            counters: result.counters,
            maximumFramesPerSecond: 120,
            inputTimeoutCount: 0,
            issuedInputGenerationCount: 2,
            displayBoundaryAcknowledgedGenerationCount: 1,
            displayBoundaryGenerationMismatchCount: 0,
            presentationGenerationUnavailableCount: 0,
            inputBoundGenerationUnavailableCount: 0,
            presentationGenerationSource: "retained_surface"
        )
        #expect(unacknowledged.unacknowledgedGenerationCount == 1)
        #expect(!unacknowledged.displayBoundaryGenerationMatched)
        #expect(!unacknowledged.passesVisiblePresentation(expectedInputCount: 2))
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

    @Test func tierCAccumulatorReportsCPUPercentilesRSSAndWorstThermalState() {
        var accumulator = EditingLatencyTierCAccumulator()
        accumulator.record(
            sample: PlaybackResourceSample(
                memoryBytes: 8_000,
                availableMemoryBytes: 4_000,
                processRSSBytes: 100,
                processVirtualBytes: 200,
                processCPUPercent: 10
            ),
            thermalState: "nominal"
        )
        accumulator.record(
            sample: PlaybackResourceSample(
                memoryBytes: 8_000,
                availableMemoryBytes: 3_000,
                processRSSBytes: 140,
                processVirtualBytes: 220,
                processCPUPercent: 30
            ),
            thermalState: "fair"
        )

        let summary = accumulator.summary
        #expect(summary.sampleCount == 2)
        #expect(summary.cpu.p50Milliseconds == 10)
        #expect(summary.cpu.p95Milliseconds == 30)
        #expect(summary.rssStartBytes == 100)
        #expect(summary.rssEndBytes == 140)
        #expect(summary.rssPeakBytes == 140)
        #expect(summary.thermalWorst == "fair")
    }
}
