import Foundation

extension Notification.Name {
    static let betaDeviceTestBackgroundTranslationRequested = Notification.Name(
        "BetaDeviceTestBackgroundTranslationRequested"
    )
}

#if DEBUG
extension ContentViewModel {
    func performTranslationBackgroundBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let startedAt = ProcessInfo.processInfo.systemUptime
        var fields = betaDeviceTestFields(configuration: configuration)
        fields["workflow"] = .string("translation_background")
        fields["source_language"] = .string("ko")
        fields["target_language"] = .string("en")
        fields["status"] = .string("started")
        logAutomation("beta_device_test_translation_background_started", fields: fields)
        proofLogger.log("beta_device_test_translation_background_started", fields: fields)

        clearBetaDeviceTestBlockingSurfaces(proofLogger: proofLogger)
        let mediaMetadata = await betaDeviceTestMediaMetadata(for: configuration)
        let prepared = prepareBetaDeviceTestMedia(
            mediaURL: configuration.mediaURL,
            duration: mediaMetadata.duration,
            pairedSubtitleURL: configuration.pairedSubtitleURL,
            preparesNLETimeline: true,
            sourceFPS: mediaMetadata.sourceFPS
        )
        try? await Task.sleep(nanoseconds: 1_200_000_000)

        betaDeviceTestAccessibilityStatus = "translation_background_prepared"
        NotificationCenter.default.post(
            name: .betaDeviceTestBackgroundTranslationRequested,
            object: nil
        )

        let deadline = ProcessInfo.processInfo.systemUptime + 360
        while !betaDeviceTestAccessibilityStatus.hasPrefix(
            "translation_background_completed"
        ), !betaDeviceTestAccessibilityStatus.hasPrefix(
            "translation_background_failed"
        ), ProcessInfo.processInfo.systemUptime < deadline {
            try? await Task.sleep(nanoseconds: 250_000_000)
        }

        let completed = betaDeviceTestAccessibilityStatus
            == "translation_background_completed"
        var completedFields = betaDeviceTestFields(configuration: configuration)
        completedFields["workflow"] = .string("translation_background")
        completedFields["source_language"] = .string("ko")
        completedFields["target_language"] = .string("en")
        completedFields["paired_subtitle_used"] = .bool(prepared.usedPairedSubtitle)
        completedFields["translation_track_count"] = .int(
            subtitleTranslationState.tracks.count
        )
        completedFields["translation_source_language_tags"] = .string(
            Set(subtitleTranslationState.tracks.map(\.sourceLanguage.languageTag))
                .sorted()
                .joined(separator: ",")
        )
        completedFields["translation_target_language_tags"] = .string(
            Set(subtitleTranslationState.tracks.map(\.targetLanguageTag))
                .sorted()
                .joined(separator: ",")
        )
        completedFields["translation_tracks_complete"] = .bool(
            !subtitleTranslationState.tracks.isEmpty
                && subtitleTranslationState.tracks.allSatisfy(\.isComplete)
        )
        completedFields["elapsed_sec"] = .double(
            ProcessInfo.processInfo.systemUptime - startedAt
        )
        completedFields["status"] = .string(completed ? "ok" : "failed")
        logAutomation("beta_device_test_translation_background_completed", fields: completedFields)
        proofLogger.log("beta_device_test_translation_background_completed", fields: completedFields)
        logAutomation("beta_device_test_completed", fields: completedFields)
        proofLogger.log("beta_device_test_completed", fields: completedFields)
    }
}
#endif
