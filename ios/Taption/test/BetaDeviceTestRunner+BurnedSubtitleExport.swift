import Foundation

#if DEBUG
import AVFoundation
import CoreGraphics

nonisolated enum BetaDeviceTestAlphaCueSamplingPolicy {
    static let samplesPerCue = 3

    static func sampleTimes(
        start: TimeInterval,
        end: TimeInterval,
        sourceFPS: Double
    ) -> [TimeInterval] {
        guard start.isFinite,
              end.isFinite,
              sourceFPS.isFinite,
              sourceFPS > 0,
              end > start else {
            return []
        }
        let halfFrame = 0.5 / sourceFPS
        let first = start + halfFrame
        let last = end - halfFrame
        guard last > first else { return [] }
        return [first, (first + last) / 2, last]
    }

    static func contains(
        presentationTime: TimeInterval,
        cueStart: TimeInterval,
        cueEnd: TimeInterval
    ) -> Bool {
        presentationTime.isFinite
            && cueStart.isFinite
            && cueEnd.isFinite
            && presentationTime >= cueStart
            && presentationTime < cueEnd
    }

    static func hasDistinctPresentationTimes(_ times: [TimeInterval]) -> Bool {
        times.count == samplesPerCue
            && times.allSatisfy(\.isFinite)
            && Set(times).count == samplesPerCue
    }
}

extension ContentViewModel {
    func performBurnedSubtitleExportBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        let sourceAsset = AVURLAsset(url: configuration.mediaURL)
        let sourceDuration = await betaDeviceTestVideoDuration(configuration.mediaURL) ?? 0
        let sourceTracks = (try? await sourceAsset.load(.tracks)) ?? []
        let sourceVideoTrack = sourceTracks.first { $0.mediaType == .video }
        let sourceFrameRate = Double(
            (try? await sourceVideoTrack?.load(.nominalFrameRate)) ?? 0
        )
        let sourceDimensions = await betaDeviceTestRenderedDimensions(sourceVideoTrack)
        let resolvedSourceFrameRate = sourceFrameRate.isFinite && sourceFrameRate > 0
            ? sourceFrameRate
            : 30
        let sourceAudioTrackCount = sourceTracks.filter { $0.mediaType == .audio }.count
        let sourceAudioTrack = sourceTracks.first { $0.mediaType == .audio }
        let sourceAudioCodec = await betaDeviceTestCodecFourCC(sourceAudioTrack) ?? ""
        let prepared = prepareBetaDeviceTestMedia(
            mediaURL: configuration.mediaURL,
            duration: sourceDuration > 0 ? sourceDuration : configuration.duration,
            pairedSubtitleURL: configuration.pairedSubtitleURL,
            sourceFPS: resolvedSourceFrameRate
        )
        if sourceDimensions.width > 0, sourceDimensions.height > 0 {
            videoState.resolution = sourceDimensions
            silentVideoState = videoState
        }
        let realSubtitles = subtitles.filter { !$0.isGap && !$0.text.isEmpty }
        let isAlphaExport = configuration.encodedVideoMode == .alpha
        let outputExtension = isAlphaExport ? "mov" : "mp4"
        let outputURL = configuration.testDirectory
            .appendingPathComponent("beta-device-test-encoded-video-output.\(outputExtension)")
        let cancelledOutputURL = configuration.testDirectory
            .appendingPathComponent("beta-device-test-encoded-video-cancelled.\(outputExtension)")
        try? FileManager.default.removeItem(at: outputURL)
        try? FileManager.default.removeItem(at: cancelledOutputURL)

        var startedFields = betaDeviceTestFields(configuration: configuration)
        startedFields["workflow"] = .string("burned_subtitle_export")
        startedFields["stage"] = .string("started")
        startedFields["source_duration_sec"] = .double(sourceDuration)
        startedFields["source_fps"] = .double(videoState.normalizedFPS)
        startedFields["source_width"] = .int(Int(videoState.resolution.width.rounded()))
        startedFields["source_height"] = .int(Int(videoState.resolution.height.rounded()))
        startedFields["source_audio_track_count"] = .int(sourceAudioTrackCount)
        startedFields["subtitle_source"] = .string(prepared.subtitleSource)
        startedFields["subtitle_count"] = .int(realSubtitles.count)
        startedFields["export_mode"] = .string(configuration.encodedVideoMode.rawValue)
        startedFields["audio_mode"] = .string(configuration.encodedVideoAudioMode.rawValue)
        startedFields["expected_codec"] = .string(configuration.expectedCodec?.rawValue ?? "derived")
        startedFields["simulates_hardware_unavailable"] = .bool(
            configuration.simulatesHardwareEncoderUnavailable
        )
        startedFields["thermal_state_start"] = .string(betaDeviceTestThermalState())
        logAutomation("beta_device_test_burned_subtitle_export_started", fields: startedFields)
        proofLogger.log("beta_device_test_burned_subtitle_export_started", fields: startedFields)

        guard configuration.encodedVideoConfigurationValid else {
            logBetaDeviceTestAssertion(
                "encoded_export_configuration_valid",
                passed: false,
                fields: [
                    "export_mode": .string(configuration.encodedVideoMode.rawValue),
                    "audio_mode": .string(configuration.encodedVideoAudioMode.rawValue),
                    "expected_codec": .string(configuration.expectedCodec?.rawValue ?? "derived"),
                    "simulates_hardware_unavailable": .bool(
                        configuration.simulatesHardwareEncoderUnavailable
                    )
                ],
                proofLogger: proofLogger
            )
            var completedFields = betaDeviceTestFields(configuration: configuration)
            completedFields["workflow"] = .string("burned_subtitle_export")
            completedFields["status"] = .string("failed")
            logAutomation("beta_device_test_completed", fields: completedFields)
            proofLogger.log("beta_device_test_completed", fields: completedFields)
            return
        }

        let pairedSubtitleReady = prepared.usedPairedSubtitle && realSubtitles.count >= 3
        logBetaDeviceTestAssertion(
            "burned_export_uses_paired_subtitles",
            passed: pairedSubtitleReady,
            fields: [
                "paired_subtitle_exists": .bool(prepared.pairedSubtitleExists),
                "paired_subtitle_parsed_count": .int(prepared.pairedSubtitleParsedCount),
                "subtitle_source": .string(prepared.subtitleSource),
                "subtitle_count": .int(realSubtitles.count)
            ],
            proofLogger: proofLogger
        )
        logBetaDeviceTestAssertion(
            "encoded_export_source_audio_present",
            passed: sourceAudioTrackCount > 0 && !sourceAudioCodec.isEmpty,
            fields: [
                "source_audio_track_count": .int(sourceAudioTrackCount),
                "source_audio_codec_fourcc": .string(sourceAudioCodec)
            ],
            proofLogger: proofLogger
        )
        let sourceGeometryApplied = sourceDimensions.width > 0
            && sourceDimensions.height > 0
            && abs(videoState.resolution.width - sourceDimensions.width) < 0.5
            && abs(videoState.resolution.height - sourceDimensions.height) < 0.5
            && abs(videoState.normalizedFPS - FrameClockSync.normalizeFPS(resolvedSourceFrameRate))
                < 0.000_001
        logBetaDeviceTestAssertion(
            "encoded_export_source_geometry",
            passed: sourceGeometryApplied,
            fields: [
                "source_fps": .double(videoState.normalizedFPS),
                "source_width": .int(Int(videoState.resolution.width.rounded())),
                "source_height": .int(Int(videoState.resolution.height.rounded()))
            ],
            proofLogger: proofLogger
        )

        let memoryRecorder = BetaDeviceTestMemoryPeakRecorder()
        memoryRecorder.record()
        editorInterfaceSettings.videoExportFormat = isAlphaExport ? .mov : .mp4
        betaDeviceTestBurnedExportRuntimeOptions = BurnedSubtitleVideoExportRuntimeOptions(
            outputCodec: configuration.expectedCodec == .h264
                ? .h264
                : (configuration.expectedCodec == .hevc ? .hevc : nil),
            reencodesAudioAsAAC: configuration.encodedVideoAudioMode == .editedAAC,
            simulatesHardwareEncoderUnavailable: configuration.simulatesHardwareEncoderUnavailable
        )
        betaDeviceTestForcedExportCopyURL = outputURL
        if isAlphaExport {
            requestSubtitleVideoExport(
                styleSettings: subtitleStyleSettings,
                widthMode: .matchLoadedVideo,
                customWidth: nil
            )
        } else {
            requestVideoWithSubtitlesExport(styleSettings: subtitleStyleSettings)
        }

        if configuration.simulatesHardwareEncoderUnavailable {
            let failedWithoutOutput = await waitForBetaDeviceTestForcedHardwareFailure(
                outputURL: outputURL,
                timeout: 30
            )
            let localizedNoticeVisible = statusMessage == AppUIStrings.videoHardwareEncoderUnavailableMessage
            logBetaDeviceTestAssertion(
                "encoded_export_hardware_unavailable_fails_closed",
                passed: failedWithoutOutput && localizedNoticeVisible,
                fields: [
                    "localized_notice_visible": .bool(localizedNoticeVisible),
                    "output_exists": .bool(FileManager.default.fileExists(atPath: outputURL.path)),
                    "status_message": .string(statusMessage)
                ],
                proofLogger: proofLogger
            )
            betaDeviceTestForcedExportCopyURL = nil
            betaDeviceTestBurnedExportRuntimeOptions = nil
            var completedFields = betaDeviceTestFields(configuration: configuration)
            completedFields["workflow"] = .string("burned_subtitle_export")
            completedFields["export_mode"] = .string(configuration.encodedVideoMode.rawValue)
            completedFields["audio_mode"] = .string(configuration.encodedVideoAudioMode.rawValue)
            completedFields["expected_codec"] = .string(
                configuration.expectedCodec?.rawValue ?? "derived"
            )
            completedFields["hardware_unavailable_expected"] = .bool(true)
            completedFields["hardware_unavailable_failed_closed"] = .bool(
                failedWithoutOutput
            )
            completedFields["hardware_unavailable_notice_visible"] = .bool(
                localizedNoticeVisible
            )
            completedFields["status"] = .string(
                failedWithoutOutput && localizedNoticeVisible ? "ok" : "failed"
            )
            logAutomation("beta_device_test_completed", fields: completedFields)
            proofLogger.log("beta_device_test_completed", fields: completedFields)
            return
        }
        let rendered = await waitForBetaDeviceTestBurnedExport(
            outputURL: outputURL,
            timeout: isAlphaExport ? 600 : max(90, min(600, sourceDuration * 2)),
            memoryRecorder: memoryRecorder
        )
        memoryRecorder.record()

        let outputAsset = AVURLAsset(url: outputURL)
        let outputTracks = (try? await outputAsset.load(.tracks)) ?? []
        let outputVideoTrack = outputTracks.first { $0.mediaType == .video }
        let outputAudioTrack = outputTracks.first { $0.mediaType == .audio }
        let outputAudioTrackCount = outputTracks.filter { $0.mediaType == .audio }.count
        let outputCodec = await betaDeviceTestFirstVideoCodecFourCC(outputURL) ?? ""
        let outputDuration = await betaDeviceTestVideoDuration(outputURL) ?? 0
        let outputFPS = Double((try? await outputVideoTrack?.load(.nominalFrameRate)) ?? 0)
        let outputDimensions = await betaDeviceTestRenderedDimensions(outputVideoTrack)
        let outputFileSize = Self.betaDeviceTestFileSize(outputURL) ?? 0
        let outputArtifactIsUsable = rendered
            && outputFileSize > 0
            && outputVideoTrack != nil
            && !outputCodec.isEmpty
            && outputDuration > 0
            && outputFPS.isFinite
            && outputFPS > 0
            && outputDimensions.width > 0
            && outputDimensions.height > 0
        let outputAudioCodec = await betaDeviceTestCodecFourCC(outputAudioTrack) ?? ""
        let outputAlphaMetadata = await betaDeviceTestAlphaMetadata(outputVideoTrack)
        let alphaProbeTimeGroups: [(
            cueStart: TimeInterval,
            cueEnd: TimeInterval,
            sampleTimes: [TimeInterval]
        )]
        let renderedCueTimings = BurnedSubtitleVideoExportRenderer.quantizedCueTimings(
            for: realSubtitles,
            fps: videoState.normalizedFPS,
            duration: sourceDuration
        )
        if isAlphaExport, renderedCueTimings.count >= 3 {
            alphaProbeTimeGroups = [
                renderedCueTimings[0],
                renderedCueTimings[renderedCueTimings.count / 2],
                renderedCueTimings[renderedCueTimings.count - 1]
            ].map { timing -> (
                cueStart: TimeInterval,
                cueEnd: TimeInterval,
                sampleTimes: [TimeInterval]
            ) in
                return (
                    cueStart: timing.startTime,
                    cueEnd: timing.endTime,
                    sampleTimes: BetaDeviceTestAlphaCueSamplingPolicy.sampleTimes(
                        start: timing.startTime,
                        end: timing.endTime,
                        sourceFPS: videoState.normalizedFPS
                    )
                )
            }
        } else {
            alphaProbeTimeGroups = []
        }
        var alphaFramePassCount = 0
        var alphaSampleCount = 0
        var alphaSamplePassCount = 0
        for group in alphaProbeTimeGroups {
            var cueProbePassed = group.sampleTimes.count
                == BetaDeviceTestAlphaCueSamplingPolicy.samplesPerCue
            var cuePresentationTimes: [TimeInterval] = []
            for probeTime in group.sampleTimes {
                let probe = await betaDeviceTestAlphaProbe(
                    outputURL,
                    at: probeTime,
                    cueStart: group.cueStart,
                    cueEnd: group.cueEnd
                )
                alphaSampleCount += probe.sampleCount
                alphaSamplePassCount += probe.passingSampleCount
                cueProbePassed = cueProbePassed && probe.passed
                if let presentationTime = probe.presentationTime {
                    cuePresentationTimes.append(presentationTime)
                }
            }
            cueProbePassed = cueProbePassed
                && BetaDeviceTestAlphaCueSamplingPolicy.hasDistinctPresentationTimes(
                    cuePresentationTimes
                )
            if cueProbePassed {
                alphaFramePassCount += 1
            }
        }
        let alphaChannelPreserved = !isAlphaExport
            || (outputAlphaMetadata.containsAlphaChannel
                && outputAlphaMetadata.isPremultiplied
                && alphaProbeTimeGroups.count == 3
                && alphaFramePassCount == alphaProbeTimeGroups.count)
        let expectedDurationTolerance = 1.0 / max(outputFPS, 1) + 0.001
        let durationMatches = sourceDuration > 0
            && abs(outputDuration - sourceDuration) <= expectedDurationTolerance
        let passthroughFormatMatches = await betaDeviceTestAudioFormatMatches(
            sourceURL: configuration.mediaURL,
            outputURL: outputURL
        )
        let audioTrackContract = isAlphaExport
            ? outputAudioTrackCount == 0
            : (sourceAudioTrackCount == 0
                ? outputAudioTrackCount == 0
                : outputAudioTrackCount >= 1)
        let audioPreserved = audioTrackContract
            && (configuration.encodedVideoAudioMode == .editedAAC
                ? sourceAudioTrackCount > 0
                    && ["aac", "aac ", "aach", "aacl", "aacp"].contains(outputAudioCodec)
                : (isAlphaExport || sourceAudioTrackCount == 0 || passthroughFormatMatches))
        let outputIsHEVC = ["hvc1", "hev1"].contains(outputCodec)
        let outputIsH264 = ["avc1", "avc3"].contains(outputCodec)
        let codecMatches = isAlphaExport
            ? outputIsHEVC
            : (configuration.expectedCodec == .h264
                ? outputIsH264
                : (configuration.expectedCodec == .hevc ? outputIsHEVC : (outputIsH264 || outputIsHEVC)))

        logBetaDeviceTestAssertion(
            "burned_export_rendered_artifact",
            passed: outputArtifactIsUsable,
            fields: [
                "output_filename": .string(outputURL.lastPathComponent),
                "output_file_size_bytes": .int(outputFileSize),
                "output_video_track_present": .bool(outputVideoTrack != nil),
                "output_codec_fourcc": .string(outputCodec),
                "output_duration_sec": .double(outputDuration),
                "output_fps": .double(outputFPS),
                "render_width": .int(Int(outputDimensions.width.rounded())),
                "render_height": .int(Int(outputDimensions.height.rounded()))
            ],
            proofLogger: proofLogger
        )
        logBetaDeviceTestAssertion(
            "encoded_export_codec_contract",
            passed: codecMatches,
            fields: [
                "output_codec_fourcc": .string(outputCodec),
                "expected_codec": .string(configuration.expectedCodec?.rawValue ?? "derived"),
                "export_mode": .string(configuration.encodedVideoMode.rawValue),
                "output_format": .string(editorInterfaceSettings.videoExportFormat.rawValue)
            ],
            proofLogger: proofLogger
        )
        logBetaDeviceTestAssertion(
            "burned_export_duration_and_fps",
            passed: durationMatches && outputFPS > 0,
            fields: [
                "source_duration_sec": .double(sourceDuration),
                "output_duration_sec": .double(outputDuration),
                "duration_tolerance_sec": .double(expectedDurationTolerance),
                "output_fps": .double(outputFPS)
            ],
            proofLogger: proofLogger
        )
        logBetaDeviceTestAssertion(
            "burned_export_orientation",
            passed: outputDimensions.width > 0 && outputDimensions.height > 0,
            fields: [
                "render_width": .int(Int(outputDimensions.width.rounded())),
                "render_height": .int(Int(outputDimensions.height.rounded())),
                "orientation": .string(
                    outputDimensions.width >= outputDimensions.height ? "landscape" : "portrait"
                )
            ],
            proofLogger: proofLogger
        )
        logBetaDeviceTestAssertion(
            "encoded_export_audio_contract",
            passed: audioPreserved,
            fields: [
                "source_audio_track_count": .int(sourceAudioTrackCount),
                "source_audio_codec_fourcc": .string(sourceAudioCodec),
                "output_audio_track_count": .int(outputAudioTrackCount),
                "output_audio_codec_fourcc": .string(outputAudioCodec),
                "passthrough_format_matches": .bool(passthroughFormatMatches),
                "audio_mode": .string(configuration.encodedVideoAudioMode.rawValue),
                "export_mode": .string(configuration.encodedVideoMode.rawValue)
            ],
            proofLogger: proofLogger
        )
        logBetaDeviceTestAssertion(
            "encoded_export_alpha_contract",
            passed: alphaChannelPreserved,
            fields: [
                "export_mode": .string(configuration.encodedVideoMode.rawValue),
                "transparent_and_visible_pixels": .bool(alphaChannelPreserved),
                "alpha_frame_probe_count": .int(alphaProbeTimeGroups.count),
                "alpha_frame_pass_count": .int(alphaFramePassCount),
                "alpha_sample_count": .int(alphaSampleCount),
                "alpha_sample_pass_count": .int(alphaSamplePassCount),
                "contains_alpha_channel": .bool(
                    outputAlphaMetadata.containsAlphaChannel
                ),
                "alpha_mode": .string(outputAlphaMetadata.mode),
                "premultiplied_alpha": .bool(
                    outputAlphaMetadata.isPremultiplied
                )
            ],
            proofLogger: proofLogger
        )
        logBetaDeviceTestAssertion(
            "burned_export_style_contract",
            passed: pairedSubtitleReady,
            fields: [
                "font_family": .string(subtitleStyleSettings.fontFamily),
                "font_size": .int(subtitleStyleSettings.fontSize),
                "is_bold": .bool(subtitleStyleSettings.isBold),
                "text_color_hex": .string(subtitleStyleSettings.textColorHex),
                "border_color_hex": .string(subtitleStyleSettings.borderColorHex),
                "border_width": .int(subtitleStyleSettings.borderWidth),
                "background_enabled": .bool(subtitleStyleSettings.isBackgroundEnabled),
                "background_color_hex": .string(subtitleStyleSettings.backgroundColorHex),
                "background_opacity_percent": .int(subtitleStyleSettings.backgroundOpacityPercent),
                "first_subtitle_text": .string(realSubtitles.first?.text ?? ""),
                "middle_subtitle_text": .string(
                    realSubtitles.isEmpty ? "" : realSubtitles[realSubtitles.count / 2].text
                ),
                "last_subtitle_text": .string(realSubtitles.last?.text ?? "")
            ],
            proofLogger: proofLogger
        )

        clearPreparedSubtitleVideoExport(removeFile: true)
        betaDeviceTestForcedExportCopyURL = cancelledOutputURL
        if isAlphaExport {
            requestSubtitleVideoExport(
                styleSettings: subtitleStyleSettings,
                widthMode: .matchLoadedVideo,
                customWidth: nil
            )
        } else {
            requestVideoWithSubtitlesExport(styleSettings: subtitleStyleSettings)
        }
        let cancellationStarted = await waitForBetaDeviceTestBurnedExportStart(timeout: 3)
        cancelActiveSubtitleVideoExport()
        try? await Task.sleep(nanoseconds: 750_000_000)
        let cancellationClean = cancellationStarted
            && !isSubtitleVideoExportInProgress
            && subtitleVideoExportTask == nil
            && subtitleVideoExportPreparedURL == nil
            && !FileManager.default.fileExists(atPath: cancelledOutputURL.path)
        logBetaDeviceTestAssertion(
            "burned_export_cancel_cleanup",
            passed: cancellationClean,
            fields: [
                "cancellation_started": .bool(cancellationStarted),
                "is_exporting_after_cancel": .bool(isSubtitleVideoExportInProgress),
                "active_task_after_cancel": .bool(subtitleVideoExportTask != nil),
                "prepared_url_after_cancel": .string(
                    subtitleVideoExportPreparedURL.map(AutomationLogger.pathTail) ?? ""
                ),
                "cancelled_output_exists": .bool(
                    FileManager.default.fileExists(atPath: cancelledOutputURL.path)
                )
            ],
            proofLogger: proofLogger
        )
        betaDeviceTestForcedExportCopyURL = nil
        betaDeviceTestBurnedExportRuntimeOptions = nil

        await captureBetaDeviceTestVisualSnapshot(
            label: "burned_subtitle_export_completed",
            configuration: configuration,
            proofLogger: proofLogger
        )

        let passed = pairedSubtitleReady
            && sourceAudioTrackCount > 0
            && !sourceAudioCodec.isEmpty
            && sourceGeometryApplied
            && rendered
            && outputArtifactIsUsable
            && codecMatches
            && durationMatches
            && outputFPS > 0
            && outputDimensions.width > 0
            && outputDimensions.height > 0
            && audioPreserved
            && alphaChannelPreserved
            && cancellationClean
        var completedFields = betaDeviceTestFields(configuration: configuration)
        completedFields["workflow"] = .string("burned_subtitle_export")
        completedFields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        completedFields["output_filename"] = .string(outputURL.lastPathComponent)
        completedFields["output_codec_fourcc"] = .string(outputCodec)
        completedFields["output_duration_sec"] = .double(outputDuration)
        completedFields["output_fps"] = .double(outputFPS)
        completedFields["output_file_size_bytes"] = .int(outputFileSize)
        completedFields["output_artifact_usable"] = .bool(outputArtifactIsUsable)
        completedFields["source_fps"] = .double(videoState.normalizedFPS)
        completedFields["source_width"] = .int(Int(videoState.resolution.width.rounded()))
        completedFields["source_height"] = .int(Int(videoState.resolution.height.rounded()))
        completedFields["source_geometry_applied"] = .bool(sourceGeometryApplied)
        completedFields["source_audio_track_count"] = .int(sourceAudioTrackCount)
        completedFields["output_audio_track_count"] = .int(outputAudioTrackCount)
        completedFields["source_audio_codec_fourcc"] = .string(sourceAudioCodec)
        completedFields["output_audio_codec_fourcc"] = .string(outputAudioCodec)
        completedFields["audio_passthrough_format_matches"] = .bool(
            passthroughFormatMatches
        )
        completedFields["audio_contract_preserved"] = .bool(audioPreserved)
        completedFields["alpha_channel_preserved"] = .bool(alphaChannelPreserved)
        completedFields["alpha_frame_probe_count"] = .int(alphaProbeTimeGroups.count)
        completedFields["alpha_frame_pass_count"] = .int(alphaFramePassCount)
        completedFields["alpha_sample_count"] = .int(alphaSampleCount)
        completedFields["alpha_sample_pass_count"] = .int(alphaSamplePassCount)
        completedFields["contains_alpha_channel"] = .bool(
            outputAlphaMetadata.containsAlphaChannel
        )
        completedFields["alpha_mode"] = .string(outputAlphaMetadata.mode)
        completedFields["premultiplied_alpha"] = .bool(
            outputAlphaMetadata.isPremultiplied
        )
        completedFields["cancellation_clean"] = .bool(cancellationClean)
        completedFields["export_mode"] = .string(configuration.encodedVideoMode.rawValue)
        completedFields["audio_mode"] = .string(configuration.encodedVideoAudioMode.rawValue)
        completedFields["expected_codec"] = .string(configuration.expectedCodec?.rawValue ?? "derived")
        completedFields["hardware_unavailable_expected"] = .bool(false)
        completedFields["thermal_state_end"] = .string(betaDeviceTestThermalState())
        completedFields.merge(memoryRecorder.fields()) { _, latest in latest }
        completedFields["status"] = .string(passed ? "ok" : "failed")
        logAutomation("beta_device_test_completed", fields: completedFields)
        proofLogger.log("beta_device_test_completed", fields: completedFields)
    }

    private func waitForBetaDeviceTestBurnedExport(
        outputURL: URL,
        timeout: TimeInterval,
        memoryRecorder: BetaDeviceTestMemoryPeakRecorder
    ) async -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        while ProcessInfo.processInfo.systemUptime < deadline {
            memoryRecorder.record()
            if !isSubtitleVideoExportInProgress,
               subtitleVideoExportTask == nil,
               (Self.betaDeviceTestFileSize(outputURL) ?? 0) > 0 {
                return true
            }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        return false
    }

    private func waitForBetaDeviceTestBurnedExportStart(timeout: TimeInterval) async -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        while ProcessInfo.processInfo.systemUptime < deadline {
            if isSubtitleVideoExportInProgress, subtitleVideoExportTask != nil {
                return true
            }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        return false
    }

    private func waitForBetaDeviceTestForcedHardwareFailure(
        outputURL: URL,
        timeout: TimeInterval
    ) async -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        while ProcessInfo.processInfo.systemUptime < deadline {
            if !isSubtitleVideoExportInProgress, subtitleVideoExportTask == nil {
                return !FileManager.default.fileExists(atPath: outputURL.path)
            }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        return false
    }

    private func betaDeviceTestRenderedDimensions(
        _ track: AVAssetTrack?
    ) async -> CGSize {
        guard let track else { return .zero }
        let naturalSize = (try? await track.load(.naturalSize)) ?? .zero
        let preferredTransform = (try? await track.load(.preferredTransform)) ?? .identity
        let transformed = CGRect(origin: .zero, size: naturalSize)
            .applying(preferredTransform)
            .standardized
        return CGSize(width: abs(transformed.width), height: abs(transformed.height))
    }

    private func betaDeviceTestCodecFourCC(_ track: AVAssetTrack?) async -> String? {
        guard let track,
              let descriptions = try? await track.load(.formatDescriptions),
              let description = descriptions.first else { return nil }
        return Self.betaDeviceTestFourCharacterCode(CMFormatDescriptionGetMediaSubType(description))
    }

    private func betaDeviceTestAudioFormatMatches(
        sourceURL: URL,
        outputURL: URL
    ) async -> Bool {
        let sourceAsset = AVURLAsset(url: sourceURL)
        let outputAsset = AVURLAsset(url: outputURL)
        guard let sourceTrack = try? await sourceAsset.loadTracks(withMediaType: .audio).first,
              let outputTrack = try? await outputAsset.loadTracks(withMediaType: .audio).first,
              let sourceDescription = try? await sourceTrack.load(.formatDescriptions).first,
              let outputDescription = try? await outputTrack.load(.formatDescriptions).first else {
            return false
        }
        return CMFormatDescriptionEqual(sourceDescription, otherFormatDescription: outputDescription)
    }

    private func betaDeviceTestAlphaMetadata(
        _ track: AVAssetTrack?
    ) async -> (containsAlphaChannel: Bool, isPremultiplied: Bool, mode: String) {
        guard let track,
              let descriptions = try? await track.load(.formatDescriptions),
              let description = descriptions.first else {
            return (false, false, "")
        }
        guard let rawExtensions = CMFormatDescriptionGetExtensions(description) else {
            return (false, false, "")
        }
        let extensions = rawExtensions as NSDictionary
        let containsAlphaChannel = extensions[
            kCMFormatDescriptionExtension_ContainsAlphaChannel
        ] as? Bool ?? false
        let mode = extensions[
            kCMFormatDescriptionExtension_AlphaChannelMode
        ] as? String
        let isPremultiplied = mode.map {
            $0 == (kCMFormatDescriptionAlphaChannelMode_PremultipliedAlpha as String)
        } ?? false
        return (
            containsAlphaChannel,
            isPremultiplied,
            mode ?? ""
        )
    }

    private func betaDeviceTestAlphaProbe(
        _ url: URL,
        at seconds: TimeInterval,
        cueStart: TimeInterval,
        cueEnd: TimeInterval
    ) async -> (
        passed: Bool,
        sampleCount: Int,
        passingSampleCount: Int,
        presentationTime: TimeInterval?
    ) {
        let asset = AVURLAsset(url: url)
        guard let tracks = try? await asset.loadTracks(withMediaType: .video),
              let track = tracks.first,
              let reader = try? AVAssetReader(asset: asset) else {
            return (false, 0, 0, nil)
        }
        let output = AVAssetReaderTrackOutput(
            track: track,
            outputSettings: [
                kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA)
            ]
        )
        guard reader.canAdd(output) else { return (false, 0, 0, nil) }
        reader.add(output)
        reader.timeRange = CMTimeRange(
            start: CMTime(seconds: max(0, seconds), preferredTimescale: 600),
            duration: CMTime(seconds: 1, preferredTimescale: 600)
        )
        guard reader.startReading() else { return (false, 0, 0, nil) }
        defer { reader.cancelReading() }

        let requiredSampleCount = 1
        var sampleCount = 0
        var passingSampleCount = 0
        var acceptedPresentationTime: TimeInterval?
        while sampleCount < requiredSampleCount,
              let sample = output.copyNextSampleBuffer() {
            let presentationTime = CMSampleBufferGetPresentationTimeStamp(sample).seconds
            if presentationTime.isFinite, presentationTime >= cueEnd {
                break
            }
            guard BetaDeviceTestAlphaCueSamplingPolicy.contains(
                presentationTime: presentationTime,
                cueStart: cueStart,
                cueEnd: cueEnd
            ) else {
                continue
            }
            sampleCount += 1
            acceptedPresentationTime = presentationTime
            guard let pixelBuffer = CMSampleBufferGetImageBuffer(sample) else {
                continue
            }
            if betaDeviceTestHasTransparentAndVisiblePixels(pixelBuffer) {
                passingSampleCount += 1
            }
        }
        let readerStatusIsUsable = reader.status == .reading
            || reader.status == .completed
        return (
            readerStatusIsUsable
                && reader.error == nil
                && sampleCount == requiredSampleCount
                && passingSampleCount == requiredSampleCount,
            sampleCount,
            passingSampleCount,
            acceptedPresentationTime
        )
    }

    private func betaDeviceTestHasTransparentAndVisiblePixels(
        _ pixelBuffer: CVPixelBuffer
    ) -> Bool {
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
        guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else { return false }
        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        let bytes = baseAddress.assumingMemoryBound(to: UInt8.self)
        var hasTransparentPixel = false
        var hasVisiblePixel = false
        for row in 0..<height {
            for column in 0..<width {
                let alpha = bytes[row * bytesPerRow + column * 4 + 3]
                hasTransparentPixel = hasTransparentPixel || alpha == 0
                hasVisiblePixel = hasVisiblePixel || alpha > 0
                if hasTransparentPixel && hasVisiblePixel { return true }
            }
        }
        return false
    }
}
#endif
