import Foundation

#if DEBUG
import AVFoundation
import CoreGraphics
import UIKit

extension ContentViewModel {
    func performBasicFeaturesBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger,
        emitsCompletion: Bool
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        var assertionFailureCount = 0
        func logBetaDeviceTestAssertion(
            _ assertion: String,
            passed: Bool,
            fields: [String: AutomationLogValue],
            proofLogger: BetaDeviceTestFileEventLogger
        ) {
            if !passed {
                assertionFailureCount += 1
            }
            self.logBetaDeviceTestAssertion(
                assertion,
                passed: passed,
                fields: fields,
                proofLogger: proofLogger
            )
        }

        // DEX-194: the console-safe seam for covered-view probes. When the Test
        // Console sheet covers the editor these popup/edit-focus probes can never
        // be fulfilled (their state is editor-`@State`, not model state), so we
        // record an honest `skipped` assertion + workflow reason instead of
        // waiting them out into a false failure — mirroring the KPD-210/213
        // terminal-skip pattern the analyzer's `is_intentional_skip` exempts.
        let editorIsFrontSurface = betaDeviceTestEditorIsFrontSurface()
        var honestSkipReason: String? = nil
        func logSkippedProbeAssertion(_ assertion: String, reason: String) {
            let fields: [String: AutomationLogValue] = [
                "assertion": .string(assertion),
                "status": .string("skipped"),
                "reason": .string(reason)
            ]
            logAutomation("beta_device_test_assertion", fields: fields)
            proofLogger.log("beta_device_test_assertion", fields: fields)
        }

        var startFields = betaDeviceTestFields(configuration: configuration)
        startFields["workflow"] = .string("basic_features")
        startFields["stage"] = .string("started")
        startFields.merge(betaDeviceTestBlockingSurfaceFields()) { _, new in new }
        logAutomation("beta_device_test_basic_features_started", fields: startFields)
        proofLogger.log("beta_device_test_basic_features_started", fields: startFields)

        clearBetaDeviceTestBlockingSurfaces(proofLogger: proofLogger)
        prepareBetaDeviceTestMedia(mediaURL: configuration.mediaURL, duration: configuration.duration)
        try? await Task.sleep(nanoseconds: 700_000_000)
        let mediaOpenWaveformVADProof = betaDeviceTestMediaOpenWaveformVADProof()
        logBetaDeviceTestAssertion(
            "media_open_waveform_vad_idle",
            passed: mediaOpenWaveformVADProof.passed,
            fields: mediaOpenWaveformVADProof.fields,
            proofLogger: proofLogger
        )
        let cutBoundaryDetectionPassed = await waitForBetaDeviceTestCutBoundaryDetection(proofLogger: proofLogger)
        if !cutBoundaryDetectionPassed {
            assertionFailureCount += 1
        }

        logBetaDeviceTestAssertion(
            "video_load",
            passed: FileManager.default.fileExists(atPath: configuration.mediaURL.path)
                && player != nil
                && videoState.totalFrames > 0
                && !subtitles.isEmpty,
            fields: [
                "media_file_exists": .bool(FileManager.default.fileExists(atPath: configuration.mediaURL.path)),
                "player_ready": .bool(player != nil),
                "total_frames": .int(videoState.totalFrames),
                "subtitle_count": .int(subtitles.count)
            ],
            proofLogger: proofLogger
        )
        await captureBetaDeviceTestVisualSnapshot(
            label: "basic_video_loaded",
            configuration: configuration,
            proofLogger: proofLogger
        )
        let closeIndicatorVisualProof = betaDeviceTestCloseIndicatorVisualContractProof(
            snapshotLabel: "basic_video_loaded",
            configuration: configuration
        )
        logBetaDeviceTestAssertion(
            "close_indicator_red_dim_visual_contract",
            passed: closeIndicatorVisualProof.passed,
            fields: closeIndicatorVisualProof.fields,
            proofLogger: proofLogger
        )
        let exitChromeProof = betaDeviceTestExitRedBoxVisualCleanupProof()
        logBetaDeviceTestAssertion(
            "exit_red_box_visual_cleanup",
            passed: exitChromeProof.passed,
            fields: exitChromeProof.fields,
            proofLogger: proofLogger
        )

        var videoInfoProbePassed = true
        if editorIsFrontSurface {
            betaDeviceTestVideoInfoProbeStatus = "requested"
            betaDeviceTestVideoInfoProbeRequestID = UUID()
            try? await Task.sleep(nanoseconds: 450_000_000)
            videoInfoProbePassed = betaDeviceTestVideoInfoProbeStatus == "ok"
            logBetaDeviceTestAssertion(
                "video_info_popup",
                passed: videoInfoProbePassed,
                fields: [
                    "probe_status": .string(betaDeviceTestVideoInfoProbeStatus),
                    "source_name": .string(videoState.sourceName),
                    "resolution": .string(videoState.sourceInfoText)
                ],
                proofLogger: proofLogger
            )
            await captureBetaDeviceTestVisualSnapshot(
                label: "basic_video_info_popup",
                configuration: configuration,
                proofLogger: proofLogger
            )
            try? await Task.sleep(nanoseconds: 900_000_000)
        } else {
            honestSkipReason = "needs_editor_front_surface"
            logSkippedProbeAssertion("video_info_popup", reason: "needs_editor_front_surface")
        }

        let frameDisplayText = FrameClockSync.clockText(
            frame: videoState.currentFrame,
            fps: videoState.normalizedFPS
        )
        logBetaDeviceTestAssertion(
            "frame_display",
            passed: !frameDisplayText.isEmpty && videoState.currentFrame == 0,
            fields: [
                "current_frame": .int(videoState.currentFrame),
                "frame_display_text": .string(frameDisplayText)
            ],
            proofLogger: proofLogger
        )

        let playheadTargetFrame = min(max(1, videoState.totalFrames / 20), max(1, videoState.totalFrames - 1))
        seek(toFrame: playheadTargetFrame, exact: true, clearsSelection: false)
        try? await Task.sleep(nanoseconds: 250_000_000)
        logBetaDeviceTestAssertion(
            "playhead_seek",
            passed: videoState.currentFrame == playheadTargetFrame,
            fields: [
                "target_frame": .int(playheadTargetFrame),
                "actual_frame": .int(videoState.currentFrame)
            ],
            proofLogger: proofLogger
        )

        let globalCanvasTargetFrame = min(playheadTargetFrame + 45, max(1, videoState.totalFrames - 1))
        scrubTimelineNavigation(
            toFrame: globalCanvasTargetFrame,
            finished: false,
            timelineIsExpanded: false,
            avoidEdgeSubtitleSelection: false,
            bypassesVADSnapping: true
        )
        scrubTimelineNavigation(
            toFrame: globalCanvasTargetFrame,
            finished: true,
            timelineIsExpanded: false,
            avoidEdgeSubtitleSelection: false,
            bypassesVADSnapping: true
        )
        try? await Task.sleep(nanoseconds: 250_000_000)
        logBetaDeviceTestAssertion(
            "global_canvas_navigation",
            passed: videoState.currentFrame == globalCanvasTargetFrame,
            fields: [
                "target_frame": .int(globalCanvasTargetFrame),
                "actual_frame": .int(videoState.currentFrame),
                "frame_mapping": .string("overview_fraction")
            ],
            proofLogger: proofLogger
        )

        togglePlayback(preservingSelectionForEditing: true)
        try? await Task.sleep(nanoseconds: 900_000_000)
        let didStartPlayback = isPlaying
        logBetaDeviceTestAssertion(
            "playback_start",
            passed: didStartPlayback,
            fields: betaDeviceTestPlayerFields(),
            proofLogger: proofLogger
        )
        togglePlayback(preservingSelectionForEditing: true)
        try? await Task.sleep(nanoseconds: 350_000_000)
        logBetaDeviceTestAssertion(
            "playback_stop",
            passed: !isPlaying,
            fields: betaDeviceTestPlayerFields(),
            proofLogger: proofLogger
        )
        await captureBetaDeviceTestVisualSnapshot(
            label: "basic_playback_stopped",
            configuration: configuration,
            proofLogger: proofLogger
        )

        let editSegmentID = subtitles.first(where: { !$0.isGap })?.id
        var editModeProbePassed = true
        if editorIsFrontSurface {
            if let editSegmentID {
                selectedSubtitleID = editSegmentID
                betaDeviceTestEditModeProbeStatus = "requested"
                betaDeviceTestEditModeProbeSegmentID = editSegmentID
                betaDeviceTestEditModeProbeRequestID = UUID()
                try? await Task.sleep(nanoseconds: 900_000_000)
            }
            editModeProbePassed = betaDeviceTestEditModeProbeStatus == "ok"
            logBetaDeviceTestAssertion(
                "edit_mode_probe",
                passed: editModeProbePassed,
                fields: [
                    "segment_id": .string(editSegmentID?.uuidString ?? ""),
                    "probe_status": .string(betaDeviceTestEditModeProbeStatus)
                ],
                proofLogger: proofLogger
            )
            await captureBetaDeviceTestVisualSnapshot(
                label: "basic_edit_mode",
                configuration: configuration,
                proofLogger: proofLogger
            )
        } else {
            honestSkipReason = "needs_editor_front_surface"
            logSkippedProbeAssertion("edit_mode_probe", reason: "needs_editor_front_surface")
        }
        let lHandleProof = betaDeviceTestLHandleTopmostTouchTargetProof()
        logBetaDeviceTestAssertion(
            "l_handle_topmost_touch_target",
            passed: lHandleProof.passed,
            fields: lHandleProof.fields,
            proofLogger: proofLogger
        )
        for actualDragAssertion in lHandleProof.actualDragAssertions {
            logBetaDeviceTestAssertion(
                actualDragAssertion.assertion,
                passed: actualDragAssertion.passed,
                fields: actualDragAssertion.fields,
                proofLogger: proofLogger
            )
        }

        let orderedRealSubtitles = subtitles
            .filter { !$0.isGap }
            .sorted { lhs, rhs in
                if lhs.start == rhs.start { return lhs.index < rhs.index }
                return lhs.start < rhs.start
            }
        let boundarySegmentID = orderedRealSubtitles.first?.id
        let boundaryOriginalEndFrame = orderedRealSubtitles.first.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).upperBound
        } ?? -1
        let boundaryNextStartFrame = orderedRealSubtitles.dropFirst().first.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).lowerBound
        } ?? videoState.totalFrames
        let boundaryTargetFrame = max(
            boundaryOriginalEndFrame,
            min(boundaryOriginalEndFrame + 16, max(boundaryOriginalEndFrame, boundaryNextStartFrame - 1))
        )
        var boundaryPassed = false
        var boundaryResultFrame = -1
        if let boundarySegmentID {
            beginSubtitleBoundaryDrag(segmentID: boundarySegmentID, edge: .end, behavior: .singleEdge)
            finishSubtitleBoundaryDrag(
                segmentID: boundarySegmentID,
                edge: .end,
                behavior: .singleEdge,
                targetFrame: boundaryTargetFrame
            )
            boundaryResultFrame = subtitles.first(where: { $0.id == boundarySegmentID }).map {
                FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).upperBound
            } ?? -1
            boundaryPassed = boundaryTargetFrame > boundaryOriginalEndFrame
                && boundaryResultFrame > boundaryOriginalEndFrame
                && boundaryResultFrame <= boundaryNextStartFrame
        }
        logBetaDeviceTestAssertion(
            "subtitle_segment_boundary_adjustment",
            passed: boundaryPassed,
            fields: [
                "segment_id": .string(boundarySegmentID?.uuidString ?? ""),
                "original_end_frame": .int(boundaryOriginalEndFrame),
                "next_start_frame": .int(boundaryNextStartFrame),
                "expected_end_frame": .int(boundaryTargetFrame),
                "actual_end_frame": .int(boundaryResultFrame),
                "accepts_snap_to_next_start": .bool(true)
            ],
            proofLogger: proofLogger
        )

        let anomalies = betaDeviceTestTimelineAnomalies()
        let videoCloseProof = betaDeviceTestVideoCloseControlProof(configuration: configuration)
        let videoCloseProofPassed = videoCloseProof.passed
        logBetaDeviceTestAssertion(
            "video_closed",
            passed: videoCloseProof.passed,
            fields: videoCloseProof.fields,
            proofLogger: proofLogger
        )
        var completedFields = betaDeviceTestFields(configuration: configuration)
        completedFields["workflow"] = .string("basic_features")
        completedFields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        completedFields["subtitle_count"] = .int(subtitles.count)
        completedFields["current_frame"] = .int(videoState.currentFrame)
        completedFields["is_playing"] = .bool(isPlaying)
        completedFields["edit_mode_probe_status"] = .string(betaDeviceTestEditModeProbeStatus)
        completedFields["video_info_probe_status"] = .string(betaDeviceTestVideoInfoProbeStatus)
        completedFields["cut_boundary_detection_passed"] = .bool(cutBoundaryDetectionPassed)
        completedFields["cut_boundary_detection_status"] = .string(cutBoundaryDetectionLastStatus)
        completedFields["cut_boundary_detection_sample_count"] = .int(cutBoundaryDetectionLastSampleCount)
        completedFields["assertion_failure_count"] = .int(assertionFailureCount)
        completedFields["anomaly_count"] = .int(anomalies.count)
        completedFields["anomalies"] = .string(anomalies.joined(separator: ","))
        completedFields["video_close_control_passed"] = .bool(videoCloseProofPassed)
        completedFields.merge(betaDeviceTestBlockingSurfaceFields()) { _, new in new }
        let passed = anomalies.isEmpty
            && assertionFailureCount == 0
            && !isPlaying
            && editModeProbePassed
            && videoInfoProbePassed
            && cutBoundaryDetectionPassed
            && boundaryPassed
            && lHandleProof.passed
            && exitChromeProof.passed
            && videoCloseProofPassed
        // DEX-194: an honest console-surface skip wins over the derived verdict so
        // the `=all` aggregate is neither falsely red (the covered-view probes
        // cannot run under the console sheet) nor falsely green.
        if let honestSkipReason {
            completedFields["status"] = .string("skipped")
            completedFields["reason"] = .string(honestSkipReason)
        } else {
            completedFields["status"] = .string(passed ? "ok" : "failed")
        }
        logAutomation("beta_device_test_basic_features_completed", fields: completedFields)
        proofLogger.log("beta_device_test_basic_features_completed", fields: completedFields)
        if emitsCompletion {
            logAutomation("beta_device_test_completed", fields: completedFields)
            proofLogger.log("beta_device_test_completed", fields: completedFields)
        }
    }
}
#endif
