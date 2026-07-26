import Foundation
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
        continuedProcessing: Bool = false
    ) -> AdaptiveResourceSignals {
        AdaptiveResourceSignals(
            activeProcessorCount: cores,
            performanceTier: tier,
            thermalState: thermal,
            lowPowerModeEnabled: lowPower,
            memoryPressureStage: stage,
            isInteractionCritical: interaction,
            isAppActive: active,
            isContinuedProcessingActive: continuedProcessing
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
        #expect(fair.effectiveTier == .medium)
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

    @Test func seriousThermalCollapsesToSingleBackgroundWorker() {
        let budget = AdaptiveResourceBudgetPolicy.budget(for: signals(cores: 8, thermal: .serious))
        #expect(budget.analysisWorkerCount == 1)
        #expect(budget.analysisTaskPriority == .background)
    }

    @Test func fairThermalHalvesBurstWidth() {
        let budget = AdaptiveResourceBudgetPolicy.budget(for: signals(cores: 8, thermal: .fair))
        #expect(budget.analysisWorkerCount == 3)
        #expect(budget.analysisTaskPriority == .utility)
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
                "AISS_FORCE_RESOURCE_THERMAL": "serious"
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
            for: signals(cores: 8, thermal: .serious)
        )
        let plan = BackgroundMediaExecutionPolicy.plan(
            for: .burnedSubtitleExport,
            budget: budget
        )
        #expect(plan.priority == .background)
        #expect(plan.priorityLabel == "background")
    }
}
