import Foundation
import TaptionCoreEngine

#if DEBUG

private struct BetaDeviceTestSpeakerGroundTruth {
    let expectedSubtitles: [SubtitleSegment]?
    let status: String
    let sidecarFilename: String
}

extension ContentViewModel {
    func performSpeakerDiarizationBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        let originalSelectedEngine = selectedSpeakerDiarizationEngine
        let requestedEngine = configuration.speakerDiarizationEngine
            ?? originalSelectedEngine
        if configuration.speakerDiarizationEngine != nil {
            _ = setSelectedSpeakerDiarizationEngine(requestedEngine)
        }
        defer {
            if configuration.speakerDiarizationEngine != nil {
                SpeakerDiarizationEngineSelectionStore.saveSelectedEngine(
                    originalSelectedEngine
                )
            }
        }
        let effectiveEngine = effectiveSpeakerDiarizationEngine
        let engineOverrideHonored = configuration.speakerDiarizationEngine == nil
            || requestedEngine == effectiveEngine
        let engineDescriptor = SpeakerDiarizationEngineCatalog.descriptor(
            for: effectiveEngine
        )
        let engineSelectionExplicit = !configuration.requiresSpeakerDiarizationGroundTruth
            || configuration.speakerDiarizationEngine != nil

        var startedFields = betaDeviceTestFields(configuration: configuration)
        startedFields["workflow"] = .string("speaker_diarization")
        startedFields["requested_engine"] = .string(requestedEngine.rawValue)
        startedFields["effective_engine"] = .string(effectiveEngine.rawValue)
        startedFields["engine_override_honored"] = .bool(engineOverrideHonored)
        startedFields["analysis_window_sec"] = .double(
            OnDeviceSpeakerDiarizer.analysisWindowSeconds
        )
        startedFields["analysis_hop_sec"] = .double(
            OnDeviceSpeakerDiarizer.analysisWindowHopSeconds
        )
        startedFields["external_model"] = .bool(
            engineDescriptor?.requiresModelDownload ?? false
        )
        startedFields["engine_package_version"] = .string(
            engineDescriptor?.packageVersion ?? ""
        )
        startedFields["engine_package_revision"] = .string(
            engineDescriptor?.packageRevision ?? ""
        )
        startedFields["engine_artifact_checksum_algorithm"] = .string(
            engineDescriptor?.checksumAlgorithm ?? ""
        )
        startedFields["engine_artifact_sha256"] = .string(
            engineDescriptor?.checksum ?? ""
        )
        startedFields["engine_model_license"] = .string(
            engineDescriptor?.modelLicense ?? ""
        )
        startedFields["engine_code_license"] = .string(
            engineDescriptor?.codeLicense ?? ""
        )
        startedFields["engine_artifact_source"] = .string(
            engineDescriptor?.artifactSourceURL ?? ""
        )
        startedFields["engine_requires_attribution_notice"] = .bool(
            engineDescriptor?.requiresAttributionNotice ?? false
        )
        startedFields["engine_runtime_bound"] = .bool(
            engineDescriptor?.isRuntimeBound ?? false
        )
        startedFields["engine_selection_explicit"] = .bool(engineSelectionExplicit)
        startedFields["requires_ground_truth"] = .bool(
            configuration.requiresSpeakerDiarizationGroundTruth
        )
        startedFields["cloud_upload"] = .bool(false)
        startedFields["status"] = .string("running")
        logAutomation("beta_device_test_speaker_diarization_started", fields: startedFields)
        proofLogger.log("beta_device_test_speaker_diarization_started", fields: startedFields)
        logBetaDeviceTestAssertion(
            "speaker_diarization_engine_selection_explicit",
            passed: engineSelectionExplicit,
            fields: [
                "requested_engine": .string(requestedEngine.rawValue),
                "ground_truth_required": .bool(
                    configuration.requiresSpeakerDiarizationGroundTruth
                )
            ],
            proofLogger: proofLogger
        )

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
        let groundTruth = resolveBetaDeviceTestSpeakerGroundTruth(
            pairedSubtitleURL: configuration.pairedSubtitleURL,
            sourceSubtitles: sourceSubtitles
        )
        let sourceStart = sourceSubtitles.map(\.start).min() ?? 0
        let sourceEnd = sourceSubtitles.map(\.end).max() ?? 0
        let isLegacyLongFixture = mediaMetadata.duration >= 1_790
            && sourceSubtitles.count == 1_000
            && preparedMedia.usedPairedSubtitle
        let fixtureContractPassed = configuration.requiresSpeakerDiarizationGroundTruth
            ? preparedMedia.usedPairedSubtitle && groundTruth.expectedSubtitles != nil
            : isLegacyLongFixture
        let fixtureFields: [String: AutomationLogValue] = [
            "fixture_contract": .string(
                configuration.requiresSpeakerDiarizationGroundTruth
                    ? "paired_srt_with_speaker_ground_truth"
                    : "30m_1000_subtitles"
            ),
            "media_filename": .string(configuration.mediaURL.lastPathComponent),
            "duration_sec": .double(mediaMetadata.duration),
            "subtitle_count": .int(sourceSubtitles.count),
            "paired_subtitle_used": .bool(preparedMedia.usedPairedSubtitle),
            "ground_truth_status": .string(groundTruth.status),
            "ground_truth_sidecar_filename": .string(groundTruth.sidecarFilename)
        ]
        guard fixtureContractPassed else {
            var skippedFields = betaDeviceTestFields(configuration: configuration)
            skippedFields.merge(fixtureFields) { _, new in new }
            skippedFields["workflow"] = .string("speaker_diarization")
            skippedFields["status"] = .string("skipped")
            skippedFields["reason"] = .string("needs_speaker_diarization_fixture")
            logAutomation(
                "beta_device_test_speaker_diarization_fixture_contract",
                fields: skippedFields
            )
            proofLogger.log(
                "beta_device_test_speaker_diarization_fixture_contract",
                fields: skippedFields
            )
            logAutomation("beta_device_test_completed", fields: skippedFields)
            proofLogger.log("beta_device_test_completed", fields: skippedFields)
            return
        }
        logBetaDeviceTestAssertion(
            "speaker_diarization_fixture_contract",
            passed: true,
            fields: fixtureFields,
            proofLogger: proofLogger
        )

        let didStart = startSpeakerDiarization()
        if didStart,
           ProcessInfo.processInfo.environment[
               "TAPTION_BACKGROUND_ANALYSIS_COMPONENT"
           ] == "speaker" {
            betaDeviceTestAccessibilityStatus = "speaker_background_started"
        }
        var observedProgress = speakerDiarizationProgress != nil
        let deadline = ProcessInfo.processInfo.systemUptime + 360
        while speakerDiarizationTask != nil,
              ProcessInfo.processInfo.systemUptime < deadline {
            observedProgress = observedProgress || speakerDiarizationProgress != nil
            try? await Task.sleep(nanoseconds: 250_000_000)
        }

        let timedOut = speakerDiarizationTask != nil
        if timedOut {
            cancelSpeakerDiarization(reason: "beta_device_test_timeout")
        }

        let completed = didStart
            && speakerDiarizationTask == nil
            && speakerDiarizationProgress == nil
            && speakerDiarizationLastRunSucceeded == true
        if ProcessInfo.processInfo.environment[
            "TAPTION_BACKGROUND_ANALYSIS_COMPONENT"
        ] == "speaker" {
            betaDeviceTestAccessibilityStatus = completed
                ? "speaker_background_completed"
                : "speaker_background_failed"
        }
        let outputSubtitles = subtitles.filter {
            !$0.isGap
                && $0.end > $0.start
                && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        let outputStart = outputSubtitles.map(\.start).min() ?? 0
        let outputEnd = outputSubtitles.map(\.end).max() ?? 0
        let timingEnvelopePreserved = abs(outputStart - sourceStart) < 0.000_001
            && abs(outputEnd - sourceEnd) < 0.000_001
        let canonicalSubtitleTruthPreserved = SpeakerDiarizationQualityEvaluator
            .canonicalSubtitleTruthIsPreserved(
                expectedSubtitles: sourceSubtitles,
                actualSubtitles: outputSubtitles
            )
        let speakerIDs = Set(outputSubtitles.compactMap {
            SpeakerPresentation.normalizedID($0.speaker)
        })
        let everyOutputAssigned = !outputSubtitles.isEmpty
            && outputSubtitles.allSatisfy {
                SpeakerPresentation.normalizedID($0.speaker) != nil
            }
        let speakerRangeValid = !speakerIDs.isEmpty
            && speakerIDs.count <= OnDeviceSpeakerDiarizer.maximumSpeakerCount
            && speakerIDs.allSatisfy { id in
                SpeakerPresentation.slots
                    .prefix(OnDeviceSpeakerDiarizer.maximumSpeakerCount)
                    .contains { $0.id == id }
            }

        let qualitySamples = groundTruth.expectedSubtitles.map {
            SpeakerDiarizationQualityEvaluator.samples(
                expectedSubtitles: $0,
                actualSubtitles: outputSubtitles
            )
        } ?? []
        let qualityMetrics = SpeakerDiarizationQualityEvaluator.evaluate(qualitySamples)
        let groundTruthMeasurementReady = qualityMetrics.map {
            $0.labeledSampleCount > 0 && $0.expectedSpeakerCount >= 2
        } ?? false
        let groundTruthMeasurementComplete = qualityMetrics.map {
            $0.assignedSampleCount == $0.labeledSampleCount
                && $0.unassignedSampleCount == 0
        } ?? false
        let groundTruthRequirementPassed = configuration
            .requiresSpeakerDiarizationGroundTruth
                ? groundTruthMeasurementReady && groundTruthMeasurementComplete
                : true

        var qualityFields: [String: AutomationLogValue] = [
            "requested_engine": .string(requestedEngine.rawValue),
            "effective_engine": .string(effectiveEngine.rawValue),
            "engine_override_honored": .bool(engineOverrideHonored),
            "ground_truth_required": .bool(
                configuration.requiresSpeakerDiarizationGroundTruth
            ),
            "ground_truth_status": .string(groundTruth.status),
            "ground_truth_measurement_ready": .bool(groundTruthMeasurementReady),
            "ground_truth_measurement_complete": .bool(groundTruthMeasurementComplete),
            "quality_threshold_applied": .bool(false),
            "ground_truth_sidecar_filename": .string(groundTruth.sidecarFilename)
        ]
        if let qualityMetrics {
            qualityFields["labeled_sample_count"] = .int(qualityMetrics.labeledSampleCount)
            qualityFields["assigned_sample_count"] = .int(qualityMetrics.assignedSampleCount)
            qualityFields["unassigned_sample_count"] = .int(qualityMetrics.unassignedSampleCount)
            qualityFields["expected_speaker_count"] = .int(qualityMetrics.expectedSpeakerCount)
            qualityFields["actual_speaker_count"] = .int(qualityMetrics.actualSpeakerCount)
            qualityFields["permutation_invariant_correct_count"] = .int(
                qualityMetrics.permutationInvariantCorrectCount
            )
            qualityFields["permutation_invariant_accuracy"] = .double(
                qualityMetrics.permutationInvariantAccuracy
            )
            qualityFields["false_merge_count"] = .int(qualityMetrics.falseMergeCount)
            qualityFields["false_merge_rate"] = .double(qualityMetrics.falseMergeRate)
            qualityFields["false_split_count"] = .int(qualityMetrics.falseSplitCount)
            qualityFields["false_split_rate"] = .double(qualityMetrics.falseSplitRate)
            qualityFields["expected_to_actual_mapping"] = .string(
                qualityMetrics.expectedToActualSpeakerMapping
                    .map { "\($0.key)=\($0.value)" }
                    .sorted()
                    .joined(separator: ",")
            )
        }
        if let runEvidence = speakerDiarizationLastRunEvidence {
            qualityFields["cluster_score"] = .double(runEvidence.clusterScore)
            qualityFields["separation_confidence"] = .string(
                runEvidence.separationConfidence.rawValue
            )
            qualityFields["selected_cluster_count"] = .int(
                runEvidence.selectedClusterCount
            )
            qualityFields["minority_window_share"] = .double(
                runEvidence.minorityWindowShare
            )
            for (clusterCount, score) in runEvidence.clusterScoreByCount {
                qualityFields["cluster_score_k\(clusterCount)"] = .double(score)
            }
        }
        logBetaDeviceTestAssertion(
            "speaker_diarization_ground_truth_quality",
            passed: groundTruthRequirementPassed,
            fields: qualityFields,
            proofLogger: proofLogger
        )

        let passed = fixtureContractPassed
            && engineSelectionExplicit
            && engineOverrideHonored
            && completed
            && observedProgress
            && speakerDiarizationLastRunEvidence != nil
            && timingEnvelopePreserved
            && canonicalSubtitleTruthPreserved
            && everyOutputAssigned
            && speakerRangeValid
            && groundTruthRequirementPassed

        logBetaDeviceTestAssertion(
            "speaker_diarization_completed_assignments",
            passed: completed && observedProgress && everyOutputAssigned && speakerRangeValid,
            fields: [
                "did_start": .bool(didStart),
                "timed_out": .bool(timedOut),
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
        logBetaDeviceTestAssertion(
            "speaker_diarization_subtitle_truth_preserved",
            passed: canonicalSubtitleTruthPreserved,
            fields: [
                "subtitle_count_before": .int(sourceSubtitles.count),
                "subtitle_count_after": .int(outputSubtitles.count),
                "allows_only": .string("speaker_and_speaker_line_assignments")
            ],
            proofLogger: proofLogger
        )

        var completedFields = betaDeviceTestFields(configuration: configuration)
        completedFields["workflow"] = .string("speaker_diarization")
        completedFields["requested_engine"] = .string(requestedEngine.rawValue)
        completedFields["effective_engine"] = .string(effectiveEngine.rawValue)
        completedFields["engine_override_honored"] = .bool(engineOverrideHonored)
        completedFields["elapsed_sec"] = .double(
            ProcessInfo.processInfo.systemUptime - startedUptime
        )
        completedFields["duration_sec"] = .double(mediaMetadata.duration)
        completedFields["subtitle_count_before"] = .int(sourceSubtitles.count)
        completedFields["subtitle_count_after"] = .int(outputSubtitles.count)
        completedFields["speaker_ids"] = .string(speakerIDs.sorted().joined(separator: ","))
        completedFields["speaker_count"] = .int(speakerIDs.count)
        completedFields["observed_progress"] = .bool(observedProgress)
        completedFields["timed_out"] = .bool(timedOut)
        completedFields["timing_envelope_preserved"] = .bool(timingEnvelopePreserved)
        completedFields["subtitle_truth_preserved"] = .bool(
            canonicalSubtitleTruthPreserved
        )
        completedFields["ground_truth_measurement_ready"] = .bool(
            groundTruthMeasurementReady
        )
        completedFields["ground_truth_measurement_complete"] = .bool(
            groundTruthMeasurementComplete
        )
        if let qualityMetrics {
            completedFields["permutation_invariant_accuracy"] = .double(
                qualityMetrics.permutationInvariantAccuracy
            )
            completedFields["false_merge_rate"] = .double(
                qualityMetrics.falseMergeRate
            )
            completedFields["false_split_rate"] = .double(
                qualityMetrics.falseSplitRate
            )
        }
        completedFields["status"] = .string(passed ? "ok" : "failed")
        logAutomation("beta_device_test_speaker_diarization_completed", fields: completedFields)
        proofLogger.log("beta_device_test_speaker_diarization_completed", fields: completedFields)
        logAutomation("beta_device_test_completed", fields: completedFields)
        proofLogger.log("beta_device_test_completed", fields: completedFields)
    }

    private func resolveBetaDeviceTestSpeakerGroundTruth(
        pairedSubtitleURL: URL?,
        sourceSubtitles: [SubtitleSegment]
    ) -> BetaDeviceTestSpeakerGroundTruth {
        guard let pairedSubtitleURL else {
            return BetaDeviceTestSpeakerGroundTruth(
                expectedSubtitles: nil,
                status: "paired_subtitle_missing",
                sidecarFilename: ""
            )
        }
        let sidecarURL = SubtitleMetadataSidecar.sidecarURL(forSRTURL: pairedSubtitleURL)
        do {
            guard let sidecar = try SubtitleMetadataSidecar.loadIfPresent(
                alongside: pairedSubtitleURL
            ) else {
                return BetaDeviceTestSpeakerGroundTruth(
                    expectedSubtitles: nil,
                    status: "sidecar_missing",
                    sidecarFilename: sidecarURL.lastPathComponent
                )
            }
            let application = sidecar.applying(to: sourceSubtitles)
            guard application.didApplySegmentMetadata else {
                return BetaDeviceTestSpeakerGroundTruth(
                    expectedSubtitles: nil,
                    status: "sidecar_shape_mismatch",
                    sidecarFilename: sidecarURL.lastPathComponent
                )
            }
            let samples = SpeakerDiarizationQualityEvaluator.samples(
                expectedSubtitles: application.subtitles,
                actualSubtitles: application.subtitles
            )
            guard !samples.isEmpty else {
                return BetaDeviceTestSpeakerGroundTruth(
                    expectedSubtitles: nil,
                    status: "speaker_labels_missing",
                    sidecarFilename: sidecarURL.lastPathComponent
                )
            }
            return BetaDeviceTestSpeakerGroundTruth(
                expectedSubtitles: application.subtitles,
                status: "matched",
                sidecarFilename: sidecarURL.lastPathComponent
            )
        } catch {
            return BetaDeviceTestSpeakerGroundTruth(
                expectedSubtitles: nil,
                status: "sidecar_unreadable",
                sidecarFilename: sidecarURL.lastPathComponent
            )
        }
    }
}
#endif
