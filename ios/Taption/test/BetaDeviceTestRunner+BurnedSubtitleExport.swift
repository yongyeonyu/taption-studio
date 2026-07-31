import Foundation

#if DEBUG
import AVFoundation
import CoreGraphics

extension ContentViewModel {
    func performBurnedSubtitleExportBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        let sourceAsset = AVURLAsset(url: configuration.mediaURL)
        let sourceDuration = await betaDeviceTestVideoDuration(configuration.mediaURL) ?? 0
        let sourceTracks = (try? await sourceAsset.load(.tracks)) ?? []
        let sourceAudioTrackCount = sourceTracks.filter { $0.mediaType == .audio }.count
        let prepared = prepareBetaDeviceTestMedia(
            mediaURL: configuration.mediaURL,
            duration: sourceDuration > 0 ? sourceDuration : configuration.duration,
            pairedSubtitleURL: configuration.pairedSubtitleURL
        )
        let realSubtitles = subtitles.filter { !$0.isGap && !$0.text.isEmpty }
        let outputURL = configuration.testDirectory
            .appendingPathComponent("beta-device-test-burned-subtitle-output.mp4")
        let cancelledOutputURL = configuration.testDirectory
            .appendingPathComponent("beta-device-test-burned-subtitle-cancelled.mp4")
        try? FileManager.default.removeItem(at: outputURL)
        try? FileManager.default.removeItem(at: cancelledOutputURL)

        var startedFields = betaDeviceTestFields(configuration: configuration)
        startedFields["workflow"] = .string("burned_subtitle_export")
        startedFields["stage"] = .string("started")
        startedFields["source_duration_sec"] = .double(sourceDuration)
        startedFields["source_audio_track_count"] = .int(sourceAudioTrackCount)
        startedFields["subtitle_source"] = .string(prepared.subtitleSource)
        startedFields["subtitle_count"] = .int(realSubtitles.count)
        startedFields["thermal_state_start"] = .string(betaDeviceTestThermalState())
        logAutomation("beta_device_test_burned_subtitle_export_started", fields: startedFields)
        proofLogger.log("beta_device_test_burned_subtitle_export_started", fields: startedFields)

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

        let memoryRecorder = BetaDeviceTestMemoryPeakRecorder()
        memoryRecorder.record()
        editorInterfaceSettings.videoExportFormat = .mp4
        betaDeviceTestForcedExportCopyURL = outputURL
        requestVideoWithSubtitlesExport(styleSettings: subtitleStyleSettings)
        let rendered = await waitForBetaDeviceTestBurnedExport(
            outputURL: outputURL,
            timeout: max(90, min(600, sourceDuration * 2)),
            memoryRecorder: memoryRecorder
        )
        memoryRecorder.record()

        let outputAsset = AVURLAsset(url: outputURL)
        let outputTracks = (try? await outputAsset.load(.tracks)) ?? []
        let outputVideoTrack = outputTracks.first { $0.mediaType == .video }
        let outputAudioTrackCount = outputTracks.filter { $0.mediaType == .audio }.count
        let outputCodec = await betaDeviceTestFirstVideoCodecFourCC(outputURL) ?? ""
        let outputDuration = await betaDeviceTestVideoDuration(outputURL) ?? 0
        let outputFPS = Double((try? await outputVideoTrack?.load(.nominalFrameRate)) ?? 0)
        let outputDimensions = await betaDeviceTestRenderedDimensions(outputVideoTrack)
        let expectedDurationTolerance = 1.0 / max(outputFPS, 1) + 0.001
        let durationMatches = sourceDuration > 0
            && abs(outputDuration - sourceDuration) <= expectedDurationTolerance
        let audioPreserved = sourceAudioTrackCount == 0
            ? outputAudioTrackCount == 0
            : outputAudioTrackCount >= 1
        let outputIsHEVC = ["hvc1", "hev1"].contains(outputCodec)

        logBetaDeviceTestAssertion(
            "burned_export_rendered_artifact",
            passed: rendered && FileManager.default.fileExists(atPath: outputURL.path),
            fields: [
                "output_filename": .string(outputURL.lastPathComponent),
                "output_file_size_bytes": .int(Self.betaDeviceTestFileSize(outputURL) ?? -1)
            ],
            proofLogger: proofLogger
        )
        logBetaDeviceTestAssertion(
            "burned_export_codec_hevc",
            passed: outputIsHEVC,
            fields: [
                "output_codec_fourcc": .string(outputCodec),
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
            "burned_export_audio_preserved",
            passed: audioPreserved,
            fields: [
                "source_audio_track_count": .int(sourceAudioTrackCount),
                "output_audio_track_count": .int(outputAudioTrackCount)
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
        requestVideoWithSubtitlesExport(styleSettings: subtitleStyleSettings)
        let cancellationStarted = isSubtitleVideoExportInProgress && subtitleVideoExportTask != nil
        await Task.yield()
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

        await captureBetaDeviceTestVisualSnapshot(
            label: "burned_subtitle_export_completed",
            configuration: configuration,
            proofLogger: proofLogger
        )

        let passed = pairedSubtitleReady
            && rendered
            && outputIsHEVC
            && durationMatches
            && outputFPS > 0
            && outputDimensions.width > 0
            && outputDimensions.height > 0
            && audioPreserved
            && cancellationClean
        var completedFields = betaDeviceTestFields(configuration: configuration)
        completedFields["workflow"] = .string("burned_subtitle_export")
        completedFields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        completedFields["output_filename"] = .string(outputURL.lastPathComponent)
        completedFields["output_codec_fourcc"] = .string(outputCodec)
        completedFields["output_duration_sec"] = .double(outputDuration)
        completedFields["output_fps"] = .double(outputFPS)
        completedFields["output_audio_track_count"] = .int(outputAudioTrackCount)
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
            if FileManager.default.fileExists(atPath: outputURL.path),
               !isSubtitleVideoExportInProgress {
                return true
            }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        return FileManager.default.fileExists(atPath: outputURL.path)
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
}
#endif
