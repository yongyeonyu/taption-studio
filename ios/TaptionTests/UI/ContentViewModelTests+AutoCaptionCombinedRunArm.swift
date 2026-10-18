import AVFoundation
import Foundation
import TaptionSpeechPolicy
import Testing
@testable import Taption

/// The merged menu owns one explicit sequential coordinator. It publishes the
/// complete plan synchronously, then reports an unavailable stage and continues
/// to every later enabled stage without a hidden speaker-recognition arm.
@MainActor
struct AutoCaptionCombinedRunLifecycleTests {
    @Test func confirmedEmptyVADSkipsEveryDownstreamStageWithoutStartingEngines() async {
        let recorder = AutomationEventRecorder()
        let worker = ContentViewModel(previewMode: false, batchCaptionQueueWorker: true,
            automationLogger: { recorder.append($0, fields: $1) })
        worker.waveformSpeechRegionLoadState = .empty(requestID: UUID(), detectorLabel: "VAD")
        var started: [AutoCaptionMenuRunStage] = []
        var checkpoints: [AutoCaptionMenuRunStage] = []
        worker.startCombinedAutoCaptionMenuRun(
            stagesOverride: [.vad, .autoCaption, .cutAnalysis, .speakerRecognition, .translation],
            completedStages: [.vad], stopsAfterFailure: true, skipsEmptySpeechConsumers: true,
            onStageWillStart: { started.append($0) }, onStageCompleted: { checkpoints.append($0) })
        await waitForViewModelTasks(until: { worker.combinedAutoCaptionMenuRunTask == nil })
        #expect(started.isEmpty)
        #expect(checkpoints == [.autoCaption, .cutAnalysis, .speakerRecognition, .translation])
        #expect(worker.autoCaptionMenuRunState.failures.isEmpty)
        let skipped = recorder.events.filter { $0.0 == "caption_queue_stage_skipped" }
        #expect(skipped.count == 4 && skipped.allSatisfy { $0.1["status"] == .string("not_run") })
    }

    @Test func verifiedEmptyVADCheckpointSkipsResumedEnginesAfterMediaAttach() async {
        let worker = ContentViewModel(previewMode: false, batchCaptionQueueWorker: true)
        worker.waveformSpeechRegionLoadState = .idle
        var started: [AutoCaptionMenuRunStage] = []
        worker.startCombinedAutoCaptionMenuRun(
            stagesOverride: [.vad, .autoCaption, .cutAnalysis, .speakerRecognition, .translation],
            completedStages: [.vad], stopsAfterFailure: true, skipsEmptySpeechConsumers: true,
            queueHasVerifiedEmptyVADCheckpoint: true, onStageWillStart: { started.append($0) })
        await waitForViewModelTasks(until: { worker.combinedAutoCaptionMenuRunTask == nil })
        #expect(started.isEmpty && worker.autoCaptionMenuRunState.failures.isEmpty)
        #expect(worker.autoCaptionMenuRunState.completedStages ==
            [.vad, .autoCaption, .cutAnalysis, .speakerRecognition, .translation])
    }

    @Test func missingAudioSkipsVADAndModelsWhilePreservingExistingCaptions() async {
        let worker = ContentViewModel(previewMode: false, batchCaptionQueueWorker: true)
        worker.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "User caption")]
        var starts = 0
        worker.startCombinedAutoCaptionMenuRun(stagesOverride: [.vad, .autoCaption, .cutAnalysis],
            skipsEmptySpeechConsumers: true, queueHasNoAudioTrack: true,
            onStageWillStart: { _ in starts += 1 })
        await waitForViewModelTasks(until: { worker.combinedAutoCaptionMenuRunTask == nil })
        #expect(starts == 0 && worker.autoCaptionMenuRunState.failures.isEmpty)
        #expect(worker.autoCaptionMenuRunState.completedStages == [.vad, .autoCaption, .cutAnalysis])
        #expect(worker.subtitles.map(\.text) == ["User caption"])
    }

    @Test func failedOrUnstartedVADIsNotNoSpeechSuccess() async {
        let worker = ContentViewModel(previewMode: false, batchCaptionQueueWorker: true)
        worker.waveformSpeechRegionLoadState = .idle
        var starts = 0
        worker.startCombinedAutoCaptionMenuRun(stagesOverride: [.autoCaption], completedStages: [.vad],
            stopsAfterFailure: true, skipsEmptySpeechConsumers: true,
            onStageWillStart: { _ in starts += 1 })
        await waitForViewModelTasks(until: { worker.combinedAutoCaptionMenuRunTask == nil })
        #expect(starts == 1 && !worker.autoCaptionMenuRunState.failures.isEmpty)
    }
    @Test func queueCutAnalysisOnBatteryReachesSourceValidationWithoutPowerFailure() {
        let worker = ContentViewModel(previewMode: false, batchCaptionQueueWorker: true)
        #expect(!worker.startVideoClipAnalysisDetection(intent: .editedQueueReanalysis, powerRoute: .battery))
        #expect(worker.cutBoundaryDetectionLastStatus == "clip_analysis_skipped")
        let foreground = ContentViewModel(previewMode: false)
        #expect(!foreground.startVideoClipAnalysisDetection(intent: .standaloneManual, powerRoute: .battery))
        #expect(foreground.statusMessage == AppUIStrings.cutAnalysisExternalPowerRequiredMessage)
    }

    @Test func missingQueueMediaOnBatteryIsNotReportedAsExternalPowerFailure() async {
        let worker = ContentViewModel(previewMode: false, batchCaptionQueueWorker: true)
        // AutoCaptionMergedMenuTests persists silenceCutSplitEnabled=true to
        // UserDefaults.standard while it runs; a model created in that window
        // would plan silence cuts and stop after VAD. Pin the precondition.
        worker.silenceCutSplitEnabled = false
        worker.startCombinedAutoCaptionMenuRun(powerAuthorization: AutoCaptionPowerRunPolicy.authorization(
            route: .battery, requestedCutPrecisionStep: 0))
        await waitForViewModelTasks(until: { worker.combinedAutoCaptionMenuRunTask == nil })
        #expect(worker.autoCaptionMenuRunState.failures.contains { $0.stage == .cutAnalysis })
        #expect(!worker.autoCaptionMenuRunState.failures.contains { $0.reason == .externalPowerRequired })
    }
    @Test func editedQueueReanalysisKeepsExistingSplitsWithoutChangingStandalonePolicy() {
        #expect(!VideoClipAnalysisRunIntent.editedQueueReanalysis.resetsExistingSplits)
        #expect(!VideoClipAnalysisRunIntent.combinedAfterSilence.resetsExistingSplits)
        #expect(VideoClipAnalysisRunIntent.combinedExplicitStage.resetsExistingSplits)
        #expect(VideoClipAnalysisRunIntent.standaloneManual.resetsExistingSplits)
        #expect(!VideoClipAnalysisRunIntent.automaticConcurrent.resetsExistingSplits)
    }
    @Test func silencePreparedRecognitionPlansOnlyVADCaptionAndCutAndStopsOnVADFailure() async {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.silenceCutSplitEnabled = true
        model.editorInterfaceSettings = model.editorInterfaceSettings
            .updatingSpeakerRecognitionEnabled(true)
        model.startCombinedAutoCaptionMenuRun(
            stagesOverride: [.vad, .autoCaption, .cutAnalysis]
        )
        #expect(model.autoCaptionMenuRunState.plannedStages == [.vad, .autoCaption, .cutAnalysis])
        await waitForViewModelTasks(until: {
            model.combinedAutoCaptionMenuRunTask == nil
        })
        #expect(model.autoCaptionMenuRunState.failures.map(\.stage) == [.vad])
        #expect(model.autoCaptionMenuRunState.completedStages.isEmpty)
        let vadFailure = recorder.events.first { $0.0 == "auto_caption_menu_stage_failed" }
        #expect(vadFailure?.1["remaining_stages_continue"] == .bool(false))
    }
    @Test func batteryAuthorizationIsRunScopedAndDoesNotMutateStoredCutPrecision() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.clipAnalysisPrecisionStep = 7
        let authorization = AutoCaptionPowerRunPolicy.authorization(
            route: .battery,
            requestedCutPrecisionStep: 7
        )

        model.startCombinedAutoCaptionMenuRun(powerAuthorization: authorization)

        #expect(model.clipAnalysisPrecisionStep == 7)
        let start = recorder.events.first { $0.0 == "auto_caption_menu_combined_run_started" }
        #expect(start?.1["power_route"] == .string("battery"))
        #expect(start?.1["requested_cut_precision_step"] == .int(7))
        #expect(start?.1["effective_cut_precision_step"] == .int(7))
        model.stopCombinedAutoCaptionMenuRun(reason: "unit_test")
    }

    @Test func startPublishesTheOwnerOrderedPlanBeforeAsyncWork() {
        let model = ContentViewModel(previewMode: false)
        model.editorInterfaceSettings = model.editorInterfaceSettings
            .updatingSpeakerRecognitionEnabled(true)

        model.startCombinedAutoCaptionMenuRun()

        #expect(
            model.autoCaptionMenuRunState.plannedStages
                == [.vad, .autoCaption, .cutAnalysis, .speakerRecognition]
        )
        #expect(model.autoCaptionMenuRunState.activeStage == .vad)
        #expect(model.combinedAutoCaptionMenuRunTask != nil)
        #expect(
            model.autoCaptionMenuRunState.timing.generationID
                == model.combinedAutoCaptionMenuRunGenerationID
        )
        #expect(model.autoCaptionMenuRunState.timing.runStartedAt != nil)
        #expect(model.combinedAutoCaptionMenuRunTimingTask != nil)

        model.stopCombinedAutoCaptionMenuRun(reason: "unit_test")
        #expect(model.autoCaptionMenuRunState.activeStage == nil)
        #expect(model.combinedAutoCaptionMenuRunTask == nil)
        #expect(model.autoCaptionMenuRunState.timing == .idle)
        #expect(model.combinedAutoCaptionMenuRunTimingTask == nil)
    }

    @Test func unavailableStagesAreReportedInOrderAndLaterStagesContinue() async {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.editorInterfaceSettings = model.editorInterfaceSettings
            .updatingSpeakerRecognitionEnabled(true)
        // AutoCaptionMergedMenuTests persists silenceCutSplitEnabled=true to
        // UserDefaults.standard while it runs; a model created in that window
        // would plan silence cuts and stop after VAD. Pin the precondition.
        model.silenceCutSplitEnabled = false

        model.startCombinedAutoCaptionMenuRun(
            powerAuthorization: AutoCaptionPowerRunPolicy.authorization(
                route: .battery,
                requestedCutPrecisionStep: model.clipAnalysisPrecisionStep
            )
        )
        await waitForViewModelTasks(until: {
            model.combinedAutoCaptionMenuRunTask == nil
        })

        #expect(model.autoCaptionMenuRunState.activeStage == nil)
        #expect(model.autoCaptionMenuRunState.completedStages.isEmpty)
        #expect(
            model.autoCaptionMenuRunState.failures.map(\.stage)
                == [.vad, .autoCaption, .cutAnalysis, .speakerRecognition]
        )
        #expect(
            model.autoCaptionMenuRunState.failures.first { $0.stage == .cutAnalysis }?.reason
                == .externalPowerRequired
        )
        let failedStages = recorder.events
            .filter { $0.0 == "auto_caption_menu_stage_failed" }
            .compactMap { row -> String? in
                guard case .string(let stage)? = row.1["stage"] else { return nil }
                return stage
            }
        #expect(
            failedStages
                == ["vad", "auto_caption", "cut_analysis", "speaker_recognition"]
        )
        let completion = recorder.events.last {
            $0.0 == "auto_caption_menu_combined_run_completed"
        }
        #expect(completion?.1["failed_stage_count"] == .int(4))
        #expect(completion?.1["status"] == .string("completed_with_failures"))
        #expect(model.autoCaptionMenuRunState.timing.stageTimings.map(\.stage) == [
            .vad,
            .autoCaption,
            .cutAnalysis,
            .speakerRecognition,
        ])
        #expect(model.autoCaptionMenuRunState.timing.runTerminalAt != nil)
        #expect(model.autoCaptionMenuRunState.timing.estimatedRemainingSeconds == 0)
        #expect(model.combinedAutoCaptionMenuRunTimingTask == nil)
    }
}

/// 정지 must stop the combined run without corrupting the surfaces of the
/// project that stays open.
///
/// The old stop called `cancelWaveformLoad(resetState: false)`, which cancels
/// the open project's waveform PEAKS load — work the combined run never started
/// — and publishes no terminal speech-region state, so the VAD lane could stay
/// on `.loading` with nothing left to finish it.
@MainActor
struct AutoCaptionCombinedRunStopStateTests {
    @Test func menuStopCancelsStandaloneCutAndClearsVisibleProgressSynchronously() {
        let model = ContentViewModel(previewMode: false)
        let task = Task<Void, Never> { try? await Task.sleep(for: .seconds(60)) }
        model.cutBoundaryDetectionTask = task
        model.cutBoundaryDetectionRequestID = UUID()
        model.cutBoundaryDetectionLastStatus = "clip_analysis_started"
        model.clipAnalysisProgress = 0.2
        model.clipAnalysisProgressDetail = VideoClipAnalysisProgressEstimator.initial(
            precisionStep: 10, totalFrames: 8_704
        )

        model.stopCombinedAutoCaptionMenuRun()

        #expect(task.isCancelled)
        #expect(model.cutBoundaryDetectionTask == nil)
        #expect(model.cutBoundaryDetectionRequestID == nil)
        #expect(model.clipAnalysisProgress == nil)
        #expect(model.clipAnalysisProgressDetail == nil)
        #expect(model.cutBoundaryDetectionLastStatus == "cancelled")
        model.stopCombinedAutoCaptionMenuRun()
        #expect(model.cutBoundaryDetectionLastStatus == "cancelled")
    }

    @Test func summaryInvalidationPreservesStandaloneCutAnalysis() {
        let model = ContentViewModel(previewMode: false)
        let task = Task<Void, Never> { try? await Task.sleep(for: .seconds(60)) }
        defer { task.cancel() }
        let requestID = UUID()
        model.cutBoundaryDetectionTask = task
        model.cutBoundaryDetectionRequestID = requestID
        model.cutBoundaryDetectionLastStatus = "clip_analysis_started"
        model.clipAnalysisProgress = 0.2

        model.clearCombinedAutoCaptionMenuRunSummary(reason: "settings_changed")

        #expect(!task.isCancelled)
        #expect(model.cutBoundaryDetectionTask != nil)
        #expect(model.cutBoundaryDetectionRequestID == requestID)
        #expect(model.clipAnalysisProgress == 0.2)
    }

    @Test func menuStopSettlesTheVADLaneWithNoLoadTaskLeftToFinishIt() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        // A run stopped while its speech-region start is still deferred has no
        // load task to deliver the cancelled result.
        let requestID = model.waveformSpeechRegionSession.beginRequest()
        model.waveformSpeechRegionLoadState = .loading(requestID: requestID, progress: 0.4)
        model.autoCaptionMenuRunState = AutoCaptionMenuRunState(
            plannedStages: [.vad],
            activeStage: .vad
        )

        model.stopCombinedAutoCaptionMenuRun()

        #expect(model.waveformSpeechRegionLoadState == .cancelled(requestID: requestID))
        #expect(model.waveformSpeechRegionSession.loadTask == nil)
        #expect(model.waveformSpeechRegionSession.deferredStartTask == nil)
        #expect(model.autoCaptionMenuRunState == .idle)
        // The visible consequence, published before the stop callback returned:
        // `.loading` is what keeps the VAD progress panel on screen
        // (`EditorCanvasView+Popups`) and the bottom-menu analysis indicator lit
        // (`EditorCanvasView+MainMenuWidgets`). Both read this exact predicate.
        var stillRendersRunningVAD = false
        if case .loading = model.waveformSpeechRegionLoadState {
            stillRendersRunningVAD = true
        }
        #expect(stillRendersRunningVAD == false)
        let stopRow = recorder.events.first { $0.0 == "auto_caption_menu_combined_run_stopped" }
        #expect(stopRow?.1["active_stage"] == .string("vad"))

        model.stopCombinedAutoCaptionMenuRun()
        #expect(model.autoCaptionMenuRunState == .idle)
    }

    @Test func menuStopKeepsTheOpenProjectWaveformPeaksLoad() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            waveformLoader: { request in Self.neverCompletingWaveform(request) },
            automationLogger: { event, fields in recorder.append(event, fields: fields) }
        )
        model.loadVideo(from: URL(fileURLWithPath: "/tmp/auto_caption_menu_stop_peaks.mp4"))
        #expect(model.waveformLoadState.isLoading)
        #expect(model.waveformLoadTask != nil)
        model.autoCaptionMenuRunState = AutoCaptionMenuRunState(
            plannedStages: [.vad],
            activeStage: .vad
        )

        model.stopCombinedAutoCaptionMenuRun()

        // The peaks load belongs to the open project, not to the run.
        #expect(model.waveformLoadTask != nil)
        #expect(model.waveformLoadState.isLoading)
        let stopRow = recorder.events.first { $0.0 == "auto_caption_menu_combined_run_stopped" }
        #expect(stopRow?.1["active_stage"] == .string("vad"))

        model.cancelWaveformLoad(resetState: true)
    }

    /// The defect this fix removes, pinned on the primitive itself so a future
    /// refactor cannot quietly route 정지 back through it. `cancelWaveformLoad`
    /// stays correct for its own callers (project close and media swap pass
    /// `resetState: true`); it is simply the wrong tool for a stop that leaves
    /// the project open.
    @Test func theStopPrimitiveTheMenuNoLongerUsesStrandsTheLaneAndThePeaks() {
        let model = ContentViewModel(
            previewMode: false,
            waveformLoader: { request in Self.neverCompletingWaveform(request) }
        )
        model.loadVideo(from: URL(fileURLWithPath: "/tmp/auto_caption_menu_stop_primitive.mp4"))
        let requestID = model.waveformSpeechRegionSession.beginRequest()
        model.waveformSpeechRegionLoadState = .loading(requestID: requestID, progress: 0.4)

        model.cancelWaveformLoad(resetState: false)

        // No load task is left to deliver the cancelled result, so the lane
        // would stay on `.loading` for a project the user keeps editing...
        #expect(model.waveformSpeechRegionLoadState == .loading(requestID: requestID, progress: 0.4))
        // ...and the open project's peaks load is gone even though the combined
        // run never started it.
        #expect(model.waveformLoadTask == nil)

        model.cancelWaveformLoad(resetState: true)
    }

    nonisolated private static func neverCompletingWaveform(
        _ request: WaveformAsyncLoadRequest
    ) -> Task<WaveformAsyncLoadResult, Never> {
        let requestID = request.requestID
        let durationHint = request.durationHint
        return Task.detached(priority: .utility) {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 50_000_000)
            }
            return WaveformAsyncLoadResult(
                requestID: requestID,
                waveform: WaveformPeakResult(waveform: [], duration: durationHint ?? 0),
                cache: .empty,
                elapsedMilliseconds: 0,
                isCancelled: true,
                cacheHit: false,
                cacheSource: "cancelled"
            )
        }
    }
}

/// Queue policies reuse only a completed stage and stop on stage/checkpoint
/// failures. The VAD fixture finishes through the production loader terminal.
@MainActor
struct AutoCaptionCombinedQueuePipelineTests {
    @Test func completedVADCheckpointRestoresCutCoverageAfterMediaAttach() {
        let recorder = AutomationEventRecorder()
        let probe = WaveformSpeechRegionLoadInvocationProbe()
        let model = makeVADModel(recorder: recorder, probe: probe)
        defer { model.cancelWaveformLoad(resetState: true) }
        model.videoState = VideoPresentationState(
            currentTime: 0, duration: 12, currentFrame: 0, totalFrames: 360, fps: 30,
            resolution: CGSize(width: 1920, height: 1080), sourceName: "queue-vad.mov"
        )
        let savedRanges = [WaveformSpeechRange(start: 1, end: 10)]

        _ = model.beginMediaLoadSession()
        model.restoreQueueCheckpointedSpeechRanges(savedRanges)
        #expect(model.waveformSpeechRanges.isEmpty)

        model.transcriptStore.registerProvenances([
            AudioSpeechRegionExtractor.provenance(
                sensitivitySettings: .default,
                noiseSuppressionEnabled: false,
                sourceFPS: 30
            )
        ])
        model.restoreQueueCheckpointedSpeechRanges([
            WaveformSpeechRange(start: 1, end: 20)
        ])
        #expect(model.waveformSpeechRanges.isEmpty)

        model.restoreQueueCheckpointedSpeechRanges(savedRanges)
        #expect(model.waveformSpeechRanges == savedRanges)
        guard case .loaded(_, let count, _) = model.waveformSpeechRegionLoadState else {
            Issue.record("Checkpointed VAD was not marked complete")
            return
        }
        #expect(count == 1)
        let coverage = VideoCutAnalysisInspectionPolicy.plan(
            totalFrames: 360, fps: 30, precisionStep: 0,
            speechRanges: model.waveformSpeechRanges, hasCompletedVAD: true
        )
        #expect(coverage.skippedFrameCount > 0)
    }

    @Test func completedVADStageIsReusedWithoutRestartingLoader() async throws {
        let recorder = AutomationEventRecorder()
        let probe = WaveformSpeechRegionLoadInvocationProbe()
        let model = makeVADModel(recorder: recorder, probe: probe)
        defer {
            model.stopCombinedAutoCaptionMenuRun(reason: "unit_test_cleanup")
            model.cancelWaveformLoad(resetState: true)
        }
        // AutoCaptionMergedMenuTests persists silenceCutSplitEnabled=true to
        // UserDefaults.standard while it runs; a model created in that window
        // would plan silence cuts and stop after VAD. Pin the precondition.
        model.silenceCutSplitEnabled = false

        model.startCombinedAutoCaptionMenuRun(stopsAfterFailure: true)
        await waitForViewModelTasks(until: { model.combinedAutoCaptionMenuRunTask == nil })
        #expect(model.combinedAutoCaptionMenuRunTask == nil)
        #expect(model.autoCaptionMenuRunState.completedStages == [.vad])
        #expect(model.autoCaptionMenuRunState.failures.isEmpty)
        let firstRequests = await probe.recordedRequestIDs()
        let requestID = try #require(firstRequests.first)
        #expect(firstRequests.count == 1)
        let loadedState = model.waveformSpeechRegionLoadState
        #expect(loadedState == .loaded(requestID: requestID, rangeCount: 1, detectorLabel: "WebRTC VAD (BSD)"))
        let loadedRanges = model.waveformSpeechRanges
        let checkpointedStages = Set(model.autoCaptionMenuRunState.completedStages)
        let eventCount = recorder.events.count
        var restartedStages: [AutoCaptionMenuRunStage] = []
        var repeatedCheckpoints: [AutoCaptionMenuRunStage] = []
        let willStart: @MainActor (AutoCaptionMenuRunStage) throws -> Void = { stage in
            restartedStages.append(stage)
        }
        let completed: @MainActor (AutoCaptionMenuRunStage) async throws -> Void = { stage in
            repeatedCheckpoints.append(stage)
        }

        model.startCombinedAutoCaptionMenuRun(
            completedStages: checkpointedStages,
            stopsAfterFailure: true,
            onStageWillStart: willStart,
            onStageCompleted: completed
        )
        await waitForViewModelTasks(until: { model.combinedAutoCaptionMenuRunTask == nil })

        let resumedRequests = await probe.recordedRequestIDs()
        let resumedEvents = Array(recorder.events.dropFirst(eventCount))
        #expect(model.combinedAutoCaptionMenuRunTask == nil)
        #expect(resumedRequests == firstRequests)
        #expect(restartedStages.isEmpty)
        #expect(repeatedCheckpoints.isEmpty)
        #expect(model.autoCaptionMenuRunState.completedStages == [.vad])
        #expect(model.autoCaptionMenuRunState.failures.isEmpty)
        #expect(model.autoCaptionMenuRunState.timing.stageTimings.isEmpty)
        #expect(model.waveformSpeechRegionLoadState == loadedState)
        #expect(model.waveformSpeechRanges == loadedRanges)
        #expect(!resumedEvents.contains { $0.0 == "auto_caption_menu_stage_started" })
    }

    @Test func mandatoryStageFailureStopsFollowingStages() async {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        enableQueueStages(in: model)
        defer { model.stopCombinedAutoCaptionMenuRun(reason: "unit_test_cleanup") }
        var requestedStages: [AutoCaptionMenuRunStage] = []
        var checkpointedStages: [AutoCaptionMenuRunStage] = []
        let willStart: @MainActor (AutoCaptionMenuRunStage) throws -> Void = { stage in
            requestedStages.append(stage)
        }
        let completed: @MainActor (AutoCaptionMenuRunStage) async throws -> Void = { stage in
            checkpointedStages.append(stage)
        }

        model.startCombinedAutoCaptionMenuRun(
            stopsAfterFailure: true,
            onStageWillStart: willStart,
            onStageCompleted: completed
        )
        await waitForViewModelTasks(until: { model.combinedAutoCaptionMenuRunTask == nil })

        #expect(model.combinedAutoCaptionMenuRunTask == nil)
        #expect(model.autoCaptionMenuRunState.plannedStages == [.vad, .autoCaption, .cutAnalysis, .speakerRecognition])
        #expect(requestedStages == [.vad])
        #expect(checkpointedStages.isEmpty)
        #expect(model.autoCaptionMenuRunState.completedStages.isEmpty)
        #expect(model.autoCaptionMenuRunState.failures.map(\.stage) == [.vad])
        #expect(model.autoCaptionMenuRunState.failures.first?.reason == .unavailable)
        #expect(model.autoCaptionMenuRunState.activeStage == nil)
        #expect(startedStageNames(in: recorder.events) == ["vad"])
    }

    @Test func stageWillStartFailurePreventsStageAndFollowingStages() async {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        enableQueueStages(in: model)
        defer { model.stopCombinedAutoCaptionMenuRun(reason: "unit_test_cleanup") }
        var requestedStages: [AutoCaptionMenuRunStage] = []
        var checkpointedStages: [AutoCaptionMenuRunStage] = []
        let willStart: @MainActor (AutoCaptionMenuRunStage) throws -> Void = { stage in
            requestedStages.append(stage)
            throw StageStartFailure.checkpointUnavailable
        }
        let completed: @MainActor (AutoCaptionMenuRunStage) async throws -> Void = { stage in
            checkpointedStages.append(stage)
        }

        model.startCombinedAutoCaptionMenuRun(
            onStageWillStart: willStart,
            onStageCompleted: completed
        )
        await waitForViewModelTasks(until: { model.combinedAutoCaptionMenuRunTask == nil })

        #expect(model.combinedAutoCaptionMenuRunTask == nil)
        #expect(requestedStages == [.vad])
        #expect(checkpointedStages.isEmpty)
        #expect(model.autoCaptionMenuRunState.completedStages.isEmpty)
        #expect(model.autoCaptionMenuRunState.failures.map(\.stage) == [.vad])
        #expect(model.autoCaptionMenuRunState.failures.first?.reason == .failed)
        #expect(model.autoCaptionMenuRunState.activeStage == nil)
        #expect(startedStageNames(in: recorder.events).isEmpty)
    }

    @Test func nativeCheckpointFailureAfterVADTerminalStopsFollowingStages() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("combined-queue-checkpoint-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = BatchCaptionQueueStore(rootURL: root)
        let jobID = UUID()
        let itemID = UUID()
        let projectURL = try await store.projectURL(jobID: jobID, itemID: itemID)
        // A directory that is not a package: the checkpoint cannot be proven.
        try FileManager.default.createDirectory(at: projectURL, withIntermediateDirectories: true)
        // The native checkpoint deliberately lacks its required asset manifest.
        let recorder = AutomationEventRecorder()
        let probe = WaveformSpeechRegionLoadInvocationProbe()
        let model = makeVADModel(recorder: recorder, probe: probe)
        enableQueueStages(in: model)
        defer {
            model.stopCombinedAutoCaptionMenuRun(reason: "unit_test_cleanup")
            model.cancelWaveformLoad(resetState: true)
        }
        var requestedStages: [AutoCaptionMenuRunStage] = []
        var checkpointedStages: [AutoCaptionMenuRunStage] = []
        var checkpointSawTerminal = false
        var checkpointFailure: NSError?
        let willStart: @MainActor (AutoCaptionMenuRunStage) throws -> Void = { stage in
            requestedStages.append(stage)
        }
        let completed: @MainActor (AutoCaptionMenuRunStage) async throws -> Void = { stage in
            checkpointedStages.append(stage)
            if case .loaded(let requestID, _, _) = model.waveformSpeechRegionLoadState {
                checkpointSawTerminal = requestID == model.waveformSpeechRegionSession.requestID
            }
            do {
                _ = try await store.captureProjectProofs(jobID: jobID, itemID: itemID)
            } catch {
                checkpointFailure = error as NSError
                throw error
            }
        }

        model.startCombinedAutoCaptionMenuRun(
            stopsAfterFailure: true,
            onStageWillStart: willStart,
            onStageCompleted: completed
        )
        await waitForViewModelTasks(until: { model.combinedAutoCaptionMenuRunTask == nil })

        let requests = await probe.recordedRequestIDs()
        let requestID = try #require(requests.first)
        #expect(requests.count == 1)
        #expect(checkpointSawTerminal)
        #expect(checkpointFailure?.domain == "Taption.BatchCaptionQueueCheckpoint")
        #expect(checkpointFailure?.userInfo[NSFilePathErrorKey] as? String
            == projectURL.path)
        #expect(checkpointFailure?.userInfo[NSUnderlyingErrorKey] != nil)
        #expect(model.combinedAutoCaptionMenuRunTask == nil)
        #expect(requestedStages == [.vad])
        #expect(checkpointedStages == [.vad])
        #expect(model.autoCaptionMenuRunState.completedStages == [.vad])
        #expect(model.autoCaptionMenuRunState.failures.map(\.stage) == [.vad])
        #expect(model.autoCaptionMenuRunState.failures.first?.reason == .failed)
        #expect(startedStageNames(in: recorder.events) == ["vad"])
        #expect(recorder.events.contains { event, fields in
            event == "auto_caption_menu_stage_handoff_ready"
                && fields["request_id"] == .string(requestID.uuidString)
                && fields["completion_source"] == .string("load_task_terminal")
        })
    }

    private func enableQueueStages(in model: ContentViewModel) {
        model.editorInterfaceSettings = model.editorInterfaceSettings
            .updatingWaveformVADEnabled(true)
            .updatingAutoCaptionEnabled(true)
            .updatingClipAnalysisEnabled(true)
            .updatingSpeakerRecognitionEnabled(true)
        model.subtitleTranslationState = .initial
        model.autoCutBoundaryDuringVADEnabled = false
        model.setAudioEnhancementApplyFilter(false)
    }

    private func makeVADModel(
        recorder: AutomationEventRecorder,
        probe: WaveformSpeechRegionLoadInvocationProbe
    ) -> ContentViewModel {
        let model = ContentViewModel(
            previewMode: false,
            speechRegionAssetLoader: { request in
                let requestID = request.requestID
                let task: Task<WaveformSpeechRegionLoadResult, Never> = Task {
                    await probe.record(requestID)
                    return WaveformSpeechRegionLoadResult(
                        requestID: requestID,
                        extraction: AudioSpeechRegionExtractionResult(
                            speechRanges: [WaveformSpeechRange(start: 0.4, end: 0.9)],
                            duration: 2,
                            detectorLabel: "WebRTC VAD (BSD)",
                            detectorSource: "webrtc_vad_bsd",
                            provenance: AudioSpeechRegionExtractor.provenance(
                                sensitivitySettings: .default,
                                noiseSuppressionEnabled: false,
                                sourceFPS: 30
                            )
                        ),
                        elapsedMilliseconds: 5,
                        isCancelled: false
                    )
                }
                return task
            },
            automationLogger: { event, fields in recorder.append(event, fields: fields) }
        )
        model.editorInterfaceSettings = model.editorInterfaceSettings
            .updatingWaveformVADEnabled(true)
            .updatingAutoCaptionEnabled(false)
            .updatingClipAnalysisEnabled(false)
            .updatingSpeakerRecognitionEnabled(false)
        model.subtitleTranslationState = .initial
        model.autoCutBoundaryDuringVADEnabled = false
        model.setAudioEnhancementApplyFilter(false)
        model.selectedVideoURL = URL(fileURLWithPath: "/tmp/combined-queue-vad-\(UUID().uuidString).mov")
        model.videoState = VideoPresentationState(
            currentTime: 0, duration: 2, currentFrame: 0, totalFrames: 60, fps: 30,
            resolution: CGSize(width: 1920, height: 1080), sourceName: "queue-vad.mov"
        )
        return model
    }

    private func startedStageNames(in events: [(String, [String: AutomationLogValue])]) -> [String] {
        events.filter { $0.0 == "auto_caption_menu_stage_started" }.compactMap { row in
            guard case .string(let stage)? = row.1["stage"] else { return nil }
            return stage
        }
    }

    private enum StageStartFailure: Error {
        case checkpointUnavailable
    }
}
