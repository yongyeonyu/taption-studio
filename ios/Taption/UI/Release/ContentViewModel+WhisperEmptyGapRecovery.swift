import Foundation

private struct WhisperEmptyGapResourceBlocked: Error {
    let reason: String
}

extension ContentViewModel {
    /// Runs after the existing STT1/STT2 pass and before the single final
    /// packaging/timing publication. Only verified additions can leave here.
    func recoverWhisperEmptySubtitleGaps(
        after initial: WhisperMenuSTT2PostpassResult,
        primaryPacket: WhisperRecognitionProgressiveSnapshotPacket?,
        primaryModelID: WhisperRecognitionModelID, primaryModelURL: URL,
        sourceAudioURL: URL, duration: Double, scratchDirectory: URL,
        performanceProfile: WhisperRecognitionPerformanceProfile,
        learnedPolicy: LearnedSubtitlePolicyResolution, requestID: UUID
    ) async throws -> WhisperMenuSTT2PostpassResult {
        try checkWhisperRecognitionRequest(requestID)
        var fields = initial.fields
        fields["empty_gap_recovery_status"] = .string("not_run")
        fields["empty_gap_recovery_primary_model_id"] = .string(primaryModelID.rawValue)
        func result(
            status: String, lane: WhisperRecognitionEnsembleLaneStatus? = nil,
            packet: WhisperRecognitionProgressiveSnapshotPacket? = nil,
            rawSecondary: [WhisperRecognitionDraftRow] = []
        ) -> WhisperMenuSTT2PostpassResult {
            fields["empty_gap_recovery_status"] = .string(status)
            logAutomation("whisper_empty_gap_recovery_finished", fields: fields)
            return .init(laneStatus: lane ?? initial.laneStatus, fields: fields,
                         finalPacket: packet ?? initial.finalPacket,
                         rawSTT2Rows: (initial.rawSTT2Rows ?? []) + rawSecondary)
        }
        guard whisperRecognitionMenuState.usesSTT2Candidate else { return result(status: "user_disabled") }
        guard initial.laneStatus == .complete,
              let packet = initial.finalPacket ?? primaryPacket,
              let stt2ModelID = whisperRecognitionMenuState.stt2ModelID,
              stt2ModelID != primaryModelID else { return result(status: "stt2_unavailable") }
        let isApple = stt2ModelID == .appleSpeechTranscriber
        let stt2URL = isApple ? nil : installedWhisperMenuModelURL(for: stt2ModelID)
        guard isApple || stt2URL != nil else { return result(status: "stt2_model_not_installed", lane: .blocked) }
        let fps = nleTimelinePrimaryFPS > 0 ? nleTimelinePrimaryFPS : videoState.fps
        guard fps.isFinite, fps > 0 else { return result(status: "source_fps_unavailable", lane: .blocked) }
        let windows = WhisperRecognitionEmptyGapPolicy.windows(
            enabled: true, rows: packet.snapshot.rows,
            protectedRanges: Array(whisperProgressiveProtectedRanges.values), duration: duration, fps: fps
        )
        fields["empty_gap_recovery_window_count"] = .int(windows.count)
        fields["empty_gap_recovery_audio_sec"] = .double(windows.reduce(0) { $0 + $1.range.duration })
        fields["empty_gap_recovery_stt2_model_id"] = .string(stt2ModelID.rawValue)
        fields["empty_gap_recovery_vad_filter"] = .bool(false)
        guard !windows.isEmpty else { return result(status: "no_empty_ranges") }

        func checkpoint() throws {
            try checkWhisperRecognitionRequest(requestID)
            let gate = WhisperRecognitionSTT2ExecutionPolicy.decision(
                stt2Enabled: whisperRecognitionMenuState.usesSTT2Candidate,
                fullComparisonRequested: false, internalBuild: showsWhisperSTT2CandidateControls,
                profile: DeviceResourceManager.currentProfile(),
                memoryPressureStage: PlaybackResourceSampler.memoryOnlySample().pressureStage
            )
            guard gate.isAllowed else { throw WhisperEmptyGapResourceBlocked(reason: gate.reason) }
        }
        func releasePrimary() async {
            if isCurrentWhisperRecognitionRequest(requestID) {
                await whisperRecognitionRuntime.clearCachedModel(at: primaryModelURL)
            }
        }
        func releaseSecondary() async {
            if isCurrentWhisperRecognitionRequest(requestID), let stt2URL {
                await whisperSTT2CandidatePrewarmRuntime.clearCachedModel(at: stt2URL)
            }
        }
        do {
            try checkpoint()
            logAutomation("whisper_empty_gap_recovery_started", fields: fields)
            let output = try await WhisperRecognitionEmptyGapRunner.run(
                windows: windows, baseline: packet.snapshot.rows,
                checkpoint: checkpoint,
                protectedRanges: { Array(self.whisperProgressiveProtectedRanges.values) },
                primary: { range in
                    try await self.whisperRecognitionRuntime.transcribeSelectiveSTT2Ranges(
                        sourceAudioURL: sourceAudioURL, modelFolder: primaryModelURL,
                        scratchDirectory: scratchDirectory, ranges: [range],
                        localeIdentifier: learnedPolicy.effectiveLanguageTag,
                        performanceProfile: performanceProfile, modelID: primaryModelID,
                        timelineFramesPerSecond: fps, usesLanguagePackagingPolicy: false,
                        usesLearnedDLTiming: false, usesWordVADRefinement: true
                    )
                },
                releasePrimary: releasePrimary,
                secondary: { range in
                    if isApple {
                        let output = try await self.performAppleSpeechTranscriberSTT2Postpass(
                            sourceAudioURL: sourceAudioURL, scratchDirectory: scratchDirectory,
                            duration: duration,
                            recheckPlan: .init(ranges: [range], rawRangeCount: 1, totalAudioDuration: range.duration),
                            mode: .selective, usesLoRA: false, usesDL: false
                        )
                        return .init(rows: output.rows, wordTimings: output.wordTimings,
                                     elapsed: output.elapsed, preparedRangeCount: output.preparedRangeCount,
                                     speechAnalysisProvenances: [SpeechAnalysisKnownArtifacts.appleSpeechWordBoundaries(
                                        languageTag: learnedPolicy.effectiveLanguageTag, sourceFPS: fps
                                     )])
                    }
                    guard let stt2URL else { throw WhisperEmptyGapResourceBlocked(reason: "stt2_model_not_installed") }
                    return try await self.whisperSTT2CandidatePrewarmRuntime.transcribeSelectiveSTT2Ranges(
                        sourceAudioURL: sourceAudioURL, modelFolder: stt2URL,
                        scratchDirectory: scratchDirectory, ranges: [range],
                        localeIdentifier: learnedPolicy.effectiveLanguageTag,
                        performanceProfile: performanceProfile, modelID: stt2ModelID,
                        timelineFramesPerSecond: fps, usesLanguagePackagingPolicy: false,
                        usesLearnedDLTiming: false, usesWordVADRefinement: true
                    )
                },
                progress: { verifying, completed, total in
                    let template = verifying ? AppUIStrings.autoCaptionEmptyGapVerificationTemplate
                        : AppUIStrings.autoCaptionEmptyGapRecognitionTemplate
                    self.updateWhisperRecognitionMenuState(
                        phase: .recognizing, progressFraction: self.whisperRecognitionMenuState.progressFraction,
                        detailText: template.replacingOccurrences(of: "{completed}", with: String(completed))
                            .replacingOccurrences(of: "{total}", with: String(total)),
                        ensembleIndicators: Self.whisperMenuEnsembleIndicators(
                            stt1: verifying ? .complete : .running, stt2: verifying ? .running : .queued
                        )
                    )
                }
            )
            await releaseSecondary()
            try checkWhisperRecognitionRequest(requestID)
            fields["empty_gap_recovery_primary_window_count"] = .int(output.primaryWindowCount)
            fields["empty_gap_recovery_verification_window_count"] = .int(output.verificationWindowCount)
            fields["empty_gap_recovery_candidate_count"] = .int(output.candidateCount)
            fields["empty_gap_recovery_verified_count"] = .int(output.rows.count)
            guard !output.rows.isEmpty else {
                return result(status: "completed_no_verified_additions", rawSecondary: output.rawSecondaryRows)
            }
            let recoveredPacket = Self.whisperPacket(
                packet,
                replacingRows: (packet.snapshot.rows + output.rows).sorted(by: WhisperRecognitionEmptyGapPolicy.rowOrder),
                speechAnalysisProvenances: SpeechAnalysisProvenance.normalized(packet.speechAnalysisProvenances + output.provenances),
                wordTimings: (packet.snapshot.wordTimings + output.wordTimings).sorted { $0.start < $1.start },
                dirtyRanges: packet.snapshot.dirtyRanges + output.rows.map { .init(start: $0.start, end: $0.end) }
            )
            fields["empty_gap_recovery_final_row_count"] = .int(recoveredPacket.snapshot.rows.count)
            fields["stt2_final_publish_count"] = .int(1)
            return result(status: "completed", packet: recoveredPacket, rawSecondary: output.rawSecondaryRows)
        } catch is CancellationError {
            await releasePrimary()
            await releaseSecondary()
            throw CancellationError()
        } catch let error as WhisperEmptyGapResourceBlocked {
            await releasePrimary()
            await releaseSecondary()
            try checkWhisperRecognitionRequest(requestID)
            fields["empty_gap_recovery_gate_reason"] = .string(error.reason)
            return result(status: "blocked", lane: .blocked)
        } catch {
            await releasePrimary()
            await releaseSecondary()
            try checkWhisperRecognitionRequest(requestID)
            fields["empty_gap_recovery_error_type"] = .string(String(reflecting: type(of: error)))
            return result(status: "failed", lane: .failed)
        }
    }
}
