import Foundation

#if DEBUG
import AVFoundation

extension ContentViewModel {
    func performAV1RouteBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        guard FileManager.default.fileExists(atPath: configuration.mediaURL.path) else {
            let fields = betaDeviceTestFailureFields(
                stage: "media_missing",
                error: configuration.mediaURL.path,
                configuration: configuration
            )
            logAutomation("beta_device_test_failed", fields: fields)
            proofLogger.log("beta_device_test_failed", fields: fields)
            return
        }

        let cleanedGeneratedOutputs = cleanBetaDeviceTestAV1GeneratedOutputs(
            for: configuration.mediaURL,
            in: configuration.testDirectory
        )
        var startedFields = betaDeviceTestFields(
            configuration: configuration,
            sourceCodecLabel: "AV1"
        )
        startedFields["workflow"] = .string("av1_route")
        startedFields["stage"] = .string("started")
        startedFields["thermal_state_start"] = .string(betaDeviceTestThermalState())
        startedFields["cleaned_generated_output_count"] = .int(cleanedGeneratedOutputs.count)
        logAutomation("beta_device_test_av1_route_started", fields: startedFields)
        proofLogger.log("beta_device_test_av1_route_started", fields: startedFields)

        clearBetaDeviceTestBlockingSurfaces(proofLogger: proofLogger)
        let sourceIsAV1 = await detectAV1Codec(in: Self.previewAsset(for: configuration.mediaURL))
        logBetaDeviceTestAssertion(
            "av1_source_detected",
            passed: sourceIsAV1,
            fields: [
                "source_path": .string(configuration.mediaURL.lastPathComponent),
                "source_codec_expected": .string("av1")
            ],
            proofLogger: proofLogger
        )
        guard sourceIsAV1 else {
            var fields = betaDeviceTestFields(
                configuration: configuration,
                sourceCodecLabel: "AV1"
            )
            fields["workflow"] = .string("av1_route")
            // AV1 cannot be generated on-device or in the owner-free env; when no
            // real AV1 asset is bundled the synthetic fixture is never AV1. Record
            // an honest SKIP (needs_bundled_av1_asset) rather than a failure so the
            // `=all` fail-closed aggregate is not falsely red on a missing binary.
            // If a real AV1 asset IS bundled but was not detected as AV1, that is a
            // genuine failure and the assertion stays strong.
            if !BetaDeviceTestMediaFixture.hasBundledAV1Sample() {
                fields["status"] = .string("skipped")
                fields["reason"] = .string("needs_bundled_av1_asset")
            } else {
                fields["status"] = .string("failed")
                fields["reason"] = .string("source_not_av1")
            }
            logAutomation("beta_device_test_completed", fields: fields)
            proofLogger.log("beta_device_test_completed", fields: fields)
            return
        }

        loadVideoDirectlyIfAllowed(
            from: configuration.mediaURL,
            displayName: configuration.mediaURL.lastPathComponent,
            skipAV1Prompt: false
        )

        let promptAppeared = await waitForBetaDeviceTestAV1Prompt(timeout: 15)
        logBetaDeviceTestAssertion(
            "av1_prompt_presented",
            passed: promptAppeared,
            fields: [
                "prompt_present": .bool(av1TranscodingPrompt != nil),
                "selected_source": .string(av1TranscodingPrompt?.displayName ?? "")
            ],
            proofLogger: proofLogger
        )
        guard promptAppeared else {
            var fields = betaDeviceTestFields(
                configuration: configuration,
                sourceCodecLabel: "AV1"
            )
            fields["workflow"] = .string("av1_route")
            fields["status"] = .string("failed")
            fields["reason"] = .string("prompt_timeout")
            logAutomation("beta_device_test_completed", fields: fields)
            proofLogger.log("beta_device_test_completed", fields: fields)
            return
        }

        let memoryRecorder = BetaDeviceTestMemoryPeakRecorder()
        memoryRecorder.record()
        logAutomation(
            MemorySnapshot.eventName,
            fields: MemorySnapshot.capture(reason: "av1_transcode_start")
        )
        confirmAV1Transcoding()
        let timeout = max(45, min(360, configuration.duration * 5))
        let transcodeWait = await waitForBetaDeviceTestAV1TranscodeCompletion(
            timeout: timeout,
            memoryRecorder: memoryRecorder
        )
        memoryRecorder.record()
        logAutomation(
            MemorySnapshot.eventName,
            fields: MemorySnapshot.capture(reason: "av1_transcode_end")
        )
        let transcodeElapsed = ProcessInfo.processInfo.systemUptime - startedUptime
        let outputURL = selectedVideoURL
        let outputCodec = await betaDeviceTestFirstVideoCodecFourCC(outputURL)
        let outputDuration = await betaDeviceTestVideoDuration(outputURL)
        let outputArtifactURL = copyBetaDeviceTestAV1OutputIfPossible(
            outputURL,
            to: configuration.testDirectory
        )
        let outputIsHEVC = ["hvc1", "hev1"].contains(outputCodec)
        let outputLoaded = transcodeWait
            && outputIsHEVC
            && outputURL != nil
            && outputURL?.standardizedFileURL != configuration.mediaURL.standardizedFileURL
            && player != nil
            && videoState.totalFrames > 0

        logBetaDeviceTestAssertion(
            "av1_transcode_completed",
            passed: transcodeWait && outputURL != nil,
            fields: [
                "transcode_elapsed_sec": .double(transcodeElapsed),
                "progress": .double(av1TranscodingProgress),
                "is_transcoding": .bool(isAV1TranscodingInProgress),
                "output_filename": .string(outputURL.map(AutomationLogger.pathTail) ?? "")
            ],
            proofLogger: proofLogger
        )
        logBetaDeviceTestAssertion(
            "av1_output_codec_hevc",
            passed: outputIsHEVC,
            fields: [
                "output_codec_fourcc": .string(outputCodec ?? ""),
                "output_duration_sec": .double(outputDuration ?? -1),
                "output_file_size_bytes": .int(Self.betaDeviceTestFileSize(outputURL) ?? -1)
            ],
            proofLogger: proofLogger
        )
        logBetaDeviceTestAssertion(
            "av1_output_loaded_for_editing",
            passed: outputLoaded,
            fields: [
                "player_ready": .bool(player != nil),
                "total_frames": .int(videoState.totalFrames),
                "duration_sec": .double(videoState.duration),
                "selected_output_differs_from_source": .bool(outputURL?.standardizedFileURL != configuration.mediaURL.standardizedFileURL)
            ],
            proofLogger: proofLogger
        )
        logBetaDeviceTestAssertion(
            "av1_output_artifact_copied",
            passed: outputArtifactURL != nil,
            fields: [
                "artifact_filename": .string(outputArtifactURL?.lastPathComponent ?? ""),
                "artifact_file_size_bytes": .int(Self.betaDeviceTestFileSize(outputArtifactURL) ?? -1)
            ],
            proofLogger: proofLogger
        )

        // Reopen the exact same source in the same run. Clear the selected URL
        // first so the wait cannot pass on stale state from the initial load.
        // A valid managed `_enc` entry must bypass both the prompt and a second
        // transcode, then select the same cached playback URL again.
        selectedVideoURL?.stopAccessingSecurityScopedResource()
        selectedVideoURL = nil
        av1TranscodingPrompt = nil
        loadVideoDirectlyIfAllowed(
            from: configuration.mediaURL,
            displayName: configuration.mediaURL.lastPathComponent,
            skipAV1Prompt: false
        )
        let cacheReuse = await waitForBetaDeviceTestAV1CacheReuse(
            expectedOutputURL: outputURL,
            timeout: 15
        )
        logBetaDeviceTestAssertion(
            "av1_managed_cache_reused_on_reopen",
            passed: cacheReuse,
            fields: [
                "prompt_present": .bool(av1TranscodingPrompt != nil),
                "second_transcode_started": .bool(isAV1TranscodingInProgress),
                "expected_output_filename": .string(outputURL.map(AutomationLogger.pathTail) ?? ""),
                "reopened_output_filename": .string(selectedVideoURL.map(AutomationLogger.pathTail) ?? ""),
                "cache_output_exists": .bool(outputURL.map {
                    FileManager.default.fileExists(atPath: $0.path)
                } ?? false)
            ],
            proofLogger: proofLogger
        )

        // Only ONE HEVC artifact may land in the run manifest. Production also
        // copies the transcode output next to the source as `<stem>_HEVC.mp4`
        // (copyAV1TranscodeOutputNextToSourceIfPossible), which is byte-identical
        // to the descriptive `beta-device-test-av1-hevc-output.mp4` copied above.
        // Two identical files would (correctly) trip the duplicate-MD5 integrity
        // gate. Prune the redundant sibling so exactly one copy is registered —
        // the descriptive artifact the `av1_output_artifact_copied` assertion
        // references. The player uses the temp-directory output (selectedVideoURL),
        // so removing the sibling does not disturb playback, and the MD5 gate
        // itself is untouched.
        let prunedRedundantSiblings = cleanBetaDeviceTestAV1GeneratedOutputs(
            for: configuration.mediaURL,
            in: configuration.testDirectory
        )
        logAutomation(
            "beta_device_test_av1_redundant_sibling_pruned",
            fields: [
                "removed_count": .int(prunedRedundantSiblings.count),
                "removed_filenames": .string(prunedRedundantSiblings.filenames)
            ]
        )

        await captureBetaDeviceTestVisualSnapshot(
            label: "av1_route_loaded",
            configuration: configuration,
            proofLogger: proofLogger
        )

        var completedFields = betaDeviceTestFields(
            configuration: configuration,
            sourceCodecLabel: "AV1"
        )
        completedFields["workflow"] = .string("av1_route")
        completedFields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        completedFields["transcode_elapsed_sec"] = .double(transcodeElapsed)
        completedFields["output_codec_fourcc"] = .string(outputCodec ?? "")
        completedFields["output_duration_sec"] = .double(outputDuration ?? -1)
        completedFields["output_file_size_bytes"] = .int(Self.betaDeviceTestFileSize(outputURL) ?? -1)
        completedFields["artifact_filename"] = .string(outputArtifactURL?.lastPathComponent ?? "")
        completedFields["thermal_state_end"] = .string(betaDeviceTestThermalState())
        completedFields["player_ready"] = .bool(player != nil)
        completedFields["total_frames"] = .int(videoState.totalFrames)
        completedFields.merge(memoryRecorder.fields()) { _, latest in latest }
        completedFields["managed_cache_reused_on_reopen"] = .bool(cacheReuse)
        completedFields["status"] = .string(
            outputLoaded && outputArtifactURL != nil && cacheReuse ? "ok" : "failed"
        )
        logAutomation("beta_device_test_completed", fields: completedFields)
        proofLogger.log("beta_device_test_completed", fields: completedFields)
    }

    func performAV1CancelCleanupBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        guard FileManager.default.fileExists(atPath: configuration.mediaURL.path) else {
            let fields = betaDeviceTestFailureFields(
                stage: "media_missing",
                error: configuration.mediaURL.path,
                configuration: configuration
            )
            logAutomation("beta_device_test_failed", fields: fields)
            proofLogger.log("beta_device_test_failed", fields: fields)
            return
        }

        let cleanedGeneratedOutputs = cleanBetaDeviceTestAV1GeneratedOutputs(
            for: configuration.mediaURL,
            in: configuration.testDirectory
        )
        let tempFilesBefore = betaDeviceTestAV1TranscodeTempFilenames()
        let selectedURLBeforeCancel = selectedVideoURL
        var startedFields = betaDeviceTestFields(
            configuration: configuration,
            sourceCodecLabel: "AV1"
        )
        startedFields["workflow"] = .string("av1_cancel_cleanup")
        startedFields["stage"] = .string("started")
        startedFields["thermal_state_start"] = .string(betaDeviceTestThermalState())
        startedFields["cleaned_generated_output_count"] = .int(cleanedGeneratedOutputs.count)
        startedFields["cleaned_generated_output_filenames"] = .string(cleanedGeneratedOutputs.filenames)
        startedFields["temp_file_count_before"] = .int(tempFilesBefore.count)
        logAutomation("beta_device_test_av1_cancel_cleanup_started", fields: startedFields)
        proofLogger.log("beta_device_test_av1_cancel_cleanup_started", fields: startedFields)

        clearBetaDeviceTestBlockingSurfaces(proofLogger: proofLogger)
        let sourceIsAV1 = await detectAV1Codec(in: Self.previewAsset(for: configuration.mediaURL))
        logBetaDeviceTestAssertion(
            "av1_source_detected",
            passed: sourceIsAV1,
            fields: [
                "source_path": .string(configuration.mediaURL.lastPathComponent),
                "source_codec_expected": .string("av1")
            ],
            proofLogger: proofLogger
        )
        guard sourceIsAV1 else {
            var fields = betaDeviceTestFields(
                configuration: configuration,
                sourceCodecLabel: "AV1"
            )
            fields["workflow"] = .string("av1_cancel_cleanup")
            // See av1_route: honest skip when no real AV1 asset is bundled, so a
            // missing binary blocks-as-skip rather than falsely failing the sweep.
            if !BetaDeviceTestMediaFixture.hasBundledAV1Sample() {
                fields["status"] = .string("skipped")
                fields["reason"] = .string("needs_bundled_av1_asset")
            } else {
                fields["status"] = .string("failed")
                fields["reason"] = .string("source_not_av1")
            }
            logAutomation("beta_device_test_completed", fields: fields)
            proofLogger.log("beta_device_test_completed", fields: fields)
            return
        }

        loadVideoDirectlyIfAllowed(
            from: configuration.mediaURL,
            displayName: configuration.mediaURL.lastPathComponent,
            skipAV1Prompt: false
        )

        let promptAppeared = await waitForBetaDeviceTestAV1Prompt(timeout: 15)
        logBetaDeviceTestAssertion(
            "av1_prompt_presented",
            passed: promptAppeared,
            fields: [
                "prompt_present": .bool(av1TranscodingPrompt != nil),
                "selected_source": .string(av1TranscodingPrompt?.displayName ?? "")
            ],
            proofLogger: proofLogger
        )
        guard promptAppeared else {
            var fields = betaDeviceTestFields(
                configuration: configuration,
                sourceCodecLabel: "AV1"
            )
            fields["workflow"] = .string("av1_cancel_cleanup")
            fields["status"] = .string("failed")
            fields["reason"] = .string("prompt_timeout")
            logAutomation("beta_device_test_completed", fields: fields)
            proofLogger.log("beta_device_test_completed", fields: fields)
            return
        }

        let memoryRecorder = BetaDeviceTestMemoryPeakRecorder()
        memoryRecorder.record()
        logAutomation(
            MemorySnapshot.eventName,
            fields: MemorySnapshot.capture(reason: "av1_cancel_transcode_start")
        )
        confirmAV1Transcoding()
        let startState = await waitForBetaDeviceTestAV1TranscodeStart(
            timeout: 30,
            memoryRecorder: memoryRecorder
        )
        let outputURLAtCancel = startState.outputURL
        logBetaDeviceTestAssertion(
            "av1_transcode_started_before_cancel",
            passed: startState.started && outputURLAtCancel != nil,
            fields: [
                "is_transcoding": .bool(isAV1TranscodingInProgress),
                "progress": .double(startState.progress),
                "output_filename": .string(outputURLAtCancel.map(AutomationLogger.pathTail) ?? "")
            ],
            proofLogger: proofLogger
        )

        cancelAV1TranscodingActive()
        let settleState = await waitForBetaDeviceTestAV1CancellationSettle(
            outputURL: outputURLAtCancel,
            tempFilesBefore: tempFilesBefore,
            timeout: 12,
            memoryRecorder: memoryRecorder
        )
        memoryRecorder.record()
        logAutomation(
            MemorySnapshot.eventName,
            fields: MemorySnapshot.capture(reason: "av1_cancel_transcode_end")
        )
        let selectedURLAfterCancel = selectedVideoURL
        let selectedVideoUnchanged = selectedURLAfterCancel?.standardizedFileURL
            == selectedURLBeforeCancel?.standardizedFileURL

        logBetaDeviceTestAssertion(
            "av1_cancel_state_cleared",
            passed: settleState.settled,
            fields: [
                "prompt_present": .bool(av1TranscodingPrompt != nil),
                "is_transcoding": .bool(isAV1TranscodingInProgress),
                "active_task_present": .bool(activeAV1TranscodeTask != nil),
                "active_service_present": .bool(
                    activeAV1TranscodeService != nil || activeWebMTranscodeService != nil
                ),
                "progress": .double(av1TranscodingProgress)
            ],
            proofLogger: proofLogger
        )
        logBetaDeviceTestAssertion(
            "av1_cancel_output_removed",
            passed: outputURLAtCancel != nil && !settleState.outputExistsAfterCancel,
            fields: [
                "output_filename": .string(outputURLAtCancel.map(AutomationLogger.pathTail) ?? ""),
                "output_exists_after_cancel": .bool(settleState.outputExistsAfterCancel)
            ],
            proofLogger: proofLogger
        )
        logBetaDeviceTestAssertion(
            "av1_cancel_temp_cleanup",
            passed: settleState.newTempFilesAfterCancel.isEmpty,
            fields: [
                "new_temp_file_count_after_cancel": .int(settleState.newTempFilesAfterCancel.count),
                "new_temp_filenames_after_cancel": .string(Self.betaDeviceTestJoinedFilenames(settleState.newTempFilesAfterCancel))
            ],
            proofLogger: proofLogger
        )
        logBetaDeviceTestAssertion(
            "av1_cancel_did_not_load_output",
            passed: selectedVideoUnchanged,
            fields: [
                "selected_before": .string(selectedURLBeforeCancel.map(AutomationLogger.pathTail) ?? ""),
                "selected_after": .string(selectedURLAfterCancel.map(AutomationLogger.pathTail) ?? "")
            ],
            proofLogger: proofLogger
        )

        await captureBetaDeviceTestVisualSnapshot(
            label: "av1_cancel_cleanup_settled",
            configuration: configuration,
            proofLogger: proofLogger
        )

        let passed = startState.started
            && outputURLAtCancel != nil
            && settleState.settled
            && !settleState.outputExistsAfterCancel
            && settleState.newTempFilesAfterCancel.isEmpty
            && selectedVideoUnchanged
        var completedFields = betaDeviceTestFields(
            configuration: configuration,
            sourceCodecLabel: "AV1"
        )
        completedFields["workflow"] = .string("av1_cancel_cleanup")
        completedFields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        completedFields["progress_at_cancel"] = .double(startState.progress)
        completedFields["output_filename"] = .string(outputURLAtCancel.map(AutomationLogger.pathTail) ?? "")
        completedFields["new_temp_file_count_after_cancel"] = .int(settleState.newTempFilesAfterCancel.count)
        completedFields["thermal_state_end"] = .string(betaDeviceTestThermalState())
        completedFields.merge(memoryRecorder.fields()) { _, latest in latest }
        completedFields["status"] = .string(passed ? "ok" : "failed")
        logAutomation("beta_device_test_completed", fields: completedFields)
        proofLogger.log("beta_device_test_completed", fields: completedFields)
    }

    func waitForBetaDeviceTestAV1Prompt(timeout: TimeInterval) async -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        while ProcessInfo.processInfo.systemUptime < deadline {
            if av1TranscodingPrompt != nil {
                return true
            }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        return av1TranscodingPrompt != nil
    }

    func waitForBetaDeviceTestAV1TranscodeCompletion(
        timeout: TimeInterval,
        memoryRecorder: BetaDeviceTestMemoryPeakRecorder? = nil
    ) async -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        while ProcessInfo.processInfo.systemUptime < deadline {
            memoryRecorder?.record()
            if !isAV1TranscodingInProgress,
               av1TranscodingPrompt == nil,
               selectedVideoURL != nil,
               player != nil,
               videoState.totalFrames > 0 {
                return true
            }
            try? await Task.sleep(nanoseconds: 500_000_000)
        }
        return false
    }

    func waitForBetaDeviceTestAV1CacheReuse(
        expectedOutputURL: URL?,
        timeout: TimeInterval
    ) async -> Bool {
        guard let expectedOutputURL else { return false }
        let expected = expectedOutputURL.standardizedFileURL
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        while ProcessInfo.processInfo.systemUptime < deadline {
            if !isAV1TranscodingInProgress,
               av1TranscodingPrompt == nil,
               selectedVideoURL?.standardizedFileURL == expected,
               player != nil,
               videoState.totalFrames > 0 {
                return true
            }
            if av1TranscodingPrompt != nil || isAV1TranscodingInProgress {
                return false
            }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        return false
    }

    func waitForBetaDeviceTestAV1TranscodeStart(
        timeout: TimeInterval,
        memoryRecorder: BetaDeviceTestMemoryPeakRecorder? = nil
    ) async -> (started: Bool, outputURL: URL?, progress: Double) {
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        while ProcessInfo.processInfo.systemUptime < deadline {
            memoryRecorder?.record()
            let outputURL = activeAV1TranscodeService?.activeOutputURL
                ?? activeWebMTranscodeService?.activeOutputURL
            if isAV1TranscodingInProgress,
               av1TranscodingPrompt == nil,
               outputURL != nil {
                return (true, outputURL, av1TranscodingProgress)
            }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        return (
            isAV1TranscodingInProgress,
            activeAV1TranscodeService?.activeOutputURL
                ?? activeWebMTranscodeService?.activeOutputURL,
            av1TranscodingProgress
        )
    }

    func waitForBetaDeviceTestAV1CancellationSettle(
        outputURL: URL?,
        tempFilesBefore: Set<String>,
        timeout: TimeInterval,
        memoryRecorder: BetaDeviceTestMemoryPeakRecorder? = nil
    ) async -> (settled: Bool, outputExistsAfterCancel: Bool, newTempFilesAfterCancel: Set<String>) {
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        var stableSince: TimeInterval?
        var latestOutputExists = outputURL.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
        var latestNewTempFiles: Set<String> = []

        while ProcessInfo.processInfo.systemUptime < deadline {
            memoryRecorder?.record()
            latestOutputExists = outputURL.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
            latestNewTempFiles = betaDeviceTestAV1TranscodeTempFilenames().subtracting(tempFilesBefore)
            let stateCleared = !isAV1TranscodingInProgress
                && av1TranscodingPrompt == nil
                && activeAV1TranscodeTask == nil
                && activeAV1TranscodeService == nil
                && activeWebMTranscodeService == nil
                && av1TranscodingProgress == 0
            let clean = stateCleared && !latestOutputExists && latestNewTempFiles.isEmpty
            let now = ProcessInfo.processInfo.systemUptime
            if clean {
                if stableSince == nil {
                    stableSince = now
                }
                if let stableSince, now - stableSince >= 1.0 {
                    return (true, latestOutputExists, latestNewTempFiles)
                }
            } else {
                stableSince = nil
            }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }

        return (false, latestOutputExists, latestNewTempFiles)
    }

    func betaDeviceTestAV1TranscodeTempFilenames() -> Set<String> {
        let directory = TaptionTemporaryWorkspace.videoCompatibilityDirectory()
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        return Set(
            files
                .map(\.lastPathComponent)
                .filter {
                    $0.hasPrefix("transcoded_")
                        || $0.hasPrefix("webm-video-")
                        || $0.hasPrefix("webm-audio-")
                        || $0.hasPrefix("webm-hevc-")
                }
        )
    }

    func cleanBetaDeviceTestAV1GeneratedOutputs(
        for sourceURL: URL,
        in testDirectory: URL
    ) -> (count: Int, filenames: String) {
        guard sourceURL.deletingLastPathComponent().standardizedFileURL == testDirectory.standardizedFileURL,
              let files = try? FileManager.default.contentsOfDirectory(
                at: testDirectory,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
              ) else {
            return (0, "")
        }
        let sourceStem = sourceURL.deletingPathExtension().lastPathComponent
        let generatedPrefix = "\(sourceStem)_HEVC"
        var removedFilenames: [String] = []
        for file in files {
            let filename = file.lastPathComponent
            guard filename.hasPrefix(generatedPrefix),
                  file.pathExtension.lowercased() == "mp4" else {
                continue
            }
            do {
                try FileManager.default.removeItem(at: file)
                removedFilenames.append(filename)
            } catch {
                logAutomation(
                    "beta_device_test_av1_generated_output_cleanup_failed",
                    fields: [
                        "status": .string("failed"),
                        "filename": .string(filename),
                        "reason": .string(error.localizedDescription)
                    ]
                )
            }
        }
        return (removedFilenames.count, removedFilenames.sorted().joined(separator: ","))
    }

    nonisolated static func betaDeviceTestJoinedFilenames(_ filenames: Set<String>) -> String {
        filenames.sorted().joined(separator: ",")
    }

    func copyBetaDeviceTestAV1OutputIfPossible(
        _ outputURL: URL?,
        to directory: URL
    ) -> URL? {
        guard let outputURL,
              FileManager.default.fileExists(atPath: outputURL.path) else {
            return nil
        }
        let destinationURL = directory.appendingPathComponent(
            "beta-device-test-av1-hevc-output.mp4",
            isDirectory: false
        )
        do {
            try FileManager.default.createDirectory(
                at: destinationURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try FileManager.default.removeItem(at: destinationURL)
            }
            try FileManager.default.copyItem(at: outputURL, to: destinationURL)
            return destinationURL
        } catch {
            logAutomation(
                "beta_device_test_av1_output_copy_failed",
                fields: [
                    "status": .string("failed"),
                    "reason": .string(error.localizedDescription)
                ]
            )
            return nil
        }
    }

    func betaDeviceTestFirstVideoCodecFourCC(_ url: URL?) async -> String? {
        guard let url else { return nil }
        let asset = AVURLAsset(url: url)
        guard let videoTrack = try? await asset.loadTracks(withMediaType: .video).first,
              let formatDescription = try? await videoTrack.load(.formatDescriptions).first else {
            return nil
        }
        return Self.betaDeviceTestFourCharacterCode(CMFormatDescriptionGetMediaSubType(formatDescription))
    }

    func betaDeviceTestVideoDuration(_ url: URL?) async -> Double? {
        guard let url else { return nil }
        let asset = AVURLAsset(url: url)
        guard let duration = try? await asset.load(.duration).seconds,
              duration.isFinite else {
            return nil
        }
        return duration
    }

    nonisolated static func betaDeviceTestFourCharacterCode(_ code: FourCharCode) -> String {
        String(bytes: [
            UInt8((code >> 24) & 0xFF),
            UInt8((code >> 16) & 0xFF),
            UInt8((code >> 8) & 0xFF),
            UInt8(code & 0xFF)
        ], encoding: .ascii)?
            .trimmingCharacters(in: .controlCharacters.union(.whitespacesAndNewlines))
            .lowercased() ?? ""
    }
}

@MainActor
final class BetaDeviceTestMemoryPeakRecorder {
    private var accumulator = MemoryPeakAccumulator()

    func record() {
        accumulator.record(PlaybackResourceSampler.memoryOnlySample())
    }

    func fields() -> [String: AutomationLogValue] {
        accumulator.fields()
    }
}
#endif
