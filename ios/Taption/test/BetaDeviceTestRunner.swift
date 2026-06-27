import Foundation

#if DEBUG
import AVFoundation
import CoreGraphics

private enum BetaDeviceTestPlan: String {
    case nlePlayback = "nle_playback"
}

private struct BetaDeviceTestConfiguration {
    let plan: BetaDeviceTestPlan
    let mediaURL: URL
    let proofLogURL: URL
    let duration: TimeInterval
    let playbackSeconds: TimeInterval
    let startDelaySeconds: TimeInterval

    nonisolated static func make(
        environment: [String: String],
        fileManager: FileManager = .default
    ) -> BetaDeviceTestConfiguration {
        let planValue = Self.string(
            "TAPTION_BETA_DEVICE_TEST_PLAN",
            in: environment,
            defaultValue: environment["TAPTION_DEVICE_TEST_PLAN"] ?? "nle_playback"
        )
        let plan = BetaDeviceTestPlan(rawValue: planValue) ?? .nlePlayback
        let mediaFilename = Self.string(
            "TAPTION_BETA_DEVICE_TEST_MEDIA_FILENAME",
            in: environment,
            defaultValue: environment["TAPTION_NLE_PLAYBACK_DEVICE_PROOF_MEDIA_FILENAME"]
                ?? "taption-heydealer-first180s.mp4"
        )
        let logFilename = Self.string(
            "TAPTION_BETA_DEVICE_TEST_LOG_FILENAME",
            in: environment,
            defaultValue: environment["TAPTION_NLE_PLAYBACK_DEVICE_PROOF_LOG_FILENAME"]
                ?? "beta-device-test.jsonl"
        )
        let duration = Self.double(
            "TAPTION_BETA_DEVICE_TEST_DURATION",
            in: environment,
            defaultValue: Self.double(
                "TAPTION_NLE_PLAYBACK_DEVICE_PROOF_DURATION",
                in: environment,
                defaultValue: 180
            )
        )
        let playbackSeconds = Self.double(
            "TAPTION_BETA_DEVICE_TEST_PLAY_SECONDS",
            in: environment,
            defaultValue: Self.double(
                "TAPTION_NLE_PLAYBACK_DEVICE_PROOF_PLAY_SECONDS",
                in: environment,
                defaultValue: 16
            )
        )
        let startDelaySeconds = Self.double(
            "TAPTION_BETA_DEVICE_TEST_START_DELAY",
            in: environment,
            defaultValue: Self.double(
                "TAPTION_NLE_PLAYBACK_DEVICE_PROOF_START_DELAY",
                in: environment,
                defaultValue: 4
            )
        )
        let testDirectory = Self.testDirectory(fileManager: fileManager)
        let mediaURL: URL
        if let path = environment["TAPTION_BETA_DEVICE_TEST_MEDIA_PATH"],
           !path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            mediaURL = URL(fileURLWithPath: path)
        } else if let path = environment["TAPTION_NLE_PLAYBACK_DEVICE_PROOF_MEDIA_PATH"],
                  !path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            mediaURL = URL(fileURLWithPath: path)
        } else {
            mediaURL = testDirectory.appendingPathComponent(mediaFilename, isDirectory: false)
        }
        return BetaDeviceTestConfiguration(
            plan: plan,
            mediaURL: mediaURL,
            proofLogURL: testDirectory.appendingPathComponent(logFilename, isDirectory: false),
            duration: duration,
            playbackSeconds: playbackSeconds,
            startDelaySeconds: startDelaySeconds
        )
    }

    private nonisolated static func testDirectory(fileManager: FileManager) -> URL {
        let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return documents.appendingPathComponent("test", isDirectory: true)
    }

    private nonisolated static func string(
        _ key: String,
        in environment: [String: String],
        defaultValue: String
    ) -> String {
        guard let value = environment[key]?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else {
            return defaultValue
        }
        return value
    }

    private nonisolated static func double(
        _ key: String,
        in environment: [String: String],
        defaultValue: Double
    ) -> Double {
        guard let value = environment[key],
              let parsed = Double(value),
              parsed.isFinite,
              parsed >= 0 else {
            return defaultValue
        }
        return parsed
    }
}

private final class BetaDeviceTestFileEventLogger: @unchecked Sendable {
    let outputURL: URL

    private let clock: @Sendable () -> Date
    private let lock = NSLock()
    private let encoder = JSONEncoder()

    init(outputURL: URL, clock: @escaping @Sendable () -> Date = Date.init) {
        self.outputURL = outputURL
        self.clock = clock
        encoder.outputFormatting = [.sortedKeys]
    }

    func reset() throws {
        lock.lock()
        defer { lock.unlock() }
        try FileManager.default.createDirectory(
            at: outputURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data().write(to: outputURL, options: .atomic)
    }

    func log(_ event: String, fields: [String: AutomationLogValue] = [:]) {
        lock.lock()
        defer { lock.unlock() }

        do {
            try FileManager.default.createDirectory(
                at: outputURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let record = AutomationLogRecord(
                event: event,
                timestamp: AutomationLogger.timestampString(from: clock()),
                fields: fields
            )
            var data = try encoder.encode(record)
            data.append(0x0A)

            if FileManager.default.fileExists(atPath: outputURL.path) {
                let handle = try FileHandle(forWritingTo: outputURL)
                try handle.seekToEnd()
                try handle.write(contentsOf: data)
                try handle.close()
            } else {
                try data.write(to: outputURL, options: .atomic)
            }
        } catch {
            print("Beta device test logger failed: \(error.localizedDescription)")
        }
    }
}

extension ContentViewModel {
    private static var didStartBetaDeviceTest = false

    nonisolated static func isBetaDeviceTestRequested(environment: [String: String]) -> Bool {
        betaDeviceTestFlag("TAPTION_BETA_DEVICE_TEST", in: environment)
            || betaDeviceTestFlag("TAPTION_DEVICE_TEST", in: environment)
            || betaDeviceTestFlag("TAPTION_NLE_PLAYBACK_DEVICE_PROOF", in: environment)
    }

    func runBetaDeviceTestIfRequested(environment: [String: String]) {
        guard Self.isBetaDeviceTestRequested(environment: environment) else { return }
        guard appEnvironment.channel == .internalBuild else {
            logAutomation(
                "beta_device_test_rejected",
                fields: [
                    "reason": .string("not_internal_channel"),
                    "app_channel": .string(appEnvironment.channel.rawValue),
                    "status": .string("rejected")
                ]
            )
            return
        }
        guard !Self.didStartBetaDeviceTest else {
            logAutomation(
                "beta_device_test_ignored",
                fields: ["reason": .string("already_started")]
            )
            return
        }
        Self.didStartBetaDeviceTest = true

        let configuration = BetaDeviceTestConfiguration.make(environment: environment)
        let proofLogger = BetaDeviceTestFileEventLogger(outputURL: configuration.proofLogURL)
        do {
            try proofLogger.reset()
        } catch {
            logAutomation(
                "beta_device_test_failed",
                fields: [
                    "stage": .string("proof_log_reset"),
                    "error": .string(error.localizedDescription),
                    "status": .string("failed")
                ]
            )
            return
        }

        Task { [weak self] in
            await self?.performBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        }
    }

    private func performBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let fields = betaDeviceTestFields(configuration: configuration)
        logAutomation("beta_device_test_requested", fields: fields)
        proofLogger.log("beta_device_test_requested", fields: fields)

        switch configuration.plan {
        case .nlePlayback:
            await performNLEPlaybackBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        }
    }

    private func performNLEPlaybackBetaDeviceTest(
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

        prepareBetaDeviceTestMedia(mediaURL: configuration.mediaURL, duration: configuration.duration)
        try? await Task.sleep(nanoseconds: 1_000_000_000)

        var requestedFields = betaDeviceTestFields(configuration: configuration)
        requestedFields.merge(betaDeviceTestPlayerFields()) { _, new in new }
        requestedFields["subtitle_count"] = .int(subtitles.count)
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

        togglePlayback(preservingSelectionForEditing: true)
        var startedFields = betaDeviceTestPlayerFields()
        startedFields["playback_active_after_start"] = .bool(isPlaying)
        startedFields["current_frame"] = .int(videoState.currentFrame)
        startedFields["status"] = .string(isPlaying ? "ok" : "not_playing")
        logAutomation("beta_device_test_playback_started", fields: startedFields)
        proofLogger.log("beta_device_test_playback_started", fields: startedFields)

        let clampedPlaybackSeconds = min(max(1, configuration.playbackSeconds), 30)
        try? await Task.sleep(nanoseconds: UInt64(clampedPlaybackSeconds * 1_000_000_000))
        if isPlaying {
            togglePlayback(preservingSelectionForEditing: true)
        }
        try? await Task.sleep(nanoseconds: 250_000_000)
        logPlaybackSwiftUIPublishBudgetSample()

        var completedFields = betaDeviceTestFields(configuration: configuration)
        completedFields.merge(betaDeviceTestPlayerFields()) { _, new in new }
        completedFields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        completedFields["requested_playback_sec"] = .double(clampedPlaybackSeconds)
        completedFields["current_frame"] = .int(videoState.currentFrame)
        completedFields["subtitle_count"] = .int(subtitles.count)
        completedFields["is_playing"] = .bool(isPlaying)
        completedFields["status"] = .string("ok")
        logAutomation("beta_device_test_completed", fields: completedFields)
        proofLogger.log("beta_device_test_completed", fields: completedFields)
    }

    private func prepareBetaDeviceTestMedia(mediaURL: URL, duration: TimeInterval) {
        selectedVideoURL = mediaURL
        selectedPhotoLibraryVideoIdentifier = nil
        let fps: Double = 30
        player = playbackController.preparePlayer(
            for: mediaURL,
            disablePlayer: false,
            sourceFPS: fps,
            onTimeUpdate: { [weak self] currentTime, _ in
                Task { @MainActor in
                    guard let self else { return }
                    self.syncPlaybackState(currentTime: currentTime)
                    self.setPlaybackActive(self.playbackController.isPlaying)
                }
            },
            onPlaybackDiagnostic: { [weak self] event in
                Task { @MainActor in
                    self?.logPlaybackDiagnosticEvent(event)
                }
            },
            onPlaybackEnded: { [weak self] in
                Task { @MainActor in
                    guard let self else { return }
                    self.setPlaybackActive(false)
                    self.syncPlaybackState(currentTime: self.videoState.duration)
                }
            }
        )
        videoState = VideoPresentationState(
            currentTime: 0,
            duration: duration,
            currentFrame: 0,
            totalFrames: max(1, Int((duration * fps).rounded())),
            fps: fps,
            resolution: CGSize(width: 640, height: 360),
            sourceName: mediaURL.lastPathComponent
        )
        silentVideoState = videoState
        subtitles = Self.betaDeviceTestSubtitles(duration: duration)
        selectedSubtitleID = subtitles.first?.id
    }

    private func betaDeviceTestFields(
        configuration: BetaDeviceTestConfiguration
    ) -> [String: AutomationLogValue] {
        var fields = Self.appendingCodecRouteAutomationFields(
            to: [
                "test_plan": .string(configuration.plan.rawValue),
                "media_filename": .string(configuration.mediaURL.lastPathComponent),
                "media_file_exists": .bool(FileManager.default.fileExists(atPath: configuration.mediaURL.path)),
                "media_file_size_bytes": .int(Self.betaDeviceTestFileSize(configuration.mediaURL) ?? -1),
                "proof_log_filename": .string(configuration.proofLogURL.lastPathComponent),
                "duration_sec": .double(configuration.duration),
                "playback_seconds": .double(configuration.playbackSeconds),
                "start_delay_sec": .double(configuration.startDelaySeconds),
                "status": .string("started")
            ],
            sourceCodecLabel: "h264",
            outputContainer: .mp4
        )
        fields["proof_kind"] = .string("beta_device_test")
        return fields
    }

    private func betaDeviceTestFailureFields(
        stage: String,
        error: String,
        configuration: BetaDeviceTestConfiguration
    ) -> [String: AutomationLogValue] {
        var fields = betaDeviceTestFields(configuration: configuration)
        fields["stage"] = .string(stage)
        fields["error"] = .string(error)
        fields["status"] = .string("failed")
        return fields
    }

    private func betaDeviceTestPlayerFields() -> [String: AutomationLogValue] {
        guard let player else {
            return [
                "player_ready": .bool(false),
                "player_rate": .double(0),
                "time_control_status": .string("none"),
                "item_status": .string("none")
            ]
        }
        let item = player.currentItem
        var fields: [String: AutomationLogValue] = [
            "player_ready": .bool(true),
            "player_rate": .double(Double(player.rate)),
            "time_control_status": .string(Self.betaDeviceTestTimeControlStatus(player.timeControlStatus)),
            "reason_for_waiting": .string(player.reasonForWaitingToPlay?.rawValue ?? "none"),
            "item_status": .string(Self.betaDeviceTestItemStatus(item?.status)),
            "item_buffer_empty": .bool(item?.isPlaybackBufferEmpty ?? false),
            "item_likely_to_keep_up": .bool(item?.isPlaybackLikelyToKeepUp ?? false),
            "item_buffer_full": .bool(item?.isPlaybackBufferFull ?? false)
        ]
        if let seconds = item?.duration.seconds, seconds.isFinite {
            fields["item_duration_sec"] = .double(seconds)
        }
        if let error = item?.error {
            fields["item_error"] = .string(error.localizedDescription)
        }
        return fields
    }

    private nonisolated static func betaDeviceTestSubtitles(duration: TimeInterval) -> [SubtitleSegment] {
        let rowCount = 24
        let stride = max(1.5, min(7.0, duration / Double(rowCount)))
        let rows = (0..<rowCount).map { index -> SubtitleSegment in
            let start = min(duration - 0.4, Double(index) * stride + 0.25)
            let end = min(duration, start + min(3.0, stride * 0.65))
            return SubtitleSegment(
                index: index + 1,
                start: max(0, start),
                end: max(start + 0.2, end),
                text: "Beta device test row \(index + 1)",
                source: "Beta Device Test"
            )
        }
        return SubtitleTimelineRows.renumber(rows)
    }

    private nonisolated static func betaDeviceTestFileSize(_ url: URL) -> Int? {
        guard let values = try? url.resourceValues(forKeys: [.fileSizeKey]) else {
            return nil
        }
        return values.fileSize
    }

    private nonisolated static func betaDeviceTestItemStatus(_ status: AVPlayerItem.Status?) -> String {
        switch status {
        case .readyToPlay?:
            return "ready_to_play"
        case .failed?:
            return "failed"
        case .unknown?:
            return "unknown"
        case nil:
            return "none"
        @unknown default:
            return "unknown"
        }
    }

    private nonisolated static func betaDeviceTestTimeControlStatus(_ status: AVPlayer.TimeControlStatus) -> String {
        switch status {
        case .paused:
            return "paused"
        case .waitingToPlayAtSpecifiedRate:
            return "waiting"
        case .playing:
            return "playing"
        @unknown default:
            return "unknown"
        }
    }

    private nonisolated static func betaDeviceTestFlag(
        _ key: String,
        in environment: [String: String],
        defaultValue: Bool = false
    ) -> Bool {
        guard let value = environment[key] else { return defaultValue }
        switch value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "1", "true", "yes", "y", "on":
            return true
        case "0", "false", "no", "n", "off":
            return false
        default:
            return defaultValue
        }
    }
}
#else
extension ContentViewModel {
    nonisolated static func isBetaDeviceTestRequested(environment: [String: String]) -> Bool {
        false
    }

    func runBetaDeviceTestIfRequested(environment: [String: String]) {}
}
#endif
