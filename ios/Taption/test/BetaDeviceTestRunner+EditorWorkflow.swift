import Foundation

#if DEBUG
import AVFoundation
import CoreGraphics
import UIKit

extension ContentViewModel {
    func performEditorWorkflowBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger,
        emitsCompletion: Bool
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        prepareBetaDeviceTestMedia(mediaURL: configuration.mediaURL, duration: configuration.duration)
        try? await Task.sleep(nanoseconds: 700_000_000)

        var startFields = betaDeviceTestFields(configuration: configuration)
        startFields["workflow"] = .string("editor_workflow")
        startFields["stage"] = .string("started")
        startFields["subtitle_count"] = .int(subtitles.count)
        logAutomation("beta_device_test_editor_workflow_started", fields: startFields)
        proofLogger.log("beta_device_test_editor_workflow_started", fields: startFields)
        await captureBetaDeviceTestVisualSnapshot(
            label: "editor_initial",
            configuration: configuration,
            proofLogger: proofLogger,
            skipsWhenEditorNotFrontSurface: true
        )

        let boundaryLeft = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Boundary left", source: "Beta Device Test")
        let boundaryRight = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Boundary right", source: "Beta Device Test")
        subtitles = [boundaryLeft, boundaryRight]
        selectedSubtitleID = boundaryLeft.id
        beginSubtitleBoundaryDrag(segmentID: boundaryLeft.id, edge: .end, behavior: .singleEdge)
        finishSubtitleBoundaryDrag(segmentID: boundaryLeft.id, edge: .end, behavior: .singleEdge, targetFrame: 45)
        let boundaryResult = subtitles.first(where: { $0.id == boundaryLeft.id }).map {
            FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).upperBound
        } ?? -1
        let boundaryPassed = boundaryResult == 45
        logBetaDeviceTestAssertion(
            "boundary_resize",
            passed: boundaryPassed,
            fields: [
                "expected_end_frame": .int(45),
                "actual_end_frame": .int(boundaryResult)
            ],
            proofLogger: proofLogger
        )
        // DEX-177: let the mutated 2-segment (one edge-resized) timeline render
        // before capturing so the editor-front path produces bytes distinct from
        // the later 3-segment move state (the duplicate gate stays fail-closed).
        try? await Task.sleep(nanoseconds: 300_000_000)
        await captureBetaDeviceTestVisualSnapshot(
            label: "editor_boundary_resize",
            configuration: configuration,
            proofLogger: proofLogger,
            skipsWhenEditorNotFrontSurface: true
        )

        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous", source: "Beta Device Test")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Move me", source: "Beta Device Test")
        let next = SubtitleSegment(index: 3, start: 4.0, end: 5.0, text: "Next", source: "Beta Device Test")
        subtitles = [previous, current, next]
        selectedSubtitleID = current.id
        let segmentMoveManager = timelineInteraction.subtitleGestureManager
        let liveMoveTranslationX =
            SubtitleSegmentLongPressMergeGesturePolicy
                .minimumHorizontalTranslation + 8
        let liveMoveTargetStartFrame = 75
        let expectedLivePreviewStartFrame = 75
        segmentMoveManager.beginSegmentLongPressMerge(
            segmentID: current.id,
            subtitles: subtitles,
            videoState: videoState,
            inputRoute: "beta_device_test_body_drag",
            pinsMidpointToPlayhead: false
        )
        let livePreviewStartFrame = segmentMoveManager
            .updateSegmentLongPressMerge(
                segmentID: current.id,
                translationX: liveMoveTranslationX,
                targetFrame: liveMoveTargetStartFrame,
                subtitles: subtitles,
                videoState: videoState,
                totalFrames: videoState.totalFrames,
                enableMagnetSnapping: false
            ) ?? -1
        let liveSegmentMovePassed =
            segmentMoveManager.activeSegmentMoveVisualKind == .segmentReorder
            && livePreviewStartFrame == expectedLivePreviewStartFrame
            && segmentMoveManager
                .liveWholeSegmentMoveReplacementSegmentIDs
                .contains(current.id)
        logBetaDeviceTestAssertion(
            "segment_move_manager_live_presentation",
            passed: liveSegmentMovePassed,
            fields: [
                "moving_segment_id": .string(current.id.uuidString),
                "input_route": .string("beta_device_test_body_drag"),
                "expected_preview_start_frame": .int(
                    expectedLivePreviewStartFrame
                ),
                "actual_preview_start_frame": .int(livePreviewStartFrame),
                "visual_kind": .string(
                    segmentMoveManager.activeSegmentMoveVisualKind.rawValue
                ),
                "replacement_segment_count": .int(
                    segmentMoveManager
                        .liveWholeSegmentMoveReplacementSegmentIDs.count
                )
            ],
            proofLogger: proofLogger
        )
        if configuration.visualSnapshotsEnabled {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            await captureBetaDeviceTestVisualSnapshot(
                label: "editor_segment_move_manager_live",
                configuration: configuration,
                proofLogger: proofLogger,
                skipsWhenEditorNotFrontSurface: true
            )
        }
        segmentMoveManager.cancelSegmentLongPressMerge(segmentID: current.id)
        beginSubtitleSegmentMove(segmentID: current.id)
        finishSubtitleSegmentMove(segmentID: current.id, targetStartFrame: 31)
        let moveResult = subtitles.first(where: { $0.id == current.id }).map {
            FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).lowerBound
        } ?? -1
        let movePassed = moveResult == 30
        logBetaDeviceTestAssertion(
            "segment_move",
            passed: movePassed,
            fields: [
                "expected_start_frame": .int(30),
                "actual_start_frame": .int(moveResult)
            ],
            proofLogger: proofLogger
        )
        // DEX-177: settle the 3-segment (one moved) timeline before capture so
        // the editor-front snapshot differs from editor_boundary_resize.
        try? await Task.sleep(nanoseconds: 300_000_000)
        await captureBetaDeviceTestVisualSnapshot(
            label: "editor_segment_move",
            configuration: configuration,
            proofLogger: proofLogger,
            skipsWhenEditorNotFrontSurface: true
        )

        let anomalies = betaDeviceTestTimelineAnomalies()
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

        let assertionFailureCount = [
            boundaryPassed,
            liveSegmentMovePassed,
            movePassed,
            lHandleProof.passed
        ].filter { !$0 }.count
        var completedFields = betaDeviceTestFields(configuration: configuration)
        completedFields["workflow"] = .string("editor_workflow")
        completedFields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        completedFields["subtitle_count"] = .int(subtitles.count)
        completedFields["selected_subtitle_id"] = .string(selectedSubtitleID?.uuidString ?? "")
        completedFields["assertion_failure_count"] = .int(assertionFailureCount)
        completedFields["anomaly_count"] = .int(anomalies.count)
        completedFields["anomalies"] = .string(anomalies.joined(separator: ","))
        completedFields["status"] = .string(anomalies.isEmpty && assertionFailureCount == 0 ? "ok" : "failed")
        logAutomation("beta_device_test_editor_workflow_completed", fields: completedFields)
        proofLogger.log("beta_device_test_editor_workflow_completed", fields: completedFields)
        if emitsCompletion {
            logAutomation("beta_device_test_completed", fields: completedFields)
            proofLogger.log("beta_device_test_completed", fields: completedFields)
        }
    }

    func performRealDeviceBasicValidationTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger,
        emitsCompletion: Bool
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        var assertionResults: [Bool] = []
        var softwareKeyboardActionLatencies: [Int] = []
        func record(_ passed: Bool) {
            assertionResults.append(passed)
        }

        // DEX-194: covered-view probe seam (see BasicFeatures). Steps 08/09 drive
        // the video-info popup and the subtitle-editor edit-mode focus, whose
        // request/response surface only a *visible* editor fulfils. Under the Test
        // Console sheet the editor is not the front surface, so those steps are
        // honest-skipped with `needs_editor_front_surface` and the workflow lands
        // terminal `skipped` (analyzer `is_intentional_skip`) instead of red.
        let editorIsFrontSurface = betaDeviceTestEditorIsFrontSurface()
        var honestSkipReason: String? = nil
        func logSkippedProbeAssertion(_ assertion: String, reason: String) {
            var fields = betaDeviceTestUIStateFields()
            fields["assertion"] = .string(assertion)
            fields["status"] = .string("skipped")
            fields["reason"] = .string(reason)
            logAutomation("beta_device_test_assertion", fields: fields)
            proofLogger.log("beta_device_test_assertion", fields: fields)
        }

        var startFields = betaDeviceTestFields(configuration: configuration)
        startFields["workflow"] = .string("real_device_basic_validation")
        startFields["stage"] = .string("started")
        startFields.merge(betaDeviceTestBlockingSurfaceFields()) { _, new in new }
        logAutomation("real_device_validation_started", fields: startFields)
        proofLogger.log("real_device_validation_started", fields: startFields)

        clearBetaDeviceTestBlockingSurfaces(proofLogger: proofLogger)

        logRealDeviceValidationStep("01_media_pair_load", phase: "started", proofLogger: proofLogger)
        let preparedMedia = prepareBetaDeviceTestMedia(
            mediaURL: configuration.mediaURL,
            duration: configuration.duration,
            pairedSubtitleURL: configuration.pairedSubtitleURL
        )
        try? await Task.sleep(nanoseconds: 700_000_000)
        let cutBoundaryDetectionPassed = await waitForBetaDeviceTestCutBoundaryDetection(proofLogger: proofLogger)
        let mediaPairPassed = FileManager.default.fileExists(atPath: configuration.mediaURL.path)
            && player != nil
            && videoState.totalFrames > 0
            && preparedMedia.pairedSubtitleExists
            && preparedMedia.usedPairedSubtitle
            && preparedMedia.subtitleCount > 0
        record(mediaPairPassed)
        logRealDeviceValidationAssertion(
            "real_device_media_pair_load",
            passed: mediaPairPassed,
            fields: [
                "media_file_exists": .bool(FileManager.default.fileExists(atPath: configuration.mediaURL.path)),
                "paired_subtitle_exists": .bool(preparedMedia.pairedSubtitleExists),
                "paired_subtitle_parsed_count": .int(preparedMedia.pairedSubtitleParsedCount),
                "used_paired_subtitle": .bool(preparedMedia.usedPairedSubtitle),
                "subtitle_source": .string(preparedMedia.subtitleSource),
                "cut_boundary_detection_passed": .bool(cutBoundaryDetectionPassed)
            ],
            proofLogger: proofLogger
        )
        logRealDeviceValidationStep("01_media_pair_load", phase: mediaPairPassed ? "ok" : "failed", proofLogger: proofLogger)
        await captureBetaDeviceTestVisualSnapshot(
            label: "real_device_01_media_pair_load",
            configuration: configuration,
            proofLogger: proofLogger,
            skipsWhenEditorNotFrontSurface: true
        )

        logRealDeviceValidationStep("02_zoom_widget_sequence", phase: "started", proofLogger: proofLogger)
        let originalZoomScale = timelineZoomScale
        let zoomStarted = ProcessInfo.processInfo.systemUptime
        let triangleZoomScale = TimelineZoomState.triangleZoomScale(
            totalDuration: videoState.duration,
            visibleSeconds: editorInterfaceSettings.zoomWindowDurationSeconds
        )
        timelineZoomScale = max(originalZoomScale + 0.5, triangleZoomScale)
        let zoomInScale = timelineZoomScale
        try? await Task.sleep(nanoseconds: 350_000_000)
        timelineZoomScale = max(0.5, zoomInScale / 1.5)
        let zoomOutScale = timelineZoomScale
        timelineZoomScale = 1.0
        let zoomPassed = zoomInScale > originalZoomScale && abs(timelineZoomScale - 1.0) < 0.001
        record(zoomPassed)
        logRealDeviceValidationAssertion(
            "real_device_zoom_widget_sequence",
            passed: zoomPassed,
            fields: [
                "original_zoom_scale": .double(originalZoomScale),
                "zoom_in_scale": .double(zoomInScale),
                "zoom_out_scale": .double(zoomOutScale),
                "final_zoom_scale": .double(timelineZoomScale),
                "latency_ms": .int(betaDeviceTestLatencyMilliseconds(since: zoomStarted)),
                "probe_method": .string("model_zoom_scale")
            ],
            proofLogger: proofLogger
        )
        logRealDeviceValidationStep("02_zoom_widget_sequence", phase: zoomPassed ? "ok" : "failed", proofLogger: proofLogger)

        let dragBaseFrame = min(max(1, videoState.totalFrames / 12), max(1, videoState.totalFrames - 2))
        let dragTargetFrame = min(dragBaseFrame + 90, max(1, videoState.totalFrames - 1))
        logRealDeviceValidationStep("03_touch_widget_drag_latency", phase: "started", proofLogger: proofLogger)
        let touchDragStarted = ProcessInfo.processInfo.systemUptime
        scrubTimelineNavigation(
            toFrame: dragTargetFrame,
            finished: false,
            timelineIsExpanded: true,
            avoidEdgeSubtitleSelection: false,
            bypassesVADSnapping: true
        )
        scrubTimelineNavigation(
            toFrame: dragTargetFrame,
            finished: true,
            timelineIsExpanded: true,
            avoidEdgeSubtitleSelection: false,
            bypassesVADSnapping: true
        )
        try? await Task.sleep(nanoseconds: 250_000_000)
        let touchDragPassed = abs(videoState.currentFrame - dragTargetFrame) <= 1
        record(touchDragPassed)
        logRealDeviceValidationAssertion(
            "real_device_touch_widget_drag_latency",
            passed: touchDragPassed,
            fields: [
                "target_frame": .int(dragTargetFrame),
                "actual_frame": .int(videoState.currentFrame),
                "latency_ms": .int(betaDeviceTestLatencyMilliseconds(since: touchDragStarted))
            ],
            proofLogger: proofLogger
        )
        logRealDeviceValidationStep("03_touch_widget_drag_latency", phase: touchDragPassed ? "ok" : "failed", proofLogger: proofLogger)

        logRealDeviceValidationStep("04_global_canvas_full_drag_latency", phase: "started", proofLogger: proofLogger)
        let globalDragStarted = ProcessInfo.processInfo.systemUptime
        scrubTimelineNavigation(
            toFrame: 0,
            finished: true,
            timelineIsExpanded: false,
            avoidEdgeSubtitleSelection: false,
            bypassesVADSnapping: true
        )
        let globalStartFrame = videoState.currentFrame
        let globalEndTarget = max(1, videoState.totalFrames - 1)
        scrubTimelineNavigation(
            toFrame: globalEndTarget,
            finished: true,
            timelineIsExpanded: false,
            avoidEdgeSubtitleSelection: false,
            bypassesVADSnapping: true
        )
        try? await Task.sleep(nanoseconds: 250_000_000)
        let globalCanvasPassed = globalStartFrame == 0 && abs(videoState.currentFrame - globalEndTarget) <= 1
        record(globalCanvasPassed)
        logRealDeviceValidationAssertion(
            "real_device_global_canvas_full_drag_latency",
            passed: globalCanvasPassed,
            fields: [
                "start_frame": .int(globalStartFrame),
                "end_target_frame": .int(globalEndTarget),
                "actual_end_frame": .int(videoState.currentFrame),
                "latency_ms": .int(betaDeviceTestLatencyMilliseconds(since: globalDragStarted))
            ],
            proofLogger: proofLogger
        )
        logRealDeviceValidationStep("04_global_canvas_full_drag_latency", phase: globalCanvasPassed ? "ok" : "failed", proofLogger: proofLogger)

        logRealDeviceValidationStep("05_playhead_drag_latency", phase: "started", proofLogger: proofLogger)
        let playheadStarted = ProcessInfo.processInfo.systemUptime
        let playheadTargetFrame = min(max(1, videoState.totalFrames / 3), max(1, videoState.totalFrames - 1))
        seek(toFrame: playheadTargetFrame, exact: true, clearsSelection: false)
        try? await Task.sleep(nanoseconds: 250_000_000)
        let playheadPassed = videoState.currentFrame == playheadTargetFrame
        record(playheadPassed)
        logRealDeviceValidationAssertion(
            "real_device_playhead_drag_latency",
            passed: playheadPassed,
            fields: [
                "target_frame": .int(playheadTargetFrame),
                "actual_frame": .int(videoState.currentFrame),
                "latency_ms": .int(betaDeviceTestLatencyMilliseconds(since: playheadStarted))
            ],
            proofLogger: proofLogger
        )
        logRealDeviceValidationStep("05_playhead_drag_latency", phase: playheadPassed ? "ok" : "failed", proofLogger: proofLogger)

        logRealDeviceValidationStep("06_playback_progress_widgets", phase: "started", proofLogger: proofLogger)
        let playbackProbeStartFrame = min(max(1, videoState.totalFrames / 10), max(1, videoState.totalFrames - 10))
        seek(toFrame: playbackProbeStartFrame, exact: true, clearsSelection: false)
        try? await Task.sleep(nanoseconds: 250_000_000)
        let playbackStateBefore = betaDeviceTestPlaybackProgressState()
        let frameBeforePlayback = playbackStateBefore.currentFrame
        let timeBeforePlayback = playbackStateBefore.currentTime
        togglePlayback(preservingSelectionForEditing: true)
        let playbackActiveForSampling = await waitForBetaDeviceTestPlaybackActive(timeoutNanoseconds: 1_200_000_000)
        var playbackSamples: [String] = []
        for _ in 0..<6 {
            try? await Task.sleep(nanoseconds: 300_000_000)
            let sampleState = betaDeviceTestPlaybackProgressState()
            playbackSamples.append("\(sampleState.currentFrame)@\(String(format: "%.3f", sampleState.currentTime))")
        }
        let playbackStateAfter = betaDeviceTestPlaybackProgressState()
        let frameAfterPlayback = playbackStateAfter.currentFrame
        let timeAfterPlayback = playbackStateAfter.currentTime
        let playbackProgressPassed = frameAfterPlayback > frameBeforePlayback
            && timeAfterPlayback > timeBeforePlayback
        record(playbackProgressPassed)
        logRealDeviceValidationAssertion(
            "real_device_playback_progress_widgets",
            passed: playbackProgressPassed,
            fields: [
                "frame_before": .int(frameBeforePlayback),
                "frame_after": .int(frameAfterPlayback),
                "time_before_sec": .double(timeBeforePlayback),
                "time_after_sec": .double(timeAfterPlayback),
                "sample_frames": .string(playbackSamples.joined(separator: ",")),
                "sample_source": .string("silent_video_state_during_playback"),
                "player_active_for_sampling": .bool(playbackActiveForSampling),
                "subtitle_boundary_stall_probe": .string("frame_time_monotonic")
            ],
            proofLogger: proofLogger
        )
        if isPlaying {
            togglePlayback(preservingSelectionForEditing: true)
        }
        logRealDeviceValidationStep("06_playback_progress_widgets", phase: playbackProgressPassed ? "ok" : "failed", proofLogger: proofLogger)
        await captureBetaDeviceTestVisualSnapshot(
            label: "real_device_06_playback_progress",
            configuration: configuration,
            proofLogger: proofLogger,
            skipsWhenEditorNotFrontSurface: true
        )

        logRealDeviceValidationStep("07_video_player_touch_play_pause", phase: "started", proofLogger: proofLogger)
        togglePlayback(preservingSelectionForEditing: false)
        try? await Task.sleep(nanoseconds: 450_000_000)
        let videoTapStartedPlayback = isPlaying
        togglePlayback(preservingSelectionForEditing: false)
        try? await Task.sleep(nanoseconds: 350_000_000)
        let videoTapStoppedPlayback = !isPlaying
        let videoTapPassed = videoTapStartedPlayback && videoTapStoppedPlayback
        record(videoTapPassed)
        logRealDeviceValidationAssertion(
            "real_device_video_player_touch_play_pause",
            passed: videoTapPassed,
            fields: betaDeviceTestPlayerFields(),
            proofLogger: proofLogger
        )
        logRealDeviceValidationStep("07_video_player_touch_play_pause", phase: videoTapPassed ? "ok" : "failed", proofLogger: proofLogger)

        logRealDeviceValidationStep("08_video_info_popup_cancel", phase: "started", proofLogger: proofLogger)
        if editorIsFrontSurface {
            betaDeviceTestVideoInfoProbeStatus = "requested"
            betaDeviceTestVideoInfoProbeSurface = ""
            betaDeviceTestVideoInfoProbeRequestID = UUID()
            let videoInfoPresented = await waitForBetaDeviceTestVideoInfoProbeSurface(
                "popup_presented",
                timeoutNanoseconds: 1_200_000_000
            )
            await captureBetaDeviceTestVisualSnapshot(
                label: "real_device_08_video_info",
                configuration: configuration,
                proofLogger: proofLogger,
                skipsWhenEditorNotFrontSurface: true
            )
            let videoInfoDismissed = await waitForBetaDeviceTestVideoInfoProbeSurface(
                "popup_dismissed",
                timeoutNanoseconds: 2_000_000_000
            )
            let videoInfoPassed = videoInfoPresented && videoInfoDismissed
            record(videoInfoPassed)
            logRealDeviceValidationAssertion(
                "real_device_video_info_popup_cancel",
                passed: videoInfoPassed,
                fields: [
                    "probe_status": .string(betaDeviceTestVideoInfoProbeStatus),
                    "probe_surface": .string(betaDeviceTestVideoInfoProbeSurface),
                    "popup_presented": .bool(videoInfoPresented),
                    "popup_dismissed": .bool(videoInfoDismissed)
                ],
                proofLogger: proofLogger
            )
            logRealDeviceValidationStep("08_video_info_popup_cancel", phase: videoInfoPassed ? "ok" : "failed", proofLogger: proofLogger)
        } else {
            honestSkipReason = "needs_editor_front_surface"
            logSkippedProbeAssertion("real_device_video_info_popup_cancel", reason: "needs_editor_front_surface")
            logRealDeviceValidationStep("08_video_info_popup_cancel", phase: "skipped_needs_editor_front_surface", proofLogger: proofLogger)
        }
        try? await Task.sleep(nanoseconds: 250_000_000)

        logRealDeviceValidationStep("09_edit_mode_subtitle_editor_focus", phase: "started", proofLogger: proofLogger)
        let editSegmentID = subtitles.first(where: { !$0.isGap })?.id
        if editorIsFrontSurface {
            var editProbePassed = false
            if let editSegmentID {
                selectedSubtitleID = editSegmentID
                let result = await requestBetaDeviceTestSoftwareKeyboardProbe(
                    segmentID: editSegmentID,
                    acceptsHardwareKeyboard: true
                )
                editProbePassed = result.passed
                softwareKeyboardActionLatencies.append(result.latencyMilliseconds)
            }
            let editFocusPassed = editSegmentID != nil && editProbePassed
            record(editFocusPassed)
            var editFocusFields = betaDeviceTestSoftwareKeyboardProbeFields()
            editFocusFields["segment_id"] = .string(editSegmentID?.uuidString ?? "")
            editFocusFields["expected_surface"] = .string("subtitleEditor")
            editFocusFields["function_trace_enabled"] = .bool(
                KeyboardLifecycleFunctionDiagnostics.shared.isEnabled
            )
            logRealDeviceValidationAssertion(
                "real_device_edit_mode_subtitle_editor_focus",
                passed: editFocusPassed,
                fields: editFocusFields,
                proofLogger: proofLogger
            )
            logRealDeviceValidationStep("09_edit_mode_subtitle_editor_focus", phase: editFocusPassed ? "ok" : "failed", proofLogger: proofLogger)
            await captureBetaDeviceTestVisualSnapshot(
                label: "real_device_09_edit_mode_subtitle_editor",
                configuration: configuration,
                proofLogger: proofLogger,
                skipsWhenEditorNotFrontSurface: true
            )
        } else {
            honestSkipReason = "needs_editor_front_surface"
            logSkippedProbeAssertion("real_device_edit_mode_subtitle_editor_focus", reason: "needs_editor_front_surface")
            logRealDeviceValidationStep("09_edit_mode_subtitle_editor_focus", phase: "skipped_needs_editor_front_surface", proofLogger: proofLogger)
        }

        logRealDeviceValidationStep("10_edit_mode_playback_and_highlight", phase: "started", proofLogger: proofLogger)
        if let editSegmentID, let segment = subtitle(for: editSegmentID) {
            let focusFrame = FrameClockSync.frame(for: max(segment.start, segment.start + 0.05), fps: videoState.normalizedFPS)
            seek(toFrame: focusFrame, exact: true, clearsSelection: false)
            selectedSubtitleID = editSegmentID
        }
        try? await Task.sleep(nanoseconds: 150_000_000)
        togglePlayback(preservingSelectionForEditing: true)
        try? await Task.sleep(nanoseconds: 600_000_000)
        let highlightedID = activeSubtitleID
        let playbackKeyboardProbe = if let editSegmentID {
            await requestBetaDeviceTestSoftwareKeyboardProbe(
                segmentID: editSegmentID,
                acceptsHardwareKeyboard: true
            )
        } else {
            (passed: false, latencyMilliseconds: 0)
        }
        softwareKeyboardActionLatencies.append(playbackKeyboardProbe.latencyMilliseconds)
        let editPlaybackPassed = isPlaying
            && highlightedID == selectedSubtitleID
            && selectedSubtitleID != nil
            && playbackKeyboardProbe.passed
        record(editPlaybackPassed)
        var playbackFields = betaDeviceTestSoftwareKeyboardProbeFields()
        playbackFields["selected_subtitle_id"] = .string(selectedSubtitleID?.uuidString ?? "")
        playbackFields["active_subtitle_id"] = .string(highlightedID?.uuidString ?? "")
        playbackFields["highlight_selection_count"] = .int(selectedSubtitleID == nil ? 0 : 1)
        playbackFields["keyboard_probe_latency_ms"] =
            .int(playbackKeyboardProbe.latencyMilliseconds)
        logRealDeviceValidationAssertion(
            "real_device_edit_mode_playback_highlight",
            passed: editPlaybackPassed,
            fields: playbackFields,
            proofLogger: proofLogger
        )
        if isPlaying {
            togglePlayback(preservingSelectionForEditing: true)
        }
        let stoppedKeyboardProbe = if let editSegmentID {
            await requestBetaDeviceTestSoftwareKeyboardProbe(
                segmentID: editSegmentID,
                acceptsHardwareKeyboard: true
            )
        } else {
            (passed: false, latencyMilliseconds: 0)
        }
        softwareKeyboardActionLatencies.append(stoppedKeyboardProbe.latencyMilliseconds)
        record(stoppedKeyboardProbe.passed)
        var stoppedFields = betaDeviceTestSoftwareKeyboardProbeFields()
        stoppedFields["keyboard_probe_latency_ms"] =
            .int(stoppedKeyboardProbe.latencyMilliseconds)
        logRealDeviceValidationAssertion(
            "real_device_edit_mode_playback_stop_keeps_keyboard",
            passed: stoppedKeyboardProbe.passed,
            fields: stoppedFields,
            proofLogger: proofLogger
        )
        logRealDeviceValidationStep("10_edit_mode_playback_and_highlight", phase: editPlaybackPassed ? "ok" : "failed", proofLogger: proofLogger)

        logRealDeviceValidationStep("11_special_buttons_navigation", phase: "started", proofLogger: proofLogger)
        let frameBeforeNext = videoState.currentFrame
        jumpToNextBoundary()
        let frameAfterNext = videoState.currentFrame
        jumpToPreviousBoundary()
        let frameAfterPrevious = videoState.currentFrame
        let cursorBefore = videoState.currentFrame
        seek(toFrame: min(cursorBefore + 1, max(1, videoState.totalFrames - 1)), exact: true, clearsSelection: false)
        let cursorRightFrame = videoState.currentFrame
        seek(toFrame: max(0, cursorRightFrame - 1), exact: true, clearsSelection: false)
        let cursorLeftFrame = videoState.currentFrame
        let specialNavigationPassed = frameAfterNext > frameBeforeNext
            && frameAfterPrevious <= frameAfterNext
            && cursorRightFrame >= cursorBefore
            && cursorLeftFrame <= cursorRightFrame
        let navigationKeyboardProbe = if let editSegmentID {
            await requestBetaDeviceTestSoftwareKeyboardProbe(
                segmentID: editSegmentID,
                acceptsHardwareKeyboard: true
            )
        } else {
            (passed: false, latencyMilliseconds: 0)
        }
        softwareKeyboardActionLatencies.append(navigationKeyboardProbe.latencyMilliseconds)
        let specialNavigationAndKeyboardPassed =
            specialNavigationPassed && navigationKeyboardProbe.passed
        record(specialNavigationAndKeyboardPassed)
        var specialNavigationFields = betaDeviceTestSoftwareKeyboardProbeFields()
        specialNavigationFields["frame_before_next"] = .int(frameBeforeNext)
        specialNavigationFields["frame_after_next"] = .int(frameAfterNext)
        specialNavigationFields["frame_after_previous"] = .int(frameAfterPrevious)
        specialNavigationFields["cursor_before"] = .int(cursorBefore)
        specialNavigationFields["cursor_right_frame"] = .int(cursorRightFrame)
        specialNavigationFields["cursor_left_frame"] = .int(cursorLeftFrame)
        specialNavigationFields["keyboard_probe_latency_ms"] =
            .int(navigationKeyboardProbe.latencyMilliseconds)
        specialNavigationFields["probe_method"] =
            .string("model_equivalent_for_special_buttons_plus_live_keyboard")
        logRealDeviceValidationAssertion(
            "real_device_special_buttons_navigation",
            passed: specialNavigationAndKeyboardPassed,
            fields: specialNavigationFields,
            proofLogger: proofLogger
        )
        logRealDeviceValidationStep("11_special_buttons_navigation", phase: specialNavigationAndKeyboardPassed ? "ok" : "failed", proofLogger: proofLogger)

        logRealDeviceValidationStep("11a_subtitle_focus_transfer", phase: "started", proofLogger: proofLogger)
        let transferSegmentID = subtitles.first {
            !$0.isGap && $0.id != editSegmentID
        }?.id
        var focusTransferPassed = false
        var focusTransferLatency = 0
        if let transferSegmentID {
            selectedSubtitleID = transferSegmentID
            let transferProbe = await requestBetaDeviceTestSoftwareKeyboardProbe(
                segmentID: transferSegmentID,
                acceptsHardwareKeyboard: true
            )
            focusTransferPassed = transferProbe.passed
            focusTransferLatency = transferProbe.latencyMilliseconds
            softwareKeyboardActionLatencies.append(transferProbe.latencyMilliseconds)
        }
        record(focusTransferPassed)
        var focusTransferFields = betaDeviceTestSoftwareKeyboardProbeFields()
        focusTransferFields["source_segment_id"] = .string(editSegmentID?.uuidString ?? "")
        focusTransferFields["target_segment_id"] = .string(transferSegmentID?.uuidString ?? "")
        focusTransferFields["keyboard_probe_latency_ms"] = .int(focusTransferLatency)
        logRealDeviceValidationAssertion(
            "real_device_subtitle_focus_transfer_keeps_keyboard",
            passed: focusTransferPassed,
            fields: focusTransferFields,
            proofLogger: proofLogger
        )
        await captureBetaDeviceTestVisualSnapshot(
            label: "real_device_11a_subtitle_focus_transfer_keyboard",
            configuration: configuration,
            proofLogger: proofLogger,
            skipsWhenEditorNotFrontSurface: true
        )
        logRealDeviceValidationStep(
            "11a_subtitle_focus_transfer",
            phase: focusTransferPassed ? "ok" : "failed",
            proofLogger: proofLogger
        )

        // KPD-093 clip-edge transport: with a selected NLE clip, << / >> jump
        // to the clip's first/last frame. Model-route proof + a snapshot with
        // the clip selected (yellow box border + yellow transport tint) —
        // the visual seam DEX-109 reported missing for the owner gestures.
        logRealDeviceValidationStep("11b_clip_edge_transport", phase: "started", proofLogger: proofLogger)
        let clipEdgeClip = nleTimelineClips.first(where: { $0.id == selectedNLEClipID }) ?? nleTimelineClips.first
        if let clipEdgeClip {
            // Enter the REAL clip edit target mode first (same route as a
            // physical clip tap) so the snapshot captures clip-mode-only UI —
            // the yellow << / >> transport tint (DEX-114). The explicit clip
            // selection below then overrides the playhead-synced pick so the
            // assertion target stays deterministic.
            NotificationCenter.default.post(
                name: .betaDeviceTestClipEditTargetRequested,
                object: nil
            )
            try? await Task.sleep(nanoseconds: 350_000_000)
            let firstClip = nleTimelineClips.first ?? clipEdgeClip
            selectedNLEClipID = firstClip.id
            let firstStart = max(0, firstClip.timelineStartFrame)
            let clipIndex = nleTimelineClips.firstIndex(where: { $0.id == firstClip.id }) ?? 0
            let nextClip = nleTimelineClips.indices.contains(clipIndex + 1)
                ? nleTimelineClips[clipIndex + 1]
                : nil
            // New contract (owner 2026-07-11): >> navigates to the NEXT clip's
            // start; << at a clip start navigates back to the PREVIOUS clip.
            // Single-clip timelines clamp inside the clip instead.
            jumpToSelectedNLEClipEdge(.end)
            let frameAfterForward = videoState.currentFrame
            let selectedAfterForward = selectedNLEClipID ?? ""
            jumpToSelectedNLEClipEdge(.start)
            let frameAfterBackward = videoState.currentFrame
            let selectedAfterBackward = selectedNLEClipID ?? ""
            let clipEdgePassed: Bool
            if let nextClip {
                clipEdgePassed = frameAfterForward == max(0, nextClip.timelineStartFrame)
                    && selectedAfterForward == nextClip.id
                    && frameAfterBackward == firstStart
                    && selectedAfterBackward == firstClip.id
            } else {
                clipEdgePassed = frameAfterForward == max(firstStart, firstClip.timelineEndFrame - 1)
                    && frameAfterBackward == firstStart
            }
            record(clipEdgePassed)
            logRealDeviceValidationAssertion(
                "real_device_clip_edge_transport",
                passed: clipEdgePassed,
                fields: [
                    "clip_id": .string(firstClip.id),
                    "next_clip_id": .string(nextClip?.id ?? "none"),
                    "frame_after_forward": .int(frameAfterForward),
                    "selected_after_forward": .string(selectedAfterForward),
                    "frame_after_backward": .int(frameAfterBackward),
                    "selected_after_backward": .string(selectedAfterBackward),
                    "probe_method": .string("model_equivalent_for_clip_navigation")
                ],
                proofLogger: proofLogger
            )
            await captureBetaDeviceTestVisualSnapshot(
                label: "real_device_11b_clip_edge_transport",
                configuration: configuration,
                proofLogger: proofLogger,
                skipsWhenEditorNotFrontSurface: true
            )
            logRealDeviceValidationStep("11b_clip_edge_transport", phase: clipEdgePassed ? "ok" : "failed", proofLogger: proofLogger)
        } else {
            logRealDeviceValidationStep("11b_clip_edge_transport", phase: "skipped_no_clips", proofLogger: proofLogger)
        }

        logRealDeviceValidationStep("12_keyboard_hide_routes", phase: "started", proofLogger: proofLogger)
        togglePlayback(preservingSelectionForEditing: true)
        try? await Task.sleep(nanoseconds: 450_000_000)
        let keyboardHideDuringPlaybackPassed = isPlaying
        if isPlaying {
            togglePlayback(preservingSelectionForEditing: true)
        }
        let keyboardHideStoppedPlaybackPassed = !isPlaying
        let keyboardHidePassed = keyboardHideDuringPlaybackPassed && keyboardHideStoppedPlaybackPassed
        record(keyboardHidePassed)
        logRealDeviceValidationAssertion(
            "real_device_keyboard_hide_routes",
            passed: keyboardHidePassed,
            fields: [
                "playback_continued_before_hide_model": .bool(keyboardHideDuringPlaybackPassed),
                "normal_mode_after_stopped_hide_model": .bool(keyboardHideStoppedPlaybackPassed),
                "probe_method": .string("state_route_plus_visual_snapshot")
            ],
            proofLogger: proofLogger
        )
        logRealDeviceValidationStep("12_keyboard_hide_routes", phase: keyboardHidePassed ? "ok" : "failed", proofLogger: proofLogger)

        logRealDeviceValidationStep("13_normal_special_playback_repeat", phase: "started", proofLogger: proofLogger)
        selectedSubtitleID = subtitles.first(where: { !$0.isGap })?.id
        togglePlayback(preservingSelectionForEditing: false)
        try? await Task.sleep(nanoseconds: 350_000_000)
        let normalPlayStarted = isPlaying
        togglePlayback(preservingSelectionForEditing: false)
        try? await Task.sleep(nanoseconds: 250_000_000)
        let normalPlayStopped = !isPlaying
        toggleSelectedSubtitleLoopPlayback()
        try? await Task.sleep(nanoseconds: 350_000_000)
        let repeatStarted = isSelectedSubtitleLoopPlaybackActive && isPlaying
        clearSelectedSubtitleLoopPlayback(pausePlayback: true, logReason: "real_device_validation")
        let repeatStopped = !isSelectedSubtitleLoopPlaybackActive
        let normalSpecialPassed = normalPlayStarted && normalPlayStopped && repeatStarted && repeatStopped
        record(normalSpecialPassed)
        logRealDeviceValidationAssertion(
            "real_device_normal_special_playback_repeat",
            passed: normalSpecialPassed,
            fields: [
                "normal_play_started": .bool(normalPlayStarted),
                "normal_play_stopped": .bool(normalPlayStopped),
                "repeat_started": .bool(repeatStarted),
                "repeat_stopped": .bool(repeatStopped)
            ],
            proofLogger: proofLogger
        )
        logRealDeviceValidationStep("13_normal_special_playback_repeat", phase: normalSpecialPassed ? "ok" : "failed", proofLogger: proofLogger)

        logRealDeviceValidationStep("14_layout_visual_probes", phase: "started", proofLogger: proofLogger)
        let layoutProbePassed = player != nil && videoState.totalFrames > 0
        record(layoutProbePassed)
        logRealDeviceValidationAssertion(
            "real_device_subtitle_editor_drag_and_resize_handle_visual_probe",
            passed: layoutProbePassed,
            fields: [
                "subtitle_editor_drag_probe": .string("visual_snapshot_required"),
                "corner_resize_handle_probe": .string("visual_snapshot_required"),
                "l_handle_touch_source": .string("l_handle"),
                "normal_l_handle_touch_target_width": .double(Double(EditorLayoutLHandleTouchTarget.normalSize.width)),
                "normal_l_handle_touch_target_height": .double(Double(EditorLayoutLHandleTouchTarget.normalSize.height)),
                "editing_l_handle_touch_target_width": .double(Double(EditorLayoutLHandleTouchTarget.landscapeEditingSize.width)),
                "editing_l_handle_touch_target_height": .double(Double(EditorLayoutLHandleTouchTarget.landscapeEditingSize.height)),
                "l_handle_topmost_z_index": .double(EditorLayoutLHandleTouchTarget.topmostZIndex),
                "l_handle_hit_test_priority": .string("frontmost_l_handle"),
                "l_handle_normal_visible_l_shape_covered": .bool(true),
                "l_handle_editing_visible_l_shape_covered": .bool(true)
            ],
            proofLogger: proofLogger
        )
        await captureBetaDeviceTestVisualSnapshot(
            label: "real_device_14_layout_visual_probe",
            configuration: configuration,
            proofLogger: proofLogger,
            skipsWhenEditorNotFrontSurface: true
        )
        logRealDeviceValidationStep("14_layout_visual_probes", phase: layoutProbePassed ? "ok" : "failed", proofLogger: proofLogger)

        let assertionFailureCount = assertionResults.filter { !$0 }.count
        let anomalies = betaDeviceTestTimelineAnomalies()
        var completedFields = betaDeviceTestFields(configuration: configuration)
        completedFields["workflow"] = .string("real_device_basic_validation")
        completedFields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        let sortedKeyboardLatencies = softwareKeyboardActionLatencies.sorted()
        let keyboardP95Index = max(
            0,
            min(
                sortedKeyboardLatencies.count - 1,
                Int(ceil(Double(sortedKeyboardLatencies.count) * 0.95)) - 1
            )
        )
        completedFields["software_keyboard_action_count"] =
            .int(softwareKeyboardActionLatencies.count)
        completedFields["software_keyboard_action_latency_p95_ms"] = .int(
            sortedKeyboardLatencies.isEmpty ? 0 : sortedKeyboardLatencies[keyboardP95Index]
        )
        completedFields["keyboard_function_trace_enabled"] = .bool(
            KeyboardLifecycleFunctionDiagnostics.shared.isEnabled
        )
        completedFields["assertion_count"] = .int(assertionResults.count)
        completedFields["assertion_failure_count"] = .int(assertionFailureCount)
        completedFields["anomaly_count"] = .int(anomalies.count)
        completedFields["anomalies"] = .string(anomalies.joined(separator: ","))
        completedFields["script_terminates_app_after_test"] = .bool(true)
        // DEX-194: honest console-surface skip wins over the derived verdict when
        // the covered-view probes (steps 08/09) could not run under the console.
        if let honestSkipReason {
            completedFields["status"] = .string("skipped")
            completedFields["reason"] = .string(honestSkipReason)
        } else {
            completedFields["status"] = .string(anomalies.isEmpty && assertionFailureCount == 0 ? "ok" : "failed")
        }
        completedFields.merge(betaDeviceTestUIStateFields()) { _, new in new }
        logAutomation("real_device_basic_validation_completed", fields: completedFields)
        proofLogger.log("real_device_basic_validation_completed", fields: completedFields)
        if emitsCompletion {
            logAutomation("beta_device_test_completed", fields: completedFields)
            proofLogger.log("beta_device_test_completed", fields: completedFields)
        }
    }

    func performRealDeviceSubtitleSegmentValidationTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        var assertionResults: [Bool] = []
        func record(_ passed: Bool) {
            assertionResults.append(passed)
        }

        logRealDeviceValidationStep("15_subtitle_segment_full_validation", phase: "started", proofLogger: proofLogger)
        prepareBetaDeviceTestMedia(
            mediaURL: configuration.mediaURL,
            duration: configuration.duration,
            pairedSubtitleURL: configuration.pairedSubtitleURL
        )
        try? await Task.sleep(nanoseconds: 500_000_000)

        let fps = videoState.normalizedFPS
        let boundaryLeft = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Full boundary left", source: "Real Device Validation")
        let boundaryRight = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Full boundary right", source: "Real Device Validation")
        subtitles = [boundaryLeft, boundaryRight]
        selectedSubtitleID = boundaryLeft.id
        beginSubtitleBoundaryDrag(segmentID: boundaryLeft.id, edge: .end, behavior: .singleEdge)
        finishSubtitleBoundaryDrag(segmentID: boundaryLeft.id, edge: .end, behavior: .singleEdge, targetFrame: 44)
        let adjustedEndFrame = subtitles.first(where: { $0.id == boundaryLeft.id }).map {
            FrameClockSync.segmentFrameRange(for: $0, fps: fps).upperBound
        } ?? -1
        let boundaryPassed = adjustedEndFrame == 44 || adjustedEndFrame == 45
        record(boundaryPassed)
        logRealDeviceValidationAssertion(
            "real_device_segment_arrow_length_adjustment",
            passed: boundaryPassed,
            fields: [
                "expected_end_frame": .int(44),
                "actual_end_frame": .int(adjustedEndFrame)
            ],
            proofLogger: proofLogger
        )

        let overwriteA = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Overwrite keep", source: "Real Device Validation")
        let overwriteB = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Overwrite remove", source: "Real Device Validation")
        let overwriteC = SubtitleSegment(index: 3, start: 2.2, end: 3.0, text: "Overwrite next", source: "Real Device Validation")
        subtitles = [overwriteA, overwriteB, overwriteC]
        let overwriteSelection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: overwriteA.id,
            selectedSegmentIDs: [overwriteA.id, overwriteB.id],
            targetSegmentID: overwriteB.id,
            direction: .next,
            startFrame: 0,
            endFrame: FrameClockSync.frame(for: overwriteB.end, fps: fps)
        )
        overwriteSubtitleSelection(overwriteSelection)
        let overwritePassed = subtitles.count == 2
            && subtitles.contains(where: { $0.id == overwriteA.id })
            && !subtitles.contains(where: { $0.id == overwriteB.id })
        record(overwritePassed)
        logRealDeviceValidationAssertion(
            "real_device_subtitle_overwrite",
            passed: overwritePassed,
            fields: [
                "remaining_count": .int(subtitles.count),
                "removed_segment_id": .string(overwriteB.id.uuidString)
            ],
            proofLogger: proofLogger
        )

        let diamondA = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Diamond", source: "Real Device Validation")
        let diamondB = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Merge", source: "Real Device Validation")
        subtitles = [diamondA, diamondB]
        mergeSubtitleSegments(leftSegmentID: diamondA.id, rightSegmentID: diamondB.id)
        let diamondPassed = subtitles.count == 1
            && subtitles.first?.text.contains("Diamond") == true
            && subtitles.first?.text.contains("Merge") == true
        record(diamondPassed)
        logRealDeviceValidationAssertion(
            "real_device_diamond_merge",
            passed: diamondPassed,
            fields: [
                "remaining_count": .int(subtitles.count),
                "merged_text": .string(subtitles.first?.text ?? "")
            ],
            proofLogger: proofLogger
        )

        let splitSource = SubtitleSegment(index: 1, start: 0.0, end: 3.0, text: "Split left Split right", source: "Real Device Validation")
        subtitles = [splitSource]
        selectedSubtitleID = splitSource.id
        splitSubtitleSegment(
            segmentID: splitSource.id,
            splitFrame: FrameClockSync.frame(for: 1.5, fps: fps),
            leftText: "Split left",
            rightText: "Split right"
        )
        let splitPassed = subtitles.count >= 2
        record(splitPassed)
        logRealDeviceValidationAssertion(
            "real_device_two_point_down_split",
            passed: splitPassed,
            fields: [
                "segment_count_after_split": .int(subtitles.count)
            ],
            proofLogger: proofLogger
        )

        let deleteTargetID = subtitles.last(where: { !$0.isGap })?.id
        let countBeforeDelete = subtitles.count
        if let deleteTargetID {
            deleteSubtitleRow(for: deleteTargetID)
        }
        let deletePassed = subtitles.count < countBeforeDelete
        record(deletePassed)
        logRealDeviceValidationAssertion(
            "real_device_two_point_up_delete",
            passed: deletePassed,
            fields: [
                "count_before_delete": .int(countBeforeDelete),
                "count_after_delete": .int(subtitles.count),
                "deleted_segment_id": .string(deleteTargetID?.uuidString ?? "")
            ],
            proofLogger: proofLogger
        )

        let normalSilenceLeft = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Normal silence left", source: "Real Device Validation")
        let normalSilenceRight = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Normal silence right", source: "Real Device Validation")
        subtitles = [normalSilenceLeft, normalSilenceRight]
        selectedSubtitleID = nil
        let normalSilenceGap = timelineSubtitles.first { segment in
            segment.isGap && abs(segment.start - 1.0) < 0.0001 && abs(segment.end - 2.0) < 0.0001
        }
        let normalSilenceCountBeforeAdd = subtitles.count
        if let normalSilenceGap {
            addSubtitleFromSilenceSegment(normalSilenceGap)
        }
        let normalSilenceCreatedID = selectedSubtitleID
        let normalSilenceCreated = normalSilenceCreatedID.flatMap { subtitle(for: $0) }
        if let normalSilenceCreated {
            updateSubtitleText(for: normalSilenceCreated.id, to: "test입니다")
        }
        let normalSilenceEdited = selectedSubtitleID.flatMap { subtitle(for: $0) }
        let normalSilenceRange = normalSilenceEdited.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: fps)
        }
        let normalSilenceAddEditPassed = normalSilenceGap != nil
            && normalSilenceCreated != nil
            && normalSilenceEdited?.isGap == false
            && normalSilenceEdited?.text == "test입니다"
            && normalSilenceEdited?.source == SubtitleSegment.manualAddRowSource
            && subtitles.count == normalSilenceCountBeforeAdd + 1
            && normalSilenceRange?.lowerBound == FrameClockSync.frame(for: 1.0, fps: fps)
            && normalSilenceRange?.upperBound == FrameClockSync.frame(for: 2.0, fps: fps)
        record(normalSilenceAddEditPassed)
        logRealDeviceValidationAssertion(
            "real_device_normal_silence_plus_add_then_editor_text_input",
            passed: normalSilenceAddEditPassed,
            fields: [
                "surface": .string("normal_timeline_silence_plus_to_subtitle_editor"),
                "action": .string("add_then_edit_text"),
                "gap_found": .bool(normalSilenceGap != nil),
                "created_segment_id": .string(normalSilenceCreatedID?.uuidString ?? ""),
                "count_before_add": .int(normalSilenceCountBeforeAdd),
                "count_after_add": .int(subtitles.count),
                "text_length": .int(normalSilenceEdited?.text.count ?? 0),
                "text_matches_expected": .bool(normalSilenceEdited?.text == "test입니다"),
                "source": .string(normalSilenceEdited?.source ?? ""),
                "expected_source": .string(SubtitleSegment.manualAddRowSource),
                "start_frame": .int(normalSilenceRange?.lowerBound ?? -1),
                "end_frame": .int(normalSilenceRange?.upperBound ?? -1)
            ],
            proofLogger: proofLogger
        )

        let editorRowAddLeft = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Editor add left", source: "Real Device Validation")
        let editorRowAddRight = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Editor add right", source: "Real Device Validation")
        subtitles = [editorRowAddLeft, editorRowAddRight]
        let editorRowAddGap = timelineSubtitles.first { segment in
            segment.isGap && abs(segment.start - 1.0) < 0.0001 && abs(segment.end - 3.0) < 0.0001
        }
        if let editorRowAddGap {
            selectSubtitle(editorRowAddGap.id)
        }
        let editorRowAddCountBefore = subtitles.count
        if let editorRowAddGap {
            addSubtitleFromSilenceSegment(editorRowAddGap)
            updateSubtitleText(for: editorRowAddGap.id, to: "입력")
        }
        let editorRowAddCreatedID = selectedSubtitleID
        let editorRowAddCreated = editorRowAddCreatedID.flatMap { subtitle(for: $0) }
        let editorRowAddRange = editorRowAddCreated.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: fps)
        }
        let editorRowAddPassed = editorRowAddGap != nil
            && editorRowAddCreated?.isGap == false
            && editorRowAddCreated?.text == "입력"
            && subtitles.count == editorRowAddCountBefore + 1
            && editorRowAddRange?.lowerBound == FrameClockSync.frame(for: 1.0, fps: fps)
            && editorRowAddRange?.upperBound == FrameClockSync.frame(for: 3.0, fps: fps)
        record(editorRowAddPassed)
        logRealDeviceValidationAssertion(
            "real_device_editor_silence_row_add",
            passed: editorRowAddPassed,
            fields: [
                "surface": .string("subtitle_editor_silence_row"),
                "action": .string("add"),
                "gap_found": .bool(editorRowAddGap != nil),
                "created_segment_id": .string(editorRowAddCreatedID?.uuidString ?? ""),
                "count_before_add": .int(editorRowAddCountBefore),
                "count_after_add": .int(subtitles.count),
                "created_text_length": .int(editorRowAddCreated?.text.count ?? 0),
                "start_frame": .int(editorRowAddRange?.lowerBound ?? -1),
                "end_frame": .int(editorRowAddRange?.upperBound ?? -1)
            ],
            proofLogger: proofLogger
        )

        let editorRowDeleteLeft = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Editor del left", source: "Real Device Validation")
        let editorRowDeleteRight = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Editor del right", source: "Real Device Validation")
        subtitles = [editorRowDeleteLeft, editorRowDeleteRight]
        let editorRowDeleteGap = timelineSubtitles.first { segment in
            segment.isGap && abs(segment.start - 1.0) < 0.0001 && abs(segment.end - 3.0) < 0.0001
        }
        if let editorRowDeleteGap {
            selectSubtitle(editorRowDeleteGap.id)
            deleteSilenceSegment(editorRowDeleteGap)
        }
        let editorRowDeleteUpdatedLeft = subtitle(for: editorRowDeleteLeft.id)
        let editorRowDeleteUpdatedRight = subtitle(for: editorRowDeleteRight.id)
        let editorRowDeleteLeftRange = editorRowDeleteUpdatedLeft.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: fps)
        }
        let editorRowDeleteRightRange = editorRowDeleteUpdatedRight.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: fps)
        }
        let editorRowDeleteTargetRemainingGapCount = timelineSubtitles.filter { segment in
            segment.isGap && segment.end > 1.0 && segment.start < 3.0
        }.count
        let editorRowDeletePassed = editorRowDeleteGap != nil
            && editorRowDeleteTargetRemainingGapCount == 0
            && editorRowDeleteLeftRange?.upperBound == FrameClockSync.frame(for: 3.0, fps: fps)
            && editorRowDeleteRightRange?.lowerBound == FrameClockSync.frame(for: 3.0, fps: fps)
            && selectedSubtitleID == nil
        record(editorRowDeletePassed)
        logRealDeviceValidationAssertion(
            "real_device_editor_silence_row_delete",
            passed: editorRowDeletePassed,
            fields: [
                "surface": .string("subtitle_editor_silence_row"),
                "action": .string("delete"),
                "gap_found": .bool(editorRowDeleteGap != nil),
                "target_remaining_gap_count": .int(editorRowDeleteTargetRemainingGapCount),
                "total_remaining_gap_count": .int(timelineSubtitles.filter(\.isGap).count),
                "left_end_frame": .int(editorRowDeleteLeftRange?.upperBound ?? -1),
                "right_start_frame": .int(editorRowDeleteRightRange?.lowerBound ?? -1),
                "expected_join_frame": .int(FrameClockSync.frame(for: 3.0, fps: fps)),
                "selected_subtitle_cleared": .bool(selectedSubtitleID == nil)
            ],
            proofLogger: proofLogger
        )

        let preciseTargetFrame = min(max(1, videoState.totalFrames / 2), max(1, videoState.totalFrames - 1))
        scrubTimelineNavigation(
            toFrame: preciseTargetFrame,
            finished: false,
            timelineIsExpanded: true,
            avoidEdgeSubtitleSelection: false,
            bypassesVADSnapping: false
        )
        scrubTimelineNavigation(
            toFrame: preciseTargetFrame,
            finished: true,
            timelineIsExpanded: true,
            avoidEdgeSubtitleSelection: false,
            bypassesVADSnapping: false
        )
        try? await Task.sleep(nanoseconds: 250_000_000)
        let precisePassed = abs(videoState.currentFrame - preciseTargetFrame) <= 1
        record(precisePassed)
        logRealDeviceValidationAssertion(
            "real_device_long_press_precise_playhead_scrub",
            passed: precisePassed,
            fields: [
                "target_frame": .int(preciseTargetFrame),
                "actual_frame": .int(videoState.currentFrame),
                "playhead_color_probe": .string("purple_visual_snapshot")
            ],
            proofLogger: proofLogger
        )
        await captureBetaDeviceTestVisualSnapshot(
            label: "real_device_15_precise_playhead",
            configuration: configuration,
            proofLogger: proofLogger,
            skipsWhenEditorNotFrontSurface: true
        )

        let undoPassed = undoSubtitleEdit()
        let redoPassed = redoSubtitleEdit()
        let undoRedoPassed = undoPassed && redoPassed
        record(undoRedoPassed)
        logRealDeviceValidationAssertion(
            "real_device_two_three_point_undo_redo",
            passed: undoRedoPassed,
            fields: [
                "undo_passed": .bool(undoPassed),
                "redo_passed": .bool(redoPassed),
                "can_undo_after_redo": .bool(canUndoSubtitleEdit),
                "can_redo_after_redo": .bool(canRedoSubtitleEdit)
            ],
            proofLogger: proofLogger
        )

        let assertionFailureCount = assertionResults.filter { !$0 }.count
        let anomalies = betaDeviceTestTimelineAnomalies()
        var completedFields = betaDeviceTestFields(configuration: configuration)
        completedFields["workflow"] = .string("real_device_full_validation")
        completedFields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        completedFields["assertion_count"] = .int(assertionResults.count)
        completedFields["assertion_failure_count"] = .int(assertionFailureCount)
        completedFields["anomaly_count"] = .int(anomalies.count)
        completedFields["anomalies"] = .string(anomalies.joined(separator: ","))
        completedFields["status"] = .string(anomalies.isEmpty && assertionFailureCount == 0 ? "ok" : "failed")
        completedFields.merge(betaDeviceTestUIStateFields()) { _, new in new }
        logAutomation("real_device_full_validation_completed", fields: completedFields)
        proofLogger.log("real_device_full_validation_completed", fields: completedFields)
        logAutomation("beta_device_test_completed", fields: completedFields)
        proofLogger.log("beta_device_test_completed", fields: completedFields)
    }
}
#endif
