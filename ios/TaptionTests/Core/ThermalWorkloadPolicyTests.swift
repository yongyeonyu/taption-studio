import Foundation
import TaptionCoreEngine
import TaptionSpeechRuntimeKit
import UIKit
import TaptionVideoOutputKit
import Testing
@testable import Taption

/// THM018 — owner rule (2026-10-18): "발열의 경우에 진짜 그 경고 이후에 정말
/// 위험한 수준이 되면 그때 성능을 떨어뜨려." A thermal warning never slows
/// work; `.critical` degrades performance but keeps running; pausing or
/// cancelling is a last resort after a sustained critical stretch.
struct ThermalWorkloadPolicyTests {
    private static let allStates: [ProcessInfo.ThermalState] = [.nominal, .fair, .serious, .critical]

    @Test func ladderDegradesOnlyAtCritical() {
        #expect(ThermalWorkloadPolicy.rung(for: .nominal) == .fullSpeed)
        #expect(ThermalWorkloadPolicy.rung(for: .fair) == .fullSpeed)
        #expect(ThermalWorkloadPolicy.rung(for: .serious) == .fullSpeedWithNotice)
        #expect(ThermalWorkloadPolicy.rung(for: .critical) == .degraded)
        for state in Self.allStates {
            #expect(ThermalWorkloadPolicy.isDegraded(state) == (state == .critical))
            #expect(ThermalWorkloadPolicy.admitsNewOptionalWork(state) == (state != .critical))
            #expect(ThermalWorkloadPolicy.showsNotice(state) == (state == .serious || state == .critical))
            #expect(ThermalWorkloadPolicy.canResumeFromPause(state) == (state != .critical))
        }
    }

    @Test func everyWorkloadKeepsFullSpeedBelowCritical() {
        for workload in ThermalWorkload.allCases {
            for state in [ProcessInfo.ThermalState.nominal, .fair, .serious] {
                let degradation = ThermalWorkloadPolicy.degradation(for: workload, thermalState: state)
                #expect(degradation.isNoop, "\(workload) degrades at \(state)")
            }
        }
    }

    @Test func criticalTurnsEachWorkloadsOwnKnobs() {
        func knobs(_ workload: ThermalWorkload) -> ThermalWorkloadDegradation {
            ThermalWorkloadPolicy.degradation(for: workload, thermalState: .critical)
        }
        for workload in [ThermalWorkload.queueWorker, .whisperRecognition, .cutAnalysis] {
            let d = knobs(workload)
            #expect(d.collapsesToSingleBackgroundWorker)
            #expect(d.checkpointDelayNanoseconds == ThermalWorkloadPolicy.criticalCheckpointDelayNanoseconds)
            #expect(d.refusesNewOptionalWork)
            #expect(d.exportInterFrameDelaySeconds == 0)
            #expect(!d.lowersPerformanceTier)
        }
        let export = knobs(.burnedExport)
        #expect(export.exportInterFrameDelaySeconds == ThermalWorkloadPolicy.criticalExportInterFrameDelaySeconds)
        #expect(!export.collapsesToSingleBackgroundWorker)
        let presentation = knobs(.editorPresentation)
        #expect(presentation.lowersPerformanceTier)
        #expect(presentation.checkpointDelayNanoseconds == 0)
        // The collection cut export has no inner pacing knob yet: it keeps
        // running and relies on the cancel escalation. Pinned so the gap is
        // visible rather than silently assumed.
        #expect(knobs(.collectionCutExport).isNoop)
    }

    @Test func lastResortEscalationNeedsSustainedCritical() {
        let pause = ThermalWorkloadPolicy.criticalPauseEscalationSeconds
        let cancel = ThermalWorkloadPolicy.criticalCancelEscalationSeconds
        #expect(pause > 0)
        #expect(cancel > pause, "cancel (cannot pause) must come after pause")
        #expect(!ThermalWorkloadPolicy.shouldPause(thermalState: .critical, criticalElapsedSeconds: 0))
        #expect(!ThermalWorkloadPolicy.shouldPause(thermalState: .critical, criticalElapsedSeconds: pause - 0.001))
        #expect(ThermalWorkloadPolicy.shouldPause(thermalState: .critical, criticalElapsedSeconds: pause))
        #expect(!ThermalWorkloadPolicy.shouldPause(thermalState: .serious, criticalElapsedSeconds: pause * 10))
        #expect(!ThermalWorkloadPolicy.shouldPause(thermalState: .critical, criticalElapsedSeconds: .nan))
        #expect(!ThermalWorkloadPolicy.shouldCancel(thermalState: .critical, criticalElapsedSeconds: pause))
        #expect(ThermalWorkloadPolicy.shouldCancel(thermalState: .critical, criticalElapsedSeconds: cancel))
        #expect(!ThermalWorkloadPolicy.shouldCancel(thermalState: .fair, criticalElapsedSeconds: cancel))
    }

    // MARK: Package policies follow the same ladder

    @Test func exportThrottlePolicyMatchesTheLadder() {
        let tuning = ExportThermalThrottlePolicy.Tuning()
        #expect(tuning.criticalDelaySec == ThermalWorkloadPolicy.criticalExportInterFrameDelaySeconds)
        #expect(tuning.pauseAfterCriticalSeconds == ThermalWorkloadPolicy.criticalPauseEscalationSeconds)
        for state in Self.allStates {
            let decision = ExportThermalThrottlePolicy.decision(thermalState: state, lowPowerModeEnabled: false)
            #expect((decision != .proceed) == ThermalWorkloadPolicy.isDegraded(state), "\(state)")
            #expect(decision != .pause, "\(state) must not pause before the escalation window")
            #expect(ExportThermalThrottlePolicy.canResumeFromPause(thermalState: state)
                == ThermalWorkloadPolicy.canResumeFromPause(state))
        }
        #expect(ExportThermalThrottlePolicy.decision(
            thermalState: .critical, lowPowerModeEnabled: false,
            criticalElapsedSeconds: ThermalWorkloadPolicy.criticalPauseEscalationSeconds
        ) == .pause)
    }

    @Test func speechRuntimeGovernorThrottlesForHeatOnlyAtCritical() {
        let base = WhisperRecognitionPerformanceProfile.balancedFirstProof
        for state in Self.allStates {
            let decision = WhisperRecognitionResourceGovernor.governedProfile(
                baseProfile: base, modelID: .smallMultilingual,
                playbackActive: false, editActive: false, thermalState: state
            )
            #expect(decision.isThrottled == ThermalWorkloadPolicy.isDegraded(state), "\(state)")
            #expect((decision.policyID == "thermal_throttle") == ThermalWorkloadPolicy.isDegraded(state))
        }
    }

    // MARK: App consumers

    @Test func governorBudgetAndPresentationFollowTheLadder() {
        func signals(_ thermal: ProcessInfo.ThermalState) -> AdaptiveResourceSignals {
            AdaptiveResourceSignals(
                activeProcessorCount: 8, performanceTier: .high, thermalState: thermal,
                lowPowerModeEnabled: false, memoryPressureStage: "normal",
                isInteractionCritical: false, isAppActive: true, isContinuedProcessingActive: false
            )
        }
        let cool = AdaptiveResourceBudgetPolicy.budget(for: signals(.nominal))
        for state in Self.allStates {
            let budget = AdaptiveResourceBudgetPolicy.budget(for: signals(state))
            let degraded = ThermalWorkloadPolicy.isDegraded(state)
            #expect((budget.analysisWorkerCount == 1 && budget.analysisTaskPriority == .background) == degraded, "\(state)")
            if !degraded { #expect(budget.analysisWorkerCount == cool.analysisWorkerCount) }
            #expect((budget.editorPresentationQuality.effectiveTier == .low) == degraded, "\(state)")
            #expect((BackgroundAnalysisCheckpointPolicy.thermalDelayNanoseconds(for: state) > 0) == degraded)
            #expect((AdaptiveResourceRecoveryPolicy.sampledLevel(for: signals(state)) == .critical) == degraded)
        }
        // Memory pressure behaviour is unchanged by the heat ladder.
        var memoryCritical = signals(.nominal)
        memoryCritical.memoryPressureStage = "critical"
        let memoryBudget = AdaptiveResourceBudgetPolicy.budget(for: memoryCritical)
        #expect(memoryBudget.analysisWorkerCount == 1)
        #expect(memoryBudget.cacheSheddingLevel == .purgeAll)
        #expect(AdaptiveResourceRecoveryPolicy.sampledMemoryLevel(for: memoryCritical) == .critical)
    }

    @Test func admissionGatesRefuseOptionalWorkOnlyAtCritical() {
        for state in Self.allStates {
            let admits = ThermalWorkloadPolicy.admitsNewOptionalWork(state)
            #expect(ContentViewModel.whisperMenuPassivePrewarmIsEnabled(isPhone: false, thermalState: state) == admits)
            let profile = Self.padProfile(thermal: state)
            let stt2 = WhisperRecognitionSTT2ExecutionPolicy.decision(
                stt2Enabled: true, fullComparisonRequested: true, internalBuild: true,
                profile: profile, memoryPressureStage: "normal"
            )
            #expect((stt2.mode == .fullComparison) == admits, "\(state)")
            let device = BurnedSubtitleVideoEncodingPolicy.makeDeviceProfile(
                processorCount: 8, physicalMemoryBytes: 8_000_000_000,
                lowPowerModeEnabled: false, thermalStateRawValue: state.rawValue
            )
            #expect((device.tierLabel == "high") == admits, "\(state)")
        }
    }

    @Test func transientDeviceTierDropsForHeatOnlyAtCritical() {
        for state in Self.allStates {
            let profile = Self.padProfile(thermal: state)
            #expect(profile.hardwarePerformanceTier == .high)
            #expect((profile.performanceTier == .medium) == ThermalWorkloadPolicy.isDegraded(state), "\(state)")
        }
    }

    // MARK: Coordinators: degrade first, pause/cancel only after sustained critical

    @Test @MainActor func cancelEscalationWaitsForSustainedCriticalAndResetsOnCooling() {
        var now: TimeInterval = 1_000
        let escalation = ThermalCancelEscalation(now: { now })
        var cancels = 0
        escalation.onCancel = { cancels += 1 }

        escalation.handle(.serious)
        #expect(escalation.criticalSince == nil)
        escalation.handle(.critical)
        #expect(escalation.criticalSince == 1_000)
        now += ThermalWorkloadPolicy.criticalCancelEscalationSeconds - 1
        escalation.escalateIfStillCritical(.critical)
        #expect(cancels == 0, "no cancel before the window")
        now += 1
        escalation.escalateIfStillCritical(.serious)
        #expect(cancels == 0, "a cooled device is never cancelled")
        escalation.escalateIfStillCritical(.critical)
        #expect(cancels == 1)

        escalation.handle(.fair)
        #expect(escalation.criticalSince == nil)
        escalation.escalateIfStillCritical(.critical)
        #expect(cancels == 1, "cooling cleared the window")
    }

    @Test @MainActor func queueCoordinatorDoesNotPauseAtCriticalUntilTheWindowElapses() async throws {
        let fixture = try await QueueFixture.make()
        let c = fixture.coordinator
        var started = false
        c.runner = { _, item, _ in
            started = true
            try await Task.sleep(nanoseconds: 10_000_000_000)
            var completed = item; completed.phase = .completed; return completed
        }
        c.start()
        for _ in 0..<4_000 where !started { await Task.yield(); try await Task.sleep(for: .milliseconds(1)) }
        #expect(started && c.isRunning)

        c.handleThermalStateChange(.critical)
        #expect(c.isRunning, "critical degrades the worker; it does not pause it")
        #expect(c.systemPauseReason == nil)
        #expect(c.thermalCriticalSince != nil)

        // Too early, or already cooled: no pause.
        c.escalateThermalPauseIfStillCritical(.critical)
        #expect(c.systemPauseReason == nil)
        c.handleThermalStateChange(.serious)
        #expect(c.thermalCriticalSince == nil)
        #expect(c.isRunning)

        // Sustained critical: the last resort pauses with the thermal reason.
        c.thermalPauseEscalationSeconds = 0
        c.handleThermalStateChange(.critical)
        c.escalateThermalPauseIfStillCritical(.critical)
        #expect(c.job.phase == .paused)
        #expect(c.systemPauseReason == .thermalCritical)
        #expect(c.message == BatchCaptionQueueStrings.systemPauseThermal)
        await fixture.cleanup()
    }

    // MARK: Source contract: every heat consumer reads the one ladder

    @Test func everyThermalConsumerRoutesThroughTheLadder() throws {
        let consumers = [
            "Taption/Core/Common/Utilities/AdaptiveResourceGovernor.swift",
            "Taption/Core/Common/Utilities/DeviceResourceManager.swift",
            "Taption/Core/Release/Media/VideoCutAnalysisExecutionPolicy.swift",
            "Taption/Core/Release/Export/BurnedSubtitleVideoEncodingPolicy.swift",
            "Taption/Core/Release/Export/ExportThermalPacer.swift",
            "Taption/Core/Release/Export/BurnedSubtitleVideoExportRenderer.swift",
            "Taption/Core/Release/Export/SubtitleVideoExportRenderer.swift",
            "Taption/Core/Release/Speech/Whisper/WhisperRecognitionSkeleton.swift",
            "Taption/Core/Release/Speech/Whisper/WhisperRecognitionSelectiveSTT2Policy.swift",
            "Taption/UI/Common/SubtitleVideoExportThermalNotice.swift",
            "Taption/UI/Common/SharedEditorBottomMenuSTTViews.swift",
            "Taption/UI/Release/ContentViewModel+ManualMediaAnalysis.swift",
            "Taption/UI/Release/ContentViewModel+WhisperMenuRecognition.swift",
            "Taption/UI/Release/Features/BatchCaptionQueue/BatchCaptionQueueCoordinator.swift",
            "Taption/UI/Release/Features/BatchCaptionQueue/CollectionQueueOutputCoordinator.swift",
            "Taption/UI/Release/Features/BatchCaptionQueue/CollectionCutExportCoordinator.swift"
        ]
        // Both export render loops pace through the shared ExportThermalPacer,
        // which itself reads the ladder.
        let pacerRouted: Set<String> = [
            "Taption/Core/Release/Export/BurnedSubtitleVideoExportRenderer.swift",
            "Taption/Core/Release/Export/SubtitleVideoExportRenderer.swift"
        ]
        for path in consumers {
            let source = try Self.sourceText(path)
            let routes = source.contains("ThermalWorkloadPolicy.")
                || source.contains("thermalEscalation.handle(")
                || (pacerRouted.contains(path) && source.contains("ExportThermalPacer"))
            #expect(routes, "\(path) does not read ThermalWorkloadPolicy")
            for forbidden in ["== .serious", "!= .serious", "thermalState != .nominal", "thermalState == .nominal",
                              "currentThermalState == .critical", "thermalStateRawValue < 2"] {
                #expect(!source.contains(forbidden), "\(path) keeps a private heat rule: \(forbidden)")
            }
        }
        // The two package policies cannot import the app; they must compare
        // against `.critical` only.
        for path in [
            "Packages/TaptionVideoOutputKit/Sources/TaptionVideoOutputKit/VideoOutputPolicy.swift",
            "Packages/TaptionSpeechRuntimeKit/Sources/TaptionSpeechRuntimeKit/SpeechRuntimeResourceGovernor.swift",
            "Packages/TaptionSpeechRuntimeKit/Sources/TaptionSpeechRuntimeKit/LocalLLM/LocalLLMRuntime.swift"
        ] {
            let source = try Self.sourceText(path)
            for forbidden in ["== .serious", "!= .serious", "thermalState != .nominal"] {
                #expect(!source.contains(forbidden), "\(path) keeps a private heat rule: \(forbidden)")
            }
        }
    }

    @Test func noOtherAppSourceComparesAgainstAWarningLevel() throws {
        // Any new `thermalState == .serious` style rule outside the audited
        // consumers would reintroduce a before-critical slowdown.
        let root = Self.iosRootURL.appendingPathComponent("Taption", isDirectory: true)
        let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)
        var offenders: [String] = []
        while let url = enumerator?.nextObject() as? URL {
            guard url.pathExtension == "swift", !url.path.contains("/test/") else { continue }
            let source = try String(contentsOf: url, encoding: .utf8)
            for pattern in ["thermalState == .serious", "thermalState != .serious",
                            "thermalState == .fair", "thermalState != .nominal"] where source.contains(pattern) {
                offenders.append("\(url.lastPathComponent): \(pattern)")
            }
        }
        #expect(offenders.isEmpty, "\(offenders)")
    }

    @Test func stt2ThermalReasonNamesTheCriticalLevelInEnglishAndKorean() throws {
        // Read the authored catalog source directly so the pin does not depend
        // on regenerated resources (`build_localization.py write` is the lead's).
        let data = try Data(contentsOf: Self.iosRootURL.deletingLastPathComponent()
            .appendingPathComponent("Language/screens/common.json"))
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let entries = json?["entries"] as? [[String: Any]] ?? []
        let entry = entries.first { $0["variable"] as? String == "sttSTT2CrossValidationThermalReason" }
        #expect(entry?["source"] as? String == AppUIStrings.sttSTT2CrossValidationThermalReason)
        #expect(entry?["eng"] as? String == "Wait until the iPad cools down from its critical thermal state.")
        #expect(entry?["kor"] as? String == "iPad 발열이 위험 단계에서 내려온 뒤에 실행하세요.")
        #expect(!AppUIStrings.sttSTT2CrossValidationThermalReason.contains("nominal"))
    }

    // MARK: Helpers

    private static func padProfile(thermal: ProcessInfo.ThermalState) -> DeviceResourceProfile {
        DeviceResourceManager.currentProfile(
            processInfo: ThermalStubProcessInfo(
                physicalMemory: 12_000_000_000, processorCount: 10, activeProcessorCount: 8,
                lowPowerModeEnabled: false, thermalState: thermal
            ),
            device: ThermalStubDevice(idiom: .pad, systemVersion: "18.0")
        )
    }

    private static func sourceText(_ relativePath: String) throws -> String {
        try String(contentsOf: iosRootURL.appendingPathComponent(relativePath), encoding: .utf8)
    }

    private static var iosRootURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    @MainActor
    private struct QueueFixture {
        let root: URL
        let coordinator: BatchCaptionQueueCoordinator

        static func make() async throws -> QueueFixture {
            let root = FileManager.default.temporaryDirectory
                .appendingPathComponent("thm018-\(UUID().uuidString)", isDirectory: true)
            let folder = root.appendingPathComponent("out", isDirectory: true)
            let project = root.appendingPathComponent("project", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
            let store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("store", isDirectory: true))
            var job = BatchCaptionQueueJob()
            job.settings = settings()
            job.photosOutputFolder = BatchCaptionQueueAccessReference(url: folder)
            job.items = [BatchCaptionQueueItem(
                source: .photos("mock-photo-thm"), displayName: "Clip.mov",
                media: BatchCaptionQueueMediaInfo(duration: 5, fps: 30, width: 1920, height: 1080))]
            try await store.save(job)
            let coordinator = BatchCaptionQueueCoordinator(store: store, usesContinuationLease: false,
                                                           subtitleProjectDirectoryURL: project)
            await coordinator.restoreIfNeeded()
            return QueueFixture(root: root, coordinator: coordinator)
        }

        static func settings() -> BatchCaptionQueueSettings {
            let defaults = TaptionProjectUserSettingsAsset.default
            var editor = EditorInterfaceSettings.factoryDefault
            editor.autoCaptionEnabled = true
            let project = TaptionProjectUserSettingsAsset(
                subtitleStyle: defaults.subtitleStyle,
                editorInterfaceSettings: editor,
                videoCanvasDisplaySettings: defaults.videoCanvasDisplaySettings,
                clipAnalysisPrecisionStep: defaults.clipAnalysisPrecisionStep,
                autoCutBoundaryDuringVADEnabled: defaults.autoCutBoundaryDuringVADEnabled,
                subtitleAutoSnapToCutEnabled: defaults.subtitleAutoSnapToCutEnabled,
                autoCaptionAlignsCutsAndGapsOnStart: defaults.autoCaptionAlignsCutsAndGapsOnStart,
                trackpadDetailSearchRate: defaults.trackpadDetailSearchRate,
                speakerDiarizationEngineID: defaults.speakerDiarizationEngineID
            )
            return BatchCaptionQueueSettings(project: project, audioPipeline: AudioEnhancementPipelineSettings(),
                applyAudioFilter: false, translation: .initial)
        }

        func cleanup() async {
            coordinator.runner = nil
            for _ in 0..<4_000 {
                if !coordinator.isStopping && !coordinator.isRunning { break }
                await Task.yield()
                try? await Task.sleep(for: .milliseconds(1))
            }
            try? FileManager.default.removeItem(at: root)
        }
    }
}

private struct ThermalStubProcessInfo: DeviceResourceProcessInfo {
    let physicalMemory: UInt64
    let processorCount: Int
    let activeProcessorCount: Int
    let lowPowerModeEnabled: Bool
    let thermalState: ProcessInfo.ThermalState
}

private struct ThermalStubDevice: DeviceResourceDevice {
    let idiom: UIUserInterfaceIdiom
    let systemVersion: String
}
