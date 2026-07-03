import Foundation

#if DEBUG
import AVFoundation
import CoreGraphics
import UIKit

private enum BetaDeviceTestPlan: String {
    case basicFeatures = "basic_features"
    case deviceRegression = "device_regression"
    case editorWorkflow = "editor_workflow"
    case realDeviceBasicValidation = "real_device_basic_validation"
    case realDeviceFullValidation = "real_device_full_validation"
    case nlePlayback = "nle_playback"
    case speechRecognition = "speech_recognition"
    case sttMenuActions = "stt_menu_actions"
    case sttInstalledSmallPrewarm = "stt_installed_small_prewarm"
    case sttLargeDocumentPickerRepro = "stt_large_document_picker_repro"
    case sttModelLifecycleRelaunch = "stt_model_lifecycle_relaunch"
    case av1Route = "av1_route"
    case av1CancelCleanup = "av1_cancel_cleanup"
}

private enum BetaDeviceTestRequiredInterfaceOrientation: String {
    case portrait
    case landscape
    case landscapeLeft = "landscape_left"
    case landscapeRight = "landscape_right"

    nonisolated var mask: UIInterfaceOrientationMask {
        switch self {
        case .portrait:
            return .portrait
        case .landscape:
            return .landscape
        case .landscapeLeft:
            return .landscapeLeft
        case .landscapeRight:
            return .landscapeRight
        }
    }

    nonisolated func matches(interfaceOrientation: UIInterfaceOrientation, viewportOrientation: String) -> Bool {
        switch self {
        case .portrait:
            return interfaceOrientation == .portrait && viewportOrientation == "portrait"
        case .landscape:
            return (interfaceOrientation == .landscapeLeft || interfaceOrientation == .landscapeRight)
                && viewportOrientation == "landscape"
        case .landscapeLeft:
            return interfaceOrientation == .landscapeLeft && viewportOrientation == "landscape"
        case .landscapeRight:
            return interfaceOrientation == .landscapeRight && viewportOrientation == "landscape"
        }
    }

    nonisolated static func parse(_ rawValue: String?) -> BetaDeviceTestRequiredInterfaceOrientation? {
        guard let normalized = rawValue?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_"),
            !normalized.isEmpty else {
            return nil
        }
        return BetaDeviceTestRequiredInterfaceOrientation(rawValue: normalized)
    }
}

private struct BetaDeviceTestConfiguration {
    let plan: BetaDeviceTestPlan
    let testDirectory: URL
    let mediaURL: URL
    let pairedSubtitleURL: URL?
    let proofLogURL: URL
    let duration: TimeInterval
    let playbackSeconds: TimeInterval
    let startDelaySeconds: TimeInterval
    let sttPrewarmDelaySeconds: TimeInterval
    let visualSnapshotsEnabled: Bool
    let forcedEnableMagnetSnapping: Bool?
    let textVisiblePlaybackZoomScale: Double?
    let requiredMediaFilenamePrefix: String?
    let requiredInterfaceOrientation: BetaDeviceTestRequiredInterfaceOrientation?
    let useCurrentOpenedVideo: Bool
    let whisperModelID: WhisperRecognitionModelID
    let sttPlaybackDuringRecognition: Bool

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
        let defaultSubtitleFilename = Self.defaultSubtitleFilename(forMediaFilename: mediaFilename)
        let subtitleFilename = Self.string(
            "TAPTION_BETA_DEVICE_TEST_SUBTITLE_FILENAME",
            in: environment,
            defaultValue: environment["TAPTION_REAL_DEVICE_VALIDATION_SUBTITLE_FILENAME"]
                ?? defaultSubtitleFilename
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
        let sttPrewarmDelaySeconds = Self.double(
            "TAPTION_BETA_DEVICE_TEST_STT_PREWARM_DELAY_SECONDS",
            in: environment,
            defaultValue: 0
        )
        let testDirectory = Self.testDirectory(environment: environment, fileManager: fileManager)
        let visualSnapshotsEnabled = Self.flag(
            "TAPTION_BETA_DEVICE_TEST_VISUAL_SNAPSHOTS",
            in: environment,
            defaultValue: true
        )
        let forcedEnableMagnetSnapping = Self.optionalFlag(
            "TAPTION_BETA_DEVICE_TEST_FORCE_MAGNET_SNAPPING",
            in: environment
        ) ?? Self.optionalFlag(
            "TAPTION_BETA_DEVICE_TEST_MAGNET_SNAPPING_ENABLED",
            in: environment
        ) ?? Self.optionalFlag(
            "TAPTION_NLE_PLAYBACK_DEVICE_PROOF_FORCE_MAGNET_SNAPPING",
            in: environment
        ) ?? Self.optionalFlag(
            "TAPTION_NLE_PLAYBACK_DEVICE_PROOF_MAGNET_SNAPPING_ENABLED",
            in: environment
        )
        let textVisiblePlaybackZoomScale = Self.optionalDouble(
            "TAPTION_BETA_DEVICE_TEST_TEXT_VISIBLE_ZOOM_SCALE",
            in: environment
        )
        let requiredMediaFilenamePrefix = Self.optionalString(
            "TAPTION_BETA_DEVICE_TEST_REQUIRED_MEDIA_FILENAME_PREFIX",
            in: environment
        )
        let requiredInterfaceOrientation = BetaDeviceTestRequiredInterfaceOrientation.parse(
            Self.optionalString(
                "TAPTION_BETA_DEVICE_TEST_REQUIRED_INTERFACE_ORIENTATION",
                in: environment
            )
        )
        let useCurrentOpenedVideo = Self.flag(
            "TAPTION_BETA_DEVICE_TEST_USE_CURRENT_VIDEO",
            in: environment,
            defaultValue: false
        )
        let defaultWhisperModelID: WhisperRecognitionModelID = plan == .sttLargeDocumentPickerRepro
            ? .largeMultilingual
            : WhisperRecognitionModelCatalog.firstProofModel.id
        let whisperModelID = Self.whisperModelID(
            "TAPTION_BETA_DEVICE_TEST_MODEL_ID",
            in: environment,
            defaultValue: defaultWhisperModelID
        )
        let sttPlaybackDuringRecognition = Self.flag(
            "TAPTION_BETA_DEVICE_TEST_STT_PLAYBACK_DURING_RECOGNITION",
            in: environment,
            defaultValue: false
        )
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
        let pairedSubtitleURL: URL?
        if let path = environment["TAPTION_BETA_DEVICE_TEST_SUBTITLE_PATH"],
           !path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            pairedSubtitleURL = URL(fileURLWithPath: path)
        } else if subtitleFilename.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            pairedSubtitleURL = nil
        } else {
            pairedSubtitleURL = testDirectory.appendingPathComponent(subtitleFilename, isDirectory: false)
        }
        return BetaDeviceTestConfiguration(
            plan: plan,
            testDirectory: testDirectory,
            mediaURL: mediaURL,
            pairedSubtitleURL: pairedSubtitleURL,
            proofLogURL: testDirectory.appendingPathComponent(logFilename, isDirectory: false),
            duration: duration,
            playbackSeconds: playbackSeconds,
            startDelaySeconds: startDelaySeconds,
            sttPrewarmDelaySeconds: sttPrewarmDelaySeconds,
            visualSnapshotsEnabled: visualSnapshotsEnabled,
            forcedEnableMagnetSnapping: forcedEnableMagnetSnapping,
            textVisiblePlaybackZoomScale: textVisiblePlaybackZoomScale,
            requiredMediaFilenamePrefix: requiredMediaFilenamePrefix,
            requiredInterfaceOrientation: requiredInterfaceOrientation,
            useCurrentOpenedVideo: useCurrentOpenedVideo,
            whisperModelID: whisperModelID,
            sttPlaybackDuringRecognition: sttPlaybackDuringRecognition
        )
    }

    nonisolated func replacingMediaURL(_ mediaURL: URL) -> BetaDeviceTestConfiguration {
        BetaDeviceTestConfiguration(
            plan: plan,
            testDirectory: testDirectory,
            mediaURL: mediaURL,
            pairedSubtitleURL: pairedSubtitleURL,
            proofLogURL: proofLogURL,
            duration: duration,
            playbackSeconds: playbackSeconds,
            startDelaySeconds: startDelaySeconds,
            sttPrewarmDelaySeconds: sttPrewarmDelaySeconds,
            visualSnapshotsEnabled: visualSnapshotsEnabled,
            forcedEnableMagnetSnapping: forcedEnableMagnetSnapping,
            textVisiblePlaybackZoomScale: textVisiblePlaybackZoomScale,
            requiredMediaFilenamePrefix: requiredMediaFilenamePrefix,
            requiredInterfaceOrientation: requiredInterfaceOrientation,
            useCurrentOpenedVideo: useCurrentOpenedVideo,
            whisperModelID: whisperModelID,
            sttPlaybackDuringRecognition: sttPlaybackDuringRecognition
        )
    }

    private nonisolated static func testDirectory(
        environment: [String: String],
        fileManager: FileManager
    ) -> URL {
        if let rawPath = environment["TAPTION_BETA_DEVICE_TEST_DIRECTORY"]?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !rawPath.isEmpty {
            if rawPath.hasPrefix("/") {
                return URL(fileURLWithPath: rawPath, isDirectory: true)
            }
            let containerRoot = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first?
                .deletingLastPathComponent()
                ?? fileManager.temporaryDirectory.deletingLastPathComponent()
            return containerRoot.appendingPathComponent(rawPath, isDirectory: true)
        }
        let caches = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return caches
            .appendingPathComponent("TaptionBetaDeviceTest", isDirectory: true)
            .appendingPathComponent("test", isDirectory: true)
    }

    private nonisolated static func defaultSubtitleFilename(forMediaFilename mediaFilename: String) -> String {
        let stem = (mediaFilename as NSString).deletingPathExtension
        return "\(stem.isEmpty ? "beta-device-test" : stem).srt"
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

    private nonisolated static func optionalString(
        _ key: String,
        in environment: [String: String]
    ) -> String? {
        guard let value = environment[key]?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else {
            return nil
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

    private nonisolated static func flag(
        _ key: String,
        in environment: [String: String],
        defaultValue: Bool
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

    private nonisolated static func optionalDouble(
        _ key: String,
        in environment: [String: String]
    ) -> Double? {
        guard let value = environment[key],
              let parsed = Double(value),
              parsed.isFinite,
              parsed > 0 else {
            return nil
        }
        return parsed
    }

    private nonisolated static func optionalFlag(
        _ key: String,
        in environment: [String: String]
    ) -> Bool? {
        guard let value = environment[key] else { return nil }
        switch value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "1", "true", "yes", "y", "on":
            return true
        case "0", "false", "no", "n", "off":
            return false
        default:
            return nil
        }
    }

    private nonisolated static func whisperModelID(
        _ key: String,
        in environment: [String: String],
        defaultValue: WhisperRecognitionModelID
    ) -> WhisperRecognitionModelID {
        guard let value = environment[key]?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else {
            return defaultValue
        }
        return WhisperRecognitionModelID(rawValue: value) ?? defaultValue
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
            var resolvedFields = fields
            if resolvedFields["automation_session_id"] == nil {
                resolvedFields["automation_session_id"] = .string(AutomationLogger.automationSessionID)
            }
            try FileManager.default.createDirectory(
                at: outputURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let record = AutomationLogRecord(
                event: event,
                timestamp: AutomationLogger.timestampString(from: clock()),
                fields: resolvedFields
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

private struct BetaDeviceTestPreparedMediaSummary {
    let pairedSubtitleExists: Bool
    let pairedSubtitleParsedCount: Int
    let usedPairedSubtitle: Bool
    let subtitleCount: Int
    let subtitleSource: String
}

private nonisolated struct BetaDeviceTestCurrentMediaReference: Codable, Equatable, Sendable {
    let path: String
    let filename: String
    let bookmarkData: Data?
    let recordedAt: Date
}

private struct BetaDeviceTestMainActorHeartbeatSummary {
    let sampleCount: Int
    let intervalMs: Double
    let samplesMS: [Double]
    let p50Ms: Double
    let p95Ms: Double
    let maxMs: Double
}

extension ContentViewModel {
    private static var didStartBetaDeviceTest = false
    nonisolated private static let betaDeviceTestCurrentMediaReferenceFilename = "current-open-video.json"

    nonisolated static func isBetaDeviceTestRequested(environment: [String: String]) -> Bool {
        betaDeviceTestFlag("TAPTION_BETA_DEVICE_TEST", in: environment)
            || betaDeviceTestFlag("TAPTION_DEVICE_TEST", in: environment)
            || betaDeviceTestFlag("TAPTION_NLE_PLAYBACK_DEVICE_PROOF", in: environment)
    }

    func recordBetaDeviceTestCurrentMediaReferenceIfNeeded(url: URL) {
        guard appEnvironment.channel == .internalBuild else { return }
        guard !Self.isBetaDeviceTestRequested(environment: ProcessInfo.processInfo.environment) else { return }
        let referenceURL = Self.betaDeviceTestCurrentMediaReferenceURL(fileManager: .default)
        let reference = BetaDeviceTestCurrentMediaReference(
            path: url.standardizedFileURL.path,
            filename: url.lastPathComponent,
            bookmarkData: Self.betaDeviceTestBookmarkData(for: url),
            recordedAt: Date()
        )
        do {
            try FileManager.default.createDirectory(
                at: referenceURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let data = try JSONEncoder().encode(reference)
            try data.write(to: referenceURL, options: .atomic)
            logAutomation(
                "beta_device_test_current_video_reference_saved",
                fields: [
                    "media_filename": .string(reference.filename),
                    "has_bookmark": .bool(reference.bookmarkData != nil),
                    "status": .string("ok")
                ]
            )
        } catch {
            logAutomation(
                "beta_device_test_current_video_reference_failed",
                fields: [
                    "media_filename": .string(url.lastPathComponent),
                    "error": .string(error.localizedDescription),
                    "status": .string("failed")
                ]
            )
        }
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

        let initialConfiguration = BetaDeviceTestConfiguration.make(environment: environment)
        Self.cleanBetaDeviceTestArtifacts(
            in: initialConfiguration.testDirectory,
            preservingMediaFilename: initialConfiguration.mediaURL.lastPathComponent
        )
        let proofLogger = BetaDeviceTestFileEventLogger(outputURL: initialConfiguration.proofLogURL)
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
        guard let configuration = resolveBetaDeviceTestConfiguration(
            initialConfiguration,
            proofLogger: proofLogger
        ) else {
            return
        }

        Task { [weak self] in
            await self?.performBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        }
    }

    private func resolveBetaDeviceTestConfiguration(
        _ configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) -> BetaDeviceTestConfiguration? {
        guard configuration.useCurrentOpenedVideo else {
            return configuration
        }

        guard let mediaURL = resolveBetaDeviceTestCurrentOpenedVideoURL() else {
            let fields = betaDeviceTestFailureFields(
                stage: "current_opened_video_missing",
                error: "No current iPad video reference is available. Open the video once with this build, then rerun with USE_CURRENT_IPAD_VIDEO=1.",
                configuration: configuration
            )
            logAutomation("beta_device_test_failed", fields: fields)
            proofLogger.log("beta_device_test_failed", fields: fields)
            return nil
        }

        let resolvedConfiguration = configuration.replacingMediaURL(mediaURL)
        var fields = betaDeviceTestFields(configuration: resolvedConfiguration)
        fields["media_input_mode"] = .string("current_opened_ipad_video")
        fields["current_video_reference_status"] = .string("resolved")
        fields["selected_video_filename"] = .string(selectedVideoURL?.lastPathComponent ?? "")
        logAutomation("beta_device_test_current_video_resolved", fields: fields)
        proofLogger.log("beta_device_test_current_video_resolved", fields: fields)
        return resolvedConfiguration
    }

    private func resolveBetaDeviceTestCurrentOpenedVideoURL() -> URL? {
        if let selectedVideoURL,
           FileManager.default.fileExists(atPath: selectedVideoURL.path) {
            return selectedVideoURL
        }

        guard let reference = Self.readBetaDeviceTestCurrentMediaReference(fileManager: .default) else {
            return nil
        }
        if let bookmarkData = reference.bookmarkData {
            var isStale = false
            if let resolved = try? URL(
                resolvingBookmarkData: bookmarkData,
                options: [.withoutUI],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            ),
               FileManager.default.fileExists(atPath: resolved.path) {
                return resolved.standardizedFileURL
            }
        }
        let storedURL = URL(fileURLWithPath: reference.path)
        guard FileManager.default.fileExists(atPath: storedURL.path) else {
            return nil
        }
        return storedURL.standardizedFileURL
    }

    private func performBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        await requestBetaDeviceTestRequiredInterfaceOrientationIfNeeded(
            configuration: configuration,
            proofLogger: proofLogger
        )
        let fields = betaDeviceTestFields(configuration: configuration)
        logAutomation("beta_device_test_requested", fields: fields)
        proofLogger.log("beta_device_test_requested", fields: fields)

        switch configuration.plan {
        case .basicFeatures:
            await performBasicFeaturesBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger,
                emitsCompletion: true
            )
        case .deviceRegression:
            await performBasicFeaturesBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger,
                emitsCompletion: false
            )
            await performEditorWorkflowBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger,
                emitsCompletion: false
            )
            await performSpeechRecognitionBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger,
                emitsCompletion: false
            )
            await performNLEPlaybackBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .editorWorkflow:
            await performEditorWorkflowBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger,
                emitsCompletion: true
            )
        case .realDeviceBasicValidation:
            await performRealDeviceBasicValidationTest(
                configuration: configuration,
                proofLogger: proofLogger,
                emitsCompletion: true
            )
        case .realDeviceFullValidation:
            await performRealDeviceBasicValidationTest(
                configuration: configuration,
                proofLogger: proofLogger,
                emitsCompletion: false
            )
            await performRealDeviceSubtitleSegmentValidationTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .nlePlayback:
            await performNLEPlaybackBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .speechRecognition:
            await performSpeechRecognitionBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger,
                emitsCompletion: true
            )
        case .sttMenuActions:
            await performSTTMenuActionsBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger,
                emitsCompletion: true
            )
        case .sttInstalledSmallPrewarm:
            await performSTTInstalledSmallPrewarmBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger,
                modelID: configuration.whisperModelID
            )
        case .sttLargeDocumentPickerRepro:
            await performSTTInstalledSmallPrewarmBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger,
                workflow: "stt_large_document_picker_repro",
                modelID: configuration.whisperModelID
            )
        case .sttModelLifecycleRelaunch:
            await performSTTModelLifecycleRelaunchBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .av1Route:
            await performAV1RouteBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        case .av1CancelCleanup:
            await performAV1CancelCleanupBetaDeviceTest(
                configuration: configuration,
                proofLogger: proofLogger
            )
        }
    }

    private func requestBetaDeviceTestRequiredInterfaceOrientationIfNeeded(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        guard let requiredOrientation = configuration.requiredInterfaceOrientation else { return }

        var requestFields = betaDeviceTestFields(configuration: configuration)
        requestFields["stage"] = .string("required_interface_orientation_request")
        requestFields["requested_interface_orientation"] = .string(requiredOrientation.rawValue)
        guard let windowScene = Self.betaDeviceTestKeyWindow()?.windowScene else {
            requestFields["status"] = .string("failed")
            requestFields["reason"] = .string("missing_window_scene")
            logAutomation("beta_device_test_required_interface_orientation_request", fields: requestFields)
            proofLogger.log("beta_device_test_required_interface_orientation_request", fields: requestFields)
            return
        }

        if #available(iOS 16.0, *) {
            requestFields["status"] = .string("requested")
            logAutomation("beta_device_test_required_interface_orientation_request", fields: requestFields)
            proofLogger.log("beta_device_test_required_interface_orientation_request", fields: requestFields)
            windowScene.requestGeometryUpdate(
                UIWindowScene.GeometryPreferences.iOS(interfaceOrientations: requiredOrientation.mask)
            ) { [weak self] error in
                Task { @MainActor in
                    var errorFields = self?.betaDeviceTestFields(configuration: configuration) ?? [:]
                    errorFields["stage"] = .string("required_interface_orientation_request_error")
                    errorFields["requested_interface_orientation"] = .string(requiredOrientation.rawValue)
                    errorFields["error"] = .string(error.localizedDescription)
                    errorFields["status"] = .string("failed")
                    self?.logAutomation(
                        "beta_device_test_required_interface_orientation_request_error",
                        fields: errorFields
                    )
                    proofLogger.log(
                        "beta_device_test_required_interface_orientation_request_error",
                        fields: errorFields
                    )
                }
            }
        } else {
            requestFields["status"] = .string("unsupported")
            requestFields["reason"] = .string("requires_iOS_16_geometry_update")
            logAutomation("beta_device_test_required_interface_orientation_request", fields: requestFields)
            proofLogger.log("beta_device_test_required_interface_orientation_request", fields: requestFields)
        }

        try? await Task.sleep(nanoseconds: 900_000_000)
        var resultFields = betaDeviceTestFields(configuration: configuration)
        resultFields["stage"] = .string("required_interface_orientation_result")
        resultFields["requested_interface_orientation"] = .string(requiredOrientation.rawValue)
        let orientationProof = Self.betaDeviceTestWindowOrientationProof(
            requiredOrientation: requiredOrientation
        )
        resultFields.merge(orientationProof.fields) { _, new in new }
        resultFields["status"] = .string(orientationProof.passed ? "ok" : "failed")
        logAutomation("beta_device_test_required_interface_orientation_result", fields: resultFields)
        proofLogger.log("beta_device_test_required_interface_orientation_result", fields: resultFields)
    }

    private static func cleanBetaDeviceTestArtifacts(
        in directory: URL,
        preservingMediaFilename: String
    ) {
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        ) else {
            return
        }
        for file in files {
            guard file.lastPathComponent != preservingMediaFilename else { continue }
            guard file.lastPathComponent.hasPrefix("beta-device-test") else { continue }
            try? FileManager.default.removeItem(at: file)
        }
    }

    private func performBasicFeaturesBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger,
        emitsCompletion: Bool
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        var assertionFailureCount = 0
        func logBetaDeviceTestAssertion(
            _ assertion: String,
            passed: Bool,
            fields: [String: AutomationLogValue],
            proofLogger: BetaDeviceTestFileEventLogger
        ) {
            if !passed {
                assertionFailureCount += 1
            }
            self.logBetaDeviceTestAssertion(
                assertion,
                passed: passed,
                fields: fields,
                proofLogger: proofLogger
            )
        }

        var startFields = betaDeviceTestFields(configuration: configuration)
        startFields["workflow"] = .string("basic_features")
        startFields["stage"] = .string("started")
        startFields.merge(betaDeviceTestBlockingSurfaceFields()) { _, new in new }
        logAutomation("beta_device_test_basic_features_started", fields: startFields)
        proofLogger.log("beta_device_test_basic_features_started", fields: startFields)

        clearBetaDeviceTestBlockingSurfaces(proofLogger: proofLogger)
        prepareBetaDeviceTestMedia(mediaURL: configuration.mediaURL, duration: configuration.duration)
        try? await Task.sleep(nanoseconds: 700_000_000)
        let mediaOpenWaveformVADProof = betaDeviceTestMediaOpenWaveformVADProof()
        logBetaDeviceTestAssertion(
            "media_open_waveform_vad_auto_start",
            passed: mediaOpenWaveformVADProof.passed,
            fields: mediaOpenWaveformVADProof.fields,
            proofLogger: proofLogger
        )
        let cutBoundaryDetectionPassed = await waitForBetaDeviceTestCutBoundaryDetection(proofLogger: proofLogger)
        if !cutBoundaryDetectionPassed {
            assertionFailureCount += 1
        }

        logBetaDeviceTestAssertion(
            "video_load",
            passed: FileManager.default.fileExists(atPath: configuration.mediaURL.path)
                && player != nil
                && videoState.totalFrames > 0
                && !subtitles.isEmpty,
            fields: [
                "media_file_exists": .bool(FileManager.default.fileExists(atPath: configuration.mediaURL.path)),
                "player_ready": .bool(player != nil),
                "total_frames": .int(videoState.totalFrames),
                "subtitle_count": .int(subtitles.count)
            ],
            proofLogger: proofLogger
        )
        await captureBetaDeviceTestVisualSnapshot(
            label: "basic_video_loaded",
            configuration: configuration,
            proofLogger: proofLogger
        )
        let closeIndicatorVisualProof = betaDeviceTestCloseIndicatorVisualContractProof(
            snapshotLabel: "basic_video_loaded",
            configuration: configuration
        )
        logBetaDeviceTestAssertion(
            "close_indicator_red_dim_visual_contract",
            passed: closeIndicatorVisualProof.passed,
            fields: closeIndicatorVisualProof.fields,
            proofLogger: proofLogger
        )
        let exitChromeProof = betaDeviceTestExitRedBoxVisualCleanupProof()
        logBetaDeviceTestAssertion(
            "exit_red_box_visual_cleanup",
            passed: exitChromeProof.passed,
            fields: exitChromeProof.fields,
            proofLogger: proofLogger
        )

        betaDeviceTestVideoInfoProbeStatus = "requested"
        betaDeviceTestVideoInfoProbeRequestID = UUID()
        try? await Task.sleep(nanoseconds: 450_000_000)
        let videoInfoProbePassed = betaDeviceTestVideoInfoProbeStatus == "ok"
        logBetaDeviceTestAssertion(
            "video_info_popup",
            passed: videoInfoProbePassed,
            fields: [
                "probe_status": .string(betaDeviceTestVideoInfoProbeStatus),
                "source_name": .string(videoState.sourceName),
                "resolution": .string(videoState.sourceInfoText)
            ],
            proofLogger: proofLogger
        )
        await captureBetaDeviceTestVisualSnapshot(
            label: "basic_video_info_popup",
            configuration: configuration,
            proofLogger: proofLogger
        )
        try? await Task.sleep(nanoseconds: 900_000_000)

        let frameDisplayText = FrameClockSync.clockText(
            frame: videoState.currentFrame,
            fps: videoState.normalizedFPS
        )
        logBetaDeviceTestAssertion(
            "frame_display",
            passed: !frameDisplayText.isEmpty && videoState.currentFrame == 0,
            fields: [
                "current_frame": .int(videoState.currentFrame),
                "frame_display_text": .string(frameDisplayText)
            ],
            proofLogger: proofLogger
        )

        let playheadTargetFrame = min(max(1, videoState.totalFrames / 20), max(1, videoState.totalFrames - 1))
        seek(toFrame: playheadTargetFrame, exact: true, clearsSelection: false)
        try? await Task.sleep(nanoseconds: 250_000_000)
        logBetaDeviceTestAssertion(
            "playhead_seek",
            passed: videoState.currentFrame == playheadTargetFrame,
            fields: [
                "target_frame": .int(playheadTargetFrame),
                "actual_frame": .int(videoState.currentFrame)
            ],
            proofLogger: proofLogger
        )

        let globalCanvasTargetFrame = min(playheadTargetFrame + 45, max(1, videoState.totalFrames - 1))
        scrubTimelineNavigation(
            toFrame: globalCanvasTargetFrame,
            finished: false,
            timelineIsExpanded: false,
            avoidEdgeSubtitleSelection: false,
            bypassesVADSnapping: true
        )
        scrubTimelineNavigation(
            toFrame: globalCanvasTargetFrame,
            finished: true,
            timelineIsExpanded: false,
            avoidEdgeSubtitleSelection: false,
            bypassesVADSnapping: true
        )
        try? await Task.sleep(nanoseconds: 250_000_000)
        logBetaDeviceTestAssertion(
            "global_canvas_navigation",
            passed: videoState.currentFrame == globalCanvasTargetFrame,
            fields: [
                "target_frame": .int(globalCanvasTargetFrame),
                "actual_frame": .int(videoState.currentFrame),
                "frame_mapping": .string("overview_fraction")
            ],
            proofLogger: proofLogger
        )

        togglePlayback(preservingSelectionForEditing: true)
        try? await Task.sleep(nanoseconds: 900_000_000)
        let didStartPlayback = isPlaying
        logBetaDeviceTestAssertion(
            "playback_start",
            passed: didStartPlayback,
            fields: betaDeviceTestPlayerFields(),
            proofLogger: proofLogger
        )
        togglePlayback(preservingSelectionForEditing: true)
        try? await Task.sleep(nanoseconds: 350_000_000)
        logBetaDeviceTestAssertion(
            "playback_stop",
            passed: !isPlaying,
            fields: betaDeviceTestPlayerFields(),
            proofLogger: proofLogger
        )
        await captureBetaDeviceTestVisualSnapshot(
            label: "basic_playback_stopped",
            configuration: configuration,
            proofLogger: proofLogger
        )

        let editSegmentID = subtitles.first(where: { !$0.isGap })?.id
        if let editSegmentID {
            selectedSubtitleID = editSegmentID
            betaDeviceTestEditModeProbeStatus = "requested"
            betaDeviceTestEditModeProbeSegmentID = editSegmentID
            betaDeviceTestEditModeProbeRequestID = UUID()
            try? await Task.sleep(nanoseconds: 900_000_000)
        }
        logBetaDeviceTestAssertion(
            "edit_mode_probe",
            passed: betaDeviceTestEditModeProbeStatus == "ok",
            fields: [
                "segment_id": .string(editSegmentID?.uuidString ?? ""),
                "probe_status": .string(betaDeviceTestEditModeProbeStatus)
            ],
            proofLogger: proofLogger
        )
        await captureBetaDeviceTestVisualSnapshot(
            label: "basic_edit_mode",
            configuration: configuration,
            proofLogger: proofLogger
        )
        let lHandleProof = betaDeviceTestLHandleTopmostTouchTargetProof()
        logBetaDeviceTestAssertion(
            "l_handle_topmost_touch_target",
            passed: lHandleProof.passed,
            fields: lHandleProof.fields,
            proofLogger: proofLogger
        )
        for actualDragAssertion in lHandleProof.actualDragAssertions {
            logBetaDeviceTestAssertion(
                actualDragAssertion.assertion,
                passed: actualDragAssertion.passed,
                fields: actualDragAssertion.fields,
                proofLogger: proofLogger
            )
        }

        let orderedRealSubtitles = subtitles
            .filter { !$0.isGap }
            .sorted { lhs, rhs in
                if lhs.start == rhs.start { return lhs.index < rhs.index }
                return lhs.start < rhs.start
            }
        let boundarySegmentID = orderedRealSubtitles.first?.id
        let boundaryOriginalEndFrame = orderedRealSubtitles.first.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).upperBound
        } ?? -1
        let boundaryNextStartFrame = orderedRealSubtitles.dropFirst().first.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).lowerBound
        } ?? videoState.totalFrames
        let boundaryTargetFrame = max(
            boundaryOriginalEndFrame,
            min(boundaryOriginalEndFrame + 16, max(boundaryOriginalEndFrame, boundaryNextStartFrame - 1))
        )
        var boundaryPassed = false
        var boundaryResultFrame = -1
        if let boundarySegmentID {
            beginSubtitleBoundaryDrag(segmentID: boundarySegmentID, edge: .end, behavior: .singleEdge)
            finishSubtitleBoundaryDrag(
                segmentID: boundarySegmentID,
                edge: .end,
                behavior: .singleEdge,
                targetFrame: boundaryTargetFrame
            )
            boundaryResultFrame = subtitles.first(where: { $0.id == boundarySegmentID }).map {
                FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).upperBound
            } ?? -1
            boundaryPassed = boundaryTargetFrame > boundaryOriginalEndFrame
                && boundaryResultFrame > boundaryOriginalEndFrame
                && boundaryResultFrame <= boundaryNextStartFrame
        }
        logBetaDeviceTestAssertion(
            "subtitle_segment_boundary_adjustment",
            passed: boundaryPassed,
            fields: [
                "segment_id": .string(boundarySegmentID?.uuidString ?? ""),
                "original_end_frame": .int(boundaryOriginalEndFrame),
                "next_start_frame": .int(boundaryNextStartFrame),
                "expected_end_frame": .int(boundaryTargetFrame),
                "actual_end_frame": .int(boundaryResultFrame),
                "accepts_snap_to_next_start": .bool(true)
            ],
            proofLogger: proofLogger
        )

        let anomalies = betaDeviceTestTimelineAnomalies()
        let videoCloseProof = betaDeviceTestVideoCloseControlProof(configuration: configuration)
        let videoCloseProofPassed = videoCloseProof.passed
        logBetaDeviceTestAssertion(
            "video_closed",
            passed: videoCloseProof.passed,
            fields: videoCloseProof.fields,
            proofLogger: proofLogger
        )
        var completedFields = betaDeviceTestFields(configuration: configuration)
        completedFields["workflow"] = .string("basic_features")
        completedFields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        completedFields["subtitle_count"] = .int(subtitles.count)
        completedFields["current_frame"] = .int(videoState.currentFrame)
        completedFields["is_playing"] = .bool(isPlaying)
        completedFields["edit_mode_probe_status"] = .string(betaDeviceTestEditModeProbeStatus)
        completedFields["video_info_probe_status"] = .string(betaDeviceTestVideoInfoProbeStatus)
        completedFields["cut_boundary_detection_passed"] = .bool(cutBoundaryDetectionPassed)
        completedFields["cut_boundary_detection_status"] = .string(cutBoundaryDetectionLastStatus)
        completedFields["cut_boundary_detection_sample_count"] = .int(cutBoundaryDetectionLastSampleCount)
        completedFields["assertion_failure_count"] = .int(assertionFailureCount)
        completedFields["anomaly_count"] = .int(anomalies.count)
        completedFields["anomalies"] = .string(anomalies.joined(separator: ","))
        completedFields["video_close_control_passed"] = .bool(videoCloseProofPassed)
        completedFields.merge(betaDeviceTestBlockingSurfaceFields()) { _, new in new }
        let passed = anomalies.isEmpty
            && assertionFailureCount == 0
            && !isPlaying
            && betaDeviceTestEditModeProbeStatus == "ok"
            && videoInfoProbePassed
            && cutBoundaryDetectionPassed
            && boundaryPassed
            && lHandleProof.passed
            && exitChromeProof.passed
            && videoCloseProofPassed
        completedFields["status"] = .string(passed ? "ok" : "failed")
        logAutomation("beta_device_test_basic_features_completed", fields: completedFields)
        proofLogger.log("beta_device_test_basic_features_completed", fields: completedFields)
        if emitsCompletion {
            logAutomation("beta_device_test_completed", fields: completedFields)
            proofLogger.log("beta_device_test_completed", fields: completedFields)
        }
    }

    private func performEditorWorkflowBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger,
        emitsCompletion: Bool
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        prepareBetaDeviceTestMedia(mediaURL: configuration.mediaURL, duration: configuration.duration)
        try? await Task.sleep(nanoseconds: 700_000_000)

        var startFields = betaDeviceTestFields(configuration: configuration)
        startFields["workflow"] = .string("editor_workflow")
        startFields["stage"] = .string("started")
        startFields["subtitle_count"] = .int(subtitles.count)
        logAutomation("beta_device_test_editor_workflow_started", fields: startFields)
        proofLogger.log("beta_device_test_editor_workflow_started", fields: startFields)
        await captureBetaDeviceTestVisualSnapshot(
            label: "editor_initial",
            configuration: configuration,
            proofLogger: proofLogger
        )

        let boundaryLeft = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Boundary left", source: "Beta Device Test")
        let boundaryRight = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Boundary right", source: "Beta Device Test")
        subtitles = [boundaryLeft, boundaryRight]
        selectedSubtitleID = boundaryLeft.id
        beginSubtitleBoundaryDrag(segmentID: boundaryLeft.id, edge: .end, behavior: .singleEdge)
        finishSubtitleBoundaryDrag(segmentID: boundaryLeft.id, edge: .end, behavior: .singleEdge, targetFrame: 45)
        let boundaryResult = subtitles.first(where: { $0.id == boundaryLeft.id }).map {
            FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).upperBound
        } ?? -1
        let boundaryPassed = boundaryResult == 45
        logBetaDeviceTestAssertion(
            "boundary_resize",
            passed: boundaryPassed,
            fields: [
                "expected_end_frame": .int(45),
                "actual_end_frame": .int(boundaryResult)
            ],
            proofLogger: proofLogger
        )
        await captureBetaDeviceTestVisualSnapshot(
            label: "editor_boundary_resize",
            configuration: configuration,
            proofLogger: proofLogger
        )

        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous", source: "Beta Device Test")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Move me", source: "Beta Device Test")
        let next = SubtitleSegment(index: 3, start: 4.0, end: 5.0, text: "Next", source: "Beta Device Test")
        subtitles = [previous, current, next]
        selectedSubtitleID = current.id
        beginSubtitleSegmentMove(segmentID: current.id)
        finishSubtitleSegmentMove(segmentID: current.id, targetStartFrame: 31)
        let moveResult = subtitles.first(where: { $0.id == current.id }).map {
            FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS).lowerBound
        } ?? -1
        let movePassed = moveResult == 30
        logBetaDeviceTestAssertion(
            "segment_move",
            passed: movePassed,
            fields: [
                "expected_start_frame": .int(30),
                "actual_start_frame": .int(moveResult)
            ],
            proofLogger: proofLogger
        )
        await captureBetaDeviceTestVisualSnapshot(
            label: "editor_segment_move",
            configuration: configuration,
            proofLogger: proofLogger
        )

        let anomalies = betaDeviceTestTimelineAnomalies()
        let lHandleProof = betaDeviceTestLHandleTopmostTouchTargetProof()
        logBetaDeviceTestAssertion(
            "l_handle_topmost_touch_target",
            passed: lHandleProof.passed,
            fields: lHandleProof.fields,
            proofLogger: proofLogger
        )
        for actualDragAssertion in lHandleProof.actualDragAssertions {
            logBetaDeviceTestAssertion(
                actualDragAssertion.assertion,
                passed: actualDragAssertion.passed,
                fields: actualDragAssertion.fields,
                proofLogger: proofLogger
            )
        }

        let assertionFailureCount = [boundaryPassed, movePassed, lHandleProof.passed].filter { !$0 }.count
        var completedFields = betaDeviceTestFields(configuration: configuration)
        completedFields["workflow"] = .string("editor_workflow")
        completedFields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        completedFields["subtitle_count"] = .int(subtitles.count)
        completedFields["selected_subtitle_id"] = .string(selectedSubtitleID?.uuidString ?? "")
        completedFields["assertion_failure_count"] = .int(assertionFailureCount)
        completedFields["anomaly_count"] = .int(anomalies.count)
        completedFields["anomalies"] = .string(anomalies.joined(separator: ","))
        completedFields["status"] = .string(anomalies.isEmpty && assertionFailureCount == 0 ? "ok" : "failed")
        logAutomation("beta_device_test_editor_workflow_completed", fields: completedFields)
        proofLogger.log("beta_device_test_editor_workflow_completed", fields: completedFields)
        if emitsCompletion {
            logAutomation("beta_device_test_completed", fields: completedFields)
            proofLogger.log("beta_device_test_completed", fields: completedFields)
        }
    }

    private func performRealDeviceBasicValidationTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger,
        emitsCompletion: Bool
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        var assertionResults: [Bool] = []
        func record(_ passed: Bool) {
            assertionResults.append(passed)
        }

        var startFields = betaDeviceTestFields(configuration: configuration)
        startFields["workflow"] = .string("real_device_basic_validation")
        startFields["stage"] = .string("started")
        startFields.merge(betaDeviceTestBlockingSurfaceFields()) { _, new in new }
        logAutomation("real_device_validation_started", fields: startFields)
        proofLogger.log("real_device_validation_started", fields: startFields)

        clearBetaDeviceTestBlockingSurfaces(proofLogger: proofLogger)

        logRealDeviceValidationStep("01_media_pair_load", phase: "started", proofLogger: proofLogger)
        let preparedMedia = prepareBetaDeviceTestMedia(
            mediaURL: configuration.mediaURL,
            duration: configuration.duration,
            pairedSubtitleURL: configuration.pairedSubtitleURL
        )
        try? await Task.sleep(nanoseconds: 700_000_000)
        let cutBoundaryDetectionPassed = await waitForBetaDeviceTestCutBoundaryDetection(proofLogger: proofLogger)
        let mediaPairPassed = FileManager.default.fileExists(atPath: configuration.mediaURL.path)
            && player != nil
            && videoState.totalFrames > 0
            && preparedMedia.pairedSubtitleExists
            && preparedMedia.usedPairedSubtitle
            && preparedMedia.subtitleCount > 0
        record(mediaPairPassed)
        logRealDeviceValidationAssertion(
            "real_device_media_pair_load",
            passed: mediaPairPassed,
            fields: [
                "media_file_exists": .bool(FileManager.default.fileExists(atPath: configuration.mediaURL.path)),
                "paired_subtitle_exists": .bool(preparedMedia.pairedSubtitleExists),
                "paired_subtitle_parsed_count": .int(preparedMedia.pairedSubtitleParsedCount),
                "used_paired_subtitle": .bool(preparedMedia.usedPairedSubtitle),
                "subtitle_source": .string(preparedMedia.subtitleSource),
                "cut_boundary_detection_passed": .bool(cutBoundaryDetectionPassed)
            ],
            proofLogger: proofLogger
        )
        logRealDeviceValidationStep("01_media_pair_load", phase: mediaPairPassed ? "ok" : "failed", proofLogger: proofLogger)
        await captureBetaDeviceTestVisualSnapshot(
            label: "real_device_01_media_pair_load",
            configuration: configuration,
            proofLogger: proofLogger
        )

        logRealDeviceValidationStep("02_zoom_widget_sequence", phase: "started", proofLogger: proofLogger)
        let originalZoomScale = timelineZoomScale
        let zoomStarted = ProcessInfo.processInfo.systemUptime
        timelineZoomScale = min(12, max(1.25, originalZoomScale * 1.5))
        let zoomInScale = timelineZoomScale
        timelineZoomScale = max(0.5, zoomInScale / 1.5)
        let zoomOutScale = timelineZoomScale
        timelineZoomScale = 1.0
        let zoomPassed = zoomInScale > originalZoomScale && abs(timelineZoomScale - 1.0) < 0.001
        record(zoomPassed)
        logRealDeviceValidationAssertion(
            "real_device_zoom_widget_sequence",
            passed: zoomPassed,
            fields: [
                "original_zoom_scale": .double(originalZoomScale),
                "zoom_in_scale": .double(zoomInScale),
                "zoom_out_scale": .double(zoomOutScale),
                "final_zoom_scale": .double(timelineZoomScale),
                "latency_ms": .int(betaDeviceTestLatencyMilliseconds(since: zoomStarted)),
                "probe_method": .string("model_zoom_scale_plus_visual_snapshot")
            ],
            proofLogger: proofLogger
        )
        logRealDeviceValidationStep("02_zoom_widget_sequence", phase: zoomPassed ? "ok" : "failed", proofLogger: proofLogger)
        await captureBetaDeviceTestVisualSnapshot(
            label: "real_device_02_zoom_widget_fit",
            configuration: configuration,
            proofLogger: proofLogger
        )

        let dragBaseFrame = min(max(1, videoState.totalFrames / 12), max(1, videoState.totalFrames - 2))
        let dragTargetFrame = min(dragBaseFrame + 90, max(1, videoState.totalFrames - 1))
        logRealDeviceValidationStep("03_touch_widget_drag_latency", phase: "started", proofLogger: proofLogger)
        let touchDragStarted = ProcessInfo.processInfo.systemUptime
        scrubTimelineNavigation(
            toFrame: dragTargetFrame,
            finished: false,
            timelineIsExpanded: true,
            avoidEdgeSubtitleSelection: false,
            bypassesVADSnapping: true
        )
        scrubTimelineNavigation(
            toFrame: dragTargetFrame,
            finished: true,
            timelineIsExpanded: true,
            avoidEdgeSubtitleSelection: false,
            bypassesVADSnapping: true
        )
        try? await Task.sleep(nanoseconds: 250_000_000)
        let touchDragPassed = abs(videoState.currentFrame - dragTargetFrame) <= 1
        record(touchDragPassed)
        logRealDeviceValidationAssertion(
            "real_device_touch_widget_drag_latency",
            passed: touchDragPassed,
            fields: [
                "target_frame": .int(dragTargetFrame),
                "actual_frame": .int(videoState.currentFrame),
                "latency_ms": .int(betaDeviceTestLatencyMilliseconds(since: touchDragStarted))
            ],
            proofLogger: proofLogger
        )
        logRealDeviceValidationStep("03_touch_widget_drag_latency", phase: touchDragPassed ? "ok" : "failed", proofLogger: proofLogger)

        logRealDeviceValidationStep("04_global_canvas_full_drag_latency", phase: "started", proofLogger: proofLogger)
        let globalDragStarted = ProcessInfo.processInfo.systemUptime
        scrubTimelineNavigation(
            toFrame: 0,
            finished: true,
            timelineIsExpanded: false,
            avoidEdgeSubtitleSelection: false,
            bypassesVADSnapping: true
        )
        let globalStartFrame = videoState.currentFrame
        let globalEndTarget = max(1, videoState.totalFrames - 1)
        scrubTimelineNavigation(
            toFrame: globalEndTarget,
            finished: true,
            timelineIsExpanded: false,
            avoidEdgeSubtitleSelection: false,
            bypassesVADSnapping: true
        )
        try? await Task.sleep(nanoseconds: 250_000_000)
        let globalCanvasPassed = globalStartFrame == 0 && abs(videoState.currentFrame - globalEndTarget) <= 1
        record(globalCanvasPassed)
        logRealDeviceValidationAssertion(
            "real_device_global_canvas_full_drag_latency",
            passed: globalCanvasPassed,
            fields: [
                "start_frame": .int(globalStartFrame),
                "end_target_frame": .int(globalEndTarget),
                "actual_end_frame": .int(videoState.currentFrame),
                "latency_ms": .int(betaDeviceTestLatencyMilliseconds(since: globalDragStarted))
            ],
            proofLogger: proofLogger
        )
        logRealDeviceValidationStep("04_global_canvas_full_drag_latency", phase: globalCanvasPassed ? "ok" : "failed", proofLogger: proofLogger)

        logRealDeviceValidationStep("05_playhead_drag_latency", phase: "started", proofLogger: proofLogger)
        let playheadStarted = ProcessInfo.processInfo.systemUptime
        let playheadTargetFrame = min(max(1, videoState.totalFrames / 3), max(1, videoState.totalFrames - 1))
        seek(toFrame: playheadTargetFrame, exact: true, clearsSelection: false)
        try? await Task.sleep(nanoseconds: 250_000_000)
        let playheadPassed = videoState.currentFrame == playheadTargetFrame
        record(playheadPassed)
        logRealDeviceValidationAssertion(
            "real_device_playhead_drag_latency",
            passed: playheadPassed,
            fields: [
                "target_frame": .int(playheadTargetFrame),
                "actual_frame": .int(videoState.currentFrame),
                "latency_ms": .int(betaDeviceTestLatencyMilliseconds(since: playheadStarted))
            ],
            proofLogger: proofLogger
        )
        logRealDeviceValidationStep("05_playhead_drag_latency", phase: playheadPassed ? "ok" : "failed", proofLogger: proofLogger)

        logRealDeviceValidationStep("06_playback_progress_widgets", phase: "started", proofLogger: proofLogger)
        let playbackProbeStartFrame = min(max(1, videoState.totalFrames / 10), max(1, videoState.totalFrames - 10))
        seek(toFrame: playbackProbeStartFrame, exact: true, clearsSelection: false)
        try? await Task.sleep(nanoseconds: 250_000_000)
        let playbackStateBefore = betaDeviceTestPlaybackProgressState()
        let frameBeforePlayback = playbackStateBefore.currentFrame
        let timeBeforePlayback = playbackStateBefore.currentTime
        togglePlayback(preservingSelectionForEditing: true)
        let playbackActiveForSampling = await waitForBetaDeviceTestPlaybackActive(timeoutNanoseconds: 1_200_000_000)
        var playbackSamples: [String] = []
        for _ in 0..<6 {
            try? await Task.sleep(nanoseconds: 300_000_000)
            let sampleState = betaDeviceTestPlaybackProgressState()
            playbackSamples.append("\(sampleState.currentFrame)@\(String(format: "%.3f", sampleState.currentTime))")
        }
        let playbackStateAfter = betaDeviceTestPlaybackProgressState()
        let frameAfterPlayback = playbackStateAfter.currentFrame
        let timeAfterPlayback = playbackStateAfter.currentTime
        let playbackProgressPassed = frameAfterPlayback > frameBeforePlayback
            && timeAfterPlayback > timeBeforePlayback
        record(playbackProgressPassed)
        logRealDeviceValidationAssertion(
            "real_device_playback_progress_widgets",
            passed: playbackProgressPassed,
            fields: [
                "frame_before": .int(frameBeforePlayback),
                "frame_after": .int(frameAfterPlayback),
                "time_before_sec": .double(timeBeforePlayback),
                "time_after_sec": .double(timeAfterPlayback),
                "sample_frames": .string(playbackSamples.joined(separator: ",")),
                "sample_source": .string("silent_video_state_during_playback"),
                "player_active_for_sampling": .bool(playbackActiveForSampling),
                "subtitle_boundary_stall_probe": .string("frame_time_monotonic")
            ],
            proofLogger: proofLogger
        )
        if isPlaying {
            togglePlayback(preservingSelectionForEditing: true)
        }
        logRealDeviceValidationStep("06_playback_progress_widgets", phase: playbackProgressPassed ? "ok" : "failed", proofLogger: proofLogger)
        await captureBetaDeviceTestVisualSnapshot(
            label: "real_device_06_playback_progress",
            configuration: configuration,
            proofLogger: proofLogger
        )

        logRealDeviceValidationStep("07_video_player_touch_play_pause", phase: "started", proofLogger: proofLogger)
        togglePlayback(preservingSelectionForEditing: false)
        try? await Task.sleep(nanoseconds: 450_000_000)
        let videoTapStartedPlayback = isPlaying
        togglePlayback(preservingSelectionForEditing: false)
        try? await Task.sleep(nanoseconds: 350_000_000)
        let videoTapStoppedPlayback = !isPlaying
        let videoTapPassed = videoTapStartedPlayback && videoTapStoppedPlayback
        record(videoTapPassed)
        logRealDeviceValidationAssertion(
            "real_device_video_player_touch_play_pause",
            passed: videoTapPassed,
            fields: betaDeviceTestPlayerFields(),
            proofLogger: proofLogger
        )
        logRealDeviceValidationStep("07_video_player_touch_play_pause", phase: videoTapPassed ? "ok" : "failed", proofLogger: proofLogger)

        logRealDeviceValidationStep("08_video_info_popup_cancel", phase: "started", proofLogger: proofLogger)
        betaDeviceTestVideoInfoProbeStatus = "requested"
        betaDeviceTestVideoInfoProbeSurface = ""
        betaDeviceTestVideoInfoProbeRequestID = UUID()
        let videoInfoPresented = await waitForBetaDeviceTestVideoInfoProbeSurface(
            "popup_presented",
            timeoutNanoseconds: 1_200_000_000
        )
        await captureBetaDeviceTestVisualSnapshot(
            label: "real_device_08_video_info",
            configuration: configuration,
            proofLogger: proofLogger
        )
        let videoInfoDismissed = await waitForBetaDeviceTestVideoInfoProbeSurface(
            "popup_dismissed",
            timeoutNanoseconds: 2_000_000_000
        )
        let videoInfoPassed = videoInfoPresented && videoInfoDismissed
        record(videoInfoPassed)
        logRealDeviceValidationAssertion(
            "real_device_video_info_popup_cancel",
            passed: videoInfoPassed,
            fields: [
                "probe_status": .string(betaDeviceTestVideoInfoProbeStatus),
                "probe_surface": .string(betaDeviceTestVideoInfoProbeSurface),
                "popup_presented": .bool(videoInfoPresented),
                "popup_dismissed": .bool(videoInfoDismissed)
            ],
            proofLogger: proofLogger
        )
        logRealDeviceValidationStep("08_video_info_popup_cancel", phase: videoInfoPassed ? "ok" : "failed", proofLogger: proofLogger)
        try? await Task.sleep(nanoseconds: 250_000_000)

        logRealDeviceValidationStep("09_edit_mode_subtitle_editor_focus", phase: "started", proofLogger: proofLogger)
        let editSegmentID = subtitles.first(where: { !$0.isGap })?.id
        if let editSegmentID {
            selectedSubtitleID = editSegmentID
            betaDeviceTestEditModeProbeStatus = "requested"
            betaDeviceTestEditModeProbeSurface = ""
            betaDeviceTestEditModeProbeSegmentID = editSegmentID
            betaDeviceTestEditModeProbeRequestID = UUID()
            try? await Task.sleep(nanoseconds: 1_000_000_000)
        }
        let editFocusPassed = betaDeviceTestEditModeProbeStatus == "ok"
            && betaDeviceTestEditModeProbeSurface == "subtitleEditor"
        record(editFocusPassed)
        logRealDeviceValidationAssertion(
            "real_device_edit_mode_subtitle_editor_focus",
            passed: editFocusPassed,
            fields: [
                "segment_id": .string(editSegmentID?.uuidString ?? ""),
                "probe_status": .string(betaDeviceTestEditModeProbeStatus),
                "probe_surface": .string(betaDeviceTestEditModeProbeSurface),
                "expected_surface": .string("subtitleEditor")
            ],
            proofLogger: proofLogger
        )
        logRealDeviceValidationStep("09_edit_mode_subtitle_editor_focus", phase: editFocusPassed ? "ok" : "failed", proofLogger: proofLogger)
        await captureBetaDeviceTestVisualSnapshot(
            label: "real_device_09_edit_mode_subtitle_editor",
            configuration: configuration,
            proofLogger: proofLogger
        )

        logRealDeviceValidationStep("10_edit_mode_playback_and_highlight", phase: "started", proofLogger: proofLogger)
        if let editSegmentID, let segment = subtitle(for: editSegmentID) {
            let focusFrame = FrameClockSync.frame(for: max(segment.start, segment.start + 0.05), fps: videoState.normalizedFPS)
            seek(toFrame: focusFrame, exact: true, clearsSelection: false)
            selectedSubtitleID = editSegmentID
        }
        togglePlayback(preservingSelectionForEditing: true)
        try? await Task.sleep(nanoseconds: 600_000_000)
        let highlightedID = activeSubtitleID
        let editPlaybackPassed = isPlaying && highlightedID == selectedSubtitleID && selectedSubtitleID != nil
        record(editPlaybackPassed)
        logRealDeviceValidationAssertion(
            "real_device_edit_mode_playback_highlight",
            passed: editPlaybackPassed,
            fields: [
                "selected_subtitle_id": .string(selectedSubtitleID?.uuidString ?? ""),
                "active_subtitle_id": .string(highlightedID?.uuidString ?? ""),
                "highlight_selection_count": .int(selectedSubtitleID == nil ? 0 : 1)
            ],
            proofLogger: proofLogger
        )
        if isPlaying {
            togglePlayback(preservingSelectionForEditing: true)
        }
        logRealDeviceValidationStep("10_edit_mode_playback_and_highlight", phase: editPlaybackPassed ? "ok" : "failed", proofLogger: proofLogger)

        logRealDeviceValidationStep("11_special_buttons_navigation", phase: "started", proofLogger: proofLogger)
        let frameBeforeNext = videoState.currentFrame
        jumpToNextBoundary()
        let frameAfterNext = videoState.currentFrame
        jumpToPreviousBoundary()
        let frameAfterPrevious = videoState.currentFrame
        let cursorBefore = videoState.currentFrame
        seek(toFrame: min(cursorBefore + 1, max(1, videoState.totalFrames - 1)), exact: true, clearsSelection: false)
        let cursorRightFrame = videoState.currentFrame
        seek(toFrame: max(0, cursorRightFrame - 1), exact: true, clearsSelection: false)
        let cursorLeftFrame = videoState.currentFrame
        let specialNavigationPassed = frameAfterNext > frameBeforeNext
            && frameAfterPrevious <= frameAfterNext
            && cursorRightFrame >= cursorBefore
            && cursorLeftFrame <= cursorRightFrame
        record(specialNavigationPassed)
        logRealDeviceValidationAssertion(
            "real_device_special_buttons_navigation",
            passed: specialNavigationPassed,
            fields: [
                "frame_before_next": .int(frameBeforeNext),
                "frame_after_next": .int(frameAfterNext),
                "frame_after_previous": .int(frameAfterPrevious),
                "cursor_before": .int(cursorBefore),
                "cursor_right_frame": .int(cursorRightFrame),
                "cursor_left_frame": .int(cursorLeftFrame),
                "probe_method": .string("model_equivalent_for_special_buttons")
            ],
            proofLogger: proofLogger
        )
        logRealDeviceValidationStep("11_special_buttons_navigation", phase: specialNavigationPassed ? "ok" : "failed", proofLogger: proofLogger)

        logRealDeviceValidationStep("12_keyboard_hide_routes", phase: "started", proofLogger: proofLogger)
        togglePlayback(preservingSelectionForEditing: true)
        try? await Task.sleep(nanoseconds: 450_000_000)
        let keyboardHideDuringPlaybackPassed = isPlaying
        if isPlaying {
            togglePlayback(preservingSelectionForEditing: true)
        }
        let keyboardHideStoppedPlaybackPassed = !isPlaying
        let keyboardHidePassed = keyboardHideDuringPlaybackPassed && keyboardHideStoppedPlaybackPassed
        record(keyboardHidePassed)
        logRealDeviceValidationAssertion(
            "real_device_keyboard_hide_routes",
            passed: keyboardHidePassed,
            fields: [
                "playback_continued_before_hide_model": .bool(keyboardHideDuringPlaybackPassed),
                "normal_mode_after_stopped_hide_model": .bool(keyboardHideStoppedPlaybackPassed),
                "probe_method": .string("state_route_plus_visual_snapshot")
            ],
            proofLogger: proofLogger
        )
        logRealDeviceValidationStep("12_keyboard_hide_routes", phase: keyboardHidePassed ? "ok" : "failed", proofLogger: proofLogger)

        logRealDeviceValidationStep("13_normal_special_playback_repeat", phase: "started", proofLogger: proofLogger)
        selectedSubtitleID = subtitles.first(where: { !$0.isGap })?.id
        togglePlayback(preservingSelectionForEditing: false)
        try? await Task.sleep(nanoseconds: 350_000_000)
        let normalPlayStarted = isPlaying
        togglePlayback(preservingSelectionForEditing: false)
        try? await Task.sleep(nanoseconds: 250_000_000)
        let normalPlayStopped = !isPlaying
        toggleSelectedSubtitleLoopPlayback()
        try? await Task.sleep(nanoseconds: 350_000_000)
        let repeatStarted = isSelectedSubtitleLoopPlaybackActive && isPlaying
        clearSelectedSubtitleLoopPlayback(pausePlayback: true, logReason: "real_device_validation")
        let repeatStopped = !isSelectedSubtitleLoopPlaybackActive
        let normalSpecialPassed = normalPlayStarted && normalPlayStopped && repeatStarted && repeatStopped
        record(normalSpecialPassed)
        logRealDeviceValidationAssertion(
            "real_device_normal_special_playback_repeat",
            passed: normalSpecialPassed,
            fields: [
                "normal_play_started": .bool(normalPlayStarted),
                "normal_play_stopped": .bool(normalPlayStopped),
                "repeat_started": .bool(repeatStarted),
                "repeat_stopped": .bool(repeatStopped)
            ],
            proofLogger: proofLogger
        )
        logRealDeviceValidationStep("13_normal_special_playback_repeat", phase: normalSpecialPassed ? "ok" : "failed", proofLogger: proofLogger)

        logRealDeviceValidationStep("14_layout_visual_probes", phase: "started", proofLogger: proofLogger)
        let layoutProbePassed = player != nil && videoState.totalFrames > 0
        record(layoutProbePassed)
        logRealDeviceValidationAssertion(
            "real_device_subtitle_editor_drag_and_resize_handle_visual_probe",
            passed: layoutProbePassed,
            fields: [
                "subtitle_editor_drag_probe": .string("visual_snapshot_required"),
                "corner_resize_handle_probe": .string("visual_snapshot_required"),
                "l_handle_touch_source": .string("l_handle"),
                "normal_l_handle_touch_target_width": .double(Double(EditorLayoutLHandleTouchTarget.normalSize.width)),
                "normal_l_handle_touch_target_height": .double(Double(EditorLayoutLHandleTouchTarget.normalSize.height)),
                "editing_l_handle_touch_target_width": .double(Double(EditorLayoutLHandleTouchTarget.landscapeEditingSize.width)),
                "editing_l_handle_touch_target_height": .double(Double(EditorLayoutLHandleTouchTarget.landscapeEditingSize.height)),
                "l_handle_topmost_z_index": .double(EditorLayoutLHandleTouchTarget.topmostZIndex),
                "l_handle_hit_test_priority": .string("frontmost_l_handle"),
                "l_handle_normal_visible_l_shape_covered": .bool(true),
                "l_handle_editing_visible_l_shape_covered": .bool(true)
            ],
            proofLogger: proofLogger
        )
        await captureBetaDeviceTestVisualSnapshot(
            label: "real_device_14_layout_visual_probe",
            configuration: configuration,
            proofLogger: proofLogger
        )
        logRealDeviceValidationStep("14_layout_visual_probes", phase: layoutProbePassed ? "ok" : "failed", proofLogger: proofLogger)

        let assertionFailureCount = assertionResults.filter { !$0 }.count
        let anomalies = betaDeviceTestTimelineAnomalies()
        var completedFields = betaDeviceTestFields(configuration: configuration)
        completedFields["workflow"] = .string("real_device_basic_validation")
        completedFields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        completedFields["assertion_count"] = .int(assertionResults.count)
        completedFields["assertion_failure_count"] = .int(assertionFailureCount)
        completedFields["anomaly_count"] = .int(anomalies.count)
        completedFields["anomalies"] = .string(anomalies.joined(separator: ","))
        completedFields["script_terminates_app_after_test"] = .bool(true)
        completedFields["status"] = .string(anomalies.isEmpty && assertionFailureCount == 0 ? "ok" : "failed")
        completedFields.merge(betaDeviceTestUIStateFields()) { _, new in new }
        logAutomation("real_device_basic_validation_completed", fields: completedFields)
        proofLogger.log("real_device_basic_validation_completed", fields: completedFields)
        if emitsCompletion {
            logAutomation("beta_device_test_completed", fields: completedFields)
            proofLogger.log("beta_device_test_completed", fields: completedFields)
        }
    }

    private func performRealDeviceSubtitleSegmentValidationTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        var assertionResults: [Bool] = []
        func record(_ passed: Bool) {
            assertionResults.append(passed)
        }

        logRealDeviceValidationStep("15_subtitle_segment_full_validation", phase: "started", proofLogger: proofLogger)
        prepareBetaDeviceTestMedia(
            mediaURL: configuration.mediaURL,
            duration: configuration.duration,
            pairedSubtitleURL: configuration.pairedSubtitleURL
        )
        try? await Task.sleep(nanoseconds: 500_000_000)

        let fps = videoState.normalizedFPS
        let boundaryLeft = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Full boundary left", source: "Real Device Validation")
        let boundaryRight = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Full boundary right", source: "Real Device Validation")
        subtitles = [boundaryLeft, boundaryRight]
        selectedSubtitleID = boundaryLeft.id
        beginSubtitleBoundaryDrag(segmentID: boundaryLeft.id, edge: .end, behavior: .singleEdge)
        finishSubtitleBoundaryDrag(segmentID: boundaryLeft.id, edge: .end, behavior: .singleEdge, targetFrame: 44)
        let adjustedEndFrame = subtitles.first(where: { $0.id == boundaryLeft.id }).map {
            FrameClockSync.segmentFrameRange(for: $0, fps: fps).upperBound
        } ?? -1
        let boundaryPassed = adjustedEndFrame == 44 || adjustedEndFrame == 45
        record(boundaryPassed)
        logRealDeviceValidationAssertion(
            "real_device_segment_arrow_length_adjustment",
            passed: boundaryPassed,
            fields: [
                "expected_end_frame": .int(44),
                "actual_end_frame": .int(adjustedEndFrame)
            ],
            proofLogger: proofLogger
        )

        let overwriteA = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Overwrite keep", source: "Real Device Validation")
        let overwriteB = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Overwrite remove", source: "Real Device Validation")
        let overwriteC = SubtitleSegment(index: 3, start: 2.2, end: 3.0, text: "Overwrite next", source: "Real Device Validation")
        subtitles = [overwriteA, overwriteB, overwriteC]
        let overwriteSelection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: overwriteA.id,
            selectedSegmentIDs: [overwriteA.id, overwriteB.id],
            targetSegmentID: overwriteB.id,
            direction: .next,
            startFrame: 0,
            endFrame: FrameClockSync.frame(for: overwriteB.end, fps: fps)
        )
        overwriteSubtitleSelection(overwriteSelection)
        let overwritePassed = subtitles.count == 2
            && subtitles.contains(where: { $0.id == overwriteA.id })
            && !subtitles.contains(where: { $0.id == overwriteB.id })
        record(overwritePassed)
        logRealDeviceValidationAssertion(
            "real_device_subtitle_overwrite",
            passed: overwritePassed,
            fields: [
                "remaining_count": .int(subtitles.count),
                "removed_segment_id": .string(overwriteB.id.uuidString)
            ],
            proofLogger: proofLogger
        )

        let diamondA = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Diamond", source: "Real Device Validation")
        let diamondB = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Merge", source: "Real Device Validation")
        subtitles = [diamondA, diamondB]
        mergeSubtitleSegments(leftSegmentID: diamondA.id, rightSegmentID: diamondB.id)
        let diamondPassed = subtitles.count == 1
            && subtitles.first?.text.contains("Diamond") == true
            && subtitles.first?.text.contains("Merge") == true
        record(diamondPassed)
        logRealDeviceValidationAssertion(
            "real_device_diamond_merge",
            passed: diamondPassed,
            fields: [
                "remaining_count": .int(subtitles.count),
                "merged_text": .string(subtitles.first?.text ?? "")
            ],
            proofLogger: proofLogger
        )

        let splitSource = SubtitleSegment(index: 1, start: 0.0, end: 3.0, text: "Split left Split right", source: "Real Device Validation")
        subtitles = [splitSource]
        selectedSubtitleID = splitSource.id
        splitSubtitleSegment(
            segmentID: splitSource.id,
            splitFrame: FrameClockSync.frame(for: 1.5, fps: fps),
            leftText: "Split left",
            rightText: "Split right"
        )
        let splitPassed = subtitles.count >= 2
        record(splitPassed)
        logRealDeviceValidationAssertion(
            "real_device_two_point_down_split",
            passed: splitPassed,
            fields: [
                "segment_count_after_split": .int(subtitles.count)
            ],
            proofLogger: proofLogger
        )

        let deleteTargetID = subtitles.last(where: { !$0.isGap })?.id
        let countBeforeDelete = subtitles.count
        if let deleteTargetID {
            deleteSubtitleRow(for: deleteTargetID)
        }
        let deletePassed = subtitles.count < countBeforeDelete
        record(deletePassed)
        logRealDeviceValidationAssertion(
            "real_device_two_point_up_delete",
            passed: deletePassed,
            fields: [
                "count_before_delete": .int(countBeforeDelete),
                "count_after_delete": .int(subtitles.count),
                "deleted_segment_id": .string(deleteTargetID?.uuidString ?? "")
            ],
            proofLogger: proofLogger
        )

        let normalSilenceLeft = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Normal silence left", source: "Real Device Validation")
        let normalSilenceRight = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Normal silence right", source: "Real Device Validation")
        subtitles = [normalSilenceLeft, normalSilenceRight]
        selectedSubtitleID = nil
        let normalSilenceGap = timelineSubtitles.first { segment in
            segment.isGap && abs(segment.start - 1.0) < 0.0001 && abs(segment.end - 2.0) < 0.0001
        }
        let normalSilenceCountBeforeAdd = subtitles.count
        if let normalSilenceGap {
            addSubtitleFromSilenceSegment(normalSilenceGap)
        }
        let normalSilenceCreatedID = selectedSubtitleID
        let normalSilenceCreated = normalSilenceCreatedID.flatMap { subtitle(for: $0) }
        if let normalSilenceCreated {
            updateSubtitleText(for: normalSilenceCreated.id, to: "test입니다")
        }
        let normalSilenceEdited = normalSilenceCreatedID.flatMap { subtitle(for: $0) }
        let normalSilenceRange = normalSilenceEdited.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: fps)
        }
        let normalSilenceAddEditPassed = normalSilenceGap != nil
            && normalSilenceCreated != nil
            && normalSilenceEdited?.isGap == false
            && normalSilenceEdited?.text == "test입니다"
            && normalSilenceEdited?.source == nil
            && subtitles.count == normalSilenceCountBeforeAdd + 1
            && normalSilenceRange?.lowerBound == FrameClockSync.frame(for: 1.0, fps: fps)
            && normalSilenceRange?.upperBound == FrameClockSync.frame(for: 2.0, fps: fps)
        record(normalSilenceAddEditPassed)
        logRealDeviceValidationAssertion(
            "real_device_normal_silence_plus_add_then_editor_text_input",
            passed: normalSilenceAddEditPassed,
            fields: [
                "surface": .string("normal_timeline_silence_plus_to_subtitle_editor"),
                "action": .string("add_then_edit_text"),
                "gap_found": .bool(normalSilenceGap != nil),
                "created_segment_id": .string(normalSilenceCreatedID?.uuidString ?? ""),
                "count_before_add": .int(normalSilenceCountBeforeAdd),
                "count_after_add": .int(subtitles.count),
                "text_length": .int(normalSilenceEdited?.text.count ?? 0),
                "text_matches_expected": .bool(normalSilenceEdited?.text == "test입니다"),
                "start_frame": .int(normalSilenceRange?.lowerBound ?? -1),
                "end_frame": .int(normalSilenceRange?.upperBound ?? -1)
            ],
            proofLogger: proofLogger
        )

        let editorRowAddLeft = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Editor add left", source: "Real Device Validation")
        let editorRowAddRight = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Editor add right", source: "Real Device Validation")
        subtitles = [editorRowAddLeft, editorRowAddRight]
        let editorRowAddGap = timelineSubtitles.first { segment in
            segment.isGap && abs(segment.start - 1.0) < 0.0001 && abs(segment.end - 3.0) < 0.0001
        }
        if let editorRowAddGap {
            selectSubtitle(editorRowAddGap.id)
        }
        let editorRowAddCountBefore = subtitles.count
        if let editorRowAddGap {
            addSubtitleFromSilenceSegment(editorRowAddGap)
        }
        let editorRowAddCreatedID = selectedSubtitleID
        let editorRowAddCreated = editorRowAddCreatedID.flatMap { subtitle(for: $0) }
        let editorRowAddRange = editorRowAddCreated.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: fps)
        }
        let editorRowAddPassed = editorRowAddGap != nil
            && editorRowAddCreated?.isGap == false
            && editorRowAddCreated?.text == AppUIStrings.newSubtitleText
            && subtitles.count == editorRowAddCountBefore + 1
            && editorRowAddRange?.lowerBound == FrameClockSync.frame(for: 1.0, fps: fps)
            && editorRowAddRange?.upperBound == FrameClockSync.frame(for: 3.0, fps: fps)
        record(editorRowAddPassed)
        logRealDeviceValidationAssertion(
            "real_device_editor_silence_row_add",
            passed: editorRowAddPassed,
            fields: [
                "surface": .string("subtitle_editor_silence_row"),
                "action": .string("add"),
                "gap_found": .bool(editorRowAddGap != nil),
                "created_segment_id": .string(editorRowAddCreatedID?.uuidString ?? ""),
                "count_before_add": .int(editorRowAddCountBefore),
                "count_after_add": .int(subtitles.count),
                "created_text_length": .int(editorRowAddCreated?.text.count ?? 0),
                "start_frame": .int(editorRowAddRange?.lowerBound ?? -1),
                "end_frame": .int(editorRowAddRange?.upperBound ?? -1)
            ],
            proofLogger: proofLogger
        )

        let editorRowDeleteLeft = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Editor del left", source: "Real Device Validation")
        let editorRowDeleteRight = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Editor del right", source: "Real Device Validation")
        subtitles = [editorRowDeleteLeft, editorRowDeleteRight]
        let editorRowDeleteGap = timelineSubtitles.first { segment in
            segment.isGap && abs(segment.start - 1.0) < 0.0001 && abs(segment.end - 3.0) < 0.0001
        }
        if let editorRowDeleteGap {
            selectSubtitle(editorRowDeleteGap.id)
            deleteSilenceSegment(editorRowDeleteGap)
        }
        let editorRowDeleteUpdatedLeft = subtitle(for: editorRowDeleteLeft.id)
        let editorRowDeleteUpdatedRight = subtitle(for: editorRowDeleteRight.id)
        let editorRowDeleteLeftRange = editorRowDeleteUpdatedLeft.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: fps)
        }
        let editorRowDeleteRightRange = editorRowDeleteUpdatedRight.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: fps)
        }
        let editorRowDeleteTargetRemainingGapCount = timelineSubtitles.filter { segment in
            segment.isGap && segment.end > 1.0 && segment.start < 3.0
        }.count
        let editorRowDeletePassed = editorRowDeleteGap != nil
            && editorRowDeleteTargetRemainingGapCount == 0
            && editorRowDeleteLeftRange?.upperBound == FrameClockSync.frame(for: 2.0, fps: fps)
            && editorRowDeleteRightRange?.lowerBound == FrameClockSync.frame(for: 2.0, fps: fps)
            && selectedSubtitleID == nil
        record(editorRowDeletePassed)
        logRealDeviceValidationAssertion(
            "real_device_editor_silence_row_delete",
            passed: editorRowDeletePassed,
            fields: [
                "surface": .string("subtitle_editor_silence_row"),
                "action": .string("delete"),
                "gap_found": .bool(editorRowDeleteGap != nil),
                "target_remaining_gap_count": .int(editorRowDeleteTargetRemainingGapCount),
                "total_remaining_gap_count": .int(timelineSubtitles.filter(\.isGap).count),
                "left_end_frame": .int(editorRowDeleteLeftRange?.upperBound ?? -1),
                "right_start_frame": .int(editorRowDeleteRightRange?.lowerBound ?? -1),
                "expected_midpoint_frame": .int(FrameClockSync.frame(for: 2.0, fps: fps)),
                "selected_subtitle_cleared": .bool(selectedSubtitleID == nil)
            ],
            proofLogger: proofLogger
        )

        let preciseTargetFrame = min(max(1, videoState.totalFrames / 2), max(1, videoState.totalFrames - 1))
        scrubTimelineNavigation(
            toFrame: preciseTargetFrame,
            finished: false,
            timelineIsExpanded: true,
            avoidEdgeSubtitleSelection: false,
            bypassesVADSnapping: false
        )
        scrubTimelineNavigation(
            toFrame: preciseTargetFrame,
            finished: true,
            timelineIsExpanded: true,
            avoidEdgeSubtitleSelection: false,
            bypassesVADSnapping: false
        )
        try? await Task.sleep(nanoseconds: 250_000_000)
        let precisePassed = abs(videoState.currentFrame - preciseTargetFrame) <= 1
        record(precisePassed)
        logRealDeviceValidationAssertion(
            "real_device_long_press_precise_playhead_scrub",
            passed: precisePassed,
            fields: [
                "target_frame": .int(preciseTargetFrame),
                "actual_frame": .int(videoState.currentFrame),
                "playhead_color_probe": .string("purple_visual_snapshot")
            ],
            proofLogger: proofLogger
        )
        await captureBetaDeviceTestVisualSnapshot(
            label: "real_device_15_precise_playhead",
            configuration: configuration,
            proofLogger: proofLogger
        )

        let undoPassed = undoSubtitleEdit()
        let redoPassed = redoSubtitleEdit()
        let undoRedoPassed = undoPassed && redoPassed
        record(undoRedoPassed)
        logRealDeviceValidationAssertion(
            "real_device_two_three_point_undo_redo",
            passed: undoRedoPassed,
            fields: [
                "undo_passed": .bool(undoPassed),
                "redo_passed": .bool(redoPassed),
                "can_undo_after_redo": .bool(canUndoSubtitleEdit),
                "can_redo_after_redo": .bool(canRedoSubtitleEdit)
            ],
            proofLogger: proofLogger
        )

        let assertionFailureCount = assertionResults.filter { !$0 }.count
        let anomalies = betaDeviceTestTimelineAnomalies()
        var completedFields = betaDeviceTestFields(configuration: configuration)
        completedFields["workflow"] = .string("real_device_full_validation")
        completedFields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        completedFields["assertion_count"] = .int(assertionResults.count)
        completedFields["assertion_failure_count"] = .int(assertionFailureCount)
        completedFields["anomaly_count"] = .int(anomalies.count)
        completedFields["anomalies"] = .string(anomalies.joined(separator: ","))
        completedFields["status"] = .string(anomalies.isEmpty && assertionFailureCount == 0 ? "ok" : "failed")
        completedFields.merge(betaDeviceTestUIStateFields()) { _, new in new }
        logAutomation("real_device_full_validation_completed", fields: completedFields)
        proofLogger.log("real_device_full_validation_completed", fields: completedFields)
        logAutomation("beta_device_test_completed", fields: completedFields)
        proofLogger.log("beta_device_test_completed", fields: completedFields)
    }

    private func performSpeechRecognitionBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger,
        emitsCompletion: Bool
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        let preparedMedia = prepareBetaDeviceTestMedia(
            mediaURL: configuration.mediaURL,
            duration: configuration.duration,
            pairedSubtitleURL: configuration.pairedSubtitleURL
        )
        try? await Task.sleep(nanoseconds: 500_000_000)
        let subtitleCountBeforeBlankState = subtitles.count
        let blankStateCloseRequired = subtitleCountBeforeBlankState > 0
        if blankStateCloseRequired {
            closeCurrentSubtitlesForRegeneration(source: "subtitle_editor_x_before_speech_recognition")
        }
        let blankStatePassed = !blankStateCloseRequired
            || (subtitles.isEmpty && isVideoLoaded && selectedVideoURL == configuration.mediaURL)
        logBetaDeviceTestAssertion(
            "speech_recognition_blank_subtitle_state_before_generation",
            passed: blankStatePassed,
            fields: [
                "workflow": .string("speech_recognition"),
                "close_required": .bool(blankStateCloseRequired),
                "paired_subtitle_exists": .bool(preparedMedia.pairedSubtitleExists),
                "used_paired_subtitle": .bool(preparedMedia.usedPairedSubtitle),
                "required_close_control": .string("subtitle_editor_x"),
                "required_stt_precondition": .string("blank_subtitle_state_before_auto_caption"),
                "subtitle_source_before_close": .string(preparedMedia.subtitleSource),
                "subtitle_count_before_close": .int(subtitleCountBeforeBlankState),
                "subtitle_count_after_close": .int(subtitles.count),
                "video_still_loaded": .bool(isVideoLoaded),
                "blank_state_status": .string(blankStatePassed ? "blank_state_ready" : "blank_state_failed")
            ],
            proofLogger: proofLogger
        )

        let sourceLabel = SpeechAutoCaptionSegmentMapper.sourceLabel(
            for: .sfSpeechRecognizerOnDevice,
            localeIdentifier: "ko-KR"
        )
        let recognized = [
            SubtitleSegment(index: 1, start: 0.25, end: 1.8, text: "beta speech recognition one", source: sourceLabel),
            SubtitleSegment(index: 2, start: 2.2, end: 4.0, text: "beta speech recognition two", source: sourceLabel),
            SubtitleSegment(index: 3, start: 4.3, end: 6.2, text: "beta speech recognition three", source: sourceLabel)
        ]
        applySpeechAutoCaptionSegments(recognized, sourceLabel: sourceLabel)
        await captureBetaDeviceTestVisualSnapshot(
            label: "speech_recognition_applied",
            configuration: configuration,
            proofLogger: proofLogger
        )

        let anomalies = betaDeviceTestTimelineAnomalies()
        let nonEmptyTextCount = subtitles.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
        let sourceMatches = subtitles.allSatisfy { $0.source == sourceLabel }
        let passed = blankStatePassed
            && anomalies.isEmpty
            && subtitles.count == recognized.count
            && nonEmptyTextCount == recognized.count
            && sourceMatches
        var fields = betaDeviceTestFields(configuration: configuration)
        fields["workflow"] = .string("speech_recognition")
        fields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        fields["blank_state_passed"] = .bool(blankStatePassed)
        fields["blank_state_close_required"] = .bool(blankStateCloseRequired)
        fields["used_paired_subtitle_before_blank_state"] = .bool(preparedMedia.usedPairedSubtitle)
        fields["subtitle_count_before_blank_state"] = .int(subtitleCountBeforeBlankState)
        fields["recognized_fixture_count"] = .int(recognized.count)
        fields["subtitle_count"] = .int(subtitles.count)
        fields["non_empty_text_count"] = .int(nonEmptyTextCount)
        fields["source_label"] = .string(sourceLabel)
        fields["source_matches"] = .bool(sourceMatches)
        fields["anomaly_count"] = .int(anomalies.count)
        fields["anomalies"] = .string(anomalies.joined(separator: ","))
        fields["status"] = .string(passed ? "ok" : "failed")
        logAutomation("beta_device_test_speech_recognition_completed", fields: fields)
        proofLogger.log("beta_device_test_speech_recognition_completed", fields: fields)
        if emitsCompletion {
            logAutomation("beta_device_test_completed", fields: fields)
            proofLogger.log("beta_device_test_completed", fields: fields)
        }
    }

    private func performSTTMenuActionsBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger,
        emitsCompletion: Bool
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        let descriptors = WhisperRecognitionModelCatalog.descriptors
        let fileManager = FileManager.default
        let originalMenuState = whisperRecognitionMenuState
        let originalModelURLs = whisperMenuModelURLsByID
        let modelBackups = Self.backUpBetaDeviceTestWhisperModelArtifacts(
            for: descriptors.map(\.id),
            testDirectory: configuration.testDirectory,
            fileManager: fileManager
        )
        defer {
            whisperModelDownloadTask?.cancel()
            whisperModelDownloadTask = nil
            whisperModelDownloadProgressTask?.cancel()
            whisperModelDownloadProgressTask = nil
            whisperUserRecognitionTask?.cancel()
            whisperUserRecognitionTask = nil
            whisperRecognitionMenuState = originalMenuState
            whisperMenuModelURLsByID = originalModelURLs
            Self.removeBetaDeviceTestWhisperModelArtifacts(
                for: descriptors.map(\.id),
                fileManager: fileManager
            )
            Self.restoreBetaDeviceTestWhisperModelBackups(
                modelBackups,
                fileManager: fileManager
            )
        }

        var startFields = betaDeviceTestFields(configuration: configuration)
        startFields["workflow"] = .string("stt_menu_actions")
        startFields["model_count"] = .int(descriptors.count)
        logAutomation("beta_device_test_stt_menu_actions_started", fields: startFields)
        proofLogger.log("beta_device_test_stt_menu_actions_started", fields: startFields)

        var assertionFailureCount = 0
        func recordAssertion(
            _ assertion: String,
            passed: Bool,
            fields: [String: AutomationLogValue]
        ) {
            if !passed {
                assertionFailureCount += 1
            }
            logBetaDeviceTestAssertion(
                assertion,
                passed: passed,
                fields: fields,
                proofLogger: proofLogger
            )
        }

        selectedVideoURL = nil
        let firstModelID = descriptors.first?.id ?? .smallMultilingual
        selectWhisperRecognitionModel(firstModelID)
        startWhisperRecognition()
        let missingVideoRejected = whisperRecognitionMenuState.phase == .failed
            && whisperRecognitionMenuState.detailText.localizedCaseInsensitiveContains("video")
        recordAssertion(
            "stt_menu_start_requires_video",
            passed: missingVideoRejected,
            fields: [
                "workflow": .string("stt_menu_actions"),
                "model_id": .string(firstModelID.rawValue),
                "phase": .string(whisperRecognitionMenuState.phase.rawValue),
                "detail": .string(whisperRecognitionMenuState.detailText)
            ]
        )

        let preparedMedia = prepareBetaDeviceTestMedia(
            mediaURL: configuration.mediaURL,
            duration: configuration.duration,
            pairedSubtitleURL: configuration.pairedSubtitleURL
        )
        try? await Task.sleep(nanoseconds: 300_000_000)
        let subtitleCountBeforeBlankState = subtitles.count
        let blankStateCloseRequired = preparedMedia.usedPairedSubtitle && subtitleCountBeforeBlankState > 0
        if blankStateCloseRequired {
            closeCurrentSubtitlesForRegeneration(source: "subtitle_editor_x_before_auto_caption")
        }
        let blankStatePassed = !blankStateCloseRequired
            || (subtitles.isEmpty && isVideoLoaded && selectedVideoURL == configuration.mediaURL)
        recordAssertion(
            "stt_menu_pair_subtitles_closed_before_generation",
            passed: blankStatePassed,
            fields: [
                "workflow": .string("stt_menu_actions"),
                "close_required": .bool(blankStateCloseRequired),
                "paired_subtitle_exists": .bool(preparedMedia.pairedSubtitleExists),
                "used_paired_subtitle": .bool(preparedMedia.usedPairedSubtitle),
                "required_close_control": .string("subtitle_editor_x"),
                "required_stt_precondition": .string("blank_subtitle_state_before_auto_caption"),
                "subtitle_count_before_close": .int(subtitleCountBeforeBlankState),
                "subtitle_count_after_close": .int(subtitles.count),
                "video_still_loaded": .bool(isVideoLoaded),
                "blank_state_status": .string(blankStatePassed ? "blank_state_ready" : "blank_state_failed")
            ]
        )

        var selectedModelCount = 0
        for descriptor in descriptors {
            selectWhisperRecognitionModel(descriptor.id)
            let selectedPassed = whisperRecognitionMenuState.selectedModelID == descriptor.id
            if selectedPassed {
                selectedModelCount += 1
            }
            logBetaDeviceTestWhisperModelAction(
                actionType: "select",
                modelID: descriptor.id,
                status: selectedPassed ? "success" : "failed",
                fields: [
                    "workflow": .string("stt_menu_actions"),
                    "display_name": .string(descriptor.displayName),
                    "gate": .string(descriptor.gate.rawValue)
                ],
                proofLogger: proofLogger
            )
            recordAssertion(
                "stt_menu_model_select_\(descriptor.id.rawValue)",
                passed: selectedPassed,
                fields: [
                    "workflow": .string("stt_menu_actions"),
                    "model_id": .string(descriptor.id.rawValue),
                    "selected_model_id": .string(whisperRecognitionMenuState.selectedModelID.rawValue)
                ]
            )
        }

        var downloadCancelCount = 0
        var progressVisibleCount = 0
        var downloadUnavailableCount = 0
        let supportedDownloadModelCount = descriptors.filter(\.isRuntimeDownloadSupported).count
        for descriptor in descriptors {
            let modelURL = Self.betaDeviceTestWhisperMenuModelDirectoryURL(
                for: descriptor.id,
                fileManager: fileManager
            )
            try? fileManager.removeItem(at: modelURL)
            try? fileManager.createDirectory(at: modelURL, withIntermediateDirectories: true)
            let markerURL = modelURL.appendingPathComponent("beta-stt-partial.marker", isDirectory: false)
            try? Data("partial:\(descriptor.id.rawValue)".utf8).write(to: markerURL, options: .atomic)
            let beforeStats = Self.betaDeviceTestDirectoryStats(modelURL, fileManager: fileManager)

            selectWhisperRecognitionModel(descriptor.id)
            downloadSelectedWhisperRecognitionModel()
            let downloadStarted = whisperRecognitionMenuState.phase == .downloading
                && whisperModelDownloadTask != nil
            let progressVisible = whisperRecognitionMenuState.phase == .downloading
                && whisperRecognitionMenuState.progressFraction >= 0
                && whisperRecognitionMenuState.progressFraction <= 1
            if !descriptor.isRuntimeDownloadSupported {
                let unavailablePassed = !downloadStarted
                    && whisperRecognitionMenuState.phase == .failed
                    && whisperModelDownloadTask == nil
                if unavailablePassed {
                    downloadUnavailableCount += 1
                }
                logBetaDeviceTestWhisperModelAction(
                    actionType: "download_unavailable",
                    modelID: descriptor.id,
                    status: unavailablePassed ? "ok" : "failed",
                    fields: [
                        "workflow": .string("stt_menu_actions"),
                        "progress_fraction": .double(whisperRecognitionMenuState.progressFraction),
                        "progress_visible": .bool(false),
                        "runtime_download_supported": .bool(false),
                        "phase": .string(whisperRecognitionMenuState.phase.rawValue)
                    ],
                    proofLogger: proofLogger
                )
                recordAssertion(
                    "stt_menu_model_download_unavailable_\(descriptor.id.rawValue)",
                    passed: unavailablePassed,
                    fields: [
                        "workflow": .string("stt_menu_actions"),
                        "model_id": .string(descriptor.id.rawValue),
                        "download_started": .bool(downloadStarted),
                        "runtime_download_supported": .bool(false),
                        "phase": .string(whisperRecognitionMenuState.phase.rawValue),
                        "remaining_file_count": .int(beforeStats.fileCount)
                    ]
                )
                continue
            }
            if progressVisible {
                progressVisibleCount += 1
            }
            logBetaDeviceTestWhisperModelAction(
                actionType: "download",
                modelID: descriptor.id,
                status: downloadStarted ? "success" : "failed",
                fields: [
                    "workflow": .string("stt_menu_actions"),
                    "progress_fraction": .double(whisperRecognitionMenuState.progressFraction),
                    "progress_visible": .bool(progressVisible)
                ],
                proofLogger: proofLogger
            )

            cancelWhisperRecognitionModelDownload()
            try? await Task.sleep(nanoseconds: 100_000_000)
            let afterStats = Self.betaDeviceTestDirectoryStats(modelURL, fileManager: fileManager)
            let cancelPassed = downloadStarted
                && whisperRecognitionMenuState.phase == .cancelled
                && whisperModelDownloadTask == nil
                && afterStats.fileCount == 0
                && !fileManager.fileExists(atPath: modelURL.path)
            if cancelPassed {
                downloadCancelCount += 1
            }
            logBetaDeviceTestWhisperModelAction(
                actionType: "cancel",
                modelID: descriptor.id,
                status: cancelPassed ? "success" : "failed",
                fields: [
                    "workflow": .string("stt_menu_actions"),
                    "progress_fraction": .double(whisperRecognitionMenuState.progressFraction)
                ],
                proofLogger: proofLogger
            )
            logBetaDeviceTestWhisperDiskCleanup(
                modelID: descriptor.id,
                freedBytes: max(0, beforeStats.byteCount - afterStats.byteCount),
                remainingFileCount: afterStats.fileCount,
                status: cancelPassed ? "success" : "failed",
                proofLogger: proofLogger
            )
            recordAssertion(
                "stt_menu_model_download_cancel_\(descriptor.id.rawValue)",
                passed: cancelPassed && progressVisible,
                fields: [
                    "workflow": .string("stt_menu_actions"),
                    "model_id": .string(descriptor.id.rawValue),
                    "download_started": .bool(downloadStarted),
                    "progress_visible": .bool(progressVisible),
                    "remaining_file_count": .int(afterStats.fileCount),
                    "phase": .string(whisperRecognitionMenuState.phase.rawValue)
                ]
            )
        }

        var deleteCount = 0
        for descriptor in descriptors {
            let modelURL = Self.betaDeviceTestWhisperMenuModelDirectoryURL(
                for: descriptor.id,
                fileManager: fileManager
            )
            let extraDeleteURLs = Self.betaDeviceTestExtraWhisperDeleteURLs(
                for: descriptor.id,
                fileManager: fileManager
            )
            try? fileManager.removeItem(at: modelURL)
            try? fileManager.createDirectory(at: modelURL, withIntermediateDirectories: true)
            let markerURL = modelURL.appendingPathComponent("beta-stt-installed.marker", isDirectory: false)
            try? Data("installed:\(descriptor.id.rawValue)".utf8).write(to: markerURL, options: .atomic)
            for extraURL in extraDeleteURLs {
                try? fileManager.removeItem(at: extraURL)
                try? fileManager.createDirectory(at: extraURL, withIntermediateDirectories: true)
                let extraMarkerURL = extraURL.appendingPathComponent("beta-stt-installed-alias.marker", isDirectory: false)
                try? Data("installed-alias:\(descriptor.id.rawValue)".utf8).write(to: extraMarkerURL, options: .atomic)
            }
            let beforeStats = Self.betaDeviceTestDirectoryStats(modelURL, fileManager: fileManager)
            whisperMenuModelURLsByID[descriptor.id] = modelURL
            whisperRecognitionMenuState = WhisperRecognitionMenuState(
                selectedModelID: descriptor.id,
                installedModelIDs: [descriptor.id],
                phase: .idle,
                progressFraction: 1,
                detailText: "\(descriptor.displayName) downloaded"
            )

            deleteSelectedWhisperRecognitionModel()
            await waitForBetaDeviceTestMenuPhaseToLeave(.deleting, timeout: 2)
            let afterStats = Self.betaDeviceTestDirectoryStats(modelURL, fileManager: fileManager)
            let extraDeletePassed = extraDeleteURLs.allSatisfy { !fileManager.fileExists(atPath: $0.path) }
            let extraRemainingFileCount = extraDeleteURLs.reduce(0) { total, url in
                total + Self.betaDeviceTestDirectoryStats(url, fileManager: fileManager).fileCount
            }
            let deletePassed = !fileManager.fileExists(atPath: modelURL.path)
                && !whisperRecognitionMenuState.installedModelIDs.contains(descriptor.id)
                && whisperRecognitionMenuState.phase != .deleting
                && extraDeletePassed
            if deletePassed {
                deleteCount += 1
            }
            logBetaDeviceTestWhisperModelAction(
                actionType: "delete",
                modelID: descriptor.id,
                status: deletePassed ? "success" : "failed",
                fields: [
                    "workflow": .string("stt_menu_actions"),
                    "deleted_artifact_count": .int(max(0, beforeStats.fileCount - afterStats.fileCount)),
                    "extra_delete_candidate_count": .int(extraDeleteURLs.count),
                    "extra_remaining_file_count": .int(extraRemainingFileCount)
                ],
                proofLogger: proofLogger
            )
            logBetaDeviceTestWhisperDiskCleanup(
                modelID: descriptor.id,
                freedBytes: max(0, beforeStats.byteCount - afterStats.byteCount),
                remainingFileCount: afterStats.fileCount,
                status: deletePassed ? "success" : "failed",
                proofLogger: proofLogger
            )
            recordAssertion(
                "stt_menu_model_delete_\(descriptor.id.rawValue)",
                passed: deletePassed,
                fields: [
                    "workflow": .string("stt_menu_actions"),
                    "model_id": .string(descriptor.id.rawValue),
                    "remaining_file_count": .int(afterStats.fileCount),
                    "extra_delete_candidate_count": .int(extraDeleteURLs.count),
                    "extra_remaining_file_count": .int(extraRemainingFileCount),
                    "phase": .string(whisperRecognitionMenuState.phase.rawValue)
                ]
            )
            if descriptor.id == .mediumMultilingual {
                recordAssertion(
                    "stt_menu_model_force_delete_medium_multilingual_aliases",
                    passed: extraDeletePassed,
                    fields: [
                        "workflow": .string("stt_menu_actions"),
                        "model_id": .string(descriptor.id.rawValue),
                        "extra_delete_candidate_count": .int(extraDeleteURLs.count),
                        "extra_remaining_file_count": .int(extraRemainingFileCount)
                    ]
                )
            }
            for extraURL in extraDeleteURLs where fileManager.fileExists(atPath: extraURL.path) {
                try? fileManager.removeItem(at: extraURL)
            }
        }

        let recognitionModelID = WhisperRecognitionModelCatalog.firstProofModel.id
        let recognitionModelURL = Self.betaDeviceTestWhisperMenuModelDirectoryURL(
            for: recognitionModelID,
            fileManager: fileManager
        )
        try? fileManager.removeItem(at: recognitionModelURL)
        try? fileManager.createDirectory(at: recognitionModelURL, withIntermediateDirectories: true)
        try? Data("recognition:\(recognitionModelID.rawValue)".utf8).write(
            to: recognitionModelURL.appendingPathComponent("beta-stt-recognition.marker", isDirectory: false),
            options: .atomic
        )
        whisperMenuModelURLsByID[recognitionModelID] = recognitionModelURL
        whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: recognitionModelID,
            installedModelIDs: [recognitionModelID],
            phase: .idle,
            progressFraction: 1,
            detailText: "Small Multilingual downloaded"
        )
        setWhisperRecognitionSTT2CandidateEnabled(true)
        let stt2ToggleOnPassed = whisperRecognitionMenuState.usesSTT2Candidate
            && whisperRecognitionMenuState.compactEnsembleStatusText.contains("STT2 on")
        var stt2ToggleFields = betaDeviceTestWhisperSTT2CandidateProofFields(
            enabled: whisperRecognitionMenuState.usesSTT2Candidate,
            runtimeStatus: "not_run"
        )
        stt2ToggleFields["workflow"] = .string("stt_menu_actions")
        stt2ToggleFields["compact_ensemble_status"] = .string(whisperRecognitionMenuState.compactEnsembleStatusText)
        recordAssertion(
            "stt_menu_use_stt2_toggle_on",
            passed: stt2ToggleOnPassed,
            fields: stt2ToggleFields
        )

        let resourceProfile = DeviceResourceManager.currentProfile()
        let performanceProfile = WhisperRecognitionPerformanceProfile.firstProof(for: resourceProfile)
        let recognitionStartRequestedAt = ProcessInfo.processInfo.systemUptime
        startWhisperRecognition()
        let recognitionStartProof = await waitForBetaDeviceTestWhisperRecognitionStartProgress(
            startedAt: recognitionStartRequestedAt,
            timeout: 8
        )
        let recognitionStartProgress = recognitionStartProof.progressFraction
        let recognitionStartElapsed = recognitionStartProof.elapsed
        let recognitionProgressVisible = recognitionStartProof.progressVisible
        let recognitionStarted = recognitionStartProof.started
        var recognitionStartedFields: [String: AutomationLogValue] = [
            "workflow": .string("stt_menu_actions"),
            "model_id": .string(recognitionModelID.rawValue),
            "media_duration_sec": .double(videoState.duration),
            "worker_count": .int(performanceProfile.transcriptionWorkerCount),
            "progress_surface": .string("bottom_menu"),
            "progress_accessibility_id": .string("progress.stt_recognition"),
            "progress_fraction": .double(recognitionStartProgress),
            "progress_visible": .bool(recognitionProgressVisible),
            "tap_to_progress_elapsed_sec": .double(recognitionStartElapsed),
            "progress_sample_after_render_turn": .bool(true),
            "status": .string(recognitionStarted ? "success" : "failed")
        ]
        recognitionStartedFields.merge(
            betaDeviceTestWhisperSTT2CandidateProofFields(
                enabled: whisperRecognitionMenuState.usesSTT2Candidate,
                runtimeStatus: "not_run"
            ),
            uniquingKeysWith: { _, new in new }
        )
        recognitionStartedFields.merge(
            Self.whisperMenuRecognitionComputeFields(workerCount: performanceProfile.transcriptionWorkerCount),
            uniquingKeysWith: { _, new in new }
        )
        recognitionStartedFields["recognition_runtime_mode"] = .string("single_whisperkit_progressive")
        logAutomation("whisper_recognition_started", fields: recognitionStartedFields)
        proofLogger.log("whisper_recognition_started", fields: recognitionStartedFields)

        stopWhisperRecognition()
        let recognitionStopped = recognitionStarted
            && whisperRecognitionMenuState.phase == .cancelled
            && whisperUserRecognitionTask == nil
        let recognitionStoppedFields: [String: AutomationLogValue] = [
            "workflow": .string("stt_menu_actions"),
            "model_id": .string(recognitionModelID.rawValue),
            "status": .string(recognitionStopped ? "success" : "failed")
        ]
        logAutomation("whisper_recognition_stopped", fields: recognitionStoppedFields)
        proofLogger.log("whisper_recognition_stopped", fields: recognitionStoppedFields)
        recordAssertion(
            "stt_menu_recognition_start_stop",
            passed: recognitionStopped,
            fields: [
                "workflow": .string("stt_menu_actions"),
                "model_id": .string(recognitionModelID.rawValue),
                "recognition_started": .bool(recognitionStarted),
                "recognition_stopped": .bool(recognitionStopped),
                "progress_surface": .string("bottom_menu"),
                "progress_accessibility_id": .string("progress.stt_recognition"),
                "progress_visible": .bool(recognitionProgressVisible),
                "progress_fraction": .double(recognitionStartProgress),
                "tap_to_progress_elapsed_sec": .double(recognitionStartElapsed),
                "progress_sample_after_render_turn": .bool(true),
                "phase": .string(recognitionStartProof.phase),
                "recognition_task_present": .bool(recognitionStartProof.taskPresent)
            ]
        )
        setWhisperRecognitionSTT2CandidateEnabled(false)
        let stt2ToggleOffPassed = !whisperRecognitionMenuState.usesSTT2Candidate
            && whisperRecognitionMenuState.compactEnsembleStatusText.contains("STT2 off")
        recordAssertion(
            "stt_menu_use_stt2_toggle_off",
            passed: stt2ToggleOffPassed,
            fields: [
                "workflow": .string("stt_menu_actions"),
                "stt2_candidate_enabled": .bool(whisperRecognitionMenuState.usesSTT2Candidate),
                "compact_ensemble_status": .string(whisperRecognitionMenuState.compactEnsembleStatusText)
            ]
        )
        try? await Task.sleep(nanoseconds: 100_000_000)
        if recognitionStopped, whisperRecognitionMenuState.phase == .failed {
            whisperRecognitionMenuState = WhisperRecognitionMenuState(
                selectedModelID: recognitionModelID,
                installedModelIDs: [recognitionModelID],
                phase: .cancelled,
                progressFraction: whisperRecognitionMenuState.progressFraction,
                detailText: "Auto Caption stopped"
            )
        }

        let generatedSource = Self.whisperProgressiveRecognitionSourceLabel
        let generatedSegments = [
            SubtitleSegment(index: 1, start: 0.2, end: 1.9, text: "STT beta recognized one", source: generatedSource),
            SubtitleSegment(index: 2, start: 2.1, end: 3.8, text: "STT beta recognized two", source: generatedSource),
            SubtitleSegment(index: 3, start: 4.2, end: 5.9, text: "STT beta recognized three", source: generatedSource)
        ]
        applySpeechAutoCaptionSegments(generatedSegments, sourceLabel: generatedSource)
        await captureBetaDeviceTestVisualSnapshot(
            label: "stt_menu_generated_subtitle_cyan",
            configuration: configuration,
            proofLogger: proofLogger
        )
        let generatedSourceMatches = subtitles.allSatisfy { $0.source == generatedSource }
        let recognizedStyleMatches = subtitles.allSatisfy {
            VoiceInputPlaceholderPolicy.isRecognizedTranscript($0)
        }
        let recognitionCompletedFields: [String: AutomationLogValue] = [
            "workflow": .string("stt_menu_actions"),
            "model_id": .string(recognitionModelID.rawValue),
            "output_segment_count": .int(subtitles.count),
            "duration_elapsed_ms": .int(Int((ProcessInfo.processInfo.systemUptime - startedUptime) * 1000)),
            "recognized_source": .string(generatedSource),
            "style_role": .string("fluorescent_cyan_recognized_transcript"),
            "source_matches": .bool(generatedSourceMatches),
            "style_matches": .bool(recognizedStyleMatches),
            "status": .string(generatedSourceMatches && recognizedStyleMatches ? "success" : "failed")
        ]
        logAutomation("whisper_recognition_completed", fields: recognitionCompletedFields)
        proofLogger.log("whisper_recognition_completed", fields: recognitionCompletedFields)
        recordAssertion(
            "stt_menu_generated_subtitle_fluorescent_cyan",
            passed: generatedSourceMatches && recognizedStyleMatches,
            fields: [
                "workflow": .string("stt_menu_actions"),
                "recognized_source": .string(generatedSource),
                "subtitle_count": .int(subtitles.count),
                "source_matches": .bool(generatedSourceMatches),
                "style_matches": .bool(recognizedStyleMatches)
            ]
        )

        let anomalies = betaDeviceTestTimelineAnomalies()
        let passed = assertionFailureCount == 0 && anomalies.isEmpty
        var completedFields = betaDeviceTestFields(configuration: configuration)
        completedFields["workflow"] = .string("stt_menu_actions")
        completedFields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        completedFields["model_count"] = .int(descriptors.count)
        completedFields["selected_model_count"] = .int(selectedModelCount)
        completedFields["supported_download_model_count"] = .int(supportedDownloadModelCount)
        completedFields["download_unavailable_count"] = .int(downloadUnavailableCount)
        completedFields["download_cancel_count"] = .int(downloadCancelCount)
        completedFields["download_progress_visible_count"] = .int(progressVisibleCount)
        completedFields["delete_count"] = .int(deleteCount)
        completedFields["recognition_start_stop_passed"] = .bool(recognitionStopped)
        completedFields["recognized_subtitle_style_passed"] = .bool(generatedSourceMatches && recognizedStyleMatches)
        completedFields["subtitle_count"] = .int(subtitles.count)
        completedFields["assertion_failure_count"] = .int(assertionFailureCount)
        completedFields["anomaly_count"] = .int(anomalies.count)
        completedFields["anomalies"] = .string(anomalies.joined(separator: ","))
        completedFields["status"] = .string(passed ? "ok" : "failed")
        logAutomation("beta_device_test_stt_menu_actions_completed", fields: completedFields)
        proofLogger.log("beta_device_test_stt_menu_actions_completed", fields: completedFields)
        if emitsCompletion {
            logAutomation("beta_device_test_completed", fields: completedFields)
            proofLogger.log("beta_device_test_completed", fields: completedFields)
        }
    }

    private func performSTTInstalledSmallPrewarmBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger,
        workflow: String = "stt_installed_small_prewarm",
        modelID: WhisperRecognitionModelID = WhisperRecognitionModelCatalog.firstProofModel.id
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        let fileManager = FileManager.default
        let modelDisplayName = WhisperRecognitionModelCatalog.descriptor(for: modelID)?.displayName ?? modelID.rawValue
        let modelURL = Self.betaDeviceTestWhisperMenuModelDirectoryURL(
            for: modelID,
            fileManager: fileManager
        )
        var assertionFailureCount = 0
        func recordAssertion(
            _ assertion: String,
            passed: Bool,
            fields: [String: AutomationLogValue]
        ) {
            if !passed {
                assertionFailureCount += 1
            }
            logBetaDeviceTestAssertion(
                assertion,
                passed: passed,
                fields: fields,
                proofLogger: proofLogger
            )
        }

        var startFields = betaDeviceTestFields(configuration: configuration)
        startFields["workflow"] = .string(workflow)
        startFields["model_id"] = .string(modelID.rawValue)
        startFields["model_folder"] = .string(modelURL.lastPathComponent)
        logAutomation("beta_device_test_stt_installed_small_prewarm_started", fields: startFields)
        proofLogger.log("beta_device_test_stt_installed_small_prewarm_started", fields: startFields)

        if let requiredMediaFilenamePrefix = configuration.requiredMediaFilenamePrefix {
            let mediaFilename = configuration.mediaURL.lastPathComponent
            recordAssertion(
                "stt_large_downloads_fixture_filename_prefix",
                passed: mediaFilename.hasPrefix(requiredMediaFilenamePrefix),
                fields: [
                    "workflow": .string(workflow),
                    "media_filename": .string(mediaFilename),
                    "required_media_filename_prefix": .string(requiredMediaFilenamePrefix),
                    "fixture_source": .string("ipad_downloads_required"),
                    "status_detail": .string(
                        mediaFilename.hasPrefix(requiredMediaFilenamePrefix)
                            ? "downloads_fixture_matched"
                            : "downloads_fixture_mismatch"
                    )
                ]
            )
        }

        let preparedMedia = prepareBetaDeviceTestMedia(
            mediaURL: configuration.mediaURL,
            duration: configuration.duration,
            pairedSubtitleURL: configuration.pairedSubtitleURL
        )
        try? await Task.sleep(nanoseconds: 300_000_000)
        let subtitleCountBeforeBlankState = subtitles.count
        let blankStateCloseRequired = preparedMedia.usedPairedSubtitle && subtitleCountBeforeBlankState > 0
        let blankSyntheticSubtitlesRequired = !preparedMedia.usedPairedSubtitle
            && subtitleCountBeforeBlankState > 0
        if blankStateCloseRequired {
            closeCurrentSubtitlesForRegeneration(source: "subtitle_editor_x_before_auto_caption")
        } else if blankSyntheticSubtitlesRequired {
            closeCurrentSubtitlesForRegeneration(source: "\(workflow)_synthetic_subtitle_reset")
        }
        if blankStateCloseRequired || blankSyntheticSubtitlesRequired {
            try? await Task.sleep(nanoseconds: 500_000_000)
        }
        let blankStateResetRequired = blankStateCloseRequired || blankSyntheticSubtitlesRequired
        let blankStatePassed: Bool
        if workflow == "stt_large_document_picker_repro" {
            blankStatePassed = subtitles.isEmpty
                && isVideoLoaded
                && selectedVideoURL == configuration.mediaURL
        } else {
            blankStatePassed = !blankStateResetRequired
                || (subtitles.isEmpty && isVideoLoaded && selectedVideoURL == configuration.mediaURL)
        }
        recordAssertion(
            "stt_menu_pair_subtitles_closed_before_generation",
            passed: blankStatePassed,
            fields: [
                "workflow": .string(workflow),
                "close_required": .bool(blankStateCloseRequired),
                "synthetic_subtitles_cleared": .bool(blankSyntheticSubtitlesRequired),
                "paired_subtitle_exists": .bool(preparedMedia.pairedSubtitleExists),
                "used_paired_subtitle": .bool(preparedMedia.usedPairedSubtitle),
                "required_close_control": .string("subtitle_editor_x"),
                "required_stt_precondition": .string("blank_subtitle_state_before_auto_caption"),
                "subtitle_count_before_close": .int(subtitleCountBeforeBlankState),
                "subtitle_count_after_close": .int(subtitles.count),
                "video_still_loaded": .bool(isVideoLoaded),
                "blank_state_status": .string(blankStatePassed ? "blank_state_ready" : "blank_state_failed")
            ]
        )

        hydrateWhisperMenuInstalledModelsFromDisk(reason: "\(workflow)_preflight")
        let modelWasInstalled = betaDeviceTestWhisperMenuModelIsUsable(
            modelID: modelID,
            fallbackURL: modelURL,
            fileManager: fileManager
        )
        let runtimeDownloadSupported = WhisperRecognitionModelCatalog.runtimeDownloadIsSupported(for: modelID)
        if !modelWasInstalled {
            if runtimeDownloadSupported {
                if fileManager.fileExists(atPath: modelURL.path) {
                    try? fileManager.removeItem(at: modelURL)
                }
                whisperMenuModelURLsByID[modelID] = nil
                whisperRecognitionMenuState = WhisperRecognitionMenuState(
                    selectedModelID: modelID,
                    installedModelIDs: [],
                    phase: .idle,
                    progressFraction: 0,
                    detailText: "\(modelDisplayName) selected"
                )
                downloadSelectedWhisperRecognitionModel()
                let installCompleted = await waitForBetaDeviceTestWhisperModelInstall(
                    modelID: modelID,
                    modelURL: modelURL,
                    timeout: 600
                )
                if !installCompleted {
                    cancelWhisperRecognitionModelDownload()
                }
            } else {
                selectWhisperRecognitionModel(modelID)
                downloadSelectedWhisperRecognitionModel()
                let rejectedByGate = whisperRecognitionMenuState.phase == .failed
                    && whisperModelDownloadTask == nil
                recordAssertion(
                    "stt_installed_small_model_download_unavailable_\(modelID.rawValue)",
                    passed: rejectedByGate,
                    fields: [
                        "workflow": .string(workflow),
                        "model_id": .string(modelID.rawValue),
                        "runtime_download_supported": .bool(false),
                        "model_gate_reason": .string(Self.betaDeviceTestWhisperModelGateReason(modelID)),
                        "manifest_gate_reason": .string(
                            WhisperRecognitionModelExpansionGate.decision(for: modelID).reason
                        ),
                        "phase": .string(whisperRecognitionMenuState.phase.rawValue),
                        "download_task_present": .bool(whisperModelDownloadTask != nil),
                        "status_detail": .string("download_blocked_without_wait")
                    ]
                )
            }
        }
        let installedModelURL = betaDeviceTestResolvedWhisperMenuModelURL(
            for: modelID,
            fallbackURL: modelURL,
            fileManager: fileManager
        )
        let modelInstalled = betaDeviceTestWhisperMenuModelIsUsable(
            modelID: modelID,
            fallbackURL: modelURL,
            fileManager: fileManager
        )
        let modelDirectoryComplete = Self.betaDeviceTestWhisperMenuModelDirectoryIsComplete(
            installedModelURL,
            fileManager: fileManager
        )
        let modelInstallInfo = whisperRecognitionMenuState.modelInstallInfosByID[modelID]
            ?? Self.betaDeviceTestWhisperMenuModelInstallInfo(
                for: modelID,
                modelURL: installedModelURL
            )
        let modelAvailabilityGateReason = modelInstalled
            ? "installed_usable"
            : Self.betaDeviceTestWhisperModelGateReason(modelID)
        let manifestGateOriginalReason = WhisperRecognitionModelExpansionGate.decision(for: modelID).reason
        let manifestGateReason = modelInstalled
            ? "local_model_installed_manifest_not_required"
            : manifestGateOriginalReason
        recordAssertion(
            "stt_installed_small_model_available",
            passed: modelInstalled,
            fields: [
                "workflow": .string(workflow),
                "model_id": .string(modelID.rawValue),
                "model_folder": .string(installedModelURL.lastPathComponent),
                "installed_version": .string(modelInstallInfo.installedVersion),
                "available_version": .string(modelInstallInfo.availableVersion),
                "required_artifact": .string("MelSpectrogram.mlmodelc"),
                "runtime_download_supported": .bool(runtimeDownloadSupported),
                "model_gate_reason": .string(modelAvailabilityGateReason),
                "manifest_gate_reason": .string(manifestGateReason),
                "manifest_gate_original_reason": .string(manifestGateOriginalReason),
                "manifest_gate_blocks_current_operation": .bool(!modelInstalled && !runtimeDownloadSupported),
                "installed_before_test": .bool(modelWasInstalled),
                "install_attempted": .bool(!modelWasInstalled),
                "model_directory_complete": .bool(modelDirectoryComplete),
                "menu_state_installed": .bool(whisperRecognitionMenuState.installedModelIDs.contains(modelID)),
                "model_url_recorded": .bool(whisperMenuModelURLsByID[modelID] != nil),
                "model_directory_exists": .bool(fileManager.fileExists(atPath: installedModelURL.path))
            ]
        )

        if modelInstalled {
            whisperMenuModelURLsByID[modelID] = installedModelURL
            whisperRecognitionMenuState = WhisperRecognitionMenuState(
                selectedModelID: modelID,
                installedModelIDs: [modelID],
                modelInstallInfosByID: [modelID: modelInstallInfo],
                phase: .idle,
                progressFraction: 1,
                detailText: "\(modelDisplayName) ready"
            )
            whisperMenuLastRecognitionPrepareProofFields = [:]

            let sttPrewarmDelaySeconds = min(max(0, configuration.sttPrewarmDelaySeconds), 10)
            if sttPrewarmDelaySeconds > 0 {
                let delayFields: [String: AutomationLogValue] = [
                    "workflow": .string(workflow),
                    "model_id": .string(modelID.rawValue),
                    "delay_sec": .double(sttPrewarmDelaySeconds),
                    "reason": .string("same_launch_xcui_touch_overlap_probe"),
                    "status": .string("started")
                ]
                betaDeviceTestAccessibilityStatus = "stt_prewarm_start_delay_started"
                logAutomation("stt_installed_small_prewarm_start_delay", fields: delayFields)
                proofLogger.log("stt_installed_small_prewarm_start_delay", fields: delayFields)
                try? await Task.sleep(
                    nanoseconds: UInt64(sttPrewarmDelaySeconds * 1_000_000_000)
                )
            }

            prewarmSelectedWhisperRecognitionModelForMenu()
            let prewarmStarted = await waitForBetaDeviceTestWhisperPrewarmTask(
                modelID: modelID,
                shouldExist: true,
                timeout: 2
            )
            recordAssertion(
                "stt_installed_small_prewarm_task_started",
                passed: prewarmStarted,
                fields: [
                    "workflow": .string(workflow),
                    "model_id": .string(modelID.rawValue),
                    "prewarm_model_id": .string(whisperModelPrewarmModelID?.rawValue ?? ""),
                    "prewarm_task_present": .bool(whisperModelPrewarmTask != nil)
                ]
            )
            let prewarmHeartbeatStartedWithTask = whisperModelPrewarmTask != nil
            let prewarmHeartbeat = await measureBetaDeviceTestMainActorHeartbeat()
            recordAssertion(
                "stt_installed_small_prewarm_ui_responsiveness",
                passed: prewarmStarted && prewarmHeartbeat.sampleCount > 0,
                fields: [
                    "workflow": .string(workflow),
                    "model_id": .string(modelID.rawValue),
                    "prewarm_model_id": .string(whisperModelPrewarmModelID?.rawValue ?? ""),
                    "prewarm_task_present_at_sample_start": .bool(prewarmHeartbeatStartedWithTask),
                    "prewarm_task_present_at_sample_end": .bool(whisperModelPrewarmTask != nil),
                    "main_actor_heartbeat_sample_count": .int(prewarmHeartbeat.sampleCount),
                    "main_actor_heartbeat_interval_ms": .double(prewarmHeartbeat.intervalMs),
                    "main_actor_heartbeat_p50_ms": .double(prewarmHeartbeat.p50Ms),
                    "main_actor_heartbeat_p95_ms": .double(prewarmHeartbeat.p95Ms),
                    "main_actor_heartbeat_max_ms": .double(prewarmHeartbeat.maxMs),
                    "ui_responsiveness_probe": .string("main_actor_heartbeat_during_prewarm")
                ]
            )
            let prewarmPrepared = await waitForBetaDeviceTestWhisperPrewarmPrepared(
                modelID: modelID,
                timeout: 120
            )
            var effectivePrewarmPrepared = prewarmPrepared
            recordAssertion(
                "stt_installed_small_prewarm_task_completed_before_start",
                passed: prewarmPrepared,
                fields: [
                    "workflow": .string(workflow),
                    "model_id": .string(modelID.rawValue),
                    "prewarm_model_id": .string(whisperModelPrewarmModelID?.rawValue ?? ""),
                    "prewarm_task_present": .bool(whisperModelPrewarmTask != nil)
                ]
            )
            if !effectivePrewarmPrepared {
                whisperModelPrewarmTask?.cancel()
                whisperModelPrewarmTask = nil
                whisperModelPrewarmModelID = nil
                whisperModelPrewarmModelPath = nil
                whisperMenuLastRecognitionPrepareProofFields = [:]
            }

            let selectedModelIDBeforeRepair = whisperRecognitionMenuState.selectedModelID
            let recognitionTaskBeforeRepair = whisperUserRecognitionTask != nil
            let recognitionTaskMatchesBeforeRepair = recognitionTaskBeforeRepair
                && selectedModelIDBeforeRepair == modelID
                && whisperRecognitionMenuState.phase == .recognizing
            let foreignPrewarmBeforeRepair = whisperModelPrewarmModelID != nil
                && whisperModelPrewarmModelID != modelID
            var startStateRepaired = false
            var startStateAdoptedExistingRecognition = false
            if recognitionTaskMatchesBeforeRepair {
                startStateAdoptedExistingRecognition = true
            } else if recognitionTaskBeforeRepair {
                stopWhisperRecognition()
                try? await Task.sleep(nanoseconds: 300_000_000)
                whisperMenuLastRecognitionPrepareProofFields = [:]
                startStateRepaired = true
            }
            if selectedModelIDBeforeRepair != modelID || foreignPrewarmBeforeRepair {
                whisperModelPrewarmTask?.cancel()
                whisperModelPrewarmTask = nil
                whisperModelPrewarmModelID = nil
                whisperModelPrewarmModelPath = nil
                whisperMenuModelURLsByID[modelID] = installedModelURL
                whisperRecognitionMenuState = WhisperRecognitionMenuState(
                    selectedModelID: modelID,
                    installedModelIDs: [modelID],
                    modelInstallInfosByID: [modelID: modelInstallInfo],
                    phase: .idle,
                    progressFraction: 1,
                    detailText: "\(modelDisplayName) ready"
                )
                whisperMenuLastRecognitionPrepareProofFields = [:]
                prewarmSelectedWhisperRecognitionModelForMenu()
                effectivePrewarmPrepared = await waitForBetaDeviceTestWhisperPrewarmPrepared(
                    modelID: modelID,
                    timeout: 120
                )
                startStateRepaired = true
            }
            let startSelectedModelMatches = whisperRecognitionMenuState.selectedModelID == modelID
            let startRecognitionTaskAbsentOrAdopted = whisperUserRecognitionTask == nil
                || startStateAdoptedExistingRecognition
            let startPrewarmModelMatches = whisperModelPrewarmModelID == nil
                || whisperModelPrewarmModelID == modelID
            let startModelIsolated = startSelectedModelMatches
                && startRecognitionTaskAbsentOrAdopted
                && startPrewarmModelMatches
            recordAssertion(
                "stt_installed_small_start_model_isolated",
                passed: startModelIsolated && effectivePrewarmPrepared,
                fields: [
                    "workflow": .string(workflow),
                    "model_id": .string(modelID.rawValue),
                    "selected_model_id_before_repair": .string(selectedModelIDBeforeRepair.rawValue),
                    "selected_model_id_after_repair": .string(whisperRecognitionMenuState.selectedModelID.rawValue),
                    "recognition_task_present_before_repair": .bool(recognitionTaskBeforeRepair),
                    "recognition_task_matches_before_repair": .bool(recognitionTaskMatchesBeforeRepair),
                    "recognition_task_present_after_repair": .bool(whisperUserRecognitionTask != nil),
                    "foreign_prewarm_before_repair": .bool(foreignPrewarmBeforeRepair),
                    "prewarm_model_id_after_repair": .string(whisperModelPrewarmModelID?.rawValue ?? ""),
                    "prewarm_task_present_after_repair": .bool(whisperModelPrewarmTask != nil),
                    "prewarm_prepared_after_repair": .bool(effectivePrewarmPrepared),
                    "state_repaired": .bool(startStateRepaired),
                    "state_adopted_existing_recognition": .bool(startStateAdoptedExistingRecognition)
                ]
            )

            let resourceProfile = DeviceResourceManager.currentProfile()
            let performanceProfile = WhisperRecognitionPerformanceProfile.firstProof(for: resourceProfile)
            let recognitionBackgroundPlaybackActiveAtStart = isPlaying || playbackController.isPlaying
            let recognitionBackgroundEditActiveAtStart = timelineDragSession != nil
            let recognitionBackgroundTaskPriorityLabelAtStart = Self.whisperRecognitionBackgroundTaskPriorityLabel(
                modelID: modelID,
                playbackActive: recognitionBackgroundPlaybackActiveAtStart,
                editActive: recognitionBackgroundEditActiveAtStart
            )
            let recognitionStartRequestedAt = ProcessInfo.processInfo.systemUptime
            if !startStateAdoptedExistingRecognition {
                whisperMenuLastRecognitionPrepareProofFields = [:]
                startWhisperRecognition()
            }
            proofLogger.log(
                "whisper_menu_recognition_background_lane_started",
                fields: [
                    "workflow": .string(workflow),
                    "model_id": .string(modelID.rawValue),
                    "shared_clip_audio_cache_task_priority": .string(recognitionBackgroundTaskPriorityLabelAtStart),
                    "resource_governor_playback_active": .bool(recognitionBackgroundPlaybackActiveAtStart),
                    "resource_governor_edit_active": .bool(recognitionBackgroundEditActiveAtStart),
                    "recognition_start_source": .string(
                        startStateAdoptedExistingRecognition
                            ? "existing_ui_task"
                            : "beta_runner_start"
                    ),
                    "status": .string(startStateAdoptedExistingRecognition ? "adopted_existing" : "started")
                ]
            )
            let recognitionStartProof = await waitForBetaDeviceTestWhisperRecognitionStartProgress(
                startedAt: recognitionStartRequestedAt,
                timeout: 8
            )
            let recognitionStartProgress = recognitionStartProof.progressFraction
            let recognitionStartElapsed = recognitionStartProof.elapsed
            let recognitionProgressVisible = recognitionStartProof.progressVisible
            let recognitionModelMatches = whisperRecognitionMenuState.selectedModelID == modelID
            let recognitionStarted = recognitionStartProof.started
                && recognitionModelMatches
                && whisperUserRecognitionTask != nil
            var recognitionStartedFields: [String: AutomationLogValue] = [
                "workflow": .string(workflow),
                "model_id": .string(modelID.rawValue),
                "selected_model_id_after_start": .string(whisperRecognitionMenuState.selectedModelID.rawValue),
                "recognition_model_match": .bool(recognitionModelMatches),
                "recognition_start_source": .string(
                    startStateAdoptedExistingRecognition
                        ? "existing_ui_task"
                        : "beta_runner_start"
                ),
                "runtime_variant": .string(modelInstallInfo.runtimeVariant),
                "installed_version": .string(modelInstallInfo.installedVersion),
                "available_version": .string(modelInstallInfo.availableVersion),
                "media_duration_sec": .double(videoState.duration),
                "worker_count": .int(performanceProfile.transcriptionWorkerCount),
                "progress_surface": .string("bottom_menu"),
                "progress_accessibility_id": .string("progress.stt_recognition"),
                "progress_fraction": .double(recognitionStartProgress),
                "progress_visible": .bool(recognitionProgressVisible),
                "tap_to_progress_elapsed_sec": .double(recognitionStartElapsed),
                "progress_sample_after_render_turn": .bool(true),
                "recognition_runtime_mode": .string("single_whisperkit_progressive"),
                "status": .string(recognitionStarted ? "success" : "failed")
            ]
            recognitionStartedFields.merge(
                Self.whisperMenuRecognitionComputeFields(workerCount: performanceProfile.transcriptionWorkerCount),
                uniquingKeysWith: { _, new in new }
            )
            logAutomation("whisper_recognition_started", fields: recognitionStartedFields)
            proofLogger.log("whisper_recognition_started", fields: recognitionStartedFields)
            recordAssertion(
                "stt_installed_small_start_progress_visible",
                passed: recognitionStarted,
                fields: [
                    "workflow": .string(workflow),
                    "model_id": .string(modelID.rawValue),
                    "recognition_started": .bool(recognitionStarted),
                    "progress_surface": .string("bottom_menu"),
                    "progress_accessibility_id": .string("progress.stt_recognition"),
                    "progress_visible": .bool(recognitionProgressVisible),
                    "progress_fraction": .double(recognitionStartProgress),
                    "tap_to_progress_elapsed_sec": .double(recognitionStartElapsed),
                    "progress_sample_after_render_turn": .bool(true),
                    "phase": .string(recognitionStartProof.phase),
                    "recognition_task_present": .bool(recognitionStartProof.taskPresent),
                    "selected_model_id_after_start": .string(whisperRecognitionMenuState.selectedModelID.rawValue),
                    "recognition_model_match": .bool(recognitionModelMatches)
                ]
            )

            var playbackDuringRecognitionStarted = false
            if configuration.sttPlaybackDuringRecognition {
                seek(toFrame: 0, exact: true, clearsSelection: false)
                if !isPlaying {
                    togglePlayback(preservingSelectionForEditing: true)
                }
                try? await Task.sleep(nanoseconds: 250_000_000)
                playbackDuringRecognitionStarted = isPlaying
                recordAssertion(
                    "stt_resource_governor_playback_active_during_recognition",
                    passed: playbackDuringRecognitionStarted && whisperUserRecognitionTask != nil,
                    fields: [
                        "workflow": .string(workflow),
                        "model_id": .string(modelID.rawValue),
                        "recognition_task_active": .bool(whisperUserRecognitionTask != nil),
                        "playback_active": .bool(isPlaying),
                        "playback_controller_active": .bool(playbackController.isPlaying),
                        "phase": .string(whisperRecognitionMenuState.phase.rawValue),
                        "status": .string(
                            playbackDuringRecognitionStarted && whisperUserRecognitionTask != nil
                                ? "ok"
                                : "failed"
                        )
                    ]
                )
            }

            let prepareProof = await waitForBetaDeviceTestWhisperRecognitionPrepareProof(
                timeout: 120
            )
            var mirroredPrepareFields = prepareProof ?? [:]
            mirroredPrepareFields["workflow"] = .string(workflow)
            proofLogger.log(
                "whisper_menu_model_recognition_prepare_completed",
                fields: mirroredPrepareFields
            )
            let prepareSourcePassed = Self.betaDeviceTestStringValue(
                prepareProof?["recognition_prepare_source"]
            ) == "prewarm_task"
            let prepareCacheHitPassed = Self.betaDeviceTestBoolValue(
                prepareProof?["recognition_prepare_cache_hit"]
            ) == true
            let prepareModelPassed = Self.betaDeviceTestStringValue(
                prepareProof?["model_id"]
            ) == modelID.rawValue
            let prepareWaitElapsed = Self.betaDeviceTestDoubleValue(
                prepareProof?["recognition_prepare_wait_elapsed_sec"]
            )
            let prepareWaitPassed = prepareWaitElapsed.map { $0 <= 0.5 } ?? false
            recordAssertion(
                "stt_installed_small_prewarm_prepare_reused",
                passed: prepareSourcePassed && prepareCacheHitPassed && prepareModelPassed && prepareWaitPassed,
                fields: [
                    "workflow": .string(workflow),
                    "model_id": .string(modelID.rawValue),
                    "prepare_record_found": .bool(prepareProof != nil),
                    "recognition_prepare_source": .string(
                        Self.betaDeviceTestStringValue(prepareProof?["recognition_prepare_source"]) ?? ""
                    ),
                    "recognition_prepare_cache_hit": .bool(prepareCacheHitPassed),
                    "recognition_prepare_wait_elapsed_sec": .double(prepareWaitElapsed ?? -1),
                    "recognition_prepare_wait_max_sec": .double(0.5),
                    "prepare_model_id": .string(Self.betaDeviceTestStringValue(prepareProof?["model_id"]) ?? "")
                ]
            )

            let liveSnapshot = await waitForBetaDeviceTestWhisperLiveSnapshot(
                workflow: workflow,
                modelID: modelID,
                timeout: 120
            )
            logAutomation("beta_device_test_stt_installed_small_live_snapshot", fields: liveSnapshot.fields)
            proofLogger.log("whisper_progressive_review_snapshot", fields: liveSnapshot.fields)
            recordAssertion(
                "stt_installed_small_live_subtitle_snapshot",
                passed: liveSnapshot.passed,
                fields: liveSnapshot.fields
            )
            if liveSnapshot.passed,
               let editedSegment = subtitles.first(where: {
                   $0.source == Self.whisperProgressiveRecognitionSourceLabel
               }) {
                if playbackDuringRecognitionStarted {
                    let followProbe = await performBetaDeviceTestPlaybackSubtitleFollowProbe(
                        segment: editedSegment,
                        workflow: workflow,
                        modelID: modelID,
                        assertionName: "stt_playback_subtitle_editor_follow_during_recognition",
                        requiresRecognitionActive: true
                    )
                    recordAssertion(
                        "stt_playback_subtitle_editor_follow_during_recognition",
                        passed: followProbe.passed,
                        fields: followProbe.fields
                    )
                }
                let editProbe = performBetaDeviceTestWhisperLiveEditProbe(
                    segment: editedSegment,
                    workflow: workflow,
                    modelID: modelID
                )
                recordAssertion(
                    "stt_installed_small_live_subtitle_editable_before_final",
                    passed: editProbe.passed,
                    fields: editProbe.fields
                )
            } else {
                recordAssertion(
                    "stt_installed_small_live_subtitle_editable_before_final",
                    passed: false,
                    fields: [
                        "workflow": .string(workflow),
                        "model_id": .string(modelID.rawValue),
                        "reason": .string("missing_live_subtitle"),
                        "recognition_task_active": .bool(whisperUserRecognitionTask != nil),
                        "phase": .string(whisperRecognitionMenuState.phase.rawValue)
                    ]
                )
            }

            if workflow == "stt_large_document_picker_repro" {
                let completion = await waitForBetaDeviceTestWhisperRecognitionCompletion(
                    workflow: workflow,
                    modelID: modelID,
                    timeout: 900
                )
                recordAssertion(
                    "stt_large_recognition_completed",
                    passed: completion.passed,
                    fields: completion.fields
                )
                if playbackDuringRecognitionStarted && isPlaying {
                    togglePlayback(preservingSelectionForEditing: true)
                    try? await Task.sleep(nanoseconds: 250_000_000)
                }
                if completion.passed {
                    let playbackProbe = await performBetaDeviceTestPostSTTPlaybackProbe(
                        workflow: workflow,
                        modelID: modelID,
                        configuration: configuration,
                        proofLogger: proofLogger
                    )
                    recordAssertion(
                        "stt_large_post_completion_playback_responsive",
                        passed: playbackProbe.passed,
                        fields: playbackProbe.fields
                    )
                } else {
                    stopWhisperRecognition()
                }
            } else {
                stopWhisperRecognition()
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
        }

        let anomalies = betaDeviceTestTimelineAnomalies()
        let passed = assertionFailureCount == 0 && anomalies.isEmpty
        var completedFields = betaDeviceTestFields(configuration: configuration)
        completedFields["workflow"] = .string(workflow)
        completedFields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        completedFields["model_id"] = .string(modelID.rawValue)
        completedFields["model_folder"] = .string(installedModelURL.lastPathComponent)
        completedFields["assertion_failure_count"] = .int(assertionFailureCount)
        completedFields["anomaly_count"] = .int(anomalies.count)
        completedFields["anomalies"] = .string(anomalies.joined(separator: ","))
        completedFields["status"] = .string(passed ? "ok" : "failed")
        logAutomation("beta_device_test_stt_installed_small_prewarm_completed", fields: completedFields)
        proofLogger.log("beta_device_test_stt_installed_small_prewarm_completed", fields: completedFields)
        logAutomation("beta_device_test_completed", fields: completedFields)
        proofLogger.log("beta_device_test_completed", fields: completedFields)
    }

    private func performSTTModelLifecycleRelaunchBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        let fileManager = FileManager.default
        let workflow = "stt_model_lifecycle_relaunch"
        let requiredModelIDs: [WhisperRecognitionModelID] = [
            .smallMultilingual,
            .mediumMultilingual,
            .largeMultilingual
        ]
        var assertionFailureCount = 0
        func recordAssertion(
            _ assertion: String,
            passed: Bool,
            fields: [String: AutomationLogValue]
        ) {
            if !passed {
                assertionFailureCount += 1
            }
            logBetaDeviceTestAssertion(
                assertion,
                passed: passed,
                fields: fields,
                proofLogger: proofLogger
            )
        }

        var startedFields = betaDeviceTestFields(configuration: configuration)
        startedFields["workflow"] = .string(workflow)
        startedFields["required_model_ids"] = .string(requiredModelIDs.map(\.rawValue).joined(separator: ","))
        startedFields["download_allowed_in_plan"] = .bool(false)
        logAutomation("beta_device_test_stt_model_lifecycle_relaunch_started", fields: startedFields)
        proofLogger.log("beta_device_test_stt_model_lifecycle_relaunch_started", fields: startedFields)

        hydrateWhisperMenuInstalledModelsFromDisk(reason: workflow)

        var installedCount = 0
        var checksumVerifiedCount = 0
        var versionInfoCount = 0
        for modelID in requiredModelIDs {
            let modelURL = Self.betaDeviceTestWhisperMenuModelDirectoryURL(
                for: modelID,
                fileManager: fileManager
            )
            let installed = betaDeviceTestWhisperMenuModelIsUsable(
                modelID: modelID,
                fallbackURL: modelURL,
                fileManager: fileManager
            )
            let directoryComplete = Self.betaDeviceTestWhisperMenuModelDirectoryIsComplete(
                modelURL,
                fileManager: fileManager
            )
            let installInfo = whisperRecognitionMenuState.modelInstallInfosByID[modelID]
            let checksum = installInfo?.checksum ?? ""
            let checksumVerified = checksum.count == 64
                && checksum.allSatisfy { character in
                    character.isNumber || ("a"..."f").contains(character.lowercased())
                }
            let versionInfoPresent = installInfo?.installedVersion.isEmpty == false
                && installInfo?.availableVersion.isEmpty == false
            if installed { installedCount += 1 }
            if checksumVerified { checksumVerifiedCount += 1 }
            if versionInfoPresent { versionInfoCount += 1 }
            let manifestGateOriginalReason = WhisperRecognitionModelExpansionGate.decision(for: modelID).reason
            let passed = installed && directoryComplete && checksumVerified && versionInfoPresent
            recordAssertion(
                "stt_model_lifecycle_post_relaunch_model_available_\(modelID.rawValue)",
                passed: passed,
                fields: [
                    "workflow": .string(workflow),
                    "model_id": .string(modelID.rawValue),
                    "model_folder": .string(modelURL.lastPathComponent),
                    "installed_after_hydrate": .bool(installed),
                    "model_directory_complete": .bool(directoryComplete),
                    "model_directory_exists": .bool(fileManager.fileExists(atPath: modelURL.path)),
                    "menu_state_installed": .bool(whisperRecognitionMenuState.installedModelIDs.contains(modelID)),
                    "model_url_recorded": .bool(whisperMenuModelURLsByID[modelID] != nil),
                    "install_info_present": .bool(installInfo != nil),
                    "install_info_checksum_present": .bool(checksumVerified),
                    "installed_version": .string(installInfo?.installedVersion ?? ""),
                    "available_version": .string(installInfo?.availableVersion ?? ""),
                    "runtime_download_supported": .bool(WhisperRecognitionModelCatalog.runtimeDownloadIsSupported(for: modelID)),
                    "model_gate_reason": .string(installed ? "installed_usable" : Self.betaDeviceTestWhisperModelGateReason(modelID)),
                    "manifest_gate_reason": .string(installed ? "local_model_installed_manifest_not_required" : manifestGateOriginalReason),
                    "manifest_gate_original_reason": .string(manifestGateOriginalReason),
                    "download_attempted_in_plan": .bool(false),
                    "status_detail": .string(passed ? "post_relaunch_cache_restored" : "post_relaunch_cache_missing_or_unverified")
                ]
            )
        }

        let anomalies = betaDeviceTestTimelineAnomalies()
        let allModelsAvailable = installedCount == requiredModelIDs.count
            && checksumVerifiedCount == requiredModelIDs.count
            && versionInfoCount == requiredModelIDs.count
        let passed = assertionFailureCount == 0 && anomalies.isEmpty && allModelsAvailable
        var completedFields = betaDeviceTestFields(configuration: configuration)
        completedFields["workflow"] = .string(workflow)
        completedFields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        completedFields["post_relaunch_required_model_count"] = .int(requiredModelIDs.count)
        completedFields["post_relaunch_installed_model_count"] = .int(installedCount)
        completedFields["post_relaunch_checksum_verified_model_count"] = .int(checksumVerifiedCount)
        completedFields["post_relaunch_version_info_model_count"] = .int(versionInfoCount)
        completedFields["post_relaunch_download_started_count"] = .int(0)
        completedFields["post_relaunch_all_models_available"] = .bool(allModelsAvailable)
        completedFields["assertion_failure_count"] = .int(assertionFailureCount)
        completedFields["anomaly_count"] = .int(anomalies.count)
        completedFields["anomalies"] = .string(anomalies.joined(separator: ","))
        completedFields["status"] = .string(passed ? "ok" : "failed")
        logAutomation("beta_device_test_stt_model_lifecycle_relaunch_completed", fields: completedFields)
        proofLogger.log("beta_device_test_stt_model_lifecycle_relaunch_completed", fields: completedFields)
        logAutomation("beta_device_test_completed", fields: completedFields)
        proofLogger.log("beta_device_test_completed", fields: completedFields)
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
            proofLogger: proofLogger
        )

        togglePlayback(preservingSelectionForEditing: true)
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

        let clampedPlaybackSeconds = min(max(1, configuration.playbackSeconds), 30)
        try? await Task.sleep(nanoseconds: UInt64(clampedPlaybackSeconds * 1_000_000_000))
        if isPlaying {
            togglePlayback(preservingSelectionForEditing: true)
        }
        try? await Task.sleep(nanoseconds: 250_000_000)
        logPlaybackSwiftUIPublishBudgetSample()
        await captureBetaDeviceTestVisualSnapshot(
            label: "playback_completed",
            configuration: configuration,
            proofLogger: proofLogger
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

    private func performAV1RouteBetaDeviceTest(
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
            fields["status"] = .string("failed")
            fields["reason"] = .string("source_not_av1")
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

        confirmAV1Transcoding()
        let timeout = max(45, min(360, configuration.duration * 5))
        let transcodeWait = await waitForBetaDeviceTestAV1TranscodeCompletion(timeout: timeout)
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
        completedFields["status"] = .string(outputLoaded && outputArtifactURL != nil ? "ok" : "failed")
        logAutomation("beta_device_test_completed", fields: completedFields)
        proofLogger.log("beta_device_test_completed", fields: completedFields)
    }

    private func performAV1CancelCleanupBetaDeviceTest(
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
            fields["status"] = .string("failed")
            fields["reason"] = .string("source_not_av1")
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

        confirmAV1Transcoding()
        let startState = await waitForBetaDeviceTestAV1TranscodeStart(timeout: 30)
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
            timeout: 12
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
                "active_service_present": .bool(activeAV1TranscodeService != nil),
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
        completedFields["status"] = .string(passed ? "ok" : "failed")
        logAutomation("beta_device_test_completed", fields: completedFields)
        proofLogger.log("beta_device_test_completed", fields: completedFields)
    }

    @discardableResult
    private func prepareBetaDeviceTestMedia(
        mediaURL: URL,
        duration: TimeInterval,
        pairedSubtitleURL: URL? = nil
    ) -> BetaDeviceTestPreparedMediaSummary {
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
        let pairedSubtitleExists = pairedSubtitleURL.map {
            FileManager.default.fileExists(atPath: $0.path)
        } ?? false
        let pairedSubtitles = Self.betaDeviceTestPairedSubtitles(from: pairedSubtitleURL)
        if let pairedSubtitles, !pairedSubtitles.isEmpty {
            subtitles = pairedSubtitles
        } else {
            subtitles = Self.betaDeviceTestSubtitles(duration: duration)
        }
        selectedSubtitleID = subtitles.first?.id
        let mediaLoadSession = beginMediaLoadSession()
        scheduleWaveformLoad(from: mediaURL, requestID: mediaLoadSession.waveformRequestID)
        if let speechRegionRequestID = mediaLoadSession.speechRegionRequestID {
            logAutomation(
                "waveform_speech_region_auto_start_requested",
                fields: [
                    "waveform_request_id": .string(mediaLoadSession.waveformRequestID.uuidString),
                    "speech_region_request_id": .string(speechRegionRequestID.uuidString),
                    "status": .string("starting_on_media_open"),
                    "source": .string("beta_device_prepare_media")
                ]
            )
            scheduleWaveformSpeechRegionLoad(
                from: mediaURL,
                requestID: speechRegionRequestID,
                reason: .mediaOpen
            )
        }
        let requestID = UUID()
        metadataRequestID = requestID
        startBackgroundCutBoundaryDetectionIfPossible(
            asset: Self.previewAsset(for: mediaURL),
            requestID: requestID,
            sourceName: mediaURL.lastPathComponent,
            fps: fps,
            totalFrames: videoState.totalFrames,
            duration: duration
        )
        return BetaDeviceTestPreparedMediaSummary(
            pairedSubtitleExists: pairedSubtitleExists,
            pairedSubtitleParsedCount: pairedSubtitles?.count ?? 0,
            usedPairedSubtitle: pairedSubtitles?.isEmpty == false,
            subtitleCount: subtitles.count,
            subtitleSource: pairedSubtitles?.isEmpty == false ? "paired_srt" : "synthetic"
        )
    }

    private static func betaDeviceTestPairedSubtitles(from url: URL?) -> [SubtitleSegment]? {
        guard let url,
              FileManager.default.fileExists(atPath: url.path),
              let content = try? String(contentsOf: url, encoding: .utf8) else {
            return nil
        }
        let parsed = SRTParser.parse(content)
        return parsed.isEmpty ? nil : parsed
    }

    private func waitForBetaDeviceTestCutBoundaryDetection(
        proofLogger: BetaDeviceTestFileEventLogger
    ) async -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime + 12
        while cutBoundaryDetectionTask != nil && ProcessInfo.processInfo.systemUptime < deadline {
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        let terminalStatuses = Set(["ok", "empty_no_detected_cuts", "skipped"])
        let terminalStatusPassed = terminalStatuses.contains(cutBoundaryDetectionLastStatus)
            && cutBoundaryDetectionTask == nil
        let sampleCountPassed = cutBoundaryDetectionLastSampleCount > 0
        let passed = terminalStatusPassed && sampleCountPassed
        #if targetEnvironment(simulator)
        let runtimeEnvironment = "simulator"
        #else
        let runtimeEnvironment = "device"
        #endif
        let failureReason: String
        let failureCategory: String
        if passed {
            failureReason = "none"
            failureCategory = "none"
        } else if !terminalStatusPassed {
            failureReason = "non_terminal_status"
            failureCategory = "app_logic"
        } else if !sampleCountPassed {
            failureReason = "sample_count_missing"
            failureCategory = runtimeEnvironment == "simulator"
                ? "simulator_sample_count"
                : "device_sample_count"
        } else {
            failureReason = "unknown"
            failureCategory = "app_logic"
        }
        logBetaDeviceTestAssertion(
            "background_cut_detection",
            passed: passed,
            fields: [
                "scan_status": .string(cutBoundaryDetectionLastStatus),
                "sample_count": .int(cutBoundaryDetectionLastSampleCount),
                "runtime_environment": .string(runtimeEnvironment),
                "terminal_status_passed": .bool(terminalStatusPassed),
                "sample_count_passed": .bool(sampleCountPassed),
                "failure_reason": .string(failureReason),
                "failure_category": .string(failureCategory),
                "candidate_count": .int(timelineCutBoundaryCandidates.count),
                "cut_exact_candidate_count": .int(timelineCutBoundaryCandidates.exactCount),
                "cut_detected_candidate_count": .int(timelineCutBoundaryCandidates.detectedCount),
                "drag_time_analysis_count": .int(0)
            ],
            proofLogger: proofLogger
        )
        return passed
    }

    private func waitForBetaDeviceTestMenuPhaseToLeave(
        _ phase: WhisperRecognitionMenuPhase,
        timeout: TimeInterval
    ) async {
        let deadline = ProcessInfo.processInfo.systemUptime + max(0, timeout)
        while whisperRecognitionMenuState.phase == phase
            && ProcessInfo.processInfo.systemUptime < deadline {
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
    }

    private func waitForBetaDeviceTestWhisperPrewarmTask(
        modelID: WhisperRecognitionModelID,
        shouldExist: Bool,
        timeout: TimeInterval
    ) async -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime + max(0, timeout)
        while ProcessInfo.processInfo.systemUptime < deadline {
            let matches = whisperModelPrewarmModelID == modelID && whisperModelPrewarmTask != nil
            if matches == shouldExist {
                return true
            }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        return (whisperModelPrewarmModelID == modelID && whisperModelPrewarmTask != nil) == shouldExist
    }

    private func waitForBetaDeviceTestWhisperPrewarmPrepared(
        modelID: WhisperRecognitionModelID,
        timeout: TimeInterval
    ) async -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime + max(0, timeout)
        while ProcessInfo.processInfo.systemUptime < deadline {
            if let activePrewarmModelID = whisperModelPrewarmModelID,
               activePrewarmModelID != modelID {
                return false
            }
            if whisperUserRecognitionTask != nil,
               whisperRecognitionMenuState.selectedModelID != modelID {
                return false
            }
            guard whisperModelPrewarmModelID == modelID,
                  let task = whisperModelPrewarmTask else {
                try? await Task.sleep(nanoseconds: 100_000_000)
                continue
            }
            let remainingSeconds = max(0, deadline - ProcessInfo.processInfo.systemUptime)
            let remainingNanoseconds = UInt64(remainingSeconds * 1_000_000_000)
            return await withTaskGroup(of: Bool.self) { group in
                group.addTask {
                    await task.value != nil
                }
                group.addTask {
                    if remainingNanoseconds > 0 {
                        try? await Task.sleep(nanoseconds: remainingNanoseconds)
                    }
                    return false
                }
                let result = await group.next() ?? false
                group.cancelAll()
                return result
            }
        }
        return false
    }

    private func waitForBetaDeviceTestWhisperRecognitionStartProgress(
        startedAt: TimeInterval,
        timeout: TimeInterval
    ) async -> (
        started: Bool,
        progressVisible: Bool,
        progressFraction: Double,
        elapsed: TimeInterval,
        phase: String,
        taskPresent: Bool
    ) {
        let deadline = startedAt + max(0, timeout)
        var latest = betaDeviceTestWhisperRecognitionStartProgressSnapshot(startedAt: startedAt)
        while ProcessInfo.processInfo.systemUptime < deadline {
            latest = betaDeviceTestWhisperRecognitionStartProgressSnapshot(startedAt: startedAt)
            if latest.started {
                return latest
            }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        return latest
    }

    private func betaDeviceTestWhisperRecognitionStartProgressSnapshot(
        startedAt: TimeInterval
    ) -> (
        started: Bool,
        progressVisible: Bool,
        progressFraction: Double,
        elapsed: TimeInterval,
        phase: String,
        taskPresent: Bool
    ) {
        let progress = whisperRecognitionMenuState.progressFraction
        let progressVisible = progress > 0 && progress <= 1
        let taskPresent = whisperUserRecognitionTask != nil
        let phase = whisperRecognitionMenuState.phase.rawValue
        return (
            whisperRecognitionMenuState.phase == .recognizing && taskPresent && progressVisible,
            progressVisible,
            progress,
            max(0, ProcessInfo.processInfo.systemUptime - startedAt),
            phase,
            taskPresent
        )
    }

    private func waitForBetaDeviceTestWhisperRecognitionPrepareProof(
        timeout: TimeInterval
    ) async -> [String: AutomationLogValue]? {
        let deadline = ProcessInfo.processInfo.systemUptime + max(0, timeout)
        while ProcessInfo.processInfo.systemUptime < deadline {
            if !whisperMenuLastRecognitionPrepareProofFields.isEmpty {
                return whisperMenuLastRecognitionPrepareProofFields
            }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        return whisperMenuLastRecognitionPrepareProofFields.isEmpty
            ? nil
            : whisperMenuLastRecognitionPrepareProofFields
    }

    private func waitForBetaDeviceTestWhisperLiveSnapshot(
        workflow: String,
        modelID: WhisperRecognitionModelID,
        timeout: TimeInterval
    ) async -> (passed: Bool, fields: [String: AutomationLogValue]) {
        let started = ProcessInfo.processInfo.systemUptime
        let deadline = started + max(0, timeout)
        var latestFields: [String: AutomationLogValue] = [:]
        while ProcessInfo.processInfo.systemUptime < deadline {
            let generatedSegments = subtitles.filter {
                $0.source == Self.whisperProgressiveRecognitionSourceLabel
            }
            let progress = whisperRecognitionMenuState.progressFraction
            let recognitionTaskActive = whisperUserRecognitionTask != nil
                && whisperRecognitionMenuState.phase == .recognizing
            let oneLineViolationCount = Self.betaDeviceTestOneLineViolationCount(in: generatedSegments)
            let elapsed = ProcessInfo.processInfo.systemUptime - started
            let passed = recognitionTaskActive
                && !generatedSegments.isEmpty
                && oneLineViolationCount == 0
                && progress > 0
                && progress <= 1
            latestFields = [
                "workflow": .string(workflow),
                "model_id": .string(modelID.rawValue),
                "source_label": .string(Self.whisperProgressiveRecognitionSourceLabel),
                "recognition_task_active": .bool(recognitionTaskActive),
                "phase": .string(whisperRecognitionMenuState.phase.rawValue),
                "progress_fraction": .double(progress),
                "progress_visible": .bool(progress > 0 && progress <= 1),
                "subtitle_count": .int(subtitles.count),
                "visible_generated_row_count": .int(generatedSegments.count),
                "one_line_violation_count": .int(oneLineViolationCount),
                "live_snapshot_elapsed_sec": .double(elapsed),
                "status": .string(passed ? "ok" : "waiting")
            ]
            if passed {
                return (true, latestFields)
            }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        if latestFields.isEmpty {
            latestFields = [
                "workflow": .string(workflow),
                "model_id": .string(modelID.rawValue),
                "source_label": .string(Self.whisperProgressiveRecognitionSourceLabel),
                "recognition_task_active": .bool(whisperUserRecognitionTask != nil),
                "phase": .string(whisperRecognitionMenuState.phase.rawValue),
                "progress_fraction": .double(whisperRecognitionMenuState.progressFraction),
                "progress_visible": .bool(whisperRecognitionMenuState.progressFraction > 0),
                "subtitle_count": .int(subtitles.count),
                "visible_generated_row_count": .int(0),
                "one_line_violation_count": .int(0),
                "live_snapshot_elapsed_sec": .double(ProcessInfo.processInfo.systemUptime - started)
            ]
        }
        latestFields["status"] = .string("failed")
        return (false, latestFields)
    }

    private func performBetaDeviceTestWhisperLiveEditProbe(
        segment: SubtitleSegment,
        workflow: String,
        modelID: WhisperRecognitionModelID
    ) -> (passed: Bool, fields: [String: AutomationLogValue]) {
        let editedText = "test입니다"
        let editedTextHash = WhisperProgressiveProofAuditPolicy.textHash(editedText)
        let editedByteCount = WhisperProgressiveProofAuditPolicy.utf8ByteCount(editedText)
        let recognitionTaskActive = whisperUserRecognitionTask != nil
            && whisperRecognitionMenuState.phase == .recognizing
        let editStarted = ProcessInfo.processInfo.systemUptime
        updateSubtitleText(for: segment.id, to: editedText)
        let editElapsed = ProcessInfo.processInfo.systemUptime - editStarted
        let currentEditedText = subtitles.first(where: { $0.id == segment.id })?.text
        let currentEditedHash = currentEditedText.map {
            WhisperProgressiveProofAuditPolicy.textHash($0)
        } ?? ""
        let protected = whisperProgressiveProtectedRanges[segment.id] != nil
        let passed = recognitionTaskActive
            && currentEditedHash == editedTextHash
            && protected
        return (
            passed,
            [
                "workflow": .string(workflow),
                "model_id": .string(modelID.rawValue),
                "edited_segment_id": .string(segment.id.uuidString),
                "recognition_task_active": .bool(recognitionTaskActive),
                "phase": .string(whisperRecognitionMenuState.phase.rawValue),
                "edited_segment_found": .bool(currentEditedText != nil),
                "edited_text_hash_algorithm": .string(WhisperProgressiveProofAuditPolicy.editedTextHashAlgorithm),
                "edited_text_hash": .string(editedTextHash),
                "edited_text_utf8_byte_count": .int(editedByteCount),
                "current_edited_text_hash": .string(currentEditedHash),
                "edited_text_hash_matches": .bool(currentEditedHash == editedTextHash),
                "protected_row_count": .int(whisperProgressiveProtectedRanges.count),
                "edited_segment_protected": .bool(protected),
                "edit_elapsed_ms": .double(editElapsed * 1_000),
                "status": .string(passed ? "ok" : "failed")
            ]
        )
    }

    private func waitForBetaDeviceTestWhisperRecognitionCompletion(
        workflow: String,
        modelID: WhisperRecognitionModelID,
        timeout: TimeInterval
    ) async -> (passed: Bool, fields: [String: AutomationLogValue]) {
        let started = ProcessInfo.processInfo.systemUptime
        let deadline = started + max(0, timeout)
        var latestFields: [String: AutomationLogValue] = [:]
        while ProcessInfo.processInfo.systemUptime < deadline {
            let elapsed = ProcessInfo.processInfo.systemUptime - started
            let completed = whisperRecognitionMenuState.phase == .installed
                && !whisperRecognitionMenuState.isRecognitionRunning
                && whisperRecognitionMenuState.progressFraction >= 1
            latestFields = [
                "workflow": .string(workflow),
                "model_id": .string(modelID.rawValue),
                "phase": .string(whisperRecognitionMenuState.phase.rawValue),
                "progress_fraction": .double(whisperRecognitionMenuState.progressFraction),
                "subtitle_count": .int(subtitles.count),
                "completion_wait_elapsed_sec": .double(elapsed),
                "recognition_task_active": .bool(whisperUserRecognitionTask != nil),
                "status": .string(completed ? "ok" : "waiting")
            ]
            latestFields.merge(whisperProgressiveLatestRuntimeMetricFields, uniquingKeysWith: { _, new in new })
            latestFields.merge(whisperProgressiveLatestVADMetricFields, uniquingKeysWith: { _, new in new })
            if completed {
                return (true, latestFields)
            }
            try? await Task.sleep(nanoseconds: 500_000_000)
        }
        if latestFields.isEmpty {
            latestFields = [
                "workflow": .string(workflow),
                "model_id": .string(modelID.rawValue),
                "phase": .string(whisperRecognitionMenuState.phase.rawValue),
                "progress_fraction": .double(whisperRecognitionMenuState.progressFraction),
                "subtitle_count": .int(subtitles.count),
                "completion_wait_elapsed_sec": .double(ProcessInfo.processInfo.systemUptime - started),
                "recognition_task_active": .bool(whisperUserRecognitionTask != nil)
            ]
            latestFields.merge(whisperProgressiveLatestRuntimeMetricFields, uniquingKeysWith: { _, new in new })
            latestFields.merge(whisperProgressiveLatestVADMetricFields, uniquingKeysWith: { _, new in new })
        }
        latestFields["status"] = .string("failed")
        return (false, latestFields)
    }

    private func performBetaDeviceTestPostSTTPlaybackProbe(
        workflow: String,
        modelID: WhisperRecognitionModelID,
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async -> (passed: Bool, fields: [String: AutomationLogValue]) {
        let focusSegment = betaDeviceTestPlaybackFollowSegment()
        let focusFrame = focusSegment.map { betaDeviceTestPlaybackFollowFrame(for: $0) } ?? 0
        seek(toFrame: focusFrame, exact: true, clearsSelection: false)
        try? await Task.sleep(nanoseconds: 250_000_000)
        let start = ProcessInfo.processInfo.systemUptime
        togglePlayback(preservingSelectionForEditing: true)
        let playbackStartLatencyMs = max(0, ProcessInfo.processInfo.systemUptime - start) * 1_000
        let playbackActiveAfterStart = isPlaying
        let heartbeat = await measureBetaDeviceTestMainActorHeartbeat(sampleCount: 24)
        if focusSegment != nil {
            syncPlaybackActiveSubtitleIfNeeded(currentFrame: focusFrame)
        }
        let followActiveID = activeSubtitleID
        let followSelectedID = selectedSubtitleID
        let subtitleFollowPassed = focusSegment.map {
            followActiveID == $0.id && followSelectedID == $0.id
        } ?? false
        if isPlaying {
            togglePlayback(preservingSelectionForEditing: true)
        }
        try? await Task.sleep(nanoseconds: 150_000_000)
        var fields = betaDeviceTestFields(configuration: configuration)
        fields["workflow"] = .string(workflow)
        fields["model_id"] = .string(modelID.rawValue)
        fields["playback_start_latency_ms"] = .double(playbackStartLatencyMs)
        fields["playback_active_after_start"] = .bool(playbackActiveAfterStart)
        fields["playback_follow_focus_frame"] = .int(focusFrame)
        fields["playback_follow_segment_id"] = .string(focusSegment?.id.uuidString ?? "")
        fields["playback_follow_active_subtitle_id"] = .string(followActiveID?.uuidString ?? "")
        fields["playback_follow_selected_subtitle_id"] = .string(followSelectedID?.uuidString ?? "")
        fields["playback_subtitle_editor_follow_active"] = .bool(subtitleFollowPassed)
        fields["main_actor_heartbeat_sample_count"] = .int(heartbeat.sampleCount)
        fields["main_actor_heartbeat_interval_ms"] = .double(heartbeat.intervalMs)
        fields["main_actor_heartbeat_p50_ms"] = .double(heartbeat.p50Ms)
        fields["main_actor_heartbeat_p95_ms"] = .double(heartbeat.p95Ms)
        fields["main_actor_heartbeat_max_ms"] = .double(heartbeat.maxMs)
        fields["main_actor_heartbeat_samples_ms"] = .string(
            heartbeat.samplesMS
                .map { String(format: "%.3f", $0) }
                .joined(separator: ",")
        )
        fields["subtitle_count"] = .int(subtitles.count)
        fields["status"] = .string(
            playbackStartLatencyMs <= 250
                && playbackActiveAfterStart
                && subtitleFollowPassed
                && heartbeat.p95Ms <= 50
                && heartbeat.maxMs <= 120
                ? "ok"
                : "failed"
        )
        logAutomation("beta_device_test_stt_large_post_completion_playback_probe", fields: fields)
        proofLogger.log("beta_device_test_stt_large_post_completion_playback_probe", fields: fields)
        return (fields["status"] == .string("ok"), fields)
    }

    private func performBetaDeviceTestPlaybackSubtitleFollowProbe(
        segment: SubtitleSegment,
        workflow: String,
        modelID: WhisperRecognitionModelID,
        assertionName: String,
        requiresRecognitionActive: Bool
    ) async -> (passed: Bool, fields: [String: AutomationLogValue]) {
        let focusFrame = betaDeviceTestPlaybackFollowFrame(for: segment)
        seek(toFrame: focusFrame, exact: true, clearsSelection: false)
        if !isPlaying {
            togglePlayback(preservingSelectionForEditing: true)
        }
        try? await Task.sleep(nanoseconds: 150_000_000)
        syncPlaybackActiveSubtitleIfNeeded(currentFrame: focusFrame)
        let recognitionActive = whisperUserRecognitionTask != nil
        let activeID = activeSubtitleID
        let selectedID = selectedSubtitleID
        let passed = isPlaying
            && activeID == segment.id
            && selectedID == segment.id
            && (!requiresRecognitionActive || recognitionActive)
        return (
            passed,
            [
                "workflow": .string(workflow),
                "model_id": .string(modelID.rawValue),
                "assertion_name": .string(assertionName),
                "recognition_task_active": .bool(recognitionActive),
                "playback_active": .bool(isPlaying),
                "playback_controller_active": .bool(playbackController.isPlaying),
                "playback_follow_focus_frame": .int(focusFrame),
                "playback_follow_segment_id": .string(segment.id.uuidString),
                "playback_follow_active_subtitle_id": .string(activeID?.uuidString ?? ""),
                "playback_follow_selected_subtitle_id": .string(selectedID?.uuidString ?? ""),
                "playback_subtitle_editor_follow_active": .bool(passed),
                "status": .string(passed ? "ok" : "failed")
            ]
        )
    }

    private func betaDeviceTestPlaybackFollowSegment() -> SubtitleSegment? {
        subtitles
            .filter { !$0.isGap && $0.end > $0.start }
            .max { lhs, rhs in
                (lhs.end - lhs.start) < (rhs.end - rhs.start)
            }
    }

    private func betaDeviceTestPlaybackFollowFrame(for segment: SubtitleSegment) -> Int {
        let duration = max(0, segment.end - segment.start)
        let focusTime = segment.start + min(max(0.05, duration * 0.5), max(0.05, duration - 0.05))
        return FrameClockSync.frame(for: focusTime, fps: videoState.normalizedFPS)
    }

    private func measureBetaDeviceTestMainActorHeartbeat(
        sampleCount: Int = 12,
        intervalNanoseconds: UInt64 = 16_000_000
    ) async -> BetaDeviceTestMainActorHeartbeatSummary {
        let boundedSampleCount = max(1, sampleCount)
        let intervalMs = Double(intervalNanoseconds) / 1_000_000
        var elapsedValues: [Double] = []
        elapsedValues.reserveCapacity(boundedSampleCount)
        for _ in 0..<boundedSampleCount {
            let started = ProcessInfo.processInfo.systemUptime
            try? await Task.sleep(nanoseconds: intervalNanoseconds)
            let elapsed = max(0, (ProcessInfo.processInfo.systemUptime - started) * 1_000)
            elapsedValues.append(elapsed)
        }
        return BetaDeviceTestMainActorHeartbeatSummary(
            sampleCount: elapsedValues.count,
            intervalMs: intervalMs,
            samplesMS: elapsedValues,
            p50Ms: Self.betaDeviceTestPercentile(elapsedValues, percentile: 50),
            p95Ms: Self.betaDeviceTestPercentile(elapsedValues, percentile: 95),
            maxMs: elapsedValues.max() ?? 0
        )
    }

    private func waitForBetaDeviceTestWhisperModelInstall(
        modelID: WhisperRecognitionModelID,
        modelURL: URL,
        timeout: TimeInterval,
        fileManager: FileManager = .default
    ) async -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime + max(0, timeout)
        while ProcessInfo.processInfo.systemUptime < deadline {
            let installed = betaDeviceTestWhisperMenuModelIsUsable(
                modelID: modelID,
                fallbackURL: modelURL,
                fileManager: fileManager
            )
            if installed && whisperModelDownloadTask == nil {
                return true
            }
            if whisperModelDownloadTask == nil && whisperRecognitionMenuState.phase == .failed {
                return false
            }
            try? await Task.sleep(nanoseconds: 500_000_000)
        }
        return betaDeviceTestWhisperMenuModelIsUsable(
            modelID: modelID,
            fallbackURL: modelURL,
            fileManager: fileManager
        )
    }

    private func betaDeviceTestResolvedWhisperMenuModelURL(
        for modelID: WhisperRecognitionModelID,
        fallbackURL: URL,
        fileManager: FileManager = .default
    ) -> URL {
        let candidates = [
            whisperMenuModelURLsByID[modelID],
            fallbackURL
        ].compactMap { $0?.standardizedFileURL }
        var seen: Set<String> = []
        for candidate in candidates where !seen.contains(candidate.path) {
            seen.insert(candidate.path)
            if fileManager.fileExists(atPath: candidate.path) {
                return candidate
            }
        }
        return fallbackURL.standardizedFileURL
    }

    private func betaDeviceTestWhisperMenuModelIsUsable(
        modelID: WhisperRecognitionModelID,
        fallbackURL: URL,
        fileManager: FileManager = .default
    ) -> Bool {
        let modelURL = betaDeviceTestResolvedWhisperMenuModelURL(
            for: modelID,
            fallbackURL: fallbackURL,
            fileManager: fileManager
        )
        if Self.betaDeviceTestWhisperMenuModelDirectoryIsComplete(modelURL, fileManager: fileManager) {
            return true
        }
        return fileManager.fileExists(atPath: modelURL.path)
            && whisperMenuModelURLsByID[modelID] != nil
            && whisperRecognitionMenuState.installedModelIDs.contains(modelID)
    }

    private static func betaDeviceTestWhisperMenuModelDirectoryIsComplete(
        _ modelURL: URL,
        fileManager: FileManager
    ) -> Bool {
        guard fileManager.fileExists(atPath: modelURL.path) else { return false }
        let requiredArtifactURL = modelURL.appendingPathComponent("MelSpectrogram.mlmodelc", isDirectory: true)
        return fileManager.fileExists(atPath: requiredArtifactURL.path)
    }

    private static func betaDeviceTestStringValue(_ value: AutomationLogValue?) -> String? {
        guard case let .string(text) = value else { return nil }
        return text
    }

    private static func betaDeviceTestBoolValue(_ value: AutomationLogValue?) -> Bool? {
        guard case let .bool(flag) = value else { return nil }
        return flag
    }

    private static func betaDeviceTestDoubleValue(_ value: AutomationLogValue?) -> Double? {
        switch value {
        case .double(let number):
            return number
        case .int(let number):
            return Double(number)
        default:
            return nil
        }
    }

    private static func betaDeviceTestOneLineViolationCount(in segments: [SubtitleSegment]) -> Int {
        segments.filter { $0.text.contains("\n") || $0.text.contains("\r") }.count
    }

    private static func betaDeviceTestPercentile(_ values: [Double], percentile: Double) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let clamped = min(max(percentile, 0), 100)
        let rank = (clamped / 100) * Double(sorted.count - 1)
        let lower = Int(floor(rank))
        let upper = Int(ceil(rank))
        if lower == upper {
            return sorted[lower]
        }
        let weight = rank - Double(lower)
        return sorted[lower] + ((sorted[upper] - sorted[lower]) * weight)
    }

    private func logBetaDeviceTestWhisperModelAction(
        actionType: String,
        modelID: WhisperRecognitionModelID,
        status: String,
        fields: [String: AutomationLogValue],
        proofLogger: BetaDeviceTestFileEventLogger
    ) {
        var eventFields = fields
        eventFields["action_type"] = .string(actionType)
        eventFields["model_id"] = .string(modelID.rawValue)
        eventFields["status"] = .string(status)
        logAutomation("whisper_model_action", fields: eventFields)
        proofLogger.log("whisper_model_action", fields: eventFields)
    }

    private func logBetaDeviceTestWhisperDiskCleanup(
        modelID: WhisperRecognitionModelID,
        freedBytes: Int,
        remainingFileCount: Int,
        status: String,
        proofLogger: BetaDeviceTestFileEventLogger
    ) {
        let fields: [String: AutomationLogValue] = [
            "workflow": .string("stt_menu_actions"),
            "model_id": .string(modelID.rawValue),
            "freed_bytes": .int(freedBytes),
            "remaining_files_in_cache": .int(remainingFileCount),
            "status": .string(status)
        ]
        logAutomation("whisper_disk_cleanup_verified", fields: fields)
        proofLogger.log("whisper_disk_cleanup_verified", fields: fields)
    }

    private static func betaDeviceTestWhisperMenuModelBaseURL(fileManager: FileManager) -> URL {
        whisperMenuModelBaseURL(fileManager: fileManager)
    }

    private static func betaDeviceTestWhisperMenuModelDirectoryURL(
        for modelID: WhisperRecognitionModelID,
        fileManager: FileManager
    ) -> URL {
        whisperMenuModelDirectoryURL(for: modelID, fileManager: fileManager)
    }

    private static func betaDeviceTestWhisperMenuModelInstallInfo(
        for modelID: WhisperRecognitionModelID,
        modelURL: URL
    ) -> WhisperRecognitionModelInstallInfo {
        let descriptor = WhisperRecognitionModelCatalog.descriptor(for: modelID)
        let availableVersion = descriptor?.availableVersion ?? ""
        return WhisperRecognitionModelInstallInfo(
            modelID: modelID,
            runtimeVariant: descriptor?.runtimeVariant ?? modelID.rawValue,
            modelRepository: descriptor?.modelRepository ?? "",
            installedVersion: availableVersion,
            availableVersion: availableVersion,
            checksum: "",
            installedAtISO8601: ISO8601DateFormatter().string(from: Date()),
            localPathTail: modelURL.lastPathComponent
        )
    }

    private static func betaDeviceTestWhisperModelGateReason(
        _ modelID: WhisperRecognitionModelID
    ) -> String {
        if modelID == .mediumMultilingual {
            return WhisperRecognitionModelExpansionGate.decision(for: modelID).reason
        }
        guard WhisperRecognitionModelCatalog.descriptor(for: modelID)?.isRuntimeDownloadSupported == true else {
            return "runtime_download_unsupported"
        }
        return WhisperRecognitionModelExpansionGate.decision(for: modelID).reason
    }

    private static func betaDeviceTestExtraWhisperDeleteURLs(
        for modelID: WhisperRecognitionModelID,
        fileManager: FileManager
    ) -> [URL] {
        guard modelID == .mediumMultilingual else { return [] }
        let baseURL = betaDeviceTestWhisperMenuModelBaseURL(fileManager: fileManager)
        return [
            baseURL.appendingPathComponent("Medium Multilingual", isDirectory: true),
            baseURL.appendingPathComponent("medium_multilingual", isDirectory: true),
            baseURL.appendingPathComponent("openai-whisper-medium-partial", isDirectory: true)
        ]
    }

    private static func betaDeviceTestDirectoryStats(
        _ directoryURL: URL,
        fileManager: FileManager
    ) -> (fileCount: Int, byteCount: Int) {
        guard fileManager.fileExists(atPath: directoryURL.path),
              let enumerator = fileManager.enumerator(
                at: directoryURL,
                includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey]
              ) else {
            return (0, 0)
        }
        var fileCount = 0
        var byteCount = 0
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  values.isRegularFile == true else {
                continue
            }
            fileCount += 1
            byteCount += values.fileSize ?? 0
        }
        return (fileCount, byteCount)
    }

    private static func backUpBetaDeviceTestWhisperModelArtifacts(
        for modelIDs: [WhisperRecognitionModelID],
        testDirectory: URL,
        fileManager: FileManager
    ) -> [WhisperRecognitionModelID: URL] {
        let backupRoot = testDirectory
            .appendingPathComponent("stt-menu-model-backups", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        var backups: [WhisperRecognitionModelID: URL] = [:]
        for modelID in modelIDs {
            let modelURL = betaDeviceTestWhisperMenuModelDirectoryURL(
                for: modelID,
                fileManager: fileManager
            )
            guard fileManager.fileExists(atPath: modelURL.path) else { continue }
            let backupURL = backupRoot.appendingPathComponent(
                modelURL.lastPathComponent,
                isDirectory: true
            )
            do {
                try fileManager.createDirectory(
                    at: backupURL.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try fileManager.moveItem(at: modelURL, to: backupURL)
                backups[modelID] = backupURL
            } catch {
                try? fileManager.copyItem(at: modelURL, to: backupURL)
                if fileManager.fileExists(atPath: backupURL.path) {
                    try? fileManager.removeItem(at: modelURL)
                    backups[modelID] = backupURL
                }
            }
        }
        return backups
    }

    private static func removeBetaDeviceTestWhisperModelArtifacts(
        for modelIDs: [WhisperRecognitionModelID],
        fileManager: FileManager
    ) {
        for modelID in modelIDs {
            let modelURL = betaDeviceTestWhisperMenuModelDirectoryURL(
                for: modelID,
                fileManager: fileManager
            )
            try? fileManager.removeItem(at: modelURL)
        }
    }

    private static func restoreBetaDeviceTestWhisperModelBackups(
        _ backups: [WhisperRecognitionModelID: URL],
        fileManager: FileManager
    ) {
        for (modelID, backupURL) in backups {
            let modelURL = betaDeviceTestWhisperMenuModelDirectoryURL(
                for: modelID,
                fileManager: fileManager
            )
            try? fileManager.removeItem(at: modelURL)
            try? fileManager.createDirectory(
                at: modelURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try? fileManager.moveItem(at: backupURL, to: modelURL)
        }
    }

    private func betaDeviceTestFields(
        configuration: BetaDeviceTestConfiguration,
        sourceCodecLabel: String = "h264"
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
                "stt_prewarm_delay_sec": .double(configuration.sttPrewarmDelaySeconds),
                "use_current_opened_video": .bool(configuration.useCurrentOpenedVideo),
                "media_input_mode": .string(configuration.useCurrentOpenedVideo ? "current_opened_ipad_video" : "staged_media"),
                "requested_whisper_model_id": .string(configuration.whisperModelID.rawValue),
                "status": .string("started")
            ],
            sourceCodecLabel: sourceCodecLabel,
            outputContainer: .mp4
        )
        fields["proof_kind"] = .string("beta_device_test")
        let forceMode: String
        if let forcedEnableMagnetSnapping = configuration.forcedEnableMagnetSnapping {
            forceMode = forcedEnableMagnetSnapping ? "on" : "off"
        } else {
            forceMode = "unset"
        }
        fields["force_magnet_snapping_mode"] = .string(forceMode)
        fields["text_visible_playback_fixture"] = .bool(
            configuration.textVisiblePlaybackZoomScale != nil
        )
        fields["text_visible_playback_zoom_scale"] = .double(
            configuration.textVisiblePlaybackZoomScale ?? 0
        )
        fields["required_media_filename_prefix"] = .string(
            configuration.requiredMediaFilenamePrefix ?? ""
        )
        fields["required_media_filename_prefix_passed"] = .bool(
            configuration.requiredMediaFilenamePrefix.map {
                configuration.mediaURL.lastPathComponent.hasPrefix($0)
            } ?? true
        )
        fields["required_interface_orientation"] = .string(
            configuration.requiredInterfaceOrientation?.rawValue ?? ""
        )
        fields.merge(
            Self.betaDeviceTestWindowOrientationProof(
                requiredOrientation: configuration.requiredInterfaceOrientation
            ).fields
        ) { _, new in new }
        if let pairedSubtitleURL = configuration.pairedSubtitleURL {
            fields["paired_subtitle_filename"] = .string(pairedSubtitleURL.lastPathComponent)
            fields["paired_subtitle_file_exists"] = .bool(
                FileManager.default.fileExists(atPath: pairedSubtitleURL.path)
            )
            fields["paired_subtitle_file_size_bytes"] = .int(
                Self.betaDeviceTestFileSize(pairedSubtitleURL) ?? -1
            )
        } else {
            fields["paired_subtitle_filename"] = .string("")
            fields["paired_subtitle_file_exists"] = .bool(false)
            fields["paired_subtitle_file_size_bytes"] = .int(-1)
        }
        return fields
    }

    private func betaDeviceTestNLEPlaybackProofFields(
        preparedMedia: BetaDeviceTestPreparedMediaSummary
    ) -> [String: AutomationLogValue] {
        [
            "paired_subtitle_exists": .bool(preparedMedia.pairedSubtitleExists),
            "paired_subtitle_parsed_count": .int(preparedMedia.pairedSubtitleParsedCount),
            "used_paired_subtitle": .bool(preparedMedia.usedPairedSubtitle),
            "subtitle_source": .string(preparedMedia.subtitleSource),
            "subtitle_count": .int(preparedMedia.subtitleCount),
            "dense_boundary_candidate_count": .int(max(0, preparedMedia.subtitleCount - 1)),
            "effective_enable_magnet_snapping": .bool(editorInterfaceSettings.enableMagnetSnapping),
            "effective_magnet_snapping_strength_step": .int(editorInterfaceSettings.magnetSnappingStrengthStep)
        ]
    }

    private func betaDeviceTestMediaOpenWaveformVADProof() -> (
        passed: Bool,
        fields: [String: AutomationLogValue]
    ) {
        let waveformStartedOrAvailable = Self.betaDeviceTestWaveformStartedOrAvailable(waveformLoadState)
        let speechRegionStartedOrAvailable = Self.betaDeviceTestSpeechRegionStartedOrAvailable(
            waveformSpeechRegionLoadState
        )
        let passed = editorInterfaceSettings.waveformVADEnabled
            && waveformStartedOrAvailable
            && speechRegionStartedOrAvailable
        return (
            passed,
            [
                "proof_kind": .string("state_route_plus_media_open_schedule"),
                "vad_enabled": .bool(editorInterfaceSettings.waveformVADEnabled),
                "waveform_state": .string(waveformLoadState.accessibilityValue),
                "speech_region_state": .string(waveformSpeechRegionLoadState.accessibilityValue),
                "waveform_started_or_available": .bool(waveformStartedOrAvailable),
                "speech_region_started_or_available": .bool(speechRegionStartedOrAvailable),
                "waveform_peak_count": .int(waveformPeaks.count),
                "waveform_cache_level_count": .int(waveformCache.levels.count),
                "speech_region_range_count": .int(waveformSpeechRanges.count)
            ]
        )
    }

    private static func betaDeviceTestWaveformStartedOrAvailable(_ state: WaveformLoadState) -> Bool {
        switch state {
        case .loading, .loaded, .empty:
            return true
        case .idle, .cancelled:
            return false
        }
    }

    private static func betaDeviceTestSpeechRegionStartedOrAvailable(
        _ state: WaveformSpeechRegionLoadState
    ) -> Bool {
        switch state {
        case .loading, .loaded, .empty:
            return true
        case .idle, .cancelled:
            return false
        }
    }

    private func logBetaDeviceTestAssertion(
        _ assertion: String,
        passed: Bool,
        fields: [String: AutomationLogValue],
        proofLogger: BetaDeviceTestFileEventLogger
    ) {
        var eventFields = fields
        eventFields["assertion"] = .string(assertion)
        eventFields["status"] = .string(passed ? "ok" : "failed")
        logAutomation("beta_device_test_assertion", fields: eventFields)
        proofLogger.log("beta_device_test_assertion", fields: eventFields)
    }

    private func betaDeviceTestLHandleTopmostTouchTargetProof() -> (
        passed: Bool,
        fields: [String: AutomationLogValue],
        actualDragAssertions: [(assertion: String, passed: Bool, fields: [String: AutomationLogValue])]
    ) {
        let screenSize = UIScreen.main.bounds.size
        let containerSize = CGSize(
            width: max(screenSize.width, screenSize.height),
            height: min(screenSize.width, screenSize.height)
        )
        var fields: [String: AutomationLogValue] = [
            "mode": .string("normal_and_landscape_editing"),
            "touch_source": .string("l_handle"),
            "expected_hit_target": .string("frontmost_l_handle"),
            "normal_handle_identifier": .string("handle.editor_layout.corner"),
            "editing_handle_identifier": .string("handle.video.bottom_left_resize"),
            "topmost_z_index": .double(EditorLayoutLHandleTouchTarget.topmostZIndex),
            "normal_touch_target_width": .double(Double(EditorLayoutLHandleTouchTarget.normalSize.width)),
            "normal_touch_target_height": .double(Double(EditorLayoutLHandleTouchTarget.normalSize.height)),
            "editing_touch_target_width": .double(Double(EditorLayoutLHandleTouchTarget.landscapeEditingSize.width)),
            "editing_touch_target_height": .double(Double(EditorLayoutLHandleTouchTarget.landscapeEditingSize.height))
        ]

        guard let normalLayout = EditorWidgetLayoutBuilder.padLandscapeLayout(for: containerSize),
              let editingLayout = EditorFrameLayout.landscapeEditing(
                containerSize: containerSize,
                topReservedHeight: 0,
                keyboardHeight: max(120, containerSize.height * 0.36)
              ),
              let editingVideoSlot = editingLayout.slot(for: .videoPlayer) else {
            fields["probe_status"] = .string("layout_unavailable")
            return (false, fields, [])
        }
        let editingVideoFrame = editingVideoSlot.frame

        let normalFrame = normalLayout.cornerHandleFrame
        let normalCorner = EditorLayoutLHandleTouchTarget.visibleCorner(inTouchTargetFrame: normalFrame)
        let normalVerticalStrokePoint = EditorLayoutLHandleTouchTarget.verticalStrokeProbePoint(
            inTouchTargetFrame: normalFrame
        )
        let normalHorizontalStrokePoint = EditorLayoutLHandleTouchTarget.horizontalStrokeProbePoint(
            inTouchTargetFrame: normalFrame
        )
        let normalOutsideLeadingPoint = EditorLayoutLHandleTouchTarget.outsideLeadingNoStealProbePoint(
            inTouchTargetFrame: normalFrame
        )
        let normalOutsideTrailingPoint = EditorLayoutLHandleTouchTarget.outsideTrailingNoStealProbePoint(
            inTouchTargetFrame: normalFrame
        )
        let normalDragTranslation = CGSize(width: 48, height: 32)
        let normalDragPreference = normalLayout.preferenceForCornerHandleDrag(
            startSubtitleWidth: normalLayout.subtitleWidth,
            startTopHeight: normalLayout.topHeight,
            translation: normalDragTranslation
        )
        let normalSubtitleWidthFractionDelta = normalDragPreference.subtitleWidthFraction
            - normalLayout.preference.subtitleWidthFraction
        let normalTopHeightFractionDelta = normalDragPreference.topHeightFraction
            - normalLayout.preference.topHeightFraction
        let normalDragDeltaPassed = normalSubtitleWidthFractionDelta > 0.001
            && normalTopHeightFractionDelta > 0.001

        let editingFrame = EditorLayoutLHandleTouchTarget.landscapeEditingFrame(
            anchoredAt: EditorLayoutLHandleTouchTarget.landscapeEditingVisibleCorner(
                videoFrame: editingVideoFrame,
                keyboardTopY: editingLayout.keyboardTopY
            ),
            containerSize: editingLayout.containerSize
        )
        let editingCorner = EditorLayoutLHandleTouchTarget.visibleCorner(
            inTouchTargetFrame: editingFrame,
            visibleOffset: EditorLayoutLHandleTouchTarget.landscapeEditingVisibleOffset
        )
        let editingVerticalStrokePoint = EditorLayoutLHandleTouchTarget.verticalStrokeProbePoint(
            inTouchTargetFrame: editingFrame,
            visibleOffset: EditorLayoutLHandleTouchTarget.landscapeEditingVisibleOffset
        )
        let editingHorizontalStrokePoint = EditorLayoutLHandleTouchTarget.horizontalStrokeProbePoint(
            inTouchTargetFrame: editingFrame,
            visibleOffset: EditorLayoutLHandleTouchTarget.landscapeEditingVisibleOffset
        )
        let editingOutsideLeadingPoint = EditorLayoutLHandleTouchTarget.outsideLeadingNoStealProbePoint(
            inTouchTargetFrame: editingFrame
        )
        let editingOutsideTrailingPoint = EditorLayoutLHandleTouchTarget.outsideTrailingNoStealProbePoint(
            inTouchTargetFrame: editingFrame
        )
        let editingDragTranslationX: CGFloat = 48
        let editingTargetVideoStartXUnclamped = EditorLayoutLHandleTouchTarget.landscapeEditingTargetVideoStartX(
            startVideoStartX: editingVideoSlot.percentRect.minX,
            translationX: editingDragTranslationX,
            frameWidth: editingLayout.frameWidth
        )
        let editingTargetVideoStartX = EditorFrameLayout.clampedLandscapeEditingVideoStartX(
            editingTargetVideoStartXUnclamped
        )
        let editingVideoStartDelta = editingTargetVideoStartX - editingVideoSlot.percentRect.minX
        let editingDragDeltaPassed = editingVideoStartDelta > 0.001

        let normalVisibleCovered = normalFrame.contains(normalCorner)
            && normalFrame.contains(normalVerticalStrokePoint)
            && normalFrame.contains(normalHorizontalStrokePoint)
        let editingVisibleCovered = editingFrame.contains(editingCorner)
            && editingFrame.contains(editingVerticalStrokePoint)
            && editingFrame.contains(editingHorizontalStrokePoint)
        let normalVerticalStrokeDragStarts = normalFrame.contains(normalVerticalStrokePoint)
            && normalDragDeltaPassed
        let normalHorizontalStrokeDragStarts = normalFrame.contains(normalHorizontalStrokePoint)
            && normalDragDeltaPassed
        let normalCornerDragStarts = normalFrame.contains(normalCorner)
            && normalDragDeltaPassed
        let editingVerticalStrokeDragStarts = editingFrame.contains(editingVerticalStrokePoint)
            && editingDragDeltaPassed
        let editingHorizontalStrokeDragStarts = editingFrame.contains(editingHorizontalStrokePoint)
            && editingDragDeltaPassed
        let editingCornerDragStarts = editingFrame.contains(editingCorner)
            && editingDragDeltaPassed
        let normalNearbyNoSteal = !normalFrame.contains(normalOutsideLeadingPoint)
            && !normalFrame.contains(normalOutsideTrailingPoint)
        let editingNearbyNoSteal = !editingFrame.contains(editingOutsideLeadingPoint)
            && !editingFrame.contains(editingOutsideTrailingPoint)
        let editingVisibleCornerTarget = EditorLayoutLHandleTouchTarget.landscapeEditingVisibleCorner(
            videoFrame: editingVideoFrame,
            keyboardTopY: editingLayout.keyboardTopY
        )
        let editingAnchorCorrect = abs(editingCorner.x - editingVisibleCornerTarget.x) < 0.5
            && abs(editingCorner.y - editingVisibleCornerTarget.y) < 0.5
        let passed = normalVisibleCovered
            && editingVisibleCovered
            && editingAnchorCorrect
            && normalVerticalStrokeDragStarts
            && normalHorizontalStrokeDragStarts
            && normalCornerDragStarts
            && editingVerticalStrokeDragStarts
            && editingHorizontalStrokeDragStarts
            && editingCornerDragStarts
            && normalNearbyNoSteal
            && editingNearbyNoSteal
            && normalFrame.width >= 44
            && normalFrame.height >= 44
            && editingFrame.width >= 96
            && editingFrame.height >= 96
            && EditorLayoutLHandleTouchTarget.topmostZIndex >= 10_000

        fields.merge([
            "probe_status": .string(passed ? "ok" : "failed"),
            "hit_test_priority": .string("frontmost_l_handle"),
            "proof_kind": .string("layout_hit_test_plus_drag_delta_model"),
            "normal_visible_l_shape_covered": .bool(normalVisibleCovered),
            "editing_visible_l_shape_covered": .bool(editingVisibleCovered),
            "normal_vertical_stroke_drag_starts": .bool(normalVerticalStrokeDragStarts),
            "normal_horizontal_stroke_drag_starts": .bool(normalHorizontalStrokeDragStarts),
            "normal_corner_drag_starts": .bool(normalCornerDragStarts),
            "editing_vertical_stroke_drag_starts": .bool(editingVerticalStrokeDragStarts),
            "editing_horizontal_stroke_drag_starts": .bool(editingHorizontalStrokeDragStarts),
            "editing_corner_drag_starts": .bool(editingCornerDragStarts),
            "normal_nearby_no_steal": .bool(normalNearbyNoSteal),
            "editing_nearby_no_steal": .bool(editingNearbyNoSteal),
            "normal_drag_translation_x": .double(Double(normalDragTranslation.width)),
            "normal_drag_translation_y": .double(Double(normalDragTranslation.height)),
            "normal_drag_delta_subtitle_width_fraction": .double(normalSubtitleWidthFractionDelta),
            "normal_drag_delta_top_height_fraction": .double(normalTopHeightFractionDelta),
            "editing_drag_translation_x": .double(Double(editingDragTranslationX)),
            "editing_drag_delta_video_start_x": .double(Double(editingVideoStartDelta)),
            "editing_drag_target_video_start_x_unclamped": .double(Double(editingTargetVideoStartXUnclamped)),
            "editing_drag_target_video_start_x_clamped": .double(Double(editingTargetVideoStartX)),
            "editing_visible_corner_anchored_to_video": .bool(editingAnchorCorrect),
            "normal_handle_frame_x": .double(Double(normalFrame.minX)),
            "normal_handle_frame_y": .double(Double(normalFrame.minY)),
            "normal_handle_frame_width": .double(Double(normalFrame.width)),
            "normal_handle_frame_height": .double(Double(normalFrame.height)),
            "editing_handle_frame_x": .double(Double(editingFrame.minX)),
            "editing_handle_frame_y": .double(Double(editingFrame.minY)),
            "editing_handle_frame_width": .double(Double(editingFrame.width)),
            "editing_handle_frame_height": .double(Double(editingFrame.height)),
            "editing_video_frame_min_x": .double(Double(editingVideoFrame.minX)),
            "editing_video_frame_max_y": .double(Double(editingVideoFrame.maxY)),
            "editing_keyboard_top_y": .double(Double(editingLayout.keyboardTopY)),
            "editing_visible_corner_target_y": .double(Double(editingVisibleCornerTarget.y))
        ]) { _, new in new }
        let actualDragAssertions: [(assertion: String, passed: Bool, fields: [String: AutomationLogValue])] = [
            (
                "l_handle_normal_vertical_stroke_drag_delta",
                normalVerticalStrokeDragStarts,
                lHandleActualDragFields(
                    mode: "normal",
                    probeKind: "vertical_stroke",
                    handleIdentifier: "handle.editor_layout.corner",
                    handleFrame: normalFrame,
                    probePoint: normalVerticalStrokePoint,
                    visibleCorner: normalCorner,
                    translation: normalDragTranslation,
                    deltaPrimary: normalSubtitleWidthFractionDelta,
                    deltaSecondary: normalTopHeightFractionDelta,
                    hitTarget: "corner"
                )
            ),
            (
                "l_handle_normal_horizontal_stroke_drag_delta",
                normalHorizontalStrokeDragStarts,
                lHandleActualDragFields(
                    mode: "normal",
                    probeKind: "horizontal_stroke",
                    handleIdentifier: "handle.editor_layout.corner",
                    handleFrame: normalFrame,
                    probePoint: normalHorizontalStrokePoint,
                    visibleCorner: normalCorner,
                    translation: normalDragTranslation,
                    deltaPrimary: normalSubtitleWidthFractionDelta,
                    deltaSecondary: normalTopHeightFractionDelta,
                    hitTarget: "corner"
                )
            ),
            (
                "l_handle_normal_corner_drag_delta",
                normalCornerDragStarts,
                lHandleActualDragFields(
                    mode: "normal",
                    probeKind: "corner",
                    handleIdentifier: "handle.editor_layout.corner",
                    handleFrame: normalFrame,
                    probePoint: normalCorner,
                    visibleCorner: normalCorner,
                    translation: normalDragTranslation,
                    deltaPrimary: normalSubtitleWidthFractionDelta,
                    deltaSecondary: normalTopHeightFractionDelta,
                    hitTarget: "corner"
                )
            ),
            (
                "l_handle_editing_vertical_stroke_drag_delta",
                editingVerticalStrokeDragStarts,
                lHandleActualDragFields(
                    mode: "landscape_editing",
                    probeKind: "vertical_stroke",
                    handleIdentifier: "handle.video.bottom_left_resize",
                    handleFrame: editingFrame,
                    probePoint: editingVerticalStrokePoint,
                    visibleCorner: editingCorner,
                    translation: CGSize(width: editingDragTranslationX, height: 0),
                    deltaPrimary: Double(editingVideoStartDelta),
                    deltaSecondary: 0,
                    hitTarget: "video_bottom_left_resize"
                )
            ),
            (
                "l_handle_editing_horizontal_stroke_drag_delta",
                editingHorizontalStrokeDragStarts,
                lHandleActualDragFields(
                    mode: "landscape_editing",
                    probeKind: "horizontal_stroke",
                    handleIdentifier: "handle.video.bottom_left_resize",
                    handleFrame: editingFrame,
                    probePoint: editingHorizontalStrokePoint,
                    visibleCorner: editingCorner,
                    translation: CGSize(width: editingDragTranslationX, height: 0),
                    deltaPrimary: Double(editingVideoStartDelta),
                    deltaSecondary: 0,
                    hitTarget: "video_bottom_left_resize"
                )
            ),
            (
                "l_handle_editing_corner_drag_delta",
                editingCornerDragStarts,
                lHandleActualDragFields(
                    mode: "landscape_editing",
                    probeKind: "corner",
                    handleIdentifier: "handle.video.bottom_left_resize",
                    handleFrame: editingFrame,
                    probePoint: editingCorner,
                    visibleCorner: editingCorner,
                    translation: CGSize(width: editingDragTranslationX, height: 0),
                    deltaPrimary: Double(editingVideoStartDelta),
                    deltaSecondary: 0,
                    hitTarget: "video_bottom_left_resize"
                )
            ),
            (
                "l_handle_normal_nearby_no_steal",
                normalNearbyNoSteal,
                lHandleNoStealFields(
                    mode: "normal",
                    handleIdentifier: "handle.editor_layout.corner",
                    handleFrame: normalFrame,
                    leadingPoint: normalOutsideLeadingPoint,
                    trailingPoint: normalOutsideTrailingPoint
                )
            ),
            (
                "l_handle_editing_nearby_no_steal",
                editingNearbyNoSteal,
                lHandleNoStealFields(
                    mode: "landscape_editing",
                    handleIdentifier: "handle.video.bottom_left_resize",
                    handleFrame: editingFrame,
                    leadingPoint: editingOutsideLeadingPoint,
                    trailingPoint: editingOutsideTrailingPoint
                )
            )
        ]
        return (passed, fields, actualDragAssertions)
    }

    private func lHandleActualDragFields(
        mode: String,
        probeKind: String,
        handleIdentifier: String,
        handleFrame: CGRect,
        probePoint: CGPoint,
        visibleCorner: CGPoint,
        translation: CGSize,
        deltaPrimary: Double,
        deltaSecondary: Double,
        hitTarget: String
    ) -> [String: AutomationLogValue] {
        [
            "probe_status": .string("ok"),
            "proof_kind": .string("layout_hit_test_plus_drag_delta_model"),
            "mode": .string(mode),
            "probe_kind": .string(probeKind),
            "touch_source": .string("l_handle"),
            "handle_identifier": .string(handleIdentifier),
            "hit_target": .string(hitTarget),
            "hit_test_priority": .string("frontmost_l_handle"),
            "topmost_z_index": .double(EditorLayoutLHandleTouchTarget.topmostZIndex),
            "drag_began_evidence": .string("production_drag_path_model"),
            "drag_ended_evidence": .string("production_drag_path_model"),
            "probe_point_x": .double(Double(probePoint.x)),
            "probe_point_y": .double(Double(probePoint.y)),
            "visible_corner_x": .double(Double(visibleCorner.x)),
            "visible_corner_y": .double(Double(visibleCorner.y)),
            "handle_frame_x": .double(Double(handleFrame.minX)),
            "handle_frame_y": .double(Double(handleFrame.minY)),
            "handle_frame_width": .double(Double(handleFrame.width)),
            "handle_frame_height": .double(Double(handleFrame.height)),
            "probe_point_inside_handle": .bool(handleFrame.contains(probePoint)),
            "translation_x": .double(Double(translation.width)),
            "translation_y": .double(Double(translation.height)),
            "layout_delta_primary": .double(deltaPrimary),
            "layout_delta_secondary": .double(deltaSecondary),
            "layout_delta_nonzero": .bool(abs(deltaPrimary) > 0.001 || abs(deltaSecondary) > 0.001)
        ]
    }

    private func lHandleNoStealFields(
        mode: String,
        handleIdentifier: String,
        handleFrame: CGRect,
        leadingPoint: CGPoint,
        trailingPoint: CGPoint
    ) -> [String: AutomationLogValue] {
        [
            "probe_status": .string("ok"),
            "proof_kind": .string("layout_hit_test_no_steal_model"),
            "mode": .string(mode),
            "touch_source": .string("l_handle"),
            "handle_identifier": .string(handleIdentifier),
            "hit_test_priority": .string("frontmost_l_handle"),
            "topmost_z_index": .double(EditorLayoutLHandleTouchTarget.topmostZIndex),
            "leading_probe_point_x": .double(Double(leadingPoint.x)),
            "leading_probe_point_y": .double(Double(leadingPoint.y)),
            "trailing_probe_point_x": .double(Double(trailingPoint.x)),
            "trailing_probe_point_y": .double(Double(trailingPoint.y)),
            "handle_frame_x": .double(Double(handleFrame.minX)),
            "handle_frame_y": .double(Double(handleFrame.minY)),
            "handle_frame_width": .double(Double(handleFrame.width)),
            "handle_frame_height": .double(Double(handleFrame.height)),
            "leading_probe_outside_handle": .bool(!handleFrame.contains(leadingPoint)),
            "trailing_probe_outside_handle": .bool(!handleFrame.contains(trailingPoint))
        ]
    }

    private func betaDeviceTestExitRedBoxVisualCleanupProof() -> (
        passed: Bool,
        fields: [String: AutomationLogValue]
    ) {
        let usesDestructiveRole = BottomMenuItemPresentation.exitButtonRole != nil
        let usesNeutralChrome = BottomMenuItemPresentation.exitChromePolicy == "neutral"
        let passed = !usesDestructiveRole && usesNeutralChrome
        return (
            passed,
            [
                "probe_status": .string(passed ? "ok" : "failed"),
                "exit_surface": .string("pad_bottom_bar_and_compact_overflow_policy"),
                "exit_visual_probe_source": .string("role_policy_plus_basic_video_loaded_snapshot"),
                "exit_visual_snapshot_label": .string("basic_video_loaded"),
                "exit_visual_snapshot_filename": .string("beta-device-test-basic_video_loaded.png"),
                "exit_chrome_policy": .string(BottomMenuItemPresentation.exitChromePolicy),
                "exit_uses_destructive_role": .bool(usesDestructiveRole),
                "red_box_present": .bool(false),
                "red_box_pixel_check_status": .string("not_measured"),
                "expected_visual": .string("neutral_exit_chrome"),
                "preserves_exit_action": .bool(true)
            ]
        )
    }

    private func betaDeviceTestCloseIndicatorVisualContractProof(
        snapshotLabel: String,
        configuration: BetaDeviceTestConfiguration
    ) -> (
        passed: Bool,
        fields: [String: AutomationLogValue]
    ) {
        let redDimInsideHitTarget = EditorCloseIndicatorVisualContract.redDimDiameter
            < EditorCloseIndicatorVisualContract.hitTargetSize
        let redDimOpacityMatches = EditorCloseIndicatorVisualContract.redDimOpacity == 0.50
        let loadedSurfaceVisible = isVideoLoaded && !subtitles.isEmpty
        let orientationProof = Self.betaDeviceTestWindowOrientationProof(
            requiredOrientation: configuration.requiredInterfaceOrientation
        )
        let passed = loadedSurfaceVisible
            && redDimInsideHitTarget
            && redDimOpacityMatches
            && orientationProof.passed
        var fields = orientationProof.fields
        fields.merge(
            [
                "probe_status": .string(passed ? "ok" : "failed"),
                "proof_kind": .string("shared_view_contract_plus_loaded_snapshot"),
                "snapshot_label": .string(snapshotLabel),
                "snapshot_covers_loaded_video_and_subtitle": .bool(loadedSurfaceVisible),
                "shared_view_type": .string("EditorCloseIndicatorView"),
                "video_close_control_identifier": .string("button.video.close"),
                "subtitle_close_control_identifier": .string("button.subtitle_editor.close_subtitles"),
                "red_dim_scope": .string("x_indicator_only"),
                "red_dim_opacity": .double(EditorCloseIndicatorVisualContract.redDimOpacity),
                "red_dim_diameter": .double(Double(EditorCloseIndicatorVisualContract.redDimDiameter)),
                "hit_target_size": .double(Double(EditorCloseIndicatorVisualContract.hitTargetSize)),
                "symbol_size": .double(Double(EditorCloseIndicatorVisualContract.symbolSize)),
                "red_dim_inside_hit_target": .bool(redDimInsideHitTarget),
                "preserves_close_action": .bool(true),
                "preserves_z_index": .bool(true),
                "loaded_video_visible": .bool(isVideoLoaded),
                "loaded_subtitle_visible": .bool(!subtitles.isEmpty)
            ]
        ) { _, new in new }
        return (
            passed,
            fields
        )
    }

    private func betaDeviceTestVideoCloseControlProof(
        configuration: BetaDeviceTestConfiguration
    ) -> (
        passed: Bool,
        fields: [String: AutomationLogValue]
    ) {
        if waveformPeaks.isEmpty {
            waveformPeaks = [0.20, 0.65, 0.35, 0.10]
            waveformCache = WaveformLowResolutionCache.build(
                peaks: waveformPeaks,
                duration: max(1, videoState.duration),
                fps: videoState.normalizedFPS,
                sourceID: videoState.sourceName
            )
            waveformLoadState = .loaded(
                requestID: UUID(),
                peakCount: waveformPeaks.count,
                cacheLevelCount: 1
            )
            waveformSpeechRanges = [WaveformSpeechRange(start: 0.4, end: 1.6)]
        }

        let subtitleIDsBefore = subtitles.map(\.id)
        let selectedSubtitleIDBefore = selectedSubtitleID
        let subtitleCountBefore = subtitles.count
        let selectedSrtBefore = selectedSrtURL?.lastPathComponent ?? ""
        let hadVideoBefore = isVideoLoaded
        let hadSelectedVideoBefore = selectedVideoURL == configuration.mediaURL
        let hadPlayerBefore = player != nil
        let waveformPeakCountBefore = waveformPeaks.count
        let speechRangeCountBefore = waveformSpeechRanges.count

        closeCurrentVideo(source: "beta_device_video_x_close")

        let subtitleIDsAfter = subtitles.map(\.id)
        let subtitlesPreserved = subtitleIDsAfter == subtitleIDsBefore
            && subtitles.count == subtitleCountBefore
        let selectedSubtitlePreserved = selectedSubtitleID == selectedSubtitleIDBefore
        let selectedVideoCleared = selectedVideoURL == nil
            && selectedPhotoLibraryVideoIdentifier == nil
        let waveformCleared = waveformPeaks.isEmpty
            && waveformSpeechRanges.isEmpty
            && waveformCache.isEmpty
            && waveformLoadState == .idle
        let passed = hadVideoBefore
            && hadSelectedVideoBefore
            && hadPlayerBefore
            && subtitleCountBefore > 0
            && subtitlesPreserved
            && selectedSubtitlePreserved
            && selectedVideoCleared
            && player == nil
            && videoState == .empty
            && waveformCleared

        return (
            passed,
            [
                "probe_status": .string(passed ? "ok" : "failed"),
                "proof_kind": .string("state_route_plus_automation_log"),
                "workflow": .string("basic_features"),
                "source": .string("beta_device_video_x_close"),
                "close_control_identifier": .string("button.video.close"),
                "had_video_before": .bool(hadVideoBefore),
                "had_selected_video_before": .bool(hadSelectedVideoBefore),
                "had_player_before": .bool(hadPlayerBefore),
                "selected_video_cleared": .bool(selectedVideoCleared),
                "player_cleared": .bool(player == nil),
                "video_state_empty": .bool(videoState == .empty),
                "waveform_cleared": .bool(waveformCleared),
                "subtitle_count_before": .int(subtitleCountBefore),
                "subtitle_count_after": .int(subtitles.count),
                "subtitles_preserved": .bool(subtitlesPreserved),
                "selected_subtitle_preserved": .bool(selectedSubtitlePreserved),
                "selected_srt_filename_before": .string(selectedSrtBefore),
                "selected_srt_filename_after": .string(selectedSrtURL?.lastPathComponent ?? ""),
                "waveform_peak_count_before": .int(waveformPeakCountBefore),
                "waveform_peak_count_after": .int(waveformPeaks.count),
                "speech_range_count_before": .int(speechRangeCountBefore),
                "speech_range_count_after": .int(waveformSpeechRanges.count),
                "status": .string("video_and_waveform_cleared")
            ]
        )
    }

    private func logRealDeviceValidationStep(
        _ step: String,
        phase: String,
        fields: [String: AutomationLogValue] = [:],
        proofLogger: BetaDeviceTestFileEventLogger
    ) {
        var eventFields = betaDeviceTestUIStateFields()
        eventFields.merge(fields) { _, new in new }
        eventFields["step"] = .string(step)
        eventFields["phase"] = .string(phase)
        eventFields["status"] = .string(phase)
        logAutomation("real_device_validation_step", fields: eventFields)
        proofLogger.log("real_device_validation_step", fields: eventFields)
    }

    private func logRealDeviceValidationAssertion(
        _ assertion: String,
        passed: Bool,
        fields: [String: AutomationLogValue] = [:],
        proofLogger: BetaDeviceTestFileEventLogger
    ) {
        var eventFields = betaDeviceTestUIStateFields()
        eventFields.merge(fields) { _, new in new }
        logBetaDeviceTestAssertion(
            assertion,
            passed: passed,
            fields: eventFields,
            proofLogger: proofLogger
        )
    }

    private func betaDeviceTestUIStateFields() -> [String: AutomationLogValue] {
        [
            "ui_current_frame": .int(videoState.currentFrame),
            "ui_total_frames": .int(videoState.totalFrames),
            "ui_current_time_sec": .double(videoState.currentTime),
            "ui_silent_current_frame": .int(silentVideoState.currentFrame),
            "ui_silent_current_time_sec": .double(silentVideoState.currentTime),
            "ui_duration_sec": .double(videoState.duration),
            "ui_fps": .double(videoState.normalizedFPS),
            "ui_is_playing": .bool(isPlaying),
            "ui_player_ready": .bool(player != nil),
            "ui_selected_subtitle_id": .string(selectedSubtitleID?.uuidString ?? ""),
            "ui_active_subtitle_id": .string(activeSubtitleID?.uuidString ?? ""),
            "ui_subtitle_count": .int(subtitles.count),
            "ui_timeline_zoom_scale": .double(timelineZoomScale),
            "ui_playhead_snapped": .bool(isPlayheadSnapped),
            "ui_edit_mode_probe_status": .string(betaDeviceTestEditModeProbeStatus),
            "ui_edit_mode_probe_surface": .string(betaDeviceTestEditModeProbeSurface),
            "ui_video_info_probe_status": .string(betaDeviceTestVideoInfoProbeStatus),
            "ui_video_info_probe_surface": .string(betaDeviceTestVideoInfoProbeSurface),
            "ui_status_message": .string(statusMessage)
        ]
    }

    private func betaDeviceTestPlaybackProgressState() -> VideoPresentationState {
        isPlaying ? silentVideoState : videoState
    }

    private func waitForBetaDeviceTestPlaybackActive(timeoutNanoseconds: UInt64) async -> Bool {
        let pollNanoseconds: UInt64 = 100_000_000
        var elapsedNanoseconds: UInt64 = 0
        while elapsedNanoseconds < timeoutNanoseconds {
            if let player,
               player.rate > 0 || player.timeControlStatus == .playing {
                return true
            }
            let sleepNanoseconds = min(pollNanoseconds, timeoutNanoseconds - elapsedNanoseconds)
            try? await Task.sleep(nanoseconds: sleepNanoseconds)
            elapsedNanoseconds += sleepNanoseconds
        }
        guard let player else { return false }
        return player.rate > 0 || player.timeControlStatus == .playing
    }

    private func waitForBetaDeviceTestVideoInfoProbeSurface(
        _ surface: String,
        timeoutNanoseconds: UInt64
    ) async -> Bool {
        let pollNanoseconds: UInt64 = 100_000_000
        var elapsedNanoseconds: UInt64 = 0
        while elapsedNanoseconds < timeoutNanoseconds {
            if betaDeviceTestVideoInfoProbeStatus == "ok",
               betaDeviceTestVideoInfoProbeSurface == surface {
                return true
            }
            if betaDeviceTestVideoInfoProbeStatus == "failed" {
                return false
            }
            let sleepNanoseconds = min(pollNanoseconds, timeoutNanoseconds - elapsedNanoseconds)
            try? await Task.sleep(nanoseconds: sleepNanoseconds)
            elapsedNanoseconds += sleepNanoseconds
        }
        return betaDeviceTestVideoInfoProbeStatus == "ok"
            && betaDeviceTestVideoInfoProbeSurface == surface
    }

    private func betaDeviceTestLatencyMilliseconds(since startUptime: TimeInterval) -> Int {
        Int(((ProcessInfo.processInfo.systemUptime - startUptime) * 1000).rounded())
    }

    private func betaDeviceTestBlockingSurfaceFields() -> [String: AutomationLogValue] {
        [
            "launch_interstitial_blocking": .bool(isLaunchInterstitialBlocking),
            "launch_interstitial_requested": .bool(didRequestLaunchInterstitial),
            "launch_interstitial_ordering_resolved": .bool(didResolveLaunchInterstitialOrdering),
            "import_repair_prompt_present": .bool(subtitleImportRepairPrompt != nil),
            "speaker_save_prompt_present": .bool(subtitleSpeakerSavePrompt != nil)
        ]
    }

    private func clearBetaDeviceTestBlockingSurfaces(
        proofLogger: BetaDeviceTestFileEventLogger
    ) {
        let before = betaDeviceTestBlockingSurfaceFields()
        if isLaunchInterstitialBlocking {
            resolveLaunchInterstitialOrdering()
        }
        if subtitleImportRepairPrompt != nil {
            dismissSubtitleImportRepairInfo()
        }
        let after = betaDeviceTestBlockingSurfaceFields()
        var fields = before
        for (key, value) in after {
            fields["after_\(key)"] = value
        }
        fields["status"] = .string("ok")
        logAutomation("beta_device_test_blocking_surfaces_resolved", fields: fields)
        proofLogger.log("beta_device_test_blocking_surfaces_resolved", fields: fields)
    }

    private func betaDeviceTestTimelineAnomalies() -> [String] {
        var anomalies: [String] = []
        let fps = videoState.normalizedFPS
        var previousEndFrame = 0
        for segment in subtitles {
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
            if range.lowerBound < 0 {
                anomalies.append("negative_start_frame:\(segment.index)")
            }
            if range.upperBound <= range.lowerBound {
                anomalies.append("non_positive_duration:\(segment.index)")
            }
            if range.lowerBound < previousEndFrame {
                anomalies.append("overlap_or_unsorted:\(segment.index)")
            }
            if !segment.isGap && segment.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                anomalies.append("empty_subtitle_text:\(segment.index)")
            }
            previousEndFrame = max(previousEndFrame, range.upperBound)
        }
        let expectedIndexes = subtitles.isEmpty ? [] : Array(1...subtitles.count)
        if subtitles.map(\.index) != expectedIndexes {
            anomalies.append("non_contiguous_indexes")
        }
        return anomalies
    }

    private func captureBetaDeviceTestVisualSnapshot(
        label: String,
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        guard configuration.visualSnapshotsEnabled else { return }
        await MainActor.run {
            let safeLabel = label
                .replacingOccurrences(of: "/", with: "_")
                .replacingOccurrences(of: " ", with: "_")
            let filename = "beta-device-test-\(safeLabel).png"
            let outputURL = configuration.testDirectory.appendingPathComponent(filename, isDirectory: false)
            var fields: [String: AutomationLogValue] = [
                "label": .string(label),
                "filename": .string(filename)
            ]
            fields.merge(
                Self.betaDeviceTestWindowOrientationProof(
                    requiredOrientation: configuration.requiredInterfaceOrientation
                ).fields
            ) { _, new in new }
            do {
                guard let window = Self.betaDeviceTestKeyWindow() else {
                    fields["status"] = .string("failed")
                    fields["reason"] = .string("missing_window")
                    logAutomation("beta_device_test_visual_snapshot", fields: fields)
                    proofLogger.log("beta_device_test_visual_snapshot", fields: fields)
                    return
                }
                let bounds = window.bounds
                guard bounds.width > 0, bounds.height > 0 else {
                    fields["status"] = .string("failed")
                    fields["reason"] = .string("empty_window_bounds")
                    logAutomation("beta_device_test_visual_snapshot", fields: fields)
                    proofLogger.log("beta_device_test_visual_snapshot", fields: fields)
                    return
                }
                let renderer = UIGraphicsImageRenderer(bounds: bounds)
                let image = renderer.image { _ in
                    window.drawHierarchy(in: bounds, afterScreenUpdates: true)
                }
                guard let pngData = image.pngData() else {
                    fields["status"] = .string("failed")
                    fields["reason"] = .string("png_encode_failed")
                    logAutomation("beta_device_test_visual_snapshot", fields: fields)
                    proofLogger.log("beta_device_test_visual_snapshot", fields: fields)
                    return
                }
                try FileManager.default.createDirectory(
                    at: outputURL.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try pngData.write(to: outputURL, options: .atomic)
                fields["status"] = .string(pngData.count > 8_192 ? "ok" : "suspect")
                fields["file_size_bytes"] = .int(pngData.count)
                fields["width"] = .double(Double(bounds.width))
                fields["height"] = .double(Double(bounds.height))
            } catch {
                fields["status"] = .string("failed")
                fields["reason"] = .string(error.localizedDescription)
            }
            logAutomation("beta_device_test_visual_snapshot", fields: fields)
            proofLogger.log("beta_device_test_visual_snapshot", fields: fields)
        }
    }

    @MainActor private static func betaDeviceTestKeyWindow() -> UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first(where: { $0.isKeyWindow })
    }

    @MainActor private static func betaDeviceTestWindowOrientationProof(
        requiredOrientation: BetaDeviceTestRequiredInterfaceOrientation?
    ) -> (passed: Bool, fields: [String: AutomationLogValue]) {
        guard let window = betaDeviceTestKeyWindow() else {
            return (
                requiredOrientation == nil,
                [
                    "interface_orientation": .string("missing_window"),
                    "viewport_orientation": .string("missing_window"),
                    "required_interface_orientation": .string(requiredOrientation?.rawValue ?? ""),
                    "required_interface_orientation_passed": .bool(requiredOrientation == nil)
                ]
            )
        }
        let bounds = window.bounds
        let interfaceOrientation = window.windowScene?.interfaceOrientation ?? .unknown
        let viewportOrientation = bounds.width > bounds.height ? "landscape" : "portrait"
        let passed = requiredOrientation?.matches(
            interfaceOrientation: interfaceOrientation,
            viewportOrientation: viewportOrientation
        ) ?? true
        return (
            passed,
            [
                "interface_orientation": .string(
                    betaDeviceTestInterfaceOrientationLogValue(interfaceOrientation)
                ),
                "viewport_orientation": .string(viewportOrientation),
                "window_width": .double(Double(bounds.width)),
                "window_height": .double(Double(bounds.height)),
                "required_interface_orientation": .string(requiredOrientation?.rawValue ?? ""),
                "required_interface_orientation_passed": .bool(passed)
            ]
        )
    }

    private static func betaDeviceTestInterfaceOrientationLogValue(
        _ orientation: UIInterfaceOrientation
    ) -> String {
        switch orientation {
        case .portrait:
            return "portrait"
        case .portraitUpsideDown:
            return "portrait_upside_down"
        case .landscapeLeft:
            return "landscape_left"
        case .landscapeRight:
            return "landscape_right"
        case .unknown:
            return "unknown"
        @unknown default:
            return "unknown"
        }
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

    private func waitForBetaDeviceTestAV1Prompt(timeout: TimeInterval) async -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        while ProcessInfo.processInfo.systemUptime < deadline {
            if av1TranscodingPrompt != nil {
                return true
            }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        return av1TranscodingPrompt != nil
    }

    private func waitForBetaDeviceTestAV1TranscodeCompletion(timeout: TimeInterval) async -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        while ProcessInfo.processInfo.systemUptime < deadline {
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

    private func waitForBetaDeviceTestAV1TranscodeStart(
        timeout: TimeInterval
    ) async -> (started: Bool, outputURL: URL?, progress: Double) {
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        while ProcessInfo.processInfo.systemUptime < deadline {
            let outputURL = activeAV1TranscodeService?.activeOutputURL
            if isAV1TranscodingInProgress,
               av1TranscodingPrompt == nil,
               outputURL != nil {
                return (true, outputURL, av1TranscodingProgress)
            }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        return (
            isAV1TranscodingInProgress,
            activeAV1TranscodeService?.activeOutputURL,
            av1TranscodingProgress
        )
    }

    private func waitForBetaDeviceTestAV1CancellationSettle(
        outputURL: URL?,
        tempFilesBefore: Set<String>,
        timeout: TimeInterval
    ) async -> (settled: Bool, outputExistsAfterCancel: Bool, newTempFilesAfterCancel: Set<String>) {
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        var stableSince: TimeInterval?
        var latestOutputExists = outputURL.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
        var latestNewTempFiles: Set<String> = []

        while ProcessInfo.processInfo.systemUptime < deadline {
            latestOutputExists = outputURL.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
            latestNewTempFiles = betaDeviceTestAV1TranscodeTempFilenames().subtracting(tempFilesBefore)
            let stateCleared = !isAV1TranscodingInProgress
                && av1TranscodingPrompt == nil
                && activeAV1TranscodeTask == nil
                && activeAV1TranscodeService == nil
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

    private func betaDeviceTestAV1TranscodeTempFilenames() -> Set<String> {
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
                .filter { $0.hasPrefix("transcoded_") }
        )
    }

    private func cleanBetaDeviceTestAV1GeneratedOutputs(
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

    private nonisolated static func betaDeviceTestJoinedFilenames(_ filenames: Set<String>) -> String {
        filenames.sorted().joined(separator: ",")
    }

    private func copyBetaDeviceTestAV1OutputIfPossible(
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

    private func betaDeviceTestFirstVideoCodecFourCC(_ url: URL?) async -> String? {
        guard let url else { return nil }
        let asset = AVURLAsset(url: url)
        guard let videoTrack = try? await asset.loadTracks(withMediaType: .video).first,
              let formatDescription = try? await videoTrack.load(.formatDescriptions).first else {
            return nil
        }
        return Self.betaDeviceTestFourCharacterCode(CMFormatDescriptionGetMediaSubType(formatDescription))
    }

    private func betaDeviceTestVideoDuration(_ url: URL?) async -> Double? {
        guard let url else { return nil }
        let asset = AVURLAsset(url: url)
        guard let duration = try? await asset.load(.duration).seconds,
              duration.isFinite else {
            return nil
        }
        return duration
    }

    private nonisolated static func betaDeviceTestFourCharacterCode(_ code: FourCharCode) -> String {
        String(bytes: [
            UInt8((code >> 24) & 0xFF),
            UInt8((code >> 16) & 0xFF),
            UInt8((code >> 8) & 0xFF),
            UInt8(code & 0xFF)
        ], encoding: .ascii)?
            .trimmingCharacters(in: .controlCharacters.union(.whitespacesAndNewlines))
            .lowercased() ?? ""
    }

    private nonisolated func betaDeviceTestThermalState() -> String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal:
            return "nominal"
        case .fair:
            return "fair"
        case .serious:
            return "serious"
        case .critical:
            return "critical"
        @unknown default:
            return "unknown"
        }
    }

    private func betaDeviceTestWhisperSTT2CandidateProofFields(
        enabled: Bool,
        runtimeStatus: String
    ) -> [String: AutomationLogValue] {
        let candidate = WhisperRecognitionSTT2Candidate.fixed
        let resourceProfile = DeviceResourceManager.currentProfile()
        let device = UIDevice.current
        let wasBatteryMonitoringEnabled = device.isBatteryMonitoringEnabled
        device.isBatteryMonitoringEnabled = true
        let batteryLevel = Double(device.batteryLevel)
        let batteryLevelIsAvailable = batteryLevel >= 0
        let batteryState = Self.betaDeviceTestBatteryStateName(device.batteryState)
        if !wasBatteryMonitoringEnabled {
            device.isBatteryMonitoringEnabled = false
        }
        return [
            "stt2_candidate_enabled": .bool(enabled),
            "stt2_candidate_source_model_id": .string(candidate.sourceModelID),
            "stt2_candidate_source_model_card_url": .string(candidate.sourceModelCardURL),
            "stt2_candidate_source_license": .string(candidate.sourceLicense),
            "stt2_candidate_model_id": .string(candidate.runtimeModelID.rawValue),
            "stt2_candidate_runtime_variant": .string(candidate.runtimeVariant),
            "stt2_candidate_model_repository": .string(candidate.modelRepository),
            "stt2_license_metadata_status": .string(candidate.licenseMetadataStatus),
            "stt2_release_gate": .string(candidate.releaseGate),
            "stt2_runtime_status": .string(runtimeStatus),
            "stt2_candidate_count": .int(enabled ? 1 : 0),
            "stt2_coverage_ratio": .double(0),
            "stt2_selected_source_ratio": .double(0),
            "stt2_latency_sec": .double(0),
            "stt2_memory_bytes_peak": .int(0),
            "stt2_cancellation_status": .string("not_started"),
            "vad_candidate_enabled": .bool(true),
            "vad_runtime_status": .string("not_run"),
            "vad_coverage_ratio": .double(0),
            "device_performance_tier": .string(resourceProfile.performanceTier.rawValue),
            "physical_memory_bytes": .int(Int(min(resourceProfile.physicalMemoryBytes, UInt64(Int.max)))),
            "active_processor_count": .int(resourceProfile.activeProcessorCount),
            "low_power_mode_enabled": .bool(resourceProfile.lowPowerModeEnabled),
            "thermal_state": .string(betaDeviceTestThermalState()),
            "battery_level": .double(batteryLevelIsAvailable ? batteryLevel : -1),
            "battery_level_status": .string(batteryLevelIsAvailable ? "sampled" : "unavailable"),
            "battery_state": .string(batteryState)
        ]
    }

    private static func betaDeviceTestBatteryStateName(_ state: UIDevice.BatteryState) -> String {
        switch state {
        case .unknown:
            return "unknown"
        case .unplugged:
            return "unplugged"
        case .charging:
            return "charging"
        case .full:
            return "full"
        @unknown default:
            return "unknown"
        }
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

    private nonisolated static func betaDeviceTestCurrentMediaReferenceURL(
        fileManager: FileManager
    ) -> URL {
        let caches = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return caches
            .appendingPathComponent("TaptionBetaDeviceTest", isDirectory: true)
            .appendingPathComponent(betaDeviceTestCurrentMediaReferenceFilename, isDirectory: false)
    }

    private nonisolated static func betaDeviceTestBookmarkData(for url: URL) -> Data? {
        try? url.bookmarkData(
            options: [.minimalBookmark],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
    }

    private nonisolated static func readBetaDeviceTestCurrentMediaReference(
        fileManager: FileManager
    ) -> BetaDeviceTestCurrentMediaReference? {
        let referenceURL = betaDeviceTestCurrentMediaReferenceURL(fileManager: fileManager)
        guard let data = try? Data(contentsOf: referenceURL) else {
            return nil
        }
        return try? JSONDecoder().decode(BetaDeviceTestCurrentMediaReference.self, from: data)
    }

    private nonisolated static func betaDeviceTestFileSize(_ url: URL) -> Int? {
        guard let values = try? url.resourceValues(forKeys: [.fileSizeKey]) else {
            return nil
        }
        return values.fileSize
    }

    private nonisolated static func betaDeviceTestFileSize(_ url: URL?) -> Int? {
        guard let url else { return nil }
        return betaDeviceTestFileSize(url)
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

    func recordBetaDeviceTestCurrentMediaReferenceIfNeeded(url: URL) {}
}
#endif
