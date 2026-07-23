import Foundation

#if DEBUG
import AVFoundation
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
        let sourceAsset = Self.previewAsset(for: configuration.mediaURL)
        var sourceDuration = configuration.duration
        if let loadedDuration = try? await sourceAsset.load(.duration) {
            let seconds = CMTimeGetSeconds(loadedDuration)
            if seconds.isFinite && seconds > 0 {
                sourceDuration = seconds
            }
        }
        var sourceFPS = 30.0
        if let sourceTracks = try? await sourceAsset.loadTracks(withMediaType: .video),
           let sourceTrack = sourceTracks.first,
           let loadedNominalFPS = try? await sourceTrack.load(.nominalFrameRate) {
            let nominalFPS = Double(loadedNominalFPS)
            if nominalFPS.isFinite && nominalFPS > 0 {
                sourceFPS = nominalFPS
            }
        }
        let preparedMedia = prepareBetaDeviceTestMedia(
            mediaURL: configuration.mediaURL,
            duration: sourceDuration,
            pairedSubtitleURL: configuration.pairedSubtitleURL,
            preparesNLETimeline: true,
            sourceFPS: sourceFPS
        )
        try? await Task.sleep(nanoseconds: 1_200_000_000)

        let initialVideoClipCount = betaDeviceTestVideoClipCount
        let menuContractPassed = AppUIStrings.videoAnalysisMenuTitle == "Video Analysis"
            && player != nil
            && videoState.totalFrames > 0
            && initialVideoClipCount > 0
        record(
            "video_analysis_menu_and_vad_tab",
            passed: menuContractPassed,
            fields: [
                "menu_title": .string(AppUIStrings.videoAnalysisMenuTitle),
                "popup_identifier": .string("popup.waveform_vad_run"),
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
        startManualWaveformSpeechRegionDetection(reason: .settingsChange)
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

        _ = resetNLETimelineToSingleClipForFreshVAD()
        autoCutBoundaryDuringVADEnabled = true
        let vadOnClipCountBefore = betaDeviceTestVideoClipCount
        startManualWaveformSpeechRegionDetection(reason: .settingsChange)
        let vadOnCompleted = await waitForVideoAnalysisTasks(
            waitsForSpeechRegions: true,
            timeout: 180
        )
        let vadOnClipCountAfter = betaDeviceTestVideoClipCount
        record(
            "video_analysis_vad_auto_cut_on",
            passed: vadOnCompleted && vadOnClipCountAfter > vadOnClipCountBefore,
            fields: [
                "auto_cut_enabled": .bool(true),
                "clip_count_before": .int(vadOnClipCountBefore),
                "clip_count_after": .int(vadOnClipCountAfter),
                "speech_region_state": .string(waveformSpeechRegionLoadState.accessibilityValue),
                "cut_scan_status": .string(cutBoundaryDetectionLastStatus)
            ]
        )
        await captureBetaDeviceTestVisualSnapshot(
            label: "video_analysis_vad_auto_cut_on_result",
            configuration: configuration,
            proofLogger: proofLogger,
            skipsWhenEditorNotFrontSurface: true
        )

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

        clipAnalysisPrecisionStep = 10
        let highPrecisionPersisted = ClipAnalysisSettingsStore.loadPrecisionStep() == 10
        startVideoClipAnalysisDetection()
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

        startVideoClipAnalysisDetection()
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

        clipAnalysisPrecisionStep = -10
        let lowPrecisionPersisted = ClipAnalysisSettingsStore.loadPrecisionStep() == -10
        startVideoClipAnalysisDetection()
        let lowPrecisionCompleted = await waitForVideoAnalysisTasks(
            waitsForSpeechRegions: false,
            timeout: 180
        )
        let lowPrecisionClipCount = betaDeviceTestVideoClipCount
        record(
            "video_analysis_precision_comparison",
            passed: highPrecisionCompleted
                && lowPrecisionCompleted
                && highPrecisionPersisted
                && lowPrecisionPersisted
                && highPrecisionClipCount > lowPrecisionClipCount,
            fields: [
                "high_precision_step": .int(10),
                "high_precision_clip_count": .int(highPrecisionClipCount),
                "high_precision_persisted": .bool(highPrecisionPersisted),
                "low_precision_step": .int(-10),
                "low_precision_clip_count": .int(lowPrecisionClipCount),
                "low_precision_persisted": .bool(lowPrecisionPersisted)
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
        let deleteSucceeded = deleteFocusedNLEClipFromVideoPlayer()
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

    func performSpeakerDiarizationBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        var startedFields = betaDeviceTestFields(configuration: configuration)
        startedFields["workflow"] = .string("speaker_diarization")
        startedFields["engine"] = .string("on_device_acoustic_window_cluster_v2")
        startedFields["analysis_window_sec"] = .double(
            OnDeviceSpeakerDiarizer.analysisWindowSeconds
        )
        startedFields["analysis_hop_sec"] = .double(
            OnDeviceSpeakerDiarizer.analysisWindowHopSeconds
        )
        startedFields["external_model"] = .bool(false)
        startedFields["cloud_upload"] = .bool(false)
        startedFields["status"] = .string("running")
        logAutomation("beta_device_test_speaker_diarization_started", fields: startedFields)
        proofLogger.log("beta_device_test_speaker_diarization_started", fields: startedFields)

        clearBetaDeviceTestBlockingSurfaces(proofLogger: proofLogger)
        let sourceAsset = Self.previewAsset(for: configuration.mediaURL)
        var sourceDuration = configuration.duration
        if let loadedDuration = try? await sourceAsset.load(.duration) {
            let seconds = CMTimeGetSeconds(loadedDuration)
            if seconds.isFinite && seconds > 0 {
                sourceDuration = seconds
            }
        }
        var sourceFPS = 30.0
        if let sourceTracks = try? await sourceAsset.loadTracks(withMediaType: .video),
           let sourceTrack = sourceTracks.first,
           let loadedNominalFPS = try? await sourceTrack.load(.nominalFrameRate) {
            let nominalFPS = Double(loadedNominalFPS)
            if nominalFPS.isFinite && nominalFPS > 0 {
                sourceFPS = nominalFPS
            }
        }
        let preparedMedia = prepareBetaDeviceTestMedia(
            mediaURL: configuration.mediaURL,
            duration: sourceDuration,
            pairedSubtitleURL: configuration.pairedSubtitleURL,
            preparesNLETimeline: true,
            sourceFPS: sourceFPS
        )
        try? await Task.sleep(nanoseconds: 1_200_000_000)

        let sourceSubtitles = subtitles.filter {
            !$0.isGap
                && $0.end > $0.start
                && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        let sourceStart = sourceSubtitles.map(\.start).min() ?? 0
        let sourceEnd = sourceSubtitles.map(\.end).max() ?? 0
        let isRequiredLongFixture = sourceDuration >= 1_790
            && sourceSubtitles.count == 1_000
            && preparedMedia.usedPairedSubtitle
        logBetaDeviceTestAssertion(
            "speaker_diarization_30m_1000_fixture",
            passed: isRequiredLongFixture,
            fields: [
                "media_filename": .string(configuration.mediaURL.lastPathComponent),
                "duration_sec": .double(sourceDuration),
                "subtitle_count": .int(sourceSubtitles.count),
                "paired_subtitle_used": .bool(preparedMedia.usedPairedSubtitle)
            ],
            proofLogger: proofLogger
        )

        let didStart = startSpeakerDiarization()
        var observedProgress = speakerDiarizationProgress != nil
        let deadline = ProcessInfo.processInfo.systemUptime + 360
        while speakerDiarizationTask != nil,
              ProcessInfo.processInfo.systemUptime < deadline {
            observedProgress = observedProgress || speakerDiarizationProgress != nil
            try? await Task.sleep(nanoseconds: 250_000_000)
        }

        let completed = didStart
            && speakerDiarizationTask == nil
            && speakerDiarizationProgress == nil
            && statusMessage.hasPrefix("Speaker recognition completed:")
        let outputSubtitles = subtitles.filter {
            !$0.isGap
                && $0.end > $0.start
                && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        let outputStart = outputSubtitles.map(\.start).min() ?? 0
        let outputEnd = outputSubtitles.map(\.end).max() ?? 0
        let timingEnvelopePreserved = abs(outputStart - sourceStart) < 0.000_001
            && abs(outputEnd - sourceEnd) < 0.000_001
        let speakerIDs = Set(outputSubtitles.compactMap {
            SpeakerPresentation.normalizedID($0.speaker)
        })
        let everyOutputAssigned = !outputSubtitles.isEmpty
            && outputSubtitles.allSatisfy {
                SpeakerPresentation.normalizedID($0.speaker) != nil
            }
        let speakerRangeValid = !speakerIDs.isEmpty
            && speakerIDs.count <= OnDeviceSpeakerDiarizer.maximumSpeakerCount
            && speakerIDs.allSatisfy { ["00", "01", "02"].contains($0) }
        let passed = isRequiredLongFixture
            && completed
            && observedProgress
            && timingEnvelopePreserved
            && everyOutputAssigned
            && speakerRangeValid

        logBetaDeviceTestAssertion(
            "speaker_diarization_completed_assignments",
            passed: completed && observedProgress && everyOutputAssigned && speakerRangeValid,
            fields: [
                "did_start": .bool(didStart),
                "observed_progress": .bool(observedProgress),
                "completed": .bool(completed),
                "speaker_ids": .string(speakerIDs.sorted().joined(separator: ",")),
                "speaker_count": .int(speakerIDs.count),
                "subtitle_count_before": .int(sourceSubtitles.count),
                "subtitle_count_after": .int(outputSubtitles.count),
                "status_message": .string(statusMessage)
            ],
            proofLogger: proofLogger
        )
        logBetaDeviceTestAssertion(
            "speaker_diarization_timing_envelope_preserved",
            passed: timingEnvelopePreserved,
            fields: [
                "source_start_sec": .double(sourceStart),
                "source_end_sec": .double(sourceEnd),
                "output_start_sec": .double(outputStart),
                "output_end_sec": .double(outputEnd)
            ],
            proofLogger: proofLogger
        )

        var completedFields = betaDeviceTestFields(configuration: configuration)
        completedFields["workflow"] = .string("speaker_diarization")
        completedFields["elapsed_sec"] = .double(
            ProcessInfo.processInfo.systemUptime - startedUptime
        )
        completedFields["duration_sec"] = .double(sourceDuration)
        completedFields["subtitle_count_before"] = .int(sourceSubtitles.count)
        completedFields["subtitle_count_after"] = .int(outputSubtitles.count)
        completedFields["speaker_ids"] = .string(speakerIDs.sorted().joined(separator: ","))
        completedFields["speaker_count"] = .int(speakerIDs.count)
        completedFields["observed_progress"] = .bool(observedProgress)
        completedFields["timing_envelope_preserved"] = .bool(timingEnvelopePreserved)
        completedFields["status"] = .string(passed ? "ok" : "failed")
        logAutomation("beta_device_test_speaker_diarization_completed", fields: completedFields)
        proofLogger.log("beta_device_test_speaker_diarization_completed", fields: completedFields)
        logAutomation("beta_device_test_completed", fields: completedFields)
        proofLogger.log("beta_device_test_completed", fields: completedFields)
    }
}
#endif
