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
