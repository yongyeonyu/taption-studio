import Foundation

#if DEBUG
import AVFoundation

extension ContentViewModel {
    func performCodecTranscodeCancellationBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        do {
            let source = try await MediaCompatibilityInspector.inspect(url: configuration.mediaURL)
            let sourceContainer = MediaContainerSniffer.container(at: configuration.mediaURL)
            guard ["webm", "mkv"].contains(sourceContainer),
                  source.codec == .av1 || source.codec == .vp8 || source.codec == .vp9 else {
                throw NSError(
                    domain: "TaptionWebMTranscoder",
                    code: -30,
                    userInfo: [NSLocalizedDescriptionKey: "Cancellation proof requires AV1, VP8 or VP9 WebM media."]
                )
            }
            let service = WebMHEVCTranscodingService()
            let transcodeTask = Task {
                try await service.transcode(
                    sourceURL: configuration.mediaURL,
                    outputDirectory: configuration.testDirectory
                )
            }
            let startDeadline = ProcessInfo.processInfo.systemUptime + 2
            while service.activeOutputURL == nil,
                  ProcessInfo.processInfo.systemUptime < startDeadline {
                try? await Task.sleep(nanoseconds: 5_000_000)
            }
            let transcodeStarted = service.activeOutputURL != nil
            service.cancel()
            transcodeTask.cancel()
            let cancellationObserved: Bool
            do {
                _ = try await transcodeTask.value
                cancellationObserved = false
            } catch is CancellationError {
                cancellationObserved = true
            } catch is AV1HEVCTranscodeCancellationError {
                cancellationObserved = true
            }
            try? await Task.sleep(nanoseconds: 150_000_000)
            let leftovers = (try? FileManager.default.contentsOfDirectory(
                at: configuration.testDirectory,
                includingPropertiesForKeys: nil
            ))?.filter {
                $0.lastPathComponent.hasPrefix("webm-video-")
                    || $0.lastPathComponent.hasPrefix("webm-audio-")
                    || $0.lastPathComponent.hasPrefix("webm-hevc-")
            } ?? []
            let passed = transcodeStarted && cancellationObserved && leftovers.isEmpty
            let fields: [String: AutomationLogValue] = [
                "workflow": .string("codec_transcode_cancel"),
                "source_codec": .string(source.codec.rawValue),
                "source_container": .string(sourceContainer),
                "transcode_started": .bool(transcodeStarted),
                "cancellation_observed": .bool(cancellationObserved),
                "temporary_leftover_count": .int(leftovers.count),
                "status": .string(passed ? "ok" : "failed")
            ]
            logBetaDeviceTestAssertion(
                "codec_transcode_cancel_cleanup",
                passed: passed,
                fields: fields,
                proofLogger: proofLogger
            )
            logAutomation("beta_device_test_completed", fields: fields)
            proofLogger.log("beta_device_test_completed", fields: fields)
        } catch {
            var fields = betaDeviceTestFailureFields(
                stage: "codec_transcode_cancel",
                error: error.localizedDescription,
                configuration: configuration
            )
            fields["workflow"] = .string("codec_transcode_cancel")
            logAutomation("beta_device_test_failed", fields: fields)
            proofLogger.log("beta_device_test_failed", fields: fields)
        }
    }

    func performCodecTranscodeBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let started = ProcessInfo.processInfo.systemUptime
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

        do {
            let sourceInspection = try await MediaCompatibilityInspector.inspect(
                url: configuration.mediaURL
            )
            let sourceContainer = MediaContainerSniffer.container(at: configuration.mediaURL)
            guard ["webm", "mkv"].contains(sourceContainer),
                  sourceInspection.codec == .av1
                || sourceInspection.codec == .vp8
                || sourceInspection.codec == .vp9 else {
                var fields = betaDeviceTestFields(configuration: configuration)
                fields["workflow"] = .string("codec_transcode")
                fields["detected_codec"] = .string(sourceInspection.codec.rawValue)
                fields["status"] = .string("skipped")
                fields["reason"] = .string("needs_staged_av1_vp8_or_vp9_matroska")
                logAutomation("beta_device_test_completed", fields: fields)
                proofLogger.log("beta_device_test_completed", fields: fields)
                return
            }

            let expectedMatches = configuration.expectedCodec.map {
                $0 == sourceInspection.codec
            } ?? true
            let memoryRecorder = BetaDeviceTestMemoryPeakRecorder()
            memoryRecorder.record()
            let memoryTask = Task { @MainActor in
                while !Task.isCancelled {
                    memoryRecorder.record()
                    try? await Task.sleep(nanoseconds: 200_000_000)
                }
            }
            defer {
                memoryTask.cancel()
                memoryRecorder.record()
            }

            let service = WebMHEVCTranscodingService()
            let result = try await service.transcode(
                sourceURL: configuration.mediaURL,
                outputDirectory: configuration.testDirectory
            ) { progress in
                AutomationLogger.shared.log(
                    "codec_transcode_progress",
                    fields: [
                        "source_codec": .string(sourceInspection.codec.rawValue),
                        "progress": .double(progress)
                    ]
                )
            }
            let cachedURL = try AV1EncodedMediaCache.store(
                transcodedURL: result.outputURL,
                sourceURL: configuration.mediaURL,
                sourceDuration: sourceInspection.durationSeconds,
                sourceCodec: sourceInspection.codec,
                sourceContainer: sourceContainer,
                outputCodec: .hevc,
                outputContainer: .mp4,
                conversionPolicyID: AV1EncodedMediaCachePolicy
                    .matroskaToHEVCAACMP4
            )
            defer { try? FileManager.default.removeItem(at: result.outputURL) }
            let cachedInspection = try await MediaCompatibilityInspector.inspect(url: cachedURL)
            let outputHasAudio = cachedInspection.hasAudio
                && (cachedInspection.audioChannels ?? 0) > 0
                && (cachedInspection.audioSampleRate ?? 0) > 0
            let audioContract = sourceInspection.hasAudio
                ? outputHasAudio
                : !cachedInspection.hasAudio && result.decodedAudioSampleCount == 0
            let outputContract = cachedInspection.codec == .hevc
                && cachedInspection.width == sourceInspection.width
                && cachedInspection.height == sourceInspection.height
                && abs(cachedInspection.durationSeconds - sourceInspection.durationSeconds) <= 0.15
                && audioContract
            let cacheReuse: Bool
            switch AV1EncodedMediaCache.lookup(
                sourceURL: configuration.mediaURL,
                sourceDuration: sourceInspection.durationSeconds,
                sourceCodec: sourceInspection.codec,
                sourceContainer: sourceContainer,
                outputCodec: .hevc,
                outputContainer: .mp4,
                conversionPolicyID: AV1EncodedMediaCachePolicy
                    .matroskaToHEVCAACMP4
            ) {
            case .hit(let reusedURL):
                cacheReuse = reusedURL.standardizedFileURL == cachedURL.standardizedFileURL
            case .miss:
                cacheReuse = false
            }
            let artifactURL = configuration.testDirectory.appendingPathComponent(
                "beta-device-test-\(sourceInspection.codec.rawValue)-hevc-output.mov"
            )
            try? FileManager.default.removeItem(at: artifactURL)
            try FileManager.default.copyItem(at: cachedURL, to: artifactURL)

            selectedVideoURL?.stopAccessingSecurityScopedResource()
            selectedVideoURL = nil
            loadVideoDirectlyIfAllowed(
                from: cachedURL,
                displayName: configuration.mediaURL.lastPathComponent,
                skipAV1Prompt: true
            )
            let playbackReady = await waitForCodecTranscodePlaybackReady(timeout: 12)
            let playbackAdvanced = await exerciseCodecTranscodePlayback()

            let commonFields: [String: AutomationLogValue] = [
                "source_codec": .string(sourceInspection.codec.rawValue),
                "source_container": .string(sourceContainer),
                "output_codec": .string(cachedInspection.codec.rawValue),
                "source_duration_sec": .double(sourceInspection.durationSeconds),
                "output_duration_sec": .double(cachedInspection.durationSeconds),
                "width": .int(cachedInspection.width),
                "height": .int(cachedInspection.height),
                "output_has_audio": .bool(outputHasAudio),
                "source_has_audio": .bool(sourceInspection.hasAudio),
                "audio_channels": .int(cachedInspection.audioChannels ?? 0),
                "audio_sample_rate": .int(cachedInspection.audioSampleRate ?? 0),
                "decoded_audio_sample_count": .int(result.decodedAudioSampleCount),
                "transcode_elapsed_sec": .double(result.durationSeconds),
                "cached_filename": .string(cachedURL.lastPathComponent),
                "artifact_filename": .string(artifactURL.lastPathComponent),
                "artifact_file_size_bytes": .int(Self.betaDeviceTestFileSize(artifactURL) ?? -1)
            ]
            logBetaDeviceTestAssertion(
                "codec_transcode_expected_source",
                passed: expectedMatches,
                fields: commonFields,
                proofLogger: proofLogger
            )
            logBetaDeviceTestAssertion(
                "codec_transcode_hevc_audio_contract",
                passed: outputContract,
                fields: commonFields,
                proofLogger: proofLogger
            )
            logBetaDeviceTestAssertion(
                "codec_transcode_managed_cache_reused",
                passed: cacheReuse,
                fields: commonFields,
                proofLogger: proofLogger
            )
            logBetaDeviceTestAssertion(
                "codec_transcode_output_playback_ready",
                passed: playbackReady && playbackAdvanced,
                fields: commonFields.merging([
                    "playback_ready": .bool(playbackReady),
                    "playback_advanced": .bool(playbackAdvanced)
                ]) { _, new in new },
                proofLogger: proofLogger
            )
            logBetaDeviceTestAssertion(
                "codec_transcode_artifact_copied",
                passed: FileManager.default.fileExists(atPath: artifactURL.path),
                fields: commonFields,
                proofLogger: proofLogger
            )

            var fields = betaDeviceTestFields(
                configuration: configuration,
                sourceCodecLabel: sourceInspection.codec.rawValue
            )
            fields.merge(commonFields) { _, new in new }
            fields.merge(memoryRecorder.fields()) { _, new in new }
            fields["workflow"] = .string("codec_transcode")
            fields["thermal_state_end"] = .string(betaDeviceTestThermalState())
            fields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - started)
            fields["managed_cache_reused"] = .bool(cacheReuse)
            fields["playback_ready"] = .bool(playbackReady)
            fields["playback_advanced"] = .bool(playbackAdvanced)
            fields["status"] = .string(
                expectedMatches && outputContract && cacheReuse
                    && playbackReady && playbackAdvanced ? "ok" : "failed"
            )
            logAutomation("beta_device_test_completed", fields: fields)
            proofLogger.log("beta_device_test_completed", fields: fields)
        } catch {
            var fields = betaDeviceTestFailureFields(
                stage: "codec_transcode",
                error: error.localizedDescription,
                configuration: configuration
            )
            fields["workflow"] = .string("codec_transcode")
            fields["thermal_state_end"] = .string(betaDeviceTestThermalState())
            logAutomation("beta_device_test_failed", fields: fields)
            proofLogger.log("beta_device_test_failed", fields: fields)
        }
    }

    private func waitForCodecTranscodePlaybackReady(timeout: TimeInterval) async -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        while ProcessInfo.processInfo.systemUptime < deadline {
            if player?.currentItem?.status == .readyToPlay,
               videoState.totalFrames > 0 {
                return true
            }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        return false
    }

    private func exerciseCodecTranscodePlayback() async -> Bool {
        guard let player else { return false }
        await player.seek(to: .zero)
        player.play()
        try? await Task.sleep(nanoseconds: 700_000_000)
        let advanced = player.currentTime().seconds > 0.15
        player.pause()
        return advanced
    }
}
#endif
