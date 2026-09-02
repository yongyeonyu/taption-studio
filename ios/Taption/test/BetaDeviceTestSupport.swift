import CryptoKit
import Foundation

#if DEBUG
import UIKit

nonisolated enum BetaDeviceTestPlan: String {
    case basicFeatures = "basic_features"
    case deviceRegression = "device_regression"
    case editorWorkflow = "editor_workflow"
    case realDeviceBasicValidation = "real_device_basic_validation"
    case realDeviceFullValidation = "real_device_full_validation"
    case nlePlayback = "nle_playback"
    case nleClipEditingAssertions = "nle_clip_editing_assertions"
    case speechRecognition = "speech_recognition"
    case modelStorageDeleteUnusedAssertions = "model_storage_delete_unused_assertions"
    case voicePanelAssertions = "voice_panel_assertions"
    case cutBoundaryAdjustmentAssertions = "cut_boundary_adjustment_assertions"
    case sttMenuActions = "stt_menu_actions"
    case sttInstalledSmallPrewarm = "stt_installed_small_prewarm"
    case sttLargeDocumentPickerRepro = "stt_large_document_picker_repro"
    case stt2Refinement = "stt2_refinement"
    case sttAppleRecognition = "stt_apple_recognition"
    case sttWhisperRecognition = "stt_whisper_recognition"
    case sttModelLifecycleRelaunch = "stt_model_lifecycle_relaunch"
    case touchKeyboardFixture = "touch_keyboard_fixture"
    case videoAnalysis = "video_analysis"
    case speakerDiarization = "speaker_diarization"
    case translationBackground = "translation_background"
    case codecInspection = "codec_inspection"
    case codecTranscode = "codec_transcode"
    case codecTranscodeCancel = "codec_transcode_cancel"
    case previewProxy = "preview_proxy"
    case av1Route = "av1_route"
    case av1CancelCleanup = "av1_cancel_cleanup"
    case burnedSubtitleExport = "burned_subtitle_export"
    case interactionPerformance = "interaction_performance"
    case interactionGlobalDragPerformance = "interaction_global_drag_performance"
    case interactionProjectDragPerformance = "interaction_project_drag_performance"
    case interactionSubtitlePerformance = "interaction_subtitle_performance"
    case interactionClipPerformance = "interaction_clip_performance"
    case shiftArrowTextSelection = "shift_arrow_text_selection"
}

nonisolated enum BetaDeviceTestFileDigest {
    static func sha256Hex(of url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        do {
            while let data = try handle.read(upToCount: 1_048_576), !data.isEmpty {
                hasher.update(data: data)
            }
        } catch {
            return nil
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

nonisolated enum BetaDeviceTestRequiredInterfaceOrientation: String {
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

nonisolated enum BetaDeviceTestEncodedVideoMode: String {
    case burned
    case alpha
}

nonisolated enum BetaDeviceTestEncodedVideoAudioMode: String {
    case passthrough
    case editedAAC = "edited_aac"
}

nonisolated struct BetaDeviceTestConfiguration {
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
    let whisperSTT2ModelID: WhisperRecognitionModelID
    let sttPlaybackDuringRecognition: Bool
    let stt2ExecutionMode: WhisperRecognitionSTT2ExecutionMode?
    let expectedCodec: MediaCodecVideoCodec?
    let encodedVideoMode: BetaDeviceTestEncodedVideoMode
    let encodedVideoAudioMode: BetaDeviceTestEncodedVideoAudioMode
    let simulatesHardwareEncoderUnavailable: Bool
    let encodedVideoConfigurationValid: Bool
    let speakerDiarizationEngine: SpeakerDiarizationEngineID?
    let requiresSpeakerDiarizationGroundTruth: Bool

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
        let whisperSTT2ModelID = Self.whisperModelID(
            "TAPTION_BETA_DEVICE_TEST_STT2_MODEL_ID",
            in: environment,
            defaultValue: WhisperRecognitionSTT2Candidate.fixed.runtimeModelID
        )
        let sttPlaybackDuringRecognition = Self.flag(
            "TAPTION_BETA_DEVICE_TEST_STT_PLAYBACK_DURING_RECOGNITION",
            in: environment,
            defaultValue: false
        )
        let stt2ExecutionMode = Self.optionalString(
            "TAPTION_BETA_DEVICE_TEST_STT2_MODE",
            in: environment
        ).flatMap(WhisperRecognitionSTT2ExecutionMode.init(rawValue:))
        let expectedCodecLabel = Self.optionalString(
            "TAPTION_BETA_DEVICE_TEST_EXPECTED_CODEC",
            in: environment
        )
        let expectedCodec = expectedCodecLabel.map { MediaCodecVideoCodec.from(label: $0) }
            .flatMap { $0 == .unknown ? nil : $0 }
        let encodedVideoMode = Self.optionalString(
            "TAPTION_BETA_DEVICE_TEST_EXPORT_MODE",
            in: environment
        ).flatMap(BetaDeviceTestEncodedVideoMode.init(rawValue:)) ?? .burned
        let encodedVideoAudioMode = Self.optionalString(
            "TAPTION_BETA_DEVICE_TEST_EXPORT_AUDIO_MODE",
            in: environment
        ).flatMap(BetaDeviceTestEncodedVideoAudioMode.init(rawValue:)) ?? .passthrough
        let simulatesHardwareEncoderUnavailable = Self.flag(
            "TAPTION_BETA_DEVICE_TEST_FORCE_HARDWARE_UNAVAILABLE",
            in: environment,
            defaultValue: false
        )
        let encodedVideoConfigurationValid = !(
            encodedVideoMode == .alpha
                && (expectedCodec == .h264
                    || encodedVideoAudioMode != .passthrough
                    || simulatesHardwareEncoderUnavailable)
        )
        let speakerDiarizationEngine = SpeakerDiarizationEngineID.normalized(
            Self.optionalString(
                "TAPTION_BETA_DEVICE_TEST_SPEAKER_ENGINE",
                in: environment
            )
        )
        let requiresSpeakerDiarizationGroundTruth = Self.flag(
            "TAPTION_BETA_DEVICE_TEST_REQUIRE_SPEAKER_GROUND_TRUTH",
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
            whisperSTT2ModelID: whisperSTT2ModelID,
            sttPlaybackDuringRecognition: sttPlaybackDuringRecognition,
            stt2ExecutionMode: stt2ExecutionMode,
            expectedCodec: expectedCodec,
            encodedVideoMode: encodedVideoMode,
            encodedVideoAudioMode: encodedVideoAudioMode,
            simulatesHardwareEncoderUnavailable: simulatesHardwareEncoderUnavailable,
            encodedVideoConfigurationValid: encodedVideoConfigurationValid,
            speakerDiarizationEngine: speakerDiarizationEngine,
            requiresSpeakerDiarizationGroundTruth: requiresSpeakerDiarizationGroundTruth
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
            whisperSTT2ModelID: whisperSTT2ModelID,
            sttPlaybackDuringRecognition: sttPlaybackDuringRecognition,
            stt2ExecutionMode: stt2ExecutionMode,
            expectedCodec: expectedCodec,
            encodedVideoMode: encodedVideoMode,
            encodedVideoAudioMode: encodedVideoAudioMode,
            simulatesHardwareEncoderUnavailable: simulatesHardwareEncoderUnavailable,
            encodedVideoConfigurationValid: encodedVideoConfigurationValid,
            speakerDiarizationEngine: speakerDiarizationEngine,
            requiresSpeakerDiarizationGroundTruth: requiresSpeakerDiarizationGroundTruth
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

final class BetaDeviceTestFileEventLogger: @unchecked Sendable {
    let outputURL: URL

    private let clock: @Sendable () -> Date
    private let mirrorsJSONLToStandardOutput: Bool
    private let lock = NSLock()
    private let encoder = JSONEncoder()

    init(
        outputURL: URL,
        clock: @escaping @Sendable () -> Date = Date.init,
        mirrorsJSONLToStandardOutput: Bool? = nil
    ) {
        self.outputURL = outputURL
        self.clock = clock
        self.mirrorsJSONLToStandardOutput = mirrorsJSONLToStandardOutput
            ?? (ProcessInfo.processInfo.environment["TAPTION_BETA_DEVICE_TEST_STDOUT_JSONL"] == "1")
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
            if mirrorsJSONLToStandardOutput {
                try? FileHandle.standardOutput.write(contentsOf: data)
            }
        } catch {
            print("Beta device test logger failed: \(error.localizedDescription)")
        }
    }
}

struct BetaDeviceTestPreparedMediaSummary {
    let pairedSubtitleExists: Bool
    let pairedSubtitleParsedCount: Int
    let usedPairedSubtitle: Bool
    let subtitleCount: Int
    let subtitleSource: String
}

nonisolated struct BetaDeviceTestCurrentMediaReference: Codable, Equatable, Sendable {
    let path: String
    let filename: String
    let bookmarkData: Data?
    let recordedAt: Date
}

struct BetaDeviceTestMainActorHeartbeatSummary {
    let sampleCount: Int
    let intervalMs: Double
    let samplesMS: [Double]
    let p50Ms: Double
    let p95Ms: Double
    let maxMs: Double
}
#endif
