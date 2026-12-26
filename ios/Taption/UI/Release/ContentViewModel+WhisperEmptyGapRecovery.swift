import Foundation

private struct WhisperEmptyGapResourceBlocked: Error {
    let reason: String
}

/// Transient request value; no model, persistent setting or editable state.
nonisolated struct WhisperPreparedEmptyGapRecovery: Sendable {
    let requestID: UUID
    let secondaryModelID: WhisperRecognitionModelID
    let fps: Double
    let windows: [WhisperRecognitionEmptyGapWindow]
    let baseline: [WhisperRecognitionDraftRow]
    let scan: WhisperRecognitionEmptyGapPreparation?
    let failureReason: String?
    let resourceBlocked: Bool
    let elapsed: TimeInterval

    var needsSecondaryModel: Bool { !(scan?.work.isEmpty ?? true) }

    func matches(requestID: UUID, secondaryModelID: WhisperRecognitionModelID,
                 fps: Double, baseline: [WhisperRecognitionDraftRow],
                 windows: [WhisperRecognitionEmptyGapWindow], mode: String) -> Bool {
        mode == WhisperRecognitionSTT2ExecutionMode.fullComparison.rawValue
            && self.requestID == requestID && self.secondaryModelID == secondaryModelID
            && self.fps == fps && self.baseline == baseline && self.windows == windows
    }
}

extension ContentViewModel {
    /// Full comparison preserves STT1 rows. Scan that same complement before
    /// its model is evicted, then verify only after the full STT2 pass.
    func prepareWhisperEmptyGapsForFullComparison(
        primaryPacket: WhisperRecognitionProgressiveSnapshotPacket?,
        primaryModelID: WhisperRecognitionModelID, primaryModelURL: URL,
        sourceAudioURL: URL, duration: Double, scratchDirectory: URL,
        performanceProfile: WhisperRecognitionPerformanceProfile,
        learnedPolicy: LearnedSubtitlePolicyResolution,
        cutBoundaryTimes: [TimeInterval] = [],
        requestID: UUID
    ) async throws -> WhisperPreparedEmptyGapRecovery? {
        try checkWhisperRecognitionRequest(requestID)
        let gate = WhisperRecognitionSTT2ExecutionPolicy.decision(
            stt2Enabled: whisperRecognitionMenuState.usesSTT2Candidate,
            fullComparisonRequested: whisperRecognitionMenuState.usesFullSTT2Comparison,
            internalBuild: showsWhisperSTT2CandidateControls,
            profile: DeviceResourceManager.currentProfile(),
            memoryPressureStage: PlaybackResourceSampler.memoryOnlySample().pressureStage
        )
        guard gate.mode == .fullComparison, let primaryPacket,
              let secondaryID = whisperRecognitionMenuState.stt2ModelID,
              secondaryID != primaryModelID,
              // Apple Speech retains its existing adapter order.
              secondaryID != .appleSpeechTranscriber,
              SpeechRecognitionEngineLaneCapability.stt2Unavailability(
                stt1ModelID: primaryModelID, stt2ModelID: secondaryID
              ) == nil,
              installedWhisperMenuModelURL(for: secondaryID) != nil else { return nil }
        let fps = nleTimelinePrimaryFPS > 0 ? nleTimelinePrimaryFPS : videoState.fps
        guard fps.isFinite, fps > 0 else { return nil }
        let baseline = primaryPacket.snapshot.rows
        let windows = WhisperRecognitionEmptyGapPolicy.windows(
            enabled: true, rows: baseline, protectedRanges: Array(whisperProgressiveProtectedRanges.values),
            duration: duration, fps: fps, cutBoundaryTimes: cutBoundaryTimes
        )
        guard !windows.isEmpty else { return nil }
        let started = ProcessInfo.processInfo.systemUptime
        var scan: WhisperRecognitionEmptyGapPreparation?
        var failureReason: String?
        var resourceBlocked = false
        logAutomation("whisper_empty_gap_primary_preparation_started", fields: [
            "request_id": .string(requestID.uuidString),
            "primary_model_id": .string(primaryModelID.rawValue),
            "secondary_model_id": .string(secondaryID.rawValue),
            "window_count": .int(windows.count), "order": .string("before_full_comparison")
        ])
        do {
            scan = try await WhisperRecognitionEmptyGapRunner.prepare(
                windows: windows, baseline: baseline,
                checkpoint: { try self.checkWhisperEmptyGapResources(requestID) },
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
                releasePrimary: {
                    if self.isCurrentWhisperRecognitionRequest(requestID) {
                        await self.whisperRecognitionRuntime.clearCachedModel(at: primaryModelURL)
                    }
                }, progress: updateWhisperEmptyGapProgress
            )
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as WhisperEmptyGapResourceBlocked {
            failureReason = error.reason
            resourceBlocked = true
        } catch {
            failureReason = String(reflecting: type(of: error))
        }
        try checkWhisperRecognitionRequest(requestID)
        let elapsed = ProcessInfo.processInfo.systemUptime - started
        logAutomation("whisper_empty_gap_primary_preparation_finished", fields: [
            "request_id": .string(requestID.uuidString), "elapsed_sec": .double(elapsed),
            "candidate_count": .int(scan?.candidateCount ?? 0),
            "status": .string(failureReason == nil ? "completed" : (resourceBlocked ? "blocked" : "failed")),
            "reason": .string(failureReason ?? "completed")
        ])
        return .init(requestID: requestID, secondaryModelID: secondaryID, fps: fps,
                     windows: windows, baseline: baseline, scan: scan, failureReason: failureReason,
                     resourceBlocked: resourceBlocked, elapsed: elapsed)
    }

    private func checkWhisperEmptyGapResources(_ requestID: UUID) throws {
        try checkWhisperRecognitionRequest(requestID)
        let gate = WhisperRecognitionSTT2ExecutionPolicy.decision(
            stt2Enabled: whisperRecognitionMenuState.usesSTT2Candidate,
            fullComparisonRequested: false, internalBuild: showsWhisperSTT2CandidateControls,
            profile: DeviceResourceManager.currentProfile(),
            memoryPressureStage: PlaybackResourceSampler.memoryOnlySample().pressureStage
        )
        guard gate.isAllowed else { throw WhisperEmptyGapResourceBlocked(reason: gate.reason) }
    }

    private func updateWhisperEmptyGapProgress(verifying: Bool, completed: Int, total: Int) {
        let template = verifying ? AppUIStrings.autoCaptionEmptyGapVerificationTemplate
            : AppUIStrings.autoCaptionEmptyGapRecognitionTemplate
        updateWhisperRecognitionMenuState(
            phase: .recognizing, progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: template.replacingOccurrences(of: "{completed}", with: String(completed))
                .replacingOccurrences(of: "{total}", with: String(total)),
            ensembleIndicators: Self.whisperMenuEnsembleIndicators(
                stt1: verifying ? .complete : .running, stt2: verifying ? .running : .queued
            )
        )
    }

    /// Runs after the existing STT1/STT2 pass and before the single final
    /// packaging/timing publication. Only verified additions can leave here.
    func recoverWhisperEmptySubtitleGaps(
        after initial: WhisperMenuSTT2PostpassResult,
        prepared: WhisperPreparedEmptyGapRecovery? = nil,
        primaryPacket: WhisperRecognitionProgressiveSnapshotPacket?,
        primaryModelID: WhisperRecognitionModelID, primaryModelURL: URL,
        sourceAudioURL: URL, duration: Double, scratchDirectory: URL,
        performanceProfile: WhisperRecognitionPerformanceProfile,
        learnedPolicy: LearnedSubtitlePolicyResolution,
        cutBoundaryTimes: [TimeInterval] = [],
        requestID: UUID
    ) async throws -> WhisperMenuSTT2PostpassResult {
        try checkWhisperRecognitionRequest(requestID)
        let started = ProcessInfo.processInfo.systemUptime
        var fields = initial.fields
        fields["empty_gap_recovery_status"] = .string("not_run")
        fields["empty_gap_recovery_primary_model_id"] = .string(primaryModelID.rawValue)
        func result(
            status: String, lane: WhisperRecognitionEnsembleLaneStatus? = nil,
            packet: WhisperRecognitionProgressiveSnapshotPacket? = nil,
            rawSecondary: [WhisperRecognitionDraftRow] = []
        ) -> WhisperMenuSTT2PostpassResult {
            fields["empty_gap_recovery_status"] = .string(status)
            fields["empty_gap_recovery_elapsed_sec"] = .double(
                ProcessInfo.processInfo.systemUptime - started + (prepared?.elapsed ?? 0)
            )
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
        let currentWindows = WhisperRecognitionEmptyGapPolicy.windows(
            enabled: true, rows: packet.snapshot.rows,
            protectedRanges: Array(whisperProgressiveProtectedRanges.values), duration: duration, fps: fps,
            cutBoundaryTimes: cutBoundaryTimes
        )
        let reusable: WhisperPreparedEmptyGapRecovery?
        if case let .string(mode)? = initial.fields["stt2_mode"], let prepared,
           prepared.matches(requestID: requestID, secondaryModelID: stt2ModelID,
                            fps: fps, baseline: packet.snapshot.rows, windows: currentWindows, mode: mode) {
            reusable = prepared
        } else {
            reusable = nil
            if let retainedURL = prepared.flatMap({ installedWhisperMenuModelURL(for: $0.secondaryModelID) }) {
                await whisperSTT2CandidatePrewarmRuntime.clearCachedModel(at: retainedURL)
                try checkWhisperRecognitionRequest(requestID)
            }
        }
        fields["empty_gap_recovery_prepared_before_full_comparison"] = .bool(reusable != nil)
        fields["empty_gap_recovery_primary_elapsed_sec"] = .double(reusable?.elapsed ?? 0)
        let windows = currentWindows
        fields["empty_gap_recovery_window_count"] = .int(windows.count)
        fields["empty_gap_recovery_audio_sec"] = .double(windows.reduce(0) { $0 + $1.range.duration })
        fields["empty_gap_recovery_stt2_model_id"] = .string(stt2ModelID.rawValue)
        fields["empty_gap_recovery_vad_filter"] = .bool(false)
        guard !windows.isEmpty else { return result(status: "no_empty_ranges") }

        func checkpoint() throws { try checkWhisperEmptyGapResources(requestID) }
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
            if let reason = reusable?.failureReason {
                fields["empty_gap_recovery_gate_or_error_reason"] = .string(reason)
                return result(status: reusable?.resourceBlocked == true ? "blocked" : "failed",
                              lane: reusable?.resourceBlocked == true ? .blocked : .failed)
            }
            let primary: (WhisperRecognitionSTT2RecheckRange) async throws -> WhisperRecognitionSTT2TranscriptionOutput = { range in
                try await self.whisperRecognitionRuntime.transcribeSelectiveSTT2Ranges(
                    sourceAudioURL: sourceAudioURL, modelFolder: primaryModelURL,
                    scratchDirectory: scratchDirectory, ranges: [range],
                    localeIdentifier: learnedPolicy.effectiveLanguageTag,
                    performanceProfile: performanceProfile, modelID: primaryModelID,
                    timelineFramesPerSecond: fps, usesLanguagePackagingPolicy: false,
                    usesLearnedDLTiming: false, usesWordVADRefinement: true
                )
            }
            let secondary: (WhisperRecognitionSTT2RecheckRange) async throws -> WhisperRecognitionSTT2TranscriptionOutput = { range in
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
            }
            let output: WhisperRecognitionEmptyGapResult
            let verificationStarted = ProcessInfo.processInfo.systemUptime
            if let scan = reusable?.scan {
                output = try await WhisperRecognitionEmptyGapRunner.verify(
                    scan, checkpoint: checkpoint,
                    protectedRanges: { Array(self.whisperProgressiveProtectedRanges.values) },
                    secondary: secondary, progress: updateWhisperEmptyGapProgress
                )
                fields["empty_gap_recovery_verification_elapsed_sec"] = .double(
                    ProcessInfo.processInfo.systemUptime - verificationStarted
                )
            } else {
                output = try await WhisperRecognitionEmptyGapRunner.run(
                    windows: windows, baseline: packet.snapshot.rows, checkpoint: checkpoint,
                    protectedRanges: { Array(self.whisperProgressiveProtectedRanges.values) },
                    primary: primary, releasePrimary: releasePrimary,
                    secondary: secondary, progress: updateWhisperEmptyGapProgress
                )
            }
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
