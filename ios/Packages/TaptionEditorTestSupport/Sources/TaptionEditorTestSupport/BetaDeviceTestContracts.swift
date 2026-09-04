import Foundation

public enum BetaDeviceTestPlan: String, CaseIterable, Codable, Sendable {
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

    public static let consolePlans: [Self] = [
        .basicFeatures,
        .deviceRegression,
        .editorWorkflow,
        .realDeviceBasicValidation,
        .realDeviceFullValidation,
        .nlePlayback,
        .nleClipEditingAssertions,
        .speechRecognition,
        .modelStorageDeleteUnusedAssertions,
        .voicePanelAssertions,
        .cutBoundaryAdjustmentAssertions,
        .sttMenuActions,
        .sttInstalledSmallPrewarm,
        .sttLargeDocumentPickerRepro,
        .sttModelLifecycleRelaunch,
        .touchKeyboardFixture,
        .videoAnalysis,
        .speakerDiarization,
        .codecInspection,
        .codecTranscode,
        .codecTranscodeCancel,
        .previewProxy,
        .av1Route,
        .av1CancelCleanup,
        .burnedSubtitleExport
    ]

    public var requiresStagedMedia: Bool {
        switch self {
        case .modelStorageDeleteUnusedAssertions, .cutBoundaryAdjustmentAssertions:
            false
        default:
            true
        }
    }

    public var usesPhotos: Bool {
        self == .burnedSubtitleExport
    }
}

public enum BetaDeviceTestEncodedVideoMode: String, Codable, Sendable {
    case burned
    case alpha
}

public enum BetaDeviceTestEncodedVideoAudioMode: String, Codable, Sendable {
    case passthrough
    case editedAAC = "edited_aac"
}

public enum BetaDeviceTestExpectedCodec: String, Codable, Sendable {
    case av1
    case vp8
    case vp9
    case hevc
    case h264

    public init?(label: String?) {
        guard let label else { return nil }
        let lowered = label.lowercased()
        if lowered.contains("av1") || lowered.contains("av01") {
            self = .av1
        } else if lowered.contains("vp8") || lowered.contains("vp80")
                    || lowered.contains("vp08") {
            self = .vp8
        } else if lowered.contains("vp9") || lowered.contains("vp90")
                    || lowered.contains("vp09") {
            self = .vp9
        } else if lowered.contains("hevc") || lowered.contains("h.265")
                    || lowered.contains("h265") || lowered.contains("hvc1")
                    || lowered.contains("hev1") {
            self = .hevc
        } else if lowered.contains("avc") || lowered.contains("h.264")
                    || lowered.contains("h264") || lowered.contains("avc1") {
            self = .h264
        } else {
            return nil
        }
    }
}

public struct BetaDeviceTestEnvironmentConfiguration: Equatable, Sendable {
    public let plan: BetaDeviceTestPlan
    public let duration: TimeInterval
    public let stt2ExecutionModeRawValue: String?
    public let stt2ModelIDRawValue: String
    public let expectedCodec: BetaDeviceTestExpectedCodec?
    public let encodedVideoMode: BetaDeviceTestEncodedVideoMode
    public let encodedVideoAudioMode: BetaDeviceTestEncodedVideoAudioMode
    public let simulatesHardwareEncoderUnavailable: Bool
    public let encodedVideoConfigurationValid: Bool
    public let speakerDiarizationEngineRawValue: String?
    public let requiresSpeakerDiarizationGroundTruth: Bool

    public static func make(
        environment: [String: String],
        defaultSTT2ModelIDRawValue: String = "large_v3_turbo_stt2",
        supportedSpeakerDiarizationEngineRawValues: Set<String> = []
    ) -> Self {
        let planValue = string(
            "TAPTION_BETA_DEVICE_TEST_PLAN",
            in: environment,
            defaultValue: environment["TAPTION_DEVICE_TEST_PLAN"] ?? "nle_playback"
        )
        let plan = BetaDeviceTestPlan(rawValue: planValue) ?? .nlePlayback
        let duration = double(
            "TAPTION_BETA_DEVICE_TEST_DURATION",
            in: environment,
            defaultValue: double(
                "TAPTION_NLE_PLAYBACK_DEVICE_PROOF_DURATION",
                in: environment,
                defaultValue: 180
            )
        )
        let stt2ExecutionModeRawValue = optionalString(
            "TAPTION_BETA_DEVICE_TEST_STT2_MODE",
            in: environment
        ).flatMap { ["off", "selective", "full_comparison"].contains($0) ? $0 : nil }
        let supportedModelIDs: Set<String> = [
            "apple_speech_transcriber",
            "small_multilingual",
            "medium_multilingual",
            "large_multilingual",
            "large_v3_turbo_stt2"
        ]
        let requestedSTT2ModelID = optionalString(
            "TAPTION_BETA_DEVICE_TEST_STT2_MODEL_ID",
            in: environment
        )
        let stt2ModelIDRawValue = requestedSTT2ModelID.flatMap {
            supportedModelIDs.contains($0) ? $0 : nil
        } ?? defaultSTT2ModelIDRawValue
        let expectedCodec = BetaDeviceTestExpectedCodec(
            label: optionalString(
                "TAPTION_BETA_DEVICE_TEST_EXPECTED_CODEC",
                in: environment
            )
        )
        let encodedVideoMode = optionalString(
            "TAPTION_BETA_DEVICE_TEST_EXPORT_MODE",
            in: environment
        ).flatMap(BetaDeviceTestEncodedVideoMode.init(rawValue:)) ?? .burned
        let encodedVideoAudioMode = optionalString(
            "TAPTION_BETA_DEVICE_TEST_EXPORT_AUDIO_MODE",
            in: environment
        ).flatMap(BetaDeviceTestEncodedVideoAudioMode.init(rawValue:)) ?? .passthrough
        let simulatesHardwareEncoderUnavailable = flag(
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
        let requestedSpeakerEngine = optionalString(
            "TAPTION_BETA_DEVICE_TEST_SPEAKER_ENGINE",
            in: environment
        )
        let speakerDiarizationEngineRawValue = requestedSpeakerEngine.flatMap {
            supportedSpeakerDiarizationEngineRawValues.contains($0) ? $0 : nil
        }

        return Self(
            plan: plan,
            duration: duration,
            stt2ExecutionModeRawValue: stt2ExecutionModeRawValue,
            stt2ModelIDRawValue: stt2ModelIDRawValue,
            expectedCodec: expectedCodec,
            encodedVideoMode: encodedVideoMode,
            encodedVideoAudioMode: encodedVideoAudioMode,
            simulatesHardwareEncoderUnavailable: simulatesHardwareEncoderUnavailable,
            encodedVideoConfigurationValid: encodedVideoConfigurationValid,
            speakerDiarizationEngineRawValue: speakerDiarizationEngineRawValue,
            requiresSpeakerDiarizationGroundTruth: flag(
                "TAPTION_BETA_DEVICE_TEST_REQUIRE_SPEAKER_GROUND_TRUTH",
                in: environment,
                defaultValue: false
            )
        )
    }

    private static func string(
        _ key: String,
        in environment: [String: String],
        defaultValue: String
    ) -> String {
        optionalString(key, in: environment) ?? defaultValue
    }

    private static func optionalString(
        _ key: String,
        in environment: [String: String]
    ) -> String? {
        guard let value = environment[key]?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else {
            return nil
        }
        return value.lowercased()
    }

    private static func double(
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

    private static func flag(
        _ key: String,
        in environment: [String: String],
        defaultValue: Bool
    ) -> Bool {
        guard let value = environment[key] else { return defaultValue }
        return switch value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "1", "true", "yes", "y", "on":
            true
        case "0", "false", "no", "n", "off":
            false
        default:
            defaultValue
        }
    }
}

public enum BetaDeviceTestAlphaCueSamplingPolicy {
    public static let samplesPerCue = 3

    public static func sampleTimes(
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

    public static func contains(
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

    public static func hasDistinctPresentationTimes(_ times: [TimeInterval]) -> Bool {
        times.count == samplesPerCue
            && times.allSatisfy(\.isFinite)
            && Set(times).count == samplesPerCue
    }
}

public enum BetaDeviceTestEditorSnapshotPolicy {
    public static let consoleSurfaceSkipStatus = "skipped_console_surface"

    public static func skipStatus(
        editorIsFrontSurface: Bool,
        skipsWhenEditorNotFrontSurface: Bool
    ) -> String? {
        guard skipsWhenEditorNotFrontSurface, !editorIsFrontSurface else { return nil }
        return consoleSurfaceSkipStatus
    }
}

public enum TestConsoleAutorunAction: Equatable, Sendable {
    case none
    case openOnly
    case runPlan(BetaDeviceTestPlan)
    case runAll([BetaDeviceTestPlan])

    public var autorunPlan: BetaDeviceTestPlan? {
        if case let .runPlan(plan) = self { return plan }
        return nil
    }

    public var autorunPlans: [BetaDeviceTestPlan] {
        switch self {
        case .none, .openOnly: []
        case let .runPlan(plan): [plan]
        case let .runAll(plans): plans
        }
    }

    public var presentsConsole: Bool { self != .none }

    public var automationToken: String {
        switch self {
        case .none: "none"
        case .openOnly: "open_only"
        case .runPlan: "run_plan"
        case .runAll: "run_all"
        }
    }
}

public enum TestConsoleAutorunSeam {
    public static let requestEnvironmentKey = "TAPTION_TEST_CONSOLE_AUTORUN"
    public static let readyMarkerID = "test.console.ready"
    public static let completedMarkerPrefix = "test.console.autorun.completed."
    public static let allCompletedMarkerID = "test.console.autorun.completed.all"

    public static func completedMarkerID(for plan: BetaDeviceTestPlan) -> String {
        completedMarkerPrefix + plan.rawValue
    }

    public static func action(forFlagValue rawValue: String?) -> TestConsoleAutorunAction {
        guard let value = rawValue?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else {
            return .none
        }
        switch value {
        case "open":
            return .openOnly
        case "first":
            return BetaDeviceTestPlan.consolePlans.first.map(TestConsoleAutorunAction.runPlan)
                ?? .openOnly
        case "all":
            return BetaDeviceTestPlan.consolePlans.isEmpty
                ? .openOnly
                : .runAll(BetaDeviceTestPlan.consolePlans)
        default:
            guard let plan = BetaDeviceTestPlan(rawValue: value),
                  BetaDeviceTestPlan.consolePlans.contains(plan) else {
                return .openOnly
            }
            return .runPlan(plan)
        }
    }

    public static func resolvedAction(
        forFlagValue rawValue: String?,
        isInternalBuild: Bool
    ) -> TestConsoleAutorunAction {
        isInternalBuild ? action(forFlagValue: rawValue) : .none
    }
}
