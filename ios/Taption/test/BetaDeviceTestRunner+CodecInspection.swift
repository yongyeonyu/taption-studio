import Foundation

#if DEBUG
extension ContentViewModel {
    func performCodecInspectionBetaDeviceTest(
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
            let inspection = try await MediaCompatibilityInspector.inspect(
                url: configuration.mediaURL
            )
            let codecMatches = configuration.expectedCodec.map {
                $0 == inspection.codec
            } ?? (inspection.codec != .unknown)
            let geometryIsUsable = inspection.width > 0
                && inspection.height > 0
                && inspection.framesPerSecond > 0
                && inspection.durationSeconds > 0
            let audioIsUsable = inspection.hasAudio
                && (inspection.audioChannels ?? 0) > 0
                && (inspection.audioSampleRate ?? 0) > 0

            let commonFields: [String: AutomationLogValue] = [
                "expected_codec": .string(configuration.expectedCodec?.rawValue ?? "any_known"),
                "detected_codec": .string(inspection.codec.rawValue),
                "codec_fourcc": .string(inspection.codecFourCC),
                "width": .int(inspection.width),
                "height": .int(inspection.height),
                "fps": .double(inspection.framesPerSecond),
                "duration_sec": .double(inspection.durationSeconds),
                "has_audio": .bool(inspection.hasAudio),
                "audio_channels": .int(inspection.audioChannels ?? 0),
                "audio_sample_rate": .int(inspection.audioSampleRate ?? 0)
            ]
            logBetaDeviceTestAssertion(
                "codec_inspection_matches_expected_codec",
                passed: codecMatches,
                fields: commonFields,
                proofLogger: proofLogger
            )
            logBetaDeviceTestAssertion(
                "codec_inspection_video_metadata_usable",
                passed: geometryIsUsable,
                fields: commonFields,
                proofLogger: proofLogger
            )
            logBetaDeviceTestAssertion(
                "codec_inspection_audio_metadata_usable",
                passed: audioIsUsable,
                fields: commonFields,
                proofLogger: proofLogger
            )

            var fields = betaDeviceTestFields(configuration: configuration)
            fields.merge(commonFields) { _, new in new }
            fields["workflow"] = .string("codec_inspection")
            fields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - started)
            fields["status"] = .string(
                codecMatches && geometryIsUsable && audioIsUsable ? "ok" : "failed"
            )
            logAutomation("beta_device_test_completed", fields: fields)
            proofLogger.log("beta_device_test_completed", fields: fields)
        } catch {
            var fields = betaDeviceTestFailureFields(
                stage: "codec_inspection",
                error: error.localizedDescription,
                configuration: configuration
            )
            fields["workflow"] = .string("codec_inspection")
            logAutomation("beta_device_test_failed", fields: fields)
            proofLogger.log("beta_device_test_failed", fields: fields)
        }
    }
}
#endif
