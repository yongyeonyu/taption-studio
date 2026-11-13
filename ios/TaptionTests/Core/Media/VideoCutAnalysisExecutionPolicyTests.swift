import Foundation
import os
import Testing
import TaptionCutAnalysisKit
@testable import Taption

struct VideoCutAnalysisExecutionPolicyTests {
    @Test func pressuredUnitsBoundRecoveryWaitWithoutExpandingTheConfiguredCache() {
        for priority in [TaskPriority.background, .utility, .medium] {
            #expect(VideoCutAnalysisExecutionPolicy.contentFrames(
                configuredFrames: 4_096, priority: priority
            ) == 2_048)
            #expect(VideoCutAnalysisExecutionPolicy.contentFrames(
                configuredFrames: 128, priority: priority
            ) == 128)
            #expect(VideoCutAnalysisExecutionPolicy.contentFrames(
                configuredFrames: 8_192, priority: priority
            ) == 2_048)
        }
        #expect(VideoCutAnalysisExecutionPolicy.contentFrames(
            configuredFrames: 4_096, priority: .userInitiated
        ) == 4_096)
        #expect(VideoCutAnalysisExecutionPolicy.contentFrames(
            configuredFrames: 8_192, priority: .high
        ) == 8_192)
    }

    private func signals(
        thermal: ProcessInfo.ThermalState = .nominal,
        memory: String = "normal", lowPower: Bool = false,
        interacting: Bool = false, active: Bool = true, continued: Bool = false
    ) -> AdaptiveResourceSignals {
        AdaptiveResourceSignals(
            activeProcessorCount: 8, thermalState: thermal,
            lowPowerModeEnabled: lowPower, memoryPressureStage: memory,
            isInteractionCritical: interacting, isAppActive: active,
            isContinuedProcessingActive: continued
        )
    }

    @Test func thermalRecoveryChangesNewWorkerPriorityWithoutBypassingHysteresis() {
        let hot = signals(thermal: .critical)
        let cool = signals()
        let retainedHotBudget = AdaptiveResourceBudgetPolicy.budget(for: hot)
        #expect(VideoCutAnalysisExecutionPolicy.priority(
            budget: retainedHotBudget, signals: cool
        ) == .background)
        #expect(VideoCutAnalysisExecutionPolicy.priority(
            budget: AdaptiveResourceBudgetPolicy.budget(for: cool), signals: cool
        ) == .userInitiated)
        #expect(VideoCutAnalysisExecutionPolicy.priority(
            budget: AdaptiveResourceBudgetPolicy.budget(for: hot), signals: hot
        ) == .background)
    }

    @Test func recoveredJobKeepsThermalMemoryPowerAndInteractionLimits() {
        for sample in [signals(thermal: .critical),
                       signals(memory: "critical"), signals(lowPower: true),
                       signals(active: false)] {
            #expect(VideoCutAnalysisExecutionPolicy.priority(
                budget: AdaptiveResourceBudgetPolicy.budget(for: sample), signals: sample
            ) == .background)
        }
        for sample in [signals(memory: "warning"), signals(interacting: true)] {
            #expect(VideoCutAnalysisExecutionPolicy.priority(
                budget: AdaptiveResourceBudgetPolicy.budget(for: sample), signals: sample
            ) == .utility)
        }
        // THM018 ladder: `.fair` and `.serious` keep the user-initiated lane.
        for sample in [signals(thermal: .fair), signals(thermal: .serious)] {
            #expect(VideoCutAnalysisExecutionPolicy.priority(
                budget: AdaptiveResourceBudgetPolicy.budget(for: sample), signals: sample
            ) == .userInitiated)
        }
        let continued = signals(active: false, continued: true)
        #expect(VideoCutAnalysisExecutionPolicy.priority(
            budget: AdaptiveResourceBudgetPolicy.budget(for: continued), signals: continued
        ) == .userInitiated)
    }

    @Test func exitHoldTailIsWaitedOutBeforeAUnitSamplesItsPriority() async throws {
        let polls = OSAllocatedUnfairLock(initialState: 0)
        try await VideoCutAnalysisExecutionPolicy.waitForInteractionExitHold(
            limitSeconds: 5,
            isExitHoldOnly: { polls.withLock { $0 += 1; return $0 <= 3 } }
        )
        #expect(polls.withLock { $0 } == 4)

        // No hold: the unit starts without sleeping.
        let idlePolls = OSAllocatedUnfairLock(initialState: 0)
        try await VideoCutAnalysisExecutionPolicy.waitForInteractionExitHold(
            limitSeconds: 5,
            isExitHoldOnly: { idlePolls.withLock { $0 += 1 }; return false }
        )
        #expect(idlePolls.withLock { $0 } == 1)
    }

    @Test func exitHoldWaitIsBoundedAndCancellable() async throws {
        let started = ProcessInfo.processInfo.systemUptime
        try await VideoCutAnalysisExecutionPolicy.waitForInteractionExitHold(
            limitSeconds: 0.05, isExitHoldOnly: { true }
        )
        #expect(ProcessInfo.processInfo.systemUptime - started < 2)

        let waiter = Task {
            try await VideoCutAnalysisExecutionPolicy.waitForInteractionExitHold(
                limitSeconds: 60, isExitHoldOnly: { true }
            )
        }
        waiter.cancel()
        await #expect(throws: CancellationError.self) { try await waiter.value }
    }

    @Test func newerRestrictionWinsOverAnOlderUnrestrictedBudget() {
        let budget = AdaptiveResourceBudgetPolicy.budget(for: signals())
        #expect(VideoCutAnalysisExecutionPolicy.priority(
            budget: budget, signals: signals(thermal: .critical)
        ) == .background)
        #expect(VideoCutAnalysisExecutionPolicy.priority(
            budget: budget, signals: signals(memory: "critical")
        ) == .background)
    }

    @Test func workersCanRecoverAndReducePriorityWithoutParentDonation() async throws {
        // Swift's ordinary task.value wait can promote a background child to
        // this test's priority. Observe the actual worker, not only the policy.
        for requested in [TaskPriority.background, .userInitiated, .background] {
            let actual = try await VideoCutAnalysisWorkExecutor.run(
                priority: requested, cancellationToken: CutAnalysisCancellationToken()
            ) { Task.currentPriority }
            #expect(actual == requested)
        }
    }

    @Test func preCancelledWorkDoesNotExecute() async {
        let token = CutAnalysisCancellationToken()
        token.cancel()
        do {
            _ = try await VideoCutAnalysisWorkExecutor.run(
                priority: .userInitiated, cancellationToken: token
            ) {
                Issue.record("Cancelled work must not execute")
                return 1
            }
            Issue.record("Cancelled work returned success")
        } catch {
            #expect((error as? CutAnalysisError) == .cancelled)
        }
    }

    @Test(.tags(.timingSensitive), .timeLimit(.minutes(1)))
    func cancellationStopsAndJoinsAnInFlightWorker() async throws {
        let token = CutAnalysisCancellationToken()
        let (events, started) = AsyncStream<Void>.makeStream()
        let task = Task {
            try await VideoCutAnalysisWorkExecutor.run(
                priority: .background, cancellationToken: token
            ) {
                started.yield(())
                started.finish()
                try await Task.sleep(for: .seconds(10))
                Issue.record("A cancelled worker continued to publish")
                return 1
            }
        }
        for await _ in events { break }
        let cancelledAt = ContinuousClock.now
        task.cancel()
        do {
            _ = try await task.value
            Issue.record("Cancelled parent returned success")
        } catch {
            #expect(error is CancellationError || (error as? CutAnalysisError) == .cancelled)
        }
        #expect(token.isCancelled)
        #expect(cancelledAt.duration(to: .now) < .seconds(5))
    }

    @Test func workerErrorsReachTheParent() async {
        do {
            let _: Int = try await VideoCutAnalysisWorkExecutor.run(
                priority: .utility, cancellationToken: CutAnalysisCancellationToken()
            ) { throw CutAnalysisError.missingVideoTrack }
            Issue.record("Worker error was swallowed")
        } catch {
            #expect((error as? CutAnalysisError) == .missingVideoTrack)
        }
    }
}
