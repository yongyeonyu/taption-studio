import Foundation

#if DEBUG
import AVFoundation
import CoreGraphics
import UIKit

extension ContentViewModel {
    func performNLEPlaybackBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        let clampedStartDelaySeconds = min(max(0, configuration.startDelaySeconds), 10)
        if clampedStartDelaySeconds > 0 {
            try? await Task.sleep(nanoseconds: UInt64(clampedStartDelaySeconds * 1_000_000_000))
        }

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

        let originalEditorInterfaceSettings = editorInterfaceSettings
        if let forcedEnableMagnetSnapping = configuration.forcedEnableMagnetSnapping {
            editorInterfaceSettings = editorInterfaceSettings.updatingEnableMagnetSnapping(
                forcedEnableMagnetSnapping
            )
        }
        let originalTimelineZoomScale = timelineZoomScale
        if let textVisiblePlaybackZoomScale = configuration.textVisiblePlaybackZoomScale {
            timelineZoomScale = textVisiblePlaybackZoomScale
            let fields: [String: AutomationLogValue] = [
                "fixture": .string("nle_text_visible_playback"),
                "ui_timeline_zoom_scale": .double(timelineZoomScale),
                "original_timeline_zoom_scale": .double(originalTimelineZoomScale),
                "expected_c105_nonzero_text_measurement": .bool(true),
                "status": .string("applied")
            ]
            logAutomation("beta_device_test_text_visible_fixture_applied", fields: fields)
            proofLogger.log("beta_device_test_text_visible_fixture_applied", fields: fields)
        }
        defer {
            if configuration.forcedEnableMagnetSnapping != nil {
                editorInterfaceSettings = originalEditorInterfaceSettings
            }
            if configuration.textVisiblePlaybackZoomScale != nil {
                timelineZoomScale = originalTimelineZoomScale
            }
        }

        let preparedMedia = prepareBetaDeviceTestMedia(
            mediaURL: configuration.mediaURL,
            duration: configuration.duration,
            pairedSubtitleURL: configuration.pairedSubtitleURL
        )
        try? await Task.sleep(nanoseconds: 1_000_000_000)

        var requestedFields = betaDeviceTestFields(configuration: configuration)
        requestedFields.merge(betaDeviceTestPlayerFields()) { _, new in new }
        requestedFields.merge(
            betaDeviceTestNLEPlaybackProofFields(preparedMedia: preparedMedia)
        ) { _, new in new }
        requestedFields["subtitle_count"] = .int(preparedMedia.subtitleCount)
        requestedFields["playback_preview_ready"] = .bool(player != nil)
        logAutomation("media_codec_route_diagnostic", fields: requestedFields)
        logAutomation("beta_device_test_media_ready", fields: requestedFields)
        proofLogger.log("beta_device_test_media_ready", fields: requestedFields)

        guard player?.currentItem?.status != .failed else {
            let fields = betaDeviceTestFailureFields(
                stage: "player_item_failed",
                error: player?.currentItem?.error?.localizedDescription ?? "unknown",
                configuration: configuration
            )
            logAutomation("beta_device_test_failed", fields: fields)
            proofLogger.log("beta_device_test_failed", fields: fields)
            return
        }

        seek(toFrame: 0, exact: true, clearsSelection: false)
        try? await Task.sleep(nanoseconds: 750_000_000)
        logAutomation("beta_device_test_player_ready", fields: betaDeviceTestPlayerFields())
        proofLogger.log("beta_device_test_player_ready", fields: betaDeviceTestPlayerFields())
        await captureBetaDeviceTestVisualSnapshot(
            label: "playback_ready",
            configuration: configuration,
            proofLogger: proofLogger,
            skipsWhenEditorNotFrontSurface: true
        )

        // This fixture opens the editor in normal mode. Match the normal
        // playback control so selection publishing is measured on its real route.
        togglePlayback(preservingSelectionForEditing: false)
        var startedFields = betaDeviceTestFields(configuration: configuration)
        startedFields.merge(betaDeviceTestPlayerFields()) { _, new in new }
        startedFields.merge(
            betaDeviceTestNLEPlaybackProofFields(preparedMedia: preparedMedia)
        ) { _, new in new }
        startedFields["playback_active_after_start"] = .bool(isPlaying)
        startedFields["current_frame"] = .int(videoState.currentFrame)
        startedFields["status"] = .string(isPlaying ? "ok" : "not_playing")
        logAutomation("beta_device_test_playback_started", fields: startedFields)
        proofLogger.log("beta_device_test_playback_started", fields: startedFields)

        // Upper bound guards against a runaway device run while allowing the
        // sustained 60s+ playback samples the perf-spine comparison needs (was
        // capped at 30s, which the render-spine long-sample proof outgrew).
        let clampedPlaybackSeconds = min(max(1, configuration.playbackSeconds), 300)
        try? await Task.sleep(nanoseconds: UInt64(clampedPlaybackSeconds * 1_000_000_000))
        if isPlaying {
            togglePlayback(preservingSelectionForEditing: false)
        }
        try? await Task.sleep(nanoseconds: 250_000_000)
        logPlaybackSwiftUIPublishBudgetSample()
        await captureBetaDeviceTestVisualSnapshot(
            label: "playback_completed",
            configuration: configuration,
            proofLogger: proofLogger,
            skipsWhenEditorNotFrontSurface: true
        )

        var completedFields = betaDeviceTestFields(configuration: configuration)
        completedFields.merge(betaDeviceTestPlayerFields()) { _, new in new }
        completedFields.merge(
            betaDeviceTestNLEPlaybackProofFields(preparedMedia: preparedMedia)
        ) { _, new in new }
        completedFields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        completedFields["requested_playback_sec"] = .double(clampedPlaybackSeconds)
        completedFields["current_frame"] = .int(videoState.currentFrame)
        completedFields["subtitle_count"] = .int(preparedMedia.subtitleCount)
        completedFields["is_playing"] = .bool(isPlaying)
        let anomalies = betaDeviceTestTimelineAnomalies()
        completedFields["anomaly_count"] = .int(anomalies.count)
        completedFields["anomalies"] = .string(anomalies.joined(separator: ","))
        completedFields["status"] = .string(anomalies.isEmpty ? "ok" : "failed")
        logAutomation("beta_device_test_completed", fields: completedFields)
        proofLogger.log("beta_device_test_completed", fields: completedFields)
    }
}
#endif
