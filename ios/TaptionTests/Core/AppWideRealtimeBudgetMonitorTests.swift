import Testing

@testable import Taption

struct AppWideRealtimeBudgetMonitorTests {
    @Test func ringUsesThe240HzBudgetAndExplicitStallLimit() {
        var ring = RealtimeInteractionBudgetSampleRing(capacity: 8)
        for milliseconds in [1.0, 2.0, 3.0, 4.0, 4.1, 4.16, 4.2, 34.0] {
            ring.record(milliseconds)
        }

        let snapshot = ring.snapshot()
        #expect(snapshot.sampleCount == 8)
        #expect(snapshot.p95Milliseconds == 34.0)
        #expect(snapshot.maximumMilliseconds == 34.0)
        #expect(snapshot.overBudgetCount == 2)
        #expect(snapshot.stallCount == 1)
    }

    @Test func ringIsBoundedAndRejectsInvalidSamples() {
        var ring = RealtimeInteractionBudgetSampleRing(capacity: 3)
        ring.record(.nan)
        ring.record(-1)
        ring.record(1)
        ring.record(2)
        ring.record(3)
        ring.record(4)

        let snapshot = ring.snapshot()
        #expect(snapshot.sampleCount == 3)
        #expect(snapshot.p95Milliseconds == 4)
        #expect(snapshot.maximumMilliseconds == 4)
    }

    @Test func rolloverDropsStaleMaximumAndBudgetCountsWithTheOldSample() {
        var ring = RealtimeInteractionBudgetSampleRing(capacity: 3)
        ring.record(100)
        ring.record(1)
        ring.record(2)
        ring.record(3)

        let snapshot = ring.snapshot()
        #expect(snapshot.sampleCount == 3)
        #expect(snapshot.p95Milliseconds == 3)
        #expect(snapshot.maximumMilliseconds == 3)
        #expect(snapshot.overBudgetCount == 0)
        #expect(snapshot.stallCount == 0)
    }

    @MainActor
    @Test func transactionCarriesKindIDAndOneGenerationAcrossEveryStage() {
        let monitor = AppWideRealtimeBudgetMonitor(
            sampleCapacity: 8,
            transactionCapacity: 8
        )
        let drag = monitor.beginInput(.drag, at: 10)
        let keyboard = monitor.beginInput(.keyboard, at: 20)

        #expect(drag.id.kind == .drag)
        #expect(drag.id.sequence == 1)
        #expect(keyboard.id.kind == .keyboard)
        #expect(keyboard.id.sequence == 1)
        #expect(monitor.commitSynchronousState(drag, generation: 42, at: 10.004))
        #expect(monitor.applyRetainedSurface(drag, generation: 42, at: 10.005))
        #expect(monitor.observeDisplay(
            drag,
            generation: 42,
            source: .calayerPresentationGeneration,
            at: 10.008
        ))

        let snapshot = monitor.transactionSnapshot(for: .drag)
        #expect(snapshot.inputCount == 1)
        #expect(snapshot.synchronousStateCommittedCount == 1)
        #expect(snapshot.retainedSurfaceAppliedCount == 1)
        #expect(snapshot.displayObservedCount == 1)
        #expect(snapshot.generationMatchedCount == 1)
        #expect(snapshot.generationMismatchCount == 0)
        #expect(snapshot.synchronousWork.p95Milliseconds < 4.167)
        #expect(snapshot.visiblePresentation.p95Milliseconds < 8.333)
        #expect(snapshot.passesBudgetContract)

        // Close the second signpost while proving an unpresented input cannot
        // accidentally pass as complete.
        #expect(monitor.commitSynchronousState(keyboard, generation: 7, at: 20.001))
        #expect(!monitor.transactionSnapshot(for: .keyboard).passesBudgetContract)
    }

    @MainActor
    @Test func transactionRejectsOutOfOrderAndMismatchedGenerationStages() {
        let monitor = AppWideRealtimeBudgetMonitor(transactionCapacity: 4)
        let token = monitor.beginInput(.tap, at: 1)

        #expect(!monitor.applyRetainedSurface(token, generation: 8, at: 1.001))
        #expect(!monitor.observeDisplay(
            token,
            generation: 8,
            source: .calayerPresentationGeneration,
            at: 1.002
        ))
        #expect(monitor.commitSynchronousState(token, generation: 8, at: 1.001))
        #expect(monitor.applyRetainedSurface(token, generation: 9, at: 1.002))
        #expect(monitor.observeDisplay(
            token,
            generation: 9,
            source: .metalPresentedTime,
            at: 1.003
        ))

        let snapshot = monitor.transactionSnapshot(for: .tap)
        #expect(snapshot.generationMatchedCount == 0)
        #expect(snapshot.generationMismatchCount == 1)
        #expect(!snapshot.passesBudgetContract)
    }

    @Test func acceptanceUsesFourEightAndThirtyThreeMillisecondContracts() {
        let inputCount = 1
        let passingSync = RealtimeInteractionBudgetSnapshot(
            sampleCount: 1,
            p95Milliseconds: InteractionFrameBudgetPolicy.budgetMilliseconds(),
            maximumMilliseconds: InteractionFrameBudgetPolicy.stallMilliseconds,
            overBudgetCount: 0,
            stallCount: 0
        )
        let passingDisplay = RealtimeInteractionBudgetSnapshot(
            sampleCount: 1,
            p95Milliseconds:
                InteractionFrameBudgetPolicy.visiblePresentationMilliseconds,
            maximumMilliseconds: InteractionFrameBudgetPolicy.stallMilliseconds,
            overBudgetCount: 0,
            stallCount: 0
        )

        #expect(RealtimeInteractionTransactionAcceptancePolicy.passes(
            inputCount: inputCount,
            synchronousStateCommittedCount: inputCount,
            retainedSurfaceAppliedCount: inputCount,
            displayObservedCount: inputCount,
            generationMismatchCount: 0,
            synchronousWork: passingSync,
            visiblePresentation: passingDisplay
        ))

        let slowSync = RealtimeInteractionBudgetSnapshot(
            sampleCount: 1,
            p95Milliseconds:
                InteractionFrameBudgetPolicy.budgetMilliseconds() + 0.001,
            maximumMilliseconds: 5,
            overBudgetCount: 1,
            stallCount: 0
        )
        #expect(!RealtimeInteractionTransactionAcceptancePolicy.passes(
            inputCount: inputCount,
            synchronousStateCommittedCount: inputCount,
            retainedSurfaceAppliedCount: inputCount,
            displayObservedCount: inputCount,
            generationMismatchCount: 0,
            synchronousWork: slowSync,
            visiblePresentation: passingDisplay
        ))

        let stalledDisplay = RealtimeInteractionBudgetSnapshot(
            sampleCount: 1,
            p95Milliseconds: 8,
            maximumMilliseconds:
                InteractionFrameBudgetPolicy.stallMilliseconds + 0.001,
            overBudgetCount: 0,
            stallCount: 1
        )
        #expect(!RealtimeInteractionTransactionAcceptancePolicy.passes(
            inputCount: inputCount,
            synchronousStateCommittedCount: inputCount,
            retainedSurfaceAppliedCount: inputCount,
            displayObservedCount: inputCount,
            generationMismatchCount: 0,
            synchronousWork: passingSync,
            visiblePresentation: stalledDisplay
        ))
    }
}
