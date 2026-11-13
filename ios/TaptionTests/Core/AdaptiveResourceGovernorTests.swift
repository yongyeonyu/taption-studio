import Foundation
import os
import TaptionVideoOutputKit
import Testing
@testable import Taption

struct AdaptiveResourceGovernorTests {
    private func signals(
        cores: Int = 8,
        tier: DevicePerformanceTier = .high,
        thermal: ProcessInfo.ThermalState = .nominal,
        lowPower: Bool = false,
        stage: String = "normal",
        interaction: Bool = false,
        active: Bool = true,
        continuedProcessing: Bool = false,
        availableMemoryBytes: Int = 0
    ) -> AdaptiveResourceSignals {
        AdaptiveResourceSignals(
            activeProcessorCount: cores,
            performanceTier: tier,
            thermalState: thermal,
            lowPowerModeEnabled: lowPower,
            memoryPressureStage: stage,
            isInteractionCritical: interaction,
            isAppActive: active,
            isContinuedProcessingActive: continuedProcessing,
            sampledAvailableMemoryBytes: availableMemoryBytes
        )
    }

    @Test func idleCoolDeviceBurstsToMaximumWorkers() {
        let budget = AdaptiveResourceBudgetPolicy.budget(for: signals(cores: 8))
        #expect(budget.analysisWorkerCount == 6)
        #expect(budget.analysisTaskPriority == .utility)
        #expect(budget.cacheSheddingLevel == .none)
        #expect(budget.cacheBudgetFraction == 0.25)
        #expect(budget.editorPresentationQuality.effectiveTier == .high)
        #expect(budget.editorPresentationQuality.renderScale == 1)
        #expect(budget.editorPresentationQuality.timelineLODCoalescingMultiplier == 1)
        #expect(budget.editorPresentationQuality.decorativeOverlayEffectsEnabled)
        #expect(budget.editorPresentationQuality.shadowOpacityMultiplier == 1)
        #expect(budget.editorPresentationQuality.preferredWaveformResolution == .high)
        #expect(budget.editorPresentationQuality.preservesMaximumRefreshRate)
    }

    @Test func mediumAndLowTiersReducePresentationWorkWithoutReducingRefresh() {
        let medium = AdaptiveResourceBudgetPolicy.budget(
            for: signals(cores: 6, tier: .medium)
        ).editorPresentationQuality
        let low = AdaptiveResourceBudgetPolicy.budget(
            for: signals(cores: 4, tier: .low)
        ).editorPresentationQuality

        #expect(medium.renderScale == 0.85)
        #expect(medium.timelineLODCoalescingMultiplier == 1.5)
        #expect(!medium.decorativeOverlayEffectsEnabled)
        #expect(medium.shadowOpacityMultiplier == 0.45)
        #expect(medium.preferredWaveformResolution == .standard)
        #expect(medium.preservesMaximumRefreshRate)

        #expect(low.renderScale == 0.70)
        #expect(low.timelineLODCoalescingMultiplier == 2)
        #expect(!low.decorativeOverlayEffectsEnabled)
        #expect(low.shadowOpacityMultiplier == 0)
        #expect(low.preferredWaveformResolution == .low)
        #expect(low.preservesMaximumRefreshRate)
    }

    @Test func thermalPowerAndMemoryTransitionsDegradePresentationThenRecover() {
        let baseline = AdaptiveResourceBudgetPolicy.editorPresentationQuality(
            for: signals(tier: .high)
        )
        let fair = AdaptiveResourceBudgetPolicy.editorPresentationQuality(
            for: signals(tier: .high, thermal: .fair)
        )
        let lowPower = AdaptiveResourceBudgetPolicy.editorPresentationQuality(
            for: signals(tier: .high, lowPower: true)
        )
        let warning = AdaptiveResourceBudgetPolicy.editorPresentationQuality(
            for: signals(tier: .medium, stage: "warning")
        )
        let critical = AdaptiveResourceBudgetPolicy.editorPresentationQuality(
            for: signals(tier: .high, stage: "critical")
        )
        let recovered = AdaptiveResourceBudgetPolicy.editorPresentationQuality(
            for: signals(tier: .high)
        )

        #expect(baseline.effectiveTier == .high)
        // THM018 ladder: heat below `.critical` leaves presentation alone.
        #expect(fair.effectiveTier == .high)
        #expect(AdaptiveResourceBudgetPolicy.editorPresentationQuality(
            for: signals(tier: .high, thermal: .serious)
        ).effectiveTier == .high)
        #expect(AdaptiveResourceBudgetPolicy.editorPresentationQuality(
            for: signals(tier: .high, thermal: .critical)
        ).effectiveTier == .low)
        #expect(lowPower.effectiveTier == .low)
        #expect(warning.effectiveTier == .low)
        #expect(critical.effectiveTier == .low)
        #expect(recovered == baseline)
        #expect(baseline.preservesMaximumRefreshRate)
        #expect(fair.preservesMaximumRefreshRate)
        #expect(lowPower.preservesMaximumRefreshRate)
        #expect(warning.preservesMaximumRefreshRate)
        #expect(critical.preservesMaximumRefreshRate)
        #expect(recovered.preservesMaximumRefreshRate)
    }

    @Test func adaptiveTimelineLODExpandsStaticCoalescingThreshold() {
        #expect(
            SegmentTimelineLowZoomLODWiring.coalescingMinRenderWidth(
                displayScale: 2,
                lodCoalescingMultiplier: 1
            ) == 0.5
        )
        #expect(
            SegmentTimelineLowZoomLODWiring.coalescingMinRenderWidth(
                displayScale: 2,
                lodCoalescingMultiplier: 2
            ) == 1
        )
    }

    @Test func interactionNarrowsWorkersToQuarterOfCores() {
        let budget = AdaptiveResourceBudgetPolicy.budget(for: signals(cores: 8, interaction: true))
        #expect(budget.analysisWorkerCount == 2)
        #expect(budget.analysisTaskPriority == .utility)
    }

    @Test func criticalThermalCollapsesToSingleBackgroundWorker() {
        let budget = AdaptiveResourceBudgetPolicy.budget(for: signals(cores: 8, thermal: .critical))
        #expect(budget.analysisWorkerCount == 1)
        #expect(budget.analysisTaskPriority == .background)
    }

    @Test func fairAndSeriousThermalKeepTheFullBurstWidth() {
        // THM018 (owner rule 2026-10-18): a thermal warning does not slow work.
        let cool = AdaptiveResourceBudgetPolicy.budget(for: signals(cores: 8))
        for thermal in [ProcessInfo.ThermalState.fair, .serious] {
            let budget = AdaptiveResourceBudgetPolicy.budget(for: signals(cores: 8, thermal: thermal))
            #expect(budget.analysisWorkerCount == cool.analysisWorkerCount)
            #expect(budget.analysisWorkerCount == 6)
            #expect(budget.analysisTaskPriority == .utility)
        }
    }

    @Test func lowPowerModeCollapsesToSingleBackgroundWorker() {
        let budget = AdaptiveResourceBudgetPolicy.budget(for: signals(cores: 8, lowPower: true))
        #expect(budget.analysisWorkerCount == 1)
        #expect(budget.analysisTaskPriority == .background)
    }

    @Test func backgroundedAppCollapsesBudget() {
        let budget = AdaptiveResourceBudgetPolicy.budget(for: signals(cores: 8, active: false))
        #expect(budget.analysisWorkerCount == 1)
        #expect(budget.analysisTaskPriority == .background)
    }

    @Test func continuedBackgroundAnalysisKeepsBurstBudget() {
        let budget = AdaptiveResourceBudgetPolicy.budget(
            for: signals(cores: 8, active: false, continuedProcessing: true)
        )
        #expect(budget.analysisWorkerCount == 6)
        #expect(budget.analysisTaskPriority == .utility)
        #expect(budget.cacheSheddingLevel == .none)
    }

    @Test func criticalMemoryStillOverridesContinuedBackgroundAnalysis() {
        let budget = AdaptiveResourceBudgetPolicy.budget(
            for: signals(
                cores: 8,
                stage: "critical",
                active: false,
                continuedProcessing: true
            )
        )
        #expect(budget.analysisWorkerCount == 1)
        #expect(budget.analysisTaskPriority == .background)
        #expect(budget.cacheSheddingLevel == .purgeAll)
    }

    @Test func memoryWarningTrimsCachesAndHalvesWorkers() {
        let budget = AdaptiveResourceBudgetPolicy.budget(for: signals(cores: 8, stage: "warning"))
        #expect(budget.analysisWorkerCount == 3)
        #expect(budget.cacheSheddingLevel == .trimHalf)
        #expect(budget.cacheBudgetFraction == 0.10)
    }

    @Test func memoryCriticalPurgesCachesAndCollapsesWorkers() {
        let budget = AdaptiveResourceBudgetPolicy.budget(for: signals(cores: 8, stage: "critical"))
        #expect(budget.analysisWorkerCount == 1)
        #expect(budget.analysisTaskPriority == .background)
        #expect(budget.cacheSheddingLevel == .purgeAll)
        #expect(budget.cacheBudgetFraction == 0.02)
    }

    @Test func cacheByteBudgetUsesTheSameLiveAvailableMemorySample() {
        let availableBytes = 1_000_000
        let normal = AdaptiveResourceBudgetPolicy.budget(
            for: signals(stage: "normal"),
            sampledAvailableMemoryBytes: availableBytes
        )
        let warning = AdaptiveResourceBudgetPolicy.budget(
            for: signals(stage: "warning"),
            sampledAvailableMemoryBytes: availableBytes
        )
        let critical = AdaptiveResourceBudgetPolicy.budget(
            for: signals(stage: "critical"),
            sampledAvailableMemoryBytes: availableBytes
        )

        #expect(normal.cacheBudgetBytes == 250_000)
        #expect(warning.cacheBudgetBytes == 100_000)
        #expect(critical.cacheBudgetBytes == 20_000)
        #expect(AdaptiveResourceBudgetPolicy.budget(
            for: signals(availableMemoryBytes: availableBytes)
        ).cacheBudgetBytes == 250_000)
        #expect(AdaptiveResourceBudgetPolicy.budget(
            for: signals(availableMemoryBytes: -1)
        ).cacheBudgetBytes == 0)
    }

    @Test func transientRecoveryRequiresTenContinuousNominalSecondsPerStep() {
        var state = AdaptiveResourceRecoveryState(
            appliedLevel: .critical,
            consecutiveNominalSeconds: 0
        )

        state = AdaptiveResourceRecoveryPolicy.updatedState(
            state,
            sampledLevel: .nominal,
            elapsedSeconds: 9.99
        )
        #expect(state.appliedLevel == .critical)

        state = AdaptiveResourceRecoveryPolicy.updatedState(
            state,
            sampledLevel: .warning,
            elapsedSeconds: 1
        )
        #expect(state == AdaptiveResourceRecoveryState(
            appliedLevel: .critical,
            consecutiveNominalSeconds: 0
        ))

        state = AdaptiveResourceRecoveryPolicy.updatedState(
            state,
            sampledLevel: .nominal,
            elapsedSeconds: 10
        )
        #expect(state.appliedLevel == .warning)
        state = AdaptiveResourceRecoveryPolicy.updatedState(
            state,
            sampledLevel: .nominal,
            elapsedSeconds: 10
        )
        #expect(state.appliedLevel == .nominal)
    }

    @Test func transientStressEscalatesImmediatelyAndRecoveryIsStaged() {
        let escalated = AdaptiveResourceRecoveryPolicy.updatedState(
            AdaptiveResourceRecoveryState(
                appliedLevel: .nominal,
                consecutiveNominalSeconds: 0
            ),
            sampledLevel: .critical,
            elapsedSeconds: 0
        )
        #expect(escalated.appliedLevel == .critical)

        let highSignals = signals(tier: .high)
        let critical = AdaptiveResourceBudgetPolicy.editorPresentationQuality(
            for: AdaptiveResourceRecoveryPolicy.effectiveSignals(
                sampled: highSignals,
                appliedLevel: .critical
            )
        )
        let warning = AdaptiveResourceBudgetPolicy.editorPresentationQuality(
            for: AdaptiveResourceRecoveryPolicy.effectiveSignals(
                sampled: highSignals,
                appliedLevel: .warning
            )
        )
        let recovered = AdaptiveResourceBudgetPolicy.editorPresentationQuality(
            for: AdaptiveResourceRecoveryPolicy.effectiveSignals(
                sampled: highSignals,
                appliedLevel: .nominal
            )
        )
        #expect(critical.effectiveTier == .low)
        // THM018: a retained warning is a cooled-down `.fair`, which no longer
        // lowers presentation; only the retained critical rung does.
        #expect(warning.effectiveTier == .high)
        #expect(recovered.effectiveTier == .high)
    }

    @Test func cacheBudgetRecoveryFollowsTheSameCriticalWarningNominalSteps() {
        let nominalSignals = signals(
            tier: .high,
            stage: "normal",
            availableMemoryBytes: 1_000_000
        )
        let critical = AdaptiveResourceBudgetPolicy.budget(
            for: AdaptiveResourceRecoveryPolicy.effectiveSignals(
                sampled: nominalSignals,
                appliedLevel: .critical,
                appliedMemoryLevel: .critical
            )
        )
        let warning = AdaptiveResourceBudgetPolicy.budget(
            for: AdaptiveResourceRecoveryPolicy.effectiveSignals(
                sampled: nominalSignals,
                appliedLevel: .warning,
                appliedMemoryLevel: .warning
            )
        )
        let recovered = AdaptiveResourceBudgetPolicy.budget(
            for: AdaptiveResourceRecoveryPolicy.effectiveSignals(
                sampled: nominalSignals,
                appliedLevel: .nominal
            )
        )

        #expect(critical.cacheBudgetBytes == 20_000)
        #expect(critical.cacheSheddingLevel == .purgeAll)
        #expect(warning.cacheBudgetBytes == 100_000)
        #expect(warning.cacheSheddingLevel == .trimHalf)
        #expect(recovered.cacheBudgetBytes == 250_000)
        #expect(recovered.cacheSheddingLevel == .none)
    }

    @Test func thermalOrPowerRecoveryDoesNotInventMemoryPressure() {
        let effective = AdaptiveResourceRecoveryPolicy.effectiveSignals(
            sampled: signals(
                thermal: .nominal,
                lowPower: false,
                stage: "normal",
                availableMemoryBytes: 1_000_000
            ),
            appliedLevel: .critical,
            appliedMemoryLevel: .nominal
        )
        let budget = AdaptiveResourceBudgetPolicy.budget(for: effective)

        // A retained critical constraint keeps the degraded rung (`.critical`).
        #expect(effective.thermalState == .critical)
        #expect(effective.memoryPressureStage == "normal")
        #expect(budget.analysisWorkerCount == 1)
        #expect(budget.cacheBudgetBytes == 250_000)
    }

    @Test func byteOnlyCacheBudgetMovementIsMaterialAndTrimsOnlyWhenShrinking() {
        let large = AdaptiveResourceBudgetPolicy.budget(
            for: signals(stage: "normal", availableMemoryBytes: 1_000_000)
        )
        let small = AdaptiveResourceBudgetPolicy.budget(
            for: signals(stage: "normal", availableMemoryBytes: 500_000)
        )

        #expect(large.cacheSheddingLevel == small.cacheSheddingLevel)
        #expect(AdaptiveCacheBudgetTransitionPolicy.isMaterial(old: large, new: small))
        #expect(AdaptiveCacheBudgetTransitionPolicy.requiresTrim(old: large, new: small))
        #expect(!AdaptiveCacheBudgetTransitionPolicy.requiresTrim(old: small, new: large))
    }

    @Test func tinyCacheByteDriftKeepsTheLastAppliedCap() {
        let gibibyte = 1_024 * 1_024 * 1_024
        let mebibyte = 1_024 * 1_024
        let applied = AdaptiveResourceBudgetPolicy.budget(
            for: signals(
                stage: "normal",
                availableMemoryBytes: 4 * gibibyte
            )
        )
        let tinyCandidate = AdaptiveResourceBudgetPolicy.budget(
            for: signals(
                stage: "normal",
                availableMemoryBytes: 4 * gibibyte + 16 * mebibyte
            )
        )
        let stabilized = AdaptiveCacheBudgetStabilityPolicy.stabilizedBudget(
            previous: applied,
            candidate: tinyCandidate
        )

        #expect(tinyCandidate.cacheBudgetBytes - applied.cacheBudgetBytes == 4 * mebibyte)
        #expect(stabilized.cacheBudgetBytes == applied.cacheBudgetBytes)
        #expect(!AdaptiveCacheBudgetTransitionPolicy.isMaterial(old: applied, new: stabilized))
    }

    @Test func ignoredCacheDriftAccumulatesAgainstTheAppliedCapUntilMaterial() {
        let gibibyte = 1_024 * 1_024 * 1_024
        let mebibyte = 1_024 * 1_024
        let baseAvailable = 4 * gibibyte
        let base = AdaptiveResourceBudgetPolicy.budget(
            for: signals(stage: "normal", availableMemoryBytes: baseAvailable)
        )
        var applied = base

        for availableDelta in [16, 32, 64] {
            let candidate = AdaptiveResourceBudgetPolicy.budget(
                for: signals(
                    stage: "normal",
                    availableMemoryBytes: baseAvailable + availableDelta * mebibyte
                )
            )
            applied = AdaptiveCacheBudgetStabilityPolicy.stabilizedBudget(
                previous: applied,
                candidate: candidate
            )
            #expect(applied.cacheBudgetBytes == base.cacheBudgetBytes)
        }

        let materialCandidate = AdaptiveResourceBudgetPolicy.budget(
            for: signals(
                stage: "normal",
                availableMemoryBytes: baseAvailable + 96 * mebibyte
            )
        )
        applied = AdaptiveCacheBudgetStabilityPolicy.stabilizedBudget(
            previous: applied,
            candidate: materialCandidate
        )

        #expect(applied.cacheBudgetBytes == materialCandidate.cacheBudgetBytes)
        #expect(applied.cacheBudgetBytes - base.cacheBudgetBytes == 24 * mebibyte)
    }

    @Test func cacheStageChangeAppliesImmediatelyEvenWhenByteCapIsEqual() {
        let normal = AdaptiveResourceBudgetPolicy.budget(
            for: signals(
                stage: "normal",
                availableMemoryBytes: 1_000_000_000
            )
        )
        let warning = AdaptiveResourceBudgetPolicy.budget(
            for: signals(
                stage: "warning",
                availableMemoryBytes: 2_500_000_000
            )
        )
        let stabilized = AdaptiveCacheBudgetStabilityPolicy.stabilizedBudget(
            previous: normal,
            candidate: warning
        )

        #expect(normal.cacheBudgetBytes == warning.cacheBudgetBytes)
        #expect(AdaptiveCacheBudgetStabilityPolicy.shouldApplyCacheBudget(
            previous: normal,
            candidate: warning
        ))
        #expect(AdaptiveCacheBudgetTransitionPolicy.isMaterial(
            old: normal,
            new: stabilized
        ))
        #expect(stabilized.cacheSheddingLevel == .trimHalf)
        #expect(stabilized.cacheBudgetFraction == 0.10)
    }

    @Test func cacheByteDriftUsesEightMiBAbsoluteFloor() {
        let mebibyte = 1_024 * 1_024
        let baseAvailable = 400 * mebibyte
        let base = AdaptiveResourceBudgetPolicy.budget(
            for: signals(stage: "normal", availableMemoryBytes: baseAvailable)
        )
        let sevenMiBCandidate = AdaptiveResourceBudgetPolicy.budget(
            for: signals(
                stage: "normal",
                availableMemoryBytes: baseAvailable + 28 * mebibyte
            )
        )
        let eightMiBCandidate = AdaptiveResourceBudgetPolicy.budget(
            for: signals(
                stage: "normal",
                availableMemoryBytes: baseAvailable + 32 * mebibyte
            )
        )

        #expect(AdaptiveCacheBudgetStabilityPolicy.materialDeltaBytes(
            appliedCacheBudgetBytes: base.cacheBudgetBytes
        ) == 8 * mebibyte)
        #expect(!AdaptiveCacheBudgetStabilityPolicy.shouldApplyCacheBudget(
            previous: base,
            candidate: sevenMiBCandidate
        ))
        #expect(AdaptiveCacheBudgetStabilityPolicy.shouldApplyCacheBudget(
            previous: base,
            candidate: eightMiBCandidate
        ))
    }

    @Test func commonBackgroundCheckpointPollFitsInsideSynchronousWorkBudget() {
        #expect(BackgroundAnalysisCheckpointPolicy.pollNanoseconds == 4_000_000)
        #expect(BackgroundAnalysisCheckpointPolicy.pollSeconds == 0.004)
        #expect(
            BackgroundAnalysisCheckpointPolicy.pollSeconds
                < InteractionFrameBudgetPolicy.budgetMilliseconds(
                    displayFPS: 120
                ) / 1_000
        )
    }

    @Test func thermalCheckpointPacingOnlySlowsCriticalAnalysis() {
        let nominal = BackgroundAnalysisCheckpointPolicy.thermalDelayNanoseconds(
            for: .nominal
        )
        let fair = BackgroundAnalysisCheckpointPolicy.thermalDelayNanoseconds(
            for: .fair
        )
        let serious = BackgroundAnalysisCheckpointPolicy.thermalDelayNanoseconds(
            for: .serious
        )
        let critical = BackgroundAnalysisCheckpointPolicy.thermalDelayNanoseconds(
            for: .critical
        )

        #expect(nominal == 0)
        #expect(fair == 0)
        #expect(serious == 0)
        #expect(critical > BackgroundAnalysisCheckpointPolicy.pollNanoseconds)
        #expect(critical == ThermalWorkloadPolicy.criticalCheckpointDelayNanoseconds)
    }

    @Test func thermalCheckpointPacingFollowsRetainedRecoverySeverity() {
        let sampledNominal = signals(thermal: .nominal)
        let retainedCritical = AdaptiveResourceRecoveryPolicy.effectiveSignals(
            sampled: sampledNominal,
            appliedLevel: .critical
        )
        let retainedWarning = AdaptiveResourceRecoveryPolicy.effectiveSignals(
            sampled: sampledNominal,
            appliedLevel: .warning
        )

        #expect(retainedCritical.thermalState == .critical)
        #expect(
            BackgroundAnalysisCheckpointPolicy.thermalDelayNanoseconds(
                for: retainedCritical.thermalState
            ) == BackgroundAnalysisCheckpointPolicy.criticalThermalDelayNanoseconds
        )
        #expect(retainedWarning.thermalState == .fair)
        #expect(
            BackgroundAnalysisCheckpointPolicy.thermalDelayNanoseconds(
                for: retainedWarning.thermalState
            ) == 0
        )
    }

    @Test func thermalCheckpointCancellationStopsTheDelay() async {
        let task = Task {
            do {
                try await BackgroundAnalysisCheckpointPolicy.checkpoint(
                    thermalState: .critical
                )
                return false
            } catch {
                return Task.isCancelled
            }
        }

        await Task.yield()
        task.cancel()
        #expect(await task.value)
    }

    @Test func dualCoreDeviceKeepsMinimumBurstWidthAndInteractionFloor() {
        let idle = AdaptiveResourceBudgetPolicy.budget(for: signals(cores: 2))
        #expect(idle.analysisWorkerCount == 2)
        let interacting = AdaptiveResourceBudgetPolicy.budget(for: signals(cores: 2, interaction: true))
        #expect(interacting.analysisWorkerCount == 1)
    }

    @Test func memoryStageNormalizationMapsUnknownToNormal() {
        #expect(AdaptiveResourceBudgetPolicy.normalizedMemoryStage("critical") == "critical")
        #expect(AdaptiveResourceBudgetPolicy.normalizedMemoryStage("WARNING") == "warning")
        #expect(AdaptiveResourceBudgetPolicy.normalizedMemoryStage("urgent") == "warning")
        #expect(AdaptiveResourceBudgetPolicy.normalizedMemoryStage("whatever") == "normal")
    }

    @Test func forcedStageParsersAcceptKnownValuesOnly() {
        #expect(AdaptiveResourceBudgetPolicy.forcedMemoryStage(fromEnvironment: "critical") == "critical")
        #expect(AdaptiveResourceBudgetPolicy.forcedMemoryStage(fromEnvironment: "Warning") == "warning")
        #expect(AdaptiveResourceBudgetPolicy.forcedMemoryStage(fromEnvironment: "bogus") == nil)
        #expect(AdaptiveResourceBudgetPolicy.forcedMemoryStage(fromEnvironment: nil) == nil)
        #expect(AdaptiveResourceBudgetPolicy.forcedMemoryStage(fromEnvironment: "") == nil)
        #expect(AdaptiveResourceBudgetPolicy.forcedThermalState(fromEnvironment: "serious") == .serious)
        #expect(AdaptiveResourceBudgetPolicy.forcedThermalState(fromEnvironment: "NOMINAL") == .nominal)
        #expect(AdaptiveResourceBudgetPolicy.forcedThermalState(fromEnvironment: "hot") == nil)
    }

    @Test func governorForcedStageOverridesSampledSignals() {
        let governor = AdaptiveResourceGovernor(
            environment: ["AISS_FORCE_RESOURCE_STAGE": "critical"]
        )
        let budget = governor.currentBudget
        #expect(budget.cacheSheddingLevel == .purgeAll)
        #expect(budget.cacheBudgetFraction == 0.02)
        #expect(budget.analysisWorkerCount == 1)
        #expect(budget.analysisTaskPriority == .background)
    }

    @Test func governorForcedThermalOverridesSampledSignals() {
        let governor = AdaptiveResourceGovernor(
            environment: [
                "AISS_FORCE_RESOURCE_STAGE": "normal",
                "AISS_FORCE_RESOURCE_THERMAL": "critical"
            ]
        )
        #expect(governor.currentBudget.analysisWorkerCount == 1)
        #expect(governor.currentBudget.analysisTaskPriority == .background)
    }

    @Test func governorCurrentThermalStateReflectsForcedOverride() {
        // The mid-export thermal throttle (ExportThermalThrottlePolicy) reads
        // `currentThermalState`. Device automation forces a state via
        // AISS_FORCE_RESOURCE_THERMAL to exercise the throttle without physically
        // overheating; this locks that the accessor surfaces the forced value.
        let cases: [(String, ProcessInfo.ThermalState)] = [
            ("nominal", .nominal),
            ("fair", .fair),
            ("serious", .serious),
            ("critical", .critical)
        ]
        for (value, expected) in cases {
            let governor = AdaptiveResourceGovernor(
                environment: ["AISS_FORCE_RESOURCE_THERMAL": value]
            )
            #expect(governor.currentThermalState == expected)
        }
    }

    @Test func backgroundAnalysisGateRetainsIndependentGestureSourcesUntilAllEnd() {
        let gate = BackgroundAnalysisInteractionGate()
        #expect(!gate.isInteractionActive)

        gate.setActive(true, for: .drag, source: "timeline_drag")
        gate.setActive(true, for: .scrub, source: "subtitle_editor_scroll")
        #expect(gate.isInteractionActive)

        gate.setActive(false, for: .drag, source: "timeline_drag")
        #expect(gate.isInteractionActive)

        gate.setActive(false, for: .scrub, source: "subtitle_editor_scroll")
        #expect(!gate.isInteractionActive)

        gate.setActive(true, for: .playback, source: "playback")
        #expect(!gate.isInteractionActive)
        #expect(gate.currentActiveKinds.isEmpty)
        gate.setActive(false, for: .playback, source: "playback")
        #expect(!gate.isInteractionActive)
    }

    @Test func interactionGateNotifiesOnlyAggregateSourceCountTransitions() {
        final class Recorder: @unchecked Sendable {
            let values = OSAllocatedUnfairLock(initialState: [Bool]())
        }
        let recorder = Recorder()
        let gate = BackgroundAnalysisInteractionGate { isActive in
            recorder.values.withLock { $0.append(isActive) }
        }

        gate.setActive(true, for: .drag, source: "touch")
        gate.setActive(true, for: .scrub, source: "trackpad")
        gate.setActive(false, for: .drag, source: "touch")
        #expect(recorder.values.withLock { $0 } == [true])
        gate.setActive(false, for: .scrub, source: "trackpad")
        #expect(recorder.values.withLock { $0 } == [true, false])
    }

    // MARK: Interaction-critical settle hold

    /// Drives the governor's hold wakes without real time.
    private final class ManualInteractionHoldClock: @unchecked Sendable {
        private struct Wake: Sendable {
            let fireAtUptime: TimeInterval
            let fire: @Sendable () -> Void
        }

        private let uptime = OSAllocatedUnfairLock(initialState: TimeInterval(1_000))
        private let wakes = OSAllocatedUnfairLock(initialState: [Wake]())

        var now: TimeInterval { uptime.withLock { $0 } }
        var pendingWakeCount: Int { wakes.withLock { $0.count } }

        func schedule(
            afterSeconds seconds: TimeInterval,
            fire: @escaping @Sendable () -> Void
        ) {
            let fireAtUptime = now + seconds
            wakes.withLock {
                $0.append(Wake(fireAtUptime: fireAtUptime, fire: fire))
            }
        }

        /// Advances the clock, then fires every wake whose deadline arrived.
        func advance(bySeconds seconds: TimeInterval) {
            uptime.withLock { $0 += seconds }
            let current = now
            let due = wakes.withLock { pending -> [Wake] in
                let due = pending.filter { $0.fireAtUptime <= current }
                pending.removeAll { $0.fireAtUptime <= current }
                return due
            }
            for wake in due { wake.fire() }
        }
    }

    private func governorWithManualHoldClock(
        _ clock: ManualInteractionHoldClock
    ) -> AdaptiveResourceGovernor {
        AdaptiveResourceGovernor(
            environment: [
                "AISS_FORCE_RESOURCE_STAGE": "normal",
                "AISS_FORCE_RESOURCE_THERMAL": "nominal"
            ],
            interactionHoldClock: { clock.now },
            interactionHoldScheduler: { seconds, fire in
                clock.schedule(afterSeconds: seconds, fire: fire)
            }
        )
    }

    /// Replays a touch burst through the pure policy and returns the published
    /// interaction-critical changes with their suppressed-toggle counts.
    private func replayInteractionBurst(
        gapSecondsBetweenTouches: [TimeInterval],
        settleSeconds: TimeInterval
    ) -> (publishes: [Bool], suppressed: [Int]) {
        var state = AdaptiveInteractionCriticalHoldPolicy.State()
        var now: TimeInterval = 100
        var armedWakeUptime: TimeInterval?
        var publishes: [Bool] = []
        var suppressed: [Int] = []

        func apply(_ event: AdaptiveInteractionCriticalHoldPolicy.Event) {
            let decision = AdaptiveInteractionCriticalHoldPolicy.decide(
                state: state,
                event: event,
                now: now
            )
            state = decision.state
            if let publishesCritical = decision.publishesCritical {
                publishes.append(publishesCritical)
                suppressed.append(decision.publishedSuppressedToggleCount)
            }
            if let seconds = decision.schedulesWakeAfterSeconds {
                armedWakeUptime = now + seconds
            }
        }

        func advance(toUptime target: TimeInterval) {
            while let wake = armedWakeUptime, wake <= target {
                now = wake
                armedWakeUptime = nil
                apply(.holdWakeFired)
            }
            now = max(now, target)
        }

        apply(.interactionBegan)
        for gapSeconds in gapSecondsBetweenTouches {
            apply(.interactionEnded)
            advance(toUptime: now + gapSeconds)
            apply(.interactionBegan)
        }
        apply(.interactionEnded)
        advance(toUptime: now + settleSeconds)
        return (publishes, suppressed)
    }

    @Test func interactionCriticalEntryPublishesImmediatelyWithoutArmingAWake() {
        let decision = AdaptiveInteractionCriticalHoldPolicy.decide(
            state: AdaptiveInteractionCriticalHoldPolicy.State(),
            event: .interactionBegan,
            now: 10
        )

        #expect(decision.publishesCritical == true)
        #expect(decision.publishedSuppressedToggleCount == 0)
        #expect(decision.state.isCritical)
        #expect(decision.state.exitDeadlineUptime == nil)
        #expect(decision.schedulesWakeAfterSeconds == nil)
    }

    @Test func interactionCriticalReEntryIdleEndAndStaleWakeDoNothing() {
        let idle = AdaptiveInteractionCriticalHoldPolicy.State()
        let idleEnd = AdaptiveInteractionCriticalHoldPolicy.decide(
            state: idle,
            event: .interactionEnded,
            now: 5
        )
        #expect(idleEnd.state == idle)
        #expect(idleEnd.publishesCritical == nil)
        #expect(idleEnd.schedulesWakeAfterSeconds == nil)

        let live = AdaptiveInteractionCriticalHoldPolicy.State(isCritical: true)
        let reEnter = AdaptiveInteractionCriticalHoldPolicy.decide(
            state: live,
            event: .interactionBegan,
            now: 6
        )
        #expect(reEnter.publishesCritical == nil)
        #expect(reEnter.schedulesWakeAfterSeconds == nil)
        #expect(reEnter.state.isCritical)

        let staleWake = AdaptiveInteractionCriticalHoldPolicy.decide(
            state: live,
            event: .holdWakeFired,
            now: 7
        )
        #expect(staleWake.publishesCritical == nil)
        #expect(staleWake.schedulesWakeAfterSeconds == nil)
        #expect(staleWake.state.isCritical)
    }

    @Test func interactionCriticalHoldCollapsesAGestureBurstToOneEnterAndOneExit() {
        // Gap sample from build 34 portrait session 55E074CA (min 2 ms,
        // p50 194 ms, p75 431 ms, p90 809 ms): every one of these republished
        // the budget and resampled memory before the settle hold existed.
        let result = replayInteractionBurst(
            gapSecondsBetweenTouches: [0.002, 0.014, 0.018, 0.080, 0.194, 0.431, 0.809],
            settleSeconds: AdaptiveInteractionCriticalHoldPolicy.exitHoldSeconds + 0.05
        )

        #expect(result.publishes == [true, false])
        #expect(result.suppressed == [0, 15])
    }

    @Test func interactionCriticalHoldStillReleasesAfterATrueIdleGap() {
        let hold = AdaptiveInteractionCriticalHoldPolicy.exitHoldSeconds
        let result = replayInteractionBurst(
            gapSecondsBetweenTouches: [hold + 0.25],
            settleSeconds: hold + 0.05
        )

        #expect(result.publishes == [true, false, true, false])
        #expect(result.suppressed == [0, 1, 0, 1])
    }

    @Test func interactionCriticalHoldExtendsFromTheLastEndAndReArmsOneWake() {
        let hold = AdaptiveInteractionCriticalHoldPolicy.exitHoldSeconds
        let firstEnd = AdaptiveInteractionCriticalHoldPolicy.decide(
            state: AdaptiveInteractionCriticalHoldPolicy.State(isCritical: true),
            event: .interactionEnded,
            now: 100
        )
        #expect(firstEnd.publishesCritical == nil)
        #expect(firstEnd.schedulesWakeAfterSeconds == hold)
        #expect(firstEnd.state.exitDeadlineUptime == 100 + hold)

        let reBegin = AdaptiveInteractionCriticalHoldPolicy.decide(
            state: firstEnd.state,
            event: .interactionBegan,
            now: 100.2
        )
        #expect(reBegin.publishesCritical == nil)
        #expect(reBegin.schedulesWakeAfterSeconds == nil)
        #expect(reBegin.state.exitDeadlineUptime == nil)

        let secondEnd = AdaptiveInteractionCriticalHoldPolicy.decide(
            state: reBegin.state,
            event: .interactionEnded,
            now: 100.4
        )
        #expect(secondEnd.state.exitDeadlineUptime == 100.4 + hold)
        // The wake armed by the first end is still outstanding; never stack a
        // second one.
        #expect(secondEnd.schedulesWakeAfterSeconds == nil)

        let earlyWake = AdaptiveInteractionCriticalHoldPolicy.decide(
            state: secondEnd.state,
            event: .holdWakeFired,
            now: 100 + hold
        )
        #expect(earlyWake.publishesCritical == nil)
        #expect(abs((earlyWake.schedulesWakeAfterSeconds ?? 0) - 0.4) < 0.001)

        let settledWake = AdaptiveInteractionCriticalHoldPolicy.decide(
            state: earlyWake.state,
            event: .holdWakeFired,
            now: 100.4 + hold
        )
        #expect(settledWake.publishesCritical == false)
        #expect(settledWake.publishedSuppressedToggleCount == 3)
        #expect(!settledWake.state.isCritical)
        #expect(settledWake.state.suppressedToggleCount == 0)
    }

    @Test func interactionCriticalSettleHoldMatchesTheMeasuredToggleEvidence() {
        let hold = AdaptiveInteractionCriticalHoldPolicy.exitHoldSeconds
        // Build 34 portrait session 55E074CA: 92 interaction-critical budget
        // republishes in 43 s. Replaying that exact toggle stream settles to 20
        // publishes at 0.5 s, 16 at 0.75 s and 14 at 0.9 s-1.5 s: one second is
        // the left edge of that plateau, so a longer hold throttles background
        // width for nothing.
        #expect(hold == 1)
        // Covers the measured p90 inter-toggle gap so a continuous editing
        // burst produces exactly one enter and one exit.
        #expect(hold > 0.809)
        // Stays a tenth of the staged recovery window it must not perturb.
        #expect(hold <= AdaptiveResourceRecoveryPolicy.sustainedNominalSeconds / 10)

        let saturated = AdaptiveInteractionCriticalHoldPolicy.decide(
            state: AdaptiveInteractionCriticalHoldPolicy.State(
                isCritical: true,
                suppressedToggleCount: AdaptiveInteractionCriticalHoldPolicy
                    .maximumSuppressedToggleCount
            ),
            event: .interactionBegan,
            now: 1
        )
        #expect(
            saturated.state.suppressedToggleCount
                == AdaptiveInteractionCriticalHoldPolicy.maximumSuppressedToggleCount
        )
    }

    @Test func governorInteractionSourcesYieldSynchronouslyAndRecoverAfterTheHold() {
        let clock = ManualInteractionHoldClock()
        let governor = governorWithManualHoldClock(clock)
        let idleWorkers = governor.currentBudget.analysisWorkerCount

        governor.noteInteractionCritical(true, source: "touch")
        #expect(governor.currentBudget.analysisWorkerCount <= 2)
        governor.noteInteractionCritical(true, source: "playback")
        governor.noteInteractionCritical(false, source: "touch")
        #expect(governor.currentBudget.analysisWorkerCount <= 2)

        #expect(!governor.isInteractionCriticalByExitHoldOnly)
        governor.noteInteractionCritical(false, source: "playback")
        #expect(governor.currentBudget.analysisWorkerCount <= 2)
        #expect(governor.isInteractionCriticalByExitHoldOnly)
        clock.advance(
            bySeconds: AdaptiveInteractionCriticalHoldPolicy.exitHoldSeconds / 2
        )
        #expect(governor.currentBudget.analysisWorkerCount <= 2)

        clock.advance(
            bySeconds: AdaptiveInteractionCriticalHoldPolicy.exitHoldSeconds
        )
        #expect(governor.currentBudget.analysisWorkerCount == idleWorkers)
        #expect(!governor.isInteractionCriticalByExitHoldOnly)
        #expect(clock.pendingWakeCount == 0)
    }

    @Test func governorGestureBurstKeepsOneCriticalWindowAndReportsSuppressedToggles() {
        let clock = ManualInteractionHoldClock()
        let governor = governorWithManualHoldClock(clock)
        let idleWorkers = governor.currentBudget.analysisWorkerCount

        governor.noteInteractionCritical(true, source: "touch")
        #expect(governor.currentBudget.analysisWorkerCount <= 2)
        #expect(governor.lastPublishedSuppressedInteractionToggles == 0)

        for gapSeconds in [0.002, 0.018, 0.194, 0.431] {
            governor.noteInteractionCritical(false, source: "touch")
            clock.advance(bySeconds: gapSeconds)
            governor.noteInteractionCritical(true, source: "touch")
            #expect(governor.currentBudget.analysisWorkerCount <= 2)
        }
        governor.noteInteractionCritical(false, source: "touch")

        // The wake armed by the first end fires inside the extended window and
        // re-arms itself instead of releasing.
        clock.advance(bySeconds: 0.4)
        #expect(governor.currentBudget.analysisWorkerCount <= 2)

        clock.advance(bySeconds: AdaptiveInteractionCriticalHoldPolicy.exitHoldSeconds)
        #expect(governor.currentBudget.analysisWorkerCount == idleWorkers)
        #expect(governor.lastPublishedSuppressedInteractionToggles == 9)
        #expect(clock.pendingWakeCount == 0)
    }

    @Test func cacheTrimRegistryFiresRegisteredTrimsAndHonorsUnregister() {
        final class Recorder: @unchecked Sendable {
            var levels: [AdaptiveCacheSheddingLevel] = []
        }
        let governor = AdaptiveResourceGovernor(
            environment: ["AISS_FORCE_RESOURCE_STAGE": "normal"]
        )
        let recorder = Recorder()
        let token = governor.register(cacheTrimLabel: "test_cache") { level in
            recorder.levels.append(level)
        }

        governor.notifySheddingSynchronously(.trimHalf)
        #expect(recorder.levels == [.trimHalf])

        governor.unregister(cacheTrimToken: token)
        governor.notifySheddingSynchronously(.purgeAll)
        #expect(recorder.levels == [.trimHalf])
    }

    @Test func governorRetainsInstalledHardwareTierAcrossSignalRefreshes() {
        let governor = AdaptiveResourceGovernor(
            environment: [
                "AISS_FORCE_RESOURCE_STAGE": "normal",
                "AISS_FORCE_RESOURCE_THERMAL": "nominal"
            ],
            performanceTier: .low
        )

        #expect(governor.currentBudget.editorPresentationQuality.effectiveTier == .low)

        governor.noteBaselinePerformanceTier(.high)

        #expect(governor.currentBudget.editorPresentationQuality.effectiveTier == .high)
    }

    @Test func sheddingLevelsAreOrdered() {
        #expect(AdaptiveCacheSheddingLevel.none < AdaptiveCacheSheddingLevel.trimHalf)
        #expect(AdaptiveCacheSheddingLevel.trimHalf < AdaptiveCacheSheddingLevel.purgeAll)
    }

    @Test func waveformWarningTrimsOldestHalfWithoutBecomingAPurge() {
        #expect(
            WaveformMemoryCacheSheddingPolicy.removalCount(
                entryCount: 8,
                level: .none
            ) == 0
        )
        #expect(
            WaveformMemoryCacheSheddingPolicy.removalCount(
                entryCount: 8,
                level: .trimHalf
            ) == 4
        )
        #expect(
            WaveformMemoryCacheSheddingPolicy.removalCount(
                entryCount: 7,
                level: .trimHalf
            ) == 3
        )
        #expect(
            WaveformMemoryCacheSheddingPolicy.removalCount(
                entryCount: 8,
                level: .purgeAll
            ) == 8
        )
    }

    @Test func coolNonRealtimeExportUsesUtilityPriority() {
        let budget = AdaptiveResourceBudgetPolicy.budget(for: signals(cores: 8))
        for workKind in [
            BackgroundMediaWorkKind.subtitleOnlyExport,
            .burnedSubtitleExport
        ] {
            let plan = BackgroundMediaExecutionPolicy.plan(
                for: workKind,
                budget: budget
            )
            #expect(plan.workKind == workKind)
            #expect(plan.priority == .utility)
            #expect(plan.priorityLabel == "utility")
        }
    }

    @Test func stressedNonRealtimeExportUsesBackgroundPriority() {
        let budget = AdaptiveResourceBudgetPolicy.budget(
            for: signals(cores: 8, thermal: .critical)
        )
        let plan = BackgroundMediaExecutionPolicy.plan(
            for: .burnedSubtitleExport,
            budget: budget
        )
        #expect(plan.priority == .background)
        #expect(plan.priorityLabel == "background")
    }
}
