import Foundation
import SwiftUI
import TaptionThemeKit

struct EditorInterfaceSettings: Equatable, Codable, Sendable {
    static var factoryDefault: EditorInterfaceSettings {
        TaptionFactoryDefaults.current.editorInterface.normalized
    }
    enum RecordingQuality: String, CaseIterable, Codable, Sendable {
        case low
        case standard
        case high
    }

    enum RecordingFormat: String, CaseIterable, Codable, Sendable {
        case m4a
        case wav
    }

    /// Owner 2026-11-30 20:02: the user picks the Speech recognition engine
    /// from Settings instead of the app replacing one engine with another on
    /// its own. `auto` keeps the on-device Whisper route first and continues
    /// with Deepgram only after Whisper fails; a pinned engine stays pinned
    /// until it fails, and the fallback is announced before it runs.
    /// AssemblyAI is deliberately absent: the owner excluded it on 2026-11-30.
    enum SpeechRecognitionEngine: String, CaseIterable, Codable, Sendable {
        case auto
        case whisper
        case deepgram
    }

    enum VideoExportFormat: String, CaseIterable, Codable, Sendable {
        case mp4
        case mov
        case webmAV1 = "webm_av1"
    }

    /// Still the vocabulary the device tier and the adaptive governor speak
    /// (`DeviceResourceProfile.preferredWaveformResolution`,
    /// `AdaptiveEditorPresentationQuality.preferredWaveformResolution`); it is no
    /// longer a user-facing choice.
    enum WaveformResolution: String, CaseIterable, Codable, Sendable {
        case low
        case standard
        case high
    }

    enum TrackpadToolColumnSide: String, CaseIterable, Codable, Sendable {
        case left
        case right
    }

    enum PlaybackWidgetPosition: String, CaseIterable, Codable, Sendable, Hashable {
        case topOfTouchpad
        case topOfTouchpadHalfStepDown
        case bottomOfTouchpadFullStepUp
        case bottomOfTouchpadHalfStepUp
        case bottomOfTouchpad

        var repositionSlot: WidgetRepositionGesturePolicy.PlaybackVerticalSlot {
            switch self {
            case .topOfTouchpad:
                .top
            case .topOfTouchpadHalfStepDown:
                .topHalfStepDown
            case .bottomOfTouchpadFullStepUp:
                .bottomFullStepUp
            case .bottomOfTouchpadHalfStepUp:
                .bottomHalfStepUp
            case .bottomOfTouchpad:
                .bottom
            }
        }

        var usesTopPlaybackLane: Bool {
            repositionSlot.usesTopPlaybackLane
        }
    }

    enum MainPlaybackWidgetLocation: String, CaseIterable, Codable, Sendable, Hashable {
        case top
        case bottom
    }

    enum PortraitKeyboardPosition: String, CaseIterable, Codable, Sendable {
        case belowTrackpad
        case aboveTrackpad
    }

    enum SubtitleSaveFormat: String, CaseIterable, Codable, Sendable {
        case plain
        case speakerColorTags
    }

    /// Owner B2: whether the subtitle editor row time labels read as a wall
    /// clock (mm:ss) or as absolute frame numbers.
    enum SubtitleTimeDisplayFormat: String, CaseIterable, Codable, Sendable {
        case clock
        case frame
    }

    /// Exactly one owner renders the time/frame badge. This replaces the old
    /// independent show/hide behavior that could leave duplicate badges on the
    /// video widget and playhead at the same time.
    enum TimeFrameWidgetLocation: String, CaseIterable, Codable, Sendable {
        case playhead
        case videoWidget
    }

    private enum CodingKeys: String, CodingKey {
        case invertsTrackpadDirection
        case trackpadHapticsEnabled
        case whiteModeEnabled
        case accentTheme
        case customTheme
        case selectedUserThemeID
        case trackpadHorizontalSensitivityStep
        case fastSearchMaximumRate
        case textSizeStep
        case recordingQuality
        case recordingFormat
        case voiceInputMicrophoneGainDecibels
        case videoExportFormat
        case videoExportAV1Profile
        case videoExportLoudnessNormalizationEnabled
        case videoExportTargetLUFS
        case waveformFloor
        case waveformHeightScale
        case silenceRemovalThreshold
        case voiceInputLocaleIdentifier
        case trackpadToolColumnSide
        case playbackWidgetPosition
        case portraitKeyboardPosition
        case zoomWindowDurationSeconds
        case subtitleSaveFormat
        case showsTimeFrameWidget
        case timeFrameWidgetLocation
        case showsVADRegions
        case showsSubtitlePreviewWidget
        case showsSubtitleEditLog
        case autoCaptionEnabled
        case autoCaptionUsesLoRA
        case autoCaptionUsesDL
        case waveformVADEnabled
        case waveformVADNoiseSuppressionEnabled
        case waveformVADPresetLevel
        case enableMagnetSnapping
        case magnetSnappingStrengthStep
        case playheadSliceAction
        case playheadEraserTarget
        case showsSubtitleStartTime
        case showsSubtitleEndTime
        case subtitleTimeDisplayFormat
        case specialButtonPlacements
        case specialButtonKeyBindings
        case clipAnalysisEnabled
        case speakerRecognitionEnabled
        case speakerRecognitionMaximumSpeakerCount
        case speakerLearningEnabled
        case speechRecognitionEngine
    }

    static let displayedTextSizeBaselineOffset = 2
    static let minimumDisplayedTextSizeStep = -5
    static let maximumDisplayedTextSizeStep = 5
    static let defaultTextSizeStep = -4
    static let minimumTextSizeStep = minimumDisplayedTextSizeStep - displayedTextSizeBaselineOffset
    // Keep the previous +4 stored value readable so existing users do not lose their actual text size.
    static let maximumTextSizeStep = 4
    static let maximumAdjustableTextSizeStep = maximumDisplayedTextSizeStep - displayedTextSizeBaselineOffset
    nonisolated static let displayedMagnetSnappingStrengthBaselineOffset = 5
    nonisolated static let minimumDisplayedMagnetSnappingStrengthStep = -10
    nonisolated static let maximumDisplayedMagnetSnappingStrengthStep = 10
    static let minimumSilenceRemovalThreshold: Double = 0.1
    static let maximumSilenceRemovalThreshold: Double = 2.0
    static let defaultSilenceRemovalThreshold: Double = 0.2
    static let minimumWaveformFloor: Double = 0
    static let maximumWaveformFloor: Double = 0.9
    static let defaultWaveformFloor: Double = 0.15
    static let minimumWaveformHeightScale: Double = 0.5
    static let maximumWaveformHeightScale: Double = 2.0
    static let defaultWaveformHeightScale: Double = 1.0
    static let minimumTrackpadHorizontalSensitivityStep: Double = -32
    static let maximumTrackpadHorizontalSensitivityStep: Double = 32
    static let trackpadHorizontalSensitivityStepInterval: Double = 0.5
    static let defaultTrackpadHorizontalSensitivityStep: Double = 0
    static let minimumFastSearchMaximumRate = 2
    static let maximumFastSearchMaximumRate = 6
    static let defaultFastSearchMaximumRate = 6
    static let defaultTrackpadHapticsEnabled = true
    static let defaultShowsSubtitleEditLog = true
    static let defaultShowsVADRegions = false
    static let minimumZoomWindowDurationSeconds: Double = 5
    static let maximumZoomWindowDurationSeconds: Double = 20
    static let defaultZoomWindowDurationSeconds: Double = 8
    static let zoomWindowDurationStepSeconds: Double = 1
    nonisolated static let minimumMagnetSnappingStrengthStep = minimumDisplayedMagnetSnappingStrengthStep - displayedMagnetSnappingStrengthBaselineOffset
    nonisolated static let maximumMagnetSnappingStrengthStep = 5
    nonisolated static let defaultMagnetSnappingStrengthStep = 0
    nonisolated static let minimumVoiceInputMicrophoneGainDecibels: Double = -12
    nonisolated static let maximumVoiceInputMicrophoneGainDecibels: Double = 12
    static let voiceInputMicrophoneGainStepDecibels: Double = 1
    nonisolated static let defaultVoiceInputMicrophoneGainDecibels: Double = 5
    nonisolated static let defaultVideoExportTargetLUFS: Double = -16
    static let defaultAutoCaptionEnabled = true
    static let defaultAutoCaptionUsesLoRA = true
    static let defaultAutoCaptionUsesDL = true
    static let defaultWaveformVADEnabled = true
    static let defaultClipAnalysisEnabled = true
    static let defaultWaveformVADNoiseSuppressionEnabled = true
    static let defaultWaveformVADPresetLevel = WaveformVADSensitivitySettings.defaultPresetLevel
    static let defaultSpecialButtonPlacements: [SpecialButtonCatalog] = SpecialButtonCatalog.defaultPlacements
    static let defaultSpecialButtonKeyBindings: [SpecialButtonKeyBinding] = []
    /// All four merged Auto Caption functions default on for both new projects
    /// and projects saved before the gates existed. Each project persists its
    /// own choice after the first change.
    static let defaultSpeakerRecognitionEnabled = false
    static let minimumSpeakerRecognitionMaximumSpeakerCount = 1
    static let maximumSpeakerRecognitionMaximumSpeakerCount = 4
    static let defaultSpeakerRecognitionMaximumSpeakerCount = 2
    /// Owner gate for 화자학습. Off means speaker recognition still works but
    /// remembers nothing: no voice profile is read, written or matched, so the
    /// engine keeps its per-video-only behaviour.
    static let defaultSpeakerLearningEnabled = true
    /// Rendered by the Speech settings card; a stored value the build does not
    /// know (a newer TestFlight, another device) falls back to `auto` instead
    /// of failing the whole payload.
    static let defaultSpeechRecognitionEngine: SpeechRecognitionEngine = .auto

    var invertsTrackpadDirection = true
    var trackpadHapticsEnabled = defaultTrackpadHapticsEnabled
    var whiteModeEnabled: Bool {
        guard accentTheme == .custom, let customTheme else {
            return accentTheme.prefersLightAppearance
        }
        switch customTheme.splitArrangement {
        case "lightUpperDarkLower": return true
        case "darkUpperLightLower": return false
        default: return customTheme.appearanceFamily == "light"
        }
    }
    var accentTheme: EditorAccentTheme = .blue
    var customTheme: EditorThemeCustomPalette?
    /// Optional identity of the selected entry in the personal theme catalog.
    /// The complete custom palette remains embedded in settings for portability.
    var selectedUserThemeID: UUID?
    var trackpadHorizontalSensitivityStep = defaultTrackpadHorizontalSensitivityStep
    var fastSearchMaximumRate = defaultFastSearchMaximumRate
    var textSizeStep = defaultTextSizeStep
    var recordingQuality: RecordingQuality = .high
    var recordingFormat: RecordingFormat = .wav
    var voiceInputMicrophoneGainDecibels = defaultVoiceInputMicrophoneGainDecibels
    var videoExportFormat: VideoExportFormat = .mp4
    var videoExportAV1Profile: MediaCodecAV1OutputProfile = .main8Bit420SDR
    var videoExportLoudnessNormalizationEnabled = false
    var videoExportTargetLUFS = Self.defaultVideoExportTargetLUFS
    var waveformFloor: Double = defaultWaveformFloor
    var waveformHeightScale: Double = defaultWaveformHeightScale
    var silenceRemovalThreshold: Double = defaultSilenceRemovalThreshold
    var voiceInputLocaleIdentifier: String? = nil
    var trackpadToolColumnSide: TrackpadToolColumnSide = .right
    var playbackWidgetPosition: PlaybackWidgetPosition = .topOfTouchpad
    var portraitKeyboardPosition: PortraitKeyboardPosition = .belowTrackpad
    var zoomWindowDurationSeconds = defaultZoomWindowDurationSeconds
    var subtitleSaveFormat: SubtitleSaveFormat = .plain
    var showsTimeFrameWidget = true
    var timeFrameWidgetLocation: TimeFrameWidgetLocation = .playhead
    var showsVADRegions = defaultShowsVADRegions
    var showsSubtitlePreviewWidget = true
    var showsSubtitleEditLog = defaultShowsSubtitleEditLog
    var autoCaptionEnabled = defaultAutoCaptionEnabled
    var autoCaptionUsesLoRA = defaultAutoCaptionUsesLoRA
    var autoCaptionUsesDL = defaultAutoCaptionUsesDL
    var waveformVADEnabled = defaultWaveformVADEnabled
    var waveformVADNoiseSuppressionEnabled = defaultWaveformVADNoiseSuppressionEnabled
    var waveformVADPresetLevel = defaultWaveformVADPresetLevel
    var enableMagnetSnapping = true
    var magnetSnappingStrengthStep = defaultMagnetSnappingStrengthStep
    var playheadSliceAction: TimelineSliceEditTarget = .clip
    /// Which delete the transport eraser button performs (clip by default).
    var playheadEraserTarget: TimelineSliceEditTarget = .clip
    var showsSubtitleStartTime = true
    var showsSubtitleEndTime = true
    var subtitleTimeDisplayFormat: SubtitleTimeDisplayFormat = .clock
    var specialButtonPlacements: [SpecialButtonCatalog] = defaultSpecialButtonPlacements
    var specialButtonKeyBindings: [SpecialButtonKeyBinding] = defaultSpecialButtonKeyBindings
    var clipAnalysisEnabled = defaultClipAnalysisEnabled
    var speakerRecognitionEnabled = defaultSpeakerRecognitionEnabled
    var speakerRecognitionMaximumSpeakerCount = defaultSpeakerRecognitionMaximumSpeakerCount
    var speakerLearningEnabled = defaultSpeakerLearningEnabled
    var speechRecognitionEngine: SpeechRecognitionEngine = defaultSpeechRecognitionEngine

    /// 화자학습 only means anything while recognition itself can run, so callers
    /// should read this rather than the raw bit.
    var resolvedSpeakerLearningEnabled: Bool {
        speakerRecognitionEnabled && speakerLearningEnabled
    }

    /// Owner B2 cascade: the end time is only meaningful when the start time is
    /// also shown ("끝 단독 불가"), so callers should read this rather than the
    /// raw `showsSubtitleEndTime` when deciding what to render.
    var resolvedShowsSubtitleEndTime: Bool {
        showsSubtitleStartTime && showsSubtitleEndTime
    }

    private init(
        rawInvertsTrackpadDirection: Bool,
        rawTrackpadHorizontalSensitivityStep: Double,
        rawTextSizeStep: Int,
        rawRecordingQuality: RecordingQuality,
        rawRecordingFormat: RecordingFormat,
        rawVoiceInputMicrophoneGainDecibels: Double,
        rawVideoExportFormat: VideoExportFormat,
        rawVideoExportAV1Profile: MediaCodecAV1OutputProfile,
        rawVideoExportLoudnessNormalizationEnabled: Bool,
        rawVideoExportTargetLUFS: Double,
        rawWaveformFloor: Double,
        rawWaveformHeightScale: Double,
        rawSilenceRemovalThreshold: Double,
        rawVoiceInputLocaleIdentifier: String?,
        rawTrackpadToolColumnSide: TrackpadToolColumnSide,
        rawPlaybackWidgetPosition: PlaybackWidgetPosition,
        rawPortraitKeyboardPosition: PortraitKeyboardPosition,
        rawZoomWindowDurationSeconds: Double,
        rawSubtitleSaveFormat: SubtitleSaveFormat,
        rawShowsTimeFrameWidget: Bool,
        rawTimeFrameWidgetLocation: TimeFrameWidgetLocation,
        rawShowsSubtitlePreviewWidget: Bool,
        rawWaveformVADEnabled: Bool,
        rawWaveformVADNoiseSuppressionEnabled: Bool,
        rawWaveformVADPresetLevel: Int,
        rawEnableMagnetSnapping: Bool,
        rawMagnetSnappingStrengthStep: Int,
        rawPlayheadSliceAction: TimelineSliceEditTarget,
        rawPlayheadEraserTarget: TimelineSliceEditTarget,
        rawShowsSubtitleStartTime: Bool,
        rawShowsSubtitleEndTime: Bool,
        rawSubtitleTimeDisplayFormat: SubtitleTimeDisplayFormat,
        rawSpecialButtonPlacements: [SpecialButtonCatalog],
        rawSpecialButtonKeyBindings: [SpecialButtonKeyBinding],
        rawAccentTheme: EditorAccentTheme
    ) {
        invertsTrackpadDirection = rawInvertsTrackpadDirection
        trackpadHorizontalSensitivityStep = Self.clampedTrackpadHorizontalSensitivityStep(rawTrackpadHorizontalSensitivityStep)
        textSizeStep = rawTextSizeStep
        recordingQuality = rawRecordingQuality
        recordingFormat = rawRecordingFormat
        voiceInputMicrophoneGainDecibels = Self.clampedVoiceInputMicrophoneGainDecibels(rawVoiceInputMicrophoneGainDecibels)
        videoExportFormat = rawVideoExportFormat
        videoExportAV1Profile = rawVideoExportAV1Profile
        videoExportLoudnessNormalizationEnabled = rawVideoExportLoudnessNormalizationEnabled
        videoExportTargetLUFS = Self.clampedVideoExportTargetLUFS(rawVideoExportTargetLUFS)
        waveformFloor = Self.clampedWaveformFloor(rawWaveformFloor)
        waveformHeightScale = Self.clampedWaveformHeightScale(rawWaveformHeightScale)
        silenceRemovalThreshold = rawSilenceRemovalThreshold
        voiceInputLocaleIdentifier = Self.normalizedVoiceInputLocaleIdentifier(rawVoiceInputLocaleIdentifier)
        trackpadToolColumnSide = rawTrackpadToolColumnSide
        playbackWidgetPosition = rawPlaybackWidgetPosition
        portraitKeyboardPosition = rawPortraitKeyboardPosition
        zoomWindowDurationSeconds = Self.clampedZoomWindowDurationSeconds(rawZoomWindowDurationSeconds)
        subtitleSaveFormat = rawSubtitleSaveFormat
        // The owner replaced the legacy visibility toggle with an exclusive
        // location choice. Keep decoding the old bit for schema compatibility,
        // but every normalized setting now renders the badge at exactly one
        // selected surface.
        showsTimeFrameWidget = true
        timeFrameWidgetLocation = rawTimeFrameWidgetLocation
        showsSubtitlePreviewWidget = rawShowsSubtitlePreviewWidget
        waveformVADEnabled = rawWaveformVADEnabled
        waveformVADNoiseSuppressionEnabled = rawWaveformVADNoiseSuppressionEnabled
        waveformVADPresetLevel = Self.clampedWaveformVADPresetLevel(rawWaveformVADPresetLevel)
        enableMagnetSnapping = rawEnableMagnetSnapping
        magnetSnappingStrengthStep = Self.clampedMagnetSnappingStrengthStep(rawMagnetSnappingStrengthStep)
        playheadSliceAction = rawPlayheadSliceAction
        playheadEraserTarget = rawPlayheadEraserTarget
        showsSubtitleStartTime = rawShowsSubtitleStartTime
        showsSubtitleEndTime = rawShowsSubtitleEndTime
        subtitleTimeDisplayFormat = rawSubtitleTimeDisplayFormat
        specialButtonPlacements = Self.normalizedSpecialButtonPlacements(rawSpecialButtonPlacements)
        specialButtonKeyBindings = SpecialButtonShortcutResolver.normalized(rawSpecialButtonKeyBindings)
        accentTheme = rawAccentTheme
    }

    init(
        invertsTrackpadDirection: Bool = true,
        trackpadHorizontalSensitivityStep: Double = defaultTrackpadHorizontalSensitivityStep,
        fastSearchMaximumRate: Int = defaultFastSearchMaximumRate,
        textSizeStep: Int = defaultTextSizeStep,
        recordingQuality: RecordingQuality = .high,
        recordingFormat: RecordingFormat = .wav,
        voiceInputMicrophoneGainDecibels: Double = defaultVoiceInputMicrophoneGainDecibels,
        videoExportFormat: VideoExportFormat = .mp4,
        videoExportAV1Profile: MediaCodecAV1OutputProfile = .main8Bit420SDR,
        videoExportLoudnessNormalizationEnabled: Bool = false,
        videoExportTargetLUFS: Double = defaultVideoExportTargetLUFS,
        waveformFloor: Double = defaultWaveformFloor,
        waveformHeightScale: Double = defaultWaveformHeightScale,
        silenceRemovalThreshold: Double = defaultSilenceRemovalThreshold,
        voiceInputLocaleIdentifier: String? = nil,
        trackpadToolColumnSide: TrackpadToolColumnSide = .right,
        playbackWidgetPosition: PlaybackWidgetPosition = .topOfTouchpad,
        portraitKeyboardPosition: PortraitKeyboardPosition = .belowTrackpad,
        zoomWindowDurationSeconds: Double = defaultZoomWindowDurationSeconds,
        subtitleSaveFormat: SubtitleSaveFormat = .plain,
        showsTimeFrameWidget: Bool = true,
        timeFrameWidgetLocation: TimeFrameWidgetLocation = .playhead,
        showsVADRegions: Bool = defaultShowsVADRegions,
        showsSubtitlePreviewWidget: Bool = true,
        showsSubtitleEditLog: Bool = defaultShowsSubtitleEditLog,
        waveformVADEnabled: Bool = defaultWaveformVADEnabled,
        waveformVADNoiseSuppressionEnabled: Bool = defaultWaveformVADNoiseSuppressionEnabled,
        waveformVADPresetLevel: Int = defaultWaveformVADPresetLevel,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = defaultMagnetSnappingStrengthStep,
        playheadSliceAction: TimelineSliceEditTarget = .clip,
        playheadEraserTarget: TimelineSliceEditTarget = .clip,
        showsSubtitleStartTime: Bool = true,
        showsSubtitleEndTime: Bool = true,
        subtitleTimeDisplayFormat: SubtitleTimeDisplayFormat = .clock,
        specialButtonPlacements: [SpecialButtonCatalog] = defaultSpecialButtonPlacements,
        specialButtonKeyBindings: [SpecialButtonKeyBinding] = defaultSpecialButtonKeyBindings,
        accentTheme: EditorAccentTheme = .blue,
        customTheme: EditorThemeCustomPalette? = nil,
        selectedUserThemeID: UUID? = nil
    ) {
        self = EditorInterfaceSettings(
            rawInvertsTrackpadDirection: invertsTrackpadDirection,
            rawTrackpadHorizontalSensitivityStep: trackpadHorizontalSensitivityStep,
            rawTextSizeStep: min(max(textSizeStep, Self.minimumTextSizeStep), Self.maximumTextSizeStep),
            rawRecordingQuality: recordingQuality,
            rawRecordingFormat: recordingFormat,
            rawVoiceInputMicrophoneGainDecibels: voiceInputMicrophoneGainDecibels,
            rawVideoExportFormat: videoExportFormat,
            rawVideoExportAV1Profile: videoExportAV1Profile,
            rawVideoExportLoudnessNormalizationEnabled: videoExportLoudnessNormalizationEnabled,
            rawVideoExportTargetLUFS: videoExportTargetLUFS,
            rawWaveformFloor: Self.clampedWaveformFloor(waveformFloor),
            rawWaveformHeightScale: Self.clampedWaveformHeightScale(waveformHeightScale),
            rawSilenceRemovalThreshold: Self.clampedSilenceRemovalThreshold(silenceRemovalThreshold),
            rawVoiceInputLocaleIdentifier: voiceInputLocaleIdentifier,
            rawTrackpadToolColumnSide: trackpadToolColumnSide,
            rawPlaybackWidgetPosition: playbackWidgetPosition,
            rawPortraitKeyboardPosition: portraitKeyboardPosition,
            rawZoomWindowDurationSeconds: zoomWindowDurationSeconds,
            rawSubtitleSaveFormat: subtitleSaveFormat,
            rawShowsTimeFrameWidget: showsTimeFrameWidget,
            rawTimeFrameWidgetLocation: timeFrameWidgetLocation,
            rawShowsSubtitlePreviewWidget: showsSubtitlePreviewWidget,
            rawWaveformVADEnabled: waveformVADEnabled,
            rawWaveformVADNoiseSuppressionEnabled: waveformVADNoiseSuppressionEnabled,
            rawWaveformVADPresetLevel: waveformVADPresetLevel,
            rawEnableMagnetSnapping: enableMagnetSnapping,
            rawMagnetSnappingStrengthStep: magnetSnappingStrengthStep,
            rawPlayheadSliceAction: playheadSliceAction,
            rawPlayheadEraserTarget: playheadEraserTarget,
            rawShowsSubtitleStartTime: showsSubtitleStartTime,
            rawShowsSubtitleEndTime: showsSubtitleEndTime,
            rawSubtitleTimeDisplayFormat: subtitleTimeDisplayFormat,
            rawSpecialButtonPlacements: specialButtonPlacements,
            rawSpecialButtonKeyBindings: specialButtonKeyBindings,
            rawAccentTheme: accentTheme
        )
        self.fastSearchMaximumRate = Self.clampedFastSearchMaximumRate(
            fastSearchMaximumRate
        )
        self.showsVADRegions = showsVADRegions
        self.showsSubtitleEditLog = showsSubtitleEditLog
        self.customTheme = Self.validatedCustomTheme(customTheme)
        self.selectedUserThemeID = selectedUserThemeID
        if self.accentTheme == .custom, self.customTheme == nil {
            self.accentTheme = .blue
            self.selectedUserThemeID = nil
        } else if self.accentTheme != .custom {
            self.selectedUserThemeID = nil
        }
    }

    var normalized: EditorInterfaceSettings {
        var normalized = EditorInterfaceSettings(
            rawInvertsTrackpadDirection: invertsTrackpadDirection,
            rawTrackpadHorizontalSensitivityStep: Self.clampedTrackpadHorizontalSensitivityStep(trackpadHorizontalSensitivityStep),
            rawTextSizeStep: min(max(textSizeStep, Self.minimumTextSizeStep), Self.maximumTextSizeStep),
            rawRecordingQuality: recordingQuality,
            rawRecordingFormat: recordingFormat,
            rawVoiceInputMicrophoneGainDecibels: voiceInputMicrophoneGainDecibels,
            rawVideoExportFormat: videoExportFormat,
            rawVideoExportAV1Profile: videoExportAV1Profile,
            rawVideoExportLoudnessNormalizationEnabled: videoExportLoudnessNormalizationEnabled,
            rawVideoExportTargetLUFS: videoExportTargetLUFS,
            rawWaveformFloor: Self.clampedWaveformFloor(waveformFloor),
            rawWaveformHeightScale: Self.clampedWaveformHeightScale(waveformHeightScale),
            rawSilenceRemovalThreshold: Self.clampedSilenceRemovalThreshold(silenceRemovalThreshold),
            rawVoiceInputLocaleIdentifier: voiceInputLocaleIdentifier,
            rawTrackpadToolColumnSide: trackpadToolColumnSide,
            rawPlaybackWidgetPosition: playbackWidgetPosition,
            rawPortraitKeyboardPosition: portraitKeyboardPosition,
            rawZoomWindowDurationSeconds: zoomWindowDurationSeconds,
            rawSubtitleSaveFormat: subtitleSaveFormat,
            rawShowsTimeFrameWidget: showsTimeFrameWidget,
            rawTimeFrameWidgetLocation: timeFrameWidgetLocation,
            rawShowsSubtitlePreviewWidget: showsSubtitlePreviewWidget,
            rawWaveformVADEnabled: waveformVADEnabled,
            rawWaveformVADNoiseSuppressionEnabled: waveformVADNoiseSuppressionEnabled,
            rawWaveformVADPresetLevel: waveformVADPresetLevel,
            rawEnableMagnetSnapping: enableMagnetSnapping,
            rawMagnetSnappingStrengthStep: magnetSnappingStrengthStep,
            rawPlayheadSliceAction: playheadSliceAction,
            rawPlayheadEraserTarget: playheadEraserTarget,
            rawShowsSubtitleStartTime: showsSubtitleStartTime,
            rawShowsSubtitleEndTime: showsSubtitleEndTime,
            rawSubtitleTimeDisplayFormat: subtitleTimeDisplayFormat,
            rawSpecialButtonPlacements: specialButtonPlacements,
            rawSpecialButtonKeyBindings: specialButtonKeyBindings,
            rawAccentTheme: accentTheme
        )
        // Feature gates are plain on/off values with nothing to clamp, so they
        // ride alongside the positional normalizer instead of widening that
        // initializer's signature for every existing call site.
        normalized.autoCaptionEnabled = autoCaptionEnabled
        normalized.trackpadHapticsEnabled = trackpadHapticsEnabled
        normalized.fastSearchMaximumRate = Self.clampedFastSearchMaximumRate(
            fastSearchMaximumRate
        )
        normalized.showsSubtitleEditLog = showsSubtitleEditLog
        normalized.showsVADRegions = showsVADRegions
        normalized.autoCaptionUsesLoRA = autoCaptionUsesLoRA
        normalized.autoCaptionUsesDL = autoCaptionUsesDL
        normalized.clipAnalysisEnabled = clipAnalysisEnabled
        normalized.speakerRecognitionEnabled = speakerRecognitionEnabled
        normalized.speakerRecognitionMaximumSpeakerCount = min(
            Self.maximumSpeakerRecognitionMaximumSpeakerCount,
            max(Self.minimumSpeakerRecognitionMaximumSpeakerCount, speakerRecognitionMaximumSpeakerCount)
        )
        normalized.speakerLearningEnabled = speakerLearningEnabled
        // Same fail-closed property as the other rider fields: an unknown raw
        // value is already decoded as `auto`, so this copy can never widen it.
        normalized.speechRecognitionEngine = speechRecognitionEngine
        normalized.customTheme = Self.validatedCustomTheme(customTheme)
        normalized.selectedUserThemeID = selectedUserThemeID
        if normalized.accentTheme == .custom, normalized.customTheme == nil {
            normalized.accentTheme = .blue
            normalized.selectedUserThemeID = nil
        } else if normalized.accentTheme != .custom {
            normalized.selectedUserThemeID = nil
        }
        return normalized
    }

    var textScaleFactor: CGFloat {
        let scale = 1 + CGFloat(textSizeStep) * 0.05
        return min(1.2, max(0.65, scale))
    }

    var displayedTextSizeStep: Int {
        Self.displayedTextSizeStep(forStoredStep: textSizeStep)
    }

    var displayedMagnetSnappingStrengthStep: Int {
        Self.displayedMagnetSnappingStrengthStep(forStoredStep: magnetSnappingStrengthStep)
    }

    var palette: EditorChromePalette {
        EditorChromePalette(
            isWhiteModeEnabled: whiteModeEnabled,
            accentTheme: accentTheme,
            customTheme: customTheme
        )
    }

    var paletteIdentity: String {
        guard accentTheme == .custom, let customTheme else { return accentTheme.rawValue }
        return "custom|\(customTheme.signature)"
    }

    var waveformFloorPercent: Int {
        Int((waveformFloor * 100).rounded())
    }

    var waveformHeightPercent: Int {
        Int((waveformHeightScale * 100).rounded())
    }

    var zoomWindowDurationDisplayText: String {
        "\(Int(zoomWindowDurationSeconds.rounded()))s"
    }

    /// Fixed at the former `.low` density. The owner removed the three-way knob:
    /// the difference was visually indistinguishable, and the choice was silently
    /// clamped by the device tier and the adaptive governor with no UI feedback.
    /// Low rasterizes the fewest Canvas columns, so it is the optimisation and is
    /// now unconditional.
    var waveformColumnWidthMultiplier: Double { 0.7 }

    var trackpadHorizontalSensitivityMultiplier: CGFloat {
        CGFloat(Self.trackpadHorizontalSensitivityMultiplier(for: trackpadHorizontalSensitivityStep))
    }

    /// VAD tuning is one 0...20 preset (owner: the preset/custom mode selector and
    /// the advanced 15-field editor are gone), so the preset curve is the only thing
    /// that can reach the engine.
    var effectiveWaveformVADSettings: WaveformVADSensitivitySettings {
        WaveformVADSensitivitySettings.preset(level: waveformVADPresetLevel)
    }

    static func trackpadHorizontalSensitivityMultiplier(for step: Double) -> Double {
        let clampedStep = clampedTrackpadHorizontalSensitivityStep(step)
        if clampedStep < 0 {
            return pow(10.0, clampedStep / 16.0)
        } else {
            return pow(10.0, clampedStep / 32.0)
        }
    }

    func toggledTrackpadDirection() -> EditorInterfaceSettings {
        var copy = self
        copy.invertsTrackpadDirection.toggle()
        return copy.normalized
    }

    func updatingTrackpadHapticsEnabled(_ enabled: Bool) -> EditorInterfaceSettings {
        var copy = self
        copy.trackpadHapticsEnabled = enabled
        return copy.normalized
    }

    func steppingTrackpadHorizontalSensitivity(_ delta: Double) -> EditorInterfaceSettings {
        var copy = self
        copy.trackpadHorizontalSensitivityStep += delta
        return copy.normalized
    }

    func steppingDisplayedTextSize(_ delta: Int) -> EditorInterfaceSettings {
        updatingDisplayedTextSizeStep(displayedTextSizeStep + delta)
    }

    func updatingDisplayedTextSizeStep(_ displayedStep: Int) -> EditorInterfaceSettings {
        var copy = self
        copy.textSizeStep = Self.storedTextSizeStep(forDisplayedStep: displayedStep)
        return copy.normalized
    }

    func updatingDisplayedMagnetSnappingStrengthStep(_ displayedStep: Int) -> EditorInterfaceSettings {
        var copy = self
        copy.magnetSnappingStrengthStep = Self.storedMagnetSnappingStrengthStep(forDisplayedStep: displayedStep)
        return copy.normalized
    }

    func updatingSpeechRecognitionEngine(
        _ engine: SpeechRecognitionEngine
    ) -> EditorInterfaceSettings {
        var copy = self
        copy.speechRecognitionEngine = engine
        return copy.normalized
    }

    func updatingRecordingQuality(_ quality: RecordingQuality) -> EditorInterfaceSettings {
        var copy = self
        copy.recordingQuality = quality
        return copy.normalized
    }

    func updatingRecordingFormat(_ format: RecordingFormat) -> EditorInterfaceSettings {
        var copy = self
        copy.recordingFormat = format
        return copy.normalized
    }

    func steppingVoiceInputMicrophoneGain(_ deltaDecibels: Double) -> EditorInterfaceSettings {
        var copy = self
        copy.voiceInputMicrophoneGainDecibels += deltaDecibels
        return copy.normalized
    }

    func updatingVideoExportFormat(_ format: VideoExportFormat) -> EditorInterfaceSettings {
        var copy = self
        copy.videoExportFormat = format
        return copy.normalized
    }

    func updatingVideoExportAV1Profile(
        _ profile: MediaCodecAV1OutputProfile
    ) -> EditorInterfaceSettings {
        var copy = self
        copy.videoExportAV1Profile = profile
        return copy.normalized
    }

    func updatingVideoExportLoudnessNormalization(_ enabled: Bool) -> EditorInterfaceSettings {
        var copy = self
        copy.videoExportLoudnessNormalizationEnabled = enabled
        return copy.normalized
    }

    func updatingVideoExportTargetLUFS(_ target: Double) -> EditorInterfaceSettings {
        var copy = self
        copy.videoExportTargetLUFS = Self.clampedVideoExportTargetLUFS(target)
        return copy.normalized
    }

    nonisolated static func clampedVideoExportTargetLUFS(_ value: Double) -> Double {
        guard value.isFinite else { return defaultVideoExportTargetLUFS }
        return min(-14, max(-24, value.rounded()))
    }

    func steppingWaveformFloor(_ delta: Double) -> EditorInterfaceSettings {
        var copy = self
        copy.waveformFloor += delta
        return copy.normalized
    }

    func steppingWaveformHeightScale(_ delta: Double) -> EditorInterfaceSettings {
        var copy = self
        copy.waveformHeightScale += delta
        return copy.normalized
    }

    func updatingVoiceInputLocaleIdentifier(_ localeIdentifier: String?) -> EditorInterfaceSettings {
        var copy = self
        copy.voiceInputLocaleIdentifier = Self.normalizedVoiceInputLocaleIdentifier(localeIdentifier)
        return copy.normalized
    }

    func updatingAccentTheme(_ theme: EditorAccentTheme) -> EditorInterfaceSettings {
        var copy = self
        copy.accentTheme = theme
        if theme != .custom {
            copy.selectedUserThemeID = nil
        }
        return copy.normalized
    }

    func updatingCustomTheme(_ customTheme: EditorThemeCustomPalette) -> EditorInterfaceSettings {
        var copy = self
        copy.customTheme = customTheme
        copy.accentTheme = .custom
        return copy.normalized
    }

    func updatingSelectedUserThemeID(_ id: UUID?) -> EditorInterfaceSettings {
        var copy = self
        copy.selectedUserThemeID = id
        return copy.normalized
    }

    func updatingPlayheadEraserTarget(_ target: TimelineSliceEditTarget) -> EditorInterfaceSettings {
        var copy = self
        copy.playheadEraserTarget = target
        return copy.normalized
    }

    func updatingPlayheadSliceAction(_ action: TimelineSliceEditTarget) -> EditorInterfaceSettings {
        var copy = self
        copy.playheadSliceAction = action
        return copy.normalized
    }

    func updatingTrackpadHorizontalSensitivityStep(_ step: Double) -> EditorInterfaceSettings {
        var copy = self
        copy.trackpadHorizontalSensitivityStep = step
        return copy.normalized
    }

    func updatingFastSearchMaximumRate(_ rate: Int) -> EditorInterfaceSettings {
        var copy = self
        copy.fastSearchMaximumRate = Self.clampedFastSearchMaximumRate(rate)
        return copy.normalized
    }

    func updatingTrackpadToolColumnSide(_ side: TrackpadToolColumnSide) -> EditorInterfaceSettings {
        var copy = self
        copy.trackpadToolColumnSide = side
        return copy.normalized
    }

    func updatingPlaybackWidgetPosition(_ position: PlaybackWidgetPosition) -> EditorInterfaceSettings {
        var copy = self
        copy.playbackWidgetPosition = position
        return copy.normalized
    }

    var mainPlaybackWidgetLocation: MainPlaybackWidgetLocation {
        playbackWidgetPosition.usesTopPlaybackLane ? .top : .bottom
    }

    func updatingMainPlaybackWidgetLocation(
        _ location: MainPlaybackWidgetLocation
    ) -> EditorInterfaceSettings {
        updatingPlaybackWidgetPosition(
            location == .top ? .topOfTouchpad : .bottomOfTouchpad
        )
    }

    func updatingPortraitKeyboardPosition(_ position: PortraitKeyboardPosition) -> EditorInterfaceSettings {
        var copy = self
        copy.portraitKeyboardPosition = position
        return copy.normalized
    }

    func updatingZoomWindowDurationSeconds(_ seconds: Double) -> EditorInterfaceSettings {
        var copy = self
        copy.zoomWindowDurationSeconds = seconds
        return copy.normalized
    }

    func toggledPortraitKeyboardPosition() -> EditorInterfaceSettings {
        updatingPortraitKeyboardPosition(portraitKeyboardPosition == .belowTrackpad ? .aboveTrackpad : .belowTrackpad)
    }

    func updatingSubtitleSaveFormat(_ format: SubtitleSaveFormat) -> EditorInterfaceSettings {
        var copy = self
        copy.subtitleSaveFormat = format
        return copy.normalized
    }

    func updatingTimeFrameWidgetLocation(
        _ location: TimeFrameWidgetLocation
    ) -> EditorInterfaceSettings {
        var copy = self
        copy.showsTimeFrameWidget = true
        copy.timeFrameWidgetLocation = location
        return copy.normalized
    }

    func updatingShowsSubtitlePreviewWidget(_ show: Bool) -> EditorInterfaceSettings {
        var copy = self
        copy.showsSubtitlePreviewWidget = show
        return copy.normalized
    }

    func updatingShowsVADRegions(_ show: Bool) -> EditorInterfaceSettings {
        var copy = self
        copy.showsVADRegions = show
        return copy.normalized
    }

    func updatingShowsSubtitleEditLog(_ show: Bool) -> EditorInterfaceSettings {
        var copy = self
        copy.showsSubtitleEditLog = show
        return copy.normalized
    }

    func updatingShowsSubtitleStartTime(_ show: Bool) -> EditorInterfaceSettings {
        var copy = self
        copy.showsSubtitleStartTime = show
        // Cascade (owner B2): the end time can never stand alone, so turning the
        // start off also turns the end off.
        if !show {
            copy.showsSubtitleEndTime = false
        }
        return copy.normalized
    }

    func updatingShowsSubtitleEndTime(_ show: Bool) -> EditorInterfaceSettings {
        var copy = self
        // The end toggle is only actionable while the start is shown.
        copy.showsSubtitleEndTime = show && showsSubtitleStartTime
        return copy.normalized
    }

    func updatingSubtitleTimeDisplayFormat(_ format: SubtitleTimeDisplayFormat) -> EditorInterfaceSettings {
        var copy = self
        copy.subtitleTimeDisplayFormat = format
        return copy.normalized
    }

    func updatingEnableMagnetSnapping(_ enable: Bool) -> EditorInterfaceSettings {
        var copy = self
        copy.enableMagnetSnapping = enable
        return copy.normalized
    }

    func updatingSpeakerRecognitionEnabled(_ enabled: Bool) -> EditorInterfaceSettings {
        var copy = self
        copy.speakerRecognitionEnabled = enabled
        return copy.normalized
    }

    func updatingSpeakerRecognitionMaximumSpeakerCount(
        _ count: Int
    ) -> EditorInterfaceSettings {
        var copy = self
        copy.speakerRecognitionMaximumSpeakerCount = count
        return copy.normalized
    }

    func updatingAutoCaptionEnabled(_ enabled: Bool) -> EditorInterfaceSettings {
        var copy = self
        copy.autoCaptionEnabled = enabled
        return copy.normalized
    }

    func updatingAutoCaptionUsesLoRA(_ enabled: Bool) -> EditorInterfaceSettings {
        var copy = self
        copy.autoCaptionUsesLoRA = enabled
        return copy.normalized
    }

    func updatingAutoCaptionUsesDL(_ enabled: Bool) -> EditorInterfaceSettings {
        var copy = self
        copy.autoCaptionUsesDL = enabled
        return copy.normalized
    }

    func updatingClipAnalysisEnabled(_ enabled: Bool) -> EditorInterfaceSettings {
        var copy = self
        copy.clipAnalysisEnabled = enabled
        return copy.normalized
    }

    func updatingSpeakerLearningEnabled(_ enabled: Bool) -> EditorInterfaceSettings {
        var copy = self
        copy.speakerLearningEnabled = enabled
        return copy.normalized
    }

    func updatingWaveformVADEnabled(_ enabled: Bool) -> EditorInterfaceSettings {
        var copy = self
        copy.waveformVADEnabled = enabled
        return copy.normalized
    }

    /// The merged Auto Caption feature gates are document-owned even though
    /// the surrounding interface settings remain application/session-owned.
    func applyingAutoCaptionFeatureGates(
        from projectSettings: EditorInterfaceSettings
    ) -> EditorInterfaceSettings {
        var copy = self
        copy.autoCaptionEnabled = projectSettings.autoCaptionEnabled
        copy.autoCaptionUsesLoRA = projectSettings.autoCaptionUsesLoRA
        copy.autoCaptionUsesDL = projectSettings.autoCaptionUsesDL
        copy.waveformVADEnabled = projectSettings.waveformVADEnabled
        copy.clipAnalysisEnabled = projectSettings.clipAnalysisEnabled
        copy.speakerRecognitionEnabled = projectSettings.speakerRecognitionEnabled
        copy.speakerRecognitionMaximumSpeakerCount =
            projectSettings.speakerRecognitionMaximumSpeakerCount
        return copy.normalized
    }

    func resettingAutoCaptionFeatureGatesToDefaults() -> EditorInterfaceSettings {
        applyingAutoCaptionFeatureGates(from: .factoryDefault)
    }

    func updatingWaveformVADNoiseSuppressionEnabled(_ enabled: Bool) -> EditorInterfaceSettings {
        var copy = self
        copy.waveformVADNoiseSuppressionEnabled = enabled
        return copy.normalized
    }

    func updatingWaveformVADPresetLevel(_ level: Int) -> EditorInterfaceSettings {
        var copy = self
        copy.waveformVADPresetLevel = level
        return copy.normalized
    }

    static func deviceLanguageDefault(
        deviceLocaleIdentifier: String? = nil
    ) -> EditorInterfaceSettings {
        var settings = factoryDefault
        settings.voiceInputLocaleIdentifier = deviceLocaleIdentifier
        return settings.normalized
    }

    func steppingSilenceRemovalThreshold(_ delta: Double) -> EditorInterfaceSettings {
        var copy = self
        copy.silenceRemovalThreshold += delta
        return copy.normalized
    }

    func adjustedWaveformPeak(_ rawPeak: Double) -> Double {
        let peak = min(max(rawPeak, 0), 1)
        guard waveformFloor > 0 else { return peak }
        guard peak > waveformFloor else { return 0 }
        let denominator = max(0.0001, 1 - waveformFloor)
        return min(1, max(0, (peak - waveformFloor) / denominator))
    }

    func waveformAmplitude(forPeak rawPeak: Double, availableHeight: CGFloat) -> CGFloat {
        let peak = adjustedWaveformPeak(rawPeak)
        guard peak > 0, availableHeight > 0 else {
            return 0
        }

        let response = CGFloat(pow(peak, 0.72))
        let baseAmplitude = availableHeight * 0.44
        let scale = CGFloat(waveformHeightScale)
        let scaledMaxAmplitude = max(1, baseAmplitude * scale)
        return min(scaledMaxAmplitude, max(1, response * baseAmplitude * scale))
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let invertsTrackpadDirection = try container.decodeIfPresent(Bool.self, forKey: .invertsTrackpadDirection) ?? true
        let trackpadHapticsEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .trackpadHapticsEnabled
        ) ?? Self.defaultTrackpadHapticsEnabled
        _ = try container.decodeIfPresent(Bool.self, forKey: .whiteModeEnabled)
        let trackpadHorizontalSensitivityStep = try container.decodeIfPresent(Double.self, forKey: .trackpadHorizontalSensitivityStep) ?? Self.defaultTrackpadHorizontalSensitivityStep
        let fastSearchMaximumRate = try container.decodeIfPresent(
            Int.self,
            forKey: .fastSearchMaximumRate
        ) ?? Self.defaultFastSearchMaximumRate
        let textSizeStep = try container.decodeIfPresent(Int.self, forKey: .textSizeStep) ?? Self.defaultTextSizeStep
        let recordingQuality = try container.decodeIfPresent(RecordingQuality.self, forKey: .recordingQuality) ?? .high
        let recordingFormat = try container.decodeIfPresent(RecordingFormat.self, forKey: .recordingFormat) ?? .wav
        let voiceInputMicrophoneGainDecibels = try container.decodeIfPresent(Double.self, forKey: .voiceInputMicrophoneGainDecibels) ?? Self.defaultVoiceInputMicrophoneGainDecibels
        let videoExportFormat = try container.decodeIfPresent(VideoExportFormat.self, forKey: .videoExportFormat) ?? .mp4
        let videoExportAV1Profile = try container.decodeIfPresent(
            MediaCodecAV1OutputProfile.self,
            forKey: .videoExportAV1Profile
        ) ?? .main8Bit420SDR
        let videoExportLoudnessNormalizationEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .videoExportLoudnessNormalizationEnabled
        ) ?? false
        let videoExportTargetLUFS = try container.decodeIfPresent(
            Double.self,
            forKey: .videoExportTargetLUFS
        ) ?? Self.defaultVideoExportTargetLUFS
        let waveformFloor = try container.decodeIfPresent(Double.self, forKey: .waveformFloor) ?? Self.defaultWaveformFloor
        let waveformHeightScale = try container.decodeIfPresent(Double.self, forKey: .waveformHeightScale) ?? Self.defaultWaveformHeightScale
        // Settings written by shipped builds carry a `waveformResolution` key. It is
        // no longer a coding key, and a keyed container only reads what it is asked
        // for, so those payloads still decode and simply drop the value.
        let silenceRemovalThreshold = try container.decodeIfPresent(Double.self, forKey: .silenceRemovalThreshold) ?? Self.defaultSilenceRemovalThreshold
        let voiceInputLocaleIdentifier = try container.decodeIfPresent(String.self, forKey: .voiceInputLocaleIdentifier)
        // Settings written by shipped builds also carry a `diamondHandlePosition`
        // key. Same reasoning as above: it is no longer requested, so an `above`
        // or `below` payload still decodes and the retired choice drops.
        let trackpadToolColumnSide = try container.decodeIfPresent(TrackpadToolColumnSide.self, forKey: .trackpadToolColumnSide) ?? .right
        let playbackWidgetPosition = try container.decodeIfPresent(PlaybackWidgetPosition.self, forKey: .playbackWidgetPosition) ?? .topOfTouchpad
        let portraitKeyboardPosition = try container.decodeIfPresent(PortraitKeyboardPosition.self, forKey: .portraitKeyboardPosition) ?? .belowTrackpad
        let zoomWindowDurationSeconds = try container.decodeIfPresent(Double.self, forKey: .zoomWindowDurationSeconds) ?? Self.defaultZoomWindowDurationSeconds
        let subtitleSaveFormat = try container.decodeIfPresent(SubtitleSaveFormat.self, forKey: .subtitleSaveFormat) ?? .plain
        let showsTimeFrameWidget = try container.decodeIfPresent(Bool.self, forKey: .showsTimeFrameWidget) ?? true
        let timeFrameWidgetLocation = try container.decodeIfPresent(
            TimeFrameWidgetLocation.self,
            forKey: .timeFrameWidgetLocation
        ) ?? .playhead
        let showsSubtitlePreviewWidget = try container.decodeIfPresent(Bool.self, forKey: .showsSubtitlePreviewWidget) ?? true
        let showsVADRegions = try container.decodeIfPresent(
            Bool.self,
            forKey: .showsVADRegions
        ) ?? Self.defaultShowsVADRegions
        let showsSubtitleEditLog = try container.decodeIfPresent(
            Bool.self,
            forKey: .showsSubtitleEditLog
        ) ?? Self.defaultShowsSubtitleEditLog
        let autoCaptionEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .autoCaptionEnabled
        ) ?? Self.defaultAutoCaptionEnabled
        let autoCaptionUsesLoRA = try container.decodeIfPresent(
            Bool.self,
            forKey: .autoCaptionUsesLoRA
        ) ?? Self.defaultAutoCaptionUsesLoRA
        let autoCaptionUsesDL = try container.decodeIfPresent(
            Bool.self,
            forKey: .autoCaptionUsesDL
        ) ?? Self.defaultAutoCaptionUsesDL
        let waveformVADEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .waveformVADEnabled
        ) ?? Self.defaultWaveformVADEnabled
        let waveformVADNoiseSuppressionEnabled = try container.decodeIfPresent(Bool.self, forKey: .waveformVADNoiseSuppressionEnabled) ?? Self.defaultWaveformVADNoiseSuppressionEnabled
        // Settings written by shipped builds carry `waveformVADSelectionMode` (whose
        // "custom" case no longer exists) and `waveformVADCustomSettings`. Neither is
        // a coding key now, and a keyed container only reads what it is asked for, so
        // those payloads still decode and simply drop the values on the next save.
        // Asking for the retired mode key would instead THROW on "custom" and take
        // every unrelated preference down with it.
        let waveformVADPresetLevel = try container.decodeIfPresent(Int.self, forKey: .waveformVADPresetLevel) ?? Self.defaultWaveformVADPresetLevel
        let enableMagnetSnapping = try container.decodeIfPresent(Bool.self, forKey: .enableMagnetSnapping) ?? true
        let magnetSnappingStrengthStep = try container.decodeIfPresent(Int.self, forKey: .magnetSnappingStrengthStep) ?? Self.defaultMagnetSnappingStrengthStep
        let playheadSliceAction = try container.decodeIfPresent(TimelineSliceEditTarget.self, forKey: .playheadSliceAction) ?? .clip
        let playheadEraserTarget = try container.decodeIfPresent(TimelineSliceEditTarget.self, forKey: .playheadEraserTarget) ?? .clip
        let showsSubtitleStartTime = try container.decodeIfPresent(Bool.self, forKey: .showsSubtitleStartTime) ?? true
        let showsSubtitleEndTime = try container.decodeIfPresent(Bool.self, forKey: .showsSubtitleEndTime) ?? true
        let subtitleTimeDisplayFormat = try container.decodeIfPresent(SubtitleTimeDisplayFormat.self, forKey: .subtitleTimeDisplayFormat) ?? .clock
        let specialButtonPlacements = try container.decodeIfPresent([SpecialButtonCatalog].self, forKey: .specialButtonPlacements) ?? Self.defaultSpecialButtonPlacements
        let specialButtonKeyBindings = try container.decodeIfPresent([SpecialButtonKeyBinding].self, forKey: .specialButtonKeyBindings) ?? Self.defaultSpecialButtonKeyBindings
        // Theme catalogs are append-only, but a user can still open settings
        // written by a newer build in an older one (TestFlight rollback,
        // restored iCloud project, or two devices on different versions).
        // Decoding the enum directly would throw for an unknown raw value and
        // make the settings store reset every unrelated preference. Preserve
        // the payload by falling back only this field to the stable blue theme.
        let rawAccentTheme = try container.decodeIfPresent(String.self, forKey: .accentTheme)
        let accentTheme = rawAccentTheme.flatMap(EditorAccentTheme.init(rawValue:)) ?? .blue
        let selectedUserThemeID = try container.decodeIfPresent(UUID.self, forKey: .selectedUserThemeID)
        let customTheme: EditorThemeCustomPalette?
        do {
            customTheme = try container.decodeIfPresent(
                EditorThemeCustomPalette.self,
                forKey: .customTheme
            )
        } catch {
            customTheme = nil
        }
        let clipAnalysisEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .clipAnalysisEnabled
        ) ?? Self.defaultClipAnalysisEnabled
        let speakerRecognitionEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .speakerRecognitionEnabled
        ) ?? Self.defaultSpeakerRecognitionEnabled
        let speakerRecognitionMaximumSpeakerCount = try container.decodeIfPresent(
            Int.self,
            forKey: .speakerRecognitionMaximumSpeakerCount
        ) ?? Self.defaultSpeakerRecognitionMaximumSpeakerCount
        let speakerLearningEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .speakerLearningEnabled
        ) ?? Self.defaultSpeakerLearningEnabled
        // An unknown engine raw value (settings written by a newer build) must
        // not throw and reset every unrelated preference, so decode the string
        // and fall back only this field.
        let rawSpeechRecognitionEngine = try container.decodeIfPresent(
            String.self,
            forKey: .speechRecognitionEngine
        )
        let speechRecognitionEngine = rawSpeechRecognitionEngine
            .flatMap(SpeechRecognitionEngine.init(rawValue:))
            ?? Self.defaultSpeechRecognitionEngine

        var decoded = EditorInterfaceSettings(
            rawInvertsTrackpadDirection: invertsTrackpadDirection,
            rawTrackpadHorizontalSensitivityStep: trackpadHorizontalSensitivityStep,
            rawTextSizeStep: min(max(textSizeStep, Self.minimumTextSizeStep), Self.maximumTextSizeStep),
            rawRecordingQuality: recordingQuality,
            rawRecordingFormat: recordingFormat,
            rawVoiceInputMicrophoneGainDecibels: voiceInputMicrophoneGainDecibels,
            rawVideoExportFormat: videoExportFormat,
            rawVideoExportAV1Profile: videoExportAV1Profile,
            rawVideoExportLoudnessNormalizationEnabled: videoExportLoudnessNormalizationEnabled,
            rawVideoExportTargetLUFS: videoExportTargetLUFS,
            rawWaveformFloor: waveformFloor,
            rawWaveformHeightScale: waveformHeightScale,
            rawSilenceRemovalThreshold: Self.clampedSilenceRemovalThreshold(silenceRemovalThreshold),
            rawVoiceInputLocaleIdentifier: voiceInputLocaleIdentifier,
            rawTrackpadToolColumnSide: trackpadToolColumnSide,
            rawPlaybackWidgetPosition: playbackWidgetPosition,
            rawPortraitKeyboardPosition: portraitKeyboardPosition,
            rawZoomWindowDurationSeconds: zoomWindowDurationSeconds,
            rawSubtitleSaveFormat: subtitleSaveFormat,
            rawShowsTimeFrameWidget: showsTimeFrameWidget,
            rawTimeFrameWidgetLocation: timeFrameWidgetLocation,
            rawShowsSubtitlePreviewWidget: showsSubtitlePreviewWidget,
            rawWaveformVADEnabled: waveformVADEnabled,
            rawWaveformVADNoiseSuppressionEnabled: waveformVADNoiseSuppressionEnabled,
            rawWaveformVADPresetLevel: waveformVADPresetLevel,
            rawEnableMagnetSnapping: enableMagnetSnapping,
            rawMagnetSnappingStrengthStep: magnetSnappingStrengthStep,
            rawPlayheadSliceAction: playheadSliceAction,
            rawPlayheadEraserTarget: playheadEraserTarget,
            rawShowsSubtitleStartTime: showsSubtitleStartTime,
            rawShowsSubtitleEndTime: showsSubtitleEndTime,
            rawSubtitleTimeDisplayFormat: subtitleTimeDisplayFormat,
            rawSpecialButtonPlacements: specialButtonPlacements,
            rawSpecialButtonKeyBindings: specialButtonKeyBindings,
            rawAccentTheme: accentTheme
        )
        decoded.autoCaptionEnabled = autoCaptionEnabled
        decoded.showsVADRegions = showsVADRegions
        decoded.trackpadHapticsEnabled = trackpadHapticsEnabled
        decoded.fastSearchMaximumRate = fastSearchMaximumRate
        decoded.showsSubtitleEditLog = showsSubtitleEditLog
        decoded.autoCaptionUsesLoRA = autoCaptionUsesLoRA
        decoded.autoCaptionUsesDL = autoCaptionUsesDL
        decoded.clipAnalysisEnabled = clipAnalysisEnabled
        decoded.speakerRecognitionEnabled = speakerRecognitionEnabled
        decoded.speakerRecognitionMaximumSpeakerCount = speakerRecognitionMaximumSpeakerCount
        decoded.speakerLearningEnabled = speakerLearningEnabled
        decoded.speechRecognitionEngine = speechRecognitionEngine
        decoded.customTheme = Self.validatedCustomTheme(customTheme)
        decoded.selectedUserThemeID = selectedUserThemeID
        if decoded.accentTheme == .custom, decoded.customTheme == nil {
            decoded.accentTheme = .blue
        }
        self = decoded.normalized
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        let normalized = normalized
        try container.encode(normalized.invertsTrackpadDirection, forKey: .invertsTrackpadDirection)
        try container.encode(normalized.trackpadHapticsEnabled, forKey: .trackpadHapticsEnabled)
        try container.encode(normalized.accentTheme, forKey: .accentTheme)
        try container.encodeIfPresent(normalized.customTheme, forKey: .customTheme)
        try container.encodeIfPresent(normalized.selectedUserThemeID, forKey: .selectedUserThemeID)
        try container.encode(normalized.trackpadHorizontalSensitivityStep, forKey: .trackpadHorizontalSensitivityStep)
        try container.encode(normalized.fastSearchMaximumRate, forKey: .fastSearchMaximumRate)
        try container.encode(normalized.textSizeStep, forKey: .textSizeStep)
        try container.encode(normalized.recordingQuality, forKey: .recordingQuality)
        try container.encode(normalized.recordingFormat, forKey: .recordingFormat)
        try container.encode(normalized.voiceInputMicrophoneGainDecibels, forKey: .voiceInputMicrophoneGainDecibels)
        try container.encode(normalized.videoExportFormat, forKey: .videoExportFormat)
        try container.encode(normalized.videoExportAV1Profile, forKey: .videoExportAV1Profile)
        try container.encode(
            normalized.videoExportLoudnessNormalizationEnabled,
            forKey: .videoExportLoudnessNormalizationEnabled
        )
        try container.encode(normalized.videoExportTargetLUFS, forKey: .videoExportTargetLUFS)
        try container.encode(normalized.waveformFloor, forKey: .waveformFloor)
        try container.encode(normalized.waveformHeightScale, forKey: .waveformHeightScale)
        try container.encode(normalized.silenceRemovalThreshold, forKey: .silenceRemovalThreshold)
        try container.encodeIfPresent(normalized.voiceInputLocaleIdentifier, forKey: .voiceInputLocaleIdentifier)
        try container.encode(normalized.trackpadToolColumnSide, forKey: .trackpadToolColumnSide)
        try container.encode(normalized.playbackWidgetPosition, forKey: .playbackWidgetPosition)
        try container.encode(normalized.playheadSliceAction, forKey: .playheadSliceAction)
        try container.encode(normalized.playheadEraserTarget, forKey: .playheadEraserTarget)
        try container.encode(normalized.portraitKeyboardPosition, forKey: .portraitKeyboardPosition)
        try container.encode(normalized.zoomWindowDurationSeconds, forKey: .zoomWindowDurationSeconds)
        try container.encode(normalized.subtitleSaveFormat, forKey: .subtitleSaveFormat)
        try container.encode(normalized.showsTimeFrameWidget, forKey: .showsTimeFrameWidget)
        try container.encode(normalized.timeFrameWidgetLocation, forKey: .timeFrameWidgetLocation)
        try container.encode(normalized.showsSubtitlePreviewWidget, forKey: .showsSubtitlePreviewWidget)
        try container.encode(normalized.showsVADRegions, forKey: .showsVADRegions)
        try container.encode(normalized.showsSubtitleEditLog, forKey: .showsSubtitleEditLog)
        try container.encode(normalized.autoCaptionEnabled, forKey: .autoCaptionEnabled)
        try container.encode(normalized.autoCaptionUsesLoRA, forKey: .autoCaptionUsesLoRA)
        try container.encode(normalized.autoCaptionUsesDL, forKey: .autoCaptionUsesDL)
        try container.encode(normalized.waveformVADEnabled, forKey: .waveformVADEnabled)
        try container.encode(normalized.waveformVADNoiseSuppressionEnabled, forKey: .waveformVADNoiseSuppressionEnabled)
        try container.encode(normalized.waveformVADPresetLevel, forKey: .waveformVADPresetLevel)
        try container.encode(normalized.enableMagnetSnapping, forKey: .enableMagnetSnapping)
        try container.encode(normalized.magnetSnappingStrengthStep, forKey: .magnetSnappingStrengthStep)
        try container.encode(normalized.showsSubtitleStartTime, forKey: .showsSubtitleStartTime)
        try container.encode(normalized.showsSubtitleEndTime, forKey: .showsSubtitleEndTime)
        try container.encode(normalized.subtitleTimeDisplayFormat, forKey: .subtitleTimeDisplayFormat)
        try container.encode(normalized.specialButtonPlacements, forKey: .specialButtonPlacements)
        try container.encode(normalized.specialButtonKeyBindings, forKey: .specialButtonKeyBindings)
        try container.encode(normalized.clipAnalysisEnabled, forKey: .clipAnalysisEnabled)
        try container.encode(normalized.speakerRecognitionEnabled, forKey: .speakerRecognitionEnabled)
        try container.encode(
            normalized.speakerRecognitionMaximumSpeakerCount,
            forKey: .speakerRecognitionMaximumSpeakerCount
        )
        try container.encode(normalized.speakerLearningEnabled, forKey: .speakerLearningEnabled)
        try container.encode(
            normalized.speechRecognitionEngine,
            forKey: .speechRecognitionEngine
        )
    }

    /// Deduplicates the rail placement (a button appears at most once) and caps
    /// it to the fixed slot count, preserving order of first appearance.
    static func normalizedSpecialButtonPlacements(_ placements: [SpecialButtonCatalog]) -> [SpecialButtonCatalog] {
        var seen = Set<SpecialButtonCatalog>()
        var result: [SpecialButtonCatalog] = []
        result.reserveCapacity(min(placements.count, SpecialButtonCatalog.placementSlotCount))
        for placement in placements where !seen.contains(placement) {
            seen.insert(placement)
            result.append(placement)
            if result.count == SpecialButtonCatalog.placementSlotCount {
                break
            }
        }
        return result
    }

    private static func validatedCustomTheme(
        _ customTheme: EditorThemeCustomPalette?
    ) -> EditorThemeCustomPalette? {
        guard let customTheme,
              (try? customTheme.validate(in: EditorThemePaletteCatalog.bundled)) != nil else {
            return nil
        }
        return customTheme
    }

    func updatingSpecialButtonPlacements(_ placements: [SpecialButtonCatalog]) -> EditorInterfaceSettings {
        var copy = self
        copy.specialButtonPlacements = Self.normalizedSpecialButtonPlacements(placements)
        return copy.normalized
    }

    func updatingSpecialButtonKeyBindings(_ bindings: [SpecialButtonKeyBinding]) -> EditorInterfaceSettings {
        var copy = self
        copy.specialButtonKeyBindings = SpecialButtonShortcutResolver.normalized(bindings)
        return copy.normalized
    }

    /// Assigns (or reassigns) one action's keyboard chord; an empty chord clears
    /// the binding. Convenience over rebuilding the whole binding list.
    func updatingSpecialButtonKeyBinding(
        _ action: SpecialButtonCatalog,
        chord: SpecialButtonKeyChord?
    ) -> EditorInterfaceSettings {
        var bindings = specialButtonKeyBindings.filter { $0.action != action }
        if let chord, !chord.isEmpty {
            bindings.append(SpecialButtonKeyBinding(action: action, chord: chord))
        }
        return updatingSpecialButtonKeyBindings(bindings)
    }

    private static func normalizedVoiceInputLocaleIdentifier(_ localeIdentifier: String?) -> String? {
        VoiceInputLocaleCatalog.canonicalIdentifier(for: localeIdentifier)
    }

    static func displayedTextSizeStep(forStoredStep storedStep: Int) -> Int {
        min(
            max(storedStep + displayedTextSizeBaselineOffset, minimumDisplayedTextSizeStep),
            maximumDisplayedTextSizeStep
        )
    }

    static func displayedMagnetSnappingStrengthStep(forStoredStep storedStep: Int) -> Int {
        min(
            max(storedStep + displayedMagnetSnappingStrengthBaselineOffset, minimumDisplayedMagnetSnappingStrengthStep),
            maximumDisplayedMagnetSnappingStrengthStep
        )
    }

    nonisolated static func clampedMagnetSnappingStrengthStep(_ step: Int) -> Int {
        min(max(step, minimumMagnetSnappingStrengthStep), maximumMagnetSnappingStrengthStep)
    }

    nonisolated static func magnetSnappingStrengthMultiplier(for step: Int) -> Double {
        1 + Double(clampedMagnetSnappingStrengthStep(step)) * 0.1
    }

    static func storedTextSizeStep(forDisplayedStep displayedStep: Int) -> Int {
        let clampedDisplay = min(
            max(displayedStep, minimumDisplayedTextSizeStep),
            maximumDisplayedTextSizeStep
        )
        return min(
            max(clampedDisplay - displayedTextSizeBaselineOffset, minimumTextSizeStep),
            maximumAdjustableTextSizeStep
        )
    }

    static func storedMagnetSnappingStrengthStep(forDisplayedStep displayedStep: Int) -> Int {
        let clampedDisplay = min(
            max(displayedStep, minimumDisplayedMagnetSnappingStrengthStep),
            maximumDisplayedMagnetSnappingStrengthStep
        )
        return min(
            max(clampedDisplay - displayedMagnetSnappingStrengthBaselineOffset, minimumMagnetSnappingStrengthStep),
            maximumMagnetSnappingStrengthStep
        )
    }

    private static func clampedWaveformFloor(_ value: Double) -> Double {
        let resolved = value.isFinite ? value : defaultWaveformFloor
        return min(max(resolved, minimumWaveformFloor), maximumWaveformFloor)
    }

    private static func clampedTrackpadHorizontalSensitivityStep(_ value: Double) -> Double {
        let resolved = value.isFinite ? value : defaultTrackpadHorizontalSensitivityStep
        let clamped = min(
            max(resolved, minimumTrackpadHorizontalSensitivityStep),
            maximumTrackpadHorizontalSensitivityStep
        )
        return (clamped / trackpadHorizontalSensitivityStepInterval).rounded()
            * trackpadHorizontalSensitivityStepInterval
    }

    private static func clampedFastSearchMaximumRate(_ value: Int) -> Int {
        min(max(value, minimumFastSearchMaximumRate), maximumFastSearchMaximumRate)
    }

    static func clampedZoomWindowDurationSeconds(_ value: Double) -> Double {
        let resolved = value.isFinite ? value : defaultZoomWindowDurationSeconds
        let clamped = min(
            max(resolved, minimumZoomWindowDurationSeconds),
            maximumZoomWindowDurationSeconds
        )
        return (clamped / zoomWindowDurationStepSeconds).rounded()
            * zoomWindowDurationStepSeconds
    }

    private static func clampedWaveformVADPresetLevel(_ value: Int) -> Int {
        min(
            max(value, WaveformVADSensitivitySettings.minimumPresetLevel),
            WaveformVADSensitivitySettings.maximumPresetLevel
        )
    }

    private static func clampedWaveformHeightScale(_ value: Double) -> Double {
        let resolved = value.isFinite ? value : defaultWaveformHeightScale
        return min(max(resolved, minimumWaveformHeightScale), maximumWaveformHeightScale)
    }

    private static func clampedVoiceInputMicrophoneGainDecibels(_ value: Double) -> Double {
        let resolved = value.isFinite ? value : defaultVoiceInputMicrophoneGainDecibels
        let clamped = min(
            max(resolved, minimumVoiceInputMicrophoneGainDecibels),
            maximumVoiceInputMicrophoneGainDecibels
        )
        return (clamped / voiceInputMicrophoneGainStepDecibels).rounded()
            * voiceInputMicrophoneGainStepDecibels
    }

    private static func clampedSilenceRemovalThreshold(_ value: Double) -> Double {
        let resolved = value.isFinite ? value : defaultSilenceRemovalThreshold
        return min(max(resolved, minimumSilenceRemovalThreshold), maximumSilenceRemovalThreshold)
    }
}
