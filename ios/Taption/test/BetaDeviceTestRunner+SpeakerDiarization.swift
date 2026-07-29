import Foundation

#if DEBUG

extension ContentViewModel {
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
        let mediaMetadata = await betaDeviceTestMediaMetadata(for: configuration)
        let preparedMedia = prepareBetaDeviceTestMedia(
            mediaURL: configuration.mediaURL,
            duration: mediaMetadata.duration,
            pairedSubtitleURL: configuration.pairedSubtitleURL,
            preparesNLETimeline: true,
            sourceFPS: mediaMetadata.sourceFPS
        )
        try? await Task.sleep(nanoseconds: 1_200_000_000)

        let sourceSubtitles = subtitles.filter {
            !$0.isGap
                && $0.end > $0.start
                && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        let sourceStart = sourceSubtitles.map(\.start).min() ?? 0
        let sourceEnd = sourceSubtitles.map(\.end).max() ?? 0
        let isRequiredLongFixture = mediaMetadata.duration >= 1_790
            && sourceSubtitles.count == 1_000
            && preparedMedia.usedPairedSubtitle
        logBetaDeviceTestAssertion(
            "speaker_diarization_30m_1000_fixture",
            passed: isRequiredLongFixture,
            fields: [
                "media_filename": .string(configuration.mediaURL.lastPathComponent),
                "duration_sec": .double(mediaMetadata.duration),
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
            // Derived, never a literal list: the hardcoded ["00","01","02"] here
            // would have failed this device gate the moment the cap reached S4.
            && speakerIDs.allSatisfy { id in
                SpeakerPresentation.slots
                    .prefix(OnDeviceSpeakerDiarizer.maximumSpeakerCount)
                    .contains { $0.id == id }
            }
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
        completedFields["duration_sec"] = .double(mediaMetadata.duration)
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
