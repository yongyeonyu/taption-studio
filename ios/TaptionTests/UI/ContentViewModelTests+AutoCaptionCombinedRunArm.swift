import AVFoundation
import Foundation
import Testing
@testable import Taption

/// Review fix (2026-08-04, merged 자동 자막 menu).
///
/// `autoCaptionRunStartsSpeakerRecognition` is armed by the combined 시작 and
/// consumed by the recognition pass that completes. `ContentViewModel` is the
/// app-root `@StateObject`, so an arm that survives a refused, cancelled or
/// failed run outlives the project that set it: the next plain Auto Caption run
/// would consume it and silently start speaker recognition nobody asked for.
///
/// The table below drives every terminal path a synchronous unit test can
/// reach. The two async teardown paths (the recognition body's cancellation and
/// failure catches) run inside a live recognition task, so they are pinned as
/// source structure in `AutoCaptionMergedMenuTests` instead.
@MainActor
struct AutoCaptionCombinedRunArmLifecycleTests {
    /// set -> terminal path -> cleared, for every path reachable without a live
    /// recognition task.
    @Test func everyTerminalPathClearsTheSpeakerArm() {
        let terminalPaths: [(String, (ContentViewModel) -> Void)] = [
            ("menu_stop", { $0.stopCombinedAutoCaptionMenuRun() }),
            ("recognition_stopped", { $0.stopWhisperRecognition() }),
            ("close_current_video", { $0.closeCurrentVideo(source: "unit_test") }),
            ("exit_editor_session", { $0.exitEditorSession() }),
            (
                "consumed_by_completed_run",
                { _ = $0.startSpeakerRecognitionIfArmedByCombinedRun() }
            ),
            (
                "explicit_disarm",
                { $0.disarmCombinedAutoCaptionMenuRunSpeakerRecognition(reason: "unit_test") }
            )
        ]

        for (name, terminalPath) in terminalPaths {
            let model = ContentViewModel(previewMode: false)
            model.autoCaptionRunStartsSpeakerRecognition = true
            terminalPath(model)
            #expect(
                model.autoCaptionRunStartsSpeakerRecognition == false,
                "\(name) left the combined-run speaker arm live"
            )
        }
    }

    /// The head pass never started, so nothing will ever consume the arm. Both
    /// refusals are silent about the arm itself, which is exactly why the check
    /// lives at the combined start instead of inside each guard.
    @Test func aRefusedCombinedStartDoesNotLeaveTheArmBehind() {
        // A busy menu returns from `startWhisperRecognition()` without even a
        // rejection row.
        let busyRecorder = AutomationEventRecorder()
        let busy = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            busyRecorder.append(event, fields: fields)
        })
        busy.editorInterfaceSettings.speakerRecognitionEnabled = true
        busy.whisperRecognitionMenuState.phase = .recognizing

        busy.startCombinedAutoCaptionMenuRun()

        #expect(busy.whisperUserRecognitionTask == nil)
        #expect(busy.autoCaptionRunStartsSpeakerRecognition == false)
        // The arm really was set first: the run logged it, then disarmed it.
        let busyStart = busyRecorder.events.first { $0.0 == "auto_caption_menu_combined_run_started" }
        #expect(busyStart?.1["speaker_recognition"] == .bool(true))
        let busyDisarm = busyRecorder.events.first {
            $0.0 == "auto_caption_menu_combined_run_speaker_disarmed"
        }
        #expect(busyDisarm?.1["reason"] == .string("head_pass_not_started"))

        // No media: the model/media guards refuse before any task exists.
        let noMediaRecorder = AutomationEventRecorder()
        let noMedia = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            noMediaRecorder.append(event, fields: fields)
        })
        noMedia.editorInterfaceSettings.speakerRecognitionEnabled = true

        noMedia.startCombinedAutoCaptionMenuRun()

        #expect(noMedia.whisperUserRecognitionTask == nil)
        #expect(noMedia.autoCaptionRunStartsSpeakerRecognition == false)
        #expect(
            noMediaRecorder.events.contains {
                $0.0 == "auto_caption_menu_combined_run_speaker_disarmed"
            }
        )
        // The regression: a later plain Auto Caption run must find nothing to
        // consume.
        #expect(noMedia.startSpeakerRecognitionIfArmedByCombinedRun() == false)
        #expect(
            !noMediaRecorder.events.contains {
                $0.0 == "auto_caption_menu_combined_run_speaker_stage"
            }
        )
    }

    /// The fix must not cost the intended behavior: an armed run that reaches
    /// the completion consumer still chains speaker recognition, exactly once.
    @Test func aCompletedCombinedRunStillChainsSpeakerRecognition() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.autoCaptionRunStartsSpeakerRecognition = true

        let started = model.startSpeakerRecognitionIfArmedByCombinedRun()

        // The engine's own gate still decides whether it may run (this model has
        // no captions and the Settings toggle is off), but the chain must be
        // attempted and recorded.
        let stageRows = recorder.events.filter {
            $0.0 == "auto_caption_menu_combined_run_speaker_stage"
        }
        #expect(stageRows.count == 1)
        #expect(stageRows.first?.1["engine_started"] == .bool(started))
        #expect(model.autoCaptionRunStartsSpeakerRecognition == false)

        // Consumed once: a second pass cannot re-fire the stage.
        #expect(model.startSpeakerRecognitionIfArmedByCombinedRun() == false)
        #expect(
            recorder.events.filter {
                $0.0 == "auto_caption_menu_combined_run_speaker_stage"
            }.count == 1
        )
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

        model.stopCombinedAutoCaptionMenuRun()

        #expect(model.waveformSpeechRegionLoadState == .cancelled(requestID: requestID))
        #expect(model.waveformSpeechRegionSession.loadTask == nil)
        #expect(model.waveformSpeechRegionSession.deferredStartTask == nil)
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
        #expect(stopRow?.1["speech_region_state"] == .string("cancelled"))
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

        model.stopCombinedAutoCaptionMenuRun()

        // The peaks load belongs to the open project, not to the run.
        #expect(model.waveformLoadTask != nil)
        #expect(model.waveformLoadState.isLoading)
        let stopRow = recorder.events.first { $0.0 == "auto_caption_menu_combined_run_stopped" }
        #expect(stopRow?.1["waveform_peaks_load_preserved"] == .bool(true))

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
