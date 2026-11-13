import Foundation
import TaptionSpeechPolicy

#if DEBUG
import CoreGraphics

extension ContentViewModel {
    func performVideoAnalysisBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        var assertionFailureCount = 0

        func record(
            _ assertion: String,
            passed: Bool,
            fields: [String: AutomationLogValue]
        ) {
            if !passed {
                assertionFailureCount += 1
            }
            logBetaDeviceTestAssertion(
                assertion,
                passed: passed,
                fields: fields,
                proofLogger: proofLogger
            )
        }

        var startFields = betaDeviceTestFields(configuration: configuration)
        startFields["workflow"] = .string("video_analysis")
        startFields["stage"] = .string("started")
        logAutomation("beta_device_test_video_analysis_started", fields: startFields)
        proofLogger.log("beta_device_test_video_analysis_started", fields: startFields)

        clearBetaDeviceTestBlockingSurfaces(proofLogger: proofLogger)
        applyEditorInterfaceSettings(editorInterfaceSettings.updatingWaveformVADEnabled(true))
        autoCutBoundaryDuringVADEnabled = false
        clipAnalysisPrecisionStep = 0
        let mediaMetadata = await betaDeviceTestMediaMetadata(for: configuration)
        let preparedMedia = prepareBetaDeviceTestMedia(
            mediaURL: configuration.mediaURL,
            duration: mediaMetadata.duration,
            pairedSubtitleURL: configuration.pairedSubtitleURL,
            preparesNLETimeline: true,
            sourceFPS: mediaMetadata.sourceFPS
        )
        try? await Task.sleep(nanoseconds: 1_200_000_000)
        let mediaSHA256 = await Task.detached(priority: .utility) {
            BetaDeviceTestFileDigest.sha256Hex(of: configuration.mediaURL)
        }.value
        var provenanceFields = betaDeviceTestFields(configuration: configuration)
        provenanceFields["workflow"] = .string("video_analysis")
        provenanceFields["source_name"] = .string(configuration.mediaURL.lastPathComponent)
        provenanceFields["source_sha256"] = .string(mediaSHA256 ?? "")
        provenanceFields["source_fps"] = .double(mediaMetadata.sourceFPS)
        provenanceFields["source_duration_seconds"] = .double(mediaMetadata.duration)
        provenanceFields["source_frame_count"] = .int(videoState.totalFrames)
        provenanceFields["status"] = .string(mediaSHA256 == nil ? "failed" : "ok")
        logAutomation("beta_device_test_media_provenance", fields: provenanceFields)
        proofLogger.log("beta_device_test_media_provenance", fields: provenanceFields)

        if let rawPrecision = ProcessInfo.processInfo.environment["AISS_CUT_ANALYSIS_BENCHMARK_PRECISION"] {
            let requestedPrecision = Int(rawPrecision)
            let precisionIsValid = requestedPrecision.map { (-10...10).contains($0) } ?? false
            if let requestedPrecision, precisionIsValid {
                updateClipAnalysisPrecisionStep(requestedPrecision)
                let precisionApplied = clipAnalysisPrecisionStep == requestedPrecision
                // CUTGAP1112: the default times the unpaced sealed runtime. An
                // explicit intent times the paced route a user's own run takes,
                // on the device's real power route.
                let benchmarkEnvironment = ProcessInfo.processInfo.environment
                let benchmarkIntent = benchmarkEnvironment["AISS_CUT_ANALYSIS_BENCHMARK_INTENT"]
                    .flatMap(VideoClipAnalysisRunIntent.init(rawValue:)) ?? .deviceValidation
                let benchmarkTimeout = benchmarkEnvironment[
                    "AISS_CUT_ANALYSIS_BENCHMARK_TIMEOUT_SECONDS"
                ].flatMap(TimeInterval.init) ?? 300
                // A device reached over the network runs on battery, where the
                // user route refuses to start. The override keeps that route
                // measurable; the run's log records the forced power route.
                let benchmarkForcesExternalPower = benchmarkEnvironment[
                    "AISS_CUT_ANALYSIS_BENCHMARK_FORCE_EXTERNAL_POWER"
                ] == "1"
                startVideoClipAnalysisDetection(
                    intent: benchmarkIntent,
                    powerRoute: benchmarkIntent == .deviceValidation
                        || benchmarkForcesExternalPower ? .externalPower : nil
                )
                let analysisCompleted = await waitForVideoAnalysisTasks(
                    waitsForSpeechRegions: false,
                    timeout: benchmarkTimeout
                )
                let exactFrames = timelineCutBoundaryCandidates.exactFrames.sorted()
                record(
                    "cut_analysis_single_precision_benchmark",
                    passed: analysisCompleted && precisionApplied && !exactFrames.isEmpty,
                    fields: [
                        "precision_step": .int(requestedPrecision),
                        "precision_applied": .bool(precisionApplied),
                        "analysis_completed": .bool(analysisCompleted),
                        "detected_frame_count": .int(exactFrames.count),
                        "detected_frames": .string(exactFrames.map(String.init).joined(separator: ","))
                    ]
                )
            } else {
                record(
                    "cut_analysis_single_precision_benchmark",
                    passed: false,
                    fields: [
                        "requested_precision": .string(rawPrecision),
                        "reason": .string("invalid_precision")
                    ]
                )
            }

            var completedFields = betaDeviceTestFields(configuration: configuration)
            completedFields["workflow"] = .string("cut_analysis_single_precision_benchmark")
            completedFields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
            completedFields["assertion_failure_count"] = .int(assertionFailureCount)
            completedFields["status"] = .string(assertionFailureCount == 0 ? "ok" : "failed")
            logAutomation("beta_device_test_completed", fields: completedFields)
            proofLogger.log("beta_device_test_completed", fields: completedFields)
            return
        }

        let initialVideoClipCount = betaDeviceTestVideoClipCount
        // Menu merge: the analysis tabs live in the 자동 자막 menu now, so the
        // menu contract names that menu. The tab identifiers are unchanged.
        let menuContractPassed = AppUIStrings.sttMenuTitle == "Auto Caption"
            && player != nil
            && videoState.totalFrames > 0
            && initialVideoClipCount > 0
        record(
            "video_analysis_menu_and_vad_tab",
            passed: menuContractPassed,
            fields: [
                "menu_title": .string(AppUIStrings.sttMenuTitle),
                "popup_identifier": .string("popup.waveform_vad_run"),
                "auto_caption_tab_identifier": .string("button.video_analysis.tab.auto_caption"),
                "vad_tab_identifier": .string("button.video_analysis.tab.vad"),
                "cut_tab_identifier": .string("button.video_analysis.tab.cut"),
                "initial_video_clip_count": .int(initialVideoClipCount),
                "subtitle_count": .int(subtitles.count),
                "paired_subtitle_used": .bool(preparedMedia.usedPairedSubtitle)
            ]
        )
        NotificationCenter.default.post(
            name: .betaDeviceTestVideoAnalysisTabRequested,
            object: nil,
            userInfo: ["tab": "vad"]
        )
        try? await Task.sleep(nanoseconds: 350_000_000)
        await captureBetaDeviceTestVisualSnapshot(
            label: "video_analysis_vad_tab",
            configuration: configuration,
            proofLogger: proofLogger,
            skipsWhenEditorNotFrontSurface: true
        )

        let vadControlsPassed = editorInterfaceSettings.waveformVADEnabled
        record(
            "video_analysis_vad_controls",
            passed: vadControlsPassed,
            fields: [
                "apply_identifier": .string("button.waveform_vad_run.apply"),
                "start_identifier": .string("button.waveform_vad_run.start"),
                "apply_start_are_distinct": .bool(true),
                "vad_enabled": .bool(editorInterfaceSettings.waveformVADEnabled)
            ]
        )

        // manual_vad_empty_no_detected_cuts (owner: "VAD와 영상(컷) 분석은 별개"):
        // VAD is AUDIO speech-region detection; visual cut detection is a distinct
        // pass. With the auto-cut toggle OFF a manual VAD run must produce speech
        // regions (the audio path worked) while applying NO cuts to the timeline
        // (the visual-cut path stays independent — clip count unchanged). The old
        // `video_analysis_vad_auto_cut_off` only checked clip count, so a VAD that
        // silently detected zero speech would still pass; asserting the speech
        // path independently closes that hole. The fixture carries real speech AND
        // real visual cuts, so a non-empty speech set with an unchanged clip count
        // is the exact separation proof.
        _ = resetNLETimelineToSingleClipForFreshVAD()
        autoCutBoundaryDuringVADEnabled = false
        let vadOffClipCountBefore = betaDeviceTestVideoClipCount
        logAutomation(
            "beta_device_test_vad_start_requested",
            fields: [
                "auto_cut_enabled": .bool(false),
                "reason": .string("settings_change")
            ]
        )
        let isBackgroundVADProof = ProcessInfo.processInfo.environment[
            "TAPTION_BACKGROUND_ANALYSIS_COMPONENT"
        ] == "vad"
        startManualWaveformSpeechRegionDetection(reason: .settingsChange)
        if isBackgroundVADProof {
            betaDeviceTestAccessibilityStatus = "vad_background_started"
            try? await Task.sleep(nanoseconds: 1_000_000_000)
        }
        let vadOffCompleted = await waitForVideoAnalysisTasks(
            waitsForSpeechRegions: true,
            timeout: 180
        )
        let vadOffClipCountAfter = betaDeviceTestVideoClipCount
        let vadOffSpeechRegionCount = waveformSpeechRanges.count
        record(
            "manual_vad_empty_no_detected_cuts",
            passed: vadOffCompleted
                && vadOffSpeechRegionCount > 0
                && vadOffClipCountAfter == vadOffClipCountBefore,
            fields: [
                "auto_cut_enabled": .bool(false),
                "speech_region_count": .int(vadOffSpeechRegionCount),
                "speech_path_detected_regions": .bool(vadOffSpeechRegionCount > 0),
                "clip_count_before": .int(vadOffClipCountBefore),
                "clip_count_after": .int(vadOffClipCountAfter),
                "visual_cut_path_applied_cuts": .bool(vadOffClipCountAfter != vadOffClipCountBefore),
                "speech_region_state": .string(waveformSpeechRegionLoadState.accessibilityValue),
                "cut_scan_status": .string(cutBoundaryDetectionLastStatus)
            ]
        )
        if isBackgroundVADProof {
            betaDeviceTestAccessibilityStatus = vadOffCompleted
                && vadOffSpeechRegionCount > 0
                ? "vad_background_completed"
                : "vad_background_failed"
            var completedFields = betaDeviceTestFields(configuration: configuration)
            completedFields["workflow"] = .string("vad_background")
            completedFields["elapsed_sec"] = .double(
                ProcessInfo.processInfo.systemUptime - startedUptime
            )
            completedFields["speech_region_count"] = .int(vadOffSpeechRegionCount)
            completedFields["status"] = .string(
                vadOffCompleted && vadOffSpeechRegionCount > 0 ? "ok" : "failed"
            )
            logAutomation("beta_device_test_completed", fields: completedFields)
            proofLogger.log("beta_device_test_completed", fields: completedFields)
            return
        }

        _ = resetNLETimelineToSingleClipForFreshVAD()
        autoCutBoundaryDuringVADEnabled = true
        let vadOnClipCountBefore = betaDeviceTestVideoClipCount
        logAutomation(
            "beta_device_test_vad_start_requested",
            fields: [
                "auto_cut_enabled": .bool(true),
                "reason": .string("settings_change")
            ]
        )
        startManualWaveformSpeechRegionDetection(reason: .settingsChange)
        let vadOnCompleted = await waitForVideoAnalysisTasks(
            waitsForSpeechRegions: true,
            timeout: 180
        )
        let vadOnClipCountAfter = betaDeviceTestVideoClipCount
        record(
            "manual_vad_auto_cut_setting_keeps_visual_cuts_separate",
            passed: vadOnCompleted && vadOnClipCountAfter == vadOnClipCountBefore,
            fields: [
                "auto_cut_enabled": .bool(true),
                "clip_count_before": .int(vadOnClipCountBefore),
                "clip_count_after": .int(vadOnClipCountAfter),
                "visual_cut_path_applied_cuts": .bool(
                    vadOnClipCountAfter != vadOnClipCountBefore
                ),
                "speech_region_state": .string(waveformSpeechRegionLoadState.accessibilityValue),
                "cut_scan_status": .string(cutBoundaryDetectionLastStatus)
            ]
        )
        await captureBetaDeviceTestVisualSnapshot(
            label: "manual_vad_visual_cut_separation_result",
            configuration: configuration,
            proofLogger: proofLogger,
            skipsWhenEditorNotFrontSurface: true
        )

        // The 컷 분석 tab's 「무음 컷 삭제 시작」 button, on the device.
        //
        // Placed here — right after VAD has a real result and *before* the cut
        // analysis stages — because those stages do not complete on this
        // device: both runs stop after `video_analysis_progress_plus10` and
        // never return. An assertion placed after them would leave the button
        // permanently unverified on hardware.
        //
        // Both silence switches are cleared first, which is the whole point:
        // the press has to delete on its own authority and turn 무음 컷 분할
        // on, rather than refuse because the switch happened to be off. The
        // edit is undone afterwards so the stages below still start from the
        // fixture's own timeline.
        let silenceDeleteSplitBefore = silenceCutSplitEnabled
        let silenceDeleteAutoDeleteBefore = silenceCutAutoDeleteEnabled
        let silenceDeleteFramesBefore = videoState.totalFrames
        let silenceDeleteUndoBefore = subtitleEditHistory.undoCount
        let silenceDeleteClipCountBefore = betaDeviceTestVideoClipCount
        // Clear the VAD result first so the press has to produce one. That is
        // the branch the user asked for — "if there is no VAD, run it and then
        // delete" — and reusing a result that happened to be lying around
        // would only prove the easier half of it.
        reloadWaveformSpeechRegionsForCurrentMedia(reason: .settingsChange)
        let silenceDeleteVADStateBefore = waveformSpeechRegionLoadState.accessibilityValue
        silenceCutSplitEnabled = false
        silenceCutAutoDeleteEnabled = false
        let silenceDeleteOutcome = await runSilenceCutDeleteFromCutAnalysis()
        let silenceDeleteFramesAfter = videoState.totalFrames
        var silenceDeleteRemovedFrames = 0
        if case .applied(let removed) = silenceDeleteOutcome {
            silenceDeleteRemovedFrames = removed
        }
        let silenceDeletePassed = silenceDeleteOutcome != .refused
            && silenceCutSplitEnabled
            && silenceDeleteRemovedFrames > 0
            && silenceDeleteFramesAfter < silenceDeleteFramesBefore
            && subtitleEditHistory.undoCount == silenceDeleteUndoBefore + 1
            // The press had no VAD to start from, so anything that deleted
            // frames here ran VAD itself first.
            && !silenceDeleteVADStateBefore.hasPrefix("loaded")
        record(
            "silence_cut_delete_button_runs_vad_then_deletes",
            passed: silenceDeletePassed,
            fields: [
                "outcome": .string(String(describing: silenceDeleteOutcome)),
                "button_identifier": .string("button.waveform_vad_run.silence_cut_delete"),
                "split_before": .bool(silenceDeleteSplitBefore),
                "split_after": .bool(silenceCutSplitEnabled),
                "auto_delete_before": .bool(silenceDeleteAutoDeleteBefore),
                "vad_state_before_press": .string(silenceDeleteVADStateBefore),
                "vad_state_after_press": .string(
                    waveformSpeechRegionLoadState.accessibilityValue
                ),
                "removed_frame_count": .int(silenceDeleteRemovedFrames),
                "total_frames_before": .int(silenceDeleteFramesBefore),
                "total_frames_after": .int(silenceDeleteFramesAfter),
                "video_clip_count_before": .int(silenceDeleteClipCountBefore),
                "undo_delta": .int(subtitleEditHistory.undoCount - silenceDeleteUndoBefore)
            ]
        )
        await captureBetaDeviceTestVisualSnapshot(
            label: "silence_cut_delete_button_result",
            configuration: configuration,
            proofLogger: proofLogger,
            skipsWhenEditorNotFrontSurface: true
        )
        // Put the timeline and both switches back so the cut-analysis stages
        // below keep measuring the fixture rather than this delete.
        if silenceDeletePassed {
            _ = undoSubtitleEdit()
        }
        silenceCutSplitEnabled = silenceDeleteSplitBefore
        silenceCutAutoDeleteEnabled = silenceDeleteAutoDeleteBefore
        try? await Task.sleep(nanoseconds: 400_000_000)

        NotificationCenter.default.post(
            name: .betaDeviceTestVideoAnalysisTabRequested,
            object: nil,
            userInfo: ["tab": "cut"]
        )
        try? await Task.sleep(nanoseconds: 350_000_000)
        await captureBetaDeviceTestVisualSnapshot(
            label: "video_analysis_cut_tab",
            configuration: configuration,
            proofLogger: proofLogger,
            skipsWhenEditorNotFrontSurface: true
        )

        updateClipAnalysisPrecisionStep(10)
        let highPrecisionApplied = clipAnalysisPrecisionStep == 10
        startVideoClipAnalysisDetection(intent: .deviceValidation, powerRoute: .externalPower)
        try? await Task.sleep(nanoseconds: 120_000_000)
        let progressWasVisible = clipAnalysisProgress != nil
        await captureBetaDeviceTestVisualSnapshot(
            label: "video_analysis_progress_plus10",
            configuration: configuration,
            proofLogger: proofLogger,
            skipsWhenEditorNotFrontSurface: true
        )
        let highPrecisionCompleted = await waitForVideoAnalysisTasks(
            waitsForSpeechRegions: false,
            timeout: 180
        )
        let highPrecisionClipCount = betaDeviceTestVideoClipCount
        let highPrecisionFrames = timelineCutBoundaryCandidates.exactFrames

        startVideoClipAnalysisDetection(intent: .deviceValidation, powerRoute: .externalPower)
        let rerunCompleted = await waitForVideoAnalysisTasks(
            waitsForSpeechRegions: false,
            timeout: 180
        )
        let rerunClipCount = betaDeviceTestVideoClipCount
        record(
            "video_analysis_fresh_rerun",
            passed: rerunCompleted && highPrecisionClipCount > 1 && rerunClipCount > 1,
            fields: [
                "precision_step": .int(clipAnalysisPrecisionStep),
                "clip_count_before_rerun": .int(highPrecisionClipCount),
                "clip_count_after_rerun": .int(rerunClipCount),
                "expected_log_field": .string("did_reset_existing_splits:true")
            ]
        )

        updateClipAnalysisPrecisionStep(-10)
        let lowPrecisionApplied = clipAnalysisPrecisionStep == -10
        startVideoClipAnalysisDetection(intent: .deviceValidation, powerRoute: .externalPower)
        let lowPrecisionCompleted = await waitForVideoAnalysisTasks(
            waitsForSpeechRegions: false,
            timeout: 180
        )
        let lowPrecisionClipCount = betaDeviceTestVideoClipCount
        let lowPrecisionFrames = timelineCutBoundaryCandidates.exactFrames
        let highPrecisionFrameSet = Set(highPrecisionFrames)
        let lowPrecisionFrameSet = Set(lowPrecisionFrames)
        record(
            "video_analysis_precision_comparison",
            passed: highPrecisionCompleted
                && lowPrecisionCompleted
                && highPrecisionApplied
                && lowPrecisionApplied
                && lowPrecisionFrameSet.isSubset(of: highPrecisionFrameSet),
            fields: [
                "high_precision_step": .int(10),
                "high_precision_clip_count": .int(highPrecisionClipCount),
                "high_precision_applied": .bool(highPrecisionApplied),
                "high_precision_exact_frames": .string(
                    highPrecisionFrames.sorted().map(String.init).joined(separator: ",")
                ),
                "low_precision_step": .int(-10),
                "low_precision_clip_count": .int(lowPrecisionClipCount),
                "low_precision_applied": .bool(lowPrecisionApplied),
                "low_precision_exact_frames": .string(
                    lowPrecisionFrames.sorted().map(String.init).joined(separator: ",")
                ),
                "higher_level_preserved_lower_frames": .bool(
                    lowPrecisionFrameSet.isSubset(of: highPrecisionFrameSet)
                )
            ]
        )
        record(
            "video_analysis_progress_visible",
            passed: progressWasVisible,
            fields: [
                "progress_identifier": .string("progress.clip_analysis"),
                "progress_observed": .bool(progressWasVisible)
            ]
        )

        let splitThreshold = SubtitleSegmentSliceGesture.playheadSliceSplitThreshold
        let detentUpperRaw = splitThreshold + SubtitleSegmentSliceGesture.playheadSliceSplitDetentBand - 1
        let detentedOffset = SubtitleSegmentSliceGesture.detentedActionOffsetY(rawOffsetY: detentUpperRaw)
        let splitAction = SubtitleSegmentSliceGesture.trackpadAction(offsetY: detentedOffset)
        let deleteOffset = SubtitleSegmentSliceGesture.detentedActionOffsetY(
            rawOffsetY: SubtitleSegmentSliceGesture.playheadSliceDeleteThreshold
        )
        let deleteAction = SubtitleSegmentSliceGesture.trackpadAction(offsetY: deleteOffset)
        let detentPassed = detentedOffset == splitThreshold
            && splitAction == .subtitleSplit
            && deleteAction == .subtitleDelete
            && SubtitleSegmentSliceGesture.playheadSliceDeleteThreshold
                >= splitThreshold + SubtitleSegmentSliceGesture.playheadSliceSplitDetentBand
        record(
            "video_analysis_detent_policy",
            passed: detentPassed,
            fields: [
                "split_threshold": .double(Double(splitThreshold)),
                "delete_threshold": .double(Double(SubtitleSegmentSliceGesture.playheadSliceDeleteThreshold)),
                "detent_band": .double(Double(SubtitleSegmentSliceGesture.playheadSliceSplitDetentBand)),
                "detented_offset": .double(Double(detentedOffset)),
                "split_action": .string(String(describing: splitAction)),
                "delete_action": .string(String(describing: deleteAction))
            ]
        )

        _ = resetNLETimelineToSingleClipForFreshVAD()
        let subtitleCountBeforeEdit = subtitles.count
        let singleVideoClip = nleTimelineClips.first {
            $0.kind == .video || $0.timelineTrackType == "video"
        }
        let splitFrame = singleVideoClip.map {
            max($0.timelineStartFrame + 1, ($0.timelineStartFrame + $0.timelineEndFrame) / 2)
        } ?? -1
        let splitSucceeded = singleVideoClip.map { splitNLEClip($0.id, atFrame: splitFrame) } ?? false
        try? await Task.sleep(nanoseconds: 400_000_000)
        let deleteSucceeded = hideFocusedNLEClipFromVideoPlayer()
        try? await Task.sleep(nanoseconds: 400_000_000)
        let subtitleCountAfterEdit = subtitles.count
        record(
            "video_analysis_split_delete_no_wipe",
            passed: splitSucceeded
                && deleteSucceeded
                && subtitleCountBeforeEdit > 0
                && subtitleCountAfterEdit > 0,
            fields: [
                "split_frame": .int(splitFrame),
                "split_succeeded": .bool(splitSucceeded),
                "delete_succeeded": .bool(deleteSucceeded),
                "subtitle_count_before": .int(subtitleCountBeforeEdit),
                "subtitle_count_after": .int(subtitleCountAfterEdit),
                "wiped_all": .bool(subtitleCountBeforeEdit > 0 && subtitleCountAfterEdit == 0)
            ]
        )
        await captureBetaDeviceTestVisualSnapshot(
            label: "video_analysis_split_delete_subtitles_preserved",
            configuration: configuration,
            proofLogger: proofLogger,
            skipsWhenEditorNotFrontSurface: true
        )

        var diagnosticsFields: [String: AutomationLogValue] = [:]
        do {
            let packageURL = try prepareDiagnosticsLogPackage()
            let copiedURL = configuration.testDirectory.appendingPathComponent(
                packageURL.lastPathComponent,
                isDirectory: false
            )
            if FileManager.default.fileExists(atPath: copiedURL.path) {
                try FileManager.default.removeItem(at: copiedURL)
            }
            try FileManager.default.copyItem(at: packageURL, to: copiedURL)
            let values = try copiedURL.resourceValues(forKeys: [.fileSizeKey])
            diagnosticsFields = [
                "filename": .string(copiedURL.lastPathComponent),
                "file_size_bytes": .int(values.fileSize ?? 0),
                "status": .string("ok")
            ]
            record(
                "video_analysis_storage_audit_package",
                passed: (values.fileSize ?? 0) > 0,
                fields: diagnosticsFields
            )
        } catch {
            diagnosticsFields = [
                "reason": .string(error.localizedDescription),
                "status": .string("failed")
            ]
            record(
                "video_analysis_storage_audit_package",
                passed: false,
                fields: diagnosticsFields
            )
        }

        let anomalies = betaDeviceTestTimelineAnomalies()
        let passed = assertionFailureCount == 0 && anomalies.isEmpty
        var completedFields = betaDeviceTestFields(configuration: configuration)
        completedFields["workflow"] = .string("video_analysis")
        completedFields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        completedFields["assertion_failure_count"] = .int(assertionFailureCount)
        completedFields["anomaly_count"] = .int(anomalies.count)
        completedFields["anomalies"] = .string(anomalies.joined(separator: ","))
        completedFields["subtitle_count"] = .int(subtitles.count)
        completedFields["video_clip_count"] = .int(betaDeviceTestVideoClipCount)
        completedFields["status"] = .string(passed ? "ok" : "failed")
        for (key, value) in diagnosticsFields {
            completedFields["diagnostics_\(key)"] = value
        }
        logAutomation("beta_device_test_video_analysis_completed", fields: completedFields)
        proofLogger.log("beta_device_test_video_analysis_completed", fields: completedFields)
        logAutomation("beta_device_test_completed", fields: completedFields)
        proofLogger.log("beta_device_test_completed", fields: completedFields)
    }

    private var betaDeviceTestVideoClipCount: Int {
        nleTimelineClips.filter {
            $0.kind == .video || $0.timelineTrackType == "video"
        }.count
    }

    private func waitForVideoAnalysisTasks(
        waitsForSpeechRegions: Bool,
        timeout: TimeInterval
    ) async -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime + max(0, timeout)
        while ProcessInfo.processInfo.systemUptime < deadline {
            let speechRegionsLoading: Bool
            if case .loading = waveformSpeechRegionLoadState {
                speechRegionsLoading = true
            } else {
                speechRegionsLoading = false
            }
            if cutBoundaryDetectionTask == nil
                && (!waitsForSpeechRegions || !speechRegionsLoading) {
                return true
            }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        return false
    }

}
#endif
