import Foundation
import SwiftUI

struct VoiceInputLocaleOption: Identifiable, Hashable, Sendable {
    let id: String
    let label: String
}

enum VoiceInputLocaleCatalog {
    static let majorOptions: [VoiceInputLocaleOption] = [
        VoiceInputLocaleOption(id: "ko-KR", label: "Korean"),
        VoiceInputLocaleOption(id: "en-US", label: "English"),
        VoiceInputLocaleOption(id: "ja-JP", label: "Japanese"),
        VoiceInputLocaleOption(id: "es-ES", label: "Spanish"),
        VoiceInputLocaleOption(id: "fr-FR", label: "French"),
        VoiceInputLocaleOption(id: "de-DE", label: "German"),
        VoiceInputLocaleOption(id: "pt-BR", label: "Portuguese"),
        VoiceInputLocaleOption(id: "hi-IN", label: "Hindi"),
        VoiceInputLocaleOption(id: "zh-CN", label: "Chinese")
    ]

    private static let canonicalIdentifierByPrimaryLanguage = [
        "en": "en-US",
        "ko": "ko-KR",
        "ja": "ja-JP",
        "zh": "zh-CN",
        "cmn": "zh-CN",
        "es": "es-ES",
        "fr": "fr-FR",
        "de": "de-DE",
        "pt": "pt-BR",
        "hi": "hi-IN"
    ]

    static func canonicalIdentifier(for localeIdentifier: String?) -> String? {
        guard let localeIdentifier else { return nil }
        let trimmed = localeIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let normalized = trimmed
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        let primaryLanguage = normalized
            .split(separator: "-")
            .first
            .map(String.init) ?? normalized
        return canonicalIdentifierByPrimaryLanguage[primaryLanguage]
    }
}

struct EditorInterfaceSettings: Equatable, Codable, Sendable {
    enum RecordingQuality: String, CaseIterable, Codable, Sendable {
        case low
        case standard
        case high
    }

    enum RecordingFormat: String, CaseIterable, Codable, Sendable {
        case m4a
        case wav
    }

    enum VideoExportFormat: String, CaseIterable, Codable, Sendable {
        case mp4
        case mov
    }

    enum WaveformResolution: String, CaseIterable, Codable, Sendable {
        case low
        case standard
        case high
    }

    enum DiamondHandlePosition: String, CaseIterable, Codable, Sendable {
        case above
        case below
        case both
    }

    enum TrackpadToolColumnSide: String, CaseIterable, Codable, Sendable {
        case left
        case right
    }

    enum PlaybackWidgetPosition: String, CaseIterable, Codable, Sendable {
        case bottomOfTouchpad
        case topOfTouchpad
    }

    enum SubtitleSaveFormat: String, CaseIterable, Codable, Sendable {
        case plain
        case speakerColorTags
    }

    private enum CodingKeys: String, CodingKey {
        case invertsTrackpadDirection
        case whiteModeEnabled
        case trackpadHorizontalSensitivityStep
        case textSizeStep
        case recordingQuality
        case recordingFormat
        case voiceInputMicrophoneGainDecibels
        case videoExportFormat
        case waveformFloor
        case waveformHeightScale
        case waveformResolution
        case silenceRemovalThreshold
        case voiceInputLocaleIdentifier
        case diamondHandlePosition
        case trackpadToolColumnSide
        case playbackWidgetPosition
        case subtitleSaveFormat
        case showsTimeFrameWidget
        case showsSubtitlePreviewWidget
        case waveformVADEnabled
        case waveformVADSelectionMode
        case waveformVADPresetLevel
        case waveformVADCustomSettings
        case enableMagnetSnapping
        case magnetSnappingStrengthStep
    }

    static let displayedTextSizeBaselineOffset = 2
    static let minimumDisplayedTextSizeStep = -5
    static let maximumDisplayedTextSizeStep = 5
    static let defaultTextSizeStep = -2
    static let minimumTextSizeStep = minimumDisplayedTextSizeStep - displayedTextSizeBaselineOffset
    // Keep the previous +4 stored value readable so existing users do not lose their actual text size.
    static let maximumTextSizeStep = 4
    static let maximumAdjustableTextSizeStep = maximumDisplayedTextSizeStep - displayedTextSizeBaselineOffset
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
    static let minimumMagnetSnappingStrengthStep = -5
    static let maximumMagnetSnappingStrengthStep = 5
    static let defaultMagnetSnappingStrengthStep = 0
    static let minimumVoiceInputMicrophoneGainDecibels: Double = -12
    static let maximumVoiceInputMicrophoneGainDecibels: Double = 12
    static let voiceInputMicrophoneGainStepDecibels: Double = 1
    static let defaultVoiceInputMicrophoneGainDecibels: Double = 0
    static let defaultWaveformVADEnabled = true
    static let defaultWaveformVADSelectionMode: WaveformVADSelectionMode = .preset
    static let defaultWaveformVADPresetLevel = WaveformVADSensitivitySettings.defaultPresetLevel

    var invertsTrackpadDirection = true
    var whiteModeEnabled: Bool { false }
    var trackpadHorizontalSensitivityStep = defaultTrackpadHorizontalSensitivityStep
    var textSizeStep = defaultTextSizeStep
    var recordingQuality: RecordingQuality = .standard
    var recordingFormat: RecordingFormat = .wav
    var voiceInputMicrophoneGainDecibels = defaultVoiceInputMicrophoneGainDecibels
    var videoExportFormat: VideoExportFormat = .mp4
    var waveformFloor: Double = defaultWaveformFloor
    var waveformHeightScale: Double = defaultWaveformHeightScale
    var waveformResolution: WaveformResolution = .standard
    var silenceRemovalThreshold: Double = defaultSilenceRemovalThreshold
    var voiceInputLocaleIdentifier: String? = nil
    var diamondHandlePosition: DiamondHandlePosition = .both
    var trackpadToolColumnSide: TrackpadToolColumnSide = .right
    var playbackWidgetPosition: PlaybackWidgetPosition = .topOfTouchpad
    var subtitleSaveFormat: SubtitleSaveFormat = .plain
    var showsTimeFrameWidget = true
    var showsSubtitlePreviewWidget = true
    var waveformVADEnabled = defaultWaveformVADEnabled
    var waveformVADSelectionMode: WaveformVADSelectionMode = defaultWaveformVADSelectionMode
    var waveformVADPresetLevel = defaultWaveformVADPresetLevel
    var waveformVADCustomSettings: WaveformVADSensitivitySettings = .default
    var enableMagnetSnapping = true
    var magnetSnappingStrengthStep = defaultMagnetSnappingStrengthStep

    private init(
        rawInvertsTrackpadDirection: Bool,
        rawTrackpadHorizontalSensitivityStep: Double,
        rawTextSizeStep: Int,
        rawRecordingQuality: RecordingQuality,
        rawRecordingFormat: RecordingFormat,
        rawVoiceInputMicrophoneGainDecibels: Double,
        rawVideoExportFormat: VideoExportFormat,
        rawWaveformFloor: Double,
        rawWaveformHeightScale: Double,
        rawWaveformResolution: WaveformResolution,
        rawSilenceRemovalThreshold: Double,
        rawVoiceInputLocaleIdentifier: String?,
        rawDiamondHandlePosition: DiamondHandlePosition,
        rawTrackpadToolColumnSide: TrackpadToolColumnSide,
        rawPlaybackWidgetPosition: PlaybackWidgetPosition,
        rawSubtitleSaveFormat: SubtitleSaveFormat,
        rawShowsTimeFrameWidget: Bool,
        rawShowsSubtitlePreviewWidget: Bool,
        rawWaveformVADEnabled: Bool,
        rawWaveformVADSelectionMode: WaveformVADSelectionMode,
        rawWaveformVADPresetLevel: Int,
        rawWaveformVADCustomSettings: WaveformVADSensitivitySettings,
        rawEnableMagnetSnapping: Bool,
        rawMagnetSnappingStrengthStep: Int
    ) {
        invertsTrackpadDirection = rawInvertsTrackpadDirection
        trackpadHorizontalSensitivityStep = Self.clampedTrackpadHorizontalSensitivityStep(rawTrackpadHorizontalSensitivityStep)
        textSizeStep = rawTextSizeStep
        recordingQuality = rawRecordingQuality
        recordingFormat = rawRecordingFormat
        voiceInputMicrophoneGainDecibels = Self.clampedVoiceInputMicrophoneGainDecibels(rawVoiceInputMicrophoneGainDecibels)
        videoExportFormat = rawVideoExportFormat
        waveformFloor = Self.clampedWaveformFloor(rawWaveformFloor)
        waveformHeightScale = Self.clampedWaveformHeightScale(rawWaveformHeightScale)
        waveformResolution = rawWaveformResolution
        silenceRemovalThreshold = rawSilenceRemovalThreshold
        voiceInputLocaleIdentifier = Self.normalizedVoiceInputLocaleIdentifier(rawVoiceInputLocaleIdentifier)
        diamondHandlePosition = rawDiamondHandlePosition
        trackpadToolColumnSide = rawTrackpadToolColumnSide
        playbackWidgetPosition = rawPlaybackWidgetPosition
        subtitleSaveFormat = rawSubtitleSaveFormat
        showsTimeFrameWidget = rawShowsTimeFrameWidget
        showsSubtitlePreviewWidget = rawShowsSubtitlePreviewWidget
        waveformVADEnabled = rawWaveformVADEnabled
        waveformVADSelectionMode = rawWaveformVADSelectionMode
        waveformVADPresetLevel = Self.clampedWaveformVADPresetLevel(rawWaveformVADPresetLevel)
        waveformVADCustomSettings = rawWaveformVADCustomSettings.normalized
        enableMagnetSnapping = rawEnableMagnetSnapping
        magnetSnappingStrengthStep = Self.clampedMagnetSnappingStrengthStep(rawMagnetSnappingStrengthStep)
    }

    init(
        invertsTrackpadDirection: Bool = true,
        trackpadHorizontalSensitivityStep: Double = defaultTrackpadHorizontalSensitivityStep,
        textSizeStep: Int = defaultTextSizeStep,
        recordingQuality: RecordingQuality = .standard,
        recordingFormat: RecordingFormat = .wav,
        voiceInputMicrophoneGainDecibels: Double = defaultVoiceInputMicrophoneGainDecibels,
        videoExportFormat: VideoExportFormat = .mp4,
        waveformFloor: Double = defaultWaveformFloor,
        waveformHeightScale: Double = defaultWaveformHeightScale,
        waveformResolution: WaveformResolution = .standard,
        silenceRemovalThreshold: Double = defaultSilenceRemovalThreshold,
        voiceInputLocaleIdentifier: String? = nil,
        diamondHandlePosition: DiamondHandlePosition = .both,
        trackpadToolColumnSide: TrackpadToolColumnSide = .right,
        playbackWidgetPosition: PlaybackWidgetPosition = .topOfTouchpad,
        subtitleSaveFormat: SubtitleSaveFormat = .plain,
        showsTimeFrameWidget: Bool = true,
        showsSubtitlePreviewWidget: Bool = true,
        waveformVADEnabled: Bool = defaultWaveformVADEnabled,
        waveformVADSelectionMode: WaveformVADSelectionMode = defaultWaveformVADSelectionMode,
        waveformVADPresetLevel: Int = defaultWaveformVADPresetLevel,
        waveformVADCustomSettings: WaveformVADSensitivitySettings = .default,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = defaultMagnetSnappingStrengthStep
    ) {
        self = EditorInterfaceSettings(
            rawInvertsTrackpadDirection: invertsTrackpadDirection,
            rawTrackpadHorizontalSensitivityStep: trackpadHorizontalSensitivityStep,
            rawTextSizeStep: min(max(textSizeStep, Self.minimumTextSizeStep), Self.maximumTextSizeStep),
            rawRecordingQuality: recordingQuality,
            rawRecordingFormat: recordingFormat,
            rawVoiceInputMicrophoneGainDecibels: voiceInputMicrophoneGainDecibels,
            rawVideoExportFormat: videoExportFormat,
            rawWaveformFloor: Self.clampedWaveformFloor(waveformFloor),
            rawWaveformHeightScale: Self.clampedWaveformHeightScale(waveformHeightScale),
            rawWaveformResolution: waveformResolution,
            rawSilenceRemovalThreshold: Self.clampedSilenceRemovalThreshold(silenceRemovalThreshold),
            rawVoiceInputLocaleIdentifier: voiceInputLocaleIdentifier,
            rawDiamondHandlePosition: diamondHandlePosition,
            rawTrackpadToolColumnSide: trackpadToolColumnSide,
            rawPlaybackWidgetPosition: playbackWidgetPosition,
            rawSubtitleSaveFormat: subtitleSaveFormat,
            rawShowsTimeFrameWidget: showsTimeFrameWidget,
            rawShowsSubtitlePreviewWidget: showsSubtitlePreviewWidget,
            rawWaveformVADEnabled: waveformVADEnabled,
            rawWaveformVADSelectionMode: waveformVADSelectionMode,
            rawWaveformVADPresetLevel: waveformVADPresetLevel,
            rawWaveformVADCustomSettings: waveformVADCustomSettings,
            rawEnableMagnetSnapping: enableMagnetSnapping,
            rawMagnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
    }

    var normalized: EditorInterfaceSettings {
        EditorInterfaceSettings(
            rawInvertsTrackpadDirection: invertsTrackpadDirection,
            rawTrackpadHorizontalSensitivityStep: Self.clampedTrackpadHorizontalSensitivityStep(trackpadHorizontalSensitivityStep),
            rawTextSizeStep: min(max(textSizeStep, Self.minimumTextSizeStep), Self.maximumTextSizeStep),
            rawRecordingQuality: recordingQuality,
            rawRecordingFormat: recordingFormat,
            rawVoiceInputMicrophoneGainDecibels: voiceInputMicrophoneGainDecibels,
            rawVideoExportFormat: videoExportFormat,
            rawWaveformFloor: Self.clampedWaveformFloor(waveformFloor),
            rawWaveformHeightScale: Self.clampedWaveformHeightScale(waveformHeightScale),
            rawWaveformResolution: waveformResolution,
            rawSilenceRemovalThreshold: Self.clampedSilenceRemovalThreshold(silenceRemovalThreshold),
            rawVoiceInputLocaleIdentifier: voiceInputLocaleIdentifier,
            rawDiamondHandlePosition: diamondHandlePosition,
            rawTrackpadToolColumnSide: trackpadToolColumnSide,
            rawPlaybackWidgetPosition: playbackWidgetPosition,
            rawSubtitleSaveFormat: subtitleSaveFormat,
            rawShowsTimeFrameWidget: showsTimeFrameWidget,
            rawShowsSubtitlePreviewWidget: showsSubtitlePreviewWidget,
            rawWaveformVADEnabled: waveformVADEnabled,
            rawWaveformVADSelectionMode: waveformVADSelectionMode,
            rawWaveformVADPresetLevel: waveformVADPresetLevel,
            rawWaveformVADCustomSettings: waveformVADCustomSettings,
            rawEnableMagnetSnapping: enableMagnetSnapping,
            rawMagnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
    }

    var textScaleFactor: CGFloat {
        let scale = 1 + CGFloat(textSizeStep) * 0.05
        return min(1.2, max(0.65, scale))
    }

    var displayedTextSizeStep: Int {
        Self.displayedTextSizeStep(forStoredStep: textSizeStep)
    }

    var palette: EditorChromePalette {
        EditorChromePalette(isWhiteModeEnabled: false)
    }

    var waveformFloorPercent: Int {
        Int((waveformFloor * 100).rounded())
    }

    var waveformHeightPercent: Int {
        Int((waveformHeightScale * 100).rounded())
    }

    var waveformColumnWidthMultiplier: Double {
        switch effectiveWaveformResolution {
        case .low:
            return 0.7
        case .standard:
            return 1
        case .high:
            return 1.45
        }
    }

    var trackpadHorizontalSensitivityMultiplier: CGFloat {
        CGFloat(Self.trackpadHorizontalSensitivityMultiplier(for: trackpadHorizontalSensitivityStep))
    }

    var effectiveWaveformVADSettings: WaveformVADSensitivitySettings {
        switch waveformVADSelectionMode {
        case .preset:
            return WaveformVADSensitivitySettings.preset(level: waveformVADPresetLevel)
        case .custom:
            return waveformVADCustomSettings.normalized
        }
    }

    static func trackpadHorizontalSensitivityMultiplier(for step: Double) -> Double {
        let clampedStep = clampedTrackpadHorizontalSensitivityStep(step)
        if clampedStep < 0 {
            return pow(10.0, clampedStep / 16.0)
        } else {
            return pow(10.0, clampedStep / 32.0)
        }
    }

    var effectiveWaveformResolution: WaveformResolution {
        let supportedMaximum = DeviceResourceManager.currentProfile().preferredWaveformResolution
        return Self.minimumWaveformResolution(waveformResolution, supportedMaximum)
    }

    func toggledTrackpadDirection() -> EditorInterfaceSettings {
        var copy = self
        copy.invertsTrackpadDirection.toggle()
        return copy.normalized
    }

    func steppingTrackpadHorizontalSensitivity(_ delta: Double) -> EditorInterfaceSettings {
        var copy = self
        copy.trackpadHorizontalSensitivityStep += delta
        return copy.normalized
    }

    func steppingTextSize(_ delta: Int) -> EditorInterfaceSettings {
        var copy = self
        copy.textSizeStep += delta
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

    func updatingWaveformResolution(_ resolution: WaveformResolution) -> EditorInterfaceSettings {
        var copy = self
        copy.waveformResolution = resolution
        return copy.normalized
    }

    func updatingVoiceInputLocaleIdentifier(_ localeIdentifier: String?) -> EditorInterfaceSettings {
        var copy = self
        copy.voiceInputLocaleIdentifier = Self.normalizedVoiceInputLocaleIdentifier(localeIdentifier)
        return copy.normalized
    }

    func updatingDiamondHandlePosition(_ position: DiamondHandlePosition) -> EditorInterfaceSettings {
        var copy = self
        copy.diamondHandlePosition = position
        return copy.normalized
    }

    func updatingTrackpadHorizontalSensitivityStep(_ step: Double) -> EditorInterfaceSettings {
        var copy = self
        copy.trackpadHorizontalSensitivityStep = step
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

    func updatingSubtitleSaveFormat(_ format: SubtitleSaveFormat) -> EditorInterfaceSettings {
        var copy = self
        copy.subtitleSaveFormat = format
        return copy.normalized
    }

    func updatingShowsTimeFrameWidget(_ show: Bool) -> EditorInterfaceSettings {
        var copy = self
        copy.showsTimeFrameWidget = show
        return copy.normalized
    }

    func updatingShowsSubtitlePreviewWidget(_ show: Bool) -> EditorInterfaceSettings {
        var copy = self
        copy.showsSubtitlePreviewWidget = show
        return copy.normalized
    }

    func updatingEnableMagnetSnapping(_ enable: Bool) -> EditorInterfaceSettings {
        var copy = self
        copy.enableMagnetSnapping = enable
        return copy.normalized
    }

    func updatingMagnetSnappingStrengthStep(_ step: Int) -> EditorInterfaceSettings {
        var copy = self
        copy.magnetSnappingStrengthStep = step
        return copy.normalized
    }

    func updatingWaveformVADEnabled(_ enabled: Bool) -> EditorInterfaceSettings {
        var copy = self
        copy.waveformVADEnabled = enabled
        return copy.normalized
    }

    func updatingWaveformVADSelectionMode(_ mode: WaveformVADSelectionMode) -> EditorInterfaceSettings {
        var copy = self
        copy.waveformVADSelectionMode = mode
        return copy.normalized
    }

    func updatingWaveformVADPresetLevel(_ level: Int) -> EditorInterfaceSettings {
        var copy = self
        copy.waveformVADSelectionMode = .preset
        copy.waveformVADPresetLevel = level
        return copy.normalized
    }

    func updatingWaveformVADCustomSettings(_ customSettings: WaveformVADSensitivitySettings) -> EditorInterfaceSettings {
        var copy = self
        copy.waveformVADSelectionMode = .custom
        copy.waveformVADCustomSettings = customSettings.normalized
        return copy.normalized
    }

    static func deviceLanguageDefault(
        deviceLocaleIdentifier: String? = nil
    ) -> EditorInterfaceSettings {
        EditorInterfaceSettings(voiceInputLocaleIdentifier: deviceLocaleIdentifier)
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
        _ = try container.decodeIfPresent(Bool.self, forKey: .whiteModeEnabled)
        let trackpadHorizontalSensitivityStep = try container.decodeIfPresent(Double.self, forKey: .trackpadHorizontalSensitivityStep) ?? Self.defaultTrackpadHorizontalSensitivityStep
        let textSizeStep = try container.decodeIfPresent(Int.self, forKey: .textSizeStep) ?? Self.defaultTextSizeStep
        let recordingQuality = try container.decodeIfPresent(RecordingQuality.self, forKey: .recordingQuality) ?? .standard
        let recordingFormat = try container.decodeIfPresent(RecordingFormat.self, forKey: .recordingFormat) ?? .wav
        let voiceInputMicrophoneGainDecibels = try container.decodeIfPresent(Double.self, forKey: .voiceInputMicrophoneGainDecibels) ?? Self.defaultVoiceInputMicrophoneGainDecibels
        let videoExportFormat = try container.decodeIfPresent(VideoExportFormat.self, forKey: .videoExportFormat) ?? .mp4
        let waveformFloor = try container.decodeIfPresent(Double.self, forKey: .waveformFloor) ?? Self.defaultWaveformFloor
        let waveformHeightScale = try container.decodeIfPresent(Double.self, forKey: .waveformHeightScale) ?? Self.defaultWaveformHeightScale
        let waveformResolution = try container.decodeIfPresent(WaveformResolution.self, forKey: .waveformResolution) ?? .standard
        let silenceRemovalThreshold = try container.decodeIfPresent(Double.self, forKey: .silenceRemovalThreshold) ?? Self.defaultSilenceRemovalThreshold
        let voiceInputLocaleIdentifier = try container.decodeIfPresent(String.self, forKey: .voiceInputLocaleIdentifier)
        let diamondHandlePosition = try container.decodeIfPresent(DiamondHandlePosition.self, forKey: .diamondHandlePosition) ?? .both
        let trackpadToolColumnSide = try container.decodeIfPresent(TrackpadToolColumnSide.self, forKey: .trackpadToolColumnSide) ?? .right
        let playbackWidgetPosition = try container.decodeIfPresent(PlaybackWidgetPosition.self, forKey: .playbackWidgetPosition) ?? .topOfTouchpad
        let subtitleSaveFormat = try container.decodeIfPresent(SubtitleSaveFormat.self, forKey: .subtitleSaveFormat) ?? .plain
        let showsTimeFrameWidget = try container.decodeIfPresent(Bool.self, forKey: .showsTimeFrameWidget) ?? true
        let showsSubtitlePreviewWidget = try container.decodeIfPresent(Bool.self, forKey: .showsSubtitlePreviewWidget) ?? true
        let waveformVADEnabled = try container.decodeIfPresent(Bool.self, forKey: .waveformVADEnabled) ?? Self.defaultWaveformVADEnabled
        let waveformVADSelectionMode = try container.decodeIfPresent(WaveformVADSelectionMode.self, forKey: .waveformVADSelectionMode) ?? Self.defaultWaveformVADSelectionMode
        let waveformVADPresetLevel = try container.decodeIfPresent(Int.self, forKey: .waveformVADPresetLevel) ?? Self.defaultWaveformVADPresetLevel
        let waveformVADCustomSettings = try container.decodeIfPresent(WaveformVADSensitivitySettings.self, forKey: .waveformVADCustomSettings) ?? .default
        let enableMagnetSnapping = try container.decodeIfPresent(Bool.self, forKey: .enableMagnetSnapping) ?? true
        let magnetSnappingStrengthStep = try container.decodeIfPresent(Int.self, forKey: .magnetSnappingStrengthStep) ?? Self.defaultMagnetSnappingStrengthStep

        self = EditorInterfaceSettings(
            rawInvertsTrackpadDirection: invertsTrackpadDirection,
            rawTrackpadHorizontalSensitivityStep: trackpadHorizontalSensitivityStep,
            rawTextSizeStep: min(max(textSizeStep, Self.minimumTextSizeStep), Self.maximumTextSizeStep),
            rawRecordingQuality: recordingQuality,
            rawRecordingFormat: recordingFormat,
            rawVoiceInputMicrophoneGainDecibels: voiceInputMicrophoneGainDecibels,
            rawVideoExportFormat: videoExportFormat,
            rawWaveformFloor: waveformFloor,
            rawWaveformHeightScale: waveformHeightScale,
            rawWaveformResolution: waveformResolution,
            rawSilenceRemovalThreshold: Self.clampedSilenceRemovalThreshold(silenceRemovalThreshold),
            rawVoiceInputLocaleIdentifier: voiceInputLocaleIdentifier,
            rawDiamondHandlePosition: diamondHandlePosition,
            rawTrackpadToolColumnSide: trackpadToolColumnSide,
            rawPlaybackWidgetPosition: playbackWidgetPosition,
            rawSubtitleSaveFormat: subtitleSaveFormat,
            rawShowsTimeFrameWidget: showsTimeFrameWidget,
            rawShowsSubtitlePreviewWidget: showsSubtitlePreviewWidget,
            rawWaveformVADEnabled: waveformVADEnabled,
            rawWaveformVADSelectionMode: waveformVADSelectionMode,
            rawWaveformVADPresetLevel: waveformVADPresetLevel,
            rawWaveformVADCustomSettings: waveformVADCustomSettings,
            rawEnableMagnetSnapping: enableMagnetSnapping,
            rawMagnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        let normalized = normalized
        try container.encode(normalized.invertsTrackpadDirection, forKey: .invertsTrackpadDirection)
        try container.encode(normalized.trackpadHorizontalSensitivityStep, forKey: .trackpadHorizontalSensitivityStep)
        try container.encode(normalized.textSizeStep, forKey: .textSizeStep)
        try container.encode(normalized.recordingQuality, forKey: .recordingQuality)
        try container.encode(normalized.recordingFormat, forKey: .recordingFormat)
        try container.encode(normalized.voiceInputMicrophoneGainDecibels, forKey: .voiceInputMicrophoneGainDecibels)
        try container.encode(normalized.videoExportFormat, forKey: .videoExportFormat)
        try container.encode(normalized.waveformFloor, forKey: .waveformFloor)
        try container.encode(normalized.waveformHeightScale, forKey: .waveformHeightScale)
        try container.encode(normalized.waveformResolution, forKey: .waveformResolution)
        try container.encode(normalized.silenceRemovalThreshold, forKey: .silenceRemovalThreshold)
        try container.encodeIfPresent(normalized.voiceInputLocaleIdentifier, forKey: .voiceInputLocaleIdentifier)
        try container.encode(normalized.diamondHandlePosition, forKey: .diamondHandlePosition)
        try container.encode(normalized.trackpadToolColumnSide, forKey: .trackpadToolColumnSide)
        try container.encode(normalized.playbackWidgetPosition, forKey: .playbackWidgetPosition)
        try container.encode(normalized.subtitleSaveFormat, forKey: .subtitleSaveFormat)
        try container.encode(normalized.showsTimeFrameWidget, forKey: .showsTimeFrameWidget)
        try container.encode(normalized.showsSubtitlePreviewWidget, forKey: .showsSubtitlePreviewWidget)
        try container.encode(normalized.waveformVADEnabled, forKey: .waveformVADEnabled)
        try container.encode(normalized.waveformVADSelectionMode, forKey: .waveformVADSelectionMode)
        try container.encode(normalized.waveformVADPresetLevel, forKey: .waveformVADPresetLevel)
        try container.encode(normalized.waveformVADCustomSettings.normalized, forKey: .waveformVADCustomSettings)
        try container.encode(normalized.enableMagnetSnapping, forKey: .enableMagnetSnapping)
        try container.encode(normalized.magnetSnappingStrengthStep, forKey: .magnetSnappingStrengthStep)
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

    static func clampedMagnetSnappingStrengthStep(_ step: Int) -> Int {
        min(max(step, minimumMagnetSnappingStrengthStep), maximumMagnetSnappingStrengthStep)
    }

    static func magnetSnappingStrengthMultiplier(for step: Int) -> Double {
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

    private static func minimumWaveformResolution(
        _ left: WaveformResolution,
        _ right: WaveformResolution
    ) -> WaveformResolution {
        if waveformResolutionRank(left) <= waveformResolutionRank(right) {
            return left
        }
        return right
    }

    private static func waveformResolutionRank(_ resolution: WaveformResolution) -> Int {
        switch resolution {
        case .low:
            return 0
        case .standard:
            return 1
        case .high:
            return 2
        }
    }
}

struct EditorChromePalette {
    let isWhiteModeEnabled: Bool

    private var whiteModeTeal: Color {
        Color(red: 0.098, green: 0.616, blue: 0.420)
    }

    private var whiteModeNavy: Color {
        Color(red: 0.153, green: 0.247, blue: 0.529)
    }

    private var whiteModeOrange: Color {
        Color(red: 0.918, green: 0.439, blue: 0.152)
    }

    private var whiteModeAmber: Color {
        Color(red: 0.812, green: 0.644, blue: 0.126)
    }

    var appBackground: Color {
        isWhiteModeEnabled
            ? Color(red: 0.947, green: 0.952, blue: 0.960)
            : Color.black
    }

    var panelBackground: Color {
        isWhiteModeEnabled
            ? Color(red: 0.972, green: 0.976, blue: 0.982)
            : Color.black
    }

    var panelBackgroundAlt: Color {
        isWhiteModeEnabled
            ? Color(red: 0.982, green: 0.986, blue: 0.992)
            : Color.white.opacity(0.018)
    }

    var border: Color {
        isWhiteModeEnabled
            ? Color(red: 0.776, green: 0.800, blue: 0.842)
            : Color.white.opacity(0.16)
    }

    var divider: Color {
        isWhiteModeEnabled
            ? Color(red: 0.832, green: 0.850, blue: 0.886)
            : Color.white.opacity(0.14)
    }

    var primaryText: Color {
        isWhiteModeEnabled
            ? Color(red: 0.094, green: 0.106, blue: 0.137)
            : Color.white
    }

    var secondaryText: Color {
        isWhiteModeEnabled
            ? Color(red: 0.286, green: 0.322, blue: 0.392)
            : Color.white.opacity(0.82)
    }

    var mutedText: Color {
        isWhiteModeEnabled
            ? Color(red: 0.430, green: 0.468, blue: 0.542)
            : Color.white.opacity(0.62)
    }

    var faintText: Color {
        isWhiteModeEnabled
            ? Color(red: 0.520, green: 0.556, blue: 0.620)
            : Color.white.opacity(0.55)
    }

    var overlayScrim: Color {
        isWhiteModeEnabled
            ? Color.black.opacity(0.20)
            : Color.black.opacity(0.58)
    }

    var popupBackground: Color {
        isWhiteModeEnabled
            ? Color(red: 0.977, green: 0.984, blue: 0.992)
            : Color(red: 0.035, green: 0.038, blue: 0.042)
    }

    var popupBorder: Color {
        accentPrimaryBorder
    }

    var accentPrimary: Color {
        isWhiteModeEnabled ? whiteModeTeal : Color.cyan
    }

    var accentSecondary: Color {
        isWhiteModeEnabled
            ? whiteModeNavy
            : Color(red: 191.0 / 255.0, green: 90.0 / 255.0, blue: 242.0 / 255.0)
    }

    var accentWarning: Color {
        isWhiteModeEnabled
            ? whiteModeAmber
            : Color(red: 1.0, green: 0.93, blue: 0.0)
    }

    var recognizedVoiceInputTextAccent: Color {
        isWhiteModeEnabled
            ? Color(red: 0.055, green: 0.580, blue: 0.315)
            : Color(red: 0.230, green: 1.0, blue: 0.120)
    }

    var accentAlert: Color {
        isWhiteModeEnabled
            ? whiteModeOrange
            : Color(red: 1.0, green: 0.12, blue: 0.35)
    }

    var accentOnPrimary: Color {
        isWhiteModeEnabled ? Color.white : Color.black
    }

    var accentPrimaryFill: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.15)
            : Color.cyan.opacity(0.10)
    }

    var accentPrimarySoftFill: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.08)
            : Color.cyan.opacity(0.08)
    }

    var selectedSubtitleSegmentFill: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.24)
            : Color.cyan.opacity(0.22)
    }

    var selectedGapFill: Color {
        let base = Color(red: 1.0, green: 0.93, blue: 0.0)
        return isWhiteModeEnabled ? base.opacity(0.26) : base.opacity(0.24)
    }

    var accentPrimaryStrongFill: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.90)
            : Color.cyan.opacity(0.95)
    }

    var accentPrimaryBorder: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.46)
            : Color.cyan.opacity(0.74)
    }

    var accentPrimaryStroke: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.86)
            : Color.cyan.opacity(0.95)
    }

    var selectedGapStroke: Color {
        let base = Color(red: 1.0, green: 0.95, blue: 0.0)
        return isWhiteModeEnabled ? base.opacity(0.90) : base.opacity(0.98)
    }

    var accentPrimaryOutline: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.26)
            : Color.cyan.opacity(0.18)
    }

    var accentTrackpadTouchFill: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.16)
            : Color.cyan.opacity(0.22)
    }

    var accentTrackpadTouchStroke: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.82)
            : Color.cyan.opacity(0.90)
    }

    var keyboardOverlayEnabledFill: Color {
        Color.black
    }

    var keyboardOverlayEnabledStroke: Color {
        Color.white.opacity(0.28)
    }

    var keyboardOverlayEnabledIcon: Color {
        Color.white
    }

    var keyboardOverlayDisabledFill: Color {
        Color.black.opacity(0.50)
    }

    var keyboardOverlayDisabledStroke: Color {
        Color.white.opacity(0.14)
    }

    var keyboardOverlayDisabledIcon: Color {
        Color.white.opacity(0.40)
    }

    var keyboardOverlayCenterFill: Color {
        Color.black
    }

    var keyboardOverlayCenterStroke: Color {
        Color.white.opacity(0.28)
    }

    var keyboardOverlayCenterIcon: Color {
        Color.white
    }

    var keyboardOverlayMoveArmedCenterIcon: Color {
        Color(red: 0.12, green: 0.53, blue: 1.0)
    }

    var touchWidgetBase: Color {
        isWhiteModeEnabled
            ? Color(red: 0.920, green: 0.934, blue: 0.956)
            : Color.white.opacity(0.018)
    }

    var touchWidgetBorder: Color {
        isWhiteModeEnabled
            ? Color(red: 0.736, green: 0.768, blue: 0.824)
            : Color.white.opacity(0.12)
    }

    var trackpadDot: Color {
        isWhiteModeEnabled
            ? Color(white: 0.47, opacity: 0.22)
            : Color(white: 0.76, opacity: 0.18)
    }

    var rowAlternateFill: Color {
        isWhiteModeEnabled
            ? Color(red: 0.960, green: 0.970, blue: 0.986)
            : Color.white.opacity(0.03)
    }

    var rowSelectionFill: Color {
        selectedSubtitleSegmentFill
    }

    var rowBaseText: Color {
        isWhiteModeEnabled
            ? Color(red: 0.120, green: 0.144, blue: 0.196)
            : Color.white.opacity(0.9)
    }

    var gapStroke: Color {
        Color.black
    }

    var inactiveSegmentFill: Color {
        isWhiteModeEnabled
            ? Color(red: 0.914, green: 0.932, blue: 0.962)
            : Color.white.opacity(0.015)
    }

    var inactiveSegmentStroke: Color {
        isWhiteModeEnabled
            ? Color(red: 0.656, green: 0.692, blue: 0.760)
            : Color.white.opacity(0.18)
    }

    var subtleControlFill: Color {
        isWhiteModeEnabled
            ? Color(red: 0.918, green: 0.936, blue: 0.966)
            : Color.white.opacity(0.045)
    }

    var subtleControlPressedFill: Color {
        isWhiteModeEnabled
            ? Color(red: 0.892, green: 0.918, blue: 0.954)
            : Color.white.opacity(0.12)
    }

    var subtleControlStroke: Color {
        isWhiteModeEnabled
            ? Color(red: 0.618, green: 0.660, blue: 0.732)
            : Color.white.opacity(0.22)
    }

    var badgeBackground: Color {
        isWhiteModeEnabled
            ? Color(red: 0.905, green: 0.928, blue: 0.964)
            : Color.white.opacity(0.035)
    }

    var badgeShadow: Color {
        .clear
    }
}

enum EditorTextScaleMetrics {
    static let editorBaseFontSize: CGFloat = 16
    static let timelineBaseFontSize: CGFloat = 15
    static let voiceInputTranscriptBaseFontSize: CGFloat = 14
    static let voiceInputCompactTranscriptBaseFontSize: CGFloat = 12

    static func editorFontSize(for settings: EditorInterfaceSettings) -> CGFloat {
        editorBaseFontSize * settings.textScaleFactor
    }

    static func timelineFontSize(for settings: EditorInterfaceSettings) -> CGFloat {
        timelineBaseFontSize * settings.textScaleFactor
    }

    static func voiceInputTranscriptFontSize(for settings: EditorInterfaceSettings) -> CGFloat {
        voiceInputTranscriptBaseFontSize * settings.textScaleFactor
    }

    static func voiceInputCompactTranscriptFontSize(for settings: EditorInterfaceSettings) -> CGFloat {
        voiceInputCompactTranscriptBaseFontSize * settings.textScaleFactor
    }

    static func editorSingleLineRowHeight(for settings: EditorInterfaceSettings) -> CGFloat {
        max(28, ceil(editorFontSize(for: settings) + 16))
    }

    static func editorMultiLineRowHeight(for settings: EditorInterfaceSettings) -> CGFloat {
        max(44, ceil(editorFontSize(for: settings) * 2 + 22))
    }

    static func timelineSegmentBlockHeight(for settings: EditorInterfaceSettings) -> CGFloat {
        max(58, ceil(timelineFontSize(for: settings) * 2 + 40))
    }

    static func editorTextInputMaxHeight(for settings: EditorInterfaceSettings, multiline: Bool) -> CGFloat {
        let rowHeight = multiline
            ? editorMultiLineRowHeight(for: settings)
            : editorSingleLineRowHeight(for: settings)
        return max(20, rowHeight - 12)
    }

    static func editorTextInputMaxHeight(for settings: EditorInterfaceSettings, lineCount: Int) -> CGFloat {
        guard lineCount > 1 else {
            return max(20, editorSingleLineRowHeight(for: settings) - 12)
        }
        let fontSize = editorFontSize(for: settings)
        let stackedLineHeight = SubtitleEditorSpeakerLaneLayout.subtitleLineHeight(fontSize: fontSize)
            * CGFloat(lineCount)
            + 10
        let rowHeight = max(
            editorMultiLineRowHeight(for: settings),
            ceil(stackedLineHeight)
        )
        return max(20, rowHeight - 12)
    }

    static func timelineTextInputMaxHeight(for settings: EditorInterfaceSettings) -> CGFloat {
        max(24, timelineSegmentBlockHeight(for: settings) - 16)
    }
}

private struct EditorInterfaceSettingsEnvironmentKey: EnvironmentKey {
    static let defaultValue = EditorInterfaceSettings()
}

extension EnvironmentValues {
    var editorInterfaceSettings: EditorInterfaceSettings {
        get { self[EditorInterfaceSettingsEnvironmentKey.self] }
        set { self[EditorInterfaceSettingsEnvironmentKey.self] = newValue }
    }
}
